#!/usr/bin/env bash
# =============================================================================
# termux-ai-stack — Uninstaller
# =============================================================================
# Stops the services and removes what the installer created.
#
# Usage:
#   bash uninstall.sh [--yes] [--keep-models] [--keep-config] [--remove-proot]
# =============================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
INSTALL_DIR="${HOME}/.termux-ai-stack"
export STACK_DIR="$INSTALL_DIR"
export LOG_FILE="" # the log is about to be deleted

# shellcheck source=utils/colors.sh
source "${SCRIPT_DIR}/utils/colors.sh"
# shellcheck source=utils/env.sh
source "${SCRIPT_DIR}/utils/env.sh"

usage() {
    cat << 'EOF'
termux-ai-stack uninstaller

Usage: uninstall.sh [OPTIONS]

Options:
  --yes, -y        Skip confirmation prompts
  --keep-models    Keep downloaded Ollama models
  --keep-config    Keep the settings (config.json)
  --remove-proot   Also remove the proot-distro Ubuntu container
  --help, -h       Show this help
EOF
}

stop_services() {
    local service
    for service in api chromadb ollama; do
        info "$(bash "${SCRIPT_DIR}/service.sh" stop "$service" 2>&1)"
    done
    # Version 1.0
    if [[ -f "${INSTALL_DIR}/services/stop-all.sh" ]]; then
        bash "${INSTALL_DIR}/services/stop-all.sh" &>/dev/null || true
    fi
}

remove_ollama_package() {
    # Only if the installer added it
    [[ -f "${INSTALL_DIR}/config/ollama-from-pkg" ]] && is_termux || return 0
    if pkg uninstall -y ollama &>/dev/null </dev/null; then
        success "Ollama package removed"
    else
        warn "Could not remove the ollama package. Run: ${CYAN}pkg uninstall ollama${RESET}"
    fi
}

remove_commands() {
    local name link
    for name in termux-ai-stack ai-dashboard; do
        link="${PREFIX:-/nonexistent}/bin/${name}"
        if [[ -L "$link" && "$(readlink "$link")" == "${INSTALL_DIR}/bin/${name}" ]]; then
            rm -f "$link"
        fi
    done
}

remove_shell_integration() {
    local rc content
    for rc in "$HOME/.bashrc" "$HOME/.zshrc"; do
        if [[ -f "$rc" ]] && grep -qF "${INSTALL_DIR}/aliases.sh" "$rc"; then
            # Only our two lines. Write into the file, which may be a symlink.
            content="$(grep -vxF -e '# termux-ai-stack' -e "source \"${INSTALL_DIR}/aliases.sh\"" "$rc" || true)"
            printf '%s\n' "$content" > "$rc"
            success "Cleaned ${rc}"
        fi
    done
}

remove_files() {
    local entry
    for entry in "$INSTALL_DIR"/* "$INSTALL_DIR"/.[!.]*; do
        [[ -e "$entry" || -L "$entry" ]] || continue
        case "$(basename "$entry")" in
            config.json)
                (( KEEP_CONFIG )) || rm -f "$entry" ;;
            ollama)
                if (( KEEP_MODELS )); then
                    find "$entry" -mindepth 1 -maxdepth 1 ! -name models -exec rm -rf {} +
                else
                    rm -rf "$entry"
                fi ;;
            *)
                rm -rf "$entry" ;;
        esac
    done

    if rmdir "$INSTALL_DIR" 2>/dev/null; then
        success "Removed ${INSTALL_DIR}"
    else
        success "Removed everything else from ${INSTALL_DIR}"
    fi
}

remove_container() {
    (( REMOVE_PROOT )) && command -v proot-distro &>/dev/null || return 0
    if (( AUTO_YES )) || confirm "Remove the Ubuntu container with all files in it?"; then
        if proot-distro remove "$UBUNTU_CONTAINER" &>/dev/null </dev/null; then
            success "Ubuntu container removed"
        else
            warn "Could not remove the Ubuntu container"
        fi
    fi
}

main() {
    AUTO_YES=0
    KEEP_MODELS=0
    KEEP_CONFIG=0
    REMOVE_PROOT=0
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --yes|-y)       AUTO_YES=1 ;;
            --keep-models)  KEEP_MODELS=1 ;;
            --keep-config)  KEEP_CONFIG=1 ;;
            --remove-proot) REMOVE_PROOT=1 ;;
            --help|-h)      usage; exit 0 ;;
            *)              error "Unknown option: $1 (use --help for usage)"; exit 1 ;;
        esac
        shift
    done

    printf "\n  ${RED}${BOLD}termux-ai-stack — Uninstaller${RESET}\n\n" >&2

    if [[ ! -d "$INSTALL_DIR" ]]; then
        info "Nothing to uninstall: ${INSTALL_DIR} does not exist"
        exit 0
    fi

    local models="removed" config="removed"
    (( ! KEEP_MODELS )) || models="kept"
    (( ! KEEP_CONFIG )) || config="kept"
    kv "Directory:"      "$INSTALL_DIR"
    kv "ChromaDB data:"  "removed"
    kv "Ollama models:"  "$models"
    kv "Settings:"       "$config"
    echo "" >&2

    if (( ! AUTO_YES )) && ! confirm "Uninstall termux-ai-stack?"; then
        info "Uninstall cancelled"
        exit 0
    fi

    stop_services
    remove_ollama_package
    remove_commands
    remove_shell_integration
    remove_files
    remove_container

    success "${BOLD}Uninstall complete${RESET}"
    info "Thank you for using termux-ai-stack!"
}

# This file may be inside the directory that it deletes, so exit right after
# main instead of reading on.
main "$@"; exit
