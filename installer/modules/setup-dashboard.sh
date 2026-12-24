#!/usr/bin/env bash
# =============================================================================
# termux-ai-stack — CLI & Dashboard Installer Module
# =============================================================================
# Installs the Node.js dependencies of the CLI (which contains the dashboard)
# and makes the `termux-ai-stack` and `ai-dashboard` commands available.
#
# Globals expected:
#   INSTALL_DIR, INSTALLER_DIR, LOG_FILE
#
# Usage:
#   source modules/setup-dashboard.sh
#   setup_dashboard
# =============================================================================

[[ -n "${_SETUP_DASHBOARD_LOADED:-}" ]] && return 0
_SETUP_DASHBOARD_LOADED=1

NODE_MIN_MAJOR=22

_check_node() {
    if ! command -v node &>/dev/null && is_termux; then
        start_spinner "Installing Node.js…"
        if pkg install -y nodejs-lts >>"$LOG_FILE" 2>&1 </dev/null; then
            stop_spinner 0 "Node.js installed"
        else
            stop_spinner 1 "" "Failed to install Node.js"
            return 1
        fi
    fi

    local version
    version=$(node --version 2>/dev/null) || {
        error "Node.js ${NODE_MIN_MAJOR} or newer is required"
        return 1
    }
    local major="${version#v}"
    major="${major%%.*}"
    if (( major < NODE_MIN_MAJOR )); then
        error "Node.js ${version} found, ${NODE_MIN_MAJOR} or newer is required"
        return 1
    fi
}

_install_node_deps() {
    local app_dir="${INSTALL_DIR}/app"
    # Packages downloaded with npx come without the lockfile
    local npm_command="install"
    [[ -f "${app_dir}/package-lock.json" ]] && npm_command="ci"

    start_spinner "Installing CLI dependencies…"
    if (cd "$app_dir" && npm "$npm_command" --omit=dev --no-audit --no-fund) \
        >>"$LOG_FILE" 2>&1 </dev/null; then
        stop_spinner 0 "CLI dependencies installed"
    else
        stop_spinner 1 "" "npm ${npm_command} failed"
        return 1
    fi
}

_create_commands() {
    local bin_dir="${INSTALL_DIR}/bin"
    local bash_path
    bash_path="$(command -v bash)" # Termux has no /usr/bin/env
    mkdir -p "$bin_dir"

    cat > "${bin_dir}/termux-ai-stack" << CMDEOF
#!${bash_path}
exec node "${INSTALL_DIR}/app/src/cli.js" "\$@"
CMDEOF
    cat > "${bin_dir}/ai-dashboard" << CMDEOF
#!${bash_path}
exec node "${INSTALL_DIR}/app/src/cli.js" dashboard
CMDEOF
    chmod +x "${bin_dir}/termux-ai-stack" "${bin_dir}/ai-dashboard"

    # $PREFIX/bin is on the PATH in every Termux session, so the commands work
    # right away. Never replace a file that is not one of our links.
    if is_termux && [[ -n "${PREFIX:-}" ]]; then
        local name
        for name in termux-ai-stack ai-dashboard; do
            if [[ -L "${PREFIX}/bin/${name}" || ! -e "${PREFIX}/bin/${name}" ]]; then
                ln -sf "${bin_dir}/${name}" "${PREFIX}/bin/${name}"
            fi
        done
    fi
}

_setup_shell() {
    local shell_file="${INSTALL_DIR}/aliases.sh"

    cat > "$shell_file" << ALIASEOF
# termux-ai-stack shell integration, sourced from .bashrc / .zshrc
export PATH="${INSTALL_DIR}/bin:\$PATH"

alias ai-start="termux-ai-stack start"
alias ai-stop="termux-ai-stack stop"
alias ai-status="termux-ai-stack status"
alias ai-dash="ai-dashboard"
ai-chat() {
    curl -s "http://127.0.0.1:\$(termux-ai-stack config get apiPort)/v1/chat" \\
        -H "X-API-Key: \$(termux-ai-stack config get apiKey)" \\
        -H 'Content-Type: application/json' -d "\$1"
}

# termux-ai-stack config set autostart true
if grep -q '"autostart": true' "${INSTALL_DIR}/config.json" 2>/dev/null; then
    (termux-ai-stack start >/dev/null 2>&1 &)
fi
ALIASEOF

    # A new Termux installation has no .bashrc yet
    is_termux && touch "$HOME/.bashrc"

    local rc
    for rc in "$HOME/.bashrc" "$HOME/.zshrc"; do
        if [[ -f "$rc" ]] && ! grep -qF "$shell_file" "$rc"; then
            printf '\n# termux-ai-stack\nsource "%s"\n' "$shell_file" >> "$rc"
            debug "Shell integration added to ${rc}"
        fi
    done
}

setup_dashboard() {
    _check_node        || return 1
    _install_node_deps || return 1
    _create_commands
    _setup_shell
    success "Commands installed: ${BOLD}termux-ai-stack${RESET}, ${BOLD}ai-dashboard${RESET}"
}
