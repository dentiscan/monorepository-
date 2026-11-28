from typing import Optional, List, Dict, Any
import httpx
from fastapi import APIRouter, Depends, HTTPException, status
from fastapi.responses import HTMLResponse
from pydantic import BaseModel, Field, ConfigDict
from app.core.config import settings
from app.core.security import verify_bearer_token

router = APIRouter(prefix="/api/v1/subscriptions", tags=["Subscriptions & Plans"])


class CheckoutGatewayRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")
    plan_code: str
    customer_name: str
    customer_ruc_dni: str
    payment_method: str = "TARJETA"
    card_token: Optional[str] = None
    card_holder: Optional[str] = None
    card_exp_month: Optional[str] = None
    card_exp_year: Optional[str] = None
    last_four: Optional[str] = None
    brand: Optional[str] = None
    yape_phone: Optional[str] = None
    yape_approval_code: Optional[str] = None
    attempt_id: Optional[str] = Field(None, pattern=r"^[a-zA-Z0-9_\-]{6,64}$")


class CancelSubscriptionGatewayRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")
    reason: Optional[str] = None


class PauseSubscriptionGatewayRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")
    reason: Optional[str] = None


class SimulateExpiryGatewayRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")
    days_remaining: int


def _resolve_dentist_context(user_id: str, headers: Dict[str, str]) -> Dict[str, Any]:
    """Resuelve professional_id y clinic_id del odontólogo vía microservicios sin cruzar esquemas BD."""
    ctx: Dict[str, Any] = {}
    try:
        with httpx.Client(timeout=5.0) as lookup_client:
            prof_resp = lookup_client.get(
                f"{settings.PROFESSIONAL_SERVICE_URL}/internal/professionals/by-user/{user_id}",
                headers=headers,
            )
            if prof_resp.status_code == 200 and isinstance(prof_resp.json(), dict):
                prof_data = prof_resp.json()
                prof_id = prof_data.get("id")
                if prof_id:
                    ctx["professional_id"] = prof_id
                    if prof_data.get("clinic_id"):
                        ctx["clinic_id"] = prof_data["clinic_id"]
                    else:
                        clinic_resp = lookup_client.get(
                            f"{settings.CLINIC_SERVICE_URL}/internal/clinics/by-professional/{prof_id}",
                            headers=headers,
                        )
                        if clinic_resp.status_code == 200 and isinstance(clinic_resp.json(), dict):
                            clinic_id = clinic_resp.json().get("id")
                            if clinic_id:
                                ctx["clinic_id"] = clinic_id
    except Exception:
        pass
    return ctx


@router.get("/config")
def get_subscription_payment_config(token_payload: dict = Depends(verify_bearer_token)):
    """Configuración pública no-secreta de pasarela y entorno para renovación de membresías"""
    user_id = token_payload.get("sub")
    if not user_id:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Token inválido")

    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=10.0) as client:
        resp = client.get(
            f"{settings.SUBSCRIPTION_SERVICE_URL}/internal/subscriptions/config",
            headers=headers,
        )
        if resp.status_code != 200:
            raise HTTPException(
                status_code=resp.status_code,
                detail=resp.json().get("detail", "Error consultando configuración de pagos"),
            )
        return resp.json()


@router.get("/status")
def get_subscription_status(token_payload: dict = Depends(verify_bearer_token)):
    """HU0034: Consultar estado de la suscripción, días restantes del TRIAL y modo de acceso"""
    user_id = token_payload.get("sub")
    if not user_id:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Token inválido")

    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=10.0) as client:
        resp = client.get(
            f"{settings.SUBSCRIPTION_SERVICE_URL}/internal/subscriptions/by-user/{user_id}",
            headers=headers,
        )
        if resp.status_code != 200:
            raise HTTPException(
                status_code=resp.status_code,
                detail=resp.json().get("detail", "Error consultando suscripción")
            )
        out = resp.json()
        if isinstance(out, dict) and not out.get("clinic_id"):
            ctx = _resolve_dentist_context(user_id, headers)
            if ctx.get("clinic_id"):
                out["clinic_id"] = ctx["clinic_id"]
        return out


@router.get("/plans")
def get_subscription_plans(token_payload: dict = Depends(verify_bearer_token)):
    """HU0035: Catálogo comparativo de planes comerciales activos"""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=10.0) as client:
        resp = client.get(
            f"{settings.SUBSCRIPTION_SERVICE_URL}/internal/plans",
            headers=headers,
        )
        if resp.status_code != 200:
            raise HTTPException(
                status_code=resp.status_code,
                detail=resp.json().get("detail", "Error consultando planes")
            )
        return resp.json()


@router.post("/checkout")
def checkout_subscription(payload: CheckoutGatewayRequest, token_payload: dict = Depends(verify_bearer_token)):
    """HU0036: Procesamiento de pago seguro y activación/renovación del plan"""
    user_id = token_payload.get("sub")
    if not user_id:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Token inválido")

    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    body = payload.dict()
    body["user_id"] = user_id
    if token_payload.get("email"):
        body["payer_email"] = token_payload.get("email")

    # Asociar profesional y clínica desde la identidad autenticada (sin confiar en el cliente)
    ctx = _resolve_dentist_context(user_id, headers)
    if ctx.get("professional_id"):
        body["professional_id"] = ctx["professional_id"]
    if ctx.get("clinic_id"):
        body["clinic_id"] = ctx["clinic_id"]

    with httpx.Client(timeout=20.0) as client:
        resp = client.post(
            f"{settings.SUBSCRIPTION_SERVICE_URL}/internal/subscriptions/checkout",
            json=body,
            headers=headers,
        )
        if resp.status_code != 200:
            raise HTTPException(
                status_code=resp.status_code,
                detail=resp.json().get("detail", "Error procesando suscripción")
            )
        out = resp.json()
        if isinstance(out, dict) and ctx.get("clinic_id"):
            out.setdefault("clinic_id", ctx["clinic_id"])
            if not out.get("clinic_id"):
                out["clinic_id"] = ctx["clinic_id"]
            if isinstance(out.get("subscription"), dict) and not out["subscription"].get("clinic_id"):
                out["subscription"]["clinic_id"] = ctx["clinic_id"]
        return out


@router.post("/reconcile")
def reconcile_subscription(token_payload: dict = Depends(verify_bearer_token)):
    """Conciliación idempotente de pagos confirmados con vigencia de membresía"""
    user_id = token_payload.get("sub")
    if not user_id:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Token inválido")

    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=10.0) as client:
        resp = client.post(
            f"{settings.SUBSCRIPTION_SERVICE_URL}/internal/subscriptions/reconcile",
            json={"user_id": user_id},
            headers=headers,
        )
        if resp.status_code != 200:
            raise HTTPException(
                status_code=resp.status_code,
                detail=resp.json().get("detail", "Error conciliando suscripción"),
            )
        out = resp.json()
        if isinstance(out, dict) and isinstance(out.get("subscription"), dict) and not out["subscription"].get("clinic_id"):
            ctx = _resolve_dentist_context(user_id, headers)
            if ctx.get("clinic_id"):
                out["subscription"]["clinic_id"] = ctx["clinic_id"]
        return out


@router.post("/cancel")
def cancel_subscription(payload: CancelSubscriptionGatewayRequest, token_payload: dict = Depends(verify_bearer_token)):
    """Cancelar suscripción activa"""
    user_id = token_payload.get("sub")
    if not user_id:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Token inválido")

    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    body = {"user_id": user_id, "reason": payload.reason}
    with httpx.Client(timeout=10.0) as client:
        resp = client.post(
            f"{settings.SUBSCRIPTION_SERVICE_URL}/internal/subscriptions/cancel",
            json=body,
            headers=headers,
        )
        if resp.status_code != 200:
            raise HTTPException(
                status_code=resp.status_code,
                detail=resp.json().get("detail", "Error cancelando suscripción")
            )
        return resp.json()


@router.post("/pause")
def pause_subscription(payload: PauseSubscriptionGatewayRequest, token_payload: dict = Depends(verify_bearer_token)):
    """Pausar suscripción activa temporalmente"""
    user_id = token_payload.get("sub")
    if not user_id:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Token inválido")

    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    body = {"user_id": user_id, "reason": payload.reason}
    with httpx.Client(timeout=10.0) as client:
        resp = client.post(
            f"{settings.SUBSCRIPTION_SERVICE_URL}/internal/subscriptions/pause",
            json=body,
            headers=headers,
        )
        if resp.status_code != 200:
            raise HTTPException(
                status_code=resp.status_code,
                detail=resp.json().get("detail", "Error pausando suscripción")
            )
        return resp.json()


@router.get("/invoices")
def get_subscription_invoices(token_payload: dict = Depends(verify_bearer_token)):
    """HU0037 CA3: Historial de facturas y comprobantes electrónicos de suscripción"""
    user_id = token_payload.get("sub")
    if not user_id:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Token inválido")

    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=10.0) as client:
        resp = client.get(
            f"{settings.SUBSCRIPTION_SERVICE_URL}/internal/subscriptions/invoices/by-user/{user_id}",
            headers=headers,
        )
        if resp.status_code != 200:
            raise HTTPException(
                status_code=resp.status_code,
                detail=resp.json().get("detail", "Error consultando comprobantes")
            )
        return resp.json()


@router.get("/invoices/{invoice_id}")
def get_subscription_invoice_detail(invoice_id: str, token_payload: dict = Depends(verify_bearer_token)):
    """HU0037: Detalle del comprobante de suscripción con validación de autorización"""
    user_id = token_payload.get("sub")
    if not user_id:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Token inválido")

    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=10.0) as client:
        resp = client.get(
            f"{settings.SUBSCRIPTION_SERVICE_URL}/internal/subscriptions/invoices/{invoice_id}",
            headers=headers,
        )
        if resp.status_code != 200:
            raise HTTPException(
                status_code=resp.status_code,
                detail=resp.json().get("detail", "Comprobante no encontrado")
            )
        data = resp.json()
        if str(data.get("user_id")) != str(user_id):
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="No tiene autorización para acceder a este comprobante de suscripción."
            )
        return data


@router.get("/invoices/{invoice_id}/download")
def download_subscription_invoice(
    invoice_id: str,
    token_payload: dict = Depends(verify_bearer_token),
):
    """HU0037 CA1, CA4: Descarga del comprobante electrónico con autenticación y autorización obligatoria"""
    user_id = token_payload.get("sub")
    if not user_id:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Token inválido")

    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=10.0) as client:
        # Verificar pertenencia del comprobante antes de permitir la descarga
        check_resp = client.get(
            f"{settings.SUBSCRIPTION_SERVICE_URL}/internal/subscriptions/invoices/{invoice_id}",
            headers=headers,
        )
        if check_resp.status_code != 200:
            raise HTTPException(
                status_code=check_resp.status_code,
                detail=check_resp.json().get("detail", "Comprobante no encontrado")
            )
        inv_data = check_resp.json()
        if str(inv_data.get("user_id")) != str(user_id):
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="No tiene autorización para descargar este comprobante de suscripción."
            )

        resp = client.get(
            f"{settings.SUBSCRIPTION_SERVICE_URL}/internal/subscriptions/invoices/{invoice_id}/download",
            headers=headers,
        )
        if resp.status_code != 200:
            raise HTTPException(
                status_code=resp.status_code,
                detail="Comprobante no encontrado para descarga"
            )
        return HTMLResponse(content=resp.text)


@router.post("/simulate-expiry")
def simulate_expiry(payload: SimulateExpiryGatewayRequest, token_payload: dict = Depends(verify_bearer_token)):
    """HU0034 CA4 / HU0038: Helper de prueba para simular días restantes o expiración (restringido a entorno no productivo)"""
    if settings.ENVIRONMENT.lower() == "production":
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Endpoint de simulación deshabilitado en entorno de producción."
        )

    user_id = token_payload.get("sub")
    if not user_id:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Token inválido")

    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    body = {"user_id": user_id, "days_remaining": payload.days_remaining}
    with httpx.Client(timeout=10.0) as client:
        resp = client.post(
            f"{settings.SUBSCRIPTION_SERVICE_URL}/internal/subscriptions/simulate-expiry",
            json=body,
            headers=headers,
        )
        if resp.status_code != 200:
            raise HTTPException(
                status_code=resp.status_code,
                detail=resp.json().get("detail", "Error simulando expiración")
            )
        return resp.json()
