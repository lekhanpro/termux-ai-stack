"""termux-ai-stack — FastAPI inference server.

Provides text generation, chat, embeddings, RAG and model management
backed by Ollama and ChromaDB, optimized for Android / Termux.
"""

from __future__ import annotations

import json
import logging
import platform
import time
import uuid
from collections.abc import AsyncIterator
from contextlib import asynccontextmanager
from typing import Any

import psutil
from fastapi import FastAPI, HTTPException, status
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import StreamingResponse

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
    ChatReply,
    ChatRequest,
    ChatResponse,
    ChatUsage,
    CollectionInfo,
    EmbeddingItem,
    EmbeddingRequest,
    EmbeddingResponse,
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
    # httpx reports every request to Ollama and ChromaDB, health checks included
    if settings.log_level.upper() != "DEBUG":
        logging.getLogger("httpx").setLevel(logging.WARNING)

    _start_time = time.time()

    # Initialise Ollama client
    ollama = OllamaClient()
    if await ollama.health():
        logger.info("✓ Ollama is reachable at %s", settings.ollama_host)
    else:
        logger.warning("✗ Ollama is NOT reachable at %s — inference endpoints will fail", settings.ollama_host)

    # Initialise vector store
    vector_store = VectorStore(ollama=ollama)
    if await vector_store.available():
        logger.info("✓ ChromaDB ready at %s", settings.chromadb_url or settings.chromadb_path)
    else:
        logger.warning("✗ ChromaDB unavailable — RAG endpoints will fail")

    logger.info("termux-ai-stack API v%s ready on %s:%s", settings.api_version, settings.api_host, settings.api_port)

    yield  # ---- application runs here ----

    # Shutdown
    logger.info("Shutting down termux-ai-stack API…")
    await ollama.close()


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

# -- Middleware (the last one added runs first) ------------------------------
app.add_middleware(ErrorHandlerMiddleware)
app.add_middleware(RateLimitMiddleware)
app.add_middleware(APIKeyMiddleware)
app.add_middleware(LoggingMiddleware)
app.add_middleware(RequestIDMiddleware)
app.add_middleware(
    CORSMiddleware,
    # Any website open in the phone's browser can send requests to localhost, so
    # other origins must be allowed explicitly.
    allow_origins=[o.strip() for o in settings.cors_origins.split(",") if o.strip()],
    allow_origin_regex=r"https?://(localhost|127\.0\.0\.1)(:\d+)?",
    allow_methods=["*"],
    allow_headers=["*"],
)


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

def _http_error(exc: OllamaError | VectorStoreError) -> HTTPException:
    """Translate a backend failure into an HTTP error."""
    return HTTPException(status_code=exc.status_code, detail=str(exc))


async def _ndjson(chunks: AsyncIterator[dict[str, Any]]) -> AsyncIterator[str]:
    """Pass Ollama's chunks through as newline-delimited JSON."""
    try:
        async for chunk in chunks:
            yield json.dumps(chunk) + "\n"
    except OllamaError as exc:  # the 200 status is already sent
        yield json.dumps({"error": str(exc)}) + "\n"


async def _openai_sse(chunks: AsyncIterator[dict[str, Any]], model: str) -> AsyncIterator[str]:
    """Convert Ollama chat chunks to OpenAI ``chat.completion.chunk`` events."""
    base = {
        "id": f"chatcmpl-{uuid.uuid4().hex[:12]}",
        "object": "chat.completion.chunk",
        "created": int(time.time()),
        "model": model,
    }
    try:
        async for chunk in chunks:
            text = chunk.get("message", {}).get("content", "")
            choice = {
                "index": 0,
                "delta": {"role": "assistant", "content": text} if text else {},
                "finish_reason": chunk.get("done_reason", "stop") if chunk.get("done") else None,
            }
            yield f"data: {json.dumps({**base, 'choices': [choice]})}\n\n"
    except OllamaError as exc:
        yield f"data: {json.dumps({'error': {'message': str(exc)}})}\n\n"
        return
    yield "data: [DONE]\n\n"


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
    chroma_ok = await vector_store.available()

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
    except OllamaError as exc:
        logger.debug("Model list unavailable: %s", exc)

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
    model = body.model or settings.default_model
    try:
        if body.stream:
            chunks = await ollama.generate(
                body.prompt,
                model=model,
                max_tokens=body.max_tokens,
                temperature=body.temperature,
                stream=True,
            )
            return StreamingResponse(_ndjson(chunks), media_type="application/x-ndjson")

        result = await ollama.generate(
            body.prompt,
            model=model,
            max_tokens=body.max_tokens,
            temperature=body.temperature,
        )
        latency = (time.perf_counter() - start) * 1000
        return GenerateResponse(
            text=result.get("response", ""),
            model=model,
            tokens_used=result.get("eval_count", 0),
            latency_ms=round(latency, 2),
        )
    except OllamaError as exc:
        raise _http_error(exc) from exc


# =========================================================================
# Inference — Chat
# =========================================================================

async def _chat(body: ChatRequest, model: str) -> ChatResponse:
    """Run a non-streaming chat completion."""
    start = time.perf_counter()
    result = await ollama.chat(
        [m.model_dump() for m in body.messages],
        model=model,
        max_tokens=body.max_tokens,
        temperature=body.temperature,
    )
    msg = result.get("message", {})
    prompt_tokens = result.get("prompt_eval_count", 0)
    completion_tokens = result.get("eval_count", 0)
    return ChatResponse(
        id=f"chatcmpl-{uuid.uuid4().hex[:12]}",
        model=model,
        choices=[
            ChatChoice(
                message=ChatReply(
                    role=msg.get("role", "assistant"), content=msg.get("content", "")
                ),
                finish_reason=result.get("done_reason") or "stop",
            )
        ],
        usage=ChatUsage(
            prompt_tokens=prompt_tokens,
            completion_tokens=completion_tokens,
            total_tokens=prompt_tokens + completion_tokens,
        ),
        latency_ms=round((time.perf_counter() - start) * 1000, 2),
    )


async def _chat_stream(body: ChatRequest, model: str) -> AsyncIterator[dict[str, Any]]:
    return await ollama.chat(
        [m.model_dump() for m in body.messages],
        model=model,
        max_tokens=body.max_tokens,
        temperature=body.temperature,
        stream=True,
    )


@app.post("/v1/chat", response_model=ChatResponse, tags=["Inference"])
async def chat(body: ChatRequest) -> ChatResponse | StreamingResponse:
    """Chat completion. With ``stream`` it sends Ollama's chunks as NDJSON."""
    model = body.model or settings.default_model
    try:
        if body.stream:
            chunks = await _chat_stream(body, model)
            return StreamingResponse(_ndjson(chunks), media_type="application/x-ndjson")
        return await _chat(body, model)
    except OllamaError as exc:
        raise _http_error(exc) from exc


@app.post("/v1/chat/completions", response_model=ChatResponse, tags=["Inference"])
async def chat_completions(body: ChatRequest) -> ChatResponse | StreamingResponse:
    """Chat completion for OpenAI clients. With ``stream`` it sends OpenAI-style SSE."""
    model = body.model or settings.default_model
    try:
        if body.stream:
            chunks = await _chat_stream(body, model)
            return StreamingResponse(_openai_sse(chunks, model), media_type="text/event-stream")
        return await _chat(body, model)
    except OllamaError as exc:
        raise _http_error(exc) from exc


# =========================================================================
# Embeddings
# =========================================================================

@app.post("/v1/embeddings", response_model=EmbeddingResponse, tags=["Inference"])
async def embeddings(body: EmbeddingRequest) -> EmbeddingResponse:
    """Generate embeddings for text input."""
    model = body.model or settings.embedding_model
    try:
        result = await ollama.embeddings(body.input, model=model)
        embs = result.get("embeddings", [])
        tokens = result.get("prompt_eval_count", 0)
        first = embs[0] if embs else []
        return EmbeddingResponse(
            data=[EmbeddingItem(index=i, embedding=e) for i, e in enumerate(embs)],
            usage={"prompt_tokens": tokens, "total_tokens": tokens},
            # Shorthand: a flat vector for a single string, otherwise one per input
            embedding=first if isinstance(body.input, str) else embs,
            model=model,
            dimensions=len(first),
        )
    except OllamaError as exc:
        raise _http_error(exc) from exc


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
        raise _http_error(exc) from exc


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

        result = await ollama.generate(rag_prompt)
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
        raise _http_error(exc) from exc


@app.get("/v1/rag/collections", response_model=list[CollectionInfo], tags=["RAG"])
async def rag_list_collections() -> list[CollectionInfo]:
    """List all vector-store collections."""
    try:
        cols = await vector_store.list_collections()
        return [CollectionInfo(name=c["name"], count=c["count"]) for c in cols]
    except VectorStoreError as exc:
        raise _http_error(exc) from exc


@app.delete("/v1/rag/collections/{name}", status_code=status.HTTP_204_NO_CONTENT, tags=["RAG"])
async def rag_delete_collection(name: str) -> None:
    """Delete a vector-store collection by name."""
    try:
        await vector_store.delete_collection(name)
    except VectorStoreError as exc:
        raise _http_error(exc) from exc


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
                size_bytes=m.get("size", 0),
                modified_at=m.get("modified_at", ""),
                digest=m.get("digest", "")[:12],
                parameter_size=(m.get("details") or {}).get("parameter_size", ""),
                quantization=(m.get("details") or {}).get("quantization_level", ""),
            )
            for m in models
        ]
    except OllamaError as exc:
        raise _http_error(exc) from exc


@app.post("/v1/models/pull", response_model=ModelPullResponse, tags=["Models"])
async def pull_model(body: ModelPullRequest) -> ModelPullResponse:
    """Pull (download) a model from the Ollama library."""
    try:
        await ollama.pull_model(body.model)
        return ModelPullResponse(model=body.model, status="success")
    except OllamaError as exc:
        raise _http_error(exc) from exc


# Model names may contain slashes ("hf.co/user/model:tag"), hence ``:path``.
@app.delete("/v1/models/{name:path}", status_code=status.HTTP_204_NO_CONTENT, tags=["Models"])
async def delete_model(name: str) -> None:
    """Delete a local model."""
    try:
        await ollama.delete_model(name)
    except OllamaError as exc:
        raise _http_error(exc) from exc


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

def _fmt_bytes(n: float) -> str:
    """Format byte count into a human-readable string."""
    for unit in ("B", "KB", "MB", "GB", "TB"):
        if abs(n) < 1024:
            return f"{n:.1f} {unit}"
        n /= 1024
    return f"{n:.1f} PB"
