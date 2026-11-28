"""Integration tests for HU0004 (Dentist Login) and HU0041 (Secure Logout). (Migrated to QA Stack)

HU0004 Acceptance Criteria:
- CA1: Éxito — Odontólogo ingresa credenciales válidas y accede al panel clínico.
- CA2: Validación de rol — Sistema identifica rol DENTIST y emite claims correspondientes.
- CA3: Error de conexión / credenciales — Respuestas controladas HTTP 401 / validación.
- CA4: Persistencia — Token JWT permite consultas continuas y renovación.

HU0041 Acceptance Criteria:
- CA1: Cierre exitoso — Invalida sesión local y rechaza solicitudes sin token.
- CA2: Protección de datos — Solicitud sin autorización rechazada con HTTP 401.
- CA3: Remember Me / Tokens seguros — Cifrado y separación de credenciales.
- CA4: Sesión expirada — Token vencido o alterado denegado con HTTP 401.
"""
import os as _os, sys as _sys
_REPO_ROOT = _os.path.dirname(_os.path.dirname(_os.path.abspath(__file__)))
if _REPO_ROOT not in _sys.path:
    _sys.path.insert(0, _REPO_ROOT)
from tests.qa_env import build_forged_test_jwt, get_qa_test_password

import os
import json
import uuid
import pytest
import httpx

from tests.qa_safety_guard import verify_gateway_url, verify_environment_flag, clean_qa_user

GATEWAY_BASE_URL = os.getenv("GATEWAY_TEST_URL", "http://localhost:8005")
verify_environment_flag()
verify_gateway_url(GATEWAY_BASE_URL)


@pytest.fixture
def unique_dentist_credentials():
    uid = uuid.uuid4().hex[:6]
    cop_num = f"{(hash(uid) % 80000) + 10000}"
    creds = {
        "email": f"dr.auth.{uid}@dentiscan.pe",
        "password": get_qa_test_password("QA_TEST_DENTIST_PASSWORD"),
        "first_name": "Valeria",
        "last_name": f"Perez {uid.capitalize()}",
        "cop_number": cop_num,
        "clinic_name": f"Clinica Dental {uid.capitalize()}",
        "clinic_address": "Av. Javier Prado Este 2465",
        "clinic_latitude": -12.0865,
        "clinic_longitude": -77.0012,
    }
    try:
        yield creds
    finally:
        clean_qa_user(creds["email"])


def register_dentist(client: httpx.Client, creds: dict) -> dict:
    """Helper to register a dentist via HU0002 Saga flow."""
    pdf_content = b"%PDF-1.4\n1 0 obj\n<<\n/Type /Catalog\n>>\nendobj\ntrailer\n<<\n>>\n%%EOF"
    files = {
        "credential_file": ("colegiatura_cop.pdf", pdf_content, "application/pdf")
    }
    schedules = [
        {"day_of_week": 1, "interval_index": 1, "opening_time": "08:00", "closing_time": "18:00", "is_closed": False},
        {"day_of_week": 7, "interval_index": 1, "opening_time": None, "closing_time": None, "is_closed": True},
    ]
    data = {
        "email": creds["email"],
        "password": creds["password"],
        "first_name": creds["first_name"],
        "last_name": creds["last_name"],
        "cop_number": creds["cop_number"],
        "phone": "+51999888777",
        "clinic_name": creds["clinic_name"],
        "clinic_address": creds["clinic_address"],
        "clinic_city": "Lima",
        "clinic_district": "San Borja",
        "clinic_latitude": creds["clinic_latitude"],
        "clinic_longitude": creds["clinic_longitude"],
        "schedules_json": json.dumps(schedules),
        "consent_accepted": True,
        "consent_version": "1.0",
    }
    headers = {"Idempotency-Key": f"idem-{uuid.uuid4().hex[:16]}"}
    res = client.post(
        f"{GATEWAY_BASE_URL}/api/v1/registration/dentist",
        data=data,
        files=files,
        headers=headers,
        timeout=15.0,
    )
    assert res.status_code == 201, f"Registration failed: {res.text}"
    return res.json()


def test_hu0004_ca1_successful_dentist_login(unique_dentist_credentials):
    """HU0004 CA1: Inicio de sesión correcto de odontólogo con credenciales válidas."""
    with httpx.Client(timeout=10.0) as client:
        register_dentist(client, unique_dentist_credentials)

        login_payload = {
            "email": unique_dentist_credentials["email"],
            "password": unique_dentist_credentials["password"],
        }
        res = client.post(f"{GATEWAY_BASE_URL}/api/v1/auth/login", json=login_payload)

        assert res.status_code == 200
        body = res.json()
        assert "access_token" in body
        assert body["token_type"] == "bearer"
        assert body["dashboard_access_allowed"] is True
        assert body["user"]["role"] == "DENTIST"
        assert body["user"]["email"] == unique_dentist_credentials["email"].lower()


def test_hu0004_ca2_dentist_role_validation(unique_dentist_credentials):
    """HU0004 CA2: Validación de rol — el odontólogo recibe datos clínicos y rol DENTIST."""
    with httpx.Client(timeout=10.0) as client:
        register_dentist(client, unique_dentist_credentials)

        # Login
        login_res = client.post(
            f"{GATEWAY_BASE_URL}/api/v1/auth/login",
            json={
                "email": unique_dentist_credentials["email"],
                "password": unique_dentist_credentials["password"],
            },
        )
        token = login_res.json()["access_token"]

        # Call /api/v1/auth/me with bearer token
        me_res = client.get(
            f"{GATEWAY_BASE_URL}/api/v1/auth/me",
            headers={"Authorization": f"Bearer {token}"},
        )
        assert me_res.status_code == 200
        me_data = me_res.json()

        assert me_data["user"]["role"] == "DENTIST"
        assert "professional" in me_data
        assert me_data["professional"]["cop_number"] == unique_dentist_credentials["cop_number"]
        assert "clinic" in me_data
        assert me_data["clinic"]["name"] == unique_dentist_credentials["clinic_name"]


def test_hu0004_ca3_invalid_credentials_controlled_response(unique_dentist_credentials):
    """HU0004 CA3: Control de error ante credenciales incorrectas."""
    with httpx.Client(timeout=10.0) as client:
        register_dentist(client, unique_dentist_credentials)

        bad_login = {
            "email": unique_dentist_credentials["email"],
            "password": "invalid_probe_value_999",
        }
        res = client.post(f"{GATEWAY_BASE_URL}/api/v1/auth/login", json=bad_login)
        assert res.status_code == 401
        assert "Credenciales" in res.json()["detail"] or "invalid" in res.json()["detail"].lower()


def test_hu0004_ca4_session_persistence_with_valid_token(unique_dentist_credentials):
    """HU0004 CA4: Persistencia — token emitido permite acceso continuo al panel."""
    with httpx.Client(timeout=10.0) as client:
        register_dentist(client, unique_dentist_credentials)

        login_res = client.post(
            f"{GATEWAY_BASE_URL}/api/v1/auth/login",
            json={
                "email": unique_dentist_credentials["email"],
                "password": unique_dentist_credentials["password"],
            },
        )
        token = login_res.json()["access_token"]

        # Multiple queries simulate persistent session access
        for _ in range(3):
            res = client.get(
                f"{GATEWAY_BASE_URL}/api/v1/auth/me",
                headers={"Authorization": f"Bearer {token}"},
            )
            assert res.status_code == 200
            assert res.json()["user"]["role"] == "DENTIST"


def test_hu0041_ca1_ca2_logout_data_protection():
    """HU0041 CA1 y CA2: Protección de datos — sin token válido se deniega el acceso con 401."""
    with httpx.Client(timeout=10.0) as client:
        # Requesting protected endpoint without token
        res_no_auth = client.get(f"{GATEWAY_BASE_URL}/api/v1/auth/me")
        assert res_no_auth.status_code in [401, 403]

        # Requesting protected endpoint with invalid token format
        res_empty_auth = client.get(
            f"{GATEWAY_BASE_URL}/api/v1/auth/me",
            headers={"Authorization": "Bearer invalid_empty_token"},
        )
        assert res_empty_auth.status_code == 401


def test_hu0041_ca4_expired_or_forged_token_rejection():
    """HU0041 CA4: Rechazo inmediato de token expirado o firma corrupta."""
    with httpx.Client(timeout=10.0) as client:
        forged_token = build_forged_test_jwt()
        res = client.get(
            f"{GATEWAY_BASE_URL}/api/v1/auth/me",
            headers={"Authorization": f"Bearer {forged_token}"},
        )
        assert res.status_code == 401
