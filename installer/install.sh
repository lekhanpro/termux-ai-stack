#!/usr/bin/env bash
# =============================================================================
#
#   termux-ai-stack — Main Installer
#   =================================
#   One-command AI development environment for Android via Termux.
#
#   Quick start:
#     curl -fsSL https://raw.githubusercontent.com/lekhanpro/termux-ai-stack/main/installer/install.sh | bash
#
#   Run with --help for the options. Running it again updates the installation.
#
#   Layout of ~/.termux-ai-stack:
#     app/          this repository: CLI, dashboard, API server, installer
#     venv/         Python packages of the API server and ChromaDB
#     bin/          the termux-ai-stack and ai-dashboard commands
#     config.json   settings (termux-ai-stack config)
#     ollama/ chromadb/ logs/ pids/
#
# =============================================================================

set -euo pipefail

INSTALL_DIR="${HOME}/.termux-ai-stack"
APP_DIR="${INSTALL_DIR}/app"
LOG_FILE="${INSTALL_DIR}/install.log"
REPO_URL="https://github.com/lekhanpro/termux-ai-stack.git"
REPO_BRANCH="main"

export INSTALL_DIR LOG_FILE
# service.sh and the CLI must use the same directory
export STACK_DIR="$INSTALL_DIR"

usage() {
    cat << 'HELPEOF'
termux-ai-stack installer

Usage: install.sh [OPTIONS]

Options:
  --minimal         Install only Ollama and the CLI (no ChromaDB, no API server)
  --skip-ollama     Do not install Ollama or download models
  --skip-chromadb   Install the API server without ChromaDB (no RAG)
  --model <name>    Default Ollama model (default: the one already set,
                    otherwise chosen by RAM)
  --port  <num>     API server port (default: 8000)
  --yes, -y         Skip confirmation prompts
  --uninstall       Remove termux-ai-stack
  --verbose         Show debug logging
  --help,  -h       Show this help

Examples:
  # Full install
  curl -fsSL https://raw.githubusercontent.com/lekhanpro/termux-ai-stack/main/installer/install.sh | bash

  # Ollama and the CLI only
  curl -fsSL https://raw.githubusercontent.com/lekhanpro/termux-ai-stack/main/installer/install.sh | bash -s -- --minimal

  # Another model and port, from a clone
  bash installer/install.sh --model llama3.2:3b --port 9000
HELPEOF
}

die() {
    echo "ERROR: $*" >&2
    exit 1
}

# ---------------------------------------------------------------------------
# Command-line arguments
# ---------------------------------------------------------------------------
parse_args() {
    MINIMAL=0
    SKIP_OLLAMA=0
    SKIP_CHROMADB=0
    UNINSTALL=0
    VERBOSE=0
    AUTO_YES=0
    MODEL=""
    API_PORT=""

    while [[ $# -gt 0 ]]; do
        case "$1" in
            --minimal)       MINIMAL=1 ;;
            --skip-ollama)   SKIP_OLLAMA=1 ;;
            --skip-chromadb) SKIP_CHROMADB=1 ;;
            --uninstall)     UNINSTALL=1 ;;
            --verbose)       VERBOSE=1 ;;
            --yes|-y)        AUTO_YES=1 ;;
            --model=*)       MODEL="${1#*=}" ;;
            --port=*)        API_PORT="${1#*=}" ;;
            --model|--port)
                [[ $# -ge 2 ]] || die "$1 needs a value"
                if [[ "$1" == --model ]]; then MODEL="$2"; else API_PORT="$2"; fi
                shift ;;
            --help|-h)       usage; exit 0 ;;
            *)               die "Unknown option: $1 (use --help for usage)" ;;
        esac
        shift
    done

    if [[ -n "$API_PORT" ]] &&
        ! { [[ "$API_PORT" =~ ^[1-9][0-9]{0,4}$ ]] && (( API_PORT <= 65535 )); }; then
        die "--port must be a number from 1 to 65535"
    fi
    # Ollama would take a leading dash for an option
    [[ "$MODEL" != -* ]] || die "Invalid model name: ${MODEL}"
    (( ! (MINIMAL && SKIP_OLLAMA) )) || die "--minimal and --skip-ollama exclude each other"
    export VERBOSE
}

# ---------------------------------------------------------------------------
# Find the installer files. `curl | bash` has only this script, so download
# the repository first.
# ---------------------------------------------------------------------------
download_app() {
    if ! command -v git &>/dev/null; then
        command -v pkg &>/dev/null || die "git is required"
        echo "Installing git…"
        pkg install -y git >>"$LOG_FILE" 2>&1 </dev/null || die "Failed to install git. See ${LOG_FILE}"
    fi

    echo "Downloading termux-ai-stack…"
    if [[ -d "${APP_DIR}/.git" ]]; then
        { git -C "$APP_DIR" fetch --depth 1 origin "$REPO_BRANCH" &&
          git -C "$APP_DIR" reset --hard FETCH_HEAD; } >>"$LOG_FILE" 2>&1 ||
            die "Download failed. Check your internet connection and ${LOG_FILE}"
    else
        rm -rf "${APP_DIR}.new"
        git clone --depth 1 --branch "$REPO_BRANCH" "$REPO_URL" "${APP_DIR}.new" >>"$LOG_FILE" 2>&1 ||
            die "Download failed. Check your internet connection and ${LOG_FILE}"
        rm -rf "$APP_DIR"
        mv "${APP_DIR}.new" "$APP_DIR"
    fi
}

locate_installer() {
    local source="${BASH_SOURCE[0]:-}"
    if [[ -n "$source" && -f "$(dirname "$source")/utils/colors.sh" ]]; then
        INSTALLER_DIR="$(cd "$(dirname "$source")" && pwd -P)"
        return
    fi
    if (( ! UNINSTALL )) || [[ ! -f "${APP_DIR}/installer/uninstall.sh" ]]; then
        download_app
    fi
    INSTALLER_DIR="${APP_DIR}/installer"
}

# Copy a clone or an npx download, so the installation does not depend on it.
install_app() {
    local source
    source="$(cd "${INSTALLER_DIR}/.." && pwd -P)"
    mkdir -p "${INSTALL_DIR}/config"

    if [[ ! -d "$APP_DIR" || "$source" != "$(cd "$APP_DIR" && pwd -P)" ]]; then
        rm -rf "${APP_DIR}.new"
        mkdir -p "${APP_DIR}.new"
        local item
        for item in package.json package-lock.json LICENSE README.md src installer; do
            [[ ! -e "${source}/${item}" ]] || cp -R "${source}/${item}" "${APP_DIR}.new/"
        done
        rm -rf "$APP_DIR"
        mv "${APP_DIR}.new" "$APP_DIR"
    fi
    INSTALLER_DIR="${APP_DIR}/installer"
}

# Stop what is running, and remove the program files of version 1.0. Models
# and the ChromaDB data stay where they are.
prepare_update() {
    local service
    for service in api chromadb ollama; do
        bash "${INSTALLER_DIR}/service.sh" stop "$service" >>"$LOG_FILE" 2>&1 || true
    done
    if [[ -f "${INSTALL_DIR}/services/stop-all.sh" ]]; then
        bash "${INSTALL_DIR}/services/stop-all.sh" >>"$LOG_FILE" 2>&1 || true
        rm -rf "${INSTALL_DIR:?}"/{services,api,dashboard,chromadb/venv,ollama/bin,bin,.installer-repo}
        debug "Removed the files of version 1.0"
    fi
}

# The default model of an earlier installation, so that an update keeps it.
# Version 1.0 saved a default model that nobody had chosen.
saved_model() {
    local file="${INSTALL_DIR}/config.json"
    grep -q '"defaultModel"' "$file" 2>/dev/null || return 1
    ! grep -q '"autoStart"' "$file" || return 1
    node "${APP_DIR}/src/cli.js" config get model.default 2>>"$LOG_FILE"
}

save_settings() {
    local cli="${APP_DIR}/src/cli.js"
    node "$cli" config set model.default "$MODEL" >>"$LOG_FILE" 2>&1 || return 1
    if [[ -n "$API_PORT" ]]; then
        node "$cli" config set api.port "$API_PORT" >>"$LOG_FILE" 2>&1 || return 1
    fi
}

# ---------------------------------------------------------------------------
# Tidy up after a failure or Ctrl+C
# ---------------------------------------------------------------------------
cleanup() {
    local exit_code=$?
    if [[ -n "${_SPINNER_PID:-}" ]]; then
        kill "$_SPINNER_PID" 2>/dev/null || true
    fi
    if (( exit_code != 0 )); then
        echo "" >&2
        error "Installation failed (exit code ${exit_code})"
        error "Check the log: ${CYAN}${LOG_FILE}${RESET}"
    fi
}

print_summary() {
    local -a failed=("$@")

    echo "" >&2
    hr
    if (( ${#failed[@]} )); then
        local list
        printf -v list '%s, ' "${failed[@]}"
        warn "${BOLD}Installed, but without: ${list%, }${RESET}"
        info "Details: ${CYAN}${LOG_FILE}${RESET}. Run the installer again to retry"
    else
        success "${BOLD}Installation complete!${RESET}"
    fi

    printf "\n  ${BOLD}${UNDERLINE}Quick Start${RESET}\n\n" >&2
    kv "Start:"      "termux-ai-stack start"
    kv "Stop:"       "termux-ai-stack stop"
    kv "Dashboard:"  "termux-ai-stack dashboard"
    kv "Chat:"       "ollama run ${MODEL}"
    if (( ! MINIMAL )); then
        kv "API docs:" "http://localhost:$(node "${APP_DIR}/src/cli.js" config get apiPort)/docs"
    fi
    if ! is_termux; then
        printf "\n" >&2
        info "Open a new terminal first, or run: ${CYAN}source \"${INSTALL_DIR}/aliases.sh\"${RESET}"
    fi
    hr
    printf "\n  ${BOLD}${GREEN}Happy hacking! 🚀${RESET}\n\n" >&2
}

# ===========================================================================
#  Main
# ===========================================================================
main() {
    parse_args "$@"

    if (( UNINSTALL )) && [[ ! -d "$INSTALL_DIR" ]]; then
        echo "Nothing to uninstall: ${INSTALL_DIR} does not exist"
        exit 0
    fi
    mkdir -p "$INSTALL_DIR"
    echo "=== termux-ai-stack installer, $(date '+%Y-%m-%d %H:%M:%S'), options: $* ===" > "$LOG_FILE"

    locate_installer
    # shellcheck source=utils/colors.sh
    source "${INSTALLER_DIR}/utils/colors.sh"
    # shellcheck source=utils/env.sh
    source "${INSTALLER_DIR}/utils/env.sh"
    # shellcheck source=utils/checks.sh
    source "${INSTALLER_DIR}/utils/checks.sh"
    # shellcheck source=modules/setup-ollama.sh
    source "${INSTALLER_DIR}/modules/setup-ollama.sh"
    # shellcheck source=modules/setup-api.sh
    source "${INSTALLER_DIR}/modules/setup-api.sh"
    # shellcheck source=modules/setup-dashboard.sh
    source "${INSTALLER_DIR}/modules/setup-dashboard.sh"

    if (( UNINSTALL )); then
        local -a options=()
        (( ! AUTO_YES )) || options+=(--yes)
        exec bash "${INSTALLER_DIR}/uninstall.sh" "${options[@]}"
    fi

    trap cleanup EXIT
    banner

    local total=5
    (( ! MINIMAL )) || total=4

    step 1 "$total" "System checks"
    run_all_checks || exit 1

    if (( ! AUTO_YES )); then
        echo "" >&2
        info "This will install termux-ai-stack to ${BOLD}${INSTALL_DIR}${RESET}"
        if ! confirm "Proceed with installation?"; then
            info "Installation cancelled"
            exit 0
        fi
    fi

    local -a failed=()
    local ollama_part="Ollama or some of its models"

    # The CLI comes first: it is small, and everything else is controlled by it.
    step 2 "$total" "Installing the CLI and dashboard"
    prepare_update
    install_app
    if ! setup_dashboard; then
        error "The CLI could not be installed"
        exit 1
    fi
    [[ -n "$MODEL" ]] || MODEL="$(saved_model || default_model_for_ram "${TOTAL_RAM_MB:-0}")"
    save_settings || { error "Could not save the settings"; exit 1; }

    if (( MINIMAL )); then
        step 3 "$total" "Installing Ollama"
        setup_ollama "$MODEL" || failed+=("${ollama_part}")
    else
        step 3 "$total" "Installing the API server and ChromaDB"
        setup_api "$(( ! SKIP_CHROMADB ))" || failed+=("API server")

        step 4 "$total" "Installing Ollama"
        if (( SKIP_OLLAMA )); then
            info "Skipped"
        else
            # all-minilm (46 MB) creates the embeddings for RAG
            setup_ollama "$MODEL" all-minilm || failed+=("${ollama_part}")
        fi
    fi

    step "$total" "$total" "Done"
    trap - EXIT # from here on the summary says what is missing
    print_summary "${failed[@]}"
    (( ${#failed[@]} == 0 )) || exit 1
}

# Bash reads a piped script while it runs. Keep all code in functions and this
# call on the last line, so that a broken download runs nothing.
main "$@"
