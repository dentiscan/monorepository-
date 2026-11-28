import os
from datetime import datetime
from typing import Optional, List, Dict, Any
import httpx
from fastapi import APIRouter, Depends, HTTPException, status, UploadFile, File
from fastapi.responses import Response
from pydantic import BaseModel, Field
from app.core.config import settings
from app.core.security import verify_bearer_token
from app.core.storage import StorageSecurityError, get_storage_adapter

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


@router.get("/dentist/public-profile")
def get_dentist_public_profile(
    professional_id: Optional[str] = None,
    clinic_id: Optional[str] = None,
    token_payload: dict = Depends(verify_bearer_token),
):
    """Obtener perfil público del profesional/odontólogo sin exponer secretos ni contraseñas.
    Accesible tanto por odontólogos (vista previa) como por pacientes asociados."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    caller_role = token_payload.get("role")
    caller_user_id = token_payload.get("sub")

    with httpx.Client(timeout=10.0) as client:
        prof_id = professional_id
        clinic_info = None

        if clinic_id:
            c_resp = client.get(f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}", headers=headers)
            if c_resp.status_code == 200:
                clinic_info = c_resp.json()
                if not prof_id:
                    prof_id = clinic_info.get("professional_id")

        if not prof_id:
            if caller_role == "PATIENT":
                # Buscar clínica asociada al paciente
                pat_resp = client.get(
                    f"{settings.IDENTITY_SERVICE_URL}/internal/patients/by-user/{caller_user_id}",
                    headers=headers,
                )
                if pat_resp.status_code != 200:
                    pat_resp = client.get(
                        f"{settings.IDENTITY_SERVICE_URL}/internal/patients/{caller_user_id}",
                        headers=headers,
                    )
                if pat_resp.status_code == 200:
                    c_id = pat_resp.json().get("clinic_id")
                    if c_id:
                        c_resp = client.get(f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{c_id}", headers=headers)
                        if c_resp.status_code == 200:
                            clinic_info = c_resp.json()
                            prof_id = clinic_info.get("professional_id")
            else:
                # Odontólogo consultando su propio perfil
                prof_resp = client.get(
                    f"{settings.PROFESSIONAL_SERVICE_URL}/internal/professionals/by-user/{caller_user_id}",
                    headers=headers,
                )
                if prof_resp.status_code == 200:
                    prof_data = prof_resp.json()
                    prof_id = prof_data.get("id")

        if not prof_id:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Profesional no encontrado.")

        # Consultar datos profesionales
        p_resp = client.get(
            f"{settings.PROFESSIONAL_SERVICE_URL}/internal/professionals/{prof_id}",
            headers=headers,
        )
        if p_resp.status_code != 200:
            raise HTTPException(status_code=p_resp.status_code, detail="Perfil profesional no encontrado.")

        prof = p_resp.json()

        # Si aún no tenemos info de clínica, buscar la clínica de este odontólogo
        if not clinic_info:
            c_resp = client.get(
                f"{settings.CLINIC_SERVICE_URL}/internal/clinics/by-professional/{prof_id}",
                headers=headers,
            )
            if c_resp.status_code == 200:
                clinic_info = c_resp.json()

        # Obtener correo únicamente si está configurado como visible
        dentist_email = None
        if prof.get("email_visible"):
            if caller_role == "DENTIST" and str(prof.get("user_id")) == str(caller_user_id):
                dentist_email = token_payload.get("email")
            else:
                u_id = prof.get("user_id")
                if u_id:
                    u_resp = client.get(f"{settings.IDENTITY_SERVICE_URL}/internal/users/{u_id}", headers=headers)
                    if u_resp.status_code == 200:
                        dentist_email = u_resp.json().get("email")

        return {
            "id": prof.get("id"),
            "first_name": prof.get("first_name"),
            "last_name": prof.get("last_name"),
            "cop_number": prof.get("cop_number"),
            "specialty": prof.get("specialty") or "Odontología General",
            "bio": prof.get("bio"),
            "profile_photo_url": prof.get("profile_photo_url"),
            "phone": prof.get("phone") if prof.get("phone_visible") else None,
            "email": dentist_email,
            "phone_visible": prof.get("phone_visible", True),
            "email_visible": prof.get("email_visible", True),
            "clinic_name": clinic_info.get("name") if clinic_info else None,
            "clinic_city": clinic_info.get("city") if clinic_info else None,
            "clinic_district": clinic_info.get("district") if clinic_info else None,
            "clinic_address": clinic_info.get("address") if clinic_info else None,
            "clinic_id": clinic_info.get("id") if clinic_info else None,
            "latitude": clinic_info.get("latitude") if clinic_info else None,
            "longitude": clinic_info.get("longitude") if clinic_info else None,
        }


@router.get("/professionals/{professional_id}/public")
def get_professional_public_by_id(
    professional_id: str,
    token_payload: dict = Depends(verify_bearer_token),
):
    """Alias para consultar el perfil público de un profesional específico."""
    return get_dentist_public_profile(professional_id=professional_id, clinic_id=None, token_payload=token_payload)


@router.get("/media/avatars/{filename}")
def serve_avatar_image(filename: str):
    """Servicio de avatares almacenados en el backend configurado (Local o S3 privado)."""
    try:
        data = get_storage_adapter().read_bytes("avatars", filename)
    except StorageSecurityError:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Nombre de avatar invalido.")
    if data is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Avatar no encontrado.")
    ext = os.path.splitext(filename)[1].lower()
    media_type = "image/png"
    if ext in {".jpg", ".jpeg"}:
        media_type = "image/jpeg"
    elif ext == ".webp":
        media_type = "image/webp"
    return Response(content=data, media_type=media_type, headers={"X-Content-Type-Options": "nosniff"})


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

    contents = await file.read()
    if len(contents) > 10 * 1024 * 1024:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="El archivo excede el tamaño máximo permitido (10MB).")

    media_type = "image/jpeg" if ext in {".jpg", ".jpeg"} else ("image/webp" if ext == ".webp" else "image/png")
    get_storage_adapter().save_bytes("avatars", filename, contents, content_type=media_type)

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


class PatientProfileUpdateRequest(BaseModel):
    first_name: Optional[str] = None
    last_name: Optional[str] = None
    phone: Optional[str] = None
    profile_photo_url: Optional[str] = None


@router.get("/patient/profile")
def get_patient_profile(token_payload: dict = Depends(verify_bearer_token)):
    """P-031: Obtener perfil del paciente autenticado"""
    user_id = token_payload.get("sub")
    if not user_id:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Token inválido")

    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=10.0) as client:
        resp = client.get(
            f"{settings.IDENTITY_SERVICE_URL}/internal/patients/by-user/{user_id}",
            headers=headers,
        )
        if resp.status_code != 200:
            raise HTTPException(
                status_code=resp.status_code,
                detail=resp.json().get("detail", "Perfil de paciente no encontrado")
            )
        return resp.json()


@router.put("/patient/profile")
def update_patient_profile(payload: PatientProfileUpdateRequest, token_payload: dict = Depends(verify_bearer_token)):
    """P-031: Actualizar perfil del paciente autenticado"""
    user_id = token_payload.get("sub")
    if not user_id:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Token inválido")

    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=10.0) as client:
        resp = client.put(
            f"{settings.IDENTITY_SERVICE_URL}/internal/patients/by-user/{user_id}",
            json=payload.dict(exclude_unset=True),
            headers=headers,
        )
        if resp.status_code != 200:
            raise HTTPException(
                status_code=resp.status_code,
                detail=resp.json().get("detail", "Error actualizando perfil de paciente")
            )
        return resp.json()


@router.post("/patient/profile/photo")
async def upload_patient_profile_photo(
    file: UploadFile = File(...),
    token_payload: dict = Depends(verify_bearer_token)
):
    """P-031 / HU0062: Subir y persistir fotografía de perfil del paciente"""
    user_id = token_payload.get("sub")
    if not user_id:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Token inválido")

    orig_ext = os.path.splitext(file.filename or "")[1].lower()
    ext = orig_ext if orig_ext in {".jpg", ".jpeg", ".png", ".webp"} else ".png"

    filename = f"avatar_patient_{user_id}_{int(datetime.now().timestamp())}{ext}"

    contents = await file.read()
    if len(contents) > 10 * 1024 * 1024:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="El archivo excede el tamaño máximo permitido (10MB).")

    media_type = "image/jpeg" if ext in {".jpg", ".jpeg"} else ("image/webp" if ext == ".webp" else "image/png")
    get_storage_adapter().save_bytes("avatars", filename, contents, content_type=media_type)

    profile_photo_url = f"/api/v1/media/avatars/{filename}"

    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=10.0) as client:
        resp = client.put(
            f"{settings.IDENTITY_SERVICE_URL}/internal/patients/by-user/{user_id}",
            json={"profile_photo_url": profile_photo_url},
            headers=headers,
        )
        if resp.status_code != 200:
            detail = resp.json().get("detail", "Error asociando fotografía al perfil del paciente")
            raise HTTPException(status_code=resp.status_code, detail=detail)
        return resp.json()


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


@router.post("/patient/change-password")
def change_patient_password(payload: ChangePasswordRequest, token_payload: dict = Depends(verify_bearer_token)):
    """Cambiar la contraseña del paciente autenticado validando su contraseña actual"""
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
