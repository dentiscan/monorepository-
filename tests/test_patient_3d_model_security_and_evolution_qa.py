"""
Pruebas Automatizadas de Backend: Modelo 3D Evolutivo del Paciente (DentiScan)
=============================================================================
Cubre los requisitos de la tesis:
- Prueba 1: Plan aceptado sin pago -> 3D bloqueado (is_empty: True).
- Prueba 2: Pago completo -> 3D desbloqueado (payment_status: 'PAID').
- Prueba 3: Cuotas activas con 1ra cuota pagada -> 3D desbloqueado ('ACTIVE_INSTALLMENTS').
- Prueba 4: Dos planes pagados independientes -> Ambos coexisten en selector sin mezcla.
- Prueba 32: Seguridad -> Paciente A no puede consultar el modelo 3D de Paciente B (HTTP 403).
"""
import os as _os, sys as _sys
_REPO_ROOT = _os.path.dirname(_os.path.dirname(_os.path.abspath(__file__)))
if _REPO_ROOT not in _sys.path:
    _sys.path.insert(0, _REPO_ROOT)
from tests.qa_env import get_qa_test_password

import os
import uuid
import pytest
import requests
from psycopg2.extras import RealDictCursor

from tests.qa_safety_guard import (
    verify_environment_flag,
    get_test_db_connection,
    QA_GATEWAY_PORT,
)

verify_environment_flag()

GATEWAY_URL = f"http://localhost:{QA_GATEWAY_PORT}"


@pytest.fixture
def db_conn():
    conn = get_test_db_connection()
    yield conn
    conn.rollback()
    conn.close()


def _register_and_login_patient(prefix: str):
    suffix = uuid.uuid4().hex[:8]
    email = f"{prefix}_{suffix}@example.com"
    pwd = get_qa_test_password("QA_TEST_PATIENT_PASSWORD")
    r = requests.post(f"{GATEWAY_URL}/api/v1/registration/patient", json={
        "full_name": f"Test {prefix.capitalize()} {suffix}",
        "email": email,
        "password": pwd,
        "phone": "+51 987654321",
        "consent_accepted": True,
    }, timeout=10)
    assert r.status_code == 201, f"Registro falló: {r.text}"

    login_r = requests.post(f"{GATEWAY_URL}/api/v1/auth/login", json={"email": email, "password": pwd}, timeout=10)
    assert login_r.status_code == 200, f"Login falló: {login_r.text}"
    data = login_r.json()
    user_id = data["user"]["id"]
    token = data["access_token"]

    # Obtener el patient_id desde identity_schema.patient_profiles
    conn = get_test_db_connection()
    cur = conn.cursor(cursor_factory=RealDictCursor)
    cur.execute("SELECT id, clinic_id FROM identity_schema.patient_profiles WHERE user_id = %s;", (user_id,))
    prof = cur.fetchone()
    patient_id = str(prof["id"]) if prof else user_id
    clinic_id = str(prof["clinic_id"]) if prof and prof["clinic_id"] else str(uuid.uuid4())
    cur.close()
    conn.close()

    return {
        "user_id": user_id,
        "patient_id": patient_id,
        "clinic_id": clinic_id,
        "email": email,
        "token": token,
    }


@pytest.fixture
def qa_two_patients_and_clinic(db_conn):
    pat_a = _register_and_login_patient("pat_3d_a")
    pat_b = _register_and_login_patient("pat_3d_b")

    cur = db_conn.cursor()
    # Asegurar que ambos tengan una clínica vinculada
    clinic_id = pat_a["clinic_id"]
    cur.execute("""
        INSERT INTO clinic_schema.clinics (id, professional_id, name, address, city, district, latitude, longitude, is_active)
        VALUES (%s, %s, 'Clínica 3D QA', 'Av. 3D 123', 'Huánuco', 'Huánuco', -9.93, -76.24, true)
        ON CONFLICT (id) DO NOTHING;
    """, (clinic_id, str(uuid.uuid4())))
    cur.execute("UPDATE identity_schema.patient_profiles SET clinic_id = %s WHERE id IN (%s, %s);", (clinic_id, pat_a["patient_id"], pat_b["patient_id"]))
    db_conn.commit()

    yield {
        "clinic_id": clinic_id,
        "patient_a": pat_a,
        "patient_b": pat_b,
    }

    # Teardown
    try:
        cur.execute("DELETE FROM clinic_schema.budget_items WHERE budget_id IN (SELECT id FROM clinic_schema.treatment_budgets WHERE clinic_id = %s);", (clinic_id,))
        cur.execute("DELETE FROM clinic_schema.installments WHERE plan_id IN (SELECT id FROM clinic_schema.installment_plans WHERE clinic_id = %s);", (clinic_id,))
        cur.execute("DELETE FROM clinic_schema.installment_plans WHERE clinic_id = %s;", (clinic_id,))
        cur.execute("DELETE FROM clinic_schema.treatment_budgets WHERE clinic_id = %s;", (clinic_id,))
        cur.execute("DELETE FROM identity_schema.patient_profiles WHERE user_id IN (%s, %s);", (pat_a["user_id"], pat_b["user_id"]))
        cur.execute("DELETE FROM identity_schema.users WHERE id IN (%s, %s);", (pat_a["user_id"], pat_b["user_id"]))
        cur.execute("DELETE FROM clinic_schema.clinics WHERE id = %s;", (clinic_id,))
        db_conn.commit()
    except Exception:
        db_conn.rollback()


def test_01_plan_accepted_without_payment_leaves_3d_locked(qa_two_patients_and_clinic, db_conn):
    """Prueba 1: Plan aceptado sin pago -> 3D permanece bloqueado (is_empty: True)."""
    clinic_id = qa_two_patients_and_clinic["clinic_id"]
    pat_a = qa_two_patients_and_clinic["patient_a"]
    cur = db_conn.cursor()

    budget_id = str(uuid.uuid4())
    cur.execute(
        """
        INSERT INTO clinic_schema.treatment_budgets (id, clinic_id, patient_id, title, version, total_amount, currency, status)
        VALUES (%s, %s, %s, 'Plan Sin Pago', 1, 300.00, 'PEN', 'APPROVED');
        """,
        (budget_id, clinic_id, pat_a["patient_id"]),
    )
    cur.execute(
        """
        INSERT INTO clinic_schema.budget_items (id, budget_id, procedure_name, tooth_number, unit_price, subtotal, notes)
        VALUES (%s, %s, 'Resina Simple', 14, 300.00, 300.00, 'Caries oclusal inicial');
        """,
        (str(uuid.uuid4()), budget_id),
    )
    db_conn.commit()

    headers = {"Authorization": f"Bearer {pat_a['token']}"}
    resp = requests.get(f"{GATEWAY_URL}/api/v1/patient/evolutionary-3d-model", headers=headers, timeout=10)
    assert resp.status_code == 200
    data = resp.json()
    assert data["is_empty"] is True
    assert len(data["unlocked_plans"]) == 0
    assert "no habilitado" in data["message"].lower()


def test_02_plan_accepted_with_full_payment_unlocks_3d(qa_two_patients_and_clinic, db_conn):
    """Prueba 2: Plan aceptado y pagado al 100% -> 3D desbloqueado (payment_status: PAID)."""
    clinic_id = qa_two_patients_and_clinic["clinic_id"]
    pat_a = qa_two_patients_and_clinic["patient_a"]
    cur = db_conn.cursor()

    budget_id = str(uuid.uuid4())
    plan_id = str(uuid.uuid4())
    cur.execute(
        """
        INSERT INTO clinic_schema.treatment_budgets (id, clinic_id, patient_id, title, version, total_amount, currency, status, treatment_duration_value, treatment_duration_unit)
        VALUES (%s, %s, %s, 'Plan Blanqueamiento', 1, 350.00, 'PEN', 'PAID', 12, 'meses');
        """,
        (budget_id, clinic_id, pat_a["patient_id"]),
    )
    cur.execute(
        """
        INSERT INTO clinic_schema.budget_items (id, budget_id, procedure_name, tooth_number, unit_price, subtotal, notes)
        VALUES (%s, %s, 'Blanqueamiento Dental', 46, 350.00, 350.00, 'Pieza 46 D1 Leve Prioridad Alta');
        """,
        (str(uuid.uuid4()), budget_id),
    )
    cur.execute(
        """
        INSERT INTO clinic_schema.installment_plans (id, clinic_id, patient_id, budget_id, total_amount, number_of_installments, status, pending_balance)
        VALUES (%s, %s, %s, %s, 350.00, 1, 'COMPLETED', 0.00);
        """,
        (plan_id, clinic_id, pat_a["user_id"], budget_id),
    )
    db_conn.commit()

    headers = {"Authorization": f"Bearer {pat_a['token']}"}
    resp = requests.get(f"{GATEWAY_URL}/api/v1/patient/evolutionary-3d-model", headers=headers, timeout=10)
    assert resp.status_code == 200
    data = resp.json()
    assert data["is_empty"] is False
    assert len(data["unlocked_plans"]) >= 1

    unlocked = next(p for p in data["unlocked_plans"] if p["id"] == budget_id)
    assert unlocked["payment_status"] == "PAID"
    assert unlocked["duration_formatted"] == "12 meses"
    assert unlocked["total_amount"] == 350.0

    tooth_46 = unlocked["teeth_data"]["46"]
    assert tooth_46["fdi"] == 46
    assert tooth_46["maxilla"] == "I"
    assert tooth_46["has_findings"] is True
    assert tooth_46["treatment_name"] == "Blanqueamiento Dental"
    assert tooth_46["severity"] == "D1"
    assert tooth_46["priority"] == "ALTA"


def test_03_active_installments_with_first_paid_unlocks_with_cuotas_activas(qa_two_patients_and_clinic, db_conn):
    """Prueba 3: Cuotas activas con 1ra cuota pagada -> 3D desbloqueado (payment_status: ACTIVE_INSTALLMENTS)."""
    clinic_id = qa_two_patients_and_clinic["clinic_id"]
    pat_a = qa_two_patients_and_clinic["patient_a"]
    cur = db_conn.cursor()

    budget_id = str(uuid.uuid4())
    plan_id = str(uuid.uuid4())
    inst_1 = str(uuid.uuid4())
    inst_2 = str(uuid.uuid4())

    cur.execute(
        """
        INSERT INTO clinic_schema.treatment_budgets (id, clinic_id, patient_id, title, version, total_amount, currency, status, treatment_duration_value, treatment_duration_unit)
        VALUES (%s, %s, %s, 'Plan Financiado', 2, 600.00, 'PEN', 'APPROVED', 6, 'meses');
        """,
        (budget_id, clinic_id, pat_a["patient_id"]),
    )
    cur.execute(
        """
        INSERT INTO clinic_schema.budget_items (id, budget_id, procedure_name, tooth_number, unit_price, subtotal, notes)
        VALUES (%s, %s, 'Endodoncia Unirradicular', 21, 600.00, 600.00, 'Lesión profunda D3 Prioridad Alta');
        """,
        (str(uuid.uuid4()), budget_id),
    )
    cur.execute(
        """
        INSERT INTO clinic_schema.installment_plans (id, clinic_id, patient_id, budget_id, total_amount, number_of_installments, status, pending_balance)
        VALUES (%s, %s, %s, %s, 600.00, 2, 'ACTIVE', 300.00);
        """,
        (plan_id, clinic_id, pat_a["user_id"], budget_id),
    )
    cur.execute(
        """
        INSERT INTO clinic_schema.installments (id, plan_id, installment_number, amount, due_date, status, paid_amount, pending_balance)
        VALUES (%s, %s, 1, 300.00, NOW(), 'PAID', 300.00, 0.00);
        """,
        (inst_1, plan_id),
    )
    cur.execute(
        """
        INSERT INTO clinic_schema.installments (id, plan_id, installment_number, amount, due_date, status, paid_amount, pending_balance)
        VALUES (%s, %s, 2, 300.00, NOW() + INTERVAL '30 days', 'PENDING', 0.00, 300.00);
        """,
        (inst_2, plan_id),
    )
    db_conn.commit()

    headers = {"Authorization": f"Bearer {pat_a['token']}"}
    resp = requests.get(f"{GATEWAY_URL}/api/v1/patient/evolutionary-3d-model", headers=headers, timeout=10)
    assert resp.status_code == 200
    data = resp.json()
    unlocked = next(p for p in data["unlocked_plans"] if p["id"] == budget_id)
    assert unlocked["payment_status"] == "ACTIVE_INSTALLMENTS"
    assert unlocked["paid_installments"] == 1
    assert unlocked["total_installments"] == 2
    assert unlocked["teeth_data"]["21"]["severity"] == "D3"


def test_04_multiple_paid_plans_coexist_in_selector(qa_two_patients_and_clinic, db_conn):
    """Prueba 4: Dos planes pagados independientes -> Coexisten en selector sin mezcla de datos."""
    clinic_id = qa_two_patients_and_clinic["clinic_id"]
    pat_a = qa_two_patients_and_clinic["patient_a"]
    cur = db_conn.cursor()

    # Plan 1: Pieza 14
    b1_id = str(uuid.uuid4())
    cur.execute(
        """
        INSERT INTO clinic_schema.treatment_budgets (id, clinic_id, patient_id, title, version, total_amount, currency, status, treatment_duration_value, treatment_duration_unit)
        VALUES (%s, %s, %s, 'Plan A - Superior', 1, 200.00, 'PEN', 'PAID', 6, 'meses');
        """,
        (b1_id, clinic_id, pat_a["patient_id"]),
    )
    cur.execute(
        """
        INSERT INTO clinic_schema.budget_items (id, budget_id, procedure_name, tooth_number, unit_price, subtotal, notes)
        VALUES (%s, %s, 'Resina Simple', 14, 200.00, 200.00, 'Pieza 14 D1');
        """,
        (str(uuid.uuid4()), b1_id),
    )

    # Plan 2: Pieza 37
    b2_id = str(uuid.uuid4())
    cur.execute(
        """
        INSERT INTO clinic_schema.treatment_budgets (id, clinic_id, patient_id, title, version, total_amount, currency, status, treatment_duration_value, treatment_duration_unit)
        VALUES (%s, %s, %s, 'Plan B - Inferior', 1, 450.00, 'PEN', 'PAID', 12, 'meses');
        """,
        (b2_id, clinic_id, pat_a["patient_id"]),
    )
    cur.execute(
        """
        INSERT INTO clinic_schema.budget_items (id, budget_id, procedure_name, tooth_number, unit_price, subtotal, notes)
        VALUES (%s, %s, 'Corona Cerámica', 37, 450.00, 450.00, 'Pieza 37 D2');
        """,
        (str(uuid.uuid4()), b2_id),
    )
    db_conn.commit()

    headers = {"Authorization": f"Bearer {pat_a['token']}"}
    resp = requests.get(f"{GATEWAY_URL}/api/v1/patient/evolutionary-3d-model", headers=headers, timeout=10)
    assert resp.status_code == 200
    data = resp.json()

    plan_ids = [p["id"] for p in data["unlocked_plans"]]
    assert b1_id in plan_ids
    assert b2_id in plan_ids

    plan_a = next(p for p in data["unlocked_plans"] if p["id"] == b1_id)
    plan_b = next(p for p in data["unlocked_plans"] if p["id"] == b2_id)

    # Plan A solo tiene pieza 14 con hallazgo, no pieza 37
    assert plan_a["teeth_data"]["14"]["has_findings"] is True
    assert plan_a["teeth_data"]["37"]["has_findings"] is False

    # Plan B solo tiene pieza 37 con hallazgo, no pieza 14
    assert plan_b["teeth_data"]["37"]["has_findings"] is True
    assert plan_b["teeth_data"]["14"]["has_findings"] is False


def test_05_cross_patient_security_rejection(qa_two_patients_and_clinic):
    """Prueba 32: Seguridad -> Paciente A no puede consultar modelo 3D de Paciente B (HTTP 403 Forbidden)."""
    pat_a = qa_two_patients_and_clinic["patient_a"]
    pat_b = qa_two_patients_and_clinic["patient_b"]

    # Paciente A envía su token pero pide la URL con patient_id de Paciente B
    headers_a = {"Authorization": f"Bearer {pat_a['token']}"}
    resp = requests.get(
        f"{GATEWAY_URL}/api/v1/patients/{pat_b['patient_id']}/evolutionary-3d-model",
        headers=headers_a,
        timeout=10,
    )
    assert resp.status_code == 403, f"Esperado 403, obtenido {resp.status_code}: {resp.text}"
    assert "No tienes autorización" in resp.json()["detail"]


def test_06_aggregated_teeth_joint_view_and_three_priority_sectors(qa_two_patients_and_clinic, db_conn):
    """Prueba 6: Vista conjunta agregada con tres prioridades simultáneas sobre la misma pieza FDI (46)."""
    clinic_id = qa_two_patients_and_clinic["clinic_id"]
    pat_a = qa_two_patients_and_clinic["patient_a"]
    cur = db_conn.cursor()

    # Plan A: Pieza 46 con Prioridad Baja
    b1_id = str(uuid.uuid4())
    cur.execute(
        """
        INSERT INTO clinic_schema.treatment_budgets (id, clinic_id, patient_id, title, version, total_amount, currency, status, treatment_duration_value, treatment_duration_unit)
        VALUES (%s, %s, %s, 'Plan Preventivo', 1, 100.00, 'PEN', 'PAID', 6, 'meses');
        """,
        (b1_id, clinic_id, pat_a["patient_id"]),
    )
    cur.execute(
        """
        INSERT INTO clinic_schema.budget_items (id, budget_id, procedure_name, tooth_number, unit_price, subtotal, notes)
        VALUES (%s, %s, 'Sellante', 46, 100.00, 100.00, 'Pieza 46 D1 Leve Prioridad Baja');
        """,
        (str(uuid.uuid4()), b1_id),
    )

    # Plan B: Pieza 46 con Prioridad Media
    b2_id = str(uuid.uuid4())
    cur.execute(
        """
        INSERT INTO clinic_schema.treatment_budgets (id, clinic_id, patient_id, title, version, total_amount, currency, status, treatment_duration_value, treatment_duration_unit)
        VALUES (%s, %s, %s, 'Plan Restaurador', 1, 180.00, 'PEN', 'PAID', 12, 'meses');
        """,
        (b2_id, clinic_id, pat_a["patient_id"]),
    )
    cur.execute(
        """
        INSERT INTO clinic_schema.budget_items (id, budget_id, procedure_name, tooth_number, unit_price, subtotal, notes)
        VALUES (%s, %s, 'Resina Compuesta', 46, 180.00, 180.00, 'Pieza 46 D2 Moderada Prioridad Media');
        """,
        (str(uuid.uuid4()), b2_id),
    )

    # Plan C: Pieza 46 con Prioridad Alta
    b3_id = str(uuid.uuid4())
    cur.execute(
        """
        INSERT INTO clinic_schema.treatment_budgets (id, clinic_id, patient_id, title, version, total_amount, currency, status, treatment_duration_value, treatment_duration_unit)
        VALUES (%s, %s, %s, 'Plan Endodoncia', 1, 500.00, 'PEN', 'PAID', 18, 'meses');
        """,
        (b3_id, clinic_id, pat_a["patient_id"]),
    )
    cur.execute(
        """
        INSERT INTO clinic_schema.budget_items (id, budget_id, procedure_name, tooth_number, unit_price, subtotal, notes)
        VALUES (%s, %s, 'Endodoncia Molar', 46, 500.00, 500.00, 'Pieza 46 D3 Severo Prioridad Alta Urgente');
        """,
        (str(uuid.uuid4()), b3_id),
    )
    db_conn.commit()

    headers = {"Authorization": f"Bearer {pat_a['token']}"}
    resp = requests.get(f"{GATEWAY_URL}/api/v1/patient/evolutionary-3d-model", headers=headers, timeout=10)
    assert resp.status_code == 200
    data = resp.json()

    assert "aggregated_teeth" in data
    agg_teeth = data["aggregated_teeth"]
    # En JSON keys pueden ser strings o ints
    tooth_46 = agg_teeth.get("46") or agg_teeth.get(46)
    assert tooth_46 is not None
    assert tooth_46["has_findings"] is True
    assert tooth_46["fdi"] == 46
    assert len(tooth_46["plan_entries"]) >= 3
    assert "BAJA" in tooth_46["priorities"]
    assert "MEDIA" in tooth_46["priorities"]
    assert "ALTA" in tooth_46["priorities"]
    assert tooth_46["severity"] == "D3"  # Máxima severidad diagnóstica
    assert len(tooth_46["severity_tags"]) >= 3
    assert len(tooth_46["all_treatments"]) >= 3

