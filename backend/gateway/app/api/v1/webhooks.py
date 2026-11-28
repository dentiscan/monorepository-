"""
Módulo de Webhooks de Pasarelas de Pago (Gateway API)
Recibe eventos asíncronos de Culqi y los reenvía de forma segura al Clinic Service.
"""

from typing import Dict, Any, Optional
import httpx
from fastapi import APIRouter, HTTPException, status, Query, Header, Request
from app.core.config import settings

router = APIRouter(prefix="/api/v1/webhooks", tags=["Webhooks"])


@router.post("/culqi")
async def culqi_webhook_endpoint(
    request: Request,
    token: Optional[str] = Query(None),
    x_culqi_webhook_token: Optional[str] = Header(None),
):
    """
    Receptor público de notificaciones de eventos de Culqi en Sandbox o Producción.
    Reenvía el payload JSON y credenciales al microservicio de clínica con clave interna.
    """
    try:
        payload = await request.json()
    except Exception:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Payload JSON inválido.")

    headers = {
        "X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET,
        "Content-Type": "application/json",
    }
    if x_culqi_webhook_token:
        headers["X-Culqi-Webhook-Token"] = x_culqi_webhook_token

    params = {}
    if token:
        params["token"] = token

    try:
        async with httpx.AsyncClient(timeout=20.0) as client:
            resp = await client.post(
                f"{settings.CLINIC_SERVICE_URL}/internal/patients/webhooks/culqi",
                headers=headers,
                params=params,
                json=payload,
            )
            if resp.status_code in (200, 201, 202):
                return resp.json()
            detail = resp.json().get("detail", "Error en Clinic Service al procesar webhook.")
            raise HTTPException(status_code=resp.status_code, detail=detail)
    except httpx.RequestError as exc:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail=f"Error conectando con el servicio de clínica: {str(exc)}",
        )


@router.post("/mercadopago")
async def mercadopago_webhook_endpoint(
    request: Request,
    x_signature: Optional[str] = Header(None, alias="x-signature"),
    x_request_id: Optional[str] = Header(None, alias="x-request-id"),
):
    """
    Receptor público de notificaciones de eventos de Mercado Pago Sandbox / Producción.
    Enruta según el dominio del evento:
    - Dominio A (Suscripciones SaaS): Subscription Service
    - Dominio B (Pagos de Cuotas Clínicas): Clinic Service
    """
    try:
        payload = await request.json()
    except Exception:
        payload = {}

    query_params = dict(request.query_params)
    event_type = (
        payload.get("type")
        or query_params.get("type")
        or query_params.get("topic")
        or payload.get("action")
        or ""
    ).lower()

    # CRÍTICO-03 Fail-Closed: Requiere x-signature obligatoria en el perimetro
    if not x_signature:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Cabecera x-signature requerida para verificar el webhook de Mercado Pago.",
        )

    headers = {
        "X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET,
        "Content-Type": "application/json",
        "x-signature": x_signature,
    }
    if x_request_id:
        headers["x-request-id"] = x_request_id

    # Enrutamiento estricto por dominio funcional
    is_subscription_event = any(k in event_type for k in ("preapproval", "subscription", "plan"))

    target_url = (
        f"{settings.SUBSCRIPTION_SERVICE_URL}/internal/subscriptions/webhooks/mercadopago"
        if is_subscription_event
        else f"{settings.CLINIC_SERVICE_URL}/internal/patients/webhooks/mercadopago"
    )

    try:
        async with httpx.AsyncClient(timeout=20.0) as client:
            resp = await client.post(
                target_url,
                headers=headers,
                params=query_params,
                json=payload,
            )
            if resp.status_code in (200, 201, 202):
                return resp.json()
            detail = resp.json().get("detail", "Error en microservicio al procesar webhook de Mercado Pago.")
            raise HTTPException(status_code=resp.status_code, detail=detail)
    except httpx.RequestError as exc:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail=f"Error de conexión con el servicio de destino ({target_url}): {str(exc)}",
        )

