import json
import secrets
import uuid
import httpx
import pytest

GATEWAY_BASE_URL = "http://localhost:8000"


@pytest.fixture
def client():
    with httpx.Client(base_url=GATEWAY_BASE_URL, timeout=10.0) as c:
        yield c


def _create_dentist_and_login(client, name_suffix):
    unique_suffix = uuid.uuid4().hex[:6]
    email = f"dr.inv.{name_suffix}.{unique_suffix}@dentiscan.pe"
    password = "TestPassword2026!#"
    cop_number = f"{secrets.randbelow(80000) + 15000}"
    pdf_content = b"%PDF-1.4\n1 0 obj\n<<\n/Type /Catalog\n>>\nendobj\ntrailer\n<<\n>>\n%%EOF"
    files = {"credential_file": ("colegiatura_cop.pdf", pdf_content, "application/pdf")}
    schedules = [
        {"day_of_week": 1, "interval_index": 1, "opening_time": "08:00", "closing_time": "18:00", "is_closed": False}
    ]
    form_data = {
        "email": email,
        "password": password,
        "first_name": "Dentist",
        "last_name": name_suffix,
        "phone": "+51962000111",
        "clinic_name": f"Clínica {name_suffix} {unique_suffix}",
        "clinic_address": "Jr. San Martín 450",
        "clinic_city": "Huánuco",
        "clinic_district": "Huánuco",
        "clinic_latitude": -9.9306,
        "clinic_longitude": -76.2422,
        "schedules_json": json.dumps(schedules),
        "consent_accepted": True,
        "consent_version": "1.0",
    }
    resp = None
    for _ in range(10):
        form_data["cop_number"] = f"{secrets.randbelow(89000) + 10000}"
        headers = {"Idempotency-Key": f"idem-inv-{uuid.uuid4().hex[:16]}"}
        resp = client.post(
            "/api/v1/registration/dentist",
            data=form_data,
            files=files,
            headers=headers,
        )
        if resp.status_code == 201:
            break

    assert resp is not None and resp.status_code == 201, f"Dentist registration failed: {resp.text if resp else 'No response'}"

    # Login to get JWT
    login_resp = client.post("/api/v1/auth/login", json={"email": email, "password": password})
    assert login_resp.status_code == 200
    token = login_resp.json()["access_token"]
    clinic_name = f"Clínica {name_suffix} {unique_suffix}"
    return token, clinic_name


def _register_patient(client, full_name, email_prefix):
    unique = uuid.uuid4().hex[:6]
    email = f"{email_prefix}.{unique}@paciente.pe"
    resp = client.post(
        "/api/v1/registration/patient",
        json={
            "full_name": full_name,
            "email": email,
            "password": "PatientSecurePass2026!#",
            "phone": "987654321",
            "consent_accepted": True,
        },
    )
    assert resp.status_code == 201
    data = resp.json()
    return data["patient"]["id"], email


def test_hu0039_ca1_and_ca2_shared_code_modalidad_a(client):
    """HU0039 CA1 & CA2: Modalidad A - Shared Clinic Code (permanent, 20 max uses, real counter)."""
    token, clinic_name = _create_dentist_and_login(client, "SharedA")
    headers = {"Authorization": f"Bearer {token}"}

    # 1. Get Shared Invitation
    resp = client.get("/api/v1/clinics/invitations/shared", headers=headers)
    assert resp.status_code == 200, f"Expected 200, got: {resp.text}"
    data = resp.json()

    assert data["type"] == "SHARED"
    assert data["max_uses"] == 20
    assert data["used_count"] == 0
    assert data["expires_at"] is None  # Sin vencimiento temporal
    assert data["status"] == "ACTIVE"
    assert len(data["code"]) >= 8
    assert "-" in data["code"]
    qr_payload = json.loads(data["qr_payload"])
    assert qr_payload["code"] == data["code"]
    assert qr_payload["max_uses"] == 20


def test_hu0039_ca1_and_ca2_individual_code_modalidad_b(client):
    """HU0039 CA1 & CA2: Modalidad B - Individual Invitation (1 use, expires in 48h)."""
    token, _ = _create_dentist_and_login(client, "IndividualB")
    headers = {"Authorization": f"Bearer {token}"}

    # Generate individual invitation for specific patient
    resp = client.post(
        "/api/v1/clinics/invitations/individual",
        headers=headers,
        json={"patient_name": "Ana Gómez"},
    )
    assert resp.status_code == 201
    data = resp.json()

    assert data["type"] == "INDIVIDUAL"
    assert data["max_uses"] == 1
    assert data["used_count"] == 0
    assert data["patient_name"] == "Ana Gómez"
    assert data["expires_at"] is not None
    assert data["status"] == "ACTIVE"
    assert data["code"].startswith("INV-")
    qr_data = json.loads(data["qr_payload"])
    assert qr_data["type"] == "INDIVIDUAL"
    assert qr_data["patient_name"] == "Ana Gómez"


def test_hu0039_ca3_single_use_atomicity_and_redemption(client):
    """HU0039 CA3: Individual invitation cannot be reused after 1st redemption (409 Conflict)."""
    token, _ = _create_dentist_and_login(client, "SingleUse")
    headers = {"Authorization": f"Bearer {token}"}

    # Create individual invitation
    inv_resp = client.post(
        "/api/v1/clinics/invitations/individual",
        headers=headers,
        json={"patient_name": "Pedro Castillo"},
    )
    code = inv_resp.json()["code"]

    # Register patient 1
    patient_id_1, _ = _register_patient(client, "Pedro Castillo", "pedro")

    # 1. First redemption -> Success (1/1)
    redeem_1 = client.post("/api/v1/invitations/redeem", json={"code": code, "patient_id": patient_id_1})
    assert redeem_1.status_code == 200
    assert redeem_1.json()["used_count"] == 1
    assert redeem_1.json()["max_uses"] == 1

    # Register patient 2
    patient_id_2, _ = _register_patient(client, "Segundo Paciente", "segundo")

    # 2. Second redemption -> Must fail (409 Conflict)
    redeem_2 = client.post("/api/v1/invitations/redeem", json={"code": code, "patient_id": patient_id_2})
    assert redeem_2.status_code == 409
    assert "ya ha sido utilizada" in redeem_2.json()["detail"].lower()


def test_hu0026_ca1_ca2_ca4_directory_search_alphabetical_and_isolation(client):
    """HU0026 CA1, CA2 & CA4: Directory lists patients in A-Z order, search filters accurately,

    and clinics are strictly isolated.
    """
    token_a, _ = _create_dentist_and_login(client, "ClinicA")
    headers_a = {"Authorization": f"Bearer {token_a}"}

    token_b, _ = _create_dentist_and_login(client, "ClinicB")
    headers_b = {"Authorization": f"Bearer {token_b}"}

    # Get shared code for Clinic A
    shared_a = client.get("/api/v1/clinics/invitations/shared", headers=headers_a).json()["code"]

    # Link 3 patients to Clinic A in disordered order
    p_zaira, _ = _register_patient(client, "Zaira Valdivia", "zaira")
    p_carlos, _ = _register_patient(client, "Carlos Benitez", "carlos")
    p_alberto, _ = _register_patient(client, "Alberto Alva", "alberto")

    client.post("/api/v1/invitations/redeem", json={"code": shared_a, "patient_id": p_zaira})
    client.post("/api/v1/invitations/redeem", json={"code": shared_a, "patient_id": p_carlos})
    client.post("/api/v1/invitations/redeem", json={"code": shared_a, "patient_id": p_alberto})

    # CA4: Alphabetical Ordering A-Z
    dir_resp = client.get("/api/v1/patients/directory", headers=headers_a)
    assert dir_resp.status_code == 200
    patients = dir_resp.json()
    assert len(patients) >= 3
    names = [p["full_name"] for p in patients]
    # Check that Alberto appears before Carlos and Carlos before Zaira
    assert names.index("Alberto Alva") < names.index("Carlos Benitez") < names.index("Zaira Valdivia")

    # CA1: Search by name "Carlos"
    search_resp = client.get("/api/v1/patients/directory?search=Carlos", headers=headers_a)
    assert search_resp.status_code == 200
    filtered = search_resp.json()
    assert len(filtered) == 1
    assert filtered[0]["full_name"] == "Carlos Benitez"

    # CA2: Search without results returns empty list
    empty_resp = client.get("/api/v1/patients/directory?search=NombreInexistente123", headers=headers_a)
    assert empty_resp.status_code == 200
    assert empty_resp.json() == []

    # Clinic Isolation: Clinic B must NOT see Clinic A's patients
    dir_b = client.get("/api/v1/patients/directory", headers=headers_b)
    assert dir_b.status_code == 200
    names_b = [p["full_name"] for p in dir_b.json()]
    assert "Alberto Alva" not in names_b
    assert "Carlos Benitez" not in names_b
    assert "Zaira Valdivia" not in names_b
