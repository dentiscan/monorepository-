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
