"""Async Ollama API client with retry logic and streaming support.

Wraps the Ollama REST API (``/api/generate``, ``/api/chat``, etc.)
using ``httpx.AsyncClient`` for non-blocking I/O.
"""

from __future__ import annotations

import asyncio
import json as jsonlib
import logging
from collections.abc import AsyncIterator
from typing import Any

import httpx

from config import get_settings

logger = logging.getLogger(__name__)


def _error_text(body: str) -> str:
    """Extract the message from an Ollama error body (``{"error": "..."}``)."""
    try:
        return str(jsonlib.loads(body)["error"])
    except (ValueError, KeyError, TypeError):
        return body.strip() or "Ollama returned an error"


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
        self.default_model = settings.default_model
        self.embedding_model = settings.embedding_model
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
        timeout: httpx.Timeout | None = None,
    ) -> dict[str, Any]:
        """Execute an HTTP request, retrying while Ollama refuses connections.

        Only failed connections are retried. A timeout is not: the model may
        still be generating, and sending the prompt again would start a second
        run on a device that is already too slow for the first.
        """
        client = await self._get_client()
        extra: dict[str, Any] = {} if timeout is None else {"timeout": timeout}

        for attempt in range(1, self.max_retries + 1):
            try:
                response = await client.request(method, path, json=json, **extra)
                break
            except (httpx.ConnectError, httpx.ConnectTimeout) as exc:
                if attempt == self.max_retries:
                    raise OllamaError(
                        f"Cannot reach Ollama at {self.base_url}: {exc}", status_code=503
                    ) from exc
                wait = 0.25 * 2 ** (attempt - 1)
                logger.warning(
                    "Ollama request %s %s attempt %d/%d failed: %s – retrying in %.2fs",
                    method, path, attempt, self.max_retries, exc, wait,
                )
                await asyncio.sleep(wait)
            except httpx.TimeoutException as exc:
                raise OllamaError(
                    f"Ollama did not answer {path} within {self.timeout:.0f}s", status_code=504
                ) from exc
            except httpx.HTTPError as exc:
                raise OllamaError(f"Ollama request {path} failed: {exc}", status_code=502) from exc

        if response.status_code >= 400:
            raise OllamaError(_error_text(response.text), status_code=response.status_code)
        if not response.content:  # e.g. DELETE /api/delete
            return {}
        try:
            data = response.json()
        except ValueError as exc:
            raise OllamaError(f"Ollama sent an invalid response to {path}", status_code=502) from exc
        if isinstance(data, dict) and data.get("error"):
            raise OllamaError(str(data["error"]), status_code=502)
        return data

    async def _stream_request(
        self,
        path: str,
        payload: dict[str, Any],
    ) -> AsyncIterator[dict[str, Any]]:
        """Return JSON chunks from a streaming Ollama response.

        Waits for the first chunk, so an unreachable server or an unknown model
        raises here, while the caller can still answer with an error status.
        """
        chunks = self._iter_stream(path, payload)
        try:
            first = await anext(chunks)
        except StopAsyncIteration:
            raise OllamaError("Ollama returned an empty stream", status_code=502) from None

        async def _rest() -> AsyncIterator[dict[str, Any]]:
            yield first
            async for chunk in chunks:
                yield chunk

        return _rest()

    async def _iter_stream(
        self,
        path: str,
        payload: dict[str, Any],
    ) -> AsyncIterator[dict[str, Any]]:
        """Yield parsed chunks as they arrive."""
        client = await self._get_client()
        try:
            async with client.stream("POST", path, json=payload) as response:
                if response.status_code >= 400:
                    body = await response.aread()
                    raise OllamaError(
                        _error_text(body.decode(errors="replace")),
                        status_code=response.status_code,
                    )
                async for line in response.aiter_lines():
                    if not line.strip():
                        continue
                    chunk = jsonlib.loads(line)
                    if chunk.get("error"):
                        raise OllamaError(str(chunk["error"]), status_code=502)
                    yield chunk
        except (httpx.ConnectError, httpx.ConnectTimeout) as exc:
            raise OllamaError(
                f"Cannot reach Ollama at {self.base_url}: {exc}", status_code=503
            ) from exc
        except (httpx.HTTPError, ValueError) as exc:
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
        except httpx.HTTPError:
            return False

    async def generate(
        self,
        prompt: str,
        model: str | None = None,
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
            "model": model or self.default_model,
            "prompt": prompt,
            "stream": stream,
            "options": {
                "num_predict": max_tokens,
                "temperature": temperature,
            },
        }
        if stream:
            return await self._stream_request("/api/generate", payload)
        return await self._request("POST", "/api/generate", json=payload)

    async def chat(
        self,
        messages: list[dict[str, str]],
        model: str | None = None,
        *,
        max_tokens: int = 256,
        temperature: float = 0.7,
        stream: bool = False,
    ) -> dict[str, Any] | AsyncIterator[dict[str, Any]]:
        """Chat completion.

        *messages* should be a list of ``{"role": ..., "content": ...}`` dicts.
        """
        payload: dict[str, Any] = {
            "model": model or self.default_model,
            "messages": messages,
            "stream": stream,
            "options": {
                "num_predict": max_tokens,
                "temperature": temperature,
            },
        }
        if stream:
            return await self._stream_request("/api/chat", payload)
        return await self._request("POST", "/api/chat", json=payload)

    async def embeddings(
        self,
        text: str | list[str],
        model: str | None = None,
    ) -> dict[str, Any]:
        """Generate embeddings for the given text(s).

        Ollama ``/api/embed`` accepts both single strings and lists.
        """
        payload: dict[str, Any] = {"model": model or self.embedding_model, "input": text}
        return await self._request("POST", "/api/embed", json=payload)

    async def list_models(self) -> list[dict[str, Any]]:
        """Return a list of locally available models."""
        data = await self._request("GET", "/api/tags")
        return data.get("models", [])

    async def pull_model(self, model: str) -> dict[str, Any]:
        """Pull (download) a model by name.

        Models are gigabytes, so there is no limit on how long this may take.
        """
        return await self._request(
            "POST",
            "/api/pull",
            json={"model": model, "stream": False},
            timeout=httpx.Timeout(None, connect=10.0),
        )

    async def delete_model(self, model: str) -> None:
        """Delete a local model by name."""
        await self._request("DELETE", "/api/delete", json={"model": model})
