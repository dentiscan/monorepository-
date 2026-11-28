import httpx
from fastapi import APIRouter, Depends, HTTPException, status
from app.core.config import settings
from app.core.security import verify_bearer_token
from app.schemas.registration import (
    LoginRequest,
    ForgotPasswordRequest,
    VerifyOtpRequest,
    ResetPasswordRequest,
    RefreshTokenGatewayRequest,
)

router = APIRouter(prefix="/api/v1/auth", tags=["Authentication"])


@router.post("/login")
def login(payload: LoginRequest):
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}

    with httpx.Client(timeout=5.0) as client:
        # 1. Verify credentials in Identity Service
        ident_resp = client.post(
            f"{settings.IDENTITY_SERVICE_URL}/internal/auth/verify-credentials",
            headers=headers,
            json={"email": payload.email, "password": payload.password},
        )
        if ident_resp.status_code != 200:
            detail = ident_resp.json().get("detail", "Credenciales inválidas.")
            raise HTTPException(status_code=ident_resp.status_code, detail=detail)

        auth_data = ident_resp.json()
        user_info = auth_data["user"]
        user_id = user_info["id"]
        role = user_info.get("role", "DENTIST")

        sub_data = None
        patient_data = None
        prof_data = None
        clinic_data = None
        has_active_access = True

        if role == "PATIENT":
            # HU0003: Patient access to private clinical portal
            pat_resp = client.get(
                f"{settings.IDENTITY_SERVICE_URL}/internal/patients/by-user/{user_id}",
                headers=headers,
            )
            if pat_resp.status_code == 200:
                patient_data = pat_resp.json()
            has_active_access = True
        else:
            # HU0002: Dentist requires active subscription
            sub_resp = client.get(
                f"{settings.SUBSCRIPTION_SERVICE_URL}/internal/subscriptions/by-user/{user_id}",
                headers=headers,
            )
            sub_data = sub_resp.json() if sub_resp.status_code == 200 else None
            has_active_access = sub_data and sub_data.get("is_active", False)

            # Get professional profile (including profile_photo_url)
            p_resp = client.get(
                f"{settings.PROFESSIONAL_SERVICE_URL}/internal/professionals/by-user/{user_id}",
                headers=headers,
            )
            prof_data = p_resp.json() if p_resp.status_code == 200 else None

            # Get clinic if professional exists
            if prof_data and "id" in prof_data:
                prof_id = prof_data["id"]
                c_resp = client.get(
                    f"{settings.CLINIC_SERVICE_URL}/internal/clinics/by-professional/{prof_id}",
                    headers=headers,
                )
                clinic_data = c_resp.json() if c_resp.status_code == 200 else None

        # Get user preferences (HU0064)
        pref_resp = client.get(
            f"{settings.IDENTITY_SERVICE_URL}/internal/users/{user_id}/preferences",
            headers=headers,
        )
        preferences_info = pref_resp.json() if pref_resp.status_code == 200 else None

        return {
            "access_token": auth_data["access_token"],
            "refresh_token": auth_data.get("refresh_token"),
            "token_type": auth_data["token_type"],
            "user": user_info,
            "patient": patient_data,
            "professional": prof_data,
            "clinic": clinic_data,
            "subscription": sub_data,
            "dashboard_access_allowed": has_active_access,
            "preferences": preferences_info,
        }


@router.get("/me")
def get_current_user_profile(token_payload: dict = Depends(verify_bearer_token)):
    user_id = token_payload.get("sub")
    if not user_id:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Token no contiene identificador de usuario.")

    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}

    with httpx.Client(timeout=5.0) as client:
        # Get user
        u_resp = client.get(f"{settings.IDENTITY_SERVICE_URL}/internal/users/{user_id}", headers=headers)
        user_info = u_resp.json() if u_resp.status_code == 200 else None
        role = user_info.get("role") if user_info else token_payload.get("role")

        prof_info = None
        clinic_info = None
        sub_info = None
        patient_info = None

        if role == "PATIENT":
            pat_resp = client.get(f"{settings.IDENTITY_SERVICE_URL}/internal/patients/by-user/{user_id}", headers=headers)
            patient_info = pat_resp.json() if pat_resp.status_code == 200 else None
        else:
            # Get professional
            p_resp = client.get(f"{settings.PROFESSIONAL_SERVICE_URL}/internal/professionals/by-user/{user_id}", headers=headers)
            prof_info = p_resp.json() if p_resp.status_code == 200 else None

            # Get clinic if professional exists
            if prof_info and "id" in prof_info:
                prof_id = prof_info["id"]
                c_resp = client.get(f"{settings.CLINIC_SERVICE_URL}/internal/clinics/by-professional/{prof_id}", headers=headers)
                clinic_info = c_resp.json() if c_resp.status_code == 200 else None

            # Get subscription
            s_resp = client.get(f"{settings.SUBSCRIPTION_SERVICE_URL}/internal/subscriptions/by-user/{user_id}", headers=headers)
            sub_info = s_resp.json() if s_resp.status_code == 200 else None

        # Get user preferences (HU0064)
        pref_resp = client.get(f"{settings.IDENTITY_SERVICE_URL}/internal/users/{user_id}/preferences", headers=headers)
        preferences_info = pref_resp.json() if pref_resp.status_code == 200 else None

    return {
        "user": user_info,
        "patient": patient_info,
        "professional": prof_info,
        "clinic": clinic_info,
        "subscription": sub_info,
        "preferences": preferences_info,
    }


@router.post("/forgot-password")
def forgot_password(payload: ForgotPasswordRequest):
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=5.0) as client:
        resp = client.post(
            f"{settings.IDENTITY_SERVICE_URL}/internal/auth/request-otp",
            headers=headers,
            json={"email": payload.email},
        )
        if resp.status_code != 200:
            detail = resp.json().get("detail", "Error al procesar la solicitud de recuperación.")
            raise HTTPException(status_code=resp.status_code, detail=detail)
        data = resp.json()
        # Seguridad: nunca exponer dev_otp en entorno de producción
        if settings.ENVIRONMENT.lower() == "production":
            data.pop("dev_otp", None)
        return data


@router.post("/verify-otp")
def verify_otp(payload: VerifyOtpRequest):
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=5.0) as client:
        resp = client.post(
            f"{settings.IDENTITY_SERVICE_URL}/internal/auth/verify-otp",
            headers=headers,
            json={"email": payload.email, "otp": payload.otp},
        )
        if resp.status_code != 200:
            detail = resp.json().get("detail", "Código de verificación inválido.")
            raise HTTPException(status_code=resp.status_code, detail=detail)
        return resp.json()


@router.post("/reset-password")
def reset_password(payload: ResetPasswordRequest):
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=5.0) as client:
        resp = client.post(
            f"{settings.IDENTITY_SERVICE_URL}/internal/auth/reset-password",
            headers=headers,
            json={
                "email": payload.email,
                "reset_token": payload.reset_token,
                "new_password": payload.new_password,
            },
        )
        if resp.status_code != 200:
            detail = resp.json().get("detail", "Error al restablecer la contraseña.")
            raise HTTPException(status_code=resp.status_code, detail=detail)
        return resp.json()


@router.post("/refresh")
def refresh_token(payload: RefreshTokenGatewayRequest):
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=5.0) as client:
        resp = client.post(
            f"{settings.IDENTITY_SERVICE_URL}/internal/auth/refresh",
            headers=headers,
            json={"refresh_token": payload.refresh_token},
        )
        if resp.status_code != 200:
            detail = resp.json().get("detail", "Error al refrescar token.")
            raise HTTPException(status_code=resp.status_code, detail=detail)
        return resp.json()


@router.post("/revoke-sessions")
def revoke_sessions(token_payload: dict = Depends(verify_bearer_token)):
    user_id = token_payload.get("sub")
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=5.0) as client:
        resp = client.post(
            f"{settings.IDENTITY_SERVICE_URL}/internal/auth/revoke-sessions/{user_id}",
            headers=headers,
        )
        if resp.status_code != 200:
            detail = resp.json().get("detail", "Error al revocar sesiones.")
            raise HTTPException(status_code=resp.status_code, detail=detail)
        return resp.json()


