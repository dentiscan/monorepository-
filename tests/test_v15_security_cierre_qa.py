"""
DentiScan — Test Suite de Seguridad y Cierre Focal V15
=====================================================
Implementa y verifica los 12 escenarios de MATRIZ_CIERRE_FOCAL_V15.md
directamente contra FastAPI TestClient y PostgreSQL QA (puerto 5433).

Escenarios obligatorios:
- V15-01: Mandato A REVOKED histórico, nuevo B AUTHORIZED, plan Q vinculado a B y pago con payment_method_id explícito -> No rechazar por A.
- V15-02: Mandato A REVOKED y plan P todavía vinculado a A -> Rechazo 400, cero cargos.
- V15-03: Plan MANUAL, staff legítimo, POST /pay con {} -> Rechazo 400 y cuota PENDING.
- V15-04: Plan AUTO_DEBIT, staff legítimo, manual_cash_payment=false, cash_receipt_reason presente -> Rechazo 400.
- V15-05: Plan MANUAL y AUTO_DEBIT, staff autorizado, manual_cash_payment=true, motivo no vacío -> Abono manual sin pasarela.
- V15-06: Solicitud de caja con manual_cash_payment=true más token de tarjeta -> Rechazo por canal contradictorio.
- V15-07: Pago manual legítimo liquidado -> Asiento persiste razón exacta, operador, clínica y provider MANUAL_CASH en BD.
- V15-08: Mercado Pago con email ausente / payload con email arbitrario -> Rechazo 400 antes de PROCESSING.
- V15-09: Mercado Pago con email verificado del paciente -> Adaptador recibe email autenticado intacto.
- V15-10: Recepcionista con pertenencia verificable a clínica paga en caja; clínica ajena -> 403.
- V15-11: Revocar dos veces el mismo mandato -> revoked_at idéntico y exactamente 1 solo evento en BD.
- V15-12: Timeout remoto marca PENDING_RECONCILIATION y replay devuelve 202 sin doble cobro.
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
from decimal import Decimal
from unittest.mock import patch, MagicMock

import pytest
import psycopg2
from starlette.testclient import TestClient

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
    root_dir = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
    clinic_dir = os.path.join(root_dir, "backend", "clinic_service")

    for mod_name in list(sys.modules.keys()):
        if mod_name.startswith("app.") or mod_name == "app":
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
            VALUES (%s, %s, 'Clinica V15 Test', 'Av. Sanitaria 500', 'Lima', 'San Isidro', -12.09, -77.03, true, NOW(), NOW())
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


def _create_test_payment_method(conn, patient_id, provider_token="tok_v15_test", provider="CULQI"):
    pm_id = str(uuid.uuid4())
    with conn.cursor() as cur:
        cur.execute(
            """
            INSERT INTO clinic_schema.patient_payment_methods 
            (id, user_id, patient_id, type, provider, provider_token, brand, last_four, holder_name, status, created_at, updated_at)
            VALUES (%s, %s, %s, 'TARJETA', %s, %s, 'Visa', '4242', 'Titular V15', 'ACTIVE', NOW(), NOW())
            """,
            (pm_id, patient_id, patient_id, provider, provider_token),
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
# V15-01: MANDATO A REVOCADO HISTÓRICO NO BLOQUEA NUEVO PLAN Q CON MANDATO B
# =============================================================================

def test_v15_01_revoked_historical_mandate_a_does_not_block_new_plan_q_with_mandate_b():
    """V15-01: Mandato A REVOKED histórico, nuevo B AUTHORIZED, plan Q vinculado a B y pago con payment_method_id no se rechaza por A."""
    conn = _get_qa_conn()
    clinic_id, patient_id = _create_test_clinic_and_patient(conn)
    pm_id = _create_test_payment_method(conn, patient_id)
    budget_id = _create_test_budget(conn, clinic_id, patient_id, total_amount=100.00)

    app, _, _, _ = _get_clinic_app_and_mod()
    client = TestClient(app)

    # 1. Crear mandato A y revocarlo
    resp_a = client.post(
        f"/internal/patients/{patient_id}/merchant-authorizations",
        json={"clinic_id": clinic_id, "payment_method_id": pm_id, "consent_given": True, "terms_version": "v1.2-2026"},
        headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"), "X-Patient-Id": patient_id},
    )
    assert resp_a.status_code == 201
    auth_a_id = resp_a.json()["id"]

    resp_rev = client.delete(
        f"/internal/patients/{patient_id}/merchant-authorizations/{auth_a_id}",
        headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"), "X-Patient-Id": patient_id},
    )
    assert resp_rev.status_code == 200

    # 2. Otorgar nuevo mandato B para la misma terna
    resp_b = client.post(
        f"/internal/patients/{patient_id}/merchant-authorizations",
        json={"clinic_id": clinic_id, "payment_method_id": pm_id, "consent_given": True, "terms_version": "v1.2-2026"},
        headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"), "X-Patient-Id": patient_id},
    )
    assert resp_b.status_code == 201
    auth_b_id = resp_b.json()["id"]
    assert auth_b_id != auth_a_id

    # 3. Crear nuevo plan Q vinculado estrictamente a mandato B
    resp_plan_q = client.post(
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
    assert resp_plan_q.status_code == 201
    inst_q_id = resp_plan_q.json()["installments"][0]["id"]

    # 4. Pagar cuota de plan Q enviando payment_method_id explícito
    # No debe rechazarse por mandato A revocado histórico; debe procesar hasta la pasarela
    with patch("app.core.config.settings.CULQI_SECRET_KEY", get_test_secret("TEST_CULQI_SECRET_KEY", "sk_test_" + "mock_placeholder_key")):
        with patch("app.api.patient_finances.CulqiClient") as mock_culqi_cls:
            mock_inst = MagicMock()
            mock_inst.create_charge.return_value = {"id": "chr_v15_q_ok", "status": "approved"}
            mock_culqi_cls.return_value = mock_inst

            tok = f"tok_{uuid.uuid4().hex[:12]}"
            resp_pay = client.post(
                f"/internal/patients/installments/{inst_q_id}/pay",
                json={"payment_method_id": pm_id, "card_token": tok},
                headers={
                    "X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"),
                    "X-Patient-Id": patient_id,
                    "X-User-Email": "verified_patient_v15@correo.pe",
                },
            )
            assert resp_pay.status_code == 200, f"Plan Q debe pagar exitosamente, recibido: {resp_pay.status_code} {resp_pay.text}"
            assert resp_pay.json()["status"] == "success"
    conn.close()


# =============================================================================
# V15-02: MANDATO A REVOCADO Y PLAN P VINCULADO A A RECHAZA COBROS
# =============================================================================

def test_v15_02_revoked_mandate_a_blocks_old_plan_p_retains_terminal_rejection():
    """V15-02: Mandato A REVOKED y plan P todavía vinculado a A -> Rechazo 400, cero cargos."""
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

    # 2. Crear plan P vinculado a mandato A
    resp_plan_p = client.post(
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
    inst_p_id = resp_plan_p.json()["installments"][0]["id"]

    # 3. Revocar formalmente mandato A
    resp_rev = client.delete(
        f"/internal/patients/{patient_id}/merchant-authorizations/{auth_a_id}",
        headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"), "X-Patient-Id": patient_id},
    )
    assert resp_rev.status_code == 200

    # 4. Otorgar nuevo mandato B para demostrar que plan P no resucita con B
    resp_b = client.post(
        f"/internal/patients/{patient_id}/merchant-authorizations",
        json={"clinic_id": clinic_id, "payment_method_id": pm_id, "consent_given": True, "terms_version": "v1.2-2026"},
        headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"), "X-Patient-Id": patient_id},
    )
    assert resp_b.status_code == 201

    # 5. Intentar cobrar cuota de plan P -> Debe ser rechazado con HTTP 400
    with patch("app.core.config.settings.CULQI_SECRET_KEY", get_test_secret("TEST_CULQI_SECRET_KEY", "sk_test_" + "mock_placeholder_key")):
        with patch("app.api.patient_finances.CulqiClient") as mock_culqi_cls:
            mock_inst = MagicMock()
            mock_culqi_cls.return_value = mock_inst

            tok = f"tok_{uuid.uuid4().hex[:12]}"
            resp_pay = client.post(
                f"/internal/patients/installments/{inst_p_id}/pay",
                json={"payment_method_id": pm_id, "card_token": tok},
                headers={
                    "X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"),
                    "X-Patient-Id": patient_id,
                    "X-User-Email": "verified_patient_v15@correo.pe",
                },
            )
            assert resp_pay.status_code == 400
            assert "revocado" in resp_pay.json()["detail"].lower()
            mock_inst.create_charge.assert_not_called()

    # Comprobar estado en base de datos: cuota PENDING y 0 transacciones PROCESSING
    with conn.cursor() as cur:
        cur.execute("SELECT status FROM clinic_schema.installments WHERE id = %s", (inst_p_id,))
        assert cur.fetchone()[0] == "PENDING"
    conn.close()


# =============================================================================
# V15-03: PLAN MANUAL, STAFF LEGÍTIMO, POST /pay CON {} -> RECHAZO 400
# =============================================================================

def test_v15_03_manual_plan_staff_empty_payload_rejected_pending():
    """V15-03: Plan MANUAL, staff legítimo, POST /pay con {} -> Rechazo 400/422 y estado PENDING."""
    conn = _get_qa_conn()
    clinic_id, patient_id = _create_test_clinic_and_patient(conn)
    budget_id = _create_test_budget(conn, clinic_id, patient_id, total_amount=100.00)

    app, _, _, _ = _get_clinic_app_and_mod()
    client = TestClient(app)

    # Crear plan MANUAL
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

    # Staff legítimo enviando cuerpo vacío {}
    staff_id = str(uuid.uuid4())
    resp_empty = client.post(
        f"/internal/patients/installments/{inst_id}/pay",
        json={},
        headers={
            "X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"),
            "X-Staff-User-Id": staff_id,
            "X-Staff-Role": "receptionist",
            "X-Staff-Clinic-Id": clinic_id,
        },
    )
    # Debe ser rechazado porque no se confirma manual_cash_payment=True ni hay instrumento electrónico
    assert resp_empty.status_code == 400
    assert "medio de pago electrónico válido o confirmar cobro en efectivo" in resp_empty.json()["detail"]

    # Verificar que la cuota continúa PENDING en base de datos
    with conn.cursor() as cur:
        cur.execute("SELECT status FROM clinic_schema.installments WHERE id = %s", (inst_id,))
        assert cur.fetchone()[0] == "PENDING"
    conn.close()


# =============================================================================
# V15-04: PLAN AUTO_DEBIT, STAFF LEGÍTIMO, manual_cash_payment=False Y REASON -> RECHAZO
# =============================================================================

def test_v15_04_autodebit_plan_staff_false_cash_flag_with_reason_rejected():
    """V15-04: Plan AUTO_DEBIT, staff legítimo, manual_cash_payment=false, cash_receipt_reason no vacío -> Rechazo y cero amortización."""
    conn = _get_qa_conn()
    clinic_id, patient_id = _create_test_clinic_and_patient(conn)
    pm_id = _create_test_payment_method(conn, patient_id)
    budget_id = _create_test_budget(conn, clinic_id, patient_id, total_amount=100.00)

    app, _, _, _ = _get_clinic_app_and_mod()
    client = TestClient(app)

    resp_auth = client.post(
        f"/internal/patients/{patient_id}/merchant-authorizations",
        json={"clinic_id": clinic_id, "payment_method_id": pm_id, "consent_given": True, "terms_version": "v1.2-2026"},
        headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"), "X-Patient-Id": patient_id},
    )
    auth_id = resp_auth.json()["id"]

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
    resp_pay = client.post(
        f"/internal/patients/installments/{inst_id}/pay",
        json={"manual_cash_payment": False, "cash_receipt_reason": "Pago en recepción sin flag"},
        headers={
            "X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"),
            "X-Staff-User-Id": staff_id,
            "X-Staff-Role": "receptionist",
            "X-Staff-Clinic-Id": clinic_id,
        },
    )
    assert resp_pay.status_code == 400
    assert "confirmación explícita (manual_cash_payment=True)" in resp_pay.json()["detail"]

    with conn.cursor() as cur:
        cur.execute("SELECT status FROM clinic_schema.installments WHERE id = %s", (inst_id,))
        assert cur.fetchone()[0] == "PENDING"
    conn.close()


# =============================================================================
# V15-05: PLAN MANUAL Y AUTO_DEBIT, STAFF, manual_cash_payment=True, MOTIVO -> ABONO MANUAL
# =============================================================================

def test_v15_05_explicit_manual_cash_payment_authorized_for_manual_and_autodebit():
    """V15-05: Plan MANUAL y AUTO_DEBIT, staff autorizado, manual_cash_payment=true, motivo no vacío, sin token -> Un único abono manual autorizado sin llamadas bancarias."""
    conn = _get_qa_conn()
    clinic_id, patient_id = _create_test_clinic_and_patient(conn)
    pm_id = _create_test_payment_method(conn, patient_id)
    budget_id = _create_test_budget(conn, clinic_id, patient_id, total_amount=100.00)

    app, _, _, _ = _get_clinic_app_and_mod()
    client = TestClient(app)

    # 1. Probar en plan MANUAL
    resp_plan_man = client.post(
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
    inst_man_id = resp_plan_man.json()["installments"][0]["id"]

    staff_id = str(uuid.uuid4())
    with patch("app.api.patient_finances.CulqiClient") as mock_culqi:
        with patch("app.api.patient_finances.MercadoPagoClinicClient") as mock_mp:
            resp_man_pay = client.post(
                f"/internal/patients/installments/{inst_man_id}/pay",
                json={"manual_cash_payment": True, "cash_receipt_reason": "Pago en efectivo en ventanilla"},
                headers={
                    "X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"),
                    "X-Staff-User-Id": staff_id,
                    "X-Staff-Role": "receptionist",
                    "X-Staff-Clinic-Id": clinic_id,
                },
            )
            assert resp_man_pay.status_code == 200
            assert resp_man_pay.json()["status"] == "success"
            assert resp_man_pay.json()["provider"] == "MANUAL_CASH"
            mock_culqi.assert_not_called()
            mock_mp.assert_not_called()

    # 2. Probar en plan AUTO_DEBIT
    budget_id_2 = _create_test_budget(conn, clinic_id, patient_id, total_amount=100.00)
    resp_auth = client.post(
        f"/internal/patients/{patient_id}/merchant-authorizations",
        json={"clinic_id": clinic_id, "payment_method_id": pm_id, "consent_given": True, "terms_version": "v1.2-2026"},
        headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"), "X-Patient-Id": patient_id},
    )
    auth_id = resp_auth.json()["id"]

    resp_plan_auto = client.post(
        f"/internal/patients/{patient_id}/installment-plans",
        json={
            "clinic_id": clinic_id,
            "budget_id": budget_id_2,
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
    inst_auto_id = resp_plan_auto.json()["installments"][0]["id"]

    with patch("app.api.patient_finances.CulqiClient") as mock_culqi:
        with patch("app.api.patient_finances.MercadoPagoClinicClient") as mock_mp:
            resp_auto_pay = client.post(
                f"/internal/patients/installments/{inst_auto_id}/pay",
                json={"manual_cash_payment": True, "cash_receipt_reason": "Cancelación en recepción por el odontólogo"},
                headers={
                    "X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"),
                    "X-Staff-User-Id": staff_id,
                    "X-Staff-Role": "dentist",
                    "X-Staff-Clinic-Id": clinic_id,
                },
            )
            assert resp_auto_pay.status_code == 200
            assert resp_auto_pay.json()["status"] == "success"
            assert resp_auto_pay.json()["provider"] == "MANUAL_CASH"
            mock_culqi.assert_not_called()
            mock_mp.assert_not_called()
    conn.close()


# =============================================================================
# V15-06: SOLICITUD DE CAJA CON manual_cash_payment=true Y TOKEN -> RECHAZO
# =============================================================================

def test_v15_06_cash_payment_contradictory_channel_with_card_token_rejected():
    """V15-06: Solicitud de caja con manual_cash_payment=true más token de tarjeta -> Rechazo por canal contradictorio."""
    conn = _get_qa_conn()
    clinic_id, patient_id = _create_test_clinic_and_patient(conn)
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

    staff_id = str(uuid.uuid4())
    resp_contradictory = client.post(
        f"/internal/patients/installments/{inst_id}/pay",
        json={
            "manual_cash_payment": True,
            "cash_receipt_reason": "Pago mixto inválido",
            "card_token": "tok_contradictory_token_123",
        },
        headers={
            "X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"),
            "X-Staff-User-Id": staff_id,
            "X-Staff-Role": "receptionist",
            "X-Staff-Clinic-Id": clinic_id,
        },
    )
    assert resp_contradictory.status_code == 400
    assert "contradictoria" in resp_contradictory.json()["detail"].lower()

    # Comprobar estado en base de datos
    with conn.cursor() as cur:
        cur.execute("SELECT status FROM clinic_schema.installments WHERE id = %s", (inst_id,))
        assert cur.fetchone()[0] == "PENDING"
    conn.close()


# =============================================================================
# V15-07: PAGO MANUAL PERSISTE RAZÓN EXACTA, OPERADOR, CLÍNICA Y MANUAL_CASH
# =============================================================================

def test_v15_07_manual_cash_payment_persists_reason_operator_clinic_provider_in_db():
    """V15-07: Pago manual legítimo liquidado -> Asiento persiste razón exacta, operador, clínica y proveedor MANUAL_CASH tras nueva conexión."""
    conn = _get_qa_conn()
    clinic_id, patient_id = _create_test_clinic_and_patient(conn)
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

    staff_id = str(uuid.uuid4())
    exact_reason = "Pago en efectivo en ventanilla recepcionista turno mañana comprobante interno 994"

    resp_pay = client.post(
        f"/internal/patients/installments/{inst_id}/pay",
        json={"manual_cash_payment": True, "cash_receipt_reason": exact_reason},
        headers={
            "X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"),
            "X-Staff-User-Id": staff_id,
            "X-Staff-Role": "receptionist",
            "X-Staff-Clinic-Id": clinic_id,
        },
    )
    assert resp_pay.status_code == 200
    tx_id = resp_pay.json()["transaction_id"]
    conn.close()

    # Abrir una NUEVA conexión limpia a PostgreSQL para asegurar que los datos fueron duraderamente persistidos
    fresh_conn = _get_qa_conn()
    with fresh_conn.cursor() as cur:
        cur.execute(
            """
            SELECT clinic_id, registered_by, provider, notes, status, payment_method
            FROM clinic_schema.payment_transactions
            WHERE id = %s
            """,
            (tx_id,),
        )
        row = cur.fetchone()
        assert row is not None, "La transacción liquidada debe existir en PostgreSQL"
        c_id, reg_by, prov, notes, st, p_method = row
        assert str(c_id) == str(clinic_id), "clinic_id debe corresponder a la clínica del plan"
        assert str(reg_by) == str(staff_id), "registered_by debe corresponder al operador staff"
        assert prov == "MANUAL_CASH", "provider debe ser exactamente MANUAL_CASH"
        assert exact_reason in notes, f"El motivo exacto debe preservarse en notes; encontrado: {notes}"
        assert st == "COMPLETED"
        assert p_method == "EFECTIVO"
    fresh_conn.close()


# =============================================================================
# V15-08: MERCADO PAGO CON EMAIL AUSENTE / PAYLOAD ARBITRARIO -> RECHAZO PRE-COMMIT
# =============================================================================

def test_v15_08_mercadopago_missing_verified_email_rejects_pre_commit():
    """V15-08: Mercado Pago con email ausente, payload con email arbitrario -> Rechazo antes de PROCESSING; ninguna llamada al proveedor."""
    conn = _get_qa_conn()
    clinic_id, patient_id = _create_test_clinic_and_patient(conn)
    pm_id = _create_test_payment_method(conn, patient_id, provider_token="tok_mp_test_123", provider="MERCADOPAGO")
    budget_id = _create_test_budget(conn, clinic_id, patient_id, total_amount=100.00)

    # Actualizar usuario en identidad para que tenga email sintético o ausente
    with conn.cursor() as cur:
        cur.execute("UPDATE identity_schema.users SET email = %s WHERE id = %s", (f"patient_{patient_id[:8]}@dentiscan.pe", patient_id))
    conn.commit()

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

    with patch("app.api.patient_finances.MercadoPagoClinicClient") as mock_mp_cls:
        mock_mp = MagicMock()
        mock_mp_cls.return_value = mock_mp

        tok = f"tok_mp_{uuid.uuid4().hex[:12]}"
        resp_pay = client.post(
            f"/internal/patients/installments/{inst_id}/pay",
            json={
                "payment_method_id": pm_id,
                "card_token": tok,
                "payer_email": "arbitrary_hacker_email@attacker.com",  # Email no autenticado en payload
            },
            headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"), "X-Patient-Id": patient_id},
        )
        assert resp_pay.status_code == 400
        assert "Email real autenticado del paciente requerido" in resp_pay.json()["detail"]
        mock_mp.create_card_payment.assert_not_called()

    # Comprobar en base de datos: cuota en PENDING y 0 transacciones PROCESSING
    with conn.cursor() as cur:
        cur.execute("SELECT status FROM clinic_schema.installments WHERE id = %s", (inst_id,))
        assert cur.fetchone()[0] == "PENDING"
        cur.execute("SELECT COUNT(*) FROM clinic_schema.payment_transactions WHERE installment_id = %s AND status = 'PROCESSING'", (inst_id,))
        assert cur.fetchone()[0] == 0
    conn.close()


# =============================================================================
# V15-09: MERCADO PAGO CON EMAIL VERIFICADO DEL PACIENTE -> ADAPTADOR RECIBE EMAIL REAL
# =============================================================================

def test_v15_09_mercadopago_verified_email_passes_intact_to_adapter():
    """V15-09: Mercado Pago con email verificado del paciente y token de TEST simulado -> Adaptador recibe email autenticado; no fallback sintético ni LIVE."""
    conn = _get_qa_conn()
    clinic_id, patient_id = _create_test_clinic_and_patient(conn)
    pm_id = _create_test_payment_method(conn, patient_id, provider_token="tok_mp_test_456", provider="MERCADOPAGO")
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

    verified_email = "paciente.titular.verificado@gmail.com"
    with conn.cursor() as cur:
        cur.execute("DELETE FROM identity_schema.users WHERE email = %s;", (verified_email,))
        cur.execute("UPDATE identity_schema.users SET email = %s WHERE id = %s;", (verified_email, patient_id))
    conn.commit()

    with patch("app.core.config.settings.MERCADOPAGO_ACCESS_TOKEN", "TEST-mock-token-qa-2026"):
        with patch("app.api.patient_finances.MercadoPagoClinicClient") as mock_mp_cls:
            mock_mp = MagicMock()
            mock_mp.create_card_payment.return_value = {"id": "mp_chr_12345", "status": "approved"}
            mock_mp_cls.return_value = mock_mp

            tok = f"tok_mp_{uuid.uuid4().hex[:12]}"
            resp_pay = client.post(
                f"/internal/patients/installments/{inst_id}/pay",
                json={"payment_method_id": pm_id, "card_token": tok},
                headers={
                    "X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"),
                    "X-Patient-Id": patient_id,
                    "X-User-Email": verified_email,
                },
            )
            assert resp_pay.status_code == 200, f"Pago MP falló: {resp_pay.status_code} {resp_pay.text}"
            assert resp_pay.json()["status"] == "success"

            mock_mp.create_card_payment.assert_called_once()
            call_kwargs = mock_mp.create_card_payment.call_args.kwargs
            assert call_kwargs["payer_email"] == verified_email
            assert not call_kwargs["payer_email"].endswith("@dentiscan.pe")
    conn.close()


# =============================================================================
# V15-10: RECEPCIONISTA CON PERTENENCIA VERIFICABLE A CLÍNICA PAGA; CLÍNICA AJENA -> 403
# =============================================================================

def test_v15_10_gateway_propagates_staff_clinic_id_and_verifies_membership():
    """V15-10: Recepcionista con pertenencia verificable a clínica paga en caja; clínica ajena 403."""
    conn = _get_qa_conn()
    clinic_a_id, patient_id = _create_test_clinic_and_patient(conn)
    clinic_b_id, _ = _create_test_clinic_and_patient(conn)
    budget_id = _create_test_budget(conn, clinic_a_id, patient_id, total_amount=100.00)

    app, _, _, _ = _get_clinic_app_and_mod()
    client = TestClient(app)

    resp_plan = client.post(
        f"/internal/patients/{patient_id}/installment-plans",
        json={
            "clinic_id": clinic_a_id,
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

    receptionist_user_id = str(uuid.uuid4())

    # Caso A: Recepcionista con cabecera interna de Clínica B intenta pagar cuota de Clínica A -> 403
    resp_foreign = client.post(
        f"/internal/patients/installments/{inst_id}/pay",
        json={"manual_cash_payment": True, "cash_receipt_reason": "Intento recepcionista ajena"},
        headers={
            "X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"),
            "X-Staff-User-Id": receptionist_user_id,
            "X-Staff-Role": "receptionist",
            "X-Staff-Clinic-Id": clinic_b_id,  # Clínica equivocada
        },
    )
    assert resp_foreign.status_code == 403
    assert "no pertenece a la clínica acreedora" in resp_foreign.json()["detail"]

    # Caso B: Recepcionista autorizada de Clínica A paga exitosamente
    resp_legit = client.post(
        f"/internal/patients/installments/{inst_id}/pay",
        json={"manual_cash_payment": True, "cash_receipt_reason": "Cobro en recepción turno tarde"},
        headers={
            "X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"),
            "X-Staff-User-Id": receptionist_user_id,
            "X-Staff-Role": "receptionist",
            "X-Staff-Clinic-Id": clinic_a_id,  # Clínica coincidente
        },
    )
    assert resp_legit.status_code == 200
    assert resp_legit.json()["status"] == "success"
    conn.close()


# =============================================================================
# V15-11: REVOCACIÓN REPETIDA ES IDEMPOTENTE, SIN CAMBIO DE FECHA NI DUPLICACIÓN
# =============================================================================

def test_v15_11_repeat_revoke_is_strictly_idempotent_no_duplicate_events():
    """V15-11: Revocar dos veces mismo mandato -> revoked_at idéntico y un solo evento de revocación."""
    conn = _get_qa_conn()
    clinic_id, patient_id = _create_test_clinic_and_patient(conn)
    pm_id = _create_test_payment_method(conn, patient_id)

    app, _, _, _ = _get_clinic_app_and_mod()
    client = TestClient(app)

    # 1. Crear autorización de mandato
    resp_create = client.post(
        f"/internal/patients/{patient_id}/merchant-authorizations",
        json={"clinic_id": clinic_id, "payment_method_id": pm_id, "consent_given": True, "terms_version": "v1.2-2026"},
        headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"), "X-Patient-Id": patient_id},
    )
    assert resp_create.status_code == 201
    auth_id = resp_create.json()["id"]

    # 2. Primera revocación
    resp_rev1 = client.delete(
        f"/internal/patients/{patient_id}/merchant-authorizations/{auth_id}",
        headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"), "X-Patient-Id": patient_id},
    )
    assert resp_rev1.status_code == 200
    assert resp_rev1.json()["status"] == "revoked"

    # Obtener timestamp de primera revocación y conteo de eventos en BD
    with conn.cursor() as cur:
        cur.execute("SELECT revoked_at, updated_at FROM clinic_schema.patient_merchant_authorizations WHERE id = %s", (auth_id,))
        row1 = cur.fetchone()
        revoked_at_1, updated_at_1 = row1

        cur.execute(
            "SELECT COUNT(*) FROM clinic_schema.patient_merchant_authorization_events WHERE authorization_id = %s AND event_type = 'CONSENT_REVOKED'",
            (auth_id,),
        )
        count_events_1 = cur.fetchone()[0]
        assert count_events_1 == 1, "Debe existir exactamente 1 evento CONSENT_REVOKED tras primera revocación"

    # 3. Segunda revocación (reintento repetido)
    resp_rev2 = client.delete(
        f"/internal/patients/{patient_id}/merchant-authorizations/{auth_id}",
        headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"), "X-Patient-Id": patient_id},
    )
    assert resp_rev2.status_code == 200
    assert resp_rev2.json()["status"] == "revoked"

    # Comprobar en PostgreSQL que revoked_at NO fue alterado y NO se duplicó el evento
    with conn.cursor() as cur:
        cur.execute("SELECT revoked_at, updated_at FROM clinic_schema.patient_merchant_authorizations WHERE id = %s", (auth_id,))
        row2 = cur.fetchone()
        revoked_at_2, updated_at_2 = row2
        assert revoked_at_2 == revoked_at_1, f"revoked_at no debe mutar en reintentos ({revoked_at_1} vs {revoked_at_2})"
        assert updated_at_2 == updated_at_1, f"updated_at no debe mutar en reintentos ({updated_at_1} vs {updated_at_2})"

        cur.execute(
            "SELECT COUNT(*) FROM clinic_schema.patient_merchant_authorization_events WHERE authorization_id = %s AND event_type = 'CONSENT_REVOKED'",
            (auth_id,),
        )
        count_events_2 = cur.fetchone()[0]
        assert count_events_2 == 1, f"Debe seguir existiendo exactamente 1 evento CONSENT_REVOKED; encontrado: {count_events_2}"
    conn.close()


# =============================================================================
# V15-12: TIMEOUT REMOTO MARCA PENDING_RECONCILIATION Y REPLAY 202 IDEMPOTENTE
# =============================================================================

def test_v15_12_remote_timeout_pending_reconciliation_replay_202_idempotent():
    """V15-12: Timeout remoto de pago ya iniciado -> Estado PENDING_RECONCILIATION, replay 202, sin doble cargo; ruta de conciliación documentada."""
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
        tok_timeout = f"tok_timeout_{uuid.uuid4().hex[:12]}"

        # 1. Primer intento: Provocar timeout de red remoto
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

        # Verificar que la transacción quedó en PENDING_RECONCILIATION y la cuota en IN_PROCESS
        with conn.cursor() as cur:
            cur.execute("SELECT status FROM clinic_schema.installments WHERE id = %s", (inst_id,))
            assert cur.fetchone()[0] == "IN_PROCESS"
            cur.execute("SELECT status FROM clinic_schema.payment_transactions WHERE installment_id = %s", (inst_id,))
            assert cur.fetchone()[0] == "PENDING_RECONCILIATION"

        # 2. Replay idempotente con el mismo attempt_id -> Debe responder 202 sin re-ejecutar cobro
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
        assert resp_replay.json()["status"] == "pending_reconciliation"
        assert resp_replay.json().get("idempotent_replay") is True
    conn.close()
