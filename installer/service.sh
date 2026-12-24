#!/usr/bin/env bash
# =============================================================================
# termux-ai-stack — Service Control
# =============================================================================
# Starts and stops the background services for the CLI and the dashboard.
#
# Usage: service.sh <start|stop|status|run> <ollama|chromadb|api>
#        ("run" stays in the foreground; "start" uses it)
#
# Settings come from the environment; the CLI fills them from config.json.
# Exit codes: 0 ok · 1 failed or not running · 2 usage · 3 not installed
# =============================================================================

set -uo pipefail

INSTALLER_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=utils/env.sh
source "${INSTALLER_DIR}/utils/env.sh"

export STACK_DIR="${STACK_DIR:-${HOME}/.termux-ai-stack}"
export OLLAMA_PORT="${OLLAMA_PORT:-11434}"
export CHROMADB_PORT="${CHROMADB_PORT:-8100}"
export CHROMADB_DATA="${CHROMADB_DATA:-${STACK_DIR}/chromadb/data}"
export API_HOST="${API_HOST:-127.0.0.1}"
export API_PORT="${API_PORT:-8000}"

# Everything `run` needs, handed over explicitly because proot-distro does not
# pass the environment on. TERMUX_AI_* is read by src/api/config.py.
FORWARDED=(
    STACK_DIR OLLAMA_PORT CHROMADB_PORT CHROMADB_DATA API_HOST API_PORT
    TERMUX_AI_API_KEY TERMUX_AI_CORS_ORIGINS TERMUX_AI_LOG_LEVEL TERMUX_AI_RATE_LIMIT
    TERMUX_AI_DEFAULT_MODEL TERMUX_AI_EMBEDDING_MODEL
)

VENV="${STACK_DIR}/venv"
START_TIMEOUT="${START_TIMEOUT:-30}"

ACTION="${1:-}"
SERVICE="${2:-}"

case "$SERVICE" in
    ollama)
        NAME="Ollama"; PORT="$OLLAMA_PORT"
        HEALTH_PATH="/api/version"; PROCESS="ollama serve" ;;
    chromadb)
        NAME="ChromaDB"; PORT="$CHROMADB_PORT"
        HEALTH_PATH="/api/v2/heartbeat"; PROCESS="chroma run" ;;
    api)
        NAME="API Server"; PORT="$API_PORT"
        HEALTH_PATH="/health"; PROCESS="uvicorn main:app" ;;
    *)
        echo "Usage: service.sh <start|stop|status|run> <ollama|chromadb|api>" >&2
        exit 2 ;;
esac

PID_FILE="${STACK_DIR}/pids/${SERVICE}.pid"
SERVICE_LOG="${STACK_DIR}/logs/${SERVICE}.log"

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------
is_installed() {
    case "$SERVICE" in
        ollama)   command -v ollama &>/dev/null ;;
        chromadb) [[ -f "${VENV}/bin/chroma" ]] ;;
        api)      [[ -f "${VENV}/bin/uvicorn" ]] ;;
    esac
}

is_healthy() {
    curl -fsS --max-time 2 -o /dev/null "http://127.0.0.1:${PORT}${HEALTH_PATH}" 2>/dev/null
}

# Print the PID if the recorded process is alive and still is this service.
# After a reboot the number may belong to something else entirely.
running_pid() {
    local pid cmdline
    pid=$(cat "$PID_FILE" 2>/dev/null) || return 1
    [[ "$pid" =~ ^[0-9]+$ ]] && kill -0 "$pid" 2>/dev/null || return 1
    if [[ -r "/proc/${pid}/cmdline" ]]; then
        cmdline=$(tr '\0' ' ' < "/proc/${pid}/cmdline")
        [[ "$cmdline" == *"$PROCESS"* || "$cmdline" == *"service.sh run ${SERVICE}"* ]] || return 1
    fi
    echo "$pid"
}

# ---------------------------------------------------------------------------
# Actions
# ---------------------------------------------------------------------------

# Replace this shell with the service. Recording our own PID, rather than that
# of the process `start` launched, matters under proot: proot ignores SIGTERM,
# so `stop` must signal the program inside it.
run_service() {
    mkdir -p "$(dirname "$PID_FILE")"
    echo "$$" > "$PID_FILE"
    case "$SERVICE" in
        ollama)
            export OLLAMA_HOST="127.0.0.1:${PORT}"
            export OLLAMA_MODELS="${OLLAMA_MODELS:-${STACK_DIR}/ollama/models}"
            mkdir -p "$OLLAMA_MODELS"
            exec ollama serve ;;
        chromadb)
            export ANONYMIZED_TELEMETRY="false"
            mkdir -p "$CHROMADB_DATA"
            exec "${VENV}/bin/python" "${VENV}/bin/chroma" run \
                --host 127.0.0.1 --port "$PORT" --path "$CHROMADB_DATA" ;;
        api)
            export TERMUX_AI_OLLAMA_HOST="http://127.0.0.1:${OLLAMA_PORT}"
            export TERMUX_AI_CHROMADB_URL="http://127.0.0.1:${CHROMADB_PORT}"
            export TERMUX_AI_API_HOST="$API_HOST" TERMUX_AI_API_PORT="$PORT"
            exec "${VENV}/bin/python" -m uvicorn main:app \
                --app-dir "${INSTALLER_DIR}/../src/api" --host "$API_HOST" --port "$PORT" \
                --no-access-log ;; # the API writes its own request log
    esac
}

start_service() {
    local pid
    if pid=$(running_pid); then
        echo "${NAME} is already running (PID ${pid})"
        return 0
    fi
    if is_healthy; then
        echo "${NAME} is already running on port ${PORT}"
        return 0
    fi
    if ! is_installed; then
        echo "${NAME} is not installed. Run: termux-ai-stack install"
        return 3
    fi

    mkdir -p "$(dirname "$PID_FILE")" "$(dirname "$SERVICE_LOG")"
    rm -f "$PID_FILE"
    # Start over once a log passes 5 MB; phone storage is scarce.
    if [[ -f "$SERVICE_LOG" && $(wc -c < "$SERVICE_LOG") -gt 5242880 ]]; then
        : > "$SERVICE_LOG"
    fi

    local -a command=(bash "${INSTALLER_DIR}/service.sh" run "$SERVICE")
    if [[ "$SERVICE" != "ollama" ]] && is_termux; then
        local name
        local -a settings=()
        for name in "${FORWARDED[@]}"; do
            [[ -n "${!name:-}" ]] && settings+=("${name}=${!name}")
        done
        command=(proot-distro login "$UBUNTU_CONTAINER" -- env "${settings[@]}" "${command[@]}")
    fi
    if [[ "$SERVICE" == "api" && "$API_HOST" != "127.0.0.1" && "$API_HOST" != "localhost" &&
          -z "${TERMUX_AI_API_KEY:-}" ]]; then
        echo "Warning: the API is open to your network without a key." \
             "Set one with: termux-ai-stack config set apiKey <secret>" >&2
    fi
    nohup "${command[@]}" >> "$SERVICE_LOG" 2>&1 < /dev/null &
    local launched=$!

    # Up means: answering, or still busy starting when the time is over.
    local deadline=$((SECONDS + START_TIMEOUT))
    while (( SECONDS < deadline )); do
        sleep 0.3
        if ! kill -0 "$launched" 2>/dev/null; then
            break
        fi
        if is_healthy; then
            break
        fi
    done
    if pid=$(running_pid); then
        echo "${NAME} started (PID ${pid}) on port ${PORT}"
        return 0
    fi
    rm -f "$PID_FILE"
    echo "${NAME} failed to start. See ${SERVICE_LOG}"
    return 1
}

stop_service() {
    local pid
    if ! pid=$(running_pid); then
        rm -f "$PID_FILE"
        echo "${NAME} is not running"
        return 0
    fi
    kill "$pid" 2>/dev/null
    local _
    for _ in {1..50}; do
        kill -0 "$pid" 2>/dev/null || break
        sleep 0.2
    done
    if kill -0 "$pid" 2>/dev/null; then
        kill -9 "$pid" 2>/dev/null
    fi
    rm -f "$PID_FILE"
    echo "${NAME} stopped (PID ${pid})"
}

print_status() {
    local pid
    if pid=$(running_pid); then
        if is_healthy; then
            echo "${NAME} is running (PID ${pid}, port ${PORT})"
        else
            echo "${NAME} is starting or unhealthy (PID ${pid}, port ${PORT})"
        fi
    elif is_healthy; then
        echo "${NAME} is running (port ${PORT}, not started by termux-ai-stack)"
    else
        echo "${NAME} is not running"
        return 1
    fi
}

case "$ACTION" in
    start)  start_service ;;
    stop)   stop_service ;;
    status) print_status ;;
    run)    run_service ;;
    *)
        echo "Usage: service.sh <start|stop|status|run> <ollama|chromadb|api>" >&2
        exit 2 ;;
esac
