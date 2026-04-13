#!/data/data/com.termux/files/usr/bin/bash
# shellcheck shell=bash
# =============================================================================
#
#   termux-ai-stack — Main Installer
#   =================================
#   One-command AI development environment for Android via Termux.
#
#   Quick start:
#     curl -sL https://raw.githubusercontent.com/lekhanpro/termux-ai-stack/main/installer/install.sh | bash
#
#   Flags:
#     --minimal       Install only Ollama (skip ChromaDB, dashboard)
#     --uninstall     Remove everything installed by this script
#     --verbose       Show debug output
#     --model <name>  Specify default Ollama model (default: phi3:mini)
#     --port  <num>   API server port (default: 8000)
#     --yes           Skip confirmation prompts
#
# =============================================================================

set -euo pipefail

# ---------------------------------------------------------------------------
# Resolve paths — works whether run from a local clone or piped via curl
# ---------------------------------------------------------------------------
# When piped from curl, $0 is "bash" and we need to download modules.
# When run from a local clone, we source modules directly.

SCRIPT_SOURCE="${BASH_SOURCE[0]:-$0}"
if [[ "$SCRIPT_SOURCE" == "bash" ]] || [[ "$SCRIPT_SOURCE" == "/bin/bash" ]] || \
   [[ "$SCRIPT_SOURCE" == "/usr/bin/bash" ]] || [[ ! -f "$SCRIPT_SOURCE" ]]; then
    # Running from pipe — we'll clone the repo first
    RUNNING_FROM_PIPE=1
    INSTALLER_DIR=""
else
    RUNNING_FROM_PIPE=0
    INSTALLER_DIR="$(cd "$(dirname "$SCRIPT_SOURCE")" && pwd)"
fi

# ---------------------------------------------------------------------------
# Global Configuration
# ---------------------------------------------------------------------------
INSTALL_DIR="${HOME}/.termux-ai-stack"
LOG_DIR="${INSTALL_DIR}"
LOG_FILE="${LOG_DIR}/install.log"
REPO_URL="https://github.com/lekhanpro/termux-ai-stack.git"
REPO_BRANCH="main"
VERSION="0.1.0"

# Defaults (overridden by flags)
MINIMAL=0
UNINSTALL=0
VERBOSE=0
AUTO_YES=0
MODEL="phi3:mini"
API_PORT=8000

# Export for sub-modules
export INSTALL_DIR LOG_FILE

# ---------------------------------------------------------------------------
# Parse command-line arguments
# ---------------------------------------------------------------------------
while [[ $# -gt 0 ]]; do
    case "$1" in
        --minimal)    MINIMAL=1;       shift ;;
        --uninstall)  UNINSTALL=1;     shift ;;
        --verbose)    VERBOSE=1;       shift ;;
        --yes|-y)     AUTO_YES=1;      shift ;;
        --model)      MODEL="$2";      shift 2 ;;
        --model=*)    MODEL="${1#*=}";  shift ;;
        --port)       API_PORT="$2";   shift 2 ;;
        --port=*)     API_PORT="${1#*=}"; shift ;;
        --help|-h)
            cat << 'HELPEOF'
termux-ai-stack installer

Usage: install.sh [OPTIONS]

Options:
  --minimal        Install Ollama only (skip ChromaDB, notebooks, dashboard)
  --uninstall      Remove all termux-ai-stack components
  --verbose        Show debug logging
  --yes, -y        Skip confirmation prompts
  --model <name>   Ollama model to pull (default: phi3:mini)
  --port  <num>    API server port (default: 8000)
  --help,  -h      Show this help

Examples:
  # Full install
  curl -sL https://raw.githubusercontent.com/.../install.sh | bash

  # Minimal install (Ollama only)
  curl -sL https://raw.githubusercontent.com/.../install.sh | bash -s -- --minimal

  # Custom model
  bash install.sh --model llama3:8b --port 9000
HELPEOF
            exit 0
            ;;
        *)
            echo "Unknown option: $1 (use --help for usage)"
            exit 1
            ;;
    esac
done

# ---------------------------------------------------------------------------
# Bootstrap — ensure log directory exists before sourcing anything
# ---------------------------------------------------------------------------
mkdir -p "$LOG_DIR"
: > "$LOG_FILE"   # truncate / create

echo "=== termux-ai-stack installer started at $(date -Iseconds) ===" >> "$LOG_FILE"
echo "Version: ${VERSION}" >> "$LOG_FILE"
echo "Arguments: $*" >> "$LOG_FILE"
echo "MINIMAL=${MINIMAL} VERBOSE=${VERBOSE} MODEL=${MODEL} PORT=${API_PORT}" >> "$LOG_FILE"

# ---------------------------------------------------------------------------
# Source utilities — clone first if running from pipe
# ---------------------------------------------------------------------------
_bootstrap_from_pipe() {
    local clone_dir="${INSTALL_DIR}/.installer-repo"

    if [[ -d "$clone_dir/.git" ]]; then
        # Update existing clone
        (cd "$clone_dir" && git pull --quiet 2>/dev/null) || true
    else
        echo "  Downloading installer files…"
        git clone --depth 1 --branch "$REPO_BRANCH" "$REPO_URL" "$clone_dir" 2>/dev/null || {
            echo "ERROR: Failed to clone installer repository"
            echo "Check your internet connection and try again."
            exit 1
        }
    fi

    INSTALLER_DIR="${clone_dir}/installer"
}

if [[ "$RUNNING_FROM_PIPE" -eq 1 ]]; then
    _bootstrap_from_pipe
fi

# Source shared utilities
# shellcheck source=utils/colors.sh
source "${INSTALLER_DIR}/utils/colors.sh"
# shellcheck source=utils/checks.sh
source "${INSTALLER_DIR}/utils/checks.sh"

# ---------------------------------------------------------------------------
# Handle --uninstall early
# ---------------------------------------------------------------------------
if [[ "$UNINSTALL" -eq 1 ]]; then
    if [[ -f "${INSTALLER_DIR}/uninstall.sh" ]]; then
        # shellcheck source=uninstall.sh
        source "${INSTALLER_DIR}/uninstall.sh"
        do_uninstall
    else
        error "Uninstaller not found at ${INSTALLER_DIR}/uninstall.sh"
        exit 1
    fi
    exit $?
fi

# ---------------------------------------------------------------------------
# Cleanup trap — tidy up on failure
# ---------------------------------------------------------------------------
_cleanup() {
    local exit_code=$?
    if [[ $exit_code -ne 0 ]]; then
        echo "" >&2
        error "Installation failed (exit code ${exit_code})"
        error "Check the log: ${CYAN}${LOG_FILE}${RESET}"
        # Stop any temp Ollama servers we might have left
        if [[ -n "${_OLLAMA_TEMP_PID:-}" ]]; then
            kill "$_OLLAMA_TEMP_PID" 2>/dev/null
        fi
        if [[ -n "${_SPINNER_PID:-}" ]]; then
            kill "$_SPINNER_PID" 2>/dev/null
        fi
    fi
}
trap _cleanup EXIT

# ---------------------------------------------------------------------------
# Source module installers
# ---------------------------------------------------------------------------
# shellcheck source=modules/setup-ollama.sh
source "${INSTALLER_DIR}/modules/setup-ollama.sh"
# shellcheck source=modules/setup-chromadb.sh
source "${INSTALLER_DIR}/modules/setup-chromadb.sh"
# shellcheck source=modules/setup-api.sh
source "${INSTALLER_DIR}/modules/setup-api.sh"
# shellcheck source=modules/setup-dashboard.sh
source "${INSTALLER_DIR}/modules/setup-dashboard.sh"

# ===========================================================================
#  MAIN INSTALLATION FLOW
# ===========================================================================

main() {
    # --- Banner ---
    banner

    printf "  ${DIM}Version ${VERSION}${RESET}\n\n" >&2

    # --- Determine step count ---
    local total_steps=5
    if [[ "$MINIMAL" -eq 1 ]]; then
        total_steps=3
        info "Minimal mode: installing Ollama only"
    fi

    # --- Confirmation ---
    if [[ "$AUTO_YES" -ne 1 ]]; then
        info "This will install the termux-ai-stack to ${BOLD}${INSTALL_DIR}${RESET}"
        echo "" >&2
        if ! confirm "Proceed with installation?"; then
            info "Installation cancelled"
            exit 0
        fi
    fi

    echo "" >&2

    # -----------------------------------------------------------------------
    # Step 1: System Checks
    # -----------------------------------------------------------------------
    step 1 "$total_steps" "System checks"

    run_all_checks || {
        error "System requirements not met — aborting"
        warn "Use ${CYAN}--verbose${RESET} for more details, or override at your own risk"
        exit 1
    }

    # -----------------------------------------------------------------------
    # Step 2: Environment Setup (proot-distro + base packages)
    # -----------------------------------------------------------------------
    step 2 "$total_steps" "Preparing environment"

    mkdir -p "${INSTALL_DIR}/bin" \
             "${INSTALL_DIR}/services" \
             "${INSTALL_DIR}/config"

    # Install proot-distro if in Termux and not already present
    if [[ "${IS_TERMUX:-0}" -eq 1 ]]; then
        if ! command -v proot-distro &>/dev/null; then
            info "Installing proot-distro…"
            start_spinner "Installing proot-distro…"
            if pkg install -y proot-distro >>"$LOG_FILE" 2>&1; then
                stop_spinner 0 "proot-distro installed"
            else
                stop_spinner 1 "proot-distro installation failed"
                warn "Continuing without proot — some features may not work"
            fi
        else
            success "proot-distro already installed"
        fi

        # Set up Ubuntu if not present
        if ! proot-distro list 2>/dev/null | grep -q "ubuntu"; then
            info "Installing Ubuntu via proot-distro…"
            start_spinner "Setting up Ubuntu environment…"
            if proot-distro install ubuntu >>"$LOG_FILE" 2>&1; then
                stop_spinner 0 "Ubuntu environment ready"
            else
                stop_spinner 1 "Ubuntu setup failed"
                warn "Continuing with Termux native environment"
            fi
        else
            success "Ubuntu proot environment already configured"
        fi
    fi

    # Ensure essential packages are available
    local essential_pkgs=()
    command -v curl  &>/dev/null || essential_pkgs+=(curl)
    command -v git   &>/dev/null || essential_pkgs+=(git)
    command -v python3 &>/dev/null || essential_pkgs+=(python)

    if [[ ${#essential_pkgs[@]} -gt 0 ]]; then
        info "Installing missing packages: ${essential_pkgs[*]}"
        if [[ "${IS_TERMUX:-0}" -eq 1 ]]; then
            pkg install -y "${essential_pkgs[@]}" >>"$LOG_FILE" 2>&1 || true
        elif command -v apt-get &>/dev/null; then
            sudo apt-get install -y "${essential_pkgs[@]}" >>"$LOG_FILE" 2>&1 || true
        fi
    fi

    success "Environment ready"

    progress_bar 2 "$total_steps"

    # -----------------------------------------------------------------------
    # Step 3: Install Ollama
    # -----------------------------------------------------------------------
    step 3 "$total_steps" "Installing Ollama"

    setup_ollama --model "$MODEL" || {
        error "Ollama installation failed"
        exit 1
    }

    progress_bar 3 "$total_steps"

    # -----------------------------------------------------------------------
    # Steps 4–5: Full install only
    # -----------------------------------------------------------------------
    if [[ "$MINIMAL" -eq 0 ]]; then

        # Step 4: ChromaDB + API
        step 4 "$total_steps" "Installing ChromaDB & API server"

        setup_chromadb || {
            warn "ChromaDB installation failed — continuing"
        }

        setup_api --port "$API_PORT" || {
            warn "API server installation failed — continuing"
        }

        progress_bar 4 "$total_steps"

        # Step 5: Dashboard
        step 5 "$total_steps" "Installing TUI dashboard"

        setup_dashboard || {
            warn "Dashboard installation failed — continuing"
        }

        progress_bar 5 "$total_steps"
    fi

    # -----------------------------------------------------------------------
    # Create master start/stop/status scripts
    # -----------------------------------------------------------------------
    _create_master_scripts

    # -----------------------------------------------------------------------
    # Record installation metadata
    # -----------------------------------------------------------------------
    cat > "${INSTALL_DIR}/config/install-meta.json" << METAEOF
{
  "version": "${VERSION}",
  "installed_at": "$(date -Iseconds)",
  "arch": "${ARCH:-unknown}",
  "minimal": ${MINIMAL},
  "model": "${MODEL}",
  "api_port": ${API_PORT},
  "installer_source": "${RUNNING_FROM_PIPE:+pipe}${RUNNING_FROM_PIPE:+local}"
}
METAEOF

    # -----------------------------------------------------------------------
    # Summary
    # -----------------------------------------------------------------------
    _print_summary
}

# ---------------------------------------------------------------------------
# Master service scripts (start-all, stop-all, status-all)
# ---------------------------------------------------------------------------
_create_master_scripts() {
    local services_dir="${INSTALL_DIR}/services"

    # --- start-all.sh ---
    cat > "${services_dir}/start-all.sh" << 'SAEOF'
#!/usr/bin/env bash
# Start all termux-ai-stack services
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

echo "Starting termux-ai-stack services…"

for service_dir in "$SCRIPT_DIR"/*/; do
    if [[ -f "${service_dir}start.sh" ]]; then
        service_name=$(basename "$service_dir")
        echo "  Starting ${service_name}…"
        bash "${service_dir}start.sh"
    fi
done

echo "All services started."
SAEOF
    chmod +x "${services_dir}/start-all.sh"

    # --- stop-all.sh ---
    cat > "${services_dir}/stop-all.sh" << 'SOEOF'
#!/usr/bin/env bash
# Stop all termux-ai-stack services
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

echo "Stopping termux-ai-stack services…"

for service_dir in "$SCRIPT_DIR"/*/; do
    if [[ -f "${service_dir}stop.sh" ]]; then
        service_name=$(basename "$service_dir")
        echo "  Stopping ${service_name}…"
        bash "${service_dir}stop.sh"
    fi
done

echo "All services stopped."
SOEOF
    chmod +x "${services_dir}/stop-all.sh"

    # --- status-all.sh ---
    cat > "${services_dir}/status-all.sh" << 'STEOF'
#!/usr/bin/env bash
# Show status of all termux-ai-stack services
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

echo "termux-ai-stack service status:"
echo "────────────────────────────────"

for service_dir in "$SCRIPT_DIR"/*/; do
    if [[ -f "${service_dir}status.sh" ]]; then
        service_name=$(basename "$service_dir")
        printf "  %-14s " "${service_name}:"
        bash "${service_dir}status.sh" 2>/dev/null || true
    fi
done
STEOF
    chmod +x "${services_dir}/status-all.sh"

    debug "Master service scripts created"
}

# ---------------------------------------------------------------------------
# Print installation summary
# ---------------------------------------------------------------------------
_print_summary() {
    echo "" >&2
    hr
    printf "\n" >&2
    success "${BOLD}Installation complete!${RESET}"
    printf "\n" >&2

    printf "  ${BOLD}${UNDERLINE}Installed Components${RESET}\n\n" >&2

    kv "Ollama"       "✔ Installed (model: ${MODEL})"
    if [[ "$MINIMAL" -eq 0 ]]; then
        kv "ChromaDB"     "✔ Installed (port: 8100)"
        kv "API Server"   "✔ Installed (port: ${API_PORT})"
        kv "Dashboard"    "✔ Installed"
    else
        kv "ChromaDB"     "— Skipped (minimal mode)"
        kv "API Server"   "— Skipped (minimal mode)"
        kv "Dashboard"    "— Skipped (minimal mode)"
    fi

    printf "\n" >&2
    printf "  ${BOLD}${UNDERLINE}Quick Start${RESET}\n\n" >&2

    kv "Start all:"    "${INSTALL_DIR}/services/start-all.sh"
    kv "Stop all:"     "${INSTALL_DIR}/services/stop-all.sh"
    kv "Dashboard:"    "ai-dashboard"
    kv "Chat:"         "ollama run ${MODEL}"

    printf "\n" >&2
    printf "  ${BOLD}${UNDERLINE}Add to your shell${RESET}\n\n" >&2
    printf "  ${CYAN}source \"%s/aliases.sh\"${RESET}\n" "$INSTALL_DIR" >&2

    printf "\n" >&2
    info "Install log: ${CYAN}${LOG_FILE}${RESET}"
    printf "\n" >&2
    hr
    printf "\n" >&2
    printf "  ${BOLD}${GREEN}Happy hacking! 🚀${RESET}\n\n" >&2
}

# ===========================================================================
#  Run
# ===========================================================================
main "$@"
