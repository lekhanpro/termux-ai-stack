#!/data/data/com.termux/files/usr/bin/bash
# shellcheck shell=bash
# =============================================================================
# termux-ai-stack — System Check Utilities
# =============================================================================
# Functions for verifying that the host system meets all requirements before
# the installer proceeds.  Each function returns 0 on success and 1 on failure,
# printing appropriate messages via the colors.sh helpers.
#
# Usage: source "$(dirname "$0")/utils/checks.sh"
# =============================================================================

[[ -n "${_CHECKS_SH_LOADED:-}" ]] && return 0
_CHECKS_SH_LOADED=1

# ---------------------------------------------------------------------------
# Architecture Detection
# ---------------------------------------------------------------------------
# Sets the global ARCH variable and validates it against supported targets.
# Returns 0 if the architecture is supported, 1 otherwise.
check_architecture() {
    ARCH=$(uname -m 2>/dev/null || echo "unknown")

    case "$ARCH" in
        aarch64|arm64)
            ARCH="aarch64"
            success "Architecture: ${BOLD}aarch64${RESET} (64-bit ARM)"
            ;;
        armv7l|armv8l|arm)
            ARCH="arm"
            warn "Architecture: ${BOLD}arm${RESET} (32-bit) — some features may be limited"
            ;;
        x86_64|amd64)
            ARCH="x86_64"
            success "Architecture: ${BOLD}x86_64${RESET}"
            ;;
        i686|i386)
            ARCH="x86"
            warn "Architecture: ${BOLD}x86${RESET} (32-bit) — limited support"
            ;;
        *)
            error "Unsupported architecture: ${BOLD}${ARCH}${RESET}"
            return 1
            ;;
    esac

    export ARCH
    return 0
}

# ---------------------------------------------------------------------------
# RAM Check
# ---------------------------------------------------------------------------
# Verifies that the device has at least MIN_RAM_MB megabytes of total memory.
check_ram() {
    local min_ram_mb="${1:-3072}"  # default 3 GB
    local total_ram_kb=0
    local total_ram_mb=0

    if [[ -f /proc/meminfo ]]; then
        total_ram_kb=$(awk '/^MemTotal:/ { print $2 }' /proc/meminfo)
        total_ram_mb=$(( total_ram_kb / 1024 ))
    elif command -v sysctl &>/dev/null; then
        # macOS / BSD fallback
        local total_bytes
        total_bytes=$(sysctl -n hw.memsize 2>/dev/null || echo 0)
        total_ram_mb=$(( total_bytes / 1024 / 1024 ))
    fi

    if [[ "$total_ram_mb" -eq 0 ]]; then
        warn "Could not determine total RAM — skipping check"
        return 0
    fi

    if [[ "$total_ram_mb" -lt "$min_ram_mb" ]]; then
        error "Insufficient RAM: ${BOLD}${total_ram_mb} MB${RESET} detected, minimum ${BOLD}${min_ram_mb} MB${RESET} required"
        return 1
    fi

    success "RAM: ${BOLD}${total_ram_mb} MB${RESET} (minimum ${min_ram_mb} MB)"
    return 0
}

# ---------------------------------------------------------------------------
# Storage Check
# ---------------------------------------------------------------------------
# Verifies that there is at least MIN_STORAGE_MB megabytes free on the target
# partition (defaults to $HOME).
check_storage() {
    local min_storage_mb="${1:-4096}"  # default 4 GB
    local target_dir="${2:-$HOME}"
    local free_mb=0

    if command -v df &>/dev/null; then
        # POSIX-portable: df output in 1K blocks, then convert
        free_mb=$(df -Pk "$target_dir" 2>/dev/null | awk 'NR==2 { print int($4 / 1024) }')
    fi

    if [[ -z "$free_mb" ]] || [[ "$free_mb" -eq 0 ]]; then
        warn "Could not determine free storage — skipping check"
        return 0
    fi

    if [[ "$free_mb" -lt "$min_storage_mb" ]]; then
        error "Insufficient storage: ${BOLD}${free_mb} MB${RESET} free, minimum ${BOLD}${min_storage_mb} MB${RESET} required"
        return 1
    fi

    success "Storage: ${BOLD}${free_mb} MB${RESET} free (minimum ${min_storage_mb} MB)"
    return 0
}

# ---------------------------------------------------------------------------
# Termux Detection
# ---------------------------------------------------------------------------
# Checks whether the script is running inside Termux.  Sets IS_TERMUX=1 if so.
check_termux() {
    IS_TERMUX=0

    if [[ -d /data/data/com.termux ]]; then
        IS_TERMUX=1
    elif [[ "$PREFIX" == *"com.termux"* ]]; then
        IS_TERMUX=1
    elif [[ -n "${TERMUX_VERSION:-}" ]]; then
        IS_TERMUX=1
    fi

    export IS_TERMUX

    if [[ "$IS_TERMUX" -eq 1 ]]; then
        success "Running inside ${BOLD}Termux${RESET}"
    else
        warn "Not running inside Termux — some features may behave differently"
    fi

    return 0  # non-fatal; we degrade gracefully on regular Linux
}

# ---------------------------------------------------------------------------
# Android Version Check
# ---------------------------------------------------------------------------
# Attempts to read the Android version via getprop and warns if it is too old.
check_android_version() {
    local min_version="${1:-7}"

    if ! command -v getprop &>/dev/null; then
        debug "getprop not available — skipping Android version check"
        return 0
    fi

    local android_version
    android_version=$(getprop ro.build.version.release 2>/dev/null | cut -d. -f1)

    if [[ -z "$android_version" ]]; then
        warn "Could not detect Android version — skipping check"
        return 0
    fi

    if [[ "$android_version" -lt "$min_version" ]]; then
        error "Android ${BOLD}${android_version}${RESET} detected, minimum ${BOLD}${min_version}${RESET} required"
        return 1
    fi

    success "Android version: ${BOLD}${android_version}${RESET} (minimum ${min_version})"
    return 0
}

# ---------------------------------------------------------------------------
# Internet Connectivity
# ---------------------------------------------------------------------------
check_internet() {
    local test_urls=(
        "https://github.com"
        "https://pypi.org"
        "https://ollama.com"
    )

    for url in "${test_urls[@]}"; do
        if curl -sS --head --max-time 10 "$url" &>/dev/null; then
            success "Internet connectivity: ${BOLD}OK${RESET}"
            return 0
        fi
    done

    # Fallback: DNS resolution
    if ping -c 1 -W 5 8.8.8.8 &>/dev/null; then
        success "Internet connectivity: ${BOLD}OK${RESET} (DNS may be limited)"
        return 0
    fi

    error "No internet connectivity detected"
    return 1
}

# ---------------------------------------------------------------------------
# Dependency Checker
# ---------------------------------------------------------------------------
# Verifies that a list of required command-line tools is available.
# Missing tools are collected and reported in a single error message.
check_dependencies() {
    local required=("${@:-curl git python3 node}")
    local missing=()

    for cmd in "${required[@]}"; do
        if ! command -v "$cmd" &>/dev/null; then
            missing+=("$cmd")
        fi
    done

    if [[ ${#missing[@]} -gt 0 ]]; then
        error "Missing dependencies: ${BOLD}${missing[*]}${RESET}"
        info "Install them with: ${CYAN}pkg install ${missing[*]}${RESET}"
        return 1
    fi

    success "All required tools present: ${BOLD}${required[*]}${RESET}"
    return 0
}

# ---------------------------------------------------------------------------
# proot-distro Check
# ---------------------------------------------------------------------------
check_proot() {
    if command -v proot-distro &>/dev/null; then
        success "proot-distro: ${BOLD}installed${RESET}"
        return 0
    fi
    info "proot-distro not found — will install"
    return 1
}

# ---------------------------------------------------------------------------
# Aggregate System Check
# ---------------------------------------------------------------------------
# Runs all checks and returns the number of critical failures.
run_all_checks() {
    local failures=0

    info "Running system checks…"
    hr

    check_termux
    check_architecture   || (( failures++ ))
    check_android_version || (( failures++ ))
    check_ram            || (( failures++ ))
    check_storage        || (( failures++ ))
    check_internet       || (( failures++ ))

    hr

    if [[ "$failures" -gt 0 ]]; then
        error "${BOLD}${failures}${RESET} system check(s) failed"
    else
        success "All system checks passed"
    fi

    return "$failures"
}
