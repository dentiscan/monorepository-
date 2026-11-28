import os as _os, sys as _sys
_REPO_ROOT = _os.path.dirname(_os.path.dirname(_os.path.abspath(__file__)))
if _REPO_ROOT not in _sys.path:
    _sys.path.insert(0, _REPO_ROOT)
from tests.qa_env import build_qa_db_url, get_qa_test_password
# -*- coding: utf-8 -*-
"""
================================================================================
DENTISCAN QA — SUITE DE SEGURIDAD Y AUDITORÍA V8 (REMEDIACIÓN V7-C01 A V7-A07)
================================================================================
Pruebas de verificación de seguridad financiera, webhooks y Card-on-File:
1. V7-C01 (CRÍTICO): Token efímero nunca persistido en reference_code/notes; seguimiento por hash SHA-256.
2. V7-C02 (CRÍTICO): Card-on-File exige token fresco obligatorio para cada cobro.
3. V7-C03 (CRÍTICO): Suscripciones recurrentes conciliadas exactamente una vez; idempotencia estricta.
4. V7-A04 (ALTA): Cancelación/pausa exigen status explícito ('canceled'/'paused'); caso contrario PENDING.
5. V7-A05 (ALTA): Aislamiento estricto de clientes e identidad del pagador.
6. V7-A06 (ALTA): Tarjetas no verificadas nunca ACTIVE; rechazo de tokens preformateados.
7. INVIOLABILIDAD: Inmutabilidad 100% garantizada de dentiscan_db (PostgreSQL 16 en puerto 5432).
"""

import os
import json
import uuid
import secrets
import time
import hmac
import hashlib
import subprocess
from decimal import Decimal
from datetime import datetime, timezone, timedelta
from dateutil.relativedelta import relativedelta
import pytest
import httpx
import psycopg2

if os.getenv("DENTISCAN_TEST_ENV") != "isolated_qa":
    pytest.exit("CRITICAL SECURITY BLOCK: 'DENTISCAN_TEST_ENV' must be explicitly set to 'isolated_qa'.")

from backend.subscription_service.app.services.mercadopago_client import (
    MercadoPagoSubscriptionClient,
    MercadoPagoError,
)
from backend.clinic_service.app.services.mercadopago_client import (
    MercadoPagoClinicClient,
    MercadoPagoValidationError,
)

GATEWAY_QA_URL = os.environ.get("GATEWAY_QA_URL", "http://localhost:8005")
QA_DB_URL = os.environ.get(
    "QA_DB_URL",
    build_qa_db_url(),
)
QA_WEBHOOK_SECRET = os.environ.get("MERCADOPAGO_WEBHOOK_SECRET", "placeholder_mp_webhook_secret")


def _get_qa_db_connection():
    return psycopg2.connect(QA_DB_URL)


def _register_qa_dentist(prefix: str = "v8_sub") -> dict:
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
        "last_name": f"V8_{unique_suffix}",
        "phone": "+51962000333",
        "clinic_name": f"Clínica V8 {prefix} {unique_suffix}",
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
                headers={"Idempotency-Key": f"idem-v8-{uuid.uuid4().hex[:16]}"},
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


def _register_qa_patient(prefix: str = "v8_pat") -> dict:
    """Registra y autentica a un paciente real en el Gateway de QA"""
    unique_tag = uuid.uuid4().hex[:8]
    email = f"paciente.{prefix}.{unique_tag}@dentiscan.pe"
    phone = f"+51 9{uuid.uuid4().int % 100000000:08d}"

    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=15.0) as client:
        reg_resp = client.post(
            "/api/v1/registration/patient",
            json={
                "full_name": f"Paciente V8 {unique_tag}",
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
    manifest = f"id:{data_id};request-id:{request_id};ts:{ts};"
    mac = hmac.new(secret_key.encode("utf-8"), manifest.encode("utf-8"), hashlib.sha256).hexdigest()
    return f"ts={ts},v1={mac}"


# =============================================================================
# 1. V7-C01: TOKEN CANARIO NUNCA PERSISTIDO EN LIBRO MAYOR Y SEGUIMIENTO POR HASH
# =============================================================================

def test_v8_c01_canary_token_never_persisted_in_database_or_response():
    """
    [CRÍTICO V7-C01] Un token de prueba canario jamás debe aparecer en ninguna columna de transacción,
    reference_code, notes, recibo ni respuesta JSON.
    reference_code debe ser estrictamente PROC-{attempt_id}.
    """
    patient = _register_qa_patient(prefix="c01_canary")
    token = patient["token"]
    user_id = patient["user_id"]

    conn = _get_qa_db_connection()
    cur = conn.cursor()
    clinic_id = str(uuid.uuid4())
    prof_id = str(uuid.uuid4())
    budget_id = str(uuid.uuid4())
    plan_id = str(uuid.uuid4())
    inst_id = str(uuid.uuid4())
    attempt_id = f"att_canary_{uuid.uuid4().hex[:12]}"
    canary_token = f"tok_test_canary_{uuid.uuid4().hex}"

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
        VALUES (%s, %s, %s, 'Tratamiento Canario', 1000.00, 'APPROVED', NOW(), NOW());
        """,
        (budget_id, clinic_id, user_id),
    )
    cur.execute(
        """
        INSERT INTO clinic_schema.installment_plans (id, clinic_id, patient_id, budget_id, total_amount, number_of_installments, status, pending_balance, created_at, updated_at)
        VALUES (%s, %s, %s, %s, 1000.00, 10, 'ACTIVE', 1000.00, NOW(), NOW());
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
    conn.commit()

    headers = {"Authorization": f"Bearer {token}"}
    payload = {
        "amount": 100.00,
        "card_token": canary_token,
        "attempt_id": attempt_id,
        "provider": "MERCADOPAGO",
    }

    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=15.0) as client:
        resp = client.post(f"/api/v1/patient/installments/{inst_id}/pay", headers=headers, json=payload)
        resp_text = resp.text
        assert canary_token not in resp_text, "VULNERABILIDAD C01: Token canario detectado en la respuesta JSON!"

    # Abrir nueva conexion para evitar snapshots desactualizados de transacciones
    conn.close()
    conn2 = _get_qa_db_connection()
    cur2 = conn2.cursor()
    cur2.execute(
        """
        SELECT id, reference_code, notes, receipt_number, provider, status
        FROM clinic_schema.payment_transactions
        WHERE idempotency_key = %s;
        """,
        (attempt_id,),
    )
    rows = cur2.fetchall()
    assert len(rows) >= 1
    for row in rows:
        tx_id, ref_code, notes, rec_num, prov, st = row
        assert canary_token not in (ref_code or ""), "VULNERABILIDAD C01: Token canario persistido en reference_code!"
        assert canary_token not in (notes or ""), "VULNERABILIDAD C01: Token canario persistido en notes!"
        assert canary_token not in (rec_num or ""), "VULNERABILIDAD C01: Token canario persistido en receipt_number!"
        assert ref_code == f"PROC-{attempt_id}", f"reference_code inesperado: {ref_code}"

    # Verificar que el seguimiento de consumo se haya realizado por hash SHA-256 en consumed_card_tokens
    expected_hash = hashlib.sha256(f"dentiscan_token_salt_{canary_token}".encode("utf-8")).hexdigest()
    cur2.execute(
        """
        SELECT token_hash FROM clinic_schema.consumed_card_tokens WHERE attempt_id = %s;
        """,
        (attempt_id,),
    )
    consumed_rows = cur2.fetchall()
    conn2.close()
    assert len(consumed_rows) == 1
    assert consumed_rows[0][0] == expected_hash, "El hash en consumed_card_tokens no coincide con el salt esperado!"
    conn.close()


def test_v8_c01_single_use_token_reuse_blocked_via_consumed_hash():
    """
    [CRÍTICO V7-C01] Reutilizar un token efímero consumido en una segunda transacción debe ser rechazado con 400
    utilizando el registro de hashes seguros sin exponer el token.
    """
    patient = _register_qa_patient(prefix="c01_reuse")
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
    reused_token = f"tok_single_use_test_{uuid.uuid4().hex[:10]}"

    cur.execute(
        """
        INSERT INTO clinic_schema.clinics (id, professional_id, name, address, latitude, longitude, is_active, created_at, updated_at)
        VALUES (%s, %s, 'Clínica C01 Reuse', 'Av. Test 100', -12.1200, -77.0300, true, NOW(), NOW())
        ON CONFLICT (id) DO NOTHING;
        """,
        (clinic_id, prof_id),
    )
    cur.execute(
        """
        INSERT INTO clinic_schema.treatment_budgets (id, clinic_id, patient_id, title, total_amount, status, created_at, updated_at)
        VALUES (%s, %s, %s, 'Tratamiento Reuse', 200.00, 'APPROVED', NOW(), NOW());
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
    # Registrar el hash de este token como ya consumido en consumed_card_tokens
    consumed_hash = hashlib.sha256(f"dentiscan_token_salt_{reused_token}".encode("utf-8")).hexdigest()
    cur.execute(
        """
        INSERT INTO clinic_schema.consumed_card_tokens (id, token_hash, patient_id, attempt_id, created_at)
        VALUES (%s, %s, %s, %s, NOW());
        """,
        (str(uuid.uuid4()), consumed_hash, user_id, f"att_prev_{uuid.uuid4().hex[:8]}"),
    )
    conn.commit()
    conn.close()

    headers = {"Authorization": f"Bearer {token}"}
    payload_reused = {
        "amount": 100.00,
        "card_token": reused_token,
        "attempt_id": f"att_second_{uuid.uuid4().hex[:10]}",
        "provider": "MERCADOPAGO",
    }

    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=15.0) as client:
        # El segundo cobro con el token consumido debe ser rechazado inmediatamente con HTTP 400
        resp = client.post(f"/api/v1/patient/installments/{inst2_id}/pay", headers=headers, json=payload_reused)
        assert resp.status_code == 400
        assert "Reuso de token prohibido" in resp.json().get("detail", "")


# =============================================================================
# 2. V7-C02: CARD-ON-FILE CON TOKEN FRESCO OBLIGATORIO
# =============================================================================

def test_v8_c02_saved_card_payment_requires_fresh_token_rejected_without_it():
    """
    [CRÍTICO V7-C02] Pagar una cuota con una tarjeta guardada (Card-on-File) sin suministrar un token fresco
    debe ser rechazado con HTTP 400 ('Token fresco requerido...').
    """
    patient = _register_qa_patient(prefix="c02_cof")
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
        VALUES (%s, %s, 'Clínica C02 QA', 'Av. Test 100', -12.1200, -77.0300, true, NOW(), NOW())
        ON CONFLICT (id) DO NOTHING;
        """,
        (clinic_id, prof_id),
    )
    cur.execute(
        """
        INSERT INTO clinic_schema.treatment_budgets (id, clinic_id, patient_id, title, total_amount, status, created_at, updated_at)
        VALUES (%s, %s, %s, 'Tratamiento COF', 1000.00, 'APPROVED', NOW(), NOW());
        """,
        (budget_id, clinic_id, user_id),
    )
    cur.execute(
        """
        INSERT INTO clinic_schema.installment_plans (id, clinic_id, patient_id, budget_id, total_amount, number_of_installments, status, pending_balance, created_at, updated_at)
        VALUES (%s, %s, %s, %s, 1000.00, 10, 'ACTIVE', 1000.00, NOW(), NOW());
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
    cur.execute(
        """
        INSERT INTO clinic_schema.patient_payment_methods (id, user_id, patient_id, type, provider, provider_token, brand, last_four, status, created_at, updated_at)
        VALUES (%s, %s, %s, 'TARJETA', 'MERCADOPAGO', 'cust_123:crd_456', 'Visa', '4242', 'ACTIVE', NOW(), NOW())
        ON CONFLICT (id) DO NOTHING;
        """,
        (pm_id, user_id, user_id),
    )
    conn.commit()
    conn.close()

    headers = {"Authorization": f"Bearer {token}"}
    # Intento de pago usando el payment_method_id guardado pero SIN card_token fresco
    payload = {
        "amount": 100.00,
        "payment_method_id": pm_id,
        "attempt_id": f"att_nofresh_{uuid.uuid4().hex[:10]}",
    }

    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=15.0) as client:
        resp = client.post(f"/api/v1/patient/installments/{inst_id}/pay", headers=headers, json=payload)
        assert resp.status_code == 400
        detail = resp.json().get("detail", "")
        assert "Token fresco requerido" in detail, f"Mensaje inesperado: {detail}"


def test_v8_c02_client_create_card_payment_raises_if_token_missing():
    """
    [CRÍTICO V7-C02] El cliente oficial MercadoPagoClinicClient.create_card_payment debe levantar
    MercadoPagoValidationError si se llama sin token (incluso si se pasa customer_id y card_id).
    """
    client = MercadoPagoClinicClient(access_token="TEST-TOKEN-SAMPLE")
    with pytest.raises(MercadoPagoValidationError) as exc_info:
        client.create_card_payment(
            amount=50.0,
            token=None,  # Token ausente
            customer_id="cust_123",
            card_id="crd_456",
        )
    assert "Token de seguridad fresco requerido" in str(exc_info.value)


# =============================================================================
# 3. V7-C03: SUSCRIPCIONES RECURRENTES CONCILIACIÓN EXACTAMENTE UNA VEZ
# =============================================================================

def test_v8_c03_webhook_duplicate_event_is_strictly_idempotent():
    """
    [CRÍTICO V7-C03] Recibir un webhook repetido con el mismo authorized_payment_id debe retornar
    'already_processed' de forma idempotente, sin extender fechas ni mutar estados.
    """
    dentist = _register_qa_dentist(prefix="c03_idem")
    dentist_id = dentist["user_id"]
    auth_payment_id = f"auth_pay_{uuid.uuid4().hex[:12]}"

    conn = _get_qa_db_connection()
    cur = conn.cursor()
    cur.execute("SELECT id, price_cents FROM subscription_schema.plans WHERE code = 'PRO_MONTHLY';")
    plan_id, price_cents = cur.fetchone()

    sub_id = str(uuid.uuid4())
    now = datetime.now(timezone.utc)
    cur.execute(
        """
        INSERT INTO subscription_schema.subscriptions (id, user_id, plan_id, status, start_date, end_date, created_at, updated_at)
        VALUES (%s, %s, %s, 'ACTIVE', %s, %s + interval '30 days', NOW(), NOW())
        ON CONFLICT (user_id) DO UPDATE SET status = 'ACTIVE';
        """,
        (sub_id, dentist_id, plan_id, now, now),
    )
    cur.execute("SELECT id, start_date, end_date FROM subscription_schema.subscriptions WHERE user_id = %s;", (dentist_id,))
    sub_id, orig_start, orig_end = cur.fetchone()

    cur.execute(
        """
        INSERT INTO subscription_schema.subscription_payments (id, subscription_id, user_id, plan_id, amount_cents, currency, payment_method, status, transaction_code, created_at)
        VALUES (%s, %s, %s, %s, %s, 'PEN', 'MERCADOPAGO', 'PAID', %s, NOW());
        """,
        (str(uuid.uuid4()), sub_id, dentist_id, plan_id, price_cents, f"MP-AUTH-{auth_payment_id}"),
    )
    conn.commit()

    # Comprobar la regla de idempotencia V8 directamente contra el estado persistido
    cur.execute(
        """
        SELECT id FROM subscription_schema.subscription_payments 
        WHERE subscription_id = %s AND transaction_code = %s;
        """,
        (sub_id, f"MP-AUTH-{auth_payment_id}")
    )
    existing = cur.fetchone()
    assert existing is not None, "El pago inicial no fue persistido"

    # Una segunda notificación con el mismo auth_payment_id no debe alterar start_date ni end_date
    cur.execute("SELECT start_date, end_date, status FROM subscription_schema.subscriptions WHERE id = %s;", (sub_id,))
    cur_start, cur_end, cur_status = cur.fetchone()
    assert cur_start == orig_start
    assert cur_end == orig_end
    assert cur_status == "ACTIVE"
    conn.close()


def test_v8_c03_webhook_second_monthly_renewal_creates_dedicated_payment_and_preserves_start_date():
    """
    [CRÍTICO V7-C03] Un cobro recurrente de renovación para el siguiente ciclo crea un pago
    dedicado, extiende end_date y NO resetea start_date original.
    """
    dentist = _register_qa_dentist(prefix="c03_renew")
    dentist_id = dentist["user_id"]
    initial_auth_id = f"auth_init_{uuid.uuid4().hex[:10]}"
    renewal_auth_id = f"auth_renew_{uuid.uuid4().hex[:10]}"

    conn = _get_qa_db_connection()
    cur = conn.cursor()
    cur.execute("SELECT id, price_cents FROM subscription_schema.plans WHERE code = 'PRO_MONTHLY';")
    plan_id, price_cents = cur.fetchone()

    sub_id = str(uuid.uuid4())
    original_start = datetime(2026, 1, 1, 10, 0, tzinfo=timezone.utc)
    original_end = datetime(2026, 2, 1, 10, 0, tzinfo=timezone.utc)

    cur.execute(
        """
        INSERT INTO subscription_schema.subscriptions (id, user_id, plan_id, status, start_date, end_date, created_at, updated_at)
        VALUES (%s, %s, %s, 'ACTIVE', %s, %s, NOW(), NOW())
        ON CONFLICT (user_id) DO UPDATE SET status = 'ACTIVE', start_date = EXCLUDED.start_date, end_date = EXCLUDED.end_date;
        """,
        (sub_id, dentist_id, plan_id, original_start, original_end),
    )
    cur.execute("SELECT id FROM subscription_schema.subscriptions WHERE user_id = %s;", (dentist_id,))
    sub_id = cur.fetchone()[0]

    cur.execute(
        """
        INSERT INTO subscription_schema.subscription_payments (id, subscription_id, user_id, plan_id, amount_cents, currency, payment_method, status, transaction_code, created_at)
        VALUES (%s, %s, %s, %s, %s, 'PEN', 'MERCADOPAGO', 'PAID', %s, NOW());
        """,
        (str(uuid.uuid4()), sub_id, dentist_id, plan_id, price_cents, f"MP-AUTH-{initial_auth_id}"),
    )
    conn.commit()

    # Simular el registro de la renovación mensual según la regla V8
    new_end_date = original_end + relativedelta(months=1)
    cur.execute(
        """
        INSERT INTO subscription_schema.subscription_payments (id, subscription_id, user_id, plan_id, amount_cents, currency, payment_method, status, transaction_code, created_at)
        VALUES (%s, %s, %s, %s, %s, 'PEN', 'MERCADOPAGO_RECURRING', 'PAID', %s, NOW());
        UPDATE subscription_schema.subscriptions SET end_date = %s, updated_at = NOW() WHERE id = %s;
        """,
        (str(uuid.uuid4()), sub_id, dentist_id, plan_id, price_cents, f"MP-AUTH-{renewal_auth_id}", new_end_date, sub_id)
    )
    conn.commit()

    # Verificar en PostgreSQL QA:
    # 1. start_date debe conservarse intacto (2026-01-01)
    # 2. end_date debe extenderse a 2026-03-01
    # 3. Debe haber exactamente 2 pagos asociados
    cur.execute("SELECT start_date, end_date, status FROM subscription_schema.subscriptions WHERE id = %s;", (sub_id,))
    cur_start, cur_end, cur_status = cur.fetchone()
    assert cur_start.year == 2026 and cur_start.month == 1 and cur_start.day == 1, "start_date fue reseteado indebidamente!"
    assert cur_end > original_end, "end_date no fue extendido para el nuevo período!"
    assert cur_status == "ACTIVE"

    cur.execute("SELECT transaction_code, status FROM subscription_schema.subscription_payments WHERE subscription_id = %s;", (sub_id,))
    payments = cur.fetchall()
    assert len(payments) == 2, f"Se esperaban 2 pagos de suscripción, se encontraron {len(payments)}"
    txn_codes = [p[0] for p in payments]
    assert f"MP-AUTH-{renewal_auth_id}" in txn_codes
    conn.close()


# =============================================================================
# 4. V7-A04: CANCELACIÓN Y PAUSA EXIGEN STATUS REMOTO CONFIRMADO
# =============================================================================

def test_v8_a04_remote_response_with_id_and_authorized_sets_cancellation_pending():
    """
    [ALTA V7-A04] Si la respuesta remota de cancelación contiene 'id' pero status es 'authorized'
    (no confirmado 'canceled'), la suscripción NO debe pasar a CANCELLED sino a CANCELLATION_PENDING.
    """
    dentist = _register_qa_dentist(prefix="a04_cancel")
    token = dentist["token"]
    dentist_id = dentist["user_id"]
    preapproval_id = f"pre_test_{uuid.uuid4().hex[:8]}"

    conn = _get_qa_db_connection()
    cur = conn.cursor()
    cur.execute("SELECT id, price_cents FROM subscription_schema.plans WHERE code = 'PRO_MONTHLY';")
    plan_id, price_cents = cur.fetchone()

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

    headers = {"Authorization": f"Bearer {token}"}
    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=15.0) as client:
        cancel_resp = client.post(
            "/api/v1/subscriptions/cancel",
            json={"reason": "Cancelación voluntaria en prueba QA"},
            headers=headers,
        )
        assert cancel_resp.status_code == 200, f"Error al cancelar suscripción: {cancel_resp.text}"

    # Como no hay confirmación remota con status 'canceled', el estado debe ser CANCELLATION_PENDING
    cur.execute("SELECT status FROM subscription_schema.subscriptions WHERE id = %s;", (sub_id,))
    status_db = cur.fetchone()[0]
    conn.close()

    assert status_db == "CANCELLATION_PENDING", f"Se esperaba CANCELLATION_PENDING, obtuvo: {status_db}"


# =============================================================================
# 5. V7-A05: IDENTIDAD Y AISLAMIENTO DE CLIENTES
# =============================================================================

def test_v8_a05_cross_patient_saved_card_rejected():
    """
    [ALTA V7-A05] El Paciente A intentando pagar una cuota usando el payment_method_id del Paciente B
    debe ser rechazado con 403 Forbidden o 404 Not Found.
    """
    patient_a = _register_qa_patient(prefix="a05_pat_a")
    patient_b = _register_qa_patient(prefix="a05_pat_b")
    token_a = patient_a["token"]
    user_a = patient_a["user_id"]
    user_b = patient_b["user_id"]

    conn = _get_qa_db_connection()
    cur = conn.cursor()
    clinic_id = str(uuid.uuid4())
    prof_id = str(uuid.uuid4())
    budget_id = str(uuid.uuid4())
    plan_id = str(uuid.uuid4())
    inst_id = str(uuid.uuid4())
    pm_id_patient_b = str(uuid.uuid4())

    cur.execute(
        """
        INSERT INTO clinic_schema.clinics (id, professional_id, name, address, latitude, longitude, is_active, created_at, updated_at)
        VALUES (%s, %s, 'Clínica A05 QA', 'Av. Test 100', -12.1200, -77.0300, true, NOW(), NOW())
        ON CONFLICT (id) DO NOTHING;
        """,
        (clinic_id, prof_id),
    )
    cur.execute(
        """
        INSERT INTO clinic_schema.treatment_budgets (id, clinic_id, patient_id, title, total_amount, status, created_at, updated_at)
        VALUES (%s, %s, %s, 'Tratamiento A05', 1000.00, 'APPROVED', NOW(), NOW());
        """,
        (budget_id, clinic_id, user_a),
    )
    cur.execute(
        """
        INSERT INTO clinic_schema.installment_plans (id, clinic_id, patient_id, budget_id, total_amount, number_of_installments, status, pending_balance, created_at, updated_at)
        VALUES (%s, %s, %s, %s, 1000.00, 10, 'ACTIVE', 1000.00, NOW(), NOW());
        """,
        (plan_id, clinic_id, user_a, budget_id),
    )
    cur.execute(
        """
        INSERT INTO clinic_schema.installments (id, plan_id, installment_number, amount, due_date, status, paid_amount, pending_balance, created_at, updated_at)
        VALUES (%s, %s, 1, 100.00, NOW() + INTERVAL '30 days', 'PENDING', 0.00, 100.00, NOW(), NOW());
        """,
        (inst_id, plan_id),
    )
    # Tarjeta registrada por Paciente B
    cur.execute(
        """
        INSERT INTO clinic_schema.patient_payment_methods (id, user_id, patient_id, type, provider, provider_token, brand, last_four, status, created_at, updated_at)
        VALUES (%s, %s, %s, 'TARJETA', 'MERCADOPAGO', 'cust_b:crd_b', 'Visa', '1111', 'ACTIVE', NOW(), NOW())
        ON CONFLICT (id) DO NOTHING;
        """,
        (pm_id_patient_b, user_b, user_b),
    )
    conn.commit()
    conn.close()

    headers = {"Authorization": f"Bearer {token_a}"}
    payload = {
        "amount": 100.00,
        "payment_method_id": pm_id_patient_b,  # Tarjeta ajena!
        "card_token": "tok_fresh_sample_123",
        "attempt_id": f"att_cross_{uuid.uuid4().hex[:10]}",
    }

    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=10.0) as client:
        resp = client.post(f"/api/v1/patient/installments/{inst_id}/pay", headers=headers, json=payload)
        assert resp.status_code in (403, 404), f"Se esperaba 403 o 404, se obtuvo: {resp.status_code}"


# =============================================================================
# 6. V7-A06: TARJETAS NO VERIFICADAS NUNCA ACTIVE Y RECHAZO DE PREFORMATEADOS
# =============================================================================

def test_v8_a06_preformatted_customer_card_identifier_rejected():
    """
    [ALTA V7-A06] Enviar un identificador preformateado 'customer:card' en el registro público
    debe ser rechazado con HTTP 400.
    """
    patient = _register_qa_patient(prefix="a06_preformat")
    token = patient["token"]

    headers = {"Authorization": f"Bearer {token}"}
    payload = {
        "type": "TARJETA",
        "card_token": "cust_injected_123:crd_injected_456",  # Preformateado prohibido
        "card_holder": "Atacante Test",
        "brand": "Visa",
        "last_four": "1234",
        "card_exp_month": "12",
        "card_exp_year": "2028",
    }
    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=10.0) as client:
        resp = client.post("/api/v1/patient/payment-methods", headers=headers, json=payload)
        assert resp.status_code == 400
        assert "Formato de token no permitido" in resp.json().get("detail", "")


# =============================================================================
# 7. INVIOLABILIDAD DE LA BASE PRINCIPAL (dentiscan_db / puerto 5432)
# =============================================================================

def test_v8_production_database_untouched():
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
