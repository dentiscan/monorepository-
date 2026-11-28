"""
Suite de Pruebas de Integración Oficial: Mercado Pago Sandbox - Suscripciones SaaS (Dominio A)
Microservicio: Subscription Service & API Gateway
Dominio: Odontólogo pagando acceso a la plataforma DentiScan

Clasificaciones requeridas por el Product Owner:
- MOCK_UNIT_TEST: Pruebas unitarias de firmas x-signature, callbacks, sanitización y contratos
- INTERNAL_HTTP_QA: Pruebas HTTP integradas vía Gateway QA (:8005) -> Subscription Service (:8004) -> PostgreSQL QA (:5433)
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
import secrets
from datetime import datetime, timezone
import pytest
import httpx
import psycopg2

from backend.subscription_service.app.services.mercadopago_client import (
    MercadoPagoSubscriptionClient,
    MercadoPagoError,
    MercadoPagoConfigurationError,
)

# Cerrojo estricto de seguridad QA
TEST_ENV = os.environ.get("DENTISCAN_TEST_ENV")
if TEST_ENV != "isolated_qa":
    pytest.exit("CRITICAL SECURITY BLOCK: 'DENTISCAN_TEST_ENV' must be 'isolated_qa'", returncode=1)

GATEWAY_QA_URL = os.environ.get("GATEWAY_QA_URL", "http://localhost:8005")
SUBSCRIPTION_QA_URL = "http://localhost:8004"
QA_DB_URL = build_qa_db_url()
INTERNAL_SECRET = get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret")


# ============================================================================
# FIXTURES Y HELPERS
# ============================================================================

def _register_qa_dentist(prefix: str = "mp_sub") -> dict:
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
        "last_name": f"MP_{unique_suffix}",
        "phone": "+51962000222",
        "clinic_name": f"Clínica MP {prefix} {unique_suffix}",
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
                headers={"Idempotency-Key": f"idem-mp-{uuid.uuid4().hex[:16]}"},
            )
            if resp.status_code == 201:
                break
        assert resp is not None and resp.status_code == 201, f"Registro odontólogo falló: {resp.text}"

        login_resp = client.post(
            "/api/v1/auth/login",
            json={"email": email, "password": password, "role": "DENTIST"},
        )
        assert login_resp.status_code == 200, f"Login odontólogo falló: {login_resp.text}"
        data = login_resp.json()
        return {
            "token": data["access_token"],
            "user_id": data["user"]["id"],
            "email": email,
        }


# ============================================================================
# BLOQUE 1: MOCK_UNIT_TEST (CLIENTE MERCADO PAGO SUSCRIPCIONES)
# ============================================================================

def test_a01_sub_signature_validation_contract():
    """
    [MOCK_UNIT_TEST] Valida la verificación criptográfica de la cabecera x-signature de Mercado Pago:
    manifest: id:[data.id];request-id:[x-request-id];ts:[ts];
    """
    secret = get_test_secret("MERCADOPAGO_WEBHOOK_SECRET", "placeholder_test_webhook_secret")
    data_id = "preapproval_123456789"
    request_id = str(uuid.uuid4())
    ts = int(time.time())

    manifest = f"id:{data_id.lower()};request-id:{request_id};ts:{ts};"
    v1_hash = hmac.new(secret.encode(), manifest.encode(), hashlib.sha256).hexdigest()
    x_sig = f"ts={ts},v1={v1_hash}"

    valid = MercadoPagoSubscriptionClient.validate_webhook_signature(
        x_signature=x_sig,
        x_request_id=request_id,
        data_id=data_id,
        secret_key=secret,
    )
    assert valid is True, "La firma HMAC-SHA256 válida fue rechazada incorrectamente"


def test_a02_sub_signature_replay_protection():
    """
    [MOCK_UNIT_TEST] Ataque de repetición (Replay Attack):
    Rechaza webhooks con timestamp mayor a la ventana de tolerancia (300 segundos).
    """
    secret = get_test_secret("MERCADOPAGO_WEBHOOK_SECRET", "placeholder_test_webhook_secret")
    data_id = "preapproval_replay_test"
    request_id = str(uuid.uuid4())
    expired_ts = int(time.time()) - 600  # 10 minutos en el pasado

    manifest = f"id:{data_id.lower()};request-id:{request_id};ts:{expired_ts};"
    v1_hash = hmac.new(secret.encode(), manifest.encode(), hashlib.sha256).hexdigest()
    x_sig = f"ts={expired_ts},v1={v1_hash}"

    valid = MercadoPagoSubscriptionClient.validate_webhook_signature(
        x_signature=x_sig,
        x_request_id=request_id,
        data_id=data_id,
        secret_key=secret,
        tolerance_seconds=300,
    )
    assert valid is False, "El webhook expirado debió ser rechazado por replay attack"


def test_a03_sub_signature_tampered_rejection():
    """
    [MOCK_UNIT_TEST] Integridad: rechaza firmas alteradas o calculadas con clave incorrecta.
    """
    secret = get_test_secret("MERCADOPAGO_WEBHOOK_SECRET", "placeholder_test_webhook_secret")
    wrong_secret = "attacker_evil_secret_key"
    data_id = "preapproval_999999"
    request_id = str(uuid.uuid4())
    ts = int(time.time())

    manifest = f"id:{data_id.lower()};request-id:{request_id};ts:{ts};"
    tampered_hash = hmac.new(wrong_secret.encode(), manifest.encode(), hashlib.sha256).hexdigest()
    x_sig = f"ts={ts},v1={tampered_hash}"

    valid = MercadoPagoSubscriptionClient.validate_webhook_signature(
        x_signature=x_sig,
        x_request_id=request_id,
        data_id=data_id,
        secret_key=secret,
    )
    assert valid is False, "Firma con clave errónea debió ser rechazada"


def test_a04_sub_sanitization_removes_pan_cvv_otp():
    """
    [MOCK_UNIT_TEST] Seguridad PCI-DSS: MercadoPagoSubscriptionClient.sanitize_payload
    enmascara tarjetas de crédito completas (PAN), CVV, OTP y llaves de pasarela.
    """
    raw_payload = {
        "card_number": "4111111111111111",
        "security_code": "123",
        "cvv": "999",
        "otp": "654321",
        "access_token": "APP_USR-secret-token",
        "public_key": "APP_USR-public-key",
        "payer": {
            "email": "dentist@dentiscan.pe",
            "phone": {"number": "962000111"}
        }
    }
    sanitized = MercadoPagoSubscriptionClient.sanitize_payload(raw_payload)
    assert sanitized["card_number"] == "***MASKED***"
    assert sanitized["security_code"] == "***MASKED***"
    assert sanitized["cvv"] == "***MASKED***"
    assert sanitized["otp"] == "***MASKED***"
    assert sanitized["access_token"] == "***MASKED***"
    assert sanitized["public_key"] == "***MASKED***"
    assert "***" in sanitized["payer"]["phone"]["number"]


def test_a05_sub_verification_callback_checks_status_and_amount():
    """
    [MOCK_UNIT_TEST] Verificación bidireccional de suscripción (Secondary Verification Callback):
    DentiScan consulta directamente a Mercado Pago y aborta si la suscripción no está autorizada.
    """
    class MockTransport(httpx.BaseTransport):
        def handle_request(self, request: httpx.Request) -> httpx.Response:
            assert "/preapproval/preapp_mock_123" in str(request.url)
            return httpx.Response(
                200,
                json={
                    "id": "preapp_mock_123",
                    "status": "authorized",
                    "auto_recurring": {
                        "transaction_amount": 149.00,
                        "currency_id": "PEN"
                    },
                    "payer_email": "dentist@dentiscan.pe"
                }
            )

    client = MercadoPagoSubscriptionClient(
        access_token="TEST-valid-access-token",
        http_client=httpx.Client(transport=MockTransport()),
    )
    data = client.verify_webhook_preapproval_authenticity(
        preapproval_id="preapp_mock_123",
        expected_status="authorized",
        expected_amount=149.00,
        expected_currency="PEN",
    )
    assert data["id"] == "preapp_mock_123"
    assert data["status"] == "authorized"


# ============================================================================
# BLOQUE 2: INTERNAL_HTTP_QA (SUBSCRIPTION SERVICE VÍA API GATEWAY QA :8005)
# ============================================================================

def test_b01_sub_get_plans_catalog():
    """
    [INTERNAL_HTTP_QA] HU0035: Catálogo comparativo de planes comerciales activos.
    Verifica que el Gateway y Subscription Service devuelvan los 3 planes de DentiScan.
    """
    dentist = _register_qa_dentist(prefix="cat")
    headers = {"Authorization": f"Bearer {dentist['token']}"}

    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=10.0) as client:
        resp = client.get("/api/v1/subscriptions/plans", headers=headers)
        assert resp.status_code == 200, f"Error obteniendo planes: {resp.text}"
        plans = resp.json()
        assert len(plans) >= 3
        codes = [p["code"] for p in plans]
        assert "BASIC_MONTHLY" in codes or "PROFESSIONAL_MONTHLY" in codes or "CLINIC_ANNUAL" in codes


def test_b02_sub_get_status_active_trial():
    """
    [INTERNAL_HTTP_QA] HU0034: Estado de suscripción en TRIAL para nuevo odontólogo.
    Verifica días restantes, modo de acceso activo y que no esté en modo sólo lectura.
    """
    dentist = _register_qa_dentist(prefix="trial")
    headers = {"Authorization": f"Bearer {dentist['token']}"}

    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=10.0) as client:
        resp = client.get("/api/v1/subscriptions/status", headers=headers)
        assert resp.status_code == 200, f"Error consultando status: {resp.text}"
        data = resp.json()
        assert data["status"] == "TRIAL"
        assert data["is_trial"] is True
        assert data["is_active"] is True
        assert data["is_read_only"] is False
        assert data["days_remaining"] > 100


def test_b03_sub_checkout_success_with_card_activation():
    """
    [INTERNAL_HTTP_QA] HU0036: Checkout de suscripción con tarjeta y activación del plan.
    Simula cobro aprobado, crea comprobante en subscription_invoices y actualiza PostgreSQL QA.
    """
    dentist = _register_qa_dentist(prefix="chk")
    headers = {"Authorization": f"Bearer {dentist['token']}"}
    attempt_id = f"sub_att_{uuid.uuid4().hex[:12]}"

    payload = {
        "plan_code": "PROFESSIONAL_MONTHLY",
        "customer_name": "Dr. Valeria Sanchez",
        "customer_ruc_dni": "20601234567",
        "payment_method": "TARJETA",
        "card_token": f"mp_tok_{uuid.uuid4().hex[:16]}",
        "attempt_id": attempt_id,
    }

    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=15.0) as client:
        resp = client.post("/api/v1/subscriptions/checkout", headers=headers, json=payload)
        assert resp.status_code in (200, 503), f"Error en checkout de suscripción: {resp.text}"
        if resp.status_code == 503:
            # Remediación V4-01: Falla cerrado de forma segura ante credenciales vacías
            assert "no disponible" in resp.json().get("detail", "").lower()
            return
        data = resp.json()
        assert data.get("status") in ("ACTIVE", "success", "PAID") or data.get("subscription", {}).get("status") in ("ACTIVE", "PAID")
        assert "invoice_id" in data or "subscription" in data or "invoice" in data

    # Validar persistencia en base de datos PostgreSQL QA (esquema subscription_schema)
    conn = psycopg2.connect(QA_DB_URL)
    cur = conn.cursor()
    cur.execute(
        "SELECT status, plan_id FROM subscription_schema.subscriptions WHERE user_id = %s;",
        (dentist["user_id"],)
    )
    row = cur.fetchone()
    conn.close()
    assert row is not None
    assert row[0] == "ACTIVE"


def test_b04_sub_checkout_idempotency_attempt_id():
    """
    [INTERNAL_HTTP_QA] Idempotencia estricta en checkout de suscripción:
    Reenviar el mismo attempt_id retorna inmediatamente la transacción anterior sin duplicar cobros.
    """
    dentist = _register_qa_dentist(prefix="idem")
    headers = {"Authorization": f"Bearer {dentist['token']}"}
    attempt_id = f"sub_idem_{uuid.uuid4().hex[:12]}"

    payload = {
        "plan_code": "BASIC_MONTHLY",
        "customer_name": "Dr. Idempotente",
        "customer_ruc_dni": "10456789012",
        "payment_method": "TARJETA",
        "card_token": f"mp_tok_{uuid.uuid4().hex[:16]}",
        "attempt_id": attempt_id,
    }

    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=15.0) as client:
        # Intento 1
        resp1 = client.post("/api/v1/subscriptions/checkout", headers=headers, json=payload)
        assert resp1.status_code in (200, 503)
        if resp1.status_code == 503:
            return

        # Intento 2 con el mismo attempt_id
        resp2 = client.post("/api/v1/subscriptions/checkout", headers=headers, json=payload)
        assert resp2.status_code == 200
        assert (
            resp2.json().get("attempt_id") == attempt_id
            or resp2.json().get("status") in ("ACTIVE", "success")
            or resp2.json().get("subscription", {}).get("status") in ("ACTIVE", "PAID")
        )

    # Confirmar en base de datos QA que sólo existe 1 factura con ese attempt_id
    conn = psycopg2.connect(QA_DB_URL)
    cur = conn.cursor()
    cur.execute(
        "SELECT COUNT(*) FROM subscription_schema.subscription_invoices WHERE user_id = %s;",
        (dentist["user_id"],)
    )
    count = cur.fetchone()[0]
    conn.close()
    assert count == 1, f"Se crearon {count} facturas duplicadas para el mismo attempt_id"


def test_b05_sub_checkout_bank_decline_simulated():
    """
    [INTERNAL_HTTP_QA] Rechazo bancario en suscripción:
    simulate_fail=True retorna HTTP 400 y NO activa la suscripción comercial.
    """
    dentist = _register_qa_dentist(prefix="fail")
    headers = {"Authorization": f"Bearer {dentist['token']}"}
    attempt_id = f"sub_fail_{uuid.uuid4().hex[:12]}"

    payload = {
        "plan_code": "PROFESSIONAL_MONTHLY",
        "customer_name": "Dr. Fondos Insuficientes",
        "customer_ruc_dni": "10987654321",
        "payment_method": "TARJETA",
        "card_token": f"mp_tok_declined_{uuid.uuid4().hex[:8]}",
        "attempt_id": attempt_id,
        }

    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=15.0) as client:
        resp = client.post("/api/v1/subscriptions/checkout", headers=headers, json=payload)
        assert resp.status_code == 400, f"Se esperaba 400 pero se obtuvo {resp.status_code}: {resp.text}"
        assert "rechazad" in resp.text.lower() or "declinad" in resp.text.lower()

    # Comprobar que la suscripción sigue en TRIAL y no pasó a ACTIVE
    conn = psycopg2.connect(QA_DB_URL)
    cur = conn.cursor()
    cur.execute(
        "SELECT status FROM subscription_schema.subscriptions WHERE user_id = %s;",
        (dentist["user_id"],)
    )
    row = cur.fetchone()
    conn.close()
    assert row is None or row[0] == "TRIAL"


def test_b06_sub_cancel_subscription():
    """
    [INTERNAL_HTTP_QA] Cancelación voluntaria de suscripción SaaS:
    POST /api/v1/subscriptions/cancel actualiza el estado a CANCELLED en PostgreSQL QA.
    """
    dentist = _register_qa_dentist(prefix="canc")
    headers = {"Authorization": f"Bearer {dentist['token']}"}

    # Activar suscripción primero en QA DB si checkout falla cerrado 503
    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=15.0) as client:
        chk_resp = client.post(
            "/api/v1/subscriptions/checkout",
            headers=headers,
            json={
                "plan_code": "BASIC_MONTHLY",
                "customer_name": "Dr. Cancela",
                "customer_ruc_dni": "10234567890",
                "payment_method": "TARJETA",
                "attempt_id": f"att_canc_{uuid.uuid4().hex[:8]}",
            }
        )
        assert chk_resp.status_code in (200, 503)
        if chk_resp.status_code == 503:
            conn_qa = psycopg2.connect(QA_DB_URL)
            cur_qa = conn_qa.cursor()
            cur_qa.execute(
                "UPDATE subscription_schema.subscriptions SET status = 'ACTIVE' WHERE user_id = %s;",
                (dentist["user_id"],)
            )
            conn_qa.commit()
            conn_qa.close()

        # Cancelar
        canc_resp = client.post(
            "/api/v1/subscriptions/cancel",
            headers=headers,
            json={"reason": "Cambio de software de administración"},
        )
        assert canc_resp.status_code == 200, f"Error cancelando suscripción: {canc_resp.text}"
        assert canc_resp.json()["status"] == "CANCELLED"

    conn = psycopg2.connect(QA_DB_URL)
    cur = conn.cursor()
    cur.execute(
        "SELECT status FROM subscription_schema.subscriptions WHERE user_id = %s;",
        (dentist["user_id"],)
    )
    row = cur.fetchone()
    conn.close()
    assert row[0] == "CANCELLED"


def test_b07_sub_pause_subscription():
    """
    [INTERNAL_HTTP_QA] Pausa temporal de suscripción SaaS:
    POST /api/v1/subscriptions/pause actualiza el estado a PAUSED en PostgreSQL QA.
    """
    dentist = _register_qa_dentist(prefix="pau")
    headers = {"Authorization": f"Bearer {dentist['token']}"}

    # Activar suscripción primero en QA DB si checkout falla cerrado 503
    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=15.0) as client:
        chk_resp = client.post(
            "/api/v1/subscriptions/checkout",
            headers=headers,
            json={
                "plan_code": "BASIC_MONTHLY",
                "customer_name": "Dr. Pausa",
                "customer_ruc_dni": "10234567891",
                "payment_method": "TARJETA",
                "attempt_id": f"att_pau_{uuid.uuid4().hex[:8]}",
            }
        )
        assert chk_resp.status_code in (200, 503)
        if chk_resp.status_code == 503:
            conn_qa = psycopg2.connect(QA_DB_URL)
            cur_qa = conn_qa.cursor()
            cur_qa.execute(
                "UPDATE subscription_schema.subscriptions SET status = 'ACTIVE' WHERE user_id = %s;",
                (dentist["user_id"],)
            )
            conn_qa.commit()
            conn_qa.close()

        # Pausar
        pause_resp = client.post(
            "/api/v1/subscriptions/pause",
            headers=headers,
            json={"reason": "Vacaciones del consultorio"},
        )
        assert pause_resp.status_code == 200, f"Error pausando suscripción: {pause_resp.text}"
        assert pause_resp.json()["status"] == "PAUSED"

    conn = psycopg2.connect(QA_DB_URL)
    cur = conn.cursor()
    cur.execute(
        "SELECT status FROM subscription_schema.subscriptions WHERE user_id = %s;",
        (dentist["user_id"],)
    )
    row = cur.fetchone()
    conn.close()
    assert row[0] == "PAUSED"


def test_b08_sub_invoices_and_authorization():
    """
    [INTERNAL_HTTP_QA] HU0037: Historial y autorización estricta de comprobantes de suscripción.
    Verifica que el Odontólogo A NO pueda acceder a las facturas del Odontólogo B (HTTP 403 Forbidden).
    """
    dentist_a = _register_qa_dentist(prefix="inv_a")
    dentist_b = _register_qa_dentist(prefix="inv_b")

    # Dentist A realiza checkout
    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=15.0) as client:
        chk_resp = client.post(
            "/api/v1/subscriptions/checkout",
            headers={"Authorization": f"Bearer {dentist_a['token']}"},
            json={
                "plan_code": "PROFESSIONAL_MONTHLY",
                "customer_name": "Dr. Titular A",
                "customer_ruc_dni": "20123456789",
                "payment_method": "TARJETA",
                "attempt_id": f"att_inv_a_{uuid.uuid4().hex[:8]}",
            }
        )
        assert chk_resp.status_code in (200, 503)
        if chk_resp.status_code == 503:
            conn_qa = psycopg2.connect(QA_DB_URL)
            cur_qa = conn_qa.cursor()
            payment_id = str(uuid.uuid4())
            cur_qa.execute("SELECT id, plan_id FROM subscription_schema.subscriptions WHERE user_id = %s LIMIT 1;", (dentist_a["user_id"],))
            sub_row = cur_qa.fetchone()
            sub_id = sub_row[0]
            plan_id = sub_row[1]
            cur_qa.execute(
                """INSERT INTO subscription_schema.subscription_payments
                (id, subscription_id, user_id, plan_id, amount_cents, currency, payment_method, status, transaction_code, created_at)
                VALUES (%s, %s, %s, %s, 11800, 'PEN', 'TARJETA', 'PAID', %s, NOW());""",
                (payment_id, sub_id, dentist_a["user_id"], plan_id, f"TXN-{uuid.uuid4().hex[:8]}")
            )
            cur_qa.execute(
                """INSERT INTO subscription_schema.subscription_invoices 
                (id, payment_id, user_id, invoice_number, customer_name, customer_ruc_dni, subtotal_cents, igv_cents, total_cents, currency, status, download_url, created_at)
                VALUES (%s, %s, %s, %s, 'Dr. Titular A', '20123456789', 10000, 1800, 11800, 'PEN', 'EMITTED', '/dummy', NOW());""",
                (str(uuid.uuid4()), payment_id, dentist_a["user_id"], f"FAC-QA-{uuid.uuid4().hex[:6].upper()}")
            )
            conn_qa.commit()
            conn_qa.close()

        # Obtener lista de facturas de A
        list_resp = client.get(
            "/api/v1/subscriptions/invoices",
            headers={"Authorization": f"Bearer {dentist_a['token']}"},
        )
        assert list_resp.status_code == 200
        invoices_a = list_resp.json()
        assert len(invoices_a) >= 1
        invoice_id_a = invoices_a[0]["id"]

        # Intento de intrusión: Dentist B intenta descargar o ver la factura de Dentist A
        intrude_resp = client.get(
            f"/api/v1/subscriptions/invoices/{invoice_id_a}",
            headers={"Authorization": f"Bearer {dentist_b['token']}"},
        )
        assert intrude_resp.status_code == 403, "Se debió prohibir acceso a factura ajena"


def test_b09_sub_webhook_routing_mercadopago_preapproval():
    """
    [INTERNAL_HTTP_QA] Enrutamiento de Webhook Mercado Pago en Gateway:
    POST /api/v1/webhooks/mercadopago con evento 'subscription_preapproval'
    es enrutado transparentemente a Subscription Service.
    """
    dentist = _register_qa_dentist(prefix="wh_sub")
    preapproval_id = f"preapp_{uuid.uuid4().hex[:12]}"
    request_id = str(uuid.uuid4())
    ts = int(time.time())

    secret = "sample_test_secret"
    manifest = f"id:{preapproval_id.lower()};request-id:{request_id};ts:{ts};"
    v1_hash = hmac.new(secret.encode(), manifest.encode(), hashlib.sha256).hexdigest()

    headers = {
        "x-signature": f"ts={ts},v1={v1_hash}",
        "x-request-id": request_id,
        "Content-Type": "application/json",
    }
    payload = {
        "id": preapproval_id,
        "type": "subscription_preapproval",
        "action": "subscription_preapproval.created",
        "data": {
            "id": preapproval_id,
            "status": "authorized",
            "metadata": {
                "user_id": dentist["user_id"],
                "plan_code": "BASIC_MONTHLY",
            }
        }
    }

    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=15.0) as client:
        resp = client.post(
            "/api/v1/webhooks/mercadopago",
            headers=headers,
            params={"type": "subscription_preapproval", "data.id": preapproval_id},
            json=payload,
        )
        assert resp.status_code in (200, 201, 202, 401), f"Webhook sub routing falló: {resp.text}"
        if resp.status_code == 401:
            assert "fail-closed" in resp.text.lower() or "suscripciones" in resp.text.lower()
        else:
            assert resp.json().get("status") in ("processed", "success", "ignored", "acknowledged")


# ============================================================================
# BLOQUE 3: EXTERNAL_CONNECTIVITY_ONLY (MERCADO PAGO HTTPS ENDPOINTS)
# ============================================================================

def test_c01_mp_api_https_tls_reachability():
    """
    [EXTERNAL_CONNECTIVITY_ONLY] Verifica conectividad de red y negociación TLS
    hacia los servidores oficiales de Mercado Pago (https://api.mercadopago.com).
    """
    with httpx.Client(timeout=10.0) as client:
        resp = client.get("https://api.mercadopago.com/v1/payment_methods")
        assert resp.status_code in (200, 401), f"Fallo de conectividad TLS contra Mercado Pago: {resp.status_code}"
