#!/usr/bin/env bash
# =============================================================================
# termux-ai-stack — Ollama Installer Module
# =============================================================================
# Installs Ollama and pulls the models. On Termux it comes from the Termux
# package repository: the binaries on ollama.com need glibc and do not run on
# Android.
#
# Globals expected:
#   INSTALL_DIR, LOG_FILE (the CLI must be installed already)
#
# Usage:
#   source modules/setup-ollama.sh
#   setup_ollama <model>...
# =============================================================================

[[ -n "${_SETUP_OLLAMA_LOADED:-}" ]] && return 0
_SETUP_OLLAMA_LOADED=1

# ---------------------------------------------------------------------------
# Pick a model the device can hold in memory
# ---------------------------------------------------------------------------
# Limits are a little below the advertised size, because Android reports less
# RAM than is on the box (a "4 GB" phone shows about 3.6 GB).
default_model_for_ram() {
    local ram_mb="${1:-0}"
    if   (( ram_mb >= 5000 )); then echo "phi3:mini"
    elif (( ram_mb >= 3300 )); then echo "llama3.2:1b"
    else                            echo "tinyllama:1.1b"
    fi
}

_install_ollama_binary() {
    if command -v ollama &>/dev/null; then
        success "Ollama already installed"
        return 0
    fi

    if ! is_termux; then
        error "Ollama is not installed"
        info "Install it from ${CYAN}https://ollama.com/download${RESET} and run this installer again"
        return 1
    fi

    if [[ "${ARCH:-}" != "aarch64" && "${ARCH:-}" != "x86_64" ]]; then
        error "Termux provides Ollama only for 64-bit devices (this one: ${ARCH:-unknown})"
        return 1
    fi

    start_spinner "Installing the ollama package…"
    if pkg install -y ollama >>"$LOG_FILE" 2>&1 </dev/null; then
        stop_spinner 0 "Ollama installed"
        # Tells the uninstaller that the package is ours to remove
        touch "${INSTALL_DIR}/config/ollama-from-pkg"
    else
        stop_spinner 1 "" "Failed to install the ollama package"
        return 1
    fi
}

# ---------------------------------------------------------------------------
# Pull models through a server that is stopped again afterwards
# ---------------------------------------------------------------------------
_pull_models() {
    local cli="${INSTALL_DIR}/bin/termux-ai-stack"
    local failed=0 model

    if ! "$cli" start --only ollama >>"$LOG_FILE" 2>&1 </dev/null; then
        error "The Ollama server did not start. See ${INSTALL_DIR}/logs/ollama.log"
        return 1
    fi

    for model in "$@"; do
        start_spinner "Pulling ${model} (this may take several minutes)…"
        if "$cli" models pull "$model" >>"$LOG_FILE" 2>&1 </dev/null; then
            stop_spinner 0 "Model ${BOLD}${model}${RESET} ready"
        else
            stop_spinner 1 "" "Failed to pull ${model}"
            info "Try again later with: ${CYAN}termux-ai-stack models pull ${model}${RESET}"
            failed=1
        fi
    done

    # Leaves a server alone that was not started by us
    "$cli" stop --only ollama >>"$LOG_FILE" 2>&1 </dev/null || true
    return "$failed"
}

setup_ollama() {
    _install_ollama_binary && _pull_models "$@"
}
