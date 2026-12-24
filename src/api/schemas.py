"""Pydantic request / response schemas for the termux-ai-stack API.

Every model carries `json_schema_extra` examples so OpenAPI /docs
renders useful try-it-out payloads.
"""

from __future__ import annotations

import time
from typing import Any

from pydantic import AliasChoices, BaseModel, Field, model_validator

# ---------------------------------------------------------------------------
# Inference – Generate
# ---------------------------------------------------------------------------

class GenerateRequest(BaseModel):
    """Request body for ``POST /v1/generate``."""

    prompt: str = Field(..., min_length=1, description="The prompt to generate from")
    model: str | None = Field(default=None, description="Ollama model name (server default if omitted)")
    max_tokens: int = Field(default=256, ge=1, le=4096, description="Maximum tokens to generate")
    temperature: float = Field(default=0.7, ge=0.0, le=2.0, description="Sampling temperature")
    stream: bool = Field(default=False, description="Enable streaming response")

    model_config = {
        "json_schema_extra": {
            "examples": [
                {
                    "prompt": "Explain quantum computing in simple terms.",
                    "model": "phi3:mini",
                    "max_tokens": 256,
                    "temperature": 0.7,
                    "stream": False,
                }
            ]
        }
    }


class GenerateResponse(BaseModel):
    """Response body for ``POST /v1/generate``."""

    text: str
    model: str
    tokens_used: int = 0
    latency_ms: float = 0.0


# ---------------------------------------------------------------------------
# Inference – Chat (OpenAI-compatible)
# ---------------------------------------------------------------------------

class ChatMessage(BaseModel):
    """A single chat message."""

    role: str = Field(..., pattern="^(system|user|assistant)$")
    content: str = Field(..., min_length=1)


class ChatRequest(BaseModel):
    """Request body for ``POST /v1/chat``."""

    messages: list[ChatMessage] = Field(..., min_length=1)
    model: str | None = Field(default=None)
    max_tokens: int = Field(
        default=256,
        ge=1,
        le=4096,
        validation_alias=AliasChoices("max_tokens", "max_completion_tokens"),
    )
    temperature: float = Field(default=0.7, ge=0.0, le=2.0)
    stream: bool = Field(default=False)

    model_config = {
        "json_schema_extra": {
            "examples": [
                {
                    "messages": [{"role": "user", "content": "Hello!"}],
                    "model": "phi3:mini",
                }
            ]
        }
    }


class ChatReply(BaseModel):
    """The assistant's message. Unlike a request message it may be empty."""

    role: str = "assistant"
    content: str = ""


class ChatChoice(BaseModel):
    """A single chat completion choice."""

    index: int = 0
    message: ChatReply
    finish_reason: str = "stop"


class ChatUsage(BaseModel):
    """Token usage info."""

    prompt_tokens: int = 0
    completion_tokens: int = 0
    total_tokens: int = 0


class ChatResponse(BaseModel):
    """OpenAI-compatible chat completion response."""

    id: str = ""
    object: str = "chat.completion"
    created: int = Field(default_factory=lambda: int(time.time()))
    model: str = ""
    choices: list[ChatChoice] = []
    usage: ChatUsage = ChatUsage()
    latency_ms: float = 0.0


# ---------------------------------------------------------------------------
# Embeddings
# ---------------------------------------------------------------------------

class EmbeddingRequest(BaseModel):
    """Request body for ``POST /v1/embeddings``."""

    input: str | list[str] = Field(..., min_length=1, description="Text(s) to embed")
    model: str | None = Field(default=None)

    model_config = {
        "json_schema_extra": {
            "examples": [
                {"input": "Termux is a terminal emulator for Android.", "model": "all-minilm"}
            ]
        }
    }


class EmbeddingItem(BaseModel):
    """One vector, in the shape OpenAI clients expect."""

    object: str = "embedding"
    index: int = 0
    embedding: list[float] = []


class EmbeddingResponse(BaseModel):
    """Response body for ``POST /v1/embeddings``.

    ``object``, ``data`` and ``usage`` follow the OpenAI format; ``embedding``
    and ``dimensions`` are the shorthand this API has always returned.
    """

    object: str = "list"
    data: list[EmbeddingItem] = []
    usage: dict[str, int] = {}
    embedding: list[list[float]] | list[float] = []
    model: str = ""
    dimensions: int = 0


# ---------------------------------------------------------------------------
# RAG
# ---------------------------------------------------------------------------

class RAGIngestRequest(BaseModel):
    """Request body for ``POST /v1/rag/ingest``."""

    documents: list[str] = Field(..., min_length=1)
    metadata: list[dict[str, Any]] | None = None
    collection: str = Field(default="default", min_length=1)

    @model_validator(mode="after")
    def _metadata_matches_documents(self) -> RAGIngestRequest:
        if self.metadata is not None and len(self.metadata) != len(self.documents):
            raise ValueError("metadata must have one entry per document")
        return self

    model_config = {
        "json_schema_extra": {
            "examples": [
                {
                    "documents": ["Termux runs on Android.", "FastAPI is fast."],
                    "collection": "default",
                }
            ]
        }
    }


class RAGIngestResponse(BaseModel):
    """Response for document ingestion."""

    inserted: int = 0
    collection: str = ""


class RAGQueryRequest(BaseModel):
    """Request body for ``POST /v1/rag/query``."""

    query: str = Field(..., min_length=1)
    collection: str = Field(default="default")
    top_k: int = Field(default=3, ge=1, le=20)

    model_config = {
        "json_schema_extra": {
            "examples": [
                {"query": "What is Termux?", "collection": "default", "top_k": 3}
            ]
        }
    }


class RAGSource(BaseModel):
    """A single retrieved source document."""

    text: str
    score: float = 0.0
    metadata: dict[str, Any] = {}


class RAGQueryResponse(BaseModel):
    """Response body for ``POST /v1/rag/query``."""

    answer: str = ""
    sources: list[RAGSource] = []
    latency_ms: float = 0.0


class CollectionInfo(BaseModel):
    """Metadata about a vector collection."""

    name: str
    count: int = 0


# ---------------------------------------------------------------------------
# Models
# ---------------------------------------------------------------------------

class ModelInfo(BaseModel):
    """Summary info for an available model."""

    name: str
    size: str = ""
    size_bytes: int = 0
    modified_at: str = ""
    digest: str = ""
    parameter_size: str = ""
    quantization: str = ""


class ModelPullRequest(BaseModel):
    """Request body for ``POST /v1/models/pull``."""

    model: str = Field(..., min_length=1)

    model_config = {
        "json_schema_extra": {"examples": [{"model": "phi3:mini"}]}
    }


class ModelPullResponse(BaseModel):
    """Response for model pull."""

    model: str
    status: str = "success"


# ---------------------------------------------------------------------------
# Health / Info / Stats
# ---------------------------------------------------------------------------

class ServiceStatus(BaseModel):
    """Health status of a backing service."""

    name: str
    status: str = "unknown"  # ok | degraded | unavailable


class HealthResponse(BaseModel):
    """Response for ``GET /health``."""

    status: str = "ok"
    services: list[ServiceStatus] = []


class InfoResponse(BaseModel):
    """Response for ``GET /info``."""

    app: str = "termux-ai-stack"
    version: str = ""
    uptime_seconds: float = 0.0
    device: dict[str, Any] = {}
    models_loaded: list[str] = []


class VersionResponse(BaseModel):
    """Response for ``GET /version``."""

    version: str


class StatsResponse(BaseModel):
    """Response for ``GET /v1/stats``."""

    total_requests: int = 0
    average_latency_ms: float = 0.0
    total_errors: int = 0
    requests_per_endpoint: dict[str, int] = {}
    uptime_seconds: float = 0.0
