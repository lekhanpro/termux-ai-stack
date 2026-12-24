"""ChromaDB vector-store wrapper with Ollama-backed embeddings.

Provides a thin async-friendly interface around ChromaDB's synchronous
client, adding batch processing and automatic embedding generation.

ChromaDB is imported on first use, so the rest of the API still works on a
device where it is not installed.
"""

from __future__ import annotations

import asyncio
import logging
import uuid
from pathlib import Path
from typing import TYPE_CHECKING, Any
from urllib.parse import urlsplit

from config import get_settings
from ollama_client import OllamaClient

if TYPE_CHECKING:
    import chromadb

logger = logging.getLogger(__name__)

# Maximum documents per ChromaDB add/query call
_BATCH_SIZE = 64


class VectorStoreError(Exception):
    """Raised on vector-store operation failures."""

    def __init__(self, message: str, status_code: int = 502) -> None:
        super().__init__(message)
        self.status_code = status_code


def _wrap(message: str, exc: Exception) -> VectorStoreError:
    """Report bad input (such as an invalid collection name) as a client error."""
    from chromadb.errors import InvalidArgumentError

    bad_input = isinstance(exc, (InvalidArgumentError, ValueError, TypeError))
    return VectorStoreError(f"{message}: {exc}", status_code=400 if bad_input else 502)


class VectorStore:
    """ChromaDB wrapper (server or embedded) with Ollama embedding support."""

    def __init__(
        self,
        persist_dir: str | None = None,
        ollama: OllamaClient | None = None,
        url: str | None = None,
    ) -> None:
        settings = get_settings()
        self._url = url or settings.chromadb_url
        self._persist_dir = persist_dir or settings.chromadb_path
        self._ollama = ollama or OllamaClient()
        self._client: chromadb.ClientAPI | None = None

    def _get_client(self) -> chromadb.ClientAPI:
        """Connect to the ChromaDB server, or open the embedded database."""
        if self._client is None:
            try:
                import chromadb
                from chromadb.config import Settings as ChromaSettings
            except ImportError as exc:
                raise VectorStoreError("ChromaDB is not installed", status_code=503) from exc

            chroma_settings = ChromaSettings(anonymized_telemetry=False)
            try:
                if self._url:
                    parts = urlsplit(self._url)
                    self._client = chromadb.HttpClient(
                        host=parts.hostname or "127.0.0.1",
                        port=parts.port or (443 if parts.scheme == "https" else 8000),
                        ssl=parts.scheme == "https",
                        settings=chroma_settings,
                    )
                else:
                    Path(self._persist_dir).mkdir(parents=True, exist_ok=True)
                    self._client = chromadb.PersistentClient(
                        path=self._persist_dir, settings=chroma_settings
                    )
            except Exception as exc:
                raise VectorStoreError(
                    f"ChromaDB is not available: {exc}", status_code=503
                ) from exc
            logger.info("ChromaDB ready at %s", self._url or self._persist_dir)
        return self._client

    def _check(self) -> bool:
        try:
            self._get_client().heartbeat()
            return True
        except Exception:  # noqa: BLE001 - any failure means "not available"
            return False

    async def available(self) -> bool:
        """Return ``True`` if ChromaDB answers right now."""
        return await asyncio.to_thread(self._check)

    # ------------------------------------------------------------------
    # Embedding helper
    # ------------------------------------------------------------------

    async def _embed(self, texts: list[str], model: str | None = None) -> list[list[float]]:
        """Generate embeddings for a list of texts via Ollama."""
        all_embeddings: list[list[float]] = []
        for i in range(0, len(texts), _BATCH_SIZE):
            batch = texts[i : i + _BATCH_SIZE]
            result = await self._ollama.embeddings(batch, model=model)
            embs = result.get("embeddings", [])
            if len(embs) != len(batch):
                raise VectorStoreError("Ollama returned empty embeddings")
            all_embeddings.extend(embs)
        return all_embeddings

    # ------------------------------------------------------------------
    # Public API
    # ------------------------------------------------------------------

    def create_collection(self, name: str) -> chromadb.Collection:
        """Get or create a named collection that compares vectors by cosine."""
        client = self._get_client()
        try:
            return client.get_or_create_collection(
                name=name, configuration={"hnsw": {"space": "cosine"}}
            )
        except Exception as exc:
            raise _wrap(f"Failed to create collection '{name}'", exc) from exc

    def _get_collection(self, name: str) -> chromadb.Collection:
        """Return an existing collection."""
        client = self._get_client()
        from chromadb.errors import NotFoundError

        try:
            return client.get_collection(name=name)
        except NotFoundError as exc:
            raise VectorStoreError(f"Collection '{name}' does not exist", status_code=404) from exc
        except Exception as exc:
            raise VectorStoreError(f"Failed to open collection '{name}': {exc}") from exc

    async def add_documents(
        self,
        documents: list[str],
        collection_name: str = "default",
        metadata: list[dict[str, Any]] | None = None,
        model: str | None = None,
    ) -> int:
        """Embed and insert documents into a collection.

        Returns the number of documents inserted.
        """
        if not documents:
            return 0

        embeddings = await self._embed(documents, model=model)
        # ChromaDB rejects empty metadata dicts; None means "no metadata".
        meta = [m or None for m in metadata] if metadata else [None] * len(documents)

        def _insert() -> None:
            collection = self.create_collection(collection_name)
            for i in range(0, len(documents), _BATCH_SIZE):
                end = i + _BATCH_SIZE
                batch = documents[i:end]
                try:
                    collection.add(
                        ids=[str(uuid.uuid4()) for _ in batch],
                        documents=batch,
                        embeddings=embeddings[i:end],
                        metadatas=meta[i:end],
                    )
                except Exception as exc:
                    raise _wrap("Failed to store documents", exc) from exc

        await asyncio.to_thread(_insert)
        logger.info("Inserted %d documents into '%s'", len(documents), collection_name)
        return len(documents)

    async def query(
        self,
        query_text: str,
        collection_name: str = "default",
        top_k: int = 3,
        model: str | None = None,
    ) -> list[dict[str, Any]]:
        """Query a collection and return the top-k results, best first.

        Each result dict has keys: ``text``, ``score``, ``metadata``. The score
        is the cosine similarity: 1.0 is identical, higher is always better.
        """
        collection = await asyncio.to_thread(self._get_collection, collection_name)
        query_embedding = await self._embed([query_text], model=model)

        try:
            results = await asyncio.to_thread(
                collection.query, query_embeddings=query_embedding, n_results=top_k
            )
        except Exception as exc:
            raise VectorStoreError(f"Failed to query '{collection_name}': {exc}") from exc

        return [
            {"text": doc, "score": round(1.0 - dist, 4), "metadata": meta or {}}
            for doc, dist, meta in zip(
                results["documents"][0],
                results["distances"][0],
                results["metadatas"][0],
                strict=True,
            )
        ]

    async def delete_collection(self, name: str) -> None:
        """Delete a collection by name."""

        def _delete() -> None:
            self._get_collection(name)  # raises 404 when it does not exist
            try:
                self._get_client().delete_collection(name=name)
            except Exception as exc:
                raise VectorStoreError(f"Failed to delete collection '{name}': {exc}") from exc

        await asyncio.to_thread(_delete)
        logger.info("Deleted collection '%s'", name)

    async def list_collections(self) -> list[dict[str, Any]]:
        """Return metadata for every collection."""

        def _list() -> list[dict[str, Any]]:
            client = self._get_client()
            try:
                return [{"name": c.name, "count": c.count()} for c in client.list_collections()]
            except Exception as exc:
                raise VectorStoreError(f"Failed to list collections: {exc}") from exc

        return await asyncio.to_thread(_list)
