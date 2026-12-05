import math
from typing import Any, Dict, List, Optional, Tuple

import numpy as np
import pandas as pd

from observability import trace_workflow

try:
    import shap  # type: ignore
    _HAS_SHAP = True
except ImportError:
    shap = None  # type: ignore
    _HAS_SHAP = False


RED_FLAG_COMBINATIONS = [
    ({"chest_pain", "breathlessness"}, "Chest pain combined with breathlessness can indicate a cardiac or pulmonary emergency. Seek urgent medical care immediately."),
    ({"chest_pain", "sweating", "vomiting"}, "Chest pain with sweating or vomiting is a cardiac warning sign. Seek emergency care immediately."),
    ({"weakness_of_one_body_side", "slurred_speech"}, "One-sided weakness or slurred speech are stroke warning signs. Call emergency services immediately."),
    ({"coma"}, "Loss of consciousness/coma is a life-threatening emergency. Seek emergency care immediately."),
    ({"stomach_bleeding"}, "Gastrointestinal bleeding requires urgent clinical assessment."),
]


def validate_symptom_input(
    symptoms_input: Any,
    all_symptoms: List[str],
) -> Tuple[Dict[str, int], List[str], List[str]]:
    """Validate structured symptom input against canonical model features."""
    known = set(all_symptoms)
    selected: List[str] = []
    unknown: List[str] = []

    if isinstance(symptoms_input, list):
        for raw in symptoms_input:
            key = str(raw).strip()
            if not key:
                continue
            if key in known:
                if key not in selected:
                    selected.append(key)
            else:
                unknown.append(key)
    elif isinstance(symptoms_input, dict):
        for k, v in symptoms_input.items():
            key = str(k).strip()
            if int(v or 0) == 1:
                if key in known:
                    if key not in selected:
                        selected.append(key)
                else:
                    unknown.append(key)

    symptom_map = {s: (1 if s in selected else 0) for s in all_symptoms}
    return symptom_map, selected, unknown


def detect_missing_information(
    selected_symptoms: List[str],
    duration_days: Optional[int],
    severity: Optional[str],
    age: Optional[int],
    sex: Optional[str],
) -> Dict[str, Any]:
    """Detect missing clinical context needed before sharing with a clinician."""
    missing: List[str] = []
    follow_ups: List[str] = []

    if len(selected_symptoms) < 2:
        missing.append("sparse_symptoms")
        follow_ups.append("Are you experiencing any accompanying symptoms (e.g., fever, fatigue, nausea, or pain)?")
    if duration_days is None:
        missing.append("duration_days")
        follow_ups.append("How many days have these symptoms been present?")
    if not severity:
        missing.append("severity")
        follow_ups.append("How would you describe symptom severity (mild, moderate, or severe)?")
    if age is None:
        missing.append("age")
        follow_ups.append("What is the patient's age group?")
    if not sex:
        missing.append("sex")

    return {
        "missing_information": missing,
        "follow_up_questions": follow_ups,
    }


def evaluate_confidence_and_calibration(
    probabilities: np.ndarray,
    selected_count: int,
) -> Dict[str, Any]:
    """Evaluate model confidence margin, entropy, and calibration caveats for LogisticRegression."""
    probs = np.clip(np.asarray(probabilities, dtype=float), 1e-12, 1.0)
    sorted_probs = np.sort(probs)[::-1]
    top1 = float(sorted_probs[0])
    top2 = float(sorted_probs[1]) if len(sorted_probs) > 1 else 0.0
    margin = round(top1 - top2, 4)

    entropy = -float(np.sum(probs * np.log(probs)))
    max_entropy = math.log(max(2, len(probs)))
    norm_entropy = round(entropy / max_entropy, 4)

    if selected_count <= 1 or top1 < 0.35 or margin < 0.10:
        tier = "low"
        uncertainty = "high"
        note = "Low discrimination confidence: symptoms overlap across multiple conditions or input is sparse."
    elif top1 >= 0.70 and margin >= 0.30 and norm_entropy < 0.45:
        tier = "high"
        uncertainty = "low"
        note = "Strong statistical match within the training feature space, though clinical confirmation is still required."
    else:
        tier = "moderate"
        uncertainty = "moderate"
        note = "Moderate statistical separation between top candidate conditions."

    return {
        "top_confidence": round(top1, 4),
        "runner_up_confidence": round(top2, 4),
        "confidence_margin": margin,
        "normalized_entropy": norm_entropy,
        "calibration_tier": tier,
        "uncertainty_level": uncertainty,
        "calibration_note": (
            f"{note} Note: Multinomial Logistic Regression probabilities reflect dataset pattern similarity, "
            "not calibrated real-world disease prevalence."
        ),
    }


def compute_shap_explanations(
    model: Any,
    x_df: pd.DataFrame,
    all_symptoms: List[str],
    top_class_name: str,
    top_k: int = 8,
) -> List[Dict[str, Any]]:
    """Compute exact linear SHAP values for the retained LogisticRegression model."""
    classes = list(model.classes_)
    try:
        class_idx = classes.index(top_class_name)
    except ValueError:
        class_idx = 0

    x_vec = x_df.iloc[0].to_numpy(dtype=float)
    baseline = np.zeros(len(all_symptoms), dtype=float)

    shap_vals: Optional[np.ndarray] = None
    if _HAS_SHAP and shap is not None and hasattr(model, "coef_"):
        try:
            explainer = shap.LinearExplainer(model, np.zeros((1, len(all_symptoms))))
            raw_shap = explainer.shap_values(x_df.to_numpy(dtype=float))
            if isinstance(raw_shap, list):
                shap_vals = np.asarray(raw_shap[class_idx][0], dtype=float)
            else:
                arr = np.asarray(raw_shap, dtype=float)
                shap_vals = arr[0, :, class_idx] if arr.ndim == 3 else arr[0]
        except Exception:
            shap_vals = None

    if shap_vals is None and hasattr(model, "coef_"):
        # Exact analytical linear Shapley values in log-odds space: phi_i = w_i * (x_i - E[x_i])
        coefs = np.asarray(model.coef_[class_idx], dtype=float)
        shap_vals = coefs * (x_vec - baseline)

    if shap_vals is None:
        return []

    contributions: List[Dict[str, Any]] = []
    for idx, symptom in enumerate(all_symptoms):
        val = float(shap_vals[idx])
        is_present = bool(x_vec[idx] >= 0.5)
        if is_present or abs(val) >= 0.15:
            contributions.append({
                "symptom": symptom,
                "display_name": symptom.replace("_", " ").title(),
                "present": is_present,
                "shap_value": round(val, 4),
                "direction": "supports" if val >= 0 else "against",
            })

    # Prioritize present symptoms and highest absolute SHAP impact
    contributions.sort(key=lambda c: (1 if c["present"] else 0, abs(c["shap_value"])), reverse=True)
    return contributions[:top_k]


def run_upgraded_prediction(
    model: Any,
    all_symptoms: List[str],
    disease_metadata_fn: Any,
    symptoms_input: Any,
    duration_days: Optional[int] = None,
    severity: Optional[str] = None,
    age: Optional[int] = None,
    sex: Optional[str] = None,
    user_id: str = "anonymous",
) -> Dict[str, Any]:
    """Phase 5 upgraded symptom workflow wrapping the retained LogisticRegression model."""
    with trace_workflow("symptom_prediction_shap", user_id=user_id) as tracer:
        symptom_map, selected, unknown = validate_symptom_input(symptoms_input, all_symptoms)
        if not selected:
            raise ValueError("Please provide at least one valid recognized symptom.")

        missing_info = detect_missing_information(selected, duration_days, severity, age, sex)
        tracer.span("validate_and_collect", {"selected_count": len(selected), "unknown_count": len(unknown)}, missing_info)

        input_vector = [int(symptom_map.get(s, 0)) for s in all_symptoms]
        x_df = pd.DataFrame([input_vector], columns=all_symptoms)

        prediction = model.predict(x_df)
        top_disease = str(prediction[0]).strip()
        probabilities = model.predict_proba(x_df)[0]
        classes = model.classes_

        pred_tuples = sorted(zip(classes, probabilities), key=lambda x: x[1], reverse=True)
        top_preds = pred_tuples[:5]

        predictions_list = []
        for disease_cls, prob in top_preds:
            d_name = str(disease_cls).strip()
            meta = disease_metadata_fn(d_name)
            predictions_list.append({
                "disease": d_name,
                "confidence": float(prob),
                "description": meta["description"],
                "precautions": meta["precautions"],
                "doctor_specialty": meta["doctor_specialty"],
            })

        conf_eval = evaluate_confidence_and_calibration(probabilities, len(selected))
        shap_expl = compute_shap_explanations(model, x_df, all_symptoms, str(prediction[0]))
        tracer.span("model_and_shap", {"top_disease": top_disease}, {"calibration_tier": conf_eval["calibration_tier"], "shap_count": len(shap_expl)})

        selected_set = set(selected)
        red_flags = [msg for req_set, msg in RED_FLAG_COMBINATIONS if req_set.issubset(selected_set)]
        if severity and severity.lower() == "severe" and not red_flags:
            red_flags.append("You marked your symptoms as severe. Please seek prompt in-person medical evaluation.")

        safety_notice = (
            " ".join(red_flags) + " " if red_flags else ""
        ) + (
            "Educational Triage Notice: This Logistic Regression model highlights statistical symptom patterns from historical training data. "
            "It does NOT constitute a medical diagnosis. Discuss these findings with a qualified physician."
        )

        uncertainty_msg = None
        if conf_eval["uncertainty_level"] in ("high", "moderate") or unknown:
            parts = [conf_eval["calibration_note"]]
            if unknown:
                parts.append(f"Unrecognized symptom terms ignored: {', '.join(unknown)}.")
            uncertainty_msg = " ".join(parts)

        return {
            "top_disease": top_disease,
            "symptom_map": symptom_map,
            "selected_symptoms": selected,
            "unknown_symptoms": unknown,
            "predictions": predictions_list,
            "confidence_evaluation": conf_eval,
            "shap_explanation": shap_expl,
            "missing_information": missing_info["missing_information"],
            "follow_up_questions": missing_info["follow_up_questions"],
            "uncertainty_message": uncertainty_msg,
            "safety_notice": safety_notice,
            "trace_id": tracer.trace_id,
        }
