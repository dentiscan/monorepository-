import os
import json
import secrets
import uuid
import httpx
import os as _os, sys as _sys
_REPO_ROOT = _os.path.dirname(_os.path.dirname(_os.path.abspath(__file__)))
if _REPO_ROOT not in _sys.path:
    _sys.path.insert(0, _REPO_ROOT)
from tests.qa_env import get_qa_test_password
import pytest
from tests.qa_safety_guard import verify_all_guards, clean_qa_user

GATEWAY_BASE_URL = os.environ.get("GATEWAY_QA_URL", "http://localhost:8005")
verify_all_guards(GATEWAY_BASE_URL)


@pytest.fixture
def client():
    with httpx.Client(base_url=GATEWAY_BASE_URL, timeout=15.0) as c:
        yield c


def _create_dentist_and_login(client, name_suffix):
    unique_suffix = uuid.uuid4().hex[:6]
    email = f"dr.enrich.{name_suffix}.{unique_suffix}@dentiscan.pe"
    password = get_qa_test_password("QA_TEST_DENTIST_PASSWORD")
    cop_number = f"{secrets.randbelow(80000) + 15000}"
    pdf_content = b"%PDF-1.4\n1 0 obj\n<<\n/Type /Catalog\n>>\nendobj\ntrailer\n<<\n>>\n%%EOF"
    files = {"credential_file": ("colegiatura_cop.pdf", pdf_content, "application/pdf")}
    schedules = [
        {"day_of_week": 1, "interval_index": 1, "opening_time": "08:00", "closing_time": "18:00", "is_closed": False}
    ]
    form_data = {
        "email": email,
        "password": password,
        "first_name": "Dentist",
        "last_name": name_suffix,
        "phone": "+51962000111",
        "clinic_name": f"Clínica {name_suffix} {unique_suffix}",
        "clinic_address": "Jr. San Martín 450",
        "clinic_city": "Huánuco",
        "clinic_district": "Huánuco",
        "clinic_latitude": -9.9306,
        "clinic_longitude": -76.2422,
        "schedules_json": json.dumps(schedules),
        "consent_accepted": True,
        "consent_version": "1.0",
    }
    resp = None
    for _ in range(10):
        form_data["cop_number"] = f"{secrets.randbelow(89000) + 10000}"
        headers = {"Idempotency-Key": f"idem-enrich-{uuid.uuid4().hex[:16]}"}
        resp = client.post(
            "/api/v1/registration/dentist",
            data=form_data,
            files=files,
            headers=headers,
        )
        if resp.status_code == 201:
            break

    assert resp is not None and resp.status_code == 201

    login_resp = client.post("/api/v1/auth/login", json={"email": email, "password": password})
    assert login_resp.status_code == 200
    token = login_resp.json()["access_token"]
    clinic_id = login_resp.json().get("user", {}).get("clinic_id")

    # If clinic_id is not directly in user object, fetch professional settings
    if not clinic_id:
        settings_resp = client.get("/api/v1/account/settings/professional", headers={"Authorization": f"Bearer {token}"})
        if settings_resp.status_code == 200:
            clinic_id = settings_resp.json().get("clinic_id")

    return token, clinic_id, email


def test_patients_directory_enrichment_fields(client):
    """
    Verifica que el endpoint GET /api/v1/patients/directory retorne la estructura enriquecida
    de O-016: last_visit, next_appointment, has_radiographs, severity, current_balance,
    treatment_status, payment_status, link_method.
    """
    dentist_token, clinic_id, dentist_email = _create_dentist_and_login(client, "Enrichment")
    auth_header = {"Authorization": f"Bearer {dentist_token}"}
    patient_email = None

    try:
        # 1. Obtener invitación compartida
        inv_resp = client.get("/api/v1/clinics/invitations/shared", headers=auth_header)
        assert inv_resp.status_code == 200
        shared_code = inv_resp.json()["code"]

        # 2. Registrar paciente vinculado con código compartido
        suffix = uuid.uuid4().hex[:6]
        patient_email = f"pat.enrich.{suffix}@example.com"
        reg_payload = {
            "email": patient_email,
            "password": get_qa_test_password("QA_TEST_PATIENT_PASSWORD"),
            "full_name": f"Ana Torres {suffix}",
            "phone": "+51988887766",
            "consent_accepted": True,
            "consent_version": "1.0",
            "invitation_code": shared_code,
        }
        reg_resp = client.post("/api/v1/registration/patient", json=reg_payload)
        assert reg_resp.status_code == 201

        # 3. Consultar directorio de pacientes
        dir_resp = client.get("/api/v1/patients/directory", headers=auth_header)
        assert dir_resp.status_code == 200
        patients = dir_resp.json()
        assert isinstance(patients, list)
        assert len(patients) >= 1

        matched = [p for p in patients if f"Ana Torres {suffix}" in p.get("full_name", "")]
        assert len(matched) == 1
        p = matched[0]

        # Verificar presencia de campos enriquecidos de O-016
        assert "last_visit" in p
        assert "next_appointment" in p
        assert "has_radiographs" in p
        assert "severity" in p
        assert "current_balance" in p
        assert "treatment_status" in p
        assert "payment_status" in p
        assert "link_method" in p
        assert p["link_method"] == "PERMANENT"

        # Paciente recién vinculado sin consultas clínicas previas
        assert p["last_visit"] is None
        assert p["has_radiographs"] is False
        assert p["severity"] == "NO_CLASIFICADA"
        assert p["current_balance"] == 0.0
        assert p["treatment_status"] in ["EN_EVALUACION", "EN_TRATAMIENTO"]
        assert p["payment_status"] in ["AL_DIA", "SIN_INFORMACION"]
    finally:
        clean_qa_user(dentist_email)
        if patient_email:
            clean_qa_user(patient_email)


def test_patients_directory_filtering_dimensions(client):
    """
    Verifica que el filtrado multidimensional O-017 (treatment_status, priority, payment_status, severity)
    funcione de forma combinada sin errores 500.
    """
    dentist_token, _, dentist_email = _create_dentist_and_login(client, "Filters")
    auth_header = {"Authorization": f"Bearer {dentist_token}"}

    try:
        # Probar filtros válidos
        r1 = client.get("/api/v1/patients/directory?treatment_status=EN_EVALUACION", headers=auth_header)
        assert r1.status_code == 200

        r2 = client.get("/api/v1/patients/directory?priority=ALTA", headers=auth_header)
        assert r2.status_code == 200

        r3 = client.get("/api/v1/patients/directory?payment_status=AL_DIA", headers=auth_header)
        assert r3.status_code == 200

        r4 = client.get("/api/v1/patients/directory?severity=D4", headers=auth_header)
        assert r4.status_code == 200

        r5 = client.get("/api/v1/patients/directory?search=Ana&treatment_status=EN_EVALUACION", headers=auth_header)
        assert r5.status_code == 200
    finally:
        clean_qa_user(dentist_email)
