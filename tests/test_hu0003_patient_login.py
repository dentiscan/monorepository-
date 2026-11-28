"""
HU0003: Inicio de Sesión del Paciente - Automated Integration Tests (Migrated to QA Stack)
Verifies official acceptance criteria CA1, CA2, CA3, CA4 from Excel:
- CA1 (Éxito): Acceso con credenciales válidas al expediente privado.
- CA2 (Credenciales incorrectas): Clave errónea deniega acceso y alerta del error.
- CA3 (Bloqueo temporal): Falla 3 veces consecutivas -> Cuenta se bloquea temporalmente por seguridad.
- CA4 (Sesión segura): Genera token de seguridad encriptado y funcional.
"""
import os
import uuid
import os as _os, sys as _sys
_REPO_ROOT = _os.path.dirname(_os.path.dirname(_os.path.abspath(__file__)))
if _REPO_ROOT not in _sys.path:
    _sys.path.insert(0, _REPO_ROOT)
from tests.qa_env import get_qa_test_password
import pytest
import requests

from tests.qa_safety_guard import verify_gateway_url, verify_environment_flag, clean_qa_user

GATEWAY_URL = os.getenv("GATEWAY_TEST_URL", "http://localhost:8005")
verify_environment_flag()
verify_gateway_url(GATEWAY_URL)


@pytest.fixture
def active_patient():
    """Helper fixture to create an active patient account in QA and clean it on teardown."""
    unique_suffix = uuid.uuid4().hex[:8]
    email = f"patient_login_{unique_suffix}@example.com"
    password = get_qa_test_password("QA_TEST_PATIENT_PASSWORD")
    payload = {
        "full_name": f"Paciente Test {unique_suffix}",
        "email": email,
        "password": password,
        "phone": "+51 912345678",
        "consent_accepted": True,
    }
    resp = requests.post(f"{GATEWAY_URL}/api/v1/registration/patient", json=payload)
    assert resp.status_code == 201, f"Setup failed: {resp.text}"
    try:
        yield {"email": email, "password": password, "full_name": payload["full_name"]}
    finally:
        clean_qa_user(email)


def test_hu0003_ca1_successful_patient_login(active_patient):
    """CA1: Dado que el paciente tiene cuenta activa,
    cuando ingresa correo y clave correctos,
    entonces accede a su expediente privado."""
    login_resp = requests.post(
        f"{GATEWAY_URL}/api/v1/auth/login",
        json={"email": active_patient["email"], "password": active_patient["password"]},
    )
    assert login_resp.status_code == 200, f"Expected 200 OK, got {login_resp.status_code}: {login_resp.text}"
    data = login_resp.json()

    assert "access_token" in data
    assert data["user"]["role"] == "PATIENT"
    assert data["dashboard_access_allowed"] is True
    assert data["patient"] is not None
    assert data["patient"]["full_name"] == active_patient["full_name"]
    assert data["patient"].get("clinic_id") is None
    assert data["patient"].get("clinic_name") is None


def test_hu0003_ca2_invalid_credentials_denial(active_patient):
    """CA2: Dado que el paciente está en el login,
    cuando ingresa una clave errónea,
    entonces el sistema deniega el acceso y alerta del error."""
    login_resp = requests.post(
        f"{GATEWAY_URL}/api/v1/auth/login",
        json={"email": active_patient["email"], "password": "invalid_probe_value_999"},
    )
    assert login_resp.status_code == 401, f"Expected 401 Unauthorized, got {login_resp.status_code}: {login_resp.text}"
    data = login_resp.json()
    detail = data.get("detail", "").lower()
    assert "incorrectas" in detail or "inválidas" in detail


def test_hu0003_ca3_temporal_lockout_after_3_failures(active_patient):
    """CA3: Dado que el paciente olvida su clave,
    cuando falla 3 veces consecutivas,
    entonces su cuenta se bloquea por seguridad temporalmente."""
    email = active_patient["email"]

    # Attempt 1: Failed
    r1 = requests.post(f"{GATEWAY_URL}/api/v1/auth/login", json={"email": email, "password": "invalid_probe_1"})
    assert r1.status_code == 401
    assert "1/3" in r1.json().get("detail", "")

    # Attempt 2: Failed
    r2 = requests.post(f"{GATEWAY_URL}/api/v1/auth/login", json={"email": email, "password": "invalid_probe_2"})
    assert r2.status_code == 401
    assert "2/3" in r2.json().get("detail", "")

    # Attempt 3: Failed -> triggers temporary lockout
    r3 = requests.post(f"{GATEWAY_URL}/api/v1/auth/login", json={"email": email, "password": "invalid_probe_3"})
    assert r3.status_code in (401, 423, 403), f"Expected lockout status, got {r3.status_code}"
    detail3 = r3.json().get("detail", "").lower()
    assert "bloqueada temporalmente" in detail3 or "3 intentos" in detail3

    # Attempt 4 (even with correct password): Access is denied due to security lockout
    r4 = requests.post(f"{GATEWAY_URL}/api/v1/auth/login", json={"email": email, "password": active_patient["password"]})
    assert r4.status_code in (423, 403), f"Expected lockout 423/403, got {r4.status_code}"
    assert "bloqueada temporalmente" in r4.json().get("detail", "").lower()


def test_hu0003_ca4_secure_encrypted_token(active_patient):
    """CA4: Dado que la sesión inicia,
    cuando el paciente ingresa a la app,
    entonces se genera un token de seguridad encriptado."""
    login_resp = requests.post(
        f"{GATEWAY_URL}/api/v1/auth/login",
        json={"email": active_patient["email"], "password": active_patient["password"]},
    )
    assert login_resp.status_code == 200
    data = login_resp.json()

    token = data["access_token"]
    assert isinstance(token, str)
    # JWT consists of three base64url segments separated by dots
    segments = token.split(".")
    assert len(segments) == 3, "Token must be a valid 3-part encrypted JWT"

    # Verify authorization header works with Gateway /me
    auth_header = {"Authorization": f"Bearer {token}"}
    me_resp = requests.get(f"{GATEWAY_URL}/api/v1/auth/me", headers=auth_header)
    assert me_resp.status_code == 200
    me_data = me_resp.json()
    assert me_data["user"]["email"] == active_patient["email"].lower()
    assert me_data["user"]["role"] == "PATIENT"
