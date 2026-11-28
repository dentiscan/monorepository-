"""Integration tests for HU0062 / Figma O-039:
- Editar Perfil Clínico
- Carga de Fotografía Profesional
- Seguridad y Cambio de Contraseña
"""
import os as _os, sys as _sys
_REPO_ROOT = _os.path.dirname(_os.path.dirname(_os.path.abspath(__file__)))
if _REPO_ROOT not in _sys.path:
    _sys.path.insert(0, _REPO_ROOT)
from tests.qa_env import get_qa_test_password

import os
import json
import uuid
import pytest
import httpx
from tests.qa_safety_guard import verify_all_guards, clean_qa_user

GATEWAY_BASE_URL = os.environ.get("GATEWAY_QA_URL", "http://localhost:8005")
verify_all_guards(GATEWAY_BASE_URL)


@pytest.fixture
def unique_dentist_data():
    uid = uuid.uuid4().hex[:6]
    cop_num = f"{(hash(uid) % 80000) + 10000}"
    email = f"dr.o039.{uid}@dentiscan.pe"
    data = {
        "email": email,
        "password": get_qa_test_password("QA_TEST_DENTIST_PASSWORD"),
        "new_password": get_qa_test_password("QA_TEST_DENTIST_PASSWORD_NEW"),
        "first_name": "Valeria",
        "last_name": f"Castro {uid.capitalize()}",
        "cop_number": cop_num,
        "clinic_name": f"Dental Studio {uid.capitalize()}",
        "clinic_address": "Av. Las Palmeras 450",
    }
    yield data
    clean_qa_user(email)


def register_dentist(client: httpx.Client, data: dict) -> dict:
    pdf_content = b"%PDF-1.4\n1 0 obj\n<<\n/Type /Catalog\n>>\nendobj\ntrailer\n<<\n>>\n%%EOF"
    files = {
        "credential_file": ("colegiatura_cop.pdf", pdf_content, "application/pdf")
    }
    schedules = [
        {"day_of_week": 1, "interval_index": 1, "opening_time": "08:00", "closing_time": "18:00", "is_closed": False},
        {"day_of_week": 7, "interval_index": 1, "opening_time": None, "closing_time": None, "is_closed": True},
    ]
    reg_data = {
        "email": data["email"],
        "password": data["password"],
        "first_name": data["first_name"],
        "last_name": data["last_name"],
        "cop_number": data["cop_number"],
        "phone": "+51987654321",
        "clinic_name": data["clinic_name"],
        "clinic_address": data["clinic_address"],
        "clinic_city": "Lima",
        "clinic_district": "San Borja",
        "clinic_latitude": -12.0865,
        "clinic_longitude": -77.0012,
        "schedules_json": json.dumps(schedules),
        "consent_accepted": True,
        "consent_version": "1.0",
    }
    headers = {"Idempotency-Key": f"reg-{uuid.uuid4().hex}"}
    resp = client.post(
        f"{GATEWAY_BASE_URL}/api/v1/registration/dentist",
        data=reg_data,
        files=files,
        headers=headers,
    )
    assert resp.status_code == 201, f"Registration failed: {resp.text}"
    return resp.json()


def login_dentist(client: httpx.Client, email: str, password: str) -> str:
    resp = client.post(
        f"{GATEWAY_BASE_URL}/api/v1/auth/login",
        json={"email": email, "password": password},
    )
    assert resp.status_code == 200, f"Login failed: {resp.text}"
    return resp.json()["access_token"]


def test_hu0062_o039_profile_read_and_update(unique_dentist_data):
    with httpx.Client(timeout=15.0) as client:
        register_dentist(client, unique_dentist_data)
        token = login_dentist(client, unique_dentist_data["email"], unique_dentist_data["password"])
        headers = {"Authorization": f"Bearer {token}"}

        # 1. Get profile
        resp = client.get(f"{GATEWAY_BASE_URL}/api/v1/dentist/profile", headers=headers)
        assert resp.status_code == 200
        profile = resp.json()
        assert profile["cop_number"] == unique_dentist_data["cop_number"]
        assert profile["first_name"] == unique_dentist_data["first_name"]
        assert profile["last_name"] == unique_dentist_data["last_name"]

        # 2. Update profile (separate names, specialty, bio)
        update_payload = {
            "first_name": "Valeria Patricia",
            "last_name": "Castro Benavides",
            "specialty": "Ortodoncia y Ortopedia Maxilar",
            "bio": "Especialista con más de 10 años de experiencia clínica.",
            "phone": "+51999111222",
        }
        update_resp = client.put(f"{GATEWAY_BASE_URL}/api/v1/dentist/profile", json=update_payload, headers=headers)
        assert update_resp.status_code == 200
        updated = update_resp.json()
        assert updated["first_name"] == "Valeria Patricia"
        assert updated["last_name"] == "Castro Benavides"
        assert updated["specialty"] == "Ortodoncia y Ortopedia Maxilar"
        assert updated["bio"] == "Especialista con más de 10 años de experiencia clínica."


def test_hu0062_o039_photo_upload(unique_dentist_data):
    with httpx.Client(timeout=15.0) as client:
        register_dentist(client, unique_dentist_data)
        token = login_dentist(client, unique_dentist_data["email"], unique_dentist_data["password"])
        headers = {"Authorization": f"Bearer {token}"}

        # Dummy PNG bytes
        png_bytes = b"\x89PNG\r\n\x1a\n\x00\x00\x00\rIHDR\x00\x00\x00\x01\x00\x00\x00\x01\x08\x06\x00\x00\x00\x1f\x15c4\x00\x00\x00\nIDATx\x9cc\x00\x01\x00\x00\x05\x00\x01\r\n-\xb4\x00\x00\x00\x00IEND\xaeB`\x82"
        files = {"file": ("avatar.png", png_bytes, "image/png")}

        photo_resp = client.post(f"{GATEWAY_BASE_URL}/api/v1/dentist/profile/photo", files=files, headers=headers)
        assert photo_resp.status_code == 200
        photo_data = photo_resp.json()
        assert "profile_photo_url" in photo_data
        avatar_url = photo_data["profile_photo_url"]
        assert avatar_url.startswith("/api/v1/media/avatars/")

        # Verify avatar is retrievable
        media_resp = client.get(f"{GATEWAY_BASE_URL}{avatar_url}")
        assert media_resp.status_code == 200
        assert media_resp.headers["content-type"].startswith("image/")


def test_hu0062_o039_password_change_flow(unique_dentist_data):
    with httpx.Client(timeout=15.0) as client:
        register_dentist(client, unique_dentist_data)
        old_pass = unique_dentist_data["password"]
        new_pass = unique_dentist_data["new_password"]

        token = login_dentist(client, unique_dentist_data["email"], old_pass)
        headers = {"Authorization": f"Bearer {token}"}

        # 1. Attempt with incorrect old password
        bad_change = client.post(
            f"{GATEWAY_BASE_URL}/api/v1/dentist/change-password",
            json={"old_password": "invalid_probe_value_999", "new_password": new_pass},
            headers=headers,
        )
        assert bad_change.status_code == 400
        assert "incorrecta" in bad_change.json().get("detail", "").lower()

        # 2. Attempt with password shorter than 8 chars
        short_change = client.post(
            f"{GATEWAY_BASE_URL}/api/v1/dentist/change-password",
            json={"old_password": old_pass, "new_password": "short"},
            headers=headers,
        )
        assert short_change.status_code in [400, 422]

        # 3. Successful password change
        good_change = client.post(
            f"{GATEWAY_BASE_URL}/api/v1/dentist/change-password",
            json={"old_password": old_pass, "new_password": new_pass},
            headers=headers,
        )
        assert good_change.status_code == 200
        assert good_change.json()["status"] == "success"

        # 4. Login with old password fails
        old_login = client.post(
            f"{GATEWAY_BASE_URL}/api/v1/auth/login",
            json={"email": unique_dentist_data["email"], "password": old_pass},
        )
        assert old_login.status_code == 401

        # 5. Login with new password succeeds
        new_token = login_dentist(client, unique_dentist_data["email"], new_pass)
        assert new_token is not None
