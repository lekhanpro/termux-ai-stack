#!/usr/bin/env bash
# -----------------------------------------------------------
# termux-ai-stack API server launcher for development.
# The installed stack is started with: termux-ai-stack start
# -----------------------------------------------------------
set -euo pipefail

cd "$(dirname "$0")"

exec "${PYTHON:-python3}" -m uvicorn main:app \
    --host "${TERMUX_AI_API_HOST:-127.0.0.1}" \
    --port "${TERMUX_AI_API_PORT:-8000}" \
    --reload
