import uuid
from datetime import datetime, timezone
from sqlalchemy import Column, String, Float, Boolean, SmallInteger, Integer, Time, Date, DateTime, ForeignKey, UniqueConstraint, Text
from sqlalchemy.dialects.postgresql import UUID
from sqlalchemy.orm import relationship
from app.core.database import Base


class Clinic(Base):
    __tablename__ = "clinics"
    __table_args__ = {"schema": "clinic_schema"}

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    professional_id = Column(UUID(as_uuid=True), nullable=False, index=True)
    name = Column(String(150), nullable=False)
    address = Column(String(255), nullable=False)
    city = Column(String(100), default="Huánuco", nullable=False)
    district = Column(String(100), default="Huánuco", nullable=False)
    reference = Column(String(255), nullable=True)
    latitude = Column(Float, nullable=False)
    longitude = Column(Float, nullable=False)
    is_active = Column(Boolean, default=True, nullable=False)
    created_at = Column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc), nullable=False)
    updated_at = Column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc), onupdate=lambda: datetime.now(timezone.utc), nullable=False)

    schedules = relationship("Schedule", back_populates="clinic", cascade="all, delete-orphan", order_by="Schedule.day_of_week, Schedule.interval_index")
    special_schedules = relationship("SpecialSchedule", back_populates="clinic", cascade="all, delete-orphan")
    invitations = relationship("ClinicInvitation", back_populates="clinic", cascade="all, delete-orphan")


class Schedule(Base):
    __tablename__ = "schedules"
    __table_args__ = (
        UniqueConstraint("clinic_id", "day_of_week", "interval_index", name="uq_clinic_day_interval"),
        {"schema": "clinic_schema"}
    )

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    clinic_id = Column(UUID(as_uuid=True), ForeignKey("clinic_schema.clinics.id", ondelete="CASCADE"), nullable=False)
    day_of_week = Column(SmallInteger, nullable=False)  # 1=Lunes ... 7=Domingo
    interval_index = Column(SmallInteger, default=1, nullable=False)
    opening_time = Column(Time, nullable=True)
    closing_time = Column(Time, nullable=True)
    is_closed = Column(Boolean, default=False, nullable=False)

    clinic = relationship("Clinic", back_populates="schedules")


class SpecialSchedule(Base):
    __tablename__ = "special_schedules"
    __table_args__ = (
        UniqueConstraint("clinic_id", "specific_date", name="uq_clinic_special_date"),
        {"schema": "clinic_schema"}
    )

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    clinic_id = Column(UUID(as_uuid=True), ForeignKey("clinic_schema.clinics.id", ondelete="CASCADE"), nullable=False)
    specific_date = Column(Date, nullable=False)
    opening_time = Column(Time, nullable=True)
    closing_time = Column(Time, nullable=True)
    is_closed = Column(Boolean, default=True, nullable=False)
    reason = Column(String(150), nullable=True)

    clinic = relationship("Clinic", back_populates="special_schedules")


class ClinicInvitation(Base):
    __tablename__ = "clinic_invitations"
    __table_args__ = {"schema": "clinic_schema"}

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    clinic_id = Column(UUID(as_uuid=True), ForeignKey("clinic_schema.clinics.id", ondelete="CASCADE"), nullable=False, index=True)
    type = Column(String(20), nullable=False)  # 'SHARED' or 'INDIVIDUAL'
    code = Column(String(50), unique=True, nullable=False, index=True)
    qr_payload = Column(String, nullable=False)
    max_uses = Column(Integer, default=1, nullable=False)
    used_count = Column(Integer, default=0, nullable=False)
    patient_name = Column(String(150), nullable=True)
    expires_at = Column(DateTime(timezone=True), nullable=True)
    status = Column(String(20), default="ACTIVE", nullable=False, index=True)
    created_at = Column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc), nullable=False)
    updated_at = Column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc), onupdate=lambda: datetime.now(timezone.utc), nullable=False)

    clinic = relationship("Clinic", back_populates="invitations")


class PatientMedicalRecord(Base):
    __tablename__ = "patient_medical_records"
    __table_args__ = {"schema": "clinic_schema"}

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    patient_id = Column(UUID(as_uuid=True), unique=True, nullable=False, index=True)
    clinic_id = Column(UUID(as_uuid=True), ForeignKey("clinic_schema.clinics.id", ondelete="CASCADE"), nullable=False, index=True)
    dentist_id = Column(UUID(as_uuid=True), nullable=True)
    blood_type = Column(String(10), default="O+", nullable=False)
    allergies = Column(Text, default="Ninguna reportada", nullable=False)
    systemic_conditions = Column(Text, default="Ninguna condición sistémica", nullable=False)
    current_balance = Column(Float, default=0.0, nullable=False)
    next_appointment_date = Column(DateTime(timezone=True), nullable=True)
    treatment_summary = Column(Text, nullable=True)
    created_at = Column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc), nullable=False)
    updated_at = Column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc), onupdate=lambda: datetime.now(timezone.utc), nullable=False)


class ClinicalEvent(Base):
    __tablename__ = "clinical_events"
    __table_args__ = {"schema": "clinic_schema"}

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    patient_id = Column(UUID(as_uuid=True), nullable=False, index=True)
    clinic_id = Column(UUID(as_uuid=True), ForeignKey("clinic_schema.clinics.id", ondelete="CASCADE"), nullable=False, index=True)
    dentist_id = Column(UUID(as_uuid=True), nullable=True)
    event_type = Column(String(50), nullable=False)  # EVALUATION, CLINICAL_ORDER, XRAY, TREATMENT_PLAN, BUDGET, PAYMENT
    title = Column(String(150), nullable=False)
    description = Column(Text, nullable=False)
    details_json = Column(Text, nullable=True)
    created_at = Column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc), nullable=False)


class ToothState(Base):
    __tablename__ = "tooth_states"
    __table_args__ = (
        UniqueConstraint("patient_id", "tooth_number", name="uq_patient_tooth_number"),
        {"schema": "clinic_schema"}
    )

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    patient_id = Column(UUID(as_uuid=True), nullable=False, index=True)
    clinic_id = Column(UUID(as_uuid=True), ForeignKey("clinic_schema.clinics.id", ondelete="CASCADE"), nullable=False, index=True)
    tooth_number = Column(Integer, nullable=False)  # FDI 11-48
    status = Column(String(30), default="HEALTHY", nullable=False)  # HEALTHY, IN_TREATMENT, SCHEDULED, ALERT
    condition_notes = Column(String(255), default="Pieza en estado saludable", nullable=False)
    treatments_count = Column(Integer, default=0, nullable=False)
    updated_at = Column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc), onupdate=lambda: datetime.now(timezone.utc), nullable=False)


class PatientRadiograph(Base):
    __tablename__ = "patient_radiographs"
    __table_args__ = {"schema": "clinic_schema"}

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    patient_id = Column(UUID(as_uuid=True), nullable=False, index=True)
    clinic_id = Column(UUID(as_uuid=True), ForeignKey("clinic_schema.clinics.id", ondelete="CASCADE"), nullable=False, index=True)
    dentist_id = Column(UUID(as_uuid=True), nullable=True)
    original_filename = Column(String(255), nullable=False)
    anonymized_filename = Column(String(255), unique=True, nullable=False, index=True)
    file_format = Column(String(20), nullable=False)  # JPEG, PNG, DICOM
    file_size_bytes = Column(Integer, nullable=False)
    image_url = Column(String(500), nullable=False)
    is_anonymized = Column(Boolean, default=True, nullable=False)
    ai_status = Column(String(30), default="NO_AI_ANALYSIS", nullable=False)
    notes = Column(Text, nullable=True)
    created_at = Column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc), nullable=False)
    updated_at = Column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc), onupdate=lambda: datetime.now(timezone.utc), nullable=False)


class ClinicProcedure(Base):
    __tablename__ = "clinic_procedures"
    __table_args__ = {"schema": "clinic_schema"}

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    clinic_id = Column(UUID(as_uuid=True), ForeignKey("clinic_schema.clinics.id", ondelete="CASCADE"), nullable=False, index=True)
    name = Column(String(150), nullable=False)
    category = Column(String(50), default="GENERAL", nullable=False)
    price = Column(Float, nullable=False)
    currency = Column(String(3), default="PEN", nullable=False)
    estimated_duration_minutes = Column(Integer, default=45, nullable=False)
    description = Column(Text, nullable=True)
    is_active = Column(Boolean, default=True, nullable=False)
    created_at = Column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc), nullable=False)
    updated_at = Column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc), onupdate=lambda: datetime.now(timezone.utc), nullable=False)


class PatientTreatment(Base):
    __tablename__ = "patient_treatments"
    __table_args__ = {"schema": "clinic_schema"}

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    patient_id = Column(UUID(as_uuid=True), nullable=False, index=True)
    clinic_id = Column(UUID(as_uuid=True), ForeignKey("clinic_schema.clinics.id", ondelete="CASCADE"), nullable=False, index=True)
    dentist_id = Column(UUID(as_uuid=True), nullable=True)
    procedure_id = Column(UUID(as_uuid=True), ForeignKey("clinic_schema.clinic_procedures.id", ondelete="SET NULL"), nullable=True)
    procedure_name = Column(String(150), nullable=False)
    procedure_category = Column(String(50), default="GENERAL", nullable=False)
    tooth_number = Column(Integer, nullable=True)
    tooth_surface = Column(String(20), default="GENERAL", nullable=True)
    price = Column(Float, nullable=False)
    status = Column(String(30), default="PLANNED", nullable=False)
    clinical_notes = Column(Text, nullable=True)
    created_at = Column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc), nullable=False)
    updated_at = Column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc), onupdate=lambda: datetime.now(timezone.utc), nullable=False)


class TreatmentBudget(Base):
    __tablename__ = "treatment_budgets"
    __table_args__ = {"schema": "clinic_schema"}

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    clinic_id = Column(UUID(as_uuid=True), ForeignKey("clinic_schema.clinics.id", ondelete="CASCADE"), nullable=False, index=True)
    patient_id = Column(UUID(as_uuid=True), nullable=False, index=True)
    dentist_id = Column(UUID(as_uuid=True), nullable=True)
    title = Column(String(150), default="Presupuesto Integral", nullable=False)
    version = Column(Integer, default=1, nullable=False)
    subtotal = Column(Float, default=0.0, nullable=False)
    discount_type = Column(String(20), default="NONE", nullable=False)  # "NONE", "PERCENTAGE", "FIXED"
    discount_value = Column(Float, default=0.0, nullable=False)
    discount_amount = Column(Float, default=0.0, nullable=False)
    tax_rate = Column(Float, default=0.0, nullable=False)
    tax_amount = Column(Float, default=0.0, nullable=False)
    total_amount = Column(Float, default=0.0, nullable=False)
    currency = Column(String(3), default="PEN", nullable=False)
    status = Column(String(30), default="DRAFT", nullable=False)  # "DRAFT", "SENT", "APPROVED", "REJECTED"
    sent_at = Column(DateTime(timezone=True), nullable=True)
    approved_at = Column(DateTime(timezone=True), nullable=True)
    notes = Column(Text, nullable=True)
    created_at = Column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc), nullable=False)
    updated_at = Column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc), onupdate=lambda: datetime.now(timezone.utc), nullable=False)

    items = relationship("BudgetItem", back_populates="budget", cascade="all, delete-orphan", order_by="BudgetItem.created_at")


class BudgetItem(Base):
    __tablename__ = "budget_items"
    __table_args__ = {"schema": "clinic_schema"}

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    budget_id = Column(UUID(as_uuid=True), ForeignKey("clinic_schema.treatment_budgets.id", ondelete="CASCADE"), nullable=False, index=True)
    treatment_id = Column(UUID(as_uuid=True), ForeignKey("clinic_schema.patient_treatments.id", ondelete="SET NULL"), nullable=True)
    procedure_name = Column(String(150), nullable=False)
    tooth_number = Column(Integer, nullable=True)
    tooth_surface = Column(String(20), default="GENERAL", nullable=True)
    unit_price = Column(Float, nullable=False)
    quantity = Column(Integer, default=1, nullable=False)
    subtotal = Column(Float, nullable=False)
    notes = Column(Text, nullable=True)
    created_at = Column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc), nullable=False)

    budget = relationship("TreatmentBudget", back_populates="items")


class Appointment(Base):
    __tablename__ = "appointments"
    __table_args__ = {"schema": "clinic_schema"}

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    clinic_id = Column(UUID(as_uuid=True), ForeignKey("clinic_schema.clinics.id", ondelete="CASCADE"), nullable=False, index=True)
    patient_id = Column(UUID(as_uuid=True), nullable=False, index=True)
    patient_name = Column(String(150), nullable=False)
    dentist_id = Column(UUID(as_uuid=True), nullable=True, index=True)
    appointment_date = Column(Date, nullable=False, index=True)
    start_time = Column(Time, nullable=False)
    end_time = Column(Time, nullable=False)
    appointment_type = Column(String(50), default="EVALUACION", nullable=False)
    status = Column(String(30), default="PROGRAMADA", nullable=False)  # PROGRAMADA, CONFIRMADA, ATENDIDA, CANCELADA
    reason = Column(String(255), nullable=True)
    notes = Column(Text, nullable=True)
    cancellation_reason = Column(Text, nullable=True)
    created_at = Column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc), nullable=False)
    updated_at = Column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc), onupdate=lambda: datetime.now(timezone.utc), nullable=False)


class ChatThread(Base):
    __tablename__ = "chat_threads"
    __table_args__ = (
        UniqueConstraint("clinic_id", "patient_id", name="uq_clinic_patient_chat_thread"),
        {"schema": "clinic_schema"}
    )

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    clinic_id = Column(UUID(as_uuid=True), ForeignKey("clinic_schema.clinics.id", ondelete="CASCADE"), nullable=False, index=True)
    patient_id = Column(UUID(as_uuid=True), nullable=False, index=True)
    patient_name = Column(String(150), nullable=False)
    dentist_id = Column(UUID(as_uuid=True), nullable=True, index=True)
    last_message_text = Column(Text, nullable=True)
    last_message_at = Column(DateTime(timezone=True), nullable=True)
    unread_dentist_count = Column(Integer, default=0, nullable=False)
    unread_patient_count = Column(Integer, default=0, nullable=False)
    created_at = Column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc), nullable=False)
    updated_at = Column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc), onupdate=lambda: datetime.now(timezone.utc), nullable=False)

    messages = relationship("ChatMessage", back_populates="thread", cascade="all, delete-orphan", order_by="ChatMessage.created_at")


class ChatMessage(Base):
    __tablename__ = "chat_messages"
    __table_args__ = {"schema": "clinic_schema"}

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    thread_id = Column(UUID(as_uuid=True), ForeignKey("clinic_schema.chat_threads.id", ondelete="CASCADE"), nullable=False, index=True)
    sender_type = Column(String(20), nullable=False)  # DENTIST, PATIENT, SYSTEM
    sender_id = Column(UUID(as_uuid=True), nullable=False)
    sender_name = Column(String(150), nullable=False)
    message_type = Column(String(30), default="TEXT", nullable=False)  # TEXT, CLINICAL_ORDER, ATTACHMENT
    content = Column(Text, nullable=False)
    metadata_json = Column(Text, nullable=True)
    is_read = Column(Boolean, default=False, nullable=False)
    read_at = Column(DateTime(timezone=True), nullable=True)
    created_at = Column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc), nullable=False, index=True)

    thread = relationship("ChatThread", back_populates="messages")


class ClinicalOrder(Base):
    __tablename__ = "clinical_orders"
    __table_args__ = {"schema": "clinic_schema"}

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    clinic_id = Column(UUID(as_uuid=True), ForeignKey("clinic_schema.clinics.id", ondelete="CASCADE"), nullable=False, index=True)
    patient_id = Column(UUID(as_uuid=True), nullable=False, index=True)
    patient_name = Column(String(150), nullable=False)
    dentist_id = Column(UUID(as_uuid=True), nullable=True, index=True)
    thread_id = Column(UUID(as_uuid=True), ForeignKey("clinic_schema.chat_threads.id", ondelete="SET NULL"), nullable=True)
    concept = Column(String(150), nullable=False)
    description = Column(Text, nullable=True)
    amount = Column(Float, nullable=False)
    currency = Column(String(3), default="PEN", nullable=False)
    status = Column(String(30), default="PENDIENTE", nullable=False)  # PENDIENTE, PAGADA, CANCELADA
    order_number = Column(String(50), nullable=False)
    created_at = Column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc), nullable=False)
    updated_at = Column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc), onupdate=lambda: datetime.now(timezone.utc), nullable=False)


class UserNotification(Base):
    __tablename__ = "user_notifications"
    __table_args__ = {"schema": "clinic_schema"}

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    clinic_id = Column(UUID(as_uuid=True), ForeignKey("clinic_schema.clinics.id", ondelete="CASCADE"), nullable=False, index=True)
    recipient_user_id = Column(UUID(as_uuid=True), nullable=False, index=True)
    recipient_role = Column(String(20), nullable=False)  # DENTIST, PATIENT
    title = Column(String(150), nullable=False)
    message = Column(Text, nullable=False)
    notification_type = Column(String(50), nullable=False)  # CHAT_MESSAGE, APPOINTMENT_REMINDER, BUDGET_SENT, CLINICAL_ORDER
    resource_type = Column(String(50), nullable=True)  # CHAT, APPOINTMENT, BUDGET, ORDER
    resource_id = Column(String(100), nullable=True)
    is_read = Column(Boolean, default=False, nullable=False, index=True)
    read_at = Column(DateTime(timezone=True), nullable=True)
    created_at = Column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc), nullable=False, index=True)


class PaymentTransaction(Base):
    __tablename__ = "payment_transactions"
    __table_args__ = {"schema": "clinic_schema"}

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    clinic_id = Column(UUID(as_uuid=True), ForeignKey("clinic_schema.clinics.id", ondelete="CASCADE"), nullable=False, index=True)
    patient_id = Column(UUID(as_uuid=True), nullable=False, index=True)
    patient_name = Column(String(150), nullable=False)
    order_id = Column(UUID(as_uuid=True), ForeignKey("clinic_schema.clinical_orders.id", ondelete="SET NULL"), nullable=True, index=True)
    budget_id = Column(UUID(as_uuid=True), ForeignKey("clinic_schema.treatment_budgets.id", ondelete="SET NULL"), nullable=True, index=True)
    receipt_number = Column(String(50), nullable=False, unique=True, index=True)
    amount = Column(Float, nullable=False)
    currency = Column(String(3), default="PEN", nullable=False)
    payment_method = Column(String(30), nullable=False, index=True)  # YAPE, PLIN, TARJETA, TRANSFERENCIA, EFECTIVO
    reference_code = Column(String(100), nullable=True)
    notes = Column(Text, nullable=True)
    status = Column(String(20), default="COMPLETED", nullable=False)  # COMPLETED, REFUNDED, ANNULLED
    payment_date = Column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc), nullable=False, index=True)
    registered_by = Column(UUID(as_uuid=True), nullable=True)
    created_at = Column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc), nullable=False, index=True)






