import uuid
from datetime import datetime
from typing import Dict, Any, Optional, List
from pydantic import BaseModel, Field, ConfigDict


class TrialActivationRequestInternal(BaseModel):
    user_id: uuid.UUID
    plan_code: str = "TRIAL"


class PlanResponse(BaseModel):
    id: uuid.UUID
    code: str
    name: str
    trial_duration_value: int
    trial_duration_unit: str
    price_cents: int
    currency: str
    features: Dict[str, Any]
    is_active: bool

    class Config:
        from_attributes = True


class SubscriptionResponse(BaseModel):
    id: uuid.UUID
    user_id: uuid.UUID
    plan_id: uuid.UUID
    clinic_id: Optional[uuid.UUID] = None
    status: str
    start_date: datetime
    end_date: datetime
    days_remaining: int
    months_remaining: int
    is_active: bool
    is_trial: bool
    is_warning: bool
    is_read_only: bool
    is_cancelled: bool = False
    plan: PlanResponse
    has_real_payment: bool = False
    is_simulated: bool = False
    is_qa_sandbox_payment: bool = False
    payment_origin: str = "TRIAL"

    class Config:
        from_attributes = True


class SubscriptionCheckoutRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")
    user_id: uuid.UUID
    plan_code: str
    customer_name: str
    customer_ruc_dni: str
    payment_method: str = "TARJETA"
    card_holder: Optional[str] = None
    card_exp_month: Optional[str] = None
    card_exp_year: Optional[str] = None
    last_four: Optional[str] = None
    brand: Optional[str] = None
    card_token: Optional[str] = None
    yape_phone: Optional[str] = None
    yape_approval_code: Optional[str] = None
    attempt_id: Optional[str] = None
    provider: Optional[str] = "MERCADOPAGO"
    payer_email: Optional[str] = None
    clinic_id: Optional[uuid.UUID] = None
    professional_id: Optional[uuid.UUID] = None


class SubscriptionCancelRequest(BaseModel):
    user_id: uuid.UUID
    reason: Optional[str] = "Cancelación voluntaria por el odontólogo"


class SubscriptionPauseRequest(BaseModel):
    user_id: uuid.UUID
    reason: Optional[str] = "Suspensión temporal solicitada"


class MercadoPagoWebhookPayload(BaseModel):
    id: Optional[Any] = None
    live_mode: Optional[bool] = False
    type: Optional[str] = None
    action: Optional[str] = None
    data: Optional[Dict[str, Any]] = None
    user_id: Optional[Any] = None
    api_version: Optional[str] = None


class SubscriptionInvoiceResponse(BaseModel):
    id: uuid.UUID
    payment_id: uuid.UUID
    user_id: uuid.UUID
    invoice_number: str
    customer_name: str
    customer_ruc_dni: str
    subtotal_cents: int
    igv_cents: int
    total_cents: int
    currency: str
    status: str
    download_url: Optional[str]
    created_at: datetime
    watermark_note: str = "COMPROBANTE INTERNO DE DEMOSTRACIÓN SIN VALIDEZ TRIBUTARIA SUNAT"

    class Config:
        from_attributes = True


class SubscriptionPaymentResponse(BaseModel):
    id: uuid.UUID
    subscription_id: uuid.UUID
    user_id: uuid.UUID
    plan_id: uuid.UUID
    amount_cents: int
    currency: str
    payment_method: str
    card_last_four: Optional[str]
    status: str
    transaction_code: str
    created_at: datetime
    invoice: Optional[SubscriptionInvoiceResponse] = None

    class Config:
        from_attributes = True


class SubscriptionCheckoutResponse(BaseModel):
    subscription: SubscriptionResponse
    payment: SubscriptionPaymentResponse
    invoice: Optional[SubscriptionInvoiceResponse] = None
    payment_origin: str = "QA_SANDBOX"
    requires_confirmation: bool = False
    status_message: Optional[str] = None
    clinic_id: Optional[uuid.UUID] = None
