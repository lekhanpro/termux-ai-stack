"""ChromaDB vector-store wrapper with Ollama-backed embeddings.

Provides a thin async-friendly interface around ChromaDB's synchronous
client, adding batch processing and automatic embedding generation.
"""

from __future__ import annotations

import logging
import uuid
from pathlib import Path
from typing import Any

import chromadb
from chromadb.config import Settings as ChromaSettings

from config import get_settings
from ollama_client import OllamaClient

logger = logging.getLogger(__name__)

# Maximum documents per ChromaDB add/query call
_BATCH_SIZE = 64


class VectorStoreError(Exception):
    """Raised on vector-store operation failures."""


class VectorStore:
    """Persistent ChromaDB wrapper with Ollama embedding support."""

    def __init__(
        self,
        persist_dir: str | None = None,
        ollama: OllamaClient | None = None,
    ) -> None:
        settings = get_settings()
        self._persist_dir = persist_dir or settings.chromadb_path
        self._ollama = ollama or OllamaClient()
        self._client: chromadb.ClientAPI | None = None

    def _get_client(self) -> chromadb.ClientAPI:
        """Lazily initialize the ChromaDB persistent client."""
        if self._client is None:
            Path(self._persist_dir).mkdir(parents=True, exist_ok=True)
            self._client = chromadb.Client(
                ChromaSettings(
                    chroma_db_impl="duckdb+parquet",
                    persist_directory=self._persist_dir,
                    anonymized_telemetry=False,
                )
            )
            logger.info("ChromaDB initialized at %s", self._persist_dir)
        return self._client

    @property
    def available(self) -> bool:
        """Return ``True`` if ChromaDB can be initialized."""
        try:
            self._get_client()
            return True
        except Exception:
            return False

    # ------------------------------------------------------------------
    # Embedding helper
    # ------------------------------------------------------------------

    async def _embed(self, texts: list[str], model: str = "phi3") -> list[list[float]]:
        """Generate embeddings for a list of texts via Ollama."""
        all_embeddings: list[list[float]] = []
        for i in range(0, len(texts), _BATCH_SIZE):
            batch = texts[i : i + _BATCH_SIZE]
            result = await self._ollama.embeddings(batch, model=model)
            embs = result.get("embeddings", [])
            if not embs:
                raise VectorStoreError("Ollama returned empty embeddings")
            all_embeddings.extend(embs)
        return all_embeddings

    # ------------------------------------------------------------------
    # Public API
    # ------------------------------------------------------------------

    def create_collection(self, name: str) -> chromadb.Collection:
        """Get or create a named collection."""
        try:
            client = self._get_client()
            return client.get_or_create_collection(name=name)
        except Exception as exc:
            raise VectorStoreError(f"Failed to create collection '{name}': {exc}") from exc

    async def add_documents(
        self,
        documents: list[str],
        collection_name: str = "default",
        metadata: list[dict[str, Any]] | None = None,
        model: str = "phi3",
    ) -> int:
        """Embed and insert documents into a collection.

        Returns the number of documents inserted.
        """
        if not documents:
            return 0

        collection = self.create_collection(collection_name)
        embeddings = await self._embed(documents, model=model)

        ids = [str(uuid.uuid4()) for _ in documents]
        meta = metadata or [{} for _ in documents]

        # Ensure metadata list matches documents
        if len(meta) < len(documents):
            meta.extend([{} for _ in range(len(documents) - len(meta))])

        # Batch insert
        inserted = 0
        for i in range(0, len(documents), _BATCH_SIZE):
            end = i + _BATCH_SIZE
            collection.add(
                ids=ids[i:end],
                documents=documents[i:end],
                embeddings=embeddings[i:end],
                metadatas=meta[i:end],
            )
            inserted += len(documents[i:end])

        logger.info("Inserted %d documents into '%s'", inserted, collection_name)
        return inserted

    async def query(
        self,
        query_text: str,
        collection_name: str = "default",
        top_k: int = 3,
        model: str = "phi3",
    ) -> list[dict[str, Any]]:
        """Query a collection and return the top-k results.

        Each result dict has keys: ``text``, ``score``, ``metadata``.
        """
        collection = self.create_collection(collection_name)
        query_embedding = await self._embed([query_text], model=model)

        results = collection.query(
            query_embeddings=query_embedding,
            n_results=min(top_k, collection.count() or top_k),
        )

        hits: list[dict[str, Any]] = []
        documents = results.get("documents", [[]])[0]
        distances = results.get("distances", [[]])[0]
        metadatas = results.get("metadatas", [[]])[0]

        for doc, dist, meta in zip(documents, distances, metadatas):
            hits.append({
                "text": doc,
                "score": round(1.0 - dist, 4) if dist <= 1.0 else round(dist, 4),
                "metadata": meta or {},
            })
        return hits

    def delete_collection(self, name: str) -> None:
        """Delete a collection by name."""
        try:
            client = self._get_client()
            client.delete_collection(name=name)
            logger.info("Deleted collection '%s'", name)
        except Exception as exc:
            raise VectorStoreError(f"Failed to delete collection '{name}': {exc}") from exc

    def list_collections(self) -> list[dict[str, Any]]:
        """Return metadata for every collection."""
        try:
            client = self._get_client()
            cols = client.list_collections()
            return [{"name": c.name, "count": c.count()} for c in cols]
        except Exception as exc:
            raise VectorStoreError(f"Failed to list collections: {exc}") from exc

    async def close(self) -> None:
        """Clean up resources."""
        await self._ollama.close()
