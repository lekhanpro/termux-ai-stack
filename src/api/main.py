"""termux-ai-stack — FastAPI inference server.

Provides text generation, chat, embeddings, RAG and model management
backed by Ollama and ChromaDB, optimized for Android / Termux.
"""

from __future__ import annotations

import logging
import platform
import time
import uuid
from contextlib import asynccontextmanager
from typing import Any, AsyncIterator

import psutil
from fastapi import FastAPI, HTTPException, status
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse, StreamingResponse

from config import get_settings
from middleware import (
    APIKeyMiddleware,
    ErrorHandlerMiddleware,
    LoggingMiddleware,
    RateLimitMiddleware,
    RequestIDMiddleware,
)
from ollama_client import OllamaClient, OllamaError
from schemas import (
    ChatChoice,
    ChatMessage,
    ChatRequest,
    ChatResponse,
    ChatUsage,
    CollectionInfo,
    EmbeddingRequest,
    EmbeddingResponse,
    ErrorDetail,
    GenerateRequest,
    GenerateResponse,
    HealthResponse,
    InfoResponse,
    ModelInfo,
    ModelPullRequest,
    ModelPullResponse,
    RAGIngestRequest,
    RAGIngestResponse,
    RAGQueryRequest,
    RAGQueryResponse,
    RAGSource,
    ServiceStatus,
    StatsResponse,
    VersionResponse,
)
from stats import stats
from vector_store import VectorStore, VectorStoreError

# ---------------------------------------------------------------------------
# Globals initialised during lifespan
# ---------------------------------------------------------------------------
ollama: OllamaClient
vector_store: VectorStore
_start_time: float = time.time()

logger = logging.getLogger("termux_ai_stack")


# ---------------------------------------------------------------------------
# Lifespan (startup / shutdown)
# ---------------------------------------------------------------------------

@asynccontextmanager
async def lifespan(app: FastAPI) -> AsyncIterator[None]:
    """Application startup and graceful shutdown."""
    global ollama, vector_store, _start_time

    settings = get_settings()

    # Configure logging
    logging.basicConfig(
        level=getattr(logging, settings.log_level.upper(), logging.INFO),
        format="%(asctime)s [%(levelname)s] %(name)s: %(message)s",
        datefmt="%Y-%m-%d %H:%M:%S",
    )

    _start_time = time.time()

    # Initialise Ollama client
    ollama = OllamaClient()
    ok = await ollama.health()
    if ok:
        logger.info("✓ Ollama is reachable at %s", settings.ollama_host)
    else:
        logger.warning("✗ Ollama is NOT reachable at %s — inference endpoints will fail", settings.ollama_host)

    # Initialise vector store
    vector_store = VectorStore(ollama=ollama)
    if vector_store.available:
        logger.info("✓ ChromaDB initialised at %s", settings.chromadb_path)
    else:
        logger.warning("✗ ChromaDB unavailable — RAG endpoints will fail")

    logger.info("termux-ai-stack API v%s ready on %s:%s", settings.api_version, settings.api_host, settings.api_port)

    yield  # ---- application runs here ----

    # Shutdown
    logger.info("Shutting down termux-ai-stack API…")
    await ollama.close()
    await vector_store.close()


# ---------------------------------------------------------------------------
# FastAPI app
# ---------------------------------------------------------------------------

settings = get_settings()

app = FastAPI(
    title="termux-ai-stack API",
    description=(
        "One-command AI development environment for Android via Termux. "
        "Provides inference, embeddings, RAG and model management."
    ),
    version=settings.api_version,
    lifespan=lifespan,
    docs_url="/docs",
    redoc_url="/redoc",
)

# -- Middleware (order matters: outermost first) ----------------------------
app.add_middleware(ErrorHandlerMiddleware)
app.add_middleware(RateLimitMiddleware)
app.add_middleware(APIKeyMiddleware)
app.add_middleware(LoggingMiddleware)
app.add_middleware(RequestIDMiddleware)
app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

def _error(status_code: int, error: str, detail: str = "", request_id: str = "") -> JSONResponse:
    """Return a consistent JSON error response."""
    return JSONResponse(
        status_code=status_code,
        content=ErrorDetail(error=error, detail=detail, request_id=request_id).model_dump(),
    )


# =========================================================================
# Health & Info
# =========================================================================

@app.get("/", summary="Welcome", tags=["Health"])
async def root() -> dict[str, str]:
    """Welcome page with a link to the interactive API docs."""
    return {
        "message": "Welcome to termux-ai-stack API",
        "docs": "/docs",
    }


@app.get("/health", response_model=HealthResponse, tags=["Health"])
async def health() -> HealthResponse:
    """Check health of backing services."""
    ollama_ok = await ollama.health()
    chroma_ok = vector_store.available

    services = [
        ServiceStatus(name="ollama", status="ok" if ollama_ok else "unavailable"),
        ServiceStatus(name="chromadb", status="ok" if chroma_ok else "unavailable"),
    ]
    overall = "ok" if all(s.status == "ok" for s in services) else "degraded"
    return HealthResponse(status=overall, services=services)


@app.get("/info", response_model=InfoResponse, tags=["Health"])
async def info() -> InfoResponse:
    """System and runtime information."""
    models_loaded: list[str] = []
    try:
        models = await ollama.list_models()
        models_loaded = [m.get("name", "") for m in models]
    except Exception:
        pass

    mem = psutil.virtual_memory()
    return InfoResponse(
        app=settings.app_name,
        version=settings.api_version,
        uptime_seconds=round(time.time() - _start_time, 2),
        device={
            "platform": platform.system(),
            "architecture": platform.machine(),
            "python": platform.python_version(),
            "cpu_count": psutil.cpu_count(),
            "ram_total_mb": round(mem.total / 1024 / 1024),
            "ram_available_mb": round(mem.available / 1024 / 1024),
        },
        models_loaded=models_loaded,
    )


@app.get("/version", response_model=VersionResponse, tags=["Health"])
async def version() -> VersionResponse:
    """Return the API version string."""
    return VersionResponse(version=settings.api_version)


# =========================================================================
# Inference — Generate
# =========================================================================

@app.post("/v1/generate", response_model=GenerateResponse, tags=["Inference"])
async def generate(body: GenerateRequest) -> GenerateResponse | StreamingResponse:
    """Generate text from a prompt via Ollama."""
    start = time.perf_counter()
    try:
        if body.stream:
            chunks = await ollama.generate(
                body.prompt,
                model=body.model,
                max_tokens=body.max_tokens,
                temperature=body.temperature,
                stream=True,
            )

            async def _stream() -> AsyncIterator[str]:
                import json as _json

                async for chunk in chunks:  # type: ignore[union-attr]
                    yield _json.dumps(chunk) + "\n"

            return StreamingResponse(_stream(), media_type="application/x-ndjson")

        result = await ollama.generate(
            body.prompt,
            model=body.model,
            max_tokens=body.max_tokens,
            temperature=body.temperature,
        )
        latency = (time.perf_counter() - start) * 1000
        return GenerateResponse(
            text=result.get("response", ""),
            model=body.model,
            tokens_used=result.get("eval_count", 0),
            latency_ms=round(latency, 2),
        )
    except OllamaError as exc:
        raise HTTPException(status_code=exc.status_code, detail=str(exc))


# =========================================================================
# Inference — Chat
# =========================================================================

@app.post("/v1/chat", response_model=ChatResponse, tags=["Inference"])
async def chat(body: ChatRequest) -> ChatResponse | StreamingResponse:
    """OpenAI-compatible chat completion."""
    start = time.perf_counter()
    messages = [m.model_dump() for m in body.messages]

    try:
        if body.stream:
            chunks = await ollama.chat(
                messages, model=body.model,
                max_tokens=body.max_tokens,
                temperature=body.temperature,
                stream=True,
            )

            async def _stream() -> AsyncIterator[str]:
                import json as _json

                async for chunk in chunks:  # type: ignore[union-attr]
                    yield _json.dumps(chunk) + "\n"

            return StreamingResponse(_stream(), media_type="application/x-ndjson")

        result = await ollama.chat(
            messages, model=body.model,
            max_tokens=body.max_tokens,
            temperature=body.temperature,
        )
        latency = (time.perf_counter() - start) * 1000
        msg = result.get("message", {})

        return ChatResponse(
            id=f"chatcmpl-{uuid.uuid4().hex[:12]}",
            model=body.model,
            choices=[
                ChatChoice(
                    index=0,
                    message=ChatMessage(
                        role=msg.get("role", "assistant"),
                        content=msg.get("content", ""),
                    ),
                )
            ],
            usage=ChatUsage(
                prompt_tokens=result.get("prompt_eval_count", 0),
                completion_tokens=result.get("eval_count", 0),
                total_tokens=result.get("prompt_eval_count", 0) + result.get("eval_count", 0),
            ),
            latency_ms=round(latency, 2),
        )
    except OllamaError as exc:
        raise HTTPException(status_code=exc.status_code, detail=str(exc))


# =========================================================================
# Embeddings
# =========================================================================

@app.post("/v1/embeddings", response_model=EmbeddingResponse, tags=["Inference"])
async def embeddings(body: EmbeddingRequest) -> EmbeddingResponse:
    """Generate embeddings for text input."""
    try:
        result = await ollama.embeddings(body.input, model=body.model)
        embs = result.get("embeddings", [])
        dims = len(embs[0]) if embs else 0

        # If single string input, return flat embedding
        if isinstance(body.input, str):
            return EmbeddingResponse(
                embedding=embs[0] if embs else [],
                model=body.model,
                dimensions=dims,
            )
        return EmbeddingResponse(embedding=embs, model=body.model, dimensions=dims)
    except OllamaError as exc:
        raise HTTPException(status_code=exc.status_code, detail=str(exc))


# =========================================================================
# RAG
# =========================================================================

@app.post("/v1/rag/ingest", response_model=RAGIngestResponse, tags=["RAG"])
async def rag_ingest(body: RAGIngestRequest) -> RAGIngestResponse:
    """Ingest documents into the vector store."""
    try:
        count = await vector_store.add_documents(
            documents=body.documents,
            collection_name=body.collection,
            metadata=body.metadata,
        )
        return RAGIngestResponse(inserted=count, collection=body.collection)
    except (VectorStoreError, OllamaError) as exc:
        raise HTTPException(status_code=502, detail=str(exc))


@app.post("/v1/rag/query", response_model=RAGQueryResponse, tags=["RAG"])
async def rag_query(body: RAGQueryRequest) -> RAGQueryResponse:
    """Query the vector store and generate an answer with RAG."""
    start = time.perf_counter()
    try:
        hits = await vector_store.query(
            query_text=body.query,
            collection_name=body.collection,
            top_k=body.top_k,
        )

        # Build context from retrieved documents
        context_parts = [h["text"] for h in hits]
        context = "\n\n".join(context_parts)

        rag_prompt = (
            f"Use the following context to answer the question.\n\n"
            f"Context:\n{context}\n\n"
            f"Question: {body.query}\n\n"
            f"Answer:"
        )

        result = await ollama.generate(rag_prompt, model=settings.default_model)
        latency = (time.perf_counter() - start) * 1000

        sources = [
            RAGSource(text=h["text"], score=h["score"], metadata=h.get("metadata", {}))
            for h in hits
        ]

        return RAGQueryResponse(
            answer=result.get("response", ""),
            sources=sources,
            latency_ms=round(latency, 2),
        )
    except (VectorStoreError, OllamaError) as exc:
        raise HTTPException(status_code=502, detail=str(exc))


@app.get("/v1/rag/collections", response_model=list[CollectionInfo], tags=["RAG"])
async def rag_list_collections() -> list[CollectionInfo]:
    """List all vector-store collections."""
    try:
        cols = vector_store.list_collections()
        return [CollectionInfo(name=c["name"], count=c["count"]) for c in cols]
    except VectorStoreError as exc:
        raise HTTPException(status_code=502, detail=str(exc))


@app.delete("/v1/rag/collections/{name}", status_code=status.HTTP_204_NO_CONTENT, tags=["RAG"])
async def rag_delete_collection(name: str) -> None:
    """Delete a vector-store collection by name."""
    try:
        vector_store.delete_collection(name)
    except VectorStoreError as exc:
        raise HTTPException(status_code=404, detail=str(exc))


# =========================================================================
# Models
# =========================================================================

@app.get("/v1/models", response_model=list[ModelInfo], tags=["Models"])
async def list_models() -> list[ModelInfo]:
    """List locally available Ollama models."""
    try:
        models = await ollama.list_models()
        return [
            ModelInfo(
                name=m.get("name", ""),
                size=_fmt_bytes(m.get("size", 0)),
                modified_at=m.get("modified_at", ""),
                digest=m.get("digest", "")[:12],
            )
            for m in models
        ]
    except OllamaError as exc:
        raise HTTPException(status_code=exc.status_code, detail=str(exc))


@app.post("/v1/models/pull", response_model=ModelPullResponse, tags=["Models"])
async def pull_model(body: ModelPullRequest) -> ModelPullResponse:
    """Pull (download) a model from the Ollama library."""
    try:
        await ollama.pull_model(body.model)
        return ModelPullResponse(model=body.model, status="success")
    except OllamaError as exc:
        raise HTTPException(status_code=exc.status_code, detail=str(exc))


# =========================================================================
# Stats
# =========================================================================

@app.get("/v1/stats", response_model=StatsResponse, tags=["Stats"])
async def get_stats() -> StatsResponse:
    """Return API usage statistics."""
    snap = stats.snapshot()
    return StatsResponse(**snap)


# =========================================================================
# Helpers
# =========================================================================

def _fmt_bytes(n: int) -> str:
    """Format byte count into a human-readable string."""
    for unit in ("B", "KB", "MB", "GB", "TB"):
        if abs(n) < 1024:
            return f"{n:.1f} {unit}"
        n //= 1024  # type: ignore[assignment]
    return f"{n:.1f} PB"
