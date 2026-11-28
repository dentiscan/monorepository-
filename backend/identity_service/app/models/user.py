import uuid
from datetime import datetime, timezone
from sqlalchemy import Column, String, Boolean, DateTime, Integer, ForeignKey, text
from sqlalchemy.dialects.postgresql import UUID
from sqlalchemy.orm import relationship
from app.core.database import Base


class User(Base):
    __tablename__ = "users"
    __table_args__ = {"schema": "identity_schema"}

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    email = Column(String(255), unique=True, nullable=False, index=True)
    password_hash = Column(String(255), nullable=False)
    role = Column(String(50), default="DENTIST", nullable=False)  # DENTIST, PATIENT
    status = Column(String(50), default="PENDING_SETUP", nullable=False)  # PENDING_SETUP, ACTIVE, BLOCKED, SUSPENDED, LOCKED
    failed_login_attempts = Column(Integer, default=0, nullable=False)
    locked_until = Column(DateTime(timezone=True), nullable=True)
    token_version = Column(Integer, server_default="1", default=1, nullable=False)
    created_at = Column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc), nullable=False)
    updated_at = Column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc), onupdate=lambda: datetime.now(timezone.utc), nullable=False)

    refresh_tokens = relationship("RefreshToken", back_populates="user", cascade="all, delete-orphan")
    patient_profile = relationship("PatientProfile", back_populates="user", uselist=False, cascade="all, delete-orphan")
    password_reset_otps = relationship("PasswordResetOTP", back_populates="user", cascade="all, delete-orphan")
    preferences = relationship("UserPreference", back_populates="user", uselist=False, cascade="all, delete-orphan")


class PatientProfile(Base):
    __tablename__ = "patient_profiles"
    __table_args__ = {"schema": "identity_schema"}

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    user_id = Column(UUID(as_uuid=True), ForeignKey("identity_schema.users.id", ondelete="CASCADE"), unique=True, nullable=False, index=True)
    full_name = Column(String(200), nullable=False)
    first_name = Column(String(100), nullable=True)
    last_name = Column(String(100), nullable=True)
    phone = Column(String(25), nullable=True)
    profile_photo_url = Column(String(255), nullable=True)
    clinic_id = Column(UUID(as_uuid=True), nullable=True)
    clinic_name = Column(String(200), nullable=True, default=None)
    priority = Column(String(20), default="NORMAL", nullable=False)  # 'NORMAL', 'MEDIA', 'ALTA' (Manual por odontólogo)
    treatment_status = Column(String(30), default="EN_EVALUACION", nullable=False)  # 'EN_EVALUACION', 'EN_TRATAMIENTO', 'FINALIZADO'
    payment_status = Column(String(30), default="AL_DIA", nullable=False)  # 'AL_DIA', 'PENDIENTE_PAGO'
    notes = Column(String(255), nullable=True)
    consent_accepted = Column(Boolean, default=True, nullable=False)
    consent_version = Column(String(20), default="1.0", nullable=False)
    consent_accepted_at = Column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc), nullable=False)
    created_at = Column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc), nullable=False)
    updated_at = Column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc), onupdate=lambda: datetime.now(timezone.utc), nullable=False)

    user = relationship("User", back_populates="patient_profile")


class RefreshToken(Base):
    __tablename__ = "refresh_tokens"
    __table_args__ = {"schema": "identity_schema"}

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    user_id = Column(UUID(as_uuid=True), ForeignKey("identity_schema.users.id", ondelete="CASCADE"), nullable=False, index=True)
    token_hash = Column(String(255), unique=True, nullable=False)
    expires_at = Column(DateTime(timezone=True), nullable=False)
    revoked = Column(Boolean, default=False, nullable=False)
    created_at = Column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc), nullable=False)

    user = relationship("User", back_populates="refresh_tokens")


class PasswordResetOTP(Base):
    __tablename__ = "password_reset_otps"
    __table_args__ = {"schema": "identity_schema"}

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    user_id = Column(UUID(as_uuid=True), ForeignKey("identity_schema.users.id", ondelete="CASCADE"), nullable=False, index=True)
    email = Column(String(255), nullable=False, index=True)
    otp_hash = Column(String(255), nullable=False)
    otp_code_dev = Column(String(10), nullable=True)
    reset_token = Column(String(255), nullable=True, index=True)
    failed_attempts = Column(Integer, default=0, nullable=False)
    locked_until = Column(DateTime(timezone=True), nullable=True)
    expires_at = Column(DateTime(timezone=True), nullable=False)
    is_used = Column(Boolean, default=False, nullable=False)
    created_at = Column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc), nullable=False)

    user = relationship("User", back_populates="password_reset_otps")


class UserPreference(Base):
    __tablename__ = "user_preferences"
    __table_args__ = {"schema": "identity_schema"}

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    user_id = Column(UUID(as_uuid=True), ForeignKey("identity_schema.users.id", ondelete="CASCADE"), unique=True, nullable=False, index=True)
    theme_mode = Column(String(20), default="SYSTEM", nullable=False)  # 'SYSTEM', 'LIGHT', 'DARK'
    push_notifications_enabled = Column(Boolean, default=True, nullable=False)
    email_notifications_enabled = Column(Boolean, default=True, nullable=False)
    appointment_reminders_enabled = Column(Boolean, default=True, nullable=False)
    share_anonymous_telemetry = Column(Boolean, default=False, nullable=False)
    created_at = Column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc), nullable=False)
    updated_at = Column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc), onupdate=lambda: datetime.now(timezone.utc), nullable=False)

    user = relationship("User", back_populates="preferences")


