#!/data/data/com.termux/files/usr/bin/bash
# shellcheck shell=bash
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
# Only enable colors when stdout is a terminal (or when forced)
if [[ -t 1 ]] || [[ "${FORCE_COLOR:-0}" == "1" ]]; then
    RED='\033[0;31m'
    GREEN='\033[0;32m'
    YELLOW='\033[1;33m'
    CYAN='\033[0;36m'
    BLUE='\033[0;34m'
    MAGENTA='\033[0;35m'
    WHITE='\033[1;37m'
    GRAY='\033[0;90m'
    BOLD='\033[1m'
    DIM='\033[2m'
    UNDERLINE='\033[4m'
    RESET='\033[0m'
else
    RED='' GREEN='' YELLOW='' CYAN='' BLUE='' MAGENTA=''
    WHITE='' GRAY='' BOLD='' DIM='' UNDERLINE='' RESET=''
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
        plain=$(printf '%s' "$*" | sed 's/\x1b\[[0-9;]*m//g')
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
# Progress Bar
# ---------------------------------------------------------------------------
# progress_bar <current> <total> [width]
# Example: progress_bar 3 10 40
progress_bar() {
    local current="$1" total="$2" width="${3:-40}"
    local percent=$(( current * 100 / total ))
    local filled=$(( current * width / total ))
    local empty=$(( width - filled ))

    local bar=""
    bar+=$(printf '%0.s█' $(seq 1 "$filled") 2>/dev/null)
    bar+=$(printf '%0.s░' $(seq 1 "$empty") 2>/dev/null)

    printf "\r  ${CYAN}%s${RESET} ${BOLD}%3d%%${RESET}" "$bar" "$percent" >&2

    if [[ "$current" -eq "$total" ]]; then
        printf "\n" >&2
    fi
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

    (
        local i=0
        while true; do
            printf "\r  ${CYAN}%s${RESET} %s " "${frames[$((i % ${#frames[@]}))]}" "$message" >&2
            sleep 0.1
            i=$((i + 1))
        done
    ) &
    _SPINNER_PID=$!
    disown "$_SPINNER_PID" 2>/dev/null
}

stop_spinner() {
    local exit_code="${1:-0}"
    local success_msg="${2:-Done}"
    local fail_msg="${3:-Failed}"

    if [[ -n "$_SPINNER_PID" ]]; then
        kill "$_SPINNER_PID" 2>/dev/null
        wait "$_SPINNER_PID" 2>/dev/null
        _SPINNER_PID=""
    fi

    # Clear the spinner line
    printf "\r%60s\r" "" >&2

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
    printf "${YELLOW}?${RESET}  %s [y/N] " "$prompt" >&2
    read -r answer
    [[ "$answer" =~ ^[Yy]$ ]]
}

# Print a key-value pair for summaries
kv() {
    local key="$1" value="$2"
    printf "  ${BOLD}%-20s${RESET} %s\n" "$key" "$value" >&2
}
