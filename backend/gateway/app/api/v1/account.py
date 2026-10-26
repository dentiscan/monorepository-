import os
from datetime import datetime
from typing import Optional, List, Dict, Any
import httpx
from fastapi import APIRouter, Depends, HTTPException, status, UploadFile, File
from fastapi.responses import FileResponse
from pydantic import BaseModel, Field
from app.core.config import settings
from app.core.security import verify_bearer_token

router = APIRouter(prefix="/api/v1", tags=["Account & Settings"])

MEDIA_AVATARS_DIR = os.path.join(os.getcwd(), "media", "avatars")
os.makedirs(MEDIA_AVATARS_DIR, exist_ok=True)


# Schemas for Professional Profile (HU0062)
class ProfileUpdateRequest(BaseModel):
    first_name: Optional[str] = None
    last_name: Optional[str] = None
    specialty: Optional[str] = None
    phone: Optional[str] = None
    secondary_phone: Optional[str] = None
    bio: Optional[str] = None
    profile_photo_url: Optional[str] = None
    email_visible: Optional[bool] = None
    phone_visible: Optional[bool] = None


# Schemas for User Preferences (HU0064)
class PreferencesUpdateRequest(BaseModel):
    theme_mode: Optional[str] = None  # 'SYSTEM', 'LIGHT', 'DARK'
    push_notifications_enabled: Optional[bool] = None
    email_notifications_enabled: Optional[bool] = None
    appointment_reminders_enabled: Optional[bool] = None
    share_anonymous_telemetry: Optional[bool] = None


# -----------------------------------------------------------------------------
# HU0062: Perfil Profesional y Especialidad
# -----------------------------------------------------------------------------

@router.get("/dentist/profile")
def get_dentist_profile(token_payload: dict = Depends(verify_bearer_token)):
    """HU0062: Obtener perfil profesional y especialidad del odontólogo"""
    user_id = token_payload.get("sub")
    if not user_id:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Token inválido")

    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=10.0) as client:
        resp = client.get(
            f"{settings.PROFESSIONAL_SERVICE_URL}/internal/professionals/by-user/{user_id}",
            headers=headers,
        )
        if resp.status_code != 200:
            raise HTTPException(
                status_code=resp.status_code,
                detail=resp.json().get("detail", "Perfil profesional no encontrado")
            )
        return resp.json()


@router.put("/dentist/profile")
def update_dentist_profile(payload: ProfileUpdateRequest, token_payload: dict = Depends(verify_bearer_token)):
    """HU0062: Actualizar perfil profesional, especialidad y datos visibles"""
    user_id = token_payload.get("sub")
    if not user_id:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Token inválido")

    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=10.0) as client:
        resp = client.put(
            f"{settings.PROFESSIONAL_SERVICE_URL}/internal/professionals/by-user/{user_id}",
            json=payload.dict(exclude_unset=True),
            headers=headers,
        )
        if resp.status_code != 200:
            raise HTTPException(
                status_code=resp.status_code,
                detail=resp.json().get("detail", "Error actualizando perfil profesional")
            )
        return resp.json()


@router.get("/media/avatars/{filename}")
def serve_avatar_image(filename: str):
    """Servicio público de avatares para visualización en app."""
    file_path = os.path.join(MEDIA_AVATARS_DIR, filename)
    if not os.path.isfile(file_path):
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Avatar no encontrado.")
    ext = os.path.splitext(filename)[1].lower()
    media_type = "image/png"
    if ext in {".jpg", ".jpeg"}:
        media_type = "image/jpeg"
    elif ext == ".webp":
        media_type = "image/webp"
    return FileResponse(file_path, media_type=media_type)


@router.post("/dentist/profile/photo")
async def upload_dentist_profile_photo(
    file: UploadFile = File(...),
    token_payload: dict = Depends(verify_bearer_token)
):
    """HU0062 / O-039: Subir y persistir fotografía de perfil del odontólogo"""
    user_id = token_payload.get("sub")
    if not user_id:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Token inválido")

    orig_ext = os.path.splitext(file.filename or "")[1].lower()
    ext = orig_ext if orig_ext in {".jpg", ".jpeg", ".png", ".webp"} else ".png"

    filename = f"avatar_{user_id}_{int(datetime.now().timestamp())}{ext}"
    file_path = os.path.join(MEDIA_AVATARS_DIR, filename)

    contents = await file.read()
    if len(contents) > 10 * 1024 * 1024:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="El archivo excede el tamaño máximo permitido (10MB).")

    with open(file_path, "wb") as f:
        f.write(contents)

    profile_photo_url = f"/api/v1/media/avatars/{filename}"

    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=10.0) as client:
        resp = client.put(
            f"{settings.PROFESSIONAL_SERVICE_URL}/internal/professionals/by-user/{user_id}",
            json={"profile_photo_url": profile_photo_url},
            headers=headers,
        )
        if resp.status_code != 200:
            detail = resp.json().get("detail", "Error asociando fotografía al perfil profesional")
            raise HTTPException(status_code=resp.status_code, detail=detail)
        return resp.json()


class ChangePasswordRequest(BaseModel):
    old_password: str
    new_password: str = Field(..., min_length=8)


@router.post("/dentist/change-password")
def change_dentist_password(payload: ChangePasswordRequest, token_payload: dict = Depends(verify_bearer_token)):
    """Cambiar la contraseña del usuario autenticado validando su contraseña actual"""
    user_id = token_payload.get("sub")
    if not user_id:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Token inválido")

    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=10.0) as client:
        resp = client.post(
            f"{settings.IDENTITY_SERVICE_URL}/internal/users/{user_id}/change-password",
            json=payload.dict(),
            headers=headers,
        )
        if resp.status_code != 200:
            detail = resp.json().get("detail", "Error al actualizar la contraseña")
            raise HTTPException(status_code=resp.status_code, detail=detail)
        return resp.json()


# -----------------------------------------------------------------------------
# HU0064: Preferencias de Usuario (Tema, Notificaciones y Privacidad)
# -----------------------------------------------------------------------------

@router.get("/settings/preferences")
def get_user_preferences(token_payload: dict = Depends(verify_bearer_token)):
    """HU0064: Consultar preferencias de tema, notificaciones y privacidad"""
    user_id = token_payload.get("sub")
    if not user_id:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Token inválido")

    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=10.0) as client:
        resp = client.get(
            f"{settings.IDENTITY_SERVICE_URL}/internal/users/{user_id}/preferences",
            headers=headers,
        )
        if resp.status_code != 200:
            raise HTTPException(
                status_code=resp.status_code,
                detail=resp.json().get("detail", "Error consultando preferencias")
            )
        return resp.json()


@router.put("/settings/preferences")
def update_user_preferences(payload: PreferencesUpdateRequest, token_payload: dict = Depends(verify_bearer_token)):
    """HU0064: Guardar cambios en preferencias de usuario"""
    user_id = token_payload.get("sub")
    if not user_id:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Token inválido")

    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=10.0) as client:
        resp = client.put(
            f"{settings.IDENTITY_SERVICE_URL}/internal/users/{user_id}/preferences",
            json=payload.dict(exclude_unset=True),
            headers=headers,
        )
        if resp.status_code != 200:
            raise HTTPException(
                status_code=resp.status_code,
                detail=resp.json().get("detail", "Error actualizando preferencias")
            )
        return resp.json()


@router.post("/settings/preferences/reset")
def reset_user_preferences(token_payload: dict = Depends(verify_bearer_token)):
    """HU0064 CA4: Restablecer todas las preferencias a valores por defecto"""
    user_id = token_payload.get("sub")
    if not user_id:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Token inválido")

    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=10.0) as client:
        resp = client.post(
            f"{settings.IDENTITY_SERVICE_URL}/internal/users/{user_id}/preferences/reset",
            headers=headers,
        )
        if resp.status_code != 200:
            raise HTTPException(
                status_code=resp.status_code,
                detail=resp.json().get("detail", "Error restableciendo preferencias")
            )
        return resp.json()
