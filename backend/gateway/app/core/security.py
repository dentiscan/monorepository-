from typing import Optional
from fastapi import Header, HTTPException, status
import jwt
import httpx
from app.core.config import settings

_session_client: Optional[httpx.Client] = None


def get_session_client() -> httpx.Client:
    global _session_client
    if _session_client is None or _session_client.is_closed:
        _session_client = httpx.Client(
            base_url=settings.IDENTITY_SERVICE_URL,
            timeout=3.0,
            headers={"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET},
        )
    return _session_client


def verify_bearer_token(authorization: Optional[str] = Header(None)) -> dict:
    if not authorization or not authorization.startswith("Bearer "):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Missing or invalid Authorization header. Expected 'Bearer <token>'.",
        )

    token = authorization.split(" ", 1)[1]
    try:
        payload = jwt.decode(token, settings.JWT_SECRET_KEY, algorithms=["HS256"])
    except jwt.ExpiredSignatureError:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Token expired.")
    except jwt.InvalidTokenError:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Invalid token.")

    user_id = payload.get("sub")
    token_version = payload.get("token_version")

    if not user_id:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Invalid token payload.")

    # State verification: Ensure token_version matches active session version in Identity Service
    try:
        client = get_session_client()
        resp = client.get(f"/internal/auth/session-status/{user_id}")
        if resp.status_code == 404:
            raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Usuario no encontrado.")
        elif resp.status_code != 200:
            raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Error de verificación de sesión.")

        session_info = resp.json()
        if session_info.get("status") != "ACTIVE":
            raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Cuenta inactiva o bloqueada.")

        expected_version = session_info.get("token_version", 1)
        if token_version is None or token_version != expected_version:
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="Sesión revocada o token no vigente. Inicie sesión nuevamente.",
            )

    except HTTPException:
        raise
    except Exception:
        # Retry with fresh client connection in case of socket drop
        try:
            global _session_client
            if _session_client:
                _session_client.close()
            _session_client = None
            retry_client = get_session_client()
            retry_resp = retry_client.get(f"/internal/auth/session-status/{user_id}")
            if retry_resp.status_code == 200:
                s_info = retry_resp.json()
                if s_info.get("status") != "ACTIVE" or token_version is None or token_version != s_info.get("token_version", 1):
                    raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Sesión revocada.")
            else:
                raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Error de verificación.")
        except HTTPException:
            raise
        except Exception:
            raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Servicio de autenticación no disponible.")

    return payload


def verify_bearer_token_optional(authorization: Optional[str] = Header(None)) -> Optional[dict]:
    """Valida el token Bearer cuando esta presente; retorna None si no se envio cabecera."""
    if not authorization:
        return None
    return verify_bearer_token(authorization=authorization)


def require_media_access(token_payload: Optional[dict]) -> None:
    """En modo nube/protegido exige token valido antes de entregar archivos clinicos privados."""
    if settings.MEDIA_REQUIRE_AUTH and token_payload is None:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Autenticacion requerida para acceder a archivos clinicos privados.",
        )


def check_dentist_write_subscription(user_id: str) -> None:
    """HU0038 / O-082: Bloqueo estricto de operaciones de escritura para odontólogos con membresía vencida / modo solo lectura"""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    try:
        with httpx.Client(timeout=3.0) as client:
            resp = client.get(
                f"{settings.SUBSCRIPTION_SERVICE_URL}/internal/subscriptions/by-user/{user_id}",
                headers=headers,
            )
            if resp.status_code == 200:
                data = resp.json()
                if data.get("is_read_only") is True or data.get("is_active") is False:
                    raise HTTPException(
                        status_code=status.HTTP_403_FORBIDDEN,
                        detail={
                            "error_code": "MEMBERSHIP_EXPIRED",
                            "code": "MEMBERSHIP_EXPIRED",
                            "message": "Membresía vencida: Su período de prueba o suscripción ha finalizado. La cuenta se encuentra en modo solo lectura.",
                            "detail": "Membresía vencida: Su período de prueba o suscripción ha finalizado. La cuenta se encuentra en modo solo lectura.",
                            "is_read_only": True,
                        },
                        headers={"X-Error-Code": "MEMBERSHIP_EXPIRED"},
                    )
    except HTTPException:
        raise
    except Exception:
        pass
