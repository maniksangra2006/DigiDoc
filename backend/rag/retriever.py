import re
from typing import Any, Dict, List

from .vector_store import get_vector_store


MEDICAL_SYNONYMS = {
    "hb": ["hemoglobin", "anemia", "cbc"],
    "hemoglobin": ["hb", "anemia", "cbc", "blood"],
    "sugar": ["glucose", "diabetes", "hba1c"],
    "bp": ["blood pressure", "hypertension"],
    "liver": ["alt", "ast", "bilirubin", "jaundice"],
    "kidney": ["creatinine", "egfr", "bun"],
    "cholesterol": ["ldl", "hdl", "triglycerides", "lipid"],
    "thyroid": ["tsh", "t4", "hypothyroidism", "hyperthyroidism"],
    "headache": ["migraine", "vertigo", "neurology"],
    "breathing": ["asthma", "pneumonia", "breathlessness", "lung"],
}


def expand_query(question: str) -> str:
    tokens = re.findall(r"[a-z0-9]+", (question or "").lower())
    expansions: List[str] = []
    for tok in tokens:
        if tok in MEDICAL_SYNONYMS:
            expansions.extend(MEDICAL_SYNONYMS[tok])
    if expansions:
        return f"{question} {' '.join(sorted(set(expansions)))}"
    return question


def rerank_chunks(query: str, candidates: List[Dict[str, Any]], top_k: int = 4) -> List[Dict[str, Any]]:
    """Deterministic cross-feature reranker combining term coverage, title match, and semantic score."""
    q_terms = set(re.findall(r"[a-z0-9]{2,}", expand_query(query).lower()))
    reranked: List[Dict[str, Any]] = []

    for item in candidates:
        title_terms = set(re.findall(r"[a-z0-9]{2,}", (item.get("title") or "").lower()))
        body_terms = set(re.findall(r"[a-z0-9]{2,}", (item.get("text") or "").lower()))
        title_boost = len(q_terms & title_terms) / max(1, len(q_terms))
        body_cov = len(q_terms & body_terms) / max(1, len(q_terms))
        base = float(item.get("initial_score", 0.0))

        rerank_score = round(0.45 * base + 0.35 * body_cov + 0.20 * title_boost, 4)
        enriched = dict(item)
        enriched["rerank_score"] = rerank_score
        reranked.append(enriched)

    reranked.sort(key=lambda x: x["rerank_score"], reverse=True)
    return reranked[:top_k]


def retrieve_and_rerank(question: str, top_k: int = 4) -> List[Dict[str, Any]]:
    store = get_vector_store()
    expanded = expand_query(question)
    candidates = store.search(expanded, top_k=max(top_k * 3, 8))
    return rerank_chunks(question, candidates, top_k=top_k)
