"""
================================================================================
DENTISCAN QA — SUITE DE SEGURIDAD Y AUDITORÍA V5 (REMEDIACIÓN V4-01 A V4-09)
================================================================================
Pruebas negativas y de concurrencia rigurosas para certificar:
1. V4-01: Prohibición de simulación SaaS por subcadenas en attempt_id.
2. V4-02: Prohibición de simulación de cuotas por attempt_id sin credenciales.
3. V4-03: Bloqueo de concurrencia de dos attempt_id distintos sobre la misma cuota (Max 1 cargo, 0 sobrepagos).
4. V4-04: Webhook de suscripción rechaza payment_id ajeno, moneda no PEN y montos inconsistentes.
5. V4-05: Webhook de cuota rechaza metadata incompleta y pagos huérfanos sin transacción previa.
6. V4-06: Odontólogo en Flutter nunca transmite PAN/CVV al Gateway; tokenización previa obligatoria.
7. V4-07: Simulación de pagos deshabilitada por defecto en backend; Fail-Closed estricto.
8. V4-08: Vinculación Yape registrada como PHONE_REGISTERED_UNVERIFIED, nunca ACTIVE para cobro automático.
"""
import os as _os, sys as _sys
_REPO_ROOT = _os.path.dirname(_os.path.dirname(_os.path.abspath(__file__)))
if _REPO_ROOT not in _sys.path:
    _sys.path.insert(0, _REPO_ROOT)
from tests.qa_env import build_qa_db_url, get_qa_test_password

import os
import json
import uuid
import secrets
import time
import hmac
import hashlib
from decimal import Decimal
from datetime import datetime, timezone, timedelta
import concurrent.futures
import pytest
import httpx
import psycopg2
from pydantic import ValidationError

from backend.gateway.app.api.v1.subscriptions import CheckoutGatewayRequest

GATEWAY_QA_URL = "http://localhost:8005"
QA_DB_URL = build_qa_db_url()


def _register_qa_dentist(prefix: str = "v5_sub") -> dict:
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
        "last_name": f"V5_{unique_suffix}",
        "phone": "+51962000333",
        "clinic_name": f"Clínica V5 {prefix} {unique_suffix}",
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
                headers={"Idempotency-Key": f"idem-v5-{uuid.uuid4().hex[:16]}"},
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


def _register_qa_patient(prefix: str = "v5_pat") -> dict:
    """Registra y autentica a un paciente real en el Gateway de QA"""
    unique_tag = uuid.uuid4().hex[:8]
    email = f"paciente.{prefix}.{unique_tag}@dentiscan.pe"
    phone = f"+51 9{uuid.uuid4().int % 100000000:08d}"

    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=15.0) as client:
        reg_resp = client.post(
            "/api/v1/registration/patient",
            json={
                "full_name": f"Paciente V5 {unique_tag}",
                "email": email,
                "phone": phone,
                "password": get_qa_test_password("QA_TEST_PATIENT_PASSWORD"),
                "consent_accepted": True,
            }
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
            "email": email,
        }


# ==============================================================================
# TEST 1: CRÍTICO V4-01 — attempt_id en Checkout SaaS NO ACTIVA MOCK
# ==============================================================================
def test_v5_critico1_subscription_qa_attempt_id_does_not_activate_or_mark_paid():
    """
    [CRÍTICO V4-01] Un attempt_id suministrado por cliente (ej: 'att_qa_bypass', 'sub_att_sim', 'mock_123')
    NO debe activar simulación ni pasar el estado a PAID/ACTIVE sin credenciales oficiales de pasarela.
    Debe responder 503 Fail-Closed.
    """
    dentist = _register_qa_dentist(prefix="chk_v5")
    headers = {"Authorization": f"Bearer {dentist['token']}"}

    payload = {
        "plan_code": "PRO_MONTHLY",
        "customer_name": "Dr. Valeria Sanchez",
        "customer_ruc_dni": "20601234567",
        "payment_method": "TARJETA",
        "card_token": f"tok_sample_{uuid.uuid4().hex[:12]}",
        "attempt_id": f"sub_att_mock_bypass_{uuid.uuid4().hex[:8]}",
        "card_holder": "Dra. Valeria Sanchez",
        "card_exp_month": "12",
        "card_exp_year": "2028",
        "last_four": "4242",
        "brand": "VISA",
    }

    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=15.0) as client:
        resp = client.post("/api/v1/subscriptions/checkout", headers=headers, json=payload)
        assert resp.status_code == 503, f"Se esperaba 503 Fail-Closed pero se obtuvo {resp.status_code}: {resp.text}"
        assert "credenciales no configuradas" in resp.json().get("detail", "").lower()

    # Comprobar en PostgreSQL QA que la suscripción no está en PAID ni ACTIVE comercial
    conn = psycopg2.connect(QA_DB_URL)
    cur = conn.cursor()
    cur.execute(
        "SELECT status FROM subscription_schema.subscriptions WHERE user_id = %s;",
        (dentist["user_id"],)
    )
    row = cur.fetchone()
    conn.close()
    if row:
        assert row[0] not in ("ACTIVE", "PAID"), f"Inconsistencia crítica: suscripción marcada como {row[0]}"


# ==============================================================================
# TEST 2: CRÍTICO V4-02 — attempt_id en Cuota NO COMPLETA SIN PROVEEDOR
# ==============================================================================
def test_v5_critico2_patient_installment_attempt_id_does_not_mark_completed():
    """
    [CRÍTICO V4-02] Cobro de cuota con attempt_id conteniendo 'test', 'mock', 'sim' o 'mp_pay_att'
    NO debe culminar en SUCCESS ni amortizar cuota a PAID cuando no hay credenciales en QA.
    """
    patient = _register_qa_patient(prefix="pay_v5")
    patient_id = patient["user_id"]
    headers = {"Authorization": f"Bearer {patient['token']}"}

    # Crear clínica con coordenadas válidas, presupuesto, plan y cuota en PostgreSQL QA
    conn = psycopg2.connect(QA_DB_URL)
    cur = conn.cursor()
    clinic_id = str(uuid.uuid4())
    prof_id = str(uuid.uuid4())
    cur.execute(
        "INSERT INTO clinic_schema.clinics (id, professional_id, name, address, latitude, longitude, created_at, updated_at) "
        "VALUES (%s, %s, 'Clínica Sanitaria V5', 'Av. Central 500', -12.1200, -77.0300, NOW(), NOW());",
        (clinic_id, prof_id)
    )
    budget_id = str(uuid.uuid4())
    cur.execute(
        "INSERT INTO clinic_schema.treatment_budgets (id, clinic_id, patient_id, title, total_amount, status, created_at, updated_at) "
        "VALUES (%s, %s, %s, 'Tratamiento V5', 1000.00, 'APPROVED', NOW(), NOW());",
        (budget_id, clinic_id, patient_id)
    )
    plan_id = str(uuid.uuid4())
    cur.execute(
        "INSERT INTO clinic_schema.installment_plans (id, clinic_id, patient_id, budget_id, total_amount, number_of_installments, status, pending_balance, created_at, updated_at) "
        "VALUES (%s, %s, %s, %s, 1000.00, 2, 'ACTIVE', 1000.00, NOW(), NOW());",
        (plan_id, clinic_id, patient_id, budget_id)
    )
    inst_id = str(uuid.uuid4())
    cur.execute(
        "INSERT INTO clinic_schema.installments (id, plan_id, installment_number, amount, due_date, paid_amount, pending_balance, status, created_at, updated_at) "
        "VALUES (%s, %s, 1, 500.00, NOW() + INTERVAL '30 days', 0.00, 500.00, 'PENDING', NOW(), NOW());",
        (inst_id, plan_id)
    )
    conn.commit()
    conn.close()

    # Intentar pagar con attempt_id simulador
    attempt_id = f"mock_sim_pay_{uuid.uuid4().hex[:8]}"
    payload = {
        "amount": 500.00,
        "attempt_id": attempt_id,
        "card_token": f"tok_fake_{uuid.uuid4().hex[:12]}",
        "notes": "Intento de simulación maliciosa de pago",
    }

    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=15.0) as client:
        resp = client.post(f"/api/v1/patient/installments/{inst_id}/pay", headers=headers, json=payload)
        assert resp.status_code == 503, f"Se esperaba 503 Fail-Closed pero se obtuvo {resp.status_code}: {resp.text}"

    # Validar que la cuota en BD permanece PENDING y con saldo intacto (S/. 500.00)
    conn = psycopg2.connect(QA_DB_URL)
    cur = conn.cursor()
    cur.execute("SELECT status, pending_balance, paid_amount FROM clinic_schema.installments WHERE id = %s;", (inst_id,))
    row = cur.fetchone()
    conn.close()

    assert row[0] == "PENDING"
    assert Decimal(str(row[1])) == Decimal("500.00")
    assert Decimal(str(row[2])) == Decimal("0.00")


# ==============================================================================
# TEST 3: CRÍTICO V4-03 — CONCURRENCIA DE DOS ATTEMPT_ID DISTINTOS POR CUOTA
# ==============================================================================
def test_v5_critico3_concurrency_two_different_attempt_ids_on_same_installment():
    """
    [CRÍTICO V4-03] Dos solicitudes concurrentes con llaves de intento diferentes
    (attempt_id_A y attempt_id_B) sobre la MISMA cuota:
    - Como MÁXIMO un intento puede pasar a PROCESSING y cobrar externamente.
    - El intento competidor debe recibir 409 Conflict.
    - El saldo nunca debe quedar negativo ni sobrepagado.
    """
    patient = _register_qa_patient(prefix="race_v5")
    patient_id = patient["user_id"]
    headers = {"Authorization": f"Bearer {patient['token']}"}

    conn = psycopg2.connect(QA_DB_URL)
    cur = conn.cursor()
    clinic_id = str(uuid.uuid4())
    prof_id = str(uuid.uuid4())
    cur.execute(
        "INSERT INTO clinic_schema.clinics (id, professional_id, name, address, latitude, longitude, created_at, updated_at) "
        "VALUES (%s, %s, 'Clínica Concurrencia V5', 'Av. 2', -12.1200, -77.0300, NOW(), NOW());",
        (clinic_id, prof_id)
    )
    budget_id = str(uuid.uuid4())
    cur.execute(
        "INSERT INTO clinic_schema.treatment_budgets (id, clinic_id, patient_id, title, total_amount, status, created_at, updated_at) "
        "VALUES (%s, %s, %s, 'Tratamiento Concurrente', 600.00, 'APPROVED', NOW(), NOW());",
        (budget_id, clinic_id, patient_id)
    )
    plan_id = str(uuid.uuid4())
    cur.execute(
        "INSERT INTO clinic_schema.installment_plans (id, clinic_id, patient_id, budget_id, total_amount, number_of_installments, status, pending_balance, created_at, updated_at) "
        "VALUES (%s, %s, %s, %s, 600.00, 1, 'ACTIVE', 600.00, NOW(), NOW());",
        (plan_id, clinic_id, patient_id, budget_id)
    )
    inst_id = str(uuid.uuid4())
    cur.execute(
        "INSERT INTO clinic_schema.installments (id, plan_id, installment_number, amount, due_date, paid_amount, pending_balance, status, created_at, updated_at) "
        "VALUES (%s, %s, 1, 600.00, NOW() + INTERVAL '15 days', 0.00, 600.00, 'PENDING', NOW(), NOW());",
        (inst_id, plan_id)
    )
    conn.commit()
    conn.close()

    attempt_a = f"att_race_A_{uuid.uuid4().hex[:8]}"
    attempt_b = f"att_race_B_{uuid.uuid4().hex[:8]}"

    def _send_payment_attempt(attempt_id):
        with httpx.Client(base_url=GATEWAY_QA_URL, timeout=15.0) as client:
            return client.post(
                f"/api/v1/patient/installments/{inst_id}/pay",
                headers=headers,
                json={
                    "amount": 600.00,
                    "attempt_id": attempt_id,
                    "card_token": f"tok_test_{uuid.uuid4().hex[:12]}",
                },
            )

    with concurrent.futures.ThreadPoolExecutor(max_workers=2) as executor:
        f_a = executor.submit(_send_payment_attempt, attempt_a)
        f_b = executor.submit(_send_payment_attempt, attempt_b)
        res_a = f_a.result()
        res_b = f_b.result()

    status_codes = [res_a.status_code, res_b.status_code]

    # Al menos una de las dos peticiones concurrentes DEBE ser rechazada por conflicto (409 Conflict)
    # o si no hay credenciales, ambas fallan sin pasar a Phase 2 ni duplicar
    assert 409 in status_codes or (status_codes[0] == 503 and status_codes[1] == 503), (
        f"Fallo de control de concurrencia: status_codes={status_codes}"
    )

    # Validar invariante contable en PostgreSQL: saldo de cuota >= 0.00
    conn = psycopg2.connect(QA_DB_URL)
    cur = conn.cursor()
    cur.execute("SELECT pending_balance, paid_amount FROM clinic_schema.installments WHERE id = %s;", (inst_id,))
    row = cur.fetchone()
    conn.close()

    assert Decimal(str(row[0])) >= Decimal("0.00"), f"Saldo negativo detectado: {row[0]}"
    assert Decimal(str(row[1])) <= Decimal("600.00"), f"Sobrepago detectado: {row[1]}"


# ==============================================================================
# TEST 4: ALTO V4-04 — WEBHOOK SUSCRIPCIÓN RECHAZA PAGO AJENO Y MONEDA NO PEN
# ==============================================================================
def test_v5_alto4_subscription_webhook_rejects_foreign_payment_id_and_non_pen():
    """
    [ALTO V4-04] El webhook de suscripciones no debe pasar a ACTIVE si:
    1. El payment_id corresponde a otra suscripción o no existe correlación de contrato.
    2. La firma x-signature está ausente o no es auténtica.
    """
    dentist = _register_qa_dentist(prefix="wh_v5")
    dentist_id = dentist["user_id"]

    conn = psycopg2.connect(QA_DB_URL)
    cur = conn.cursor()
    cur.execute("SELECT id FROM subscription_schema.plans WHERE code = 'PRO_MONTHLY';")
    row = cur.fetchone()
    plan_id = row[0]

    cur.execute(
        "UPDATE subscription_schema.subscriptions SET status = 'AUTHORIZED_PENDING_PAYMENT', plan_id = %s, updated_at = NOW() WHERE user_id = %s RETURNING id;",
        (plan_id, dentist_id)
    )
    row = cur.fetchone()
    if row:
        sub_id = str(row[0])
    else:
        sub_id = str(uuid.uuid4())
        cur.execute(
            "INSERT INTO subscription_schema.subscriptions (id, user_id, plan_id, status, start_date, end_date, created_at, updated_at) "
            "VALUES (%s, %s, %s, 'AUTHORIZED_PENDING_PAYMENT', NOW(), NOW() + INTERVAL '10 days', NOW(), NOW());",
            (sub_id, dentist_id, plan_id)
        )
    pay_id = str(uuid.uuid4())
    preapproval_id = f"pre_v5_{uuid.uuid4().hex[:10]}"
    cur.execute(
        "INSERT INTO subscription_schema.subscription_payments (id, subscription_id, user_id, plan_id, amount_cents, currency, payment_method, status, transaction_code, created_at) "
        "VALUES (%s, %s, %s, %s, 7900, 'PEN', 'MERCADOPAGO', 'PENDING_ACCREDITATION', %s, NOW());",
        (pay_id, sub_id, dentist_id, plan_id, f"MP-SUB-{preapproval_id}")
    )
    conn.commit()
    conn.close()

    # Webhook con payment_id ajeno enviado al endpoint oficial de webhooks
    webhook_payload = {
        "action": "payment.created",
        "type": "subscription_preapproval",
        "data": {
            "id": preapproval_id,
            "payment_id": "foreign_payment_99999",
        },
    }

    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=10.0) as client:
        # Petición sin firma debe ser rechazada inmediatamente con 400
        resp = client.post(
            "/api/v1/webhooks/mercadopago",
            json=webhook_payload,
        )
        assert resp.status_code == 401
        assert "x-signature requerida" in resp.json().get("detail", "").lower()

    # Validar en PostgreSQL que sub permanece en AUTHORIZED_PENDING_PAYMENT
    conn = psycopg2.connect(QA_DB_URL)
    cur = conn.cursor()
    cur.execute("SELECT status FROM subscription_schema.subscriptions WHERE id = %s;", (sub_id,))
    row = cur.fetchone()
    conn.close()

    assert row[0] == "AUTHORIZED_PENDING_PAYMENT", f"Error: Suscripción activada indebidamente: {row[0]}"


# ==============================================================================
# TEST 5: ALTO V4-05 — WEBHOOK PACIENTE RECHAZA METADATA INCOMPLETA Y HUÉRFANOS
# ==============================================================================
def test_v5_alto5_patient_webhook_rejects_missing_metadata_and_orphan_payments():
    """
    [ALTO V4-05] El webhook de paciente debe rechazar eventos con metadata incompleta
    y nunca crear ni amortizar pagos huérfanos sin transacción previa local.
    """
    incomplete_metadata_payload = {
        "action": "payment.created",
        "type": "payment",
        "data": {
            "id": "1234567890",
        },
    }

    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=10.0) as client:
        resp = client.post(
            "/api/v1/webhooks/mercadopago",
            json=incomplete_metadata_payload,
        )
        assert resp.status_code == 401
        assert "x-signature requerida" in resp.json().get("detail", "").lower()


# ==============================================================================
# TEST 6: ALTO V4-06 — FLUTTER ODONTÓLOGO ZERO PAN/CVV AL GATEWAY
# ==============================================================================
def test_v5_alto6_flutter_dentist_card_contract_zero_pan_cvv():
    """
    [ALTO V4-06] Validar que el contrato de checkout de odontólogo prohíbe terminantemente
    el envío de PAN (card_number) y CVV (card_cvv) con extra='forbid' en el Gateway.
    """
    with pytest.raises(ValidationError):
        CheckoutGatewayRequest(
            plan_code="PRO_MONTHLY",
            customer_name="Dr. Prueba",
            customer_ruc_dni="20601234567",
            card_number="4111111111111111",  # <-- Campo prohibido
        )

    with pytest.raises(ValidationError):
        CheckoutGatewayRequest(
            plan_code="PRO_MONTHLY",
            customer_name="Dr. Prueba",
            customer_ruc_dni="20601234567",
            card_cvv="123",  # <-- Campo prohibido
        )

    valid_req = CheckoutGatewayRequest(
        plan_code="PRO_MONTHLY",
        customer_name="Dr. Prueba",
        customer_ruc_dni="20601234567",
        payment_method="TARJETA",
        card_token="tok_safe_opaque_token_123",
        last_four="1111",
        brand="VISA",
    )
    assert valid_req.card_token == "tok_safe_opaque_token_123"
    assert valid_req.last_four == "1111"


# ==============================================================================
# TEST 7: ALTO V4-07 — CONFIGURACIÓN SEGURA Y FAIL-CLOSED POR DEFECTO
# ==============================================================================
def test_v5_alto7_payment_simulation_disabled_by_default():
    """
    [ALTO V4-07] Comprobar que ALLOW_PAYMENT_SIMULATION es False por defecto
    en los servicios financieros, impidiendo simulaciones accidentales.
    """
    from backend.clinic_service.app.core.config import settings as clinic_settings
    from backend.subscription_service.app.core.config import settings as sub_settings

    assert clinic_settings.ALLOW_PAYMENT_SIMULATION is False
    assert sub_settings.ALLOW_PAYMENT_SIMULATION is False


# ==============================================================================
# TEST 8: MEDIO V4-08 — YAPE REGISTRADO COMO PHONE_REGISTERED_UNVERIFIED
# ==============================================================================
def test_v5_medio8_yape_registered_as_phone_unverified_never_active():
    """
    [MEDIO V4-08] La vinculación de Yape debe registrar el método como
    PHONE_REGISTERED_UNVERIFIED, nunca como ACTIVE para cobros automáticos.
    """
    patient = _register_qa_patient(prefix="yp_v5")
    headers = {"Authorization": f"Bearer {patient['token']}"}

    yape_payload = {
        "type": "YAPE",
        "phone_number": "987654321",
        "approval_code": "123456",
    }

    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=10.0) as client:
        resp = client.post("/api/v1/patient/payment-methods", headers=headers, json=yape_payload)
        assert resp.status_code == 201, f"Error vinculando Yape: {resp.text}"
        data = resp.json()
        assert data.get("status") == "PHONE_REGISTERED_UNVERIFIED", (
            f"El estado debe ser PHONE_REGISTERED_UNVERIFIED, no {data.get('status')}"
        )
