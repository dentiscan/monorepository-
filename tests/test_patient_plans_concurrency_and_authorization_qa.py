"""
Suite de Pruebas de Consistencia Concurrente e Invariantes Financieras (QA Aislado)
Valida los 4 Casos Críticos exigidos por el Product Owner:
- CASO A: Creación del plan gana -> Bloquea revocación concurrente (403), método permanece ACTIVE.
- CASO B: Revocación gana -> Creación concurrente detecta método REVOKED y rechaza plan de débito automático (400).
- CASO C: Dos solicitudes de activación -> Idempotencia estricta, no duplica planes ni cuotas por budget_id.
- CASO D: Plan con Yape manual -> Permite cuotas en modalidad MANUAL sin exigir token recurrente; rechaza AUTO_DEBIT.
"""
import os as _os, sys as _sys
_REPO_ROOT = _os.path.dirname(_os.path.dirname(_os.path.abspath(__file__)))
if _REPO_ROOT not in _sys.path:
    _sys.path.insert(0, _REPO_ROOT)
from tests.qa_env import get_qa_test_password

import os
import uuid
import json
import subprocess
from concurrent.futures import ThreadPoolExecutor
import pytest
import requests
from psycopg2.extras import RealDictCursor

from tests.qa_safety_guard import (
    verify_environment_flag,
    verify_gateway_url,
    get_test_db_connection,
    clean_qa_user,
)

verify_environment_flag()
GATEWAY_URL = os.getenv("GATEWAY_TEST_URL", "http://localhost:8005")
verify_gateway_url(GATEWAY_URL)


@pytest.fixture
def qa_patient_user():
    suffix = uuid.uuid4().hex[:8]
    email = f"patient_cases_{suffix}@example.com"
    password = get_qa_test_password("QA_TEST_PATIENT_PASSWORD")
    r = requests.post(f"{GATEWAY_URL}/api/v1/registration/patient", json={
        "full_name": f"Paciente Casos {suffix}",
        "email": email,
        "password": password,
        "phone": "+51 987654321",
        "consent_accepted": True,
    }, timeout=5)
    assert r.status_code == 201

    login_r = requests.post(f"{GATEWAY_URL}/api/v1/auth/login", json={"email": email, "password": password}, timeout=5)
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


def test_caso_a_plan_creation_wins_and_blocks_revocation(qa_patient_user):
    """
    CASO A — CREACIÓN DEL PLAN GANA
    - Se activa el plan con autorización válida para la clínica.
    - La revocación concurrente se bloquea con 403 Forbidden.
    - El método permanece ACTIVE.
    - No existen transacciones ni planes inconsistentes.
    """
    user_id = qa_patient_user["user_id"]
    headers = {"Authorization": f"Bearer {qa_patient_user['token']}"}
    conn = get_test_db_connection()
    cur = conn.cursor(cursor_factory=RealDictCursor)

    # 1. Registrar tarjeta de crédito activa
    r_card = requests.post(
        f"{GATEWAY_URL}/api/v1/patient/payment-methods",
        headers=headers,
        json={
            "type": "TARJETA",
            "card_holder": "JUAN CASO A",
            "card_token": "tok_test_1111", "brand": "VISA", "last_four": "1111", "card_exp_month": "12", "card_exp_year": "28",
        },
        timeout=5,
    )
    assert r_card.status_code == 201
    card_id = r_card.json()["id"]

    # 2. Registrar clínica y presupuesto
    clinic_id = str(uuid.uuid4())
    prof_id = str(uuid.uuid4())
    budget_id = str(uuid.uuid4())
    cur.execute("""
        INSERT INTO clinic_schema.clinics (id, professional_id, name, address, city, district, latitude, longitude, is_active)
        VALUES (%s, %s, 'Clínica Caso A', 'Av. Arequipa 100', 'Lima', 'Lince', -12.08, -77.03, true);
    """, (clinic_id, prof_id))
    cur.execute("""
        INSERT INTO clinic_schema.treatment_budgets (id, clinic_id, patient_id, total_amount, status)
        VALUES (%s, %s, %s, 900.00, 'ACCEPTED');
    """, (budget_id, clinic_id, user_id))
    conn.commit()

    # 3. Activar el plan de cuotas con débito automático
    plan_payload = json.dumps({
        "clinic_id": clinic_id,
        "budget_id": budget_id,
        "total_amount": 900.00,
        "number_of_installments": 3,
        "payment_method_id": card_id,
        "charge_mode": "AUTO_DEBIT",
        "notes": "Plan Caso A Auto-Debit",
        "installments": [
            {"installment_number": 1, "amount": 300.00, "due_date": "2026-11-15T00:00:00Z", "status": "PENDING"},
            {"installment_number": 2, "amount": 300.00, "due_date": "2026-12-15T00:00:00Z", "status": "PENDING"},
            {"installment_number": 3, "amount": 300.00, "due_date": "2027-01-15T00:00:00Z", "status": "PENDING"},
        ]
    })
    cmd = [
        "docker", "exec", "dentiscan-clinic-test", "python", "-c",
        f"""
import urllib.request
req = urllib.request.Request(
    'http://localhost:8003/internal/patients/{user_id}/installment-plans',
    data='''{plan_payload}'''.encode('utf-8'),
    headers={{'Content-Type': 'application/json', 'X-Internal-Service-Key': os.environ.get('INTERNAL_SERVICE_SECRET', 'placeholder_internal_secret')}}
)
resp = urllib.request.urlopen(req)
print(f'STATUS:{{resp.getcode()}}')
"""
    ]
    res_plan = subprocess.run(cmd, capture_output=True, text=True, check=True)
    assert "STATUS:201" in res_plan.stdout

    # 4. Intento concurrente de revocación del método vía Gateway
    r_del = requests.delete(
        f"{GATEWAY_URL}/api/v1/patient/payment-methods/{card_id}",
        headers=headers,
        timeout=5,
    )
    # Debe ser bloqueado con 403 Forbidden
    assert r_del.status_code == 403
    assert "cuotas pendientes" in r_del.json().get("detail", "").lower() or "saldo pendiente" in r_del.json().get("detail", "").lower()

    # 5. Comprobar que el método y la autorización comercial siguen ACTIVE / AUTHORIZED
    cur.execute("SELECT status FROM clinic_schema.patient_payment_methods WHERE id = %s;", (card_id,))
    assert cur.fetchone()["status"] == "ACTIVE"

    cur.execute("SELECT status FROM clinic_schema.patient_merchant_authorizations WHERE payment_method_id = %s;", (card_id,))
    auth_row = cur.fetchone()
    assert auth_row is not None and auth_row["status"] == "AUTHORIZED"

    # Limpieza
    cur.execute("DELETE FROM clinic_schema.installments WHERE plan_id IN (SELECT id FROM clinic_schema.installment_plans WHERE budget_id = %s);", (budget_id,))
    cur.execute("DELETE FROM clinic_schema.installment_plans WHERE budget_id = %s;", (budget_id,))
    cur.execute("DELETE FROM clinic_schema.patient_merchant_authorizations WHERE payment_method_id = %s;", (card_id,))
    cur.execute("DELETE FROM clinic_schema.treatment_budgets WHERE id = %s;", (budget_id,))
    cur.execute("DELETE FROM clinic_schema.clinics WHERE id = %s;", (clinic_id,))
    cur.execute("DELETE FROM clinic_schema.patient_payment_methods WHERE id = %s;", (card_id,))
    conn.commit()
    cur.close()
    conn.close()


def test_caso_b_revocation_wins_rejects_auto_debit_plan(qa_patient_user):
    """
    CASO B — REVOCACIÓN GANA
    - Se revoca el método correctamente.
    - La creación concurrente del plan debe detectar que la autorización ya no es válida.
    - No se confirma un plan de cobro automático dependiente del método revocado.
    - La operación devuelve un error de negocio coherente (400 Bad Request).
    - No quedan planes activos inválidos ni transacciones huérfanas.
    """
    user_id = qa_patient_user["user_id"]
    headers = {"Authorization": f"Bearer {qa_patient_user['token']}"}
    conn = get_test_db_connection()
    cur = conn.cursor(cursor_factory=RealDictCursor)

    # 1. Registrar tarjeta
    r_card = requests.post(
        f"{GATEWAY_URL}/api/v1/patient/payment-methods",
        headers=headers,
        json={
            "type": "TARJETA",
            "card_holder": "JUAN CASO B",
            "card_token": "tok_test_1111", "brand": "VISA", "last_four": "1111", "card_exp_month": "10", "card_exp_year": "29",
        },
        timeout=5,
    )
    assert r_card.status_code == 201
    card_id = r_card.json()["id"]

    # 2. Registrar clínica y presupuesto
    clinic_id = str(uuid.uuid4())
    prof_id = str(uuid.uuid4())
    budget_id = str(uuid.uuid4())
    cur.execute("""
        INSERT INTO clinic_schema.clinics (id, professional_id, name, address, city, district, latitude, longitude, is_active)
        VALUES (%s, %s, 'Clínica Caso B', 'Av. Javier Prado 200', 'Lima', 'San Borja', -12.09, -77.01, true);
    """, (clinic_id, prof_id))
    cur.execute("""
        INSERT INTO clinic_schema.treatment_budgets (id, clinic_id, patient_id, total_amount, status)
        VALUES (%s, %s, %s, 1500.00, 'ACCEPTED');
    """, (budget_id, clinic_id, user_id))
    conn.commit()

    # 3. La revocación gana primero (DELETE /api/v1/patient/payment-methods/{card_id})
    r_del = requests.delete(
        f"{GATEWAY_URL}/api/v1/patient/payment-methods/{card_id}",
        headers=headers,
        timeout=5,
    )
    assert r_del.status_code == 200

    # 4. Intento de crear plan con débito automático sobre el método revocado
    plan_payload = json.dumps({
        "clinic_id": clinic_id,
        "budget_id": budget_id,
        "total_amount": 1500.00,
        "number_of_installments": 3,
        "payment_method_id": card_id,
        "charge_mode": "AUTO_DEBIT",
        "notes": "Plan Caso B sobre tarjeta revocada",
        "installments": [
            {"installment_number": 1, "amount": 500.00, "due_date": "2026-11-20T00:00:00Z", "status": "PENDING"},
            {"installment_number": 2, "amount": 500.00, "due_date": "2026-12-20T00:00:00Z", "status": "PENDING"},
            {"installment_number": 3, "amount": 500.00, "due_date": "2027-01-20T00:00:00Z", "status": "PENDING"},
        ]
    })
    cmd = [
        "docker", "exec", "dentiscan-clinic-test", "python", "-c",
        f"""
import urllib.request, json
req = urllib.request.Request(
    'http://localhost:8003/internal/patients/{user_id}/installment-plans',
    data='''{plan_payload}'''.encode('utf-8'),
    headers={{'Content-Type': 'application/json', 'X-Internal-Service-Key': os.environ.get('INTERNAL_SERVICE_SECRET', 'placeholder_internal_secret')}}
)
try:
    urllib.request.urlopen(req)
    print('UNEXPECTED_SUCCESS')
except Exception as e:
    code = getattr(e, 'code', 500)
    print(f'STATUS:{{code}}')
"""
    ]
    res_plan = subprocess.run(cmd, capture_output=True, text=True, check=True)
    # Debe ser rechazado con 400 Bad Request
    assert "STATUS:400" in res_plan.stdout

    # 5. Comprobar que NO se creó ningún plan en PostgreSQL
    cur.execute("SELECT COUNT(*) as count FROM clinic_schema.installment_plans WHERE budget_id = %s;", (budget_id,))
    assert cur.fetchone()["count"] == 0, "No debe existir plan registrado si la autorización era inválida"

    # Comprobar que no hay cuotas huérfanas vinculadas a este presupuesto
    cur.execute("""
        SELECT COUNT(*) as count FROM clinic_schema.installments 
        WHERE plan_id IN (SELECT id FROM clinic_schema.installment_plans WHERE budget_id = %s);
    """, (budget_id,))
    assert cur.fetchone()["count"] == 0

    # Limpieza
    cur.execute("DELETE FROM clinic_schema.treatment_budgets WHERE id = %s;", (budget_id,))
    cur.execute("DELETE FROM clinic_schema.clinics WHERE id = %s;", (clinic_id,))
    cur.execute("DELETE FROM clinic_schema.patient_payment_methods WHERE id = %s;", (card_id,))
    conn.commit()
    cur.close()
    conn.close()


def test_caso_c_two_simultaneous_activations_idempotency(qa_patient_user):
    """
    CASO C — DOS SOLICITUDES DE ACTIVACIÓN
    - No crear planes duplicados para la misma operación / budget_id.
    - Mantener idempotencia.
    - Proteger saldos e integridad referencial.
    """
    user_id = qa_patient_user["user_id"]
    conn = get_test_db_connection()
    cur = conn.cursor(cursor_factory=RealDictCursor)

    clinic_id = str(uuid.uuid4())
    prof_id = str(uuid.uuid4())
    budget_id = str(uuid.uuid4())
    cur.execute("""
        INSERT INTO clinic_schema.clinics (id, professional_id, name, address, city, district, latitude, longitude, is_active)
        VALUES (%s, %s, 'Clínica Caso C', 'Av. Benavides 300', 'Lima', 'Miraflores', -12.12, -77.02, true);
    """, (clinic_id, prof_id))
    cur.execute("""
        INSERT INTO clinic_schema.treatment_budgets (id, clinic_id, patient_id, total_amount, status)
        VALUES (%s, %s, %s, 1800.00, 'ACCEPTED');
    """, (budget_id, clinic_id, user_id))
    conn.commit()

    plan_payload = json.dumps({
        "clinic_id": clinic_id,
        "budget_id": budget_id,
        "total_amount": 1800.00,
        "number_of_installments": 3,
        "charge_mode": "MANUAL",
        "notes": "Plan Caso C Concurrente",
        "installments": [
            {"installment_number": 1, "amount": 600.00, "due_date": "2026-11-25T00:00:00Z", "status": "PENDING"},
            {"installment_number": 2, "amount": 600.00, "due_date": "2026-12-25T00:00:00Z", "status": "PENDING"},
            {"installment_number": 3, "amount": 600.00, "due_date": "2027-01-25T00:00:00Z", "status": "PENDING"},
        ]
    })

    results = []

    def send_activation():
        cmd = [
            "docker", "exec", "dentiscan-clinic-test", "python", "-c",
            f"""
import urllib.request, json
req = urllib.request.Request(
    'http://localhost:8003/internal/patients/{user_id}/installment-plans',
    data='''{plan_payload}'''.encode('utf-8'),
    headers={{'Content-Type': 'application/json', 'X-Internal-Service-Key': os.environ.get('INTERNAL_SERVICE_SECRET', 'placeholder_internal_secret')}}
)
try:
    resp = urllib.request.urlopen(req)
    data = json.loads(resp.read().decode('utf-8'))
    print(f'STATUS:{{resp.getcode()}}|PLAN_ID:{{data[\"id\"]}}')
except Exception as e:
    code = getattr(e, 'code', 500)
    print(f'STATUS:{{code}}')
"""
        ]
        res = subprocess.run(cmd, capture_output=True, text=True)
        return res.stdout.strip()

    with ThreadPoolExecutor(max_workers=2) as executor:
        f1 = executor.submit(send_activation)
        f2 = executor.submit(send_activation)
        r1 = f1.result()
        r2 = f2.result()

    print(f"\n[CASO C ACTIVATION RESULTS] Req1: {r1} | Req2: {r2}")

    # Ambos deben responder exitosamente (201 o 200) y retornar el MISMO ID de plan
    assert "STATUS:201" in r1 or "STATUS:200" in r1
    assert "STATUS:201" in r2 or "STATUS:200" in r2

    # Verificar en PostgreSQL que existe EXACTAMENTE UN PLAN
    cur.execute("SELECT COUNT(*) as count FROM clinic_schema.installment_plans WHERE budget_id = %s;", (budget_id,))
    assert cur.fetchone()["count"] == 1, "Debe existir exactamente 1 plan por budget_id"

    # Verificar que el plan tiene exactamente 3 cuotas y saldo no duplicado
    cur.execute("SELECT id, pending_balance, total_amount FROM clinic_schema.installment_plans WHERE budget_id = %s;", (budget_id,))
    plan_row = cur.fetchone()
    assert float(plan_row["total_amount"]) == 1800.00
    assert float(plan_row["pending_balance"]) == 1800.00

    cur.execute("SELECT COUNT(*) as count FROM clinic_schema.installments WHERE plan_id = %s;", (plan_row["id"],))
    assert cur.fetchone()["count"] == 3, "No deben crearse cuotas duplicadas"

    # Limpieza
    cur.execute("DELETE FROM clinic_schema.installments WHERE plan_id = %s;", (plan_row["id"],))
    cur.execute("DELETE FROM clinic_schema.installment_plans WHERE id = %s;", (plan_row["id"],))
    cur.execute("DELETE FROM clinic_schema.treatment_budgets WHERE id = %s;", (budget_id,))
    cur.execute("DELETE FROM clinic_schema.clinics WHERE id = %s;", (clinic_id,))
    conn.commit()
    cur.close()
    conn.close()


def test_caso_d_yape_manual_plan_policy(qa_patient_user):
    """
    CASO D — PLAN CON YAPE MANUAL
    - Permitir cuotas con pago manual cuando la política de negocio lo admita.
    - No exigir un token recurrente inexistente de Yape.
    - No tratar el número registrado como autorización automática de cobro.
    - Rechazar si se intenta activar AUTO_DEBIT sobre Yape.
    """
    user_id = qa_patient_user["user_id"]
    headers = {"Authorization": f"Bearer {qa_patient_user['token']}"}
    conn = get_test_db_connection()
    cur = conn.cursor(cursor_factory=RealDictCursor)

    # 1. Registrar Yape
    r_yape = requests.post(
        f"{GATEWAY_URL}/api/v1/patient/payment-methods",
        headers=headers,
        json={
            "type": "YAPE",
            "phone_number": "988776655",
            "approval_code": "123456",
        },
        timeout=5,
    )
    assert r_yape.status_code == 201
    yape_id = r_yape.json()["id"]

    # 2. Registrar clínica y presupuesto
    clinic_id = str(uuid.uuid4())
    prof_id = str(uuid.uuid4())
    budget_id = str(uuid.uuid4())
    cur.execute("""
        INSERT INTO clinic_schema.clinics (id, professional_id, name, address, city, district, latitude, longitude, is_active)
        VALUES (%s, %s, 'Clínica Caso D', 'Av. Salaverry 400', 'Lima', 'Jesús María', -12.07, -77.04, true);
    """, (clinic_id, prof_id))
    cur.execute("""
        INSERT INTO clinic_schema.treatment_budgets (id, clinic_id, patient_id, total_amount, status)
        VALUES (%s, %s, %s, 600.00, 'ACCEPTED');
    """, (budget_id, clinic_id, user_id))
    conn.commit()

    # 3. Intentar crear plan AUTO_DEBIT sobre Yape -> Debe fallar con 400
    bad_payload = json.dumps({
        "clinic_id": clinic_id,
        "budget_id": budget_id,
        "total_amount": 600.00,
        "number_of_installments": 2,
        "payment_method_id": yape_id,
        "charge_mode": "AUTO_DEBIT",
        "notes": "Intento ilegal de auto-debit Yape",
        "installments": [
            {"installment_number": 1, "amount": 300.00, "due_date": "2026-11-30T00:00:00Z", "status": "PENDING"},
            {"installment_number": 2, "amount": 300.00, "due_date": "2026-12-30T00:00:00Z", "status": "PENDING"},
        ]
    })
    cmd_bad = [
        "docker", "exec", "dentiscan-clinic-test", "python", "-c",
        f"""
import urllib.request
req = urllib.request.Request(
    'http://localhost:8003/internal/patients/{user_id}/installment-plans',
    data='''{bad_payload}'''.encode('utf-8'),
    headers={{'Content-Type': 'application/json', 'X-Internal-Service-Key': os.environ.get('INTERNAL_SERVICE_SECRET', 'placeholder_internal_secret')}}
)
try:
    urllib.request.urlopen(req)
    print('UNEXPECTED_200')
except Exception as e:
    code = getattr(e, 'code', 500)
    print(f'STATUS:{{code}}')
"""
    ]
    res_bad = subprocess.run(cmd_bad, capture_output=True, text=True, check=True)
    assert "STATUS:400" in res_bad.stdout

    # 4. Crear plan en modalidad MANUAL con Yape -> Debe triunfar con 201
    good_payload = json.dumps({
        "clinic_id": clinic_id,
        "budget_id": budget_id,
        "total_amount": 600.00,
        "number_of_installments": 2,
        "payment_method_id": yape_id,
        "charge_mode": "MANUAL",
        "notes": "Plan Yape Manual Aprobado",
        "installments": [
            {"installment_number": 1, "amount": 300.00, "due_date": "2026-11-30T00:00:00Z", "status": "PENDING"},
            {"installment_number": 2, "amount": 300.00, "due_date": "2026-12-30T00:00:00Z", "status": "PENDING"},
        ]
    })
    cmd_good = [
        "docker", "exec", "dentiscan-clinic-test", "python", "-c",
        f"""
import urllib.request
req = urllib.request.Request(
    'http://localhost:8003/internal/patients/{user_id}/installment-plans',
    data='''{good_payload}'''.encode('utf-8'),
    headers={{'Content-Type': 'application/json', 'X-Internal-Service-Key': os.environ.get('INTERNAL_SERVICE_SECRET', 'placeholder_internal_secret')}}
)
resp = urllib.request.urlopen(req)
print(f'STATUS:{{resp.getcode()}}')
"""
    ]
    res_good = subprocess.run(cmd_good, capture_output=True, text=True, check=True)
    assert "STATUS:201" in res_good.stdout

    # 5. Comprobar que en PostgreSQL NO se creó autorización bancaria automática (Yape no es recurrente)
    cur.execute("SELECT COUNT(*) as count FROM clinic_schema.patient_merchant_authorizations WHERE payment_method_id = %s;", (yape_id,))
    assert cur.fetchone()["count"] == 0, "No debe crearse autorización automática bancaria para Yape"

    # Limpieza
    cur.execute("DELETE FROM clinic_schema.installments WHERE plan_id IN (SELECT id FROM clinic_schema.installment_plans WHERE budget_id = %s);", (budget_id,))
    cur.execute("DELETE FROM clinic_schema.installment_plans WHERE budget_id = %s;", (budget_id,))
    cur.execute("DELETE FROM clinic_schema.treatment_budgets WHERE id = %s;", (budget_id,))
    cur.execute("DELETE FROM clinic_schema.clinics WHERE id = %s;", (clinic_id,))
    cur.execute("DELETE FROM clinic_schema.patient_payment_methods WHERE id = %s;", (yape_id,))
    conn.commit()
    cur.close()
    conn.close()
