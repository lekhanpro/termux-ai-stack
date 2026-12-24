"""Test setup: point the API at a fake Ollama and a temporary ChromaDB."""

from __future__ import annotations

import copy
import os
import sys
import tempfile
from collections.abc import Iterator
from pathlib import Path

import pytest

sys.path[:0] = [str(Path(__file__).parent), str(Path(__file__).parent.parent)]

import fake_ollama

_server = fake_ollama.start()
_data_dir = tempfile.TemporaryDirectory(ignore_cleanup_errors=True)
# The settings are read when main is imported, so set them first.
for _name in [n for n in os.environ if n.startswith("TERMUX_AI_")]:
    del os.environ[_name]
os.environ["TERMUX_AI_OLLAMA_HOST"] = f"http://127.0.0.1:{_server.server_port}"
os.environ["TERMUX_AI_CHROMADB_PATH"] = _data_dir.name
os.environ["TERMUX_AI_RATE_LIMIT"] = "100000"

from fastapi.testclient import TestClient

from config import Settings, get_settings
from main import app


@pytest.fixture
def ollama() -> type[fake_ollama.FakeOllama]:
    """The fake Ollama, with its models and request log reset."""
    fake_ollama.FakeOllama.models = copy.deepcopy(fake_ollama.MODELS)
    fake_ollama.FakeOllama.requests.clear()
    return fake_ollama.FakeOllama


@pytest.fixture
def client(ollama: type[fake_ollama.FakeOllama]) -> Iterator[TestClient]:
    """An API client with the application started."""
    with TestClient(app) as test_client:
        yield test_client


@pytest.fixture
def settings() -> Settings:
    """The live settings object, for use with ``monkeypatch.setattr``."""
    return get_settings()
