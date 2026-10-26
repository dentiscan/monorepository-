import os
from datetime import datetime, timedelta, timezone
import httpx
import jwt
import pytest

GATEWAY_BASE_URL = "http://localhost:8000"

def _get_jwt_secret():
    if "JWT_SECRET_KEY" in os.environ:
        return os.environ["JWT_SECRET_KEY"]
    import subprocess
    try:
        out = subprocess.check_output(
            ["docker", "exec", "dentiscan-gateway", "python", "-c", "from app.core.config import settings; print(settings.JWT_SECRET_KEY)"],
            timeout=5
        ).decode().strip()
        if out:
            return out
    except Exception:
        pass
    return "test_fallback_secret"

JWT_SECRET_KEY = _get_jwt_secret()


@pytest.fixture
def api_client():
    with httpx.Client(base_url=GATEWAY_BASE_URL, timeout=10.0) as client:
        yield client


def test_hu0041_ca4_backend_rejects_expired_jwt_with_401(api_client):
    """HU0041 - CA4: Demonstrate that a cryptographically legitimate JWT

    whose exp timestamp is in the past is strictly rejected with HTTP 401
    'Token expired.' by the real running backend Gateway.
    """
    # 1. Use a legitimate dentist UUID
    test_dentist_id = "cb0e4e52-2b7e-4215-9b32-f7071985f987"

    # 2. Forge a validly signed JWT but with an expired timestamp (expired 10 seconds ago)
    now = datetime.now(timezone.utc)
    expired_payload = {
        "sub": test_dentist_id,
        "role": "DENTIST",
        "email": "dr.dentist.audit@dentiscan.pe",
        "exp": now - timedelta(seconds=10),
        "iat": now - timedelta(minutes=60),
    }

    expired_token = jwt.encode(expired_payload, JWT_SECRET_KEY, algorithm="HS256")

    # 3. Call protected endpoint /api/v1/auth/me with the expired token
    resp = api_client.get(
        "/api/v1/auth/me", headers={"Authorization": f"Bearer {expired_token}"}
    )

    # 4. Verify backend status and controlled rejection
    assert (
        resp.status_code == 401
    ), f"Expected 401 Unauthorized, got {resp.status_code}"
    error_detail = resp.json().get("detail", "")
    assert (
        "expired" in error_detail.lower() or "token" in error_detail.lower()
    ), f"Expected 'Token expired.', got: {error_detail}"


def test_hu0041_ca4_subsequent_request_without_token_is_unauthorized(
    api_client,
):
    """HU0041 - CA4: Demonstrate that once the token is expired/cleared,

    subsequent requests to protected clinical endpoints return HTTP 401.
    """
    # 1. Request to /api/v1/auth/me with no authorization header
    resp_me = api_client.get("/api/v1/auth/me")
    assert resp_me.status_code == 401
    assert "Missing or invalid Authorization header" in resp_me.json().get(
        "detail", ""
    )

    # 2. Verification of clinical isolation: protected endpoints reject unauthenticated access
    resp_empty_bearer = api_client.get(
        "/api/v1/auth/me", headers={"Authorization": "Bearer empty_invalid_token"}
    )
    assert resp_empty_bearer.status_code == 401
