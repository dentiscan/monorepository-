import uuid

from datetime import datetime, timezone

from sqlalchemy import Column, String, Float, Numeric, Boolean, SmallInteger, Integer, Time, Date, DateTime, ForeignKey, UniqueConstraint, Text, Index, text

from sqlalchemy.dialects.postgresql import UUID, JSONB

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

    clinic_id = Column(UUID(as_uuid=True), ForeignKey("clinic_schema.clinics.id", ondelete="RESTRICT"), nullable=False, index=True)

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

    redemptions = relationship("InvitationRedemption", back_populates="invitation", passive_deletes=True)





class InvitationRedemption(Base):

    """

    Registro transaccional, durable y auditable de operaciones de canje de invitaciones.

    Garantiza:

    1. Unicidad e idempotencia por operation_id.

    2. Asociación estricta de cada canje con su paciente y clínica destino.

    3. Trazabilidad inmutable de estados ('REDEEMED', 'COMPENSATED', 'FAILED').

    4. ON DELETE RESTRICT para proteger la integridad histórica de la auditoría.

    """

    __tablename__ = "invitation_redemptions"

    __table_args__ = (

        UniqueConstraint("operation_id", name="uq_invitation_redemptions_op_id"),

        {"schema": "clinic_schema"}

    )



    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)

    operation_id = Column(UUID(as_uuid=True), nullable=False, index=True)

    invitation_id = Column(UUID(as_uuid=True), ForeignKey("clinic_schema.clinic_invitations.id", ondelete="RESTRICT"), nullable=False, index=True)

    clinic_id = Column(UUID(as_uuid=True), ForeignKey("clinic_schema.clinics.id", ondelete="RESTRICT"), nullable=False, index=True)

    patient_id = Column(UUID(as_uuid=True), nullable=True, index=True)

    code_type = Column(String(20), nullable=False)  # 'SHARED' or 'INDIVIDUAL'

    invitation_code = Column(String(50), nullable=False, index=True)

    status = Column(String(30), default="REDEEMED", nullable=False, index=True)  # 'REDEEMED', 'COMPENSATED', 'FAILED'

    created_at = Column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc), nullable=False)

    updated_at = Column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc), onupdate=lambda: datetime.now(timezone.utc), nullable=False)

    compensated_at = Column(DateTime(timezone=True), nullable=True)

    compensation_reason = Column(Text, nullable=True)

    reconciliation_notes = Column(Text, nullable=True)



    invitation = relationship("ClinicInvitation", back_populates="redemptions")

    clinic = relationship("Clinic")





class PatientMedicalRecord(Base):

    __tablename__ = "patient_medical_records"

    __table_args__ = {"schema": "clinic_schema"}



    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)

    patient_id = Column(UUID(as_uuid=True), unique=True, nullable=False, index=True)

    clinic_id = Column(UUID(as_uuid=True), ForeignKey("clinic_schema.clinics.id", ondelete="RESTRICT"), nullable=False, index=True)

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

    clinic_id = Column(UUID(as_uuid=True), ForeignKey("clinic_schema.clinics.id", ondelete="RESTRICT"), nullable=False, index=True)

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

    clinic_id = Column(UUID(as_uuid=True), ForeignKey("clinic_schema.clinics.id", ondelete="RESTRICT"), nullable=False, index=True)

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

    clinic_id = Column(UUID(as_uuid=True), ForeignKey("clinic_schema.clinics.id", ondelete="RESTRICT"), nullable=False, index=True)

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

    clinic_id = Column(UUID(as_uuid=True), ForeignKey("clinic_schema.clinics.id", ondelete="RESTRICT"), nullable=False, index=True)

    name = Column(String(150), nullable=False)

    category = Column(String(50), default="GENERAL", nullable=False)

    price = Column(Float, nullable=False)

    currency = Column(String(3), default="PEN", nullable=False)

    estimated_duration_minutes = Column(Integer, default=45, nullable=False)

    duration_value = Column(Integer, nullable=True)

    duration_unit = Column(String(20), default="minutos", nullable=True)

    description = Column(Text, nullable=True)

    is_active = Column(Boolean, default=True, nullable=False)

    created_at = Column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc), nullable=False)

    updated_at = Column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc), onupdate=lambda: datetime.now(timezone.utc), nullable=False)





class PatientTreatment(Base):

    __tablename__ = "patient_treatments"

    __table_args__ = {"schema": "clinic_schema"}



    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)

    patient_id = Column(UUID(as_uuid=True), nullable=False, index=True)

    clinic_id = Column(UUID(as_uuid=True), ForeignKey("clinic_schema.clinics.id", ondelete="RESTRICT"), nullable=False, index=True)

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

    clinic_id = Column(UUID(as_uuid=True), ForeignKey("clinic_schema.clinics.id", ondelete="RESTRICT"), nullable=False, index=True)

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

    treatment_duration_value = Column(Integer, nullable=True)

    treatment_duration_unit = Column(String(20), nullable=True)

    plan_id = Column(UUID(as_uuid=True), nullable=True, index=True)

    parent_budget_id = Column(UUID(as_uuid=True), ForeignKey("clinic_schema.treatment_budgets.id", ondelete="SET NULL"), nullable=True)

    radiograph_id = Column(UUID(as_uuid=True), nullable=True, index=True)

    analysis_id = Column(String(100), nullable=True)

    is_current = Column(Boolean, default=True, nullable=False, index=True)

    superseded_at = Column(DateTime(timezone=True), nullable=True)

    superseded_by_id = Column(UUID(as_uuid=True), ForeignKey("clinic_schema.treatment_budgets.id", ondelete="SET NULL"), nullable=True)

    metadata_json = Column(Text, nullable=True)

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

    clinic_id = Column(UUID(as_uuid=True), ForeignKey("clinic_schema.clinics.id", ondelete="RESTRICT"), nullable=False, index=True)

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


class ClinicAppointmentReason(Base):
    __tablename__ = "clinic_appointment_reasons"
    __table_args__ = (
        UniqueConstraint("clinic_id", "normalized_reason", name="uq_clinic_appointment_reason"),
        {"schema": "clinic_schema"}
    )

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    clinic_id = Column(UUID(as_uuid=True), ForeignKey("clinic_schema.clinics.id", ondelete="CASCADE"), nullable=False, index=True)
    reason = Column(String(255), nullable=False)
    normalized_reason = Column(String(255), nullable=False, index=True)
    use_count = Column(Integer, default=1, nullable=False)
    created_at = Column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc), nullable=False)
    updated_at = Column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc), onupdate=lambda: datetime.now(timezone.utc), nullable=False)


class ChatThread(Base):

    __tablename__ = "chat_threads"

    __table_args__ = (

        UniqueConstraint("clinic_id", "patient_id", name="uq_clinic_patient_chat_thread"),

        {"schema": "clinic_schema"}

    )



    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)

    clinic_id = Column(UUID(as_uuid=True), ForeignKey("clinic_schema.clinics.id", ondelete="RESTRICT"), nullable=False, index=True)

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

    clinic_id = Column(UUID(as_uuid=True), ForeignKey("clinic_schema.clinics.id", ondelete="RESTRICT"), nullable=False, index=True)

    patient_id = Column(UUID(as_uuid=True), nullable=False, index=True)

    patient_name = Column(String(150), nullable=False)

    dentist_id = Column(UUID(as_uuid=True), nullable=True, index=True)

    thread_id = Column(UUID(as_uuid=True), ForeignKey("clinic_schema.chat_threads.id", ondelete="SET NULL"), nullable=True)

    concept = Column(String(150), nullable=False)

    description = Column(Text, nullable=True)

    amount = Column(Numeric(12, 2), nullable=False)

    currency = Column(String(3), default="PEN", nullable=False)

    status = Column(String(30), default="PENDIENTE", nullable=False)  # PENDIENTE, PAGADA, CANCELADA

    order_number = Column(String(50), nullable=False)

    created_at = Column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc), nullable=False)

    updated_at = Column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc), onupdate=lambda: datetime.now(timezone.utc), nullable=False)





class UserNotification(Base):

    __tablename__ = "user_notifications"

    __table_args__ = {"schema": "clinic_schema"}



    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)

    clinic_id = Column(UUID(as_uuid=True), ForeignKey("clinic_schema.clinics.id", ondelete="RESTRICT"), nullable=False, index=True)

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

    __table_args__ = (

        Index(

            "uq_payment_transactions_active_processing",

            "installment_id",

            unique=True,

            postgresql_where=text("status = 'PROCESSING' AND installment_id IS NOT NULL"),

        ),

        {"schema": "clinic_schema"},

    )



    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)

    clinic_id = Column(UUID(as_uuid=True), ForeignKey("clinic_schema.clinics.id", ondelete="RESTRICT"), nullable=False, index=True)

    patient_id = Column(UUID(as_uuid=True), nullable=False, index=True)

    patient_name = Column(String(150), nullable=False)

    order_id = Column(UUID(as_uuid=True), ForeignKey("clinic_schema.clinical_orders.id", ondelete="SET NULL"), nullable=True, index=True)

    budget_id = Column(UUID(as_uuid=True), ForeignKey("clinic_schema.treatment_budgets.id", ondelete="SET NULL"), nullable=True, index=True)

    receipt_number = Column(String(50), nullable=False, unique=True, index=True)

    amount = Column(Numeric(12, 2), nullable=False)

    currency = Column(String(3), default="PEN", nullable=False)

    payment_method = Column(String(30), nullable=False, index=True)  # YAPE, PLIN, TARJETA, TRANSFERENCIA, EFECTIVO

    reference_code = Column(String(100), nullable=True)

    notes = Column(Text, nullable=True)

    status = Column(String(30), default="COMPLETED", nullable=False)  # COMPLETED, REFUNDED, ANNULLED, PENDING_RECONCILIATION, FAILED

    payment_date = Column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc), nullable=False, index=True)

    registered_by = Column(UUID(as_uuid=True), nullable=True)

    installment_id = Column(UUID(as_uuid=True), ForeignKey("clinic_schema.installments.id", ondelete="SET NULL"), nullable=True)

    payment_method_id = Column(UUID(as_uuid=True), ForeignKey("clinic_schema.patient_payment_methods.id", ondelete="SET NULL"), nullable=True)

    provider = Column(String(30), default="CULQI", nullable=True)

    external_reference = Column(String(150), nullable=True)

    idempotency_key = Column(String(100), nullable=True, unique=True)

    created_at = Column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc), nullable=False, index=True)





class PatientPaymentMethod(Base):

    __tablename__ = "patient_payment_methods"

    __table_args__ = (

        UniqueConstraint("user_id", "type", name="uq_patient_pm_user_type_active"),

        {"schema": "clinic_schema"},

    )



    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)

    user_id = Column(UUID(as_uuid=True), nullable=False, index=True)

    patient_id = Column(UUID(as_uuid=True), nullable=True, index=True)

    type = Column(String(20), nullable=False)  # CARD, YAPE

    provider = Column(String(30), default="CULQI", nullable=False)  # CULQI, SIMULATED_QA, STRIPE

    provider_token = Column(String(150), nullable=True)

    brand = Column(String(30), nullable=True)  # Visa, Mastercard, etc.

    last_four = Column(String(4), nullable=True)

    holder_name = Column(String(150), nullable=True)

    exp_month = Column(String(2), nullable=True)

    exp_year = Column(String(4), nullable=True)

    phone_number = Column(String(20), nullable=True)

    yape_subtype = Column(String(30), default="DIRECT", nullable=True)

    status = Column(String(30), default="ACTIVE", nullable=False)  # ACTIVE, REVOKED, EXPIRED, PHONE_REGISTERED_UNVERIFIED

    created_at = Column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc), nullable=False)

    updated_at = Column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc), onupdate=lambda: datetime.now(timezone.utc), nullable=False)

    revoked_at = Column(DateTime(timezone=True), nullable=True)





class InstallmentPlan(Base):

    __tablename__ = "installment_plans"

    __table_args__ = {"schema": "clinic_schema"}



    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)

    clinic_id = Column(UUID(as_uuid=True), ForeignKey("clinic_schema.clinics.id", ondelete="RESTRICT"), nullable=False, index=True)

    patient_id = Column(UUID(as_uuid=True), nullable=False, index=True)

    budget_id = Column(UUID(as_uuid=True), ForeignKey("clinic_schema.treatment_budgets.id", ondelete="RESTRICT"), nullable=False, unique=True, index=True)

    total_amount = Column(Numeric(12, 2), nullable=False)

    number_of_installments = Column(Integer, nullable=False)

    status = Column(String(20), default="ACTIVE", nullable=False)  # ACTIVE, COMPLETED, CANCELLED

    pending_balance = Column(Numeric(12, 2), nullable=False)

    notes = Column(Text, nullable=True)

    charge_mode = Column(String(20), default="MANUAL", nullable=False)  # MANUAL, AUTO_DEBIT (V11-C02)

    payment_method_id = Column(UUID(as_uuid=True), ForeignKey("clinic_schema.patient_payment_methods.id", ondelete="RESTRICT"), nullable=True, index=True)

    authorization_id = Column(UUID(as_uuid=True), ForeignKey("clinic_schema.patient_merchant_authorizations.id", ondelete="RESTRICT"), nullable=True, index=True)

    currency = Column(String(3), default="PEN", nullable=False)

    budget_version = Column(Integer, default=1, nullable=False)

    created_at = Column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc), nullable=False)

    updated_at = Column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc), onupdate=lambda: datetime.now(timezone.utc), nullable=False)



    installments = relationship("Installment", back_populates="plan", cascade="all, delete-orphan", order_by="Installment.installment_number")

    payment_method = relationship("PatientPaymentMethod", foreign_keys=[payment_method_id])

    authorization = relationship("PatientMerchantAuthorization", foreign_keys=[authorization_id])





class Installment(Base):

    __tablename__ = "installments"

    __table_args__ = (

        UniqueConstraint("plan_id", "installment_number", name="uq_plan_installment_number"),

        {"schema": "clinic_schema"},

    )



    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)

    plan_id = Column(UUID(as_uuid=True), ForeignKey("clinic_schema.installment_plans.id", ondelete="RESTRICT"), nullable=False, index=True)

    installment_number = Column(Integer, nullable=False)

    amount = Column(Numeric(12, 2), nullable=False)

    due_date = Column(DateTime(timezone=True), nullable=False, index=True)

    paid_amount = Column(Numeric(12, 2), default=0.0, nullable=False)

    pending_balance = Column(Numeric(12, 2), nullable=False)

    status = Column(String(20), default="PENDING", nullable=False)  # PENDING, IN_PROCESS, PAID, OVERDUE, CANCELLED

    paid_at = Column(DateTime(timezone=True), nullable=True)

    created_at = Column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc), nullable=False)

    updated_at = Column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc), onupdate=lambda: datetime.now(timezone.utc), nullable=False)



    plan = relationship("InstallmentPlan", back_populates="installments")



class PatientMerchantAuthorization(Base):

    __tablename__ = "patient_merchant_authorizations"

    __table_args__ = (

        Index(
            "uq_patient_merchant_auth_active",
            "patient_id",
            "clinic_id",
            "payment_method_id",
            unique=True,
            postgresql_where=text("status IN ('PENDING', 'AUTHORIZED', 'ACTIVE') AND revoked_at IS NULL"),
        ),

        {"schema": "clinic_schema"},

    )



    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)

    patient_id = Column(UUID(as_uuid=True), nullable=False, index=True)

    payment_method_id = Column(UUID(as_uuid=True), ForeignKey("clinic_schema.patient_payment_methods.id", ondelete="RESTRICT"), nullable=False, index=True)

    clinic_id = Column(UUID(as_uuid=True), ForeignKey("clinic_schema.clinics.id", ondelete="RESTRICT"), nullable=False, index=True)

    merchant_id = Column(String(100), nullable=True)

    provider_subaccount_id = Column(String(100), nullable=True)

    provider_authorization_ref = Column(String(150), nullable=True)

    consent_given = Column(Boolean, default=False, nullable=False)

    consent_timestamp = Column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc), nullable=False)

    status = Column(String(20), default="PENDING", nullable=False)  # PENDING, AUTHORIZED, REVOKED, EXPIRED (V11-M07)

    terms_version = Column(String(50), nullable=True)  # V11-M08

    terms_hash = Column(String(64), nullable=True)  # V11-M08: SHA-256 del texto de términos

    actor_id = Column(UUID(as_uuid=True), nullable=True)  # V11-M08: Paciente titular autenticado

    channel = Column(String(50), default="MOBILE_APP", nullable=False)  # V11-M08

    created_at = Column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc), nullable=False)

    updated_at = Column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc), onupdate=lambda: datetime.now(timezone.utc), nullable=False)

    revoked_at = Column(DateTime(timezone=True), nullable=True)



    payment_method = relationship("PatientPaymentMethod", backref="merchant_authorizations")

    clinic = relationship("Clinic", backref="patient_authorizations")

    events = relationship("PatientMerchantAuthorizationEvent", back_populates="authorization", cascade="save-update, merge", passive_deletes=True, order_by="PatientMerchantAuthorizationEvent.created_at.asc()")





class PatientMerchantAuthorizationEvent(Base):

    """Registro append-only de eventos de consentimiento y revocación de mandatos (V11-M08)."""

    __tablename__ = "patient_merchant_authorization_events"

    __table_args__ = {"schema": "clinic_schema"}



    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)

    authorization_id = Column(UUID(as_uuid=True), ForeignKey("clinic_schema.patient_merchant_authorizations.id", ondelete="RESTRICT"), nullable=False, index=True)

    event_type = Column(String(50), nullable=False)  # CONSENT_GRANTED, CONSENT_REVOKED, CONSENT_EXPIRED

    terms_version = Column(String(50), nullable=True)

    terms_hash = Column(String(64), nullable=True)

    actor_id = Column(UUID(as_uuid=True), nullable=False)

    channel = Column(String(50), default="MOBILE_APP", nullable=False)

    notes = Column(Text, nullable=True)

    created_at = Column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc), nullable=False, index=True)



    authorization = relationship("PatientMerchantAuthorization", back_populates="events")



class ConsumedCardToken(Base):

    __tablename__ = "consumed_card_tokens"

    __table_args__ = (

        UniqueConstraint("token_hash", name="uq_consumed_card_tokens_hash"),

        {"schema": "clinic_schema"},

    )



    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)

    token_hash = Column(String(64), nullable=False, unique=True, index=True)

    patient_id = Column(UUID(as_uuid=True), nullable=True, index=True)

    attempt_id = Column(String(100), nullable=False)

    created_at = Column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc), nullable=False)


class RadiographAnalysisRun(Base):
    """Ejecución inmutable de análisis panorámico multi-modelo v2 (V19)."""
    __tablename__ = "radiograph_analysis_runs"
    __table_args__ = {"schema": "clinic_schema"}

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    radiograph_id = Column(UUID(as_uuid=True), ForeignKey("clinic_schema.patient_radiographs.id", ondelete="RESTRICT"), nullable=False, index=True)
    clinic_id = Column(UUID(as_uuid=True), ForeignKey("clinic_schema.clinics.id", ondelete="RESTRICT"), nullable=False, index=True)
    patient_id = Column(UUID(as_uuid=True), nullable=False, index=True)
    dentist_id = Column(UUID(as_uuid=True), nullable=True)
    legacy_analysis_id = Column(String(64), nullable=False)
    idempotency_key = Column(String(128), nullable=True)
    contract_version = Column(String(20), default="2.0.0", nullable=False)
    aggregate_status = Column(String(40), default="PARTIAL", nullable=False)
    severity_status = Column(String(40), default="BLOCKED_PROVENANCE", nullable=False)
    reference_raster_sha256 = Column(String(64), nullable=False)
    image_width = Column(Integer, nullable=False)
    image_height = Column(Integer, nullable=False)
    active_models_count = Column(Integer, default=0, nullable=False)
    summary_json = Column(JSONB, default=dict, nullable=False)
    payload_json = Column(JSONB, default=dict, nullable=False)
    created_at = Column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc), nullable=False)

    model_runs = relationship("RadiographModelRun", back_populates="analysis_run", cascade="all, delete-orphan")


class RadiographModelRun(Base):
    """Registro auditable por componente/modelo dentro de una ejecución de análisis IA (V19)."""
    __tablename__ = "radiograph_model_runs"
    __table_args__ = {"schema": "clinic_schema"}

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    analysis_run_id = Column(UUID(as_uuid=True), ForeignKey("clinic_schema.radiograph_analysis_runs.id", ondelete="CASCADE"), nullable=False, index=True)
    model_run_id = Column(String(80), nullable=False)
    model_id = Column(String(50), nullable=False)
    model_version = Column(String(64), nullable=False)
    provider_origin = Column(String(32), nullable=False)
    checkpoint_sha256 = Column(String(64), nullable=True)
    status = Column(String(40), nullable=False)
    detections_count = Column(Integer, default=0, nullable=False)
    duration_ms = Column(Float, nullable=True)
    config_json = Column(JSONB, default=dict, nullable=False)
    roi_provenance_json = Column(JSONB, nullable=True)
    raw_output_json = Column(JSONB, nullable=True)
    created_at = Column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc), nullable=False)

    analysis_run = relationship("RadiographAnalysisRun", back_populates="model_runs")


class RadiographProfessionalReview(Base):
    """Validación odontológica histórica separada de la predicción cruda de IA (V19)."""
    __tablename__ = "radiograph_professional_reviews"
    __table_args__ = {"schema": "clinic_schema"}

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    radiograph_id = Column(UUID(as_uuid=True), ForeignKey("clinic_schema.patient_radiographs.id", ondelete="RESTRICT"), nullable=False, index=True)
    analysis_run_id = Column(UUID(as_uuid=True), ForeignKey("clinic_schema.radiograph_analysis_runs.id", ondelete="RESTRICT"), nullable=True, index=True)
    clinic_id = Column(UUID(as_uuid=True), ForeignKey("clinic_schema.clinics.id", ondelete="RESTRICT"), nullable=False)
    patient_id = Column(UUID(as_uuid=True), nullable=False, index=True)
    dentist_id = Column(UUID(as_uuid=True), nullable=False)
    status = Column(String(40), default="VALIDATED_BY_DENTIST", nullable=False)
    reviewed_findings_json = Column(JSONB, default=list, nullable=False)
    manual_findings_json = Column(JSONB, default=list, nullable=False)
    additional_treatments_json = Column(JSONB, default=list, nullable=False)
    general_notes = Column(Text, nullable=True)
    created_at = Column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc), nullable=False)



