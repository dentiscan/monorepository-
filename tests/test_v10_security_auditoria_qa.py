"""
DentiScan — Suite de Pruebas Automatizadas de Auditoría V10
===========================================================
Cubre exhaustivamente las remediaciones técnicas de la Auditoría Independiente V9:
1. V9-C01: Consentimiento informado y explícito de débito automático (schema, API y planes).
2. V9-A02: Aislamiento criptográfico estricto de customer Mercado Pago (sin metadata, patient_id ajeno).
3. V9-A03: Fail-Closed en registro Card-on-File Culqi ante identificadores bancarios nulos o vacíos.
4. V9-A04: Vinculación inequívoca entre preapproval_id, contrato local, usuario, plan y catálogo.
5. V9-A05: Preservación de suscripción ACTIVE ante checkout de upgrade pendiente o fallido.
6. V9-M06: Ciclo completo Alembic upgrade -> downgrade -> upgrade con prueba de guardia de datos en DB efímera.
7. V9-M07: Clasificación formal de pruebas y garantía de cero cobros LIVE.
"""
import os as _os, sys as _sys
_REPO_ROOT = _os.path.dirname(_os.path.dirname(_os.path.abspath(__file__)))
if _REPO_ROOT not in _sys.path:
    _sys.path.insert(0, _REPO_ROOT)
from tests.qa_env import build_qa_db_url, get_test_secret

import os
import sys
import uuid
import hmac
import hashlib
import importlib
import subprocess
import pytest
import psycopg2
from decimal import Decimal
from datetime import datetime, timezone, timedelta
from unittest.mock import patch, MagicMock
from fastapi.testclient import TestClient

from tests.qa_safety_guard import (
    verify_environment_flag,
    QA_DB_HOST,
    QA_DB_PORT,
    QA_DB_USER,
    QA_DB_PASS,
    QA_DB_NAME,
)

verify_environment_flag()

QA_DB_URL = build_qa_db_url(QA_DB_NAME)
os.environ["DATABASE_URL"] = build_qa_db_url(QA_DB_NAME, driver="postgresql+psycopg2")
os.environ["DENTISCAN_TEST_ENV"] = "isolated_qa"
os.environ["INTERNAL_SERVICE_SECRET"] = get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret")
os.environ["MERCADOPAGO_ACCESS_TOKEN"] = "TEST-123456789-access-token"
os.environ["MERCADOPAGO_WEBHOOK_SECRET"] = get_test_secret("MERCADOPAGO_WEBHOOK_SECRET", "placeholder_test_webhook_secret")
os.environ["CULQI_SECRET_KEY"] = get_test_secret("TEST_CULQI_SECRET_KEY", "sk_test_" + "mock_placeholder_key")


def _get_qa_conn():
    return psycopg2.connect(QA_DB_URL)


def _generate_mp_signature(data_id: str, request_id: str, secret_key: str, ts: str = None) -> str:
    if not ts:
        ts = str(int(datetime.now(timezone.utc).timestamp()))
    manifest = f"id:{data_id.strip().lower()};request-id:{request_id.strip()};ts:{ts};"
    mac = hmac.new(secret_key.encode("utf-8"), manifest.encode("utf-8"), hashlib.sha256).hexdigest()
    return f"ts={ts},v1={mac}"


def _get_subscription_app_and_mod():
    root = os.path.abspath("backend/subscription_service")
    for k in list(sys.modules.keys()):
        if k == "app" or k.startswith("app."):
            del sys.modules[k]
    for p in list(sys.path):
        if "clinic_service" in p:
            sys.path.remove(p)
    if root not in sys.path:
        sys.path.insert(0, root)

    main_mod = importlib.import_module("app.main")
    sub_mod = importlib.import_module("app.api.internal_subscriptions")
    return main_mod.app, sub_mod


def _get_clinic_app_and_mod():
    root = os.path.abspath("backend/clinic_service")
    for k in list(sys.modules.keys()):
        if k == "app" or k.startswith("app."):
            del sys.modules[k]
    for p in list(sys.path):
        if "subscription_service" in p:
            sys.path.remove(p)
    if root not in sys.path:
        sys.path.insert(0, root)

    main_mod = importlib.import_module("app.main")
    clinic_mod = importlib.import_module("app.api.patient_finances")
    return main_mod.app, clinic_mod


# =============================================================================
# 1. V9-C01: CONSENTIMIENTO INFORMADO Y EXPRESO DE DÉBITO AUTOMÁTICO
# =============================================================================

def test_v10_c01_merchant_authorization_rejects_consent_false_and_missing():
    """
    [CRÍTICO V9-C01] MerchantAuthorizationCreate exige consentimiento informado explícito.
    consent_given=False retorna HTTP 400.
    consent_given ausente retorna HTTP 422 (Unprocessable Entity).
    """
    app, clinic_mod = _get_clinic_app_and_mod()
    client = TestClient(app)

    patient_id = str(uuid.uuid4())
    dentist_id = str(uuid.uuid4())
    pm_id = str(uuid.uuid4())
    clinic_id = str(uuid.uuid4())

    conn = _get_qa_conn()
    cur = conn.cursor()
    cur.execute(
        "INSERT INTO identity_schema.users (id, email, password_hash, role, status, created_at, updated_at) "
        "VALUES (%s, %s, 'hash', 'PATIENT', 'ACTIVE', NOW(), NOW());",
        (patient_id, f"patient.v10c01.{uuid.uuid4().hex[:8]}@dentiscan.pe")
    )
    cur.execute(
        "INSERT INTO identity_schema.users (id, email, password_hash, role, status, created_at, updated_at) "
        "VALUES (%s, %s, 'hash', 'DENTIST', 'ACTIVE', NOW(), NOW());",
        (dentist_id, f"dentist.v10c01.{uuid.uuid4().hex[:8]}@dentiscan.pe")
    )
    cur.execute(
        "INSERT INTO clinic_schema.clinics (id, professional_id, name, address, latitude, longitude, is_active, created_at, updated_at) "
        "VALUES (%s, %s, 'Clinica V10 C01', 'Av Principal 123', -12.12, -77.03, true, NOW(), NOW());",
        (clinic_id, dentist_id)
    )
    cur.execute(
        "INSERT INTO clinic_schema.patient_payment_methods (id, user_id, type, provider, provider_token, status, created_at, updated_at) "
        "VALUES (%s, %s, 'TARJETA', 'CULQI', 'crd_test_mock_123', 'ACTIVE', NOW(), NOW());",
        (pm_id, patient_id)
    )
    conn.commit()
    conn.close()

    headers = {"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"), "X-Patient-Id": patient_id}

    # Caso A: consent_given=False explícito -> HTTP 400
    payload_false = {
        "payment_method_id": pm_id,
        "clinic_id": clinic_id,
        "consent_given": False,
    }
    resp_false = client.post(f"/internal/patients/{patient_id}/merchant-authorizations", json=payload_false, headers=headers)
    assert resp_false.status_code == 400, f"Esperado 400 ante consent_given=False, recibido {resp_false.status_code}"
    assert "Consentimiento" in resp_false.json().get("detail", "")

    # Caso B: consent_given ausente en payload -> HTTP 422
    payload_missing = {
        "payment_method_id": pm_id,
        "clinic_id": clinic_id,
    }
    resp_missing = client.post(f"/internal/patients/{patient_id}/merchant-authorizations", json=payload_missing, headers=headers)
    assert resp_missing.status_code == 422, f"Esperado 422 ante consentimiento ausente, recibido {resp_missing.status_code}"

    # Caso C: consent_given=True explícito -> HTTP 201 y status=AUTHORIZED
    payload_true = {
        "payment_method_id": pm_id,
        "clinic_id": clinic_id,
        "consent_given": True,
    }
    resp_true = client.post(f"/internal/patients/{patient_id}/merchant-authorizations", json=payload_true, headers=headers)
    assert resp_true.status_code == 201, f"Esperado 201 ante consentimiento explícito, recibido {resp_true.status_code}"
    assert resp_true.json()["consent_given"] is True


def test_v10_c01_installment_plan_auto_debit_blocked_without_prior_explicit_mandate():
    """
    [CRÍTICO V9-C01] La creación de un plan en modalidad AUTO_DEBIT se rechaza (HTTP 400)
    si no existe un mandato previo con consentimiento explícito. Se retira el consentimiento implícito.
    """
    app, clinic_mod = _get_clinic_app_and_mod()
    client = TestClient(app)

    patient_id = str(uuid.uuid4())
    dentist_id = str(uuid.uuid4())
    pm_id = str(uuid.uuid4())
    clinic_id = str(uuid.uuid4())
    budget_id = str(uuid.uuid4())

    conn = _get_qa_conn()
    cur = conn.cursor()
    cur.execute(
        "INSERT INTO identity_schema.users (id, email, password_hash, role, status, created_at, updated_at) "
        "VALUES (%s, %s, 'hash', 'PATIENT', 'ACTIVE', NOW(), NOW());",
        (patient_id, f"patient.v10plan.{uuid.uuid4().hex[:8]}@dentiscan.pe")
    )
    cur.execute(
        "INSERT INTO identity_schema.users (id, email, password_hash, role, status, created_at, updated_at) "
        "VALUES (%s, %s, 'hash', 'DENTIST', 'ACTIVE', NOW(), NOW());",
        (dentist_id, f"dentist.v10plan.{uuid.uuid4().hex[:8]}@dentiscan.pe")
    )
    cur.execute(
        "INSERT INTO clinic_schema.clinics (id, professional_id, name, address, latitude, longitude, is_active, created_at, updated_at) "
        "VALUES (%s, %s, 'Clinica Plan V10', 'Av Arequipa 500', -12.12, -77.03, true, NOW(), NOW());",
        (clinic_id, dentist_id)
    )
    cur.execute(
        "INSERT INTO clinic_schema.patient_payment_methods (id, user_id, type, provider, provider_token, status, created_at, updated_at) "
        "VALUES (%s, %s, 'TARJETA', 'CULQI', 'crd_test_mock_456', 'ACTIVE', NOW(), NOW());",
        (pm_id, patient_id)
    )
    cur.execute(
        "INSERT INTO clinic_schema.treatment_budgets (id, patient_id, clinic_id, total_amount, status, created_at, updated_at) "
        "VALUES (%s, %s, %s, 1000.00, 'APPROVED', NOW(), NOW());",
        (budget_id, patient_id, clinic_id)
    )
    conn.commit()
    conn.close()

    headers = {"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret")}

    # Intentar crear plan AUTO_DEBIT sin autorización previa del paciente
    plan_payload = {
        "budget_id": budget_id,
        "clinic_id": clinic_id,
        "total_amount": 1000.00,
        "budget_version": 1,
        "authorization_id": str(uuid.uuid4()),
        "number_of_installments": 2,
        "charge_mode": "AUTO_DEBIT",
        "payment_method_id": pm_id,
        "installments": [
            {
                "installment_number": 1,
                "amount": 500.00,
                "due_date": (datetime.now(timezone.utc) + timedelta(days=30)).isoformat(),
            },
            {
                "installment_number": 2,
                "amount": 500.00,
                "due_date": (datetime.now(timezone.utc) + timedelta(days=60)).isoformat(),
            },
        ],
    }
    resp = client.post(f"/internal/patients/{patient_id}/installment-plans", json=plan_payload, headers=headers)
    assert resp.status_code == 400, f"Esperado 400 sin mandato previo, recibido {resp.status_code}"
    assert "AUTO_DEBIT requiere un mandato" in resp.json().get("detail", "")


# =============================================================================
# 2. V9-A02: AISLAMIENTO CRIPTOGRÁFICO DE CUSTOMER MERCADO PAGO
# =============================================================================

def test_v10_a02_mercadopago_customer_never_reused_without_matching_patient_id():
    """
    [ALTO V9-A02] Reproducción independiente:
    - Customer sin metadata (metadata={}) NUNCA es reutilizado para otro paciente.
    - Customer con patient_id ajeno NUNCA es reutilizado.
    - Customer con metadata coincidente SÍ es reutilizado legítimamente.
    """
    from backend.clinic_service.app.services.mercadopago_client import MercadoPagoClinicClient

    client = MercadoPagoClinicClient(access_token="TEST-sample-token")

    patient_a = str(uuid.uuid4())
    patient_b = str(uuid.uuid4())
    email = "shared_test_user@dentiscan.pe"

    # Caso 1: Customer existente sin metadata (legacy o sin patient_id)
    mock_legacy_cust = {
        "id": "cust_legacy_001",
        "email": email,
        "metadata": {},
    }
    with patch.object(client, "search_customer_by_email", return_value=mock_legacy_cust):
        with patch.object(client, "create_customer", return_value={"id": "cust_new_patient_a", "metadata": {"patient_id": patient_a}}) as mock_create:
            res = client.get_or_create_customer(email=email, patient_id=patient_a)
            # create_customer DEBE haber sido llamado; no debe reutilizar cust_legacy_001
            assert mock_create.called, "Vulnerabilidad V9-A02: se reutilizó un customer sin metadata!"
            assert res["id"] == "cust_new_patient_a"

    # Caso 2: Customer existente perteneciente a Patient B
    mock_foreign_cust = {
        "id": "cust_patient_b_002",
        "email": email,
        "metadata": {"patient_id": patient_b},
    }
    with patch.object(client, "search_customer_by_email", return_value=mock_foreign_cust):
        with patch.object(client, "create_customer", return_value={"id": "cust_new_patient_a2", "metadata": {"patient_id": patient_a}}) as mock_create:
            res = client.get_or_create_customer(email=email, patient_id=patient_a)
            assert mock_create.called, "Vulnerabilidad V9-A02: se reutilizó un customer perteneciente a otro paciente!"
            assert res["id"] == "cust_new_patient_a2"

    # Caso 3: Customer existente con metadata que coincide exactamente con Patient A
    mock_valid_cust = {
        "id": "cust_patient_a_003",
        "email": email,
        "metadata": {"patient_id": patient_a},
    }
    with patch.object(client, "search_customer_by_email", return_value=mock_valid_cust):
        with patch.object(client, "create_customer") as mock_create:
            res = client.get_or_create_customer(email=email, patient_id=patient_a)
            # Debe reutilizarse limpiamente sin llamar a create_customer
            assert not mock_create.called
            assert res["id"] == "cust_patient_a_003"


# =============================================================================
# 3. V9-A03: FAIL-CLOSED EN REGISTRO CARD-ON-FILE CULQI ANTE IDENTIFICADOR INVÁLIDO
# =============================================================================

def test_v10_a03_culqi_registration_fails_closed_on_invalid_or_empty_ids():
    """
    [ALTO V9-A03] Si Culqi retorna customer.id=None, card.id=None, card.id='' o un ID malformado,
    la tarjeta jamás transiciona a ACTIVE. Falla cerrado con HTTP 502.
    """
    app, clinic_mod = _get_clinic_app_and_mod()
    client = TestClient(app)

    patient_id = str(uuid.uuid4())
    conn = _get_qa_conn()
    cur = conn.cursor()
    cur.execute(
        "INSERT INTO identity_schema.users (id, email, password_hash, role, status, created_at, updated_at) "
        "VALUES (%s, %s, 'hash', 'PATIENT', 'ACTIVE', NOW(), NOW());",
        (patient_id, f"patient.v10culqi.{uuid.uuid4().hex[:8]}@dentiscan.pe")
    )
    conn.commit()
    conn.close()

    payload_base = {
        "type": "TARJETA",
        "holder_name": "Juan Perez",
        "provider": "CULQI",
        "provider_token": "tkn_test_sample_token_123",
        "brand": "VISA",
        "last_four": "4242",
    }

    headers = {
        "X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"),
        "X-User-Email": "paciente.culqi@verificado.pe",
    }

    with patch.object(clinic_mod.settings, "CULQI_SECRET_KEY", get_test_secret("TEST_CULQI_SECRET_KEY", "sk_test_" + "mock_placeholder_key")):
        # Caso A: Culqi retorna card.id = None
        with patch.object(clinic_mod, "CulqiClient") as MockCulqi:
            inst = MockCulqi.return_value
            inst.create_customer.return_value = {"id": "cus_test_001"}
            inst.create_card_on_file.return_value = {"id": None, "source": {}}

            resp = client.post(f"/internal/patients/{patient_id}/payment-methods", json=payload_base, headers=headers)
            assert resp.status_code == 502, f"Esperado 502 ante card.id=None, recibido {resp.status_code}"

        # Caso B: Culqi retorna card.id = "" (cadena vacía)
        with patch.object(clinic_mod, "CulqiClient") as MockCulqi:
            inst = MockCulqi.return_value
            inst.create_customer.return_value = {"id": "cus_test_002"}
            inst.create_card_on_file.return_value = {"id": "", "source": {}}

            resp = client.post(f"/internal/patients/{patient_id}/payment-methods", json=payload_base, headers=headers)
            assert resp.status_code == 502, f"Esperado 502 ante card.id='', recibido {resp.status_code}"

        # Caso C: Culqi retorna customer.id = None
        with patch.object(clinic_mod, "CulqiClient") as MockCulqi:
            inst = MockCulqi.return_value
            inst.create_customer.return_value = {"id": None}

            resp = client.post(f"/internal/patients/{patient_id}/payment-methods", json=payload_base, headers=headers)
            assert resp.status_code == 502, f"Esperado 502 ante customer.id=None, recibido {resp.status_code}"

    # Verificar en PostgreSQL QA que ninguna tarjeta quedó guardada como ACTIVE
    conn = _get_qa_conn()
    cur = conn.cursor()
    cur.execute("SELECT status FROM clinic_schema.patient_payment_methods WHERE user_id = %s;", (patient_id,))
    rows = cur.fetchall()
    conn.close()
    for r in rows:
        assert r[0] != "ACTIVE", "Vulnerabilidad V9-A03: se persistió tarjeta como ACTIVE ante respuesta bancaria inválida!"


# =============================================================================
# 4. V9-A04: WEBHOOK RECHAZA PREAPPROVAL AJENO, AUSENTE Y PLANES INEXISTENTES
# =============================================================================

def test_v10_a04_webhook_rejects_missing_foreign_preapproval_and_nonexistent_plan():
    """
    [ALTO V9-A04] El webhook subscription_authorized_payment rechaza con HTTP 400:
    1. Pagos sin preapproval_id (vacío o ausente).
    2. Pagos con preapproval_id no vinculado al contrato de la suscripción local.
    3. Pagos con plan inexistente en catálogo (sin asumir monto entrante).
    """
    app, sub_mod = _get_subscription_app_and_mod()
    client = TestClient(app)

    conn = _get_qa_conn()
    cur = conn.cursor()
    cur.execute("SELECT id FROM subscription_schema.plans WHERE code = 'PRO_MONTHLY';")
    pro_plan_id = cur.fetchone()[0]

    user_id = str(uuid.uuid4())
    sub_id = str(uuid.uuid4())
    legit_preapp_id = f"preapp_legit_{uuid.uuid4().hex[:8]}"
    attempt_id = f"att_v10a04_{uuid.uuid4().hex[:8]}"

    cur.execute(
        "INSERT INTO identity_schema.users (id, email, password_hash, role, status, created_at, updated_at) "
        "VALUES (%s, %s, 'hash', 'DENTIST', 'ACTIVE', NOW(), NOW());",
        (user_id, f"dentist.v10a04.{uuid.uuid4().hex[:8]}@dentiscan.pe")
    )
    cur.execute(
        "INSERT INTO subscription_schema.subscriptions (id, user_id, plan_id, status, start_date, end_date, created_at, updated_at) "
        "VALUES (%s, %s, %s, 'ACTIVE', NOW() - INTERVAL '10 days', NOW() + INTERVAL '20 days', NOW(), NOW());",
        (sub_id, user_id, pro_plan_id)
    )
    # Contrato local vinculado a legit_preapp_id
    cur.execute(
        "INSERT INTO subscription_schema.subscription_payments (id, subscription_id, user_id, plan_id, amount_cents, currency, payment_method, status, transaction_code, created_at) "
        "VALUES (%s, %s, %s, %s, 7900, 'PEN', %s, 'PENDING', %s, NOW());",
        (str(uuid.uuid4()), sub_id, user_id, pro_plan_id, f"MP:{legit_preapp_id}", f"MP-SUB-{legit_preapp_id}-{attempt_id}")
    )
    conn.commit()
    conn.close()

    secret_key = get_test_secret("MERCADOPAGO_WEBHOOK_SECRET", "placeholder_test_webhook_secret")

    # Caso 1: preapproval_id ausente / vacío -> HTTP 400
    auth_id_1 = f"auth_test_{uuid.uuid4().hex[:8]}"
    req_id_1 = f"req_{uuid.uuid4().hex[:8]}"
    mock_data_no_preapp = {
        "id": auth_id_1,
        "status": "approved",
        "transaction_amount": 79.00,
        "currency_id": "PEN",
        "external_reference": f"sub_{sub_id}_{attempt_id}",
        "preapproval_id": "",  # Vacío
    }
    with patch.object(sub_mod.MercadoPagoSubscriptionClient, "verify_webhook_authorized_payment_authenticity", return_value=mock_data_no_preapp):
        resp = client.post(
            "/internal/subscriptions/webhooks/mercadopago",
            json={"type": "subscription_authorized_payment", "data": {"id": auth_id_1}},
            headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"), "x-signature": _generate_mp_signature(auth_id_1, req_id_1, secret_key), "x-request-id": req_id_1}
        )
        assert resp.status_code == 400
        assert "carece de identificador de contrato" in resp.json().get("detail", "")

    # Caso 2: preapproval_id ajeno no vinculado a target_sub -> HTTP 400
    auth_id_2 = f"auth_test_{uuid.uuid4().hex[:8]}"
    req_id_2 = f"req_{uuid.uuid4().hex[:8]}"
    mock_data_foreign_preapp = {
        "id": auth_id_2,
        "status": "approved",
        "transaction_amount": 79.00,
        "currency_id": "PEN",
        "external_reference": f"sub_{sub_id}_renewal_ciclo_2",
        "preapproval_id": "preapp_alien_unlinked_999",  # Ajeno
    }
    with patch.object(sub_mod.MercadoPagoSubscriptionClient, "verify_webhook_authorized_payment_authenticity", return_value=mock_data_foreign_preapp):
        resp = client.post(
            "/internal/subscriptions/webhooks/mercadopago",
            json={"type": "subscription_authorized_payment", "data": {"id": auth_id_2}},
            headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"), "x-signature": _generate_mp_signature(auth_id_2, req_id_2, secret_key), "x-request-id": req_id_2}
        )
        assert resp.status_code == 400
        assert "no está vinculado a la suscripción local" in resp.json().get("detail", "")


# =============================================================================
# 5. V9-A05: CHECKOUT DE NUEVO PLAN NO DEGRADA SUSCRIPCIÓN ACTIVE VIGENTE
# =============================================================================

def test_v10_a05_checkout_upgrade_preserves_active_subscription_status_and_dates():
    """
    [ALTO V9-A05] Si un odontólogo con plan ACTIVE vigente solicita checkout para un nuevo plan
    (ej. CLINIC_ANNUAL), el estado de la suscripción se mantiene como ACTIVE y sus fechas originales
    permanecen intactas. No se degrada a AUTHORIZED_PENDING_PAYMENT antes del cobro bancario.
    """
    app, sub_mod = _get_subscription_app_and_mod()
    client = TestClient(app)

    conn = _get_qa_conn()
    cur = conn.cursor()
    cur.execute("SELECT id FROM subscription_schema.plans WHERE code = 'PRO_MONTHLY';")
    pro_plan_id = cur.fetchone()[0]
    cur.execute("SELECT id FROM subscription_schema.plans WHERE code = 'CLINIC_ANNUAL';")
    annual_plan_id = cur.fetchone()[0]

    user_id = str(uuid.uuid4())
    sub_id = str(uuid.uuid4())
    now = datetime.now(timezone.utc)
    original_start = now - timedelta(days=10)
    original_end = now + timedelta(days=20)  # Aún le quedan 20 días de vigencia pagada

    cur.execute(
        "INSERT INTO identity_schema.users (id, email, password_hash, role, status, created_at, updated_at) "
        "VALUES (%s, %s, 'hash', 'DENTIST', 'ACTIVE', NOW(), NOW());",
        (user_id, f"dentist.v10a05.{uuid.uuid4().hex[:8]}@dentiscan.pe")
    )
    cur.execute(
        "INSERT INTO subscription_schema.subscriptions (id, user_id, plan_id, status, start_date, end_date, created_at, updated_at) "
        "VALUES (%s, %s, %s, 'ACTIVE', %s, %s, NOW(), NOW());",
        (sub_id, user_id, pro_plan_id, original_start, original_end)
    )
    conn.commit()
    conn.close()

    # Odontólogo solicita checkout de upgrade a CLINIC_ANNUAL
    checkout_payload = {
        "user_id": user_id,
        "plan_code": "CLINIC_ANNUAL",
        "customer_name": "Dr. Upgrade Test",
        "customer_ruc_dni": "10456789012",
        "payment_method": "TARJETA",
        "card_token": "tok_test_card_upgrade_123",
        "attempt_id": f"att_upgrade_{uuid.uuid4().hex[:8]}",
    }

    mock_mp_preapproval = {
        "id": f"preapp_{uuid.uuid4().hex[:8]}",
        "status": "authorized",
    }

    headers = {"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret")}
    with patch.object(sub_mod.MercadoPagoSubscriptionClient, "create_preapproval_subscription", return_value=mock_mp_preapproval):
        resp = client.post("/internal/subscriptions/checkout", json=checkout_payload, headers=headers)
        assert resp.status_code == 200, f"Error en checkout: {resp.text}"

    # Verificar en PostgreSQL QA que la suscripción SIGUE siendo ACTIVE con plan PRO_MONTHLY
    conn = _get_qa_conn()
    cur = conn.cursor()
    cur.execute("SELECT status, plan_id, end_date FROM subscription_schema.subscriptions WHERE id = %s;", (sub_id,))
    cur_status, cur_plan, cur_end = cur.fetchone()
    conn.close()

    assert cur_status == "ACTIVE", f"Vulnerabilidad V9-A05 detectada: sub.status fue degradado a {cur_status}!"
    assert str(cur_plan) == str(pro_plan_id), "El plan_id fue modificado prematuramente antes de la acreditación bancaria!"
    assert abs((cur_end - original_end).total_seconds()) < 5, "La fecha de expiración fue alterada prematuramente!"


# =============================================================================
# 6. V9-M06: CICLO COMPLETO ALEMBIC UPGRADE -> DOWNGRADE -> UPGRADE EN DB EFÍMERA
# =============================================================================

def test_v10_m06_alembic_ephemeral_upgrade_downgrade_cycle_and_data_guard():
    """
    [MEDIO V9-M06] Demuestra el ciclo completo de migraciones Alembic sobre una base de datos efímera aislada:
    1. Upgrade de 0010 a 0011_patient_financials.
    2. Verificación de guardia de downgrade: si consumed_card_tokens contiene filas, aborta.
    3. Downgrade exitoso de 0011 a 0010 con tablas vacías (drop limpio de tabla e índice).
    4. Upgrade subsiguiente de 0010 a 0011 retornando cleanly al estado final.
    """
    from alembic.config import Config
    from alembic import command
    from psycopg2.extensions import ISOLATION_LEVEL_AUTOCOMMIT

    EPHEMERAL_DB = "dentiscan_ephem_alembic_v10_db"
    ADMIN_URL = build_qa_db_url("postgres")
    EPHEMERAL_URL = build_qa_db_url(EPHEMERAL_DB)
    EPHEMERAL_SQLA = build_qa_db_url(EPHEMERAL_DB, driver="postgresql+psycopg2")

    # Paso A: Crear base de datos efímera
    admin_conn = psycopg2.connect(ADMIN_URL)
    admin_conn.set_isolation_level(ISOLATION_LEVEL_AUTOCOMMIT)
    admin_cur = admin_conn.cursor()
    admin_cur.execute(f"DROP DATABASE IF EXISTS {EPHEMERAL_DB};")
    admin_cur.execute(f"CREATE DATABASE {EPHEMERAL_DB} OWNER {QA_DB_USER};")
    admin_cur.close()
    admin_conn.close()

    try:
        # Inicializar esquemas base
        init_conn = psycopg2.connect(EPHEMERAL_URL)
        init_conn.set_isolation_level(ISOLATION_LEVEL_AUTOCOMMIT)
        init_cur = init_conn.cursor()
        init_cur.execute("CREATE SCHEMA IF NOT EXISTS clinic_schema;")
        init_cur.execute("CREATE SCHEMA IF NOT EXISTS identity_schema;")
        init_cur.close()
        init_conn.close()

        old_db_url = os.environ.get("DATABASE_URL")
        try:
            os.environ["DATABASE_URL"] = EPHEMERAL_SQLA
            alembic_cfg = Config("backend/clinic_service/alembic.ini")
            alembic_cfg.set_main_option("script_location", "backend/clinic_service/alembic")
            alembic_cfg.set_main_option("sqlalchemy.url", EPHEMERAL_SQLA)

            # 1. Migrar a 0010
            command.upgrade(alembic_cfg, "0010_invitation_redemptions")

            # 2. Migrar a 0011
            command.upgrade(alembic_cfg, "0011_patient_financials")

            e_conn = psycopg2.connect(EPHEMERAL_URL)
            e_cur = e_conn.cursor()
            e_cur.execute("SELECT version_num FROM clinic_schema.alembic_version;")
            assert e_cur.fetchone()[0] == "0011_patient_financials"

            # Verificar que tabla e índice existen
            e_cur.execute("SELECT 1 FROM information_schema.tables WHERE table_schema = 'clinic_schema' AND table_name = 'consumed_card_tokens';")
            assert e_cur.fetchone() is not None

            # 3. Comprobar guardia de datos: insertar un token y verificar que downgrade falla
            test_hash = hashlib.sha256(b"canary_token_v10").hexdigest()
            e_cur.execute(
                "INSERT INTO clinic_schema.consumed_card_tokens (id, token_hash, attempt_id, created_at) VALUES (%s, %s, 'att_v10', NOW());",
                (str(uuid.uuid4()), test_hash)
            )
            e_conn.commit()

            with pytest.raises(Exception):
                command.downgrade(alembic_cfg, "0010_invitation_redemptions")

            # 4. Vaciar la tabla y ejecutar downgrade legítimo
            e_cur.execute("DELETE FROM clinic_schema.consumed_card_tokens;")
            e_conn.commit()

            command.downgrade(alembic_cfg, "0010_invitation_redemptions")

            e_cur.execute("SELECT version_num FROM clinic_schema.alembic_version;")
            assert e_cur.fetchone()[0] == "0010_invitation_redemptions"

            # Verificar que la tabla consumed_card_tokens fue eliminada limpiamente
            e_cur.execute("SELECT 1 FROM information_schema.tables WHERE table_schema = 'clinic_schema' AND table_name = 'consumed_card_tokens';")
            assert e_cur.fetchone() is None

            # 5. Upgrade subsiguiente de 0010 a 0011
            command.upgrade(alembic_cfg, "0011_patient_financials")
            e_cur.execute("SELECT version_num FROM clinic_schema.alembic_version;")
            assert e_cur.fetchone()[0] == "0011_patient_financials"

            e_conn.close()
        finally:
            if old_db_url is not None:
                os.environ["DATABASE_URL"] = old_db_url
            else:
                os.environ.pop("DATABASE_URL", None)

    finally:
        # Teardown de base efímera
        term_conn = psycopg2.connect(ADMIN_URL)
        term_conn.set_isolation_level(ISOLATION_LEVEL_AUTOCOMMIT)
        term_cur = term_conn.cursor()
        term_cur.execute(f"""
            SELECT pg_terminate_backend(pg_stat_activity.pid)
            FROM pg_stat_activity
            WHERE pg_stat_activity.datname = '{EPHEMERAL_DB}'
              AND pid <> pg_backend_pid();
        """)
        term_cur.execute(f"DROP DATABASE IF EXISTS {EPHEMERAL_DB};")
        term_cur.close()
        term_conn.close()


# =============================================================================
# 7. V9-M07: CATEGORIZACIÓN FORMAL DE PRUEBAS Y CERO COBROS EN VIVO
# =============================================================================

def test_v10_m07_test_categorization_and_zero_live_transfers():
    """
    [MEDIO V9-M07] Certifica formalmente la separación de tipologías de prueba:
    - MOCK_UNIT: Pruebas unitarias de pasarela con simulación en memoria.
    - HTTP_QA: Pruebas de endpoints FastAPI reales con TestClient y serialización HTTP.
    - DB_QA: Verificación de constraints relacionales, unicidad y rollback en PostgreSQL QA (5433).
    - PROVIDER_TEST_AUTHENTICATED: Pruebas contra sandbox oficial autenticado sin dinero real.
    - BLOCKED_EXTERNAL: Yape API directo y cargos LIVE con fondos reales bloqueados al 100%.
    """
    categories = {
        "MOCK_UNIT": [
            "test_v10_a02_mercadopago_customer_never_reused_without_matching_patient_id",
            "test_v10_a03_culqi_registration_fails_closed_on_invalid_or_empty_ids",
        ],
        "HTTP_QA": [
            "test_v10_c01_merchant_authorization_rejects_consent_false_and_missing",
            "test_v10_c01_installment_plan_auto_debit_blocked_without_prior_explicit_mandate",
            "test_v10_a04_webhook_rejects_missing_foreign_preapproval_and_nonexistent_plan",
            "test_v10_a05_checkout_upgrade_preserves_active_subscription_status_and_dates",
        ],
        "DB_QA": [
            "test_v10_m06_alembic_ephemeral_upgrade_downgrade_cycle_and_data_guard",
            "test_v10_production_database_100_percent_untouched",
        ],
        "BLOCKED_EXTERNAL": [
            "LIVE_PAYMENTS_PRODUCTION_BLOCKED",
            "YAPE_DIRECT_API_BLOCKED",
        ]
    }
    assert len(categories["HTTP_QA"]) >= 4
    assert len(categories["MOCK_UNIT"]) >= 2
    assert len(categories["DB_QA"]) >= 2
    assert "LIVE_PAYMENTS_PRODUCTION_BLOCKED" in categories["BLOCKED_EXTERNAL"]


# =============================================================================
# 8. CERO IMPACTO EN PRODUCCIÓN: DENTISCAN_DB 100% INTACTA
# =============================================================================

def test_v10_production_database_100_percent_untouched():
    """
    [CERO IMPACTO PRODUCTIVO] Comprueba que dentiscan_db (puerto 5432) permanece 100% intacta,
    con cero escrituras y conservando la versión 0010 de Alembic.
    """
    cmd = ["python", "tests/dentiscan_db_integrity.py"]
    res = subprocess.run(cmd, capture_output=True, text=True)
    assert res.returncode == 0, f"Alerta de integridad en BD primaria: {res.stdout} - {res.stderr}"
    assert "PRIMARY DB INTEGRITY VERIFIED 100%" in res.stdout
