"""Thread-safe in-memory statistics tracker for the API server.

All counters use ``threading.Lock`` so they are safe for use from
both sync middleware and async endpoint handlers.
"""

from __future__ import annotations

import threading
import time
from dataclasses import dataclass, field


@dataclass
class _Stats:
    """Internal mutable stats container."""

    total_requests: int = 0
    total_errors: int = 0
    total_latency_ms: float = 0.0
    requests_per_endpoint: dict[str, int] = field(default_factory=dict)
    start_time: float = field(default_factory=time.time)


class StatsTracker:
    """Thread-safe API statistics tracker."""

    def __init__(self) -> None:
        self._lock = threading.Lock()
        self._data = _Stats()

    # -- mutators -----------------------------------------------------------

    def record_request(self, endpoint: str, latency_ms: float) -> None:
        """Record a completed request."""
        with self._lock:
            self._data.total_requests += 1
            self._data.total_latency_ms += latency_ms
            self._data.requests_per_endpoint[endpoint] = (
                self._data.requests_per_endpoint.get(endpoint, 0) + 1
            )

    def record_error(self) -> None:
        """Increment the error counter."""
        with self._lock:
            self._data.total_errors += 1

    def reset(self) -> None:
        """Reset all counters (keeps start_time)."""
        with self._lock:
            self._data.total_requests = 0
            self._data.total_errors = 0
            self._data.total_latency_ms = 0.0
            self._data.requests_per_endpoint.clear()

    # -- readers ------------------------------------------------------------

    @property
    def total_requests(self) -> int:
        """Total number of requests since start / last reset."""
        with self._lock:
            return self._data.total_requests

    @property
    def total_errors(self) -> int:
        """Total number of errors since start / last reset."""
        with self._lock:
            return self._data.total_errors

    @property
    def average_latency_ms(self) -> float:
        """Average latency in milliseconds across all recorded requests."""
        with self._lock:
            if self._data.total_requests == 0:
                return 0.0
            return self._data.total_latency_ms / self._data.total_requests

    @property
    def requests_per_endpoint(self) -> dict[str, int]:
        """Copy of per-endpoint request counts."""
        with self._lock:
            return dict(self._data.requests_per_endpoint)

    @property
    def uptime_seconds(self) -> float:
        """Seconds since the tracker was created."""
        return time.time() - self._data.start_time

    def snapshot(self) -> dict:
        """Return a JSON-serializable snapshot of all stats."""
        with self._lock:
            avg = (
                self._data.total_latency_ms / self._data.total_requests
                if self._data.total_requests
                else 0.0
            )
            return {
                "total_requests": self._data.total_requests,
                "average_latency_ms": round(avg, 2),
                "total_errors": self._data.total_errors,
                "requests_per_endpoint": dict(self._data.requests_per_endpoint),
                "uptime_seconds": round(time.time() - self._data.start_time, 2),
            }


# Module-level singleton
stats = StatsTracker()
