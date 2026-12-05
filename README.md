# DigiDoc — Agentic AI Healthcare Platform

DigiDoc is an end-to-end, security-first healthcare platform combining a **glassmorphic pastel-aura Flutter app** with a **FastAPI + LangGraph Agentic AI backend**. It provides simple email authentication (no Firebase required), source-grounded medical information retrieval, encrypted medical report analysis, deterministic explainable doctor recommendation, and SHAP-explained symptom analysis.

---

## System Architecture

```mermaid
flowchart TD
    UI["Flutter App (Glassmorphic Pastel UI)"] -->|Bearer JWT Email Auth| API["FastAPI Backend"]
    API --> AUTH["PBKDF2 + HS256 JWT Auth & RBAC"]
    API --> DB["SQLAlchemy DB (SQLite / PostgreSQL)"]
    API --> SEC["Fernet / HMAC-SHA256 Encryption at Rest & Audit Logs"]
    API --> COORD["Phase 6: LangGraph Healthcare Coordinator"]
    COORD --> RAG["Phase 2: Medical RAG (WHO / NIH / CDC + Gemini)"]
    COORD --> REP["Phase 3: Medical Report Analyzer (PDF / OCR)"]
    COORD --> DOC["Phase 4: Deterministic Doctor Recommender"]
    COORD --> SYM["Phase 5: Logistic Regression + SHAP Explainer"]
    COORD --> GATE["Permission Gate (User Approval Before Booking / Sharing)"]
    API --> OBS["Phase 7: Langfuse Tracing & Structured Telemetry"]
```

---

## Key Capabilities & Phases

### Simple Email Authentication (Firebase Removed)
- Replaced Firebase Auth with **PBKDF2-HMAC-SHA256** password hashing and **HS256 JWT** tokens (`POST /api/auth/register`, `POST /api/auth/login`, `GET /api/auth/me`).
- Sessions persist locally via `shared_preferences` in Flutter (`AuthService`) for instant role-based routing (`HomePage` for patients, `DoctorHome` for doctors) without external auth SDK initialization.

### Glassmorphic & Pastel-Aura Flutter UI
- **Design System**: Implemented in [`lib/theme/app_theme.dart`](lib/theme/app_theme.dart) and [`lib/widgets/glass_components.dart`](lib/widgets/glass_components.dart) with `#F6F7FA` canvas, `#111317` obsidian active pills, Ice Blue / Blush Rose / Lavender / Mint aura cards, `BackdropFilter` frosted glass pills, horizontal capsule date/time pickers, and a floating 5-slot bottom navigation bar with a glowing center AI orb.
- **Core & AI Screens**:
  - Onboarding & Auth: `StarterPage`, `SignInPage`, `DoctorSignIn`
  - Patient Dashboard & Care Flow: `HomePage`, `SymptomsScreen`, `PredictedPage` (with SHAP feature chart & calibration tier), `DoctorListPage` (filters, budget, mode & match score), `BookingFormPage`, `BookingListPage`, `InformationPage`
  - AI & Privacy Screens: `HealthAssistantPage` (Coordinator + RAG chat with inline citations & approval cards), `MedicalReportsPage` (lab extraction, unit/range preservation & uncertainty flags), `PrivacyConsentPage` (consent toggles & live audit trail)
  - Doctor Portal: `DoctorHome`

### Phase 1 — Healthcare Data Foundation
- **SQLAlchemy Models** (`backend/models.py`): `users`, `patient_profiles`, `symptom_records`, `prediction_history`, `medical_reports`, `doctor_profiles`, `doctor_availability`, `consultation_preferences`, `user_consents`, `audit_logs`, `pending_action_approvals`, and `bookings`.
- **Security Controls** (`backend/security.py`, `backend/auth.py`):
  - Role-based access control (`require_role`) and resource ownership enforcement.
  - Explicit consent checks (`require_consent`) before storing/analyzing medical reports.
  - Encryption at rest (`encrypt_bytes` / `encrypt_text`) for stored report files and extracted text.
  - Immutable `audit_logs` on registration, login, consent updates, report uploads/views, predictions, recommendations, coordinator actions, and bookings.

### Phase 2 — Medical Information RAG System
- **Modules**: `backend/rag/knowledge_base.py`, `ingest.py`, `vector_store.py`, `retriever.py`, `assistant.py`.
- **Pipeline**: `Understand Question` → `Retrieve Trusted Sources (WHO / NIH / CDC)` → `Hybrid Semantic + BM25 Reranking` → `Gemini LLM (with extractive grounded fallback)` → `Grounding & Non-Diagnostic Guardrail Validation` → `Answer + Inline Citations [1] [2]`.
- Never presents retrieved educational content as a personal diagnosis or treatment prescription.

### Phase 3 — Medical Report Analysis Workflow
- **Module**: `backend/reports/analyzer.py`.
- **Tools**: `extract_report_text()`, `extract_lab_parameters()`, `validate_extracted_values()`, `retrieve_medical_information_for_params()`, `generate_report_summary()`.
- Supports PDF text extraction (`pypdf`), OCR fallback (`pytesseract` / Gemini Vision), structured JSON output preserving **original units and lab-printed reference ranges**, `requires_context` status when lab ranges are missing, and extraction uncertainty flags.

### Phase 4 — Intelligent Doctor Recommendation Workflow
- **Module**: `backend/doctors/recommender.py`.
- **Pipeline**: `Extract Search Filters` (from natural language or explicit filters + saved preferences) → `Filter Relevant Doctors` → `Deterministic Weighted Ranking` (`Specialty 30 + Distance 25 + Bayesian Rating 20 + Budget Fit 15 + Availability 10 = 100`) → `Check Open Slots`.
- Produces explainable `score_breakdown` and `ranking_reasons` strictly from real database records without inventing credentials or availability.

### Phase 5 — Upgraded Symptom Prediction System
- **Module**: `backend/symptoms/predictor.py`.
- Retains the trained **Scikit-Learn Logistic Regression** classifier (`backend/model.pkl`, `backend/symptoms.pkl`).
- Adds structured symptom collection (`duration_days`, `severity`, `age`, `sex`), missing-information detection & clarifying questions, confidence/margin/entropy calibration evaluation, **linear SHAP explanations** (`shap.LinearExplainer` + exact analytical log-odds Shapley values), and red-flag emergency safety notices.

### Phase 6 — Healthcare Coordinator (LangGraph)
- **Module**: `backend/coordinator/graph.py`.
- Uses `langgraph.graph.StateGraph` to orchestrate multi-step queries (e.g., *"Explain my blood report and help me find a relevant specialist"*) across report analysis, symptom info, medical RAG, and doctor discovery.
- Enforces a **permission gate** (`PendingActionApproval`) pausing sensitive actions (booking appointments or sharing reports) until the user explicitly approves via `POST /api/coordinator/approve`.

### Phase 7 — Production Readiness
- Security headers middleware (`HSTS`, `X-Content-Type-Options`, `X-Frame-Options`, `Referrer-Policy`).
- Optional **Langfuse** workflow tracing (`backend/observability.py`) with structured latency/step logging.
- Evaluation scripts (`backend/evals/eval_rag.py`, `backend/evals/eval_reports.py`) and API integration suite (`backend/tests/test_platform.py`).
- Containerized deployment via `backend/Dockerfile`, `docker-compose.yml`, and `.env.example`.

---

## Technology Stack

| Layer | Technology | Purpose |
| :--- | :--- | :--- |
| **Frontend** | Flutter (Dart 3) | Glassmorphic pastel UI across patient & doctor flows |
| **Local Session** | `shared_preferences` | Persisted JWT & user profile session |
| **Backend API** | FastAPI + Pydantic v2 | Validated REST APIs & security headers |
| **Database** | SQLAlchemy (SQLite / PostgreSQL) | Auto-migrating relational healthcare schema |
| **Auth & Security** | PyJWT + PBKDF2 + Cryptography (Fernet) | Simple email auth, RBAC, consent & encryption at rest |
| **ML & XAI** | Scikit-Learn (Logistic Regression) + SHAP | Symptom pattern scoring & feature attribution |
| **Agent & RAG** | LangGraph + Gemini API + Local Vector Store | Multi-workflow coordination & cited medical Q&A |
| **Observability** | Langfuse + Python Logging | Trace spans, latency & audit trails |
| **Deployment** | Docker & Docker Compose | Containerized production runtime |

---

## Key API Endpoints

| Area | Endpoints |
| :--- | :--- |
| **Auth** | `POST /api/auth/register`, `POST /api/auth/login`, `GET /api/auth/me` |
| **Foundation** | `GET/PUT /api/patient/profile`, `GET/PUT /api/patient/preferences`, `GET/POST /api/consents`, `GET /api/audit-logs` |
| **Medical RAG** | `POST /api/rag/query`, `POST /api/rag/ingest`, `GET /api/rag/sources` |
| **Lab Reports** | `POST /api/reports/upload`, `POST /api/reports/analyze-text`, `GET /api/reports`, `GET /api/reports/{id}` |
| **Doctors** | `POST /api/doctors/recommend`, `GET /api/doctors/nearby`, `PUT /api/doctor/profile`, `PUT /api/doctor/availability`, `GET /api/doctors/{id}/slots` |
| **Symptoms & ML** | `GET /api/symptoms`, `POST /api/predict`, `GET /api/predictions/history` |
| **Coordinator** | `POST /api/coordinator/chat`, `POST /api/coordinator/approve` |
| **Bookings** | `POST /api/bookings`, `GET /api/bookings`, `PUT /api/bookings/{id}/status` |

---

## Local Setup & Running

### 1. Environment Variables
Copy `.env.example` to `.env` and configure secrets and optional API keys:
```bash
cp .env.example .env
```
- `JWT_SECRET_KEY` & `ENCRYPTION_KEY`: Set strong secrets in production.
- `GEMINI_API_KEY` *(optional)*: Enables live Gemini embeddings, Gemini RAG synthesis, Vision OCR, and NL filter parsing (falls back cleanly to deterministic local pipelines if unset).
- `LANGFUSE_PUBLIC_KEY` & `LANGFUSE_SECRET_KEY` *(optional)*: Enables Langfuse trace export.

### 2. Run the Backend
```bash
cd backend
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
uvicorn main:app --reload --host 0.0.0.0 --port 8000
```
Or launch with Docker Compose from the repository root:
```bash
docker compose up --build
```

### 3. Run the Flutter App
Update `AppConfig.baseUrl` in `lib/config.dart` if pointing to a local server (e.g., `http://127.0.0.1:8000` or `adb reverse tcp:8000 tcp:8000` for Android USB), then run:
```bash
flutter pub get
flutter run
```

---

## Testing & Evaluations

```bash
# Backend integration tests (Phases 1-6 + Auth + Security)
backend/.venv/bin/pytest -p no:langsmith backend/tests/test_platform.py backend/test_api.py -v

# Phase 7 RAG & Report Extraction Accuracy Evaluations
backend/.venv/bin/python backend/evals/eval_rag.py
backend/.venv/bin/python backend/evals/eval_reports.py

# Flutter static analysis
flutter analyze --no-pub
```

---

## Disclaimer
DigiDoc provides educational health information, laboratory terminology explanations, and statistical symptom pattern analysis. It does **not** provide medical diagnoses or treatment prescriptions. Always consult a qualified healthcare professional for clinical decisions.
