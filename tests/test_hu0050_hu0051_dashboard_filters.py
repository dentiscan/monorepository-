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
from tests.qa_safety_guard import verify_all_guards, clean_qa_user, clean_qa_users_by_pattern

GATEWAY_BASE_URL = os.environ.get("GATEWAY_QA_URL", "http://localhost:8005")
verify_all_guards(GATEWAY_BASE_URL)


@pytest.fixture
def client():
    with httpx.Client(base_url=GATEWAY_BASE_URL, timeout=10.0) as c:
        yield c


def _create_dentist_and_login(client, name_suffix):
    unique_suffix = uuid.uuid4().hex[:6]
    email = f"dr.dash.{name_suffix}.{unique_suffix}@dentiscan.pe"
    password = get_qa_test_password("QA_TEST_DENTIST_PASSWORD")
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
        headers = {"Idempotency-Key": f"idem-dash-{uuid.uuid4().hex[:16]}"}
        resp = client.post(
            "/api/v1/registration/dentist",
            data=form_data,
            files=files,
            headers=headers,
        )
        if resp.status_code == 201:
            break

    assert resp is not None and resp.status_code == 201, f"Dentist registration failed: {resp.text if resp else 'No response'}"

    # Login to get JWT
    login_resp = client.post("/api/v1/auth/login", json={"email": email, "password": password})
    assert login_resp.status_code == 200
    token = login_resp.json()["access_token"]
    clinic_name = f"Clínica {name_suffix} {unique_suffix}"
    return token, clinic_name, email


def _register_patient(client, full_name, email_prefix):
    unique = uuid.uuid4().hex[:6]
    email = f"{email_prefix}.{unique}@paciente.pe"
    resp = client.post(
        "/api/v1/registration/patient",
        json={
            "full_name": full_name,
            "email": email,
            "password": get_qa_test_password("QA_TEST_PATIENT_PASSWORD"),
            "phone": "987654321",
            "consent_accepted": True,
        },
    )
    assert resp.status_code == 201
    data = resp.json()
    return data["patient"]["id"], email


def test_hu0050_dashboard_empty_clinic(client):
    """HU0050 CA4: Dashboard sin pacientes muestra métricas 0 y lista vacía sin IA inventada."""
    token, _, dentist_email = _create_dentist_and_login(client, "EmptyDash")
    headers = {"Authorization": f"Bearer {token}"}

    try:
        resp = client.get("/api/v1/clinics/dashboard", headers=headers)
        assert resp.status_code == 200
        data = resp.json()

        assert "metrics" in data
        assert data["metrics"]["total_patients"] == 0
        assert data["metrics"]["pending_reviews"] == 0
        assert data["metrics"]["active_treatments"] == 0
        assert data["metrics"]["high_priority_cases"] == 0
        assert data["cases"] == []
    finally:
        clean_qa_user(dentist_email)


def test_hu0050_dashboard_classified_cases_and_priority_order(client):
    """HU0050 CA1 & CA2: Pacientes clasificados con prioridad manual y ordenados por prioridad alta primero."""
    token, _, dentist_email = _create_dentist_and_login(client, "ClassifiedDash")
    headers = {"Authorization": f"Bearer {token}"}
    patient_emails = []

    try:
        # Obtain shared clinic invitation code
        shared_resp = client.get("/api/v1/clinics/invitations/shared", headers=headers)
        assert shared_resp.status_code == 200
        shared_code = shared_resp.json()["code"]

        # Register and link 3 patients
        p_carlos, e1 = _register_patient(client, "Carlos Normal", "carlos")
        p_ana, e2 = _register_patient(client, "Ana Alta", "ana")
        p_beto, e3 = _register_patient(client, "Beto Media", "beto")
        patient_emails.extend([e1, e2, e3])

        for pid in [p_carlos, p_ana, p_beto]:
            redeem_resp = client.post("/api/v1/invitations/redeem", json={"code": shared_code, "patient_id": pid})
            assert redeem_resp.status_code == 200

        # Set manual clinical priorities & treatment status
        client.patch(
            f"/api/v1/patients/{p_carlos}/status",
            headers=headers,
            json={"priority": "NORMAL", "treatment_status": "FINALIZADO"},
        )
        client.patch(
            f"/api/v1/patients/{p_ana}/status",
            headers=headers,
            json={"priority": "ALTA", "treatment_status": "EN_TRATAMIENTO"},
        )
        client.patch(
            f"/api/v1/patients/{p_beto}/status",
            headers=headers,
            json={"priority": "MEDIA", "treatment_status": "EN_EVALUACION"},
        )

        # Query dashboard with priority_desc ordering
        resp = client.get(
            "/api/v1/clinics/dashboard",
            headers=headers,
            params={"order_by": "priority_desc"},
        )
        assert resp.status_code == 200
        data = resp.json()

        # Check genuine aggregated metrics
        assert data["metrics"]["total_patients"] == 3
        assert data["metrics"]["pending_reviews"] == 1
        assert data["metrics"]["active_treatments"] == 1
        assert data["metrics"]["high_priority_cases"] == 1

        # Check CA2: Order priority desc (ALTA -> MEDIA -> NORMAL)
        cases = data["cases"]
        assert len(cases) == 3
        assert cases[0]["full_name"] == "Ana Alta"
        assert cases[0]["priority"] == "ALTA"
        assert cases[0]["priority_label"] == "Prioridad Alta (Manual)"
        assert cases[0]["is_manual_priority"] is True

        assert cases[1]["full_name"] == "Beto Media"
        assert cases[1]["priority"] == "MEDIA"

        assert cases[2]["full_name"] == "Carlos Normal"
        assert cases[2]["priority"] == "NORMAL"
    finally:
        clean_qa_user(dentist_email)
        for pe in patient_emails:
            clean_qa_user(pe)


def test_hu0051_filter_combined_and_reset(client):
    """HU0051 CA1 & CA4: Filtros combinados de prioridad y tratamiento, y restablecimiento total."""
    token, _, dentist_email = _create_dentist_and_login(client, "FilterDash")
    headers = {"Authorization": f"Bearer {token}"}
    patient_emails = []

    try:
        shared_code = client.get("/api/v1/clinics/invitations/shared", headers=headers).json()["code"]

        p_uno, e1 = _register_patient(client, "Paciente Uno", "uno")
        p_dos, e2 = _register_patient(client, "Paciente Dos", "dos")
        patient_emails.extend([e1, e2])

        for pid in [p_uno, p_dos]:
            client.post("/api/v1/invitations/redeem", json={"code": shared_code, "patient_id": pid})

        client.patch(
            f"/api/v1/patients/{p_uno}/status",
            headers=headers,
            json={"priority": "ALTA", "treatment_status": "EN_TRATAMIENTO"},
        )
        client.patch(
            f"/api/v1/patients/{p_dos}/status",
            headers=headers,
            json={"priority": "NORMAL", "treatment_status": "EN_EVALUACION"},
        )

        # 1. Filter by priority ALTA (HU0051 CA1)
        resp_alta = client.get(
            "/api/v1/clinics/dashboard",
            headers=headers,
            params={"priority": "ALTA"},
        )
        assert resp_alta.status_code == 200
        data_alta = resp_alta.json()
        assert len(data_alta["cases"]) == 1
        assert data_alta["cases"][0]["full_name"] == "Paciente Uno"

        # 2. Filter with non-matching combination (HU0050 CA4)
        resp_empty = client.get(
            "/api/v1/clinics/dashboard",
            headers=headers,
            params={"priority": "ALTA", "treatment_status": "FINALIZADO"},
        )
        assert resp_empty.status_code == 200
        assert len(resp_empty.json()["cases"]) == 0

        # 3. Reset filters (no params) -> restores all 2 patients intact (HU0051 CA4)
        resp_reset = client.get("/api/v1/clinics/dashboard", headers=headers)
        assert resp_reset.status_code == 200
        assert len(resp_reset.json()["cases"]) == 2
    finally:
        clean_qa_user(dentist_email)
        for pe in patient_emails:
            clean_qa_user(pe)
