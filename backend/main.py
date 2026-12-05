import datetime
import os
import pickle
import uuid
from typing import Dict, List, Optional

from fastapi import Depends, FastAPI, File, HTTPException, Request, UploadFile, status
from fastapi.middleware.cors import CORSMiddleware
from sqlalchemy.orm import Session

import auth
import models
import schemas
from coordinator.graph import execute_approved_action, run_healthcare_coordinator
from database import ensure_schema_migrations, get_db
from doctors.recommender import calculate_haversine, extract_search_filters, recommend_doctors
from rag.assistant import answer_health_question
from rag.ingest import ingest_document
from rag.vector_store import get_vector_store
from reports.analyzer import analyze_medical_report
from security import (
    create_access_token,
    decrypt_text,
    encrypt_text,
    hash_password,
    record_audit_log,
    save_encrypted_report_file,
    verify_password,
)
from symptoms.predictor import run_upgraded_prediction

ensure_schema_migrations()

app = FastAPI(
    title="DigiDoc Agentic Healthcare API",
    version="2.0.0",
    description="Secure healthcare data foundation, source-grounded Medical RAG, Report Analysis, Explainable Doctor Recommendation, SHAP Symptom Analysis, and LangGraph Coordinator.",
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)


@app.middleware("http")
async def add_security_headers(request: Request, call_next):
    response = await call_next(request)
    response.headers["X-Content-Type-Options"] = "nosniff"
    response.headers["X-Frame-Options"] = "DENY"
    response.headers["Referrer-Policy"] = "strict-origin-when-cross-origin"
    response.headers["Strict-Transport-Security"] = "max-age=31536000; includeSubDomains"
    return response


CURRENT_DIR = os.path.dirname(os.path.abspath(__file__))
MODEL_PATH = os.path.join(CURRENT_DIR, "model.pkl")
SYMPTOMS_PATH = os.path.join(CURRENT_DIR, "symptoms.pkl")

try:
    model = pickle.load(open(MODEL_PATH, "rb"))
    all_symptoms = pickle.load(open(SYMPTOMS_PATH, "rb"))
except Exception as e:
    print(f"Warning: Could not load ML model from {MODEL_PATH}: {e}")
    model = None
    all_symptoms = []

_legacy_prediction_store: Dict[str, str] = {}

DISEASE_INFO = {
    "Fungal infection": {
        "description": "An inflammatory skin condition caused by a fungus, leading to irritation, redness, and itching.",
        "precautions": ["Keep the affected area clean and dry", "Use antifungal creams", "Avoid sharing personal items like towels", "Wear loose-fitting cotton clothing"],
        "doctor_specialty": "Dermatologist",
    },
    "Allergy": {
        "description": "An immune system reaction to a foreign substance (allergen) that is typically not harmful.",
        "precautions": ["Identify and avoid allergens", "Use antihistamines", "Keep indoor air clean", "Wear a mask in high-pollen environments"],
        "doctor_specialty": "Allergist / Immunologist",
    },
    "GERD": {
        "description": "Gastroesophageal Reflux Disease occurs when stomach acid frequently flows back into the tube connecting your mouth and stomach.",
        "precautions": ["Avoid lying down immediately after meals", "Eat smaller, more frequent meals", "Limit fatty, spicy, or acidic foods", "Maintain a healthy weight"],
        "doctor_specialty": "Gastroenterologist",
    },
    "Chronic cholestasis": {
        "description": "A long-term condition where the flow of bile from the liver is reduced or stopped, causing toxin build-up.",
        "precautions": ["Follow a low-fat diet", "Avoid alcohol completely", "Take prescribed bile acid medications", "Monitor liver enzymes regularly"],
        "doctor_specialty": "Hepatologist / Gastroenterologist",
    },
    "Drug Reaction": {
        "description": "An adverse response or allergic reaction to a medication or drug.",
        "precautions": ["Stop the suspected medication immediately", "Consult a doctor for alternative drugs", "Take antihistamines if itching occurs", "Seek emergency care for breathing issues"],
        "doctor_specialty": "Allergist / General Physician",
    },
    "Peptic ulcer diseae": {
        "description": "Painful sores that develop on the lining of the stomach, lower esophagus, or small intestine.",
        "precautions": ["Avoid NSAID pain relievers", "Limit spicy foods and caffeine", "Quit smoking and reduce alcohol", "Take prescribed antacids or proton pump inhibitors"],
        "doctor_specialty": "Gastroenterologist",
    },
    "AIDS": {
        "description": "Acquired Immunodeficiency Syndrome is a chronic condition caused by the Human Immunodeficiency Virus (HIV).",
        "precautions": ["Adhere to antiretroviral therapy (ART)", "Practice safe intercourse", "Avoid sharing needles", "Maintain a healthy lifestyle"],
        "doctor_specialty": "Infectious Disease Specialist",
    },
    "Diabetes ": {
        "description": "A chronic metabolic disease characterized by high blood sugar levels due to inadequate insulin production or usage.",
        "precautions": ["Monitor blood glucose levels regularly", "Follow a low-glycemic, balanced diet", "Engage in regular physical activity", "Follow prescribed treatment"],
        "doctor_specialty": "Endocrinologist",
    },
    "Gastroenteritis": {
        "description": "An intestinal infection marked by diarrhea, cramps, nausea, vomiting, and fever.",
        "precautions": ["Drink plenty of fluids and oral rehydration solutions (ORS)", "Eat bland foods like bananas and rice", "Wash hands thoroughly with soap", "Avoid dairy and fatty foods during symptoms"],
        "doctor_specialty": "Gastroenterologist / General Physician",
    },
    "Bronchial Asthma": {
        "description": "A chronic condition that inflames and narrows the airways of the lungs, causing difficulty breathing.",
        "precautions": ["Use prescribed inhalers as directed", "Avoid known asthma triggers like dust and smoke", "Monitor peak flow values", "Maintain an asthma action plan"],
        "doctor_specialty": "Pulmonologist",
    },
    "Hypertension ": {
        "description": "A common condition in which the long-term force of the blood against your artery walls is consistently elevated.",
        "precautions": ["Reduce dietary sodium intake", "Exercise regularly", "Manage stress through relaxation techniques", "Monitor blood pressure regularly"],
        "doctor_specialty": "Cardiologist / General Physician",
    },
    "Migraine": {
        "description": "A neurological condition characterized by intense headaches, often accompanied by nausea and light sensitivity.",
        "precautions": ["Rest in a dark, quiet room during an attack", "Identify and avoid trigger foods", "Maintain a consistent sleep schedule", "Stay hydrated"],
        "doctor_specialty": "Neurologist",
    },
    "Cervical spondylosis": {
        "description": "Age-related wear and tear affecting the spinal disks in your neck.",
        "precautions": ["Maintain good posture while sitting or working", "Do gentle neck stretching exercises", "Use a supportive pillow", "Apply warm compresses for stiffness"],
        "doctor_specialty": "Orthopedist / Physiotherapist",
    },
    "Paralysis (brain hemorrhage)": {
        "description": "Loss of muscle function in part of the body, often caused by a stroke or rupture of a blood vessel in the brain.",
        "precautions": ["Seek immediate emergency evaluation", "Monitor and strictly control blood pressure", "Follow rehabilitation guidance", "Prevent complications with regular care"],
        "doctor_specialty": "Neurologist / Physiotherapist",
    },
    "Jaundice": {
        "description": "A yellow coloring of the skin and eyes caused by high levels of bilirubin in the blood.",
        "precautions": ["Consume a light, easily digestible diet", "Drink plenty of clean water", "Avoid alcohol and fried foods", "Get adequate rest"],
        "doctor_specialty": "Hepatologist / Gastroenterologist",
    },
    "Malaria": {
        "description": "A parasitic disease transmitted through the bites of infected Anopheles mosquitoes.",
        "precautions": ["Seek prompt diagnostic blood testing", "Use mosquito nets and repellents", "Wear long sleeves outdoors", "Eliminate standing water near the home"],
        "doctor_specialty": "Infectious Disease Specialist / General Physician",
    },
    "Chicken pox": {
        "description": "A contagious viral infection causing an itchy, blister-like rash on the skin.",
        "precautions": ["Avoid scratching blisters", "Use soothing cool baths or calamine", "Isolate to prevent spread", "Stay hydrated"],
        "doctor_specialty": "Pediatrician / General Physician",
    },
    "Dengue": {
        "description": "A mosquito-borne viral disease causing high fever, severe body aches, headache, and skin rash.",
        "precautions": ["Stay hydrated and rest extensively", "Monitor platelet count with a physician", "Use mosquito repellents", "Watch for warning signs like severe abdominal pain"],
        "doctor_specialty": "Infectious Disease Specialist / General Physician",
    },
    "Typhoid": {
        "description": "A bacterial infection caused by Salmonella typhi, leading to high fever, diarrhea, and vomiting.",
        "precautions": ["Seek laboratory confirmation and physician care", "Drink only boiled or bottled water", "Eat thoroughly cooked foods", "Practice strict hand hygiene"],
        "doctor_specialty": "General Physician / Gastroenterologist",
    },
    "hepatitis A": {
        "description": "A contagious liver infection caused by the hepatitis A virus.",
        "precautions": ["Avoid alcohol to prevent liver strain", "Get adequate rest", "Eat small, nutritious meals", "Wash hands thoroughly with soap"],
        "doctor_specialty": "Hepatologist / Gastroenterologist",
    },
    "Hepatitis B": {
        "description": "A serious liver infection caused by the hepatitis B virus.",
        "precautions": ["Avoid alcohol and liver-toxic substances", "Discuss vaccination for close contacts", "Monitor liver health periodically", "Follow specialist care"],
        "doctor_specialty": "Hepatologist / Gastroenterologist",
    },
    "Hepatitis C": {
        "description": "A viral infection affecting the liver, transmitted through blood contact.",
        "precautions": ["Consult a hepatologist for antiviral evaluation", "Avoid sharing personal items like razors", "Refrain from alcohol", "Undergo regular liver checkups"],
        "doctor_specialty": "Hepatologist",
    },
    "Hepatitis D": {
        "description": "A liver infection occurring in individuals infected with hepatitis B.",
        "precautions": ["Manage underlying Hepatitis B infection", "Avoid alcohol", "Follow hepatologist monitoring", "Use safe healthcare practices"],
        "doctor_specialty": "Hepatologist",
    },
    "Hepatitis E": {
        "description": "A liver infection caused by the hepatitis E virus, typically waterborne.",
        "precautions": ["Ensure drinking water is boiled or treated", "Rest and stay hydrated", "Avoid alcohol and self-medication", "Eat sanitary cooked food"],
        "doctor_specialty": "Hepatologist / Gastroenterologist",
    },
    "Alcoholic hepatitis": {
        "description": "Liver inflammation associated with prolonged heavy alcohol intake.",
        "precautions": ["Stop drinking alcohol completely", "Follow a balanced nutritious diet", "Consult a hepatologist", "Monitor for fluid retention"],
        "doctor_specialty": "Hepatologist / Gastroenterologist",
    },
    "Tuberculosis": {
        "description": "An infectious bacterial disease that primarily affects the lungs.",
        "precautions": ["Seek prompt medical testing and supervised care", "Wear a mask in shared indoor spaces", "Stay in well-ventilated rooms", "Maintain good nutrition"],
        "doctor_specialty": "Pulmonologist",
    },
    "Common Cold": {
        "description": "A mild viral infection of the nose, throat, sinuses, and upper airways.",
        "precautions": ["Get plenty of rest", "Drink warm fluids and stay hydrated", "Use saline nasal drops", "Gargle with warm salt water"],
        "doctor_specialty": "General Physician",
    },
    "Pneumonia": {
        "description": "An infection that inflames the air sacs in one or both lungs.",
        "precautions": ["Seek prompt clinical evaluation", "Stay hydrated and rest", "Avoid smoke and pollutants", "Monitor breathing closely"],
        "doctor_specialty": "Pulmonologist / General Physician",
    },
    "Dimorphic hemmorhoids(piles)": {
        "description": "Swollen and inflamed veins in the lower rectum and anus.",
        "precautions": ["Eat a high-fiber diet", "Drink plenty of water", "Avoid straining", "Take warm sitz baths"],
        "doctor_specialty": "Proctologist / General Surgeon",
    },
    "Heart attack": {
        "description": "A medical emergency where blood flow to the heart muscle is blocked.",
        "precautions": ["Call emergency medical services immediately", "Do not attempt to drive yourself", "Follow emergency dispatcher instructions"],
        "doctor_specialty": "Cardiologist",
    },
    "Varicose veins": {
        "description": "Enlarged veins, most commonly in the legs, caused by weakened vein valves.",
        "precautions": ["Consider compression stockings if advised", "Elevate legs when resting", "Avoid prolonged standing", "Walk regularly"],
        "doctor_specialty": "Vascular Surgeon",
    },
    "Hypothyroidism": {
        "description": "A condition in which the thyroid gland produces insufficient thyroid hormone.",
        "precautions": ["Get TSH and Free T4 evaluated", "Follow endocrinologist treatment plan", "Maintain a balanced diet", "Track energy and weight changes"],
        "doctor_specialty": "Endocrinologist",
    },
    "Hyperthyroidism": {
        "description": "A condition in which the thyroid gland produces excess thyroid hormone.",
        "precautions": ["Consult an endocrinologist", "Monitor heart rate and thyroid labs", "Avoid excess iodine supplements", "Maintain nutrition"],
        "doctor_specialty": "Endocrinologist",
    },
    "Hypoglycemia": {
        "description": "An abnormally low level of blood glucose.",
        "precautions": ["Monitor blood sugar levels", "Keep fast-acting carbohydrates handy if diabetic", "Eat balanced regular meals", "Consult a physician"],
        "doctor_specialty": "Endocrinologist / General Physician",
    },
    "Osteoarthristis": {
        "description": "Joint condition involving wear and tear of protective cartilage.",
        "precautions": ["Engage in low-impact exercises", "Maintain healthy weight", "Use warm or cold packs", "Consult an orthopedist"],
        "doctor_specialty": "Rheumatologist / Orthopedist",
    },
    "Arthritis": {
        "description": "Inflammation of one or more joints, causing pain and stiffness.",
        "precautions": ["Perform gentle joint mobility exercises", "Maintain healthy body weight", "Use hot/cold therapy", "Consult a rheumatologist"],
        "doctor_specialty": "Rheumatologist",
    },
    "(vertigo) Paroymsal  Positional Vertigo": {
        "description": "Inner ear balance disorder causing brief spinning sensations with head movement.",
        "precautions": ["Avoid sudden head movements", "Sit down immediately when dizzy", "Discuss repositioning maneuvers with a clinician", "Sleep slightly elevated"],
        "doctor_specialty": "ENT Specialist / Neurologist",
    },
    "Acne": {
        "description": "A skin condition occurring when hair follicles become plugged with oil and dead skin cells.",
        "precautions": ["Wash gently twice daily", "Avoid picking lesions", "Use non-comedogenic skincare", "Consult a dermatologist if persistent"],
        "doctor_specialty": "Dermatologist",
    },
    "Urinary tract infection": {
        "description": "An infection in any part of the urinary system.",
        "precautions": ["Drink plenty of water", "Seek urinalysis and physician guidance", "Avoid irritating products", "Practice good hygiene"],
        "doctor_specialty": "Urologist / General Physician",
    },
    "Psoriasis": {
        "description": "An immune-mediated skin condition causing scaly, itchy patches.",
        "precautions": ["Keep skin well-moisturized", "Avoid known skin trauma or stress triggers", "Consult a dermatologist"],
        "doctor_specialty": "Dermatologist",
    },
    "Impetigo": {
        "description": "A contagious bacterial skin infection causing sores and crusts.",
        "precautions": ["Wash gently with warm water and soap", "Keep lesions covered", "Avoid sharing towels", "Seek physician care"],
        "doctor_specialty": "Dermatologist / Pediatrician",
    },
}


def get_disease_metadata(disease_name: str) -> dict:
    sanitized = disease_name.strip()
    lower_map = {k.lower(): v for k, v in DISEASE_INFO.items()}
    if sanitized.lower() in lower_map:
        return lower_map[sanitized.lower()]
    return {
        "description": f"A medical condition identified as {disease_name}. Clinical assessment is recommended.",
        "precautions": ["Consult a medical professional", "Monitor your symptoms closely", "Ensure adequate rest", "Stay hydrated"],
        "doctor_specialty": "General Physician",
    }


def _grant_default_consents(db: Session, user_id: str, accepted: bool) -> None:
    consent_types = [
        "data_processing",
        "medical_report_storage",
        "ai_assistance",
        "doctor_data_sharing",
    ]
    for c_type in consent_types:
        existing = (
            db.query(models.UserConsent)
            .filter(models.UserConsent.user_id == user_id, models.UserConsent.consent_type == c_type)
            .first()
        )
        if not existing:
            db.add(
                models.UserConsent(
                    user_id=user_id,
                    consent_type=c_type,
                    granted=accepted,
                    revoked_at=None if accepted else datetime.datetime.utcnow(),
                )
            )


@app.get("/health")
def health():
    return {
        "status": "ok",
        "symptom_count": len(all_symptoms),
        "model_loaded": model is not None,
        "auth_mode": "email_jwt",
    }


# ── Simple Email + Password Auth (Firebase Removed) ──────────────────────────

@app.post("/api/auth/register", response_model=schemas.AuthTokenResponse, status_code=201)
def register_email(req: schemas.EmailRegisterRequest, db: Session = Depends(get_db)):
    existing = db.query(models.User).filter(models.User.email == req.email).first()
    if existing:
        raise HTTPException(status_code=409, detail="An account with this email already exists.")

    uid = f"{req.role}_{uuid.uuid4().hex[:12]}"
    user = models.User(
        id=uid,
        email=req.email,
        name=req.name.strip(),
        role=req.role,
        password_hash=hash_password(req.password),
        is_active=True,
    )
    db.add(user)
    db.flush()

    specialty_name = None
    if req.role == "doctor":
        specialty_name = (req.specialty or "General Medicine").strip()
        db.add(models.DoctorProfile(user_id=uid, specialty=specialty_name, is_available=True))
    else:
        db.add(models.PatientProfile(user_id=uid))
        db.add(models.ConsultationPreference(user_id=uid))

    _grant_default_consents(db, uid, req.consent_accepted)
    db.commit()
    db.refresh(user)

    record_audit_log(
        db,
        user_id=user.id,
        actor_role=user.role,
        action="user_registered",
        resource_type="user",
        resource_id=user.id,
        details={"email": user.email, "consent_accepted": req.consent_accepted},
    )

    token = create_access_token(
        user_id=user.id,
        email=user.email,
        role=user.role,
        name=user.name,
        specialty=specialty_name,
    )
    return schemas.AuthTokenResponse(
        access_token=token,
        user=schemas.UserResponse(
            id=user.id,
            email=user.email,
            name=user.name,
            role=user.role,
            profile_pic=user.profile_pic,
            created_at=user.created_at,
            specialty=specialty_name,
        ),
    )


@app.post("/api/auth/login", response_model=schemas.AuthTokenResponse)
def login_email(req: schemas.EmailLoginRequest, db: Session = Depends(get_db)):
    user = db.query(models.User).filter(models.User.email == req.email).first()
    if not user or not verify_password(req.password, user.password_hash):
        record_audit_log(
            db,
            user_id=user.id if user else None,
            actor_role=req.role or "anonymous",
            action="login_failed",
            resource_type="user",
            details={"email": req.email},
            status="denied",
        )
        raise HTTPException(status_code=401, detail="Invalid email or password.")

    if req.role and user.role != req.role:
        raise HTTPException(
            status_code=403,
            detail=f"This email is registered as a {user.role}. Please sign in through the {user.role} portal.",
        )

    specialty_name = None
    if user.role == "doctor" and user.doctor_profile:
        specialty_name = user.doctor_profile.specialty

    record_audit_log(
        db,
        user_id=user.id,
        actor_role=user.role,
        action="user_logged_in",
        resource_type="user",
        resource_id=user.id,
    )

    token = create_access_token(
        user_id=user.id,
        email=user.email,
        role=user.role,
        name=user.name,
        specialty=specialty_name,
    )
    return schemas.AuthTokenResponse(
        access_token=token,
        user=schemas.UserResponse(
            id=user.id,
            email=user.email,
            name=user.name,
            role=user.role,
            profile_pic=user.profile_pic,
            created_at=user.created_at,
            specialty=specialty_name,
        ),
    )


@app.get("/api/auth/me", response_model=schemas.UserResponse)
def get_me(current_user: models.User = Depends(auth.get_current_user), db: Session = Depends(get_db)):
    specialty_name = None
    if current_user.role == "doctor":
        doc = db.query(models.DoctorProfile).filter(models.DoctorProfile.user_id == current_user.id).first()
        if doc:
            specialty_name = doc.specialty
    return schemas.UserResponse(
        id=current_user.id,
        email=current_user.email,
        name=current_user.name,
        role=current_user.role,
        profile_pic=current_user.profile_pic,
        created_at=current_user.created_at,
        specialty=specialty_name,
    )


@app.post("/api/auth/sync", response_model=schemas.UserResponse)
def sync_user(
    role: Optional[str] = None,
    specialty: Optional[str] = None,
    token_data: dict = Depends(auth.verify_token),
    db: Session = Depends(get_db),
):
    uid = token_data.get("uid")
    email = token_data.get("email", "")
    name = token_data.get("name", "User")
    picture = token_data.get("picture")
    inferred_role = role or token_data.get("role") or "patient"
    inferred_spec = specialty or token_data.get("specialty")

    user = db.query(models.User).filter(models.User.id == uid).first()
    if not user:
        user = models.User(id=uid, email=email, name=name, role=inferred_role, profile_pic=picture)
        db.add(user)
        db.flush()
        _grant_default_consents(db, uid, True)
        db.commit()
        db.refresh(user)
    else:
        user.name = name
        user.profile_pic = picture or user.profile_pic
        if role and not user.role:
            user.role = role
        db.commit()
        db.refresh(user)

    if user.role == "doctor":
        doc_profile = db.query(models.DoctorProfile).filter(models.DoctorProfile.user_id == uid).first()
        if not doc_profile:
            doc_profile = models.DoctorProfile(
                user_id=uid,
                specialty=inferred_spec or "General Medicine",
                is_available=True,
            )
            db.add(doc_profile)
            db.commit()
        elif inferred_spec:
            doc_profile.specialty = inferred_spec
            db.commit()

    specialty_name = None
    if user.role == "doctor":
        doc_profile = db.query(models.DoctorProfile).filter(models.DoctorProfile.user_id == uid).first()
        if doc_profile:
            specialty_name = doc_profile.specialty

    return schemas.UserResponse(
        id=user.id,
        email=user.email,
        name=user.name,
        role=user.role,
        profile_pic=user.profile_pic,
        created_at=user.created_at,
        specialty=specialty_name,
    )


# ── Phase 1: Patient Profile, Preferences, Consent & Audit Logs ──────────────

@app.get("/api/patient/profile", response_model=schemas.PatientProfileResponse)
def get_patient_profile(current_user: models.User = Depends(auth.get_current_user), db: Session = Depends(get_db)):
    profile = db.query(models.PatientProfile).filter(models.PatientProfile.user_id == current_user.id).first()
    if not profile:
        profile = models.PatientProfile(user_id=current_user.id)
        db.add(profile)
        db.commit()
        db.refresh(profile)
    return profile


@app.put("/api/patient/profile", response_model=schemas.PatientProfileResponse)
def update_patient_profile(
    req: schemas.PatientProfileUpdate,
    current_user: models.User = Depends(auth.get_current_user),
    db: Session = Depends(get_db),
):
    profile = db.query(models.PatientProfile).filter(models.PatientProfile.user_id == current_user.id).first()
    if not profile:
        profile = models.PatientProfile(user_id=current_user.id)
        db.add(profile)
    for field in ("age", "gender", "blood_group", "allergies", "chronic_conditions", "emergency_contact"):
        val = getattr(req, field)
        if val is not None:
            setattr(profile, field, val)
    db.commit()
    db.refresh(profile)
    record_audit_log(db, current_user.id, current_user.role, "patient_profile_updated", "patient_profile", current_user.id)
    return profile


@app.get("/api/patient/preferences", response_model=schemas.ConsultationPreferenceResponse)
def get_consultation_preferences(current_user: models.User = Depends(auth.get_current_user), db: Session = Depends(get_db)):
    pref = db.query(models.ConsultationPreference).filter(models.ConsultationPreference.user_id == current_user.id).first()
    if not pref:
        pref = models.ConsultationPreference(user_id=current_user.id)
        db.add(pref)
        db.commit()
        db.refresh(pref)
    return pref


@app.put("/api/patient/preferences", response_model=schemas.ConsultationPreferenceResponse)
def update_consultation_preferences(
    req: schemas.ConsultationPreferenceUpdate,
    current_user: models.User = Depends(auth.get_current_user),
    db: Session = Depends(get_db),
):
    pref = db.query(models.ConsultationPreference).filter(models.ConsultationPreference.user_id == current_user.id).first()
    if not pref:
        pref = models.ConsultationPreference(user_id=current_user.id)
        db.add(pref)
    pref.preferred_mode = req.preferred_mode
    pref.max_distance_km = req.max_distance_km
    pref.max_budget = req.max_budget
    pref.preferred_language = req.preferred_language
    pref.preferred_time_of_day = req.preferred_time_of_day
    db.commit()
    db.refresh(pref)
    record_audit_log(db, current_user.id, current_user.role, "preferences_updated", "consultation_preference", current_user.id)
    return pref


@app.get("/api/consents", response_model=List[schemas.ConsentResponse])
def get_user_consents(current_user: models.User = Depends(auth.get_current_user), db: Session = Depends(get_db)):
    consents = db.query(models.UserConsent).filter(models.UserConsent.user_id == current_user.id).all()
    if not consents:
        _grant_default_consents(db, current_user.id, True)
        db.commit()
        consents = db.query(models.UserConsent).filter(models.UserConsent.user_id == current_user.id).all()
    return consents


@app.post("/api/consents", response_model=schemas.ConsentResponse)
def update_user_consent(
    req: schemas.ConsentUpdateRequest,
    current_user: models.User = Depends(auth.get_current_user),
    db: Session = Depends(get_db),
):
    consent = (
        db.query(models.UserConsent)
        .filter(models.UserConsent.user_id == current_user.id, models.UserConsent.consent_type == req.consent_type)
        .first()
    )
    now = datetime.datetime.utcnow()
    if not consent:
        consent = models.UserConsent(
            user_id=current_user.id,
            consent_type=req.consent_type,
            granted=req.granted,
            version=req.version,
            granted_at=now,
            revoked_at=None if req.granted else now,
        )
        db.add(consent)
    else:
        consent.granted = req.granted
        consent.version = req.version
        if req.granted:
            consent.granted_at = now
            consent.revoked_at = None
        else:
            consent.revoked_at = now
    db.commit()
    db.refresh(consent)
    record_audit_log(
        db,
        current_user.id,
        current_user.role,
        "consent_updated",
        "user_consent",
        str(consent.id),
        details={"consent_type": req.consent_type, "granted": req.granted},
    )
    return consent


@app.get("/api/audit-logs", response_model=List[schemas.AuditLogResponse])
def get_audit_logs(current_user: models.User = Depends(auth.get_current_user), db: Session = Depends(get_db)):
    return (
        db.query(models.AuditLog)
        .filter(models.AuditLog.user_id == current_user.id)
        .order_by(models.AuditLog.created_at.desc())
        .limit(100)
        .all()
    )


# ── Phase 2: Medical Information RAG System ──────────────────────────────────

@app.post("/api/rag/query")
def query_medical_rag(
    req: schemas.RagQueryRequest,
    current_user: models.User = Depends(auth.get_current_user),
    db: Session = Depends(get_db),
):
    result = answer_health_question(req.question, top_k=req.top_k, user_id=current_user.id)
    record_audit_log(
        db,
        current_user.id,
        current_user.role,
        "rag_query",
        "medical_rag",
        details={"grounding_score": result["grounding"]["grounding_score"], "refs": len(result["references"])},
    )
    return result


@app.post("/api/rag/ingest")
def ingest_rag_source(
    req: schemas.RagIngestRequest,
    current_user: models.User = Depends(auth.get_current_user),
    db: Session = Depends(get_db),
):
    store = get_vector_store()
    doc_id = f"custom_{uuid.uuid4().hex[:10]}"
    count = ingest_document(
        store,
        doc_id=doc_id,
        title=req.title,
        source_name=req.source_name,
        content=req.content,
        source_url=req.source_url,
        category=req.category,
    )
    record_audit_log(db, current_user.id, current_user.role, "rag_document_ingested", "rag_source", doc_id)
    return {"doc_id": doc_id, "chunks_indexed": count, "status": "indexed"}


@app.get("/api/rag/sources")
def list_rag_sources(current_user: models.User = Depends(auth.get_current_user)):
    store = get_vector_store()
    return {"sources": store.list_sources()}


# ── Phase 3: Medical Report Analysis Workflow ────────────────────────────────

def _store_and_return_report(
    db: Session,
    current_user: models.User,
    file_bytes: bytes,
    filename: str,
    content_type: str,
):
    consent = (
        db.query(models.UserConsent)
        .filter(
            models.UserConsent.user_id == current_user.id,
            models.UserConsent.consent_type == "medical_report_storage",
            models.UserConsent.granted.is_(True),
            models.UserConsent.revoked_at.is_(None),
        )
        .first()
    )
    if not consent:
        raise HTTPException(
            status_code=403,
            detail="Medical report storage consent is required before uploading reports.",
        )

    analysis = analyze_medical_report(
        file_bytes=file_bytes,
        filename=filename,
        content_type=content_type,
        user_id=current_user.id,
    )
    stored = save_encrypted_report_file(current_user.id, filename, file_bytes)
    report = models.MedicalReport(
        user_id=current_user.id,
        filename=stored["safe_filename"],
        content_type=content_type,
        storage_path=stored["storage_path"],
        file_sha256=stored["sha256"],
        extracted_text_encrypted=encrypt_text(analysis["raw_text"]),
        parsed_parameters_json=analysis["parameters"],
        summary_json=analysis["summary"],
        extraction_confidence=analysis["extraction_confidence"],
        uncertainty_flags=analysis["uncertainty_flags"],
    )
    db.add(report)
    db.commit()
    db.refresh(report)

    record_audit_log(
        db,
        current_user.id,
        current_user.role,
        "medical_report_uploaded",
        "medical_report",
        str(report.id),
        details={"filename": report.filename, "param_count": len(analysis["parameters"])},
    )

    return {
        "id": report.id,
        "filename": report.filename,
        "extraction_method": analysis["extraction_method"],
        "extraction_confidence": report.extraction_confidence,
        "uncertainty_flags": report.uncertainty_flags,
        "parameters": report.parsed_parameters_json,
        "summary": report.summary_json,
        "trace_id": analysis["trace_id"],
        "created_at": report.created_at,
    }


@app.post("/api/reports/upload")
async def upload_medical_report(
    file: UploadFile = File(...),
    current_user: models.User = Depends(auth.get_current_user),
    db: Session = Depends(get_db),
):
    raw_bytes = await file.read()
    if not raw_bytes:
        raise HTTPException(status_code=400, detail="Uploaded file is empty.")
    if len(raw_bytes) > 10 * 1024 * 1024:
        raise HTTPException(status_code=413, detail="File exceeds 10 MB size limit.")
    return _store_and_return_report(
        db,
        current_user,
        raw_bytes,
        file.filename or "report.pdf",
        file.content_type or "application/octet-stream",
    )


@app.post("/api/reports/analyze-text")
def analyze_text_report(
    req: schemas.ReportTextRequest,
    current_user: models.User = Depends(auth.get_current_user),
    db: Session = Depends(get_db),
):
    return _store_and_return_report(
        db,
        current_user,
        req.raw_text.encode("utf-8"),
        req.filename,
        "text/plain",
    )


@app.get("/api/reports")
def list_medical_reports(current_user: models.User = Depends(auth.get_current_user), db: Session = Depends(get_db)):
    reports = (
        db.query(models.MedicalReport)
        .filter(models.MedicalReport.user_id == current_user.id)
        .order_by(models.MedicalReport.created_at.desc())
        .all()
    )
    return [
        {
            "id": r.id,
            "filename": r.filename,
            "extraction_confidence": r.extraction_confidence,
            "uncertainty_flags": r.uncertainty_flags,
            "parameters": r.parsed_parameters_json,
            "summary": r.summary_json,
            "created_at": r.created_at,
        }
        for r in reports
    ]


@app.get("/api/reports/{report_id}")
def get_medical_report(
    report_id: int,
    current_user: models.User = Depends(auth.get_current_user),
    db: Session = Depends(get_db),
):
    report = db.query(models.MedicalReport).filter(models.MedicalReport.id == report_id).first()
    if not report:
        raise HTTPException(status_code=404, detail="Medical report not found.")
    if report.user_id != current_user.id:
        record_audit_log(
            db,
            current_user.id,
            current_user.role,
            "medical_report_access_denied",
            "medical_report",
            str(report_id),
            status="denied",
        )
        raise HTTPException(status_code=403, detail="Access denied to this medical report.")

    record_audit_log(db, current_user.id, current_user.role, "medical_report_viewed", "medical_report", str(report_id))
    return {
        "id": report.id,
        "filename": report.filename,
        "raw_text": decrypt_text(report.extracted_text_encrypted),
        "extraction_confidence": report.extraction_confidence,
        "uncertainty_flags": report.uncertainty_flags,
        "parameters": report.parsed_parameters_json,
        "summary": report.summary_json,
        "created_at": report.created_at,
    }


# ── Phase 4: Doctor Profile, Availability & Intelligent Recommendation ────────

@app.put("/api/doctor/profile", response_model=schemas.DoctorProfileResponse)
def update_doctor_profile(
    profile_data: schemas.DoctorProfileUpdate,
    current_user: models.User = Depends(auth.get_current_user),
    db: Session = Depends(get_db),
):
    if current_user.role != "doctor":
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Only authenticated doctors can register clinics or update specialties.",
        )

    doc_profile = db.query(models.DoctorProfile).filter(models.DoctorProfile.user_id == current_user.id).first()
    if not doc_profile:
        doc_profile = models.DoctorProfile(user_id=current_user.id)
        db.add(doc_profile)

    doc_profile.specialty = profile_data.specialty
    doc_profile.latitude = profile_data.latitude
    doc_profile.longitude = profile_data.longitude
    doc_profile.is_available = profile_data.is_available
    doc_profile.availability_schedule = profile_data.availability_schedule

    for optional_field in (
        "clinic_name",
        "address",
        "phone",
        "rating",
        "reviews_count",
        "consultation_fee",
        "experience_years",
        "patients_treated",
        "consultation_modes",
        "languages",
    ):
        val = getattr(profile_data, optional_field)
        if val is not None:
            setattr(doc_profile, optional_field, val)

    db.commit()
    db.refresh(doc_profile)
    record_audit_log(db, current_user.id, current_user.role, "doctor_profile_updated", "doctor_profile", current_user.id)

    return schemas.DoctorProfileResponse(
        user_id=doc_profile.user_id,
        specialty=doc_profile.specialty,
        latitude=doc_profile.latitude,
        longitude=doc_profile.longitude,
        is_available=doc_profile.is_available,
        availability_schedule=doc_profile.availability_schedule,
        name=current_user.name,
        profile_pic=current_user.profile_pic,
        clinic_name=doc_profile.clinic_name,
        address=doc_profile.address,
        phone=doc_profile.phone,
        rating=doc_profile.rating,
        reviews_count=doc_profile.reviews_count,
        consultation_fee=doc_profile.consultation_fee,
        experience_years=doc_profile.experience_years,
        patients_treated=doc_profile.patients_treated,
        consultation_modes=doc_profile.consultation_modes,
        languages=doc_profile.languages,
    )


@app.put("/api/doctor/availability")
def update_doctor_availability(
    slots: List[schemas.DoctorAvailabilitySlotInput],
    current_user: models.User = Depends(auth.require_role("doctor")),
    db: Session = Depends(get_db),
):
    doc = db.query(models.DoctorProfile).filter(models.DoctorProfile.user_id == current_user.id).first()
    if not doc:
        raise HTTPException(status_code=404, detail="Doctor profile not found.")
    db.query(models.DoctorAvailability).filter(models.DoctorAvailability.doctor_id == current_user.id).delete()
    for s in slots:
        db.add(
            models.DoctorAvailability(
                doctor_id=current_user.id,
                day_of_week=s.day_of_week,
                start_time=s.start_time,
                end_time=s.end_time,
                slot_minutes=s.slot_minutes,
                consultation_mode=s.consultation_mode,
                is_active=s.is_active,
            )
        )
    db.commit()
    return {"status": "updated", "slots_count": len(slots)}


@app.post("/api/doctors/recommend")
def recommend_doctors_endpoint(
    req: schemas.DoctorRecommendRequest,
    current_user: models.User = Depends(auth.get_current_user),
    db: Session = Depends(get_db),
):
    saved_prefs = (
        db.query(models.ConsultationPreference)
        .filter(models.ConsultationPreference.user_id == current_user.id)
        .first()
    )
    filters = extract_search_filters(
        query=req.query,
        explicit_specialty=req.specialty,
        latitude=req.latitude,
        longitude=req.longitude,
        max_distance_km=req.max_distance_km,
        consultation_mode=req.consultation_mode,
        max_budget=req.max_budget,
        preferred_date=req.preferred_date,
        preferred_time=req.preferred_time,
        saved_prefs=saved_prefs,
    )
    result = recommend_doctors(db, filters, user_id=current_user.id)
    record_audit_log(
        db,
        current_user.id,
        current_user.role,
        "doctor_recommendation_search",
        "doctor_profile",
        details={"filters": filters, "results_count": result["count"]},
    )
    return result


@app.get("/api/doctors/nearby", response_model=List[schemas.DoctorProfileResponse])
def get_nearby_doctors(
    latitude: float,
    longitude: float,
    specialty: Optional[str] = None,
    radius: float = 5.0,
    db: Session = Depends(get_db),
):
    query = (
        db.query(models.DoctorProfile, models.User)
        .join(models.User, models.User.id == models.DoctorProfile.user_id)
        .filter(
            models.DoctorProfile.latitude.isnot(None),
            models.DoctorProfile.longitude.isnot(None),
            models.DoctorProfile.is_available.is_(True),
        )
    )
    if specialty:
        query = query.filter(models.DoctorProfile.specialty.ilike(f"%{specialty.strip()}%"))

    results = query.all()
    nearby = []
    for doc_profile, user in results:
        dist = calculate_haversine(latitude, longitude, doc_profile.latitude, doc_profile.longitude)
        if dist <= radius:
            nearby.append(
                schemas.DoctorProfileResponse(
                    user_id=doc_profile.user_id,
                    specialty=doc_profile.specialty,
                    latitude=doc_profile.latitude,
                    longitude=doc_profile.longitude,
                    is_available=doc_profile.is_available,
                    availability_schedule=doc_profile.availability_schedule,
                    name=user.name,
                    profile_pic=user.profile_pic,
                    distance=dist,
                    clinic_name=doc_profile.clinic_name,
                    address=doc_profile.address,
                    phone=doc_profile.phone,
                    rating=doc_profile.rating,
                    reviews_count=doc_profile.reviews_count,
                    consultation_fee=doc_profile.consultation_fee,
                    experience_years=doc_profile.experience_years,
                    patients_treated=doc_profile.patients_treated,
                    consultation_modes=doc_profile.consultation_modes,
                    languages=doc_profile.languages,
                )
            )
    nearby.sort(key=lambda d: d.distance if d.distance is not None else 99999)
    return nearby


@app.get("/api/doctors/{doctor_id}/slots")
def get_doctor_slots(doctor_id: str, date: str, db: Session = Depends(get_db)):
    doc = db.query(models.DoctorProfile).filter(models.DoctorProfile.user_id == doctor_id).first()
    if not doc:
        raise HTTPException(status_code=404, detail="Doctor not found")

    all_slots = ["09:00 AM", "10:00 AM", "11:00 AM", "12:00 PM", "02:00 PM", "03:00 PM", "04:00 PM", "05:00 PM"]
    bookings = (
        db.query(models.Booking)
        .filter(
            models.Booking.doctor_id == doctor_id,
            models.Booking.date == date,
            models.Booking.status != "cancelled",
        )
        .all()
    )
    booked_slots = [b.time for b in bookings]
    available_slots = [slot for slot in all_slots if slot not in booked_slots]
    return {
        "date": date,
        "doctor_id": doctor_id,
        "available_slots": available_slots,
        "booked_slots": booked_slots,
    }


# ── Phase 5: Upgraded Symptom Prediction + SHAP ──────────────────────────────

@app.post("/api/predict", response_model=schemas.PredictionResponse)
def predict_disease(
    req: schemas.PredictionRequest,
    current_user: Optional[models.User] = Depends(auth.get_current_user),
    db: Session = Depends(get_db),
):
    if not model:
        raise HTTPException(status_code=500, detail="Machine learning prediction model not loaded.")

    uid = current_user.id if current_user else (req.user_id or "anonymous")
    try:
        upgraded = run_upgraded_prediction(
            model=model,
            all_symptoms=all_symptoms,
            disease_metadata_fn=get_disease_metadata,
            symptoms_input=req.symptoms,
            duration_days=req.duration_days,
            severity=req.severity,
            age=req.age,
            sex=req.sex,
            user_id=uid,
        )
    except ValueError as ve:
        raise HTTPException(status_code=422, detail=str(ve))
    except Exception as e:
        raise HTTPException(status_code=500, detail=f"Model execution error: {str(e)}")

    history_id = None
    symptom_record_id = None
    user_exists = db.query(models.User).filter(models.User.id == uid).first() if uid else None
    if user_exists:
        sym_rec = models.SymptomRecord(
            user_id=uid,
            symptoms_json=upgraded["selected_symptoms"],
            duration_days=req.duration_days,
            severity=req.severity,
            additional_context={"age": req.age, "sex": req.sex, "notes": req.notes},
            missing_info_flags=upgraded["missing_information"],
        )
        db.add(sym_rec)
        db.flush()
        symptom_record_id = sym_rec.id

        history = models.PredictionHistory(
            user_id=uid,
            symptom_record_id=symptom_record_id,
            symptoms=upgraded["symptom_map"],
            predicted_disease=upgraded["top_disease"],
            confidence=upgraded["confidence_evaluation"]["top_confidence"],
            calibration_tier=upgraded["confidence_evaluation"]["calibration_tier"],
            shap_explanation=upgraded["shap_explanation"],
            uncertainty_level=upgraded["confidence_evaluation"]["uncertainty_level"],
        )
        db.add(history)
        db.commit()
        db.refresh(history)
        history_id = history.id

        record_audit_log(
            db,
            uid,
            user_exists.role,
            "symptom_prediction",
            "prediction_history",
            str(history_id),
            details={"top_disease": upgraded["top_disease"], "symptom_count": len(upgraded["selected_symptoms"])},
        )

    _legacy_prediction_store[uid] = upgraded["top_disease"]

    return schemas.PredictionResponse(
        success=True,
        disease=upgraded["top_disease"],
        predictions=[schemas.PredictionItem(**p) for p in upgraded["predictions"]],
        history_id=history_id,
        symptom_record_id=symptom_record_id,
        confidence_evaluation=upgraded["confidence_evaluation"],
        shap_explanation=[schemas.ShapFeatureContribution(**s) for s in upgraded["shap_explanation"]],
        missing_information=upgraded["missing_information"],
        follow_up_questions=upgraded["follow_up_questions"],
        uncertainty_message=upgraded["uncertainty_message"],
        safety_notice=upgraded["safety_notice"],
    )


@app.get("/predict")
def get_prediction_legacy(current_user: models.User = Depends(auth.get_current_user)):
    disease = _legacy_prediction_store.get(current_user.id)
    if not disease:
        raise HTTPException(status_code=404, detail="No prediction submitted in this session yet.")
    return {"success": True, "disease": disease}


@app.get("/api/predictions/history")
def get_prediction_history(current_user: models.User = Depends(auth.get_current_user), db: Session = Depends(get_db)):
    rows = (
        db.query(models.PredictionHistory)
        .filter(models.PredictionHistory.user_id == current_user.id)
        .order_by(models.PredictionHistory.created_at.desc())
        .limit(30)
        .all()
    )
    return [
        {
            "id": r.id,
            "predicted_disease": r.predicted_disease,
            "confidence": r.confidence,
            "calibration_tier": r.calibration_tier,
            "uncertainty_level": r.uncertainty_level,
            "shap_explanation": r.shap_explanation,
            "created_at": r.created_at,
        }
        for r in rows
    ]


@app.get("/api/symptoms")
def get_symptoms():
    categorized = []
    for idx, s in enumerate(all_symptoms):
        name = s.replace("_", " ").title()
        s_lower = s.lower()
        if any(w in s_lower for w in ["cough", "sneeze", "breath", "throat", "nose", "congestion", "sinus", "chest"]):
            category = "Respiratory"
        elif any(w in s_lower for w in ["stomach", "vomit", "nausea", "diar", "constip", "belly", "abdom", "digest", "appetite"]):
            category = "Digestive"
        elif any(w in s_lower for w in ["headache", "dizzy", "spin", "paralysis", "balance", "unsteadiness", "nervous"]):
            category = "Neurological"
        elif any(w in s_lower for w in ["joint", "muscle", "bone", "neck", "back", "pain", "limb"]):
            category = "Musculoskeletal"
        elif any(w in s_lower for w in ["rash", "itch", "skin", "spot", "blister", "ulcer", "acne", "peel"]):
            category = "Dermatological"
        elif any(w in s_lower for w in ["fever", "chill", "sweat", "fatig", "letharg", "weight", "weak"]):
            category = "Systemic"
        else:
            category = "Other"

        categorized.append({
            "id": f"symptom_{idx + 1}",
            "name": s,
            "display_name": name,
            "category": category,
        })
    return {"symptoms": categorized}


# ── Phase 6: Healthcare Coordinator (LangGraph) ──────────────────────────────

@app.post("/api/coordinator/chat")
def coordinator_chat(
    req: schemas.CoordinatorChatRequest,
    current_user: models.User = Depends(auth.get_current_user),
    db: Session = Depends(get_db),
):
    return run_healthcare_coordinator(
        db=db,
        user=current_user,
        message=req.message,
        model=model,
        all_symptoms=all_symptoms,
        disease_metadata_fn=get_disease_metadata,
        latitude=req.latitude or 28.5355,
        longitude=req.longitude or 77.3910,
        report_id=req.report_id,
        symptoms=req.symptoms,
        approve_sensitive_actions=req.approve_sensitive_actions,
    )


@app.post("/api/coordinator/approve")
def coordinator_approve(
    req: schemas.CoordinatorApprovalRequest,
    current_user: models.User = Depends(auth.get_current_user),
    db: Session = Depends(get_db),
):
    try:
        return execute_approved_action(db, current_user, req.approval_id, req.approve)
    except KeyError as ke:
        raise HTTPException(status_code=404, detail=str(ke))
    except ValueError as ve:
        raise HTTPException(status_code=400, detail=str(ve))


# ── Bookings ─────────────────────────────────────────────────────────────────

@app.post("/api/bookings", response_model=schemas.BookingResponse)
def create_booking(
    req: schemas.BookingCreate,
    current_user: models.User = Depends(auth.get_current_user),
    db: Session = Depends(get_db),
):
    if not req.user_approved:
        raise HTTPException(status_code=403, detail="Explicit user approval is required before creating a booking.")

    doctor = db.query(models.User).filter(models.User.id == req.doctor_id, models.User.role == "doctor").first()
    if not doctor:
        raise HTTPException(status_code=404, detail="Doctor not found")

    existing = (
        db.query(models.Booking)
        .filter(
            models.Booking.doctor_id == req.doctor_id,
            models.Booking.date == req.date,
            models.Booking.time == req.time,
            models.Booking.status != "cancelled",
        )
        .first()
    )
    if existing:
        raise HTTPException(status_code=400, detail="Time slot already booked")

    booking = models.Booking(
        user_id=current_user.id,
        doctor_id=req.doctor_id,
        patient_name=req.patient_name,
        symptoms=req.symptoms,
        date=req.date,
        time=req.time,
        consultation_mode=req.consultation_mode,
        status="pending",
        clinic_address=req.clinic_address,
        additional_notes=req.additional_notes,
        user_approved=req.user_approved,
    )
    db.add(booking)
    db.commit()
    db.refresh(booking)

    record_audit_log(
        db,
        current_user.id,
        current_user.role,
        "booking_created",
        "booking",
        str(booking.id),
        details={"doctor_id": req.doctor_id, "date": req.date, "time": req.time},
    )
    return booking


@app.get("/api/bookings", response_model=List[schemas.BookingResponse])
def get_user_bookings(current_user: models.User = Depends(auth.get_current_user), db: Session = Depends(get_db)):
    if current_user.role == "doctor":
        return (
            db.query(models.Booking)
            .filter(models.Booking.doctor_id == current_user.id)
            .order_by(models.Booking.created_at.desc())
            .all()
        )
    return (
        db.query(models.Booking)
        .filter(models.Booking.user_id == current_user.id)
        .order_by(models.Booking.created_at.desc())
        .all()
    )


@app.put("/api/bookings/{booking_id}/status", response_model=schemas.BookingResponse)
def update_booking_status(
    booking_id: int,
    status_update: schemas.BookingStatusUpdate,
    current_user: models.User = Depends(auth.get_current_user),
    db: Session = Depends(get_db),
):
    booking = db.query(models.Booking).filter(models.Booking.id == booking_id).first()
    if not booking:
        raise HTTPException(status_code=404, detail="Booking not found")

    if current_user.id != booking.user_id and current_user.id != booking.doctor_id:
        raise HTTPException(status_code=403, detail="Not authorized to modify this booking")

    booking.status = status_update.status
    db.commit()
    db.refresh(booking)
    record_audit_log(
        db,
        current_user.id,
        current_user.role,
        "booking_status_updated",
        "booking",
        str(booking_id),
        details={"status": status_update.status},
    )
    return booking
