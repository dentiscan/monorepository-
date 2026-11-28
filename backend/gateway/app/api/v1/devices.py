from typing import Optional, List, Dict, Any
from fastapi import APIRouter, Depends, HTTPException, status
from pydantic import BaseModel, Field
from app.core.config import settings
from app.core.security import verify_bearer_token
from app.services.push_service import (
    register_device_token,
    unregister_device_token,
    get_pending_pushes_for_user,
    dispatch_push_notification,
    get_debug_device_registry,
)

router = APIRouter(prefix="/api/v1/devices", tags=["Push Notifications & Device Management"])


class DeviceRegistrationRequest(BaseModel):
    device_token: str = Field(..., min_length=10, max_length=500, description="Token FCM o APNs del dispositivo")
    platform: str = Field(default="android", pattern="^(android|ios|web)$")
    device_model: Optional[str] = Field(None, max_length=150)
    app_version: Optional[str] = Field(None, max_length=50)


class DeviceUnregistrationRequest(BaseModel):
    device_token: Optional[str] = Field(None, max_length=500)


class TestPushRequest(BaseModel):
    recipient_user_id: Optional[str] = None
    title: str = Field(..., min_length=2, max_length=150)
    body: str = Field(..., min_length=2, max_length=500)
    route: str = Field(default="/chat", max_length=150)
    payload_extra: Optional[Dict[str, Any]] = None


@router.post("/register", status_code=status.HTTP_200_OK)
def register_device(
    payload: DeviceRegistrationRequest,
    token_payload: dict = Depends(verify_bearer_token),
):
    """Registra y asocia de forma segura el token del dispositivo móvil con el usuario autenticado."""
    user_id = token_payload.get("sub")
    if not user_id:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Token no contiene identificador de usuario."
        )
    role = token_payload.get("role", "DENTIST")

    res = register_device_token(
        user_id=user_id,
        role=role,
        device_token=payload.device_token,
        platform=payload.platform,
        device_model=payload.device_model,
        app_version=payload.app_version,
    )
    return res


@router.post("/unregister", status_code=status.HTTP_200_OK)
def unregister_device(
    payload: DeviceUnregistrationRequest,
    token_payload: dict = Depends(verify_bearer_token),
):
    """Desvincula el dispositivo al cerrar sesión o desactivar Notificaciones Push en O-038."""
    user_id = token_payload.get("sub")
    if not user_id:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Token no contiene identificador de usuario."
        )

    res = unregister_device_token(user_id=user_id, device_token=payload.device_token)
    return res


@router.get("/notifications/pending")
def get_pending_notifications(
    token_payload: dict = Depends(verify_bearer_token),
):
    """Consulta las notificaciones push encoladas para el usuario activo."""
    user_id = token_payload.get("sub")
    if not user_id:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Token no contiene identificador de usuario."
        )

    pending = get_pending_pushes_for_user(user_id=user_id, mark_as_delivered=True)
    return {
        "status": "success",
        "user_id": user_id,
        "count": len(pending),
        "notifications": pending,
    }


@router.get("/registry/debug")
def debug_device_registry(
    token_payload: dict = Depends(verify_bearer_token),
):
    """Auditoría de dispositivos registrados en memoria."""
    return get_debug_device_registry()


@router.post("/test-push", status_code=status.HTTP_200_OK)
def trigger_test_push(
    payload: TestPushRequest,
    token_payload: dict = Depends(verify_bearer_token),
):
    """Emite una notificación push de prueba respetando preferencias, autorización estricta y PHI."""
    if settings.ENVIRONMENT.lower() == "production":
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Endpoint de prueba de notificaciones deshabilitado en entorno de producción."
        )

    current_user_id = token_payload.get("sub")
    current_role = token_payload.get("role", "")

    # Prevenir suplantación de destinatarios y envíos no autorizados
    if payload.recipient_user_id and payload.recipient_user_id != current_user_id:
        if current_role != "ADMIN":
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="No autorizado para enviar notificaciones de prueba a otros usuarios."
            )
        recipient = payload.recipient_user_id
    else:
        recipient = current_user_id

    # Validar que la ruta sea relativa y segura
    clean_route = payload.route if (payload.route and payload.route.startswith("/")) else "/chat"

    payload_data = {
        "route": clean_route,
        **(payload.payload_extra or {})
    }
    res = dispatch_push_notification(
        recipient_user_id=recipient,
        title=payload.title,
        body=payload.body,
        payload_data=payload_data,
    )
    return res
