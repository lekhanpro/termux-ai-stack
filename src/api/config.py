"""Configuration management for termux-ai-stack API server.

Loads settings from environment variables with sensible defaults
optimized for Termux on Android.
"""

from __future__ import annotations

import os
from pathlib import Path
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
        description="Max retry attempts for failed Ollama requests",
    )

    # ChromaDB
    chromadb_path: str = Field(
        default=os.path.expanduser("~/.termux-ai-stack/chromadb"),
        description="Persistent storage path for ChromaDB",
    )

    # API server
    api_host: str = Field(default="0.0.0.0", description="Bind host")
    api_port: int = Field(default=8000, description="Bind port")
    api_key: str | None = Field(
        default=None,
        description="Optional API key for authentication (X-API-Key header)",
    )

    # Rate limiting
    rate_limit: int = Field(
        default=60,
        description="Max requests per minute per client IP",
    )

    # Logging
    log_level: str = Field(default="INFO", description="Python log level")
    log_file: str = Field(
        default=os.path.expanduser("~/.termux-ai-stack/api.log"),
        description="Log file path",
    )

    # Metadata
    api_version: str = "0.1.0"
    app_name: str = "termux-ai-stack"

    # Default model
    default_model: str = Field(
        default="phi3",
        description="Default model for inference if none specified",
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
