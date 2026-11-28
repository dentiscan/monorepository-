import json
import os
import secrets
import uuid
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
        headers = {"Idempotency-Key": f"idem-fin-{uuid.uuid4().hex[:16]}"}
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


def test_hu0058_payment_registration_receipt_and_order_update():
    """HU0058 - CA1, CA2, CA3: Registrar pago de paciente, actualizar orden a PAGADA y emitir recibo."""
    with httpx.Client(timeout=10.0) as client:
        token, clinic_id, dentist_email = _register_dentist(client, "paydr")
        auth_headers = {"Authorization": f"Bearer {token}"}
        p_email = None
        try:
            pat_id, p_email = _create_and_link_patient(client, token, "Alberto Benavides")

            # 1. Emitir orden clínica para el paciente
            order_resp = client.post(
                f"{BASE_URL}/api/v1/patients/{pat_id}/orders",
                headers=auth_headers,
                json={
                    "patient_name": "Alberto Benavides",
                    "concept": "Restauración Pieza 16 Resina",
                    "description": "Incluye pulido",
                    "amount": 140.0,
                    "send_to_chat": True,
                },
            )
            assert order_resp.status_code == 201, f"Error orden: {order_resp.text}"
            order = order_resp.json()
            order_id = order["id"]
            assert order["status"] == "PENDIENTE"

            # 2. Registrar pago formal vinculado a la orden
            pay_resp = client.post(
                f"{BASE_URL}/api/v1/payments",
                headers=auth_headers,
                json={
                    "patient_id": pat_id,
                    "patient_name": "Alberto Benavides",
                    "order_id": order_id,
                    "amount": 140.0,
                    "payment_method": "YAPE",
                    "reference_code": "YAPE-OP-987654",
                    "notes": "Pago confirmado por aplicativo móvil",
                },
            )
            assert pay_resp.status_code == 201, f"Error registro pago: {pay_resp.text}"
            payment = pay_resp.json()
            assert payment["amount"] == 140.0
            assert payment["payment_method"] == "YAPE"
            assert "REC-2026-" in payment["receipt_number"]
            payment_id = payment["id"]

            # 3. Verificar que la orden clínica ahora esté PAGADA (HU0058 CA2)
            check_order_resp = client.get(f"{BASE_URL}/api/v1/orders/{order_id}", headers=auth_headers)
            assert check_order_resp.status_code == 200
            assert check_order_resp.json()["status"] == "PAGADA"

            # 4. Obtener recibo o comprobante formal (HU0058 CA3)
            receipt_resp = client.get(f"{BASE_URL}/api/v1/payments/{payment_id}/receipt", headers=auth_headers)
            assert receipt_resp.status_code == 200
            receipt = receipt_resp.json()
            assert receipt["receipt_number"] == payment["receipt_number"]
            assert receipt["amount"] == 140.0
            assert receipt["payment_method"] == "YAPE"
            assert "REC-DS-" in receipt["verification_hash"]

            # 5. Obtener historial de pagos del paciente (HU0058 CA4)
            hist_resp = client.get(f"{BASE_URL}/api/v1/patients/{pat_id}/payments", headers=auth_headers)
            assert hist_resp.status_code == 200
            payments_list = hist_resp.json()
            assert len(payments_list) >= 1
            assert payments_list[0]["id"] == payment_id
        finally:
            clean_qa_user(dentist_email)
            if p_email:
                clean_qa_user(p_email)


def test_hu0058_filter_payments_by_method():
    """HU0058 - CA4: Filtrar historial de pagos del paciente por método de pago."""
    with httpx.Client(timeout=10.0) as client:
        token, clinic_id, dentist_email = _register_dentist(client, "filterpay")
        auth_headers = {"Authorization": f"Bearer {token}"}
        p_email = None
        try:
            pat_id, p_email = _create_and_link_patient(client, token, "Carmen Salgado")

            # Registrar 1 pago en EFECTIVO y 1 pago con TARJETA
            p1 = client.post(
                f"{BASE_URL}/api/v1/payments",
                headers=auth_headers,
                json={
                    "patient_id": pat_id,
                    "patient_name": "Carmen Salgado",
                    "amount": 50.0,
                    "payment_method": "EFECTIVO",
                },
            )
            assert p1.status_code == 201, f"P1 failed: {p1.text}"

            p2 = client.post(
                f"{BASE_URL}/api/v1/payments",
                headers=auth_headers,
                json={
                    "patient_id": pat_id,
                    "patient_name": "Carmen Salgado",
                    "amount": 200.0,
                    "payment_method": "TARJETA",
                    "reference_code": "VISA-POS-1234",
                },
            )
            assert p2.status_code == 201, f"P2 failed: {p2.text}"

            # Filtrar solo TARJETA
            filter_resp = client.get(
                f"{BASE_URL}/api/v1/patients/{pat_id}/payments",
                headers=auth_headers,
                params={"payment_method": "TARJETA"},
            )
            assert filter_resp.status_code == 200
            tarjeta_payments = filter_resp.json()
            assert len(tarjeta_payments) == 1
            assert tarjeta_payments[0]["payment_method"] == "TARJETA"
            assert tarjeta_payments[0]["amount"] == 200.0
        finally:
            clean_qa_user(dentist_email)
            if p_email:
                clean_qa_user(p_email)


def test_hu0059_financial_summary_and_export():
    """HU0059 - CA1, CA2, CA3: Métricas del dashboard financiero, flujo de caja y exportación de reporte."""
    with httpx.Client(timeout=10.0) as client:
        token, clinic_id, dentist_email = _register_dentist(client, "financedr")
        auth_headers = {"Authorization": f"Bearer {token}"}
        p_email = None
        try:
            pat_id, p_email = _create_and_link_patient(client, token, "David Huamán")

            # Registrar 2 pagos
            p1 = client.post(
                f"{BASE_URL}/api/v1/payments",
                headers=auth_headers,
                json={
                    "patient_id": pat_id,
                    "patient_name": "David Huamán",
                    "amount": 100.0,
                    "payment_method": "YAPE",
                },
            )
            assert p1.status_code == 201, f"P1 failed: {p1.text}"

            p2 = client.post(
                f"{BASE_URL}/api/v1/payments",
                headers=auth_headers,
                json={
                    "patient_id": pat_id,
                    "patient_name": "David Huamán",
                    "amount": 150.0,
                    "payment_method": "PLIN",
                },
            )
            assert p2.status_code == 201, f"P2 failed: {p2.text}"

            # 1. Resumen financiero del mes
            summary_resp = client.get(
                f"{BASE_URL}/api/v1/finances/summary",
                headers=auth_headers,
                params={"period": "this_month"},
            )
            assert summary_resp.status_code == 200
            summary = summary_resp.json()
            assert summary["total_income"] >= 250.0
            assert summary["payment_count"] >= 2
            assert summary["methods_breakdown"]["YAPE"] >= 100.0
            assert summary["methods_breakdown"]["PLIN"] >= 150.0
            assert len(summary["daily_cash_flow"]) >= 1

            # 2. Exportación de reporte formal contable (HU0059 CA3)
            export_resp = client.get(
                f"{BASE_URL}/api/v1/finances/export",
                headers=auth_headers,
                params={"period": "this_month"},
            )
            assert export_resp.status_code == 200
            report = export_resp.json()
            assert report["format"] == "HTML"
            assert "Reporte Financiero" in report["html_content"]
            assert f"S/. {summary['total_income']:.2f}" in report["html_content"]
        finally:
            clean_qa_user(dentist_email)
            if p_email:
                clean_qa_user(p_email)
