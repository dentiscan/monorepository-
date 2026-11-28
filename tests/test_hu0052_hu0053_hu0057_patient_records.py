import io
import os
import json
import uuid
import secrets
import os as _os, sys as _sys
_REPO_ROOT = _os.path.dirname(_os.path.dirname(_os.path.abspath(__file__)))
if _REPO_ROOT not in _sys.path:
    _sys.path.insert(0, _REPO_ROOT)
from tests.qa_env import get_qa_test_password
import pytest
import httpx
from tests.qa_safety_guard import verify_all_guards, clean_qa_user

BASE_URL = os.environ.get("GATEWAY_QA_URL", "http://localhost:8005")
verify_all_guards(BASE_URL)


def _register_dentist(client: httpx.Client, email_prefix: str) -> tuple:
    unique_suffix = uuid.uuid4().hex[:6]
    email = f"dr.{email_prefix}.{unique_suffix}@dentiscan.pe"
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
        "last_name": email_prefix.capitalize(),
        "phone": "+51962000111",
        "clinic_name": f"Clínica {email_prefix} {unique_suffix}",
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
        headers = {"Idempotency-Key": f"idem-rec-{uuid.uuid4().hex[:16]}"}
        resp = client.post(
            f"{BASE_URL}/api/v1/registration/dentist",
            data=form_data,
            files=files,
            headers=headers,
        )
        if resp.status_code == 201:
            break

    assert resp is not None and resp.status_code == 201, f"Dentist registration failed: {resp.text if resp else 'No response'}"

    login_resp = client.post(
        f"{BASE_URL}/api/v1/auth/login",
        json={"email": email, "password": password, "role": "DENTIST"},
    )
    assert login_resp.status_code == 200, f"Login failed: {login_resp.text}"
    token = login_resp.json()["access_token"]
    clinic_id = resp.json()["clinic"]["id"]
    return token, clinic_id, email


def _create_and_link_patient(client: httpx.Client, dentist_token: str, patient_name: str) -> tuple:
    headers = {"Authorization": f"Bearer {dentist_token}"}
    inv_resp = client.post(
        f"{BASE_URL}/api/v1/clinics/invitations/individual",
        headers=headers,
        json={"patient_name": patient_name},
    )
    assert inv_resp.status_code == 201, f"Failed to create invitation: {inv_resp.text}"
    code = inv_resp.json()["code"]

    patient_email = f"patient_{uuid.uuid4().hex[:6]}@mail.com"
    pat_reg_resp = client.post(
        f"{BASE_URL}/api/v1/registration/patient",
        json={
            "email": patient_email,
            "password": get_qa_test_password("QA_TEST_PATIENT_PASSWORD"),
            "full_name": patient_name,
            "phone": "+51987654321",
            "consent_accepted": True,
            "consent_version": "1.0",
        },
    )
    assert pat_reg_resp.status_code == 201, f"Patient registration failed: {pat_reg_resp.text}"
    patient_id = pat_reg_resp.json()["patient"]["id"]

    redeem_resp = client.post(
        f"{BASE_URL}/api/v1/invitations/redeem",
        json={"code": code, "patient_id": patient_id},
    )
    assert redeem_resp.status_code == 200, f"Redeem failed: {redeem_resp.text}"
    return patient_id, patient_email


def test_hu0052_patient_profile_and_clinic_isolation():
    """HU0052: Consulta de perfil clínico completo y aislamiento estricto de permisos entre clínicas."""
    with httpx.Client(timeout=10.0) as client:
        token_a, clinic_a, email_a = _register_dentist(client, "clinica_a")
        token_b, clinic_b, email_b = _register_dentist(client, "clinica_b")
        p_email = None

        try:
            patient_id, p_email = _create_and_link_patient(client, token_a, "Carlos Ruiz")

            headers_a = {"Authorization": f"Bearer {token_a}"}
            resp_a = client.get(f"{BASE_URL}/api/v1/patients/{patient_id}/profile", headers=headers_a)
            assert resp_a.status_code == 200
            data = resp_a.json()

            assert data["full_name"] == "Carlos Ruiz"
            assert data["patient_id"] == patient_id
            assert data["treatment_status"] in ["EN_EVALUACION", "EN_TRATAMIENTO", "FINALIZADO"]
            assert "current_balance" in data
            assert "next_appointment_date" in data
            assert data["is_manual_priority"] is True

            action_ids = [a["id"] for a in data["actions"]]
            assert "chat" in action_ids
            assert "order" in action_ids
            assert "appointment" in action_ids
            assert "timeline" in action_ids
            assert "dental_evolution" in action_ids

            assert isinstance(data["recent_events"], list)

            # CA4: Dentist B (different clinic) attempts to access -> HTTP 403
            headers_b = {"Authorization": f"Bearer {token_b}"}
            resp_b = client.get(f"{BASE_URL}/api/v1/patients/{patient_id}/profile", headers=headers_b)
            assert resp_b.status_code == 403
            assert "autorización" in resp_b.json()["detail"].lower()
        finally:
            clean_qa_user(email_a)
            clean_qa_user(email_b)
            if p_email:
                clean_qa_user(p_email)


def test_hu0053_clinical_timeline_events():
    """HU0053: Línea de tiempo cronológica de eventos clínicos y administrativos."""
    with httpx.Client(timeout=10.0) as client:
        token, clinic_id, dentist_email = _register_dentist(client, "doc_timeline")
        p_email = None
        try:
            patient_id, p_email = _create_and_link_patient(client, token, "Lucía Mendoza")
            headers = {"Authorization": f"Bearer {token}"}

            # CA4: Agregar nuevo evento de evaluación
            ev1_resp = client.post(
                f"{BASE_URL}/api/v1/patients/{patient_id}/timeline",
                headers=headers,
                json={
                    "event_type": "EVALUATION",
                    "title": "Evaluación General de Rutina",
                    "description": "Se detecta sarro en sector anteroinferior y posible caries en pieza 16.",
                },
            )
            assert ev1_resp.status_code == 201
            ev1 = ev1_resp.json()
            assert ev1["event_type"] == "EVALUATION"
            assert ev1["title"] == "Evaluación General de Rutina"

            # CA4: Agregar segundo evento de orden clínica
            ev2_resp = client.post(
                f"{BASE_URL}/api/v1/patients/{patient_id}/timeline",
                headers=headers,
                json={
                    "event_type": "CLINICAL_ORDER",
                    "title": "Orden de Radiografía Panorámica",
                    "description": "Se solicita toma radiográfica panorámica para evaluar zona periapical.",
                    "details_json": json.dumps({"cost": 80.0, "status": "PENDING"}),
                },
            )
            assert ev2_resp.status_code == 201

            # CA1 & CA2: Consultar línea de tiempo cronológica
            timeline_resp = client.get(f"{BASE_URL}/api/v1/patients/{patient_id}/timeline", headers=headers)
            assert timeline_resp.status_code == 200
            events = timeline_resp.json()
            assert len(events) >= 2
            assert events[0]["event_type"] == "CLINICAL_ORDER"
            assert events[1]["event_type"] == "EVALUATION"

            # Filtrar por tipo de evento
            filtered_resp = client.get(
                f"{BASE_URL}/api/v1/patients/{patient_id}/timeline?event_type=EVALUATION",
                headers=headers,
            )
            assert filtered_resp.status_code == 200
            filtered = filtered_resp.json()
            assert len(filtered) == 1
            assert filtered[0]["event_type"] == "EVALUATION"
        finally:
            clean_qa_user(dentist_email)
            if p_email:
                clean_qa_user(p_email)


def test_hu0057_dental_evolution_and_tooth_states():
    """HU0057: Evolución dental de 32 piezas FDI, interactividad y advertencia de no IA."""
    with httpx.Client(timeout=10.0) as client:
        token, clinic_id, dentist_email = _register_dentist(client, "doc_dental")
        p_email = None
        try:
            patient_id, p_email = _create_and_link_patient(client, token, "Ernesto Pinedo")
            headers = {"Authorization": f"Bearer {token}"}

            # CA1, CA3, CA4: Cargar evolución dental
            evo_resp = client.get(f"{BASE_URL}/api/v1/patients/{patient_id}/dental-evolution", headers=headers)
            assert evo_resp.status_code == 200
            evo_data = evo_resp.json()

            # CA1: 32 piezas en total
            assert len(evo_data["teeth"]) == 32
            assert evo_data["healthy_count"] == 32
            assert evo_data["in_treatment_count"] == 0

            # CA3: Presupuesto y próxima cita presentes
            assert "approved_budget" in evo_data
            assert "next_appointment_date" in evo_data

            # CA4: Advertencia de alcance clínico manual (no IA)
            assert "No constituye una reconstrucción diagnóstica automatizada" in evo_data["disclaimer"]

            # CA2: Actualizar el estado de la pieza 16 a IN_TREATMENT con notas clínicas
            patch_resp = client.patch(
                f"{BASE_URL}/api/v1/patients/{patient_id}/teeth/16",
                headers=headers,
                json={
                    "status": "IN_TREATMENT",
                    "condition_notes": "Apertura cameral y medicación tópica",
                },
            )
            assert patch_resp.status_code == 200
            tooth_16 = patch_resp.json()
            assert tooth_16["tooth_number"] == 16
            assert tooth_16["status"] == "IN_TREATMENT"
            assert tooth_16["condition_notes"] == "Apertura cameral y medicación tópica"
            assert tooth_16["treatments_count"] >= 1

            # Verificar que la evolución actualizada refleja el cambio
            evo_updated = client.get(f"{BASE_URL}/api/v1/patients/{patient_id}/dental-evolution", headers=headers).json()
            assert evo_updated["in_treatment_count"] == 1
            assert evo_updated["healthy_count"] == 31
        finally:
            clean_qa_user(dentist_email)
            if p_email:
                clean_qa_user(p_email)
