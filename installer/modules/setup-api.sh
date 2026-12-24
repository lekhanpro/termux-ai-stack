#!/usr/bin/env bash
# =============================================================================
# termux-ai-stack — Python Services Installer Module (API server, ChromaDB)
# =============================================================================
# Creates one virtual environment for the FastAPI server and ChromaDB. On
# Termux it lives in the Ubuntu container of proot-distro (see utils/env.sh).
#
# Globals expected:
#   INSTALL_DIR, INSTALLER_DIR, LOG_FILE
#
# Usage:
#   source modules/setup-api.sh
#   setup_api <with-chromadb: 1|0>
# =============================================================================

[[ -n "${_SETUP_API_LOADED:-}" ]] && return 0
_SETUP_API_LOADED=1

_ensure_ubuntu() {
    is_termux || return 0

    if ! command -v proot-distro &>/dev/null; then
        start_spinner "Installing proot-distro…"
        if ! pkg install -y proot-distro >>"$LOG_FILE" 2>&1 </dev/null; then
            stop_spinner 1 "" "proot-distro installation failed"
            return 1
        fi
        stop_spinner 0 "proot-distro installed"
    fi

    # `proot-distro list` also names distributions that are not installed
    # (before version 5), so try to use the container instead.
    if ! py_env true >>"$LOG_FILE" 2>&1 </dev/null; then
        start_spinner "Downloading Ubuntu…"
        if ! proot-distro install "$UBUNTU_CONTAINER" >>"$LOG_FILE" 2>&1 </dev/null; then
            stop_spinner 1 "" "Ubuntu installation failed"
            return 1
        fi
        stop_spinner 0 "Ubuntu installed"
    fi

    if ! py_env python3 -c "import ensurepip, venv" >>"$LOG_FILE" 2>&1 </dev/null; then
        start_spinner "Installing Python in Ubuntu…"
        if ! { py_env apt-get update &&
               py_env env DEBIAN_FRONTEND=noninteractive \
                   apt-get install -y python3 python3-venv ca-certificates
             } >>"$LOG_FILE" 2>&1 </dev/null; then
            stop_spinner 1 "" "Python installation failed"
            return 1
        fi
        stop_spinner 0 "Python installed"
    fi
}

_check_python() {
    if py_env python3 -c "import sys, ensurepip, venv; sys.exit(sys.version_info < (3, 11))" \
        >>"$LOG_FILE" 2>&1 </dev/null; then
        return 0
    fi
    error "Python 3.11 or newer with the venv module is required"
    if is_termux; then
        info "Your Ubuntu container is too old. ${CYAN}proot-distro reset ubuntu${RESET} replaces it (and deletes its files)"
    fi
    return 1
}

setup_api() {
    local with_chromadb="${1:-1}"
    local venv="${INSTALL_DIR}/venv"
    local requirements="${INSTALL_DIR}/config/requirements.txt"

    _ensure_ubuntu || return 1
    _check_python  || return 1

    if (( with_chromadb )); then
        cp "${INSTALLER_DIR}/../src/api/requirements.txt" "$requirements"
    else
        grep -v '^chromadb' "${INSTALLER_DIR}/../src/api/requirements.txt" > "$requirements"
    fi

    start_spinner "Installing Python packages (this may take a few minutes)…"
    if { [[ -f "${venv}/bin/pip" ]] || py_env python3 -m venv "$venv"; } >>"$LOG_FILE" 2>&1 </dev/null &&
        py_env "${venv}/bin/python" -m pip install --no-cache-dir -r "$requirements" \
            >>"$LOG_FILE" 2>&1 </dev/null; then
        stop_spinner 0 "Python packages installed"
    else
        stop_spinner 1 "" "Failed to install Python packages"
        return 1
    fi

    local modules="fastapi, uvicorn"
    (( with_chromadb )) && modules+=", chromadb"
    if ! py_env "${venv}/bin/python" -c "import ${modules}" >>"$LOG_FILE" 2>&1 </dev/null; then
        error "The installed Python packages do not load"
        return 1
    fi
    return 0
}
