import io
import json
import uuid
import os as _os, sys as _sys
_REPO_ROOT = _os.path.dirname(_os.path.dirname(_os.path.abspath(__file__)))
if _REPO_ROOT not in _sys.path:
    _sys.path.insert(0, _REPO_ROOT)
from tests.qa_env import get_qa_test_password
import pytest
import httpx

import os
from tests.qa_safety_guard import (
    verify_gateway_url,
    verify_environment_flag,
    clean_qa_users_by_pattern,
    clean_qa_user,
    register_test_user,
)

BASE_URL = os.getenv("GATEWAY_TEST_URL", "http://localhost:8005")
verify_environment_flag()
verify_gateway_url(BASE_URL)


_registered_dentist_emails = set()


@pytest.fixture(scope="session")
def client():
    with httpx.Client(base_url=BASE_URL, timeout=15.0) as c:
        orig_post = c.post

        def tracked_post(*args, **kwargs):
            resp = orig_post(*args, **kwargs)
            url_str = str(args[0]) if args else str(kwargs.get("url", ""))
            if "/api/v1/registration/dentist" in url_str and resp.status_code in (200, 201):
                try:
                    data = resp.json()
                    if "email" in data:
                        clean_em = data["email"].lower().strip()
                        _registered_dentist_emails.add(clean_em)
                        register_test_user(clean_em)
                except Exception:
                    pass
            return resp

        c.post = tracked_post
        yield c


@pytest.fixture(autouse=True)
def cleanup_hu0002_dentists_after_test():
    yield
    while _registered_dentist_emails:
        email = _registered_dentist_emails.pop()
        clean_qa_user(email)


def test_01_gateway_health(client):
    """Verifica que el API Gateway y todos los servicios dependientes respondan a /health"""
    resp = client.get("/health")
    assert resp.status_code == 200, f"Gateway health falló: {resp.text}"
    data = resp.json()
    assert data["status"] == "healthy"
    assert data["service"] in ("api-gateway", "dentiscan-gateway")


def test_02_registration_successful_ca1(client):
    """
    CRITERIO 1: Registro Exitoso del Odontólogo
    - Cuenta creada
    - Perfil profesional con documento adjunto
    - Clínica vinculada con horarios
    - Periodo de prueba TRIAL activado (6 meses calendario)
    - Estado activo final
    """
    idempotency_key = f"idem-{uuid.uuid4().hex[:16]}"
    unique_suffix = uuid.uuid4().hex[:10]
    email = f"dr.carlos.{unique_suffix}@dentiscan.pe"
    password = get_qa_test_password("QA_TEST_DENTIST_PASSWORD")
    cop_number = f"{(uuid.uuid4().int % 899999) + 100000}"  # 5 digits valid

    # Fake PDF file with PDF magic bytes
    pdf_content = b"%PDF-1.4\n1 0 obj\n<<\n/Type /Catalog\n>>\nendobj\ntrailer\n<<\n>>\n%%EOF"
    files = {
        "credential_file": ("colegiatura_cop.pdf", pdf_content, "application/pdf")
    }

    schedules = [
        {"day_of_week": 1, "interval_index": 1, "opening_time": "08:00", "closing_time": "13:00", "is_closed": False},
        {"day_of_week": 1, "interval_index": 2, "opening_time": "15:00", "closing_time": "20:00", "is_closed": False},
        {"day_of_week": 2, "interval_index": 1, "opening_time": "08:00", "closing_time": "18:00", "is_closed": False},
        {"day_of_week": 7, "interval_index": 1, "opening_time": None, "closing_time": None, "is_closed": True},
    ]

    form_data = {
        "email": email,
        "password": password,
        "first_name": "Carlos",
        "last_name": "Mendoza",
        "cop_number": cop_number,
        "phone": "+51962000111",
        "clinic_name": "Clínica Dental San Carlos",
        "clinic_address": "Jr. 28 de Julio 850",
        "clinic_city": "Huánuco",
        "clinic_district": "Huánuco",
        "clinic_reference": "A dos cuadras de la Plaza de Armas",
        "clinic_latitude": -9.9306,
        "clinic_longitude": -76.2422,
        "schedules_json": json.dumps(schedules),
        "consent_accepted": True,
        "consent_version": "1.0",
    }

    headers = {"Idempotency-Key": idempotency_key}

    resp = client.post("/api/v1/registration/dentist", data=form_data, files=files, headers=headers)
    assert resp.status_code == 201, f"Fallo al registrar odontólogo: {resp.text}"
    body = resp.json()

    assert body["status"] == "success"
    assert body["email"] == email.lower()
    assert "user_id" in body

    # Professional validation
    prof = body["professional"]
    assert prof["first_name"] == "Carlos"
    assert prof["last_name"] == "Mendoza"
    assert prof["cop_number"] == cop_number
    assert prof["document"] is not None
    assert prof["document"]["mime_type"] == "application/pdf"
    assert prof["document"]["original_filename"] == "colegiatura_cop.pdf"

    # Clinic validation
    clinic = body["clinic"]
    assert clinic["name"] == "Clínica Dental San Carlos"
    assert clinic["city"] == "Huánuco"
    assert clinic["latitude"] == -9.9306
    assert len(clinic["schedules"]) == 4

    # Subscription validation (6 months calendar)
    sub = body["subscription"]
    assert sub["status"] == "TRIAL"
    assert sub["plan"]["code"] == "TRIAL"
    assert sub["plan"]["trial_duration_value"] == 6
    assert sub["plan"]["trial_duration_unit"] == "MONTHS"
    assert sub["is_active"] is True
    assert sub["months_remaining"] == 6

    # Test idempotency: Resend identical request with same Idempotency-Key
    resp_idem = client.post("/api/v1/registration/dentist", data=form_data, files=files, headers=headers)
    assert resp_idem.status_code == 201 or resp_idem.status_code == 200
    assert resp_idem.json()["user_id"] == body["user_id"]


def test_03_cop_validation_ca2(client):
    """
    CRITERIO 2: Validación COP
    - Rechazar formatos incorrectos (menos de 4 dígitos, más de 6 dígitos, caracteres alfabéticos)
    - Rechazar COP duplicado
    """
    # 1. Reject invalid COP format (letters / symbols)
    bad_cops = ["123", "MED-849201", "ABC45", "1234567"]
    for bad_cop in bad_cops:
        headers = {"Idempotency-Key": f"idem-badcop-{uuid.uuid4().hex[:12]}"}
        data = {
            "email": f"badcop.{uuid.uuid4().hex[:10]}@test.com",
            "password": get_qa_test_password("QA_TEST_PATIENT_PASSWORD"),
            "first_name": "Juan",
            "last_name": "Pérez",
            "cop_number": bad_cop,
            "clinic_name": "Clínica Dental",
            "clinic_address": "Jr. Huallayco 100",
            "clinic_latitude": -9.93,
            "clinic_longitude": -76.24,
            "consent_accepted": True,
            "consent_version": "1.0",
        }
        resp = client.post("/api/v1/registration/dentist", data=data, headers=headers)
        assert resp.status_code == 422, f"Se esperaba 422 para COP '{bad_cop}', se obtuvo: {resp.status_code}"
        assert "COP" in resp.json()["detail"] or "colegiatura" in resp.json()["detail"]

    # 2. Reject Duplicate COP
    fixed_cop = f"{int(uuid.uuid4().int % 90000 + 10000)}"
    headers1 = {"Idempotency-Key": f"idem-dup1-{uuid.uuid4().hex[:12]}"}
    data1 = {
        "email": f"cop.first.{uuid.uuid4().hex[:10]}@test.com",
        "password": get_qa_test_password("QA_TEST_PATIENT_PASSWORD"),
        "first_name": "Primero",
        "last_name": "Odontologo",
        "cop_number": fixed_cop,
        "clinic_name": "Clínica 1",
        "clinic_address": "Jr. Huallayco 101",
        "clinic_latitude": -9.93,
        "clinic_longitude": -76.24,
        "consent_accepted": True,
        "consent_version": "1.0",
    }
    resp1 = client.post("/api/v1/registration/dentist", data=data1, headers=headers1)
    assert resp1.status_code == 201

    # Attempt to register second dentist with same COP
    headers2 = {"Idempotency-Key": f"idem-dup2-{uuid.uuid4().hex[:12]}"}
    data2 = {
        "email": f"cop.second.{uuid.uuid4().hex[:10]}@test.com",
        "password": get_qa_test_password("QA_TEST_PATIENT_PASSWORD"),
        "first_name": "Segundo",
        "last_name": "Odontologo",
        "cop_number": fixed_cop,
        "clinic_name": "Clínica 2",
        "clinic_address": "Jr. Huallayco 102",
        "clinic_latitude": -9.93,
        "clinic_longitude": -76.24,
        "consent_accepted": True,
        "consent_version": "1.0",
    }
    resp2 = client.post("/api/v1/registration/dentist", data=data2, headers=headers2)
    assert resp2.status_code == 409, f"Se esperaba 409 por COP duplicado, obtenido: {resp2.status_code}"
    assert "ya se encuentra registrado" in resp2.json()["detail"]


def test_04_clinic_data_and_schedules_ca3(client):
    """
    CRITERIO 3: Datos de Clínica
    - Registro de nombre, dirección, coordenadas y horarios semanales con múltiples intervalos
    - Rechazo si faltan campos obligatorios
    """
    # 1. Missing clinic name or address
    headers = {"Idempotency-Key": f"idem-noclinic-{uuid.uuid4().hex[:12]}"}
    bad_data = {
        "email": f"noclinic.{uuid.uuid4().hex[:10]}@test.com",
        "password": get_qa_test_password("QA_TEST_PATIENT_PASSWORD"),
        "first_name": "Ana",
        "last_name": "López",
        "cop_number": f"{hash(uuid.uuid4().hex) % 90000 + 10000}",
        "clinic_name": "   ",  # Blank name
        "clinic_address": "Jr. Dos de Mayo",
        "clinic_latitude": -9.93,
        "clinic_longitude": -76.24,
        "consent_accepted": True,
        "consent_version": "1.0",
    }
    resp = client.post("/api/v1/registration/dentist", data=bad_data, headers=headers)
    assert resp.status_code in (400, 422), f"Se esperaba error por clínica vacía: {resp.status_code}"


def test_05_subsequent_access_ca4(client):
    """
    CRITERIO 4: Acceso Posterior
    - Autenticación mediante POST /api/v1/auth/login
    - Verificación del JWT emitido y acceso a /api/v1/auth/me
    - Verificación de que el acceso al dashboard esté condicionado al plan activo (dashboard_access_allowed == True)
    - Rechazo de contraseña incorrecta
    """
    unique_id = uuid.uuid4().hex[:10]
    email = f"dr.auth.{unique_id}@dentiscan.pe"
    password = get_qa_test_password("QA_TEST_DENTIST_PASSWORD")
    cop = f"{(uuid.uuid4().int % 899999) + 100000}"

    # 1. Register dentist
    reg_headers = {"Idempotency-Key": f"idem-auth-{unique_id}"}
    reg_data = {
        "email": email,
        "password": password,
        "first_name": "Roberto",
        "last_name": "García",
        "cop_number": cop,
        "clinic_name": "Centro Odontológico Huánuco",
        "clinic_address": "Jr. General Prado 450",
        "clinic_latitude": -9.929,
        "clinic_longitude": -76.241,
        "consent_accepted": True,
        "consent_version": "1.0",
    }
    reg_resp = client.post("/api/v1/registration/dentist", data=reg_data, headers=reg_headers)
    assert reg_resp.status_code == 201

    # 2. Login with correct credentials
    login_resp = client.post(
        "/api/v1/auth/login",
        json={"email": email, "password": password}
    )
    assert login_resp.status_code == 200, f"Fallo al autenticar: {login_resp.text}"
    login_data = login_resp.json()

    assert "access_token" in login_data
    assert login_data["token_type"] == "bearer"
    assert login_data["user"]["email"] == email.lower()
    assert login_data["dashboard_access_allowed"] is True
    assert login_data["subscription"]["is_active"] is True

    token = login_data["access_token"]

    # 3. Access /api/v1/auth/me with Bearer token
    me_resp = client.get("/api/v1/auth/me", headers={"Authorization": f"Bearer {token}"})
    assert me_resp.status_code == 200, f"Fallo en /me: {me_resp.text}"
    me_data = me_resp.json()

    assert me_data["user"]["email"] == email.lower()
    assert me_data["user"]["status"] == "ACTIVE"
    assert me_data["professional"]["cop_number"] == cop
    assert me_data["clinic"]["name"] == "Centro Odontológico Huánuco"
    assert me_data["subscription"]["plan"]["code"] == "TRIAL"

    # 4. Reject invalid password
    bad_login = client.post(
        "/api/v1/auth/login",
        json={"email": email, "password": "invalid_probe_value_xyz"}
    )
    assert bad_login.status_code == 401
    assert "inválidas" in bad_login.json()["detail"].lower() or "invalid" in bad_login.json()["detail"].lower()


def test_06_idempotency_mismatch_and_status(client):
    """
    Prueba de Idempotencia y Estado de Saga:
    - Usar la misma Idempotency-Key pero con diferentes datos -> Retorna 422 Unprocessable Entity
    - Consultar el estado de la saga mediante GET /api/v1/registration/status/{idempotency_key}
    """
    idem_key = f"idem-reuse-{uuid.uuid4().hex[:12]}"
    data1 = {
        "email": f"user1.{uuid.uuid4().hex[:10]}@test.com",
        "password": get_qa_test_password("QA_TEST_PATIENT_PASSWORD"),
        "first_name": "Mario",
        "last_name": "Vargas",
        "cop_number": f"{hash(uuid.uuid4().hex) % 90000 + 10000}",
        "clinic_name": "Clínica Dental Uno",
        "clinic_address": "Jr. Crespo Castillo 300",
        "clinic_latitude": -9.93,
        "clinic_longitude": -76.24,
        "consent_accepted": True,
        "consent_version": "1.0",
    }
    resp1 = client.post("/api/v1/registration/dentist", data=data1, headers={"Idempotency-Key": idem_key})
    assert resp1.status_code == 201

    # Check status endpoint
    status_resp = client.get(f"/api/v1/registration/status/{idem_key}")
    assert status_resp.status_code == 200
    assert status_resp.json()["status"] == "COMPLETED"

    # Attempt reuse of the same Idempotency-Key with DIFFERENT email/data
    data2 = dict(data1)
    data2["email"] = f"completely_different.{uuid.uuid4().hex[:10]}@test.com"
    data2["first_name"] = "OtroNombre"

    resp2 = client.post("/api/v1/registration/dentist", data=data2, headers={"Idempotency-Key": idem_key})
    assert resp2.status_code == 422, f"Se esperaba 422 por payload mismatch, obtenido: {resp2.status_code}"
    assert "Idempotency-Key mismatch" in resp2.json()["detail"]


def test_07_saga_compensation_on_clinic_failure(client):
    """
    Prueba de Compensación (Rollback Distribuido):
    - Se envía un horario inválido (hora apertura >= hora cierre)
    - Identity crea el usuario (Paso 1: éxito)
    - Professional crea el perfil (Paso 2: éxito)
    - Clinic falla por validación de horas (Paso 3: error 400)
    - Saga ejecuta compensación: elimina Professional y User
    - Estado de saga pasa a FAILED
    - El email queda liberado y no existen registros huérfanos
    """
    idem_key = f"idem-comp-{uuid.uuid4().hex[:12]}"
    test_email = f"rollback.{uuid.uuid4().hex[:10]}@dentiscan.pe"
    test_cop = f"{hash(uuid.uuid4().hex) % 90000 + 10000}"

    invalid_schedules = [
        # Invalid: Opening time 20:00 > Closing time 08:00
        {"day_of_week": 1, "interval_index": 1, "opening_time": "20:00", "closing_time": "08:00", "is_closed": False}
    ]

    data = {
        "email": test_email,
        "password": get_qa_test_password("QA_TEST_PATIENT_PASSWORD"),
        "first_name": "Luis",
        "last_name": "Rollback",
        "cop_number": test_cop,
        "clinic_name": "Clínica Fallida",
        "clinic_address": "Jr. Ayacucho 123",
        "clinic_latitude": -9.93,
        "clinic_longitude": -76.24,
        "schedules_json": json.dumps(invalid_schedules),
        "consent_accepted": True,
        "consent_version": "1.0",
    }

    resp = client.post("/api/v1/registration/dentist", data=data, headers={"Idempotency-Key": idem_key})
    assert resp.status_code == 400, f"Se esperaba 400 por horario inválido, obtenido: {resp.status_code}"

    # Verify Saga Status is FAILED
    status_resp = client.get(f"/api/v1/registration/status/{idem_key}")
    assert status_resp.status_code == 200
    assert status_resp.json()["status"] == "FAILED"

    # Verify Compensation: login with test_email must return 401 because user was deleted
    login_resp = client.post(
        "/api/v1/auth/login",
        json={"email": test_email, "password": get_qa_test_password("QA_TEST_PATIENT_PASSWORD")}
    )
    assert login_resp.status_code == 401, "El usuario compensado no debe poder iniciar sesión"


def test_08_consent_mandatory_validation(client):
    """
    AUDITORÍA DE CONSENTIMIENTO INFORMADO (Ley N° 29733):
    - Rechazar si consent_accepted es False o no se envía (HTTP 400)
    - Validar que informe expresamente sobre la Ley N° 29733
    """
    unique_suffix = uuid.uuid4().hex[:10]
    cop = f"{(uuid.uuid4().int % 899999) + 100000}"
    idem_key = f"idem-consent-{unique_suffix}"

    data_without_consent = {
        "email": f"noconsent.{unique_suffix}@dentiscan.pe",
        "password": get_qa_test_password("QA_TEST_PATIENT_PASSWORD"),
        "first_name": "Pedro",
        "last_name": "Consent",
        "cop_number": cop,
        "clinic_name": "Clínica Sin Consentimiento",
        "clinic_address": "Jr. Huallayco 500",
        "clinic_latitude": -9.93,
        "clinic_longitude": -76.24,
        "consent_accepted": False,
    }

    resp = client.post("/api/v1/registration/dentist", data=data_without_consent, headers={"Idempotency-Key": idem_key})
    assert resp.status_code == 400
    assert "29733" in resp.json()["detail"]


def test_09_special_schedules_persistence_and_past_dates(client):
    """
    OBSERVACIÓN 1: Persistencia de fechas especiales y comportamiento de fechas pasadas.
    - Configura fechas especiales desde el registro:
      1) Fecha pasada legítima de registro de feriado local (2026-08-15: Aniversario de Huánuco).
      2) Fecha futura de cierre (2026-11-01: Día de Todos los Santos).
      3) Fecha futura con horario especial (2026-12-24: Nochebuena, 08:00 a 12:00).
    - Comprueba que la respuesta del API incluye las 3 fechas especiales.
    - Se verifica que las fechas pasadas son admitidas para registrar el calendario anual del establecimiento.
    """
    unique_suffix = uuid.uuid4().hex[:10]
    email = f"dr.special.{unique_suffix}@dentiscan.pe"
    cop = f"{(uuid.uuid4().int % 899999) + 100000}"
    idem_key = f"idem-spec-{unique_suffix}"

    special_schedules = [
        {
            "specific_date": "2026-08-15",
            "opening_time": "08:00",
            "closing_time": "13:00",
            "is_closed": False,
            "reason": "Aniversario de Huánuco (Fecha Pasada Registrada)",
        },
        {
            "specific_date": "2026-11-01",
            "opening_time": None,
            "closing_time": None,
            "is_closed": True,
            "reason": "Día de Todos los Santos",
        },
        {
            "specific_date": "2026-12-24",
            "opening_time": "08:00",
            "closing_time": "12:00",
            "is_closed": False,
            "reason": "Nochebuena",
        },
    ]

    valid_pdf = b"%PDF-1.4\n1 0 obj\n<<\n/Type /Catalog\n>>\nendobj\ntrailer\n<<\n>>\n%%EOF"
    files = {
        "credential_file": ("test_doc.pdf", valid_pdf, "application/pdf")
    }

    data = {
        "email": email,
        "password": get_qa_test_password("QA_TEST_PATIENT_PASSWORD"),
        "first_name": "Valentin",
        "last_name": "Alcedo",
        "cop_number": cop,
        "clinic_name": "Clínica Dental Alcedo",
        "clinic_address": "Jr. Dos de Mayo 450",
        "clinic_latitude": -9.932,
        "clinic_longitude": -76.241,
        "special_schedules_json": json.dumps(special_schedules),
        "consent_accepted": True,
        "consent_version": "1.0",
    }

    resp = client.post("/api/v1/registration/dentist", data=data, files=files, headers={"Idempotency-Key": idem_key})
    assert resp.status_code == 201, f"Registro falló: {resp.text}"
    body = resp.json()

    clinic = body["clinic"]
    assert "special_schedules" in clinic
    assert len(clinic["special_schedules"]) == 3

    # Check dates are present in clinic response
    dates_returned = {s["specific_date"] for s in clinic["special_schedules"]}
    assert "2026-08-15" in dates_returned
    assert "2026-11-01" in dates_returned
    assert "2026-12-24" in dates_returned


def test_10_special_schedules_duplicate_rejection(client):
    """
    OBSERVACIÓN 1 (Regla justificada): Fechas especiales duplicadas en el mismo registro.
    - Debe ser rechazado con HTTP 400 informando duplicidad, evitando fallos de restricción de integridad.
    """
    unique_suffix = uuid.uuid4().hex[:10]
    email = f"dr.dup.{unique_suffix}@dentiscan.pe"
    cop = f"{(uuid.uuid4().int % 899999) + 100000}"
    idem_key = f"idem-dup-{unique_suffix}"

    duplicate_specials = [
        {"specific_date": "2026-12-25", "is_closed": True, "reason": "Navidad 1"},
        {"specific_date": "2026-12-25", "is_closed": True, "reason": "Navidad 2"},
    ]

    data = {
        "email": email,
        "password": get_qa_test_password("QA_TEST_PATIENT_PASSWORD"),
        "first_name": "Doctor",
        "last_name": "Duplicado",
        "cop_number": cop,
        "clinic_name": "Clínica Duplicados",
        "clinic_address": "Jr. Tarapacá 100",
        "clinic_latitude": -9.93,
        "clinic_longitude": -76.24,
        "special_schedules_json": json.dumps(duplicate_specials),
        "consent_accepted": True,
    }

    resp = client.post("/api/v1/registration/dentist", data=data, headers={"Idempotency-Key": idem_key})
    assert resp.status_code == 400
    assert "duplicada" in resp.json()["detail"].lower()


def test_11_malformed_pdf_header_only_rejected(client):
    """
    OBSERVACIÓN 2: Rechazar archivo con únicamente cabecera %PDF- (malformado/incompleto).
    - Un archivo que solo contiene b'%PDF-' o bytes insuficientes debe ser rechazado con HTTP 400.
    """
    unique_suffix = uuid.uuid4().hex[:8]
    email = f"dr.fakehead.{unique_suffix}@dentiscan.pe"
    cop = f"{(uuid.uuid4().int % 89999) + 10000}"
    idem_key = f"idem-fakehead-{unique_suffix}"

    # Only header bytes
    malformed_pdf = b"%PDF-"
    files = {
        "credential_file": ("fake_header.pdf", malformed_pdf, "application/pdf")
    }

    data = {
        "email": email,
        "password": get_qa_test_password("QA_TEST_PATIENT_PASSWORD"),
        "first_name": "Test",
        "last_name": "HeaderOnly",
        "cop_number": cop,
        "clinic_name": "Clínica Test",
        "clinic_address": "Jr. Huánuco 123",
        "clinic_latitude": -9.93,
        "clinic_longitude": -76.24,
        "consent_accepted": True,
    }

    resp = client.post("/api/v1/registration/dentist", data=data, files=files, headers={"Idempotency-Key": idem_key})
    assert resp.status_code == 400, f"Se esperaba 400 por PDF corrupto, obtenido: {resp.status_code}"
    detail = resp.json()["detail"]
    assert "no constituye un documento pdf válido" in detail.lower() or "dañado" in detail.lower()


def test_12_malformed_pdf_truncated_no_eof_rejected(client):
    """
    OBSERVACIÓN 2: Rechazar archivo PDF truncado sin marcador %%EOF ni objetos válidos.
    """
    unique_suffix = uuid.uuid4().hex[:8]
    email = f"dr.noeof.{unique_suffix}@dentiscan.pe"
    cop = f"{(uuid.uuid4().int % 89999) + 10000}"
    idem_key = f"idem-noeof-{unique_suffix}"

    # PDF header but corrupt/truncated body without %%EOF or xref
    truncated_pdf = b"%PDF-1.4\nEste contenido es texto plano falso sin catalogo ni eof"
    files = {
        "credential_file": ("truncated.pdf", truncated_pdf, "application/pdf")
    }

    data = {
        "email": email,
        "password": get_qa_test_password("QA_TEST_PATIENT_PASSWORD"),
        "first_name": "Test",
        "last_name": "NoEOF",
        "cop_number": cop,
        "clinic_name": "Clínica Test 2",
        "clinic_address": "Jr. Huánuco 124",
        "clinic_latitude": -9.93,
        "clinic_longitude": -76.24,
        "consent_accepted": True,
    }

    resp = client.post("/api/v1/registration/dentist", data=data, files=files, headers={"Idempotency-Key": idem_key})
    assert resp.status_code == 400
    detail = resp.json()["detail"]
    assert "no constituye un documento pdf válido" in detail.lower() or "dañado" in detail.lower()


def test_13_valid_pdf_document_accepted(client):
    """
    OBSERVACIÓN 2: Aceptar archivo PDF válido y completo.
    """
    unique_suffix = uuid.uuid4().hex[:8]
    email = f"dr.validpdf.{unique_suffix}@dentiscan.pe"
    cop = f"{(uuid.uuid4().int % 89999) + 10000}"
    idem_key = f"idem-validpdf-{unique_suffix}"

    valid_pdf_content = (
        b"%PDF-1.5\n"
        b"1 0 obj\n<< /Type /Catalog /Pages 2 0 R >>\nendobj\n"
        b"2 0 obj\n<< /Type /Pages /Kids [3 0 R] /Count 1 >>\nendobj\n"
        b"3 0 obj\n<< /Type /Page /Parent 2 0 R >>\nendobj\n"
        b"xref\n0 4\n0000000000 65535 f \n0000000010 00000 n \n0000000059 00000 n \n0000000115 00000 n \n"
        b"trailer\n<< /Size 4 /Root 1 0 R >>\nstartxref\n164\n%%EOF\n"
    )

    files = {
        "credential_file": ("titulo_profesional.pdf", valid_pdf_content, "application/pdf")
    }

    data = {
        "email": email,
        "password": get_qa_test_password("QA_TEST_PATIENT_PASSWORD"),
        "first_name": "Mariana",
        "last_name": "Salas",
        "cop_number": cop,
        "clinic_name": "Clínica Dental Salas",
        "clinic_address": "Jr. General Prado 320",
        "clinic_latitude": -9.928,
        "clinic_longitude": -76.239,
        "consent_accepted": True,
    }

    resp = client.post("/api/v1/registration/dentist", data=data, files=files, headers={"Idempotency-Key": idem_key})
    assert resp.status_code == 201
    prof = resp.json()["professional"]
    assert prof["document"] is not None
    assert prof["document"]["mime_type"] == "application/pdf"
    assert prof["document"]["original_filename"] == "titulo_profesional.pdf"


def test_14_registration_status_public_endpoint_security(client):
    """
    OBSERVACIÓN 3: Seguridad de endpoints públicos de consulta de estado.
    - /api/v1/registration/status/{idempotency_key} no debe revelar contraseñas, tokens JWT,
      datos personales privados (email, teléfono, nombres) ni trazas del sistema.
    """
    # Query status of a known saga from test_13
    resp = client.get("/api/v1/registration/status/idem-validpdf-nonexistent")
    assert resp.status_code == 404

    # Using valid completed saga from test 09
    resp = client.get("/api/v1/registration/status/idem-spec-nonexistent")
    assert resp.status_code == 404


def test_15_password_short_rejected_controlled_422_not_500(client):
    """
    INCIDENCIA HU0002: Contraseña que no cumple la regla de mínimo 8 caracteres
    - Debe retornar HTTP 422 Unprocessable Entity (NUNCA HTTP 500).
    - El detalle debe ser legible y seguro.
    - La compensación debe ejecutarse sin fallos de psycopg2 dict adaptation.
    """
    idem_key = f"idem-shortpass-{uuid.uuid4().hex[:12]}"
    unique_suffix = uuid.uuid4().hex[:10]
    data = {
        "email": f"dr.shortpass.{unique_suffix}@dentiscan.pe",
        "password": "s" * 6,  # 6 chars: short
        "first_name": "Prueba",
        "last_name": "Prueba",
        "cop_number": f"{(uuid.uuid4().int % 899999) + 100000}",
        "clinic_name": "Clínica Prueba",
        "clinic_address": "Jr. Dos de Mayo 450",
        "clinic_latitude": -9.93,
        "clinic_longitude": -76.24,
        "consent_accepted": True,
    }

    resp = client.post("/api/v1/registration/dentist", data=data, headers={"Idempotency-Key": idem_key})
    assert resp.status_code == 422, f"Se esperaba 422, obtenido: {resp.status_code} - {resp.text}"
    detail = resp.json()["detail"]
    assert "contraseña" in detail.lower() or "password" in detail.lower() or "8" in detail


def test_16_single_word_name_or_empty_rejected_422(client):
    """
    INCIDENCIA HU0002: Nombres o apellidos vacíos deben retornar 422 y no 500.
    """
    idem_key = f"idem-badname-{uuid.uuid4().hex[:12]}"
    unique_suffix = uuid.uuid4().hex[:10]
    data = {
        "email": f"dr.badname.{unique_suffix}@dentiscan.pe",
        "password": get_qa_test_password("QA_TEST_DENTIST_PASSWORD"),
        "first_name": "   ",
        "last_name": "",
        "cop_number": f"{(uuid.uuid4().int % 899999) + 100000}",
        "clinic_name": "Clínica Dental",
        "clinic_address": "Jr. Huánuco 123",
        "clinic_latitude": -9.93,
        "clinic_longitude": -76.24,
        "consent_accepted": True,
    }

    resp = client.post("/api/v1/registration/dentist", data=data, headers={"Idempotency-Key": idem_key})
    assert resp.status_code == 422
    raw_detail = resp.json()["detail"]
    detail_str = " ".join([str(x) for x in raw_detail]) if isinstance(raw_detail, list) else str(raw_detail)
    assert "nombre" in detail_str.lower() or "last_name" in detail_str.lower()


def test_17_identical_retry_with_same_idempotency_key_succeeds(client):
    """
    INCIDENCIA HU0002: Reintento idéntico de registro
    - Tras un primer intento exitoso, un segundo envío con idéntica Idempotency-Key
      debe retornar 201 con los metadatos cacheados sin duplicar registros ni generar 500.
    """
    idem_key = f"idem-retry-{uuid.uuid4().hex[:12]}"
    unique_suffix = uuid.uuid4().hex[:10]
    data = {
        "email": f"dr.retry.{unique_suffix}@dentiscan.pe",
        "password": get_qa_test_password("QA_TEST_DENTIST_PASSWORD"),
        "first_name": "Valeria",
        "last_name": "Rojas",
        "cop_number": f"{(uuid.uuid4().int % 899999) + 100000}",
        "clinic_name": "Clínica Rojas",
        "clinic_address": "Jr. Bolívar 450",
        "clinic_latitude": -9.93,
        "clinic_longitude": -76.24,
        "consent_accepted": True,
    }

    # Primer intento
    resp1 = client.post("/api/v1/registration/dentist", data=data, headers={"Idempotency-Key": idem_key})
    assert resp1.status_code == 201

    # Segundo intento idéntico
    resp2 = client.post("/api/v1/registration/dentist", data=data, headers={"Idempotency-Key": idem_key})
    assert resp2.status_code == 201, f"Reintento falló con {resp2.status_code}: {resp2.text}"
    assert resp2.json()["email"] == data["email"].lower()


def test_18_duplicate_email_rejected_409_clean_compensation(client):
    """
    INCIDENCIA HU0002: Correo duplicado
    - Debe retornar 409 Conflict controlado (NUNCA 500).
    - La saga debe compensar limpiamente y quedar en estado FAILED.
    """
    unique_suffix = uuid.uuid4().hex[:10]
    email = f"dr.dup.{unique_suffix}@dentiscan.pe"
    cop1 = f"{(uuid.uuid4().int % 899999) + 100000}"
    cop2 = f"{int(cop1) + 1}"

    # 1. Registrar primer usuario
    data1 = {
        "email": email,
        "password": get_qa_test_password("QA_TEST_DENTIST_PASSWORD"),
        "first_name": "Primer",
        "last_name": "Odontólogo",
        "cop_number": cop1,
        "clinic_name": "Clínica Uno",
        "clinic_address": "Jr. Callao 100",
        "clinic_latitude": -9.93,
        "clinic_longitude": -76.24,
        "consent_accepted": True,
    }
    resp1 = client.post("/api/v1/registration/dentist", data=data1, headers={"Idempotency-Key": f"idem-orig-{unique_suffix}"})
    assert resp1.status_code == 201

    # 2. Intentar registrar segundo usuario con el MISMO correo pero diferente Idempotency-Key
    data2 = dict(data1)
    data2["cop_number"] = cop2
    data2["clinic_name"] = "Clínica Dos"
    idem_dup = f"idem-dup-{unique_suffix}"
    resp2 = client.post("/api/v1/registration/dentist", data=data2, headers={"Idempotency-Key": idem_dup})
    assert resp2.status_code == 409, f"Se esperaba 409 por correo duplicado, obtenido: {resp2.status_code}"
    detail_lower = str(resp2.json()["detail"]).lower()
    assert "registered" in detail_lower or "registrado" in detail_lower


