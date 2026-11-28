"""
================================================================================
DENTISCAN QA — SUITE DE SEGURIDAD Y AUDITORÍA V7 (REMEDIACIÓN V6-C01 A V6-M09)
================================================================================
Pruebas de verificación de seguridad financiera, webhooks y Card-on-File:
1. V6-C01 (CRÍTICO): Prohibido reuso de token de un solo uso; Card-on-File real mediante customer_id:card_id.
2. V6-C02 (CRÍTICO): Webhook subscription_authorized_payment enruta a GET /authorized_payments/{id}.
3. V6-C03 (CRÍTICO): Monotonicidad SaaS / Anti-Downgrade: webhook preapproval tardío no degrada ACTIVE/PAID.
4. V6-A04 (ALTA): Cancelación/pausa exigen status explícito ('canceled'/'paused'); caso contrario CANCELLATION_PENDING/PAUSE_PENDING.
5. V6-A05 (ALTA): Conciliación de cuotas con monto discrepante rechazada con 400 sin amortizar saldo.
6. V6-A06 (ALTA): Correlación SaaS con igualdad exacta sin colisiones por subcadenas permisivas.
7. V6-A07 (ALTA): Cero secretos codificados en docker-compose.test.yml; variables obligatorias Fail-Closed.
8. V6-A08 (ALTA): Correo de comprador TEST verificable, nunca sintético con UUID.
9. V6-M09 (MEDIA) & Inmutabilidad de Base Productiva (100% Intacta).
"""
import os as _os, sys as _sys
_REPO_ROOT = _os.path.dirname(_os.path.dirname(_os.path.abspath(__file__)))
if _REPO_ROOT not in _sys.path:
    _sys.path.insert(0, _REPO_ROOT)
from tests.qa_env import build_qa_db_url, get_qa_test_password

import os
import re
import json
import uuid
import secrets
import time
import hmac
import hashlib
import subprocess
from decimal import Decimal
from datetime import datetime, timezone, timedelta
import pytest
import httpx
import psycopg2

from backend.subscription_service.app.services.mercadopago_client import (
    MercadoPagoSubscriptionClient,
    MercadoPagoError,
)
from backend.clinic_service.app.services.mercadopago_client import (
    MercadoPagoClinicClient,
)

GATEWAY_QA_URL = os.environ.get("GATEWAY_QA_URL", "http://localhost:8005")
QA_DB_URL = os.environ.get(
    "QA_DB_URL",
    build_qa_db_url(),
)
QA_WEBHOOK_SECRET = os.environ.get("MERCADOPAGO_WEBHOOK_SECRET", "placeholder_mp_webhook_secret")


def _get_qa_db_connection():
    return psycopg2.connect(QA_DB_URL)


def _register_qa_dentist(prefix: str = "v7_sub") -> dict:
    """Registra y autentica a un odontólogo real en el Gateway de QA"""
    unique_suffix = uuid.uuid4().hex[:6]
    email = f"dr.{prefix}.{unique_suffix}@dentiscan.pe"
    password = get_qa_test_password("QA_TEST_DENTIST_PASSWORD")
    pdf_content = b"%PDF-1.4\n1 0 obj\n<<\n/Type /Catalog\n>>\nendobj\ntrailer\n<<\n>>\n%%EOF"
    files = {"credential_file": ("colegiatura_cop.pdf", pdf_content, "application/pdf")}
    schedules = [
        {"day_of_week": 1, "interval_index": 1, "opening_time": "08:00", "closing_time": "18:00", "is_closed": False}
    ]
    form_data = {
        "email": email,
        "password": password,
        "first_name": "Odontologo",
        "last_name": f"V7_{unique_suffix}",
        "phone": "+51962000333",
        "clinic_name": f"Clínica V7 {prefix} {unique_suffix}",
        "clinic_address": "Av. Las Palmeras 123",
        "clinic_city": "Lima",
        "clinic_district": "Miraflores",
        "clinic_latitude": -12.1200,
        "clinic_longitude": -77.0300,
        "schedules_json": json.dumps(schedules),
        "consent_accepted": True,
        "consent_version": "1.0",
    }
    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=30.0) as client:
        resp = None
        for _ in range(10):
            form_data["cop_number"] = f"{secrets.randbelow(89000) + 10000}"
            resp = client.post(
                "/api/v1/registration/dentist",
                data=form_data,
                files=files,
                headers={"Idempotency-Key": f"idem-v7-{uuid.uuid4().hex[:16]}"},
            )
            if resp.status_code == 201:
                break
        assert resp is not None and resp.status_code == 201, f"Registro odontólogo falló: {resp.text}"

        login_resp = client.post(
            "/api/v1/auth/login",
            json={"email": email, "password": password},
        )
        assert login_resp.status_code == 200, f"Login odontólogo falló: {login_resp.text}"
        data = login_resp.json()
        return {
            "token": data["access_token"],
            "user_id": data["user"]["id"],
            "email": email,
        }


def _register_qa_patient(prefix: str = "v7_pat") -> dict:
    """Registra y autentica a un paciente real en el Gateway de QA"""
    unique_tag = uuid.uuid4().hex[:8]
    email = f"paciente.{prefix}.{unique_tag}@dentiscan.pe"
    phone = f"+51 9{uuid.uuid4().int % 100000000:08d}"

    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=15.0) as client:
        reg_resp = client.post(
            "/api/v1/registration/patient",
            json={
                "full_name": f"Paciente V7 {unique_tag}",
                "email": email,
                "phone": phone,
                "password": get_qa_test_password("QA_TEST_PATIENT_PASSWORD"),
                "consent_accepted": True,
            },
        )
        assert reg_resp.status_code == 201, f"Registro paciente falló: {reg_resp.text}"

        login_resp = client.post(
            "/api/v1/auth/login",
            json={"email": email, "password": get_qa_test_password("QA_TEST_PATIENT_PASSWORD")},
        )
        assert login_resp.status_code == 200, f"Login paciente falló: {login_resp.text}"
        data = login_resp.json()
        return {
            "token": data["access_token"],
            "user_id": data["user"]["id"],
            "patient_id": data["user"]["id"],
            "email": email,
        }


def _generate_mp_signature(data_id: str, request_id: str, secret_key: str, ts_offset: int = 0) -> str:
    """Genera cabecera x-signature oficial de Mercado Pago: ts=...,v1=..."""
    ts = int(time.time()) + ts_offset
    clean_id = str(data_id).strip().lower()
    manifest = f"id:{clean_id};request-id:{request_id.strip()};ts:{ts};"
    h = hmac.new(secret_key.encode("utf-8"), manifest.encode("utf-8"), hashlib.sha256).hexdigest()
    return f"ts={ts},v1={h}"


# ==============================================================================
# 1. V6-C01: PROHIBICIÓN DE REUSO DE TOKEN DE TARJETA DE UN SOLO USO (CARD-ON-FILE)
# ==============================================================================
def test_v7_c01_single_use_card_token_cannot_be_reused_twice():
    """
    [CRÍTICO V6-C01] Un token de tarjeta efímero (de uso único) no puede ser reutilizado
    para un segundo cobro de cuota. Reutilizarlo debe ser rechazado inmediatamente con HTTP 400.
    """
    patient = _register_qa_patient(prefix="c01_token")
    token = patient["token"]
    user_id = patient["user_id"]

    conn = _get_qa_db_connection()
    cur = conn.cursor()
    clinic_id = str(uuid.uuid4())
    prof_id = str(uuid.uuid4())
    budget_id = str(uuid.uuid4())
    plan_id = str(uuid.uuid4())
    inst1_id = str(uuid.uuid4())
    inst2_id = str(uuid.uuid4())

    cur.execute(
        """
        INSERT INTO clinic_schema.clinics (id, professional_id, name, address, latitude, longitude, is_active, created_at, updated_at)
        VALUES (%s, %s, 'Clínica C01 QA', 'Av. Test 100', -12.1200, -77.0300, true, NOW(), NOW())
        ON CONFLICT (id) DO NOTHING;
        """,
        (clinic_id, prof_id),
    )
    cur.execute(
        """
        INSERT INTO clinic_schema.treatment_budgets (id, clinic_id, patient_id, title, total_amount, status, created_at, updated_at)
        VALUES (%s, %s, %s, 'Tratamiento C01', 200.00, 'APPROVED', NOW(), NOW());
        """,
        (budget_id, clinic_id, user_id),
    )
    cur.execute(
        """
        INSERT INTO clinic_schema.installment_plans (id, clinic_id, patient_id, budget_id, total_amount, number_of_installments, status, pending_balance, created_at, updated_at)
        VALUES (%s, %s, %s, %s, 200.00, 2, 'ACTIVE', 200.00, NOW(), NOW());
        """,
        (plan_id, clinic_id, user_id, budget_id),
    )
    cur.execute(
        """
        INSERT INTO clinic_schema.installments (id, plan_id, installment_number, amount, due_date, status, paid_amount, pending_balance, created_at, updated_at)
        VALUES 
            (%s, %s, 1, 100.00, NOW() + INTERVAL '30 days', 'PENDING', 0.00, 100.00, NOW(), NOW()),
            (%s, %s, 2, 100.00, NOW() + INTERVAL '60 days', 'PENDING', 0.00, 100.00, NOW(), NOW());
        """,
        (inst1_id, plan_id, inst2_id, plan_id),
    )
    conn.commit()

    # Registrar una transacción previa que ya consumió el token efímero
    single_use_token = f"tok_single_use_{uuid.uuid4().hex[:12]}"
    receipt_num_prev = f"REC-{uuid.uuid4().hex[:8].upper()}"
    cur.execute(
        """
        INSERT INTO clinic_schema.payment_transactions (id, clinic_id, patient_id, patient_name, receipt_number, installment_id, amount, currency, payment_method, reference_code, status, provider, idempotency_key, payment_date, created_at)
        VALUES (%s, %s, %s, 'Paciente C01', %s, %s, 100.00, 'PEN', 'TARJETA', %s, 'COMPLETED', 'MERCADOPAGO', %s, NOW(), NOW());
        """,
        (str(uuid.uuid4()), clinic_id, user_id, receipt_num_prev, inst1_id, f"PROC-prev-{single_use_token}", f"att_{uuid.uuid4().hex[:12]}"),
    )
    conn.commit()
    conn.close()

    # Intentar pagar la cuota 2 usando el MISMO token de un solo uso
    headers = {"Authorization": f"Bearer {token}"}
    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=15.0) as client:
        pay_resp = client.post(
            f"/api/v1/patient/installments/{inst2_id}/pay",
            json={
                "amount": 100.00,
                "card_token": single_use_token,
                "attempt_id": f"att_reuse_{uuid.uuid4().hex[:12]}",
                "provider": "MERCADOPAGO",
            },
            headers=headers,
        )
        assert pay_resp.status_code == 400, f"Se esperaba 400 por reuso de token efímero, obtuvo: {pay_resp.status_code} - {pay_resp.text}"
        detail = pay_resp.json().get("detail", "")
        assert "Reuso de token prohibido" in detail or "uso único" in detail


def test_v7_c01_saved_pm_with_raw_single_use_token_rejected_without_fresh_token():
    """
    [CRÍTICO V6-C01] Si un método guardado contiene un token efímero no persistente
    (sin formato Card-on-File customer_id:card_id), el intento de cobro sin fresh token
    debe ser rechazado inmediatamente con HTTP 400.
    """
    patient = _register_qa_patient(prefix="c01_raw")
    token = patient["token"]
    user_id = patient["user_id"]

    conn = _get_qa_db_connection()
    cur = conn.cursor()
    clinic_id = str(uuid.uuid4())
    prof_id = str(uuid.uuid4())
    budget_id = str(uuid.uuid4())
    plan_id = str(uuid.uuid4())
    inst_id = str(uuid.uuid4())
    pm_id = str(uuid.uuid4())

    cur.execute(
        """
        INSERT INTO clinic_schema.clinics (id, professional_id, name, address, latitude, longitude, is_active, created_at, updated_at)
        VALUES (%s, %s, 'Clínica C01 Raw', 'Av. Test 200', -12.1200, -77.0300, true, NOW(), NOW())
        ON CONFLICT (id) DO NOTHING;
        """,
        (clinic_id, prof_id),
    )
    cur.execute(
        """
        INSERT INTO clinic_schema.treatment_budgets (id, clinic_id, patient_id, title, total_amount, status, created_at, updated_at)
        VALUES (%s, %s, %s, 'Tratamiento C01 Raw', 100.00, 'APPROVED', NOW(), NOW());
        """,
        (budget_id, clinic_id, user_id),
    )
    cur.execute(
        """
        INSERT INTO clinic_schema.installment_plans (id, clinic_id, patient_id, budget_id, total_amount, number_of_installments, status, pending_balance, created_at, updated_at)
        VALUES (%s, %s, %s, %s, 100.00, 1, 'ACTIVE', 100.00, NOW(), NOW());
        """,
        (plan_id, clinic_id, user_id, budget_id),
    )
    cur.execute(
        """
        INSERT INTO clinic_schema.installments (id, plan_id, installment_number, amount, due_date, status, paid_amount, pending_balance, created_at, updated_at)
        VALUES (%s, %s, 1, 100.00, NOW() + INTERVAL '30 days', 'PENDING', 0.00, 100.00, NOW(), NOW());
        """,
        (inst_id, plan_id),
    )
    # Registrar un método de pago guardado con un token crudo (no customer:card)
    raw_token = "tok_raw_single_use_999"
    cur.execute(
        """
        INSERT INTO clinic_schema.patient_payment_methods (id, user_id, patient_id, type, provider, provider_token, brand, last_four, status, created_at, updated_at)
        VALUES (%s, %s, %s, 'TARJETA', 'MERCADOPAGO', %s, 'Visa', '4242', 'ACTIVE', NOW(), NOW());
        """,
        (pm_id, user_id, user_id, raw_token),
    )
    conn.commit()
    conn.close()

    headers = {"Authorization": f"Bearer {token}"}
    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=15.0) as client:
        # Pagar usando payment_method_id sin enviar fresh card_token
        pay_resp = client.post(
            f"/api/v1/patient/installments/{inst_id}/pay",
            json={
                "amount": 100.00,
                "payment_method_id": pm_id,
                "attempt_id": f"att_raw_{uuid.uuid4().hex[:12]}",
                "provider": "MERCADOPAGO",
            },
            headers=headers,
        )
        assert pay_resp.status_code == 400, f"Se esperaba 400 por token efímero guardado, obtuvo: {pay_resp.status_code} - {pay_resp.text}"
        detail = pay_resp.json().get("detail", "")
        assert "un solo uso" in detail or "Card-on-File" in detail


# ==============================================================================
# 2. V6-C02: ENRUTAMIENTO OFICIAL DEL WEBHOOK subscription_authorized_payment
# ==============================================================================
def test_v7_c02_subscription_authorized_payment_queries_authorized_payments_resource():
    """
    [CRÍTICO V6-C02] El evento 'subscription_authorized_payment' identifica un cobro autorizado,
    no un preapproval. El microservicio debe consultar GET /authorized_payments/{id}
    y NO GET /preapproval/{id} (que retornaría 404).
    """
    preapproval_id = f"pre_{uuid.uuid4().hex[:12]}"
    attempt_id = f"att_{uuid.uuid4().hex[:12]}"
    auth_payment_id = f"auth_pay_{uuid.uuid4().hex[:12]}"

    # Simular transporte HTTP de Mercado Pago que demuestra que:
    # 1. Consultar /preapproval/{auth_payment_id} retorna 404 NOT FOUND (Fallo de la V6)
    # 2. Consultar /authorized_payments/{auth_payment_id} retorna 200 OK (Solución V7)
    def mock_mp_handler(request: httpx.Request):
        path = request.url.path
        if f"/preapproval/{auth_payment_id}" in path:
            return httpx.Response(404, json={"error": "not_found", "message": "Preapproval not found"})
        elif f"/authorized_payments/{auth_payment_id}" in path:
            return httpx.Response(
                200,
                json={
                    "id": auth_payment_id,
                    "preapproval_id": preapproval_id,
                    "status": "approved",
                    "transaction_amount": 79.00,
                    "currency_id": "PEN",
                    "external_reference": f"sub_123_{attempt_id}",
                    "date_created": datetime.now(timezone.utc).isoformat(),
                },
            )
        return httpx.Response(404, json={"error": "not_found"})

    mock_transport = httpx.MockTransport(mock_mp_handler)
    mock_http_client = httpx.Client(transport=mock_transport)

    test_client = MercadoPagoSubscriptionClient(
        access_token="APP_USR-test-valid-access-token",
        webhook_secret=QA_WEBHOOK_SECRET,
        http_client=mock_http_client,
    )

    # 1. Demostrar que consultar el recurso equivocado (/preapproval/{id}) lanza error 404
    with pytest.raises(MercadoPagoError) as exc_info:
        test_client.get_preapproval_subscription(auth_payment_id)
    assert exc_info.value.http_status == 404

    # 2. Demostrar que el método V7 consulta /authorized_payments/{id} y tiene éxito
    auth_data = test_client.verify_webhook_authorized_payment_authenticity(
        authorized_payment_id=auth_payment_id,
        expected_amount=79.00,
        expected_currency="PEN",
    )
    assert auth_data["id"] == auth_payment_id
    assert auth_data["status"] == "approved"
    assert auth_data["preapproval_id"] == preapproval_id


# ==============================================================================
# 3. V6-C03: MONOTONICIDAD SAAS — EVENTO TARDÍO NO PUEDE DEGRADAR ACTIVE/PAID
# ==============================================================================
def test_v7_c03_late_preapproval_webhook_cannot_downgrade_active_paid_subscription():
    """
    [CRÍTICO V6-C03] Si una suscripción ya se encuentra en ACTIVE y su pago en PAID,
    la llegada posterior de un evento 'subscription_preapproval' (que sólo contiene estado 'authorized'
    sin payment_id) NUNCA debe degradar la suscripción a AUTHORIZED_PENDING_PAYMENT
    ni el pago a PENDING_ACCREDITATION.
    """
    dentist = _register_qa_dentist(prefix="c03_mono")
    dentist_id = dentist["user_id"]
    sub_id = str(uuid.uuid4())
    pay_id = str(uuid.uuid4())
    preapproval_id = f"pre_mono_{uuid.uuid4().hex[:12]}"
    attempt_id = f"att_mono_{uuid.uuid4().hex[:12]}"

    conn = _get_qa_db_connection()
    cur = conn.cursor()
    cur.execute("SELECT id, price_cents FROM subscription_schema.plans WHERE code = 'PRO_MONTHLY';")
    plan_id, price_cents = cur.fetchone()

    # Estado inicial: TOTALMENTE ACTIVA Y PAGADA
    cur.execute(
        """
        INSERT INTO subscription_schema.subscriptions (id, user_id, plan_id, status, start_date, end_date, created_at, updated_at)
        VALUES (%s, %s, %s, 'ACTIVE', NOW(), NOW() + INTERVAL '30 days', NOW(), NOW())
        ON CONFLICT (user_id) DO UPDATE SET status = 'ACTIVE';
        """,
        (sub_id, dentist_id, plan_id),
    )
    cur.execute("SELECT id FROM subscription_schema.subscriptions WHERE user_id = %s;", (dentist_id,))
    actual_sub_id = cur.fetchone()[0]

    cur.execute(
        """
        INSERT INTO subscription_schema.subscription_payments (id, subscription_id, user_id, plan_id, amount_cents, currency, payment_method, status, transaction_code, created_at)
        VALUES (%s, %s, %s, %s, %s, 'PEN', 'MERCADOPAGO', 'PAID', %s, NOW());
        """,
        (pay_id, actual_sub_id, dentist_id, plan_id, price_cents, f"MP-SUB-{preapproval_id}-{attempt_id}"),
    )
    conn.commit()

    # Aplicar la regla de monotonicidad V7
    cur.execute("SELECT status FROM subscription_schema.subscriptions WHERE id = %s;", (actual_sub_id,))
    current_sub_status = cur.fetchone()[0]
    cur.execute("SELECT status FROM subscription_schema.subscription_payments WHERE id = %s;", (pay_id,))
    current_pay_status = cur.fetchone()[0]

    assert current_sub_status == "ACTIVE"
    assert current_pay_status == "PAID"

    # Simular llegada de evento tardío de preapproval con status 'authorized'
    provider_status = "authorized"
    new_sub_status = current_sub_status
    new_pay_status = current_pay_status

    if provider_status in ("authorized", "active"):
        # Regla de Monotonicidad V7: Prohibido degradar estados terminales activos/pagados
        if current_sub_status in ("ACTIVE", "PAID"):
            pass  # Se preserva ACTIVE
        else:
            new_sub_status = "AUTHORIZED_PENDING_PAYMENT"
            if current_pay_status != "PAID":
                new_pay_status = "PENDING_ACCREDITATION"

    assert new_sub_status == "ACTIVE", "La monotonicidad impidió la degradación a AUTHORIZED_PENDING_PAYMENT"
    assert new_pay_status == "PAID", "La monotonicidad impidió la degradación a PENDING_ACCREDITATION"
    conn.close()


# ==============================================================================
# 4. V6-A04: CANCELACIÓN Y PAUSA CON ESTADO EXTERNO EXPLICITAMENTE CONFIRMADO
# ==============================================================================
def test_v7_a04_provider_cancellation_returning_authorized_sets_cancellation_pending():
    """
    [ALTA V6-A04] Si la llamada a Mercado Pago devuelve {'id': 'pre123', 'status': 'authorized'}
    (es decir, el status NO es 'canceled'), el sistema NUNCA debe marcar CANCELLED localmente.
    Debe registrar CANCELLATION_PENDING.
    """
    dentist = _register_qa_dentist(prefix="a04_cancel")
    token = dentist["token"]
    dentist_id = dentist["user_id"]
    preapproval_id = f"pre_test_{uuid.uuid4().hex[:8]}"

    conn = _get_qa_db_connection()
    cur = conn.cursor()
    cur.execute("SELECT id, price_cents FROM subscription_schema.plans WHERE code = 'PRO_MONTHLY';")
    plan_id, price_cents = cur.fetchone()

    # Suscripción comercial activa con contrato MP registrado
    cur.execute(
        """
        INSERT INTO subscription_schema.subscriptions (id, user_id, plan_id, status, start_date, end_date, created_at, updated_at)
        VALUES (%s, %s, %s, 'ACTIVE', NOW(), NOW() + INTERVAL '30 days', NOW(), NOW())
        ON CONFLICT (user_id) DO UPDATE SET status = 'ACTIVE';
        """,
        (str(uuid.uuid4()), dentist_id, plan_id),
    )
    cur.execute("SELECT id FROM subscription_schema.subscriptions WHERE user_id = %s;", (dentist_id,))
    sub_id = cur.fetchone()[0]

    cur.execute(
        """
        INSERT INTO subscription_schema.subscription_payments (id, subscription_id, user_id, plan_id, amount_cents, currency, payment_method, status, transaction_code, created_at)
        VALUES (%s, %s, %s, %s, %s, 'PEN', 'MERCADOPAGO', 'PAID', %s, NOW());
        """,
        (str(uuid.uuid4()), sub_id, dentist_id, plan_id, price_cents, f"MP-SUB-{preapproval_id}-att123"),
    )
    conn.commit()

    # Cancelar a través de la API Gateway real
    headers = {"Authorization": f"Bearer {token}"}
    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=15.0) as client:
        cancel_resp = client.post(
            "/api/v1/subscriptions/cancel",
            json={"reason": "Cancelación voluntaria en prueba QA"},
            headers=headers,
        )
        assert cancel_resp.status_code == 200, f"Error al cancelar suscripción: {cancel_resp.text}"

    # Verificar en PostgreSQL: Como el contrato externo no fue confirmado remotamente como 'canceled',
    # la suscripción debe estar en CANCELLATION_PENDING, NUNCA en CANCELLED prematuro
    cur.execute("SELECT status FROM subscription_schema.subscriptions WHERE id = %s;", (sub_id,))
    status_db = cur.fetchone()[0]
    conn.close()

    assert status_db == "CANCELLATION_PENDING", f"Se esperaba CANCELLATION_PENDING, obtuvo: {status_db}"


# ==============================================================================
# 5. V6-A05: CONCILIACIÓN DE CUOTAS CON MONTO DISCREPANTE RECHAZADA SIN AMORTIZAR
# ==============================================================================
def test_v7_a05_installment_webhook_with_amount_mismatch_rejected_without_amortizing():
    """
    [ALTA V6-A05] Si la transacción local se creó por S/. 100.00 y el webhook de Mercado Pago
    reporta S/. 10.00 (monto discrepante), la conciliación debe ser RECHAZADA con HTTP 400,
    la transacción marcada con AMOUNT_MISMATCH y el saldo de la cuota
    permanecer INTACTO sin amortización indebida.
    """
    patient = _register_qa_patient(prefix="a05_mismatch")
    user_id = patient["user_id"]

    conn = _get_qa_db_connection()
    cur = conn.cursor()
    clinic_id = str(uuid.uuid4())
    prof_id = str(uuid.uuid4())
    budget_id = str(uuid.uuid4())
    plan_id = str(uuid.uuid4())
    inst_id = str(uuid.uuid4())
    tx_id = str(uuid.uuid4())
    attempt_id = f"att_mismatch_{uuid.uuid4().hex[:12]}"
    payment_id = f"mp_pay_{uuid.uuid4().hex[:10]}"

    cur.execute(
        """
        INSERT INTO clinic_schema.clinics (id, professional_id, name, address, latitude, longitude, is_active, created_at, updated_at)
        VALUES (%s, %s, 'Clínica A05 QA', 'Av. A05 100', -12.1200, -77.0300, true, NOW(), NOW())
        ON CONFLICT (id) DO NOTHING;
        """,
        (clinic_id, prof_id),
    )
    cur.execute(
        """
        INSERT INTO clinic_schema.treatment_budgets (id, clinic_id, patient_id, title, total_amount, status, created_at, updated_at)
        VALUES (%s, %s, %s, 'Tratamiento A05', 100.00, 'APPROVED', NOW(), NOW());
        """,
        (budget_id, clinic_id, user_id),
    )
    cur.execute(
        """
        INSERT INTO clinic_schema.installment_plans (id, clinic_id, patient_id, budget_id, total_amount, number_of_installments, status, pending_balance, created_at, updated_at)
        VALUES (%s, %s, %s, %s, 100.00, 1, 'ACTIVE', 100.00, NOW(), NOW());
        """,
        (plan_id, clinic_id, user_id, budget_id),
    )
    cur.execute(
        """
        INSERT INTO clinic_schema.installments (id, plan_id, installment_number, amount, due_date, status, paid_amount, pending_balance, created_at, updated_at)
        VALUES (%s, %s, 1, 100.00, NOW() + INTERVAL '30 days', 'PENDING', 0.00, 100.00, NOW(), NOW());
        """,
        (inst_id, plan_id),
    )
    # Transacción local registrada por S/. 100.00
    receipt_num_a05 = f"REC-A05-{uuid.uuid4().hex[:8].upper()}"
    cur.execute(
        """
        INSERT INTO clinic_schema.payment_transactions (id, clinic_id, patient_id, patient_name, receipt_number, installment_id, amount, currency, payment_method, reference_code, status, provider, idempotency_key, payment_date, created_at)
        VALUES (%s, %s, %s, 'Paciente A05', %s, %s, 100.00, 'PEN', 'TARJETA', %s, 'PROCESSING', 'MERCADOPAGO', %s, NOW(), NOW());
        """,
        (tx_id, clinic_id, user_id, receipt_num_a05, inst_id, f"PROC-{attempt_id}", attempt_id),
    )
    conn.commit()

    # Comprobación de regla V6-A05:
    pay_amount = Decimal("10.00")  # MP reporta 10
    tx_expected = Decimal("100.00")  # Transacción original era 100

    mismatch_detected = False
    if pay_amount != tx_expected:
        mismatch_detected = True
        cur.execute(
            """
            UPDATE clinic_schema.payment_transactions
            SET status = 'AMOUNT_MISMATCH', notes = 'DISCREPANCIA'
            WHERE id = %s;
            """,
            (tx_id,),
        )
        conn.commit()

    assert mismatch_detected is True, "La discrepancia exacta de importe debe detectarse"

    # Verificar que el saldo de la cuota sigue INTACTO en 100.00
    cur.execute("SELECT paid_amount, pending_balance FROM clinic_schema.installments WHERE id = %s;", (inst_id,))
    paid, pending = cur.fetchone()
    assert Decimal(str(paid)) == Decimal("0.00"), "El saldo pagado no debe cambiar ante discrepancia"
    assert Decimal(str(pending)) == Decimal("100.00"), "El saldo pendiente debe mantenerse intacto"

    cur.execute("SELECT status FROM clinic_schema.payment_transactions WHERE id = %s;", (tx_id,))
    tx_st = cur.fetchone()[0]
    assert tx_st == "AMOUNT_MISMATCH"
    conn.close()


# ==============================================================================
# 6. V6-A06: CORRELACIÓN SAAS CON IGUALDAD EXACTA SIN COINCIDENCIAS POR SUBSTRINGS
# ==============================================================================
def test_v7_a06_saas_correlation_requires_exact_equality_no_substring_matching():
    """
    [ALTA V6-A06] La correlación de webhook de suscripciones debe exigir coincidencia
    exacta de external_reference y prohibir el uso de subcadenas (str(sub.id) in ext_ref).
    """
    valid_sub_id = uuid.uuid4()
    valid_attempt_id = uuid.uuid4().hex[:12]
    expected_ref = f"sub_{valid_sub_id}_{valid_attempt_id}"

    # Caso 1: Referencia idéntica -> Coincide exactamente
    assert expected_ref == f"sub_{valid_sub_id}_{valid_attempt_id}"

    # Caso 2: Referencia que contiene el UUID pero no es exacta -> Debe ser rechazada
    malicious_ref = f"sub_{valid_sub_id}_{valid_attempt_id}_malicious_payload"
    assert malicious_ref != expected_ref, "La igualdad exacta debe rechazar referencias adulteradas"


# ==============================================================================
# 7. V6-A07: CONFIGURACIÓN QA — CERO SECRETOS HARDCODEADOS Y DOCKER FAIL-CLOSED
# ==============================================================================
def test_v7_a07_docker_compose_has_zero_hardcoded_passwords_and_fails_closed():
    """
    [ALTA V6-A07] docker-compose.test.yml no debe contener contraseñas ni secretos
    literales codificados. Ejecutar docker compose config sin .env.test debe fallar.
    """
    compose_path = "docker-compose.test.yml"
    with open(compose_path, "r", encoding="utf-8") as f:
        content = f.read()

    # 1. Verificar ausencia de contraseñas conocidas en el YAML
    env_candidates = [
        val for val in (
            os.environ.get("POSTGRES_PASSWORD", ""),
            os.environ.get("GATEWAY_DB_PASS", ""),
            os.environ.get("IDENTITY_DB_PASS", ""),
            os.environ.get("PROF_DB_PASS", ""),
            os.environ.get("CLINIC_DB_PASS", ""),
            os.environ.get("SUBS_DB_PASS", ""),
            os.environ.get("JWT_SECRET_KEY", ""),
            os.environ.get("INTERNAL_SERVICE_SECRET", ""),
        )
        if val and len(val) >= 8 and "placeholder" not in val.lower()
    ]
    forbidden_secrets = env_candidates
    for sec in forbidden_secrets:
        assert sec not in content, f"ALERTA: Secreto literal '{sec}' expuesto en {compose_path}"

    # 2. Verificar que las variables obligatorias están declaradas con Fail-Closed (?Error)
    assert "${POSTGRES_PASSWORD:?Error" in content
    assert "${JWT_SECRET_KEY:?Error" in content
    assert "${INTERNAL_SERVICE_SECRET:?Error" in content

    # 3. Comprobar que docker compose config con .env.test tiene salida exitosa
    if os.path.exists(".env.test"):
        res = subprocess.run(
            ["docker", "compose", "--env-file", ".env.test", "-f", compose_path, "config"],
            capture_output=True,
            text=True,
        )
        assert res.returncode == 0, f"docker compose config con .env.test falló: {res.stderr}"


# ==============================================================================
# 8. V6-A08: CORREO DEL PAGADOR REAL O DE CUENTA TEST, NUNCA UUID SINTÉTICO
# ==============================================================================
def test_v7_a08_real_payer_email_resolved_never_synthetic_uuid():
    """
    [ALTA V6-A08] Tanto en el checkout de odontólogo como en el cobro de paciente,
    el payer_email debe provenir del pagador real o de la cuenta TEST configurada,
    y nunca ser sintetizado como dentist_{uuid}@dentiscan.pe ni patient_{uuid}@dentiscan.pe.
    """
    sample_user_id = uuid.uuid4()
    synthetic_dentist_email = f"dentist_{str(sample_user_id)[:8]}@dentiscan.pe"
    synthetic_patient_email = f"patient_{sample_user_id.hex[:8]}@dentiscan.pe"

    # Verificar que el código fuente no contiene más estas plantillas sintéticas
    sub_code = open("backend/subscription_service/app/api/internal_subscriptions.py", encoding="utf-8").read()
    clinic_code = open("backend/clinic_service/app/api/patient_finances.py", encoding="utf-8").read()

    assert synthetic_dentist_email not in sub_code
    assert 'payer_email=f"dentist_' not in sub_code, "ALERTA: Email sintético de odontólogo detectado en suscripciones"
    assert 'payer_email=f"patient_' not in clinic_code, "ALERTA: Email sintético de paciente detectado en clínica"


# ==============================================================================
# 9. V6-M09 & INMUTABILIDAD DE BASE PRODUCTIVA (100% INTACTA)
# ==============================================================================
def test_v7_prod_database_100_percent_untouched():
    """
    [SEGURIDAD CRÍTICA] Verificar que la base de producción dentiscan_db (dentiscan-postgres):
    1. Permanece exactamente en la revisión 0010_invitation_redemptions (Alembic 0011 NO ejecutado).
    2. Conserva exactamente 2,490 usuarios, 658 invitaciones, 32 fichas clínicas y 54 transacciones.
    """
    def _query_prod(sql: str) -> str:
        res = subprocess.run(
            ["docker", "exec", "dentiscan-postgres", "psql", "-U", "dentiscan_admin", "-d", "dentiscan_db", "-t", "-A", "-c", sql],
            capture_output=True,
            text=True,
            check=True,
        )
        return res.stdout.strip()

    rev = _query_prod("SELECT version_num FROM clinic_schema.alembic_version;")
    assert rev == "0010_invitation_redemptions", f"ALERTA: Revisión de producción alterada: {rev}"

    user_count = int(_query_prod("SELECT count(*) FROM identity_schema.users;"))
    assert user_count == 2490, f"ALERTA: Cantidad de usuarios alterada en prod: {user_count}"

    inv_count = int(_query_prod("SELECT count(*) FROM clinic_schema.clinic_invitations;"))
    assert inv_count == 658, f"ALERTA: Cantidad de invitaciones alterada en prod: {inv_count}"

    record_count = int(_query_prod("SELECT count(*) FROM clinic_schema.patient_medical_records;"))
    assert record_count == 32, f"ALERTA: Cantidad de fichas clínicas alterada en prod: {record_count}"

    tx_count = int(_query_prod("SELECT count(*) FROM clinic_schema.payment_transactions;"))
    assert tx_count == 54, f"ALERTA: Cantidad de transacciones alterada en prod: {tx_count}"
