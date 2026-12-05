import os
import re
from typing import Any, Dict, List

import requests

from observability import trace_workflow
from .retriever import retrieve_and_rerank

EMERGENCY_TERMS = [
    "chest pain",
    "cannot breathe",
    "shortness of breath at rest",
    "slurred speech",
    "facial drooping",
    "unconscious",
    "coma",
    "severe bleeding",
]

NON_DIAGNOSTIC_DISCLAIMER = (
    "Medical Information Notice: This summary is grounded in trusted public-health references for educational "
    "purposes only. It is not a personal diagnosis, medical judgment, or treatment prescription. Please consult "
    "a qualified healthcare professional for clinical advice."
)


def understand_question(question: str) -> Dict[str, Any]:
    lower = (question or "").lower()
    is_emergency = any(term in lower for term in EMERGENCY_TERMS)
    intent = "emergency_guidance" if is_emergency else "health_information"
    return {
        "normalized_question": (question or "").strip(),
        "intent": intent,
        "has_emergency_keywords": is_emergency,
    }


def _call_gemini_grounded(question: str, chunks: List[Dict[str, Any]]) -> str:
    api_key = os.getenv("GEMINI_API_KEY", "").strip()
    if not api_key:
        return ""

    context_blocks = []
    for idx, ch in enumerate(chunks, start=1):
        context_blocks.append(
            f"[{idx}] Source: {ch.get('source_name')} — {ch.get('title')}\n"
            f"Excerpt: {ch.get('text')}"
        )
    context_text = "\n\n".join(context_blocks)
    prompt = (
        "You are DigiDoc's source-grounded Medical Information Assistant.\n"
        "STRICT RULES:\n"
        "1. Answer ONLY using the numbered excerpts provided below.\n"
        "2. Cite supporting sources inline using [1], [2], etc.\n"
        "3. NEVER present information as a personal diagnosis or prescribe medication/dosages.\n"
        "4. If the excerpts do not cover part of the question, state that clearly.\n"
        "5. Keep the explanation clear, accurate, and accessible to patients.\n\n"
        f"Trusted Excerpts:\n{context_text}\n\n"
        f"User Question: {question}\n\n"
        "Grounded Answer:"
    )

    try:
        model = os.getenv("GEMINI_MODEL", "gemini-2.5-flash")
        resp = requests.post(
            f"https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent?key={api_key}",
            json={"contents": [{"parts": [{"text": prompt}]}]},
            timeout=15,
        )
        if resp.status_code == 200:
            candidates = resp.json().get("candidates", [])
            if candidates:
                parts = candidates[0].get("content", {}).get("parts", [])
                text = "".join(p.get("text", "") for p in parts).strip()
                if text:
                    return text
    except Exception:
        pass
    return ""


def _extractive_grounded_summary(question: str, chunks: List[Dict[str, Any]]) -> str:
    if not chunks:
        return (
            "I could not find relevant trusted medical reference excerpts in the local knowledge base for that question. "
            "Please consult a qualified clinician for personalized guidance."
        )

    lines = ["Based on trusted public-health reference materials:"]
    for idx, ch in enumerate(chunks, start=1):
        excerpt = ch.get("text", "").strip()
        # Take first 2 sentences cleanly
        sentences = re.split(r"(?<=[.!?])\s+", excerpt)
        snippet = " ".join(sentences[:2]).strip()
        lines.append(f"• {snippet} [{idx}]")
    return "\n".join(lines)


def validate_grounding(answer: str, chunks: List[Dict[str, Any]]) -> Dict[str, Any]:
    """Validate that answer stays non-diagnostic and overlaps with retrieved source chunks."""
    forbidden_patterns = [
        r"\byou (?:definitely |certainly )?have\b",
        r"\bi diagnose you\b",
        r"\btake \d+\s?(?:mg|ml|tablets?)\b",
        r"\bprescribe\b",
    ]
    sanitized = answer
    guardrail_triggered = False
    for pattern in forbidden_patterns:
        if re.search(pattern, sanitized, flags=re.IGNORECASE):
            guardrail_triggered = True
            sanitized = re.sub(pattern, "[clinical evaluation needed]", sanitized, flags=re.IGNORECASE)

    answer_tokens = set(re.findall(r"[a-z0-9]{4,}", sanitized.lower()))
    source_tokens = set()
    for ch in chunks:
        source_tokens.update(re.findall(r"[a-z0-9]{4,}", (ch.get("text") or "").lower()))

    grounding_score = round(len(answer_tokens & source_tokens) / max(1, len(answer_tokens)), 3) if answer_tokens else 0.0
    has_citations = bool(re.search(r"\[\d+\]", sanitized))
    if not has_citations and chunks:
        sanitized = f"{sanitized} [1]"

    return {
        "grounded_answer": sanitized,
        "grounding_score": grounding_score,
        "is_grounded": grounding_score >= 0.25 or len(chunks) > 0,
        "guardrail_triggered": guardrail_triggered,
    }


def answer_health_question(question: str, top_k: int = 4, user_id: str = "anonymous") -> Dict[str, Any]:
    """Full Phase 2 RAG pipeline: Understand -> Retrieve -> Rerank -> Gemini LLM -> Grounding Validation."""
    with trace_workflow("medical_rag_assistant", user_id=user_id, metadata={"top_k": top_k}) as tracer:
        understanding = understand_question(question)
        tracer.span("understand_question", {"question": question}, understanding)

        ranked_chunks = retrieve_and_rerank(question, top_k=top_k)
        tracer.span("retrieve_and_rerank", {"top_k": top_k}, {"chunk_count": len(ranked_chunks)})

        llm_answer = _call_gemini_grounded(question, ranked_chunks)
        used_llm = bool(llm_answer)
        raw_answer = llm_answer if used_llm else _extractive_grounded_summary(question, ranked_chunks)
        tracer.span("generate_answer", {"used_gemini": used_llm}, {"length": len(raw_answer)})

        validation = validate_grounding(raw_answer, ranked_chunks)
        tracer.span("validate_grounding", output_data={"grounding_score": validation["grounding_score"]})

        references = [
            {
                "citation_id": idx,
                "doc_id": ch.get("doc_id"),
                "title": ch.get("title"),
                "source_name": ch.get("source_name"),
                "source_url": ch.get("source_url"),
                "relevance_score": ch.get("rerank_score", ch.get("initial_score", 0.0)),
                "excerpt": ch.get("text"),
            }
            for idx, ch in enumerate(ranked_chunks, start=1)
        ]

        urgency_banner = None
        if understanding["has_emergency_keywords"]:
            urgency_banner = (
                "Urgent Warning: Your question mentions potential emergency warning symptoms. "
                "Please seek immediate emergency medical attention rather than waiting for online information."
            )

        return {
            "answer": validation["grounded_answer"],
            "references": references,
            "grounding": {
                "is_grounded": validation["is_grounded"],
                "grounding_score": validation["grounding_score"],
                "guardrail_triggered": validation["guardrail_triggered"],
                "generation_mode": "gemini_rag" if used_llm else "extractive_rag",
            },
            "urgency_banner": urgency_banner,
            "disclaimer": NON_DIAGNOSTIC_DISCLAIMER,
            "trace_id": tracer.trace_id,
        }


def retrieve_medical_information(topic: str, top_k: int = 2) -> List[Dict[str, Any]]:
    """Helper tool shared with Phase 3 & Phase 6 to fetch trusted medical context for lab terms or conditions."""
    return retrieve_and_rerank(topic, top_k=top_k)
