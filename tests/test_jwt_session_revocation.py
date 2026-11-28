"""Automated test suite for immediate JWT access token and refresh token revocation. (Migrated to QA Stack)

Verifies:
1. Access token is valid and accepted by protected endpoints before revocation.
2. After session revocation or password reset, previous access tokens are IMMEDIATELY rejected (HTTP 401).
3. Previous refresh tokens are rejected by /api/v1/auth/refresh after revocation (HTTP 401).
4. New access tokens obtained after relogin are accepted (HTTP 200).
5. Rotated refresh tokens can be exchanged successfully.
"""

import os
import uuid
import pytest
import httpx
import subprocess

from tests.qa_safety_guard import (
    verify_gateway_url,
    verify_environment_flag,
    clean_qa_user,
    QA_CONTAINER,
    QA_DB_NAME
)

GATEWAY_BASE_URL = os.getenv("GATEWAY_TEST_URL", "http://localhost:8005")
verify_environment_flag()
verify_gateway_url(GATEWAY_BASE_URL)


@pytest.fixture
def test_client():
    with httpx.Client(base_url=GATEWAY_BASE_URL, timeout=10.0) as client:
        yield client


@pytest.fixture
def ephemeral_patient_user(test_client):
    """Creates a temporary patient user for revocation tests and cleans it up from QA DB."""
    uid = uuid.uuid4().hex[:8]
    email = f"patient.revoc.{uid}@example.com"
    password = f"P@ssw0rd{uid.capitalize()}!"
    payload = {
        "email": email,
        "password": password,
        "full_name": f"Paciente Test {uid}",
        "phone": "+51987654321",
        "consent_accepted": True,
        "consent_version": "1.0",
    }
    resp = test_client.post("/api/v1/registration/patient", json=payload)
    assert resp.status_code == 201, f"Failed to register test patient: {resp.text}"
    data = resp.json()
    try:
        yield {
            "email": email,
            "password": password,
            "user_id": data["user_id"],
            "access_token": data["access_token"],
            "refresh_token": data["refresh_token"],
        }
    finally:
        clean_qa_user(email)


def test_01_access_token_valid_before_revocation(test_client, ephemeral_patient_user):
    """Verifica que el access token inicial es aceptado por los endpoints protegidos."""
    token = ephemeral_patient_user["access_token"]
    headers = {"Authorization": f"Bearer {token}"}

    resp = test_client.get("/api/v1/auth/me", headers=headers)
    assert resp.status_code == 200
    data = resp.json()
    assert data["user"]["email"] == ephemeral_patient_user["email"]


def test_02_access_token_rejected_immediately_after_revocation(test_client, ephemeral_patient_user):
    """Verifica que tras llamar a revoke-sessions, el access token previo es rechazado de inmediato."""
    old_token = ephemeral_patient_user["access_token"]
    headers = {"Authorization": f"Bearer {old_token}"}

    # 1. Access token works before revocation
    resp_before = test_client.get("/api/v1/auth/me", headers=headers)
    assert resp_before.status_code == 200

    # 2. Revoke all active sessions
    revoke_resp = test_client.post("/api/v1/auth/revoke-sessions", headers=headers)
    assert revoke_resp.status_code == 200
    assert "revocadas exitosamente" in revoke_resp.json()["message"]

    # 3. Old access token MUST be rejected immediately (HTTP 401)
    resp_after = test_client.get("/api/v1/auth/me", headers=headers)
    assert resp_after.status_code == 401
    assert "revocada" in resp_after.json()["detail"].lower()


def test_03_refresh_token_rejected_after_revocation(test_client, ephemeral_patient_user):
    """Verifica que tras la revocación, el refresh token previo es rechazado con HTTP 401."""
    old_token = ephemeral_patient_user["access_token"]
    old_refresh = ephemeral_patient_user["refresh_token"]
    headers = {"Authorization": f"Bearer {old_token}"}

    # 1. Revoke all active sessions
    revoke_resp = test_client.post("/api/v1/auth/revoke-sessions", headers=headers)
    assert revoke_resp.status_code == 200

    # 2. Attempt to refresh with the revoked refresh token
    refresh_resp = test_client.post("/api/v1/auth/refresh", json={"refresh_token": old_refresh})
    assert refresh_resp.status_code == 401
    assert "revocado" in refresh_resp.json()["detail"].lower() or "inválido" in refresh_resp.json()["detail"].lower()


def test_04_new_tokens_accepted_after_relogin(test_client, ephemeral_patient_user):
    """Verifica que tras la revocación, un nuevo login emite un nuevo token válido y un nuevo refresh token funcional."""
    old_token = ephemeral_patient_user["access_token"]
    headers = {"Authorization": f"Bearer {old_token}"}

    # 1. Revoke active sessions
    revoke_resp = test_client.post("/api/v1/auth/revoke-sessions", headers=headers)
    assert revoke_resp.status_code == 200

    # 2. Login to obtain new tokens (with incremented token_version)
    login_resp = test_client.post("/api/v1/auth/login", json={
        "email": ephemeral_patient_user["email"],
        "password": ephemeral_patient_user["password"]
    })
    assert login_resp.status_code == 200
    new_data = login_resp.json()
    new_access = new_data["access_token"]
    new_refresh = new_data["refresh_token"]

    # 2. Verify new access token is accepted
    me_resp = test_client.get("/api/v1/auth/me", headers={"Authorization": f"Bearer {new_access}"})
    assert me_resp.status_code == 200
    assert me_resp.json()["user"]["email"] == ephemeral_patient_user["email"]

    # 3. Verify new refresh token can be exchanged
    rf_resp = test_client.post("/api/v1/auth/refresh", json={"refresh_token": new_refresh})
    assert rf_resp.status_code == 200
    rotated_data = rf_resp.json()
    assert "access_token" in rotated_data
    assert "refresh_token" in rotated_data

    # 4. Verify newly rotated access token is functional
    rotated_access = rotated_data["access_token"]
    me_rotated = test_client.get("/api/v1/auth/me", headers={"Authorization": f"Bearer {rotated_access}"})
    assert me_rotated.status_code == 200


def test_05_revocation_on_password_reset_flow(test_client):
    """Verifica que el flujo oficial de recuperación de contraseña invalida todos los tokens anteriores."""
    uid = uuid.uuid4().hex[:8]
    email = f"pwd.reset.{uid}@example.com"
    orig_pass = f"OrigPass{uid}#1"
    new_pass = f"NewPass{uid}#2"

    try:
        # 1. Register user
        reg_resp = test_client.post("/api/v1/registration/patient", json={
            "email": email,
            "password": orig_pass,
            "full_name": f"User Reset {uid}",
            "phone": "+51987654321",
            "consent_accepted": True,
            "consent_version": "1.0",
        })
        assert reg_resp.status_code == 201
        old_access_token = reg_resp.json()["access_token"]
        old_refresh_token = reg_resp.json()["refresh_token"]

        # Confirm old access token works
        assert test_client.get("/api/v1/auth/me", headers={"Authorization": f"Bearer {old_access_token}"}).status_code == 200

        # 2. Execute password reset flow
        forgot_resp = test_client.post("/api/v1/auth/forgot-password", json={"email": email})
        assert forgot_resp.status_code == 200
        otp = forgot_resp.json().get("dev_otp")
        if not otp:
            # Fetch OTP directly from QA DB in case dev_otp is omitted
            db_otp = subprocess.run(
                ["docker", "exec", "-i", QA_CONTAINER, "psql", "-U", "dentiscan_test_admin", "-d", QA_DB_NAME, "-t", "-A", "-c",
                 f"SELECT otp_code_dev FROM identity_schema.password_reset_otps WHERE email = '{email}' AND is_used = false ORDER BY created_at DESC LIMIT 1;"],
                capture_output=True, text=True
            )
            otp = db_otp.stdout.strip()

        verify_otp_resp = test_client.post("/api/v1/auth/verify-otp", json={"email": email, "otp": otp})
        assert verify_otp_resp.status_code == 200
        reset_token = verify_otp_resp.json()["reset_token"]

        reset_resp = test_client.post("/api/v1/auth/reset-password", json={
            "email": email,
            "reset_token": reset_token,
            "new_password": new_pass,
        })
        assert reset_resp.status_code == 200

        # 3. Assert old access token is REJECTED
        old_token_check = test_client.get("/api/v1/auth/me", headers={"Authorization": f"Bearer {old_access_token}"})
        assert old_token_check.status_code == 401

        # 4. Assert old refresh token is REJECTED
        old_refresh_check = test_client.post("/api/v1/auth/refresh", json={"refresh_token": old_refresh_token})
        assert old_refresh_check.status_code == 401

        # 5. Assert login with old password fails
        assert test_client.post("/api/v1/auth/login", json={"email": email, "password": orig_pass}).status_code == 401

        # 6. Assert login with new password succeeds and new access token works
        login_new = test_client.post("/api/v1/auth/login", json={"email": email, "password": new_pass})
        assert login_new.status_code == 200
        new_access = login_new.json()["access_token"]
        assert test_client.get("/api/v1/auth/me", headers={"Authorization": f"Bearer {new_access}"}).status_code == 200
    finally:
        clean_qa_user(email)
