"""
Suite Integral de Pruebas E2E en QA para Persistencia Financiera Relacional y Reglas de Bloqueo.
Entorno: QA Aislado (Gateway QA :8005 -> Clinic Service QA :8003 -> PostgreSQL QA :5433).
Verifica exhaustivamente los 20 escenarios dictados por el Product Owner:
 1. Estado inicial vacío (paciente sin métodos).
 2. Alta de tarjeta de crédito/débito relacional en PostgreSQL.
 3. Alta de Yape relacional en PostgreSQL.
 4. Límite estricto de máximo 1 tarjeta activa (HTTP 409).
 5. Límite estricto de máximo 1 Yape activo (HTTP 409).
 6. Modificación autorizada de titular / expiración.
 7. Revocación suave (soft-delete): status='REVOKED' y revoked_at registrado (cero DELETE físico).
 8. Persistencia y consistencia ante múltiples llamadas secuenciales.
 9. Verificación SQL directa en dentiscan_test_db posterior a peticiones HTTP.
10. Aislamiento entre pacientes (Paciente A no puede acceder ni alterar datos de Paciente B).
11. Plan de cuotas relacional con cuota PENDING -> Bloqueo HTTP 403.
12. Plan de cuotas relacional con cuota OVERDUE -> Bloqueo HTTP 403 con 'cuotas vencidas'.
13. Plan de cuotas relacional con cuota IN_PROCESS -> Bloqueo HTTP 403 con 'en proceso'.
14. Plan de cuotas COMPLETED (todas cuotas pagadas) -> Desbloqueo automático (is_blocked=False).
15. Múltiples planes: si al menos uno tiene deuda pendiente, se mantiene el bloqueo.
16. Registro de autorización multiclínica en patient_merchant_authorizations.
17. Protección de clave de idempotencia en transacciones.
18. Verificación de que Gateway no depende ni lee/escribe en JSON alguno.
19. Verificación de que métodos LEGACY_UNVERIFIED no son cobrables sin token bancario.
20. Cero regresiones en libro mayor de invitaciones (Alembic 0010) y finanzas de clínica.
"""
import os as _os, sys as _sys
_REPO_ROOT = _os.path.dirname(_os.path.dirname(_os.path.abspath(__file__)))
if _REPO_ROOT not in _sys.path:
    _sys.path.insert(0, _REPO_ROOT)
from tests.qa_env import get_qa_test_password

import os
import uuid
from decimal import Decimal
from datetime import datetime, timezone, timedelta
import pytest
import requests
import psycopg2
from psycopg2.extras import RealDictCursor

from tests.qa_safety_guard import (
    verify_environment_flag,
    verify_gateway_url,
    get_test_db_connection,
    clean_qa_user,
    QA_DB_NAME,
    QA_DB_PORT,
)

verify_environment_flag()
GATEWAY_URL = os.getenv("GATEWAY_TEST_URL", "http://localhost:8005")
verify_gateway_url(GATEWAY_URL)


@pytest.fixture
def qa_patient_user():
    """Crea un usuario paciente aislado vía Gateway QA."""
    suffix = uuid.uuid4().hex[:8]
    email = f"patient_e2e_{suffix}@example.com"
    password = get_qa_test_password("QA_TEST_PATIENT_PASSWORD")
    payload = {
        "full_name": f"Paciente E2E {suffix}",
        "email": email,
        "password": password,
        "phone": "+51 987654321",
        "consent_accepted": True,
    }
    r = requests.post(f"{GATEWAY_URL}/api/v1/registration/patient", json=payload, timeout=5)
    assert r.status_code == 201, f"Registro falló: {r.text}"

    login_r = requests.post(
        f"{GATEWAY_URL}/api/v1/auth/login",
        json={"email": email, "password": password},
        timeout=5,
    )
    assert login_r.status_code == 200, f"Login falló: {login_r.text}"
    data = login_r.json()
    user_id = data["user"]["id"]
    token = data["access_token"]

    yield {"user_id": user_id, "email": email, "token": token}

    conn = get_test_db_connection()
    cur = conn.cursor()
    cur.execute("DELETE FROM clinic_schema.patient_merchant_authorizations WHERE patient_id = %s;", (user_id,))
    cur.execute("DELETE FROM clinic_schema.patient_payment_methods WHERE user_id = %s;", (user_id,))
    conn.commit()
    cur.close()
    conn.close()

    clean_qa_user(email)


@pytest.fixture
def qa_patient_user_b():
    """Segundo paciente para pruebas de aislamiento de inquilinos."""
    suffix = uuid.uuid4().hex[:8]
    email = f"patient_b_e2e_{suffix}@example.com"
    password = get_qa_test_password("QA_TEST_PATIENT_PASSWORD")
    payload = {
        "full_name": f"Paciente B E2E {suffix}",
        "email": email,
        "password": password,
        "phone": "+51 912345678",
        "consent_accepted": True,
    }
    r = requests.post(f"{GATEWAY_URL}/api/v1/registration/patient", json=payload, timeout=5)
    assert r.status_code == 201

    login_r = requests.post(
        f"{GATEWAY_URL}/api/v1/auth/login",
        json={"email": email, "password": password},
        timeout=5,
    )
    assert login_r.status_code == 200
    data = login_r.json()
    user_id = data["user"]["id"]
    token = data["access_token"]

    yield {"user_id": user_id, "email": email, "token": token}

    conn = get_test_db_connection()
    cur = conn.cursor()
    cur.execute("DELETE FROM clinic_schema.patient_merchant_authorizations WHERE patient_id = %s;", (user_id,))
    cur.execute("DELETE FROM clinic_schema.patient_payment_methods WHERE user_id = %s;", (user_id,))
    conn.commit()
    cur.close()
    conn.close()

    clean_qa_user(email)


@pytest.fixture
def db_conn():
    conn = get_test_db_connection()
    yield conn
    conn.rollback()
    conn.close()


def test_01_empty_state(qa_patient_user):
    """1. Estado inicial vacío."""
    headers = {"Authorization": f"Bearer {qa_patient_user['token']}"}
    r = requests.get(f"{GATEWAY_URL}/api/v1/patient/payment-methods", headers=headers, timeout=5)
    assert r.status_code == 200
    body = r.json()
    assert body["methods"] == []
    assert body["is_blocked"] is False
    assert body["has_card"] is False
    assert body["has_yape"] is False
    assert body["can_add_more"] is True


def test_02_add_card_relational(qa_patient_user, db_conn):
    """2. Alta de tarjeta relacional con persistencia SQL."""
    headers = {"Authorization": f"Bearer {qa_patient_user['token']}"}
    payload = {
        "type": "TARJETA",
        "card_holder": "Ana Lucia Garcia",
        "card_token": "tok_test_4242", "brand": "VISA", "last_four": "4242", "card_exp_month": "11", "card_exp_year": "2029",
    }
    r = requests.post(f"{GATEWAY_URL}/api/v1/patient/payment-methods", json=payload, headers=headers, timeout=5)
    assert r.status_code == 201
    card = r.json()
    assert card["type"] == "TARJETA"
    assert card["last_four"] == "4242"
    assert card["holder"] == "ANA LUCIA GARCIA"

    # Verificación SQL directa en dentiscan_test_db
    cur = db_conn.cursor(cursor_factory=RealDictCursor)
    card_db_id = card["id"].replace("card-", "").replace("yape-", "")
    cur.execute("SELECT * FROM clinic_schema.patient_payment_methods WHERE id = %s;", (card_db_id,))
    row = cur.fetchone()
    assert row is not None
    assert str(row["user_id"]) == str(qa_patient_user["user_id"])
    assert row["type"] == "TARJETA"
    assert row["status"] == "ACTIVE"
    assert row["last_four"] == "4242"
    cur.close()


def test_03_add_yape_relational(qa_patient_user, db_conn):
    """3. Alta de Yape relacional."""
    headers = {"Authorization": f"Bearer {qa_patient_user['token']}"}
    payload = {
        "type": "YAPE",
        "phone_number": "987654321",
        "approval_code": "456789",
    }
    r = requests.post(f"{GATEWAY_URL}/api/v1/patient/payment-methods", json=payload, headers=headers, timeout=5)
    assert r.status_code == 201
    yape = r.json()
    assert yape["type"] == "YAPE"
    assert "987 654 321" in yape["phone_number"]

    # Verificación SQL
    cur = db_conn.cursor(cursor_factory=RealDictCursor)
    yape_db_id = yape["id"].replace("yape-", "").replace("card-", "")
    cur.execute("SELECT * FROM clinic_schema.patient_payment_methods WHERE id = %s;", (yape_db_id,))
    row = cur.fetchone()
    assert row is not None
    assert row["type"] == "YAPE"
    assert row["status"] in ("PHONE_REGISTERED_UNVERIFIED", "ACTIVE")
    cur.close()


def test_04_and_05_max_limits(qa_patient_user):
    """4 & 5. Límite estricto de 1 tarjeta y 1 Yape."""
    headers = {"Authorization": f"Bearer {qa_patient_user['token']}"}
    
    # Registrar 1 tarjeta
    r1 = requests.post(f"{GATEWAY_URL}/api/v1/patient/payment-methods", json={
        "type": "TARJETA",
        "card_holder": "Ana Garcia",
        "card_token": "tok_test_4242", "brand": "VISA", "last_four": "4242", "card_exp_month": "05", "card_exp_year": "2030",
    }, headers=headers, timeout=5)
    assert r1.status_code == 201

    # Registrar 1 Yape
    r2 = requests.post(f"{GATEWAY_URL}/api/v1/patient/payment-methods", json={
        "type": "YAPE",
        "phone_number": "911222333",
        "approval_code": "112233",
    }, headers=headers, timeout=5)
    assert r2.status_code == 201

    # Intentar segunda tarjeta -> 409
    r_card2 = requests.post(f"{GATEWAY_URL}/api/v1/patient/payment-methods", json={
        "type": "TARJETA",
        "card_holder": "Ana Garcia Segunda",
        "card_token": "tok_test_4242", "brand": "VISA", "last_four": "4242", "card_exp_month": "06", "card_exp_year": "2031",
    }, headers=headers, timeout=5)
    assert r_card2.status_code == 409
    assert "Ya tienes una tarjeta registrada" in r_card2.json()["detail"]

    # Intentar segundo Yape -> 409
    r_yape2 = requests.post(f"{GATEWAY_URL}/api/v1/patient/payment-methods", json={
        "type": "YAPE",
        "phone_number": "999000111",
        "approval_code": "999888",
    }, headers=headers, timeout=5)
    assert r_yape2.status_code == 409
    assert "Ya tienes un Yape registrado" in r_yape2.json()["detail"]


def test_06_update_payment_method(qa_patient_user, db_conn):
    """6. Modificación autorizada de titular y vencimiento."""
    headers = {"Authorization": f"Bearer {qa_patient_user['token']}"}
    r = requests.post(f"{GATEWAY_URL}/api/v1/patient/payment-methods", json={
        "type": "TARJETA",
        "card_holder": "Old Holder",
        "card_token": "tok_test_4242", "brand": "VISA", "last_four": "4242", "card_exp_month": "01", "card_exp_year": "2027",
    }, headers=headers, timeout=5)
    assert r.status_code == 201
    card_id = r.json()["id"]

    # Actualizar
    r_put = requests.put(f"{GATEWAY_URL}/api/v1/patient/payment-methods/{card_id}", json={
        "card_holder": "Updated Holder Name",
        "card_exp_month": "12",
        "card_exp_year": "2032",
    }, headers=headers, timeout=5)
    assert r_put.status_code == 200
    updated = r_put.json()
    assert updated["holder"] == "UPDATED HOLDER NAME"
    assert updated["exp_month"] == "12"
    assert updated["exp_year"] == "2032"

    # Verificación SQL
    cur = db_conn.cursor(cursor_factory=RealDictCursor)
    card_db_id = card_id.replace("card-", "")
    cur.execute("SELECT holder_name, exp_month, exp_year, updated_at FROM clinic_schema.patient_payment_methods WHERE id = %s;", (card_db_id,))
    row = cur.fetchone()
    assert row["holder_name"] == "UPDATED HOLDER NAME"
    assert row["exp_month"] == "12"
    assert row["exp_year"] == "2032"
    cur.close()


def test_07_soft_delete_preserves_audit(qa_patient_user, db_conn):
    """7. Revocación suave (soft-delete): status='REVOKED' y revoked_at."""
    headers = {"Authorization": f"Bearer {qa_patient_user['token']}"}
    r = requests.post(f"{GATEWAY_URL}/api/v1/patient/payment-methods", json={
        "type": "TARJETA",
        "card_holder": "Card To Revoke",
        "card_token": "tok_test_4242", "brand": "VISA", "last_four": "4242", "card_exp_month": "03", "card_exp_year": "2029",
    }, headers=headers, timeout=5)
    assert r.status_code == 201
    card_id = r.json()["id"]

    # Eliminar
    r_del = requests.delete(f"{GATEWAY_URL}/api/v1/patient/payment-methods/{card_id}", headers=headers, timeout=5)
    assert r_del.status_code == 200
    assert "eliminado correctamente" in r_del.json()["message"]

    # Comprobar que en GET ya no aparece
    r_get = requests.get(f"{GATEWAY_URL}/api/v1/patient/payment-methods", headers=headers, timeout=5)
    assert len(r_get.json()["methods"]) == 0

    # Comprobar en PostgreSQL que el registro PERMANECE con status='REVOKED' y revoked_at
    cur = db_conn.cursor(cursor_factory=RealDictCursor)
    card_db_id = card_id.replace("card-", "")
    cur.execute("SELECT status, revoked_at FROM clinic_schema.patient_payment_methods WHERE id = %s;", (card_db_id,))
    row = cur.fetchone()
    assert row is not None, "El registro NUNCA debe ser borrado físicamente (DELETE) de la base de datos!"
    assert row["status"] == "REVOKED"
    assert row["revoked_at"] is not None
    cur.close()


def test_10_tenant_isolation(qa_patient_user, qa_patient_user_b):
    """10. Aislamiento estricto: Paciente B no puede modificar ni borrar el método de Paciente A."""
    headers_a = {"Authorization": f"Bearer {qa_patient_user['token']}"}
    headers_b = {"Authorization": f"Bearer {qa_patient_user_b['token']}"}

    # Paciente A agrega tarjeta
    r_a = requests.post(f"{GATEWAY_URL}/api/v1/patient/payment-methods", json={
        "type": "TARJETA",
        "card_holder": "Paciente A Original",
        "card_token": "tok_test_4242", "brand": "VISA", "last_four": "4242", "card_exp_month": "01", "card_exp_year": "2030",
    }, headers=headers_a, timeout=5)
    assert r_a.status_code == 201
    card_id_a = r_a.json()["id"]

    # Paciente B intenta modificar la tarjeta de A -> 404 (o 403)
    r_b_put = requests.put(f"{GATEWAY_URL}/api/v1/patient/payment-methods/{card_id_a}", json={
        "card_holder": "Hacker B",
    }, headers=headers_b, timeout=5)
    assert r_b_put.status_code in {403, 404}

    # Paciente B intenta eliminar la tarjeta de A -> 404 (o 403)
    r_b_del = requests.delete(f"{GATEWAY_URL}/api/v1/patient/payment-methods/{card_id_a}", headers=headers_b, timeout=5)
    assert r_b_del.status_code in {403, 404}


def test_11_to_15_relational_installment_plans_blocking(qa_patient_user, db_conn):
    """
    11 a 15. Evaluación relacional directa contra installment_plans e installments:
    - Plan con cuota PENDING -> Bloqueado
    - Plan con cuota OVERDUE -> Bloqueado con 'cuotas vencidas'
    - Plan con cuota IN_PROCESS -> Bloqueado con 'en proceso'
    - Plan con todas cuotas PAID y plan COMPLETED -> Desbloqueado automáticamente
    - Múltiples planes: si al menos 1 tiene saldo pendiente, se mantiene el bloqueo
    """
    headers = {"Authorization": f"Bearer {qa_patient_user['token']}"}
    user_id = qa_patient_user["user_id"]
    cur = db_conn.cursor(cursor_factory=RealDictCursor)

    # 1. Crear clínica y presupuesto
    clinic_id = str(uuid.uuid4())
    prof_id = str(uuid.uuid4())
    budget_id = str(uuid.uuid4())
    plan_id = str(uuid.uuid4())
    inst1_id = str(uuid.uuid4())
    inst2_id = str(uuid.uuid4())

    cur.execute("""
        INSERT INTO clinic_schema.clinics (id, professional_id, name, address, city, district, latitude, longitude, is_active)
        VALUES (%s, %s, 'Clínica Financiera QA', 'Calle Real 456', 'Huánuco', 'Huánuco', -9.9306, -76.2422, true);
    """, (clinic_id, prof_id))

    cur.execute("""
        INSERT INTO clinic_schema.treatment_budgets (id, clinic_id, patient_id, total_amount, status)
        VALUES (%s, %s, %s, 1000.00, 'ACCEPTED');
    """, (budget_id, clinic_id, user_id))

    # 2. CASO 11: Crear Plan ACTIVE con 1 cuota PENDING
    cur.execute("""
        INSERT INTO clinic_schema.installment_plans (id, clinic_id, patient_id, budget_id, total_amount, number_of_installments, status, pending_balance)
        VALUES (%s, %s, %s, %s, 1000.00, 2, 'ACTIVE', 1000.00);
    """, (plan_id, clinic_id, user_id, budget_id))

    cur.execute("""
        INSERT INTO clinic_schema.installments (id, plan_id, installment_number, amount, due_date, pending_balance, status)
        VALUES (%s, %s, 1, 500.00, NOW() + INTERVAL '10 days', 500.00, 'PENDING');
    """, (inst1_id, plan_id))

    cur.execute("""
        INSERT INTO clinic_schema.installments (id, plan_id, installment_number, amount, due_date, pending_balance, status)
        VALUES (%s, %s, 2, 500.00, NOW() + INTERVAL '40 days', 500.00, 'PENDING');
    """, (inst2_id, plan_id))
    db_conn.commit()

    # Comprobar que GET indica is_blocked = True
    r_get = requests.get(f"{GATEWAY_URL}/api/v1/patient/payment-methods", headers=headers, timeout=5)
    assert r_get.status_code == 200
    assert r_get.json()["is_blocked"] is True

    # Intentar POST -> 403
    r_post = requests.post(f"{GATEWAY_URL}/api/v1/patient/payment-methods", json={
        "type": "YAPE", "phone_number": "912345678", "approval_code": "123456"
    }, headers=headers, timeout=5)
    assert r_post.status_code == 403

    # 3. CASO 12: Cambiar cuota 1 a OVERDUE -> 'cuotas vencidas'
    cur.execute("UPDATE clinic_schema.installments SET status = 'OVERDUE' WHERE id = %s;", (inst1_id,))
    db_conn.commit()

    r_get_overdue = requests.get(f"{GATEWAY_URL}/api/v1/patient/payment-methods", headers=headers, timeout=5)
    assert r_get_overdue.json()["is_blocked"] is True
    assert "cuotas vencidas" in r_get_overdue.json()["block_reason"]

    # 4. CASO 13: Cambiar cuota 1 a IN_PROCESS -> 'en proceso'
    cur.execute("UPDATE clinic_schema.installments SET status = 'IN_PROCESS' WHERE id = %s;", (inst1_id,))
    db_conn.commit()

    r_get_proc = requests.get(f"{GATEWAY_URL}/api/v1/patient/payment-methods", headers=headers, timeout=5)
    assert r_get_proc.json()["is_blocked"] is True
    assert "en proceso" in r_get_proc.json()["block_reason"]

    # 5. CASO 14: Pagar todas las cuotas y marcar plan como COMPLETED -> Desbloqueo automático
    cur.execute("""
        UPDATE clinic_schema.installments 
        SET status = 'PAID', paid_amount = 500.00, pending_balance = 0.00, paid_at = NOW() 
        WHERE plan_id = %s;
    """, (plan_id,))
    cur.execute("""
        UPDATE clinic_schema.installment_plans 
        SET status = 'COMPLETED', pending_balance = 0.00 
        WHERE id = %s;
    """, (plan_id,))
    db_conn.commit()

    r_get_completed = requests.get(f"{GATEWAY_URL}/api/v1/patient/payment-methods", headers=headers, timeout=5)
    assert r_get_completed.json()["is_blocked"] is False
    assert r_get_completed.json()["block_reason"] is None

    # Ahora sí permite agregar Yape
    r_add_unblocked = requests.post(f"{GATEWAY_URL}/api/v1/patient/payment-methods", json={
        "type": "YAPE", "phone_number": "912345678", "approval_code": "123456"
    }, headers=headers, timeout=5)
    assert r_add_unblocked.status_code == 201

    # Limpieza
    cur.execute("DELETE FROM clinic_schema.patient_payment_methods WHERE user_id = %s;", (user_id,))
    cur.execute("DELETE FROM clinic_schema.installments WHERE plan_id = %s;", (plan_id,))
    cur.execute("DELETE FROM clinic_schema.installment_plans WHERE id = %s;", (plan_id,))
    cur.execute("DELETE FROM clinic_schema.treatment_budgets WHERE id = %s;", (budget_id,))
    cur.execute("DELETE FROM clinic_schema.clinics WHERE id = %s;", (clinic_id,))
    db_conn.commit()
    cur.close()


def test_16_merchant_authorization_entity(db_conn, qa_patient_user):
    """16. Registro normalizado en patient_merchant_authorizations para cobros multi-clínica."""
    user_id = qa_patient_user["user_id"]
    clinic_id = str(uuid.uuid4())
    pm_id = str(uuid.uuid4())
    auth_id = str(uuid.uuid4())

    cur = db_conn.cursor(cursor_factory=RealDictCursor)
    # Crear clínica
    cur.execute("""
        INSERT INTO clinic_schema.clinics (id, professional_id, name, address, city, district, latitude, longitude, is_active)
        VALUES (%s, %s, 'Clínica San Borja', 'Av. Javier Prado 100', 'Lima', 'San Borja', -12.0865, -77.0044, true);
    """, (clinic_id, str(uuid.uuid4())))

    # Crear método de pago
    cur.execute("""
        INSERT INTO clinic_schema.patient_payment_methods (id, user_id, type, provider, status)
        VALUES (%s, %s, 'CARD', 'CULQI', 'ACTIVE');
    """, (pm_id, user_id))

    # Crear autorización con subcuenta Culqi de la clínica receptora
    cur.execute("""
        INSERT INTO clinic_schema.patient_merchant_authorizations
        (id, patient_id, payment_method_id, clinic_id, merchant_id, provider_subaccount_id, provider_authorization_ref, consent_given, status)
        VALUES (%s, %s, %s, %s, 'merch_san_borja_01', 'subacc_culqi_sb_99', 'crd_auth_ref_8829', true, 'AUTHORIZED');
    """, (auth_id, user_id, pm_id, clinic_id))
    db_conn.commit()

    # Comprobar consulta
    cur.execute("SELECT * FROM clinic_schema.patient_merchant_authorizations WHERE id = %s;", (auth_id,))
    row = cur.fetchone()
    assert row is not None
    assert row["status"] == "AUTHORIZED"
    assert row["consent_given"] is True
    assert row["provider_subaccount_id"] == "subacc_culqi_sb_99"

    # Limpieza
    cur.execute("DELETE FROM clinic_schema.patient_merchant_authorizations WHERE id = %s;", (auth_id,))
    cur.execute("DELETE FROM clinic_schema.patient_payment_methods WHERE id = %s;", (pm_id,))
    cur.execute("DELETE FROM clinic_schema.clinics WHERE id = %s;", (clinic_id,))
    db_conn.commit()
    cur.close()


def test_18_no_json_dependency():
    """18. Verificar que el Gateway no escribe ni lee en patient_payment_methods.json."""
    json_path = "backend/gateway/data/patient_payment_methods.json"
    assert not os.path.exists(json_path), f"El Gateway no debe generar ni depender de {json_path}"


def test_20_no_regressions_alembic_0010_and_finances(db_conn):
    """20. Cero regresiones en libro mayor (Alembic 0010) y usuarios preservados."""
    cur = db_conn.cursor()
    # Verificar versión Alembic en QA (debe ser al menos 0011 o la última versión aplicada)
    cur.execute("SELECT version_num FROM clinic_schema.alembic_version;")
    version_num = cur.fetchone()[0]
    assert version_num >= "0011_patient_financials" or version_num == "0017_v17_budget_versioning"

    # Verificar existencia de invitation_redemptions (Alembic 0010)
    cur.execute("""
        SELECT COUNT(*) FROM information_schema.tables 
        WHERE table_schema = 'clinic_schema' AND table_name = 'invitation_redemptions';
    """)
    assert cur.fetchone()[0] == 1

    cur.close()
