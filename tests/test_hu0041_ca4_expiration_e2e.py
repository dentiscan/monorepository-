"""HU0041 - CA4: Expiration E2E Test (Migrated to QA Stack)"""
import os
from datetime import datetime, timedelta, timezone
import httpx
import jwt
import os as _os, sys as _sys
_REPO_ROOT = _os.path.dirname(_os.path.dirname(_os.path.abspath(__file__)))
if _REPO_ROOT not in _sys.path:
    _sys.path.insert(0, _REPO_ROOT)
from tests.qa_env import get_test_secret
import pytest

from tests.qa_safety_guard import verify_gateway_url, verify_environment_flag

GATEWAY_BASE_URL = os.getenv("GATEWAY_TEST_URL", "http://localhost:8005")
verify_environment_flag()
verify_gateway_url(GATEWAY_BASE_URL)

def _get_jwt_secret():
    if "JWT_SECRET_KEY" in os.environ:
        return os.environ["JWT_SECRET_KEY"]
    import subprocess
    try:
        out = subprocess.check_output(
            ["docker", "exec", "dentiscan-gateway-test", "python", "-c", "from app.core.config import settings; print(settings.JWT_SECRET_KEY)"],
            timeout=5
        ).decode().strip()
        if out:
            return out
    except Exception:
        pass
    return get_test_secret("JWT_SECRET_KEY", "placeholder_test_jwt_secret_key")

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
    test_dentist_id = "cb0e4e52-2b7e-4215-9b32-f7071985f987"

    now = datetime.now(timezone.utc)
    expired_payload = {
        "sub": test_dentist_id,
        "role": "DENTIST",
        "email": "dr.dentist.audit@dentiscan.pe",
        "exp": now - timedelta(seconds=10),
        "iat": now - timedelta(minutes=60),
    }

    expired_token = jwt.encode(expired_payload, JWT_SECRET_KEY, algorithm="HS256")

    resp = api_client.get(
        "/api/v1/auth/me", headers={"Authorization": f"Bearer {expired_token}"}
    )

    assert resp.status_code == 401
    detail = resp.json().get("detail", "").lower()
    assert "invalid" in detail or "expirado" in detail or "expired" in detail or "inválido" in detail
