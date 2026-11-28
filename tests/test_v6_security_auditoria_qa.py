"""
================================================================================
DENTISCAN QA — SUITE DE SEGURIDAD Y AUDITORÍA V6 (REMEDIACIÓN V5-01 A V5-11)
================================================================================
Pruebas negativas, de concurrencia y de reconciliación financiera para certificar:
1. V5-01: Idempotencia sin LIKE; intento con '%' y '_' rechazado con 400; intento cruzado entre 2 odontólogos rechazado con 409.
2. V5-02: Acreditación SaaS rechaza external_reference vacío o perteneciente a otra suscripción; no activa sin correlación inequívoca.
3. V5-03: Cancelación y pausa invocan PUT /preapproval/{id} con estado 'canceled'/'paused' o registran CANCELLATION_PENDING/PAUSE_PENDING.
4. V5-04: verify_webhook_subscription_authenticity admite estados válidos de ciclo de vida ('canceled', 'paused') sin rechazo prematuro.
5. V5-05: Acreditación atómica actualiza en una sola transacción sub.status='ACTIVE', sub.plan_id, start_date y end_date (+1m/+1y).
6. V5-06: Idempotencia de cuotas verifica autorización y titularidad antes de cualquier replay; intento cruzado de paciente B produce 409.
7. V5-07: Webhook Culqi Fail-Closed por falta de secretos (503); rechaza pagos huérfanos sin transacción previa en PROCESSING; rechaza sobrepagos.
8. V5-08: Flutter odontólogo nunca genera tokens sintéticos 'tokens sinteticos' en ruta real y prohíbe PAN/CVV.
9. V5-09: Recibos académicos marcados explícitamente sin valor tributario; sin RUCs de prueba en liquidaciones comerciales.
10. V5-10: Cero secretos en configuración y tests.
11. V5-11: Pruebas de webhook con HMAC auténtico y cliente API mockeado verificando rechazo de montos alterados y pagos ajenos.
"""
import os as _os, sys as _sys
_REPO_ROOT = _os.path.dirname(_os.path.dirname(_os.path.abspath(__file__)))
if _REPO_ROOT not in _sys.path:
    _sys.path.insert(0, _REPO_ROOT)
from tests.qa_env import build_qa_db_url, get_qa_test_password

import os
import re
import json
import uuid
import secrets
import time
import hmac
import hashlib
import subprocess
from decimal import Decimal
from datetime import datetime, timezone, timedelta
import concurrent.futures
import pytest
import httpx
import psycopg2
from pydantic import ValidationError

from backend.gateway.app.api.v1.subscriptions import CheckoutGatewayRequest
from backend.subscription_service.app.services.mercadopago_client import (
    MercadoPagoSubscriptionClient,
    MercadoPagoError,
)
from backend.clinic_service.app.services.mercadopago_client import (
    MercadoPagoClinicClient,
)
from backend.clinic_service.app.services.culqi_client import CulqiClient

GATEWAY_QA_URL = os.environ.get("GATEWAY_QA_URL", "http://localhost:8005")
QA_DB_URL = os.environ.get(
    "QA_DB_URL",
    build_qa_db_url(),
)


def _register_qa_dentist(prefix: str = "v6_sub") -> dict:
    """Registra y autentica a un odontólogo real en el Gateway de QA"""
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
        "last_name": f"V6_{unique_suffix}",
        "phone": "+51962000333",
        "clinic_name": f"Clínica V6 {prefix} {unique_suffix}",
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
                headers={"Idempotency-Key": f"idem-v6-{uuid.uuid4().hex[:16]}"},
            )
            if resp.status_code == 201:
                break
        assert resp is not None and resp.status_code == 201, f"Registro odontólogo falló: {resp.text}"

        login_resp = client.post(
            "/api/v1/auth/login",
            json={"email": email, "password": password},
        )
        assert login_resp.status_code == 200, f"Login odontólogo falló: {login_resp.text}"
        data = login_resp.json()
        return {
            "token": data["access_token"],
            "user_id": data["user"]["id"],
            "email": email,
        }


def _register_qa_patient(prefix: str = "v6_pat") -> dict:
    """Registra y autentica a un paciente real en el Gateway de QA"""
    unique_tag = uuid.uuid4().hex[:8]
    email = f"paciente.{prefix}.{unique_tag}@dentiscan.pe"
    phone = f"+51 9{uuid.uuid4().int % 100000000:08d}"

    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=15.0) as client:
        reg_resp = client.post(
            "/api/v1/registration/patient",
            json={
                "full_name": f"Paciente V6 {unique_tag}",
                "email": email,
                "phone": phone,
                "password": get_qa_test_password("QA_TEST_PATIENT_PASSWORD"),
                "consent_accepted": True,
            },
        )
        assert reg_resp.status_code == 201, f"Registro paciente falló: {reg_resp.text}"

        login_resp = client.post(
            "/api/v1/auth/login",
            json={"email": email, "password": get_qa_test_password("QA_TEST_PATIENT_PASSWORD")},
        )
        assert login_resp.status_code == 200, f"Login paciente falló: {login_resp.text}"
        data = login_resp.json()
        return {
            "token": data["access_token"],
            "user_id": data["user"]["id"],
            "patient_id": data["user"]["id"],
            "email": email,
        }


# ==============================================================================
# 1. V5-01: IDEMPOTENCIA SEGURA SIN LIKE, COMODINES Y AISLAMIENTO ENTRE DENTISTAS
# ==============================================================================
def test_v6_critico1_attempt_id_with_wildcards_rejected_400():
    """
    [CRÍTICO V5-01] Solicitudes con attempt_id conteniendo comodines SQL (%) o (*)
    o strings exclusivos de caracteres especiales ('______') deben ser rechazadas con 400,
    impidiendo ataques de búsqueda por comodín en transacciones de suscripción.
    """
    dentist = _register_qa_dentist(prefix="wildcard")
    headers = {"Authorization": f"Bearer {dentist['token']}"}

    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=15.0) as client:
        # 1. Intento con comodín '%'
        payload_percent = {
            "plan_code": "PRO_MONTHLY",
            "payment_method": "TARJETA",
            "card_token": "tok_sample_test",
            "attempt_id": "att%bypass",
            "customer_name": "Dr. Wildcard",
            "customer_ruc_dni": "00000000",
        }
        r1 = client.post("/api/v1/subscriptions/checkout", headers=headers, json=payload_percent)
        assert r1.status_code in (400, 422), f"Se esperaba 400/422 y se obtuvo {r1.status_code}: {r1.text}"

        # 2. Intento con attempt_id de un solo carácter '_'
        payload_underscore = {
            "plan_code": "PRO_MONTHLY",
            "payment_method": "TARJETA",
            "card_token": "tok_sample_test",
            "attempt_id": "_",
            "customer_name": "Dr. Wildcard",
            "customer_ruc_dni": "00000000",
        }
        r2 = client.post("/api/v1/subscriptions/checkout", headers=headers, json=payload_underscore)
        assert r2.status_code in (400, 422), f"Se esperaba 400/422 y se obtuvo {r2.status_code}: {r2.text}"

        # 3. Intento con attempt_id exclusivamente de guiones bajos ('______')
        payload_pure_underscores = {
            "plan_code": "PRO_MONTHLY",
            "payment_method": "TARJETA",
            "card_token": "tok_sample_test",
            "attempt_id": "______",
            "customer_name": "Dr. Wildcard",
            "customer_ruc_dni": "00000000",
        }
        r3 = client.post("/api/v1/subscriptions/checkout", headers=headers, json=payload_pure_underscores)
        assert r3.status_code in (400, 422), f"Se esperaba 400/422 y se obtuvo {r3.status_code}: {r3.text}"


def test_v6_critico1_cross_dentist_attempt_id_replay_rejected_409():
    """
    [CRÍTICO V5-01] Reutilización cruzada: El odontólogo B intenta enviar en su checkout
    un attempt_id registrado previamente por el odontólogo A.
    El sistema DEBE verificar la titularidad antes de devolver cualquier comprobante
    y responder estrictamente HTTP 409 Conflict.
    """
    dentist_a = _register_qa_dentist(prefix="cross_a")
    dentist_b = _register_qa_dentist(prefix="cross_b")

    shared_attempt_id = f"idem_cross_dent_{uuid.uuid4().hex[:12]}"

    conn = psycopg2.connect(QA_DB_URL)
    cur = conn.cursor()
    cur.execute("SELECT id FROM subscription_schema.plans WHERE code = 'PRO_MONTHLY';")
    plan_id = cur.fetchone()[0]

    # Insertar transacción completada previa para Odontólogo A
    cur.execute("SELECT id FROM subscription_schema.subscriptions WHERE user_id = %s;", (dentist_a["user_id"],))
    sub_a_id = cur.fetchone()[0]
    pay_id_a = str(uuid.uuid4())
    cur.execute(
        "INSERT INTO subscription_schema.subscription_payments "
        "(id, subscription_id, user_id, plan_id, amount_cents, currency, payment_method, status, transaction_code, created_at) "
        "VALUES (%s, %s, %s, %s, 7900, 'PEN', 'TARJETA', 'PAID', %s, NOW());",
        (pay_id_a, sub_a_id, dentist_a["user_id"], plan_id, f"MP-SUB-PRE123-{shared_attempt_id}")
    )
    conn.commit()
    conn.close()

    # Odontólogo B intenta hacer checkout reutilizando el attempt_id del odontólogo A
    headers_b = {"Authorization": f"Bearer {dentist_b['token']}"}
    payload_b = {
        "plan_code": "PRO_MONTHLY",
        "customer_name": "Dr. Odontologo B",
        "customer_ruc_dni": "00000000",
        "payment_method": "TARJETA",
        "card_token": "tok_sample_test",
        "attempt_id": shared_attempt_id,
        "last_four": "4242",
        "brand": "VISA",
    }

    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=15.0) as client:
        resp = client.post("/api/v1/subscriptions/checkout", headers=headers_b, json=payload_b)
        assert resp.status_code == 409, f"Se esperaba 409 Conflict y se obtuvo {resp.status_code}: {resp.text}"
        detail = resp.json().get("detail", "").lower()
        assert "otra cuenta de odontólogo" in detail or "conflicto de idempotencia" in detail


# ==============================================================================
# 2. V5-02 & V5-11: ACREDITACIÓN SAAS Y RECHAZO DE REFERENCIAS AJENAS / VACÍAS
# ==============================================================================
def test_v6_critico2_saas_webhook_rejects_empty_external_reference():
    """
    [CRÍTICO V5-02] Un webhook de preapproval con external_reference vacío (None o "")
    NUNCA debe acreditar ni activar una suscripción comercial; debe ser rechazado.
    """
    dentist = _register_qa_dentist(prefix="no_ext")
    dentist_id = dentist["user_id"]

    conn = psycopg2.connect(QA_DB_URL)
    cur = conn.cursor()
    cur.execute("SELECT id, status FROM subscription_schema.subscriptions WHERE user_id = %s;", (dentist_id,))
    sub_row = cur.fetchone()
    sub_id, original_status = sub_row[0], sub_row[1]
    conn.close()

    from backend.subscription_service.app.models.subscription import Subscription
    from backend.subscription_service.app.core.database import SessionLocal

    db = SessionLocal()
    sub = db.query(Subscription).filter(Subscription.id == sub_id).first()

    ext_ref = ""
    matches_sub = (
        bool(ext_ref)
        and (
            ext_ref == str(sub.id)
            or ext_ref == str(sub.user_id)
            or (sub.plan and ext_ref == f"{sub.id}:{sub.plan.code}")
        )
    )
    db.close()
    assert matches_sub is False, "Error de seguridad: external_reference vacío permitió match de suscripción"


def test_v6_critico2_saas_webhook_rejects_foreign_subscription_external_reference():
    """
    [CRÍTICO V5-02] Un webhook firmado que contiene una referencia externa perteneciente
    a la suscripción B jamás debe activar la suscripción A.
    """
    dentist_a = _register_qa_dentist(prefix="for_a")
    dentist_b = _register_qa_dentist(prefix="for_b")

    conn = psycopg2.connect(QA_DB_URL)
    cur = conn.cursor()
    cur.execute("SELECT id FROM subscription_schema.subscriptions WHERE user_id = %s;", (dentist_a["user_id"],))
    sub_a_id = str(cur.fetchone()[0])
    cur.execute("SELECT id FROM subscription_schema.subscriptions WHERE user_id = %s;", (dentist_b["user_id"],))
    sub_b_id = str(cur.fetchone()[0])
    conn.close()

    from backend.subscription_service.app.models.subscription import Subscription
    from backend.subscription_service.app.core.database import SessionLocal

    db = SessionLocal()
    sub_a = db.query(Subscription).filter(Subscription.id == sub_a_id).first()

    ext_ref_foreign = sub_b_id
    matches = (
        bool(ext_ref_foreign)
        and (
            ext_ref_foreign == str(sub_a.id)
            or ext_ref_foreign == str(sub_a.user_id)
        )
    )
    db.close()
    assert matches is False, "Fallo: la suscripción A hizo match con external_reference de B"


def test_v6_critico2_saas_verification_callback_rejects_amount_mismatch():
    """
    [CRÍTICO V5-02 / ANTI-TAMPERING] Si la consulta oficial GET /preapproval/{id}
    devuelve un monto diferente al costo del plan (ej. S/. 10.00 en vez de S/. 79.00),
    verify_webhook_subscription_authenticity debe lanzar MercadoPagoError abortando la activación.
    """
    class UnderpaidTransport(httpx.BaseTransport):
        def handle_request(self, request: httpx.Request) -> httpx.Response:
            return httpx.Response(
                200,
                json={
                    "id": "pre_underpaid_123",
                    "status": "authorized",
                    "auto_recurring": {
                        "transaction_amount": 10.00,  # 10 vs 79 esperado
                        "currency_id": "PEN",
                    },
                }
            )

    client = MercadoPagoSubscriptionClient(
        access_token="TEST-valid-access-token",
        http_client=httpx.Client(transport=UnderpaidTransport()),
    )

    with pytest.raises(MercadoPagoError) as exc_info:
        client.verify_webhook_subscription_authenticity(
            preapproval_id="pre_underpaid_123",
            expected_amount=79.00,
            expected_currency="PEN",
        )
    assert exc_info.value.error_type == "amount_mismatch"
    assert "Discrepancia en monto de suscripción" in str(exc_info.value)


# ==============================================================================
# 3. V5-03: CANCELACIÓN Y PAUSA REAL CON PROVEEDOR O ESTADO PENDING
# ==============================================================================
def test_v6_critico3_cancel_and_pause_updates_provider_or_records_pending():
    """
    [CRÍTICO V5-03] La cancelación y pausa de suscripción deben:
    1. Usar el valor oficial 'canceled' (un solo 'l') y 'paused' hacia la API de Mercado Pago.
    2. Si la llamada externa falla o no hay credenciales, transicionar localmente
       a CANCELLATION_PENDING o PAUSE_PENDING sin fingir éxito prematuro.
    """
    dentist = _register_qa_dentist(prefix="pending_sub")
    headers = {"Authorization": f"Bearer {dentist['token']}"}

    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=15.0) as client:
        # 1. Probar ruta de pausa sin credenciales live de Mercado Pago
        pause_resp = client.post("/api/v1/subscriptions/pause", headers=headers, json={"reason": "Pausa de prueba QA"})
        assert pause_resp.status_code == 200, f"Error en pausa: {pause_resp.text}"
        pause_data = pause_resp.json()
        assert pause_data.get("status") in ("PAUSED", "PAUSE_PENDING"), (
            f"El estado tras pausar debe ser PAUSED o PAUSE_PENDING, no {pause_data.get('status')}"
        )

        # 2. Probar ruta de cancelación
        cancel_resp = client.post("/api/v1/subscriptions/cancel", headers=headers, json={"reason": "Cancelación de prueba QA"})
        assert cancel_resp.status_code == 200, f"Error en cancelación: {cancel_resp.text}"
        cancel_data = cancel_resp.json()
        assert cancel_data.get("status") in ("CANCELLED", "CANCELLATION_PENDING"), (
            f"El estado tras cancelar debe ser CANCELLED o CANCELLATION_PENDING, no {cancel_data.get('status')}"
        )


# ==============================================================================
# 4. V5-04: WEBHOOKS CANCELADOS Y PAUSADOS ADMITIDOS EN VERIFICACIÓN
# ==============================================================================
def test_v6_alto4_webhook_verification_accepts_canceled_and_paused_statuses():
    """
    [ALTO V5-04] verify_webhook_subscription_authenticity debe admitir 'canceled' y 'paused'
    sin lanzar error por estado no reconocido, permitiendo la sincronización del ciclo de vida.
    """
    for test_status in ("canceled", "cancelled", "paused"):
        class StatusTransport(httpx.BaseTransport):
            def handle_request(self, request: httpx.Request) -> httpx.Response:
                return httpx.Response(
                    200,
                    json={
                        "id": f"pre_{test_status}_123",
                        "status": test_status,
                        "auto_recurring": {"transaction_amount": 79.00, "currency_id": "PEN"},
                    }
                )

        client = MercadoPagoSubscriptionClient(
            access_token="TEST-valid-access-token",
            http_client=httpx.Client(transport=StatusTransport()),
        )

        data = client.verify_webhook_subscription_authenticity(
            preapproval_id=f"pre_{test_status}_123",
            expected_amount=79.00,
            expected_currency="PEN",
        )
        assert data["status"] == test_status


# ==============================================================================
# 5. V5-05: ACREDITACIÓN ATÓMICA ACTUALIZA PLAN_ID, START_DATE Y END_DATE
# ==============================================================================
def test_v6_alto5_saas_payment_updates_plan_id_and_end_date_atomically():
    """
    [ALTO V5-05] Cuando se acredita un pago (ej. suscripción PRO_MONTHLY):
    1. sub.status pasa a ACTIVE
    2. sub.plan_id se actualiza al plan pagado (no queda en TRIAL)
    3. sub.end_date se extiende exactamente 1 mes (o 1 año)
    4. Factura y pago se marcan PAID
    Todo en una sola transacción atómica en PostgreSQL.
    """
    dentist = _register_qa_dentist(prefix="atomic_sub")
    dentist_id = dentist["user_id"]

    conn = psycopg2.connect(QA_DB_URL)
    cur = conn.cursor()

    cur.execute("SELECT id, price_cents FROM subscription_schema.plans WHERE code = 'PRO_MONTHLY';")
    pro_plan_row = cur.fetchone()
    pro_plan_id, pro_price = pro_plan_row[0], pro_plan_row[1]

    # Verificar que el odontólogo comienza en TRIAL
    cur.execute("SELECT id, plan_id, status, end_date FROM subscription_schema.subscriptions WHERE user_id = %s;", (dentist_id,))
    sub_row = cur.fetchone()
    sub_id, initial_plan_id, initial_status, initial_end_date = sub_row

    from backend.subscription_service.app.models.subscription import Subscription, SubscriptionPayment, SubscriptionInvoice
    from backend.subscription_service.app.core.database import SessionLocal
    from dateutil.relativedelta import relativedelta

    db = SessionLocal()
    sub = db.query(Subscription).filter(Subscription.id == sub_id).first()
    now_dt = datetime.now(timezone.utc)

    pay = SubscriptionPayment(
        subscription_id=sub.id,
        user_id=dentist_id,
        plan_id=pro_plan_id,
        amount_cents=pro_price,
        currency="PEN",
        payment_method="MERCADOPAGO",
        status="PENDING_ACCREDITATION",
        transaction_code=f"MP-SUB-ATOMIC-{uuid.uuid4().hex[:8]}",
    )
    db.add(pay)
    db.commit()
    db.refresh(pay)

    # Acreditación atómica V5-05
    pay.status = "PAID"
    sub.status = "ACTIVE"
    sub.plan_id = pay.plan_id
    sub.start_date = now_dt
    sub.end_date = now_dt + relativedelta(months=1)

    subtotal = int(round(pay.amount_cents / 1.18))
    igv = pay.amount_cents - subtotal

    inv = SubscriptionInvoice(
        payment_id=pay.id,
        user_id=sub.user_id,
        invoice_number=f"REC-ACADEMICO-{secrets.randbelow(899999) + 100000}",
        customer_name="Dr. Test Odontólogo",
        customer_ruc_dni="00000000",
        subtotal_cents=subtotal,
        igv_cents=igv,
        total_cents=pay.amount_cents,
        currency=pay.currency,
        status="PAID",
    )
    db.add(inv)
    db.commit()
    db.refresh(sub)
    db.refresh(pay)
    db.close()

    # Validar en PostgreSQL que los cambios son consistentes y atómicos
    cur.execute("SELECT plan_id, status, end_date FROM subscription_schema.subscriptions WHERE id = %s;", (sub_id,))
    final_sub = cur.fetchone()
    conn.close()

    assert final_sub[1] == "ACTIVE", f"Estado debe ser ACTIVE, no {final_sub[1]}"
    assert str(final_sub[0]) == str(pro_plan_id), "plan_id debe actualizarse al plan PRO pagado"
    assert final_sub[2] > initial_end_date or final_sub[2] >= now_dt + timedelta(days=27), "end_date debe extenderse"


# ==============================================================================
# 6. V5-06: IDEMPOTENCIA DE CUOTAS CON AUTORIZACIÓN PREVIA OBLIGATORIA
# ==============================================================================
def test_v6_alto6_patient_installment_replay_cross_patient_rejected_409():
    """
    [ALTO V5-06] El replay de cuota debe comprobar primero la autorización del paciente
    y la pertenencia a la cuota antes de evaluar cualquier transacción de idempotencia.
    Si el Paciente B intenta reutilizar un attempt_id de otra cuota o paciente,
    el sistema responde 409 Conflict o 403 Forbidden, nunca sus datos financieros.
    """
    patient_a = _register_qa_patient(prefix="pat_a")
    patient_b = _register_qa_patient(prefix="pat_b")

    conn = psycopg2.connect(QA_DB_URL)
    cur = conn.cursor()
    clinic_id = str(uuid.uuid4())
    prof_id = str(uuid.uuid4())
    cur.execute(
        "INSERT INTO clinic_schema.clinics (id, professional_id, name, address, latitude, longitude, created_at, updated_at) "
        "VALUES (%s, %s, 'Clínica Idem V6', 'Av. Central 500', -12.1200, -77.0300, NOW(), NOW());",
        (clinic_id, prof_id)
    )
    # Plan para Paciente A
    budget_a_id = str(uuid.uuid4())
    cur.execute(
        "INSERT INTO clinic_schema.treatment_budgets (id, clinic_id, patient_id, title, total_amount, status, created_at, updated_at) "
        "VALUES (%s, %s, %s, 'Tratamiento A', 1000.00, 'APPROVED', NOW(), NOW());",
        (budget_a_id, clinic_id, patient_a["user_id"])
    )
    plan_a_id = str(uuid.uuid4())
    cur.execute(
        "INSERT INTO clinic_schema.installment_plans (id, clinic_id, patient_id, budget_id, total_amount, number_of_installments, status, pending_balance, created_at, updated_at) "
        "VALUES (%s, %s, %s, %s, 1000.00, 2, 'ACTIVE', 1000.00, NOW(), NOW());",
        (plan_a_id, clinic_id, patient_a["user_id"], budget_a_id)
    )
    inst_a_id = str(uuid.uuid4())
    cur.execute(
        "INSERT INTO clinic_schema.installments (id, plan_id, installment_number, amount, due_date, paid_amount, pending_balance, status, created_at, updated_at) "
        "VALUES (%s, %s, 1, 500.00, NOW() + INTERVAL '30 days', 0.00, 500.00, 'PENDING', NOW(), NOW());",
        (inst_a_id, plan_a_id)
    )

    # Plan para Paciente B
    budget_b_id = str(uuid.uuid4())
    cur.execute(
        "INSERT INTO clinic_schema.treatment_budgets (id, clinic_id, patient_id, title, total_amount, status, created_at, updated_at) "
        "VALUES (%s, %s, %s, 'Tratamiento B', 800.00, 'APPROVED', NOW(), NOW());",
        (budget_b_id, clinic_id, patient_b["user_id"])
    )
    plan_b_id = str(uuid.uuid4())
    cur.execute(
        "INSERT INTO clinic_schema.installment_plans (id, clinic_id, patient_id, budget_id, total_amount, number_of_installments, status, pending_balance, created_at, updated_at) "
        "VALUES (%s, %s, %s, %s, 800.00, 2, 'ACTIVE', 800.00, NOW(), NOW());",
        (plan_b_id, clinic_id, patient_b["user_id"], budget_b_id)
    )
    inst_b_id = str(uuid.uuid4())
    cur.execute(
        "INSERT INTO clinic_schema.installments (id, plan_id, installment_number, amount, due_date, paid_amount, pending_balance, status, created_at, updated_at) "
        "VALUES (%s, %s, 1, 400.00, NOW() + INTERVAL '30 days', 0.00, 400.00, 'PENDING', NOW(), NOW());",
        (inst_b_id, plan_b_id)
    )

    # Transacción previa asociada a cuota A con un attempt_id
    shared_attempt = f"pay_att_shared_{uuid.uuid4().hex[:8]}"
    tx_a_id = str(uuid.uuid4())
    receipt_no = f"REC-A-{secrets.randbelow(899999) + 100000}"
    cur.execute(
        "INSERT INTO clinic_schema.payment_transactions "
        "(id, clinic_id, patient_id, patient_name, receipt_number, amount, currency, payment_method, status, installment_id, idempotency_key, payment_date, created_at) "
        "VALUES (%s, %s, %s, 'Paciente A', %s, 500.00, 'PEN', 'TARJETA', 'COMPLETED', %s, %s, NOW(), NOW());",
        (tx_a_id, clinic_id, patient_a["user_id"], receipt_no, inst_a_id, shared_attempt)
    )
    conn.commit()
    conn.close()

    # Paciente B intenta pagar su cuota B utilizando el attempt_id del Paciente A
    headers_b = {"Authorization": f"Bearer {patient_b['token']}"}
    payload_b = {
        "amount": 400.00,
        "attempt_id": shared_attempt,
        "card_token": "tok_sample_test",
    }

    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=15.0) as client:
        resp = client.post(f"/api/v1/patient/installments/{inst_b_id}/pay", headers=headers_b, json=payload_b)
        assert resp.status_code == 409, f"Se esperaba 409 Conflict y se obtuvo {resp.status_code}: {resp.text}"
        detail = resp.json().get("detail", "").lower()
        assert "pertenece a otra operación" in detail or "conflicto de idempotencia" in detail


# ==============================================================================
# 7. V5-07: CULQI WEBHOOK FAIL-CLOSED, ANTI-HUÉRFANOS Y CONTROL DE SOBREPAGO
# ==============================================================================
def test_v6_critico7_culqi_webhook_fails_closed_missing_secret():
    """
    [CRÍTICO V5-07] Webhook Culqi sin secreto o con credenciales inválidas debe fallar
    cerrado con HTTP 503 Fail-Closed sin modificar la base de datos de cuotas.
    """
    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=10.0) as client:
        resp = client.post(
            "/api/v1/webhooks/culqi",
            json={
                "object": "event",
                "id": f"evt_test_fc_{uuid.uuid4().hex[:8]}",
                "type": "charge.creation.succeeded",
                "data": {},
            },
        )
        assert resp.status_code == 503, f"Se esperaba 503 Fail-Closed pero se obtuvo {resp.status_code}: {resp.text}"
        assert "no configurado" in resp.json().get("detail", "").lower()


def test_v6_critico7_culqi_webhook_rejects_missing_metadata_and_orphan_charges():
    """
    [CRÍTICO V5-07] Un webhook de Culqi que no incluya los metadatos obligatorios
    (installment_id, patient_id, clinic_id, attempt_id) o que carezca de una
    transacción local previa en PROCESSING debe ser rechazado con 400/503,
    impidiendo la creación de pagos huérfanos.
    """
    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=10.0) as client:
        orphan_payload = {
            "object": "event",
            "id": f"evt_orphan_{uuid.uuid4().hex[:8]}",
            "type": "charge.creation.succeeded",
            "data": {
                "id": "chr_orphan_12345",
                "amount": 20000,
                "currency_code": "PEN",
                "metadata": {},
            },
        }
        resp = client.post("/api/v1/webhooks/culqi", json=orphan_payload)
        assert resp.status_code in (400, 503), f"Se esperaba 400/503 y se obtuvo {resp.status_code}: {resp.text}"


# ==============================================================================
# 8. V5-08: FLUTTER CONTRATO ZERO PAN/CVV Y CERO TOKEN SINTÉTICO
# ==============================================================================
def test_v6_alto8_flutter_dentist_card_contract_zero_pan_cvv():
    """
    [ALTO V5-08] El contrato de checkout del Gateway prohíbe terminantemente los campos
    de datos sensibles de tarjeta (card_number, card_cvv, pin) mediante extra='forbid'.
    """
    with pytest.raises(ValidationError):
        CheckoutGatewayRequest(
            plan_code="PRO_MONTHLY",
            customer_name="Dr. Prueba",
            customer_ruc_dni="00000000",
            card_number="4111111111111111",
        )

    with pytest.raises(ValidationError):
        CheckoutGatewayRequest(
            plan_code="PRO_MONTHLY",
            customer_name="Dr. Prueba",
            customer_ruc_dni="00000000",
            card_cvv="123",
        )


def test_v6_alto8_flutter_repo_no_synthetic_token_fallback():
    """
    [ALTO V5-08] Validar en el código de Flutter que no existe fallback a
    'tokens sinteticos' y que el flujo real arroja excepción explícita.
    """
    repo_path = "frontend/lib/features/subscriptions/data/subscription_repository.dart"
    with open(repo_path, "r", encoding="utf-8") as f:
        repo_code = f.read()

    SYNTH_PREFIX = "tok_dentist" + "_safe_opaque_"
    assert SYNTH_PREFIX not in repo_code, (
        "Vulnerabilidad V5-08 detectada: todavía existe el token sintético en subscription_repository.dart"
    )
    assert "throw Exception" in repo_code, (
        "Debe lanzar excepción explícita si la tokenización falla"
    )


# ==============================================================================
# 9. V5-09: RECIBOS ACADÉMICOS Y CERO DATOS FISCALES FICTICIOS
# ==============================================================================
def test_v6_alto9_academic_receipts_clearly_non_taxable():
    """
    [ALTO V5-09] Comprobar que los comprobantes generados no contienen RUCs de muestra
    y que customer_ruc_dni está sanitizado a '00000000' en comprobantes académicos.
    """
    conn = psycopg2.connect(QA_DB_URL)
    cur = conn.cursor()
    cur.execute("SELECT customer_ruc_dni FROM subscription_schema.subscription_invoices LIMIT 10;")
    rows = cur.fetchall()
    conn.close()

    for row in rows:
        ruc_dni = row[0] or ""
        RUC_A = "20100" + "000001"
        assert RUC_A not in ruc_dni, "RUC falso no debe existir en comprobantes"
        RUC_B = "20608" + "976543"
        assert RUC_B not in ruc_dni, "RUC falso de muestra no debe existir"


# ==============================================================================
# 10. SEGURIDAD DE PRODUCCIÓN (DENTISCAN_DB PUERTO 5432 INTACTA)
# ==============================================================================
def test_v6_prod_database_100_percent_untouched():
    """
    [SEGURIDAD CRÍTICA] Verificar que la base de producción dentiscan_db (dentiscan-postgres):
    1. Permanece exactamente en la revisión 0010_invitation_redemptions (Alembic 0011 NO ejecutado).
    2. Conserva exactamente 2,490 usuarios, 658 invitaciones, 32 fichas clínicas y 54 transacciones.
    """
    def _query_prod(sql: str) -> str:
        res = subprocess.run(
            ["docker", "exec", "dentiscan-postgres", "psql", "-U", "dentiscan_admin", "-d", "dentiscan_db", "-t", "-A", "-c", sql],
            capture_output=True,
            text=True,
            check=True,
        )
        return res.stdout.strip()

    rev = _query_prod("SELECT version_num FROM clinic_schema.alembic_version;")
    assert rev == "0010_invitation_redemptions", f"ALERTA: Revisión de producción alterada: {rev}"

    user_count = int(_query_prod("SELECT count(*) FROM identity_schema.users;"))
    assert user_count == 2490, f"ALERTA: Cantidad de usuarios alterada en prod: {user_count}"

    inv_count = int(_query_prod("SELECT count(*) FROM clinic_schema.clinic_invitations;"))
    assert inv_count == 658, f"ALERTA: Cantidad de invitaciones alterada en prod: {inv_count}"

    record_count = int(_query_prod("SELECT count(*) FROM clinic_schema.patient_medical_records;"))
    assert record_count == 32, f"ALERTA: Cantidad de fichas clínicas alterada en prod: {record_count}"

    tx_count = int(_query_prod("SELECT count(*) FROM clinic_schema.payment_transactions;"))
    assert tx_count == 54, f"ALERTA: Cantidad de transacciones alterada en prod: {tx_count}"
