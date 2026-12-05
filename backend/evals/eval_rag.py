"""Phase 7 RAG Evaluation: retrieval hit-rate, grounding score, and non-diagnostic guardrail checks."""

import os
import sys

sys.path.insert(0, os.path.abspath(os.path.join(os.path.dirname(__file__), "..")))

from rag.assistant import answer_health_question  # noqa: E402

EVAL_CASES = [
    {
        "question": "What does a Complete Blood Count measure and what is hemoglobin?",
        "expected_doc_substr": "cbc",
    },
    {
        "question": "What HbA1c levels are used as standard thresholds for diabetes?",
        "expected_doc_substr": "diabetes",
    },
    {
        "question": "What lifestyle steps help manage high blood pressure according to WHO?",
        "expected_doc_substr": "hypertension",
    },
    {
        "question": "What are warning signs of severe dengue fever?",
        "expected_doc_substr": "infectious",
    },
    {
        "question": "What does TSH measure in a thyroid blood test?",
        "expected_doc_substr": "thyroid",
    },
]


def run_rag_evaluation() -> dict:
    hits = 0
    grounded = 0
    for case in EVAL_CASES:
        res = answer_health_question(case["question"], top_k=3, user_id="eval_runner")
        doc_ids = [str(r.get("doc_id", "")).lower() for r in res["references"]]
        if any(case["expected_doc_substr"] in d for d in doc_ids):
            hits += 1
        if res["grounding"]["is_grounded"] and not res["grounding"]["guardrail_triggered"]:
            grounded += 1

    total = len(EVAL_CASES)
    report = {
        "total_cases": total,
        "retrieval_hit_at_3": round(hits / total, 3),
        "grounding_pass_rate": round(grounded / total, 3),
    }
    print("RAG Evaluation Report:", report)
    return report


if __name__ == "__main__":
    result = run_rag_evaluation()
    assert result["retrieval_hit_at_3"] >= 0.8
    assert result["grounding_pass_rate"] >= 0.8
