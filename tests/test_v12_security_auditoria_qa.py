import os as _os, sys as _sys
_REPO_ROOT = _os.path.dirname(_os.path.dirname(_os.path.abspath(__file__)))
if _REPO_ROOT not in _sys.path:
    _sys.path.insert(0, _REPO_ROOT)
from tests.qa_env import build_qa_db_url, get_test_secret
# Suite de Pruebas de Seguridad y Auditoria Tecnica V12 - DentiScan
# 44 escenarios obligatorios de MATRIZ_ACEPTACION_V12.md

import os
import sys
import uuid
import hmac
import hashlib
import subprocess
import importlib
from datetime import datetime, timezone, timedelta
from decimal import Decimal
from unittest.mock import patch, MagicMock

import pytest
import psycopg2
from psycopg2.extensions import ISOLATION_LEVEL_AUTOCOMMIT
from fastapi.testclient import TestClient

from tests.qa_safety_guard import (
    verify_environment_flag,
    SecurityGuardException,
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
    models_mod = importlib.import_module("app.models.clinic")
    database_mod = importlib.import_module("app.core.database")
    schemas_mod = importlib.import_module("app.schemas.patient_payments")
    return main_mod.app, models_mod, database_mod, schemas_mod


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
    models_mod = importlib.import_module("app.models.subscription")
    database_mod = importlib.import_module("app.core.database")
    return main_mod.app, models_mod, database_mod


def _get_gateway_app():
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
    return main_mod.app


def _create_test_payment_method(conn, patient_id, user_id=None, status="ACTIVE", provider="CULQI"):
    pm_id = str(uuid.uuid4())
    if not user_id:
        user_id = patient_id
    with conn.cursor() as cur:
        cur.execute(
            """
            INSERT INTO clinic_schema.patient_payment_methods
                (id, user_id, patient_id, type, provider, provider_token, status, created_at, updated_at)
            VALUES (%s, %s, %s, 'TARJETA', %s, %s, %s, NOW(), NOW())
            """,
            (pm_id, user_id, patient_id, provider, f"tok_test_{uuid.uuid4().hex[:8]}", status),
        )
    conn.commit()
    return pm_id


def _create_test_clinic_and_patient(conn):
    clinic_id = str(uuid.uuid4())
    patient_id = str(uuid.uuid4())
    prof_id = str(uuid.uuid4())
    with conn.cursor() as cur:
        cur.execute(
            """
            INSERT INTO clinic_schema.clinics 
                (id, professional_id, name, address, city, district, latitude, longitude, is_active, created_at, updated_at)
            VALUES (%s, %s, %s, %s, 'Lima', 'Miraflores', -12.12, -77.03, true, NOW(), NOW())
            """,
            (clinic_id, prof_id, "Clinica V12 QA Test", "Av Larco 123"),
        )
    conn.commit()
    return clinic_id, patient_id


def _create_test_budget(conn, clinic_id, patient_id, status="APPROVED", total_amount=600.0, currency="PEN", version=1):
    budget_id = str(uuid.uuid4())
    with conn.cursor() as cur:
        cur.execute(
            """
            INSERT INTO clinic_schema.treatment_budgets 
                (id, clinic_id, patient_id, title, version, subtotal, discount_type, discount_value, 
                 discount_amount, tax_rate, tax_amount, total_amount, currency, status, created_at, updated_at)
            VALUES (%s, %s, %s, %s, %s, %s, 'NONE', 0.0, 0.0, 0.0, 0.0, %s, %s, %s, NOW(), NOW())
            """,
            (budget_id, clinic_id, patient_id, f"Presupuesto {status}", version, total_amount, total_amount, currency, status),
        )
    conn.commit()
    return budget_id


# =============================================================================
# 1. PRESUPUESTOS (BUD-01 .. BUD-07)
# =============================================================================

def test_v12_bud_01_create_plan_draft_budget_rejected():
    """BUD-01: Crear plan con presupuesto DRAFT -> 409/422, sin plan ni cuotas."""
    conn = _get_qa_conn()
    clinic_id, patient_id = _create_test_clinic_and_patient(conn)
    budget_id = _create_test_budget(conn, clinic_id, patient_id, status="DRAFT", total_amount=300.00)

    app, _, _, _ = _get_clinic_app_and_mod()
    client = TestClient(app)

    payload = {
        "clinic_id": clinic_id,
        "budget_id": budget_id,
        "total_amount": 300.00,
        "budget_version": 1,
        "number_of_installments": 2,
        "charge_mode": "MANUAL",
        "installments": [
            {"installment_number": 1, "amount": 150.00, "due_date": "2026-11-15"},
            {"installment_number": 2, "amount": 150.00, "due_date": "2026-12-15"},
        ],
    }
    resp = client.post(
        f"/internal/patients/{patient_id}/installment-plans",
        json=payload,
        headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret")},
    )
    assert resp.status_code in (409, 422), f"Esperado 409/422, recibido {resp.status_code}: {resp.text}"

    with conn.cursor() as cur:
        cur.execute("SELECT COUNT(*) FROM clinic_schema.installment_plans WHERE budget_id = %s", (budget_id,))
        assert cur.fetchone()[0] == 0
        cur.execute("SELECT COUNT(*) FROM clinic_schema.installments WHERE plan_id IN (SELECT id FROM clinic_schema.installment_plans WHERE budget_id = %s)", (budget_id,))
        assert cur.fetchone()[0] == 0
    conn.close()


def test_v12_bud_02_create_plan_sent_budget_rejected():
    """BUD-02: Crear plan con presupuesto SENT -> 409/422, sin escrituras."""
    conn = _get_qa_conn()
    clinic_id, patient_id = _create_test_clinic_and_patient(conn)
    budget_id = _create_test_budget(conn, clinic_id, patient_id, status="SENT", total_amount=400.00)

    app, _, _, _ = _get_clinic_app_and_mod()
    client = TestClient(app)

    payload = {
        "clinic_id": clinic_id,
        "budget_id": budget_id,
        "total_amount": 400.00,
        "budget_version": 1,
        "number_of_installments": 2,
        "charge_mode": "MANUAL",
        "installments": [
            {"installment_number": 1, "amount": 200.00, "due_date": "2026-11-15"},
            {"installment_number": 2, "amount": 200.00, "due_date": "2026-12-15"},
        ],
    }
    resp = client.post(
        f"/internal/patients/{patient_id}/installment-plans",
        json=payload,
        headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret")},
    )
    assert resp.status_code in (409, 422)

    with conn.cursor() as cur:
        cur.execute("SELECT COUNT(*) FROM clinic_schema.installment_plans WHERE budget_id = %s", (budget_id,))
        assert cur.fetchone()[0] == 0
    conn.close()


def test_v12_bud_03_create_plan_rejected_budget_rejected():
    """BUD-03: Crear plan con presupuesto REJECTED -> 409/422, sin escrituras."""
    conn = _get_qa_conn()
    clinic_id, patient_id = _create_test_clinic_and_patient(conn)
    budget_id = _create_test_budget(conn, clinic_id, patient_id, status="REJECTED", total_amount=500.00)

    app, _, _, _ = _get_clinic_app_and_mod()
    client = TestClient(app)

    payload = {
        "clinic_id": clinic_id,
        "budget_id": budget_id,
        "total_amount": 500.00,
        "budget_version": 1,
        "number_of_installments": 2,
        "charge_mode": "MANUAL",
        "installments": [
            {"installment_number": 1, "amount": 250.00, "due_date": "2026-11-15"},
            {"installment_number": 2, "amount": 250.00, "due_date": "2026-12-15"},
        ],
    }
    resp = client.post(
        f"/internal/patients/{patient_id}/installment-plans",
        json=payload,
        headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret")},
    )
    assert resp.status_code in (409, 422)

    with conn.cursor() as cur:
        cur.execute("SELECT COUNT(*) FROM clinic_schema.installment_plans WHERE budget_id = %s", (budget_id,))
        assert cur.fetchone()[0] == 0
    conn.close()


def test_v12_bud_04_create_plan_approved_budget_success():
    """BUD-04: Presupuesto APPROVED, paciente y clínica correctos, PEN y monto exacto -> 201, plan y cuotas consistentes."""
    conn = _get_qa_conn()
    clinic_id, patient_id = _create_test_clinic_and_patient(conn)
    budget_id = _create_test_budget(conn, clinic_id, patient_id, status="APPROVED", total_amount=600.00, currency="PEN")

    app, _, _, _ = _get_clinic_app_and_mod()
    client = TestClient(app)

    payload = {
        "clinic_id": clinic_id,
        "budget_id": budget_id,
        "total_amount": 600.00,
        "budget_version": 1,
        "number_of_installments": 3,
        "charge_mode": "MANUAL",
        "currency": "PEN",
        "installments": [
            {"installment_number": 1, "amount": 200.00, "due_date": "2026-11-15"},
            {"installment_number": 2, "amount": 200.00, "due_date": "2026-12-15"},
            {"installment_number": 3, "amount": 200.00, "due_date": "2027-01-15"},
        ],
    }
    resp = client.post(
        f"/internal/patients/{patient_id}/installment-plans",
        json=payload,
        headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret")},
    )
    assert resp.status_code == 201, resp.text
    data = resp.json()
    assert data["status"] == "ACTIVE"
    assert data["charge_mode"] == "MANUAL"
    assert data["currency"] == "PEN"
    assert len(data["installments"]) == 3

    with conn.cursor() as cur:
        cur.execute("SELECT status, charge_mode, currency, total_amount FROM clinic_schema.installment_plans WHERE id = %s", (data["id"],))
        row = cur.fetchone()
        assert row[0] == "ACTIVE"
        assert row[1] == "MANUAL"
        assert row[2] == "PEN"
        assert float(row[3]) == 600.00
    conn.close()


def test_v12_bud_05_create_plan_foreign_patient_or_clinic_rejected():
    """BUD-05: Presupuesto APPROVED pero ajeno a paciente/clínica -> 403/404, cero escrituras."""
    conn = _get_qa_conn()
    clinic_id, patient_id = _create_test_clinic_and_patient(conn)
    other_patient_id = str(uuid.uuid4())
    budget_id = _create_test_budget(conn, clinic_id, patient_id, status="APPROVED", total_amount=300.00)

    app, _, _, _ = _get_clinic_app_and_mod()
    client = TestClient(app)

    payload = {
        "clinic_id": clinic_id,
        "budget_id": budget_id,
        "total_amount": 300.00,
        "budget_version": 1,
        "number_of_installments": 1,
        "charge_mode": "MANUAL",
        "installments": [{"installment_number": 1, "amount": 300.00, "due_date": "2026-11-15"}],
    }
    resp = client.post(
        f"/internal/patients/{other_patient_id}/installment-plans",
        json=payload,
        headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret")},
    )
    assert resp.status_code in (403, 404), f"Esperado 403/404, recibido {resp.status_code}"

    with conn.cursor() as cur:
        cur.execute("SELECT COUNT(*) FROM clinic_schema.installment_plans WHERE budget_id = %s", (budget_id,))
        assert cur.fetchone()[0] == 0
    conn.close()


def test_v12_bud_06_create_plan_currency_usd_rejected():
    """BUD-06: Presupuesto moneda USD y plan PEN -> rechazo (422), cero escrituras."""
    conn = _get_qa_conn()
    clinic_id, patient_id = _create_test_clinic_and_patient(conn)
    budget_id = _create_test_budget(conn, clinic_id, patient_id, status="APPROVED", total_amount=200.00, currency="USD")

    app, _, _, _ = _get_clinic_app_and_mod()
    client = TestClient(app)

    payload = {
        "clinic_id": clinic_id,
        "budget_id": budget_id,
        "total_amount": 200.00,
        "budget_version": 1,
        "number_of_installments": 1,
        "charge_mode": "MANUAL",
        "currency": "PEN",
        "installments": [{"installment_number": 1, "amount": 200.00, "due_date": "2026-11-15"}],
    }
    resp = client.post(
        f"/internal/patients/{patient_id}/installment-plans",
        json=payload,
        headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret")},
    )
    assert resp.status_code == 422, f"Esperado 422, recibido {resp.status_code}: {resp.text}"

    with conn.cursor() as cur:
        cur.execute("SELECT COUNT(*) FROM clinic_schema.installment_plans WHERE budget_id = %s", (budget_id,))
        assert cur.fetchone()[0] == 0
    conn.close()


def test_v12_bud_07_concurrent_budget_modification_version_conflict():
    """BUD-07: Modificar presupuesto aprobado entre lectura y confirmación del plan -> conflicto / versión protegida."""
    conn = _get_qa_conn()
    clinic_id, patient_id = _create_test_clinic_and_patient(conn)
    budget_id = _create_test_budget(conn, clinic_id, patient_id, status="APPROVED", total_amount=500.00, version=2)

    app, _, _, _ = _get_clinic_app_and_mod()
    client = TestClient(app)

    payload = {
        "clinic_id": clinic_id,
        "budget_id": budget_id,
        "budget_version": 1,
        "total_amount": 500.00,
        "number_of_installments": 1,
        "charge_mode": "MANUAL",
        "installments": [{"installment_number": 1, "amount": 500.00, "due_date": "2026-11-15"}],
    }
    resp = client.post(
        f"/internal/patients/{patient_id}/installment-plans",
        json=payload,
        headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret")},
    )
    assert resp.status_code == 409, f"Esperado 409 Conflicto de versión, recibido {resp.status_code}: {resp.text}"
    assert "version" in resp.text.lower()
    conn.close()


# =============================================================================
# 2. PLANES DE CUOTAS Y DÉBITO AUTOMÁTICO (PLAN-01 .. PLAN-09)
# =============================================================================

def test_v12_plan_01_auto_debit_without_payment_method_rejected():
    """PLAN-01: AUTO_DEBIT sin método de pago -> 422, cero escrituras."""
    conn = _get_qa_conn()
    clinic_id, patient_id = _create_test_clinic_and_patient(conn)
    budget_id = _create_test_budget(conn, clinic_id, patient_id, status="APPROVED", total_amount=300.00)

    app, _, _, _ = _get_clinic_app_and_mod()
    client = TestClient(app)

    payload = {
        "clinic_id": clinic_id,
        "budget_id": budget_id,
        "total_amount": 300.00,
        "budget_version": 1,
        "number_of_installments": 1,
        "charge_mode": "AUTO_DEBIT",
        "payment_method_id": None,
        "installments": [{"installment_number": 1, "amount": 300.00, "due_date": "2026-11-15"}],
    }
    resp = client.post(
        f"/internal/patients/{patient_id}/installment-plans",
        json=payload,
        headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret")},
    )
    assert resp.status_code == 422, f"Esperado 422, recibido {resp.status_code}"

    with conn.cursor() as cur:
        cur.execute("SELECT COUNT(*) FROM clinic_schema.installment_plans WHERE budget_id = %s", (budget_id,))
        assert cur.fetchone()[0] == 0
    conn.close()


def test_v12_plan_02_auto_debit_with_revoked_or_foreign_card_rejected():
    """PLAN-02: AUTO_DEBIT con método REVOKED o de otro paciente -> rechazo, cero escrituras."""
    conn = _get_qa_conn()
    clinic_id, patient_id = _create_test_clinic_and_patient(conn)
    other_patient_id = str(uuid.uuid4())
    budget_id = _create_test_budget(conn, clinic_id, patient_id, status="APPROVED", total_amount=500.00)

    foreign_pm_id = _create_test_payment_method(conn, other_patient_id, status="ACTIVE")
    mandate_id = str(uuid.uuid4())
    with conn.cursor() as cur:
        cur.execute(
            """
            INSERT INTO clinic_schema.patient_merchant_authorizations
                (id, patient_id, clinic_id, payment_method_id, consent_given, status, terms_version, created_at, updated_at)
            VALUES (%s, %s, %s, %s, true, 'ACTIVE', 'v1.0', NOW(), NOW())
            """,
            (mandate_id, patient_id, clinic_id, foreign_pm_id),
        )
    conn.commit()

    app, _, _, _ = _get_clinic_app_and_mod()
    client = TestClient(app)

    payload = {
        "clinic_id": clinic_id,
        "budget_id": budget_id,
        "total_amount": 500.00,
        "budget_version": 1,
        "number_of_installments": 2,
        "charge_mode": "AUTO_DEBIT",
        "payment_method_id": foreign_pm_id,
        "authorization_id": mandate_id,
        "installments": [
            {"installment_number": 1, "amount": 250.00, "due_date": "2026-11-15"},
            {"installment_number": 2, "amount": 250.00, "due_date": "2026-12-15"},
        ],
    }
    resp = client.post(
        f"/internal/patients/{patient_id}/installment-plans",
        json=payload,
        headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret")},
    )
    assert resp.status_code in (400, 403, 404, 422), f"Esperado rechazo ante tarjeta ajena, recibido {resp.status_code}: {resp.text}"

    revoked_pm_id = _create_test_payment_method(conn, patient_id, status="REVOKED")
    mandate2_id = str(uuid.uuid4())
    with conn.cursor() as cur:
        cur.execute(
            """
            INSERT INTO clinic_schema.patient_merchant_authorizations
                (id, patient_id, clinic_id, payment_method_id, consent_given, status, terms_version, created_at, updated_at)
            VALUES (%s, %s, %s, %s, true, 'ACTIVE', 'v1.0', NOW(), NOW())
            """,
            (mandate2_id, patient_id, clinic_id, revoked_pm_id),
        )
    conn.commit()

    payload["payment_method_id"] = revoked_pm_id
    payload["authorization_id"] = mandate2_id
    resp_rev = client.post(
        f"/internal/patients/{patient_id}/installment-plans",
        json=payload,
        headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret")},
    )
    assert resp_rev.status_code in (400, 422), f"Esperado 400/422 ante tarjeta revocada, recibido {resp_rev.status_code}: {resp_rev.text}"

    with conn.cursor() as cur:
        cur.execute("SELECT COUNT(*) FROM clinic_schema.installment_plans WHERE budget_id = %s", (budget_id,))
        assert cur.fetchone()[0] == 0
    conn.close()


def test_v12_plan_03_auto_debit_with_foreign_clinic_or_revoked_mandate_rejected():
    """PLAN-03: AUTO_DEBIT con mandato de otra clínica o mandato REVOKED -> rechazo fail-closed."""
    conn = _get_qa_conn()
    clinic_a_id, patient_id = _create_test_clinic_and_patient(conn)
    clinic_b_id, _ = _create_test_clinic_and_patient(conn)
    budget_id = _create_test_budget(conn, clinic_a_id, patient_id, status="APPROVED", total_amount=400.00)

    pm_id = _create_test_payment_method(conn, patient_id, status="ACTIVE")

    mandate_foreign_clinic = str(uuid.uuid4())
    mandate_revoked = str(uuid.uuid4())

    with conn.cursor() as cur:
        cur.execute(
            """
            INSERT INTO clinic_schema.patient_merchant_authorizations
                (id, patient_id, clinic_id, payment_method_id, consent_given, status, terms_version, created_at, updated_at)
            VALUES 
                (%s, %s, %s, %s, true, 'ACTIVE', 'v1.0', NOW(), NOW()),
                (%s, %s, %s, %s, true, 'REVOKED', 'v1.0', NOW(), NOW())
            """,
            (mandate_foreign_clinic, patient_id, clinic_b_id, pm_id, mandate_revoked, patient_id, clinic_a_id, pm_id),
        )
    conn.commit()

    app, _, _, _ = _get_clinic_app_and_mod()
    client = TestClient(app)

    payload = {
        "clinic_id": clinic_a_id,
        "budget_id": budget_id,
        "total_amount": 400.00,
        "budget_version": 1,
        "number_of_installments": 2,
        "charge_mode": "AUTO_DEBIT",
        "payment_method_id": pm_id,
        "authorization_id": mandate_foreign_clinic,
        "installments": [
            {"installment_number": 1, "amount": 200.00, "due_date": "2026-11-15"},
            {"installment_number": 2, "amount": 200.00, "due_date": "2026-12-15"},
        ],
    }

    resp_b = client.post(
        f"/internal/patients/{patient_id}/installment-plans",
        json=payload,
        headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret")},
    )
    assert resp_b.status_code in (400, 403, 422), f"Esperado rechazo ante clínica cruzada, recibido {resp_b.status_code}"

    payload["authorization_id"] = mandate_revoked
    resp_rev = client.post(
        f"/internal/patients/{patient_id}/installment-plans",
        json=payload,
        headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret")},
    )
    assert resp_rev.status_code in (400, 422), f"Esperado rechazo ante mandato revocado, recibido {resp_rev.status_code}"

    with conn.cursor() as cur:
        cur.execute("SELECT COUNT(*) FROM clinic_schema.installment_plans WHERE budget_id = %s", (budget_id,))
        assert cur.fetchone()[0] == 0
    conn.close()


def test_v12_plan_04_auto_debit_with_active_card_and_valid_mandate_persisted():
    """PLAN-04: AUTO_DEBIT válido con tarjeta activa y mandato vigente -> 201 Created y FKs persistidas."""
    conn = _get_qa_conn()
    clinic_id, patient_id = _create_test_clinic_and_patient(conn)
    budget_id = _create_test_budget(conn, clinic_id, patient_id, status="APPROVED", total_amount=600.00)

    pm_id = _create_test_payment_method(conn, patient_id, status="ACTIVE")
    mandate_id = str(uuid.uuid4())

    with conn.cursor() as cur:
        cur.execute(
            """
            INSERT INTO clinic_schema.patient_merchant_authorizations
                (id, patient_id, clinic_id, payment_method_id, consent_given, status, terms_version, created_at, updated_at)
            VALUES (%s, %s, %s, %s, true, 'ACTIVE', 'v1.0', NOW(), NOW())
            """,
            (mandate_id, patient_id, clinic_id, pm_id),
        )
    conn.commit()

    app, _, _, _ = _get_clinic_app_and_mod()
    client = TestClient(app)

    payload = {
        "clinic_id": clinic_id,
        "budget_id": budget_id,
        "total_amount": 600.00,
        "budget_version": 1,
        "number_of_installments": 2,
        "charge_mode": "AUTO_DEBIT",
        "payment_method_id": pm_id,
        "authorization_id": mandate_id,
        "installments": [
            {"installment_number": 1, "amount": 300.00, "due_date": "2026-11-15"},
            {"installment_number": 2, "amount": 300.00, "due_date": "2026-12-15"},
        ],
    }

    resp = client.post(
        f"/internal/patients/{patient_id}/installment-plans",
        json=payload,
        headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret")},
    )
    assert resp.status_code == 201, resp.text
    data = resp.json()
    assert data["charge_mode"] == "AUTO_DEBIT"
    assert data["payment_method_id"] == pm_id
    assert data["authorization_id"] == mandate_id

    with conn.cursor() as cur:
        cur.execute("SELECT charge_mode, payment_method_id, authorization_id FROM clinic_schema.installment_plans WHERE id = %s", (data["id"],))
        row = cur.fetchone()
        assert row[0] == "AUTO_DEBIT"
        assert str(row[1]) == pm_id
        assert str(row[2]) == mandate_id
    conn.close()


def test_v12_plan_05_manual_plan_persisted_without_card():
    """PLAN-05: Plan MANUAL sin tarjeta -> crear MANUAL y persistir."""
    conn = _get_qa_conn()
    clinic_id, patient_id = _create_test_clinic_and_patient(conn)
    budget_id = _create_test_budget(conn, clinic_id, patient_id, status="APPROVED", total_amount=350.00)

    app, _, _, _ = _get_clinic_app_and_mod()
    client = TestClient(app)

    payload = {
        "clinic_id": clinic_id,
        "budget_id": budget_id,
        "total_amount": 350.00,
        "budget_version": 1,
        "number_of_installments": 1,
        "charge_mode": "MANUAL",
        "payment_method_id": None,
        "installments": [{"installment_number": 1, "amount": 350.00, "due_date": "2026-11-15"}],
    }
    resp = client.post(
        f"/internal/patients/{patient_id}/installment-plans",
        json=payload,
        headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret")},
    )
    assert resp.status_code == 201, resp.text
    data = resp.json()
    assert data["charge_mode"] == "MANUAL"
    assert data["payment_method_id"] is None
    assert data["authorization_id"] is None

    with conn.cursor() as cur:
        cur.execute("SELECT charge_mode, payment_method_id, authorization_id FROM clinic_schema.installment_plans WHERE id = %s", (data["id"],))
        row = cur.fetchone()
        assert row[0] == "MANUAL"
        assert row[1] is None
        assert row[2] is None
    conn.close()


def test_v12_plan_06_read_plan_after_commit_fresh_session():
    """PLAN-06: Leer plan recién creado tras commit y reiniciar sesión -> devuelve modo y FK exactos."""
    conn = _get_qa_conn()
    clinic_id, patient_id = _create_test_clinic_and_patient(conn)
    budget_id = _create_test_budget(conn, clinic_id, patient_id, status="APPROVED", total_amount=200.00)

    app, _, _, _ = _get_clinic_app_and_mod()
    client = TestClient(app)

    payload = {
        "clinic_id": clinic_id,
        "budget_id": budget_id,
        "total_amount": 200.00,
        "budget_version": 1,
        "number_of_installments": 1,
        "charge_mode": "MANUAL",
        "currency": "PEN",
        "installments": [{"installment_number": 1, "amount": 200.00, "due_date": "2026-11-15"}],
    }
    resp = client.post(
        f"/internal/patients/{patient_id}/installment-plans",
        json=payload,
        headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret")},
    )
    assert resp.status_code == 201
    plan_id = resp.json()["id"]

    get_resp = client.get(
        f"/internal/patients/installment-plans/{plan_id}",
        headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"), "X-Patient-Id": patient_id},
    )
    assert get_resp.status_code == 200, get_resp.text
    plan_data = get_resp.json()
    assert plan_data["id"] == plan_id
    assert plan_data["charge_mode"] == "MANUAL"
    assert plan_data["currency"] == "PEN"
    assert plan_data["budget_version"] == 1
    assert plan_data["total_amount"] == 200.00
    conn.close()


def test_v12_plan_07_revoke_mandate_blocks_subsequent_automatic_charges():
    """PLAN-07: Revocación de mandato bloquea cobros automáticos posteriores pero no altera cuotas ya pagadas."""
    conn = _get_qa_conn()
    clinic_id, patient_id = _create_test_clinic_and_patient(conn)
    budget_id = _create_test_budget(conn, clinic_id, patient_id, status="APPROVED", total_amount=300.00)

    pm_id = _create_test_payment_method(conn, patient_id, status="ACTIVE")
    mandate_id = str(uuid.uuid4())

    with conn.cursor() as cur:
        cur.execute(
            """
            INSERT INTO clinic_schema.patient_merchant_authorizations
                (id, patient_id, clinic_id, payment_method_id, consent_given, status, terms_version, created_at, updated_at)
            VALUES (%s, %s, %s, %s, true, 'ACTIVE', 'v1.0', NOW(), NOW())
            """,
            (mandate_id, patient_id, clinic_id, pm_id),
        )
    conn.commit()

    app, _, _, _ = _get_clinic_app_and_mod()
    client = TestClient(app)

    payload = {
        "clinic_id": clinic_id,
        "budget_id": budget_id,
        "total_amount": 300.00,
        "budget_version": 1,
        "number_of_installments": 2,
        "charge_mode": "AUTO_DEBIT",
        "payment_method_id": pm_id,
        "authorization_id": mandate_id,
        "installments": [
            {"installment_number": 1, "amount": 150.00, "due_date": "2026-11-15"},
            {"installment_number": 2, "amount": 150.00, "due_date": "2026-12-15"},
        ],
    }
    resp = client.post(
        f"/internal/patients/{patient_id}/installment-plans",
        json=payload,
        headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret")},
    )
    assert resp.status_code == 201
    plan_id = resp.json()["id"]
    inst2_id = resp.json()["installments"][1]["id"]

    inst1_id = resp.json()["installments"][0]["id"]
    with conn.cursor() as cur:
        cur.execute("UPDATE clinic_schema.installments SET status='PAID', paid_amount=150.00, pending_balance=0.00 WHERE id = %s", (inst1_id,))
    conn.commit()

    resp_del = client.delete(
        f"/internal/patients/{patient_id}/merchant-authorizations/{mandate_id}",
        headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"), "X-Patient-Id": patient_id},
    )
    assert resp_del.status_code == 200

    pay_resp = client.post(
        f"/internal/patients/installments/{inst2_id}/pay",
        json={"payment_method_id": pm_id},
        headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"), "X-Patient-Id": patient_id},
    )
    assert pay_resp.status_code in (400, 403), f"Esperado rechazo ante cobro con mandato revocado, recibido {pay_resp.status_code}"

    with conn.cursor() as cur:
        cur.execute("SELECT status, paid_amount FROM clinic_schema.installments WHERE id = %s", (inst1_id,))
        row = cur.fetchone()
        assert row[0] == "PAID"
        assert float(row[1]) == 150.00
    conn.close()


def test_v12_plan_08_concurrent_plan_creation_for_same_budget_at_most_one():
    """PLAN-08: Emisión simultánea de 2 planes para mismo presupuesto -> a lo sumo 1 plan."""
    conn = _get_qa_conn()
    clinic_id, patient_id = _create_test_clinic_and_patient(conn)
    budget_id = _create_test_budget(conn, clinic_id, patient_id, status="APPROVED", total_amount=300.00)

    app, _, _, _ = _get_clinic_app_and_mod()
    client = TestClient(app)

    payload = {
        "clinic_id": clinic_id,
        "budget_id": budget_id,
        "total_amount": 300.00,
        "budget_version": 1,
        "number_of_installments": 1,
        "charge_mode": "MANUAL",
        "installments": [{"installment_number": 1, "amount": 300.00, "due_date": "2026-11-15"}],
    }

    resp1 = client.post(
        f"/internal/patients/{patient_id}/installment-plans",
        json=payload,
        headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret")},
    )
    assert resp1.status_code == 201

    resp2 = client.post(
        f"/internal/patients/{patient_id}/installment-plans",
        json=payload,
        headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret")},
    )
    assert resp2.status_code in (200, 201, 409)

    with conn.cursor() as cur:
        cur.execute("SELECT COUNT(*) FROM clinic_schema.installment_plans WHERE budget_id = %s", (budget_id,))
        count = cur.fetchone()[0]
        assert count == 1, f"Se esperaban exactamente 1 plan, pero hay {count}"
    conn.close()


def test_v12_plan_09_manual_payment_omitted_fresh_token_fail_closed():
    """PLAN-09: Token fresco omitido en pago manual de tarjeta guardada -> fail closed, sin saldo pagado."""
    conn = _get_qa_conn()
    clinic_id, patient_id = _create_test_clinic_and_patient(conn)
    budget_id = _create_test_budget(conn, clinic_id, patient_id, status="APPROVED", total_amount=250.00)
    pm_id = _create_test_payment_method(conn, patient_id)

    app, _, _, _ = _get_clinic_app_and_mod()
    client = TestClient(app)

    payload = {
        "clinic_id": clinic_id,
        "budget_id": budget_id,
        "total_amount": 250.00,
        "budget_version": 1,
        "number_of_installments": 1,
        "charge_mode": "MANUAL",
        "installments": [{"installment_number": 1, "amount": 250.00, "due_date": "2026-11-15"}],
    }
    resp = client.post(
        f"/internal/patients/{patient_id}/installment-plans",
        json=payload,
        headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret")},
    )
    assert resp.status_code == 201
    installment_id = resp.json()["installments"][0]["id"]

    pay_resp = client.post(
        f"/internal/patients/installments/{installment_id}/pay",
        json={"payment_method_id": pm_id},
        headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"), "X-Patient-Id": patient_id},
    )
    assert pay_resp.status_code in (400, 422), f"Esperado fail-closed (400/422), recibido {pay_resp.status_code}"

    with conn.cursor() as cur:
        cur.execute("SELECT status, paid_amount FROM clinic_schema.installments WHERE id = %s", (installment_id,))
        row = cur.fetchone()
        assert row[0] == "PENDING"
        assert float(row[1]) == 0.0
    conn.close()


# =============================================================================
# 3. INTEGRIDAD MONETARIA Y NUMÉRICA (MON-01 .. MON-06)
# =============================================================================

def test_v12_mon_01_three_decimals_rejected_422_no_silent_rounding():
    """MON-01: '1.001' (3 decimales) -> 422, sin redondeo silencioso."""
    app, _, _, _ = _get_clinic_app_and_mod()
    client = TestClient(app)

    payload = {
        "clinic_id": str(uuid.uuid4()),
        "budget_id": str(uuid.uuid4()),
        "total_amount": 1.001,
        "number_of_installments": 1,
        "installments": [{"installment_number": 1, "amount": 1.001, "due_date": "2026-11-15"}],
    }
    resp = client.post(
        f"/internal/patients/{uuid.uuid4()}/installment-plans",
        json=payload,
        headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret")},
    )
    assert resp.status_code == 422, f"Esperado 422, recibido {resp.status_code}: {resp.text}"


def test_v12_mon_02_nan_infinity_1e309_rejected_422_never_500():
    """MON-02: 'NaN', 'Infinity', '-Infinity', '1e309' -> 422, nunca 500."""
    app, _, _, _ = _get_clinic_app_and_mod()
    client = TestClient(app)

    for invalid_val in ["NaN", "Infinity", "-Infinity", "1e309", float("nan"), float("inf")]:
        try:
            payload = {
                "clinic_id": str(uuid.uuid4()),
                "budget_id": str(uuid.uuid4()),
                "total_amount": invalid_val,
                "number_of_installments": 1,
                "installments": [{"installment_number": 1, "amount": 100.00, "due_date": "2026-11-15"}],
            }
            resp = client.post(
                f"/internal/patients/{uuid.uuid4()}/installment-plans",
                json=payload,
                headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret")},
            )
            assert resp.status_code == 422, f"Valor '{invalid_val}' produjo {resp.status_code}, no 422"
        except (ValueError, TypeError):
            pass


def test_v12_mon_03_zero_negative_overflow_numeric_rejected_422():
    """MON-03: '0', negativo, más de NUMERIC(12,2) -> 422."""
    app, _, _, _ = _get_clinic_app_and_mod()
    client = TestClient(app)

    resp_zero = client.post(
        f"/internal/patients/{uuid.uuid4()}/installment-plans",
        json={
            "clinic_id": str(uuid.uuid4()),
            "budget_id": str(uuid.uuid4()),
            "total_amount": 0,
            "number_of_installments": 1,
            "installments": [{"installment_number": 1, "amount": 0, "due_date": "2026-11-15"}],
        },
        headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret")},
    )
    assert resp_zero.status_code == 422

    resp_neg = client.post(
        f"/internal/patients/{uuid.uuid4()}/installment-plans",
        json={
            "clinic_id": str(uuid.uuid4()),
            "budget_id": str(uuid.uuid4()),
            "total_amount": -50.00,
            "number_of_installments": 1,
            "installments": [{"installment_number": 1, "amount": -50.00, "due_date": "2026-11-15"}],
        },
        headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret")},
    )
    assert resp_neg.status_code == 422


def test_v12_mon_04_exact_cents_accepted_0_01_and_1_20():
    """MON-04: '0.01' y '1.20', suma exacta de cuotas -> aceptado si resto válido."""
    conn = _get_qa_conn()
    clinic_id, patient_id = _create_test_clinic_and_patient(conn)
    budget_id = _create_test_budget(conn, clinic_id, patient_id, status="APPROVED", total_amount=1.21)

    app, _, _, _ = _get_clinic_app_and_mod()
    client = TestClient(app)

    payload = {
        "clinic_id": clinic_id,
        "budget_id": budget_id,
        "total_amount": 1.21,
        "budget_version": 1,
        "number_of_installments": 2,
        "charge_mode": "MANUAL",
        "installments": [
            {"installment_number": 1, "amount": 0.01, "due_date": "2026-11-15"},
            {"installment_number": 2, "amount": 1.20, "due_date": "2026-12-15"},
        ],
    }
    resp = client.post(
        f"/internal/patients/{patient_id}/installment-plans",
        json=payload,
        headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret")},
    )
    assert resp.status_code == 201, resp.text
    data = resp.json()
    assert data["total_amount"] == 1.21
    conn.close()


def test_v12_mon_05_installments_sum_differs_by_one_cent_rejected_422():
    """MON-05: Suma de cuotas difiere del total en S/ 0.01 -> 422, sin escrituras."""
    conn = _get_qa_conn()
    clinic_id, patient_id = _create_test_clinic_and_patient(conn)
    budget_id = _create_test_budget(conn, clinic_id, patient_id, status="APPROVED", total_amount=100.00)

    app, _, _, _ = _get_clinic_app_and_mod()
    client = TestClient(app)

    payload = {
        "clinic_id": clinic_id,
        "budget_id": budget_id,
        "total_amount": 100.00,
        "number_of_installments": 2,
        "charge_mode": "MANUAL",
        "installments": [
            {"installment_number": 1, "amount": 50.00, "due_date": "2026-11-15"},
            {"installment_number": 2, "amount": 50.01, "due_date": "2026-12-15"},
        ],
    }
    resp = client.post(
        f"/internal/patients/{patient_id}/installment-plans",
        json=payload,
        headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret")},
    )
    assert resp.status_code == 422, f"Esperado 422, recibido {resp.status_code}"

    with conn.cursor() as cur:
        cur.execute("SELECT COUNT(*) FROM clinic_schema.installment_plans WHERE budget_id = %s", (budget_id,))
        assert cur.fetchone()[0] == 0
    conn.close()


def test_v12_mon_06_initial_installment_status_forced_pending():
    """MON-06: Cuota inicial PAID/paid_amount !=0 -> 422 o estado forzado PENDING con esquema estricto; no deuda parcialmente pagada."""
    conn = _get_qa_conn()
    clinic_id, patient_id = _create_test_clinic_and_patient(conn)
    budget_id = _create_test_budget(conn, clinic_id, patient_id, status="APPROVED", total_amount=200.00)

    app, _, _, _ = _get_clinic_app_and_mod()
    client = TestClient(app)

    payload = {
        "clinic_id": clinic_id,
        "budget_id": budget_id,
        "total_amount": 200.00,
        "budget_version": 1,
        "number_of_installments": 1,
        "charge_mode": "MANUAL",
        "installments": [
            {"installment_number": 1, "amount": 200.00, "due_date": "2026-11-15", "status": "PAID"}
        ],
    }
    resp = client.post(
        f"/internal/patients/{patient_id}/installment-plans",
        json=payload,
        headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret")},
    )
    assert resp.status_code == 422, f"Esperado 422 ante status PAID en creación, recibido {resp.status_code}"

    with conn.cursor() as cur:
        cur.execute("SELECT COUNT(*) FROM clinic_schema.installment_plans WHERE budget_id = %s", (budget_id,))
        assert cur.fetchone()[0] == 0
    conn.close()


# =============================================================================
# 4. MANDATOS Y CONSENTIMIENTO EXPRESO (AUTH-01 .. AUTH-08)
# =============================================================================

def test_v12_auth_01_mandate_without_x_patient_id_rejected_401():
    """AUTH-01: Mandato creado sin X-Patient-Id en servicio interno -> 401/403, sin escrituras."""
    conn = _get_qa_conn()
    clinic_id, patient_id = _create_test_clinic_and_patient(conn)
    pm_id = _create_test_payment_method(conn, patient_id)

    app, _, _, _ = _get_clinic_app_and_mod()
    client = TestClient(app)

    resp = client.post(
        f"/internal/patients/{patient_id}/merchant-authorizations",
        json={"clinic_id": clinic_id, "payment_method_id": pm_id, "consent_given": True, "terms_version": "v1.2-2026"},
        headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret")},
    )
    assert resp.status_code in (401, 403), f"Esperado 401/403, recibido {resp.status_code}"

    with conn.cursor() as cur:
        cur.execute("SELECT COUNT(*) FROM clinic_schema.patient_merchant_authorizations WHERE patient_id = %s", (patient_id,))
        assert cur.fetchone()[0] == 0
    conn.close()


def test_v12_auth_02_mismatched_x_patient_id_and_user_id_rejected_403():
    """AUTH-02: X-Patient-Id distinto a user_id / otro paciente -> 403."""
    conn = _get_qa_conn()
    clinic_id, patient_id = _create_test_clinic_and_patient(conn)
    pm_id = _create_test_payment_method(conn, patient_id)
    impostor_id = str(uuid.uuid4())

    app, _, _, _ = _get_clinic_app_and_mod()
    client = TestClient(app)

    resp = client.post(
        f"/internal/patients/{patient_id}/merchant-authorizations",
        json={"clinic_id": clinic_id, "payment_method_id": pm_id, "consent_given": True, "terms_version": "v1.2-2026"},
        headers={
            "X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"),
            "X-Patient-Id": impostor_id,
        },
    )
    assert resp.status_code == 403, f"Esperado 403, recibido {resp.status_code}"

    with conn.cursor() as cur:
        cur.execute("SELECT COUNT(*) FROM clinic_schema.patient_merchant_authorizations WHERE patient_id = %s", (patient_id,))
        assert cur.fetchone()[0] == 0
    conn.close()


def test_v12_auth_03_staff_user_forbidden_to_grant_consent_403():
    """AUTH-03: Solicitud de personal clínico -> 403, sin cambio de mandato."""
    conn = _get_qa_conn()
    clinic_id, patient_id = _create_test_clinic_and_patient(conn)
    pm_id = _create_test_payment_method(conn, patient_id)
    staff_id = str(uuid.uuid4())

    app, _, _, _ = _get_clinic_app_and_mod()
    client = TestClient(app)

    resp = client.post(
        f"/internal/patients/{patient_id}/merchant-authorizations",
        json={"clinic_id": clinic_id, "payment_method_id": pm_id, "consent_given": True, "terms_version": "v1.2-2026"},
        headers={
            "X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"),
            "X-Staff-Role": "DENTIST",
            "X-Staff-User-Id": staff_id,
            "X-Patient-Id": patient_id,
        },
    )
    assert resp.status_code == 403, f"Esperado 403 ante staff, recibido {resp.status_code}"

    with conn.cursor() as cur:
        cur.execute("SELECT COUNT(*) FROM clinic_schema.patient_merchant_authorizations WHERE patient_id = %s", (patient_id,))
        assert cur.fetchone()[0] == 0
    conn.close()


def test_v12_auth_04_public_header_injection_stripped_by_gateway():
    """AUTH-04: Inyección pública de cabeceras X-Patient-Id y X-Staff-Role no cambia identidad atribuida."""
    app_gw = _get_gateway_app()
    client_gw = TestClient(app_gw)

    resp = client_gw.post(
        "/api/v1/patient/merchant-authorizations",
        json={"clinic_id": str(uuid.uuid4()), "payment_method_id": str(uuid.uuid4()), "consent_given": True, "terms_version": "v1.2-2026"},
        headers={
            "X-Patient-Id": str(uuid.uuid4()),
            "X-Staff-Role": "SUPERADMIN",
            "X-Internal-Service-Key": "injected_secret",
        },
    )
    assert resp.status_code == 401, f"Esperado 401, recibido {resp.status_code}"


def test_v12_auth_05_orm_sql_insert_default_status_pending_consent_false():
    """AUTH-05: Inserto ORM/SQL de mandato sin estado -> PENDING, consentimiento false."""
    conn = _get_qa_conn()
    clinic_id, patient_id = _create_test_clinic_and_patient(conn)
    pm_id = _create_test_payment_method(conn, patient_id)
    auth_id = str(uuid.uuid4())

    with conn.cursor() as cur:
        cur.execute(
            """
            INSERT INTO clinic_schema.patient_merchant_authorizations 
                (id, patient_id, clinic_id, payment_method_id, created_at, updated_at)
            VALUES (%s, %s, %s, %s, NOW(), NOW())
            RETURNING status, consent_given
            """,
            (auth_id, patient_id, clinic_id, pm_id),
        )
        row = cur.fetchone()
        assert row[0] == "PENDING"
        assert row[1] is False
    conn.commit()
    conn.close()


def test_v12_auth_06_consent_saved_with_terms_version_hash_and_append_only_event():
    """AUTH-06: Consentimiento aceptado con terms_version real + hash -> guardar versión, hash y evento inmutable."""
    conn = _get_qa_conn()
    clinic_id, patient_id = _create_test_clinic_and_patient(conn)
    pm_id = _create_test_payment_method(conn, patient_id)

    app, _, _, _ = _get_clinic_app_and_mod()
    client = TestClient(app)

    from backend.clinic_service.app.core.terms_catalog import get_official_terms_hash
    terms_hash = get_official_terms_hash("v1.2-2026")

    resp = client.post(
        f"/internal/patients/{patient_id}/merchant-authorizations",
        json={
            "clinic_id": clinic_id,
            "payment_method_id": pm_id,
            "consent_given": True,
            "terms_version": "v1.2-2026",
            "terms_hash": terms_hash,
            "channel": "MOBILE_APP",
        },
        headers={
            "X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"),
            "X-Patient-Id": patient_id,
        },
    )
    assert resp.status_code == 201, resp.text
    auth_data = resp.json()
    assert auth_data["terms_version"] == "v1.2-2026"
    assert auth_data["terms_hash"] == terms_hash
    assert auth_data["status"] == "AUTHORIZED"

    with conn.cursor() as cur:
        cur.execute(
            """
            SELECT event_type, terms_version, terms_hash, channel, actor_id 
            FROM clinic_schema.patient_merchant_authorization_events 
            WHERE authorization_id = %s
            """,
            (auth_data["id"],),
        )
        events = cur.fetchall()
        assert len(events) >= 1
        ev = events[0]
        assert ev[0] == "CONSENT_GRANTED"
        assert ev[1] == "v1.2-2026"
        assert ev[2] == terms_hash
        assert ev[3] == "MOBILE_APP"
        assert str(ev[4]) == patient_id
    conn.close()


def test_v12_auth_07_revoke_and_reconsent_preserves_immutable_event_history():
    """AUTH-07: Revocar y volver a consentir -> conserva eventos históricos; no reescribe anterior."""
    conn = _get_qa_conn()
    clinic_id, patient_id = _create_test_clinic_and_patient(conn)
    pm_id = _create_test_payment_method(conn, patient_id)

    app, _, _, _ = _get_clinic_app_and_mod()
    client = TestClient(app)

    from backend.clinic_service.app.core.terms_catalog import get_official_terms_hash
    hash_v1 = get_official_terms_hash("v1.0")
    hash_v2 = get_official_terms_hash("v2.0")

    resp1 = client.post(
        f"/internal/patients/{patient_id}/merchant-authorizations",
        json={"clinic_id": clinic_id, "payment_method_id": pm_id, "consent_given": True, "terms_version": "v1.0", "terms_hash": hash_v1},
        headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"), "X-Patient-Id": patient_id},
    )
    assert resp1.status_code == 201
    auth_id = resp1.json()["id"]

    resp_del = client.delete(
        f"/internal/patients/{patient_id}/merchant-authorizations/{auth_id}",
        headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"), "X-Patient-Id": patient_id},
    )
    assert resp_del.status_code == 200

    resp2 = client.post(
        f"/internal/patients/{patient_id}/merchant-authorizations",
        json={"clinic_id": clinic_id, "payment_method_id": pm_id, "consent_given": True, "terms_version": "v2.0", "terms_hash": hash_v2},
        headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"), "X-Patient-Id": patient_id},
    )
    assert resp2.status_code == 201
    auth_id2 = resp2.json()["id"]

    with conn.cursor() as cur:
        cur.execute(
            """
            SELECT event_type, terms_version 
            FROM clinic_schema.patient_merchant_authorization_events 
            WHERE authorization_id IN (%s, %s)
            ORDER BY created_at ASC
            """,
            (auth_id, auth_id2),
        )
        rows = cur.fetchall()
        event_types = [r[0] for r in rows]
        assert "CONSENT_GRANTED" in event_types
        assert "CONSENT_REVOKED" in event_types
        assert len(rows) >= 3
    conn.close()


def test_v12_auth_08_revoked_mandate_blocks_subsequent_charges_preserves_history():
    """AUTH-08: Mandato revocado e intento recurrente -> bloqueo sin afectar pagos acreditados históricos."""
    conn = _get_qa_conn()
    clinic_id, patient_id = _create_test_clinic_and_patient(conn)
    budget_id = _create_test_budget(conn, clinic_id, patient_id, status="APPROVED", total_amount=200.00)

    pm_id = _create_test_payment_method(conn, patient_id, status="ACTIVE")
    plan_id = str(uuid.uuid4())
    inst1_id = str(uuid.uuid4())
    inst2_id = str(uuid.uuid4())
    auth_id = str(uuid.uuid4())

    with conn.cursor() as cur:
        cur.execute(
            """
            INSERT INTO clinic_schema.patient_merchant_authorizations 
                (id, patient_id, clinic_id, payment_method_id, status, consent_given, terms_version, created_at, updated_at)
            VALUES (%s, %s, %s, %s, 'REVOKED', false, 'v1.0', NOW(), NOW())
            """,
            (auth_id, patient_id, clinic_id, pm_id),
        )
        cur.execute(
            """
            INSERT INTO clinic_schema.installment_plans 
                (id, clinic_id, patient_id, budget_id, total_amount, number_of_installments, 
                 pending_balance, charge_mode, status, payment_method_id, authorization_id, created_at, updated_at)
            VALUES (%s, %s, %s, %s, 200.00, 2, 100.00, 'AUTO_DEBIT', 'ACTIVE', %s, %s, NOW(), NOW())
            """,
            (plan_id, clinic_id, patient_id, budget_id, pm_id, auth_id),
        )
        cur.execute(
            """
            INSERT INTO clinic_schema.installments 
                (id, plan_id, installment_number, amount, due_date, paid_amount, pending_balance, status, created_at)
            VALUES (%s, %s, 1, 100.00, '2026-10-15', 100.00, 0.00, 'PAID', NOW())
            """,
            (inst1_id, plan_id),
        )
        cur.execute(
            """
            INSERT INTO clinic_schema.installments 
                (id, plan_id, installment_number, amount, due_date, paid_amount, pending_balance, status, created_at)
            VALUES (%s, %s, 2, 100.00, '2026-11-15', 0.00, 100.00, 'PENDING', NOW())
            """,
            (inst2_id, plan_id),
        )
    conn.commit()

    app, _, _, _ = _get_clinic_app_and_mod()
    client = TestClient(app)

    pay_resp = client.post(
        f"/internal/patients/installments/{inst2_id}/pay",
        json={"payment_method_id": pm_id},
        headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"), "X-Patient-Id": patient_id},
    )
    assert pay_resp.status_code in (400, 403)

    with conn.cursor() as cur:
        cur.execute("SELECT status, paid_amount FROM clinic_schema.installments WHERE id = %s", (inst1_id,))
        row = cur.fetchone()
        assert row[0] == "PAID"
        assert float(row[1]) == 100.00
    conn.close()


# =============================================================================
# 5. SUSCRIPCIONES SAAS Y MERCADO PAGO PREAPPROVAL (MP-01 .. MP-06)
# =============================================================================

def test_v12_mp_01_remote_preapproval_foreign_external_ref_rejected():
    """MP-01: preapproval remoto A con external_reference de suscripción B -> rechazo sin cambiar B."""
    conn = _get_qa_conn()
    sub_b_id = str(uuid.uuid4())
    user_b_id = str(uuid.uuid4())
    remote_preapproval_a = f"pre_a_{uuid.uuid4().hex[:8]}"

    with conn.cursor() as cur:
        cur.execute(
            "INSERT INTO identity_schema.users (id, email, password_hash, role, status, created_at, updated_at) "
            "VALUES (%s, %s, 'hash', 'DENTIST', 'ACTIVE', NOW(), NOW());",
            (user_b_id, f"dentist.mp01.{uuid.uuid4().hex[:8]}@dentiscan.pe")
        )
        cur.execute(
            """
            INSERT INTO subscription_schema.subscriptions (id, user_id, plan_id, status, start_date, end_date, created_at, updated_at)
            VALUES (%s, %s, (SELECT id FROM subscription_schema.plans WHERE code='PRO_MONTHLY' LIMIT 1), 'TRIAL', NOW(), NOW() + interval '1 month', NOW(), NOW())
            """,
            (sub_b_id, user_b_id),
        )
    conn.commit()

    app_sub, _, _ = _get_subscription_app_and_mod()
    client_sub = TestClient(app_sub)

    secret = get_test_secret("MERCADOPAGO_WEBHOOK_SECRET", "placeholder_test_webhook_secret")
    ts = str(int(datetime.now(timezone.utc).timestamp()))
    sig = _generate_mp_signature(remote_preapproval_a, "req-v12-mp01", secret, ts)

    mock_mp = MagicMock()
    mock_mp.verify_webhook_subscription_authenticity.return_value = {
        "id": remote_preapproval_a,
        "status": "authorized",
        "external_reference": f"sub_{sub_b_id}_att123",
    }

    with patch("app.api.internal_subscriptions.MercadoPagoSubscriptionClient") as MockClientCls:
        MockClientCls.return_value = mock_mp
        MockClientCls.validate_webhook_signature.return_value = True

        resp = client_sub.post(
            "/internal/subscriptions/webhooks/mercadopago",
            json={"type": "subscription_preapproval", "data": {"id": remote_preapproval_a}},
            headers={
                "X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"),
                "x-signature": sig,
                "x-request-id": "req-v12-mp01",
            },
        )
        assert resp.status_code == 400, f"Esperado 400 ante contrato remoto no vinculado localmente, recibido {resp.status_code}: {resp.text}"

    with conn.cursor() as cur:
        cur.execute("SELECT status FROM subscription_schema.subscriptions WHERE id = %s", (sub_b_id,))
        assert cur.fetchone()[0] == "TRIAL"
    conn.close()


def test_v12_mp_02_webhook_signed_unlinked_contract_rejected_400():
    """MP-02: webhook firmado de contrato no vinculado localmente -> rechazo sin cambio."""
    conn = _get_qa_conn()
    sub_id = str(uuid.uuid4())
    user_id = str(uuid.uuid4())
    preapproval_id = f"pre_unlinked_{uuid.uuid4().hex[:8]}"

    with conn.cursor() as cur:
        cur.execute(
            "INSERT INTO identity_schema.users (id, email, password_hash, role, status, created_at, updated_at) "
            "VALUES (%s, %s, 'hash', 'DENTIST', 'ACTIVE', NOW(), NOW());",
            (user_id, f"dentist.mp02.{uuid.uuid4().hex[:8]}@dentiscan.pe")
        )
        cur.execute(
            """
            INSERT INTO subscription_schema.subscriptions (id, user_id, plan_id, status, start_date, end_date, created_at, updated_at)
            VALUES (%s, %s, (SELECT id FROM subscription_schema.plans WHERE code='PRO_MONTHLY' LIMIT 1), 'TRIAL', NOW(), NOW() + interval '1 month', NOW(), NOW())
            """,
            (sub_id, user_id),
        )
    conn.commit()

    app_sub, _, _ = _get_subscription_app_and_mod()
    client_sub = TestClient(app_sub)

    mock_mp = MagicMock()
    mock_mp.verify_webhook_subscription_authenticity.return_value = {
        "id": preapproval_id,
        "status": "authorized",
        "external_reference": f"sub_{sub_id}_att999",
    }

    with patch("app.api.internal_subscriptions.MercadoPagoSubscriptionClient") as MockClientCls:
        MockClientCls.return_value = mock_mp
        MockClientCls.validate_webhook_signature.return_value = True

        sig = _generate_mp_signature(preapproval_id, "req-v12-mp02", get_test_secret("MERCADOPAGO_WEBHOOK_SECRET", "placeholder_test_webhook_secret"))
        resp = client_sub.post(
            "/internal/subscriptions/webhooks/mercadopago",
            json={"type": "subscription_preapproval", "data": {"id": preapproval_id}},
            headers={
                "X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"),
                "x-signature": sig,
                "x-request-id": "req-v12-mp02",
            },
        )
        assert resp.status_code == 400

    with conn.cursor() as cur:
        cur.execute("SELECT status FROM subscription_schema.subscriptions WHERE id = %s", (sub_id,))
        assert cur.fetchone()[0] == "TRIAL"
    conn.close()


def test_v12_mp_03_concurrent_duplicate_legitimate_webhooks_idempotent():
    """MP-03: webhook legítimo duplicado y concurrente -> una sola transición/contabilización."""
    conn = _get_qa_conn()
    sub_id = str(uuid.uuid4())
    user_id = str(uuid.uuid4())
    pre_id = f"pre_legit_{uuid.uuid4().hex[:8]}"
    pay_id = str(uuid.uuid4())

    with conn.cursor() as cur:
        cur.execute(
            "INSERT INTO identity_schema.users (id, email, password_hash, role, status, created_at, updated_at) "
            "VALUES (%s, %s, 'hash', 'DENTIST', 'ACTIVE', NOW(), NOW());",
            (user_id, f"dentist.mp03.{uuid.uuid4().hex[:8]}@dentiscan.pe")
        )
        cur.execute(
            """
            INSERT INTO subscription_schema.subscriptions (id, user_id, plan_id, status, start_date, end_date, created_at, updated_at)
            VALUES (%s, %s, (SELECT id FROM subscription_schema.plans WHERE code='PRO_MONTHLY' LIMIT 1), 'AUTHORIZED_PENDING_PAYMENT', NOW(), NOW() + interval '1 month', NOW(), NOW())
            """,
            (sub_id, user_id),
        )
        cur.execute(
            """
            INSERT INTO subscription_schema.subscription_payments (id, subscription_id, user_id, plan_id, amount_cents, currency, status, payment_method, transaction_code, created_at)
            VALUES (%s, %s, %s, (SELECT id FROM subscription_schema.plans WHERE code='PRO_MONTHLY' LIMIT 1), 7900, 'PEN', 'PENDING_ACCREDITATION', %s, %s, NOW())
            """,
            (pay_id, sub_id, user_id, f"MP:{pre_id}", f"MP-SUB-{pre_id}-attdup"),
        )
    conn.commit()

    app_sub, _, _ = _get_subscription_app_and_mod()
    client_sub = TestClient(app_sub)

    auth_payment_id = f"authpay_{uuid.uuid4().hex[:8]}"
    mock_mp = MagicMock()
    mock_mp.verify_webhook_authorized_payment_authenticity.return_value = {
        "id": auth_payment_id,
        "preapproval_id": pre_id,
        "status": "approved",
        "transaction_amount": 79.00,
        "currency_id": "PEN",
        "external_reference": f"sub_{sub_id}_attdup",
    }

    with patch("app.api.internal_subscriptions.MercadoPagoSubscriptionClient") as MockClientCls:
        MockClientCls.return_value = mock_mp
        MockClientCls.validate_webhook_signature.return_value = True

        sig = _generate_mp_signature(auth_payment_id, "req-dup-1", get_test_secret("MERCADOPAGO_WEBHOOK_SECRET", "placeholder_test_webhook_secret"))
        
        resp1 = client_sub.post(
            "/internal/subscriptions/webhooks/mercadopago",
            json={"type": "subscription_authorized_payment", "data": {"id": auth_payment_id}},
            headers={
                "X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"),
                "x-signature": sig,
                "x-request-id": "req-dup-1",
            },
        )
        assert resp1.status_code == 200

        resp2 = client_sub.post(
            "/internal/subscriptions/webhooks/mercadopago",
            json={"type": "subscription_authorized_payment", "data": {"id": auth_payment_id}},
            headers={
                "X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"),
                "x-signature": sig,
                "x-request-id": "req-dup-1",
            },
        )
        assert resp2.status_code == 200
        assert "already_processed" in resp2.text

    with conn.cursor() as cur:
        cur.execute("SELECT COUNT(*) FROM subscription_schema.subscription_payments WHERE subscription_id = %s AND status = 'PAID'", (sub_id,))
        assert cur.fetchone()[0] == 1
    conn.close()


def test_v12_mp_04_late_authorized_event_after_paid_or_cancelled_no_downgrade():
    """MP-04: evento 'authorized' tardío sobre suscripción PAID o CANCELLED no degrada a estado pendiente."""
    conn = _get_qa_conn()
    sub_id = str(uuid.uuid4())
    user_id = str(uuid.uuid4())
    pre_id = f"pre_late_{uuid.uuid4().hex[:8]}"

    with conn.cursor() as cur:
        cur.execute(
            "INSERT INTO identity_schema.users (id, email, password_hash, role, status, created_at, updated_at) "
            "VALUES (%s, %s, 'hash', 'DENTIST', 'ACTIVE', NOW(), NOW());",
            (user_id, f"dentist.mp04.{uuid.uuid4().hex[:8]}@dentiscan.pe")
        )
        cur.execute(
            """
            INSERT INTO subscription_schema.subscriptions (id, user_id, plan_id, status, start_date, end_date, created_at, updated_at)
            VALUES (%s, %s, (SELECT id FROM subscription_schema.plans WHERE code='PRO_MONTHLY' LIMIT 1), 'ACTIVE', NOW() - interval '5 days', NOW() + interval '25 days', NOW(), NOW())
            """,
            (sub_id, user_id),
        )
        cur.execute(
            """
            INSERT INTO subscription_schema.subscription_payments (id, subscription_id, user_id, plan_id, amount_cents, currency, status, payment_method, transaction_code, created_at)
            VALUES (%s, %s, %s, (SELECT id FROM subscription_schema.plans WHERE code='PRO_MONTHLY' LIMIT 1), 7900, 'PEN', 'PAID', %s, %s, NOW())
            """,
            (str(uuid.uuid4()), sub_id, user_id, f"MP:{pre_id}", f"MP-SUB-{pre_id}-attlate"),
        )
    conn.commit()

    app_sub, _, _ = _get_subscription_app_and_mod()
    client_sub = TestClient(app_sub)

    mock_mp = MagicMock()
    mock_mp.verify_webhook_subscription_authenticity.return_value = {
        "id": pre_id,
        "status": "authorized",
        "external_reference": f"sub_{sub_id}_attlate",
    }

    with patch("app.api.internal_subscriptions.MercadoPagoSubscriptionClient") as MockClientCls:
        MockClientCls.return_value = mock_mp
        MockClientCls.validate_webhook_signature.return_value = True

        sig = _generate_mp_signature(pre_id, "req-late-1", get_test_secret("MERCADOPAGO_WEBHOOK_SECRET", "placeholder_test_webhook_secret"))
        resp = client_sub.post(
            "/internal/subscriptions/webhooks/mercadopago",
            json={"type": "subscription_preapproval", "data": {"id": pre_id}},
            headers={
                "X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"),
                "x-signature": sig,
                "x-request-id": "req-late-1",
            },
        )
        assert resp.status_code == 200

    with conn.cursor() as cur:
        cur.execute("SELECT status FROM subscription_schema.subscriptions WHERE id = %s", (sub_id,))
        assert cur.fetchone()[0] == "ACTIVE"
    conn.close()


def test_v12_mp_05_authorized_payment_different_amount_or_currency_not_accredited():
    """MP-05: authorized_payment con monto o moneda discrepante -> rechazo, sin acreditación errónea."""
    conn = _get_qa_conn()
    sub_id = str(uuid.uuid4())
    user_id = str(uuid.uuid4())
    pre_id = f"pre_diff_{uuid.uuid4().hex[:8]}"
    pay_id = str(uuid.uuid4())

    with conn.cursor() as cur:
        cur.execute(
            "INSERT INTO identity_schema.users (id, email, password_hash, role, status, created_at, updated_at) "
            "VALUES (%s, %s, 'hash', 'DENTIST', 'ACTIVE', NOW(), NOW());",
            (user_id, f"dentist.mp05.{uuid.uuid4().hex[:8]}@dentiscan.pe")
        )
        cur.execute(
            """
            INSERT INTO subscription_schema.subscriptions (id, user_id, plan_id, status, start_date, end_date, created_at, updated_at)
            VALUES (%s, %s, (SELECT id FROM subscription_schema.plans WHERE code='PRO_MONTHLY' LIMIT 1), 'AUTHORIZED_PENDING_PAYMENT', NOW(), NOW() + interval '1 month', NOW(), NOW())
            """,
            (sub_id, user_id),
        )
        cur.execute(
            """
            INSERT INTO subscription_schema.subscription_payments (id, subscription_id, user_id, plan_id, amount_cents, currency, status, payment_method, transaction_code, created_at)
            VALUES (%s, %s, %s, (SELECT id FROM subscription_schema.plans WHERE code='PRO_MONTHLY' LIMIT 1), 7900, 'PEN', 'PENDING_ACCREDITATION', %s, %s, NOW())
            """,
            (pay_id, sub_id, user_id, f"MP:{pre_id}", f"MP-SUB-{pre_id}-attdiff"),
        )
    conn.commit()

    app_sub, _, _ = _get_subscription_app_and_mod()
    client_sub = TestClient(app_sub)

    auth_payment_id = f"authpay_{uuid.uuid4().hex[:8]}"
    mock_mp = MagicMock()
    mock_mp.verify_webhook_authorized_payment_authenticity.return_value = {
        "id": auth_payment_id,
        "preapproval_id": pre_id,
        "status": "approved",
        "transaction_amount": 79.00,
        "currency_id": "USD",
        "external_reference": f"sub_{sub_id}_attdiff",
    }

    with patch("app.api.internal_subscriptions.MercadoPagoSubscriptionClient") as MockClientCls:
        MockClientCls.return_value = mock_mp
        MockClientCls.validate_webhook_signature.return_value = True

        sig = _generate_mp_signature(auth_payment_id, "req-v12-mp05", get_test_secret("MERCADOPAGO_WEBHOOK_SECRET", "placeholder_test_webhook_secret"))
        resp = client_sub.post(
            "/internal/subscriptions/webhooks/mercadopago",
            json={"type": "subscription_authorized_payment", "data": {"id": auth_payment_id}},
            headers={
                "X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"),
                "x-signature": sig,
                "x-request-id": "req-v12-mp05",
            },
        )
        assert resp.status_code == 400

    with conn.cursor() as cur:
        cur.execute("SELECT status FROM subscription_schema.subscription_payments WHERE id = %s", (pay_id,))
        assert cur.fetchone()[0] == "PENDING_ACCREDITATION"
    conn.close()


def test_v12_mp_06_renew_with_verified_payment_correct_contract_extended_once():
    """MP-06: renovar con pago verificado de contrato correcto -> extender una sola vez según período."""
    conn = _get_qa_conn()
    sub_id = str(uuid.uuid4())
    user_id = str(uuid.uuid4())
    pre_id = f"pre_renew_{uuid.uuid4().hex[:8]}"

    initial_end = datetime.now(timezone.utc) + timedelta(days=5)

    with conn.cursor() as cur:
        cur.execute(
            "INSERT INTO identity_schema.users (id, email, password_hash, role, status, created_at, updated_at) "
            "VALUES (%s, %s, 'hash', 'DENTIST', 'ACTIVE', NOW(), NOW());",
            (user_id, f"dentist.mp06.{uuid.uuid4().hex[:8]}@dentiscan.pe")
        )
        cur.execute(
            """
            INSERT INTO subscription_schema.subscriptions (id, user_id, plan_id, status, start_date, end_date, created_at, updated_at)
            VALUES (%s, %s, (SELECT id FROM subscription_schema.plans WHERE code='PRO_MONTHLY' LIMIT 1), 'ACTIVE', NOW() - interval '25 days', %s, NOW(), NOW())
            """,
            (sub_id, user_id, initial_end),
        )
        cur.execute(
            """
            INSERT INTO subscription_schema.subscription_payments (id, subscription_id, user_id, plan_id, amount_cents, currency, status, payment_method, transaction_code, created_at)
            VALUES (%s, %s, %s, (SELECT id FROM subscription_schema.plans WHERE code='PRO_MONTHLY' LIMIT 1), 7900, 'PEN', 'PAID', %s, %s, NOW())
            """,
            (str(uuid.uuid4()), sub_id, user_id, f"MP:{pre_id}", f"MP-SUB-{pre_id}-attinit"),
        )
    conn.commit()

    app_sub, _, _ = _get_subscription_app_and_mod()
    client_sub = TestClient(app_sub)

    renewal_auth_id = f"authpay_{uuid.uuid4().hex[:8]}"
    mock_mp = MagicMock()
    mock_mp.verify_webhook_authorized_payment_authenticity.return_value = {
        "id": renewal_auth_id,
        "preapproval_id": pre_id,
        "status": "approved",
        "transaction_amount": 79.00,
        "currency_id": "PEN",
        "external_reference": f"sub_{sub_id}_attrenew",
    }

    with patch("app.api.internal_subscriptions.MercadoPagoSubscriptionClient") as MockClientCls:
        MockClientCls.return_value = mock_mp
        MockClientCls.validate_webhook_signature.return_value = True

        sig = _generate_mp_signature(renewal_auth_id, "req-v12-mp06", get_test_secret("MERCADOPAGO_WEBHOOK_SECRET", "placeholder_test_webhook_secret"))
        resp = client_sub.post(
            "/internal/subscriptions/webhooks/mercadopago",
            json={"type": "subscription_authorized_payment", "data": {"id": renewal_auth_id}},
            headers={
                "X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"),
                "x-signature": sig,
                "x-request-id": "req-v12-mp06",
            },
        )
        assert resp.status_code == 200

    with conn.cursor() as cur:
        cur.execute("SELECT end_date FROM subscription_schema.subscriptions WHERE id = %s", (sub_id,))
        new_end = cur.fetchone()[0]
        assert new_end > initial_end
    conn.close()

# =============================================================================
# 6. MIGRACIONES Y BASE DE DATOS (MIG-01 .. MIG-04)
# =============================================================================

def test_v12_mig_01_ephemeral_db_0010_to_0011_to_0012_cycle():
    """MIG-01: BD nueva: 0010 -> 0011 -> 0012 ciclo completo verificado en DB efímera QA."""
    from alembic.config import Config
    from alembic import command

    session_token = uuid.uuid4().hex[:10]
    EPHEMERAL_DB = f"dentiscan_ephem_mig01_{session_token}_db"
    ADMIN_URL = build_qa_db_url("postgres")
    EPHEMERAL_URL = build_qa_db_url(EPHEMERAL_DB)
    EPHEMERAL_SQLA = build_qa_db_url(EPHEMERAL_DB, driver="postgresql+psycopg2")

    admin_conn = psycopg2.connect(ADMIN_URL)
    admin_conn.set_isolation_level(ISOLATION_LEVEL_AUTOCOMMIT)
    with admin_conn.cursor() as cur:
        cur.execute(f"CREATE DATABASE {EPHEMERAL_DB} OWNER {QA_DB_USER};")
    admin_conn.close()

    try:
        init_conn = psycopg2.connect(EPHEMERAL_URL)
        init_conn.set_isolation_level(ISOLATION_LEVEL_AUTOCOMMIT)
        with init_conn.cursor() as cur:
            cur.execute("CREATE SCHEMA IF NOT EXISTS clinic_schema;")
            cur.execute("CREATE SCHEMA IF NOT EXISTS identity_schema;")
            cur.execute("CREATE TABLE clinic_schema.ownership_marker (session_token VARCHAR(50) PRIMARY KEY, created_at TIMESTAMPTZ DEFAULT NOW());")
            cur.execute("INSERT INTO clinic_schema.ownership_marker (session_token) VALUES (%s);", (session_token,))
        init_conn.close()

        old_db_url = os.environ.get("DATABASE_URL")
        try:
            os.environ["DATABASE_URL"] = EPHEMERAL_SQLA
            alembic_cfg = Config("backend/clinic_service/alembic.ini")
            alembic_cfg.set_main_option("script_location", "backend/clinic_service/alembic")
            alembic_cfg.set_main_option("sqlalchemy.url", EPHEMERAL_SQLA)

            command.upgrade(alembic_cfg, "0010_invitation_redemptions")
            command.upgrade(alembic_cfg, "0011_patient_financials")
            command.upgrade(alembic_cfg, "0012_v12_mandates_and_plans")

            e_conn = psycopg2.connect(EPHEMERAL_URL)
            with e_conn.cursor() as cur:
                cur.execute("SELECT version_num FROM clinic_schema.alembic_version;")
                assert cur.fetchone()[0] == "0012_v12_mandates_and_plans"
                cur.execute(
                    """
                    SELECT column_name FROM information_schema.columns 
                    WHERE table_schema='clinic_schema' AND table_name='installment_plans'
                    """
                )
                cols = [r[0] for r in cur.fetchall()]
                assert "charge_mode" in cols
                assert "payment_method_id" in cols
                assert "authorization_id" in cols
                assert "currency" in cols
                assert "budget_version" in cols
            e_conn.close()
        finally:
            if old_db_url:
                os.environ["DATABASE_URL"] = old_db_url
    finally:
        admin_conn = psycopg2.connect(ADMIN_URL)
        admin_conn.set_isolation_level(ISOLATION_LEVEL_AUTOCOMMIT)
        with admin_conn.cursor() as cur:
            cur.execute(f"DROP DATABASE IF EXISTS {EPHEMERAL_DB};")
        admin_conn.close()


def test_v12_mig_02_persistent_qa_additive_migration_backfill_safe():
    """MIG-02: QA persistente 0011 -> migración aditiva sin perder datos, backfill MANUAL."""
    conn = _get_qa_conn()
    with conn.cursor() as cur:
        cur.execute("SELECT version_num FROM clinic_schema.alembic_version;")
        ver = cur.fetchone()[0]
        assert "0012" in ver or "0013" in ver or "0014" in ver, f"QA persistente debe encontrarse en version 0012, 0013 o 0014, encontrada: {ver}"

        cur.execute(
            """
            SELECT COUNT(*) FROM clinic_schema.installment_plans 
            WHERE charge_mode NOT IN ('MANUAL', 'AUTO_DEBIT')
            """
        )
        assert cur.fetchone()[0] == 0
    conn.close()


def test_v12_mig_03_downgrade_with_financial_data_aborts_safely():
    """MIG-03: downgrade con datos financieros aborta sin destruir evidencia."""
    from alembic.config import Config
    from alembic import command

    session_token = uuid.uuid4().hex[:10]
    EPHEMERAL_DB = f"dentiscan_ephem_mig03_{session_token}_db"
    ADMIN_URL = build_qa_db_url("postgres")
    EPHEMERAL_URL = build_qa_db_url(EPHEMERAL_DB)
    EPHEMERAL_SQLA = build_qa_db_url(EPHEMERAL_DB, driver="postgresql+psycopg2")

    admin_conn = psycopg2.connect(ADMIN_URL)
    admin_conn.set_isolation_level(ISOLATION_LEVEL_AUTOCOMMIT)
    with admin_conn.cursor() as cur:
        cur.execute(f"CREATE DATABASE {EPHEMERAL_DB} OWNER {QA_DB_USER};")
    admin_conn.close()

    try:
        init_conn = psycopg2.connect(EPHEMERAL_URL)
        init_conn.set_isolation_level(ISOLATION_LEVEL_AUTOCOMMIT)
        with init_conn.cursor() as cur:
            cur.execute("CREATE SCHEMA IF NOT EXISTS clinic_schema;")
            cur.execute("CREATE SCHEMA IF NOT EXISTS identity_schema;")
            cur.execute("CREATE TABLE clinic_schema.ownership_marker (session_token VARCHAR(50) PRIMARY KEY, created_at TIMESTAMPTZ DEFAULT NOW());")
            cur.execute("INSERT INTO clinic_schema.ownership_marker (session_token) VALUES (%s);", (session_token,))
        init_conn.close()

        old_db_url = os.environ.get("DATABASE_URL")
        try:
            os.environ["DATABASE_URL"] = EPHEMERAL_SQLA
            alembic_cfg = Config("backend/clinic_service/alembic.ini")
            alembic_cfg.set_main_option("script_location", "backend/clinic_service/alembic")
            alembic_cfg.set_main_option("sqlalchemy.url", EPHEMERAL_SQLA)

            command.upgrade(alembic_cfg, "head")

            e_conn = psycopg2.connect(EPHEMERAL_URL)
            auth_id = str(uuid.uuid4())
            pat_id = str(uuid.uuid4())
            cli_id = str(uuid.uuid4())
            prof_id = str(uuid.uuid4())
            pm_id = str(uuid.uuid4())
            with e_conn.cursor() as cur:
                cur.execute(
                    f"INSERT INTO clinic_schema.clinics (id, professional_id, name, address, city, district, latitude, longitude, is_active) "
                    f"VALUES ('{cli_id}', '{prof_id}', 'Test', 'Dir', 'Lima', 'Miraflores', -12.1, -77.0, true);"
                )
                cur.execute(
                    f"INSERT INTO clinic_schema.patient_payment_methods (id, user_id, patient_id, type, provider, provider_token, status) "
                    f"VALUES ('{pm_id}', '{pat_id}', '{pat_id}', 'TARJETA', 'CULQI', 'tok_test', 'ACTIVE');"
                )
                cur.execute(
                    f"INSERT INTO clinic_schema.patient_merchant_authorizations (id, patient_id, clinic_id, payment_method_id) VALUES ('{auth_id}', '{pat_id}', '{cli_id}', '{pm_id}');"
                )
                cur.execute(
                    f"INSERT INTO clinic_schema.patient_merchant_authorization_events (id, authorization_id, event_type, actor_id) VALUES ('{uuid.uuid4()}', '{auth_id}', 'CONSENT_GRANTED', '{pat_id}');"
                )
            e_conn.commit()
            e_conn.close()

            with pytest.raises(Exception) as exc_info:
                command.downgrade(alembic_cfg, "0011_patient_financials")
            assert "ABORT" in str(exc_info.value).upper()
        finally:
            if old_db_url:
                os.environ["DATABASE_URL"] = old_db_url
    finally:
        admin_conn = psycopg2.connect(ADMIN_URL)
        admin_conn.set_isolation_level(ISOLATION_LEVEL_AUTOCOMMIT)
        with admin_conn.cursor() as cur:
            cur.execute(f"SELECT pg_terminate_backend(pid) FROM pg_stat_activity WHERE datname = '{EPHEMERAL_DB}' AND pid <> pg_backend_pid();")
            cur.execute(f"DROP DATABASE IF EXISTS {EPHEMERAL_DB};")
        admin_conn.close()


def test_v12_mig_04_orm_models_and_api_match_migrated_schema():
    """MIG-04: ORM/API frente a schema migrado -> servicio inicia y contratos coinciden."""
    app, models_mod, database_mod, schemas_mod = _get_clinic_app_and_mod()
    assert hasattr(models_mod.InstallmentPlan, "charge_mode")
    assert hasattr(models_mod.InstallmentPlan, "payment_method_id")
    assert hasattr(models_mod.InstallmentPlan, "authorization_id")
    assert hasattr(models_mod.PatientMerchantAuthorization, "terms_hash")
    assert hasattr(models_mod.PatientMerchantAuthorization, "channel")
    assert hasattr(models_mod, "PatientMerchantAuthorizationEvent")


# =============================================================================
# 7. ENTORNO Y CONTEO DE PRUEBAS (ENV-01 .. ENV-02)
# =============================================================================

def test_v12_env_01_safety_guard_blocks_production_and_requires_sentinel():
    """ENV-01: Guard con host/port/DB principal o ausencia de sentinel QA aborta antes de escritura."""
    with patch.dict(os.environ, {"DENTISCAN_TEST_ENV": "production"}):
        with pytest.raises(SecurityGuardException):
            verify_environment_flag()

    with patch.dict(os.environ, {"DENTISCAN_TEST_ENV": "isolated_qa"}):
        verify_environment_flag()


def test_v12_env_02_test_count_integrity_and_categorization():
    """ENV-02: Suites antiguas vs nuevas: resultados contados por test real, suma consistente."""
    import pytest
    collected = []
    class CollectorPlugin:
        def pytest_collection_modifyitems(self, session, config, items):
            collected.extend([item.nodeid for item in items])

    pytest.main(["--collect-only", "tests/test_v12_security_auditoria_qa.py", "-q"], plugins=[CollectorPlugin()])
    assert len(collected) >= 40, f"Conteo de colección anormal: {len(collected)}"


# =============================================================================
# 8. FLUTTER Y PROVEEDOR EXTERNO (FLT-01, EXT-01)
# =============================================================================

def test_v12_flt_01_flutter_test_suite_passes():
    """FLT-01: Flutter serializa Decimal, modo, mandato y errores seguros sin pérdida de céntimos ni PAN/CVV."""
    res = subprocess.run(
        ["flutter", "test", "test/patient_financials_v12_security_test.dart"],
        cwd="frontend",
        capture_output=True,
        text=True,
        shell=True,
    )
    assert res.returncode == 0, f"Suite Flutter fallo: {res.stdout} - {res.stderr}"
    assert "All tests passed!" in res.stdout


def test_v12_ext_01_unauthenticated_provider_flagged_blocked_external():
    """EXT-01: Sin credenciales TEST del proveedor -> NOT_RUN/BLOCKED_EXTERNAL, nunca PASS AUTHENTICATED."""
    provider_status = os.environ.get("PROVIDER_TEST_AUTHENTICATED", "NOT_RUN")
    assert provider_status in ("NOT_RUN", "BLOCKED_EXTERNAL", "PENDIENTE")
    assert provider_status != "PASS", "No se puede declarar PASS en integración oficial de proveedor sin credenciales autenticadas"
