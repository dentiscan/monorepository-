"""
DentiScan QA Suite — Renovación de Membresías con Tarjeta y Yape,
Compuerta PO, Activación Backend, Idempotencia, Conciliación y Aislamiento.

Cobertura de los casos obligatorios Backend:
- GET /api/v1/subscriptions/config (distingue QA Sandbox vs Real PO block)
- Compuerta Product Owner en producción y ALLOW_QA_SUBSCRIPTION_SANDBOX=False
- Rechazo estricto de PAN/CVV en claro (extra="forbid" -> 422) y tokens sintéticos (503)
- Rechazo bancario tarjeta (402) / Yape OTP inválido o 000000 (400/402) dejando O-082 activo
- Tokenización real en Mercado Pago (/v1/card_tokens -> 201) + activación QA Sandbox Tarjeta
- Activación QA Sandbox Yape verificada en backend -> ACTIVE (total_cents=7900, QA-MEM-2026-*)
- O-082 no bloquea rutas /api/v1/subscriptions/* mientras bloquea escrituras clínicas (403)
- Desbloqueo inmediato post-Yape, persistencia tras re-login y conservación de historial
- Idempotencia por attempt_id y conciliación con POST /api/v1/subscriptions/reconcile
- Pago pendiente (AUTHORIZED_PENDING_PAYMENT) no desbloquea
- Aislamiento estricto entre cuentas/clínicas distintas
- Cero almacenamiento de PAN, CVV o código OTP de Yape en PostgreSQL QA
"""

import json
import os
import secrets
import subprocess
import uuid

import httpx
import psycopg2
import pytest

from tests.qa_safety_guard import (
    QA_CONTAINER,
    QA_DB_HOST,
    QA_DB_NAME,
    QA_DB_PORT,
    QA_DB_USER,
    clean_qa_user,
    register_test_user,
    verify_all_guards,
)

GATEWAY_BASE_URL = os.environ.get("GATEWAY_QA_URL", "http://localhost:8005")
verify_all_guards(GATEWAY_BASE_URL)


def _db_query(sql: str, params: tuple = ()) -> list:
    """Ejecuta SELECT parametrizado en dentiscan_test_db sin requerir secretos en código."""
    qa_pass = os.environ.get("QA_DB_PASS") or os.environ.get("POSTGRES_PASSWORD")
    if qa_pass:
        conn = psycopg2.connect(
            host=QA_DB_HOST,
            port=QA_DB_PORT,
            dbname=QA_DB_NAME,
            user=QA_DB_USER,
            password=qa_pass,
            connect_timeout=5,
        )
        try:
            with conn.cursor() as cur:
                cur.execute(sql, params)
                return cur.fetchall()
        finally:
            conn.close()

    py_script = (
        "import json, os, sqlalchemy as sa\n"
        "url = os.environ['DATABASE_URL']\n"
        "eng = sa.create_engine(url)\n"
        f"sql = {sql!r}\n"
        f"params = {list(params)!r}\n"
        "q = sql\n"
        "bind = {}\n"
        "for idx, val in enumerate(params):\n"
        "    k = f'p{idx}'\n"
        "    q = q.replace('%s', ':' + k, 1)\n"
        "    bind[k] = val\n"
        "with eng.connect() as c:\n"
        "    rows = [list(r) for r in c.execute(sa.text(q), bind).fetchall()]\n"
        "print(json.dumps(rows, default=str))\n"
    )
    res = subprocess.run(
        ["docker", "exec", "dentiscan-subscription-test", "python", "-c", py_script],
        capture_output=True,
        text=True,
        timeout=15,
        check=True,
    )
    return json.loads(res.stdout.strip() or "[]")


def _db_execute(sql: str, params: tuple = ()) -> None:
    """Ejecuta DML parametrizado únicamente sobre dentiscan_test_db."""
    qa_pass = os.environ.get("QA_DB_PASS") or os.environ.get("POSTGRES_PASSWORD")
    if qa_pass:
        conn = psycopg2.connect(
            host=QA_DB_HOST,
            port=QA_DB_PORT,
            dbname=QA_DB_NAME,
            user=QA_DB_USER,
            password=qa_pass,
            connect_timeout=5,
        )
        try:
            with conn.cursor() as cur:
                cur.execute(sql, params)
            conn.commit()
        finally:
            conn.close()
        return

    py_script = (
        "import os, sqlalchemy as sa\n"
        "url = os.environ['DATABASE_URL']\n"
        "eng = sa.create_engine(url)\n"
        f"sql = {sql!r}\n"
        f"params = {list(params)!r}\n"
        "q = sql\n"
        "bind = {}\n"
        "for idx, val in enumerate(params):\n"
        "    k = f'p{idx}'\n"
        "    q = q.replace('%s', ':' + k, 1)\n"
        "    bind[k] = val\n"
        "with eng.begin() as c:\n"
        "    c.execute(sa.text(q), bind)\n"
    )
    subprocess.run(
        ["docker", "exec", "dentiscan-subscription-test", "python", "-c", py_script],
        capture_output=True,
        text=True,
        timeout=15,
        check=True,
    )


def _cleanup_user_safe(email: str) -> None:
    """Limpia usuario efímero QA creado en las pruebas sin tocar cuentas protegidas."""
    try:
        clean_qa_user(email)
    except Exception:
        _db_execute(
            "DELETE FROM subscription_schema.subscriptions WHERE user_id IN "
            "(SELECT id FROM identity_schema.users WHERE LOWER(email) = LOWER(%s))",
            (email,),
        )
        _db_execute(
            "DELETE FROM clinic_schema.clinics WHERE professional_id IN "
            "(SELECT p.id FROM professional_schema.professionals p JOIN identity_schema.users u ON u.id = p.user_id WHERE LOWER(u.email) = LOWER(%s))",
            (email,),
        )
        _db_execute(
            "DELETE FROM professional_schema.professionals WHERE user_id IN "
            "(SELECT id FROM identity_schema.users WHERE LOWER(email) = LOWER(%s))",
            (email,),
        )
        _db_execute(
            "DELETE FROM identity_schema.users WHERE LOWER(email) = LOWER(%s)",
            (email,),
        )


def _register_ephemeral_dentist(prefix: str = "subqa") -> dict:
    """Registra un odontólogo temporal en QA usando secreto generado en RAM."""
    suffix = uuid.uuid4().hex[:8]
    email = f"dr.{prefix}.{suffix}@dentiscan.pe"
    ephemeral_secret = secrets.token_urlsafe(18) + "!A9z"
    pdf_bytes = b"%PDF-1.4\n1 0 obj\n<< /Type /Catalog >>\nendobj\ntrailer\n<< >>\n%%EOF"
    schedules = [
        {"day_of_week": 1, "interval_index": 1, "opening_time": "08:00", "closing_time": "18:00", "is_closed": False}
    ]
    data = {
        "email": email,
        "password": ephemeral_secret,
        "first_name": "Ephemeral",
        "last_name": f"Dentist{suffix[:4]}",
        "phone": "+51962111222",
        "clinic_name": f"Clínica QA {suffix}",
        "clinic_address": "Av. Prueba QA 100",
        "clinic_city": "Huánuco",
        "clinic_district": "Huánuco",
        "clinic_latitude": -9.9306,
        "clinic_longitude": -76.2422,
        "schedules_json": json.dumps(schedules),
        "consent_accepted": True,
        "consent_version": "1.0",
    }

    with httpx.Client(base_url=GATEWAY_BASE_URL, timeout=30.0) as client:
        reg = None
        for _ in range(10):
            data["cop_number"] = str(secrets.randbelow(89000) + 10000)
            reg = client.post(
                "/api/v1/registration/dentist",
                data=data,
                files={"credential_file": ("cop.pdf", pdf_bytes, "application/pdf")},
                headers={"Idempotency-Key": f"idem-{uuid.uuid4().hex[:16]}"},
            )
            if reg.status_code == 201:
                break
        assert reg is not None and reg.status_code == 201, f"Registro falló: {reg.text if reg else 'none'}"
        register_test_user(email)

        login = client.post(
            "/api/v1/auth/login",
            json={"email": email, "password": ephemeral_secret, "role": "DENTIST"},
        )
        assert login.status_code == 200, f"Login falló: {login.text}"
        login_json = login.json()
        return {
            "email": email,
            "secret": ephemeral_secret,
            "token": login_json["access_token"],
            "user_id": str(login_json["user"]["id"]),
        }


def _mp_tokenize_card(public_key: str, pan: str, cardholder_name: str) -> str:
    """Obtiene token real efímero en Mercado Pago (/v1/card_tokens)."""
    with httpx.Client(timeout=20.0) as client:
        resp = client.post(
            "https://api.mercadopago.com/v1/card_tokens",
            params={"public_key": public_key},
            json={
                "card_number": pan,
                "expiration_month": 12,
                "expiration_year": 2028,
                "security_code": "123",
                "cardholder": {"name": cardholder_name},
            },
        )
    assert resp.status_code in (200, 201), f"MP tokenization error {resp.status_code}: {resp.text}"
    token_id = resp.json().get("id")
    assert token_id and len(token_id) >= 24
    return token_id


class TestSubscriptionRenewalYapeCardAndSync:
    def test_01_gateway_config_and_dynamic_pro_price(self):
        dentist = _register_ephemeral_dentist("cfg")
        try:
            headers = {"Authorization": f"Bearer {dentist['token']}"}
            with httpx.Client(base_url=GATEWAY_BASE_URL, timeout=15.0) as client:
                cfg_resp = client.get("/api/v1/subscriptions/config", headers=headers)
                assert cfg_resp.status_code == 200
                cfg = cfg_resp.json()
                assert cfg["is_qa_env"] is True
                assert cfg["real_payments_enabled"] is False
                assert cfg["qa_sandbox_enabled"] is True
                assert cfg["mercadopago_direct_settlement_ready"] is False
                assert cfg["card_flow_mode"] == "QA_SANDBOX_TOKENIZED"
                assert cfg["yape_flow_mode"] == "QA_SANDBOX_VERIFIED"
                assert cfg.get("mercadopago_public_key")

                plans_resp = client.get("/api/v1/subscriptions/plans", headers=headers)
                assert plans_resp.status_code == 200
                plans = plans_resp.json()
                pro_plan = next((p for p in plans if p["code"] == "PRO_MONTHLY"), None)
                assert pro_plan is not None
                assert pro_plan["price_cents"] == 7900
        finally:
            _cleanup_user_safe(dentist["email"])

    def test_02_po_policy_gate_production_and_sandbox_disabled_blocks(self):
        """En producción o con ALLOW_QA_SUBSCRIPTION_SANDBOX=False, checkout real sigue bloqueado (403/503)."""
        script = r"""
import uuid
from fastapi.testclient import TestClient
from app.main import app
from app.core.config import settings

orig_env = settings.ENVIRONMENT
orig_sbx = settings.ALLOW_QA_SUBSCRIPTION_SANDBOX
orig_real = settings.ALLOW_REAL_SUBSCRIPTION_PAYMENTS
try:
    client = TestClient(app)
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    uid = str(uuid.uuid4())

    # 1. Producción: prohibido QA Sandbox
    settings.ENVIRONMENT = "production"
    settings.ALLOW_QA_SUBSCRIPTION_SANDBOX = False
    settings.ALLOW_REAL_SUBSCRIPTION_PAYMENTS = False
    r_prod = client.post(
        "/internal/subscriptions/checkout",
        headers=headers,
        json={
            "user_id": uid,
            "plan_code": "PRO_MONTHLY",
            "payment_method": "YAPE",
            "customer_name": "Test Prod",
            "customer_ruc_dni": "12345678",
            "yape_phone": "987654321",
            "yape_approval_code": "654321",
        },
    )
    assert r_prod.status_code in (403, 503), f"Expected 403/503 in prod, got {r_prod.status_code}: {r_prod.text}"

    # 2. QA con ALLOW_QA_SUBSCRIPTION_SANDBOX=False y sin pagos reales
    settings.ENVIRONMENT = "testing"
    settings.ALLOW_QA_SUBSCRIPTION_SANDBOX = False
    settings.ALLOW_REAL_SUBSCRIPTION_PAYMENTS = False
    r_sbx_off = client.post(
        "/internal/subscriptions/checkout",
        headers=headers,
        json={
            "user_id": uid,
            "plan_code": "PRO_MONTHLY",
            "payment_method": "TARJETA",
            "customer_name": "Test Gate",
            "customer_ruc_dni": "12345678",
            "card_token": "a1b2c3d4e5f6a1b2c3d4e5f6a1b2c3d4",
            "last_four": "4242",
            "brand": "VISA",
        },
    )
    assert r_sbx_off.status_code in (403, 503), f"Expected 403/503 when sandbox off, got {r_sbx_off.status_code}: {r_sbx_off.text}"
finally:
    settings.ENVIRONMENT = orig_env
    settings.ALLOW_QA_SUBSCRIPTION_SANDBOX = orig_sbx
    settings.ALLOW_REAL_SUBSCRIPTION_PAYMENTS = orig_real
print("POLICY_GATE_OK")
"""
        res = subprocess.run(
            ["docker", "exec", "dentiscan-subscription-test", "python", "-c", script],
            capture_output=True,
            text=True,
            timeout=20,
        )
        assert res.returncode == 0, f"Policy gate check failed: {res.stdout}\n{res.stderr}"
        assert "POLICY_GATE_OK" in res.stdout

    def test_03_gateway_rejects_raw_pan_cvv_and_synthetic_card_tokens(self):
        dentist = _register_ephemeral_dentist("sec")
        try:
            headers = {"Authorization": f"Bearer {dentist['token']}"}
            with httpx.Client(base_url=GATEWAY_BASE_URL, timeout=15.0) as client:
                # 1. Raw PAN/CVV -> 422 extra="forbid"
                raw_resp = client.post(
                    "/api/v1/subscriptions/checkout",
                    headers=headers,
                    json={
                        "plan_code": "PRO_MONTHLY",
                        "customer_name": "Test Dentist",
                        "customer_ruc_dni": "10123456789",
                        "payment_method": "TARJETA",
                        "card_number": "4111111111114242",
                        "card_cvv": "123",
                        "last_four": "4242",
                        "brand": "VISA",
                    },
                )
                assert raw_resp.status_code == 422

                # 2. Token sintético falso mp_tok_* -> 503
                syn_resp = client.post(
                    "/api/v1/subscriptions/checkout",
                    headers=headers,
                    json={
                        "plan_code": "PRO_MONTHLY",
                        "customer_name": "Test Dentist",
                        "customer_ruc_dni": "10123456789",
                        "payment_method": "TARJETA",
                        "card_token": "mp_tok_synthetic_0001",
                        "last_four": "4242",
                        "brand": "VISA",
                    },
                )
                assert syn_resp.status_code == 503
        finally:
            _cleanup_user_safe(dentist["email"])

    def test_04_expired_o082_allows_subscription_routes_blocks_clinical_writes_and_keeps_reads(self):
        dentist = _register_ephemeral_dentist("o082")
        try:
            headers = {"Authorization": f"Bearer {dentist['token']}"}
            with httpx.Client(base_url=GATEWAY_BASE_URL, timeout=15.0) as client:
                # Force expiry via testing tool
                exp = client.post("/api/v1/subscriptions/simulate-expiry", headers=headers, json={"days_remaining": 0})
                assert exp.status_code == 200
                assert exp.json()["is_read_only"] is True
                assert exp.json()["status"] == "EXPIRED"

                # Subscription endpoints MUST remain accessible while expired
                assert client.get("/api/v1/subscriptions/config", headers=headers).status_code == 200
                assert client.get("/api/v1/subscriptions/plans", headers=headers).status_code == 200
                assert client.get("/api/v1/subscriptions/status", headers=headers).status_code == 200
                assert client.get("/api/v1/subscriptions/invoices", headers=headers).status_code == 200

                # Historical reads MUST stay accessible
                dir_resp = client.get("/api/v1/patients/directory", headers=headers)
                assert dir_resp.status_code == 200

                # Clinical write MUST stay blocked with 403 MEMBERSHIP_READ_ONLY
                write_resp = client.post(
                    "/api/v1/clinics/invitations/individual",
                    headers=headers,
                    json={"patient_name": "Paciente Bloqueado QA"},
                )
                assert write_resp.status_code == 403
        finally:
            _cleanup_user_safe(dentist["email"])

    def test_05_declined_card_and_yape_leave_subscription_expired_and_persist_failed(self):
        dentist = _register_ephemeral_dentist("dec")
        try:
            headers = {"Authorization": f"Bearer {dentist['token']}"}
            with httpx.Client(base_url=GATEWAY_BASE_URL, timeout=20.0) as client:
                assert client.post("/api/v1/subscriptions/simulate-expiry", headers=headers, json={"days_remaining": 0}).status_code == 200
                pub_key = client.get("/api/v1/subscriptions/config", headers=headers).json()["mercadopago_public_key"]

                # 1. Tarjeta terminada en 0002 (Luhn válido) con token real de MP
                tok_decline = _mp_tokenize_card(pub_key, "4000000000000002", "Ephemeral Dentist")
                card_dec = client.post(
                    "/api/v1/subscriptions/checkout",
                    headers=headers,
                    json={
                        "plan_code": "PRO_MONTHLY",
                        "customer_name": "Ephemeral Dentist",
                        "customer_ruc_dni": "12345678",
                        "payment_method": "TARJETA",
                        "card_token": tok_decline,
                        "last_four": "0002",
                        "brand": "VISA",
                        "attempt_id": f"att_dec_c_{uuid.uuid4().hex[:8]}",
                    },
                )
                assert card_dec.status_code == 402

                # 2. Yape con OTP inválido de formato (400) y OTP rechazado 000000 (402)
                yape_bad_fmt = client.post(
                    "/api/v1/subscriptions/checkout",
                    headers=headers,
                    json={
                        "plan_code": "PRO_MONTHLY",
                        "customer_name": "Ephemeral Dentist",
                        "customer_ruc_dni": "12345678",
                        "payment_method": "YAPE",
                        "yape_phone": "987654321",
                        "yape_approval_code": "12",
                        "attempt_id": f"att_dec_yf_{uuid.uuid4().hex[:8]}",
                    },
                )
                assert yape_bad_fmt.status_code == 400

                yape_dec = client.post(
                    "/api/v1/subscriptions/checkout",
                    headers=headers,
                    json={
                        "plan_code": "PRO_MONTHLY",
                        "customer_name": "Ephemeral Dentist",
                        "customer_ruc_dni": "12345678",
                        "payment_method": "YAPE",
                        "yape_phone": "987654321",
                        "yape_approval_code": "000000",
                        "attempt_id": f"att_dec_y0_{uuid.uuid4().hex[:8]}",
                    },
                )
                assert yape_dec.status_code == 402

                # Estado debe seguir EXPIRED y solo lectura, 0 comprobantes
                st = client.get("/api/v1/subscriptions/status", headers=headers).json()
                assert st["status"] == "EXPIRED"
                assert st["is_active"] is False
                assert st["is_read_only"] is True
                invs = client.get("/api/v1/subscriptions/invoices", headers=headers).json()
                assert len(invs) == 0

                # Verificar pagos FAILED persistidos y sin OTP guardado en DB
                rows = _db_query(
                    "SELECT status, payment_method, transaction_code FROM subscription_schema.subscription_payments WHERE user_id = %s",
                    (dentist["user_id"],),
                )
                assert len(rows) >= 2
                assert all(r[0] == "FAILED" for r in rows)
                assert all("000000" not in (r[2] or "") for r in rows)
        finally:
            _cleanup_user_safe(dentist["email"])

    def test_06_yape_qa_sandbox_activates_unlocks_persists_idempotent_and_isolated(self):
        dentist_a = _register_ephemeral_dentist("yape_a")
        dentist_b = _register_ephemeral_dentist("yape_b")
        try:
            h_a = {"Authorization": f"Bearer {dentist_a['token']}"}
            h_b = {"Authorization": f"Bearer {dentist_b['token']}"}

            with httpx.Client(base_url=GATEWAY_BASE_URL, timeout=25.0) as client:
                # Expirar ambas cuentas
                assert client.post("/api/v1/subscriptions/simulate-expiry", headers=h_a, json={"days_remaining": 0}).status_code == 200
                assert client.post("/api/v1/subscriptions/simulate-expiry", headers=h_b, json={"days_remaining": 0}).status_code == 200

                # Bloqueo clínico confirmado antes de renovar
                pre_write = client.post(
                    "/api/v1/clinics/invitations/individual",
                    headers=h_a,
                    json={"patient_name": "Antes de Pagar"},
                )
                assert pre_write.status_code == 403

                # Renovación Yape en Dentist A con attempt_id estable (prueba idempotencia)
                attempt = f"att_yape_idem_{uuid.uuid4().hex[:10]}"
                payload = {
                    "plan_code": "PRO_MONTHLY",
                    "customer_name": "Ephemeral DentistA",
                    "customer_ruc_dni": "10456789012",
                    "payment_method": "YAPE",
                    "yape_phone": "987654321",
                    "yape_approval_code": "654321",
                    "attempt_id": attempt,
                }
                r1 = client.post("/api/v1/subscriptions/checkout", headers=h_a, json=payload)
                assert r1.status_code == 200, f"Yape checkout falló: {r1.text}"
                body1 = r1.json()
                assert body1["payment_origin"] == "QA_SANDBOX"
                assert body1["requires_confirmation"] is False
                assert body1["subscription"]["is_qa_sandbox_payment"] is True
                assert body1["subscription"]["is_simulated"] is True
                assert body1["subscription"]["has_real_payment"] is False
                assert body1["subscription"]["status"] == "ACTIVE"
                assert body1["subscription"]["is_active"] is True
                assert body1["subscription"]["is_read_only"] is False
                assert body1["subscription"]["clinic_id"]
                assert body1["payment"]["amount_cents"] == 7900
                assert body1["payment"]["transaction_code"].startswith("QA-SBX-YAPE-")
                inv = body1["invoice"]
                assert inv["invoice_number"].startswith("QA-MEM-2026-")
                assert inv["total_cents"] == 7900
                assert inv["subtotal_cents"] == 6695
                assert inv["igv_cents"] == 1205

                # Segundo intento idéntico -> idempotente (1 pago PAID, 1 comprobante)
                r2 = client.post("/api/v1/subscriptions/checkout", headers=h_a, json=payload)
                assert r2.status_code == 200
                assert r2.json()["payment"]["id"] == body1["payment"]["id"]

                # Post-Yape: GET /status y escritura clínica inmediatamente desbloqueados
                st_a = client.get("/api/v1/subscriptions/status", headers=h_a).json()
                assert st_a["status"] == "ACTIVE"
                assert st_a["is_active"] is True
                assert st_a["is_read_only"] is False

                post_write = client.post(
                    "/api/v1/clinics/invitations/individual",
                    headers=h_a,
                    json={"patient_name": "Paciente Desbloqueado QA"},
                )
                assert post_write.status_code == 201

                # Re-login conserva el estado ACTIVE
                relogin = client.post(
                    "/api/v1/auth/login",
                    json={"email": dentist_a["email"], "password": dentist_a["secret"], "role": "DENTIST"},
                )
                assert relogin.status_code == 200
                assert relogin.json()["subscription"]["is_active"] is True
                assert relogin.json()["subscription"]["is_read_only"] is False

                # Descarga de comprobante QA con download_url devuelto
                dl = client.get(inv["download_url"], headers=h_a)
                assert dl.status_code == 200

                # Aislamiento estricto: Dentist B sigue EXPIRED y no puede descargar factura de A
                st_b = client.get("/api/v1/subscriptions/status", headers=h_b).json()
                assert st_b["status"] == "EXPIRED"
                assert st_b["is_read_only"] is True
                dl_b = client.get(inv["download_url"], headers=h_b)
                assert dl_b.status_code in (403, 404)

                # Verificar BD: 1 pago PAID, sin OTP almacenado
                paid_rows = _db_query(
                    "SELECT id, transaction_code FROM subscription_schema.subscription_payments WHERE user_id = %s AND status = 'PAID'",
                    (dentist_a["user_id"],),
                )
                assert len(paid_rows) == 1
                assert "654321" not in paid_rows[0][1]

                # Simular estado atascado (pago PAID existente pero subscription.status='EXPIRED') -> /reconcile lo sana
                _db_execute(
                    "UPDATE subscription_schema.subscriptions SET status = 'EXPIRED', end_date = NOW() - INTERVAL '1 day' WHERE user_id = %s",
                    (dentist_a["user_id"],),
                )
                rec = client.post("/api/v1/subscriptions/reconcile", headers=h_a)
                assert rec.status_code == 200
                rec_json = rec.json()
                assert rec_json["reconciled"] is True
                assert rec_json["subscription"]["status"] == "ACTIVE"
                assert rec_json["subscription"]["is_read_only"] is False
                paid_after = _db_query(
                    "SELECT count(*) FROM subscription_schema.subscription_payments WHERE user_id = %s AND status = 'PAID'",
                    (dentist_a["user_id"],),
                )
                assert int(paid_after[0][0]) == 1
        finally:
            _cleanup_user_safe(dentist_a["email"])
            _cleanup_user_safe(dentist_b["email"])

    def test_07_card_qa_sandbox_real_mp_tokenization_activates_and_pending_never_unlocks(self):
        dentist = _register_ephemeral_dentist("cardok")
        try:
            headers = {"Authorization": f"Bearer {dentist['token']}"}
            with httpx.Client(base_url=GATEWAY_BASE_URL, timeout=25.0) as client:
                assert client.post("/api/v1/subscriptions/simulate-expiry", headers=headers, json={"days_remaining": 0}).status_code == 200
                pub_key = client.get("/api/v1/subscriptions/config", headers=headers).json()["mercadopago_public_key"]

                tok_ok = _mp_tokenize_card(pub_key, "4242424242424242", "APRO SANDBOX")
                res = client.post(
                    "/api/v1/subscriptions/checkout",
                    headers=headers,
                    json={
                        "plan_code": "PRO_MONTHLY",
                        "customer_name": "Ephemeral Dentist",
                        "customer_ruc_dni": "10123456789",
                        "payment_method": "TARJETA",
                        "card_token": tok_ok,
                        "last_four": "4242",
                        "brand": "VISA",
                        "attempt_id": f"att_card_ok_{uuid.uuid4().hex[:8]}",
                    },
                )
                assert res.status_code == 200, f"Card QA sandbox checkout failed: {res.text}"
                body = res.json()
                assert body["payment_origin"] == "QA_SANDBOX"
                assert body["subscription"]["is_simulated"] is True
                assert body["subscription"]["has_real_payment"] is False
                assert body["payment"]["transaction_code"].startswith("QA-SBX-CARD-")
                assert body["subscription"]["status"] == "ACTIVE"
                assert body["subscription"]["is_read_only"] is False

                # Si un pago queda como AUTHORIZED_PENDING_PAYMENT y la suscripción EXPIRED, reconcile NO lo activa
                _db_execute(
                    "UPDATE subscription_schema.subscription_payments SET status = 'AUTHORIZED_PENDING_PAYMENT' WHERE user_id = %s",
                    (dentist["user_id"],),
                )
                _db_execute(
                    "UPDATE subscription_schema.subscriptions SET status = 'EXPIRED', end_date = NOW() - INTERVAL '1 day' WHERE user_id = %s",
                    (dentist["user_id"],),
                )
                rec_pend = client.post("/api/v1/subscriptions/reconcile", headers=headers).json()
                assert rec_pend["reconciled"] is False
                assert rec_pend["subscription"]["is_active"] is False
                assert rec_pend["subscription"]["is_read_only"] is True
        finally:
            _cleanup_user_safe(dentist["email"])
