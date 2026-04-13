"""Custom ASGI middleware for the termux-ai-stack API server.

Provides request-ID injection, structured logging, rate limiting,
and a catch-all error handler.
"""

from __future__ import annotations

import logging
import time
import uuid
from collections import defaultdict
from typing import Callable

from fastapi import Request, Response, status
from fastapi.responses import JSONResponse
from starlette.middleware.base import BaseHTTPMiddleware, RequestResponseEndpoint
from starlette.types import ASGIApp

from config import get_settings
from stats import stats

logger = logging.getLogger(__name__)


# ---------------------------------------------------------------------------
# Request-ID
# ---------------------------------------------------------------------------

class RequestIDMiddleware(BaseHTTPMiddleware):
    """Attach a unique ``X-Request-ID`` header to every request/response."""

    async def dispatch(
        self, request: Request, call_next: RequestResponseEndpoint
    ) -> Response:
        """Generate or forward a request ID."""
        request_id = request.headers.get("X-Request-ID", str(uuid.uuid4()))
        request.state.request_id = request_id
        response = await call_next(request)
        response.headers["X-Request-ID"] = request_id
        return response


# ---------------------------------------------------------------------------
# Logging
# ---------------------------------------------------------------------------

class LoggingMiddleware(BaseHTTPMiddleware):
    """Log every request with method, path, status code and latency."""

    async def dispatch(
        self, request: Request, call_next: RequestResponseEndpoint
    ) -> Response:
        """Time the request and log summary."""
        start = time.perf_counter()
        response = await call_next(request)
        latency_ms = (time.perf_counter() - start) * 1000.0

        request_id = getattr(request.state, "request_id", "-")
        logger.info(
            "%s %s -> %s (%.1fms) [%s]",
            request.method,
            request.url.path,
            response.status_code,
            latency_ms,
            request_id,
        )

        # Record stats
        endpoint = f"{request.method} {request.url.path}"
        stats.record_request(endpoint, latency_ms)
        if response.status_code >= 400:
            stats.record_error()

        return response


# ---------------------------------------------------------------------------
# Rate Limiting
# ---------------------------------------------------------------------------

class RateLimitMiddleware(BaseHTTPMiddleware):
    """Simple sliding-window in-memory rate limiter keyed by client IP."""

    def __init__(self, app: ASGIApp, max_requests: int | None = None) -> None:
        super().__init__(app)
        self.max_requests = max_requests or get_settings().rate_limit
        # {ip: [timestamps]}
        self._hits: dict[str, list[float]] = defaultdict(list)

    async def dispatch(
        self, request: Request, call_next: RequestResponseEndpoint
    ) -> Response:
        """Enforce rate limit per client IP."""
        client_ip = request.client.host if request.client else "unknown"
        now = time.time()
        window = 60.0  # 1 minute

        # Prune old timestamps
        self._hits[client_ip] = [
            ts for ts in self._hits[client_ip] if now - ts < window
        ]

        if len(self._hits[client_ip]) >= self.max_requests:
            retry_after = int(window - (now - self._hits[client_ip][0])) + 1
            return JSONResponse(
                status_code=status.HTTP_429_TOO_MANY_REQUESTS,
                content={
                    "error": "rate_limit_exceeded",
                    "detail": f"Max {self.max_requests} requests per minute. Retry after {retry_after}s.",
                    "request_id": getattr(request.state, "request_id", ""),
                },
                headers={"Retry-After": str(retry_after)},
            )

        self._hits[client_ip].append(now)
        return await call_next(request)


# ---------------------------------------------------------------------------
# Error Handler
# ---------------------------------------------------------------------------

class ErrorHandlerMiddleware(BaseHTTPMiddleware):
    """Catch unhandled exceptions and return a consistent JSON error."""

    async def dispatch(
        self, request: Request, call_next: RequestResponseEndpoint
    ) -> Response:
        """Wrap call_next in a try/except."""
        try:
            return await call_next(request)
        except Exception as exc:
            request_id = getattr(request.state, "request_id", "")
            logger.exception("Unhandled error [%s]: %s", request_id, exc)
            stats.record_error()
            return JSONResponse(
                status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
                content={
                    "error": "internal_server_error",
                    "detail": str(exc),
                    "request_id": request_id,
                },
            )


# ---------------------------------------------------------------------------
# Optional API-key authentication
# ---------------------------------------------------------------------------

class APIKeyMiddleware(BaseHTTPMiddleware):
    """Reject requests without a valid ``X-API-Key`` header.

    Skipped entirely when ``API_KEY`` is not set in config.
    Docs endpoints (``/docs``, ``/openapi.json``, ``/redoc``) and
    the health/root endpoints are always allowed through.
    """

    # Paths that never require authentication
    _PUBLIC_PATHS: set[str] = {"/", "/health", "/version", "/docs", "/redoc", "/openapi.json"}

    async def dispatch(
        self, request: Request, call_next: RequestResponseEndpoint
    ) -> Response:
        """Check API key if configured."""
        settings = get_settings()
        if not settings.api_key:
            return await call_next(request)

        if request.url.path in self._PUBLIC_PATHS:
            return await call_next(request)

        provided = request.headers.get("X-API-Key", "")
        if provided != settings.api_key:
            return JSONResponse(
                status_code=status.HTTP_401_UNAUTHORIZED,
                content={
                    "error": "unauthorized",
                    "detail": "Invalid or missing X-API-Key header.",
                    "request_id": getattr(request.state, "request_id", ""),
                },
            )
        return await call_next(request)
