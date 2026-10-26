import uuid
from datetime import datetime, timezone
from sqlalchemy import Column, String, BigInteger, Boolean, DateTime, ForeignKey
from sqlalchemy.dialects.postgresql import UUID
from sqlalchemy.orm import relationship
from app.core.database import Base


class Professional(Base):
    __tablename__ = "professionals"
    __table_args__ = {"schema": "professional_schema"}

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    user_id = Column(UUID(as_uuid=True), unique=True, nullable=False, index=True)
    first_name = Column(String(100), nullable=False)
    last_name = Column(String(100), nullable=False)
    cop_number = Column(String(30), unique=True, nullable=False, index=True)
    specialty = Column(String(100), default="Odontología General", nullable=False)
    phone = Column(String(25), nullable=True)
    secondary_phone = Column(String(25), nullable=True)
    bio = Column(String(500), nullable=True)
    profile_photo_url = Column(String(500), nullable=True)
    email_visible = Column(Boolean, default=True, nullable=False)
    phone_visible = Column(Boolean, default=True, nullable=False)
    status = Column(String(50), default="REGISTERED", nullable=False)
    consent_version = Column(String(20), default="1.0", nullable=True)
    consent_accepted_at = Column(DateTime(timezone=True), nullable=True)
    created_at = Column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc), nullable=False)
    updated_at = Column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc), onupdate=lambda: datetime.now(timezone.utc), nullable=False)

    credential_documents = relationship("CredentialDocument", back_populates="professional", cascade="all, delete-orphan")


class CredentialDocument(Base):
    __tablename__ = "credential_documents"
    __table_args__ = {"schema": "professional_schema"}

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    professional_id = Column(UUID(as_uuid=True), ForeignKey("professional_schema.professionals.id", ondelete="CASCADE"), nullable=False, index=True)
    original_filename = Column(String(255), nullable=False)
    mime_type = Column(String(100), nullable=False)
    file_size_bytes = Column(BigInteger, nullable=False)
    storage_key = Column(String(500), unique=True, nullable=False)
    sha256_checksum = Column(String(64), nullable=False)
    uploaded_at = Column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc), nullable=False)

    professional = relationship("Professional", back_populates="credential_documents")
