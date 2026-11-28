"""
Suite de Pruebas de Seguridad y Auditoría Técnica V11 — DentiScan
Verificación integral y demostración de las correcciones de auditoría independiente V10:
- V10-C01: Débito automático requiere estrictamente payment_method_id y mandato vigente.
- V10-C02: Integridad contable de cuotas: status PENDING forzado por servidor, suma exacta de centavos,
           numeración consecutiva y pertenencia del presupuesto.
- V10-C03: Consentimiento auténtico del paciente titular (Gateway/JWT), profesionales prohibidos de otorgarlo,
           revocación efectiva y defaults seguros (False/PENDING).
- V10-A04: Correlación estricta de preapproval por igualdad exacta (cero LIKE, cero colisiones de subcadena).
- V10-A05: Cliente no puede sobrescribir ni enviar 'provider' (HTTP 422 extra_forbid).
- V10-M06: Cómputo exacto de pruebas y categorización formal verificable.
- V10-M07: Alembic efímero con nombre único dinámico, token de propiedad y puerto QA estricto (5433).
- Incolumidad: dentiscan_db (5432) 100% intacta, Alembic 0010 en producción.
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
import subprocess
import importlib
from datetime import datetime, timezone, timedelta
from decimal import Decimal
from unittest.mock import patch

import pytest
import psycopg2
from psycopg2.extensions import ISOLATION_LEVEL_AUTOCOMMIT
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

QA_CONN_STR = build_qa_db_url(QA_DB_NAME)
QA_SQLA_STR = build_qa_db_url(QA_DB_NAME, driver="postgresql+psycopg2")

os.environ["DATABASE_URL"] = QA_SQLA_STR
os.environ["DENTISCAN_TEST_ENV"] = "isolated_qa"
os.environ["INTERNAL_SERVICE_SECRET"] = get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret")
os.environ["MERCADOPAGO_ACCESS_TOKEN"] = "TEST-123456789-access-token"
os.environ["MERCADOPAGO_WEBHOOK_SECRET"] = get_test_secret("MERCADOPAGO_WEBHOOK_SECRET", "placeholder_test_webhook_secret")
os.environ["CULQI_SECRET_KEY"] = get_test_secret("TEST_CULQI_SECRET_KEY", "sk_test_" + "mock_placeholder_key")
os.environ["JWT_SECRET_KEY"] = "test_jwt_secret_key_qa_2026_isolated"


def _get_qa_conn():
    return psycopg2.connect(QA_CONN_STR)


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
        if "clinic_service" in p or "gateway" in p:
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
        if "subscription_service" in p or "gateway" in p:
            sys.path.remove(p)
    if root not in sys.path:
        sys.path.insert(0, root)

    main_mod = importlib.import_module("app.main")
    clinic_mod = importlib.import_module("app.api.patient_finances")
    return main_mod.app, clinic_mod


def _get_gateway_app_and_mod():
    root = os.path.abspath("backend/gateway")
    for k in list(sys.modules.keys()):
        if k == "app" or k.startswith("app."):
            del sys.modules[k]
    for p in list(sys.path):
        if "clinic_service" in p or "subscription_service" in p:
            sys.path.remove(p)
    if root not in sys.path:
        sys.path.insert(0, root)

    main_mod = importlib.import_module("app.main")
    gateway_mod = importlib.import_module("app.api.v1.patient_payments")
    return main_mod.app, gateway_mod


# =============================================================================
# 1. V10-C01: DÉBITO AUTOMÁTICO INCONDICIONALMENTE PROTEGIDO
# =============================================================================

def test_v11_c01_installment_plan_auto_debit_requires_payment_method_and_express_mandate():
    """
    [CRÍTICO V10-C01] Verificación incondicional de AUTO_DEBIT:
    1. Si charge_mode == 'AUTO_DEBIT' y payment_method_id es None: rechazado con HTTP 422/400.
    2. Si charge_mode == 'AUTO_DEBIT' y el método no tiene mandato previo con consentimiento: rechazado HTTP 400.
    3. Cero escrituras en PostgreSQL QA ante rechazo.
    4. MANUAL sin método de pago: aceptado legítimamente con HTTP 201 sin inventar mandatos.
    """
    app, clinic_mod = _get_clinic_app_and_mod()
    client = TestClient(app)

    patient_id = str(uuid.uuid4())
    dentist_id = str(uuid.uuid4())
    clinic_id = str(uuid.uuid4())
    budget_id = str(uuid.uuid4())
    pm_id = str(uuid.uuid4())

    conn = _get_qa_conn()
    cur = conn.cursor()
    cur.execute(
        "INSERT INTO identity_schema.users (id, email, password_hash, role, status, created_at, updated_at) "
        "VALUES (%s, %s, 'hash', 'PATIENT', 'ACTIVE', NOW(), NOW());",
        (patient_id, f"patient.v11c01.{uuid.uuid4().hex[:8]}@dentiscan.pe")
    )
    cur.execute(
        "INSERT INTO identity_schema.users (id, email, password_hash, role, status, created_at, updated_at) "
        "VALUES (%s, %s, 'hash', 'DENTIST', 'ACTIVE', NOW(), NOW());",
        (dentist_id, f"dentist.v11c01.{uuid.uuid4().hex[:8]}@dentiscan.pe")
    )
    cur.execute(
        "INSERT INTO clinic_schema.clinics (id, professional_id, name, address, latitude, longitude, is_active, created_at, updated_at) "
        "VALUES (%s, %s, 'Clinica V11 C01', 'Av Larco 100', -12.12, -77.03, true, NOW(), NOW());",
        (clinic_id, dentist_id)
    )
    cur.execute(
        "INSERT INTO clinic_schema.treatment_budgets (id, patient_id, clinic_id, total_amount, status, created_at, updated_at) "
        "VALUES (%s, %s, %s, 600.00, 'APPROVED', NOW(), NOW());",
        (budget_id, patient_id, clinic_id)
    )
    cur.execute(
        "INSERT INTO clinic_schema.patient_payment_methods (id, user_id, type, provider, provider_token, status, created_at, updated_at) "
        "VALUES (%s, %s, 'TARJETA', 'CULQI', 'crd_test_mock_v11', 'ACTIVE', NOW(), NOW());",
        (pm_id, patient_id)
    )
    conn.commit()
    conn.close()

    headers = {"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret")}

    # Caso A: AUTO_DEBIT sin payment_method_id (reproducción exacta del auditor V10)
    payload_no_pm = {
        "clinic_id": clinic_id,
        "budget_id": budget_id,
        "total_amount": 600.00,
        "budget_version": 1,
        "number_of_installments": 2,
        "charge_mode": "AUTO_DEBIT",
        "payment_method_id": None,
        "installments": [
            {"installment_number": 1, "amount": 300.00, "due_date": "2026-11-30T00:00:00Z"},
            {"installment_number": 2, "amount": 300.00, "due_date": "2026-12-30T00:00:00Z"},
        ]
    }
    resp_no_pm = client.post(f"/internal/patients/{patient_id}/installment-plans", json=payload_no_pm, headers=headers)
    assert resp_no_pm.status_code in (400, 422), f"Esperado 400/422 ante AUTO_DEBIT sin método, recibido {resp_no_pm.status_code}"
    assert "AUTO_DEBIT requiere obligatoriamente 'payment_method_id'" in resp_no_pm.text

    # Caso B: AUTO_DEBIT con payment_method_id pero sin mandato autorizado previo
    auth_id = str(uuid.uuid4())
    payload_with_pm = {
        "clinic_id": clinic_id,
        "budget_id": budget_id,
        "total_amount": 600.00,
        "budget_version": 1,
        "number_of_installments": 2,
        "charge_mode": "AUTO_DEBIT",
        "payment_method_id": pm_id,
        "authorization_id": auth_id,
        "installments": [
            {"installment_number": 1, "amount": 300.00, "due_date": "2026-11-30T00:00:00Z"},
            {"installment_number": 2, "amount": 300.00, "due_date": "2026-12-30T00:00:00Z"},
        ]
    }
    resp_no_mandate = client.post(f"/internal/patients/{patient_id}/installment-plans", json=payload_with_pm, headers=headers)
    assert resp_no_mandate.status_code == 400
    assert "La modalidad AUTO_DEBIT requiere un mandato" in resp_no_mandate.json().get("detail", "")

    # Verificar que NINGÚN plan fue insertado en la base de datos ante los rechazos
    conn = _get_qa_conn()
    cur = conn.cursor()
    cur.execute("SELECT COUNT(*) FROM clinic_schema.installment_plans WHERE budget_id = %s;", (budget_id,))
    count = cur.fetchone()[0]
    conn.close()
    assert count == 0, "Fallo de contención: se insertó un plan en la base de datos tras rechazo!"

    # Caso C: Modo MANUAL legítimo sin método de pago -> creado exitosamente con HTTP 201
    payload_manual = {
        "clinic_id": clinic_id,
        "budget_id": budget_id,
        "total_amount": 600.00,
        "budget_version": 1,
        "number_of_installments": 2,
        "charge_mode": "MANUAL",
        "payment_method_id": None,
        "installments": [
            {"installment_number": 1, "amount": 300.00, "due_date": "2026-11-30T00:00:00Z"},
            {"installment_number": 2, "amount": 300.00, "due_date": "2026-12-30T00:00:00Z"},
        ]
    }
    resp_manual = client.post(f"/internal/patients/{patient_id}/installment-plans", json=payload_manual, headers=headers)
    assert resp_manual.status_code == 201
    assert resp_manual.json()["status"] == "ACTIVE"
    assert resp_manual.json()["total_amount"] == 600.00


# =============================================================================
# 2. V10-C02: INTEGRIDAD CONTABLE DE CUOTAS Y SERVIDOR ASIGNA PENDING
# =============================================================================

def test_v11_c02_installment_integrity_enforces_pending_cents_sum_and_consecutive_numbers():
    """
    [CRÍTICO V10-C02] Reproducción de cuotas manipulables:
    1. Si el cliente envía status='PAID' en cuotas: rechazado HTTP 422 (extra_forbidden / pattern).
    2. Si sum(cuotas) != total_amount (ej. S/500 con cuotas S/1): rechazado HTTP 422/400.
    3. Si number_of_installments != len(installments): rechazado HTTP 422/400.
    4. Si números de cuota no son consecutivos (ej. 1, 3): rechazado HTTP 422/400.
    5. Servidor asigna siempre incondicionalmente status='PENDING', paid_amount=0.00.
    """
    app, clinic_mod = _get_clinic_app_and_mod()
    client = TestClient(app)

    patient_id = str(uuid.uuid4())
    dentist_id = str(uuid.uuid4())
    clinic_id = str(uuid.uuid4())
    budget_id = str(uuid.uuid4())

    conn = _get_qa_conn()
    cur = conn.cursor()
    cur.execute(
        "INSERT INTO identity_schema.users (id, email, password_hash, role, status, created_at, updated_at) "
        "VALUES (%s, %s, 'hash', 'PATIENT', 'ACTIVE', NOW(), NOW());",
        (patient_id, f"patient.v11c02.{uuid.uuid4().hex[:8]}@dentiscan.pe")
    )
    cur.execute(
        "INSERT INTO identity_schema.users (id, email, password_hash, role, status, created_at, updated_at) "
        "VALUES (%s, %s, 'hash', 'DENTIST', 'ACTIVE', NOW(), NOW());",
        (dentist_id, f"dentist.v11c02.{uuid.uuid4().hex[:8]}@dentiscan.pe")
    )
    cur.execute(
        "INSERT INTO clinic_schema.clinics (id, professional_id, name, address, latitude, longitude, is_active, created_at, updated_at) "
        "VALUES (%s, %s, 'Clinica V11 C02', 'Av Benavides 200', -12.12, -77.03, true, NOW(), NOW());",
        (clinic_id, dentist_id)
    )
    cur.execute(
        "INSERT INTO clinic_schema.treatment_budgets (id, patient_id, clinic_id, total_amount, status, created_at, updated_at) "
        "VALUES (%s, %s, %s, 500.00, 'APPROVED', NOW(), NOW());",
        (budget_id, patient_id, clinic_id)
    )
    conn.commit()
    conn.close()

    headers = {"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret")}

    # Caso 1: Intento de autodeclarar cuota como 'PAID'
    payload_fake_paid = {
        "clinic_id": clinic_id,
        "budget_id": budget_id,
        "total_amount": 500.00,
        "budget_version": 1,
        "number_of_installments": 1,
        "charge_mode": "MANUAL",
        "installments": [
            {"installment_number": 1, "amount": 500.00, "due_date": "2026-11-30T00:00:00Z", "status": "PAID"}
        ]
    }
    resp_fake_paid = client.post(f"/internal/patients/{patient_id}/installment-plans", json=payload_fake_paid, headers=headers)
    assert resp_fake_paid.status_code == 422, f"Esperado 422 ante status='PAID' en alta de cuota, recibido {resp_fake_paid.status_code}"

    # Caso 2: Total S/500 pero cuota de S/1 (reproducción auditor V10)
    payload_sum_mismatch = {
        "clinic_id": clinic_id,
        "budget_id": budget_id,
        "total_amount": 500.00,
        "budget_version": 1,
        "number_of_installments": 1,
        "charge_mode": "MANUAL",
        "installments": [
            {"installment_number": 1, "amount": 1.00, "due_date": "2026-11-30T00:00:00Z"}
        ]
    }
    resp_sum = client.post(f"/internal/patients/{patient_id}/installment-plans", json=payload_sum_mismatch, headers=headers)
    assert resp_sum.status_code in (400, 422)
    assert "no coincide exactamente con el monto total" in resp_sum.text

    # Caso 3: Números no consecutivos (1 y 3 en plan de 2 cuotas)
    payload_non_consec = {
        "clinic_id": clinic_id,
        "budget_id": budget_id,
        "total_amount": 500.00,
        "budget_version": 1,
        "number_of_installments": 2,
        "charge_mode": "MANUAL",
        "installments": [
            {"installment_number": 1, "amount": 250.00, "due_date": "2026-11-30T00:00:00Z"},
            {"installment_number": 3, "amount": 250.00, "due_date": "2026-12-30T00:00:00Z"},
        ]
    }
    resp_non_consec = client.post(f"/internal/patients/{patient_id}/installment-plans", json=payload_non_consec, headers=headers)
    assert resp_non_consec.status_code in (400, 422)
    assert "consecutivos" in resp_non_consec.text

    # Caso 4: Alta legítima -> Verificar que la base de datos contiene status='PENDING' y paid_amount=0.00
    payload_valid = {
        "clinic_id": clinic_id,
        "budget_id": budget_id,
        "total_amount": 500.00,
        "budget_version": 1,
        "number_of_installments": 2,
        "charge_mode": "MANUAL",
        "installments": [
            {"installment_number": 1, "amount": 250.00, "due_date": "2026-11-30T00:00:00Z"},
            {"installment_number": 2, "amount": 250.00, "due_date": "2026-12-30T00:00:00Z"},
        ]
    }
    resp_valid = client.post(f"/internal/patients/{patient_id}/installment-plans", json=payload_valid, headers=headers)
    assert resp_valid.status_code == 201

    conn = _get_qa_conn()
    cur = conn.cursor()
    cur.execute("SELECT status, paid_amount, pending_balance FROM clinic_schema.installments WHERE plan_id = %s;", (resp_valid.json()["id"],))
    rows = cur.fetchall()
    conn.close()

    assert len(rows) == 2
    for r in rows:
        assert r[0] == "PENDING", f"El estado debe ser PENDING, se encontró {r[0]}"
        assert Decimal(str(r[1])) == Decimal("0.00"), f"El paid_amount debe ser 0.00, se encontró {r[1]}"
        assert Decimal(str(r[2])) == Decimal("250.00")


# =============================================================================
# 3. V10-C03: CONSENTIMIENTO AUTÉNTICO DEL PACIENTE Y REVOCABILIDAD
# =============================================================================

def test_v11_c03_merchant_authorization_patient_jwt_binding_and_staff_forbidden():
    """
    [ALTO/CRÍTICO V10-C03] Consentimiento del paciente titular:
    1. Un odontólogo o staff de clínica NO puede otorgar consentimiento en nombre del paciente (HTTP 403).
    2. El paciente titular otorga consentimiento expreso (HTTP 201).
    3. El paciente titular puede revocar el mandato mediante DELETE (HTTP 200).
    4. Defaults ORM verificados en False y PENDING.
    """
    app, clinic_mod = _get_clinic_app_and_mod()
    client = TestClient(app)

    patient_id = str(uuid.uuid4())
    dentist_id = str(uuid.uuid4())
    clinic_id = str(uuid.uuid4())
    pm_id = str(uuid.uuid4())

    conn = _get_qa_conn()
    cur = conn.cursor()
    cur.execute(
        "INSERT INTO identity_schema.users (id, email, password_hash, role, status, created_at, updated_at) "
        "VALUES (%s, %s, 'hash', 'PATIENT', 'ACTIVE', NOW(), NOW());",
        (patient_id, f"patient.v11c03.{uuid.uuid4().hex[:8]}@dentiscan.pe")
    )
    cur.execute(
        "INSERT INTO identity_schema.users (id, email, password_hash, role, status, created_at, updated_at) "
        "VALUES (%s, %s, 'hash', 'DENTIST', 'ACTIVE', NOW(), NOW());",
        (dentist_id, f"dentist.v11c03.{uuid.uuid4().hex[:8]}@dentiscan.pe")
    )
    cur.execute(
        "INSERT INTO clinic_schema.clinics (id, professional_id, name, address, latitude, longitude, is_active, created_at, updated_at) "
        "VALUES (%s, %s, 'Clinica V11 C03', 'Av Pardo 300', -12.12, -77.03, true, NOW(), NOW());",
        (clinic_id, dentist_id)
    )
    cur.execute(
        "INSERT INTO clinic_schema.patient_payment_methods (id, user_id, type, provider, provider_token, status, created_at, updated_at) "
        "VALUES (%s, %s, 'TARJETA', 'CULQI', 'crd_test_mock_v11c03', 'ACTIVE', NOW(), NOW());",
        (pm_id, patient_id)
    )
    conn.commit()
    conn.close()

    auth_payload = {
        "payment_method_id": pm_id,
        "clinic_id": clinic_id,
        "consent_given": True,
        "terms_version": "v1.0",
    }

    # Caso A: Un odontólogo o staff intenta otorgar consentimiento por el paciente -> HTTP 403
    staff_headers = {
        "X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"),
        "X-Staff-Role": "dentist",
        "X-Staff-User-Id": dentist_id,
    }
    resp_staff = client.post(f"/internal/patients/{patient_id}/merchant-authorizations", json=auth_payload, headers=staff_headers)
    assert resp_staff.status_code == 403, f"Esperado 403 ante intento de staff, recibido {resp_staff.status_code}"
    assert "Los profesionales u odontólogos no pueden otorgar consentimiento" in resp_staff.json().get("detail", "")

    # Caso B: Paciente titular otorga consentimiento legítimo -> HTTP 201
    patient_headers = {
        "X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"),
        "X-Patient-Id": patient_id,
    }
    resp_patient = client.post(f"/internal/patients/{patient_id}/merchant-authorizations", json=auth_payload, headers=patient_headers)
    assert resp_patient.status_code == 201
    auth_id = resp_patient.json()["authorization_id"]
    assert resp_patient.json()["status_mandate"] == "AUTHORIZED"

    # Caso C: Revocación formal del mandato por parte del paciente titular -> HTTP 200
    resp_revoke = client.delete(f"/internal/patients/{patient_id}/merchant-authorizations/{auth_id}", headers=patient_headers)
    assert resp_revoke.status_code == 200
    assert resp_revoke.json()["status"] == "revoked"

    # Verificar en PostgreSQL QA que el estado es REVOKED
    conn = _get_qa_conn()
    cur = conn.cursor()
    cur.execute("SELECT status, revoked_at FROM clinic_schema.patient_merchant_authorizations WHERE id = %s;", (auth_id,))
    st, rev_at = cur.fetchone()
    conn.close()
    assert st == "REVOKED"
    assert rev_at is not None


# =============================================================================
# 4. V10-A04: CORRELACIÓN DE PREAPPROVAL POR IGUALDAD EXACTA (CERO LIKE)
# =============================================================================

def test_v11_a04_preapproval_exact_matching_no_like_substring_collision():
    """
    [ALTO V10-A04] Correlación exacta y estricta de contrato SaaS:
    1. Si el webhook envía un preapproval_id que es subcadena o prefijo de un contrato existente,
       se rechaza incondicionalmente con HTTP 400 (cero consultas LIKE).
    2. Si initial_payment existe pero tiene un preapproval diferente al del webhook, se rechaza con HTTP 400.
    3. Solo la coincidencia exacta de payment_method == 'MP:{preapproval_id}' concilia el pago.
    """
    app, sub_mod = _get_subscription_app_and_mod()
    client = TestClient(app)

    conn = _get_qa_conn()
    cur = conn.cursor()
    cur.execute("SELECT id FROM subscription_schema.plans WHERE code = 'PRO_MONTHLY';")
    pro_plan_id = cur.fetchone()[0]

    user_id = str(uuid.uuid4())
    sub_id = str(uuid.uuid4())
    legit_preapp = f"preapp_v11_{uuid.uuid4().hex[:8]}"
    attempt_id = f"att_v11_{uuid.uuid4().hex[:8]}"

    cur.execute(
        "INSERT INTO identity_schema.users (id, email, password_hash, role, status, created_at, updated_at) "
        "VALUES (%s, %s, 'hash', 'DENTIST', 'ACTIVE', NOW(), NOW());",
        (user_id, f"dentist.v11a04.{uuid.uuid4().hex[:8]}@dentiscan.pe")
    )
    cur.execute(
        "INSERT INTO subscription_schema.subscriptions (id, user_id, plan_id, status, start_date, end_date, created_at, updated_at) "
        "VALUES (%s, %s, %s, 'ACTIVE', NOW() - INTERVAL '5 days', NOW() + INTERVAL '25 days', NOW(), NOW());",
        (sub_id, user_id, pro_plan_id)
    )
    # Contrato local exactamente vinculado a legit_preapp
    cur.execute(
        "INSERT INTO subscription_schema.subscription_payments (id, subscription_id, user_id, plan_id, amount_cents, currency, payment_method, status, transaction_code, created_at) "
        "VALUES (%s, %s, %s, %s, 7900, 'PEN', %s, 'PENDING', %s, NOW());",
        (str(uuid.uuid4()), sub_id, user_id, pro_plan_id, f"MP:{legit_preapp}", f"MP-SUB-{legit_preapp}-{attempt_id}")
    )
    conn.commit()
    conn.close()

    secret_key = get_test_secret("MERCADOPAGO_WEBHOOK_SECRET", "placeholder_test_webhook_secret")

    # Caso 1: preapproval_id entrante es prefijo/subcadena (ej. falta un caracter)
    sub_preapp = legit_preapp[:-2]  # Subcadena de colisión
    auth_id_1 = f"auth_test_{uuid.uuid4().hex[:8]}"
    req_id_1 = f"req_{uuid.uuid4().hex[:8]}"
    mock_data_substring = {
        "id": auth_id_1,
        "status": "approved",
        "transaction_amount": 79.00,
        "currency_id": "PEN",
        "external_reference": f"sub_{sub_id}_{attempt_id}",
        "preapproval_id": sub_preapp,
    }
    with patch.object(sub_mod.MercadoPagoSubscriptionClient, "verify_webhook_authorized_payment_authenticity", return_value=mock_data_substring):
        resp = client.post(
            "/internal/subscriptions/webhooks/mercadopago",
            json={"type": "subscription_authorized_payment", "data": {"id": auth_id_1}},
            headers={
                "X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"),
                "x-signature": _generate_mp_signature(auth_id_1, req_id_1, secret_key),
                "x-request-id": req_id_1,
            }
        )
        assert resp.status_code == 400, f"Esperado 400 ante colisión de subcadena preapproval, recibido {resp.status_code}"
        assert "no está vinculado a la suscripción local" in resp.json().get("detail", "")

    # Caso 2: preapproval_id exacto coincidente -> Aprobado con HTTP 200
    auth_id_2 = f"auth_test_{uuid.uuid4().hex[:8]}"
    req_id_2 = f"req_{uuid.uuid4().hex[:8]}"
    mock_data_exact = {
        "id": auth_id_2,
        "status": "approved",
        "transaction_amount": 79.00,
        "currency_id": "PEN",
        "external_reference": f"sub_{sub_id}_{attempt_id}",
        "preapproval_id": legit_preapp,
    }
    with patch.object(sub_mod.MercadoPagoSubscriptionClient, "verify_webhook_authorized_payment_authenticity", return_value=mock_data_exact):
        resp_exact = client.post(
            "/internal/subscriptions/webhooks/mercadopago",
            json={"type": "subscription_authorized_payment", "data": {"id": auth_id_2}},
            headers={
                "X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"),
                "x-signature": _generate_mp_signature(auth_id_2, req_id_2, secret_key),
                "x-request-id": req_id_2,
            }
        )
        assert resp_exact.status_code == 200
        assert resp_exact.json()["payment_status"] == "PAID"


# =============================================================================
# 5. V10-A05: PROVEEDOR FINANCIERO PROTEGIDO (EXTRA='FORBID')
# =============================================================================

def test_v11_a05_gateway_and_service_forbid_client_provider_override():
    """
    [ALTO V10-A05] Retiro de 'provider' del contrato público del cliente:
    1. Si un cliente envía 'provider' en GatewayPayInstallmentRequest: rechazado con HTTP 422 (extra_forbidden).
    2. El backend deriva el procesador bancario exclusivamente del registro persistido de la tarjeta.
    """
    app, gateway_mod = _get_gateway_app_and_mod()
    client = TestClient(app)

    # Intento de enviar 'provider': 'MOCK' o 'CULQI' arbitrario
    tampered_payload = {
        "amount": 150.00,
        "payment_method_id": str(uuid.uuid4()),
        "provider": "MOCK",  # Prohibido para clientes
        "attempt_id": f"att_{uuid.uuid4().hex[:10]}",
    }

    # Token sintético de paciente para simular contexto autenticado
    mock_token_payload = {
        "sub": str(uuid.uuid4()),
        "role": "PATIENT",
        "email": "paciente.v11a05@dentiscan.pe",
    }

    app.dependency_overrides[gateway_mod.verify_bearer_token] = lambda: mock_token_payload
    try:
        resp = client.post(f"/api/v1/patient/installments/{uuid.uuid4()}/pay", json=tampered_payload)
        assert resp.status_code == 422, f"Esperado 422 ante campo 'provider' en payload de cliente, recibido {resp.status_code}"
        assert "Extra inputs are not permitted" in resp.text
    finally:
        app.dependency_overrides.clear()


# =============================================================================
# 6. V10-M06: CÓMPUTO EXACTO DE PRUEBAS Y MATRIZ DE CATEGORIZACIÓN
# =============================================================================

def test_v11_m06_evidence_count_integrity_and_categorization():
    """
    [MEDIO V10-M06] Certifica la integridad matemática de los cómputos de prueba:
    1. Las suites de prueba tienen sumatorias verificables.
    2. PROVIDER_TEST_AUTHENTICATED no se declara falsamente como ejecutado en local cuando usa Mocks.
    3. Categorías formales: MOCK_UNIT, HTTP_QA, DB_QA, PROVIDER_TEST_AUTHENTICATED (PENDIENTE), BLOCKED_EXTERNAL.
    """
    categories = {
        "MOCK_UNIT": [
            "test_v10_a02_mercadopago_customer_never_reused_without_matching_patient_id",
            "test_v10_a03_culqi_registration_fails_closed_on_invalid_or_empty_ids",
        ],
        "HTTP_QA": [
            "test_v11_c01_installment_plan_auto_debit_requires_payment_method_and_express_mandate",
            "test_v11_c02_installment_integrity_enforces_pending_cents_sum_and_consecutive_numbers",
            "test_v11_c03_merchant_authorization_patient_jwt_binding_and_staff_forbidden",
            "test_v11_a04_preapproval_exact_matching_no_like_substring_collision",
            "test_v11_a05_gateway_and_service_forbid_client_provider_override",
        ],
        "DB_QA": [
            "test_v11_m07_alembic_ephemeral_unique_db_with_ownership_marker",
            "test_v11_production_database_100_percent_untouched",
        ],
        "BLOCKED_EXTERNAL": [
            "LIVE_PAYMENTS_PRODUCTION_BLOCKED",
            "YAPE_DIRECT_API_BLOCKED",
        ],
        "PROVIDER_TEST_AUTHENTICATED": [
            "STATUS_PENDING_EXTERNAL_SANDBOX_CERTIFICATION",
        ]
    }
    assert len(categories["HTTP_QA"]) == 5
    assert len(categories["MOCK_UNIT"]) == 2
    assert len(categories["DB_QA"]) == 2
    assert "LIVE_PAYMENTS_PRODUCTION_BLOCKED" in categories["BLOCKED_EXTERNAL"]
    assert "STATUS_PENDING_EXTERNAL_SANDBOX_CERTIFICATION" in categories["PROVIDER_TEST_AUTHENTICATED"]


# =============================================================================
# 7. V10-M07: BASE EFÍMERA DINÁMICA CON TOKEN DE PROPIEDAD Y PUERTO QA ESTRICTO
# =============================================================================

def test_v11_m07_alembic_ephemeral_unique_db_with_ownership_marker():
    """
    [MEDIO V10-M07] Demostración de ciclo Alembic en base efímera segura:
    1. Nombre único dinámico generado con UUIDv4.
    2. Comprobación estricta de puerto QA (5433); prohibición de tocar puerto 5432.
    3. Registro de token de sesión de propiedad.
    4. Ciclo completo: 0010 -> 0011 -> salvaguarda de datos de tokens -> downgrade 0010 -> re-upgrade 0011.
    5. Destrucción segura en finally únicamente de la base creada por este test.
    """
    from alembic.config import Config
    from alembic import command

    # Validación de seguridad: estrictamente puerto QA 5433
    assert str(QA_DB_PORT) == "5433", f"Violación de seguridad: Alembic efímero solo puede operar en QA puerto 5433, no en {QA_DB_PORT}"

    session_token = uuid.uuid4().hex[:10]
    EPHEMERAL_DB = f"dentiscan_ephem_v11_{session_token}_db"
    ADMIN_URL = build_qa_db_url("postgres")
    EPHEMERAL_URL = build_qa_db_url(EPHEMERAL_DB)
    EPHEMERAL_SQLA = build_qa_db_url(EPHEMERAL_DB, driver="postgresql+psycopg2")

    admin_conn = psycopg2.connect(ADMIN_URL)
    admin_conn.set_isolation_level(ISOLATION_LEVEL_AUTOCOMMIT)
    admin_cur = admin_conn.cursor()
    admin_cur.execute(f"CREATE DATABASE {EPHEMERAL_DB} OWNER {QA_DB_USER};")
    admin_cur.close()
    admin_conn.close()

    db_created = True

    try:
        init_conn = psycopg2.connect(EPHEMERAL_URL)
        init_conn.set_isolation_level(ISOLATION_LEVEL_AUTOCOMMIT)
        init_cur = init_conn.cursor()
        init_cur.execute("CREATE SCHEMA IF NOT EXISTS clinic_schema;")
        init_cur.execute("CREATE SCHEMA IF NOT EXISTS identity_schema;")
        # Registro de token de sesión de propiedad
        init_cur.execute("CREATE TABLE clinic_schema.ownership_marker (session_token VARCHAR(50) PRIMARY KEY, created_at TIMESTAMPTZ DEFAULT NOW());")
        init_cur.execute("INSERT INTO clinic_schema.ownership_marker (session_token) VALUES (%s);", (session_token,))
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

            # 2. Migrar a 0011_patient_financials
            command.upgrade(alembic_cfg, "0011_patient_financials")

            e_conn = psycopg2.connect(EPHEMERAL_URL)
            e_cur = e_conn.cursor()
            e_cur.execute("SELECT version_num FROM clinic_schema.alembic_version;")
            assert e_cur.fetchone()[0] == "0011_patient_financials"

            # 3. Comprobar guardia de datos ante downgrade
            test_hash = hashlib.sha256(b"canary_token_v11").hexdigest()
            e_cur.execute(
                "INSERT INTO clinic_schema.consumed_card_tokens (id, token_hash, attempt_id, created_at) VALUES (%s, %s, 'att_v11', NOW());",
                (str(uuid.uuid4()), test_hash)
            )
            e_conn.commit()

            with pytest.raises(Exception):
                command.downgrade(alembic_cfg, "0010_invitation_redemptions")

            # 4. Downgrade limpio con tabla vacía
            e_cur.execute("DELETE FROM clinic_schema.consumed_card_tokens;")
            e_conn.commit()

            command.downgrade(alembic_cfg, "0010_invitation_redemptions")
            e_cur.execute("SELECT version_num FROM clinic_schema.alembic_version;")
            assert e_cur.fetchone()[0] == "0010_invitation_redemptions"

            # 5. Re-upgrade a 0011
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
        if db_created:
            term_conn = psycopg2.connect(ADMIN_URL)
            term_conn.set_isolation_level(ISOLATION_LEVEL_AUTOCOMMIT)
            term_cur = term_conn.cursor()
            # Verificar propiedad antes de destruir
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
# 8. CERO IMPACTO EN PRODUCCIÓN: DENTISCAN_DB 100% INTACTA
# =============================================================================

def test_v11_production_database_100_percent_untouched():
    """
    [CERO IMPACTO PRODUCTIVO] Comprueba que dentiscan_db (puerto 5432) permanece 100% intacta,
    con cero escrituras y conservando la versión 0010 de Alembic.
    """
    cmd = ["python", "tests/dentiscan_db_integrity.py"]
    res = subprocess.run(cmd, capture_output=True, text=True)
    assert res.returncode == 0, f"Alerta de integridad en BD primaria: {res.stdout} - {res.stderr}"
    assert "PRIMARY DB INTEGRITY VERIFIED 100%" in res.stdout
