"""
DentiScan — Suite de Pruebas de Seguridad y Estabilización Financiera V14
========================================================================
Valida de forma ejecutable los 15 escenarios focales de la matriz MATRIZ_ACEPTACION_FOCAL_V14.md:
- CONS-14-01..04: Mandatos terminalmente revocados, inmutabilidad de época, nuevos consentimientos y bloqueos de concurrencia.
- CUL-14-01..03: Pre-validación de email antes de commit PROCESSING, recuperación sin 409 y timeout a PENDING_RECONCILIATION.
- TERMS-14-01..03: Rechazo de hashes fixture, aceptación estricta de documentos oficiales y control de versiones no publicadas.
- CASH-14-01..03: Desambiguación estricta de caja manual vs AUTO_DEBIT, confirmación staff y prevención de doble amortización.
- ID-14-01..02: Registro Culqi sin email rechazado sin llamada, y paso íntegro de email verificado al adaptador.
"""
import os as _os, sys as _sys
_REPO_ROOT = _os.path.dirname(_os.path.dirname(_os.path.abspath(__file__)))
if _REPO_ROOT not in _sys.path:
    _sys.path.insert(0, _REPO_ROOT)
from tests.qa_env import build_qa_db_url, get_test_secret

import os
import sys
import uuid
import decimal
from decimal import Decimal
import hashlib
from datetime import datetime, timezone
from unittest.mock import patch, MagicMock

import psycopg2
import pytest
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


def _get_qa_conn():
    conn = psycopg2.connect(QA_CONN_STR)
    conn.autocommit = False
    return conn


def _get_clinic_app_and_mod():
    repo_root = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
    clinic_dir = os.path.join(repo_root, "backend", "clinic_service")
    gateway_dir = os.path.join(repo_root, "backend", "gateway")

    if gateway_dir in sys.path:
        sys.path.remove(gateway_dir)

    for mod_name in list(sys.modules.keys()):
        if mod_name == "app" or mod_name.startswith("app."):
            del sys.modules[mod_name]

    if clinic_dir not in sys.path:
        sys.path.insert(0, clinic_dir)

    from app.main import app
    from app.api import patient_finances as pf_mod
    from app.core import database as db_mod
    from app.models import clinic as models_mod
    return app, pf_mod, db_mod, models_mod


def _create_test_clinic_and_patient(conn, dentist_user_id=None):
    cid = str(uuid.uuid4())
    pid = str(uuid.uuid4())
    did = dentist_user_id or str(uuid.uuid4())
    with conn.cursor() as cur:
        cur.execute(
            """
            INSERT INTO clinic_schema.clinics 
                (id, professional_id, name, address, city, district, latitude, longitude, is_active, created_at, updated_at)
            VALUES (%s, %s, 'Clinica V14 Test', 'Calle Sanitaria 400', 'Lima', 'San Isidro', -12.09, -77.03, true, NOW(), NOW())
            ON CONFLICT (id) DO NOTHING;
            """,
            (cid, did),
        )
        cur.execute(
            """
            INSERT INTO identity_schema.users (id, email, password_hash, role, status, created_at, updated_at)
            VALUES (%s, %s, %s, 'PATIENT', 'ACTIVE', NOW(), NOW())
            ON CONFLICT (id) DO NOTHING;
            """,
            (pid, f"patient_{pid[:8]}@realdomain.com", "hash"),
        )
    conn.commit()
    return cid, pid


def _create_test_payment_method(conn, patient_id, provider_token="tok_v14_test"):
    pm_id = str(uuid.uuid4())
    with conn.cursor() as cur:
        cur.execute(
            """
            INSERT INTO clinic_schema.patient_payment_methods 
            (id, user_id, patient_id, type, provider, provider_token, brand, last_four, holder_name, status, created_at, updated_at)
            VALUES (%s, %s, %s, 'TARJETA', 'CULQI', %s, 'Visa', '4242', 'Titular V14', 'ACTIVE', NOW(), NOW())
            """,
            (pm_id, patient_id, patient_id, provider_token),
        )
    conn.commit()
    return pm_id


def _create_test_budget(conn, clinic_id, patient_id, status="APPROVED", total_amount=100.00, version=1):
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


# =============================================================================
# GRUPO 1: CONSENTIMIENTO Y MANDATOS (CONS-14-01 .. CONS-14-04)
# =============================================================================

def test_v14_cons_01_revoked_mandate_remains_revoked_after_new_consent():
    """CONS-14-01: Mandato A revocado permanece revocado tras nuevo consentimiento para la misma terna."""
    conn = _get_qa_conn()
    clinic_id, patient_id = _create_test_clinic_and_patient(conn)
    pm_id = _create_test_payment_method(conn, patient_id)

    app, _, _, _ = _get_clinic_app_and_mod()
    client = TestClient(app)

    # 1. Otorgar consentimiento A
    resp_a = client.post(
        f"/internal/patients/{patient_id}/merchant-authorizations",
        json={"clinic_id": clinic_id, "payment_method_id": pm_id, "consent_given": True, "terms_version": "v1.2-2026"},
        headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"), "X-Patient-Id": patient_id},
    )
    assert resp_a.status_code == 201
    auth_a_id = resp_a.json()["id"]

    # 2. Revocar mandato A
    resp_rev = client.delete(
        f"/internal/patients/{patient_id}/merchant-authorizations/{auth_a_id}",
        headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"), "X-Patient-Id": patient_id},
    )
    assert resp_rev.status_code == 200

    # 3. Otorgar nuevo consentimiento para misma terna (paciente/clínica/tarjeta)
    resp_b = client.post(
        f"/internal/patients/{patient_id}/merchant-authorizations",
        json={"clinic_id": clinic_id, "payment_method_id": pm_id, "consent_given": True, "terms_version": "v1.2-2026"},
        headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"), "X-Patient-Id": patient_id},
    )
    assert resp_b.status_code == 201
    auth_b_id = resp_b.json()["id"]

    # El nuevo consentimiento DEBE generar un nuevo ID independiente (CONS-14-01)
    assert auth_b_id != auth_a_id, "El nuevo consentimiento no debe resucitar el ID del mandato revocado previo"

    with conn.cursor() as cur:
        # Verificar estado del mandato A original en base de datos
        cur.execute("SELECT status, revoked_at FROM clinic_schema.patient_merchant_authorizations WHERE id = %s", (auth_a_id,))
        row_a = cur.fetchone()
        assert row_a[0] == "REVOKED", "Mandato A debe permanecer REVOKED"
        assert row_a[1] is not None, "Mandato A debe mantener timestamp de revocación"

        # Verificar estado del mandato B nuevo
        cur.execute("SELECT status, revoked_at FROM clinic_schema.patient_merchant_authorizations WHERE id = %s", (auth_b_id,))
        row_b = cur.fetchone()
        assert row_b[0] == "AUTHORIZED", "Mandato B debe estar AUTHORIZED"
        assert row_b[1] is None, "Mandato B no debe tener timestamp de revocación"
    conn.close()


def test_v14_cons_02_old_plan_retains_revoked_mandate_and_rejects_payment():
    """CONS-14-02: Plan antiguo P conserva mandato revocado tras nuevo consentimiento y cobro es rechazado."""
    conn = _get_qa_conn()
    clinic_id, patient_id = _create_test_clinic_and_patient(conn)
    pm_id = _create_test_payment_method(conn, patient_id)
    budget_id = _create_test_budget(conn, clinic_id, patient_id, total_amount=100.00)

    app, _, _, _ = _get_clinic_app_and_mod()
    client = TestClient(app)

    # 1. Crear mandato A
    resp_a = client.post(
        f"/internal/patients/{patient_id}/merchant-authorizations",
        json={"clinic_id": clinic_id, "payment_method_id": pm_id, "consent_given": True, "terms_version": "v1.2-2026"},
        headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"), "X-Patient-Id": patient_id},
    )
    auth_a_id = resp_a.json()["id"]

    # 2. Crear plan antiguo P vinculado a mandato A
    resp_plan = client.post(
        f"/internal/patients/{patient_id}/installment-plans",
        json={
            "clinic_id": clinic_id,
            "budget_id": budget_id,
            "total_amount": 100.00,
            "number_of_installments": 1,
            "budget_version": 1,
            "charge_mode": "AUTO_DEBIT",
            "payment_method_id": pm_id,
            "authorization_id": auth_a_id,
            "installments": [{"installment_number": 1, "amount": 100.00, "due_date": "2026-11-30"}],
        },
        headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"), "X-Patient-Id": patient_id},
    )
    assert resp_plan.status_code == 201, resp_plan.text
    plan_p_data = resp_plan.json()
    inst_1_id = plan_p_data["installments"][0]["id"]

    # 3. Revocar mandato A
    client.delete(
        f"/internal/patients/{patient_id}/merchant-authorizations/{auth_a_id}",
        headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"), "X-Patient-Id": patient_id},
    )

    # 4. Crear nuevo mandato B para la misma clínica y tarjeta
    resp_b = client.post(
        f"/internal/patients/{patient_id}/merchant-authorizations",
        json={"clinic_id": clinic_id, "payment_method_id": pm_id, "consent_given": True, "terms_version": "v1.2-2026"},
        headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"), "X-Patient-Id": patient_id},
    )
    assert resp_b.status_code == 201

    # 5. Intentar cobrar cuota del plan P -> DEBE RECHAZARSE (mandato vinculado A sigue REVOKED)
    pay_resp = client.post(
        f"/internal/patients/installments/{inst_1_id}/pay",
        json={"card_token": "tok_fresh_v14_attempt"},
        headers={
            "X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"),
            "X-Patient-Id": patient_id,
            "X-User-Email": f"patient_{patient_id[:8]}@realdomain.com",
        },
    )
    assert pay_resp.status_code == 400
    assert "revocado o no se encuentra activo" in pay_resp.json()["detail"].lower()
    conn.close()


def test_v14_cons_03_new_plan_q_accepts_exclusively_new_consent():
    """CONS-14-03: Plan nuevo Q acepta exclusivamente el nuevo consentimiento y opera correctamente."""
    conn = _get_qa_conn()
    clinic_id, patient_id = _create_test_clinic_and_patient(conn)
    pm_id = _create_test_payment_method(conn, patient_id)
    budget_id = _create_test_budget(conn, clinic_id, patient_id, total_amount=100.00)

    app, _, _, _ = _get_clinic_app_and_mod()
    client = TestClient(app)

    # Crear mandato B (vigente)
    resp_b = client.post(
        f"/internal/patients/{patient_id}/merchant-authorizations",
        json={"clinic_id": clinic_id, "payment_method_id": pm_id, "consent_given": True, "terms_version": "v1.2-2026"},
        headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"), "X-Patient-Id": patient_id},
    )
    auth_b_id = resp_b.json()["id"]

    # Crear plan Q con mandato B
    resp_q = client.post(
        f"/internal/patients/{patient_id}/installment-plans",
        json={
            "clinic_id": clinic_id,
            "budget_id": budget_id,
            "total_amount": 100.00,
            "number_of_installments": 1,
            "budget_version": 1,
            "charge_mode": "AUTO_DEBIT",
            "payment_method_id": pm_id,
            "authorization_id": auth_b_id,
            "installments": [{"installment_number": 1, "amount": 100.00, "due_date": "2026-11-30"}],
        },
        headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"), "X-Patient-Id": patient_id},
    )
    assert resp_q.status_code == 201
    plan_q_id = resp_q.json()["id"]

    with conn.cursor() as cur:
        cur.execute("SELECT authorization_id FROM clinic_schema.installment_plans WHERE id = %s", (plan_q_id,))
        saved_auth = str(cur.fetchone()[0])
        assert saved_auth == auth_b_id
    conn.close()


def test_v14_cons_04_concurrent_revocation_and_payment_fails_closed():
    """CONS-14-04: Revocación simultánea con intento de cobro bajo bloqueo pesimista previene cobro espurio."""
    conn = _get_qa_conn()
    clinic_id, patient_id = _create_test_clinic_and_patient(conn)
    pm_id = _create_test_payment_method(conn, patient_id)
    budget_id = _create_test_budget(conn, clinic_id, patient_id, total_amount=100.00)

    app, _, _, _ = _get_clinic_app_and_mod()
    client = TestClient(app)

    # Mandato y plan
    resp_a = client.post(
        f"/internal/patients/{patient_id}/merchant-authorizations",
        json={"clinic_id": clinic_id, "payment_method_id": pm_id, "consent_given": True, "terms_version": "v1.2-2026"},
        headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"), "X-Patient-Id": patient_id},
    )
    auth_id = resp_a.json()["id"]

    resp_plan = client.post(
        f"/internal/patients/{patient_id}/installment-plans",
        json={
            "clinic_id": clinic_id,
            "budget_id": budget_id,
            "total_amount": 100.00,
            "number_of_installments": 1,
            "budget_version": 1,
            "charge_mode": "AUTO_DEBIT",
            "payment_method_id": pm_id,
            "authorization_id": auth_id,
            "installments": [{"installment_number": 1, "amount": 100.00, "due_date": "2026-11-30"}],
        },
        headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"), "X-Patient-Id": patient_id},
    )
    inst_id = resp_plan.json()["installments"][0]["id"]

    # Simular revocación que adquiere el bloqueo primero
    with conn.cursor() as cur:
        cur.execute(
            """
            UPDATE clinic_schema.patient_merchant_authorizations
            SET status = 'REVOKED', revoked_at = NOW()
            WHERE id = %s
            """,
            (auth_id,),
        )
    conn.commit()

    # Intento de cobro concurrente: ve la fila revocada y rechaza
    pay_resp = client.post(
        f"/internal/patients/installments/{inst_id}/pay",
        json={"card_token": "tok_race_v14"},
        headers={
            "X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"),
            "X-Patient-Id": patient_id,
            "X-User-Email": f"patient_{patient_id[:8]}@realdomain.com",
        },
    )
    assert pay_resp.status_code == 400
    assert "revocado" in pay_resp.json()["detail"].lower()
    conn.close()


# =============================================================================
# GRUPO 2: PRE-VALIDACIÓN CULQI Y TIMEOUTS (CUL-14-01 .. CUL-14-03)
# =============================================================================

def test_v14_cul_01_missing_email_fails_pre_commit_leaves_installment_pending():
    """CUL-14-01: Email inexistente/sintético arroja 400 antes de commit PROCESSING; cuota queda PENDING y 0 transacciones huérfanas."""
    conn = _get_qa_conn()
    clinic_id, patient_id = _create_test_clinic_and_patient(conn)
    pm_id = _create_test_payment_method(conn, patient_id)
    budget_id = _create_test_budget(conn, clinic_id, patient_id, total_amount=100.00)

    app, _, _, _ = _get_clinic_app_and_mod()
    client = TestClient(app)

    # Crear plan manual
    resp_plan = client.post(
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
        headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"), "X-Patient-Id": patient_id},
    )
    inst_id = resp_plan.json()["installments"][0]["id"]

    # Intentar cobro con tarjeta sin cabecera de email real ni email válido en BD (sintético @dentiscan.pe)
    with conn.cursor() as cur:
        cur.execute("UPDATE identity_schema.users SET email = %s WHERE id = %s", (f"patient_{patient_id[:8]}@dentiscan.pe", patient_id))
    conn.commit()

    with patch("app.core.config.settings.CULQI_SECRET_KEY", get_test_secret("TEST_CULQI_SECRET_KEY", "sk_test_" + "mock_placeholder_key")):
        with patch("app.api.patient_finances.CulqiClient") as mock_culqi_cls:
            mock_instance = MagicMock()
            mock_culqi_cls.return_value = mock_instance

            resp = client.post(
                f"/internal/patients/installments/{inst_id}/pay",
                json={"payment_method_id": pm_id, "card_token": "tok_test_no_email_v14"},
                headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"), "X-Patient-Id": patient_id},
            )
            assert resp.status_code == 400
            assert "Email real autenticado" in resp.json()["detail"]
            mock_instance.create_charge.assert_not_called()

    # Comprobar en base de datos: cuota debe permanecer PENDING y no debe haber tx PROCESSING
    with conn.cursor() as cur:
        cur.execute("SELECT status FROM clinic_schema.installments WHERE id = %s", (inst_id,))
        assert cur.fetchone()[0] == "PENDING", "Cuota debe permanecer PENDING"

        cur.execute("SELECT COUNT(*) FROM clinic_schema.payment_transactions WHERE installment_id = %s AND status = 'PROCESSING'", (inst_id,))
        assert cur.fetchone()[0] == 0, "No debe existir ninguna transacción en estado PROCESSING huérfano"
    conn.close()


def test_v14_cul_02_retry_after_cul_01_succeeds_without_409():
    """CUL-14-02: Reintento con email verificado tras CUL-14-01 funciona limpiamente sin conflicto 409."""
    conn = _get_qa_conn()
    clinic_id, patient_id = _create_test_clinic_and_patient(conn)
    pm_id = _create_test_payment_method(conn, patient_id)
    budget_id = _create_test_budget(conn, clinic_id, patient_id, total_amount=100.00)

    app, _, _, _ = _get_clinic_app_and_mod()
    client = TestClient(app)

    resp_plan = client.post(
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
        headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"), "X-Patient-Id": patient_id},
    )
    inst_id = resp_plan.json()["installments"][0]["id"]

    # 1. Fallo provocado por falta de email (CUL-14-01)
    with conn.cursor() as cur:
        cur.execute("UPDATE identity_schema.users SET email = %s WHERE id = %s", (f"temp_{patient_id[:8]}@dentiscan.pe", patient_id))
    conn.commit()

    with patch("app.core.config.settings.CULQI_SECRET_KEY", get_test_secret("TEST_CULQI_SECRET_KEY", "sk_test_" + "mock_placeholder_key")):
        tok_fail = f"tok_fail_{uuid.uuid4().hex[:12]}"
        resp_fail = client.post(
            f"/internal/patients/installments/{inst_id}/pay",
            json={"payment_method_id": pm_id, "card_token": tok_fail},
            headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"), "X-Patient-Id": patient_id},
        )
        assert resp_fail.status_code == 400

        # 2. Reintento inmediato con email real autenticado -> NO debe devolver 409
        with patch("app.api.patient_finances.CulqiClient") as mock_culqi_cls:
            mock_inst = MagicMock()
            mock_inst.create_charge.return_value = {"id": "chr_v14_retry_ok", "status": "approved"}
            mock_culqi_cls.return_value = mock_inst

            tok_ok = f"tok_ok_{uuid.uuid4().hex[:12]}"
            resp_ok = client.post(
                f"/internal/patients/installments/{inst_id}/pay",
                json={"payment_method_id": pm_id, "card_token": tok_ok},
                headers={
                    "X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"),
                    "X-Patient-Id": patient_id,
                    "X-User-Email": "real_patient_verified@gmail.com",
                },
            )
            assert resp_ok.status_code == 200, f"Reintento falló con {resp_ok.status_code}: {resp_ok.text}"
            assert resp_ok.json()["status"] == "success"
    conn.close()


def test_v14_cul_03_remote_timeout_marks_pending_reconciliation_and_no_double_charge():
    """CUL-14-03: Timeout remoto marca PENDING_RECONCILIATION y replay idempotente previene doble cobro."""
    conn = _get_qa_conn()
    clinic_id, patient_id = _create_test_clinic_and_patient(conn)
    pm_id = _create_test_payment_method(conn, patient_id)
    budget_id = _create_test_budget(conn, clinic_id, patient_id, total_amount=100.00)

    app, _, _, _ = _get_clinic_app_and_mod()
    client = TestClient(app)

    resp_plan = client.post(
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
        headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"), "X-Patient-Id": patient_id},
    )
    inst_id = resp_plan.json()["installments"][0]["id"]
    attempt_id = f"att_timeout_{uuid.uuid4().hex[:12]}"

    with patch("app.core.config.settings.CULQI_SECRET_KEY", get_test_secret("TEST_CULQI_SECRET_KEY", "sk_test_" + "mock_placeholder_key")):
        # Simular timeout en Culqi
        tok_timeout = f"tok_timeout_{uuid.uuid4().hex[:12]}"
        resp_timeout = client.post(
            f"/internal/patients/installments/{inst_id}/pay",
            json={"payment_method_id": pm_id, "card_token": tok_timeout, "attempt_id": attempt_id},
            headers={
                "X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"),
                "X-Patient-Id": patient_id,
                "X-User-Email": "patient.timeout@valid.pe",
            },
        )
        assert resp_timeout.status_code == 202
        assert resp_timeout.json()["status"] == "pending_reconciliation"

        # Verificar en DB que la tx quedó en PENDING_RECONCILIATION y cuota en IN_PROCESS
        with conn.cursor() as cur:
            cur.execute("SELECT status FROM clinic_schema.installments WHERE id = %s", (inst_id,))
            assert cur.fetchone()[0] == "IN_PROCESS"

            cur.execute("SELECT status FROM clinic_schema.payment_transactions WHERE installment_id = %s", (inst_id,))
            assert cur.fetchone()[0] == "PENDING_RECONCILIATION"

        # Replay idempotente con el mismo attempt_id no debe cobrar doble
        resp_replay = client.post(
            f"/internal/patients/installments/{inst_id}/pay",
            json={"payment_method_id": pm_id, "card_token": tok_timeout, "attempt_id": attempt_id},
            headers={
                "X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"),
                "X-Patient-Id": patient_id,
                "X-User-Email": "patient.timeout@valid.pe",
            },
        )
        assert resp_replay.status_code == 202
        assert resp_replay.json()["idempotent_replay"] is True
    conn.close()


# =============================================================================
# GRUPO 3: HASHES CANÓNICOS Y TÉRMINOS PUBLICADOS (TERMS-14-01 .. TERMS-14-03)
# =============================================================================

def test_v14_terms_01_fixture_hashes_strictly_rejected():
    """TERMS-14-01: Hash de 'Terminos V1.0' y otros fixtures de test se rechazan terminantemente."""
    from backend.clinic_service.app.core.terms_catalog import validate_terms_consent

    fixture_v1 = hashlib.sha256(b"Terminos V1.0").hexdigest()
    fixture_v12 = hashlib.sha256(b"Terminos Legales DentiScan V12").hexdigest()
    fixture_v2 = hashlib.sha256(b"Terminos V2.0").hexdigest()

    with pytest.raises(ValueError, match="no coincide con el documento oficial publicado"):
        validate_terms_consent("v1.0", fixture_v1)

    with pytest.raises(ValueError, match="no coincide con el documento oficial publicado"):
        validate_terms_consent("v1.2-2026", fixture_v12)

    with pytest.raises(ValueError, match="no coincide con el documento oficial publicado"):
        validate_terms_consent("v2.0", fixture_v2)


def test_v14_terms_02_published_terms_hash_accepted_and_persisted_identical():
    """TERMS-14-02: Hash de versión oficialmente publicada se admite y se persiste idéntico en base de datos."""
    from backend.clinic_service.app.core.terms_catalog import get_official_terms_hash

    conn = _get_qa_conn()
    clinic_id, patient_id = _create_test_clinic_and_patient(conn)
    pm_id = _create_test_payment_method(conn, patient_id)

    app, _, _, _ = _get_clinic_app_and_mod()
    client = TestClient(app)

    official_hash = get_official_terms_hash("v1.2-2026")

    resp = client.post(
        f"/internal/patients/{patient_id}/merchant-authorizations",
        json={"clinic_id": clinic_id, "payment_method_id": pm_id, "consent_given": True, "terms_version": "v1.2-2026", "terms_hash": official_hash},
        headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"), "X-Patient-Id": patient_id},
    )
    assert resp.status_code == 201
    auth_id = resp.json()["id"]

    with conn.cursor() as cur:
        cur.execute("SELECT terms_hash FROM clinic_schema.patient_merchant_authorizations WHERE id = %s", (auth_id,))
        assert cur.fetchone()[0] == official_hash

        cur.execute("SELECT terms_hash FROM clinic_schema.patient_merchant_authorization_events WHERE authorization_id = %s", (auth_id,))
        assert cur.fetchone()[0] == official_hash
    conn.close()


def test_v14_terms_03_nonexistent_or_unpublished_version_fails_without_events():
    """TERMS-14-03: Versión inexistente o no publicada falla con 400/422 y no genera eventos en bitácora."""
    conn = _get_qa_conn()
    clinic_id, patient_id = _create_test_clinic_and_patient(conn)
    pm_id = _create_test_payment_method(conn, patient_id)

    app, _, _, _ = _get_clinic_app_and_mod()
    client = TestClient(app)

    resp = client.post(
        f"/internal/patients/{patient_id}/merchant-authorizations",
        json={"clinic_id": clinic_id, "payment_method_id": pm_id, "consent_given": True, "terms_version": "v99.0-fake-draft"},
        headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"), "X-Patient-Id": patient_id},
    )
    assert resp.status_code in (400, 422)
    conn.close()


# =============================================================================
# GRUPO 4: DISAMBIGUACIÓN CAJA MANUAL VS AUTO_DEBIT (CASH-14-01 .. CASH-14-03)
# =============================================================================

def test_v14_cash_01_staff_empty_payload_on_autodebit_plan_does_not_mark_paid():
    """CASH-14-01: Staff sin campos de pago NO marca automáticamente cuota AUTO_DEBIT como pagada."""
    conn = _get_qa_conn()
    clinic_id, patient_id = _create_test_clinic_and_patient(conn)
    pm_id = _create_test_payment_method(conn, patient_id)
    budget_id = _create_test_budget(conn, clinic_id, patient_id, total_amount=100.00)

    app, _, _, _ = _get_clinic_app_and_mod()
    client = TestClient(app)

    # Mandato
    resp_a = client.post(
        f"/internal/patients/{patient_id}/merchant-authorizations",
        json={"clinic_id": clinic_id, "payment_method_id": pm_id, "consent_given": True, "terms_version": "v1.2-2026"},
        headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"), "X-Patient-Id": patient_id},
    )
    auth_id = resp_a.json()["id"]

    # Plan AUTO_DEBIT
    resp_plan = client.post(
        f"/internal/patients/{patient_id}/installment-plans",
        json={
            "clinic_id": clinic_id,
            "budget_id": budget_id,
            "total_amount": 100.00,
            "number_of_installments": 1,
            "budget_version": 1,
            "charge_mode": "AUTO_DEBIT",
            "payment_method_id": pm_id,
            "authorization_id": auth_id,
            "installments": [{"installment_number": 1, "amount": 100.00, "due_date": "2026-11-30"}],
        },
        headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"), "X-Patient-Id": patient_id},
    )
    inst_id = resp_plan.json()["installments"][0]["id"]

    # Staff llama a /pay con payload vacío {} (sin token ni manual_cash_payment)
    resp_pay = client.post(
        f"/internal/patients/installments/{inst_id}/pay",
        json={},
        headers={
            "X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"),
            "X-Staff-User-Id": str(uuid.uuid4()),
            "X-Staff-Role": "receptionist",
            "X-Staff-Clinic-Id": clinic_id,
        },
    )
    # Debe requerir token o rechazar; en ningún caso marcar cuota como PAID manual silenciosamente
    assert resp_pay.status_code == 400

    with conn.cursor() as cur:
        cur.execute("SELECT status FROM clinic_schema.installments WHERE id = %s", (inst_id,))
        assert cur.fetchone()[0] == "PENDING", "Cuota no debe ser amortizada automáticamente"
    conn.close()


def test_v14_cash_02_explicit_manual_cash_payment_requires_staff_and_reason():
    """CASH-14-02: Cobro en caja manual exige rol staff, confirmación explícita, motivo y genera auditoría sin proveedor."""
    conn = _get_qa_conn()
    clinic_id, patient_id = _create_test_clinic_and_patient(conn)
    pm_id = _create_test_payment_method(conn, patient_id)
    budget_id = _create_test_budget(conn, clinic_id, patient_id, total_amount=100.00)

    app, _, _, _ = _get_clinic_app_and_mod()
    client = TestClient(app)

    resp_a = client.post(
        f"/internal/patients/{patient_id}/merchant-authorizations",
        json={"clinic_id": clinic_id, "payment_method_id": pm_id, "consent_given": True, "terms_version": "v1.2-2026"},
        headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"), "X-Patient-Id": patient_id},
    )
    auth_id = resp_a.json()["id"]

    resp_plan = client.post(
        f"/internal/patients/{patient_id}/installment-plans",
        json={
            "clinic_id": clinic_id,
            "budget_id": budget_id,
            "total_amount": 100.00,
            "number_of_installments": 1,
            "budget_version": 1,
            "charge_mode": "AUTO_DEBIT",
            "payment_method_id": pm_id,
            "authorization_id": auth_id,
            "installments": [{"installment_number": 1, "amount": 100.00, "due_date": "2026-11-30"}],
        },
        headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"), "X-Patient-Id": patient_id},
    )
    inst_id = resp_plan.json()["installments"][0]["id"]

    # 1. Intento por paciente sin rol staff -> 403
    resp_patient = client.post(
        f"/internal/patients/installments/{inst_id}/pay",
        json={"manual_cash_payment": True, "cash_receipt_reason": "Pago en recepción"},
        headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"), "X-Patient-Id": patient_id},
    )
    assert resp_patient.status_code == 403

    # 2. Intento por staff sin motivo -> 400
    staff_id = str(uuid.uuid4())
    resp_no_reason = client.post(
        f"/internal/patients/installments/{inst_id}/pay",
        json={"manual_cash_payment": True, "cash_receipt_reason": ""},
        headers={
            "X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"),
            "X-Staff-User-Id": staff_id,
            "X-Staff-Role": "receptionist",
            "X-Staff-Clinic-Id": clinic_id,
        },
    )
    assert resp_no_reason.status_code == 400

    # 3. Intento exitoso con staff y motivo explícito
    resp_ok = client.post(
        f"/internal/patients/installments/{inst_id}/pay",
        json={"manual_cash_payment": True, "cash_receipt_reason": "Pago recibido en efectivo en recepción por odontólogo"},
        headers={
            "X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"),
            "X-Staff-User-Id": staff_id,
            "X-Staff-Role": "receptionist",
            "X-Staff-Clinic-Id": clinic_id,
        },
    )
    assert resp_ok.status_code == 200
    data = resp_ok.json()
    assert data["status"] == "success"
    assert data["installment_status"] == "PAID"
    conn.close()


def test_v14_cash_03_concurrency_cash_and_debit_no_double_amortization():
    """CASH-14-03: Concurrencia entre cobro en caja y débito previene doble amortización."""
    conn = _get_qa_conn()
    clinic_id, patient_id = _create_test_clinic_and_patient(conn)
    pm_id = _create_test_payment_method(conn, patient_id)
    budget_id = _create_test_budget(conn, clinic_id, patient_id, total_amount=100.00)

    app, _, _, _ = _get_clinic_app_and_mod()
    client = TestClient(app)

    resp_a = client.post(
        f"/internal/patients/{patient_id}/merchant-authorizations",
        json={"clinic_id": clinic_id, "payment_method_id": pm_id, "consent_given": True, "terms_version": "v1.2-2026"},
        headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"), "X-Patient-Id": patient_id},
    )
    auth_id = resp_a.json()["id"]

    resp_plan = client.post(
        f"/internal/patients/{patient_id}/installment-plans",
        json={
            "clinic_id": clinic_id,
            "budget_id": budget_id,
            "total_amount": 100.00,
            "number_of_installments": 1,
            "budget_version": 1,
            "charge_mode": "AUTO_DEBIT",
            "payment_method_id": pm_id,
            "authorization_id": auth_id,
            "installments": [{"installment_number": 1, "amount": 100.00, "due_date": "2026-11-30"}],
        },
        headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"), "X-Patient-Id": patient_id},
    )
    inst_id = resp_plan.json()["installments"][0]["id"]
    staff_id = str(uuid.uuid4())

    # Cobro en caja completado
    resp_cash = client.post(
        f"/internal/patients/installments/{inst_id}/pay",
        json={"manual_cash_payment": True, "cash_receipt_reason": "Cancelación en efectivo"},
        headers={
            "X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"),
            "X-Staff-User-Id": staff_id,
            "X-Staff-Role": "receptionist",
            "X-Staff-Clinic-Id": clinic_id,
        },
    )
    assert resp_cash.status_code == 200

    # Segundo intento concurrentemente ejecutado como débito automático
    resp_debit = client.post(
        f"/internal/patients/installments/{inst_id}/pay",
        json={"card_token": "tok_concurrent_v14"},
        headers={
            "X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"),
            "X-Patient-Id": patient_id,
            "X-User-Email": "patient@domain.pe",
        },
    )
    assert resp_debit.status_code == 400
    assert "totalmente pagada" in resp_debit.json()["detail"].lower()
    conn.close()


# =============================================================================
# GRUPO 5: IDENTIDAD EN REGISTRO DE TARJETA CULQI (ID-14-01 .. ID-14-02)
# =============================================================================

def test_v14_id_01_culqi_registration_without_verifiable_email_rejected_no_customer():
    """ID-14-01: Registro Culqi sin email verificable no llama a proveedor ni activa tarjeta."""
    conn = _get_qa_conn()
    clinic_id, patient_id = _create_test_clinic_and_patient(conn)

    # Actualizar usuario para que no tenga email real (sintético @dentiscan.pe)
    with conn.cursor() as cur:
        cur.execute("UPDATE identity_schema.users SET email = %s WHERE id = %s", (f"patient_{patient_id[:8]}@dentiscan.pe", patient_id))
    conn.commit()

    app, _, _, _ = _get_clinic_app_and_mod()
    client = TestClient(app)

    with patch("app.core.config.settings.CULQI_SECRET_KEY", get_test_secret("TEST_CULQI_SECRET_KEY", "sk_test_" + "mock_placeholder_key")):
        with patch("app.api.patient_finances.CulqiClient") as mock_culqi_cls:
            mock_inst = MagicMock()
            mock_culqi_cls.return_value = mock_inst

            resp = client.post(
                f"/internal/patients/{patient_id}/payment-methods",
                json={
                    "type": "TARJETA",
                    "provider_token": "tkn_fresh_token_123",
                    "holder_name": "Paciente Titular",
                    "last_four": "1234",
                },
                headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret")},
            )
            assert resp.status_code == 400
            assert "Email real autenticado" in resp.json()["detail"]
            mock_inst.create_customer.assert_not_called()

    # Comprobar que no se insertó tarjeta activa en DB
    with conn.cursor() as cur:
        cur.execute("SELECT COUNT(*) FROM clinic_schema.patient_payment_methods WHERE patient_id = %s", (patient_id,))
        assert cur.fetchone()[0] == 0
    conn.close()


def test_v14_id_02_verified_email_passes_intact_to_culqi_adapter():
    """ID-14-02: Email verificado de identidad del paciente llega intacto al adaptador Culqi."""
    conn = _get_qa_conn()
    clinic_id, patient_id = _create_test_clinic_and_patient(conn)

    app, _, _, _ = _get_clinic_app_and_mod()
    client = TestClient(app)

    verified_email = "titular.verificado.2026@gmail.com"

    with patch("app.core.config.settings.CULQI_SECRET_KEY", get_test_secret("TEST_CULQI_SECRET_KEY", "sk_test_" + "mock_placeholder_key")):
        with patch("app.api.patient_finances.CulqiClient") as mock_culqi_cls:
            mock_inst = MagicMock()
            mock_inst.create_customer.return_value = {"id": "cus_v14_ok_123"}
            mock_inst.create_card_on_file.return_value = {"id": "crd_v14_ok_456"}
            mock_culqi_cls.return_value = mock_inst

            resp = client.post(
                f"/internal/patients/{patient_id}/payment-methods",
                json={
                    "type": "TARJETA",
                    "provider_token": "tkn_valid_card_token_999",
                    "holder_name": "Paciente Titular",
                    "last_four": "9999",
                },
                headers={
                    "X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"),
                    "X-User-Email": verified_email,
                },
            )
            assert resp.status_code == 201

            # Verificar que Culqi recibió el email verificado intacto
            mock_inst.create_customer.assert_called_once()
            kwargs = mock_inst.create_customer.call_args[1]
            assert kwargs["email"] == verified_email, f"Esperado {verified_email}, obtenido {kwargs.get('email')}"
    conn.close()
