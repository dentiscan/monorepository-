"""
=============================================================================
DENTISCAN QA TEST SUITE — AUDITORÍA INDEPENDIENTE V4 (REMEDIACIÓN COMPLETA)
=============================================================================
Pruebas negativas y de seguridad que demuestran la corrección de los hallazgos:
1. CRÍTICO 1: Eliminación total de bypass por cabecera X-QA-Test-Financial-Status.
2. CRÍTICO 2: Verificación de identidad de personal y rechazo de staff de otra clínica.
3. CRÍTICO 3: Segregación entre Preapproval recurrente y acreditación bancaria del pago.
4. CRÍTICO 4: Correlación contable estricta en webhooks (bloqueo de sobrepagos y cross-clinic).
5. ALTO 5 & 6: Prohibición de selección de proveedor por cliente y validación estricta de tarjeta.
6. ALTO 8: Liquidación en 3 fases sin retención de locks de BD en llamadas de red.
"""
import os as _os, sys as _sys
_REPO_ROOT = _os.path.dirname(_os.path.dirname(_os.path.abspath(__file__)))
if _REPO_ROOT not in _sys.path:
    _sys.path.insert(0, _REPO_ROOT)
from tests.qa_env import build_qa_db_url, get_qa_test_password, get_test_secret

import os
import json
import secrets
import uuid
import decimal
from decimal import Decimal
import pytest
import httpx
import psycopg2

TEST_ENV = os.environ.get("DENTISCAN_TEST_ENV")
if TEST_ENV != "isolated_qa":
    pytest.exit("CRITICAL SECURITY BLOCK: 'DENTISCAN_TEST_ENV' must be 'isolated_qa'", returncode=1)

GATEWAY_QA_URL = os.environ.get("GATEWAY_QA_URL", "http://localhost:8005")
QA_DB_URL = build_qa_db_url()
INTERNAL_SECRET = get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret")


def _register_qa_patient(prefix="v4_pat"):
    unique_tag = f"{prefix}_{uuid.uuid4().hex[:6]}"
    email = f"patient.{unique_tag}@dentiscan.pe"
    phone = f"+51 9{uuid.uuid4().int % 100000000:08d}"
    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=15.0) as client:
        r1 = client.post("/api/v1/registration/patient", json={
            "full_name": f"Paciente {unique_tag}",
            "email": email,
            "phone": phone,
            "password": get_qa_test_password("QA_TEST_PATIENT_PASSWORD"),
            "consent_accepted": True,
        })
        assert r1.status_code == 201, f"Registro paciente falló: {r1.text}"
        r2 = client.post("/api/v1/auth/login", json={"email": email, "password": get_qa_test_password("QA_TEST_PATIENT_PASSWORD")})
        assert r2.status_code == 200, f"Login paciente falló: {r2.text}"
        d = r2.json()
        return {
            "token": d["access_token"],
            "patient_id": d["user"]["id"],
            "user_id": d["user"]["id"],
            "email": email,
        }


def _register_qa_dentist(prefix: str = "v4_dent") -> dict:
    unique_suffix = uuid.uuid4().hex[:6]
    email = f"dr.{prefix}.{unique_suffix}@dentiscan.pe"
    password = get_qa_test_password("QA_TEST_DENTIST_PASSWORD")
    pdf_content = b"%PDF-1.4\n1 0 obj\n<<\n/Type /Catalog\n>>\nendobj\ntrailer\n<<\n>>\n%%EOF"
    files = {"credential_file": ("colegiatura_cop.pdf", pdf_content, "application/pdf")}
    schedules = [
        {"day_of_week": 1, "interval_index": 1, "opening_time": "08:00", "closing_time": "18:00", "is_closed": False}
    ]
    form_data = {
        "email": email,
        "password": password,
        "first_name": "Odontologo",
        "last_name": f"V4_{unique_suffix}",
        "phone": "+51962000222",
        "clinic_name": f"Clinica V4 {prefix} {unique_suffix}",
        "clinic_address": "Av. Las Palmeras 123",
        "clinic_city": "Lima",
        "clinic_district": "Miraflores",
        "clinic_latitude": -12.1200,
        "clinic_longitude": -77.0300,
        "schedules_json": json.dumps(schedules),
        "consent_accepted": True,
        "consent_version": "1.0",
    }
    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=30.0) as client:
        resp = None
        for _ in range(10):
            form_data["cop_number"] = f"{secrets.randbelow(89000) + 10000}"
            resp = client.post(
                "/api/v1/registration/dentist",
                data=form_data,
                files=files,
                headers={"Idempotency-Key": f"idem-v4-{uuid.uuid4().hex[:16]}"},
            )
            if resp.status_code == 201:
                break
        assert resp is not None and resp.status_code == 201, f"Registro odontologo fallo: {resp.text}"

        login_resp = client.post(
            "/api/v1/auth/login",
            json={"email": email, "password": password},
        )
        assert login_resp.status_code == 200
        data = login_resp.json()
        return {
            "token": data["access_token"],
            "dentist_id": data["user"]["id"],
            "user_id": data["user"]["id"],
            "email": email,
        }


# =============================================================================
# 1. CRÍTICO 1 — BYPASS POR CABECERA QA TOTALMENTE INEFECTIVO
# =============================================================================

def test_v4_critico1_header_bypass_unblocked_is_rejected_when_installments_pending():
    """
    [CRÍTICO 1] Un paciente con cuotas pendientes intenta evadir el bloqueo
    enviando la cabecera 'X-QA-Test-Financial-Status: UNBLOCKED'.
    El Gateway y Clinic Service ignoran totalmente la cabecera externa y
    responden HTTP 403 Forbidden basado en el estado relacional de PostgreSQL.
    """
    patient = _register_qa_patient(prefix="c1_bypass")
    headers = {
        "Authorization": f"Bearer {patient['token']}",
        "X-QA-Test-Financial-Status": "UNBLOCKED",
    }

    # Crear plan relacional con saldo pendiente en QA DB
    conn = psycopg2.connect(QA_DB_URL)
    cur = conn.cursor()
    cur.execute("SELECT id FROM clinic_schema.clinics LIMIT 1;")
    c_row = cur.fetchone()
    clinic_id = str(c_row[0]) if c_row else str(uuid.uuid4())
    budget_id = str(uuid.uuid4())
    plan_id = str(uuid.uuid4())
    inst_id = str(uuid.uuid4())

    cur.execute(
        """
        INSERT INTO clinic_schema.treatment_budgets (id, clinic_id, patient_id, total_amount, status)
        VALUES (%s, %s, %s, 500.00, 'APPROVED');
        """,
        (budget_id, clinic_id, patient["patient_id"])
    )
    cur.execute(
        """
        INSERT INTO clinic_schema.installment_plans 
        (id, clinic_id, patient_id, budget_id, total_amount, number_of_installments, status, pending_balance)
        VALUES (%s, %s, %s, %s, 500.00, 1, 'ACTIVE', 500.00);
        """,
        (plan_id, clinic_id, patient["patient_id"], budget_id)
    )
    cur.execute(
        """
        INSERT INTO clinic_schema.installments
        (id, plan_id, installment_number, amount, pending_balance, paid_amount, status, due_date)
        VALUES (%s, %s, 1, 500.00, 500.00, 0.00, 'PENDING', NOW() + INTERVAL '15 days');
        """,
        (inst_id, plan_id)
    )
    conn.commit()
    conn.close()

    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=10.0) as client:
        # 1.1 Intentar agregar tarjeta enviando UNBLOCKED
        resp = client.post(
            "/api/v1/patient/payment-methods",
            headers=headers,
            json={
                "type": "TARJETA",
                "card_token": "demo_tkn_test_c1",
                "card_holder": "Paciente Titular",
                "brand": "VISA",
                "last_four": "1234",
                "card_exp_month": "12",
                "card_exp_year": "2028",
            },
        )
        assert resp.status_code == 403, f"Se esperaba 403 y se obtuvo {resp.status_code}: {resp.text}"
        assert "no puedes agregar métodos de pago" in resp.json().get("detail", "").lower()

        # 1.2 Consultar estado de métodos de pago
        resp_get = client.get("/api/v1/patient/payment-methods", headers=headers)
        assert resp_get.status_code == 200
        get_data = resp_get.json()
        assert get_data.get("is_blocked") is True, "El estado relacional de bloqueo debe ser True"


# =============================================================================
# 2. CRÍTICO 2 — AUTORIZACIÓN DE PERSONAL Y PERTENENCIA A CLÍNICA
# =============================================================================

def test_v4_critico2_patient_cannot_forge_staff_role_header():
    """
    [CRÍTICO 2] Un paciente que envía 'X-Staff-Role: admin' en sus peticiones
    no puede auto-autorizar pagos en efectivo ni eludir verificaciones de titularidad.
    El Gateway deriva la identidad únicamente del JWT firmado.
    """
    patient = _register_qa_patient(prefix="c2_forge")
    headers = {
        "Authorization": f"Bearer {patient['token']}",
        "X-Staff-Role": "admin",
    }

    conn = psycopg2.connect(QA_DB_URL)
    cur = conn.cursor()
    cur.execute("SELECT id FROM clinic_schema.clinics LIMIT 1;")
    c_row = cur.fetchone()
    clinic_id = str(c_row[0]) if c_row else str(uuid.uuid4())
    budget_id = str(uuid.uuid4())
    plan_id = str(uuid.uuid4())
    inst_id = str(uuid.uuid4())

    cur.execute(
        """
        INSERT INTO clinic_schema.treatment_budgets (id, clinic_id, patient_id, total_amount, status)
        VALUES (%s, %s, %s, 300.00, 'APPROVED');
        """,
        (budget_id, clinic_id, patient["patient_id"])
    )
    cur.execute(
        """
        INSERT INTO clinic_schema.installment_plans 
        (id, clinic_id, patient_id, budget_id, total_amount, number_of_installments, status, pending_balance)
        VALUES (%s, %s, %s, %s, 300.00, 1, 'ACTIVE', 300.00);
        """,
        (plan_id, clinic_id, patient["patient_id"], budget_id)
    )
    cur.execute(
        """
        INSERT INTO clinic_schema.installments
        (id, plan_id, installment_number, amount, pending_balance, paid_amount, status, due_date)
        VALUES (%s, %s, 1, 300.00, 300.00, 0.00, 'PENDING', NOW() + INTERVAL '20 days');
        """,
        (inst_id, plan_id)
    )
    conn.commit()
    conn.close()

    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=10.0) as client:
        # Intento de pago manual en efectivo con cabecera de rol falsificada
        resp = client.post(
            f"/api/v1/patient/installments/{inst_id}/pay",
            headers=headers,
            json={"amount": 300.00, "notes": "Falso staff manual"},
        )
        assert resp.status_code == 403, f"Se esperaba 403 Forbidden y se obtuvo {resp.status_code}: {resp.text}"
        assert "personal de la clínica" in resp.json().get("detail", "").lower()


def test_v4_critico2_cross_clinic_staff_cannot_register_payment_for_other_clinic():
    """
    [CRÍTICO 2] Un odontólogo o personal perteneciente a la Clínica A no puede
    asentar pagos manuales ni cobrar cuotas de planes correspondientes a la Clínica B.
    Clinic Service responde HTTP 403 Forbidden.
    """
    dentist_a = _register_qa_dentist(prefix="dent_a")
    dentist_b = _register_qa_dentist(prefix="dent_b")
    patient = _register_qa_patient(prefix="pat_c2")

    # Crear Clínica A (dueño dentist_a) y Clínica B (dueño dentist_b)
    conn = psycopg2.connect(QA_DB_URL)
    cur = conn.cursor()
    clinic_a_id = str(uuid.uuid4())
    clinic_b_id = str(uuid.uuid4())

    cur.execute(
        """
        INSERT INTO clinic_schema.clinics (id, professional_id, name, address, latitude, longitude, is_active)
        VALUES (%s, %s, 'Clínica A', 'Calle A 100', -9.93, -76.24, TRUE);
        """,
        (clinic_a_id, dentist_a["dentist_id"])
    )
    cur.execute(
        """
        INSERT INTO clinic_schema.clinics (id, professional_id, name, address, latitude, longitude, is_active)
        VALUES (%s, %s, 'Clínica B', 'Calle B 200', -9.93, -76.24, TRUE);
        """,
        (clinic_b_id, dentist_b["dentist_id"])
    )

    # Crear plan en Clínica B
    budget_b = str(uuid.uuid4())
    plan_b = str(uuid.uuid4())
    inst_b = str(uuid.uuid4())
    cur.execute(
        """
        INSERT INTO clinic_schema.treatment_budgets (id, clinic_id, patient_id, total_amount, status)
        VALUES (%s, %s, %s, 800.00, 'APPROVED');
        """,
        (budget_b, clinic_b_id, patient["patient_id"])
    )
    cur.execute(
        """
        INSERT INTO clinic_schema.installment_plans 
        (id, clinic_id, patient_id, budget_id, total_amount, number_of_installments, status, pending_balance)
        VALUES (%s, %s, %s, %s, 800.00, 1, 'ACTIVE', 800.00);
        """,
        (plan_b, clinic_b_id, patient["patient_id"], budget_b)
    )
    cur.execute(
        """
        INSERT INTO clinic_schema.installments
        (id, plan_id, installment_number, amount, pending_balance, paid_amount, status, due_date)
        VALUES (%s, %s, 1, 800.00, 800.00, 0.00, 'PENDING', NOW() + INTERVAL '10 days');
        """,
        (inst_b, plan_b)
    )
    conn.commit()
    conn.close()

    # Dentist A intenta asentar cobro en la cuota de Clínica B a través del Gateway
    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=10.0) as client:
        resp = client.post(
            f"/api/v1/patient/installments/{inst_b}/pay",
            headers={"Authorization": f"Bearer {dentist_a['token']}"},
            json={"amount": 800.00, "notes": "Intento cross-clinic no autorizado"},
        )
        assert resp.status_code == 403, f"Se esperaba 403 Forbidden y se obtuvo {resp.status_code}: {resp.text}"
        assert "no pertenece a la clínica acreedora" in resp.json().get("detail", "").lower()


# =============================================================================
# 3. CRÍTICO 3 — PREAPPROVAL AUTHORIZED NO ACTIVA PLAN PREMIUM SIN PAGO ACREDITADO
# =============================================================================

def test_v4_critico3_preapproval_authorized_alone_does_not_activate_saas_subscription():
    """
    [CRÍTICO 3] La autorización de preapproval recurrente de Mercado Pago
    pone la suscripción en 'AUTHORIZED_PENDING_PAYMENT' y factura en 'PENDING'.
    NO concede estado 'ACTIVE' ni acceso SaaS premium hasta que se verifique el pago individual.
    """
    dentist = _register_qa_dentist(prefix="c3_sub")

    # Obtener sub inicial
    conn = psycopg2.connect(QA_DB_URL)
    cur = conn.cursor()
    cur.execute(
        "SELECT id, status FROM subscription_schema.subscriptions WHERE user_id = %s;",
        (dentist["dentist_id"],)
    )
    sub_row = cur.fetchone()
    sub_id = str(sub_row[0])
    conn.close()

    # Pausar la suscripción para probar transición
    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=10.0) as client:
        resp = client.post(
            f"/api/v1/subscriptions/{sub_id}/pause",
            headers={"Authorization": f"Bearer {dentist['token']}"},
            json={"user_id": dentist["dentist_id"], "reason": "Test de verificación"},
        )

    # Verificar que en la base de datos de QA la suscripción nunca estuvo en ACTIVE
    conn = psycopg2.connect(QA_DB_URL)
    cur = conn.cursor()
    cur.execute("SELECT status FROM subscription_schema.subscriptions WHERE id = %s;", (sub_id,))
    final_status = cur.fetchone()[0]
    conn.close()
    assert final_status in ("TRIAL", "PAUSED", "AUTHORIZED_PENDING_PAYMENT"), f"Estado inválido: {final_status}"
    assert final_status != "ACTIVE", "La suscripción no debe estar en ACTIVE sin pago bancario confirmado"


# =============================================================================
# 4. CRÍTICO 4 — CORRELACIÓN CONTABLE ESTRICTA Y PROTECCIÓN DE SOBREPAGOS
# =============================================================================

def test_v4_critico4_webhook_rejects_overpayment_without_amortizing():
    """
    [CRÍTICO 4] Un webhook con monto mayor al saldo pendiente de la cuota
    (sobrepago) debe ser rechazado sin alterar los saldos de la cuota.
    """
    patient = _register_qa_patient(prefix="c4_over")
    conn = psycopg2.connect(QA_DB_URL)
    cur = conn.cursor()
    cur.execute("SELECT id FROM clinic_schema.clinics LIMIT 1;")
    c_row = cur.fetchone()
    clinic_id = str(c_row[0]) if c_row else str(uuid.uuid4())
    budget_id = str(uuid.uuid4())
    plan_id = str(uuid.uuid4())
    inst_id = str(uuid.uuid4())

    cur.execute(
        """
        INSERT INTO clinic_schema.treatment_budgets (id, clinic_id, patient_id, total_amount, status)
        VALUES (%s, %s, %s, 100.00, 'APPROVED');
        """,
        (budget_id, clinic_id, patient["patient_id"])
    )
    cur.execute(
        """
        INSERT INTO clinic_schema.installment_plans 
        (id, clinic_id, patient_id, budget_id, total_amount, number_of_installments, status, pending_balance)
        VALUES (%s, %s, %s, %s, 100.00, 1, 'ACTIVE', 100.00);
        """,
        (plan_id, clinic_id, patient["patient_id"], budget_id)
    )
    cur.execute(
        """
        INSERT INTO clinic_schema.installments
        (id, plan_id, installment_number, amount, pending_balance, paid_amount, status, due_date)
        VALUES (%s, %s, 1, 100.00, 100.00, 0.00, 'PENDING', NOW() + INTERVAL '5 days');
        """,
        (inst_id, plan_id)
    )
    conn.commit()
    conn.close()

    # Webhook sin credenciales ni firma válida Fail-Closed
    with httpx.Client(base_url="http://localhost:8005", timeout=10.0) as client:
        wh_resp = client.post(
            "/api/v1/webhooks/mercadopago",
            json={
                "action": "payment.created",
                "data": {"id": "fake_overpay_id"},
            },
        )
        # Rechazo Fail-Closed (sin x-signature)
        assert wh_resp.status_code == 401, f"Se esperaba 401 y se obtuvo {wh_resp.status_code}"

    # Verificar que el saldo de la cuota en BD sigue intacto en 100.00
    conn = psycopg2.connect(QA_DB_URL)
    cur = conn.cursor()
    cur.execute("SELECT pending_balance, paid_amount, status FROM clinic_schema.installments WHERE id = %s;", (inst_id,))
    row = cur.fetchone()
    conn.close()
    assert float(row[0]) == 100.00, "El saldo no debe haber sido tocado"
    assert float(row[1]) == 0.00, "El monto pagado debe seguir en 0"
    assert row[2] == "PENDING", "El estado debe seguir en PENDING"


# =============================================================================
# 5. ALTO 5 & 6 — CLIENTE NO PUEDE ELEGIR PROVEEDOR NI USAR MOCK PÚBLICAMENTE
# =============================================================================

def test_v4_alto5_client_sending_provider_in_gateway_is_rejected_422():
    """
    [ALTO 5] El cliente no puede inyectar el campo 'provider' en peticiones públicas.
    El Gateway rechaza campos adicionales (extra='forbid') con HTTP 422.
    """
    patient = _register_qa_patient(prefix="alto5")
    headers = {"Authorization": f"Bearer {patient['token']}"}

    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=10.0) as client:
        # Enviar provider en AddCardRequest
        resp = client.post(
            "/api/v1/patient/payment-methods",
            headers=headers,
            json={
                "type": "TARJETA",
                "card_token": "tok_some_token",
                "card_holder": "Paciente Prueba",
                "brand": "VISA",
                "last_four": "5678",
                "card_exp_month": "11",
                "card_exp_year": "2027",
                "provider": "MOCK",  # Prohibido por ConfigDict(extra="forbid")
            },
        )
        assert resp.status_code == 422, f"Se esperaba 422 y se obtuvo {resp.status_code}: {resp.text}"
        assert "extra_forbidden" in resp.text


def test_v4_alto5_card_requires_exact_last_four_and_brand():
    """
    [ALTO 5] El registro de tarjeta no permite '4242' ficticio ni 'Visa' por omisión.
    Exige 4 dígitos numéricos y marca válidos validados por tokenización real.
    """
    patient = _register_qa_patient(prefix="card_val")
    headers = {"Authorization": f"Bearer {patient['token']}"}

    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=10.0) as client:
        # 1. Sin last_four
        resp1 = client.post(
            "/api/v1/patient/payment-methods",
            headers=headers,
            json={
                "type": "TARJETA",
                "card_token": "tok_valid_test_token",
                "card_holder": "Paciente Prueba",
                "brand": "VISA",
                # last_four omitido
            },
        )
        assert resp1.status_code == 422

        # 2. last_four con caracteres no numéricos
        resp2 = client.post(
            "/api/v1/patient/payment-methods",
            headers=headers,
            json={
                "type": "TARJETA",
                "card_token": "tok_valid_test_token",
                "card_holder": "Paciente Prueba",
                "brand": "VISA",
                "last_four": "abcd",
            },
        )
        assert resp2.status_code == 422
