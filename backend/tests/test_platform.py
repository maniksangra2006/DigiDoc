import os
import sys
import uuid

sys.path.insert(0, os.path.abspath(os.path.join(os.path.dirname(__file__), "..")))

os.environ["ALLOW_DEV_TOKENS"] = "True"

from fastapi.testclient import TestClient  # noqa: E402
from database import ensure_schema_migrations  # noqa: E402
from main import app  # noqa: E402
from security import decrypt_text, encrypt_text  # noqa: E402

ensure_schema_migrations()
client = TestClient(app)


def _unique_email(prefix: str) -> str:
    return f"{prefix}_{uuid.uuid4().hex[:8]}@digidoc-test.local"


def test_email_auth_register_and_login():
    email = _unique_email("patient")
    reg = client.post(
        "/api/auth/register",
        json={
            "email": email,
            "password": "StrongPassword123",
            "name": "Eleanor Vance",
            "role": "patient",
            "consent_accepted": True,
        },
    )
    assert reg.status_code == 201, reg.text
    reg_data = reg.json()
    assert reg_data["access_token"]
    assert reg_data["user"]["email"] == email
    assert reg_data["user"]["role"] == "patient"

    # Bad password denied
    bad_login = client.post("/api/auth/login", json={"email": email, "password": "wrong"})
    assert bad_login.status_code == 401

    # Valid login succeeds
    login = client.post("/api/auth/login", json={"email": email, "password": "StrongPassword123"})
    assert login.status_code == 200
    token = login.json()["access_token"]
    me = client.get("/api/auth/me", headers={"Authorization": f"Bearer {token}"})
    assert me.status_code == 200
    assert me.json()["name"] == "Eleanor Vance"


def test_encryption_consent_access_control_and_reports():
    # Verify encryption roundtrip
    secret = "Sensitive Patient Report: Hemoglobin 11.4 g/dL"
    enc = encrypt_text(secret)
    assert secret not in enc
    assert decrypt_text(enc) == secret

    email1 = _unique_email("p1")
    r1 = client.post(
        "/api/auth/register",
        json={"email": email1, "password": "Password123", "name": "Patient One", "role": "patient"},
    )
    t1 = r1.json()["access_token"]
    h1 = {"Authorization": f"Bearer {t1}"}

    email2 = _unique_email("p2")
    r2 = client.post(
        "/api/auth/register",
        json={"email": email2, "password": "Password123", "name": "Patient Two", "role": "patient"},
    )
    t2 = r2.json()["access_token"]
    h2 = {"Authorization": f"Bearer {t2}"}

    # Upload text report
    rep = client.post(
        "/api/reports/analyze-text",
        headers=h1,
        json={
            "filename": "cbc_march.txt",
            "raw_text": "Hemoglobin: 12.5 g/dL\nWBC: 7.5 K/uL (Ref: 4.0 - 11.0)",
        },
    )
    assert rep.status_code == 200, rep.text
    rep_data = rep.json()
    report_id = rep_data["id"]
    params = {p["test"].lower(): p for p in rep_data["parameters"]}
    assert params["hemoglobin"]["unit"] == "g/dL"
    assert params["hemoglobin"]["status"] == "requires_context"
    assert params["wbc"]["status"] == "within_lab_range"

    # Cross-user access control must reject patient 2
    forbidden = client.get(f"/api/reports/{report_id}", headers=h2)
    assert forbidden.status_code == 403

    # Revoking consent blocks report upload
    revoke = client.post(
        "/api/consents",
        headers=h1,
        json={"consent_type": "medical_report_storage", "granted": False},
    )
    assert revoke.status_code == 200
    blocked = client.post(
        "/api/reports/analyze-text",
        headers=h1,
        json={"filename": "blocked.txt", "raw_text": "Hemoglobin: 13.0 g/dL"},
    )
    assert blocked.status_code == 403


def test_rag_health_assistant():
    email = _unique_email("rag")
    reg = client.post(
        "/api/auth/register",
        json={"email": email, "password": "Password123", "name": "RAG User", "role": "patient"},
    )
    headers = {"Authorization": f"Bearer {reg.json()['access_token']}"}

    resp = client.post(
        "/api/rag/query",
        headers=headers,
        json={"question": "What does HbA1c measure in blood tests?", "top_k": 3},
    )
    assert resp.status_code == 200, resp.text
    data = resp.json()
    assert data["answer"]
    assert len(data["references"]) >= 1
    assert data["grounding"]["is_grounded"] is True
    assert "not a personal diagnosis" in data["disclaimer"].lower()


def test_doctor_recommendation_symptom_shap_and_coordinator():
    # Register a doctor & update clinic location + fee
    doc_email = _unique_email("doc")
    doc_reg = client.post(
        "/api/auth/register",
        json={
            "email": doc_email,
            "password": "Password123",
            "name": "Jasmine Nelson",
            "role": "doctor",
            "specialty": "Hematologist",
        },
    )
    assert doc_reg.status_code == 201
    doc_headers = {"Authorization": f"Bearer {doc_reg.json()['access_token']}"}
    upd = client.put(
        "/api/doctor/profile",
        headers=doc_headers,
        json={
            "specialty": "Hematologist",
            "latitude": 28.5360,
            "longitude": 77.3915,
            "is_available": True,
            "consultation_fee": 450,
            "experience_years": 10,
            "rating": 4.9,
            "consultation_modes": ["in_person", "video"],
        },
    )
    assert upd.status_code == 200

    # Register patient
    p_email = _unique_email("coord")
    p_reg = client.post(
        "/api/auth/register",
        json={"email": p_email, "password": "Password123", "name": "Coordinator Patient", "role": "patient"},
    )
    p_headers = {"Authorization": f"Bearer {p_reg.json()['access_token']}"}

    # Upload blood report
    rep = client.post(
        "/api/reports/analyze-text",
        headers=p_headers,
        json={"filename": "blood.txt", "raw_text": "Hemoglobin: 10.2 g/dL (Ref: 12.0 - 15.5)"},
    )
    assert rep.status_code == 200
    report_id = rep.json()["id"]

    # Phase 5: Symptom prediction + SHAP
    pred = client.post(
        "/api/predict",
        headers=p_headers,
        json={"symptoms": ["fatigue", "dizziness", "headache"], "duration_days": 3, "severity": "moderate"},
    )
    assert pred.status_code == 200, pred.text
    pred_data = pred.json()
    assert pred_data["success"] is True
    assert len(pred_data["shap_explanation"]) > 0
    assert pred_data["confidence_evaluation"]["calibration_tier"] in ("high", "moderate", "low")

    # Phase 4: Deterministic Doctor Recommendation
    rec = client.post(
        "/api/doctors/recommend",
        headers=p_headers,
        json={
            "query": "Find a hematologist under 600 within 10km",
            "latitude": 28.5355,
            "longitude": 77.3910,
        },
    )
    assert rec.status_code == 200
    rec_data = rec.json()
    assert rec_data["count"] >= 1
    assert "score_breakdown" in rec_data["recommendations"][0]

    # Phase 6: Healthcare Coordinator with permission gate
    coord = client.post(
        "/api/coordinator/chat",
        headers=p_headers,
        json={
            "message": "Explain my blood report and help me find a relevant specialist and book an appointment",
            "latitude": 28.5355,
            "longitude": 77.3910,
            "report_id": report_id,
        },
    )
    assert coord.status_code == 200, coord.text
    c_data = coord.json()
    assert "medical_report_workflow" in c_data["workflows_executed"]
    assert "doctor_discovery_workflow" in c_data["workflows_executed"]
    assert c_data["pending_approval"] is not None
    approval_id = c_data["pending_approval"]["approval_id"]

    # User approves the sensitive action -> booking created
    approved = client.post(
        "/api/coordinator/approve",
        headers=p_headers,
        json={"approval_id": approval_id, "approve": True},
    )
    assert approved.status_code == 200, approved.text
    assert approved.json()["status"] == "executed"
    assert approved.json()["booking"]["id"] is not None
