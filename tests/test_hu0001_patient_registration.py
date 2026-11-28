"""
HU0001: Registro del Paciente - Automated Integration Tests (Migrated to QA Stack)
Verifies official acceptance criteria CA1, CA2, CA3, CA4 from Excel:
- CA1 (Éxito): Cuenta creada con datos válidos y consentimiento.
- CA2 (Validación): Bloqueo si omite consentimiento informado.
- CA3 (Duplicidad): Mensaje "Correo ya registrado" si el email ya existe.
- CA4 (Navegación): Generación de tokens y datos de perfil para onboarding/dashboard.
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


def test_hu0001_ca1_successful_patient_registration():
    """CA1: Dado que el paciente ingresa datos válidos y marca el consentimiento,
    cuando presiona registrar, entonces se crea su cuenta exitosamente."""
    unique_suffix = uuid.uuid4().hex[:8]
    email = f"paciente_{unique_suffix}@example.com"
    payload = {
        "full_name": "Anthony Loarte Paciente",
        "email": email,
        "password": get_qa_test_password("QA_TEST_PATIENT_PASSWORD"),
        "phone": "+51 987654321",
        "consent_accepted": True,
        "consent_version": "1.0",
    }

    try:
        response = requests.post(f"{GATEWAY_URL}/api/v1/registration/patient", json=payload)
        assert response.status_code == 201, f"Expected 201 Created, got {response.status_code}: {response.text}"
        data = response.json()

        assert data["status"] == "success"
        assert data["email"] == email.lower()
        assert data["role"] == "PATIENT"
        assert "access_token" in data
        assert "patient" in data
        assert data["patient"]["full_name"] == "Anthony Loarte Paciente"
        assert data["patient"]["consent_accepted"] is True
        assert data["patient"].get("clinic_id") is None
        assert data["patient"].get("clinic_name") is None
    finally:
        clean_qa_user(email)


def test_hu0001_ca2_missing_consent_validation():
    """CA2: Dado que el paciente intenta registrarse,
    cuando omite aceptar el consentimiento informado,
    entonces el botón/sistema rechaza el registro y muestra una advertencia."""
    unique_suffix = uuid.uuid4().hex[:8]
    email = f"paciente_noconsent_{unique_suffix}@example.com"
    payload = {
        "full_name": "Juan Perez Sin Consentimiento",
        "email": email,
        "password": get_qa_test_password("QA_TEST_PATIENT_PASSWORD"),
        "consent_accepted": False,
    }

    try:
        response = requests.post(f"{GATEWAY_URL}/api/v1/registration/patient", json=payload)
        assert response.status_code == 400, f"Expected 400 Bad Request, got {response.status_code}: {response.text}"
        data = response.json()
        assert "consentimiento" in data.get("detail", "").lower()
    finally:
        clean_qa_user(email)


def test_hu0001_ca3_duplicate_email_validation():
    """CA3: Dado que el correo ya existe,
    cuando intenta registrarse,
    entonces el sistema muestra un mensaje de 'Correo ya registrado'."""
    unique_suffix = uuid.uuid4().hex[:8]
    email = f"paciente_dup_{unique_suffix}@example.com"
    payload = {
        "full_name": "Maria Lopez",
        "email": email,
        "password": get_qa_test_password("QA_TEST_PATIENT_PASSWORD"),
        "consent_accepted": True,
    }

    try:
        # First registration -> success
        resp1 = requests.post(f"{GATEWAY_URL}/api/v1/registration/patient", json=payload)
        assert resp1.status_code == 201

        # Second registration with same email -> 409 Conflict
        resp2 = requests.post(f"{GATEWAY_URL}/api/v1/registration/patient", json=payload)
        assert resp2.status_code == 409, f"Expected 409 Conflict, got {resp2.status_code}: {resp2.text}"
        data2 = resp2.json()
        assert "correo ya registrado" in data2.get("detail", "").lower()
    finally:
        clean_qa_user(email)


def test_hu0001_ca4_token_generation_for_navigation():
    """CA4: Dado que el registro es exitoso,
    cuando finaliza la carga,
    entonces la app recibe sesión y credenciales seguras para onboarding/dashboard."""
    unique_suffix = uuid.uuid4().hex[:8]
    email = f"paciente_nav_{unique_suffix}@example.com"
    payload = {
        "full_name": "Carlos Gomez",
        "email": email,
        "password": get_qa_test_password("QA_TEST_PATIENT_PASSWORD"),
        "consent_accepted": True,
    }

    try:
        response = requests.post(f"{GATEWAY_URL}/api/v1/registration/patient", json=payload)
        assert response.status_code == 201
        data = response.json()

        token = data["access_token"]
        assert token and len(token) > 20

        # Test /me with the generated token
        me_resp = requests.get(
            f"{GATEWAY_URL}/api/v1/auth/me",
            headers={"Authorization": f"Bearer {token}"},
        )
        assert me_resp.status_code == 200
        me_data = me_resp.json()
        assert me_data["user"]["role"] == "PATIENT"
        assert me_data["patient"]["full_name"] == "Carlos Gomez"
    finally:
        clean_qa_user(email)
