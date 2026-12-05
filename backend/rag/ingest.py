import io
import re
from typing import Dict, List, Optional

try:
    from pypdf import PdfReader  # type: ignore
except ImportError:
    PdfReader = None  # type: ignore


def extract_text_from_file(file_bytes: bytes, filename: str = "", content_type: str = "") -> str:
    """Extract readable text from PDF, Markdown, or plain-text bytes."""
    lower_name = (filename or "").lower()
    if lower_name.endswith(".pdf") or "pdf" in (content_type or "").lower():
        if PdfReader is not None:
            try:
                reader = PdfReader(io.BytesIO(file_bytes))
                pages = [page.extract_text() or "" for page in reader.pages]
                joined = "\n".join(p.strip() for p in pages if p.strip())
                if joined.strip():
                    return joined
            except Exception:
                pass
        # Pure-Python fallback for simple uncompressed text streams in PDFs
        decoded = file_bytes.decode("latin-1", errors="ignore")
        text_runs = re.findall(r"\(([^()]{3,200})\)", decoded)
        if text_runs:
            return " ".join(text_runs)
    return file_bytes.decode("utf-8", errors="ignore")


def chunk_text(
    text: str,
    chunk_size: int = 450,
    overlap: int = 80,
) -> List[str]:
    """Split text into overlapping word-boundary chunks for semantic retrieval."""
    cleaned = re.sub(r"\s+", " ", (text or "").strip())
    if not cleaned:
        return []
    if len(cleaned) <= chunk_size:
        return [cleaned]

    chunks: List[str] = []
    start = 0
    while start < len(cleaned):
        end = min(len(cleaned), start + chunk_size)
        if end < len(cleaned):
            space_idx = cleaned.rfind(" ", start + int(chunk_size * 0.6), end)
            if space_idx > start:
                end = space_idx
        piece = cleaned[start:end].strip()
        if piece:
            chunks.append(piece)
        if end >= len(cleaned):
            break
        start = max(end - overlap, start + 1)
    return chunks


def ingest_document(
    vector_store,
    doc_id: str,
    title: str,
    source_name: str,
    content: str,
    source_url: Optional[str] = None,
    category: str = "general",
) -> int:
    """Chunk and index a trusted medical document into the vector store."""
    chunks = chunk_text(content)
    records: List[Dict] = []
    for idx, chunk in enumerate(chunks):
        records.append({
            "chunk_id": f"{doc_id}::chunk_{idx}",
            "doc_id": doc_id,
            "title": title,
            "source_name": source_name,
            "source_url": source_url or "",
            "category": category,
            "chunk_index": idx,
            "text": chunk,
        })
    if records:
        vector_store.upsert_chunks(records)
    return len(records)
