import uuid
from datetime import datetime
from typing import Dict, Any, Optional, List
from pydantic import BaseModel, Field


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
    status: str
    start_date: datetime
    end_date: datetime
    days_remaining: int
    months_remaining: int
    is_active: bool
    is_trial: bool
    is_warning: bool
    is_read_only: bool
    plan: PlanResponse

    class Config:
        from_attributes = True


class SubscriptionCheckoutRequest(BaseModel):
    user_id: uuid.UUID
    plan_code: str
    customer_name: str
    customer_ruc_dni: str
    payment_method: str = "TARJETA"  # TARJETA, STRIPE_TEST, YAPE, TRANSFERENCIA
    card_number: Optional[str] = None
    card_holder: Optional[str] = None
    card_exp_month: Optional[str] = None
    card_exp_year: Optional[str] = None
    card_cvv: Optional[str] = None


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
    invoice: SubscriptionInvoiceResponse
