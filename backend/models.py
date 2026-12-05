import datetime
from sqlalchemy import Boolean, Column, DateTime, Float, ForeignKey, Integer, JSON, String, Text
from sqlalchemy.orm import relationship

from database import Base


class User(Base):
    __tablename__ = "users"

    id = Column(String, primary_key=True, index=True)
    email = Column(String, unique=True, index=True, nullable=False)
    name = Column(String, nullable=False)
    role = Column(String, nullable=False, default="patient")  # 'patient' or 'doctor'
    password_hash = Column(String, nullable=True)  # Simple email+password PBKDF2 hash
    profile_pic = Column(String, nullable=True)
    is_active = Column(Boolean, default=True)
    created_at = Column(DateTime, default=datetime.datetime.utcnow)

    patient_profile = relationship("PatientProfile", back_populates="user", uselist=False, cascade="all, delete-orphan")
    doctor_profile = relationship("DoctorProfile", back_populates="user", uselist=False, cascade="all, delete-orphan")
    symptom_records = relationship("SymptomRecord", back_populates="user", cascade="all, delete-orphan")
    predictions = relationship("PredictionHistory", back_populates="user", cascade="all, delete-orphan")
    medical_reports = relationship("MedicalReport", back_populates="user", cascade="all, delete-orphan")
    consultation_preference = relationship("ConsultationPreference", back_populates="user", uselist=False, cascade="all, delete-orphan")
    consents = relationship("UserConsent", back_populates="user", cascade="all, delete-orphan")


class PatientProfile(Base):
    __tablename__ = "patient_profiles"

    user_id = Column(String, ForeignKey("users.id"), primary_key=True)
    age = Column(Integer, nullable=True)
    gender = Column(String, nullable=True)
    blood_group = Column(String, nullable=True)
    allergies = Column(JSON, default=list)
    chronic_conditions = Column(JSON, default=list)
    emergency_contact = Column(String, nullable=True)
    updated_at = Column(DateTime, default=datetime.datetime.utcnow, onupdate=datetime.datetime.utcnow)

    user = relationship("User", back_populates="patient_profile")


class SymptomRecord(Base):
    __tablename__ = "symptom_records"

    id = Column(Integer, primary_key=True, index=True, autoincrement=True)
    user_id = Column(String, ForeignKey("users.id"), nullable=False, index=True)
    symptoms_json = Column(JSON, nullable=False)
    duration_days = Column(Integer, nullable=True)
    severity = Column(String, nullable=True)  # mild, moderate, severe
    additional_context = Column(JSON, default=dict)
    missing_info_flags = Column(JSON, default=list)
    created_at = Column(DateTime, default=datetime.datetime.utcnow)

    user = relationship("User", back_populates="symptom_records")


class PredictionHistory(Base):
    __tablename__ = "prediction_history"

    id = Column(Integer, primary_key=True, index=True, autoincrement=True)
    user_id = Column(String, ForeignKey("users.id"), nullable=False, index=True)
    symptom_record_id = Column(Integer, ForeignKey("symptom_records.id"), nullable=True)
    symptoms = Column(JSON, nullable=False)
    predicted_disease = Column(String, nullable=False)
    confidence = Column(Float, nullable=True)
    calibration_tier = Column(String, nullable=True)
    shap_explanation = Column(JSON, default=list)
    uncertainty_level = Column(String, nullable=True)
    created_at = Column(DateTime, default=datetime.datetime.utcnow)

    user = relationship("User", back_populates="predictions")


class MedicalReport(Base):
    __tablename__ = "medical_reports"

    id = Column(Integer, primary_key=True, index=True, autoincrement=True)
    user_id = Column(String, ForeignKey("users.id"), nullable=False, index=True)
    filename = Column(String, nullable=False)
    content_type = Column(String, nullable=False, default="application/pdf")
    storage_path = Column(String, nullable=True)
    file_sha256 = Column(String, nullable=True)
    extracted_text_encrypted = Column(Text, nullable=True)
    parsed_parameters_json = Column(JSON, default=list)
    summary_json = Column(JSON, default=dict)
    extraction_confidence = Column(Float, default=0.0)
    uncertainty_flags = Column(JSON, default=list)
    created_at = Column(DateTime, default=datetime.datetime.utcnow)

    user = relationship("User", back_populates="medical_reports")


class DoctorProfile(Base):
    __tablename__ = "doctor_profiles"

    user_id = Column(String, ForeignKey("users.id"), primary_key=True)
    specialty = Column(String, nullable=False, index=True)
    latitude = Column(Float, nullable=True)
    longitude = Column(Float, nullable=True)
    is_available = Column(Boolean, default=True)
    availability_schedule = Column(String, default="Mon-Fri 9:00 AM - 5:00 PM")
    clinic_name = Column(String, default="City Hospital")
    address = Column(String, default="Sector 10, Greater Noida")
    phone = Column(String, default="+91 9876543210")
    rating = Column(Float, default=4.8)
    reviews_count = Column(Integer, default=120)
    consultation_fee = Column(Integer, default=500)
    experience_years = Column(Integer, default=8)
    patients_treated = Column(Integer, default=2500)
    consultation_modes = Column(JSON, default=lambda: ["in_person", "video"])
    languages = Column(JSON, default=lambda: ["English"])
    verified = Column(Boolean, default=True)
    updated_at = Column(DateTime, default=datetime.datetime.utcnow, onupdate=datetime.datetime.utcnow)

    user = relationship("User", back_populates="doctor_profile")
    availability_windows = relationship("DoctorAvailability", back_populates="doctor", cascade="all, delete-orphan")


class DoctorAvailability(Base):
    __tablename__ = "doctor_availability"

    id = Column(Integer, primary_key=True, index=True, autoincrement=True)
    doctor_id = Column(String, ForeignKey("doctor_profiles.user_id"), nullable=False, index=True)
    day_of_week = Column(String, nullable=False)  # mon, tue, wed, thu, fri, sat, sun
    start_time = Column(String, nullable=False)   # "09:00 AM"
    end_time = Column(String, nullable=False)     # "05:00 PM"
    slot_minutes = Column(Integer, default=30)
    consultation_mode = Column(String, default="in_person")  # in_person, video, chat
    is_active = Column(Boolean, default=True)

    doctor = relationship("DoctorProfile", back_populates="availability_windows")


class ConsultationPreference(Base):
    __tablename__ = "consultation_preferences"

    user_id = Column(String, ForeignKey("users.id"), primary_key=True)
    preferred_mode = Column(String, default="in_person")  # in_person, video, chat, any
    max_distance_km = Column(Float, default=15.0)
    max_budget = Column(Integer, nullable=True)
    preferred_language = Column(String, default="English")
    preferred_time_of_day = Column(String, default="any")  # morning, afternoon, evening, any
    updated_at = Column(DateTime, default=datetime.datetime.utcnow, onupdate=datetime.datetime.utcnow)

    user = relationship("User", back_populates="consultation_preference")


class UserConsent(Base):
    __tablename__ = "user_consents"

    id = Column(Integer, primary_key=True, index=True, autoincrement=True)
    user_id = Column(String, ForeignKey("users.id"), nullable=False, index=True)
    consent_type = Column(String, nullable=False)  # data_processing, medical_report_storage, ai_assistance, doctor_data_sharing
    granted = Column(Boolean, default=False)
    version = Column(String, default="1.0")
    granted_at = Column(DateTime, default=datetime.datetime.utcnow)
    revoked_at = Column(DateTime, nullable=True)

    user = relationship("User", back_populates="consents")


class AuditLog(Base):
    __tablename__ = "audit_logs"

    id = Column(Integer, primary_key=True, index=True, autoincrement=True)
    user_id = Column(String, nullable=True, index=True)
    actor_role = Column(String, nullable=False, default="anonymous")
    action = Column(String, nullable=False, index=True)
    resource_type = Column(String, nullable=False)
    resource_id = Column(String, nullable=True)
    status = Column(String, nullable=False, default="success")
    details_json = Column(JSON, default=dict)
    created_at = Column(DateTime, default=datetime.datetime.utcnow, index=True)


class PendingActionApproval(Base):
    __tablename__ = "pending_action_approvals"

    id = Column(String, primary_key=True, index=True)
    user_id = Column(String, ForeignKey("users.id"), nullable=False, index=True)
    action_type = Column(String, nullable=False)  # book_appointment, share_medical_report
    payload_json = Column(JSON, nullable=False)
    summary = Column(String, nullable=False)
    status = Column(String, default="pending")  # pending, approved, rejected, executed
    created_at = Column(DateTime, default=datetime.datetime.utcnow)
    decided_at = Column(DateTime, nullable=True)


class Booking(Base):
    __tablename__ = "bookings"

    id = Column(Integer, primary_key=True, index=True, autoincrement=True)
    user_id = Column(String, ForeignKey("users.id"), nullable=False)
    doctor_id = Column(String, ForeignKey("users.id"), nullable=False)
    patient_name = Column(String, nullable=False)
    symptoms = Column(JSON, nullable=False)
    date = Column(String, nullable=False)
    time = Column(String, nullable=False)
    consultation_mode = Column(String, default="in_person")
    status = Column(String, default="pending")
    clinic_address = Column(String, nullable=False)
    additional_notes = Column(String, nullable=True)
    user_approved = Column(Boolean, default=True)
    created_at = Column(DateTime, default=datetime.datetime.utcnow)

    patient = relationship("User", foreign_keys=[user_id])
    doctor = relationship("User", foreign_keys=[doctor_id])
