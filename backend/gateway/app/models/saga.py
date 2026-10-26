import uuid
from datetime import datetime, timezone
from sqlalchemy import Column, String, Integer, Text, DateTime
from sqlalchemy.dialects.postgresql import UUID, JSONB
from app.core.database import Base


class RegistrationSaga(Base):
    __tablename__ = "registration_sagas"
    __table_args__ = {"schema": "saga_schema"}

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    idempotency_key = Column(String(64), unique=True, nullable=False, index=True)
    request_fingerprint_sha256 = Column(String(64), nullable=False)
    status = Column(String(50), nullable=False, index=True)  # PENDING, COMPENSATING, COMPLETED, FAILED, FAILED_MANUAL_INTERVENTION
    current_step = Column(String(50), nullable=False)
    user_id = Column(UUID(as_uuid=True), nullable=True)
    professional_id = Column(UUID(as_uuid=True), nullable=True)
    clinic_id = Column(UUID(as_uuid=True), nullable=True)
    subscription_id = Column(UUID(as_uuid=True), nullable=True)
    sanitized_request_payload = Column(JSONB, nullable=False)
    response_metadata = Column(JSONB, nullable=True)
    error_detail = Column(Text, nullable=True)
    retry_count = Column(Integer, default=0, nullable=False)
    created_at = Column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc), nullable=False)
    updated_at = Column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc), onupdate=lambda: datetime.now(timezone.utc), nullable=False)
