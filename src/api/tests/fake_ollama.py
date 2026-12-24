"""A small HTTP stand-in for Ollama, so the tests need no model and no GPU."""

from __future__ import annotations

import json
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from threading import Thread
from typing import Any, ClassVar

WORDS = ("termux", "android", "banana", "fruit")
MODELS = {
    "phi3:mini": {
        "name": "phi3:mini",
        "size": 2_040_109_466,
        "modified_at": "2026-01-01T00:00:00Z",
        "digest": "0123456789abcdef",
        "details": {"parameter_size": "3.8B", "quantization_level": "Q4_0"},
    }
}


def embed(text: str) -> list[float]:
    """Bag of words over WORDS; the last component keeps it non-zero."""
    lowered = text.lower()
    return [float(lowered.count(w)) for w in WORDS] + [0.1]


class FakeOllama(BaseHTTPRequestHandler):
    """Implements the parts of the Ollama API that the server uses."""

    requests: ClassVar[list[tuple[str, dict[str, Any]]]] = []
    models: ClassVar[dict[str, Any]] = {}

    def log_message(self, *_: Any) -> None:
        """Keep the test output quiet."""

    def _json(self, data: Any, status: int = 200) -> None:
        body = json.dumps(data).encode()
        self.send_response(status)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def _lines(self, items: list[dict[str, Any]]) -> None:
        self.send_response(200)
        self.end_headers()
        for item in items:
            self.wfile.write(json.dumps(item).encode() + b"\n")
            self.wfile.flush()

    def _body(self) -> dict[str, Any]:
        body = json.loads(self.rfile.read(int(self.headers.get("Content-Length", 0))) or b"{}")
        self.requests.append((self.path, body))
        return body

    def do_GET(self) -> None:
        if self.path == "/api/tags":
            self._json({"models": list(self.models.values())})
        else:
            self._json("Ollama is running")

    def do_DELETE(self) -> None:
        name = self._body()["model"]
        if self.models.pop(name, None) is None:
            self._json({"error": f"model '{name}' not found"}, 404)
        else:
            self.send_response(200)
            self.send_header("Content-Length", "0")
            self.end_headers()

    def do_POST(self) -> None:
        body = self._body()
        model = body.get("model", "")
        if self.path == "/api/pull":
            if model == "nope":
                self._json({"error": "pull model manifest: file does not exist"}, 500)
            else:
                self._json({"status": "success"})
        elif self.path == "/api/embed":
            texts = body["input"] if isinstance(body["input"], list) else [body["input"]]
            self._json({"embeddings": [embed(t) for t in texts], "prompt_eval_count": len(texts)})
        elif model not in (*self.models, "empty", "breaks"):
            self._json({"error": f"model '{model}' not found"}, 404)
        elif self.path == "/api/generate":
            self._json({"response": f"echo: {body['prompt']}", "eval_count": 7})
        elif self.path == "/api/chat" and not body["stream"]:
            text = "" if model == "empty" else "Hi there"
            self._json({
                "message": {"role": "assistant", "content": text},
                "prompt_eval_count": 3,
                "eval_count": 2,
                "done_reason": "stop",
            })
        elif self.path == "/api/chat":
            chunks: list[dict[str, Any]] = [
                {"message": {"role": "assistant", "content": "Hi"}, "done": False},
            ]
            if model == "breaks":
                chunks.append({"error": "out of memory"})
            else:
                chunks += [
                    {"message": {"role": "assistant", "content": " there"}, "done": False},
                    {"message": {"content": ""}, "done": True, "done_reason": "stop"},
                ]
            self._lines(chunks)


def start() -> ThreadingHTTPServer:
    """Start the fake on a free port in a background thread."""
    server = ThreadingHTTPServer(("127.0.0.1", 0), FakeOllama)
    Thread(target=server.serve_forever, daemon=True).start()
    return server
