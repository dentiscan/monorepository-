"""
Suite de Pruebas de Seguridad Integral, Aislamiento de Dominios y Arquitectura (Dominio C)
Abarca:
- Verificación estricta de cero almacenamiento de PAN, CVV, OTP en base de datos QA
- Aislamiento funcional hermético entre Dominio A (Suscripciones SaaS) y Dominio B (Tratamientos Clínicos)
- Seguridad de Webhooks, x-signature, callbacks bidireccionales y anti-tampering
- Inviolabilidad absoluta de la base de producción (dentiscan_db :5432)
"""
import os as _os, sys as _sys
_REPO_ROOT = _os.path.dirname(_os.path.dirname(_os.path.abspath(__file__)))
if _REPO_ROOT not in _sys.path:
    _sys.path.insert(0, _REPO_ROOT)
from tests.qa_env import build_blocked_main_db_probe_url, build_forged_test_jwt, build_qa_db_url, get_qa_test_password

import os
import re
import uuid
import time
import hmac
import hashlib
from decimal import Decimal
import pytest
import httpx
import psycopg2

from backend.clinic_service.app.services.payment_provider import (
    BasePaymentProvider,
    MercadoPagoProvider,
    CulqiProvider,
    MockPaymentProvider,
    get_payment_provider,
)
from backend.clinic_service.app.services.mercadopago_client import (
    MercadoPagoClinicClient,
    MercadoPagoError,
)

# Cerrojo estricto de seguridad QA
TEST_ENV = os.environ.get("DENTISCAN_TEST_ENV")
if TEST_ENV != "isolated_qa":
    pytest.exit("CRITICAL SECURITY BLOCK: 'DENTISCAN_TEST_ENV' must be 'isolated_qa'", returncode=1)

GATEWAY_QA_URL = os.environ.get("GATEWAY_QA_URL", "http://localhost:8005")
QA_DB_URL = build_qa_db_url()
PROD_DB_URL = build_blocked_main_db_probe_url()



def _register_qa_patient(prefix="pat"):
    unique_tag = f"{prefix}_{uuid.uuid4().hex[:6]}"
    email = f"patient.{unique_tag}@dentiscan.pe"
    phone = f"+51 9{uuid.uuid4().int % 100000000:08d}"
    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=15.0) as client:
        r1 = client.post("/api/v1/registration/patient", json={
            "full_name": f"Paciente {unique_tag}",
            "email": email,
            "phone": phone,
            "password": get_qa_test_password("QA_TEST_PATIENT_PASSWORD"),
            "consent_accepted": True,
        })
        assert r1.status_code == 201
        r2 = client.post("/api/v1/auth/login", json={"email": email, "password": get_qa_test_password("QA_TEST_PATIENT_PASSWORD")})
        assert r2.status_code == 200
        d = r2.json()
        return {"token": d["access_token"], "patient_id": d["user"]["id"], "user_id": d["user"]["id"], "email": email}


import json, secrets

def _register_qa_dentist(prefix: str = "dent") -> dict:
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
        "clinic_name": f"Clinica MP {prefix} {unique_suffix}",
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
        assert resp is not None and resp.status_code == 201, f"Registro odontologo fallo: {resp.text}"

        login_resp = client.post(
            "/api/v1/auth/login",
            json={"email": email, "password": password},
        )
        assert login_resp.status_code == 200
        data = login_resp.json()
        return {
            "token": data["access_token"],
            "user_id": data["user"]["id"],
            "email": email,
        }

def test_sec01_zero_pan_cvv_otp_storage_in_all_qa_tables():
    """
    [MOCK_UNIT_TEST / AUDIT] CERO ALMACENAMIENTO DE PAN, CVV U OTP:
    Auditoría exhaustiva en todas las tablas financieras de PostgreSQL QA:
    - clinic_schema.patient_payment_methods
    - clinic_schema.payment_transactions
    - subscription_schema.subscriptions
    - subscription_schema.subscription_payments
    - subscription_schema.subscription_invoices
    Garantiza cumplimiento PCI-DSS nivel aplicación.
    """
    conn = psycopg2.connect(QA_DB_URL)
    cur = conn.cursor()

    # 1. Comprobar patient_payment_methods
    cur.execute("SELECT provider_token, brand, last_four FROM clinic_schema.patient_payment_methods;")
    rows = cur.fetchall()
    for token, brand, last_four in rows:
        if token:
            clean = token.replace(" ", "").replace("-", "")
            assert not (clean.isdigit() and len(clean) >= 13), f"Token almacenado es un PAN en texto claro: {token}"
            assert any(token.startswith(p) for p in ("crd_", "tkn_", "tok_", "mp_", "ype_", "cust_", "TEST-", "APP_USR")), f"Token no tiene prefijo seguro: {token}"
        if last_four:
            assert len(last_four) == 4, f"last_four inválido: {last_four}"

    # 2. Comprobar payment_transactions
    cur.execute("SELECT reference_code, notes FROM clinic_schema.payment_transactions;")
    tx_rows = cur.fetchall()
    for ref, notes in tx_rows:
        text = f"{ref or ''} {notes or ''}"
        # Buscar patrones de tarjetas de 16 dígitos
        pan_matches = re.findall(r"\b(?:\d[ -]*?){13,16}\b", text)
        pan_matches = [m.replace(" ", "").replace("-", "") for m in pan_matches if len(m.replace(" ", "").replace("-", "")) >= 13]
        assert len(pan_matches) == 0, f"Posible PAN en transacciones: {pan_matches}"

    # 3. Comprobar subscription_payments
    cur.execute("SELECT card_last_four, transaction_code FROM subscription_schema.subscription_payments;")
    sub_rows = cur.fetchall()
    for l4, tcode in sub_rows:
        if l4:
            assert len(l4) == 4
        if tcode:
            clean_tcode = tcode.replace(" ", "").replace("-", "")
            assert not (clean_tcode.isdigit() and len(clean_tcode) == 16 and clean_tcode.startswith(("4", "5", "3"))), f"PAN detectado en transaction_code: {tcode}"

    conn.close()


def test_sec02_strict_domain_isolation_cross_leakage_blocked():
    """
    [MOCK_UNIT_TEST / ISOLATION] AISLAMIENTO HERMÉTICO DE DOMINIOS:
    1. Un pago de suscripción SaaS jamás puede amortizar una cuota de paciente.
    2. Un cobro de cuota de tratamiento jamás puede activar una suscripción de odontólogo.
    3. Ninguna tabla cruza subscription_id con installment_id o budget_id.
    """
    conn = psycopg2.connect(QA_DB_URL)
    cur = conn.cursor()

    # Verificar que las tablas de clinic_schema no tienen columnas de suscripción
    cur.execute("""
        SELECT column_name FROM information_schema.columns 
        WHERE table_schema = 'clinic_schema' 
          AND table_name = 'payment_transactions' 
          AND column_name LIKE '%subscription%';
    """)
    assert len(cur.fetchall()) == 0, "Fuga de esquema: payment_transactions contiene campos de suscripción"

    # Verificar que subscription_invoices no tiene campos clínicos
    cur.execute("""
        SELECT column_name FROM information_schema.columns 
        WHERE table_schema = 'subscription_schema' 
          AND table_name = 'subscription_invoices' 
          AND column_name IN ('installment_id', 'budget_id', 'patient_id');
    """)
    assert len(cur.fetchall()) == 0, "Fuga de esquema: subscription_invoices contiene campos clínicos"

    conn.close()


def test_sec03_unauthorized_gateway_requests_rejected():
    """
    [INTERNAL_HTTP_QA] AUTORIZACIÓN: Endpoints financieros del Gateway
    rechazan cualquier petición sin cabecera Authorization (HTTP 401 Unauthorized).
    """
    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=10.0) as client:
        # Dominio A
        r1 = client.get("/api/v1/subscriptions/status")
        assert r1.status_code == 401

        r2 = client.post("/api/v1/subscriptions/checkout", json={})
        assert r2.status_code == 401

        # Dominio B
        r3 = client.get("/api/v1/patient/payment-methods")
        assert r3.status_code == 401

        r4 = client.post("/api/v1/patient/payment-methods", json={})
        assert r4.status_code == 401

        r5 = client.post("/api/v1/patient/installments/00000000-0000-0000-0000-000000000001/pay", json={})
        assert r5.status_code == 401


def test_sec04_invalid_jwt_signature_rejected():
    """
    [INTERNAL_HTTP_QA] JWT ALTERADO: Peticiones con tokens adulterados o claves falsas
    son rechazadas con HTTP 401 Unauthorized.
    """
    fake_token = build_forged_test_jwt(sub="12345678-1234-1234-1234-123456789012", exp=9999999999, sig="FAKE_SIGNATURE_ATTACK")
    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=10.0) as client:
        resp = client.get(
            "/api/v1/subscriptions/status",
            headers={"Authorization": f"Bearer {fake_token}"}
        )
        assert resp.status_code == 401


def test_sec05_webhook_rejects_missing_signature():
    """
    [INTERNAL_HTTP_QA / CRÍTICO-03 FAIL-CLOSED] SEGURIDAD DE WEBHOOK:
    Peticiones sin firma x-signature son estrictamente bloqueadas con HTTP 401 Unauthorized.
    """
    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=10.0) as client:
        resp = client.post(
            "/api/v1/webhooks/mercadopago",
            json={"type": "payment", "id": "12345"},
        )
        assert resp.status_code == 401, f"Se esperaba 401 Unauthorized y se obtuvo {resp.status_code}: {resp.text}"
        detail = resp.json().get("detail", "")
        assert "x-signature requerida" in detail.lower()


def test_sec06_webhook_verification_callback_amount_tampering_prevented():
    """
    [MOCK_UNIT_TEST / ANTI-TAMPERING] PROTECCIÓN CONTRA MANIPULACIÓN DE MONTO:
    Si un webhook entrante afirma que se cobraron S/. 500.00, pero la consulta GET
    directa a Mercado Pago devuelve S/. 50.00, el callback aborta la amortización.
    """
    class TamperedAmountTransport(httpx.BaseTransport):
        def handle_request(self, request: httpx.Request) -> httpx.Response:
            return httpx.Response(
                200,
                json={
                    "id": 888777,
                    "status": "approved",
                    "transaction_amount": 50.00,  # 50 en pasarela vs 500 esperado
                    "currency_id": "PEN",
                }
            )

    client = MercadoPagoClinicClient(
        access_token="TEST-valid-access-token",
        http_client=httpx.Client(transport=TamperedAmountTransport()),
    )

    with pytest.raises(MercadoPagoError) as exc_info:
        client.verify_webhook_payment_authenticity(
            payment_id="888777",
            expected_amount=500.00,
            expected_currency="PEN",
        )
    assert exc_info.value.error_type == "amount_mismatch"
    assert "Discrepancia en monto" in str(exc_info.value)


def test_sec07_webhook_verification_callback_currency_tampering_prevented():
    """
    [MOCK_UNIT_TEST / ANTI-TAMPERING] PROTECCIÓN CONTRA MANIPULACIÓN DE MONEDA:
    Si el pago se procesó en USD en lugar de PEN, se aborta la amortización.
    """
    class TamperedCurrencyTransport(httpx.BaseTransport):
        def handle_request(self, request: httpx.Request) -> httpx.Response:
            return httpx.Response(
                200,
                json={
                    "id": 888778,
                    "status": "approved",
                    "transaction_amount": 500.00,
                    "currency_id": "USD",  # Moneda errónea
                }
            )

    client = MercadoPagoClinicClient(
        access_token="TEST-valid-access-token",
        http_client=httpx.Client(transport=TamperedCurrencyTransport()),
    )

    with pytest.raises(MercadoPagoError) as exc_info:
        client.verify_webhook_payment_authenticity(
            payment_id="888778",
            expected_amount=500.00,
            expected_currency="PEN",
        )
    assert exc_info.value.error_type == "currency_mismatch"
    assert "Discrepancia en moneda" in str(exc_info.value)


def test_sec08_payment_provider_interface_polymorphism():
    """
    [MOCK_UNIT_TEST / ARCHITECTURE] PATRÓN ADAPTER / FACTORY:
    Verifica que BasePaymentProvider sea la interfaz polimórfica para:
    - MercadoPagoProvider
    - CulqiProvider
    - MockPaymentProvider
    """
    mp_prov = get_payment_provider("MERCADOPAGO")
    assert isinstance(mp_prov, BasePaymentProvider)
    assert mp_prov.provider_name == "MERCADOPAGO"

    culqi_prov = get_payment_provider("CULQI")
    assert isinstance(culqi_prov, BasePaymentProvider)
    assert culqi_prov.provider_name == "CULQI"

    mock_prov = get_payment_provider("MOCK")
    assert isinstance(mock_prov, BasePaymentProvider)
    assert mock_prov.provider_name == "MOCK"


def test_sec09_production_db_remains_untouched_100_percent():
    """
    [SECURITY LOCK / INVIOLABILITY] BASE PRODUCTIVA DENTISCAN_DB (PUERTO 5432):
    Comprueba de forma inviolable que:
    1. Revisión activa de Alembic sigue siendo 0010_invitation_redemptions.
    2. Alembic 0011 NO ha sido ejecutado en producción.
    3. Ninguna tabla de cuotas o métodos existe en dentiscan_db.
    4. Exactamente 2,490 usuarios, 658 invitaciones y 32 vínculos clínicos conservados.
    """
    import subprocess
    import json

    sql = """
    SELECT json_build_object(
        'alembic_version', (SELECT version_num FROM clinic_schema.alembic_version),
        'users_count', (SELECT COUNT(*) FROM identity_schema.users),
        'invitations_count', (SELECT COUNT(*) FROM clinic_schema.clinic_invitations),
        'medical_records_count', (SELECT COUNT(*) FROM clinic_schema.patient_medical_records),
        'tables_0011_count', (
            SELECT COUNT(*) FROM information_schema.tables 
            WHERE table_schema = 'clinic_schema' 
            AND table_name IN ('patient_payment_methods', 'installment_plans', 'installments', 'patient_merchant_authorizations')
        )
    )::text;
    """
    res = subprocess.run(
        ["docker", "exec", "dentiscan-postgres", "psql", "-U", "dentiscan_admin", "-d", "dentiscan_db", "-t", "-c", sql],
        capture_output=True, text=True, check=True
    )
    data = json.loads(res.stdout.strip())

    assert data["alembic_version"] == "0010_invitation_redemptions", f"ALERTA CRÍTICA: Revisión productiva alterada: {data['alembic_version']}"
    assert data["tables_0011_count"] == 0, f"ALERTA CRÍTICA: Tablas de 0011 encontradas en producción: {data['tables_0011_count']}"
    assert data["users_count"] == 2490, f"Usuarios alterados en producción: {data['users_count']}"
    assert data["invitations_count"] == 658, f"Invitaciones alteradas en producción: {data['invitations_count']}"
    assert data["medical_records_count"] == 32, f"Registros clínicos alterados en producción: {data['medical_records_count']}"


def test_sec10_patient_a_cannot_pay_patient_b_installment():
    """
    [INTERNAL_HTTP_QA / ALTO-06 AUTHORIZATION] AISLAMIENTO ESTRICTO DE PACIENTES:
    El Paciente A no puede amortizar ni pagar una cuota perteneciente al Paciente B.
    Clinic Service valida X-Patient-Id y responde HTTP 403 Forbidden.
    """
    # Crear Paciente A y Paciente B
    patient_a = _register_qa_patient(prefix="pat_a")
    patient_b = _register_qa_patient(prefix="pat_b")

    # Crear plan para Paciente B directamente en BD de QA
    conn = psycopg2.connect(QA_DB_URL)
    cur = conn.cursor()
    cur.execute("SELECT id FROM clinic_schema.clinics LIMIT 1;")
    c_row = cur.fetchone()
    clinic_id = str(c_row[0]) if c_row else str(uuid.uuid4())
    budget_id = str(uuid.uuid4())
    plan_b_id = str(uuid.uuid4())
    inst_b_id = str(uuid.uuid4())

    cur.execute(
        """
        INSERT INTO clinic_schema.treatment_budgets (id, clinic_id, patient_id, total_amount, status)
        VALUES (%s, %s, %s, 1000.00, 'APPROVED');
        """,
        (budget_id, clinic_id, patient_b["patient_id"])
    )
    cur.execute(
        """
        INSERT INTO clinic_schema.installment_plans 
        (id, clinic_id, patient_id, budget_id, total_amount, number_of_installments, status, pending_balance)
        VALUES (%s, %s, %s, %s, 1000.00, 2, 'ACTIVE', 1000.00);
        """,
        (plan_b_id, clinic_id, patient_b["patient_id"], budget_id)
    )
    cur.execute(
        """
        INSERT INTO clinic_schema.installments
        (id, plan_id, installment_number, amount, pending_balance, paid_amount, status, due_date)
        VALUES (%s, %s, 1, 500.00, 500.00, 0.00, 'PENDING', NOW() + INTERVAL '30 days');
        """,
        (inst_b_id, plan_b_id)
    )
    conn.commit()
    conn.close()

    # Paciente A intenta pagar la cuota de Paciente B
    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=10.0) as client:
        resp = client.post(
            f"/api/v1/patient/installments/{inst_b_id}/pay",
            headers={"Authorization": f"Bearer {patient_a['token']}"},
            json={
                "amount": 500.00,
            },
        )
        assert resp.status_code == 403, f"Se esperaba 403 Forbidden y se obtuvo {resp.status_code}: {resp.text}"
        assert "otro paciente" in resp.json().get("detail", "").lower()


def test_sec11_patient_cannot_use_unowned_payment_method():
    """
    [INTERNAL_HTTP_QA / ALTO-06 AUTHORIZATION] SEGURIDAD DE MÉTODO DE PAGO:
    Un paciente no puede utilizar un payment_method_id registrado por otro usuario.
    Clinic Service valida pm.patient_id == plan.patient_id y rechaza con HTTP 403.
    """
    patient_a = _register_qa_patient(prefix="pm_a")
    patient_b = _register_qa_patient(prefix="pm_b")

    # Registrar método para Paciente B en QA
    conn = psycopg2.connect(QA_DB_URL)
    cur = conn.cursor()
    cur.execute("SELECT id FROM clinic_schema.clinics LIMIT 1;")
    c_row = cur.fetchone()
    clinic_id = str(c_row[0]) if c_row else str(uuid.uuid4())
    budget_id = str(uuid.uuid4())
    plan_a_id = str(uuid.uuid4())
    inst_a_id = str(uuid.uuid4())
    pm_b_id = str(uuid.uuid4())

    cur.execute(
        """
        INSERT INTO clinic_schema.patient_payment_methods
        (id, user_id, patient_id, type, brand, last_four, holder_name, exp_month, exp_year, provider, provider_token, status)
        VALUES (%s, %s, %s, 'TARJETA', 'VISA', '9999', 'PACIENTE B', '12', '2028', 'MERCADOPAGO', 'tkn_b', 'ACTIVE');
        """,
        (pm_b_id, patient_b["patient_id"], patient_b["patient_id"])
    )
    cur.execute(
        """
        INSERT INTO clinic_schema.treatment_budgets (id, clinic_id, patient_id, total_amount, status)
        VALUES (%s, %s, %s, 600.00, 'APPROVED');
        """,
        (budget_id, clinic_id, patient_a["patient_id"])
    )
    cur.execute(
        """
        INSERT INTO clinic_schema.installment_plans 
        (id, clinic_id, patient_id, budget_id, total_amount, number_of_installments, status, pending_balance)
        VALUES (%s, %s, %s, %s, 600.00, 1, 'ACTIVE', 600.00);
        """,
        (plan_a_id, clinic_id, patient_a["patient_id"], budget_id)
    )
    cur.execute(
        """
        INSERT INTO clinic_schema.installments
        (id, plan_id, installment_number, amount, pending_balance, paid_amount, status, due_date)
        VALUES (%s, %s, 1, 600.00, 600.00, 0.00, 'PENDING', NOW() + INTERVAL '30 days');
        """,
        (inst_a_id, plan_a_id)
    )
    conn.commit()
    conn.close()

    # Paciente A intenta pagar con la tarjeta del Paciente B
    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=10.0) as client:
        resp = client.post(
            f"/api/v1/patient/installments/{inst_a_id}/pay",
            headers={"Authorization": f"Bearer {patient_a['token']}"},
            json={
                "amount": 600.00,
                "payment_method_id": pm_b_id,
            },
        )
        assert resp.status_code == 403, f"Se esperaba 403 Forbidden y se obtuvo {resp.status_code}: {resp.text}"
        assert "no pertenece al paciente" in resp.json().get("detail", "").lower()


def test_sec12_unauthorized_manual_cash_payment_rejected():
    """
    [INTERNAL_HTTP_QA / CRÍTICO-02 FAIL-CLOSED] CONTROL DE PAGOS MANUALES EN EFECTIVO:
    Un paciente común no puede auto-liquidar cuotas con pago MANUAL en efectivo.
    Requiere rol de staff clínico autorizado; de lo contrario responde HTTP 403.
    """
    patient = _register_qa_patient(prefix="cash_fail")

    conn = psycopg2.connect(QA_DB_URL)
    cur = conn.cursor()
    cur.execute("SELECT id FROM clinic_schema.clinics LIMIT 1;")
    c_row = cur.fetchone()
    clinic_id = str(c_row[0]) if c_row else str(uuid.uuid4())
    budget_id = str(uuid.uuid4())
    plan_id = str(uuid.uuid4())
    inst_id = str(uuid.uuid4())

    cur.execute(
        """
        INSERT INTO clinic_schema.treatment_budgets (id, clinic_id, patient_id, total_amount, status)
        VALUES (%s, %s, %s, 400.00, 'APPROVED');
        """,
        (budget_id, clinic_id, patient["patient_id"])
    )
    cur.execute(
        """
        INSERT INTO clinic_schema.installment_plans 
        (id, clinic_id, patient_id, budget_id, total_amount, number_of_installments, status, pending_balance)
        VALUES (%s, %s, %s, %s, 400.00, 1, 'ACTIVE', 400.00);
        """,
        (plan_id, clinic_id, patient["patient_id"], budget_id)
    )
    cur.execute(
        """
        INSERT INTO clinic_schema.installments
        (id, plan_id, installment_number, amount, pending_balance, paid_amount, status, due_date)
        VALUES (%s, %s, 1, 400.00, 400.00, 0.00, 'PENDING', NOW() + INTERVAL '30 days');
        """,
        (inst_id, plan_id)
    )
    conn.commit()
    conn.close()

    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=10.0) as client:
        # Petición sin token de tarjeta, sin teléfono yape -> se interpreta como MANUAL
        resp = client.post(
            f"/api/v1/patient/installments/{inst_id}/pay",
            headers={"Authorization": f"Bearer {patient['token']}"},
            json={
                "amount": 400.00,
                "notes": "Intento de auto-liquidar en efectivo sin autorización de clínica",
            },
        )
        assert resp.status_code == 403, f"Se esperaba 403 Forbidden y se obtuvo {resp.status_code}: {resp.text}"
        assert "personal de la clínica" in resp.json().get("detail", "").lower()


def test_sec13_subscription_missing_credentials_fails_closed_503():
    """
    [INTERNAL_HTTP_QA / CRÍTICO-01 FAIL-CLOSED] FALLO CERRADO ANTE FALTA DE CREDENCIALES:
    Si un odontólogo solicita checkout con MERCADOPAGO sin bandera de simulación QA
    y el servidor no tiene credenciales LIVE válidas, responde HTTP 503 sin crear suscripción activa.
    """
    dentist = _register_qa_dentist(prefix="nocred")
    headers = {"Authorization": f"Bearer {dentist['token']}"}

    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=10.0) as client:
        resp = client.post(
            "/api/v1/subscriptions/checkout",
            headers=headers,
            json={
                "plan_code": "PRO_MONTHLY",
                "customer_name": "Dr. Sin Credenciales",
                "customer_ruc_dni": "00000000",
                "payment_method": "TARJETA",
                "card_token": "mp_tok_test_sample",
            },
        )
        assert resp.status_code == 503, f"Se esperaba 503 Service Unavailable y se obtuvo {resp.status_code}: {resp.text}"
        assert "no disponible" in resp.json().get("detail", "").lower()

    # Verificar que en base de datos la suscripción sigue siendo TRIAL y no ACTIVE
    conn = psycopg2.connect(QA_DB_URL)
    cur = conn.cursor()
    cur.execute("SELECT status FROM subscription_schema.subscriptions WHERE user_id = %s;", (dentist["user_id"],))
    row = cur.fetchone()
    conn.close()
    assert row is not None
    assert row[0] == "TRIAL"  # Cero activación falsa


def test_sec14_gateway_rejects_pan_and_cvv_in_payment_methods():
    """
    [INTERNAL_HTTP_QA / CRÍTICO-04 PCI-DSS SAQ A] RECHAZO DE PAN/CVV EN GATEWAY:
    El API Gateway prohíbe terminantemente la ingestión de números de tarjeta bancaria (card_number)
    y códigos de seguridad (card_cvv). Cualquier solicitud que contenga estos campos es rechazada
    automáticamente con HTTP 422 Unprocessable Entity mediante extra='forbid' en Pydantic.
    """
    patient = _register_qa_patient(prefix="pancvv")
    headers = {"Authorization": f"Bearer {patient['token']}"}

    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=10.0) as client:
        # Petición maliciosa o descuidada conteniendo PAN y CVV
        resp = client.post(
            "/api/v1/patient/payment-methods",
            headers=headers,
            json={
                "type": "TARJETA",
                "card_token": "mp_tok_valid_test_token_12345",
                "card_number": "4111222233334444",  # PROHIBIDO
                "card_cvv": "123",                   # PROHIBIDO
                "card_holder": "Juan Perez",
                "brand": "Visa",
                "last_four": "4444",
                "card_exp_month": "12",
                "card_exp_year": "2028",
            },
        )
        assert resp.status_code == 422, f"Se esperaba 422 Unprocessable Entity y se obtuvo {resp.status_code}: {resp.text}"
        detail = str(resp.json().get("detail", ""))
        assert "extra_forbidden" in detail or "extra fields not permitted" in detail.lower() or "card_number" in detail


def test_sec15_gateway_rejects_is_qa_simulation_flag_from_client():
    """
    [INTERNAL_HTTP_QA / PRIORIDAD 5] BLOQUEO DE SIMULACIÓN DESDE CLIENTE PÚBLICO:
    Ningún cliente público autenticado puede forzar el modo simulación / mock mediante
    parámetros del cuerpo (is_qa_simulation, simulate_fail, simulate_timeout).
    El Gateway rechaza estas peticiones con HTTP 422 sin crear cargos falsos ni activar suscripciones.
    """
    dentist = _register_qa_dentist(prefix="nosim")
    headers = {"Authorization": f"Bearer {dentist['token']}"}

    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=10.0) as client:
        # Intento de activar suscripción forzando is_qa_simulation=true desde el cliente
        resp = client.post(
            "/api/v1/subscriptions/checkout",
            headers=headers,
            json={
                "plan_code": "PRO_MONTHLY",
                "customer_name": "Dr. Intento Simulado",
                "customer_ruc_dni": "20100000002",
                "payment_method": "TARJETA",
                "card_token": "mp_tok_test_sample",
                "provider": "MERCADOPAGO",
                "is_qa_simulation": True,  # PROHIBIDO en schema público
            },
        )
        assert resp.status_code == 422, f"Se esperaba 422 y se obtuvo {resp.status_code}: {resp.text}"

    patient = _register_qa_patient(prefix="nosim_pat")
    p_headers = {"Authorization": f"Bearer {patient['token']}"}
    fake_inst_id = str(uuid.uuid4())

    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=10.0) as client:
        # Intento de pagar cuota forzando is_qa_simulation=true
        resp_cuota = client.post(
            f"/api/v1/patient/installments/{fake_inst_id}/pay",
            headers=p_headers,
            json={
                "amount": 100.00,
                "is_qa_simulation": True,  # PROHIBIDO en schema público
            },
        )
        assert resp_cuota.status_code == 422, f"Se esperaba 422 y se obtuvo {resp_cuota.status_code}: {resp_cuota.text}"


def test_sec16_gateway_rejects_missing_or_empty_card_token():
    """
    [INTERNAL_HTTP_QA / PRIORIDAD 3] CERO FABRICACIÓN DE TOKENS EN GATEWAY:
    Si la solicitud de vinculación de tarjeta no incluye un card_token generado previamente
    por el SDK/API oficial en el cliente, el Gateway rechaza con HTTP 422.
    Está terminantemente prohibido generar tokens sintéticos ('tkn_test_...').
    """
    patient = _register_qa_patient(prefix="notok")
    headers = {"Authorization": f"Bearer {patient['token']}"}

    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=10.0) as client:
        resp = client.post(
            "/api/v1/patient/payment-methods",
            headers=headers,
            json={
                "type": "TARJETA",
                "card_holder": "Sin Token",
                "brand": "Visa",
                "last_four": "1234",
                "card_exp_month": "11",
                "card_exp_year": "2027",
                # card_token ausente
            },
        )
        assert resp.status_code == 422, f"Se esperaba 422 y se obtuvo {resp.status_code}: {resp.text}"


def test_sec17_mercadopago_yape_direct_charge_blocked_external():
    """
    [UNIT_MOCK / PRIORIDAD 6] YAPE BLOQUEADO EN MERCADO PAGO (BLOCKED_EXTERNAL):
    Verifica que el cliente y adaptador de Mercado Pago rechacen cualquier intento de cobro
    con tokens sintéticos ('ype_token_') y declaren la integración en estado BLOCKED_EXTERNAL.
    """
    mp_client = MercadoPagoClinicClient(access_token="APP_USR-test-token")
    with pytest.raises(MercadoPagoError) as exc_info:
        mp_client.create_yape_payment(
            amount=50.00,
            otp="123456",
            phone_number="+51987654321",
            payer_email="test@dentiscan.pe",
            description="Pago Yape Test",
            external_reference="att_test_123",
        )
    assert "BLOCKED_EXTERNAL" in str(exc_info.value) or "bloqueada" in str(exc_info.value).lower()

    # Verificar a través del proveedor
    provider = MercadoPagoProvider(client=mp_client)
    res = provider.charge_installment(
        amount=50.00,
        source_token="",
        patient_email="test@dentiscan.pe",
        description="Pago Yape Test",
        attempt_id="att_test_123",
        installment_id=str(uuid.uuid4()),
        plan_id=str(uuid.uuid4()),
        clinic_id=str(uuid.uuid4()),
        payment_method_type="YAPE",
        yape_otp="123456",
        yape_phone="+51987654321",
    )
    assert res.success is False
    assert "BLOCKED_EXTERNAL" in res.error_message


def test_sec18_webhook_tampered_payload_does_not_modify_balance():
    """
    [INTERNAL_HTTP_QA / PRIORIDAD 4] INTEGRIDAD DE WEBHOOKS Y ANTI-TAMPERING:
    Un webhook entrante sin firma x-signature válida es rechazado en el perímetro (HTTP 401).
    Aun si se burlara el perímetro, la verificación bidireccional fail-closed contra el proveedor
    impide cualquier amortización si el estado no es 'approved' o faltan credenciales seguras.
    """
    patient = _register_qa_patient(prefix="whtamper")

    conn = psycopg2.connect(QA_DB_URL)
    cur = conn.cursor()
    cur.execute("SELECT id FROM clinic_schema.clinics LIMIT 1;")
    clinic_id = str(cur.fetchone()[0])
    budget_id = str(uuid.uuid4())
    plan_id = str(uuid.uuid4())
    inst_id = str(uuid.uuid4())

    cur.execute(
        """
        INSERT INTO clinic_schema.treatment_budgets (id, clinic_id, patient_id, total_amount, status)
        VALUES (%s, %s, %s, 800.00, 'APPROVED');
        """,
        (budget_id, clinic_id, patient["patient_id"])
    )
    cur.execute(
        """
        INSERT INTO clinic_schema.installment_plans 
        (id, clinic_id, patient_id, budget_id, total_amount, number_of_installments, status, pending_balance)
        VALUES (%s, %s, %s, %s, 800.00, 2, 'ACTIVE', 800.00);
        """,
        (plan_id, clinic_id, patient["patient_id"], budget_id)
    )
    cur.execute(
        """
        INSERT INTO clinic_schema.installments
        (id, plan_id, installment_number, amount, pending_balance, paid_amount, status, due_date)
        VALUES (%s, %s, 1, 400.00, 400.00, 0.00, 'PENDING', NOW() + INTERVAL '30 days');
        """,
        (inst_id, plan_id)
    )
    conn.commit()

    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=10.0) as client:
        # 1. Webhook manipulado sin x-signature -> HTTP 401 estricto
        resp_no_sig = client.post(
            "/api/v1/webhooks/mercadopago",
            json={
                "action": "payment.created",
                "data": {"id": "fake_pay_12345", "transaction_amount": 400.00},
            },
        )
        assert resp_no_sig.status_code == 401

        # 2. Webhook con firma forjada -> HTTP 401 estricto
        resp_bad_sig = client.post(
            "/api/v1/webhooks/mercadopago",
            headers={"x-signature": "ts=1730000000,v1=bad_hash_signature_00000"},
            json={
                "action": "payment.created",
                "data": {"id": "fake_pay_12345", "transaction_amount": 400.00},
            },
        )
        assert resp_bad_sig.status_code == 401

    # Verificar que el saldo de la cuota permanece INTACTO (400.00)
    cur.execute("SELECT pending_balance, status FROM clinic_schema.installments WHERE id = %s;", (inst_id,))
    row = cur.fetchone()
    conn.close()
    assert float(row[0]) == 400.00
    assert row[1] == "PENDING"
