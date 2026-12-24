"""Generation, chat, embeddings and models."""

from __future__ import annotations

import json
import time

import pytest

from ollama_client import OllamaClient, OllamaError

HELLO = {"messages": [{"role": "user", "content": "Hello!"}]}


def test_generate_uses_the_default_model(client, ollama):
    r = client.post("/v1/generate", json={"prompt": "hi"})
    assert r.status_code == 200
    assert r.json()["text"] == "echo: hi"
    assert r.json()["model"] == "phi3:mini"
    assert ollama.requests[-1][1]["model"] == "phi3:mini"


def test_unknown_model_is_a_404_with_ollamas_message(client):
    r = client.post("/v1/generate", json={"prompt": "hi", "model": "missing"})
    assert (r.status_code, r.json()["detail"]) == (404, "model 'missing' not found")


@pytest.mark.parametrize("path", ["/v1/chat", "/v1/chat/completions"])
def test_chat(client, path):
    body = client.post(path, json=HELLO).json()
    assert body["object"] == "chat.completion"
    assert body["choices"][0]["message"] == {"role": "assistant", "content": "Hi there"}
    assert body["usage"] == {"prompt_tokens": 3, "completion_tokens": 2, "total_tokens": 5}


def test_empty_reply_is_not_an_error(client):
    r = client.post("/v1/chat", json={**HELLO, "model": "empty"})
    assert r.status_code == 200
    assert r.json()["choices"][0]["message"]["content"] == ""


def test_chat_stream_is_ndjson(client):
    r = client.post("/v1/chat", json={**HELLO, "stream": True})
    chunks = [json.loads(line) for line in r.text.splitlines()]
    assert "".join(c["message"]["content"] for c in chunks) == "Hi there"
    assert chunks[-1]["done"] is True


def test_chat_completions_stream_is_openai_sse(client):
    r = client.post("/v1/chat/completions", json={**HELLO, "stream": True})
    assert r.headers["content-type"].startswith("text/event-stream")
    events = [line.removeprefix("data: ") for line in r.text.splitlines() if line]
    assert events.pop() == "[DONE]"
    choices = [json.loads(e)["choices"][0] for e in events]
    assert "".join(c["delta"].get("content", "") for c in choices) == "Hi there"
    assert [c["finish_reason"] for c in choices] == [None, None, "stop"]


@pytest.mark.parametrize("path", ["/v1/chat", "/v1/chat/completions"])
def test_stream_for_unknown_model_fails_before_the_stream_starts(client, path):
    r = client.post(path, json={**HELLO, "model": "missing", "stream": True})
    assert r.status_code == 404


@pytest.mark.parametrize("path", ["/v1/chat", "/v1/chat/completions"])
def test_error_in_mid_stream_is_reported(client, path):
    r = client.post(path, json={**HELLO, "model": "breaks", "stream": True})
    assert "out of memory" in r.text
    assert "[DONE]" not in r.text


def test_embeddings_have_shorthand_and_openai_fields(client):
    one = client.post("/v1/embeddings", json={"input": "termux"}).json()
    assert one["model"] == "all-minilm"
    assert one["embedding"] == one["data"][0]["embedding"] == [1.0, 0.0, 0.0, 0.0, 0.1]
    assert one["dimensions"] == 5
    two = client.post("/v1/embeddings", json={"input": ["termux", "banana"]}).json()
    assert [d["index"] for d in two["data"]] == [0, 1]
    assert two["embedding"] == [d["embedding"] for d in two["data"]]


def test_list_models(client):
    [model] = client.get("/v1/models").json()
    assert model["size"] == "1.9 GB"
    assert model["size_bytes"] == 2_040_109_466
    assert (model["parameter_size"], model["quantization"]) == ("3.8B", "Q4_0")


def test_pull_and_delete_model(client, ollama):
    assert client.post("/v1/models/pull", json={"model": "x"}).json()["status"] == "success"
    assert "does not exist" in client.post("/v1/models/pull", json={"model": "nope"}).json()["detail"]
    assert client.delete("/v1/models/phi3:mini").status_code == 204
    assert ollama.models == {}
    assert client.delete("/v1/models/hf.co/a/b:q4").json()["detail"] == "model 'hf.co/a/b:q4' not found"


async def _call(client: OllamaClient) -> None:
    try:
        await client.list_models()
    finally:
        await client.close()


def test_unreachable_ollama_fails_quickly():
    import asyncio

    start = time.perf_counter()
    with pytest.raises(OllamaError) as err:
        asyncio.run(_call(OllamaClient(base_url="http://127.0.0.1:1")))
    assert err.value.status_code == 503
    assert time.perf_counter() - start < 3
