#!/usr/bin/env bash
# -----------------------------------------------------------
# termux-ai-stack API server launcher
# -----------------------------------------------------------
set -euo pipefail

cd "$(dirname "$0")"

# Source colour helpers if available
COLORS="../../installer/utils/colors.sh"
if [ -f "$COLORS" ]; then
    # shellcheck disable=SC1090
    source "$COLORS"
else
    info()  { echo "[INFO]  $*"; }
    warn()  { echo "[WARN]  $*"; }
    error() { echo "[ERROR] $*"; }
fi

LOG_DIR="$HOME/.termux-ai-stack"
mkdir -p "$LOG_DIR"

info "Starting termux-ai-stack API server..."
python -m uvicorn main:app --host 0.0.0.0 --port 8000 --reload 2>&1 | tee -a "$LOG_DIR/api.log"
