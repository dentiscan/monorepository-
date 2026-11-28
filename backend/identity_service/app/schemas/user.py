import uuid
from datetime import datetime
from typing import Optional
from pydantic import BaseModel, EmailStr, Field


class UserCreateInternal(BaseModel):
    email: EmailStr
    password: str = Field(..., min_length=8)
    role: str = "DENTIST"


class UserStatusUpdateInternal(BaseModel):
    status: str = Field(..., pattern="^(PENDING_SETUP|ACTIVE|BLOCKED|SUSPENDED|LOCKED)$")


class PatientProfileResponseInternal(BaseModel):
    id: uuid.UUID
    user_id: uuid.UUID
    full_name: str
    first_name: Optional[str] = None
    last_name: Optional[str] = None
    phone: Optional[str] = None
    profile_photo_url: Optional[str] = None
    clinic_id: Optional[uuid.UUID] = None
    clinic_name: Optional[str] = None
    priority: str = "NORMAL"
    treatment_status: str = "EN_EVALUACION"
    payment_status: str = "AL_DIA"
    notes: Optional[str] = None
    consent_accepted: bool
    consent_version: str
    consent_accepted_at: datetime
    created_at: datetime
    updated_at: datetime

    class Config:
        from_attributes = True


class PatientProfileUpdateInternal(BaseModel):
    first_name: Optional[str] = None
    last_name: Optional[str] = None
    full_name: Optional[str] = None
    phone: Optional[str] = None
    profile_photo_url: Optional[str] = None


class LinkPatientClinicInternal(BaseModel):
    clinic_id: uuid.UUID
    clinic_name: str
    notes: Optional[str] = None


class UpdatePatientClinicalStatusInternal(BaseModel):
    priority: Optional[str] = None
    treatment_status: Optional[str] = None
    payment_status: Optional[str] = None
    notes: Optional[str] = None


class UserResponseInternal(BaseModel):
    id: uuid.UUID
    email: str
    role: str
    status: str
    failed_login_attempts: Optional[int] = 0
    locked_until: Optional[datetime] = None
    token_version: int = 1
    patient_profile: Optional[PatientProfileResponseInternal] = None
    created_at: datetime
    updated_at: datetime

    class Config:
        from_attributes = True


class RefreshTokenRequestInternal(BaseModel):
    refresh_token: str


class RefreshTokenResponseInternal(BaseModel):
    access_token: str
    refresh_token: str
    token_type: str = "bearer"


class SessionStatusResponseInternal(BaseModel):
    user_id: uuid.UUID
    status: str
    token_version: int


class PatientRegisterInternal(BaseModel):
    email: EmailStr
    password: str = Field(..., min_length=8)
    full_name: str = Field(..., min_length=2)
    first_name: Optional[str] = None
    last_name: Optional[str] = None
    phone: Optional[str] = None
    clinic_id: Optional[uuid.UUID] = None
    clinic_name: Optional[str] = None
    consent_accepted: bool = True
    consent_version: str = "1.0"
    notes: Optional[str] = None


class PatientRegisterResponseInternal(BaseModel):
    user: UserResponseInternal
    patient: PatientProfileResponseInternal
    access_token: str
    refresh_token: str
    token_type: str = "bearer"


class LoginRequestInternal(BaseModel):
    email: EmailStr
    password: str


class LoginResponseInternal(BaseModel):
    access_token: str
    refresh_token: str
    token_type: str = "bearer"
    user: UserResponseInternal


class RequestOTPInternal(BaseModel):
    email: EmailStr


class RequestOTPResponseInternal(BaseModel):
    status: str = "success"
    message: str
    email: str
    dev_otp: Optional[str] = None
    expires_in_minutes: int = 15


class VerifyOTPInternal(BaseModel):
    email: EmailStr
    otp: str = Field(..., min_length=6, max_length=6)


class VerifyOTPResponseInternal(BaseModel):
    status: str = "success"
    message: str
    reset_token: str
    email: str


class ResetPasswordInternal(BaseModel):
    email: EmailStr
    reset_token: str
    new_password: str = Field(..., min_length=8)


class ResetPasswordResponseInternal(BaseModel):
    status: str = "success"
    message: str


class ChangePasswordInternal(BaseModel):
    old_password: str
    new_password: str = Field(..., min_length=8)


class ChangePasswordResponseInternal(BaseModel):
    status: str = "success"
    message: str
    access_token: Optional[str] = None


class UserPreferencesResponseInternal(BaseModel):
    id: uuid.UUID
    user_id: uuid.UUID
    theme_mode: str
    push_notifications_enabled: bool
    email_notifications_enabled: bool
    appointment_reminders_enabled: bool
    share_anonymous_telemetry: bool
    updated_at: datetime

    class Config:
        from_attributes = True


class UserPreferencesUpdateRequestInternal(BaseModel):
    theme_mode: Optional[str] = None  # 'SYSTEM', 'LIGHT', 'DARK'
    push_notifications_enabled: Optional[bool] = None
    email_notifications_enabled: Optional[bool] = None
    appointment_reminders_enabled: Optional[bool] = None
    share_anonymous_telemetry: Optional[bool] = None



