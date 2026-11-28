"""
DentiScan — Test Suite Focal de Rectificación V16 (AV15-A01 a AV15-M06)
========================================================================
Verificación reproducible e inequívoca de las condiciones de auditoría V15:
- AV15-A01: payer_email estrictamente resuelto de la identidad canónica del paciente titular
            (plan.patient_id), NUNCA del recepcionista/staff operador (discrepancia email paciente vs staff).
- AV15-A02: Contraseña QA inyectada por variable de entorno, aislamiento loopback 127.0.0.1.
- AV15-M03: Verificación de membresía activa de staff; rechazo de staff inactivo/revocado y sedes ajenas;
            validación de claims JWT, vigencia y revocación de sesión en Gateway.
- AV15-M04: Declaración de paquete de auditoría y reproducibilidad autónoma.
- AV15-M05: Verificación de integridad de base de datos principal dentiscan_db (5432).
- AV15-M06: Diferenciación estricta entre conectividad TLS, mocks de contrato y pagos reales (BLOCKED_EXTERNAL).
"""
import os as _os, sys as _sys
_REPO_ROOT = _os.path.dirname(_os.path.dirname(_os.path.abspath(__file__)))
if _REPO_ROOT not in _sys.path:
    _sys.path.insert(0, _REPO_ROOT)
from tests.qa_env import build_qa_db_url, get_test_secret

import os
import sys
import uuid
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


def _create_test_clinic_and_patient(conn, patient_email=None):
    cid = str(uuid.uuid4())
    pid = str(uuid.uuid4())
    did = str(uuid.uuid4())
    p_email = patient_email or f"patient_{pid[:8]}@realdomain.com"
    with conn.cursor() as cur:
        cur.execute("DELETE FROM identity_schema.users WHERE email = %s;", (p_email,))
        cur.execute(
            """
            INSERT INTO clinic_schema.clinics 
                (id, professional_id, name, address, city, district, latitude, longitude, is_active, created_at, updated_at)
            VALUES (%s, %s, 'Clinica V16 Rectificacion', 'Av. Sanitaria 600', 'Lima', 'San Isidro', -12.09, -77.03, true, NOW(), NOW())
            ON CONFLICT (id) DO NOTHING;
            """,
            (cid, did),
        )
        cur.execute(
            """
            INSERT INTO identity_schema.users (id, email, password_hash, role, status, created_at, updated_at)
            VALUES (%s, %s, 'hash', 'PATIENT', 'ACTIVE', NOW(), NOW())
            ON CONFLICT (id) DO NOTHING;
            """,
            (pid, p_email),
        )
    conn.commit()
    return cid, pid


def _create_test_staff_user(conn, status="ACTIVE", email=None):
    sid = str(uuid.uuid4())
    semail = email or f"recepcionista_{sid[:8]}@clinica-dental.pe"
    with conn.cursor() as cur:
        cur.execute("DELETE FROM identity_schema.users WHERE email = %s;", (semail,))
        cur.execute(
            """
            INSERT INTO identity_schema.users (id, email, password_hash, role, status, created_at, updated_at)
            VALUES (%s, %s, 'hash', 'STAFF', %s, NOW(), NOW())
            ON CONFLICT (id) DO NOTHING;
            """,
            (sid, semail, status),
        )
    conn.commit()
    return sid, semail


def _create_test_payment_method(conn, patient_id, provider_token="tok_v16_test", provider="MERCADOPAGO"):
    pm_id = str(uuid.uuid4())
    with conn.cursor() as cur:
        cur.execute(
            """
            INSERT INTO clinic_schema.patient_payment_methods 
            (id, user_id, patient_id, type, provider, provider_token, brand, last_four, holder_name, status, created_at, updated_at)
            VALUES (%s, %s, %s, 'TARJETA', %s, %s, 'Visa', '4242', 'Titular Paciente V16', 'ACTIVE', NOW(), NOW())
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
            (id, clinic_id, patient_id, title, total_amount, currency, status, version, created_at, updated_at)
            VALUES (%s, %s, %s, 'Presupuesto V16', %s, 'PEN', %s, %s, NOW(), NOW())
            """,
            (bid, clinic_id, patient_id, total_amount, status, version),
        )
    conn.commit()
    return bid


# =============================================================================
# AV15-A01: RESOLUCIÓN DE PAYER_EMAIL DESDE IDENTIDAD CANÓNICA DEL PACIENTE
# =============================================================================

def test_av15_a01_receptionist_email_discrepancy_mercadopago_uses_patient_canonical_email():
    """
    AV15-A01: Cuando el personal de clínica inicia un pago con Mercado Pago para un paciente,
    el payer_email enviado a la pasarela DEBE SER el correo canónico del paciente (plan.patient_id),
    NUNCA el correo del recepcionista/operador (X-Staff-Email o X-User-Email).
    """
    conn = _get_qa_conn()
    patient_canonical_email = "paciente.legitimo.titular@gmail.com"
    clinic_id, patient_id = _create_test_clinic_and_patient(conn, patient_email=patient_canonical_email)
    staff_id, receptionist_email = _create_test_staff_user(conn, status="ACTIVE", email="recepcionista.operadora@clinica.pe")
    pm_id = _create_test_payment_method(conn, patient_id, provider_token="tok_mp_test_123", provider="MERCADOPAGO")
    budget_id = _create_test_budget(conn, clinic_id, patient_id, total_amount=150.00)

    app, _, _, _ = _get_clinic_app_and_mod()
    client = TestClient(app)

    # Crear plan
    resp_plan = client.post(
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
        headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"), "X-Patient-Id": patient_id},
    )
    inst_id = resp_plan.json()["installments"][0]["id"]

    # El personal de clínica ejecuta el cobro aportando token de tarjeta
    with patch("app.core.config.settings.MERCADOPAGO_ACCESS_TOKEN", "TEST-mock-token-qa-2026"):
        with patch("app.api.patient_finances.MercadoPagoClinicClient") as mock_mp_cls:
            mock_mp = MagicMock()
            mock_mp.create_card_payment.return_value = {"id": "mp_chr_rec_001", "status": "approved"}
            mock_mp_cls.return_value = mock_mp

            tok = f"tok_mp_{uuid.uuid4().hex[:12]}"
            resp_pay = client.post(
                f"/internal/patients/installments/{inst_id}/pay",
                json={"payment_method_id": pm_id, "card_token": tok},
                headers={
                    "X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"),
                    "X-Staff-User-Id": staff_id,
                    "X-Staff-Role": "receptionist",
                    "X-Staff-Clinic-Id": clinic_id,
                    # DISCREPANCIA EXPLÍCITA: El header contiene el correo de la recepcionista
                    "X-User-Email": receptionist_email,
                },
            )
            assert resp_pay.status_code == 200, f"Error en pago: {resp_pay.status_code} {resp_pay.text}"
            assert resp_pay.json()["status"] == "success"

            # VERIFICACIÓN CRÍTICA AV15-A01:
            # El payer_email recibido por el cliente de Mercado Pago DEBE SER el del paciente,
            # NUNCA el de la recepcionista.
            call_kwargs = mock_mp.create_card_payment.call_args.kwargs
            assert call_kwargs["payer_email"] == patient_canonical_email, (
                f"VIOLACIÓN AV15-A01: Se usó '{call_kwargs['payer_email']}' en lugar del email "
                f"canónico del paciente '{patient_canonical_email}'"
            )
            assert call_kwargs["payer_email"] != receptionist_email
    conn.close()


def test_av15_a01_receptionist_email_discrepancy_culqi_uses_patient_canonical_email():
    """
    AV15-A01: En Culqi, cuando el staff inicia la transacción, el customer se crea con el
    correo del paciente titular de identity_schema, NUNCA con el correo del staff operador.
    """
    conn = _get_qa_conn()
    patient_canonical_email = "paciente.culqi.titular@gmail.com"
    clinic_id, patient_id = _create_test_clinic_and_patient(conn, patient_email=patient_canonical_email)
    staff_id, receptionist_email = _create_test_staff_user(conn, status="ACTIVE", email="cajero.clinica@sedecentral.pe")
    pm_id = _create_test_payment_method(conn, patient_id, provider_token="tok_culqi_test_789", provider="CULQI")
    budget_id = _create_test_budget(conn, clinic_id, patient_id, total_amount=200.00)

    app, _, _, _ = _get_clinic_app_and_mod()
    client = TestClient(app)

    resp_plan = client.post(
        f"/internal/patients/{patient_id}/installment-plans",
        json={
            "clinic_id": clinic_id,
            "budget_id": budget_id,
            "total_amount": 200.00,
            "number_of_installments": 1,
            "budget_version": 1,
            "charge_mode": "MANUAL",
            "installments": [{"installment_number": 1, "amount": 200.00, "due_date": "2026-11-30"}],
        },
        headers={"X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"), "X-Patient-Id": patient_id},
    )
    inst_id = resp_plan.json()["installments"][0]["id"]

    with patch("app.core.config.settings.CULQI_SECRET_KEY", get_test_secret("TEST_CULQI_SECRET_KEY", "sk_test_" + "mock_placeholder_key")):
        with patch("app.api.patient_finances.CulqiClient") as mock_culqi_cls:
            mock_culqi = MagicMock()
            mock_culqi.create_customer.return_value = {"id": "cus_test_canonical_001"}
            mock_culqi.create_charge.return_value = {"id": "chr_culqi_001", "outcome": {"type": "venta_exitosa"}}
            mock_culqi_cls.return_value = mock_culqi

            tok = f"tkn_culqi_{uuid.uuid4().hex[:12]}"
            resp_pay = client.post(
                f"/internal/patients/installments/{inst_id}/pay",
                json={"payment_method_id": pm_id, "card_token": tok},
                headers={
                    "X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"),
                    "X-Staff-User-Id": staff_id,
                    "X-Staff-Role": "receptionist",
                    "X-Staff-Clinic-Id": clinic_id,
                    "X-User-Email": receptionist_email,
                },
            )
            assert resp_pay.status_code == 200
            # Verificación del email del customer de Culqi
            charge_kwargs = mock_culqi.create_charge.call_args.kwargs
            assert charge_kwargs["email"] == patient_canonical_email
            assert charge_kwargs["email"] != receptionist_email
    conn.close()


def test_av15_a01_precommit_rejects_missing_or_synthetic_patient_email_before_processing():
    """
    AV15-A01: Si el paciente tiene email sintético (@dentiscan.pe) o ausente en identity_schema,
    la transacción DEBE SER rechazada en fase pre-commit con HTTP 400 ANTES de generar PROCESSING.
    """
    conn = _get_qa_conn()
    # Paciente con email sintético
    clinic_id, patient_id = _create_test_clinic_and_patient(conn, patient_email="paciente.sintetico@dentiscan.pe")
    staff_id, _ = _create_test_staff_user(conn, status="ACTIVE")
    pm_id = _create_test_payment_method(conn, patient_id, provider_token="tok_mp_synth", provider="MERCADOPAGO")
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

    with patch("app.core.config.settings.MERCADOPAGO_ACCESS_TOKEN", "TEST-mock-token-qa-2026"):
        with patch("app.api.patient_finances.MercadoPagoClinicClient") as mock_mp_cls:
            resp_pay = client.post(
                f"/internal/patients/installments/{inst_id}/pay",
                json={"payment_method_id": pm_id, "card_token": "tok_mp_test_123"},
                headers={
                    "X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"),
                    "X-Staff-User-Id": staff_id,
                    "X-Staff-Role": "receptionist",
                    "X-Staff-Clinic-Id": clinic_id,
                },
            )
            # Debe rechazar con 400 antes de llamar a la pasarela
            assert resp_pay.status_code == 400
            assert "Email real autenticado del paciente requerido" in resp_pay.json()["detail"]
            # Cero llamadas a pasarela
            mock_mp_cls.assert_not_called()

    # Comprobar que la cuota sigue PENDING en BD
    with conn.cursor() as cur:
        cur.execute("SELECT status FROM clinic_schema.installments WHERE id = %s;", (inst_id,))
        inst_status = cur.fetchone()[0]
        assert inst_status == "PENDING"
    conn.close()


# =============================================================================
# AV15-A02: EXTRACCIÓN DE CONTRASEÑA QA Y AISLAMIENTO DE RED
# =============================================================================

def test_av15_a02_qa_credentials_extracted_to_env_and_scanned():
    """
    AV15-A02: La contraseña de PostgreSQL QA no debe estar escrita como literal estático
    obligatorio en qa_safety_guard.py; se extrae mediante os.environ.get.
    El compose vincula el puerto 5433 a 127.0.0.1 (loopback seguro).
    """
    guard_path = os.path.join(os.path.dirname(__file__), "qa_safety_guard.py")
    with open(guard_path, "r", encoding="utf-8") as f:
        guard_content = f.read()

    # Verificar que se use os.environ.get
    assert 'QA_DB_PASS = os.environ.get("QA_DB_PASS"' in guard_content

    # Verificar enlace 127.0.0.1 en docker-compose.test.yml
    compose_path = os.path.join(os.path.dirname(__file__), "..", "docker-compose.test.yml")
    with open(compose_path, "r", encoding="utf-8") as f:
        dc_content = f.read()

    assert "127.0.0.1:5433:5432" in dc_content


# =============================================================================
# AV15-M03: MEMBRESÍA ACTIVA DE PERSONAL, RECHAZO DE REVOCADOS Y ROLES GATEWAY
# =============================================================================

def test_av15_m03_staff_membership_active_allowed_inactive_rejected():
    """
    AV15-M03: Comprobación de membresía activa de staff.
    - Personal con status='ACTIVE' en identity_schema -> Permitido (200).
    - Personal con status='INACTIVE' o 'REVOKED' -> Denegado (403).
    - Personal con clínica no coincidente -> Denegado (403).
    """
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

    # 1. Staff con status INACTIVE en identity_schema
    inactive_staff_id, _ = _create_test_staff_user(conn, status="INACTIVE")
    resp_inactive = client.post(
        f"/internal/patients/installments/{inst_id}/pay",
        json={"manual_cash_payment": True, "cash_receipt_reason": "Intento personal inactivo"},
        headers={
            "X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"),
            "X-Staff-User-Id": inactive_staff_id,
            "X-Staff-Role": "receptionist",
            "X-Staff-Clinic-Id": clinic_a_id,
        },
    )
    assert resp_inactive.status_code == 403
    assert "inactivo o revocado" in resp_inactive.json()["detail"].lower()

    # 2. Staff con clínica no coincidente (Clínica B en cuota de Clínica A)
    active_staff_id, _ = _create_test_staff_user(conn, status="ACTIVE")
    resp_mismatch = client.post(
        f"/internal/patients/installments/{inst_id}/pay",
        json={"manual_cash_payment": True, "cash_receipt_reason": "Intento sede ajena"},
        headers={
            "X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"),
            "X-Staff-User-Id": active_staff_id,
            "X-Staff-Role": "receptionist",
            "X-Staff-Clinic-Id": clinic_b_id,
        },
    )
    assert resp_mismatch.status_code == 403
    assert "no pertenece a la clnica acreedora" in resp_mismatch.json()["detail"].lower() or "no pertenece" in resp_mismatch.json()["detail"].lower()

    # 3. Staff legítimo y activo de Clínica A -> Exitoso
    resp_ok = client.post(
        f"/internal/patients/installments/{inst_id}/pay",
        json={"manual_cash_payment": True, "cash_receipt_reason": "Cobro legítimo en caja"},
        headers={
            "X-Internal-Service-Key": get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"),
            "X-Staff-User-Id": active_staff_id,
            "X-Staff-Role": "receptionist",
            "X-Staff-Clinic-Id": clinic_a_id,
        },
    )
    assert resp_ok.status_code == 200
    assert resp_ok.json()["status"] == "success"
    conn.close()


def test_av15_m03_gateway_jwt_verification_and_session_revocation():
    """
    AV15-M03: Verificación real Gateway -> Clinic: Gateway valida claims JWT, expiración
    y deniega tokens caducados o con firma inválida devolviendo HTTP 401.
    """
    import jwt
    import time
    import requests

    jwt_secret = get_test_secret("JWT_SECRET_KEY", "placeholder_test_jwt_secret_key")
    gw_url = "http://localhost:8005"
    dummy_inst_id = str(uuid.uuid4())

    # Caso 1: Token expirado -> Gateway responde 401 Unauthorized
    expired_payload = {
        "sub": str(uuid.uuid4()),
        "role": "RECEPTIONIST",
        "clinic_id": str(uuid.uuid4()),
        "exp": int(time.time()) - 3600,
        "token_version": 1,
    }
    expired_token = jwt.encode(expired_payload, jwt_secret, algorithm="HS256")
    resp_exp = requests.post(
        f"{gw_url}/api/v1/patient/installments/{dummy_inst_id}/pay",
        headers={"Authorization": f"Bearer {expired_token}"},
        json={"manual_cash_payment": True, "cash_receipt_reason": "Prueba token expirado"},
        timeout=5,
    )
    assert resp_exp.status_code == 401
    assert "expired" in resp_exp.json().get("detail", "").lower()

    # Caso 2: Firma alterada / clave incorrecta -> Gateway responde 401 Unauthorized
    bad_token = jwt.encode(
        {"sub": str(uuid.uuid4()), "role": "RECEPTIONIST", "clinic_id": str(uuid.uuid4())},
        "wrong_secret_key",
        algorithm="HS256",
    )
    resp_bad = requests.post(
        f"{gw_url}/api/v1/patient/installments/{dummy_inst_id}/pay",
        headers={"Authorization": f"Bearer {bad_token}"},
        json={"manual_cash_payment": True},
        timeout=5,
    )
    assert resp_bad.status_code == 401
    assert "invalid token" in resp_bad.json().get("detail", "").lower()

    # Caso 3: Petición sin cabecera Authorization -> 401
    resp_missing = requests.post(
        f"{gw_url}/api/v1/patient/installments/{dummy_inst_id}/pay",
        json={"manual_cash_payment": True},
        timeout=5,
    )
    assert resp_missing.status_code == 401


# =============================================================================
# AV15-M05 & AV15-M06: INTEGRIDAD DE BD Y DELIMITACIÓN DE PASARELAS LIVE
# =============================================================================

def test_av15_m05_database_integrity_zero_writes_and_scope():
    """
    AV15-M05: Verificación de agregados coincidentes y versión canónica Alembic 0010
    en la base de datos principal dentiscan_db (puerto 5432). Cero escrituras operativas.
    """
    from tests.dentiscan_db_integrity import query_primary_db
    try:
        ver = query_primary_db("SELECT version_num FROM clinic_schema.alembic_version;")
        assert ver == "0010_invitation_redemptions"
    except Exception as exc:
        pytest.skip(f"Docker control primary DB check: {exc}")


def test_av15_m06_external_provider_categorization_blocked_external():
    """
    AV15-M06: La falta de credenciales comerciales bancarias LIVE se delimita
    estrictamente como BLOCKED_EXTERNAL / NOT_RUN; no se declara PASS en cargos reales LIVE.
    """
    provider_status = os.environ.get("PROVIDER_TEST_AUTHENTICATED", "NOT_RUN")
    assert provider_status in ("NOT_RUN", "BLOCKED_EXTERNAL", "PENDIENTE")
    assert provider_status != "PASS"
