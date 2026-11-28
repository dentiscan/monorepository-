import io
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
from PIL import Image
from tests.qa_safety_guard import verify_all_guards, clean_qa_user

GATEWAY_BASE_URL = os.environ.get("GATEWAY_QA_URL", "http://localhost:8005")
verify_all_guards(GATEWAY_BASE_URL)


@pytest.fixture
def client():
    with httpx.Client(base_url=GATEWAY_BASE_URL, timeout=15.0) as c:
        yield c


def _create_dentist_and_login(client, name_suffix):
    unique_suffix = uuid.uuid4().hex[:6]
    email = f"dr.audit.{name_suffix}.{unique_suffix}@dentiscan.pe"
    password = get_qa_test_password("QA_TEST_DENTIST_PASSWORD")
    pdf_content = b"%PDF-1.4\n1 0 obj\n<<\n/Type /Catalog\n>>\nendobj\ntrailer\n<<\n>>\n%%EOF"
    files = {"credential_file": ("colegiatura_cop.pdf", pdf_content, "application/pdf")}
    schedules = [
        {"day_of_week": 1, "interval_index": 1, "opening_time": "08:00", "closing_time": "18:00", "is_closed": False}
    ]
    form_data = {
        "email": email,
        "password": password,
        "first_name": "DrAudit",
        "last_name": name_suffix,
        "phone": "+51962000222",
        "clinic_name": f"Clínica Audit {name_suffix} {unique_suffix}",
        "clinic_address": "Av. Dos de Mayo 880",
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
        headers = {"Idempotency-Key": f"idem-aud-{uuid.uuid4().hex[:16]}"}
        resp = client.post(
            "/api/v1/registration/dentist",
            data=form_data,
            files=files,
            headers=headers,
        )
        if resp.status_code == 201:
            break

    assert resp is not None and resp.status_code == 201, f"Dentist registration failed: {resp.text if resp else 'No response'}"

    login_resp = client.post("/api/v1/auth/login", json={"email": email, "password": password})
    assert login_resp.status_code == 200, f"Login failed: {login_resp.text}"
    token = login_resp.json()["access_token"]
    clinic_id = login_resp.json().get("clinic", {}).get("id") or resp.json().get("clinic_id")
    return token, clinic_id, email, password


def _register_patient(client, full_name, prefix):
    unique = uuid.uuid4().hex[:6]
    email = f"patient.{prefix}.{unique}@dentiscan.pe"
    resp = client.post(
        "/api/v1/registration/patient",
        json={
            "full_name": full_name,
            "email": email,
            "password": get_qa_test_password("QA_TEST_PATIENT_PASSWORD"),
            "phone": "+51 987654321",
            "consent_accepted": True,
            "consent_version": "1.0",
        },
    )
    assert resp.status_code == 201, f"Patient reg failed: {resp.text}"
    data = resp.json()
    return data["patient"]["id"], email


def test_full_integrated_e2e_dentist_flow(client):
    """
    FASE 5 — PRUEBAS INTEGRADAS: Flujo Completo del Odontólogo (Pasos A hasta N)
    Ejecuta el ciclo de vida de extremo a extremo sin IA simulada ni facturas reales.
    """
    email_d1 = None
    email_d2 = None
    patient_email = None

    try:
        # A. Odontólogo inicia sesión
        token_dentist1, clinic_id1, email_d1, pass_d1 = _create_dentist_and_login(client, "Principal")
        auth_headers1 = {"Authorization": f"Bearer {token_dentist1}"}

        # B. Genera una invitación individual y otra compartida
        inv_indiv_resp = client.post(
            "/api/v1/clinics/invitations/individual",
            headers=auth_headers1,
            json={"patient_name": "Carlos Auditor", "expires_hours": 48},
        )
        assert inv_indiv_resp.status_code == 201
        inv_indiv = inv_indiv_resp.json()
        assert inv_indiv["type"] == "INDIVIDUAL"
        assert inv_indiv["code"] is not None
        code_individual = inv_indiv["code"]

        inv_shared_resp = client.get(
            "/api/v1/clinics/invitations/shared",
            headers=auth_headers1,
        )
        assert inv_shared_resp.status_code == 200
        inv_shared = inv_shared_resp.json()
        assert inv_shared["type"] == "SHARED"
        assert inv_shared["max_uses"] == 20

        # C. Una cuenta de paciente de prueba canjea la invitación
        patient_id, patient_email = _register_patient(client, "Carlos Auditor", "auditor")
        redeem_resp = client.post(
            "/api/v1/invitations/redeem",
            json={"code": code_individual, "patient_id": patient_id},
        )
        assert redeem_resp.status_code == 200, f"Redemption failed: {redeem_resp.text}"

        # D. El paciente aparece en el directorio de la clínica
        dir_resp = client.get("/api/v1/patients/directory", headers=auth_headers1)
        assert dir_resp.status_code == 200
        dir_patients = dir_resp.json()
        matched = [p for p in dir_patients if p["id"] == patient_id]
        assert len(matched) == 1, "El paciente debe aparecer en el directorio de la clínica vinculada"

        # E. El odontólogo abre su expediente clínico
        profile_resp = client.get(f"/api/v1/patients/{patient_id}/profile", headers=auth_headers1)
        assert profile_resp.status_code == 200
        profile_data = profile_resp.json()
        assert profile_data["patient_id"] == patient_id
        assert profile_data["full_name"] == "Carlos Auditor"
        assert "allergies" in profile_data
        assert "blood_type" in profile_data

        # F. Programa una cita y comprueba la persistencia
        appointment_resp = client.post(
            "/api/v1/appointments",
            headers=auth_headers1,
            json={
                "patient_id": patient_id,
                "patient_name": "Carlos Auditor",
                "appointment_date": "2026-11-15",
                "start_time": "10:00",
                "end_time": "10:30",
                "appointment_type": "EVALUACION",
                "reason": "Evaluación general diagnóstica de rutina",
            },
        )
        assert appointment_resp.status_code == 201, f"Appointment creation failed: {appointment_resp.text}"
        apt_id = appointment_resp.json()["id"]

        # Comprueba persistencia en listado
        list_apt_resp = client.get("/api/v1/appointments?date=2026-11-15", headers=auth_headers1)
        assert list_apt_resp.status_code == 200
        apts = list_apt_resp.json()
        if isinstance(apts, dict) and "appointments" in apts:
            apts = apts["appointments"]
        assert any(a["id"] == apt_id for a in apts)

        # G. Sube una radiografía panorámica de prueba y verifica su asociación y anonimización
        img = Image.new("RGB", (300, 150), color=(73, 109, 137))
        buf = io.BytesIO()
        img.save(buf, format="JPEG")
        valid_file = ("panoramica_original.jpg", io.BytesIO(buf.getvalue()), "image/jpeg")

        rad_upload_resp = client.post(
            "/api/v1/radiographs/upload",
            headers=auth_headers1,
            data={
                "patient_id": patient_id,
                "notes": "Panorámica inicial sin metadatos",
            },
            files={"file": valid_file},
        )
        assert rad_upload_resp.status_code == 201, f"Radiograph upload failed: {rad_upload_resp.text}"
        rad_data = rad_upload_resp.json()
        assert rad_data["patient_id"] == patient_id
        assert rad_data["ai_status"] == "NO_AI_ANALYSIS"
        rad_id = rad_data["id"]

        # H. Añade procedimientos al odontograma / plan de tratamiento
        t1_resp = client.post(
            f"/api/v1/patients/{patient_id}/treatments",
            headers=auth_headers1,
            json={
                "procedure_name": "Destartraje y Profilaxis Dental",
                "procedure_category": "PREVENCION",
                "teeth": [18],
                "tooth_surface": "GENERAL",
                "unit_price": 80.0,
            },
        )
        assert t1_resp.status_code == 201, f"T1 failed: {t1_resp.text}"

        t2_resp = client.post(
            f"/api/v1/patients/{patient_id}/treatments",
            headers=auth_headers1,
            json={
                "procedure_name": "Restauración con Resina Fotocurable",
                "procedure_category": "RESTAURACION",
                "teeth": [21],
                "tooth_surface": "OCLUSAL",
                "unit_price": 120.0,
            },
        )
        assert t2_resp.status_code == 201, f"T2 failed: {t2_resp.text}"

        # I. Genera un presupuesto y comprueba los importes consolidados
        budget_resp = client.post(
            f"/api/v1/patients/{patient_id}/budgets",
            headers=auth_headers1,
            json={
                "title": "Presupuesto Inicial Integral",
                "discount_type": "FIXED",
                "discount_value": 20.0,
                "tax_rate": 0.0,
            },
        )
        assert budget_resp.status_code == 201, f"Budget failed: {budget_resp.text}"
        budget_data = budget_resp.json()
        assert budget_data["subtotal"] == 200.0
        assert budget_data["discount_amount"] == 20.0
        assert budget_data["total_amount"] == 180.0
        budget_id = budget_data["id"]

        # J. Genera un reporte únicamente con información disponible y válida (sin IA inventada)
        report_resp = client.get(f"/api/v1/budgets/{budget_id}/report", headers=auth_headers1)
        assert report_resp.status_code == 200, f"Report failed: {report_resp.text}"
        rep = report_resp.json()
        assert rep["report_type"] == "TREATMENT_PLAN_BUDGET"
        assert rep["hash_signature"].startswith("DS-BUD-")
        assert "findings" in rep

        # K. Envía un mensaje al paciente y comprueba su persistencia y recepción
        msg_resp = client.post(
            f"/api/v1/patients/{patient_id}/chat/messages",
            headers=auth_headers1,
            json={"content": "Estimado paciente, su presupuesto y plan de tratamiento están listos para revisión."},
        )
        assert msg_resp.status_code == 201, f"Chat message failed: {msg_resp.text}"
        sent_msg = msg_resp.json()
        assert sent_msg["sender_type"] == "DENTIST"
        assert "presupuesto" in sent_msg["content"].lower()

        # Comprueba persistencia en chat
        chat_resp = client.get(f"/api/v1/patients/{patient_id}/chat", headers=auth_headers1)
        assert chat_resp.status_code == 200
        messages = chat_resp.json()["messages"]
        assert any(m["id"] == sent_msg["id"] for m in messages)

        # L. Registra un pago MANUAL DE PRUEBA y revisa el saldo y el historial
        order_resp = client.post(
            f"/api/v1/patients/{patient_id}/orders",
            headers=auth_headers1,
            json={
                "patient_name": "Carlos Auditor",
                "concept": "Profilaxis y Resina Fase 1",
                "description": "Pago a cuenta",
                "amount": 100.0,
                "send_to_chat": True,
            },
        )
        assert order_resp.status_code == 201, f"Order failed: {order_resp.text}"
        order_id = order_resp.json()["id"]

        payment_resp = client.post(
            "/api/v1/payments",
            headers=auth_headers1,
            json={
                "patient_id": patient_id,
                "patient_name": "Carlos Auditor",
                "order_id": order_id,
                "amount": 100.0,
                "payment_method": "YAPE",
                "reference_code": "YAPE-99887766",
                "notes": "Pago manual de prueba para auditoría",
            },
        )
        assert payment_resp.status_code == 201, f"Payment failed: {payment_resp.text}"
        pay_data = payment_resp.json()
        assert pay_data["amount"] == 100.0
        assert pay_data["payment_method"] == "YAPE"
        assert "REC-2026-" in pay_data["receipt_number"]
        payment_id = pay_data["id"]

        # Comprobante / Recibo con verificación
        receipt_resp = client.get(f"/api/v1/payments/{payment_id}/receipt", headers=auth_headers1)
        assert receipt_resp.status_code == 200
        receipt = receipt_resp.json()
        assert "REC-DS-" in receipt["verification_hash"]

        # Revisar historial de pagos del paciente
        pay_hist_resp = client.get(f"/api/v1/patients/{patient_id}/payments", headers=auth_headers1)
        assert pay_hist_resp.status_code == 200
        patient_payments = pay_hist_resp.json()
        assert any(p["id"] == payment_id for p in patient_payments)

        # M. Verifica el dashboard y los indicadores financieros
        dashboard_resp = client.get("/api/v1/clinics/dashboard", headers=auth_headers1)
        assert dashboard_resp.status_code == 200
        dash = dashboard_resp.json()
        assert dash["metrics"]["total_patients"] >= 1

        finances_resp = client.get("/api/v1/finances/summary?period=all", headers=auth_headers1)
        assert finances_resp.status_code == 200
        fin = finances_resp.json()
        assert fin["total_income"] >= 100.0
        assert fin["methods_breakdown"]["YAPE"] >= 100.0

        # N. Comprueba acceso denegado desde otra clínica
        token_dentist2, clinic_id2, email_d2, _ = _create_dentist_and_login(client, "Ajeno")
        auth_headers2 = {"Authorization": f"Bearer {token_dentist2}"}

        unauth_prof = client.get(f"/api/v1/patients/{patient_id}/profile", headers=auth_headers2)
        assert unauth_prof.status_code == 403

        unauth_pays = client.get(f"/api/v1/patients/{patient_id}/payments", headers=auth_headers2)
        assert unauth_pays.status_code == 403

        unauth_rads = client.get(f"/api/v1/patients/{patient_id}/radiographs", headers=auth_headers2)
        assert unauth_rads.status_code == 403
    finally:
        if email_d1:
            clean_qa_user(email_d1)
        if email_d2:
            clean_qa_user(email_d2)
        if patient_email:
            clean_qa_user(patient_email)
