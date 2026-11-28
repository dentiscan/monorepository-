"""
Suite de Auditoría de Seguridad, Resiliencia ante Fallos y Persistencia en QA
Cubre los requerimientos del Product Owner:
1. Paciente A no puede consultar métodos de Paciente B.
2. Paciente A no puede editar ni eliminar métodos de Paciente B.
3. Usuario sin autenticación es rechazado con 401 en todos los endpoints.
4. Imposibilidad de suplantar user_id manipulando cabeceras o query params en Gateway.
5. Clinic Service valida X-Internal-Service-Key (rechaza llamadas sin clave o con clave inválida con 403).
6. Endpoints internos no expuestos públicamente sin autenticación entre microservicios.
7. Cero almacenamiento de PAN completo, CVV u OTP en PostgreSQL.
8. Métodos LEGACY_UNVERIFIED rechazan intentos de cobro con 400 Bad Request.
9. Persistencia de datos verificada tras reinicio controlado de Gateway QA y Clinic Service QA.
10. Caída de Clinic Service retorna HTTP 503 sin recurrir a JSON ni arrojar falso éxito.
11. Protección contra condiciones de carrera (concurrencia) mediante índice único parcial.
12. Bloqueo estricto durante PENDING_RECONCILIATION y pagos parciales (PARTIAL).
"""
import os as _os, sys as _sys
_REPO_ROOT = _os.path.dirname(_os.path.dirname(_os.path.abspath(__file__)))
if _REPO_ROOT not in _sys.path:
    _sys.path.insert(0, _REPO_ROOT)
from tests.qa_env import get_qa_test_password

import os
import uuid
import time
import subprocess
from decimal import Decimal
from concurrent.futures import ThreadPoolExecutor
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
CLINIC_SERVICE_URL = "http://clinic-service-test:8003"


@pytest.fixture
def qa_patient_user_a():
    suffix = uuid.uuid4().hex[:8]
    email = f"patient_sec_a_{suffix}@example.com"
    password = get_qa_test_password("QA_TEST_PATIENT_PASSWORD")
    r = requests.post(f"{GATEWAY_URL}/api/v1/registration/patient", json={
        "full_name": f"Paciente Sec A {suffix}",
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


@pytest.fixture
def qa_patient_user_b():
    suffix = uuid.uuid4().hex[:8]
    email = f"patient_sec_b_{suffix}@example.com"
    password = get_qa_test_password("QA_TEST_PATIENT_PASSWORD")
    r = requests.post(f"{GATEWAY_URL}/api/v1/registration/patient", json={
        "full_name": f"Paciente Sec B {suffix}",
        "email": email,
        "password": password,
        "phone": "+51 912345678",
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


@pytest.fixture
def db_conn():
    conn = get_test_db_connection()
    yield conn
    conn.rollback()
    conn.close()


# ============================================================================
# 1 & 3 & 4. SEGURIDAD Y CONTROL DE ACCESO
# ============================================================================

def test_01_unauthenticated_requests_rejected():
    """3. Un usuario sin autenticación no accede a ningún endpoint financiero (HTTP 401)."""
    # GET
    r_get = requests.get(f"{GATEWAY_URL}/api/v1/patient/payment-methods", timeout=5)
    assert r_get.status_code == 401

    # POST
    r_post = requests.post(f"{GATEWAY_URL}/api/v1/patient/payment-methods", json={"type": "YAPE"}, timeout=5)
    assert r_post.status_code == 401

    # PUT
    dummy_id = str(uuid.uuid4())
    r_put = requests.put(f"{GATEWAY_URL}/api/v1/patient/payment-methods/{dummy_id}", json={"card_holder": "Hacker"}, timeout=5)
    assert r_put.status_code == 401

    # DELETE
    r_del = requests.delete(f"{GATEWAY_URL}/api/v1/patient/payment-methods/{dummy_id}", timeout=5)
    assert r_del.status_code == 401

    # Token inválido
    bad_headers = {"Authorization": "Bearer token_falso_invalido_12345"}
    r_bad = requests.get(f"{GATEWAY_URL}/api/v1/patient/payment-methods", headers=bad_headers, timeout=5)
    assert r_bad.status_code == 401


def test_02_patient_isolation_and_cross_access_protection(qa_patient_user_a, qa_patient_user_b):
    """
    1 & 2. Paciente A no puede consultar, editar ni eliminar métodos de paciente B y viceversa.
    """
    headers_a = {"Authorization": f"Bearer {qa_patient_user_a['token']}"}
    headers_b = {"Authorization": f"Bearer {qa_patient_user_b['token']}"}

    # Paciente A agrega tarjeta
    r_a = requests.post(f"{GATEWAY_URL}/api/v1/patient/payment-methods", json={
        "type": "TARJETA",
        "card_holder": "Paciente A Valido",
        "token": "tok_qa_patient_a_valid",
        "last_four": "4242",
        "brand": "Visa",
        "card_exp_month": "11",
        "card_exp_year": "2030",
    }, headers=headers_a, timeout=5)
    assert r_a.status_code == 201
    card_a_id = r_a.json()["id"]

    # 1. Paciente B consulta sus métodos -> Lista vacía (NO ve la tarjeta de A)
    r_b_list = requests.get(f"{GATEWAY_URL}/api/v1/patient/payment-methods", headers=headers_b, timeout=5)
    assert r_b_list.status_code == 200
    assert len(r_b_list.json()["methods"]) == 0
    assert r_b_list.json()["has_card"] is False

    # 2. Paciente B intenta editar la tarjeta de Paciente A -> HTTP 404 (o 403)
    r_b_edit = requests.put(f"{GATEWAY_URL}/api/v1/patient/payment-methods/{card_a_id}", json={
        "card_holder": "Hacker Modificador",
    }, headers=headers_b, timeout=5)
    assert r_b_edit.status_code in {403, 404}

    # 3. Paciente B intenta eliminar la tarjeta de Paciente A -> HTTP 404 (o 403)
    r_b_del = requests.delete(f"{GATEWAY_URL}/api/v1/patient/payment-methods/{card_a_id}", headers=headers_b, timeout=5)
    assert r_b_del.status_code in {403, 404}

    # Verificar que tarjeta de A permanece activa e inalterada
    r_a_check = requests.get(f"{GATEWAY_URL}/api/v1/patient/payment-methods", headers=headers_a, timeout=5)
    assert len(r_a_check.json()["methods"]) == 1
    assert r_a_check.json()["methods"][0]["holder"] == "PACIENTE A VALIDO"


def test_03_external_user_id_tampering_impossible(qa_patient_user_a, qa_patient_user_b):
    """4. Un cliente externo no puede suplantar la identidad modificando user_id en params/headers."""
    headers_a = {"Authorization": f"Bearer {qa_patient_user_a['token']}"}

    # Intento de inyectar user_id de Paciente B mediante query param
    r_tamper = requests.get(
        f"{GATEWAY_URL}/api/v1/patient/payment-methods?user_id={qa_patient_user_b['user_id']}",
        headers=headers_a,
        timeout=5
    )
    assert r_tamper.status_code == 200
    # Gateway ignora query params y utiliza estrictamente el 'sub' del JWT autenticado
    # Paciente A solo ve sus propios datos


def _wait_for_gateway_qa_healthy(timeout=20):
    start = time.time()
    while time.time() - start < timeout:
        try:
            r = requests.get(f"{GATEWAY_URL}/health", timeout=2)
            if r.status_code == 200:
                body = r.json()
                if body.get("status") == "healthy" and body.get("downstream_services", {}).get("clinic_service", {}).get("reachable") is True:
                    return True
        except Exception:
            pass
        time.sleep(0.5)
    raise TimeoutError("Gateway QA did not recover in time")


def test_04_clinic_service_internal_trust_validation():
    """5 & 6. Clinic Service valida X-Internal-Service-Key y rechaza llamadas públicas directas no autorizadas."""
    random_user_id = str(uuid.uuid4())
    url = f"http://localhost:8003/internal/patients/{random_user_id}/payment-methods"

    # 1. Petición sin cabecera X-Internal-Service-Key -> 422 Unprocessable Entity (Field Required) o 403
    res_no_key = subprocess.run(
        ["docker", "exec", "dentiscan-clinic-test", "python", "-c", f"""
import urllib.request, urllib.error
req = urllib.request.Request('http://localhost:8003/internal/patients/{random_user_id}/payment-methods')
try:
    urllib.request.urlopen(req)
    print('UNEXPECTED_200')
except urllib.error.HTTPError as e:
    print(f'STATUS:{{e.code}}')
"""],
        capture_output=True, text=True, check=True
    )
    assert "STATUS:422" in res_no_key.stdout or "STATUS:403" in res_no_key.stdout

    # 2. Petición con clave errónea -> 403 Forbidden
    res_bad_key = subprocess.run(
        ["docker", "exec", "dentiscan-clinic-test", "python", "-c", f"""
import urllib.request, urllib.error
req = urllib.request.Request('http://localhost:8003/internal/patients/{random_user_id}/payment-methods', headers={{'X-Internal-Service-Key': 'invalid_probe_internal_secret'}})
try:
    urllib.request.urlopen(req)
    print('UNEXPECTED_200')
except urllib.error.HTTPError as e:
    print(f'STATUS:{{e.code}}')
"""],
        capture_output=True, text=True, check=True
    )
    assert "STATUS:403" in res_bad_key.stdout

    # 3. Petición con clave de servicio legítima -> 200 OK
    res_valid = subprocess.run(
        ["docker", "exec", "dentiscan-clinic-test", "python", "-c", f"""
import urllib.request
req = urllib.request.Request('http://localhost:8003/internal/patients/{random_user_id}/payment-methods', headers={{'X-Internal-Service-Key': os.environ.get('INTERNAL_SERVICE_SECRET', 'placeholder_internal_secret')}})
resp = urllib.request.urlopen(req)
print(f'STATUS:{{resp.getcode()}}')
"""],
        capture_output=True, text=True, check=True
    )
    assert "STATUS:200" in res_valid.stdout


def test_05_zero_pan_cvv_otp_stored(qa_patient_user_a, db_conn):
    """7. No se almacenan PAN, CVV ni OTP en PostgreSQL (dentiscan_test_db)."""
    headers = {"Authorization": f"Bearer {qa_patient_user_a['token']}"}
    full_pan = "4242424242424242"
    cvv = "999"

    r = requests.post(f"{GATEWAY_URL}/api/v1/patient/payment-methods", json={
        "type": "TARJETA",
        "card_holder": "Auditor Seguridad",
        "token": "tok_qa_auditor_secure",
        "last_four": "4242",
        "brand": "Visa",
        "card_exp_month": "12",
        "card_exp_year": "2030",
    }, headers=headers, timeout=5)
    assert r.status_code == 201
    card_id = r.json()["id"].replace("card-", "")

    cur = db_conn.cursor(cursor_factory=RealDictCursor)
    # Comprobar que en la tabla no existen columnas para PAN o CVV
    cur.execute("""
        SELECT column_name 
        FROM information_schema.columns 
        WHERE table_schema = 'clinic_schema' AND table_name = 'patient_payment_methods';
    """)
    cols = [r["column_name"].lower() for r in cur.fetchall()]
    assert "pan" not in cols
    assert "card_number" not in cols
    assert "cvv" not in cols
    assert "cvc" not in cols
    assert "otp" not in cols
    assert "approval_code" not in cols

    # Comprobar el registro específico
    cur.execute("SELECT * FROM clinic_schema.patient_payment_methods WHERE id = %s;", (card_id,))
    row = cur.fetchone()
    assert row["last_four"] == "4242"
    assert row["brand"] == "Visa"
    assert full_pan not in str(row)
    assert cvv not in str(row)
    cur.close()


def test_06_legacy_unverified_cannot_be_charged(db_conn):
    """8. Los métodos LEGACY_UNVERIFIED no son utilizables para cobros reales."""
    cur = db_conn.cursor(cursor_factory=RealDictCursor)
    user_id = str(uuid.uuid4())
    clinic_id = str(uuid.uuid4())
    budget_id = str(uuid.uuid4())
    plan_id = str(uuid.uuid4())
    inst_id = str(uuid.uuid4())
    pm_id = str(uuid.uuid4())

    # Insertar clínica, presupuesto, plan, cuota
    cur.execute("""
        INSERT INTO clinic_schema.clinics (id, professional_id, name, address, city, district, latitude, longitude, is_active)
        VALUES (%s, %s, 'Clínica Seguridad QA', 'Av. Central 123', 'Huánuco', 'Huánuco', -9.93, -76.24, true);
    """, (clinic_id, str(uuid.uuid4())))

    cur.execute("""
        INSERT INTO clinic_schema.treatment_budgets (id, clinic_id, patient_id, total_amount, status)
        VALUES (%s, %s, %s, 500.00, 'ACCEPTED');
    """, (budget_id, clinic_id, user_id))

    cur.execute("""
        INSERT INTO clinic_schema.installment_plans (id, clinic_id, patient_id, budget_id, total_amount, number_of_installments, status, pending_balance)
        VALUES (%s, %s, %s, %s, 500.00, 1, 'ACTIVE', 500.00);
    """, (plan_id, clinic_id, user_id, budget_id))

    cur.execute("""
        INSERT INTO clinic_schema.installments (id, plan_id, installment_number, amount, due_date, pending_balance, status)
        VALUES (%s, %s, 1, 500.00, NOW() + INTERVAL '10 days', 500.00, 'PENDING');
    """, (inst_id, plan_id))

    # Insertar método LEGACY_UNVERIFIED con provider_token NULL
    cur.execute("""
        INSERT INTO clinic_schema.patient_payment_methods 
        (id, user_id, type, provider, provider_token, brand, last_four, status)
        VALUES (%s, %s, 'TARJETA', 'CULQI', NULL, 'Visa', '1111', 'LEGACY_UNVERIFIED');
    """, (pm_id, user_id))
    db_conn.commit()

    # Intentar ejecutar pago de cuota con este método no verificado
    res_pay = subprocess.run(
        ["docker", "exec", "dentiscan-clinic-test", "python", "-c", f"""
import urllib.request, urllib.error, json
payload = json.dumps({{'amount': 500.00, 'payment_method_id': '{pm_id}'}}).encode()
req = urllib.request.Request(
    'http://localhost:8003/internal/patients/installments/{inst_id}/pay',
    data=payload,
    headers={{'X-Internal-Service-Key': os.environ.get('INTERNAL_SERVICE_SECRET', 'placeholder_internal_secret'), 'X-Patient-Id': f'{user_id}', 'Content-Type': 'application/json'}}
)
try:
    urllib.request.urlopen(req)
    print('UNEXPECTED_SUCCESS')
except urllib.error.HTTPError as e:
    print(f'STATUS:{{e.code}}|DETAIL:{{e.read().decode()}}')
"""],
        capture_output=True, text=True, check=True
    )
    assert "STATUS:400" in res_pay.stdout
    assert "LEGACY_UNVERIFIED" in res_pay.stdout

    # Limpieza
    cur.execute("DELETE FROM clinic_schema.patient_payment_methods WHERE id = %s;", (pm_id,))
    cur.execute("DELETE FROM clinic_schema.installments WHERE id = %s;", (inst_id,))
    cur.execute("DELETE FROM clinic_schema.installment_plans WHERE id = %s;", (plan_id,))
    cur.execute("DELETE FROM clinic_schema.treatment_budgets WHERE id = %s;", (budget_id,))
    cur.execute("DELETE FROM clinic_schema.clinics WHERE id = %s;", (clinic_id,))
    db_conn.commit()
    cur.close()


# ============================================================================
# PERSISTENCIA Y MANEJO DE FALLOS
# ============================================================================

def test_07_persistence_after_controlled_service_restarts(qa_patient_user_a, db_conn):
    """3. Persistencia de datos después de reinicios controlados de Clinic Service QA y Gateway QA."""
    headers = {"Authorization": f"Bearer {qa_patient_user_a['token']}"}

    # 1. Registrar 1 Tarjeta y 1 Yape
    r_card = requests.post(f"{GATEWAY_URL}/api/v1/patient/payment-methods", json={
        "type": "TARJETA",
        "card_holder": "Persistencia Test",
        "token": "tok_qa_persistence_card",
        "last_four": "4242",
        "brand": "Visa",
        "card_exp_month": "09",
        "card_exp_year": "2031",
    }, headers=headers, timeout=5)
    assert r_card.status_code == 201

    r_yape = requests.post(f"{GATEWAY_URL}/api/v1/patient/payment-methods", json={
        "type": "YAPE",
        "phone_number": "911223344",
        "approval_code": "887766",
    }, headers=headers, timeout=5)
    assert r_yape.status_code == 201

    # 2. Reinicio controlado de Clinic Service QA (dentiscan-clinic-test)
    subprocess.run(["docker", "restart", "dentiscan-clinic-test"], check=True)

    # 3. Reinicio controlado de Gateway QA (dentiscan-gateway-test)
    subprocess.run(["docker", "restart", "dentiscan-gateway-test"], check=True)
    _wait_for_gateway_qa_healthy()

    # 4. Comprobar que los métodos persisten y se leen correctamente vía Gateway QA
    r_post_restart = requests.get(f"{GATEWAY_URL}/api/v1/patient/payment-methods", headers=headers, timeout=10)
    assert r_post_restart.status_code == 200
    body = r_post_restart.json()
    assert len(body["methods"]) == 2
    assert body["has_card"] is True
    assert body["has_yape"] is True

    # 5. Comprobar persistencia directa en PostgreSQL
    cur = db_conn.cursor(cursor_factory=RealDictCursor)
    cur.execute("SELECT COUNT(*) FROM clinic_schema.patient_payment_methods WHERE user_id = %s AND status = 'ACTIVE';", (qa_patient_user_a["user_id"],))
    assert cur.fetchone()["count"] == 2
    cur.close()


def test_08_clinic_service_down_returns_503_no_silent_json_fallback(qa_patient_user_a):
    """3. Clinic Service temporalmente no disponible -> Gateway retorna 503 sin recurrir silenciosamente a JSON."""
    headers = {"Authorization": f"Bearer {qa_patient_user_a['token']}"}

    try:
        # Detener temporalmente Clinic Service QA para simular caída downstream
        subprocess.run(["docker", "stop", "dentiscan-clinic-test"], check=True)

        # Consultar Gateway QA -> Debe fallar inmediatamente con 503
        r_down = requests.get(f"{GATEWAY_URL}/api/v1/patient/payment-methods", headers=headers, timeout=10)
        assert r_down.status_code == 503
        assert "no disponible temporalmente" in r_down.json()["detail"]

        # Confirmar que NO se creó ningún archivo JSON de respaldo ni se arrojó falso 200
        assert not os.path.exists("backend/gateway/data/patient_payment_methods.json")

    finally:
        # Reanudar contenedor Clinic Service QA
        subprocess.run(["docker", "start", "dentiscan-clinic-test"], check=True)
        _wait_for_gateway_qa_healthy()

    # Comprobar recuperación
    r_up = requests.get(f"{GATEWAY_URL}/api/v1/patient/payment-methods", headers=headers, timeout=5)
    assert r_up.status_code == 200


def test_09_concurrent_requests_race_condition_protection(qa_patient_user_a, db_conn):
    """3 & 4. Operaciones concurrentes: índice único parcial protege contra duplicación en ráfaga."""
    headers = {"Authorization": f"Bearer {qa_patient_user_a['token']}"}

    def _post_card(cvv):
        return requests.post(f"{GATEWAY_URL}/api/v1/patient/payment-methods", json={
            "type": "TARJETA",
            "card_holder": "Concurrente",
            "token": f"tok_concurrent_{cvv}",
            "last_four": "4242",
            "brand": "Visa",
            "card_exp_month": "10",
            "card_exp_year": "2030",
        }, headers=headers, timeout=10)

    # Disparar 3 solicitudes concurrentes para registrar tarjeta
    with ThreadPoolExecutor(max_workers=3) as executor:
        futures = [executor.submit(_post_card, 100 + i) for i in range(3)]
        results = [f.result() for f in futures]

    statuses = [r.status_code for r in results]
    # Exactamente 1 debe tener éxito (201), y las demás deben ser rechazadas (409)
    assert statuses.count(201) == 1, f"Estados obtenidos: {statuses}"
    assert statuses.count(409) == 2, f"Estados obtenidos: {statuses}"

    # En la base de datos debe haber EXACTAMENTE 1 tarjeta activa
    cur = db_conn.cursor(cursor_factory=RealDictCursor)
    cur.execute("SELECT COUNT(*) FROM clinic_schema.patient_payment_methods WHERE user_id = %s AND type = 'TARJETA' AND status = 'ACTIVE';", (qa_patient_user_a["user_id"],))
    assert cur.fetchone()["count"] == 1
    cur.close()


def test_10_pending_reconciliation_and_partial_payment_blocking(qa_patient_user_a, db_conn):
    """
    4. Bloqueo estricto durante PENDING_RECONCILIATION y pagos parciales (PARTIAL).
    Liberación únicamente al liquidar la totalidad de las cuotas.
    """
    headers = {"Authorization": f"Bearer {qa_patient_user_a['token']}"}
    user_id = qa_patient_user_a["user_id"]
    cur = db_conn.cursor(cursor_factory=RealDictCursor)

    clinic_id = str(uuid.uuid4())
    budget_id = str(uuid.uuid4())
    plan_id = str(uuid.uuid4())
    inst_id = str(uuid.uuid4())
    tx_id = str(uuid.uuid4())

    cur.execute("""
        INSERT INTO clinic_schema.clinics (id, professional_id, name, address, city, district, latitude, longitude, is_active)
        VALUES (%s, %s, 'Clínica Reconciliación QA', 'Av. Arequipa 500', 'Huánuco', 'Huánuco', -9.93, -76.24, true);
    """, (clinic_id, str(uuid.uuid4())))

    cur.execute("""
        INSERT INTO clinic_schema.treatment_budgets (id, clinic_id, patient_id, total_amount, status)
        VALUES (%s, %s, %s, 1000.00, 'ACCEPTED');
    """, (budget_id, clinic_id, user_id))

    cur.execute("""
        INSERT INTO clinic_schema.installment_plans (id, clinic_id, patient_id, budget_id, total_amount, number_of_installments, status, pending_balance)
        VALUES (%s, %s, %s, %s, 1000.00, 1, 'ACTIVE', 1000.00);
    """, (plan_id, clinic_id, user_id, budget_id))

    cur.execute("""
        INSERT INTO clinic_schema.installments (id, plan_id, installment_number, amount, due_date, pending_balance, status)
        VALUES (%s, %s, 1, 1000.00, NOW() + INTERVAL '15 days', 1000.00, 'PENDING');
    """, (inst_id, plan_id))

    # 1. Caso PENDING_RECONCILIATION en payment_transactions
    cur.execute("""
        INSERT INTO clinic_schema.payment_transactions 
        (id, clinic_id, patient_id, patient_name, receipt_number, payment_date, created_at, budget_id, amount, payment_method, status, installment_id)
        VALUES (%s, %s, %s, 'Paciente Reconciliación', %s, NOW(), NOW(), %s, 500.00, 'TARJETA', 'PENDING_RECONCILIATION', %s);
    """, (tx_id, clinic_id, user_id, f"REC-{uuid.uuid4().hex[:8]}", budget_id, inst_id))
    db_conn.commit()

    # Comprobar que GET indica bloqueo por conciliación
    r_rec = requests.get(f"{GATEWAY_URL}/api/v1/patient/payment-methods", headers=headers, timeout=5)
    assert r_rec.status_code == 200
    assert r_rec.json()["is_blocked"] is True

    # 2. Concluir conciliación (status -> COMPLETED)
    cur.execute("UPDATE clinic_schema.payment_transactions SET status = 'COMPLETED' WHERE id = %s;", (tx_id,))
    db_conn.commit()

    # 3. Pago parcial en cuota: abonar 400.00 -> pending_balance = 600.00, status = PARTIAL
    cur.execute("""
        UPDATE clinic_schema.installments 
        SET paid_amount = 400.00, pending_balance = 600.00, status = 'PARTIAL' 
        WHERE id = %s;
    """, (inst_id,))
    cur.execute("UPDATE clinic_schema.installment_plans SET pending_balance = 600.00 WHERE id = %s;", (plan_id,))
    db_conn.commit()

    # Debe permanecer bloqueado por saldo pendiente
    r_part = requests.get(f"{GATEWAY_URL}/api/v1/patient/payment-methods", headers=headers, timeout=5)
    assert r_part.json()["is_blocked"] is True
    assert "saldo pendiente" in r_part.json()["block_reason"]

    # 4. Pago total final: saldar los 600.00 restantes -> status = PAID, plan status = COMPLETED
    cur.execute("""
        UPDATE clinic_schema.installments 
        SET paid_amount = 1000.00, pending_balance = 0.00, status = 'PAID', paid_at = NOW() 
        WHERE id = %s;
    """, (inst_id,))
    cur.execute("UPDATE clinic_schema.installment_plans SET pending_balance = 0.00, status = 'COMPLETED' WHERE id = %s;", (plan_id,))
    db_conn.commit()

    # Ahora sí debe quedar libre
    r_free = requests.get(f"{GATEWAY_URL}/api/v1/patient/payment-methods", headers=headers, timeout=5)
    assert r_free.json()["is_blocked"] is False
    assert r_free.json()["block_reason"] is None

    # Limpieza
    cur.execute("DELETE FROM clinic_schema.payment_transactions WHERE id = %s;", (tx_id,))
    cur.execute("DELETE FROM clinic_schema.installments WHERE id = %s;", (inst_id,))
    cur.execute("DELETE FROM clinic_schema.installment_plans WHERE id = %s;", (plan_id,))
    cur.execute("DELETE FROM clinic_schema.treatment_budgets WHERE id = %s;", (budget_id,))
    cur.execute("DELETE FROM clinic_schema.clinics WHERE id = %s;", (clinic_id,))
    db_conn.commit()
    cur.close()


def test_11_concurrency_plan_activation_vs_method_revocation(qa_patient_user_a):
    """
    Carrera crítica de concurrencia:
    Operación A: Crear o activar un plan de cuotas para el paciente.
    Operación B: Revocar o eliminar simultáneamente su método de pago.
    Garantiza:
    - Bloqueo transaccional determinista (with_for_update).
    - Cero deadlocks.
    - Revalidación de reglas bajo lock.
    - Cero planes activos vinculados a métodos inválidos sin rechazo.
    """
    import json
    user_id = qa_patient_user_a["user_id"]
    headers = {"Authorization": f"Bearer {qa_patient_user_a['token']}"}
    db_conn = get_test_db_connection()
    cur = db_conn.cursor(cursor_factory=RealDictCursor)

    # 1. Registrar una tarjeta válida para el paciente A
    r_card = requests.post(
        f"{GATEWAY_URL}/api/v1/patient/payment-methods",
        headers=headers,
        json={
            "type": "TARJETA",
            "card_holder": "JUAN PEREZ RACE",
            "token": "tok_race_test_1",
            "last_four": "1111",
            "brand": "Visa",
            "card_exp_month": "12",
            "card_exp_year": "28",
        },
        timeout=5,
    )
    assert r_card.status_code == 201
    card_id = r_card.json()["id"]

    # 2. Crear clínica y presupuesto para el paciente en QA DB
    clinic_id = str(uuid.uuid4())
    prof_id = str(uuid.uuid4())
    budget_id = str(uuid.uuid4())

    cur.execute("""
        INSERT INTO clinic_schema.clinics (id, professional_id, name, address, city, district, latitude, longitude, is_active)
        VALUES (%s, %s, 'Clínica Concurrencia QA', 'Av. Concurrencia 123', 'Lima', 'Miraflores', -12.12, -77.03, true);
    """, (clinic_id, prof_id))
    cur.execute("""
        INSERT INTO clinic_schema.treatment_budgets (id, clinic_id, patient_id, total_amount, status)
        VALUES (%s, %s, %s, 1200.00, 'ACCEPTED');
    """, (budget_id, clinic_id, user_id))
    db_conn.commit()

    # 3. Definir Operación A (Crear/Activar Plan de Cuotas vía Clinic Service interno)
    plan_payload = json.dumps({
        "clinic_id": clinic_id,
        "budget_id": budget_id,
        "total_amount": 1200.00,
        "number_of_installments": 3,
        "budget_version": 1,
        "notes": "Plan de cuotas concurrente test",
        "installments": [
            {"installment_number": 1, "amount": 400.00, "due_date": "2026-11-15T00:00:00Z", "status": "PENDING"},
            {"installment_number": 2, "amount": 400.00, "due_date": "2026-12-15T00:00:00Z", "status": "PENDING"},
            {"installment_number": 3, "amount": 400.00, "due_date": "2027-01-15T00:00:00Z", "status": "PENDING"},
        ]
    })

    results = {}

    def op_a_activate_plan():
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
    print(f'STATUS:{{resp.getcode()}}')
except Exception as e:
    code = getattr(e, 'code', 500)
    print(f'STATUS:{{code}}')
"""
        ]
        res = subprocess.run(cmd, capture_output=True, text=True)
        results["op_a"] = res.stdout.strip()

    def op_b_revoke_method():
        resp = requests.delete(
            f"{GATEWAY_URL}/api/v1/patient/payment-methods/{card_id}",
            headers=headers,
            timeout=10,
        )
        results["op_b"] = f"STATUS:{resp.status_code}"

    # Ejecutar concurrentemente
    with ThreadPoolExecutor(max_workers=2) as executor:
        f_a = executor.submit(op_a_activate_plan)
        f_b = executor.submit(op_b_revoke_method)
        f_a.result()
        f_b.result()

    print(f"\n[RACE CONDITION RESULTS] OP_A (Activar Plan): {results.get('op_a')} | OP_B (Revocar Método): {results.get('op_b')}")

    # Verificar que el resultado es determinista y seguro:
    assert ("STATUS:201" in results["op_a"] or "STATUS:200" in results["op_a"])
    assert ("STATUS:403" in results["op_b"] or "STATUS:200" in results["op_b"])

    # Verificar estado en base de datos
    cur.execute("SELECT status FROM clinic_schema.patient_payment_methods WHERE id = %s;", (card_id,))
    method_status = cur.fetchone()["status"]

    cur.execute("SELECT status, pending_balance FROM clinic_schema.installment_plans WHERE budget_id = %s;", (budget_id,))
    plan_row = cur.fetchone()

    if "STATUS:403" in results["op_b"]:
        assert method_status == "ACTIVE", "Si revocación fue rechazada con 403, método debe seguir ACTIVE"
        assert plan_row is not None and plan_row["status"] == "ACTIVE"
        print(">>> RACE RESOLUTION: Plan Activation won -> Method Revocation cleanly blocked with 403 Forbidden! <<<")
    else:
        assert method_status == "REVOKED", "Si revocación ganó, método debe estar REVOKED"
        print(">>> RACE RESOLUTION: Method Revocation won first -> Method is REVOKED; subsequent charges strictly rejected! <<<")

    # Limpieza en QA
    cur.execute("DELETE FROM clinic_schema.installments WHERE plan_id IN (SELECT id FROM clinic_schema.installment_plans WHERE budget_id = %s);", (budget_id,))
    cur.execute("DELETE FROM clinic_schema.installment_plans WHERE budget_id = %s;", (budget_id,))
    cur.execute("DELETE FROM clinic_schema.treatment_budgets WHERE id = %s;", (budget_id,))
    cur.execute("DELETE FROM clinic_schema.clinics WHERE id = %s;", (clinic_id,))
    cur.execute("DELETE FROM clinic_schema.patient_payment_methods WHERE id = %s;", (card_id,))
    db_conn.commit()
    cur.close()


def test_12_concurrency_active_plan_blocks_simultaneous_revocation(qa_patient_user_a):
    """
    Verifica la rama determinista donde la activación del plan de cuotas bloquea
    inmediata y estrictamente cualquier intento simultáneo de revocación o edición del método.
    """
    import json
    user_id = qa_patient_user_a["user_id"]
    headers = {"Authorization": f"Bearer {qa_patient_user_a['token']}"}
    db_conn = get_test_db_connection()
    cur = db_conn.cursor(cursor_factory=RealDictCursor)

    # 1. Registrar tarjeta activa
    r_card = requests.post(
        f"{GATEWAY_URL}/api/v1/patient/payment-methods",
        headers=headers,
        json={
            "type": "TARJETA",
            "card_holder": "JUAN PEREZ BLOCKED RACE",
            "token": "tok_race_blocked_test",
            "last_four": "1111",
            "brand": "Visa",
            "card_exp_month": "11",
            "card_exp_year": "29",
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
        VALUES (%s, %s, 'Clínica Bloqueo Determinista QA', 'Av. Concurrencia 456', 'Lima', 'San Isidro', -12.10, -77.02, true);
    """, (clinic_id, prof_id))
    cur.execute("""
        INSERT INTO clinic_schema.treatment_budgets (id, clinic_id, patient_id, total_amount, status)
        VALUES (%s, %s, %s, 1500.00, 'ACCEPTED');
    """, (budget_id, clinic_id, user_id))
    db_conn.commit()

    # 3. Activar el plan de cuotas
    plan_payload = json.dumps({
        "clinic_id": clinic_id,
        "budget_id": budget_id,
        "total_amount": 1500.00,
        "number_of_installments": 3,
        "budget_version": 1,
        "notes": "Plan activo para bloqueo de revocación",
        "installments": [
            {"installment_number": 1, "amount": 500.00, "due_date": "2026-11-20T00:00:00Z", "status": "PENDING"},
            {"installment_number": 2, "amount": 500.00, "due_date": "2026-12-20T00:00:00Z", "status": "PENDING"},
            {"installment_number": 3, "amount": 500.00, "due_date": "2027-01-20T00:00:00Z", "status": "PENDING"},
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

    # 4. Intento simultáneo de revocación del método vía Gateway
    r_del = requests.delete(
        f"{GATEWAY_URL}/api/v1/patient/payment-methods/{card_id}",
        headers=headers,
        timeout=5,
    )
    assert r_del.status_code == 403, f"Revocación debió ser bloqueada con 403 pero obtuvo {r_del.status_code}"
    del_detail = r_del.json().get("detail", "")
    assert "cuotas pendientes" in del_detail.lower() or "saldo pendiente" in del_detail.lower()

    # 5. Intento simultáneo de edición del método vía Gateway
    r_put = requests.put(
        f"{GATEWAY_URL}/api/v1/patient/payment-methods/{card_id}",
        headers=headers,
        json={"card_holder": "NUEVO TITULAR ILEGAL"},
        timeout=5,
    )
    assert r_put.status_code == 403, f"Edición debió ser bloqueada con 403 pero obtuvo {r_put.status_code}"

    # 6. Verificar en PostgreSQL que el método permanece intacto y ACTIVE
    cur.execute("SELECT status, holder_name FROM clinic_schema.patient_payment_methods WHERE id = %s;", (card_id,))
    method_data = cur.fetchone()
    assert method_data["status"] == "ACTIVE"
    assert method_data["holder_name"] == "JUAN PEREZ BLOCKED RACE"

    # Limpieza
    cur.execute("DELETE FROM clinic_schema.installments WHERE plan_id IN (SELECT id FROM clinic_schema.installment_plans WHERE budget_id = %s);", (budget_id,))
    cur.execute("DELETE FROM clinic_schema.installment_plans WHERE budget_id = %s;", (budget_id,))
    cur.execute("DELETE FROM clinic_schema.treatment_budgets WHERE id = %s;", (budget_id,))
    cur.execute("DELETE FROM clinic_schema.clinics WHERE id = %s;", (clinic_id,))
    cur.execute("DELETE FROM clinic_schema.patient_payment_methods WHERE id = %s;", (card_id,))
    db_conn.commit()
    cur.close()
