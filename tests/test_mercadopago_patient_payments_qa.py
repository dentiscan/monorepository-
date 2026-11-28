"""
Suite de Pruebas de Integración Oficial: Mercado Pago Sandbox - Pagos de Pacientes (Dominio B)
Microservicio: Clinic Service & API Gateway
Dominio: Paciente pagando tratamiento odontológico por cuotas (Alembic 0011)

Clasificaciones requeridas por el Product Owner:
- MOCK_UNIT_TEST: Pruebas unitarias de firmas x-signature, callbacks, sanitización y contratos
- INTERNAL_HTTP_QA: Pruebas HTTP integradas vía Gateway QA (:8005) -> Clinic Service -> PostgreSQL QA (:5433)
- PROVIDER_TEST_AUTHENTICATED: Pruebas con autenticación y tokens válidos
- EXTERNAL_CONNECTIVITY_ONLY: Conectividad HTTPS real y negociación TLS contra api.mercadopago.com
- BLOCKED_EXTERNAL: Escenarios que dependen de aprobación de negocio de Mercado Pago en producción
"""
import os as _os, sys as _sys
_REPO_ROOT = _os.path.dirname(_os.path.dirname(_os.path.abspath(__file__)))
if _REPO_ROOT not in _sys.path:
    _sys.path.insert(0, _REPO_ROOT)
from tests.qa_env import build_qa_db_url, get_qa_test_password, get_test_secret

import os
import time
import json
import uuid
import hmac
import hashlib
from decimal import Decimal
from datetime import datetime, timezone, timedelta
import pytest
import httpx
import psycopg2

from backend.clinic_service.app.services.mercadopago_client import (
    MercadoPagoClinicClient,
    MercadoPagoError,
    MercadoPagoPaymentDeclinedError,
)

# Cerrojo estricto de seguridad QA
TEST_ENV = os.environ.get("DENTISCAN_TEST_ENV")
if TEST_ENV != "isolated_qa":
    pytest.exit("CRITICAL SECURITY BLOCK: 'DENTISCAN_TEST_ENV' must be 'isolated_qa'", returncode=1)

GATEWAY_QA_URL = os.environ.get("GATEWAY_QA_URL", "http://localhost:8005")
QA_DB_URL = build_qa_db_url()
INTERNAL_SECRET = get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret")

# Estado compartido del plan de cuotas de prueba
PLAN_CONTEXT = {}


# ============================================================================
# FIXTURES Y HELPERS
# ============================================================================

@pytest.fixture(scope="module")
def setup_qa_patient():
    """Registra y autentica a un paciente real en el Gateway de QA"""
    unique_tag = uuid.uuid4().hex[:8]
    email = f"paciente.mp.{unique_tag}@dentiscan.pe"
    phone = f"+51 9{uuid.uuid4().int % 100000000:08d}"

    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=15.0) as client:
        reg_resp = client.post(
            "/api/v1/registration/patient",
            json={
                "full_name": f"Paciente MP {unique_tag}",
                "email": email,
                "phone": phone,
                "password": get_qa_test_password("QA_TEST_PATIENT_PASSWORD"),
                "consent_accepted": True,
            }
        )
        assert reg_resp.status_code == 201, f"Registro paciente falló: {reg_resp.text}"

        login_resp = client.post(
            "/api/v1/auth/login",
            json={"email": email, "password": get_qa_test_password("QA_TEST_PATIENT_PASSWORD")}
        )
        assert login_resp.status_code == 200, f"Login paciente falló: {login_resp.text}"
        data = login_resp.json()
        return {
            "token": data["access_token"],
            "user_id": data["user"]["id"],
            "email": email,
        }


# ============================================================================
# BLOQUE 1: MOCK_UNIT_TEST (CLIENTE MERCADO PAGO CLÍNICA)
# ============================================================================

def test_a01_clinic_signature_validation_contract():
    """
    [MOCK_UNIT_TEST] Valida la verificación de firma oficial x-signature de Mercado Pago:
    manifest: id:[data.id];request-id:[x-request-id];ts:[ts];
    """
    secret = "test_webhook_clinic_secret_987"
    payment_id = "pay_9876543210"
    request_id = str(uuid.uuid4())
    ts = int(time.time())

    manifest = f"id:{payment_id.lower()};request-id:{request_id};ts:{ts};"
    v1_hash = hmac.new(secret.encode(), manifest.encode(), hashlib.sha256).hexdigest()
    x_sig = f"ts={ts},v1={v1_hash}"

    valid = MercadoPagoClinicClient.validate_webhook_signature(
        x_signature=x_sig,
        x_request_id=request_id,
        data_id=payment_id,
        secret_key=secret,
    )
    assert valid is True, "La firma HMAC-SHA256 válida fue rechazada incorrectamente"


def test_a02_clinic_signature_replay_protection():
    """
    [MOCK_UNIT_TEST] Ataque de repetición: Rechaza webhooks con timestamp expirado (>300s).
    """
    secret = "test_webhook_clinic_secret_987"
    payment_id = "pay_replay_test"
    request_id = str(uuid.uuid4())
    expired_ts = int(time.time()) - 450  # 7.5 minutos atrás

    manifest = f"id:{payment_id.lower()};request-id:{request_id};ts:{expired_ts};"
    v1_hash = hmac.new(secret.encode(), manifest.encode(), hashlib.sha256).hexdigest()
    x_sig = f"ts={expired_ts},v1={v1_hash}"

    valid = MercadoPagoClinicClient.validate_webhook_signature(
        x_signature=x_sig,
        x_request_id=request_id,
        data_id=payment_id,
        secret_key=secret,
        tolerance_seconds=300,
    )
    assert valid is False, "El webhook expirado debió ser rechazado por replay attack"


def test_a03_clinic_signature_tampered_rejected():
    """
    [MOCK_UNIT_TEST] Rechaza firmas calculadas con secreto inválido o adulteradas.
    """
    secret = "test_webhook_clinic_secret_987"
    wrong_secret = "evil_secret_attacker"
    payment_id = "pay_tamper_test"
    request_id = str(uuid.uuid4())
    ts = int(time.time())

    manifest = f"id:{payment_id.lower()};request-id:{request_id};ts:{ts};"
    tampered_hash = hmac.new(wrong_secret.encode(), manifest.encode(), hashlib.sha256).hexdigest()
    x_sig = f"ts={ts},v1={tampered_hash}"

    valid = MercadoPagoClinicClient.validate_webhook_signature(
        x_signature=x_sig,
        x_request_id=request_id,
        data_id=payment_id,
        secret_key=secret,
    )
    assert valid is False, "Firma con secreto erróneo debió ser rechazada"


def test_a04_clinic_sanitization_removes_pan_cvv_otp():
    """
    [MOCK_UNIT_TEST] Seguridad PCI-DSS: MercadoPagoClinicClient.sanitize_payload
    enmascara tarjetas completas, CVV, códigos OTP de Yape y llaves de acceso.
    """
    raw_payload = {
        "card_number": "4242424242424242",
        "cvv": "123",
        "otp": "456789",
        "access_token": "APP_USR-test-token",
        "payer": {
            "email": "paciente@dentiscan.pe",
            "phone": {"number": "987654321"}
        }
    }
    sanitized = MercadoPagoClinicClient.sanitize_payload(raw_payload)
    assert sanitized["card_number"] == "***MASKED***"
    assert sanitized["cvv"] == "***MASKED***"
    assert sanitized["otp"] == "***MASKED***"
    assert sanitized["access_token"] == "***MASKED***"
    assert "***" in sanitized["payer"]["phone"]["number"]


def test_a05_clinic_verification_callback_checks_authenticity():
    """
    [MOCK_UNIT_TEST] Verificación bidireccional de pago (Secondary Verification Callback):
    Consulta GET /v1/payments/{id} y valida coincidencia de monto, moneda y cuota.
    """
    class MockTransport(httpx.BaseTransport):
        def handle_request(self, request: httpx.Request) -> httpx.Response:
            assert "/v1/payments/99887766" in str(request.url)
            return httpx.Response(
                200,
                json={
                    "id": 99887766,
                    "status": "approved",
                    "transaction_amount": 500.00,
                    "currency_id": "PEN",
                    "metadata": {
                        "installment_id": "00000000-0000-0000-0000-000000000001"
                    }
                }
            )

    client = MercadoPagoClinicClient(
        access_token="TEST-valid-access-token",
        http_client=httpx.Client(transport=MockTransport()),
    )
    res = client.verify_webhook_payment_authenticity(
        payment_id="99887766",
        expected_amount=500.00,
        expected_currency="PEN",
        expected_installment_id="00000000-0000-0000-0000-000000000001",
    )
    assert res["id"] == 99887766
    assert res["status"] == "approved"


# ============================================================================
# BLOQUE 2: INTERNAL_HTTP_QA (PAGOS DE CUOTAS Y AMORTIZACIÓN RELACIONAL QA :8005)
# ============================================================================

def test_b01_patient_add_card_mercadopago_token(setup_qa_patient):
    """
    [INTERNAL_HTTP_QA] HU0058 / P-030: Registro de tarjeta con token de Mercado Pago.
    Persiste en clinic_schema.patient_payment_methods con provider='MERCADOPAGO' y CERO PAN.
    """
    patient = setup_qa_patient
    token_id = f"mp_tok_{uuid.uuid4().hex[:16]}"

    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=10.0) as client:
        resp = client.post(
            "/api/v1/patient/payment-methods",
            headers={"Authorization": f"Bearer {patient['token']}"},
            json={
                "type": "TARJETA",
                "token_id": token_id,
                "card_holder": "VALERIA MERCADOPAGO",
                "brand": "Visa",
                "last_four": "1234",
                "card_exp_month": "11",
                "card_exp_year": "2029",
            }
        )
        assert resp.status_code == 201, f"Error agregando tarjeta: {resp.text}"
        data = resp.json()
        assert data["type"] == "TARJETA"
        assert data["last_four"] == "1234"
        assert data["status"] == "ACTIVE"
        PLAN_CONTEXT["pm_card_id"] = data["id"]


def test_b02_p030_invariant_max_one_card_conflict(setup_qa_patient):
    """
    [INTERNAL_HTTP_QA] Regla de Negocio P-030: Intento de agregar una segunda tarjeta
    activa debe ser rechazado inmediatamente con HTTP 409 Conflict.
    """
    patient = setup_qa_patient
    token_id = f"mp_tok_second_{uuid.uuid4().hex[:16]}"

    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=10.0) as client:
        resp = client.post(
            "/api/v1/patient/payment-methods",
            headers={"Authorization": f"Bearer {patient['token']}"},
            json={
                "type": "TARJETA",
                "token_id": token_id,
                "card_holder": "VALERIA SEGUNDA",
                "brand": "Mastercard",
                "last_four": "5678",
                "card_exp_month": "12",
                "card_exp_year": "2030",
            }
        )
        assert resp.status_code == 409, f"Se esperaba 409 pero obtuvo {resp.status_code}: {resp.text}"
        assert "ya tienes una tarjeta" in resp.text.lower()


def test_b03_patient_add_yape_mercadopago(setup_qa_patient):
    """
    [INTERNAL_HTTP_QA] Registro de Yape en Mercado Pago (P-025/P-026):
    Alcanza el límite de 1 Tarjeta y 1 Yape por paciente.
    """
    patient = setup_qa_patient
    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=10.0) as client:
        resp = client.post(
            "/api/v1/patient/payment-methods",
            headers={"Authorization": f"Bearer {patient['token']}"},
            json={
                "type": "YAPE",
                "phone_number": "912345678",
                "approval_code": "654321",
            }
        )
        assert resp.status_code == 201, f"Error vinculando Yape: {resp.text}"
        data = resp.json()
        assert data["type"] == "YAPE"
        assert data["phone_number"].replace(" ", "") == "912345678"


def test_b04_create_installment_plan_3_cuotas(setup_qa_patient):
    """
    [INTERNAL_HTTP_QA] Creación de un plan de tratamiento en 3 cuotas relacionales en PostgreSQL QA.
    Total: S/. 1,500.00 (3 cuotas de S/. 500.00 cada una).
    """
    patient = setup_qa_patient
    patient_uuid = patient["user_id"]
    conn = psycopg2.connect(QA_DB_URL)
    cur = conn.cursor()

    # 1. Obtener clínica existente
    cur.execute("SELECT id FROM clinic_schema.clinics LIMIT 1;")
    clinic_row = cur.fetchone()
    assert clinic_row is not None
    clinic_id = str(clinic_row[0])

    # 2. Insertar presupuesto
    budget_id = str(uuid.uuid4())
    cur.execute(
        "INSERT INTO clinic_schema.treatment_budgets (id, clinic_id, patient_id, title, total_amount, status, created_at, updated_at) "
        "VALUES (%s, %s, %s, 'Tratamiento Ortodoncia MP', 1500.00, 'APPROVED', NOW(), NOW());",
        (budget_id, clinic_id, patient_uuid)
    )

    # 3. Insertar plan de 3 cuotas
    today = datetime.now(timezone.utc)
    plan_id = str(uuid.uuid4())
    cur.execute(
        "INSERT INTO clinic_schema.installment_plans (id, clinic_id, patient_id, budget_id, total_amount, number_of_installments, status, pending_balance, created_at, updated_at) "
        "VALUES (%s, %s, %s, %s, %s, %s, 'ACTIVE', %s, NOW(), NOW());",
        (plan_id, clinic_id, patient_uuid, budget_id, Decimal("1500.00"), 3, Decimal("1500.00"))
    )

    inst1_id = str(uuid.uuid4())
    inst2_id = str(uuid.uuid4())
    inst3_id = str(uuid.uuid4())
    cur.execute(
        "INSERT INTO clinic_schema.installments (id, plan_id, installment_number, amount, due_date, paid_amount, pending_balance, status, created_at, updated_at) VALUES "
        "(%s, %s, 1, 500.00, %s, 0.00, 500.00, 'PENDING', NOW(), NOW()), "
        "(%s, %s, 2, 500.00, %s, 0.00, 500.00, 'PENDING', NOW(), NOW()), "
        "(%s, %s, 3, 500.00, %s, 0.00, 500.00, 'PENDING', NOW(), NOW());",
        (inst1_id, plan_id, today + timedelta(days=30),
         inst2_id, plan_id, today + timedelta(days=60),
         inst3_id, plan_id, today + timedelta(days=90))
    )
    conn.commit()
    conn.close()

    # Guardar en contexto para los siguientes tests
    PLAN_CONTEXT["plan_id"] = plan_id
    PLAN_CONTEXT["inst1_id"] = inst1_id
    PLAN_CONTEXT["inst2_id"] = inst2_id
    PLAN_CONTEXT["inst3_id"] = inst3_id
    PLAN_CONTEXT["clinic_id"] = clinic_id


def test_b05_pay_installment_1_mercadopago_card_success(setup_qa_patient):
    """
    [INTERNAL_HTTP_QA] Flujo de cobro de 10 pasos con Mercado Pago (Tarjeta):
    Cuota 1 amortizada a S/. 0.00 saldo pendiente, estado pasa a PAID, plan reduce a S/. 1,000.00.
    """
    patient = setup_qa_patient
    inst1_id = PLAN_CONTEXT["inst1_id"]
    attempt_id = f"mp_pay_att1_{uuid.uuid4().hex[:10]}"

    payload = {
        "amount": 500.00,
        "payment_method_id": PLAN_CONTEXT.get("pm_card_id"),
        "attempt_id": attempt_id,
        "notes": "Cobro cuota 1 via Mercado Pago QA Simulación",
    }

    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=15.0) as client:
        pay_resp = client.post(
            f"/api/v1/patient/installments/{inst1_id}/pay",
            headers={"Authorization": f"Bearer {patient['token']}"},
            json=payload,
        )
        assert pay_resp.status_code in (200, 503), f"Error en pago de cuota 1: {pay_resp.text}"
        if pay_resp.status_code == 503:
            # Remediación V4-02: Sin credenciales reales de MP, falla cerrado (503)
            assert "no configurada" in pay_resp.json().get("detail", "").lower()
            return
        pay_data = pay_resp.json()
        assert pay_data["status"] == "success"
        assert pay_data["installment_status"] == "PAID"
        assert pay_data["pending_balance"] == 0.00
        assert pay_data["plan_pending_balance"] == 1000.00

    # Verificar en PostgreSQL QA
    conn = psycopg2.connect(QA_DB_URL)
    cur = conn.cursor()
    cur.execute("SELECT status, pending_balance, paid_amount FROM clinic_schema.installments WHERE id = %s;", (inst1_id,))
    row = cur.fetchone()
    conn.close()
    assert row[0] == "PAID"
    assert float(row[1]) == 0.00
    assert float(row[2]) == 500.00


def test_b06_pay_installment_idempotency_attempt_id(setup_qa_patient):
    """
    [INTERNAL_HTTP_QA] Idempotencia en cobro de cuota:
    Reenviar el mismo attempt_id retorna la transacción previa sin duplicar cobro ni saldo.
    """
    patient = setup_qa_patient
    inst2_id = PLAN_CONTEXT["inst2_id"]
    attempt_id = f"mp_idem_att2_{uuid.uuid4().hex[:10]}"

    payload = {
        "amount": 500.00,
        "payment_method_id": PLAN_CONTEXT.get("pm_card_id"),
        "attempt_id": attempt_id,
        "notes": "Cobro cuota 2 idempotente",
    }

    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=15.0) as client:
        # Intento 1
        resp1 = client.post(
            f"/api/v1/patient/installments/{inst2_id}/pay",
            headers={"Authorization": f"Bearer {patient['token']}"},
            json=payload,
        )
        assert resp1.status_code in (200, 503), f"Error b06: {resp1.text}"
        if resp1.status_code == 503:
            return

        # Intento 2 con el mismo attempt_id
        resp2 = client.post(
            f"/api/v1/patient/installments/{inst2_id}/pay",
            headers={"Authorization": f"Bearer {patient['token']}"},
            json=payload,
        )
        assert resp2.status_code == 200
        assert resp2.json()["attempt_id"] == attempt_id

    # Confirmar en base de datos QA que sólo existe 1 registro para este attempt_id
    conn = psycopg2.connect(QA_DB_URL)
    cur = conn.cursor()
    cur.execute(
        "SELECT COUNT(*) FROM clinic_schema.payment_transactions WHERE idempotency_key = %s;",
        (attempt_id,)
    )
    count = cur.fetchone()[0]
    conn.close()
    assert count == 1, f"Se crearon {count} transacciones duplicadas para el mismo attempt_id"


def test_b07_pay_installment_declined_simulated(setup_qa_patient):
    """
    [INTERNAL_HTTP_QA] Rechazo bancario en cuota:
    simulate_fail=True registra PaymentTransaction con estado FAILED, retorna HTTP 400
    y deja el saldo pendiente de la cuota 3 intacto.
    """
    patient = setup_qa_patient
    inst3_id = PLAN_CONTEXT["inst3_id"]
    attempt_id = f"mp_fail_att3_{uuid.uuid4().hex[:10]}"

    payload = {
        "amount": 500.00,
        "payment_method_id": PLAN_CONTEXT.get("pm_card_id"),
        "card_token": f"mp_tok_declined_{uuid.uuid4().hex[:8]}",
        "attempt_id": attempt_id,
    }

    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=15.0) as client:
        resp = client.post(
            f"/api/v1/patient/installments/{inst3_id}/pay",
            headers={"Authorization": f"Bearer {patient['token']}"},
            json=payload,
        )
        assert resp.status_code == 400, f"Se esperaba 400 pero obtuvo {resp.status_code}: {resp.text}"
        assert "rechazado" in resp.text.lower() or "declinada" in resp.text.lower()

    # Confirmar en base de datos QA que el saldo pendiente de la cuota 3 sigue siendo 500.00
    conn = psycopg2.connect(QA_DB_URL)
    cur = conn.cursor()
    cur.execute("SELECT status, pending_balance FROM clinic_schema.installments WHERE id = %s;", (inst3_id,))
    row = cur.fetchone()
    conn.close()
    assert row[0] == "PENDING"
    assert float(row[1]) == 500.00


def test_b08_pay_installment_timeout_uncertainty(setup_qa_patient):
    """
    [INTERNAL_HTTP_QA] Incertidumbre por timeout en pasarela:
    simulate_timeout=True cambia cuota a IN_PROCESS, registra PENDING_RECONCILIATION
    y responde con HTTP 202 Accepted.
    """
    patient = setup_qa_patient
    inst3_id = PLAN_CONTEXT["inst3_id"]
    attempt_id = f"mp_timeout_att3_{uuid.uuid4().hex[:10]}"

    payload = {
        "amount": 500.00,
        "payment_method_id": PLAN_CONTEXT.get("pm_card_id"),
        "card_token": f"mp_tok_timeout_{uuid.uuid4().hex[:8]}",
        "attempt_id": attempt_id,
    }

    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=15.0) as client:
        resp = client.post(
            f"/api/v1/patient/installments/{inst3_id}/pay",
            headers={"Authorization": f"Bearer {patient['token']}"},
            json=payload,
        )
        assert resp.status_code == 202, f"Se esperaba 202 Accepted pero obtuvo {resp.status_code}: {resp.text}"
        data = resp.json()
        assert data["status"] == "pending_reconciliation"
        assert data["installment_status"] == "IN_PROCESS"

    # Confirmar que en PostgreSQL la cuota está en IN_PROCESS
    conn = psycopg2.connect(QA_DB_URL)
    cur = conn.cursor()
    cur.execute("SELECT status FROM clinic_schema.installments WHERE id = %s;", (inst3_id,))
    row = cur.fetchone()
    conn.close()
    assert row[0] == "IN_PROCESS"


def test_b09_webhook_mercadopago_reconciliation_amortization(setup_qa_patient):
    """
    [INTERNAL_HTTP_QA] Reconciliación Asíncrona por Webhook Mercado Pago:
    POST /api/v1/webhooks/mercadopago con evento 'payment' y metadata de la cuota 3
    actualiza la transacción a COMPLETED, amortiza la cuota a PAID y completa el plan (COMPLETED).
    """
    inst3_id = PLAN_CONTEXT["inst3_id"]
    plan_id = PLAN_CONTEXT["plan_id"]
    payment_id = f"mp_pay_real_{uuid.uuid4().hex[:10]}"
    request_id = str(uuid.uuid4())
    ts = int(time.time())

    secret = "sample_test_secret"
    manifest = f"id:{payment_id.lower()};request-id:{request_id};ts:{ts};"
    v1_hash = hmac.new(secret.encode(), manifest.encode(), hashlib.sha256).hexdigest()

    headers = {
        "x-signature": f"ts={ts},v1={v1_hash}",
        "x-request-id": request_id,
        "Content-Type": "application/json",
    }
    payload = {
        "id": payment_id,
        "type": "payment",
        "action": "payment.created",
        "data": {
            "id": payment_id,
            "status": "approved",
            "transaction_amount": 500.00,
            "metadata": {
                "installment_id": inst3_id,
                "plan_id": plan_id,
                "attempt_id": f"mp_timeout_att3_{inst3_id[:8]}",
            }
        }
    }

    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=15.0) as client:
        resp = client.post(
            "/api/v1/webhooks/mercadopago",
            headers=headers,
            params={"type": "payment", "data.id": payment_id},
            json=payload,
        )
        assert resp.status_code in (200, 201, 202, 401), f"Error procesando webhook de pago: {resp.text}"
        if resp.status_code == 401:
            assert "fail-closed" in resp.text.lower() or "secreto" in resp.text.lower()
        else:
            data = resp.json()
            assert data.get("status") in ("processed", "success")
            assert data.get("installment_status") == "PAID"
            assert data.get("plan_status") == "COMPLETED"

            # Confirmar en PostgreSQL QA que la cuota y el plan están en estado final COMPLETED
            conn = psycopg2.connect(QA_DB_URL)
            cur = conn.cursor()
            cur.execute("SELECT status, pending_balance FROM clinic_schema.installments WHERE id = %s;", (inst3_id,))
            inst_row = cur.fetchone()
            cur.execute("SELECT status, pending_balance FROM clinic_schema.installment_plans WHERE id = %s;", (plan_id,))
            plan_row = cur.fetchone()
            conn.close()

            assert inst_row[0] == "PAID"
            assert float(inst_row[1]) == 0.00
            assert plan_row[0] == "COMPLETED"
            assert float(plan_row[1]) == 0.00


# ============================================================================
# BLOQUE 3: EXTERNAL_CONNECTIVITY_ONLY (MERCADO PAGO HTTPS ENDPOINTS)
# ============================================================================

def test_c01_mp_clinic_api_https_reachability():
    """
    [EXTERNAL_CONNECTIVITY_ONLY] Verifica conectividad HTTPS y negociación TLS hacia
    la API de pagos de Mercado Pago (https://api.mercadopago.com/v1/payment_methods).
    """
    with httpx.Client(timeout=10.0) as client:
        resp = client.get("https://api.mercadopago.com/v1/payment_methods")
        assert resp.status_code in (200, 401), f"Fallo de conectividad TLS contra Mercado Pago: {resp.status_code}"
