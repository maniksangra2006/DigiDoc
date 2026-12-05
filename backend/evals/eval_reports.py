"""Phase 7 Medical Report Extraction Accuracy Evaluation."""

import os
import sys

sys.path.insert(0, os.path.abspath(os.path.join(os.path.dirname(__file__), "..")))

from reports.analyzer import analyze_medical_report  # noqa: E402

SAMPLE_LAB_REPORT = """
CITY DIAGNOSTIC LAB REPORT
Hemoglobin: 11.2 g/dL (Ref: 13.5 - 17.5)
WBC: 8.4 K/uL (Ref: 4.0 - 11.0)
HbA1c: 6.1 % (Ref: 4.0 - 5.6)
Creatinine: 1.0 mg/dL
""".strip()


def run_report_evaluation() -> dict:
    res = analyze_medical_report(SAMPLE_LAB_REPORT.encode("utf-8"), filename="sample_cbc.txt", content_type="text/plain")
    params = {p["test"].lower(): p for p in res["parameters"]}

    expected_tests = {"hemoglobin", "wbc", "hba1c", "creatinine"}
    found = set(params.keys())
    recall = len(expected_tests & found) / len(expected_tests)

    # Verify unit preservation and requires_context when reference range is missing
    hb_ok = params.get("hemoglobin", {}).get("unit") == "g/dL" and params.get("hemoglobin", {}).get("status") == "below_lab_range"
    creat_ok = params.get("creatinine", {}).get("status") == "requires_context"

    metrics = {
        "parameter_recall": recall,
        "unit_and_range_preserved": hb_ok,
        "missing_range_flagged_requires_context": creat_ok,
        "extraction_confidence": res["extraction_confidence"],
    }
    print("Report Extraction Evaluation:", metrics)
    return metrics


if __name__ == "__main__":
    m = run_report_evaluation()
    assert m["parameter_recall"] == 1.0
    assert m["unit_and_range_preserved"] is True
    assert m["missing_range_flagged_requires_context"] is True
