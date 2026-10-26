import uuid
from datetime import datetime, time, date
from typing import List, Optional
from pydantic import BaseModel, Field, model_validator


class ScheduleItem(BaseModel):
    day_of_week: int = Field(..., ge=1, le=7)
    interval_index: int = Field(1, ge=1, le=5)
    opening_time: Optional[time] = None
    closing_time: Optional[time] = None
    is_closed: bool = False


class SpecialScheduleItem(BaseModel):
    specific_date: date
    opening_time: Optional[time] = None
    closing_time: Optional[time] = None
    is_closed: bool = True
    reason: Optional[str] = None

    @model_validator(mode="before")
    def populate_specific_date(cls, values):
        if isinstance(values, dict):
            if not values.get("specific_date") and values.get("date"):
                values["specific_date"] = values["date"]
        return values


class ClinicCreateInternal(BaseModel):
    professional_id: uuid.UUID
    name: str = Field(..., min_length=2, max_length=150)
    address: str = Field(..., min_length=3, max_length=255)
    city: str = Field("Huánuco", max_length=100)
    district: str = Field("Huánuco", max_length=100)
    reference: Optional[str] = None
    latitude: float = Field(..., ge=-90.0, le=90.0)
    longitude: float = Field(..., ge=-180.0, le=180.0)
    schedules: List[ScheduleItem] = Field(default_factory=list)
    special_schedules: List[SpecialScheduleItem] = Field(default_factory=list)


class ScheduleResponse(BaseModel):
    id: uuid.UUID
    day_of_week: int
    interval_index: int
    opening_time: Optional[time]
    closing_time: Optional[time]
    is_closed: bool

    class Config:
        from_attributes = True


class SpecialScheduleResponse(BaseModel):
    id: uuid.UUID
    specific_date: date
    opening_time: Optional[time]
    closing_time: Optional[time]
    is_closed: bool
    reason: Optional[str]

    class Config:
        from_attributes = True


class ClinicResponse(BaseModel):
    id: uuid.UUID
    professional_id: uuid.UUID
    name: str
    address: str
    city: str
    district: str
    reference: Optional[str]
    latitude: float
    longitude: float
    is_active: bool
    created_at: datetime
    schedules: List[ScheduleResponse] = []
    special_schedules: List[SpecialScheduleResponse] = []

    class Config:
        from_attributes = True


class CreateIndividualInvitationRequest(BaseModel):
    patient_name: Optional[str] = None


class ClinicInvitationResponse(BaseModel):
    id: uuid.UUID
    clinic_id: uuid.UUID
    type: str
    code: str
    qr_payload: str
    max_uses: int
    used_count: int
    patient_name: Optional[str] = None
    expires_at: Optional[datetime] = None
    status: str
    created_at: datetime

    class Config:
        from_attributes = True


class RedeemInvitationRequest(BaseModel):
    code: str = Field(..., min_length=3)
    patient_id: Optional[uuid.UUID] = None


class RedeemInvitationResponse(BaseModel):
    status: str = "success"
    message: str
    clinic_id: uuid.UUID
    clinic_name: str
    code_type: str
    used_count: int
    max_uses: int


class PatientMedicalRecordResponse(BaseModel):
    id: uuid.UUID
    patient_id: uuid.UUID
    clinic_id: uuid.UUID
    dentist_id: Optional[uuid.UUID] = None
    blood_type: str
    allergies: str
    systemic_conditions: str
    current_balance: float
    next_appointment_date: Optional[datetime] = None
    treatment_summary: Optional[str] = None
    created_at: datetime
    updated_at: datetime

    class Config:
        from_attributes = True


class UpdatePatientMedicalRecordRequest(BaseModel):
    blood_type: Optional[str] = None
    allergies: Optional[str] = None
    systemic_conditions: Optional[str] = None
    current_balance: Optional[float] = None
    next_appointment_date: Optional[datetime] = None
    treatment_summary: Optional[str] = None


class ClinicalEventCreate(BaseModel):
    event_type: str = Field(..., description="EVALUATION, CLINICAL_ORDER, XRAY, TREATMENT_PLAN, BUDGET, PAYMENT")
    title: str = Field(..., min_length=2, max_length=150)
    description: str = Field(..., min_length=2)
    details_json: Optional[str] = None
    dentist_id: Optional[uuid.UUID] = None


class ClinicalEventResponse(BaseModel):
    id: uuid.UUID
    patient_id: uuid.UUID
    clinic_id: uuid.UUID
    dentist_id: Optional[uuid.UUID] = None
    event_type: str
    title: str
    description: str
    details_json: Optional[str] = None
    created_at: datetime

    class Config:
        from_attributes = True


class ToothStateResponse(BaseModel):
    id: uuid.UUID
    patient_id: uuid.UUID
    clinic_id: uuid.UUID
    tooth_number: int
    status: str
    condition_notes: str
    treatments_count: int
    updated_at: datetime

    class Config:
        from_attributes = True


class UpdateToothStateRequest(BaseModel):
    status: Optional[str] = None
    condition_notes: Optional[str] = None


class DentalEvolutionResponse(BaseModel):
    patient_id: uuid.UUID
    clinic_id: uuid.UUID
    teeth: List[ToothStateResponse]
    healthy_count: int
    in_treatment_count: int
    scheduled_count: int
    alert_count: int
    approved_budget: float
    next_appointment_date: Optional[datetime] = None
    disclaimer: str = "Representación esquemática de estados registrados en el historial clínico. No constituye una reconstrucción diagnóstica automatizada."


class RadiographCreateInternal(BaseModel):
    patient_id: uuid.UUID
    clinic_id: uuid.UUID
    dentist_id: Optional[uuid.UUID] = None
    original_filename: str
    anonymized_filename: str
    file_format: str
    file_size_bytes: int
    image_url: str
    is_anonymized: bool = True
    ai_status: str = "NO_AI_ANALYSIS"
    notes: Optional[str] = None


class RadiographResponse(BaseModel):
    id: uuid.UUID
    patient_id: uuid.UUID
    clinic_id: uuid.UUID
    dentist_id: Optional[uuid.UUID] = None
    original_filename: str
    anonymized_filename: str
    file_format: str
    file_size_bytes: int
    image_url: str
    is_anonymized: bool
    ai_status: str
    notes: Optional[str] = None
    created_at: datetime
    updated_at: datetime

    class Config:
        from_attributes = True


class ReassignRadiographRequest(BaseModel):
    new_patient_id: uuid.UUID


class ClinicProcedureCreate(BaseModel):
    name: str = Field(..., min_length=2, max_length=150)
    category: str = Field(default="GENERAL", max_length=50)
    price: float = Field(..., ge=0.0)
    currency: str = Field(default="PEN", max_length=3)
    estimated_duration_minutes: int = Field(default=45, ge=5, le=480)
    description: Optional[str] = None


class ClinicProcedureUpdate(BaseModel):
    name: Optional[str] = Field(None, min_length=2, max_length=150)
    category: Optional[str] = Field(None, max_length=50)
    price: Optional[float] = Field(None, ge=0.0)
    estimated_duration_minutes: Optional[int] = Field(None, ge=5, le=480)
    description: Optional[str] = None
    is_active: Optional[bool] = None


class ClinicProcedureResponse(BaseModel):
    id: uuid.UUID
    clinic_id: uuid.UUID
    name: str
    category: str
    price: float
    currency: str
    estimated_duration_minutes: int
    description: Optional[str] = None
    is_active: bool
    created_at: datetime
    updated_at: datetime

    class Config:
        from_attributes = True


class PatientTreatmentCreate(BaseModel):
    procedure_id: Optional[uuid.UUID] = None
    procedure_name: str = Field(..., min_length=2, max_length=150)
    procedure_category: str = Field(default="GENERAL", max_length=50)
    tooth_number: Optional[int] = Field(None, ge=11, le=48)
    tooth_surface: Optional[str] = Field(default="GENERAL", max_length=20)
    price: float = Field(..., ge=0.0)
    status: str = Field(default="PLANNED", max_length=30)
    clinical_notes: Optional[str] = None
    dentist_id: Optional[uuid.UUID] = None


class PatientTreatmentsBatchCreate(BaseModel):
    procedure_id: Optional[uuid.UUID] = None
    procedure_name: str = Field(..., min_length=2, max_length=150)
    procedure_category: str = Field(default="GENERAL", max_length=50)
    teeth: List[int] = Field(default=[], description="List of FDI teeth numbers e.g. [16, 26]")
    tooth_surface: Optional[str] = Field(default="GENERAL", max_length=20)
    unit_price: float = Field(..., ge=0.0)
    clinical_notes: Optional[str] = None
    dentist_id: Optional[uuid.UUID] = None


class PatientTreatmentUpdate(BaseModel):
    price: Optional[float] = Field(None, ge=0.0)
    status: Optional[str] = Field(None, max_length=30)
    clinical_notes: Optional[str] = None
    tooth_surface: Optional[str] = None


class PatientTreatmentResponse(BaseModel):
    id: uuid.UUID
    patient_id: uuid.UUID
    clinic_id: uuid.UUID
    dentist_id: Optional[uuid.UUID] = None
    procedure_id: Optional[uuid.UUID] = None
    procedure_name: str
    procedure_category: str
    tooth_number: Optional[int] = None
    tooth_surface: Optional[str] = None
    price: float
    status: str
    clinical_notes: Optional[str] = None
    created_at: datetime
    updated_at: datetime

    class Config:
        from_attributes = True


class BudgetItemCreate(BaseModel):
    treatment_id: Optional[uuid.UUID] = None
    procedure_name: str = Field(..., min_length=2, max_length=150)
    tooth_number: Optional[int] = Field(None, ge=11, le=48)
    tooth_surface: Optional[str] = Field(default="GENERAL", max_length=20)
    unit_price: float = Field(..., ge=0.0)
    quantity: int = Field(default=1, ge=1, le=100)
    notes: Optional[str] = None


class BudgetItemResponse(BaseModel):
    id: uuid.UUID
    budget_id: uuid.UUID
    treatment_id: Optional[uuid.UUID] = None
    procedure_name: str
    tooth_number: Optional[int] = None
    tooth_surface: Optional[str] = None
    unit_price: float
    quantity: int
    subtotal: float
    notes: Optional[str] = None
    created_at: datetime

    class Config:
        from_attributes = True


class TreatmentBudgetCreate(BaseModel):
    patient_id: uuid.UUID
    title: str = Field(default="Presupuesto Integral", max_length=150)
    items: List[BudgetItemCreate] = Field(default=[])
    discount_type: str = Field(default="NONE", pattern="^(NONE|PERCENTAGE|FIXED)$")
    discount_value: float = Field(default=0.0, ge=0.0)
    tax_rate: float = Field(default=0.0, ge=0.0, le=1.0)
    notes: Optional[str] = None
    dentist_id: Optional[uuid.UUID] = None


class TreatmentBudgetUpdate(BaseModel):
    title: Optional[str] = Field(None, max_length=150)
    items: Optional[List[BudgetItemCreate]] = None
    discount_type: Optional[str] = Field(None, pattern="^(NONE|PERCENTAGE|FIXED)$")
    discount_value: Optional[float] = Field(None, ge=0.0)
    tax_rate: Optional[float] = Field(None, ge=0.0, le=1.0)
    notes: Optional[str] = None


class TreatmentBudgetStatusUpdate(BaseModel):
    status: str = Field(..., pattern="^(DRAFT|SENT|APPROVED|REJECTED)$")
    notes: Optional[str] = None


class TreatmentBudgetResponse(BaseModel):
    id: uuid.UUID
    clinic_id: uuid.UUID
    patient_id: uuid.UUID
    dentist_id: Optional[uuid.UUID] = None
    title: str
    version: int
    subtotal: float
    discount_type: str
    discount_value: float
    discount_amount: float
    tax_rate: float
    tax_amount: float
    total_amount: float
    currency: str
    status: str
    sent_at: Optional[datetime] = None
    approved_at: Optional[datetime] = None
    notes: Optional[str] = None
    items: List[BudgetItemResponse] = []
    created_at: datetime
    updated_at: datetime

    class Config:
        from_attributes = True


class ClinicalReportResponse(BaseModel):
    report_id: uuid.UUID
    report_type: str  # "TREATMENT_PLAN_BUDGET" | "RADIOGRAPH_ANALYSIS"
    patient_id: uuid.UUID
    patient_name: str
    patient_dni: Optional[str] = None
    clinic_name: str
    clinic_address: str
    dentist_name: str
    dentist_cop: Optional[str] = None
    generated_at: datetime
    version: int
    hash_signature: str
    disclaimer: str
    budget_data: Optional[TreatmentBudgetResponse] = None
    radiograph_data: Optional[RadiographResponse] = None
    findings: List[dict] = []
    download_url: str


# ============================================================================
# CHECKPOINT 08: SCHEDULING & CLINIC CONFIG SCHEMAS (HU0030, HU0056, HU0063)
# ============================================================================

class ClinicUpdateInternal(BaseModel):
    name: Optional[str] = Field(None, min_length=2, max_length=150)
    address: Optional[str] = Field(None, min_length=5, max_length=255)
    city: Optional[str] = Field(None, max_length=100)
    district: Optional[str] = Field(None, max_length=100)
    reference: Optional[str] = None
    latitude: Optional[float] = None
    longitude: Optional[float] = None


class ClinicSchedulesUpdateRequest(BaseModel):
    schedules: List[ScheduleItem] = Field(default=[])
    special_schedules: List[SpecialScheduleItem] = Field(default=[])


class ClinicFullDetailResponse(BaseModel):
    id: uuid.UUID
    professional_id: uuid.UUID
    name: str
    address: str
    city: str
    district: str
    reference: Optional[str] = None
    latitude: float
    longitude: float
    is_active: bool
    schedules: List[ScheduleItem] = []
    special_schedules: List[SpecialScheduleItem] = []
    created_at: datetime
    updated_at: datetime

    class Config:
        from_attributes = True


class AppointmentCreate(BaseModel):
    patient_id: uuid.UUID
    patient_name: str = Field(..., min_length=2, max_length=150)
    dentist_id: Optional[uuid.UUID] = None
    appointment_date: date
    start_time: time
    end_time: time
    appointment_type: str = Field(default="EVALUACION", max_length=50)
    reason: Optional[str] = Field(None, max_length=255)
    notes: Optional[str] = None


class AppointmentReschedule(BaseModel):
    appointment_date: date
    start_time: time
    end_time: time
    notes: Optional[str] = None


class AppointmentCancel(BaseModel):
    cancellation_reason: str = Field(..., min_length=3, max_length=255)


class AppointmentStatusUpdate(BaseModel):
    status: str = Field(..., pattern="^(PROGRAMADA|CONFIRMADA|ATENDIDA|CANCELADA)$")


class AppointmentResponse(BaseModel):
    id: uuid.UUID
    clinic_id: uuid.UUID
    patient_id: uuid.UUID
    patient_name: str
    dentist_id: Optional[uuid.UUID] = None
    appointment_date: date
    start_time: time
    end_time: time
    appointment_type: str
    status: str
    reason: Optional[str] = None
    notes: Optional[str] = None
    cancellation_reason: Optional[str] = None
    created_at: datetime
    updated_at: datetime

    class Config:
        from_attributes = True


# ============================================================================
# CHECKPOINT 09: CHAT, CLINICAL ORDERS & NOTIFICATIONS (HU0028, HU0054, HU0061)
# ============================================================================

class ChatMessageCreate(BaseModel):
    content: str = Field(..., min_length=1, max_length=2000)
    sender_type: str = Field(default="DENTIST", pattern="^(DENTIST|PATIENT|SYSTEM)$")
    sender_id: uuid.UUID
    sender_name: str = Field(..., min_length=1, max_length=150)
    message_type: str = Field(default="TEXT", max_length=30)
    metadata_json: Optional[str] = None


class ChatMessageResponse(BaseModel):
    id: uuid.UUID
    thread_id: uuid.UUID
    sender_type: str
    sender_id: uuid.UUID
    sender_name: str
    message_type: str
    content: str
    metadata_json: Optional[str] = None
    is_read: bool
    read_at: Optional[datetime] = None
    created_at: datetime

    class Config:
        from_attributes = True


class ChatThreadResponse(BaseModel):
    id: uuid.UUID
    clinic_id: uuid.UUID
    patient_id: uuid.UUID
    patient_name: str
    dentist_id: Optional[uuid.UUID] = None
    last_message_text: Optional[str] = None
    last_message_at: Optional[datetime] = None
    unread_dentist_count: int
    unread_patient_count: int
    created_at: datetime
    updated_at: datetime

    class Config:
        from_attributes = True


class ClinicalOrderCreate(BaseModel):
    patient_id: uuid.UUID
    patient_name: str = Field(..., min_length=2, max_length=150)
    dentist_id: Optional[uuid.UUID] = None
    concept: str = Field(..., min_length=3, max_length=150)
    description: Optional[str] = None
    amount: float = Field(..., ge=0.0)
    currency: str = Field(default="PEN", max_length=3)
    send_to_chat: bool = True


class ClinicalOrderUpdate(BaseModel):
    amount: Optional[float] = Field(None, ge=0.0)
    concept: Optional[str] = Field(None, min_length=3, max_length=150)
    description: Optional[str] = None
    status: Optional[str] = Field(None, pattern="^(PENDIENTE|PAGADA|CANCELADA)$")


class ClinicalOrderResponse(BaseModel):
    id: uuid.UUID
    clinic_id: uuid.UUID
    patient_id: uuid.UUID
    patient_name: str
    dentist_id: Optional[uuid.UUID] = None
    thread_id: Optional[uuid.UUID] = None
    concept: str
    description: Optional[str] = None
    amount: float
    currency: str
    status: str
    order_number: str
    created_at: datetime
    updated_at: datetime

    class Config:
        from_attributes = True


class UserNotificationCreate(BaseModel):
    recipient_user_id: uuid.UUID
    recipient_role: str = Field(default="DENTIST", pattern="^(DENTIST|PATIENT)$")
    title: str = Field(..., min_length=2, max_length=150)
    message: str = Field(..., min_length=2, max_length=1000)
    notification_type: str = Field(..., max_length=50)
    resource_type: Optional[str] = None
    resource_id: Optional[str] = None


class UserNotificationResponse(BaseModel):
    id: uuid.UUID
    clinic_id: uuid.UUID
    recipient_user_id: uuid.UUID
    recipient_role: str
    title: str
    message: str
    notification_type: str
    resource_type: Optional[str] = None
    resource_id: Optional[str] = None
    is_read: bool
    read_at: Optional[datetime] = None
    created_at: datetime

    class Config:
        from_attributes = True


class NotificationsSummaryResponse(BaseModel):
    unread_count: int
    notifications: List[UserNotificationResponse]


# ============================================================================
# CHECKPOINT 10: PAYMENTS & FINANCIAL REPORTING SCHEMAS (HU0058, HU0059)
# ============================================================================

class PaymentCreateRequest(BaseModel):
    patient_id: uuid.UUID
    patient_name: Optional[str] = None
    order_id: Optional[uuid.UUID] = None
    budget_id: Optional[uuid.UUID] = None
    amount: float = Field(..., gt=0)
    currency: str = Field(default="PEN", max_length=3)
    payment_method: str = Field(..., pattern="^(YAPE|PLIN|TARJETA|TRANSFERENCIA|EFECTIVO)$")
    reference_code: Optional[str] = Field(None, max_length=100)
    notes: Optional[str] = None
    payment_date: Optional[datetime] = None


class PaymentResponse(BaseModel):
    id: uuid.UUID
    clinic_id: uuid.UUID
    patient_id: uuid.UUID
    patient_name: str
    order_id: Optional[uuid.UUID] = None
    budget_id: Optional[uuid.UUID] = None
    receipt_number: str
    amount: float
    currency: str
    payment_method: str
    reference_code: Optional[str] = None
    notes: Optional[str] = None
    status: str
    payment_date: datetime
    registered_by: Optional[uuid.UUID] = None
    created_at: datetime

    class Config:
        from_attributes = True


class PaymentReceiptResponse(BaseModel):
    receipt_number: str
    clinic_name: str
    clinic_address: str
    patient_name: str
    amount: float
    currency: str
    payment_method: str
    reference_code: Optional[str] = None
    concept: str
    payment_date: datetime
    verification_hash: str
    download_url: str


class FinancialSummaryResponse(BaseModel):
    period: str
    start_date: datetime
    end_date: datetime
    total_income: float
    pending_receivables: float
    payment_count: int
    methods_breakdown: dict
    daily_cash_flow: List[dict]
    top_treatments: List[dict]






