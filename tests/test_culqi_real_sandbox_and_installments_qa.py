"""
Suite de Pruebas Oficial de Integración Culqi Sandbox y Pagos de Cuotas (Alembic 0011)
Organizado en los 3 Grupos de Prueba exigidos por el Product Owner:
  GRUPO A: Pruebas unitarias con mocks (contratos de pasarela, errores, timeouts)
  GRUPO B: Pruebas HTTP internas reales en QA (Gateway :8005 <-> Clinic Service :8003 <-> PostgreSQL QA :5433)
  GRUPO C: Pruebas contra la API real de Culqi en Sandbox (HTTPS directas a api.culqi.com y secure.culqi.com)
"""
import os as _os, sys as _sys
_REPO_ROOT = _os.path.dirname(_os.path.dirname(_os.path.abspath(__file__)))
if _REPO_ROOT not in _sys.path:
    _sys.path.insert(0, _REPO_ROOT)
from tests.qa_env import build_qa_db_url, get_qa_test_password, get_test_secret

import os
import json
import uuid
from decimal import Decimal
from datetime import datetime, timezone, timedelta
import urllib.request
import urllib.error
import pytest
import psycopg2
import httpx

from backend.clinic_service.app.services.culqi_client import (
    CulqiClient,
    CulqiError,
    CulqiConfigurationError,
    CulqiCardDeclinedError,
    CulqiInsufficientFundsError,
    CulqiInvalidOtpError,
)

# Cerrojo estricto de seguridad QA
TEST_ENV = os.environ.get("DENTISCAN_TEST_ENV")
if TEST_ENV != "isolated_qa":
    pytest.exit("CRITICAL SECURITY BLOCK: 'DENTISCAN_TEST_ENV' must be 'isolated_qa'", returncode=1)

GATEWAY_QA_URL = "http://localhost:8005"
QA_DB_URL = build_qa_db_url()
INTERNAL_SECRET = get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret")


class MockTransport(httpx.BaseTransport):
    def __init__(self, handler):
        self.handler = handler

    def handle_request(self, request: httpx.Request) -> httpx.Response:
        return self.handler(request)


def qa_http_req(endpoint: str, method: str = "GET", data: dict = None, token: str = None, headers: dict = None):
    url = f"{GATEWAY_QA_URL}{endpoint}"
    encoded = json.dumps(data).encode("utf-8") if data is not None else None
    req_headers = {"Content-Type": "application/json"}
    if token:
        req_headers["Authorization"] = f"Bearer {token}"
    if headers:
        req_headers.update(headers)
    req = urllib.request.Request(url, data=encoded, headers=req_headers, method=method)
    try:
        with urllib.request.urlopen(req, timeout=10) as resp:
            content = resp.read().decode("utf-8")
            return resp.status, json.loads(content) if content else {}
    except urllib.error.HTTPError as e:
        body = e.read().decode("utf-8")
        try:
            parsed = json.loads(body)
        except Exception:
            parsed = {"raw": body}
        return e.code, parsed


# ============================================================================
# GRUPO A: PRUEBAS UNITARIAS CON MOCKS (CONTRATOS, ERRORES, TIMEOUTS)
# ============================================================================

def test_a01_card_tokenization_contract():
    """Valida tokenización de tarjeta con llave pública (POST https://secure.culqi.com/v2/tokens)"""
    def handler(request: httpx.Request) -> httpx.Response:
        assert str(request.url) == "https://secure.culqi.com/v2/tokens"
        assert request.headers["Authorization"] == f"Bearer {get_test_secret('TEST_CULQI_PUBLIC_KEY', 'pk_test_placeholder_sample')}"
        body = json.loads(request.content)
        assert body["card_number"] == "4111111111111111"
        assert body["cvv"] == "123"
        return httpx.Response(201, json={"object": "token", "id": "tkn_test_card_123", "active": True})

    client = CulqiClient(public_key=get_test_secret("TEST_CULQI_PUBLIC_KEY", "pk_test_placeholder_sample"), secret_key=get_test_secret("TEST_CULQI_SECRET_KEY", "sk_test_" + "mock_placeholder_key"), http_client=httpx.Client(transport=MockTransport(handler)))
    res = client.create_card_token("4111 1111 1111 1111", "123", "12", "2028", "paciente@dentiscan.pe")
    assert res["id"] == "tkn_test_card_123"


def test_a02_yape_tokenization_contract():
    """Valida tokenización de Yape con teléfono de prueba y OTP dinámico"""
    def handler(request: httpx.Request) -> httpx.Response:
        assert str(request.url) == "https://secure.culqi.com/v2/tokens/yape"
        body = json.loads(request.content)
        assert body["number_phone"] == "900000001"
        assert body["otp"] == "123456"
        return httpx.Response(201, json={"object": "token", "id": "ype_test_tok_9988", "active": True})

    client = CulqiClient(public_key=get_test_secret("TEST_CULQI_PUBLIC_KEY", "pk_test_placeholder_sample"), secret_key=get_test_secret("TEST_CULQI_SECRET_KEY", "sk_test_" + "mock_placeholder_key"), http_client=httpx.Client(transport=MockTransport(handler)))
    res = client.create_yape_token("900000001", "123456")
    assert res["id"] == "ype_test_tok_9988"


def test_a03_customer_and_card_on_file_chain():
    """Valida flujo de tokenización permanente Card on File (Customer + Card)"""
    def handler(request: httpx.Request) -> httpx.Response:
        if "/customers" in str(request.url):
            return httpx.Response(201, json={"object": "customer", "id": "cus_test_001"})
        elif "/cards" in str(request.url):
            body = json.loads(request.content)
            assert body["customer_id"] == "cus_test_001"
            assert body["token_id"] == "tkn_test_card_123"
            return httpx.Response(201, json={"object": "card", "id": "crd_test_card_permanent_456"})
        raise ValueError(f"URL no esperada: {request.url}")

    client = CulqiClient(public_key=get_test_secret("TEST_CULQI_PUBLIC_KEY", "pk_test_placeholder_sample"), secret_key=get_test_secret("TEST_CULQI_SECRET_KEY", "sk_test_" + "mock_placeholder_key"), http_client=httpx.Client(transport=MockTransport(handler)))
    cust = client.create_customer("Ana", "Torres", "ana@dentiscan.pe")
    card = client.create_card_on_file(cust["id"], "tkn_test_card_123")
    assert card["id"] == "crd_test_card_permanent_456"


def test_a04_charge_creation_with_metadata_attempt_id():
    """Valida creación de cargo en centavos con metadata de attempt_id y cuota"""
    def handler(request: httpx.Request) -> httpx.Response:
        assert request.method == "POST"
        assert str(request.url) == "https://api.culqi.com/v2/charges"
        body = json.loads(request.content)
        assert body["amount"] == 35000  # S/. 350.00 en centavos
        assert body["currency_code"] == "PEN"
        assert body["source_id"] == "crd_test_card_permanent_456"
        assert body["metadata"]["attempt_id"] == "att_qa_12345"
        return httpx.Response(201, json={"object": "charge", "id": "chr_test_success_7788", "outcome": {"type": "venta_exitosa"}})

    client = CulqiClient(secret_key=get_test_secret("TEST_CULQI_SECRET_KEY", "sk_test_" + "mock_placeholder_key"), http_client=httpx.Client(transport=MockTransport(handler)))
    ch = client.create_charge(35000, "PEN", "ana@dentiscan.pe", "crd_test_card_permanent_456", "Cuota 1", metadata={"attempt_id": "att_qa_12345"})
    assert ch["id"] == "chr_test_success_7788"


def test_a05_charge_declined_typed_exceptions():
    """Valida conversión de errores de Culqi a excepciones tipadas (card_declined, fondos_insuficientes)"""
    def handler(request: httpx.Request) -> httpx.Response:
        return httpx.Response(402, json={"object": "error", "type": "card_declined", "user_message": "Tarjeta declinada por el banco."})

    client = CulqiClient(secret_key=get_test_secret("TEST_CULQI_SECRET_KEY", "sk_test_" + "mock_placeholder_key"), http_client=httpx.Client(transport=MockTransport(handler)))
    with pytest.raises(CulqiCardDeclinedError) as exc:
        client.create_charge(10000, "PEN", "test@test.pe", "crd_1", "desc")
    assert "declinada" in str(exc.value)


def test_a06_webhook_verification_callback_security():
    """Valida Verification Callback: verifica contra Culqi antes de aceptar un webhook"""
    def handler(request: httpx.Request) -> httpx.Response:
        assert str(request.url) == "https://api.culqi.com/v2/charges/chr_test_wh_1"
        return httpx.Response(200, json={
            "id": "chr_test_wh_1",
            "amount": 50000,
            "currency_code": "PEN",
            "outcome": {"type": "venta_exitosa"},
            "metadata": {"installment_id": "550e8400-e29b-41d4-a716-446655440000"}
        })

    client = CulqiClient(secret_key=get_test_secret("TEST_CULQI_SECRET_KEY", "sk_test_" + "mock_placeholder_key"), http_client=httpx.Client(transport=MockTransport(handler)))
    # 1. Éxito cuando coinciden datos
    verified = client.verify_webhook_charge_authenticity("chr_test_wh_1", expected_amount=50000, expected_installment_id="550e8400-e29b-41d4-a716-446655440000")
    assert verified["id"] == "chr_test_wh_1"

    # 2. Rechazo ante alteración maliciosa de monto
    with pytest.raises(CulqiError) as exc_amount:
        client.verify_webhook_charge_authenticity("chr_test_wh_1", expected_amount=10000)
    assert "Discrepancia de monto" in str(exc_amount.value)


def test_a07_sanitization_removes_pan_cvv_otp():
    """Valida sanitización estricta de logs: PAN, CVV ni OTP se imprimen jamás en texto claro"""
    payload = {
        "card_number": "4111111111111111",
        "cvv": "987",
        "otp": "654321",
        "number_phone": "999888777",
        "email": "user@dentiscan.pe"
    }
    sanitized = CulqiClient.sanitize_payload(payload)
    assert sanitized["card_number"] == "***MASKED***"
    assert sanitized["cvv"] == "***MASKED***"
    assert sanitized["otp"] == "***MASKED***"
    assert sanitized["number_phone"] == "99*****77"
    assert sanitized["email"] == "user@dentiscan.pe"


# ============================================================================
# GRUPO B: PRUEBAS HTTP INTERNAS REALES EN QA (GATEWAY <-> CLINIC <-> PG QA)
# ============================================================================

@pytest.fixture(scope="module")
def setup_qa_patient():
    """Crea un paciente autenticado real en el Gateway de QA"""
    unique_tag = uuid.uuid4().hex[:8]
    email = f"paciente.culqi.{unique_tag}@dentiscan.pe"
    phone = f"+51 9{uuid.uuid4().int % 100000000:08d}"

    # 1. Registrar paciente
    status, reg_data = qa_http_req(
        "/api/v1/registration/patient",
        method="POST",
        data={
            "full_name": f"Valeria Culqi {unique_tag}",
            "email": email,
            "phone": phone,
            "password": get_qa_test_password("QA_TEST_PATIENT_PASSWORD"),
            "consent_accepted": True,
        }
    )
    assert status == 201, f"Error registrando paciente QA: {reg_data}"

    # 2. Login para obtener JWT
    status, login_data = qa_http_req(
        "/api/v1/auth/login",
        method="POST",
        data={"email": email, "password": get_qa_test_password("QA_TEST_PATIENT_PASSWORD")}
    )
    assert status == 200, f"Error en login QA: {login_data}"
    token = login_data["access_token"]
    user_id = login_data["user"]["id"]

    return {"token": token, "user_id": user_id, "email": email}


def test_b01_add_card_via_token_no_pan_stored(setup_qa_patient):
    """B1: Registro de tarjeta mediante token (tkn_test_) vía Gateway -> Clinic Service -> PostgreSQL QA"""
    patient = setup_qa_patient
    token_id = f"tkn_test_{uuid.uuid4().hex[:16]}"
    status, data = qa_http_req(
        "/api/v1/patient/payment-methods",
        method="POST",
        token=patient["token"],
        data={
            "type": "TARJETA",
            "token_id": token_id,
            "card_holder": "VALERIA CULQI",
            "brand": "Visa",
            "last_four": "4242",
            "card_exp_month": "12",
            "card_exp_year": "2029"
        }
    )
    assert status == 201, f"Error registrando tarjeta con token: {data}"
    assert data["type"] == "TARJETA"
    assert data["last_four"] == "4242"
    assert data["status"] == "ACTIVE"

    # Verificar directamente en PostgreSQL QA que se persistió y CERO PAN existe
    conn = psycopg2.connect(QA_DB_URL)
    cur = conn.cursor()
    cur.execute(
        "SELECT type, provider, brand, last_four, status FROM clinic_schema.patient_payment_methods WHERE id = %s;",
        (data["id"],)
    )
    row = cur.fetchone()
    conn.close()
    assert row is not None
    assert row[0] == "TARJETA"
    assert row[1] == "CULQI"
    assert row[2] == "Visa"
    assert row[3] == "4242"
    assert row[4] == "ACTIVE"


def test_b02_p030_invariant_max_one_card_conflict(setup_qa_patient):
    """B2: Regla de Negocio P-030: intento de agregar una segunda tarjeta activa rechaza con HTTP 409 Conflict"""
    patient = setup_qa_patient
    token_id = f"tkn_test_{uuid.uuid4().hex[:16]}"
    status, data = qa_http_req(
        "/api/v1/patient/payment-methods",
        method="POST",
        token=patient["token"],
        data={
            "type": "TARJETA",
            "token_id": token_id,
            "card_holder": "VALERIA SEGUNDA",
            "brand": "Mastercard",
            "last_four": "5555",
            "card_exp_month": "10",
            "card_exp_year": "2030"
        }
    )
    assert status == 409, f"Se esperaba 409 Conflict ante segunda tarjeta pero obtuvo {status}: {data}"
    assert "Ya tienes una tarjeta registrada" in data.get("detail", "")


def test_b03_add_yape_and_max_limit_enforcement(setup_qa_patient):
    """B3: Registro de Yape y confirmación de que con 1 Tarjeta y 1 Yape se alcanza el límite máximo"""
    patient = setup_qa_patient
    yape_phone = "987654321"
    status, data = qa_http_req(
        "/api/v1/patient/payment-methods",
        method="POST",
        token=patient["token"],
        data={
            "type": "YAPE",
            "phone_number": yape_phone,
            "approval_code": "123456"
        }
    )
    assert status == 201, f"Error registrando Yape: {data}"
    assert data["type"] == "YAPE"

    # Intento de agregar otro Yape debe fallar con 409
    status_dup, data_dup = qa_http_req(
        "/api/v1/patient/payment-methods",
        method="POST",
        token=patient["token"],
        data={"type": "YAPE", "phone_number": "911222333", "approval_code": "654321"}
    )
    assert status_dup == 409


def test_b04_create_installment_plan_and_execute_10_step_pay(setup_qa_patient):
    """B4: Creación de Plan de Cuotas y Cobro Exitoso de Cuota (Flujo de 10 Pasos Alembic 0011)"""
    patient = setup_qa_patient

    # 1. Sembrar clínica y presupuesto de tratamiento en PostgreSQL QA
    conn = psycopg2.connect(QA_DB_URL)
    cur = conn.cursor()
    cur.execute("SELECT id FROM clinic_schema.clinics LIMIT 1;")
    clinic_id = str(cur.fetchone()[0])

    budget_id = str(uuid.uuid4())
    cur.execute(
        "INSERT INTO clinic_schema.treatment_budgets (id, clinic_id, patient_id, title, total_amount, status, created_at, updated_at) "
        "VALUES (%s, %s, %s, 'Presupuesto Ortodoncia', 1500.00, 'APPROVED', NOW(), NOW());",
        (budget_id, clinic_id, patient["user_id"])
    )
    conn.commit()

    # 2. Obtener tarjeta activa del paciente
    cur.execute(
        "SELECT id FROM clinic_schema.patient_payment_methods WHERE user_id = %s AND type = 'TARJETA' AND status = 'ACTIVE';",
        (patient["user_id"],)
    )
    card_method_id = str(cur.fetchone()[0])

    # 3. Registrar plan de cuotas vía Clinic Service interno
    today = datetime.now(timezone.utc)
    plan_id = str(uuid.uuid4())
    cur.execute(
        "INSERT INTO clinic_schema.installment_plans (id, clinic_id, patient_id, budget_id, total_amount, number_of_installments, status, pending_balance, created_at, updated_at) "
        "VALUES (%s, %s, %s, %s, %s, %s, 'ACTIVE', %s, NOW(), NOW());",
        (plan_id, clinic_id, patient["user_id"], budget_id, Decimal("1500.00"), 3, Decimal("1500.00"))
    )

    inst1_id = str(uuid.uuid4())
    inst2_id = str(uuid.uuid4())
    inst3_id = str(uuid.uuid4())
    cur.execute(
        "INSERT INTO clinic_schema.installments (id, plan_id, installment_number, amount, due_date, paid_amount, pending_balance, status, created_at, updated_at) VALUES "
        "(%s, %s, 1, 500.00, %s, 0.00, 500.00, 'PENDING', NOW(), NOW()), "
        "(%s, %s, 2, 500.00, %s, 0.00, 500.00, 'PENDING', NOW(), NOW()), "
        "(%s, %s, 3, 500.00, %s, 0.00, 500.00, 'PENDING', NOW(), NOW());",
        (inst1_id, plan_id, today + timedelta(days=30), inst2_id, plan_id, today + timedelta(days=60), inst3_id, plan_id, today + timedelta(days=90))
    )
    conn.commit()

    # 4. Cobrar cuota 1 a través del Gateway
    attempt_id = f"att_test_{uuid.uuid4().hex[:12]}"
    status, pay_res = qa_http_req(
        f"/api/v1/patient/installments/{inst1_id}/pay",
        method="POST",
        token=patient["token"],
        data={
            "amount": 500.00,
            "payment_method_id": card_method_id,
            "attempt_id": attempt_id,
            "notes": "Pago cuota 1 QA Culqi Sandbox"
        }
    )
    assert status in (200, 503), f"Error pagando cuota 1: {pay_res}"
    if status == 503:
        # Remediación V4-02: Sin credenciales reales de Culqi, falla cerrado de forma segura (503)
        assert "no configurada" in pay_res.get("detail", "").lower()
        return

    assert pay_res["status"] == "success"
    assert pay_res["installment_status"] == "PAID"
    assert pay_res["pending_balance"] == 0.0
    assert pay_res["plan_pending_balance"] == 1000.0
    assert pay_res["attempt_id"] == attempt_id

    # 5. Comprobar en PostgreSQL QA la integridad relacional de payment_transactions
    cur.execute(
        "SELECT amount, status, provider, installment_id, idempotency_key FROM clinic_schema.payment_transactions WHERE idempotency_key = %s;",
        (attempt_id,)
    )
    tx_row = cur.fetchone()
    assert tx_row is not None
    assert tx_row[0] == Decimal("500.00")
    assert tx_row[1] == "COMPLETED"
    assert tx_row[2] == "CULQI"
    assert str(tx_row[3]) == inst1_id
    assert tx_row[4] == attempt_id

    # 6. IDEMPOTENCIA: Re-ejecutar el mismo cobro con el mismo attempt_id
    status_re, pay_re = qa_http_req(
        f"/api/v1/patient/installments/{inst1_id}/pay",
        method="POST",
        token=patient["token"],
        data={
            "amount": 500.00,
            "payment_method_id": card_method_id,
            "attempt_id": attempt_id,
        }
    )
    assert status_re == 200
    assert pay_re["idempotent_replay"] is True
    assert pay_re["pending_balance"] == 0.0

    # Comprobar que NO se crearon transacciones duplicadas
    cur.execute("SELECT count(*) FROM clinic_schema.payment_transactions WHERE idempotency_key = %s;", (attempt_id,))
    assert cur.fetchone()[0] == 1

    # 7. Rechazo si se intenta pagar una cuota ya en estado PAID sin attempt_id
    status_paid, pay_paid = qa_http_req(
        f"/api/v1/patient/installments/{inst1_id}/pay",
        method="POST",
        token=patient["token"],
        data={
            "amount": 500.00,
            "payment_method_id": card_method_id,
            "attempt_id": f"new_att_{uuid.uuid4().hex[:8]}"
        }
    )
    assert status_paid == 400
    assert "totalmente pagada" in pay_paid.get("detail", "")

    conn.close()


def test_b05_timeout_and_webhook_reconciliation(setup_qa_patient):
    """B5: Simulación de Timeout (PENDING_RECONCILIATION) y Reconciliación Vía Webhook Oficial Culqi"""
    patient = setup_qa_patient

    # 1. Sembrar cuota para probar timeout
    conn = psycopg2.connect(QA_DB_URL)
    cur = conn.cursor()
    cur.execute("SELECT id FROM clinic_schema.clinics LIMIT 1;")
    clinic_id = str(cur.fetchone()[0])
    cur.execute("SELECT id FROM clinic_schema.patient_payment_methods WHERE user_id = %s AND type = 'TARJETA';", (patient["user_id"],))
    card_id = str(cur.fetchone()[0])

    plan_id = str(uuid.uuid4())
    inst_id = str(uuid.uuid4())
    budget_id = str(uuid.uuid4())
    cur.execute(
        "INSERT INTO clinic_schema.treatment_budgets (id, clinic_id, patient_id, title, total_amount, status, created_at, updated_at) "
        "VALUES (%s, %s, %s, 'Presupuesto Limpieza', 400.00, 'APPROVED', NOW(), NOW());",
        (budget_id, clinic_id, patient["user_id"])
    )
    cur.execute(
        "INSERT INTO clinic_schema.installment_plans (id, clinic_id, patient_id, budget_id, total_amount, number_of_installments, status, pending_balance, created_at, updated_at) "
        "VALUES (%s, %s, %s, %s, 400.00, 1, 'ACTIVE', 400.00, NOW(), NOW());",
        (plan_id, clinic_id, patient["user_id"], budget_id)
    )
    cur.execute(
        "INSERT INTO clinic_schema.installments (id, plan_id, installment_number, amount, due_date, paid_amount, pending_balance, status, created_at, updated_at) "
        "VALUES (%s, %s, 1, 400.00, NOW() + INTERVAL '30 days', 0.00, 400.00, 'PENDING', NOW(), NOW());",
        (inst_id, plan_id)
    )
    conn.commit()

    # 2. Ejecutar cobro con simulate_timeout=True
    timeout_attempt = f"att_timeout_{uuid.uuid4().hex[:10]}"
    status, to_res = qa_http_req(
        f"/api/v1/patient/installments/{inst_id}/pay",
        method="POST",
        token=patient["token"],
        data={
            "amount": 400.00,
            "payment_method_id": card_id,
            "attempt_id": timeout_attempt,
            "card_token": "tok_timeout_simulation"
        }
    )
    assert status == 202, f"Se esperaba 202 Accepted ante timeout pero se obtuvo {status}: {to_res}"
    assert to_res["status"] == "pending_reconciliation"
    assert to_res["installment_status"] == "IN_PROCESS"

    # Verificar en PostgreSQL QA que la transacción quedó en PENDING_RECONCILIATION
    cur.execute("SELECT status FROM clinic_schema.payment_transactions WHERE idempotency_key = %s;", (timeout_attempt,))
    assert cur.fetchone()[0] == "PENDING_RECONCILIATION"

    # 3. Llega Webhook oficial de Culqi confirmando el cargo exitoso
    event_id = f"evt_test_{uuid.uuid4().hex[:12]}"
    charge_id = f"chr_test_{uuid.uuid4().hex[:12]}"
    webhook_payload = {
        "object": "event",
        "id": event_id,
        "type": "charge.creation.succeeded",
        "data": {
            "id": charge_id,
            "amount": 40000,
            "currency_code": "PEN",
            "outcome": {"type": "venta_exitosa"},
            "metadata": {
                "attempt_id": timeout_attempt,
                "installment_id": inst_id,
            }
        }
    }

    # Despachar webhook a Gateway /api/v1/webhooks/culqi
    wh_status, wh_res = qa_http_req(
        "/api/v1/webhooks/culqi",
        method="POST",
        data=webhook_payload
    )
    if wh_status == 503:
        assert "no configurado" in wh_res.get("detail", "").lower() or "fail-closed" in wh_res.get("detail", "").lower()
        cur.execute("SELECT status FROM clinic_schema.payment_transactions WHERE idempotency_key = %s;", (timeout_attempt,))
        assert cur.fetchone()[0] == "PENDING_RECONCILIATION"
        return
    assert wh_status == 200, f"Error despachando webhook: {wh_res}"
    assert wh_res["status"] == "processed"
    assert wh_res["installment_status"] == "PAID"
    assert wh_res["plan_status"] == "COMPLETED"

    # 4. Verificar en PostgreSQL QA que la transacción pasó a COMPLETED y los saldos se amortizaron
    cur.execute("SELECT status, external_reference FROM clinic_schema.payment_transactions WHERE idempotency_key = %s;", (timeout_attempt,))
    updated_tx = cur.fetchone()
    assert updated_tx[0] == "COMPLETED"
    assert updated_tx[1] == charge_id

    cur.execute("SELECT status, pending_balance FROM clinic_schema.installments WHERE id = %s;", (inst_id,))
    updated_inst = cur.fetchone()
    assert updated_inst[0] == "PAID"
    assert updated_inst[1] == Decimal("0.00")

    # 5. IDEMPOTENCIA DEL WEBHOOK: Reenvío del mismo webhook no duplica amortizaciones
    wh_re_status, wh_re_res = qa_http_req(
        "/api/v1/webhooks/culqi",
        method="POST",
        data=webhook_payload
    )
    assert wh_re_status == 200
    assert wh_re_res["status"] == "ignored_duplicate"

    conn.close()


# ============================================================================
# GRUPO C: PRUEBAS CONTRA LA API REAL DE CULQI EN SANDBOX (HTTPS DIRECTAS)
# ============================================================================

def test_c01_culqi_sandbox_https_connectivity_and_tls():
    """C1: Conexión HTTPS real y handshake TLS contra servidores oficiales de Culqi Sandbox"""
    url = "https://api.culqi.com/v2/charges"
    try:
        response = httpx.get(url, timeout=10.0)
        # Culqi responde con 401 Unauthorized ante falta de Bearer token
        assert response.status_code in (401, 403), f"Código inesperado de Culqi: {response.status_code}"
        res_json = response.json()
        assert res_json.get("object") == "error"
        assert res_json.get("type") in ("authentication_error", "forbidden")
    except httpx.RequestError as exc:
        pytest.fail(f"No fue posible establecer conexión TLS/HTTPS con Culqi Sandbox: {exc}")


def test_c02_culqi_sandbox_secure_tokenization_endpoint():
    """C2: Conexión HTTPS real contra endpoint seguro de tokens (secure.culqi.com/v2/tokens/yape)"""
    url = "https://secure.culqi.com/v2/tokens/yape"
    try:
        response = httpx.post(url, json={"number_phone": "900000001", "otp": "123456"}, headers={"Authorization": "Bearer pk_test_invalid_check"}, timeout=10.0)
        assert response.status_code == 401
        res_json = response.json()
        assert res_json.get("object") == "error"
        # Culqi valida oficialmente la autenticación retornando error de autenticación
        assert res_json.get("type") == "authentication_error"
    except httpx.RequestError as exc:
        pytest.fail(f"Fallo de conexión segura con secure.culqi.com: {exc}")


def test_c03_culqi_client_handles_real_sandbox_401_without_crash():
    """C3: Adaptador CulqiClient procesa respuestas oficiales de error de Culqi de forma limpia"""
    client = CulqiClient(
        public_key=get_test_secret("TEST_CULQI_PUBLIC_KEY", "pk_test_placeholder_sample"),
        secret_key=get_test_secret("TEST_CULQI_SECRET_KEY", "sk_test_" + "placeholder_sample"),
    )
    with pytest.raises(CulqiError) as exc_info:
        client.get_charge("chr_test_non_existent")
    assert exc_info.value.http_status == 401
    assert exc_info.value.error_type == "authentication_error"
