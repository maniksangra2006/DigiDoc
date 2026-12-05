import hashlib
import json
import math
import os
import re
from pathlib import Path
from typing import Any, Dict, List, Optional

import requests

from .ingest import ingest_document
from .knowledge_base import TRUSTED_MEDICAL_DOCUMENTS

VECTOR_STORE_PATH = Path(
    os.getenv("VECTOR_STORE_PATH", Path(__file__).resolve().parent.parent / "storage" / "rag_vectors.json")
)
EMBEDDING_DIM = 192


def _tokenize(text: str) -> List[str]:
    return re.findall(r"[a-z0-9]{2,}", (text or "").lower())


def compute_local_embedding(text: str, dim: int = EMBEDDING_DIM) -> List[float]:
    """Deterministic hybrid unigram+bigram hashed embedding normalized to unit L2 length."""
    vec = [0.0] * dim
    tokens = _tokenize(text)
    if not tokens:
        return vec

    features = list(tokens) + [f"{tokens[i]}_{tokens[i+1]}" for i in range(len(tokens) - 1)]
    for feat in features:
        h = hashlib.sha256(feat.encode("utf-8")).digest()
        idx = int.from_bytes(h[:4], "big") % dim
        sign = 1.0 if (h[4] & 1) == 0 else -1.0
        vec[idx] += sign

    norm = math.sqrt(sum(x * x for x in vec)) or 1.0
    return [round(x / norm, 6) for x in vec]


def compute_embedding(text: str) -> List[float]:
    """Use Gemini text-embedding-004 when GEMINI_API_KEY is available, else local deterministic embedding."""
    api_key = os.getenv("GEMINI_API_KEY", "").strip()
    if api_key:
        try:
            resp = requests.post(
                f"https://generativelanguage.googleapis.com/v1beta/models/text-embedding-004:embedContent?key={api_key}",
                json={"model": "models/text-embedding-004", "content": {"parts": [{"text": text[:4000]}]}},
                timeout=8,
            )
            if resp.status_code == 200:
                values = resp.json().get("embedding", {}).get("values")
                if isinstance(values, list) and values:
                    return values
        except Exception:
            pass
    return compute_local_embedding(text)


def cosine_similarity(a: List[float], b: List[float]) -> float:
    if not a or not b or len(a) != len(b):
        return 0.0
    dot = sum(x * y for x, y in zip(a, b))
    na = math.sqrt(sum(x * x for x in a))
    nb = math.sqrt(sum(y * y for y in b))
    if na == 0.0 or nb == 0.0:
        return 0.0
    return dot / (na * nb)


class LocalVectorStore:
    """Persistent JSON-backed vector database with semantic + lexical metadata."""

    def __init__(self, store_path: Path = VECTOR_STORE_PATH):
        self.store_path = Path(store_path)
        self.store_path.parent.mkdir(parents=True, exist_ok=True)
        self.chunks: Dict[str, Dict[str, Any]] = {}
        self._load()

    def _load(self) -> None:
        if self.store_path.exists():
            try:
                data = json.loads(self.store_path.read_text(encoding="utf-8"))
                if isinstance(data, dict):
                    self.chunks = data
            except Exception:
                self.chunks = {}

    def _save(self) -> None:
        self.store_path.write_text(json.dumps(self.chunks, ensure_ascii=False), encoding="utf-8")

    def upsert_chunks(self, records: List[Dict[str, Any]]) -> None:
        for rec in records:
            text_for_embed = f"{rec.get('title', '')} {rec.get('category', '')} {rec.get('text', '')}"
            rec_copy = dict(rec)
            rec_copy["embedding"] = compute_embedding(text_for_embed)
            self.chunks[rec["chunk_id"]] = rec_copy
        self._save()

    def list_sources(self) -> List[Dict[str, str]]:
        seen: Dict[str, Dict[str, str]] = {}
        for rec in self.chunks.values():
            doc_id = rec.get("doc_id", "")
            if doc_id not in seen:
                seen[doc_id] = {
                    "doc_id": doc_id,
                    "title": rec.get("title", ""),
                    "source_name": rec.get("source_name", ""),
                    "source_url": rec.get("source_url", ""),
                    "category": rec.get("category", "general"),
                }
        return list(seen.values())

    def search(self, query: str, top_k: int = 8) -> List[Dict[str, Any]]:
        query_embed = compute_embedding(query)
        query_tokens = set(_tokenize(query))
        scored: List[Dict[str, Any]] = []

        for rec in self.chunks.values():
            embed = rec.get("embedding") or []
            if len(embed) == len(query_embed):
                sem_score = max(0.0, cosine_similarity(query_embed, embed))
            else:
                local_q = compute_local_embedding(query)
                local_d = compute_local_embedding(f"{rec.get('title', '')} {rec.get('text', '')}")
                sem_score = max(0.0, cosine_similarity(local_q, local_d))

            doc_tokens = set(_tokenize(f"{rec.get('title', '')} {rec.get('category', '')} {rec.get('text', '')}"))
            overlap_ratio = len(query_tokens & doc_tokens) / max(1, len(query_tokens))
            combined = 0.55 * sem_score + 0.45 * overlap_ratio
            item = {k: v for k, v in rec.items() if k != "embedding"}
            item["semantic_score"] = round(sem_score, 4)
            item["lexical_score"] = round(overlap_ratio, 4)
            item["initial_score"] = round(combined, 4)
            scored.append(item)

        scored.sort(key=lambda x: x["initial_score"], reverse=True)
        return scored[:top_k]


_vector_store: Optional[LocalVectorStore] = None


def get_vector_store() -> LocalVectorStore:
    global _vector_store
    if _vector_store is None:
        _vector_store = LocalVectorStore()
        if not _vector_store.chunks:
            for doc in TRUSTED_MEDICAL_DOCUMENTS:
                ingest_document(
                    _vector_store,
                    doc_id=doc["doc_id"],
                    title=doc["title"],
                    source_name=doc["source_name"],
                    content=doc["content"],
                    source_url=doc["source_url"],
                    category=doc["category"],
                )
    return _vector_store
