"""Async Ollama API client with retry logic and streaming support.

Wraps the Ollama REST API (``/api/generate``, ``/api/chat``, etc.)
using ``httpx.AsyncClient`` for non-blocking I/O.
"""

from __future__ import annotations

import asyncio
import logging
from typing import Any, AsyncIterator

import httpx

from config import get_settings

logger = logging.getLogger(__name__)


class OllamaError(Exception):
    """Raised when the Ollama API returns an error."""

    def __init__(self, message: str, status_code: int = 500) -> None:
        super().__init__(message)
        self.status_code = status_code


class OllamaClient:
    """Async HTTP client for the Ollama inference server."""

    def __init__(
        self,
        base_url: str | None = None,
        timeout: float | None = None,
        max_retries: int | None = None,
    ) -> None:
        settings = get_settings()
        self.base_url = (base_url or settings.ollama_host).rstrip("/")
        self.timeout = timeout or settings.ollama_timeout
        self.max_retries = max_retries or settings.ollama_max_retries
        self._client: httpx.AsyncClient | None = None

    async def _get_client(self) -> httpx.AsyncClient:
        """Lazily create and return the shared HTTP client."""
        if self._client is None or self._client.is_closed:
            self._client = httpx.AsyncClient(
                base_url=self.base_url,
                timeout=httpx.Timeout(self.timeout, connect=10.0),
            )
        return self._client

    async def close(self) -> None:
        """Close the underlying HTTP client."""
        if self._client and not self._client.is_closed:
            await self._client.aclose()
            self._client = None

    # ------------------------------------------------------------------
    # Internal helpers
    # ------------------------------------------------------------------

    async def _request(
        self,
        method: str,
        path: str,
        *,
        json: dict[str, Any] | None = None,
    ) -> dict[str, Any]:
        """Execute an HTTP request with exponential-backoff retries."""
        client = await self._get_client()
        last_exc: Exception | None = None

        for attempt in range(1, self.max_retries + 1):
            try:
                response = await client.request(method, path, json=json)
                if response.status_code >= 400:
                    body = response.text
                    raise OllamaError(
                        f"Ollama {method} {path} returned {response.status_code}: {body}",
                        status_code=response.status_code,
                    )
                return response.json()
            except (httpx.ConnectError, httpx.ReadTimeout, httpx.WriteTimeout) as exc:
                last_exc = exc
                wait = min(2 ** attempt, 16)
                logger.warning(
                    "Ollama request %s %s attempt %d/%d failed: %s – retrying in %ds",
                    method, path, attempt, self.max_retries, exc, wait,
                )
                await asyncio.sleep(wait)
            except OllamaError:
                raise
            except Exception as exc:
                last_exc = exc
                break

        raise OllamaError(
            f"Ollama unreachable after {self.max_retries} attempts: {last_exc}",
            status_code=503,
        )

    async def _stream_request(
        self,
        path: str,
        payload: dict[str, Any],
    ) -> AsyncIterator[dict[str, Any]]:
        """Yield JSON chunks from a streaming Ollama response."""
        client = await self._get_client()
        try:
            async with client.stream("POST", path, json=payload) as response:
                if response.status_code >= 400:
                    body = await response.aread()
                    raise OllamaError(
                        f"Ollama stream {path} returned {response.status_code}: {body.decode()}",
                        status_code=response.status_code,
                    )
                import json as _json

                async for line in response.aiter_lines():
                    line = line.strip()
                    if line:
                        yield _json.loads(line)
        except OllamaError:
            raise
        except Exception as exc:
            raise OllamaError(f"Stream error: {exc}", status_code=502) from exc

    # ------------------------------------------------------------------
    # Public API
    # ------------------------------------------------------------------

    async def health(self) -> bool:
        """Return ``True`` if Ollama is reachable."""
        try:
            client = await self._get_client()
            resp = await client.get("/", timeout=5.0)
            return resp.status_code == 200
        except Exception:
            return False

    async def generate(
        self,
        prompt: str,
        model: str = "phi3",
        *,
        max_tokens: int = 256,
        temperature: float = 0.7,
        stream: bool = False,
    ) -> dict[str, Any] | AsyncIterator[dict[str, Any]]:
        """Generate text from a prompt.

        When *stream* is ``True`` an async iterator of partial chunks
        is returned instead of the full response dict.
        """
        payload: dict[str, Any] = {
            "model": model,
            "prompt": prompt,
            "stream": stream,
            "options": {
                "num_predict": max_tokens,
                "temperature": temperature,
            },
        }
        if stream:
            return self._stream_request("/api/generate", payload)
        return await self._request("POST", "/api/generate", json=payload)

    async def chat(
        self,
        messages: list[dict[str, str]],
        model: str = "phi3",
        *,
        max_tokens: int = 256,
        temperature: float = 0.7,
        stream: bool = False,
    ) -> dict[str, Any] | AsyncIterator[dict[str, Any]]:
        """Chat completion.

        *messages* should be a list of ``{"role": ..., "content": ...}`` dicts.
        """
        payload: dict[str, Any] = {
            "model": model,
            "messages": messages,
            "stream": stream,
            "options": {
                "num_predict": max_tokens,
                "temperature": temperature,
            },
        }
        if stream:
            return self._stream_request("/api/chat", payload)
        return await self._request("POST", "/api/chat", json=payload)

    async def embeddings(
        self,
        text: str | list[str],
        model: str = "phi3",
    ) -> dict[str, Any]:
        """Generate embeddings for the given text(s).

        Ollama ``/api/embed`` accepts both single strings and lists.
        """
        payload: dict[str, Any] = {"model": model, "input": text}
        return await self._request("POST", "/api/embed", json=payload)

    async def list_models(self) -> list[dict[str, Any]]:
        """Return a list of locally available models."""
        data = await self._request("GET", "/api/tags")
        return data.get("models", [])

    async def pull_model(self, model: str) -> dict[str, Any]:
        """Pull (download) a model by name."""
        return await self._request(
            "POST", "/api/pull", json={"name": model, "stream": False}
        )
