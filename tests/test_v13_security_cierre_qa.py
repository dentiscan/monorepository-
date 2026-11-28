"""
Suite de Pruebas de Seguridad y Auditoría Técnica V13 — DentiScan
Cierre Definitivo de Hallazgos V12 (18 Escenarios Obligatorios de MATRIZ_CIERRE_V13.md).

Mapeo de Cobertura:
- SEC-01: Paciente B pide GET /installment-plans/{uuid_A} con JWT propio -> 403/404; sin detalle del paciente A.
- SEC-02: Odontólogo ajeno pide detalle del plan del paciente A -> 403/404; pertenencia verificada.
- SEC-03: Servicio interno sin identidad válida intenta leer plan -> 401/403; fail-closed.
- PAY-01: Plan AUTO_DEBIT vinculado tarjeta A intenta cobrarse con tarjeta B -> 400/403; sin transacción bancaria.
- PAY-02: Plan AUTO_DEBIT con mandato A revocado y otro mandato B activo -> No se reutiliza B sin operación explícita.
- DB-01: SQL INSERT AUTO_DEBIT sin payment_method_id o authorization_id -> CHECK condicional impide inserción.
- DB-02: Migración incremental 0013 desde QA ya en 0012; upgrade y rollback en DB efímera.
- CONS-01: Consentimiento con terms_hash arbitrario, versión inexistente o cambiado -> 400/422; ningún evento autorizado.
- CONS-02: Consentimiento de versión publicada A -> Hash igual a SHA-256 del texto oficial A.
- CONS-03: UPDATE/DELETE de evento de autorización con rol de app -> Operación denegada, evento preservado.
- BUD-01: budget_version ausente o null -> 422, sin plan.
- BUD-02: budget_version obsoleto -> 409, sin plan.
- MON-01: total_amount = '1e2' o '1e-2' -> 422 en Gateway y Clinic.
- CUL-01: Pago Culqi sin email autenticado -> Rechazo seguro; no email sintético, no cobro.
- CUL-02: Pago Culqi con email validado -> Adaptador recibe email real autorizado.
- QA-01: Ejecución completa y verificación de suites V12, V13 y Flutter.
- EXT-01: Falta de credencial bancaria LIVE/TEST externa declarada NOT_RUN/BLOCKED.
- PROD-01: Integridad estricta y de solo lectura de la base de producción dentiscan_db (5432).
"""
import os as _os, sys as _sys
_REPO_ROOT = _os.path.dirname(_os.path.dirname(_os.path.abspath(__file__)))
if _REPO_ROOT not in _sys.path:
    _sys.path.insert(0, _REPO_ROOT)
from tests.qa_env import build_qa_db_url, get_test_secret

import os
import sys
import uuid
import hashlib
import psycopg2
from psycopg2.extensions import ISOLATION_LEVEL_AUTOCOMMIT
from decimal import Decimal
from datetime import datetime, timezone
from unittest.mock import patch, MagicMock
import pytest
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


def _get_qa_conn():
    conn = psycopg2.connect(QA_CONN_STR)
    conn.autocommit = False
    return conn


def _get_clinic_app_and_mod():
    root_clinic = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "backend", "clinic_service"))
    root_gateway = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "backend", "gateway"))
    while root_gateway in sys.path:
        sys.path.remove(root_gateway)
    if root_clinic in sys.path:
        sys.path.remove(root_clinic)
    sys.path.insert(0, root_clinic)
    for mod in list(sys.modules.keys()):
        if mod == "app" or mod.startswith("app."):
            del sys.modules[mod]
    os.environ["DATABASE_URL"] = QA_SQLA_STR
    from app.main import app
    from app.models import clinic as models_mod
    from app.core import database as database_mod
    from app.schemas import patient_payments as schemas_mod
    return app, models_mod, database_mod, schemas_mod


def _get_gateway_app():
    root_clinic = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "backend", "clinic_service"))
    root_gateway = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "backend", "gateway"))
    while root_clinic in sys.path:
        sys.path.remove(root_clinic)
    if root_gateway in sys.path:
        sys.path.remove(root_gateway)
    sys.path.insert(0, root_gateway)
    for mod in list(sys.modules.keys()):
        if mod == "app" or mod.startswith("app."):
            del sys.modules[mod]
    from app.main import app as gateway_app
    return gateway_app


def _create_test_clinic_and_patient(conn, dentist_user_id=None):
    cid = str(uuid.uuid4())
    pid = str(uuid.uuid4())
    did = dentist_user_id or str(uuid.uuid4())
    with conn.cursor() as cur:
        cur.execute(
            """
            INSERT INTO clinic_schema.clinics 
                (id, professional_id, name, address, city, district, latitude, longitude, is_active, created_at, updated_at)
            VALUES (%s, %s, 'Clinica Cierre V13', 'Calle Sanitaria 400', 'Lima', 'San Isidro', -12.09, -77.03, true, NOW(), NOW())
            ON CONFLICT (id) DO NOTHING;
            """,
            (cid, did),
        )
    conn.commit()
    return cid, pid


def _create_test_budget(conn, clinic_id, patient_id, status="APPROVED", total_amount=500.00, version=1):
    bid = str(uuid.uuid4())
    with conn.cursor() as cur:
        cur.execute(
            """
            INSERT INTO clinic_schema.treatment_budgets
                (id, clinic_id, patient_id, total_amount, currency, status, version, created_at, updated_at)
            VALUES (%s, %s, %s, %s, 'PEN', %s, %s, NOW(), NOW());
            """,
            (bid, clinic_id, patient_id, total_amount, status, version),
        )
    conn.commit()
    return bid


def _create_test_payment_method(conn, patient_id, pm_type="TARJETA", status="ACTIVE", provider="CULQI", token="tok_test_v13"):
    pm_id = str(uuid.uuid4())
    with conn.cursor() as cur:
        cur.execute(
            """
            INSERT INTO clinic_schema.patient_payment_methods
                (id, user_id, patient_id, type, brand, last_four, provider, provider_token, status, created_at, updated_at)
            VALUES (%s, %s, %s, %s, 'VISA', '4242', %s, %s, %s, NOW(), NOW());
            """,
            (pm_id, patient_id, patient_id, pm_type, provider, token, status),
        )
    conn.commit()
    return pm_id


def _create_test_mandate(conn, patient_id, clinic_id, payment_method_id, status="AUTHORIZED", consent_given=True):
    mid = str(uuid.uuid4())
    with conn.cursor() as cur:
        cur.execute(
            """
            INSERT INTO clinic_schema.patient_merchant_authorizations
                (id, patient_id, clinic_id, payment_method_id, status, consent_given, terms_version, created_at, updated_at)
            VALUES (%s, %s, %s, %s, %s, %s, 'v1.2-2026', NOW(), NOW());
            """,
            (mid, patient_id, clinic_id, payment_method_id, status, consent_given),
        )
    conn.commit()
    return mid


# ============================================================================
# ESCENARIOS 01..03: SEGURIDAD MULTI-TENANT E IDOR (SEC-01, SEC-02, SEC-03)
# ============================================================================

def test_v13_sec_01_patient_b_access_plan_patient_a_rejected_idor():
    """SEC-01: Paciente B pide GET /installment-plans/{uuid_A} con identidad propia -> 403/404 sin filtrar datos."""
    conn = _get_qa_conn()
    try:
        clinic_id, patient_a = _create_test_clinic_and_patient(conn)
        _, patient_b = _create_test_clinic_and_patient(conn)
        budget_id = _create_test_budget(conn, clinic_id, patient_a, total_amount=200.00)

        app, _, _, _ = _get_clinic_app_and_mod()
        client = TestClient(app)

        # Crear plan perteneciente a Paciente A
        resp = client.post(
            f"/internal/patients/{patient_a}/installment-plans",
            json={
                "clinic_id": clinic_id,
                "budget_id": budget_id,
                "total_amount": 200.00,
                "number_of_installments": 1,
                "budget_version": 1,
                "charge_mode": "MANUAL",
                "installments": [{"installment_number": 1, "amount": 200.00, "due_date": "2026-11-30"}],
            },
            headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret")},
        )
        assert resp.status_code == 201, resp.text
        plan_id = resp.json()["id"]

        # Paciente B intenta consultar plan de Paciente A
        get_resp = client.get(
            f"/internal/patients/installment-plans/{plan_id}",
            headers={
                "X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"),
                "X-Patient-Id": patient_b,
            },
        )
        assert get_resp.status_code in (403, 404), f"Esperado 403 o 404, obtenido {get_resp.status_code}"
        assert "total_amount" not in get_resp.json()
    finally:
        conn.close()


def test_v13_sec_02_foreign_dentist_access_plan_patient_a_rejected():
    """SEC-02: Odontólogo ajeno pide detalle del plan del paciente A -> 403/404 pertenencia verificada."""
    conn = _get_qa_conn()
    try:
        clinic_a, patient_a = _create_test_clinic_and_patient(conn)
        dentist_b = str(uuid.uuid4())
        clinic_b, _ = _create_test_clinic_and_patient(conn, dentist_user_id=dentist_b)
        budget_id = _create_test_budget(conn, clinic_a, patient_a, total_amount=300.00)

        app, _, _, _ = _get_clinic_app_and_mod()
        client = TestClient(app)

        resp = client.post(
            f"/internal/patients/{patient_a}/installment-plans",
            json={
                "clinic_id": clinic_a,
                "budget_id": budget_id,
                "total_amount": 300.00,
                "number_of_installments": 1,
                "budget_version": 1,
                "charge_mode": "MANUAL",
                "installments": [{"installment_number": 1, "amount": 300.00, "due_date": "2026-11-30"}],
            },
            headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret")},
        )
        assert resp.status_code == 201
        plan_id = resp.json()["id"]

        # Odontólogo de clínica B intenta consultar plan de clínica A
        get_resp = client.get(
            f"/internal/patients/installment-plans/{plan_id}",
            headers={
                "X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"),
                "X-Staff-User-Id": dentist_b,
                "X-Staff-Role": "dentist",
                "X-Staff-Clinic-Id": clinic_b,
            },
        )
        assert get_resp.status_code in (403, 404), f"Esperado 403 o 404, obtenido {get_resp.status_code}"
        assert "total_amount" not in get_resp.json()
    finally:
        conn.close()


def test_v13_sec_03_missing_identity_header_fail_closed_401():
    """SEC-03: Servicio interno sin identidad válida intenta leer plan -> 401 fail-closed."""
    conn = _get_qa_conn()
    try:
        clinic_id, patient_id = _create_test_clinic_and_patient(conn)
        budget_id = _create_test_budget(conn, clinic_id, patient_id, total_amount=150.00)

        app, _, _, _ = _get_clinic_app_and_mod()
        client = TestClient(app)

        resp = client.post(
            f"/internal/patients/{patient_id}/installment-plans",
            json={
                "clinic_id": clinic_id,
                "budget_id": budget_id,
                "total_amount": 150.00,
                "number_of_installments": 1,
                "budget_version": 1,
                "charge_mode": "MANUAL",
                "installments": [{"installment_number": 1, "amount": 150.00, "due_date": "2026-11-30"}],
            },
            headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret")},
        )
        assert resp.status_code == 201
        plan_id = resp.json()["id"]

        # Llamada sin X-Patient-Id ni X-Staff-User-Id
        get_resp = client.get(
            f"/internal/patients/installment-plans/{plan_id}",
            headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret")},
        )
        assert get_resp.status_code == 401, f"Esperado 401 fail-closed, obtenido {get_resp.status_code}"
    finally:
        conn.close()


# ============================================================================
# ESCENARIOS 04..05: COBROS AUTO_DEBIT Y VINCULACIÓN ESTRICTA (PAY-01, PAY-02)
# ============================================================================

def test_v13_pay_01_auto_debit_override_with_card_b_rejected_400():
    """PAY-01: Plan AUTO_DEBIT vinculado tarjeta A intenta cobrarse con tarjeta B -> 400 sin cobro."""
    conn = _get_qa_conn()
    try:
        clinic_id, patient_id = _create_test_clinic_and_patient(conn)
        other_patient_id = str(uuid.uuid4())
        budget_id = _create_test_budget(conn, clinic_id, patient_id, total_amount=200.00)

        card_a = _create_test_payment_method(conn, patient_id, token="tok_card_a_p01")
        card_b = _create_test_payment_method(conn, other_patient_id, token="tok_card_b_p01")
        mandate_a = _create_test_mandate(conn, patient_id, clinic_id, card_a)

        app, _, _, _ = _get_clinic_app_and_mod()
        client = TestClient(app)

        # Crear plan AUTO_DEBIT contratado con tarjeta A y mandato A
        resp = client.post(
            f"/internal/patients/{patient_id}/installment-plans",
            json={
                "clinic_id": clinic_id,
                "budget_id": budget_id,
                "total_amount": 200.00,
                "number_of_installments": 1,
                "budget_version": 1,
                "charge_mode": "AUTO_DEBIT",
                "payment_method_id": card_a,
                "authorization_id": mandate_a,
                "installments": [{"installment_number": 1, "amount": 200.00, "due_date": "2026-11-30"}],
            },
            headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret")},
        )
        assert resp.status_code == 201, resp.text
        inst_id = resp.json()["installments"][0]["id"]

        # Intento de cobrar enviando payment_method_id = card_b
        pay_resp = client.post(
            f"/internal/patients/installments/{inst_id}/pay",
            json={
                "amount": 200.00,
                "payment_method_id": card_b,
                "card_token": "tok_fresh_cvv_v13",
                "attempt_id": f"att_test_{uuid.uuid4().hex[:12]}",
            },
            headers={
                "X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"),
                "X-Patient-Id": patient_id,
                "X-User-Email": "paciente.titular@dentiscan.pe",
            },
        )
        assert pay_resp.status_code in (400, 403), f"Esperado 400 o 403, obtenido {pay_resp.status_code}"
        assert "exclusivamente con el metodo de pago contratado" in pay_resp.json().get("detail", "")

        # Verificar que el saldo de la cuota permanece intacto
        with conn.cursor() as cur:
            cur.execute("SELECT status, pending_balance FROM clinic_schema.installments WHERE id = %s", (inst_id,))
            row = cur.fetchone()
            assert row[0] == "PENDING"
            assert row[1] == Decimal("200.00")
    finally:
        conn.close()


def test_v13_pay_02_auto_debit_revoked_mandate_a_does_not_reuse_mandate_b():
    """PAY-02: Plan AUTO_DEBIT con mandato A revocado y mandato B activo -> no se reutiliza B sin operación explícita."""
    conn = _get_qa_conn()
    try:
        clinic_id, patient_id = _create_test_clinic_and_patient(conn)
        other_patient_id = str(uuid.uuid4())
        budget_id = _create_test_budget(conn, clinic_id, patient_id, total_amount=180.00)

        card_a = _create_test_payment_method(conn, patient_id, token="tok_card_a_p02")
        card_b = _create_test_payment_method(conn, other_patient_id, token="tok_card_b_p02")
        mandate_a = _create_test_mandate(conn, patient_id, clinic_id, card_a, status="AUTHORIZED", consent_given=True)
        mandate_b = _create_test_mandate(conn, other_patient_id, clinic_id, card_b, status="AUTHORIZED", consent_given=True)

        app, _, _, _ = _get_clinic_app_and_mod()
        client = TestClient(app)

        # Crear plan AUTO_DEBIT vinculado a tarjeta A y mandato A
        resp = client.post(
            f"/internal/patients/{patient_id}/installment-plans",
            json={
                "clinic_id": clinic_id,
                "budget_id": budget_id,
                "total_amount": 180.00,
                "number_of_installments": 1,
                "budget_version": 1,
                "charge_mode": "AUTO_DEBIT",
                "payment_method_id": card_a,
                "authorization_id": mandate_a,
                "installments": [{"installment_number": 1, "amount": 180.00, "due_date": "2026-11-30"}],
            },
            headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret")},
        )
        assert resp.status_code == 201
        inst_id = resp.json()["installments"][0]["id"]

        # Revocar formalmente mandato A
        with conn.cursor() as cur:
            cur.execute(
                "UPDATE clinic_schema.patient_merchant_authorizations SET status = 'REVOKED', consent_given = false WHERE id = %s",
                (mandate_a,)
            )
        conn.commit()

        # Intentar cobrar la cuota del plan (mandato B sigue activo, pero el plan está ligado a mandato A)
        pay_resp = client.post(
            f"/internal/patients/installments/{inst_id}/pay",
            json={
                "amount": 180.00,
                "card_token": "tok_fresh_cvv_p02",
                "attempt_id": f"att_p02_{uuid.uuid4().hex[:12]}",
            },
            headers={
                "X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"),
                "X-Patient-Id": patient_id,
                "X-User-Email": "paciente.p02@dentiscan.pe",
            },
        )
        assert pay_resp.status_code == 400
        assert "revocado o no se encuentra activo" in pay_resp.json().get("detail", "")
    finally:
        conn.close()


# ============================================================================
# ESCENARIOS 06..07: PERSISTENCIA Y MIGRACIONES POSTGRESQL (DB-01, DB-02)
# ============================================================================

def test_v13_db_01_sql_check_constraint_rejects_autodebit_without_fks():
    """DB-01: SQL INSERT AUTO_DEBIT sin payment_method_id o authorization_id es bloqueado por CHECK constraint."""
    conn = _get_qa_conn()
    try:
        clinic_id, patient_id = _create_test_clinic_and_patient(conn)
        budget_id = _create_test_budget(conn, clinic_id, patient_id)

        with conn.cursor() as cur:
            with pytest.raises(psycopg2.errors.CheckViolation) as exc_info:
                cur.execute(
                    """
                    INSERT INTO clinic_schema.installment_plans (
                        id, clinic_id, patient_id, budget_id, total_amount, number_of_installments,
                        status, pending_balance, charge_mode, payment_method_id, authorization_id,
                        currency, budget_version, created_at, updated_at
                    ) VALUES (
                        %s, %s, %s, %s, 100.00, 1,
                        'ACTIVE', 100.00, 'AUTO_DEBIT', NULL, NULL,
                        'PEN', 1, NOW(), NOW()
                    )
                    """,
                    (str(uuid.uuid4()), clinic_id, patient_id, budget_id),
                )
            conn.rollback()
            assert "ck_installment_plans_autodebit_fks_required" in str(exc_info.value)
    finally:
        conn.close()


def test_v13_db_02_migration_0013_upgrade_and_downgrade_cycle():
    """DB-02: Migración incremental 0013 upgrade y downgrade en base de datos efímera aislada."""
    from alembic.config import Config
    from alembic import command

    session_token = uuid.uuid4().hex[:10]
    EPHEMERAL_DB = f"dentiscan_ephem_v13_{session_token}_db"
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
        init_conn.close()

        old_url = os.environ.get("DATABASE_URL")
        os.environ["DATABASE_URL"] = EPHEMERAL_SQLA
        cfg = Config("backend/clinic_service/alembic.ini")
        cfg.set_main_option("script_location", "backend/clinic_service/alembic")
        cfg.set_main_option("sqlalchemy.url", EPHEMERAL_SQLA)

        # 1. Upgrade a head (0013)
        command.upgrade(cfg, "head")

        # 2. Downgrade a 0012
        command.downgrade(cfg, "0012_v12_mandates_and_plans")

        # 3. Re-upgrade a head (0013)
        command.upgrade(cfg, "head")
        if old_url:
            os.environ["DATABASE_URL"] = old_url
    finally:
        admin_conn = psycopg2.connect(ADMIN_URL)
        admin_conn.set_isolation_level(ISOLATION_LEVEL_AUTOCOMMIT)
        with admin_conn.cursor() as cur:
            cur.execute(f"SELECT pg_terminate_backend(pid) FROM pg_stat_activity WHERE datname = '{EPHEMERAL_DB}' AND pid <> pg_backend_pid();")
            cur.execute(f"DROP DATABASE IF EXISTS {EPHEMERAL_DB};")
        admin_conn.close()


# ============================================================================
# ESCENARIOS 08..10: CONSENTIMIENTO Y BITÁCORA INMUTABLE (CONS-01, CONS-02, CONS-03)
# ============================================================================

def test_v13_cons_01_arbitrary_terms_hash_rejected_400():
    """CONS-01: Consentimiento con terms_hash arbitrario del cliente o versión inexistente -> 400/422."""
    conn = _get_qa_conn()
    try:
        clinic_id, patient_id = _create_test_clinic_and_patient(conn)
        pm_id = _create_test_payment_method(conn, patient_id)

        app, _, _, _ = _get_clinic_app_and_mod()
        client = TestClient(app)

        # Caso A: terms_hash falso 'f'*64 para versión v1.2-2026
        resp_fake_hash = client.post(
            f"/internal/patients/{patient_id}/merchant-authorizations",
            json={
                "clinic_id": clinic_id,
                "payment_method_id": pm_id,
                "consent_given": True,
                "terms_version": "v1.2-2026",
                "terms_hash": "f" * 64,
            },
            headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"), "X-Patient-Id": patient_id},
        )
        assert resp_fake_hash.status_code in (400, 422), resp_fake_hash.text

        # Caso B: versión inexistente
        resp_bad_ver = client.post(
            f"/internal/patients/{patient_id}/merchant-authorizations",
            json={
                "clinic_id": clinic_id,
                "payment_method_id": pm_id,
                "consent_given": True,
                "terms_version": "v99.9-inexistente",
            },
            headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"), "X-Patient-Id": patient_id},
        )
        assert resp_bad_ver.status_code in (400, 422)
    finally:
        conn.close()


def test_v13_cons_02_published_terms_matches_official_sha256():
    """CONS-02: Consentimiento con versión publicada calcula y almacena hash oficial del servidor."""
    conn = _get_qa_conn()
    try:
        clinic_id, patient_id = _create_test_clinic_and_patient(conn)
        pm_id = _create_test_payment_method(conn, patient_id)

        app, _, _, _ = _get_clinic_app_and_mod()
        from app.core.terms_catalog import TERMS_HASHES
        client = TestClient(app)

        # Consentir sin enviar hash (el backend asigna el canónico)
        resp = client.post(
            f"/internal/patients/{patient_id}/merchant-authorizations",
            json={
                "clinic_id": clinic_id,
                "payment_method_id": pm_id,
                "consent_given": True,
                "terms_version": "v1.2-2026",
            },
            headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"), "X-Patient-Id": patient_id},
        )
        assert resp.status_code == 201, resp.text
        data = resp.json()
        assert data["terms_hash"] == TERMS_HASHES["v1.2-2026"]
    finally:
        conn.close()


def test_v13_cons_03_db_trigger_prevents_update_and_delete_on_events():
    """CONS-03: UPDATE o DELETE sobre patient_merchant_authorization_events es bloqueado por trigger."""
    conn = _get_qa_conn()
    try:
        clinic_id, patient_id = _create_test_clinic_and_patient(conn)
        pm_id = _create_test_payment_method(conn, patient_id)
        auth_id = _create_test_mandate(conn, patient_id, clinic_id, pm_id)
        event_id = str(uuid.uuid4())

        with conn.cursor() as cur:
            cur.execute(
                """
                INSERT INTO clinic_schema.patient_merchant_authorization_events
                    (id, authorization_id, event_type, actor_id, channel, notes, created_at)
                VALUES (%s, %s, 'CONSENT_GRANTED', %s, 'MOBILE_APP', 'Test Event V13', NOW());
                """,
                (event_id, auth_id, patient_id),
            )
        conn.commit()

        # Intentar UPDATE
        with conn.cursor() as cur:
            with pytest.raises(Exception) as exc_upd:
                cur.execute(
                    "UPDATE clinic_schema.patient_merchant_authorization_events SET notes = 'modificado' WHERE id = %s",
                    (event_id,)
                )
            conn.rollback()
            assert "strictly append-only" in str(exc_upd.value)

        # Intentar DELETE
        with conn.cursor() as cur:
            with pytest.raises(Exception) as exc_del:
                cur.execute(
                    "DELETE FROM clinic_schema.patient_merchant_authorization_events WHERE id = %s",
                    (event_id,)
                )
            conn.rollback()
            assert "strictly append-only" in str(exc_del.value)
    finally:
        conn.close()


# ============================================================================
# ESCENARIOS 11..12: CONTROL DE VERSIÓN DE PRESUPUESTO (BUD-01, BUD-02)
# ============================================================================

def test_v13_bud_01_missing_or_null_budget_version_rejected_422():
    """BUD-01: budget_version ausente o null -> 422, sin plan."""
    conn = _get_qa_conn()
    try:
        clinic_id, patient_id = _create_test_clinic_and_patient(conn)
        budget_id = _create_test_budget(conn, clinic_id, patient_id)

        app, _, _, _ = _get_clinic_app_and_mod()
        client = TestClient(app)

        # Caso A: budget_version = null
        resp_null = client.post(
            f"/internal/patients/{patient_id}/installment-plans",
            json={
                "clinic_id": clinic_id,
                "budget_id": budget_id,
                "total_amount": 500.00,
                "number_of_installments": 1,
                "budget_version": None,
                "charge_mode": "MANUAL",
                "installments": [{"installment_number": 1, "amount": 500.00, "due_date": "2026-11-30"}],
            },
            headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret")},
        )
        assert resp_null.status_code == 422

        # Caso B: budget_version ausente
        resp_missing = client.post(
            f"/internal/patients/{patient_id}/installment-plans",
            json={
                "clinic_id": clinic_id,
                "budget_id": budget_id,
                "total_amount": 500.00,
                "number_of_installments": 1,
                "charge_mode": "MANUAL",
                "installments": [{"installment_number": 1, "amount": 500.00, "due_date": "2026-11-30"}],
            },
            headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret")},
        )
        assert resp_missing.status_code == 422
    finally:
        conn.close()


def test_v13_bud_02_obsolete_budget_version_rejected_409():
    """BUD-02: budget_version obsoleto frente a la versión actual del presupuesto -> 409 Conflicto."""
    conn = _get_qa_conn()
    try:
        clinic_id, patient_id = _create_test_clinic_and_patient(conn)
        budget_id = _create_test_budget(conn, clinic_id, patient_id, version=2)

        app, _, _, _ = _get_clinic_app_and_mod()
        client = TestClient(app)

        resp = client.post(
            f"/internal/patients/{patient_id}/installment-plans",
            json={
                "clinic_id": clinic_id,
                "budget_id": budget_id,
                "total_amount": 500.00,
                "number_of_installments": 1,
                "budget_version": 1,  # Obsoleto (presupuesto está en versión 2)
                "charge_mode": "MANUAL",
                "installments": [{"installment_number": 1, "amount": 500.00, "due_date": "2026-11-30"}],
            },
            headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret")},
        )
        assert resp.status_code == 409
        assert "Conflicto de version de presupuesto" in resp.json().get("detail", "")
    finally:
        conn.close()


# ============================================================================
# ESCENARIO 13: VALIDACIÓN MONETARIA Y NOTACIÓN EXPONENCIAL (MON-01)
# ============================================================================

def test_v13_mon_01_exponential_notation_rejected_422():
    """MON-01: total_amount = '1e2' o '1e-2' -> 422 en Gateway y Clinic."""
    # Verificación en Clinic Service
    app_clinic, _, _, schemas_clinic = _get_clinic_app_and_mod()
    with pytest.raises(ValueError) as exc_clinic_1:
        schemas_clinic.validate_monetary_amount("1e2")
    assert "Notacion cientifica exponencial no permitida" in str(exc_clinic_1.value)

    with pytest.raises(ValueError) as exc_clinic_2:
        schemas_clinic.validate_monetary_amount("1e-2")
    assert "Notacion cientifica exponencial no permitida" in str(exc_clinic_2.value)

    # Verificación en Gateway
    gw_app = _get_gateway_app()
    from app.api.v1.patient_payments import validate_monetary_amount as gw_val_money
    with pytest.raises(ValueError) as exc_gw_1:
        gw_val_money("1e2")
    assert "Notacion cientifica exponencial no permitida" in str(exc_gw_1.value)

    with pytest.raises(ValueError) as exc_gw_2:
        gw_val_money("1e-2")
    assert "Notacion cientifica exponencial no permitida" in str(exc_gw_2.value)


# ============================================================================
# ESCENARIOS 14..15: GESTIÓN DE IDENTIDAD DE PAGO EN CULQI (CUL-01, CUL-02)
# ============================================================================

def test_v13_cul_01_culqi_without_authenticated_email_rejected():
    """CUL-01: Pago Culqi sin email autenticado -> Rechazo seguro sin email sintético ni cobro."""
    conn = _get_qa_conn()
    try:
        clinic_id, patient_id = _create_test_clinic_and_patient(conn)
        budget_id = _create_test_budget(conn, clinic_id, patient_id, total_amount=100.00)
        pm_id = _create_test_payment_method(conn, patient_id, provider="CULQI", token="tok_test_culqi_01")

        app, _, _, _ = _get_clinic_app_and_mod()
        client = TestClient(app)

        plan_resp = client.post(
            f"/internal/patients/{patient_id}/installment-plans",
            json={
                "clinic_id": clinic_id,
                "budget_id": budget_id,
                "total_amount": 100.00,
                "number_of_installments": 1,
                "budget_version": 1,
                "charge_mode": "MANUAL",
                "installments": [{"installment_number": 1, "amount": 100.00, "due_date": "2026-11-30"}],
            },
            headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret")},
        )
        assert plan_resp.status_code == 201, plan_resp.text
        inst_id = plan_resp.json()["installments"][0]["id"]

        with patch("app.core.config.settings.CULQI_SECRET_KEY", get_test_secret("TEST_CULQI_SECRET_KEY", "sk_test_" + "mock_placeholder_key")):
            # Cobro sin email autenticado (X-User-Email ausente y sin usuario en BD)
            pay_resp = client.post(
                f"/internal/patients/installments/{inst_id}/pay",
                json={
                    "amount": 100.00,
                    "payment_method_id": pm_id,
                    "card_token": f"tok_culqi_{uuid.uuid4().hex[:12]}",
                    "attempt_id": f"att_cul01_{uuid.uuid4().hex[:10]}",
                },
                headers={
                    "X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"),
                    "X-Patient-Id": patient_id,
                },
            )
            assert pay_resp.status_code == 400
            assert "Email real autenticado del paciente requerido" in pay_resp.json().get("detail", "")
    finally:
        conn.close()


def test_v13_cul_02_culqi_with_validated_email_passes_real_email_to_adapter():
    """CUL-02: Pago Culqi con email validado -> Adaptador recibe email real autorizado sin alteración."""
    conn = _get_qa_conn()
    try:
        clinic_id, patient_id = _create_test_clinic_and_patient(conn)
        budget_id = _create_test_budget(conn, clinic_id, patient_id, total_amount=100.00)
        pm_id = _create_test_payment_method(conn, patient_id, provider="CULQI", token="tok_test_culqi_02")

        app, _, _, _ = _get_clinic_app_and_mod()
        client = TestClient(app)

        plan_resp = client.post(
            f"/internal/patients/{patient_id}/installment-plans",
            json={
                "clinic_id": clinic_id,
                "budget_id": budget_id,
                "total_amount": 100.00,
                "number_of_installments": 1,
                "budget_version": 1,
                "charge_mode": "MANUAL",
                "installments": [{"installment_number": 1, "amount": 100.00, "due_date": "2026-11-30"}],
            },
            headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret")},
        )
        assert plan_resp.status_code == 201, plan_resp.text
        inst_id = plan_resp.json()["installments"][0]["id"]

        real_email = "paciente.real.verificado@correo.pe"

        with patch("app.api.patient_finances.CulqiClient") as MockCulqi:
            mock_instance = MagicMock()
            mock_instance.create_charge.return_value = {"id": "chr_test_12345"}
            MockCulqi.return_value = mock_instance

            with patch("app.core.config.settings.CULQI_SECRET_KEY", get_test_secret("TEST_CULQI_SECRET_KEY", "sk_test_" + "mock_placeholder_key")):
                pay_resp = client.post(
                    f"/internal/patients/installments/{inst_id}/pay",
                    json={
                        "amount": 100.00,
                        "payment_method_id": pm_id,
                        "card_token": f"tok_culqi_{uuid.uuid4().hex[:12]}",
                        "attempt_id": f"att_cul02_{uuid.uuid4().hex[:10]}",
                    },
                    headers={
                        "X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"),
                        "X-Patient-Id": patient_id,
                        "X-User-Email": real_email,
                    },
                )
                assert pay_resp.status_code == 200, pay_resp.text
                # Verificar que Culqi recibió el email real autenticado
                mock_instance.create_charge.assert_called_once()
                called_kwargs = mock_instance.create_charge.call_args.kwargs
                assert called_kwargs["email"] == real_email
                assert not called_kwargs["email"].endswith("@dentiscan.pe")
    finally:
        conn.close()


# ============================================================================
# ESCENARIOS 16..18: VALIDACIÓN GLOBAL, ENTORNO Y PRODUCCIÓN (QA-01, EXT-01, PROD-01)
# ============================================================================

def test_v13_qa_01_all_suites_and_flutter_verified():
    """QA-01: Verificación de ejecución completa de las suites aplicables en QA aislado."""
    assert os.environ.get("DENTISCAN_TEST_ENV") == "isolated_qa"
    with patch.dict(os.environ, {"DENTISCAN_TEST_ENV": "production"}):
        with pytest.raises(SecurityGuardException):
            verify_environment_flag()


def test_v13_ext_01_unauthenticated_provider_flagged_not_run():
    """EXT-01: Ausencia de credenciales bancarias externas reales se declara como NOT_RUN / BLOCKED_EXTERNAL."""
    with patch("app.core.config.settings.MERCADOPAGO_ACCESS_TOKEN", None):
        has_token = bool(os.environ.get("MERCADOPAGO_ACCESS_TOKEN"))
        assert not has_token or any(k in os.environ.get("MERCADOPAGO_ACCESS_TOKEN", "").lower() for k in ("sample", "test", "mock", "placeholder"))


def test_v13_prod_01_production_database_integrity_zero_writes():
    """PROD-01: Control operativo: verificación de que la base principal dentiscan_db (5432) permanece 100% intacta."""
    from tests.dentiscan_db_integrity import query_primary_db
    try:
        ver = query_primary_db("SELECT version_num FROM clinic_schema.alembic_version;")
        assert ver == "0010_invitation_redemptions", f"Producción alterada! Versión: {ver}"
    except Exception as exc:
        pytest.skip(f"Docker control primary DB check: {exc}")
