import uuid
from datetime import datetime
from typing import Optional
from pydantic import BaseModel, Field


class DocumentResponse(BaseModel):
    id: uuid.UUID
    original_filename: str
    mime_type: str
    file_size_bytes: int
    uploaded_at: datetime

    class Config:
        from_attributes = True


class ProfessionalResponse(BaseModel):
    id: uuid.UUID
    user_id: uuid.UUID
    first_name: str
    last_name: str
    cop_number: str
    specialty: str
    phone: Optional[str] = None
    secondary_phone: Optional[str] = None
    bio: Optional[str] = None
    profile_photo_url: Optional[str] = None
    email_visible: bool = True
    phone_visible: bool = True
    status: str
    consent_version: Optional[str] = None
    consent_accepted_at: Optional[datetime] = None
    created_at: datetime
    document: Optional[DocumentResponse] = None

    class Config:
        from_attributes = True


class ProfessionalUpdateRequest(BaseModel):
    first_name: Optional[str] = None
    last_name: Optional[str] = None
    specialty: Optional[str] = None
    phone: Optional[str] = None
    secondary_phone: Optional[str] = None
    bio: Optional[str] = None
    profile_photo_url: Optional[str] = None
    email_visible: Optional[bool] = None
    phone_visible: Optional[bool] = None
