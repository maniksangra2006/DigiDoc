import datetime
import re
import uuid
from typing import Any, Dict, List, Optional, TypedDict

from sqlalchemy.orm import Session

import models
from doctors.recommender import extract_search_filters, recommend_doctors
from observability import trace_workflow
from rag.assistant import answer_health_question
from reports.analyzer import generate_report_summary, retrieve_medical_information_for_params, validate_extracted_values
from security import record_audit_log
from symptoms.predictor import run_upgraded_prediction

try:
    from langgraph.graph import END, StateGraph  # type: ignore
    _HAS_LANGGRAPH = True
except ImportError:
    StateGraph = None  # type: ignore
    END = "__end__"
    _HAS_LANGGRAPH = False


class CoordinatorState(TypedDict, total=False):
    user_id: str
    user_name: str
    message: str
    latitude: float
    longitude: float
    report_id: Optional[int]
    symptoms: Optional[List[str]]
    approve_sensitive_actions: bool
    workflows_to_run: List[str]
    workflows_executed: List[str]
    report_result: Optional[Dict[str, Any]]
    symptom_result: Optional[Dict[str, Any]]
    rag_result: Optional[Dict[str, Any]]
    doctor_result: Optional[Dict[str, Any]]
    inferred_specialty: Optional[str]
    pending_approval: Optional[Dict[str, Any]]
    final_response: str
    errors: List[str]


def _classify_intent(state: CoordinatorState) -> CoordinatorState:
    msg = (state.get("message") or "").lower()
    workflows: List[str] = []

    if state.get("report_id") is not None or any(
        k in msg for k in ("report", "blood test", "lab", "cbc", "hemoglobin", "hba1c", "thyroid", "liver", "cholesterol")
    ):
        workflows.append("report_analysis")

    if state.get("symptoms") or any(k in msg for k in ("symptom", "predict", "fever", "headache", "rash", "cough", "pain")):
        workflows.append("symptom_info")

    if any(
        k in msg
        for k in ("doctor", "specialist", "cardiologist", "neurologist", "dermatologist", "clinic", "book", "schedule", "appointment", "find")
    ):
        workflows.append("doctor_discovery")

    if any(k in msg for k in ("explain", "what is", "why", "guideline", "who", "information", "mean", "about")) or not workflows:
        workflows.append("health_info")

    if any(k in msg for k in ("book", "schedule", "share my report", "send report", "reserve")):
        workflows.append("permission_gate")

    state["workflows_to_run"] = workflows
    state["workflows_executed"] = []
    state["errors"] = []
    return state


def build_coordinator_graph(
    db: Session,
    model: Any,
    all_symptoms: List[str],
    disease_metadata_fn: Any,
):
    """Build the Phase 6 LangGraph Healthcare Coordinator workflow."""

    def report_node(state: CoordinatorState) -> CoordinatorState:
        if "report_analysis" not in state.get("workflows_to_run", []):
            return state
        try:
            q = db.query(models.MedicalReport).filter(models.MedicalReport.user_id == state["user_id"])
            if state.get("report_id") is not None:
                q = q.filter(models.MedicalReport.id == state["report_id"])
            report = q.order_by(models.MedicalReport.created_at.desc()).first()

            if not report:
                state["report_result"] = {
                    "found": False,
                    "message": "No uploaded medical report found yet. Upload a PDF/image/text lab report so I can parse and explain it.",
                }
            else:
                params = report.parsed_parameters_json or []
                validated = validate_extracted_values(params)
                explanations = retrieve_medical_information_for_params(validated["validated_parameters"])
                summary = report.summary_json or generate_report_summary(validated, explanations)
                specs = summary.get("suggested_specialties") or []
                if specs and not state.get("inferred_specialty"):
                    # Use first primary specialty token (e.g. "Hematologist" from "Hematologist / General Physician")
                    state["inferred_specialty"] = specs[0].split("/")[0].strip()

                state["report_result"] = {
                    "found": True,
                    "report_id": report.id,
                    "filename": report.filename,
                    "parameters": params,
                    "summary": summary,
                }
            state["workflows_executed"].append("medical_report_workflow")
        except Exception as exc:
            state["errors"].append(f"Report workflow error: {exc}")
        return state

    def symptom_node(state: CoordinatorState) -> CoordinatorState:
        if "symptom_info" not in state.get("workflows_to_run", []):
            return state
        symptoms = state.get("symptoms") or []
        if not symptoms and all_symptoms:
            # Check if message explicitly mentions canonical symptoms
            msg_norm = re.sub(r"\s+", "_", (state.get("message") or "").lower())
            symptoms = [s for s in all_symptoms if s in msg_norm or s.replace("_", " ") in (state.get("message") or "").lower()]

        if symptoms and model is not None:
            try:
                pred = run_upgraded_prediction(
                    model=model,
                    all_symptoms=all_symptoms,
                    disease_metadata_fn=disease_metadata_fn,
                    symptoms_input=symptoms,
                    user_id=state["user_id"],
                )
                state["symptom_result"] = pred
                if pred.get("predictions") and not state.get("inferred_specialty"):
                    spec = pred["predictions"][0].get("doctor_specialty", "General Physician")
                    state["inferred_specialty"] = spec.split("/")[0].strip()
                state["workflows_executed"].append("symptom_information_workflow")
            except Exception as exc:
                state["errors"].append(f"Symptom workflow error: {exc}")
        return state

    def health_info_node(state: CoordinatorState) -> CoordinatorState:
        if "health_info" not in state.get("workflows_to_run", []):
            return state
        try:
            query_text = state.get("message", "")
            if state.get("report_result") and state["report_result"].get("found"):
                params = state["report_result"].get("parameters", [])
                if params:
                    test_names = ", ".join(p.get("test", "") for p in params[:4])
                    query_text = f"{query_text} {test_names}".strip()
            rag_res = answer_health_question(query_text, top_k=3, user_id=state["user_id"])
            state["rag_result"] = rag_res
            state["workflows_executed"].append("health_information_workflow")
        except Exception as exc:
            state["errors"].append(f"Health info workflow error: {exc}")
        return state

    def doctor_node(state: CoordinatorState) -> CoordinatorState:
        if "doctor_discovery" not in state.get("workflows_to_run", []):
            return state
        try:
            saved_prefs = (
                db.query(models.ConsultationPreference)
                .filter(models.ConsultationPreference.user_id == state["user_id"])
                .first()
            )
            filters = extract_search_filters(
                query=state.get("message"),
                explicit_specialty=state.get("inferred_specialty"),
                latitude=state.get("latitude", 28.5355),
                longitude=state.get("longitude", 77.3910),
                saved_prefs=saved_prefs,
            )
            rec = recommend_doctors(db, filters, user_id=state["user_id"])
            # If narrow specialty had 0 matches, broaden without specialty filter so user still sees available nearby doctors
            if rec["count"] == 0 and filters.get("specialty"):
                broad_filters = dict(filters)
                broad_filters["specialty"] = None
                rec = recommend_doctors(db, broad_filters, user_id=state["user_id"])
                rec["note"] = f"No local '{filters['specialty']}' found; showing top-rated nearby specialists instead."
            state["doctor_result"] = rec
            state["workflows_executed"].append("doctor_discovery_workflow")
        except Exception as exc:
            state["errors"].append(f"Doctor discovery workflow error: {exc}")
        return state

    def permission_gate_node(state: CoordinatorState) -> CoordinatorState:
        if "permission_gate" not in state.get("workflows_to_run", []):
            return state
        recs = (state.get("doctor_result") or {}).get("recommendations") or []
        if not recs:
            return state

        top_doc = recs[0]
        report_id = (state.get("report_result") or {}).get("report_id")
        action_type = "book_and_share_report" if report_id else "book_appointment"
        summary = (
            f"Approval required before scheduling with Dr. {top_doc['name']} ({top_doc['specialty']})"
            + (f" and sharing report #{report_id}." if report_id else ".")
        )
        approval_id = uuid.uuid4().hex
        payload = {
            "doctor_id": top_doc["user_id"],
            "doctor_name": top_doc["name"],
            "specialty": top_doc["specialty"],
            "clinic_address": f"{top_doc.get('clinic_name', 'City Hospital')}, {top_doc.get('address', '')}",
            "date": (datetime.date.today() + datetime.timedelta(days=1)).isoformat(),
            "time": "10:00 AM",
            "report_id": report_id,
            "symptoms": state.get("symptoms") or ["Coordinator Consultation"],
        }
        pending = models.PendingActionApproval(
            id=approval_id,
            user_id=state["user_id"],
            action_type=action_type,
            payload_json=payload,
            summary=summary,
            status="pending",
        )
        db.add(pending)
        db.commit()

        state["pending_approval"] = {
            "approval_id": approval_id,
            "requires_approval": True,
            "action_type": action_type,
            "summary": summary,
            "proposed_action": payload,
        }
        state["workflows_executed"].append("permission_gate_pause")
        return state

    def synthesize_node(state: CoordinatorState) -> CoordinatorState:
        sections: List[str] = []
        rep = state.get("report_result")
        if rep:
            if rep.get("found"):
                sections.append(f"**Medical Report ({rep['filename']})**: {rep['summary'].get('overview', '')}")
            else:
                sections.append(f"**Medical Report**: {rep.get('message')}")

        sym = state.get("symptom_result")
        if sym:
            top_d = sym.get("top_disease")
            conf = (sym.get("confidence_evaluation") or {}).get("top_confidence", 0.0)
            sections.append(f"**Symptom Pattern Analysis**: Top statistical pattern is *{top_d}* ({int(conf * 100)}% model score). {sym.get('safety_notice', '')}")

        rag = state.get("rag_result")
        if rag and rag.get("answer"):
            sections.append(f"**Trusted Medical Information**:\n{rag['answer']}")

        doc = state.get("doctor_result")
        if doc:
            recs = doc.get("recommendations", [])
            if recs:
                top_names = ", ".join(f"Dr. {d['name']} ({d['specialty']}, Score {d['match_score']}/100)" for d in recs[:3])
                sections.append(f"**Recommended Specialists**: {top_names}")
            else:
                sections.append("**Recommended Specialists**: No matching doctors found within the current filters.")

        if state.get("pending_approval"):
            sections.append(f"**Permission Required**: {state['pending_approval']['summary']}")

        state["final_response"] = "\n\n".join(sections) if sections else "I am ready to help with medical information, report explanations, symptom checks, or finding a specialist."
        return state

    if _HAS_LANGGRAPH and StateGraph is not None:
        graph = StateGraph(CoordinatorState)
        graph.add_node("classify_intent", _classify_intent)
        graph.add_node("report_analysis", report_node)
        graph.add_node("symptom_info", symptom_node)
        graph.add_node("health_info", health_info_node)
        graph.add_node("doctor_discovery", doctor_node)
        graph.add_node("permission_gate", permission_gate_node)
        graph.add_node("synthesize", synthesize_node)

        graph.set_entry_point("classify_intent")
        graph.add_edge("classify_intent", "report_analysis")
        graph.add_edge("report_analysis", "symptom_info")
        graph.add_edge("symptom_info", "health_info")
        graph.add_edge("health_info", "doctor_discovery")
        graph.add_edge("doctor_discovery", "permission_gate")
        graph.add_edge("permission_gate", "synthesize")
        graph.add_edge("synthesize", END)
        return graph.compile(), "langgraph"

    def _sequential_runner(initial_state: CoordinatorState) -> CoordinatorState:
        s = _classify_intent(initial_state)
        s = report_node(s)
        s = symptom_node(s)
        s = health_info_node(s)
        s = doctor_node(s)
        s = permission_gate_node(s)
        return synthesize_node(s)

    return _sequential_runner, "state_machine_fallback"


def run_healthcare_coordinator(
    db: Session,
    user: models.User,
    message: str,
    model: Any,
    all_symptoms: List[str],
    disease_metadata_fn: Any,
    latitude: float = 28.5355,
    longitude: float = 77.3910,
    report_id: Optional[int] = None,
    symptoms: Optional[List[str]] = None,
    approve_sensitive_actions: bool = False,
) -> Dict[str, Any]:
    with trace_workflow("healthcare_coordinator", user_id=user.id) as tracer:
        runner, engine_name = build_coordinator_graph(db, model, all_symptoms, disease_metadata_fn)
        initial: CoordinatorState = {
            "user_id": user.id,
            "user_name": user.name,
            "message": message,
            "latitude": latitude,
            "longitude": longitude,
            "report_id": report_id,
            "symptoms": symptoms,
            "approve_sensitive_actions": approve_sensitive_actions,
        }
        result_state = runner.invoke(initial) if hasattr(runner, "invoke") else runner(initial)
        tracer.span("coordinator_run", {"engine": engine_name}, {"workflows": result_state.get("workflows_executed", [])})

        record_audit_log(
            db,
            user_id=user.id,
            actor_role=user.role,
            action="coordinator_query",
            resource_type="coordinator",
            status="success",
            details={"workflows_executed": result_state.get("workflows_executed", [])},
        )

        return {
            "engine": engine_name,
            "response": result_state.get("final_response", ""),
            "workflows_executed": result_state.get("workflows_executed", []),
            "report_analysis": result_state.get("report_result"),
            "symptom_analysis": result_state.get("symptom_result"),
            "health_information": result_state.get("rag_result"),
            "doctor_recommendations": result_state.get("doctor_result"),
            "pending_approval": result_state.get("pending_approval"),
            "errors": result_state.get("errors", []),
            "trace_id": tracer.trace_id,
        }


def execute_approved_action(
    db: Session,
    user: models.User,
    approval_id: str,
    approve: bool,
) -> Dict[str, Any]:
    pending = (
        db.query(models.PendingActionApproval)
        .filter(
            models.PendingActionApproval.id == approval_id,
            models.PendingActionApproval.user_id == user.id,
        )
        .first()
    )
    if not pending:
        raise KeyError("Approval request not found.")
    if pending.status != "pending":
        raise ValueError(f"Approval request already processed with status '{pending.status}'.")

    pending.decided_at = datetime.datetime.utcnow()
    if not approve:
        pending.status = "rejected"
        db.commit()
        record_audit_log(
            db,
            user_id=user.id,
            actor_role=user.role,
            action="coordinator_action_rejected",
            resource_type="pending_approval",
            resource_id=approval_id,
        )
        return {"status": "rejected", "approval_id": approval_id, "booking": None}

    payload = pending.payload_json or {}
    notes = "Booked via Healthcare Coordinator with user approval."
    if payload.get("report_id"):
        notes += f" Shared Report ID: #{payload['report_id']}."

    booking = models.Booking(
        user_id=user.id,
        doctor_id=payload["doctor_id"],
        patient_name=user.name,
        symptoms=payload.get("symptoms") or ["Consultation"],
        date=payload["date"],
        time=payload["time"],
        consultation_mode="in_person",
        status="pending",
        clinic_address=payload.get("clinic_address", "City Hospital"),
        additional_notes=notes,
        user_approved=True,
    )
    db.add(booking)
    pending.status = "executed"
    db.commit()
    db.refresh(booking)

    record_audit_log(
        db,
        user_id=user.id,
        actor_role=user.role,
        action="coordinator_action_executed",
        resource_type="booking",
        resource_id=str(booking.id),
        details={"approval_id": approval_id, "shared_report_id": payload.get("report_id")},
    )

    return {
        "status": "executed",
        "approval_id": approval_id,
        "booking": {
            "id": booking.id,
            "doctor_id": booking.doctor_id,
            "date": booking.date,
            "time": booking.time,
            "status": booking.status,
            "clinic_address": booking.clinic_address,
        },
    }
