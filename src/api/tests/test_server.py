"""Health, access control, rate limiting and statistics."""

from __future__ import annotations

import pytest
from fastapi import FastAPI
from fastapi.testclient import TestClient

from main import app
from middleware import ErrorHandlerMiddleware, RateLimitMiddleware
from stats import stats
from vector_store import VectorStore


def test_health(client):
    assert client.get("/health").json() == {
        "status": "ok",
        "services": [
            {"name": "ollama", "status": "ok"},
            {"name": "chromadb", "status": "ok"},
        ],
    }


def test_info_lists_models(client):
    assert client.get("/info").json()["models_loaded"] == ["phi3:mini"]


def test_health_is_degraded_without_chromadb(client, monkeypatch):
    monkeypatch.setattr("main.vector_store", VectorStore(url="http://127.0.0.1:1"))
    assert client.get("/health").json()["status"] == "degraded"
    r = client.post("/v1/rag/ingest", json={"documents": ["a"]})
    assert r.status_code == 503


def test_binds_to_loopback_by_default(settings):
    assert settings.api_host == "127.0.0.1"


@pytest.mark.parametrize(
    ("headers", "status"),
    [
        ({}, 401),
        ({"X-API-Key": "wrong"}, 401),
        ({"X-API-Key": "sécret".encode()}, 401),
        ({"X-API-Key": "secret"}, 200),
        ({"Authorization": "Bearer secret"}, 200),
        ({"Authorization": "Basic secret"}, 401),
    ],
)
def test_api_key(client, settings, monkeypatch, headers, status):
    monkeypatch.setattr(settings, "api_key", "secret")
    assert client.get("/v1/models", headers=headers).status_code == status
    assert client.get("/health").status_code == 200


@pytest.mark.parametrize(
    ("origin", "allowed"),
    [
        ("http://localhost:3000", True),
        ("http://127.0.0.1", True),
        ("https://evil.example", False),
        ("http://localhost.evil.example", False),
    ],
)
def test_cors_only_allows_local_pages(client, origin, allowed):
    r = client.options(
        "/v1/chat", headers={"Origin": origin, "Access-Control-Request-Method": "POST"}
    )
    assert (r.headers.get("access-control-allow-origin") == origin) is allowed


def test_rate_limit():
    limited = FastAPI()
    limited.add_middleware(RateLimitMiddleware, max_requests=2)
    limited.get("/")(lambda: "ok")
    limited.get("/health")(lambda: "ok")
    client = TestClient(limited)
    assert [client.get("/").status_code for _ in range(3)] == [200, 200, 429]
    assert int(client.get("/").headers["Retry-After"]) > 0
    assert client.get("/health").status_code == 200  # polling must not use up the limit


def test_other_websites_cannot_post_without_a_preflight(client):
    """A text/plain POST needs no CORS preflight, so it must not be read as JSON."""
    r = client.post(
        "/v1/models/pull", content='{"model": "x"}', headers={"Content-Type": "text/plain"}
    )
    assert r.status_code == 422


def test_unhandled_errors_do_not_leak_details():
    broken = FastAPI()
    broken.add_middleware(ErrorHandlerMiddleware)

    @broken.get("/")
    def fail() -> None:
        raise RuntimeError("/data/data/com.termux/secret")

    r = TestClient(broken).get("/")
    assert r.status_code == 500
    assert "secret" not in r.text


def test_stats_group_by_route(client):
    stats.reset()
    for name in ("a", "b"):
        client.delete(f"/v1/rag/collections/{name}")
    client.get("/no/such/path")
    snapshot = client.get("/v1/stats").json()
    assert snapshot["requests_per_endpoint"] == {
        "DELETE /v1/rag/collections/{name}": 2,
        "GET (unmatched)": 1,
    }
    assert snapshot["total_errors"] == 3


def test_request_id_is_echoed(client):
    assert client.get("/", headers={"X-Request-ID": "abc"}).headers["X-Request-ID"] == "abc"
    assert client.get("/").headers["X-Request-ID"]


def test_openapi_schema_builds():
    assert "/v1/chat/completions" in app.openapi()["paths"]
