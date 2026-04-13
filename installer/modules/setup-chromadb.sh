#!/data/data/com.termux/files/usr/bin/bash
# shellcheck shell=bash
# =============================================================================
# termux-ai-stack — ChromaDB Installer Module
# =============================================================================
# Creates a Python virtual environment, installs ChromaDB with sensible
# defaults for low-memory Android devices, and sets up service scripts.
#
# Globals expected:
#   INSTALL_DIR   — base install path (~/.termux-ai-stack)
#   LOG_FILE      — path to the install log
#
# Usage:
#   source modules/setup-chromadb.sh
#   setup_chromadb
# =============================================================================

[[ -n "${_SETUP_CHROMADB_LOADED:-}" ]] && return 0
_SETUP_CHROMADB_LOADED=1

# ---------------------------------------------------------------------------
# Constants
# ---------------------------------------------------------------------------
CHROMADB_DIR="${INSTALL_DIR:-$HOME/.termux-ai-stack}/chromadb"
CHROMADB_VENV="${CHROMADB_DIR}/venv"
CHROMADB_DATA="${CHROMADB_DIR}/data"
CHROMADB_SERVICE="${INSTALL_DIR:-$HOME/.termux-ai-stack}/services/chromadb"
CHROMADB_HOST="${CHROMADB_HOST:-127.0.0.1}"
CHROMADB_PORT="${CHROMADB_PORT:-8100}"

# ---------------------------------------------------------------------------
# Locate a usable Python 3 interpreter
# ---------------------------------------------------------------------------
_find_python() {
    local candidates=(python3 python3.12 python3.11 python3.10 python)

    for cmd in "${candidates[@]}"; do
        if command -v "$cmd" &>/dev/null; then
            local version
            version=$("$cmd" --version 2>&1 | awk '{print $2}')
            local major minor
            major=$(echo "$version" | cut -d. -f1)
            minor=$(echo "$version" | cut -d. -f2)

            if [[ "$major" -ge 3 ]] && [[ "$minor" -ge 9 ]]; then
                echo "$cmd"
                return 0
            fi
        fi
    done

    error "Python >= 3.9 is required but not found"
    info "Install with: ${CYAN}pkg install python${RESET}"
    return 1
}

# ---------------------------------------------------------------------------
# Create virtual environment
# ---------------------------------------------------------------------------
_create_venv() {
    local python_cmd="$1"

    if [[ -d "$CHROMADB_VENV" ]] && [[ -f "${CHROMADB_VENV}/bin/activate" ]]; then
        info "Virtual environment already exists — reusing"
        return 0
    fi

    info "Creating Python virtual environment…"
    mkdir -p "$CHROMADB_DIR"

    if "$python_cmd" -m venv "$CHROMADB_VENV" >>"${LOG_FILE:-/dev/null}" 2>&1; then
        success "Virtual environment created"
    else
        error "Failed to create virtual environment"
        info "Try: ${CYAN}pip install virtualenv${RESET} and re-run"
        return 1
    fi

    # Upgrade pip inside the venv
    "${CHROMADB_VENV}/bin/pip" install --upgrade pip --quiet >>"${LOG_FILE:-/dev/null}" 2>&1
    return 0
}

# ---------------------------------------------------------------------------
# Install ChromaDB
# ---------------------------------------------------------------------------
_install_chromadb() {
    info "Installing ChromaDB (this may take a few minutes)…"
    start_spinner "Installing ChromaDB via pip…"

    if "${CHROMADB_VENV}/bin/pip" install \
        chromadb \
        --quiet \
        >>"${LOG_FILE:-/dev/null}" 2>&1; then
        stop_spinner 0 "ChromaDB installed"
    else
        stop_spinner 1 "ChromaDB installation failed"
        error "Check ${LOG_FILE} for details"
        return 1
    fi

    # Verify import
    if "${CHROMADB_VENV}/bin/python" -c "import chromadb; print(chromadb.__version__)" &>/dev/null; then
        local version
        version=$("${CHROMADB_VENV}/bin/python" -c "import chromadb; print(chromadb.__version__)" 2>/dev/null)
        success "ChromaDB version: ${BOLD}${version}${RESET}"
    else
        error "ChromaDB import verification failed"
        return 1
    fi

    return 0
}

# ---------------------------------------------------------------------------
# Write configuration for low-memory devices
# ---------------------------------------------------------------------------
_configure_chromadb() {
    mkdir -p "$CHROMADB_DATA"

    # Configuration file for the ChromaDB server
    cat > "${CHROMADB_DIR}/config.yaml" << CONFEOF
# ChromaDB Configuration — optimized for Termux / low-memory devices
# See: https://docs.trychroma.com/reference/configuration

chroma_server_host: "${CHROMADB_HOST}"
chroma_server_http_port: ${CHROMADB_PORT}

# Persist data to disk instead of in-memory
persist_directory: "${CHROMADB_DATA}"
is_persistent: true

# Low-memory optimizations
chroma_server_thread_pool_size: 2
chroma_server_prefork_num_workers: 1

# Disable telemetry in Termux
anonymized_telemetry: false
CONFEOF

    success "Configuration written to ${CHROMADB_DIR}/config.yaml"
}

# ---------------------------------------------------------------------------
# Create service scripts
# ---------------------------------------------------------------------------
_create_chromadb_service() {
    mkdir -p "$CHROMADB_SERVICE"

    # --- Start script ---
    cat > "${CHROMADB_SERVICE}/start.sh" << STARTEOF
#!/usr/bin/env bash
# Start ChromaDB as a background server
SCRIPT_DIR="\$(cd "\$(dirname "\$0")" && pwd)"
STACK_DIR="\$(dirname "\$(dirname "\$SCRIPT_DIR")")"
CHROMADB_DIR="\${STACK_DIR}/chromadb"
VENV_DIR="\${CHROMADB_DIR}/venv"
PID_FILE="\${SCRIPT_DIR}/chromadb.pid"
LOG_FILE="\${SCRIPT_DIR}/chromadb.log"

if [[ -f "\$PID_FILE" ]]; then
    existing_pid=\$(cat "\$PID_FILE")
    if kill -0 "\$existing_pid" 2>/dev/null; then
        echo "ChromaDB is already running (PID \${existing_pid})"
        exit 0
    fi
    rm -f "\$PID_FILE"
fi

export CHROMA_SERVER_HOST="${CHROMADB_HOST}"
export CHROMA_SERVER_HTTP_PORT="${CHROMADB_PORT}"
export ANONYMIZED_TELEMETRY="false"
export IS_PERSISTENT="true"
export PERSIST_DIRECTORY="\${CHROMADB_DIR}/data"

nohup "\${VENV_DIR}/bin/chroma" run \
    --host "${CHROMADB_HOST}" \
    --port "${CHROMADB_PORT}" \
    --path "\${CHROMADB_DIR}/data" \
    >> "\$LOG_FILE" 2>&1 &
echo \$! > "\$PID_FILE"
echo "ChromaDB started (PID \$(cat "\$PID_FILE")), listening on ${CHROMADB_HOST}:${CHROMADB_PORT}"
STARTEOF
    chmod +x "${CHROMADB_SERVICE}/start.sh"

    # --- Stop script ---
    cat > "${CHROMADB_SERVICE}/stop.sh" << 'STOPEOF'
#!/usr/bin/env bash
# Stop the ChromaDB daemon
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PID_FILE="${SCRIPT_DIR}/chromadb.pid"

if [[ ! -f "$PID_FILE" ]]; then
    echo "ChromaDB is not running (no PID file)"
    exit 0
fi

pid=$(cat "$PID_FILE")
if kill -0 "$pid" 2>/dev/null; then
    kill "$pid"
    echo "ChromaDB stopped (PID ${pid})"
else
    echo "ChromaDB process ${pid} is not running"
fi
rm -f "$PID_FILE"
STOPEOF
    chmod +x "${CHROMADB_SERVICE}/stop.sh"

    # --- Status script ---
    cat > "${CHROMADB_SERVICE}/status.sh" << 'STATUSEOF'
#!/usr/bin/env bash
# Check ChromaDB daemon status
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PID_FILE="${SCRIPT_DIR}/chromadb.pid"

if [[ ! -f "$PID_FILE" ]]; then
    echo "ChromaDB is not running"
    exit 1
fi

pid=$(cat "$PID_FILE")
if kill -0 "$pid" 2>/dev/null; then
    echo "ChromaDB is running (PID ${pid})"
    exit 0
else
    echo "ChromaDB is not running (stale PID file)"
    rm -f "$PID_FILE"
    exit 1
fi
STATUSEOF
    chmod +x "${CHROMADB_SERVICE}/status.sh"

    success "ChromaDB service scripts created"
}

# ---------------------------------------------------------------------------
# Main entry point
# ---------------------------------------------------------------------------
setup_chromadb() {
    info "Setting up ChromaDB…"

    local python_cmd
    python_cmd=$(_find_python) || return 1

    _create_venv "$python_cmd"       || return 1
    _install_chromadb                || return 1
    _configure_chromadb
    _create_chromadb_service

    success "ChromaDB setup complete — listening on ${BOLD}${CHROMADB_HOST}:${CHROMADB_PORT}${RESET}"
    return 0
}
