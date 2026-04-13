#!/data/data/com.termux/files/usr/bin/bash
# shellcheck shell=bash
# =============================================================================
# termux-ai-stack — Uninstaller
# =============================================================================
# Cleanly removes all components installed by the termux-ai-stack installer.
# Can be run standalone or sourced by the main installer (via --uninstall).
#
# Usage:
#   bash uninstall.sh [--yes] [--keep-models] [--remove-proot]
#
# =============================================================================

set -euo pipefail

# ---------------------------------------------------------------------------
# Resolve paths & source utilities
# ---------------------------------------------------------------------------
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
INSTALL_DIR="${HOME}/.termux-ai-stack"

# Source colors if available (may already be loaded if called from install.sh)
if [[ -z "${_COLORS_SH_LOADED:-}" ]]; then
    if [[ -f "${SCRIPT_DIR}/utils/colors.sh" ]]; then
        source "${SCRIPT_DIR}/utils/colors.sh"
    else
        # Minimal fallback if utilities aren't available
        info()    { echo "[INFO]  $*"; }
        success() { echo "[ OK ]  $*"; }
        warn()    { echo "[WARN]  $*"; }
        error()   { echo "[ERR]   $*"; }
        hr()      { echo "────────────────────────────────────────────────────────────"; }
        confirm() { printf "%s [y/N] " "$1"; read -r a; [[ "$a" =~ ^[Yy]$ ]]; }
        kv()      { printf "  %-20s %s\n" "$1" "$2"; }
        BOLD="" RESET="" CYAN="" GREEN="" RED="" YELLOW=""
    fi
fi

# ---------------------------------------------------------------------------
# Flags
# ---------------------------------------------------------------------------
UNINSTALL_YES=0
KEEP_MODELS=0
REMOVE_PROOT=0

# Parse args only when run standalone (not when sourced)
if [[ "${BASH_SOURCE[0]:-$0}" == "$0" ]]; then
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --yes|-y)         UNINSTALL_YES=1;  shift ;;
            --keep-models)    KEEP_MODELS=1;    shift ;;
            --remove-proot)   REMOVE_PROOT=1;   shift ;;
            --help|-h)
                cat << 'EOF'
termux-ai-stack uninstaller

Usage: uninstall.sh [OPTIONS]

Options:
  --yes, -y        Skip confirmation prompts
  --keep-models    Keep downloaded Ollama models
  --remove-proot   Also remove the proot-distro Ubuntu environment
  --help, -h       Show this help
EOF
                exit 0
                ;;
            *) shift ;;
        esac
    done
fi

# ---------------------------------------------------------------------------
# Stop running services
# ---------------------------------------------------------------------------
_stop_all_services() {
    info "Stopping running services…"

    local services_dir="${INSTALL_DIR}/services"

    if [[ -d "$services_dir" ]]; then
        for service_dir in "$services_dir"/*/; do
            [[ -d "$service_dir" ]] || continue
            local name
            name=$(basename "$service_dir")

            # Check for PID files and stop processes
            for pid_file in "${service_dir}"*.pid; do
                [[ -f "$pid_file" ]] || continue
                local pid
                pid=$(cat "$pid_file" 2>/dev/null)
                if [[ -n "$pid" ]] && kill -0 "$pid" 2>/dev/null; then
                    kill "$pid" 2>/dev/null
                    success "Stopped ${name} (PID ${pid})"
                fi
                rm -f "$pid_file"
            done
        done
    fi
}

# ---------------------------------------------------------------------------
# Remove components
# ---------------------------------------------------------------------------
_remove_ollama() {
    info "Removing Ollama…"

    local ollama_dir="${INSTALL_DIR}/ollama"
    if [[ -d "$ollama_dir" ]]; then
        if [[ "$KEEP_MODELS" -eq 1 ]]; then
            # Remove everything except models
            find "$ollama_dir" -mindepth 1 -maxdepth 1 ! -name "models" -exec rm -rf {} +
            success "Ollama removed (models kept)"
        else
            rm -rf "$ollama_dir"
            success "Ollama removed (including models)"
        fi
    else
        info "Ollama directory not found — skipping"
    fi
}

_remove_chromadb() {
    info "Removing ChromaDB…"

    local chromadb_dir="${INSTALL_DIR}/chromadb"
    if [[ -d "$chromadb_dir" ]]; then
        rm -rf "$chromadb_dir"
        success "ChromaDB removed"
    else
        info "ChromaDB directory not found — skipping"
    fi
}

_remove_api() {
    info "Removing API server…"

    local api_dir="${INSTALL_DIR}/api"
    if [[ -d "$api_dir" ]]; then
        rm -rf "$api_dir"
        success "API server removed"
    else
        info "API directory not found — skipping"
    fi
}

_remove_dashboard() {
    info "Removing dashboard…"

    local dashboard_dir="${INSTALL_DIR}/dashboard"
    if [[ -d "$dashboard_dir" ]]; then
        rm -rf "$dashboard_dir"
        success "Dashboard removed"
    else
        info "Dashboard directory not found — skipping"
    fi
}

_remove_services() {
    info "Removing service scripts…"

    local services_dir="${INSTALL_DIR}/services"
    if [[ -d "$services_dir" ]]; then
        rm -rf "$services_dir"
        success "Service scripts removed"
    fi
}

_remove_bin() {
    info "Removing bin directory…"

    local bin_dir="${INSTALL_DIR}/bin"
    if [[ -d "$bin_dir" ]]; then
        rm -rf "$bin_dir"
        success "Bin directory removed"
    fi
}

_remove_config() {
    info "Removing configuration…"

    local config_dir="${INSTALL_DIR}/config"
    if [[ -d "$config_dir" ]]; then
        rm -rf "$config_dir"
        success "Configuration removed"
    fi
}

_remove_shell_integration() {
    info "Removing shell integration…"

    local rc_files=("$HOME/.bashrc" "$HOME/.zshrc")

    for rc in "${rc_files[@]}"; do
        if [[ -f "$rc" ]] && grep -qF "termux-ai-stack" "$rc" 2>/dev/null; then
            # Remove lines mentioning termux-ai-stack
            sed -i '/termux-ai-stack/d' "$rc" 2>/dev/null || \
            sed -i '' '/termux-ai-stack/d' "$rc" 2>/dev/null || true
            success "Cleaned ${rc}"
        fi
    done

    rm -f "${INSTALL_DIR}/aliases.sh"
}

_remove_proot_env() {
    if [[ "$REMOVE_PROOT" -eq 0 ]]; then
        return 0
    fi

    if command -v proot-distro &>/dev/null; then
        warn "This will remove the Ubuntu proot-distro environment"
        if [[ "$UNINSTALL_YES" -eq 1 ]] || confirm "Remove Ubuntu proot environment?"; then
            proot-distro remove ubuntu 2>/dev/null || true
            success "Ubuntu proot environment removed"
        else
            info "Keeping Ubuntu proot environment"
        fi
    fi
}

_remove_installer_cache() {
    local cache_dir="${INSTALL_DIR}/.installer-repo"
    if [[ -d "$cache_dir" ]]; then
        rm -rf "$cache_dir"
        debug "Installer cache removed"
    fi
}

# ---------------------------------------------------------------------------
# Final cleanup — remove the install directory if empty
# ---------------------------------------------------------------------------
_final_cleanup() {
    # Remove log file
    rm -f "${INSTALL_DIR}/install.log"

    # Remove the install dir if it's empty (or nearly empty)
    if [[ -d "$INSTALL_DIR" ]]; then
        local remaining
        remaining=$(find "$INSTALL_DIR" -type f 2>/dev/null | wc -l)
        if [[ "$remaining" -eq 0 ]]; then
            rm -rf "$INSTALL_DIR"
            success "Install directory removed"
        else
            info "${remaining} file(s) remain in ${INSTALL_DIR}"
        fi
    fi
}

# ===========================================================================
#  Main uninstall function
# ===========================================================================
do_uninstall() {
    echo "" >&2
    printf "  ${RED}${BOLD}termux-ai-stack — Uninstaller${RESET}\n\n" >&2

    if [[ ! -d "$INSTALL_DIR" ]]; then
        info "Nothing to uninstall — ${INSTALL_DIR} does not exist"
        return 0
    fi

    # Show what will be removed
    info "The following will be removed:"
    echo "" >&2
    kv "Install dir:"  "$INSTALL_DIR"
    kv "Components:"   "Ollama, ChromaDB, API, Dashboard"
    kv "Services:"     "All service scripts and PID files"
    kv "Shell config:" "Aliases in .bashrc / .zshrc"

    if [[ "$KEEP_MODELS" -eq 1 ]]; then
        kv "Models:"   "KEPT (--keep-models)"
    fi
    if [[ "$REMOVE_PROOT" -eq 1 ]]; then
        kv "proot:"    "Will be REMOVED (--remove-proot)"
    fi

    echo "" >&2

    if [[ "$UNINSTALL_YES" -ne 1 ]]; then
        if ! confirm "Are you sure you want to uninstall?"; then
            info "Uninstall cancelled"
            return 0
        fi
    fi

    echo "" >&2
    hr

    _stop_all_services
    _remove_ollama
    _remove_chromadb
    _remove_api
    _remove_dashboard
    _remove_services
    _remove_bin
    _remove_config
    _remove_shell_integration
    _remove_proot_env
    _remove_installer_cache
    _final_cleanup

    hr
    echo "" >&2
    success "${BOLD}Uninstall complete${RESET}"
    info "Thank you for using termux-ai-stack!"
    echo "" >&2

    return 0
}

# ---------------------------------------------------------------------------
# Run if executed directly (not sourced)
# ---------------------------------------------------------------------------
if [[ "${BASH_SOURCE[0]:-$0}" == "$0" ]]; then
    do_uninstall
fi
