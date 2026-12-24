"""Configuration management for termux-ai-stack API server.

Loads settings from environment variables with sensible defaults
optimized for Termux on Android.
"""

from __future__ import annotations

import os
from functools import lru_cache

from pydantic import Field
from pydantic_settings import BaseSettings


class Settings(BaseSettings):
    """Application settings loaded from environment variables."""

    # Ollama
    ollama_host: str = Field(
        default="http://localhost:11434",
        description="Ollama API base URL",
    )
    ollama_timeout: float = Field(
        default=120.0,
        description="Timeout in seconds for Ollama requests",
    )
    ollama_max_retries: int = Field(
        default=3,
        ge=1,
        description="Max connection attempts for Ollama requests",
    )

    # ChromaDB
    chromadb_url: str | None = Field(
        default=None,
        description=(
            "URL of a running ChromaDB server, e.g. http://127.0.0.1:8100. "
            "When unset, ChromaDB runs embedded in this process."
        ),
    )
    chromadb_path: str = Field(
        default=os.path.expanduser("~/.termux-ai-stack/chromadb/data"),
        description="Storage path for embedded ChromaDB (ignored when chromadb_url is set)",
    )

    # API server
    api_host: str = Field(
        default="127.0.0.1",
        description="Bind host. Use 0.0.0.0 to serve your network, together with api_key.",
    )
    api_port: int = Field(default=8000, description="Bind port")
    api_key: str | None = Field(
        default=None,
        description="Optional API key (X-API-Key header or Authorization: Bearer)",
    )
    cors_origins: str = Field(
        default="",
        description=(
            "Comma-separated browser origins allowed to call the API, or * for any. "
            "Pages served from localhost are always allowed."
        ),
    )

    # Rate limiting
    rate_limit: int = Field(
        default=60,
        ge=1,
        description="Max requests per minute per client IP",
    )

    # Logging
    log_level: str = Field(default="INFO", description="Python log level")

    # Metadata
    api_version: str = "1.0.0"
    app_name: str = "termux-ai-stack"

    # Models
    default_model: str = Field(
        default="phi3:mini",
        description="Model used for inference when a request does not name one",
    )
    embedding_model: str = Field(
        default="all-minilm",
        description="Model used for embeddings and RAG when a request does not name one",
    )

    model_config = {
        "env_prefix": "TERMUX_AI_",
        "env_file": ".env",
        "env_file_encoding": "utf-8",
        "extra": "ignore",
    }


@lru_cache(maxsize=1)
def get_settings() -> Settings:
    """Return cached application settings singleton."""
    return Settings()
