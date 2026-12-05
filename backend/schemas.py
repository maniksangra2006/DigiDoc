import datetime
from typing import Any, Dict, List, Optional, Union
from pydantic import BaseModel, Field, field_validator


# ── Auth & Foundation Schemas ───────────────────────────────────────────────

class EmailRegisterRequest(BaseModel):
    email: str = Field(..., min_length=5, max_length=254)
    password: str = Field(..., min_length=6, max_length=128)
    name: str = Field(..., min_length=2, max_length=120)
    role: str = Field(default="patient")
    specialty: Optional[str] = Field(default=None, max_length=120)
    consent_accepted: bool = Field(default=True)

    @field_validator("email")
    @classmethod
    def validate_email(cls, v: str) -> str:
        cleaned = v.strip().lower()
        if "@" not in cleaned or "." not in cleaned.split("@")[-1]:
            raise ValueError("Please provide a valid email address.")
        return cleaned

    @field_validator("role")
    @classmethod
    def validate_role(cls, v: str) -> str:
        role = v.strip().lower()
        if role not in ("patient", "doctor"):
            raise ValueError("Role must be 'patient' or 'doctor'.")
        return role


class EmailLoginRequest(BaseModel):
    email: str = Field(..., min_length=5, max_length=254)
    password: str = Field(..., min_length=1, max_length=128)
    role: Optional[str] = None

    @field_validator("email")
    @classmethod
    def normalize_email(cls, v: str) -> str:
        return v.strip().lower()


class UserBase(BaseModel):
    email: str
    name: str
    role: str
    profile_pic: Optional[str] = None


class UserResponse(UserBase):
    id: str
    created_at: datetime.datetime
    specialty: Optional[str] = None

    class Config:
        from_attributes = True


class AuthTokenResponse(BaseModel):
    access_token: str
    token_type: str = "bearer"
    user: UserResponse


class PatientProfileUpdate(BaseModel):
    age: Optional[int] = Field(default=None, ge=0, le=125)
    gender: Optional[str] = Field(default=None, max_length=40)
    blood_group: Optional[str] = Field(default=None, max_length=10)
    allergies: Optional[List[str]] = None
    chronic_conditions: Optional[List[str]] = None
    emergency_contact: Optional[str] = Field(default=None, max_length=120)


class PatientProfileResponse(PatientProfileUpdate):
    user_id: str
    updated_at: Optional[datetime.datetime] = None

    class Config:
        from_attributes = True


class ConsultationPreferenceUpdate(BaseModel):
    preferred_mode: str = Field(default="in_person")
    max_distance_km: float = Field(default=15.0, ge=1.0, le=200.0)
    max_budget: Optional[int] = Field(default=None, ge=0, le=100000)
    preferred_language: str = Field(default="English", max_length=50)
    preferred_time_of_day: str = Field(default="any")

    @field_validator("preferred_mode")
    @classmethod
    def validate_mode(cls, v: str) -> str:
        val = v.strip().lower()
        if val not in ("in_person", "video", "chat", "any"):
            raise ValueError("preferred_mode must be one of: in_person, video, chat, any")
        return val


class ConsultationPreferenceResponse(ConsultationPreferenceUpdate):
    user_id: str
    updated_at: Optional[datetime.datetime] = None

    class Config:
        from_attributes = True


class ConsentUpdateRequest(BaseModel):
    consent_type: str = Field(..., max_length=80)
    granted: bool
    version: str = Field(default="1.0", max_length=20)


class ConsentResponse(BaseModel):
    id: int
    consent_type: str
    granted: bool
    version: str
    granted_at: datetime.datetime
    revoked_at: Optional[datetime.datetime] = None

    class Config:
        from_attributes = True


class AuditLogResponse(BaseModel):
    id: int
    user_id: Optional[str]
    actor_role: str
    action: str
    resource_type: str
    resource_id: Optional[str]
    status: str
    details_json: Dict[str, Any]
    created_at: datetime.datetime

    class Config:
        from_attributes = True


# ── Doctor & Booking Schemas ────────────────────────────────────────────────

class DoctorProfileUpdate(BaseModel):
    specialty: str = Field(..., min_length=2, max_length=120)
    latitude: float = Field(..., ge=-90.0, le=90.0)
    longitude: float = Field(..., ge=-180.0, le=180.0)
    is_available: Optional[bool] = True
    availability_schedule: Optional[str] = "Mon-Fri 9:00 AM - 5:00 PM"
    clinic_name: Optional[str] = "City Hospital"
    address: Optional[str] = "Sector 10, Greater Noida"
    phone: Optional[str] = "+91 9876543210"
    rating: Optional[float] = Field(default=4.8, ge=0.0, le=5.0)
    reviews_count: Optional[int] = Field(default=120, ge=0)
    consultation_fee: Optional[int] = Field(default=500, ge=0)
    experience_years: Optional[int] = Field(default=8, ge=0, le=80)
    patients_treated: Optional[int] = Field(default=2500, ge=0)
    consultation_modes: Optional[List[str]] = None
    languages: Optional[List[str]] = None


class DoctorAvailabilitySlotInput(BaseModel):
    day_of_week: str
    start_time: str
    end_time: str
    slot_minutes: int = Field(default=30, ge=10, le=120)
    consultation_mode: str = Field(default="in_person")
    is_active: bool = True


class DoctorProfileResponse(BaseModel):
    user_id: str
    specialty: str
    latitude: Optional[float]
    longitude: Optional[float]
    is_available: bool
    availability_schedule: str
    name: str
    profile_pic: Optional[str] = None
    distance: Optional[float] = None
    clinic_name: Optional[str] = "City Hospital"
    address: Optional[str] = "Sector 10, Greater Noida"
    phone: Optional[str] = "+91 9876543210"
    rating: Optional[float] = 4.8
    reviews_count: Optional[int] = 120
    consultation_fee: Optional[int] = 500
    experience_years: Optional[int] = 8
    patients_treated: Optional[int] = 2500
    consultation_modes: Optional[List[str]] = None
    languages: Optional[List[str]] = None

    class Config:
        from_attributes = True


class DoctorRecommendRequest(BaseModel):
    query: Optional[str] = None
    specialty: Optional[str] = None
    latitude: float = Field(default=28.5355, ge=-90.0, le=90.0)
    longitude: float = Field(default=77.3910, ge=-180.0, le=180.0)
    max_distance_km: Optional[float] = Field(default=None, ge=1.0, le=200.0)
    consultation_mode: Optional[str] = None
    max_budget: Optional[int] = Field(default=None, ge=0)
    preferred_date: Optional[str] = None
    preferred_time: Optional[str] = None


class BookingCreate(BaseModel):
    doctor_id: str
    patient_name: str = Field(..., min_length=1, max_length=120)
    symptoms: List[str] = Field(default_factory=lambda: ["Consultation"])
    date: str
    time: str
    consultation_mode: str = Field(default="in_person")
    clinic_address: str
    additional_notes: Optional[str] = None
    user_approved: bool = True


class BookingStatusUpdate(BaseModel):
    status: str

    @field_validator("status")
    @classmethod
    def validate_status(cls, v: str) -> str:
        s = v.strip().lower()
        if s not in ("pending", "confirmed", "cancelled", "completed"):
            raise ValueError("Invalid booking status.")
        return s


class BookingResponse(BaseModel):
    id: int
    user_id: str
    doctor_id: str
    patient_name: str
    symptoms: List[str]
    date: str
    time: str
    consultation_mode: str = "in_person"
    status: str
    clinic_address: str
    additional_notes: Optional[str] = None
    user_approved: bool = True
    created_at: datetime.datetime

    class Config:
        from_attributes = True


# ── Symptom Prediction (Phase 5) ────────────────────────────────────────────

class PredictionRequest(BaseModel):
    symptoms: Union[List[str], Dict[str, int]]
    user_id: Optional[str] = None
    duration_days: Optional[int] = Field(default=None, ge=0, le=3650)
    severity: Optional[str] = Field(default=None)
    age: Optional[int] = Field(default=None, ge=0, le=125)
    sex: Optional[str] = Field(default=None, max_length=32)
    notes: Optional[str] = Field(default=None, max_length=1000)


class ShapFeatureContribution(BaseModel):
    symptom: str
    display_name: str
    present: bool
    shap_value: float
    direction: str  # "supports" or "against"


class PredictionItem(BaseModel):
    disease: str
    confidence: float
    description: str
    precautions: List[str]
    doctor_specialty: str


class PredictionResponse(BaseModel):
    success: bool
    disease: str
    predictions: List[PredictionItem]
    history_id: Optional[int] = None
    symptom_record_id: Optional[int] = None
    confidence_evaluation: Optional[Dict[str, Any]] = None
    shap_explanation: List[ShapFeatureContribution] = Field(default_factory=list)
    missing_information: List[str] = Field(default_factory=list)
    follow_up_questions: List[str] = Field(default_factory=list)
    uncertainty_message: Optional[str] = None
    safety_notice: Optional[str] = None


# ── RAG Health Info (Phase 2) ───────────────────────────────────────────────

class RagQueryRequest(BaseModel):
    question: str = Field(..., min_length=3, max_length=2000)
    top_k: int = Field(default=4, ge=1, le=10)


class RagIngestRequest(BaseModel):
    title: str = Field(..., min_length=3, max_length=200)
    source_name: str = Field(..., min_length=2, max_length=150)
    source_url: Optional[str] = None
    content: str = Field(..., min_length=20)
    category: str = Field(default="general")


# ── Medical Report Analysis (Phase 3) ───────────────────────────────────────

class ReportTextRequest(BaseModel):
    filename: str = Field(default="lab_report.txt")
    raw_text: str = Field(..., min_length=10)


# ── Coordinator (Phase 6) ───────────────────────────────────────────────────

class CoordinatorChatRequest(BaseModel):
    message: str = Field(..., min_length=2, max_length=3000)
    latitude: Optional[float] = 28.5355
    longitude: Optional[float] = 77.3910
    report_id: Optional[int] = None
    symptoms: Optional[List[str]] = None
    approve_sensitive_actions: bool = False


class CoordinatorApprovalRequest(BaseModel):
    approval_id: str
    approve: bool
