import io
import os
import json
import secrets
import uuid
import os as _os, sys as _sys
_REPO_ROOT = _os.path.dirname(_os.path.dirname(_os.path.abspath(__file__)))
if _REPO_ROOT not in _sys.path:
    _sys.path.insert(0, _REPO_ROOT)
from tests.qa_env import get_qa_test_password
import pytest
import httpx
from PIL import Image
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
        headers = {"Idempotency-Key": f"idem-bud-{uuid.uuid4().hex[:16]}"}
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


def _generate_test_image_bytes() -> bytes:
    img = Image.new("RGB", (200, 200), color=(120, 120, 120))
    buffer = io.BytesIO()
    img.save(buffer, format="PNG")
    return buffer.getvalue()


def test_hu0024_budget_consolidation_and_editing():
    """HU0024: Consolidación de costos, edición de precios, tratamientos manuales y recálculo."""
    with httpx.Client(timeout=10.0) as client:
        token, clinic_id, dentist_email = _register_dentist(client, "budgetdr")
        auth_header = {"Authorization": f"Bearer {token}"}
        patient_email = None
        try:
            patient_id, patient_email = _create_and_link_patient(client, token, "Ana Gómez")

            # 1. Agregar 2 tratamientos al plan
            t1 = client.post(
                f"{BASE_URL}/api/v1/patients/{patient_id}/treatments",
                headers=auth_header,
                json={
                    "procedure_name": "Destartraje y Profilaxis",
                    "procedure_category": "PREVENCION",
                    "teeth": [11],
                    "tooth_surface": "GENERAL",
                    "unit_price": 80.0,
                },
            )
            assert t1.status_code == 201

            t2 = client.post(
                f"{BASE_URL}/api/v1/patients/{patient_id}/treatments",
                headers=auth_header,
                json={
                    "procedure_name": "Restauración con Resina Compuesta",
                    "procedure_category": "RESTAURACION",
                    "teeth": [16],
                    "tooth_surface": "OCLUSAL",
                    "unit_price": 120.0,
                },
            )
            assert t2.status_code == 201

            # 2. Generar presupuesto auto-consolidando tratamientos (HU0024 CA1)
            b1_resp = client.post(
                f"{BASE_URL}/api/v1/patients/{patient_id}/budgets",
                headers=auth_header,
                json={
                    "title": "Presupuesto Inicial Fase 1",
                    "discount_type": "NONE",
                    "discount_value": 0.0,
                    "tax_rate": 0.0,
                },
            )
            assert b1_resp.status_code == 201
            b1 = b1_resp.json()
            assert b1["version"] == 1
            assert b1["subtotal"] == 200.0
            assert b1["total_amount"] == 200.0
            assert len(b1["items"]) == 2

            # 3. Generar segundo presupuesto con tratamiento manual y descuento del 10% (HU0024 CA3)
            b2_resp = client.post(
                f"{BASE_URL}/api/v1/patients/{patient_id}/budgets",
                headers=auth_header,
                json={
                    "title": "Presupuesto Integral con Blanqueamiento",
                    "items": [
                        {
                            "procedure_name": "Destartraje y Profilaxis",
                            "tooth_number": 11,
                            "unit_price": 80.0,
                            "quantity": 1,
                        },
                        {
                            "procedure_name": "Restauración con Resina Compuesta",
                            "tooth_number": 16,
                            "unit_price": 120.0,
                            "quantity": 1,
                        },
                        {
                            "procedure_name": "Blanqueamiento Dental Clínico (Tratamiento Especial)",
                            "unit_price": 250.0,
                            "quantity": 1,
                            "notes": "Tratamiento manual acordado en consulta clínica",
                        },
                    ],
                    "discount_type": "PERCENTAGE",
                    "discount_value": 10.0,
                    "tax_rate": 0.0,
                },
            )
            assert b2_resp.status_code == 201
            b2 = b2_resp.json()
            assert b2["version"] == 2
            assert b2["subtotal"] == 450.0
            assert b2["discount_amount"] == 45.0
            assert b2["total_amount"] == 405.0
            assert len(b2["items"]) == 3

            # 4. Modificar precios de un ítem y recalcular inmediatamente (HU0024 CA2, CA4)
            budget_id = b2["id"]
            updated_items = [
                {
                    "procedure_name": "Destartraje y Profilaxis",
                    "tooth_number": 11,
                    "unit_price": 80.0,
                    "quantity": 1,
                },
                {
                    "procedure_name": "Restauración con Resina Compuesta",
                    "tooth_number": 16,
                    "unit_price": 150.0,
                    "quantity": 1,
                },
                {
                    "procedure_name": "Blanqueamiento Dental Clínico (Tratamiento Especial)",
                    "unit_price": 250.0,
                    "quantity": 1,
                    "notes": "Tratamiento manual acordado",
                },
            ]
            up_resp = client.put(
                f"{BASE_URL}/api/v1/budgets/{budget_id}",
                headers=auth_header,
                json={
                    "title": "Presupuesto Integral Ajustado",
                    "items": updated_items,
                    "discount_type": "PERCENTAGE",
                    "discount_value": 10.0,
                },
            )
            assert up_resp.status_code == 200
            up_data = up_resp.json()
            assert up_data["version"] == 3
            assert up_data["subtotal"] == 480.0
            assert up_data["discount_amount"] == 48.0
            assert up_data["total_amount"] == 432.0
        finally:
            clean_qa_user(dentist_email)
            if patient_email:
                clean_qa_user(patient_email)


def test_hu0048_budget_sending_and_timeline_events():
    """HU0048: Enviar plan de tratamiento y presupuesto formal al paciente con trazabilidad."""
    with httpx.Client(timeout=10.0) as client:
        token, clinic_id, dentist_email = _register_dentist(client, "senddr")
        auth_header = {"Authorization": f"Bearer {token}"}
        patient_email = None
        try:
            patient_id, patient_email = _create_and_link_patient(client, token, "Carlos Ruiz")

            # 1. Crear presupuesto en borrador (DRAFT)
            b_resp = client.post(
                f"{BASE_URL}/api/v1/patients/{patient_id}/budgets",
                headers=auth_header,
                json={
                    "title": "Plan Periodontal Completo",
                    "items": [
                        {
                            "procedure_name": "Curetaje Subgingival por Cuadrante",
                            "tooth_number": 21,
                            "unit_price": 180.0,
                            "quantity": 2,
                        }
                    ],
                    "discount_type": "FIXED",
                    "discount_value": 30.0,
                },
            )
            assert b_resp.status_code == 201
            budget = b_resp.json()
            budget_id = budget["id"]
            assert budget["status"] == "DRAFT"
            assert budget["total_amount"] == 330.0

            # 2. Enviar presupuesto al paciente (HU0048 CA1, CA2)
            # 2a. Validar que el backend rechaza el envío sin duración total válida (HTTP 422)
            send_fail_resp = client.post(
                f"{BASE_URL}/api/v1/budgets/{budget_id}/send",
                headers=auth_header,
            )
            assert send_fail_resp.status_code == 422, f"Expected 422 without duration: {send_fail_resp.text}"
            assert "duración total válida" in send_fail_resp.text

            # 2b. Asignar duración total estimada válida
            up_dur = client.put(
                f"{BASE_URL}/api/v1/budgets/{budget_id}",
                headers=auth_header,
                json={"treatment_duration_value": 3, "treatment_duration_unit": "meses"},
            )
            assert up_dur.status_code == 200

            send_resp = client.post(
                f"{BASE_URL}/api/v1/budgets/{budget_id}/send",
                headers=auth_header,
            )
            assert send_resp.status_code == 200
            sent_budget = send_resp.json()
            assert sent_budget["status"] == "SENT"
            assert sent_budget["sent_at"] is not None
            assert sent_budget["treatment_duration_value"] == 3
            assert sent_budget["treatment_duration_unit"] == "meses"

            # 3. Verificar que aparece en la línea de tiempo clínica del paciente
            timeline_resp = client.get(
                f"{BASE_URL}/api/v1/patients/{patient_id}/timeline",
                headers=auth_header,
            )
            assert timeline_resp.status_code == 200
            events = timeline_resp.json()
            assert any(e["event_type"] == "BUDGET_SENT" for e in events)

            # 4. Actualizar estado a APPROVED
            appr_resp = client.patch(
                f"{BASE_URL}/api/v1/budgets/{budget_id}/status",
                headers=auth_header,
                json={"status": "APPROVED", "notes": "Paciente aceptó vía llamada telefónica."},
            )
            assert appr_resp.status_code == 200
            assert appr_resp.json()["status"] == "APPROVED"
            assert appr_resp.json()["approved_at"] is not None
        finally:
            clean_qa_user(dentist_email)
            if patient_email:
                clean_qa_user(patient_email)


def test_hu0025_hu0047_reports_generation_and_export():
    """HU0025 y HU0047: Reporte formal de presupuesto y reporte radiográfico validado."""
    with httpx.Client(timeout=10.0) as client:
        token, clinic_id, dentist_email = _register_dentist(client, "reportdr")
        auth_header = {"Authorization": f"Bearer {token}"}
        patient_email = None
        try:
            patient_id, patient_email = _create_and_link_patient(client, token, "Elena Montes")

            # 1. Crear presupuesto y consultar reporte formal (HU0025 CA1, CA4)
            b_resp = client.post(
                f"{BASE_URL}/api/v1/patients/{patient_id}/budgets",
                headers=auth_header,
                json={
                    "title": "Tratamiento de Ortodoncia Preventiva",
                    "items": [
                        {
                            "procedure_name": "Mantenedor de Espacio Fijo",
                            "tooth_number": 46,
                            "unit_price": 280.0,
                            "quantity": 1,
                        }
                    ],
                    "discount_type": "NONE",
                },
            )
            assert b_resp.status_code == 201
            budget_id = b_resp.json()["id"]

            rep_resp = client.get(
                f"{BASE_URL}/api/v1/budgets/{budget_id}/report",
                headers=auth_header,
            )
            assert rep_resp.status_code == 200
            rep_data = rep_resp.json()
            assert rep_data["report_type"] == "TREATMENT_PLAN_BUDGET"
            assert "COP" in rep_data["dentist_cop"]
            assert rep_data["hash_signature"].startswith("DS-BUD-")
            assert len(rep_data["findings"]) == 1

            # 2. Descargar documento HTML/PDF formal (HU0025 CA2, CA3)
            exp_resp = client.get(
                f"{BASE_URL}/api/v1/budgets/{budget_id}/export",
                headers=auth_header,
            )
            assert exp_resp.status_code == 200
            assert "text/html" in exp_resp.headers.get("content-type", "")
            assert "attachment" in exp_resp.headers.get("content-disposition", "")
            assert "DS-BUD-" in exp_resp.text

            # 3. Subir radiografía y generar reporte formal validado (HU0047 CA1, CA2, CA3, CA4)
            img_bytes = _generate_test_image_bytes()
            rad_upload = client.post(
                f"{BASE_URL}/api/v1/radiographs/upload",
                headers=auth_header,
                data={
                    "patient_id": patient_id,
                    "projection_type": "PERIAPICAL",
                    "notes": "Pieza 46 con adecuada densidad ósea y raíz íntegra.",
                },
                files={"file": ("rx_test_46.png", img_bytes, "image/png")},
            )
            assert rad_upload.status_code == 201
            rad_id = rad_upload.json()["id"]

            rad_rep_resp = client.get(
                f"{BASE_URL}/api/v1/radiographs/{rad_id}/report",
                headers=auth_header,
            )
            assert rad_rep_resp.status_code == 200
            rad_rep = rad_rep_resp.json()
            assert rad_rep["report_type"] == "RADIOGRAPH_ANALYSIS"
            assert rad_rep["hash_signature"].startswith("DS-RAD-")
            assert rad_rep["radiograph_data"]["ai_status"] == "NO_AI_ANALYSIS"
            assert "No se ha aplicado inferencia" in rad_rep["disclaimer"]

            # 4. Descargar documento formal radiográfico (HU0047 CA3)
            rad_dl = client.get(
                f"{BASE_URL}/api/v1/radiographs/{rad_id}/report/download",
                headers=auth_header,
            )
            assert rad_dl.status_code == 200
            assert "attachment" in rad_dl.headers.get("content-disposition", "")
            assert "DS-RAD-" in rad_dl.text
        finally:
            clean_qa_user(dentist_email)
            if patient_email:
                clean_qa_user(patient_email)
