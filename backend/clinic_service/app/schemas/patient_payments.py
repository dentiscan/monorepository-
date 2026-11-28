import uuid
from decimal import Decimal, InvalidOperation
from datetime import datetime
from typing import Optional, List, Any, Dict, Annotated
from pydantic import BaseModel, Field, ConfigDict, model_validator, BeforeValidator, field_serializer


def validate_monetary_amount(v: Any) -> Decimal:
    """
    Validador estricto para importes monetarios (V11-A05 / V12).
    - Impide NaN, Infinity, -Infinity sin provocar excepciones no controladas HTTP 500.
    - Exige valor estrictamente positivo (gt=0).
    - Exige límite máximo compatible con NUMERIC(12,2) (<= 9,999,999,999.99).
    - Exige precisión exacta a centavos (máximo 2 decimales; rechaza milésimas como 1.001 sin redondeo implícito).
    """
    if v is None:
        raise ValueError("El importe monetario no puede ser nulo.")

    str_val = str(v).strip().lower()
    if str_val in ("nan", "inf", "-inf", "infinity", "-infinity", "+infinity", "none", ""):
        raise ValueError("Valores NaN o Infinity no están permitidos en importes monetarios.")

    # V13 (V12-M07 / MON-01): Rechazo terminante de cualquier notacion cientifica o exponencial
    if "e" in str_val:
        raise ValueError("Notacion cientifica exponencial no permitida en importes monetarios.")

    try:
        dec = Decimal(str(v).strip())
    except (InvalidOperation, Exception):
        raise ValueError(f"Formato numérico inválido para importe monetario: {v}")

    if not dec.is_finite():
        raise ValueError("El importe monetario debe ser un número finito.")

    if dec <= 0:
        raise ValueError("El importe debe ser estrictamente positivo (mayor a 0.00).")

    if dec > Decimal("9999999999.99"):
        raise ValueError("El importe excede el límite máximo permitido para NUMERIC(12,2).")

    exponent = dec.as_tuple().exponent
    if isinstance(exponent, int) and exponent < -2:
        raise ValueError(f"El importe ({v}) no puede tener más de dos posiciones decimales (milésimas no permitidas).")

    return dec


MonetaryAmount = Annotated[Decimal, BeforeValidator(validate_monetary_amount)]


class PatientPaymentMethodCreate(BaseModel):
    type: str = Field(..., pattern="^(TARJETA|CARD|YAPE)$")
    holder_name: Optional[str] = Field(None, min_length=2, max_length=150)
    brand: Optional[str] = Field(None, max_length=30)
    last_four: Optional[str] = Field(None, min_length=4, max_length=4)
    exp_month: Optional[str] = Field(None, min_length=1, max_length=2)
    exp_year: Optional[str] = Field(None, min_length=2, max_length=4)
    phone_number: Optional[str] = Field(None, min_length=9, max_length=20)
    approval_code: Optional[str] = Field(None, min_length=6, max_length=6)
    provider: str = Field(default="CULQI", max_length=30)
    provider_token: Optional[str] = Field(None, max_length=150)
    yape_subtype: Optional[str] = Field(default="DIRECT", max_length=30)
    model_config = ConfigDict(extra="forbid")
    status: str = Field(default="ACTIVE", pattern="^(ACTIVE|REVOKED|EXPIRED|LEGACY_UNVERIFIED|DEMO|PHONE_REGISTERED_UNVERIFIED|PENDING_VERIFICATION)$")
    patient_id: Optional[uuid.UUID] = None
    payer_email: Optional[str] = Field(None, max_length=150)


class PatientPaymentMethodUpdate(BaseModel):
    holder_name: Optional[str] = Field(None, min_length=2, max_length=150)
    exp_month: Optional[str] = Field(None, min_length=1, max_length=2)
    exp_year: Optional[str] = Field(None, min_length=2, max_length=4)
    phone_number: Optional[str] = Field(None, min_length=9, max_length=20)
    approval_code: Optional[str] = Field(None, min_length=6, max_length=6)


class PatientPaymentMethodResponse(BaseModel):
    id: str
    type: str  # TARJETA, YAPE
    brand: Optional[str] = None
    last_four: Optional[str] = None
    holder: Optional[str] = None
    exp_month: Optional[str] = None
    exp_year: Optional[str] = None
    phone_number: Optional[str] = None
    subtype: Optional[str] = None
    status: str
    created_at: Optional[str] = None


class PatientPaymentMethodsListResponse(BaseModel):
    methods: List[PatientPaymentMethodResponse]
    is_blocked: bool
    block_reason: Optional[str] = None
    has_card: bool
    has_yape: bool
    can_add_more: bool


class InstallmentCreate(BaseModel):
    model_config = ConfigDict(extra="forbid")
    installment_number: int = Field(..., ge=1)
    amount: MonetaryAmount
    due_date: datetime
    status: Optional[str] = Field(default="PENDING", pattern="^PENDING$")


class InstallmentPlanCreate(BaseModel):
    model_config = ConfigDict(extra="forbid")
    clinic_id: uuid.UUID
    budget_id: uuid.UUID
    total_amount: MonetaryAmount
    number_of_installments: int = Field(..., ge=1)
    payment_method_id: Optional[uuid.UUID] = None
    authorization_id: Optional[uuid.UUID] = None
    charge_mode: str = Field(default="MANUAL", pattern="^(AUTO_DEBIT|MANUAL)$")
    currency: Optional[str] = Field(default="PEN", pattern="^PEN$")
    budget_version: int = Field(..., ge=1, description="Version obligatoria del presupuesto")
    notes: Optional[str] = None
    installments: List[InstallmentCreate]

    @model_validator(mode="after")
    def validate_plan_consistency(self):
        # V13 (V12-A03 / DB-01): AUTO_DEBIT exige incondicionalmente payment_method_id y authorization_id
        if self.charge_mode == "AUTO_DEBIT":
            if not self.payment_method_id:
                raise ValueError("La modalidad AUTO_DEBIT requiere obligatoriamente 'payment_method_id'.")
            if not self.authorization_id:
                raise ValueError("La modalidad AUTO_DEBIT requiere obligatoriamente 'authorization_id'.")
        # V11 (V10-C02): Validar correspondencia exacta entre cantidad de cuotas e installments
        if len(self.installments) != self.number_of_installments:
            raise ValueError(
                f"number_of_installments ({self.number_of_installments}) no coincide con la cantidad de cuotas enviadas ({len(self.installments)})."
            )
        # V11 (V10-C02): Validar numeración consecutiva estricta
        expected_numbers = list(range(1, self.number_of_installments + 1))
        actual_numbers = [i.installment_number for i in self.installments]
        if actual_numbers != expected_numbers:
            raise ValueError(
                f"Los números de cuota deben ser consecutivos desde 1 hasta {self.number_of_installments} sin saltos ni duplicados."
            )
        # V12 (V11-A05): Suma exacta en Decimal al céntimo
        sum_cuotas = sum(i.amount for i in self.installments)
        if sum_cuotas != self.total_amount:
            raise ValueError(
                f"La suma de las cuotas (S/ {sum_cuotas:.2f}) no coincide exactamente con el monto total (S/ {self.total_amount:.2f})."
            )
        return self


class InstallmentResponse(BaseModel):
    id: uuid.UUID
    installment_number: int
    amount: Decimal
    due_date: datetime
    paid_amount: Decimal
    pending_balance: Decimal
    status: str
    paid_at: Optional[datetime] = None

    @field_serializer("amount", "paid_amount", "pending_balance")
    def serialize_decimal_to_float(self, v: Decimal, _info) -> float:
        return float(v)


class InstallmentPlanResponse(BaseModel):
    id: uuid.UUID
    clinic_id: uuid.UUID
    patient_id: uuid.UUID
    budget_id: uuid.UUID
    total_amount: Decimal
    number_of_installments: int
    status: str
    pending_balance: Decimal
    notes: Optional[str] = None
    charge_mode: str = "MANUAL"
    payment_method_id: Optional[uuid.UUID] = None
    authorization_id: Optional[uuid.UUID] = None
    currency: str = "PEN"
    budget_version: int = 1
    installments: List[InstallmentResponse]

    @field_serializer("total_amount", "pending_balance")
    def serialize_decimal_to_float(self, v: Decimal, _info) -> float:
        return float(v)


class PayInstallmentRequest(BaseModel):
    # V11 (V10-A05): Retirar 'provider' del esquema público con extra='forbid'
    model_config = ConfigDict(extra="forbid")
    amount: Optional[MonetaryAmount] = None
    payment_method_id: Optional[uuid.UUID] = None
    notes: Optional[str] = None
    attempt_id: Optional[str] = None
    yape_phone: Optional[str] = None
    yape_otp: Optional[str] = None
    card_token: Optional[str] = None
    payer_email: Optional[str] = Field(None, max_length=150)
    # V14 (CASH-14-02): Desacoplamiento explícito de caja manual en clínica
    manual_cash_payment: Optional[bool] = False
    cash_receipt_reason: Optional[str] = None


class CulqiWebhookPayload(BaseModel):
    object: str
    id: str
    type: str
    data: dict


class MercadoPagoWebhookPayload(BaseModel):
    id: Optional[Any] = None
    live_mode: Optional[bool] = False
    type: Optional[str] = None
    date_created: Optional[str] = None
    application_id: Optional[Any] = None
    user_id: Optional[Any] = None
    version: Optional[Any] = None
    api_version: Optional[str] = None
    action: Optional[str] = None
    data: Optional[dict] = None


class MerchantAuthorizationCreate(BaseModel):
    model_config = ConfigDict(extra="forbid")
    payment_method_id: uuid.UUID
    clinic_id: uuid.UUID
    merchant_id: Optional[str] = None
    provider_subaccount_id: Optional[str] = None
    provider_authorization_ref: Optional[str] = None
    consent_given: bool = Field(..., description="Consentimiento informado y expreso otorgado por el paciente")
    terms_version: str = Field(default="v1.2-2026", max_length=50)
    terms_hash: Optional[str] = Field(None, max_length=64, description="SHA-256 del texto de terminos aceptados")
    channel: Optional[str] = Field(default="MOBILE_APP", max_length=50)
    actor_id: Optional[uuid.UUID] = None

    @model_validator(mode="after")
    def validate_terms_integrity(self):
        from app.core.terms_catalog import validate_terms_consent
        if self.terms_version:
            try:
                official_hash = validate_terms_consent(self.terms_version, self.terms_hash)
                self.terms_hash = official_hash
            except ValueError as e:
                raise ValueError(str(e))
        return self