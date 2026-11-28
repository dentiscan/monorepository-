"""
Módulo de Métodos de Pago del Paciente (Gateway API)
Conecta con Clinic Service para persistencia relacional en PostgreSQL (Alembic 0011).
Mantiene el contrato REST consumido por la aplicación Flutter (P-030, P-025, P-026, P-031).
"""

import os
import re
import uuid
from datetime import datetime, timezone
from typing import Optional, List, Dict, Any, Tuple
import httpx
from fastapi import APIRouter, Depends, HTTPException, status, Header, Response, Request
from decimal import Decimal, InvalidOperation
from typing import Annotated
from pydantic import BaseModel, Field, ConfigDict, BeforeValidator

def validate_monetary_amount(v: Any) -> Decimal:
    if v is None:
        raise ValueError("El importe monetario no puede ser nulo.")
    str_val = str(v).strip().lower()
    if str_val in ("nan", "inf", "-inf", "infinity", "-infinity", "+infinity", "none", ""):
        raise ValueError("Valores NaN o Infinity no estan permitidos en importes monetarios.")
    # V13 (V12-M07 / MON-01): Rechazo terminante de cualquier notacion cientifica o exponencial
    if "e" in str_val:
        raise ValueError("Notacion cientifica exponencial no permitida en importes monetarios.")
    try:
        dec = Decimal(str(v).strip())
    except (InvalidOperation, Exception):
        raise ValueError(f"Formato numerico invalido para importe monetario: {v}")
    if not dec.is_finite():
        raise ValueError("El importe monetario debe ser un numero finito.")
    if dec <= 0:
        raise ValueError("El importe debe ser estrictamente positivo (mayor a 0.00).")
    if dec > Decimal("9999999999.99"):
        raise ValueError("El importe excede el limite maximo permitido para NUMERIC(12,2).")
    exponent = dec.as_tuple().exponent
    if isinstance(exponent, int) and exponent < -2:
        raise ValueError(f"El importe ({v}) no puede tener mas de dos posiciones decimales (milesimas no permitidas).")
    return dec

MonetaryAmount = Annotated[Decimal, BeforeValidator(validate_monetary_amount)]
from pydantic import BaseModel, Field, ConfigDict
from app.core.config import settings
from app.core.security import verify_bearer_token

router = APIRouter(prefix="/api/v1/patient", tags=["Patient Payment Methods"])


# ============================================================================
# SCHEMAS
# ============================================================================

class AddCardRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")
    type: str = Field(default="TARJETA")
    card_token: str = Field(..., min_length=5, max_length=150)
    card_holder: str = Field(..., min_length=3, max_length=150)
    brand: str = Field(..., min_length=2, max_length=30)
    last_four: str = Field(..., min_length=4, max_length=4)
    card_exp_month: str = Field(..., min_length=1, max_length=2)
    card_exp_year: str = Field(..., min_length=2, max_length=4)


class LinkYapeRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")
    type: str = Field(default="YAPE")
    phone_number: str = Field(..., min_length=9, max_length=20)
    approval_code: Optional[str] = Field(None, min_length=6, max_length=10)


class UpdatePaymentMethodRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")
    card_holder: Optional[str] = None
    card_exp_month: Optional[str] = None
    card_exp_year: Optional[str] = None
    phone_number: Optional[str] = None


class UnifiedPaymentMethodPayload(BaseModel):
    model_config = ConfigDict(extra="forbid")
    type: str = Field(..., pattern="^(TARJETA|CARD|YAPE)$")
    token_id: Optional[str] = None
    card_token: Optional[str] = None
    provider: Optional[str] = Field(None, max_length=30)
    payer_email: Optional[str] = Field(None, max_length=150)
    token: Optional[str] = None
    card_holder: Optional[str] = None
    brand: Optional[str] = None
    last_four: Optional[str] = None
    card_exp_month: Optional[str] = None
    card_exp_year: Optional[str] = None
    phone_number: Optional[str] = None
    approval_code: Optional[str] = None


class GatewayPayInstallmentRequest(BaseModel):
    # V11 (V10-A05): Retirar 'provider' del esquema público con extra='forbid'
    model_config = ConfigDict(extra="forbid")
    amount: Optional[MonetaryAmount] = None
    payment_method_id: Optional[str] = None
    notes: Optional[str] = None
    attempt_id: Optional[str] = None
    yape_phone: Optional[str] = None
    yape_otp: Optional[str] = None
    card_token: Optional[str] = None
    payer_email: Optional[str] = Field(None, max_length=150)
    manual_cash_payment: Optional[bool] = False
    cash_receipt_reason: Optional[str] = None
    attempt_id: Optional[str] = Field(None, pattern=r"^[a-zA-Z0-9_\-]{6,64}$")
    card_token: Optional[str] = None
    payer_email: Optional[str] = Field(None, max_length=150)


class GatewayMerchantAuthorizationRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")
    payment_method_id: str
    clinic_id: str
    consent_given: bool = Field(..., description="Consentimiento informado y expreso otorgado por el paciente")
    terms_version: Optional[str] = Field(default="v1.0", max_length=50)
    terms_hash: Optional[str] = Field(None, max_length=64)
    channel: Optional[str] = Field(default="MOBILE_APP", max_length=50)


# ============================================================================
# VALIDATORS
# ============================================================================

def _to_uuid(val: Any) -> uuid.UUID:
    """Convierte deterministamente identificadores a formato UUID."""
    try:
        return uuid.UUID(str(val))
    except (ValueError, AttributeError):
        return uuid.uuid5(uuid.NAMESPACE_DNS, str(val))


def _validate_luhn(card_number_clean: str) -> bool:
    """Verifica el algoritmo de Luhn para números de tarjeta bancaria."""
    if not card_number_clean.isdigit() or len(card_number_clean) < 13 or len(card_number_clean) > 19:
        return False
    digits = [int(c) for c in card_number_clean]
    checksum = 0
    reverse_digits = digits[::-1]
    for i, digit in enumerate(reverse_digits):
        if i % 2 == 1:
            doubled = digit * 2
            checksum += doubled - 9 if doubled > 9 else doubled
        else:
            checksum += digit
    return checksum % 10 == 0


def _detect_card_brand(card_number_clean: str) -> str:
    if card_number_clean.startswith("4"):
        return "Visa"
    elif card_number_clean.startswith(("51", "52", "53", "54", "55")) or (
        len(card_number_clean) >= 4 and 2221 <= int(card_number_clean[:4]) <= 2720
    ):
        return "Mastercard"
    elif card_number_clean.startswith(("34", "37")):
        return "American Express"
    elif card_number_clean.startswith(("36", "38")):
        return "Diners Club"
    return "Visa"


def _validate_expiry(month_str: str, year_str: str) -> None:
    try:
        month = int(month_str)
        if month < 1 or month > 12:
            raise ValueError()
    except Exception:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Mes de expiración inválido. Debe ser un valor entre 01 y 12."
        )

    try:
        year = int(year_str)
        if year < 100:
            year += 2000
    except Exception:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Año de expiración inválido."
        )

    now = datetime.now()
    current_year = now.year
    current_month = now.month

    if year < current_year or (year == current_year and month < current_month):
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="La tarjeta se encuentra vencida."
        )


def _validate_holder_name(holder: str) -> str:
    cleaned = holder.strip()
    if len(cleaned) < 3:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="El nombre del titular debe contener al menos 3 caracteres."
        )
    if not re.match(r"^[A-Za-zÁÉÍÓÚáéíóúñÑüÜ\s\.\-]+$", cleaned):
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="El nombre del titular contiene caracteres inválidos."
        )
    return cleaned.upper()


def _validate_yape_phone(phone: str) -> str:
    digits = re.sub(r"\D", "", phone)
    if digits.startswith("51") and len(digits) == 11:
        digits = digits[2:]
    if len(digits) != 9 or not digits.startswith("9"):
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="El número de celular para Yape debe tener 9 dígitos y comenzar con 9."
        )
    return f"{digits[:3]} {digits[3:6]} {digits[6:]}"


def _validate_yape_code(code: Optional[str]) -> Optional[str]:
    if not code:
        return None
    clean = code.strip()
    if len(clean) != 6 or not clean.isdigit():
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="El código de aprobación de Yape debe contener exactamente 6 dígitos numéricos."
        )
    return clean


# ============================================================================
# ENDPOINTS (Delegated to Clinic Service / PostgreSQL)
# ============================================================================

@router.get("/payment-methods")
def get_patient_payment_methods(
    token_payload: dict = Depends(verify_bearer_token)
):
    """
    Consulta relacional de métodos de pago del paciente y estado de bloqueo por cuotas.
    Delega a Clinic Service en PostgreSQL como fuente de verdad.
    """
    raw_user_id = token_payload.get("sub")
    if not raw_user_id:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Token inválido.")
    user_uuid = _to_uuid(raw_user_id)

    headers = {
        "X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET,
        "X-Patient-Id": str(user_uuid),
        "X-User-Email": str(token_payload.get("email") or ""),
    }

    try:
        with httpx.Client(timeout=10.0) as client:
            resp = client.get(
                f"{settings.CLINIC_SERVICE_URL}/internal/patients/{user_uuid}/payment-methods",
                headers=headers,
            )
            if resp.status_code == 200:
                return resp.json()
            detail = resp.json().get("detail", "Error al consultar métodos de pago.")
            raise HTTPException(status_code=resp.status_code, detail=detail)
    except httpx.RequestError as exc:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail=f"Servicio financiero no disponible temporalmente: {str(exc)}",
        )


@router.post("/payment-methods", status_code=status.HTTP_201_CREATED)
def add_patient_payment_method(
    payload: UnifiedPaymentMethodPayload,
    token_payload: dict = Depends(verify_bearer_token)
):
    """
    Registra un nuevo método de pago (TARJETA o YAPE).
    Aplica validaciones estrictas y delega persistencia atómica a Clinic Service.
    """
    raw_user_id = token_payload.get("sub")
    if not raw_user_id:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Token inválido.")
    user_uuid = _to_uuid(raw_user_id)

    method_type = payload.type.upper()
    backend_payload = {"type": method_type}

    if method_type in ("TARJETA", "CARD"):
        token = payload.card_token or payload.token_id or payload.token
        last_four = (payload.last_four or "").strip()
        brand = payload.brand or ""

        if not token:
            raise HTTPException(
                status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
                detail="Se requiere el token seguro generado por la pasarela (token_id / card_token). Cero ingestión de PAN/CVV.",
            )

        if not last_four or len(last_four) != 4 or not last_four.isdigit():
            raise HTTPException(
                status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
                detail="Se requiere los 4 últimos dígitos reales de la tarjeta (last_four). Prohibidos valores inventados.",
            )
        if not brand or len(brand) < 2:
            raise HTTPException(
                status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
                detail="Se requiere la marca de la tarjeta (brand) confirmada por la tokenización.",
            )

        holder = _validate_holder_name(payload.card_holder or "")
        exp_m = f"{int(payload.card_exp_month or 0):02d}"
        exp_y = str(payload.card_exp_year or "")
        _validate_expiry(exp_m, exp_y)

        # V8 (V7-A06): Rechazar identificadores cliente:tarjeta preformateados en el registro
        if ":" in token:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Formato de token no permitido. No se permiten identificadores cliente:tarjeta en el registro público.",
            )

        # Selección estricta del proveedor en servidor (el cliente no puede forzarlo)
        provider = "CULQI" if token.startswith(("tkn_", "tok_", "crd_")) else "MERCADOPAGO"
        is_demo = token.startswith("demo_")
        target_status = "DEMO" if is_demo else "PENDING_VERIFICATION"

        backend_payload.update({
            "holder_name": holder,
            "brand": brand,
            "last_four": last_four,
            "exp_month": exp_m,
            "exp_year": exp_y,
            "provider": provider,
            "provider_token": token,
            "status": target_status,
        })

    elif method_type == "YAPE":
        if not payload.phone_number:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="El número de celular es obligatorio para vincular Yape.",
            )
        phone_formatted = _validate_yape_phone(payload.phone_number)
        _validate_yape_code(payload.approval_code)

        clean_p = phone_formatted.replace(" ", "").replace("+51", "")
        is_verified = bool(payload.approval_code and len(str(payload.approval_code).strip()) == 6)
        backend_payload.update({
            "phone_number": phone_formatted,
            "yape_subtype": "OTP_DINAMICO",
            "provider": "MERCADOPAGO",
            "provider_token": f"ype_qa_{clean_p[-9:]}" if is_verified else None,
            "approval_code": payload.approval_code,
            "status": "ACTIVE" if is_verified else "PHONE_REGISTERED_UNVERIFIED",
        })
    else:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Tipo de método no soportado. Debe ser TARJETA o YAPE."
        )

    headers = {
        "X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET,
        "X-Patient-Id": str(user_uuid),
        "X-User-Email": str(token_payload.get("email") or ""),
    }

    try:
        with httpx.Client(timeout=10.0) as client:
            resp = client.post(
                f"{settings.CLINIC_SERVICE_URL}/internal/patients/{user_uuid}/payment-methods",
                headers=headers,
                json=backend_payload,
            )
            if resp.status_code == 201:
                return resp.json()
            detail = resp.json().get("detail", "Error al registrar método de pago.")
            raise HTTPException(status_code=resp.status_code, detail=detail)
    except httpx.RequestError as exc:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail=f"Servicio financiero no disponible: {str(exc)}",
        )


@router.put("/payment-methods/{method_id}")
def update_patient_payment_method(
    method_id: str,
    payload: UpdatePaymentMethodRequest,
    token_payload: dict = Depends(verify_bearer_token)
):
    """
    Edita los datos permitidos de un método de pago existente en PostgreSQL.
    Bloquea si existe un tratamiento con cuotas pendientes en el backend.
    """
    raw_user_id = token_payload.get("sub")
    if not raw_user_id:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Token inválido.")
    user_uuid = _to_uuid(raw_user_id)
    method_uuid = _to_uuid(method_id)

    backend_payload = {}
    if payload.card_holder:
        backend_payload["holder_name"] = _validate_holder_name(payload.card_holder)
    if payload.card_exp_month and payload.card_exp_year:
        _validate_expiry(payload.card_exp_month, payload.card_exp_year)
        backend_payload["exp_month"] = f"{int(payload.card_exp_month):02d}"
        backend_payload["exp_year"] = str(int(payload.card_exp_year) if int(payload.card_exp_year) >= 100 else 2000 + int(payload.card_exp_year))
    if payload.phone_number:
        backend_payload["phone_number"] = _validate_yape_phone(payload.phone_number)

    headers = {
        "X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET,
        "X-Patient-Id": str(user_uuid),
        "X-User-Email": str(token_payload.get("email") or ""),
    }

    try:
        with httpx.Client(timeout=10.0) as client:
            resp = client.put(
                f"{settings.CLINIC_SERVICE_URL}/internal/patients/{user_uuid}/payment-methods/{method_uuid}",
                headers=headers,
                json=backend_payload,
            )
            if resp.status_code == 200:
                return resp.json()
            detail = resp.json().get("detail", "Error al actualizar método de pago.")
            raise HTTPException(status_code=resp.status_code, detail=detail)
    except httpx.RequestError as exc:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail=f"Servicio financiero no disponible: {str(exc)}",
        )


@router.delete("/payment-methods/{method_id}")
def delete_patient_payment_method(
    method_id: str,
    token_payload: dict = Depends(verify_bearer_token)
):
    """
    Revocación suave de método de pago en PostgreSQL conservando auditoría.
    Bloquea si existen cuotas activas evaluadas por Clinic Service.
    """
    raw_user_id = token_payload.get("sub")
    if not raw_user_id:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Token inválido.")
    user_uuid = _to_uuid(raw_user_id)
    method_uuid = _to_uuid(method_id)

    headers = {
        "X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET,
        "X-Patient-Id": str(user_uuid),
        "X-User-Email": str(token_payload.get("email") or ""),
    }

    try:
        with httpx.Client(timeout=10.0) as client:
            resp = client.delete(
                f"{settings.CLINIC_SERVICE_URL}/internal/patients/{user_uuid}/payment-methods/{method_uuid}",
                headers=headers,
            )
            if resp.status_code == 200:
                return {
                    "message": "Método de pago eliminado correctamente",
                    "id": method_id,
                }
            detail = resp.json().get("detail", "Error al eliminar método de pago.")
            raise HTTPException(status_code=resp.status_code, detail=detail)
    except httpx.RequestError as exc:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail=f"Servicio financiero no disponible: {str(exc)}",
        )


@router.post("/installments/{installment_id}/pay")
def pay_patient_installment(
    installment_id: str,
    payload: GatewayPayInstallmentRequest,
    response: Response,
    token_payload: dict = Depends(verify_bearer_token),
):
    """
    Procesa el pago de una cuota de tratamiento a través del Gateway.
    Delega de forma segura a Clinic Service validando estrictamente la identidad del actor.
    """
    raw_user_id = token_payload.get("sub")
    if not raw_user_id:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Token inválido.")

    actor_uuid = _to_uuid(raw_user_id)
    role = (token_payload.get("role") or "PATIENT").upper()

    headers = {
        "X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET,
    }
    if role in ("DENTIST", "CLINIC_ADMIN", "RECEPTIONIST", "STAFF"):
        # V16-AV15-A01: Personal de clínica verificado en JWT. No enviar X-User-Email
        # para evitar confundir el correo del empleado con el pagador paciente.
        headers["X-Staff-User-Id"] = str(actor_uuid)
        headers["X-Staff-Role"] = role.lower()
        headers["X-Staff-Email"] = str(token_payload.get("email") or "")
        clinic_id = token_payload.get("clinic_id") or token_payload.get("clinicId")
        if clinic_id:
            headers["X-Staff-Clinic-Id"] = str(clinic_id)
    else:
        # Paciente titular: su correo sí corresponde al titular del pago
        headers["X-Patient-Id"] = str(actor_uuid)
        headers["X-User-Email"] = str(token_payload.get("email") or "")

    body = payload.model_dump(exclude_none=True)
    if "amount" in body and isinstance(body["amount"], Decimal):
        body["amount"] = str(body["amount"])

    try:
        with httpx.Client(timeout=20.0) as client:
            resp = client.post(
                f"{settings.CLINIC_SERVICE_URL}/internal/patients/installments/{installment_id}/pay",
                headers=headers,
                json=body,
            )
            response.status_code = resp.status_code
            if resp.status_code in (200, 201, 202):
                return resp.json()
            try:
                detail = resp.json().get("detail", "Error al procesar pago de cuota.")
            except Exception:
                detail = resp.text or "Error al procesar pago de cuota."
            raise HTTPException(status_code=resp.status_code, detail=detail)
    except httpx.RequestError as exc:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail=f"Servicio financiero no disponible: {str(exc)}",
        )

@router.post("/merchant-authorizations", status_code=status.HTTP_201_CREATED)
def create_patient_merchant_authorization(
    payload: GatewayMerchantAuthorizationRequest,
    response: Response,
    token_payload: dict = Depends(verify_bearer_token),
):
    """
    Permite al paciente titular autenticado otorgar consentimiento para mandatos de débito comercial (V11 / V10-C03).
    """
    raw_user_id = token_payload.get("sub")
    if not raw_user_id:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Token inválido.")
    role = (token_payload.get("role") or "PATIENT").upper()
    if role != "PATIENT":
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Solo el paciente titular puede otorgar consentimiento para mandatos de débito comercial.",
        )
    actor_uuid = _to_uuid(raw_user_id)
    headers = {
        "X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET,
        "X-User-Email": str(token_payload.get("email") or ""),
        "X-Patient-Id": str(actor_uuid),
    }
    body = {
        "payment_method_id": str(_to_uuid(payload.payment_method_id)),
        "clinic_id": str(_to_uuid(payload.clinic_id)),
        "consent_given": payload.consent_given,
        "terms_version": payload.terms_version,
        "terms_hash": payload.terms_hash,
        "channel": payload.channel or "MOBILE_APP",
        "actor_id": str(actor_uuid),
    }
    try:
        with httpx.Client(timeout=20.0) as client:
            resp = client.post(
                f"{settings.CLINIC_SERVICE_URL}/internal/patients/{actor_uuid}/merchant-authorizations",
                headers=headers,
                json=body,
            )
            response.status_code = resp.status_code
            if resp.status_code in (200, 201):
                return resp.json()
            detail = resp.json().get("detail", "Error al crear autorización.")
            raise HTTPException(status_code=resp.status_code, detail=detail)
    except httpx.RequestError as exc:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail=f"Servicio financiero no disponible: {str(exc)}",
        )


@router.delete("/merchant-authorizations/{authorization_id}")
def revoke_patient_merchant_authorization(
    authorization_id: str,
    response: Response,
    token_payload: dict = Depends(verify_bearer_token),
):
    """
    Permite al paciente titular autenticado revocar un mandato de débito comercial previamente otorgado (V11 / V10-C03).
    """
    raw_user_id = token_payload.get("sub")
    if not raw_user_id:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Token inválido.")
    role = (token_payload.get("role") or "PATIENT").upper()
    if role != "PATIENT":
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Solo el paciente titular puede revocar mandatos de débito comercial.",
        )
    actor_uuid = _to_uuid(raw_user_id)
    auth_uuid = _to_uuid(authorization_id)
    headers = {
        "X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET,
        "X-User-Email": str(token_payload.get("email") or ""),
        "X-Patient-Id": str(actor_uuid),
    }
    try:
        with httpx.Client(timeout=20.0) as client:
            resp = client.delete(
                f"{settings.CLINIC_SERVICE_URL}/internal/patients/{actor_uuid}/merchant-authorizations/{auth_uuid}",
                headers=headers,
            )
            response.status_code = resp.status_code
            if resp.status_code in (200, 204):
                return resp.json()
            detail = resp.json().get("detail", "Error al revocar autorización.")
            raise HTTPException(status_code=resp.status_code, detail=detail)
    except httpx.RequestError as exc:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail=f"Servicio financiero no disponible: {str(exc)}",
        )



@router.post("/installment-plans", status_code=status.HTTP_201_CREATED)
async def create_patient_installment_plan_gateway(
    request: Request,
    response: Response,
    token_payload: dict = Depends(verify_bearer_token),
):
    """
    Emisión de plan de financiamiento en cuotas a través del Gateway (V12).
    Asegura identidad autenticada del paciente e inyección de cabeceras seguras.
    """
    raw_user_id = token_payload.get("sub")
    if not raw_user_id:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Token inválido.")
    role = (token_payload.get("role") or "PATIENT").upper()
    if role != "PATIENT":
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Solo el paciente titular puede crear planes de financiamiento.",
        )
    actor_uuid = _to_uuid(raw_user_id)
    headers = {
        "X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET,
        "X-User-Email": str(token_payload.get("email") or ""),
        "X-Patient-Id": str(actor_uuid),
    }
    body = await request.json()
    try:
        with httpx.Client(timeout=20.0) as client:
            resp = client.post(
                f"{settings.CLINIC_SERVICE_URL}/internal/patients/{actor_uuid}/installment-plans",
                json=body,
                headers=headers,
            )
            response.status_code = resp.status_code
            if resp.status_code == 201:
                return resp.json()
            detail = resp.json().get("detail", "Error al crear plan de cuotas.")
            raise HTTPException(status_code=resp.status_code, detail=detail)
    except httpx.RequestError as exc:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail=f"Servicio financiero no disponible: {str(exc)}",
        )


@router.get("/installment-plans")
def get_patient_installment_plans_gateway(
    response: Response,
    token_payload: dict = Depends(verify_bearer_token),
):
    """Consulta los planes de financiamiento del paciente a través del Gateway (V12)."""
    raw_user_id = token_payload.get("sub")
    if not raw_user_id:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Token inválido.")
    actor_uuid = _to_uuid(raw_user_id)
    headers = {
        "X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET,
        "X-User-Email": str(token_payload.get("email") or ""),
        "X-Patient-Id": str(actor_uuid),
    }
    try:
        with httpx.Client(timeout=20.0) as client:
            resp = client.get(
                f"{settings.CLINIC_SERVICE_URL}/internal/patients/{actor_uuid}/installment-plans",
                headers=headers,
            )
            response.status_code = resp.status_code
            if resp.status_code == 200:
                return resp.json()
            detail = resp.json().get("detail", "Error al consultar planes de cuotas.")
            raise HTTPException(status_code=resp.status_code, detail=detail)
    except httpx.RequestError as exc:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail=f"Servicio financiero no disponible: {str(exc)}",
        )


@router.get("/installment-plans/{plan_id}")
def get_patient_installment_plan_by_id_gateway(
    plan_id: str,
    response: Response,
    token_payload: dict = Depends(verify_bearer_token),
):
    """Consulta el detalle de un plan de financiamiento por id a través del Gateway (V13)."""
    raw_user_id = token_payload.get("sub")
    if not raw_user_id:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Token inválido.")
    actor_uuid = _to_uuid(raw_user_id)
    plan_uuid = _to_uuid(plan_id)
    role = (token_payload.get("role") or "PATIENT").upper()

    headers = {
        "X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET,
        "X-User-Email": str(token_payload.get("email") or ""),
    }
    if role in ("DENTIST", "CLINIC_ADMIN", "RECEPTIONIST", "STAFF"):
        headers["X-Staff-User-Id"] = str(actor_uuid)
        headers["X-Staff-Role"] = role.lower()
        clinic_id = token_payload.get("clinic_id")
        if clinic_id:
            headers["X-Staff-Clinic-Id"] = str(clinic_id)
    else:
        headers["X-Patient-Id"] = str(actor_uuid)
    try:
        with httpx.Client(timeout=20.0) as client:
            resp = client.get(
                f"{settings.CLINIC_SERVICE_URL}/internal/patients/installment-plans/{plan_uuid}",
                headers=headers,
            )
            response.status_code = resp.status_code
            if resp.status_code == 200:
                return resp.json()
            detail = resp.json().get("detail", "Error al consultar plan de cuotas.")
            raise HTTPException(status_code=resp.status_code, detail=detail)
    except httpx.RequestError as exc:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail=f"Servicio financiero no disponible: {str(exc)}",
        )
