import uuid
from datetime import datetime, time, date
from typing import List, Optional, Any, Union, Dict
from pydantic import BaseModel, Field, model_validator


class ScheduleItem(BaseModel):
    day_of_week: int = Field(..., ge=1, le=7)
    interval_index: int = Field(1, ge=1, le=5)
    opening_time: Optional[time] = None
    closing_time: Optional[time] = None
    is_closed: bool = False

    class Config:
        from_attributes = True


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

    class Config:
        from_attributes = True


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
    patient_name: Optional[str] = None
    operation_id: Optional[uuid.UUID] = None
    is_unlimited: bool = False


class RollbackInvitationRequest(BaseModel):
    code: str = Field(..., min_length=3)
    operation_id: uuid.UUID = Field(..., description="Identificador único del canje a compensar")
    patient_id: uuid.UUID = Field(..., description="Identificador del paciente que solicitó el canje")
    clinic_id: Optional[uuid.UUID] = None
    reason: Optional[str] = None


class RedeemInvitationResponse(BaseModel):
    status: str = "success"
    message: str
    clinic_id: uuid.UUID
    clinic_name: str
    code_type: str
    used_count: int
    max_uses: int
    operation_id: Optional[uuid.UUID] = None


class ValidateInvitationResponse(BaseModel):
    status: str = "valid"
    is_valid: bool = True
    message: str = "Invitación válida"
    code: str
    code_type: str
    clinic_id: uuid.UUID
    clinic_name: str
    clinic_address: Optional[str] = None
    clinic_city: Optional[str] = None
    patient_name: Optional[str] = None
    expires_at: Optional[datetime] = None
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


class ClinicalEventUpdate(BaseModel):
    title: Optional[str] = None
    description: Optional[str] = None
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


class UpdateRadiographStatusRequest(BaseModel):
    ai_status: str


class ClinicProcedureCreate(BaseModel):
    name: str = Field(..., min_length=2, max_length=150)
    category: str = Field(default="GENERAL", max_length=50)
    price: float = Field(..., ge=0.0)
    currency: str = Field(default="PEN", max_length=3)
    estimated_duration_minutes: Optional[int] = Field(default=45, ge=5, le=480)
    duration_value: Optional[int] = Field(default=None, ge=1)
    duration_unit: Optional[str] = Field(default="minutos", max_length=20)
    description: Optional[str] = None


class ClinicProcedureUpdate(BaseModel):
    name: Optional[str] = Field(None, min_length=2, max_length=150)
    category: Optional[str] = Field(None, max_length=50)
    price: Optional[float] = Field(None, ge=0.0)
    estimated_duration_minutes: Optional[int] = Field(None, ge=5, le=480)
    duration_value: Optional[int] = Field(None, ge=1)
    duration_unit: Optional[str] = Field(None, max_length=20)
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
    duration_value: Optional[int] = None
    duration_unit: Optional[str] = "minutos"
    description: Optional[str] = None
    is_active: bool
    created_at: datetime
    updated_at: datetime

    class Config:
        from_attributes = True

    @model_validator(mode="before")
    @classmethod
    def populate_duration_fields(cls, data: Any) -> Any:
        if hasattr(data, "duration_value"):
            dur_val = getattr(data, "duration_value", None)
            dur_mins = getattr(data, "estimated_duration_minutes", 45)
            dur_unit = getattr(data, "duration_unit", None)
            if dur_val is None:
                try:
                    setattr(data, "duration_value", dur_mins)
                except Exception:
                    pass
            if not dur_unit:
                try:
                    setattr(data, "duration_unit", "minutos")
                except Exception:
                    pass
        elif isinstance(data, dict):
            if data.get("duration_value") is None and data.get("estimated_duration_minutes") is not None:
                data["duration_value"] = data["estimated_duration_minutes"]
            if not data.get("duration_unit"):
                data["duration_unit"] = "minutos"
        return data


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
    treatment_duration_value: Optional[int] = Field(None, ge=1)
    treatment_duration_unit: Optional[str] = Field(None, max_length=20)
    dentist_id: Optional[uuid.UUID] = None
    plan_id: Optional[uuid.UUID] = None
    parent_budget_id: Optional[uuid.UUID] = None
    radiograph_id: Optional[uuid.UUID] = None
    analysis_id: Optional[str] = None
    metadata_json: Optional[str] = None


class TreatmentBudgetUpdate(BaseModel):
    title: Optional[str] = Field(None, max_length=150)
    items: Optional[List[BudgetItemCreate]] = None
    discount_type: Optional[str] = Field(None, pattern="^(NONE|PERCENTAGE|FIXED)$")
    discount_value: Optional[float] = Field(None, ge=0.0)
    tax_rate: Optional[float] = Field(None, ge=0.0, le=1.0)
    notes: Optional[str] = None
    treatment_duration_value: Optional[int] = Field(None, ge=1)
    treatment_duration_unit: Optional[str] = Field(None, max_length=20)
    metadata_json: Optional[str] = None
    radiograph_id: Optional[uuid.UUID] = None
    analysis_id: Optional[str] = None


class TreatmentBudgetStatusUpdate(BaseModel):
    status: str = Field(..., pattern="^(DRAFT|SENT|APPROVED|REJECTED|SUPERSEDED)$")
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
    treatment_duration_value: Optional[int] = None
    treatment_duration_unit: Optional[str] = None
    plan_id: Optional[uuid.UUID] = None
    parent_budget_id: Optional[uuid.UUID] = None
    radiograph_id: Optional[uuid.UUID] = None
    analysis_id: Optional[str] = None
    is_current: bool = True
    superseded_at: Optional[datetime] = None
    superseded_by_id: Optional[uuid.UUID] = None
    metadata_json: Optional[str] = None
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
    cancelled_by_role: Optional[str] = "DENTIST"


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
    clinical_tag: Optional[str] = None
    clinical_tag_type: Optional[str] = None
    status_tag: Optional[str] = None
    procedure_names: Optional[List[str]] = None
    appointment_category: Optional[str] = None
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
    metadata_json: Optional[Union[Dict[str, Any], str]] = None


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


class PayAndScheduleOrderRequest(BaseModel):
    patient_id: uuid.UUID
    appointment_date: date
    start_time: time
    end_time: time
    payment_method: str = "YAPE"
    reference_code: Optional[str] = None
    notes: Optional[str] = None


class PayAndScheduleOrderResponse(BaseModel):
    success: bool
    order_id: uuid.UUID
    order_number: str
    appointment_id: uuid.UUID
    appointment_date: date
    start_time: str
    end_time: str
    amount: float
    currency: str
    payment_id: uuid.UUID
    receipt_number: str
    status: str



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
    order_number: Optional[str] = None
    concept: Optional[str] = None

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
    patient_id: Optional[uuid.UUID] = None
    order_id: Optional[uuid.UUID] = None
    order_number: Optional[str] = None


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


class FinancialOperationItem(BaseModel):
    id: str
    operation_type: str  # 'INSTALLMENT_PLAN' | 'TREATMENT' | 'CLINICAL_ORDER'
    patient_id: str
    patient_name: str
    patient_phone: Optional[str] = None
    concept: str
    total_amount: float
    paid_amount: float
    pending_amount: float
    payment_method: str
    status: str  # 'SOLICITADO' | 'EN_PROCESO' | 'PAGADO' | 'CANCELADO'
    installment_progress: Optional[str] = None  # ej. "2/3"
    paid_installments: Optional[int] = None
    total_installments: Optional[int] = None
    has_overdue: bool = False
    date: datetime
    reference_code: Optional[str] = None
    can_cancel: bool = False
    can_restore: bool = False
    budget_id: Optional[str] = None
    plan_id: Optional[str] = None
    order_id: Optional[str] = None


class FinancialOperationsSummary(BaseModel):
    ingresos_hoy: float
    por_cobrar: float
    period_income: float
    period_label: str
    filtered_patient_id: Optional[str] = None
    filtered_patient_name: Optional[str] = None


class FinancialOperationsResponse(BaseModel):
    summary: FinancialOperationsSummary
    operations: List[FinancialOperationItem]


class PatientTreatmentPlanSummary(BaseModel):
    id: str
    title: str
    version: int
    total_amount: float
    status: str
    is_current: bool
    created_at: datetime


class PatientInstallmentScheduleItem(BaseModel):
    id: str
    installment_number: int
    total_installments: int
    amount: float
    due_date: datetime
    status: str  # 'PAGADA' | 'SOLICITADA' | 'PENDIENTE' | 'VENCIDA'
    paid_at: Optional[datetime] = None
    payment_method: str
    is_overdue: bool = False
    can_remind: bool = False


class PatientInstallmentPlanDetail(BaseModel):
    id: str
    budget_id: Optional[str] = None
    plan_title: str
    total_amount: float
    pending_balance: float
    number_of_installments: int
    status: str
    schedule: List[PatientInstallmentScheduleItem]


class PatientOrderSummary(BaseModel):
    id: str
    order_number: Optional[str] = None
    concept: str
    amount: float
    status: str  # 'PAGADA' | 'PENDIENTE' | 'CANCELADA'
    payment_method: Optional[str] = None
    receipt_number: Optional[str] = None
    created_at: datetime
    can_remind: bool = False


class PatientFinancialProfileResponse(BaseModel):
    patient_id: str
    patient_name: str
    case_number: str
    total_paid: float
    pending_debt: float
    treatment_plans: List[PatientTreatmentPlanSummary]
    installment_plans: List[PatientInstallmentPlanDetail]
    clinical_orders: List[PatientOrderSummary]
    transactions: List[PaymentResponse]


class CancelOperationRequest(BaseModel):
    operation_type: str  # 'INSTALLMENT_PLAN' | 'TREATMENT' | 'CLINICAL_ORDER'
    reason: Optional[str] = None


class RemindPaymentRequest(BaseModel):
    patient_id: str
    item_type: str  # 'INSTALLMENT' | 'CLINICAL_ORDER'
    item_id: str
    amount: float
    concept: str


class RadiographAnalysisRunCreateInternal(BaseModel):
    analysis_run_id: Optional[str] = None
    clinic_id: uuid.UUID
    patient_id: uuid.UUID
    dentist_id: Optional[uuid.UUID] = None
    legacy_analysis_id: str
    idempotency_key: Optional[str] = None
    contract_version: str = "2.0.0"
    aggregate_status: str = "PARTIAL"
    severity_status: str = "BLOCKED_PROVENANCE"
    reference_raster_sha256: str
    image_width: int
    image_height: int
    active_models_count: int = 0
    summary_json: Dict[str, Any] = {}
    payload_json: Dict[str, Any] = {}
    model_runs: List[Dict[str, Any]] = []
    roi_provenance: List[Dict[str, Any]] = []


class RadiographProfessionalReviewCreateInternal(BaseModel):
    analysis_run_id: Optional[uuid.UUID] = None
    clinic_id: uuid.UUID
    patient_id: uuid.UUID
    dentist_id: uuid.UUID
    status: str = "VALIDATED_BY_DENTIST"
    reviewed_findings: List[Dict[str, Any]] = []
    manual_findings: List[Dict[str, Any]] = []
    additional_treatments: List[Dict[str, Any]] = []
    general_notes: Optional[str] = None







