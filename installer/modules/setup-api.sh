#!/data/data/com.termux/files/usr/bin/bash
# shellcheck shell=bash
# =============================================================================
# termux-ai-stack — FastAPI Inference Server Installer Module
# =============================================================================
# Installs the FastAPI-based inference server that acts as a unified API
# gateway to Ollama and ChromaDB.  Sets up as a background service with
# configurable port.
#
# Globals expected:
#   INSTALL_DIR   — base install path (~/.termux-ai-stack)
#   LOG_FILE      — path to the install log
#   ARCH          — target architecture
#
# Usage:
#   source modules/setup-api.sh
#   setup_api [--port <number>]
# =============================================================================

[[ -n "${_SETUP_API_LOADED:-}" ]] && return 0
_SETUP_API_LOADED=1

# ---------------------------------------------------------------------------
# Constants
# ---------------------------------------------------------------------------
API_DIR="${INSTALL_DIR:-$HOME/.termux-ai-stack}/api"
API_VENV="${API_DIR}/venv"
API_SERVICE="${INSTALL_DIR:-$HOME/.termux-ai-stack}/services/api"
API_HOST="${API_HOST:-0.0.0.0}"
API_PORT="${API_PORT:-8000}"

# ---------------------------------------------------------------------------
# Locate Python (reuse logic from chromadb module or standalone)
# ---------------------------------------------------------------------------
_api_find_python() {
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
    return 1
}

# ---------------------------------------------------------------------------
# Create virtual environment
# ---------------------------------------------------------------------------
_create_api_venv() {
    local python_cmd="$1"

    if [[ -d "$API_VENV" ]] && [[ -f "${API_VENV}/bin/activate" ]]; then
        info "API virtual environment already exists — reusing"
        return 0
    fi

    info "Creating API virtual environment…"
    mkdir -p "$API_DIR"

    if "$python_cmd" -m venv "$API_VENV" >>"${LOG_FILE:-/dev/null}" 2>&1; then
        success "API virtual environment created"
    else
        error "Failed to create API virtual environment"
        return 1
    fi

    "${API_VENV}/bin/pip" install --upgrade pip --quiet >>"${LOG_FILE:-/dev/null}" 2>&1
    return 0
}

# ---------------------------------------------------------------------------
# Install API dependencies
# ---------------------------------------------------------------------------
_install_api_deps() {
    info "Installing FastAPI and dependencies…"
    start_spinner "Installing Python packages…"

    if "${API_VENV}/bin/pip" install \
        fastapi \
        uvicorn[standard] \
        httpx \
        pydantic \
        python-dotenv \
        --quiet \
        >>"${LOG_FILE:-/dev/null}" 2>&1; then
        stop_spinner 0 "API dependencies installed"
    else
        stop_spinner 1 "Failed to install API dependencies"
        return 1
    fi

    return 0
}

# ---------------------------------------------------------------------------
# Scaffold the API application (if src/api/ does not exist yet)
# ---------------------------------------------------------------------------
_scaffold_api() {
    local app_file="${API_DIR}/main.py"

    if [[ -f "$app_file" ]]; then
        info "API application already exists — skipping scaffold"
        return 0
    fi

    mkdir -p "$API_DIR"

    cat > "$app_file" << 'APPEOF'
"""
termux-ai-stack — FastAPI Inference Server
==========================================
A lightweight API gateway that proxies requests to a local Ollama instance
and (optionally) a ChromaDB vector store.

Endpoints:
    GET  /health            — liveness check
    POST /v1/generate       — text generation via Ollama
    POST /v1/chat           — chat completion via Ollama
    POST /v1/embeddings     — generate embeddings
    GET  /v1/models         — list available models
"""

from __future__ import annotations

import os
import httpx
from fastapi import FastAPI, HTTPException
from pydantic import BaseModel, Field
from typing import Optional

# ---------------------------------------------------------------------------
# Configuration
# ---------------------------------------------------------------------------
OLLAMA_BASE = os.getenv("OLLAMA_BASE_URL", "http://127.0.0.1:11434")
CHROMA_BASE = os.getenv("CHROMADB_BASE_URL", "http://127.0.0.1:8100")

app = FastAPI(
    title="termux-ai-stack API",
    version="0.1.0",
    description="Unified inference API for on-device AI",
)

# Shared HTTP client
_client = httpx.AsyncClient(timeout=120.0)


# ---------------------------------------------------------------------------
# Models (Pydantic)
# ---------------------------------------------------------------------------
class GenerateRequest(BaseModel):
    model: str = "phi3:mini"
    prompt: str
    stream: bool = False
    options: Optional[dict] = None


class ChatMessage(BaseModel):
    role: str
    content: str


class ChatRequest(BaseModel):
    model: str = "phi3:mini"
    messages: list[ChatMessage]
    stream: bool = False
    options: Optional[dict] = None


class EmbeddingRequest(BaseModel):
    model: str = "phi3:mini"
    input: str | list[str]


# ---------------------------------------------------------------------------
# Routes
# ---------------------------------------------------------------------------
@app.get("/health")
async def health():
    """Liveness probe."""
    try:
        resp = await _client.get(f"{OLLAMA_BASE}/api/version")
        ollama_ok = resp.status_code == 200
    except Exception:
        ollama_ok = False

    return {
        "status": "ok",
        "ollama": "connected" if ollama_ok else "unreachable",
    }


@app.get("/v1/models")
async def list_models():
    """List models available in Ollama."""
    try:
        resp = await _client.get(f"{OLLAMA_BASE}/api/tags")
        resp.raise_for_status()
        return resp.json()
    except httpx.HTTPError as exc:
        raise HTTPException(status_code=502, detail=str(exc)) from exc


@app.post("/v1/generate")
async def generate(req: GenerateRequest):
    """Generate text from a prompt."""
    try:
        resp = await _client.post(
            f"{OLLAMA_BASE}/api/generate",
            json=req.model_dump(),
        )
        resp.raise_for_status()
        return resp.json()
    except httpx.HTTPError as exc:
        raise HTTPException(status_code=502, detail=str(exc)) from exc


@app.post("/v1/chat")
async def chat(req: ChatRequest):
    """Chat completion."""
    try:
        payload = {
            "model": req.model,
            "messages": [m.model_dump() for m in req.messages],
            "stream": req.stream,
        }
        if req.options:
            payload["options"] = req.options
        resp = await _client.post(f"{OLLAMA_BASE}/api/chat", json=payload)
        resp.raise_for_status()
        return resp.json()
    except httpx.HTTPError as exc:
        raise HTTPException(status_code=502, detail=str(exc)) from exc


@app.post("/v1/embeddings")
async def embeddings(req: EmbeddingRequest):
    """Generate embeddings."""
    try:
        inputs = req.input if isinstance(req.input, list) else [req.input]
        results = []
        for text in inputs:
            resp = await _client.post(
                f"{OLLAMA_BASE}/api/embeddings",
                json={"model": req.model, "prompt": text},
            )
            resp.raise_for_status()
            results.append(resp.json())
        return {"embeddings": results}
    except httpx.HTTPError as exc:
        raise HTTPException(status_code=502, detail=str(exc)) from exc


@app.on_event("shutdown")
async def shutdown():
    await _client.aclose()
APPEOF

    success "API application scaffolded at ${app_file}"
    return 0
}

# ---------------------------------------------------------------------------
# Create service scripts
# ---------------------------------------------------------------------------
_create_api_service() {
    mkdir -p "$API_SERVICE"

    # --- Start script ---
    cat > "${API_SERVICE}/start.sh" << STARTEOF
#!/usr/bin/env bash
# Start the FastAPI inference server
SCRIPT_DIR="\$(cd "\$(dirname "\$0")" && pwd)"
STACK_DIR="\$(dirname "\$(dirname "\$SCRIPT_DIR")")"
API_DIR="\${STACK_DIR}/api"
VENV_DIR="\${API_DIR}/venv"
PID_FILE="\${SCRIPT_DIR}/api.pid"
LOG_FILE="\${SCRIPT_DIR}/api.log"

if [[ -f "\$PID_FILE" ]]; then
    existing_pid=\$(cat "\$PID_FILE")
    if kill -0 "\$existing_pid" 2>/dev/null; then
        echo "API server is already running (PID \${existing_pid})"
        exit 0
    fi
    rm -f "\$PID_FILE"
fi

export OLLAMA_BASE_URL="http://127.0.0.1:11434"
export CHROMADB_BASE_URL="http://127.0.0.1:${CHROMADB_PORT:-8100}"

nohup "\${VENV_DIR}/bin/uvicorn" \
    main:app \
    --host "${API_HOST}" \
    --port "${API_PORT}" \
    --app-dir "\${API_DIR}" \
    --workers 1 \
    >> "\$LOG_FILE" 2>&1 &
echo \$! > "\$PID_FILE"
echo "API server started (PID \$(cat "\$PID_FILE")), listening on ${API_HOST}:${API_PORT}"
STARTEOF
    chmod +x "${API_SERVICE}/start.sh"

    # --- Stop script ---
    cat > "${API_SERVICE}/stop.sh" << 'STOPEOF'
#!/usr/bin/env bash
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PID_FILE="${SCRIPT_DIR}/api.pid"

if [[ ! -f "$PID_FILE" ]]; then
    echo "API server is not running (no PID file)"
    exit 0
fi

pid=$(cat "$PID_FILE")
if kill -0 "$pid" 2>/dev/null; then
    kill "$pid"
    echo "API server stopped (PID ${pid})"
else
    echo "API server process ${pid} is not running"
fi
rm -f "$PID_FILE"
STOPEOF
    chmod +x "${API_SERVICE}/stop.sh"

    # --- Status script ---
    cat > "${API_SERVICE}/status.sh" << 'STATUSEOF'
#!/usr/bin/env bash
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PID_FILE="${SCRIPT_DIR}/api.pid"

if [[ ! -f "$PID_FILE" ]]; then
    echo "API server is not running"
    exit 1
fi

pid=$(cat "$PID_FILE")
if kill -0 "$pid" 2>/dev/null; then
    echo "API server is running (PID ${pid})"
    exit 0
else
    echo "API server is not running (stale PID file)"
    rm -f "$PID_FILE"
    exit 1
fi
STATUSEOF
    chmod +x "${API_SERVICE}/status.sh"

    success "API service scripts created"
}

# ---------------------------------------------------------------------------
# Main entry point
# ---------------------------------------------------------------------------
setup_api() {
    local port="$API_PORT"

    while [[ $# -gt 0 ]]; do
        case "$1" in
            --port)   port="$2"; shift 2 ;;
            --port=*) port="${1#*=}"; shift ;;
            *)        shift ;;
        esac
    done

    API_PORT="$port"
    info "Setting up FastAPI inference server on port ${BOLD}${API_PORT}${RESET}…"

    local python_cmd
    python_cmd=$(_api_find_python) || return 1

    _create_api_venv "$python_cmd"  || return 1
    _install_api_deps               || return 1
    _scaffold_api
    _create_api_service

    success "API server setup complete — will listen on ${BOLD}${API_HOST}:${API_PORT}${RESET}"
    return 0
}
