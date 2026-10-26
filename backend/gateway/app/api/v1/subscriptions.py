from typing import Optional, List, Dict, Any
import httpx
from fastapi import APIRouter, Depends, HTTPException, status
from fastapi.responses import HTMLResponse
from pydantic import BaseModel, Field
from app.core.config import settings
from app.core.security import verify_bearer_token

router = APIRouter(prefix="/api/v1/subscriptions", tags=["Subscriptions & Plans"])


class CheckoutGatewayRequest(BaseModel):
    plan_code: str
    customer_name: str
    customer_ruc_dni: str
    payment_method: str = "TARJETA"
    card_number: Optional[str] = None
    card_holder: Optional[str] = None
    card_exp_month: Optional[str] = None
    card_exp_year: Optional[str] = None
    card_cvv: Optional[str] = None


class SimulateExpiryGatewayRequest(BaseModel):
    days_remaining: int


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
        return resp.json()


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

    with httpx.Client(timeout=10.0) as client:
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
