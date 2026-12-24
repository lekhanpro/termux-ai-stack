#!/usr/bin/env bash
# =============================================================================
# termux-ai-stack — Shared Color & Formatting Utilities
# =============================================================================
# Provides color constants, logging helpers, progress indicators, and spinners
# for consistent terminal output across all installer scripts.
#
# Usage: source "$(dirname "$0")/utils/colors.sh"
# =============================================================================

# Guard against double-sourcing
[[ -n "${_COLORS_SH_LOADED:-}" ]] && return 0
_COLORS_SH_LOADED=1

# ---------------------------------------------------------------------------
# Color & Style Constants
# ---------------------------------------------------------------------------
# Only enable colors when stderr, where all messages go, is a terminal
# (or when forced)
# shellcheck disable=SC2034  # used by the scripts that source this file
if [[ -t 2 ]] || [[ "${FORCE_COLOR:-0}" == "1" ]]; then
    RED='\033[0;31m'
    GREEN='\033[0;32m'
    YELLOW='\033[1;33m'
    CYAN='\033[0;36m'
    GRAY='\033[0;90m'
    BOLD='\033[1m'
    DIM='\033[2m'
    UNDERLINE='\033[4m'
    RESET='\033[0m'
else
    RED='' GREEN='' YELLOW='' CYAN='' GRAY=''
    BOLD='' DIM='' UNDERLINE='' RESET=''
fi

# ---------------------------------------------------------------------------
# Logging Helpers
# ---------------------------------------------------------------------------
# All functions write to stderr so they don't interfere with stdout pipes.
# They also append to the install log if $LOG_FILE is set.

_log_to_file() {
    if [[ -n "${LOG_FILE:-}" ]]; then
        local plain
        # Strip ANSI escape codes for the log file
        plain=$(printf '%b' "$*" | sed 's/\x1b\[[0-9;]*m//g')
        printf '%s  %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$plain" >> "$LOG_FILE" 2>/dev/null
    fi
}

info() {
    printf "${CYAN}ℹ${RESET}  %b\n" "$*" >&2
    _log_to_file "[INFO]  $*"
}

success() {
    printf "${GREEN}✔${RESET}  %b\n" "$*" >&2
    _log_to_file "[OK]    $*"
}

warn() {
    printf "${YELLOW}⚠${RESET}  %b\n" "$*" >&2
    _log_to_file "[WARN]  $*"
}

error() {
    printf "${RED}✖${RESET}  %b\n" "$*" >&2
    _log_to_file "[ERROR] $*"
}

debug() {
    if [[ "${VERBOSE:-0}" == "1" ]]; then
        printf "${GRAY}⋯  %b${RESET}\n" "$*" >&2
    fi
    _log_to_file "[DEBUG] $*"
}

# step "1" "5" "Installing Ollama"
step() {
    local current="$1" total="$2"
    shift 2
    printf "\n${BOLD}${CYAN}[%s/%s]${RESET} ${BOLD}%b${RESET}\n" \
        "$current" "$total" "$*" >&2
    printf '%s\n' "$(printf '%.0s─' {1..60})" >&2
    _log_to_file "[STEP $current/$total] $*"
}

# ---------------------------------------------------------------------------
# Banner
# ---------------------------------------------------------------------------
banner() {
    # The large one needs 68 columns; phones have fewer in portrait
    if [[ -t 2 && $(tput cols 2>/dev/null || echo 80) -lt 68 ]]; then
        printf "\n  ${CYAN}${BOLD}termux-ai-stack${RESET}\n  One-command AI dev environment\n" >&2
        return
    fi
    cat >&2 <<'BANNER'

    ╔══════════════════════════════════════════════════════════════╗
    ║                                                              ║
    ║   ████████╗███████╗██████╗ ███╗   ███╗██╗   ██╗██╗  ██╗     ║
    ║   ╚══██╔══╝██╔════╝██╔══██╗████╗ ████║██║   ██║╚██╗██╔╝     ║
    ║      ██║   █████╗  ██████╔╝██╔████╔██║██║   ██║ ╚███╔╝      ║
    ║      ██║   ██╔══╝  ██╔══██╗██║╚██╔╝██║██║   ██║ ██╔██╗      ║
    ║      ██║   ███████╗██║  ██║██║ ╚═╝ ██║╚██████╔╝██╔╝ ██╗     ║
    ║      ╚═╝   ╚══════╝╚═╝  ╚═╝╚═╝     ╚═╝ ╚═════╝╚═╝  ╚═╝     ║
    ║                                                              ║
    ║           █████╗ ██╗    ███████╗████████╗ █████╗  ██████╗██╗  ║
    ║          ██╔══██╗██║    ██╔════╝╚══██╔══╝██╔══██╗██╔════╝██║  ║
    ║          ███████║██║    ███████╗   ██║   ███████║██║     █████╗║
    ║          ██╔══██║██║    ╚════██║   ██║   ██╔══██║██║     ╚═══╝║
    ║          ██║  ██║██║    ███████║   ██║   ██║  ██║╚██████╗██╗  ║
    ║          ╚═╝  ╚═╝╚═╝    ╚══════╝   ╚═╝   ╚═╝  ╚═╝ ╚═════╝╚═╝  ║
    ║                                                              ║
    ║          One-command AI dev environment for Android           ║
    ║                                                              ║
    ╚══════════════════════════════════════════════════════════════╝

BANNER
}

# ---------------------------------------------------------------------------
# Spinner — for long-running operations
# ---------------------------------------------------------------------------
# Usage:
#   start_spinner "Downloading model..."
#   <long command>
#   stop_spinner $? "Download complete" "Download failed"
#
_SPINNER_PID=""

start_spinner() {
    local message="${1:-Working...}"
    local frames=('⠋' '⠙' '⠹' '⠸' '⠼' '⠴' '⠦' '⠧' '⠇' '⠏')

    # Without a terminal the frames would only fill a log file
    if [[ ! -t 2 ]]; then
        printf '…  %s\n' "$message" >&2
        return 0
    fi

    (
        local i=0
        while true; do
            printf "\r  ${CYAN}%s${RESET} %s " "${frames[$((i % ${#frames[@]}))]}" "$message" >&2
            sleep 0.1
            i=$((i + 1))
        done
    ) &
    _SPINNER_PID=$!
}

stop_spinner() {
    local exit_code="${1:-0}"
    local success_msg="${2:-Done}"
    local fail_msg="${3:-Failed}"

    if [[ -n "$_SPINNER_PID" ]]; then
        # `wait` reports the signal as a failure, which must not end a script
        # that runs with `set -e`
        kill "$_SPINNER_PID" 2>/dev/null || true
        wait "$_SPINNER_PID" 2>/dev/null || true
        _SPINNER_PID=""
        printf '\r\033[K' >&2
    fi

    if [[ "$exit_code" -eq 0 ]]; then
        success "$success_msg"
    else
        error "$fail_msg"
    fi
}

# ---------------------------------------------------------------------------
# Miscellaneous Helpers
# ---------------------------------------------------------------------------

# Print a horizontal rule
hr() {
    printf '%s\n' "$(printf '%.0s─' {1..60})" >&2
}

# Confirm prompt — returns 0 for yes, 1 for no
confirm() {
    local prompt="${1:-Continue?}"
    local answer=""
    # With `curl | bash`, stdin is the script itself, so ask the terminal
    if ! { : < /dev/tty; } 2>/dev/null; then
        error "Cannot ask for confirmation without a terminal. Run again with ${CYAN}--yes${RESET}"
        return 1
    fi
    printf "${YELLOW}?${RESET}  %s [y/N] " "$prompt" >&2
    read -r answer < /dev/tty || true
    [[ "$answer" =~ ^[Yy]$ ]]
}

# Print a key-value pair for summaries
kv() {
    local key="$1" value="$2"
    printf "  ${BOLD}%-20s${RESET} %s\n" "$key" "$value" >&2
}
