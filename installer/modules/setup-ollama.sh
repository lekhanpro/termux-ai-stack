#!/data/data/com.termux/files/usr/bin/bash
# shellcheck shell=bash
# =============================================================================
# termux-ai-stack — Ollama Installer Module
# =============================================================================
# Downloads and installs Ollama for the detected architecture, pulls a default
# model, and configures a background service wrapper.
#
# Globals expected (set by the main installer or sourced utilities):
#   ARCH          — target architecture (aarch64 | arm | x86_64)
#   INSTALL_DIR   — base install path (~/.termux-ai-stack)
#   LOG_FILE      — path to the install log
#
# Usage:
#   source modules/setup-ollama.sh
#   setup_ollama [--model <name>]
# =============================================================================

[[ -n "${_SETUP_OLLAMA_LOADED:-}" ]] && return 0
_SETUP_OLLAMA_LOADED=1

# ---------------------------------------------------------------------------
# Constants
# ---------------------------------------------------------------------------
OLLAMA_INSTALL_DIR="${INSTALL_DIR:-$HOME/.termux-ai-stack}/ollama"
OLLAMA_BIN="${OLLAMA_INSTALL_DIR}/bin/ollama"
OLLAMA_SERVICE="${INSTALL_DIR:-$HOME/.termux-ai-stack}/services/ollama"
OLLAMA_DEFAULT_MODEL="phi3:mini"
OLLAMA_HOST="${OLLAMA_HOST:-127.0.0.1}"
OLLAMA_PORT="${OLLAMA_PORT:-11434}"

# ---------------------------------------------------------------------------
# Determine the download URL for the current architecture
# ---------------------------------------------------------------------------
_ollama_download_url() {
    local base="https://github.com/ollama/ollama/releases/latest/download"

    case "${ARCH:-aarch64}" in
        aarch64)  echo "${base}/ollama-linux-arm64"   ;;
        arm)      echo "${base}/ollama-linux-arm"     ;;
        x86_64)   echo "${base}/ollama-linux-amd64"   ;;
        *)
            error "No Ollama binary available for architecture: ${ARCH}"
            return 1
            ;;
    esac
}

# ---------------------------------------------------------------------------
# Download & install the Ollama binary
# ---------------------------------------------------------------------------
_install_ollama_binary() {
    local url
    url=$(_ollama_download_url) || return 1

    mkdir -p "${OLLAMA_INSTALL_DIR}/bin"

    if [[ -x "$OLLAMA_BIN" ]]; then
        local current_version
        current_version=$("$OLLAMA_BIN" --version 2>/dev/null || echo "unknown")
        info "Ollama already installed (${current_version}) — updating"
    fi

    info "Downloading Ollama from ${CYAN}${url}${RESET}"
    start_spinner "Downloading Ollama binary…"

    if curl -fSL --progress-bar -o "${OLLAMA_BIN}.tmp" "$url" 2>>"${LOG_FILE:-/dev/null}"; then
        mv "${OLLAMA_BIN}.tmp" "$OLLAMA_BIN"
        chmod +x "$OLLAMA_BIN"
        stop_spinner 0 "Ollama binary downloaded"
    else
        rm -f "${OLLAMA_BIN}.tmp"
        stop_spinner 1 "Failed to download Ollama"
        return 1
    fi

    # Verify binary works
    if "$OLLAMA_BIN" --version &>/dev/null; then
        local version
        version=$("$OLLAMA_BIN" --version 2>&1)
        success "Ollama installed: ${BOLD}${version}${RESET}"
    else
        error "Ollama binary verification failed"
        return 1
    fi
}

# ---------------------------------------------------------------------------
# Pull a model
# ---------------------------------------------------------------------------
_pull_model() {
    local model="${1:-$OLLAMA_DEFAULT_MODEL}"

    info "Pulling model: ${BOLD}${model}${RESET}"
    info "This may take several minutes depending on your connection…"

    # Ensure Ollama server is running for the pull
    _start_ollama_server_temp

    start_spinner "Pulling ${model}…"

    if "$OLLAMA_BIN" pull "$model" >>"${LOG_FILE:-/dev/null}" 2>&1; then
        stop_spinner 0 "Model ${BOLD}${model}${RESET} pulled successfully"
    else
        stop_spinner 1 "Failed to pull model ${model}"
        warn "You can pull it later with: ${CYAN}ollama pull ${model}${RESET}"
        _stop_ollama_server_temp
        return 1
    fi

    _stop_ollama_server_temp
    return 0
}

# ---------------------------------------------------------------------------
# Temporary server management (for model pulls)
# ---------------------------------------------------------------------------
_OLLAMA_TEMP_PID=""

_start_ollama_server_temp() {
    export OLLAMA_HOST="${OLLAMA_HOST}:${OLLAMA_PORT}"

    "$OLLAMA_BIN" serve >>"${LOG_FILE:-/dev/null}" 2>&1 &
    _OLLAMA_TEMP_PID=$!

    # Wait for the server to become ready
    local retries=0
    while [[ $retries -lt 30 ]]; do
        if curl -s "http://${OLLAMA_HOST}:${OLLAMA_PORT}/api/version" &>/dev/null; then
            debug "Ollama server ready (PID ${_OLLAMA_TEMP_PID})"
            return 0
        fi
        sleep 1
        retries=$((retries + 1))
    done

    warn "Ollama server may not be fully ready"
    return 0
}

_stop_ollama_server_temp() {
    if [[ -n "$_OLLAMA_TEMP_PID" ]]; then
        kill "$_OLLAMA_TEMP_PID" 2>/dev/null
        wait "$_OLLAMA_TEMP_PID" 2>/dev/null
        _OLLAMA_TEMP_PID=""
    fi
}

# ---------------------------------------------------------------------------
# Create service / daemon wrapper
# ---------------------------------------------------------------------------
_create_service() {
    mkdir -p "${OLLAMA_SERVICE}"

    # --- Start script ---
    cat > "${OLLAMA_SERVICE}/start.sh" << 'STARTEOF'
#!/usr/bin/env bash
# Start the Ollama server as a background daemon
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
STACK_DIR="$(dirname "$(dirname "$SCRIPT_DIR")")"
OLLAMA_BIN="${STACK_DIR}/ollama/bin/ollama"
PID_FILE="${SCRIPT_DIR}/ollama.pid"
LOG_FILE="${SCRIPT_DIR}/ollama.log"

export OLLAMA_HOST="${OLLAMA_HOST:-127.0.0.1:11434}"
export OLLAMA_MODELS="${OLLAMA_MODELS:-${STACK_DIR}/ollama/models}"

if [[ -f "$PID_FILE" ]]; then
    existing_pid=$(cat "$PID_FILE")
    if kill -0 "$existing_pid" 2>/dev/null; then
        echo "Ollama is already running (PID ${existing_pid})"
        exit 0
    fi
    rm -f "$PID_FILE"
fi

mkdir -p "$(dirname "$LOG_FILE")"

nohup "$OLLAMA_BIN" serve >> "$LOG_FILE" 2>&1 &
echo $! > "$PID_FILE"
echo "Ollama started (PID $(cat "$PID_FILE")), listening on ${OLLAMA_HOST}"
STARTEOF
    chmod +x "${OLLAMA_SERVICE}/start.sh"

    # --- Stop script ---
    cat > "${OLLAMA_SERVICE}/stop.sh" << 'STOPEOF'
#!/usr/bin/env bash
# Stop the Ollama daemon
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PID_FILE="${SCRIPT_DIR}/ollama.pid"

if [[ ! -f "$PID_FILE" ]]; then
    echo "Ollama is not running (no PID file)"
    exit 0
fi

pid=$(cat "$PID_FILE")
if kill -0 "$pid" 2>/dev/null; then
    kill "$pid"
    echo "Ollama stopped (PID ${pid})"
else
    echo "Ollama process ${pid} is not running"
fi
rm -f "$PID_FILE"
STOPEOF
    chmod +x "${OLLAMA_SERVICE}/stop.sh"

    # --- Status script ---
    cat > "${OLLAMA_SERVICE}/status.sh" << 'STATUSEOF'
#!/usr/bin/env bash
# Check Ollama daemon status
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PID_FILE="${SCRIPT_DIR}/ollama.pid"

if [[ ! -f "$PID_FILE" ]]; then
    echo "Ollama is not running"
    exit 1
fi

pid=$(cat "$PID_FILE")
if kill -0 "$pid" 2>/dev/null; then
    echo "Ollama is running (PID ${pid})"
    exit 0
else
    echo "Ollama is not running (stale PID file)"
    rm -f "$PID_FILE"
    exit 1
fi
STATUSEOF
    chmod +x "${OLLAMA_SERVICE}/status.sh"

    success "Service scripts created in ${OLLAMA_SERVICE}"
}

# ---------------------------------------------------------------------------
# Create a convenience symlink / shell wrapper
# ---------------------------------------------------------------------------
_create_wrapper() {
    local wrapper_dir="${INSTALL_DIR:-$HOME/.termux-ai-stack}/bin"
    mkdir -p "$wrapper_dir"

    cat > "${wrapper_dir}/ollama" << WRAPEOF
#!/usr/bin/env bash
# Convenience wrapper for Ollama
exec "${OLLAMA_BIN}" "\$@"
WRAPEOF
    chmod +x "${wrapper_dir}/ollama"

    debug "Wrapper created: ${wrapper_dir}/ollama"
}

# ---------------------------------------------------------------------------
# Main entry point
# ---------------------------------------------------------------------------
setup_ollama() {
    local model="$OLLAMA_DEFAULT_MODEL"

    # Parse arguments
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --model)  model="$2"; shift 2 ;;
            --model=*) model="${1#*=}"; shift ;;
            *)        shift ;;
        esac
    done

    info "Setting up Ollama…"

    _install_ollama_binary || return 1
    _create_service
    _create_wrapper

    # Pull the default model
    _pull_model "$model"
    local pull_status=$?

    # Create models directory
    mkdir -p "${OLLAMA_INSTALL_DIR}/models"

    if [[ $pull_status -eq 0 ]]; then
        success "Ollama setup complete with model ${BOLD}${model}${RESET}"
    else
        warn "Ollama installed but model pull failed — pull manually later"
    fi

    return 0
}
