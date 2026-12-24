#!/usr/bin/env bash
# =============================================================================
# termux-ai-stack — Execution Environment Helpers
# =============================================================================
# Ollama and Node.js run directly in Termux. The Python services do not:
# ChromaDB and pydantic publish no wheels for Android, so on Termux they live
# in the "ubuntu" container of proot-distro. On ordinary Linux everything runs
# directly on the host.
#
# Usage: source "$(dirname "$0")/utils/env.sh"
# =============================================================================

[[ -n "${_ENV_SH_LOADED:-}" ]] && return 0
_ENV_SH_LOADED=1

UBUNTU_CONTAINER="ubuntu"

is_termux() {
    [[ -n "${TERMUX_VERSION:-}" || "${PREFIX:-}" == *com.termux* || -d /data/data/com.termux ]]
}

# Run a command where the Python services live. proot-distro starts from a
# clean environment and binds the Termux directories at the same paths, so pass
# variables with `py_env env NAME=value command` and use absolute paths.
py_env() {
    if is_termux; then
        proot-distro login "$UBUNTU_CONTAINER" -- "$@"
    else
        "$@"
    fi
}
