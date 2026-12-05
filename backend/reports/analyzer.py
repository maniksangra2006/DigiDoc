import base64
import io
import json
import os
import re
from typing import Any, Dict, List, Optional, Tuple

import requests

from observability import trace_workflow
from rag.assistant import retrieve_medical_information
from rag.ingest import extract_text_from_file

try:
    import pytesseract  # type: ignore
    from PIL import Image  # type: ignore
    _HAS_OCR = True
except ImportError:
    pytesseract = None  # type: ignore
    Image = None  # type: ignore
    _HAS_OCR = False


# Canonical unit/terminology glossary (never overrides lab-printed reference ranges!)
TERM_EXPLANATIONS = {
    "hemoglobin": "Protein in red blood cells that carries oxygen from the lungs throughout the body.",
    "wbc": "White Blood Cells; immune cells that help respond to infections and inflammation.",
    "white blood cell": "White Blood Cells; immune cells that help respond to infections and inflammation.",
    "platelets": "Blood cell fragments that help blood clot properly.",
    "rbc": "Red Blood Cells; cells that transport oxygen.",
    "hematocrit": "Percentage of blood volume made up of red blood cells.",
    "glucose": "Blood sugar level, a primary energy source regulated by insulin.",
    "fasting glucose": "Blood sugar measured after fasting, commonly used in metabolic screening.",
    "hba1c": "Glycated hemoglobin reflecting average blood sugar levels over roughly 2–3 months.",
    "alt": "Alanine Aminotransferase, a liver-associated enzyme.",
    "ast": "Aspartate Aminotransferase, an enzyme found in the liver and muscle tissues.",
    "bilirubin": "Yellowish pigment processed by the liver from normal red blood cell breakdown.",
    "creatinine": "A waste product filtered by the kidneys, used alongside eGFR to assess kidney filtration.",
    "egfr": "Estimated Glomerular Filtration Rate, an estimate of how well the kidneys filter blood.",
    "tsh": "Thyroid-Stimulating Hormone, produced by the pituitary gland to regulate thyroid activity.",
    "total cholesterol": "Combined measure of cholesterol fractions circulating in the blood.",
    "ldl": "Low-Density Lipoprotein cholesterol, often monitored in cardiovascular risk assessment.",
    "hdl": "High-Density Lipoprotein cholesterol, which helps transport cholesterol away from arteries.",
    "triglycerides": "A type of lipid (fat) carried in the bloodstream.",
}

SPECIALTY_HINTS = {
    "hemoglobin": "Hematologist / General Physician",
    "wbc": "Hematologist / General Physician",
    "platelets": "Hematologist / General Physician",
    "glucose": "Endocrinologist",
    "fasting glucose": "Endocrinologist",
    "hba1c": "Endocrinologist",
    "tsh": "Endocrinologist",
    "alt": "Hepatologist / Gastroenterologist",
    "ast": "Hepatologist / Gastroenterologist",
    "bilirubin": "Hepatologist / Gastroenterologist",
    "creatinine": "Nephrologist / General Physician",
    "egfr": "Nephrologist",
    "ldl": "Cardiologist",
    "total cholesterol": "Cardiologist",
    "triglycerides": "Cardiologist",
}


def _gemini_ocr_bytes(file_bytes: bytes, mime_type: str) -> str:
    api_key = os.getenv("GEMINI_API_KEY", "").strip()
    if not api_key:
        return ""
    try:
        model = os.getenv("GEMINI_MODEL", "gemini-2.5-flash")
        b64 = base64.b64encode(file_bytes).decode("ascii")
        resp = requests.post(
            f"https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent?key={api_key}",
            json={
                "contents": [{
                    "parts": [
                        {"text": "Transcribe all laboratory test names, numeric values, units, and printed reference ranges verbatim from this medical report. Do not interpret or alter units."},
                        {"inline_data": {"mime_type": mime_type, "data": b64}},
                    ]
                }]
            },
            timeout=20,
        )
        if resp.status_code == 200:
            cands = resp.json().get("candidates", [])
            if cands:
                return "".join(p.get("text", "") for p in cands[0].get("content", {}).get("parts", [])).strip()
    except Exception:
        pass
    return ""


def extract_report_text(file_bytes: bytes, filename: str = "", content_type: str = "") -> Dict[str, Any]:
    """Tool 1: Extract text from PDF/text reports, falling back to OCR for scanned reports/images."""
    lower = (filename or "").lower()
    ctype = (content_type or "").lower()
    is_image = any(lower.endswith(ext) for ext in (".png", ".jpg", ".jpeg", ".webp", ".tiff")) or ctype.startswith("image/")
    is_pdf = lower.endswith(".pdf") or "pdf" in ctype

    text = ""
    method = "plain_text"
    uncertainty_flags: List[str] = []

    if is_image:
        method = "ocr_unavailable"
        if _HAS_OCR and pytesseract is not None and Image is not None:
            try:
                img = Image.open(io.BytesIO(file_bytes))
                text = pytesseract.image_to_string(img) or ""
                if text.strip():
                    method = "tesseract_ocr"
            except Exception as exc:
                uncertainty_flags.append(f"Local OCR failed: {exc}")
        if not text.strip():
            gemini_text = _gemini_ocr_bytes(file_bytes, content_type or "image/png")
            if gemini_text:
                text = gemini_text
                method = "gemini_vision_ocr"
            else:
                uncertainty_flags.append("Image OCR could not extract text in the current offline/no-tesseract environment.")
    elif is_pdf:
        text = extract_text_from_file(file_bytes, filename=filename, content_type=content_type)
        method = "pdf_text"
        if len(text.strip()) < 25:
            # Likely a scanned PDF
            gemini_text = _gemini_ocr_bytes(file_bytes, "application/pdf")
            if gemini_text:
                text = gemini_text
                method = "gemini_pdf_ocr"
            else:
                uncertainty_flags.append("PDF appears scanned or has sparse selectable text; OCR fallback unavailable.")
    else:
        text = file_bytes.decode("utf-8", errors="ignore")
        method = "plain_text"

    return {
        "text": text.strip(),
        "extraction_method": method,
        "char_count": len(text.strip()),
        "uncertainty_flags": uncertainty_flags,
    }


def _parse_range_bounds(ref_range: str) -> Optional[Tuple[float, float]]:
    if not ref_range:
        return None
    m = re.search(r"(-?\d+(?:\.\d+)?)\s*[-–to]+\s*(-?\d+(?:\.\d+)?)", ref_range)
    if m:
        low, high = float(m.group(1)), float(m.group(2))
        if low <= high:
            return (low, high)
    return None


def _clean_test_name(raw: str) -> str:
    cleaned = re.sub(r"[^A-Za-z0-9\s()/-]", " ", raw).strip(" :-")
    cleaned = re.sub(r"\s+", " ", cleaned)
    return cleaned


def extract_lab_parameters(text: str) -> List[Dict[str, Any]]:
    """Tool 2: Parse lab test names, numeric values, original units, and lab-printed reference ranges."""
    if not text or not text.strip():
        return []

    params: List[Dict[str, Any]] = []
    seen_tests = set()

    # Pattern matches lines like:
    # "Hemoglobin: 12.5 g/dL (Ref: 13.5 - 17.5)"
    # "WBC   8.4  10^3/uL   4.0 - 11.0"
    # "HbA1c 6.2 % (4.0 - 5.6)"
    line_pattern = re.compile(
        r"^(?P<test>[A-Za-z][A-Za-z0-9\s()/%-]{1,42}?)"
        r"[\s:|\t]+"
        r"(?P<value>-?\d+(?:\.\d+)?)"
        r"(?:\s*(?P<unit>(?:g/dL|mg/dL|mmol/L|mIU/L|IU/L|U/L|u/L|%|K/uL|10\^\d+/[a-zA-Z]+|cells/uL|mEq/L|ng/mL|pg/mL|fL|pg|g/L|L/L|mL/min(?:/1\.73m2)?)))?"
        r"(?:.*?(?:ref(?:erence)?(?:\s*range)?[\s:]*|\()?(?P<range>\d+(?:\.\d+)?\s*[-–to]+\s*\d+(?:\.\d+)?)\)?(?:\s*(?P<range_unit>[A-Za-z0-9/%^.-]+))?)?",
        re.IGNORECASE,
    )

    for raw_line in text.splitlines():
        line = raw_line.strip()
        if len(line) < 4:
            continue
        m = line_pattern.match(line)
        if not m:
            continue

        test_name = _clean_test_name(m.group("test"))
        if not test_name or len(test_name) < 2:
            continue
        if test_name.lower() in ("date", "age", "patient", "page", "report", "phone", "id", "sample"):
            continue

        try:
            value = float(m.group("value"))
        except ValueError:
            continue

        unit = (m.group("unit") or "").strip()
        ref_raw = (m.group("range") or "").strip()
        ref_range = ref_raw if ref_raw else "lab-specific range"

        bounds = _parse_range_bounds(ref_raw)
        if bounds is None:
            status = "requires_context"
        elif value < bounds[0]:
            status = "below_lab_range"
        elif value > bounds[1]:
            status = "above_lab_range"
        else:
            status = "within_lab_range"

        key = test_name.lower()
        if key in seen_tests:
            continue
        seen_tests.add(key)

        confidence = 0.92 if (unit and bounds is not None) else (0.78 if unit else 0.62)
        params.append({
            "test": test_name,
            "value": value,
            "unit": unit or "unspecified",
            "reference_range": ref_range,
            "status": status,
            "confidence": confidence,
        })

    return params


def validate_extracted_values(parameters: List[Dict[str, Any]]) -> Dict[str, Any]:
    """Tool 3: Validate plausibility, preserve original units/ranges, and flag extraction uncertainty."""
    validated: List[Dict[str, Any]] = []
    uncertainty_flags: List[str] = []

    if not parameters:
        uncertainty_flags.append("No structured laboratory parameters could be reliably extracted from the text.")

    for param in parameters:
        item = dict(param)
        test_lower = str(item.get("test", "")).lower()
        val = item.get("value")
        unit = item.get("unit", "unspecified")
        ref_range = item.get("reference_range", "lab-specific range")

        item_flags: List[str] = []
        if unit == "unspecified":
            item_flags.append("Original unit missing from source text; verify on original report.")
            item["confidence"] = min(float(item.get("confidence", 0.6)), 0.6)
        if ref_range == "lab-specific range":
            item_flags.append("Lab-specific reference range not found; marked as 'requires_context'.")
            item["status"] = "requires_context"
        if isinstance(val, (int, float)) and val < 0:
            item_flags.append("Negative lab value flagged for extraction review.")
            item["confidence"] = 0.3
        if "hemoglobin" in test_lower and isinstance(val, (int, float)) and (val > 30 or val < 1):
            item_flags.append("Unusual numeric magnitude for Hemoglobin; verify OCR/unit.")
            item["confidence"] = 0.4

        if item_flags:
            uncertainty_flags.extend(f"{item['test']}: {f}" for f in item_flags)
        item["uncertainty_notes"] = item_flags
        validated.append(item)

    avg_conf = round(sum(float(p.get("confidence", 0.5)) for p in validated) / len(validated), 3) if validated else 0.0
    return {
        "validated_parameters": validated,
        "extraction_confidence": avg_conf,
        "uncertainty_flags": list(dict.fromkeys(uncertainty_flags)),
    }


def retrieve_medical_information_for_params(parameters: List[Dict[str, Any]]) -> List[Dict[str, Any]]:
    """Tool 4: Retrieve trusted public-health explanations for extracted lab terms."""
    explanations: List[Dict[str, Any]] = []
    seen_docs = set()

    for param in parameters[:6]:
        test_name = str(param.get("test", ""))
        lower = test_name.lower()
        glossary_desc = None
        for key, desc in TERM_EXPLANATIONS.items():
            if key in lower:
                glossary_desc = desc
                break

        rag_hits = retrieve_medical_information(f"{test_name} lab test reference", top_k=1)
        citation = None
        if rag_hits:
            hit = rag_hits[0]
            if hit.get("doc_id") not in seen_docs:
                seen_docs.add(hit.get("doc_id"))
            citation = {
                "title": hit.get("title"),
                "source_name": hit.get("source_name"),
                "source_url": hit.get("source_url"),
                "excerpt": hit.get("text"),
            }

        explanations.append({
            "test": test_name,
            "plain_language_meaning": glossary_desc or "Laboratory measurement evaluated in clinical context by your doctor.",
            "reference_citation": citation,
        })

    return explanations


def generate_report_summary(
    validated_result: Dict[str, Any],
    rag_explanations: List[Dict[str, Any]],
) -> Dict[str, Any]:
    """Tool 5: Generate a patient-friendly, non-diagnostic report summary with specialist hints."""
    params = validated_result.get("validated_parameters", [])
    uncertainty_flags = validated_result.get("uncertainty_flags", [])

    out_of_range = [p for p in params if p.get("status") in ("above_lab_range", "below_lab_range")]
    requires_context = [p for p in params if p.get("status") == "requires_context"]

    recommended_specialties: List[str] = []
    for p in out_of_range + params:
        t_lower = str(p.get("test", "")).lower()
        for key, spec in SPECIALTY_HINTS.items():
            if key in t_lower and spec not in recommended_specialties:
                recommended_specialties.append(spec)
    if not recommended_specialties:
        recommended_specialties.append("General Physician")

    overview_parts: List[str] = []
    if not params:
        overview_parts.append("No structured laboratory parameters were detected automatically.")
    else:
        overview_parts.append(f"Extracted {len(params)} laboratory parameter(s) while preserving original units and printed reference ranges.")
        if out_of_range:
            names = ", ".join(p["test"] for p in out_of_range)
            overview_parts.append(f"Values outside the lab-printed reference range: {names}. These should be reviewed with a doctor alongside your symptoms and history.")
        if requires_context:
            names = ", ".join(p["test"] for p in requires_context)
            overview_parts.append(f"Values marked 'requires_context' (missing lab-specific range in report text): {names}.")

    return {
        "overview": " ".join(overview_parts),
        "total_parameters": len(params),
        "out_of_range_count": len(out_of_range),
        "requires_context_count": len(requires_context),
        "terminology_explanations": rag_explanations,
        "suggested_specialties": recommended_specialties[:3],
        "uncertainty_flags": uncertainty_flags,
        "safety_disclaimer": (
            "Important: Isolated lab values cannot diagnose a medical condition. "
            "Original units and lab-specific reference ranges are preserved for review with a qualified clinician."
        ),
    }


def analyze_medical_report(
    file_bytes: bytes,
    filename: str = "report.txt",
    content_type: str = "text/plain",
    user_id: str = "anonymous",
) -> Dict[str, Any]:
    """End-to-end Phase 3 Medical Report Analysis Workflow."""
    with trace_workflow("medical_report_analysis", user_id=user_id, metadata={"filename": filename}) as tracer:
        extracted = extract_report_text(file_bytes, filename=filename, content_type=content_type)
        tracer.span("extract_report_text", {"filename": filename}, {"method": extracted["extraction_method"], "chars": extracted["char_count"]})

        raw_params = extract_lab_parameters(extracted["text"])
        tracer.span("extract_lab_parameters", output_data={"count": len(raw_params)})

        validated = validate_extracted_values(raw_params)
        combined_flags = list(dict.fromkeys(extracted["uncertainty_flags"] + validated["uncertainty_flags"]))
        validated["uncertainty_flags"] = combined_flags
        tracer.span("validate_extracted_values", output_data={"confidence": validated["extraction_confidence"]})

        explanations = retrieve_medical_information_for_params(validated["validated_parameters"])
        tracer.span("retrieve_medical_information", output_data={"explanations": len(explanations)})

        summary = generate_report_summary(validated, explanations)
        tracer.span("generate_report_summary", output_data={"suggested_specialties": summary["suggested_specialties"]})

        return {
            "extraction_method": extracted["extraction_method"],
            "raw_text_preview": extracted["text"][:1500],
            "raw_text": extracted["text"],
            "parameters": validated["validated_parameters"],
            "extraction_confidence": validated["extraction_confidence"],
            "uncertainty_flags": combined_flags,
            "summary": summary,
            "trace_id": tracer.trace_id,
        }
