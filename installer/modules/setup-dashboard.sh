#!/data/data/com.termux/files/usr/bin/bash
# shellcheck shell=bash
# =============================================================================
# termux-ai-stack — TUI Dashboard Installer Module
# =============================================================================
# Installs Node.js dependencies for the terminal-based dashboard, sets up
# the launch command, and creates shell aliases for quick access.
#
# Globals expected:
#   INSTALL_DIR   — base install path (~/.termux-ai-stack)
#   LOG_FILE      — path to the install log
#
# Usage:
#   source modules/setup-dashboard.sh
#   setup_dashboard
# =============================================================================

[[ -n "${_SETUP_DASHBOARD_LOADED:-}" ]] && return 0
_SETUP_DASHBOARD_LOADED=1

# ---------------------------------------------------------------------------
# Constants
# ---------------------------------------------------------------------------
DASHBOARD_DIR="${INSTALL_DIR:-$HOME/.termux-ai-stack}/dashboard"
DASHBOARD_SERVICE="${INSTALL_DIR:-$HOME/.termux-ai-stack}/services/dashboard"

# ---------------------------------------------------------------------------
# Check for Node.js
# ---------------------------------------------------------------------------
_check_node() {
    if ! command -v node &>/dev/null; then
        error "Node.js is not installed"
        info "Install with: ${CYAN}pkg install nodejs-lts${RESET}"
        return 1
    fi

    local node_version
    node_version=$(node --version 2>/dev/null)
    local major
    major=$(echo "$node_version" | sed 's/^v//' | cut -d. -f1)

    if [[ "$major" -lt 16 ]]; then
        error "Node.js ${node_version} detected — v16+ required"
        return 1
    fi

    success "Node.js: ${BOLD}${node_version}${RESET}"
    return 0
}

# ---------------------------------------------------------------------------
# Scaffold the dashboard project
# ---------------------------------------------------------------------------
_scaffold_dashboard() {
    if [[ -f "${DASHBOARD_DIR}/package.json" ]]; then
        info "Dashboard package.json already exists — skipping scaffold"
        return 0
    fi

    mkdir -p "$DASHBOARD_DIR"

    # package.json
    cat > "${DASHBOARD_DIR}/package.json" << 'PKGEOF'
{
  "name": "termux-ai-stack-dashboard",
  "version": "0.1.0",
  "description": "Terminal dashboard for termux-ai-stack",
  "private": true,
  "type": "module",
  "main": "index.js",
  "scripts": {
    "start": "node index.js",
    "dev": "node --watch index.js"
  },
  "dependencies": {
    "blessed": "^0.1.81",
    "blessed-contrib": "^4.11.0",
    "chalk": "^5.3.0"
  }
}
PKGEOF

    # Dashboard entry point
    cat > "${DASHBOARD_DIR}/index.js" << 'JSEOF'
#!/usr/bin/env node
/**
 * termux-ai-stack — TUI Dashboard
 * ================================
 * A terminal-based dashboard for monitoring and interacting with the
 * local AI stack (Ollama, ChromaDB, FastAPI).
 */

import blessed from 'blessed';
import contrib from 'blessed-contrib';

// ---------------------------------------------------------------------------
// Configuration
// ---------------------------------------------------------------------------
const OLLAMA_URL  = process.env.OLLAMA_URL  || 'http://127.0.0.1:11434';
const API_URL     = process.env.API_URL     || 'http://127.0.0.1:8000';
const CHROMA_URL  = process.env.CHROMA_URL  || 'http://127.0.0.1:8100';

// ---------------------------------------------------------------------------
// Screen Setup
// ---------------------------------------------------------------------------
const screen = blessed.screen({
  smartCSR: true,
  title: 'termux-ai-stack dashboard',
});

const grid = new contrib.grid({ rows: 12, cols: 12, screen });

// ---------------------------------------------------------------------------
// Widgets
// ---------------------------------------------------------------------------

// Header
const header = grid.set(0, 0, 1, 12, blessed.box, {
  content: '{center}{bold}⚡ termux-ai-stack dashboard{/bold}{/center}',
  tags: true,
  style: { fg: 'cyan', bg: 'black' },
});

// Service status table
const statusTable = grid.set(1, 0, 4, 6, contrib.table, {
  keys: true,
  label: ' Service Status ',
  columnSpacing: 3,
  columnWidth: [16, 12, 22],
  style: {
    header: { fg: 'cyan', bold: true },
    cell:   { fg: 'white' },
  },
});

// System info
const sysInfo = grid.set(1, 6, 4, 6, contrib.log, {
  label: ' System Info ',
  tags: true,
  style: { fg: 'green' },
});

// Log viewer
const logViewer = grid.set(5, 0, 5, 12, contrib.log, {
  label: ' Activity Log ',
  tags: true,
  style: { fg: 'white' },
});

// Quick commands
const cmdBox = grid.set(10, 0, 2, 12, blessed.box, {
  label: ' Commands ',
  content: '  {bold}q{/bold} Quit  |  {bold}r{/bold} Refresh  |  {bold}s{/bold} Start All  |  {bold}x{/bold} Stop All  |  {bold}m{/bold} Models',
  tags: true,
  style: { fg: 'yellow' },
});

// ---------------------------------------------------------------------------
// Health Checks
// ---------------------------------------------------------------------------
async function checkService(name, url) {
  try {
    const controller = new AbortController();
    const timeout = setTimeout(() => controller.abort(), 5000);
    const resp = await fetch(url, { signal: controller.signal });
    clearTimeout(timeout);
    return resp.ok ? '● Running' : '○ Error';
  } catch {
    return '○ Stopped';
  }
}

async function refreshStatus() {
  const checks = await Promise.all([
    checkService('Ollama',   `${OLLAMA_URL}/api/version`),
    checkService('API',      `${API_URL}/health`),
    checkService('ChromaDB', `${CHROMA_URL}/api/v1/heartbeat`),
  ]);

  statusTable.setData({
    headers: ['Service', 'Status', 'Endpoint'],
    data: [
      ['Ollama',   checks[0], OLLAMA_URL],
      ['API',      checks[1], API_URL],
      ['ChromaDB', checks[2], CHROMA_URL],
    ],
  });

  screen.render();
}

// ---------------------------------------------------------------------------
// System information
// ---------------------------------------------------------------------------
function logSystemInfo() {
  sysInfo.log(`Platform:  ${process.platform}`);
  sysInfo.log(`Arch:      ${process.arch}`);
  sysInfo.log(`Node:      ${process.version}`);
  sysInfo.log(`Memory:    ${Math.round(process.memoryUsage().rss / 1024 / 1024)} MB`);
}

// ---------------------------------------------------------------------------
// Key Bindings
// ---------------------------------------------------------------------------
screen.key(['q', 'C-c'], () => process.exit(0));
screen.key(['r'], () => {
  logViewer.log('{cyan-fg}Refreshing…{/cyan-fg}');
  refreshStatus();
});

// ---------------------------------------------------------------------------
// Boot
// ---------------------------------------------------------------------------
logSystemInfo();
logViewer.log('{green-fg}Dashboard started{/green-fg}');
refreshStatus();

// Auto-refresh every 15 seconds
setInterval(refreshStatus, 15000);

screen.render();
JSEOF

    success "Dashboard application scaffolded"
    return 0
}

# ---------------------------------------------------------------------------
# Install npm dependencies
# ---------------------------------------------------------------------------
_install_dashboard_deps() {
    info "Installing dashboard dependencies…"
    start_spinner "Running npm install…"

    if (cd "$DASHBOARD_DIR" && npm install --production --no-optional \
        >>"${LOG_FILE:-/dev/null}" 2>&1); then
        stop_spinner 0 "Dashboard dependencies installed"
    else
        stop_spinner 1 "npm install failed"
        error "Check ${LOG_FILE} for details"
        return 1
    fi

    return 0
}

# ---------------------------------------------------------------------------
# Create launch command & aliases
# ---------------------------------------------------------------------------
_create_dashboard_command() {
    local bin_dir="${INSTALL_DIR:-$HOME/.termux-ai-stack}/bin"
    mkdir -p "$bin_dir"

    # Launch wrapper
    cat > "${bin_dir}/ai-dashboard" << CMDEOF
#!/usr/bin/env bash
# Launch the termux-ai-stack TUI dashboard
DASHBOARD_DIR="${DASHBOARD_DIR}"
cd "\$DASHBOARD_DIR" && exec node index.js "\$@"
CMDEOF
    chmod +x "${bin_dir}/ai-dashboard"

    success "Dashboard command: ${BOLD}ai-dashboard${RESET}"
}

_setup_aliases() {
    local bin_dir="${INSTALL_DIR:-$HOME/.termux-ai-stack}/bin"
    local alias_file="${INSTALL_DIR:-$HOME/.termux-ai-stack}/aliases.sh"

    cat > "$alias_file" << ALIASEOF
# termux-ai-stack shell aliases
# Source this file in your .bashrc / .zshrc:
#   source "\$HOME/.termux-ai-stack/aliases.sh"

export PATH="${bin_dir}:\$PATH"

alias ai-start="${INSTALL_DIR:-$HOME/.termux-ai-stack}/services/start-all.sh"
alias ai-stop="${INSTALL_DIR:-$HOME/.termux-ai-stack}/services/stop-all.sh"
alias ai-status="${INSTALL_DIR:-$HOME/.termux-ai-stack}/services/status-all.sh"
alias ai-dash="ai-dashboard"
alias ai-chat="curl -s http://127.0.0.1:8000/v1/chat -X POST -H 'Content-Type: application/json' -d"
ALIASEOF

    # Attempt to append to shell RC files if not already present
    local rc_files=("$HOME/.bashrc" "$HOME/.zshrc")
    local source_line="source \"${alias_file}\""

    for rc in "${rc_files[@]}"; do
        if [[ -f "$rc" ]]; then
            if ! grep -qF "termux-ai-stack" "$rc" 2>/dev/null; then
                printf '\n# termux-ai-stack\n%s\n' "$source_line" >> "$rc"
                debug "Aliases added to ${rc}"
            fi
        fi
    done

    success "Shell aliases configured"
}

# ---------------------------------------------------------------------------
# Main entry point
# ---------------------------------------------------------------------------
setup_dashboard() {
    info "Setting up TUI dashboard…"

    _check_node          || return 1
    _scaffold_dashboard  || return 1
    _install_dashboard_deps || return 1
    _create_dashboard_command
    _setup_aliases

    success "Dashboard setup complete — run ${BOLD}ai-dashboard${RESET} to launch"
    return 0
}
