"""HU0006: Recuperación de Contraseña y Verificación OTP - Integration Tests (Migrated to QA Stack)"""
import os
import json
import random
import uuid
import httpx
import os as _os, sys as _sys
_REPO_ROOT = _os.path.dirname(_os.path.dirname(_os.path.abspath(__file__)))
if _REPO_ROOT not in _sys.path:
    _sys.path.insert(0, _REPO_ROOT)
from tests.qa_env import get_qa_test_password
import pytest

from tests.qa_safety_guard import verify_gateway_url, verify_environment_flag, clean_qa_user

GATEWAY_BASE_URL = os.getenv("GATEWAY_TEST_URL", "http://localhost:8005")
verify_environment_flag()
verify_gateway_url(GATEWAY_BASE_URL)


@pytest.fixture
def client():
    with httpx.Client(base_url=GATEWAY_BASE_URL, timeout=10.0) as c:
        yield c


def _create_test_dentist(client, email, password, clinic_name="Clínica Dental Recuperación"):
    cop_number = f"{random.randint(100000, 999999)}"
    pdf_content = b"%PDF-1.4\n1 0 obj\n<<\n/Type /Catalog\n>>\nendobj\ntrailer\n<<\n>>\n%%EOF"
    files = {"credential_file": ("colegiatura_cop.pdf", pdf_content, "application/pdf")}
    schedules = [
        {"day_of_week": 1, "interval_index": 1, "opening_time": "08:00", "closing_time": "18:00", "is_closed": False}
    ]
    form_data = {
        "email": email,
        "password": password,
        "first_name": "Carlos",
        "last_name": "Recuperador",
        "cop_number": cop_number,
        "phone": "+51962000111",
        "clinic_name": clinic_name,
        "clinic_address": "Jr. 28 de Julio 850",
        "clinic_city": "Huánuco",
        "clinic_district": "Huánuco",
        "clinic_reference": "Frente a la plaza",
        "clinic_latitude": -9.9306,
        "clinic_longitude": -76.2422,
        "schedules_json": json.dumps(schedules),
        "consent_accepted": True,
        "consent_version": "1.0",
    }
    headers = {"Idempotency-Key": f"idem-recov-{uuid.uuid4().hex[:16]}"}
    resp = client.post(
        "/api/v1/registration/dentist",
        data=form_data,
        files=files,
        headers=headers,
    )
    assert resp.status_code == 201, f"Setup failed: {resp.text}"
    return resp.json()


def test_hu0006_ca3_request_otp_success(client):
    """HU0006 - CA3: Request 6-digit OTP for registered dentist email.

    Generates a secure 15-minute expiration OTP code.
    """
    unique_id = uuid.uuid4().hex[:6]
    dentist_email = f"dr.recovery.{unique_id}@dentiscan.pe"
    original_pass = "DentistPass2026!"

    try:
        # 1. Register a dentist first
        _create_test_dentist(client, dentist_email, original_pass)

        # 2. Request OTP
        req_resp = client.post(
            "/api/v1/auth/forgot-password",
            json={"email": dentist_email},
        )
        assert req_resp.status_code == 200, f"Expected 200, got: {req_resp.text}"
        data = req_resp.json()
        assert data["status"] == "success"
        assert "código de verificación" in data["message"].lower()
        assert data["email"] == dentist_email
        assert data["dev_otp"] is not None
        assert len(data["dev_otp"]) == 6
        assert data["expires_in_minutes"] == 15
    finally:
        clean_qa_user(dentist_email)


def test_hu0006_ca4_five_failed_attempts_locks_recovery(client):
    """HU0006 - CA4: 5 consecutive failed OTP entries triggers temporal lockout (HTTP 423 Locked)."""
    unique_id = uuid.uuid4().hex[:6]
    dentist_email = f"dr.lockout.{unique_id}@dentiscan.pe"
    original_pass = "DentistPass2026!"

    try:
        _create_test_dentist(client, dentist_email, original_pass)

        # Request OTP
        req_resp = client.post(
            "/api/v1/auth/forgot-password",
            json={"email": dentist_email},
        )
        assert req_resp.status_code == 200

        # 4 failed attempts -> 400 Bad Request with remaining attempts
        for attempt in range(1, 5):
            fail_resp = client.post(
                "/api/v1/auth/verify-otp",
                json={"email": dentist_email, "otp": "000000"},
            )
            assert fail_resp.status_code == 400, f"Attempt {attempt} expected 400, got {fail_resp.status_code}"
            assert f"restantes: {5 - attempt}" in fail_resp.json()["detail"]

        # 5th failed attempt -> 423 Locked
        fifth_resp = client.post(
            "/api/v1/auth/verify-otp",
            json={"email": dentist_email, "otp": "000000"},
        )
        assert fifth_resp.status_code == 423, f"Expected 423 on 5th attempt, got {fifth_resp.status_code}"
        assert "bloqueado" in fifth_resp.json()["detail"].lower()

        # Subsequent attempt is also locked
        sixth_resp = client.post(
            "/api/v1/auth/verify-otp",
            json={"email": dentist_email, "otp": "000000"},
        )
        assert sixth_resp.status_code == 423
    finally:
        clean_qa_user(dentist_email)


def test_hu0006_ca1_and_ca2_successful_recovery_and_data_integrity(client):
    """HU0006 - CA1 & CA2: Correct OTP resets password with Argon2id.

    Login with new password succeeds and preserves professional and clinic data intact.
    Login with old password fails.
    """
    unique_id = uuid.uuid4().hex[:6]
    dentist_email = f"dr.complete.{unique_id}@dentiscan.pe"
    old_password = get_qa_test_password("QA_TEST_DENTIST_PASSWORD")
    new_password = get_qa_test_password("QA_TEST_DENTIST_PASSWORD_NEW")
    clinic_name = f"Clínica Especializada {unique_id}"

    try:
        # 1. Register Dentist
        reg_data = _create_test_dentist(client, dentist_email, old_password, clinic_name)
        assert reg_data["user_id"] is not None

        # 2. Request OTP
        req_resp = client.post(
            "/api/v1/auth/forgot-password",
            json={"email": dentist_email},
        )
        assert req_resp.status_code == 200
        otp = req_resp.json()["dev_otp"]
        assert otp is not None

        # 3. Verify OTP
        verify_resp = client.post(
            "/api/v1/auth/verify-otp",
            json={"email": dentist_email, "otp": otp},
        )
        assert verify_resp.status_code == 200
        reset_token = verify_resp.json()["reset_token"]
        assert reset_token.startswith("rst_")

        # 4. Reset Password (CA1)
        reset_resp = client.post(
            "/api/v1/auth/reset-password",
            json={
                "email": dentist_email,
                "reset_token": reset_token,
                "new_password": new_password,
            },
        )
        assert reset_resp.status_code == 200
        assert "exitosamente" in reset_resp.json()["message"].lower()

        # 5. Old password MUST fail (CA2)
        old_login = client.post(
            "/api/v1/auth/login",
            json={"email": dentist_email, "password": old_password},
        )
        assert old_login.status_code == 401

        # 6. New password MUST succeed (CA2)
        new_login = client.post(
            "/api/v1/auth/login",
            json={"email": dentist_email, "password": new_password},
        )
        assert new_login.status_code == 200
        login_data = new_login.json()
        assert login_data["user"]["email"] == dentist_email
        assert login_data["user"]["role"] == "DENTIST"
        new_access_token = login_data["access_token"]

        # 7. Check Data Integrity: Professional & Clinic profile intact (CA2)
        me_resp = client.get(
            "/api/v1/auth/me",
            headers={"Authorization": f"Bearer {new_access_token}"},
        )
        assert me_resp.status_code == 200
        me_data = me_resp.json()
        assert me_data["professional"]["first_name"] == "Carlos"
        assert me_data["professional"]["last_name"] == "Recuperador"
        assert me_data["clinic"]["name"] == clinic_name
    finally:
        clean_qa_user(dentist_email)
