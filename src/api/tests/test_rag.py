"""RAG endpoints against a real embedded ChromaDB."""

from __future__ import annotations

import uuid

import pytest

DOCS = ["Termux runs on Android.", "A banana is a fruit.", "Termux, termux and banana"]


@pytest.fixture
def collection(client):
    name = f"c-{uuid.uuid4().hex[:8]}"
    r = client.post("/v1/rag/ingest", json={"documents": DOCS, "collection": name})
    assert r.json() == {"inserted": 3, "collection": name}, r.text
    return name


def test_query_ranks_by_similarity(client, collection):
    r = client.post("/v1/rag/query", json={"query": "termux android", "collection": collection})
    body = r.json()
    scores = [s["score"] for s in body["sources"]]
    assert [s["text"] for s in body["sources"]] == [DOCS[0], DOCS[2], DOCS[1]]
    assert scores == sorted(scores, reverse=True)
    assert scores[0] > 0.99
    assert DOCS[0] in body["answer"]  # the fake echoes the prompt, so the context was sent


def test_top_k_limits_the_sources(client, collection):
    r = client.post("/v1/rag/query", json={"query": "fruit", "collection": collection, "top_k": 1})
    assert [s["text"] for s in r.json()["sources"]] == [DOCS[1]]


def test_metadata_is_returned(client):
    payload = {"documents": ["android", "fruit"], "metadata": [{"src": "a"}, {}], "collection": "meta"}
    assert client.post("/v1/rag/ingest", json=payload).status_code == 200
    r = client.post("/v1/rag/query", json={"query": "android", "collection": "meta"})
    assert [s["metadata"] for s in r.json()["sources"]] == [{"src": "a"}, {}]


def test_metadata_must_match_documents(client):
    r = client.post("/v1/rag/ingest", json={"documents": ["a", "b"], "metadata": [{}]})
    assert r.status_code == 422


def test_unknown_collection_is_404_and_is_not_created(client):
    assert client.post("/v1/rag/query", json={"query": "x", "collection": "typo"}).status_code == 404
    assert client.delete("/v1/rag/collections/typo").status_code == 404
    assert "typo" not in [c["name"] for c in client.get("/v1/rag/collections").json()]


def test_invalid_collection_name_is_400(client):
    r = client.post("/v1/rag/ingest", json={"documents": ["a"], "collection": "no spaces!"})
    assert r.status_code == 400


def test_list_and_delete(client, collection):
    assert {"name": collection, "count": 3} in client.get("/v1/rag/collections").json()
    assert client.delete(f"/v1/rag/collections/{collection}").status_code == 204
    assert collection not in [c["name"] for c in client.get("/v1/rag/collections").json()]
