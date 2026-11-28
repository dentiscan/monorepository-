import uuid
from datetime import datetime
from typing import List, Optional, Any, Dict
from pydantic import BaseModel, EmailStr, Field


class DentistRegistrationRequest(BaseModel):
    email: EmailStr
    password: str = Field(..., min_length=8)
    first_name: str = Field(..., min_length=2)
    last_name: str = Field(..., min_length=2)
    cop_number: str = Field(..., min_length=4)
    phone: Optional[str] = None
    clinic_name: str = Field(..., min_length=2)
    clinic_address: str = Field(..., min_length=3)
    clinic_city: str = "Huánuco"
    clinic_district: str = "Huánuco"
    clinic_reference: Optional[str] = None
    clinic_latitude: float = Field(..., ge=-90.0, le=90.0)
    clinic_longitude: float = Field(..., ge=-180.0, le=180.0)
    schedules_json: Optional[str] = None


class LoginRequest(BaseModel):
    email: EmailStr
    password: str


class AuthTokenResponse(BaseModel):
    access_token: str
    token_type: str = "bearer"
    expires_in: int = 3600
    user: Dict[str, Any]
    subscription: Optional[Dict[str, Any]] = None


class DentistRegistrationResponse(BaseModel):
    status: str = "success"
    message: str
    user_id: uuid.UUID
    email: str
    professional: Dict[str, Any]
    clinic: Dict[str, Any]
    subscription: Dict[str, Any]
    auth: Optional[Dict[str, Any]] = None


class PatientRegistrationRequest(BaseModel):
    full_name: str = Field(..., min_length=2)
    first_name: Optional[str] = None
    last_name: Optional[str] = None
    email: EmailStr
    password: str = Field(..., min_length=8)
    phone: Optional[str] = None
    clinic_id: Optional[uuid.UUID] = None
    clinic_name: Optional[str] = None
    invitation_code: Optional[str] = None
    consent_accepted: bool = True
    consent_version: Optional[str] = "1.0"


class PatientProfileUpdateRequest(BaseModel):
    first_name: Optional[str] = None
    last_name: Optional[str] = None
    phone: Optional[str] = None
    profile_photo_url: Optional[str] = None


class PatientRegistrationResponse(BaseModel):
    status: str = "success"
    message: str
    user_id: uuid.UUID
    email: str
    role: str = "PATIENT"
    patient: Dict[str, Any]
    access_token: str
    refresh_token: str
    token_type: str = "bearer"


class ForgotPasswordRequest(BaseModel):
    email: EmailStr


class VerifyOtpRequest(BaseModel):
    email: EmailStr
    otp: str = Field(..., min_length=6, max_length=6)


class ResetPasswordRequest(BaseModel):
    email: EmailStr
    reset_token: str
    new_password: str = Field(..., min_length=8)


class RefreshTokenGatewayRequest(BaseModel):
    refresh_token: str



