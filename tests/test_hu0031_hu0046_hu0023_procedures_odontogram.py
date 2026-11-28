import json
import os
import secrets
import uuid
import os as _os, sys as _sys
_REPO_ROOT = _os.path.dirname(_os.path.dirname(_os.path.abspath(__file__)))
if _REPO_ROOT not in _sys.path:
    _sys.path.insert(0, _REPO_ROOT)
from tests.qa_env import get_qa_test_password
import pytest
import httpx
from tests.qa_safety_guard import verify_all_guards, clean_qa_user

BASE_URL = os.environ.get("GATEWAY_QA_URL", "http://localhost:8005")
verify_all_guards(BASE_URL)


def _register_dentist(client: httpx.Client, email_prefix: str) -> tuple:
    unique_suffix = uuid.uuid4().hex[:6]
    email = f"dr.{email_prefix}.{unique_suffix}@dentiscan.pe"
    password = get_qa_test_password("QA_TEST_DENTIST_PASSWORD")
    pdf_content = b"%PDF-1.4\n1 0 obj\n<<\n/Type /Catalog\n>>\nendobj\ntrailer\n<<\n>>\n%%EOF"
    files = {"credential_file": ("colegiatura_cop.pdf", pdf_content, "application/pdf")}
    schedules = [
        {"day_of_week": 1, "interval_index": 1, "opening_time": "08:00", "closing_time": "18:00", "is_closed": False}
    ]
    form_data = {
        "email": email,
        "password": password,
        "first_name": "Dentist",
        "last_name": email_prefix.capitalize(),
        "phone": "+51962000111",
        "clinic_name": f"Clínica {email_prefix} {unique_suffix}",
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
        headers = {"Idempotency-Key": f"idem-proc-{uuid.uuid4().hex[:16]}"}
        resp = client.post(
            f"{BASE_URL}/api/v1/registration/dentist",
            data=form_data,
            files=files,
            headers=headers,
        )
        if resp.status_code == 201:
            break

    assert resp is not None and resp.status_code == 201, f"Dentist registration failed: {resp.text if resp else 'No response'}"

    login_resp = client.post(
        f"{BASE_URL}/api/v1/auth/login",
        json={"email": email, "password": password, "role": "DENTIST"},
    )
    assert login_resp.status_code == 200, f"Login failed: {login_resp.text}"
    token = login_resp.json()["access_token"]
    clinic_id = resp.json()["clinic"]["id"]
    return token, clinic_id, email


def _create_and_link_patient(client: httpx.Client, dentist_token: str, patient_name: str) -> tuple:
    headers = {"Authorization": f"Bearer {dentist_token}"}
    inv_resp = client.post(
        f"{BASE_URL}/api/v1/clinics/invitations/individual",
        headers=headers,
        json={"patient_name": patient_name},
    )
    assert inv_resp.status_code == 201, f"Failed to create invitation: {inv_resp.text}"
    code = inv_resp.json()["code"]

    patient_email = f"patient_{uuid.uuid4().hex[:6]}@mail.com"
    pat_reg_resp = client.post(
        f"{BASE_URL}/api/v1/registration/patient",
        json={
            "email": patient_email,
            "password": get_qa_test_password("QA_TEST_PATIENT_PASSWORD"),
            "full_name": patient_name,
            "phone": "+51987654321",
            "consent_accepted": True,
            "consent_version": "1.0",
        },
    )
    assert pat_reg_resp.status_code == 201, f"Patient registration failed: {pat_reg_resp.text}"
    patient_id = pat_reg_resp.json()["patient"]["id"]

    redeem_resp = client.post(
        f"{BASE_URL}/api/v1/invitations/redeem",
        json={"code": code, "patient_id": patient_id},
    )
    assert redeem_resp.status_code == 200, f"Redeem failed: {redeem_resp.text}"
    return patient_id, patient_email


def test_hu0031_procedures_catalog_crud_and_non_retroactivity():
    """HU0031: Catálogo de precios, adición, actualización, borrado y preservación de precios históricos."""
    with httpx.Client(timeout=10.0) as client:
        dentist_token, clinic_id, dentist_email = _register_dentist(client, "catdr")
        auth_header = {"Authorization": f"Bearer {dentist_token}"}
        patient_email = None
        try:
            # 1. List catalog (Auto-seed verification)
            cat_resp = client.get(f"{BASE_URL}/api/v1/procedures", headers=auth_header)
            assert cat_resp.status_code == 200
            catalog = cat_resp.json()
            assert len(catalog) >= 7, "Catalog should contain seeded default procedures"

            # Find 'Resina Simple'
            resina_item = next((p for p in catalog if p["name"] == "Resina Simple"), None)
            assert resina_item is not None
            assert resina_item["price"] == 90.0

            # Register and link patient
            p_id, patient_email = _create_and_link_patient(client, dentist_token, "Carlos Mendoza")

            # 2. Assign Resina Simple at current price (S/. 90.0) to tooth 16 (HU0023 CA3)
            assign_resp = client.post(
                f"{BASE_URL}/api/v1/patients/{p_id}/treatments",
                headers=auth_header,
                json={
                    "procedure_id": resina_item["id"],
                    "procedure_name": resina_item["name"],
                    "procedure_category": resina_item["category"],
                    "teeth": [16],
                    "tooth_surface": "O",
                    "unit_price": 90.0,
                    "clinical_notes": "Caries oclusal incipiente",
                },
            )
            assert assign_resp.status_code == 201
            assigned_treatments = assign_resp.json()
            assert len(assigned_treatments) == 1
            initial_treatment = assigned_treatments[0]
            initial_treatment_id = initial_treatment["id"]
            assert initial_treatment["price"] == 90.0

            # 3. HU0031 CA1: Dentist updates price of 'Resina Simple' to S/. 115.0
            update_resp = client.put(
                f"{BASE_URL}/api/v1/procedures/{resina_item['id']}",
                headers=auth_header,
                json={"price": 115.0},
            )
            assert update_resp.status_code == 200
            assert update_resp.json()["price"] == 115.0

            # Verify catalog now reflects new price S/. 115.0 for future plans
            cat_resp2 = client.get(f"{BASE_URL}/api/v1/procedures", headers=auth_header)
            assert cat_resp2.status_code == 200
            updated_resina = next((p for p in cat_resp2.json() if p["id"] == resina_item["id"]), None)
            assert updated_resina["price"] == 115.0

            # 4. HU0031 CA2: Non-retroactivity - verify the historical treatment price remains 90.0
            pat_treatments_resp = client.get(
                f"{BASE_URL}/api/v1/patients/{p_id}/treatments",
                headers=auth_header,
            )
            assert pat_treatments_resp.status_code == 200
            historical_item = next((t for t in pat_treatments_resp.json() if t["id"] == initial_treatment_id), None)
            assert historical_item is not None
            assert historical_item["price"] == 90.0, "Historical treatment price must NOT change when catalog price changes!"

            # 5. HU0031 CA3: Add new procedure to catalog
            new_proc_resp = client.post(
                f"{BASE_URL}/api/v1/procedures",
                headers=auth_header,
                json={
                    "name": "Incrustación Cerámica Onlay",
                    "category": "REHABILITACION",
                    "price": 380.0,
                    "estimated_duration_minutes": 60,
                    "description": "Incrustación estética en zirconio/disilicato",
                },
            )
            assert new_proc_resp.status_code == 201
            created_proc = new_proc_resp.json()
            new_proc_id = created_proc["id"]
            assert created_proc["name"] == "Incrustación Cerámica Onlay"
            assert created_proc["price"] == 380.0

            # 6. HU0031 CA4: Delete (deactivate) procedure and verify it disappears from active catalog
            del_proc_resp = client.delete(
                f"{BASE_URL}/api/v1/procedures/{new_proc_id}",
                headers=auth_header,
            )
            assert del_proc_resp.status_code == 200

            # Check active catalog
            active_cat_resp = client.get(f"{BASE_URL}/api/v1/procedures?active_only=true", headers=auth_header)
            active_ids = [p["id"] for p in active_cat_resp.json()]
            assert new_proc_id not in active_ids, "Deactivated procedure must disappear from active catalog dropdown options"
        finally:
            clean_qa_user(dentist_email)
            if patient_email:
                clean_qa_user(patient_email)


def test_hu0046_odontogram_multiple_teeth_selection_and_status():
    """HU0046: Selección múltiple en odontograma y actualización de estado dental en FDI."""
    with httpx.Client(timeout=10.0) as client:
        dentist_token, clinic_id, dentist_email = _register_dentist(client, "odonto")
        auth_header = {"Authorization": f"Bearer {dentist_token}"}
        patient_email = None
        try:
            p_id, patient_email = _create_and_link_patient(client, dentist_token, "Ana Gomez")

            # HU0046 CA2 & CA3: Associate treatment to multiple teeth [16, 26] in a single operation
            multi_resp = client.post(
                f"{BASE_URL}/api/v1/patients/{p_id}/treatments",
                headers=auth_header,
                json={
                    "procedure_name": "Sellante de Fosas y Fisuras",
                    "procedure_category": "PREVENCION",
                    "teeth": [16, 26],
                    "tooth_surface": "O",
                    "unit_price": 50.0,
                    "clinical_notes": "Sellante preventivo en molares superiores",
                },
            )
            assert multi_resp.status_code == 201
            treatments = multi_resp.json()
            assert len(treatments) == 2
            assigned_teeth = {t["tooth_number"] for t in treatments}
            assert assigned_teeth == {16, 26}

            # Verify Dental Evolution shows teeth 16 and 26 as IN_TREATMENT
            evo_resp = client.get(
                f"{BASE_URL}/api/v1/patients/{p_id}/dental-evolution",
                headers=auth_header,
            )
            assert evo_resp.status_code == 200
            evo_data = evo_resp.json()
            teeth_map = {t["tooth_number"]: t for t in evo_data["teeth"]}
            assert teeth_map[16]["status"] == "IN_TREATMENT"
            assert teeth_map[26]["status"] == "IN_TREATMENT"
        finally:
            clean_qa_user(dentist_email)
            if patient_email:
                clean_qa_user(patient_email)


def test_hu0023_treatment_management_and_timeline():
    """HU0023: Búsqueda, asociación, edición y eliminación de tratamientos con trazabilidad en timeline."""
    with httpx.Client(timeout=10.0) as client:
        dentist_token, clinic_id, dentist_email = _register_dentist(client, "mgmt")
        auth_header = {"Authorization": f"Bearer {dentist_token}"}
        patient_email = None
        try:
            p_id, patient_email = _create_and_link_patient(client, dentist_token, "Lucia Paredes")

            # 1. Search in catalog by category (HU0023 CA1)
            search_resp = client.get(
                f"{BASE_URL}/api/v1/procedures?category=ENDODONCIA",
                headers=auth_header,
            )
            assert search_resp.status_code == 200
            endo_procs = search_resp.json()
            assert len(endo_procs) >= 1
            endo_proc = endo_procs[0]

            # 2. Add treatment to tooth 21 (HU0023 CA2, CA3)
            add_resp = client.post(
                f"{BASE_URL}/api/v1/patients/{p_id}/treatments",
                headers=auth_header,
                json={
                    "procedure_id": endo_proc["id"],
                    "procedure_name": endo_proc["name"],
                    "procedure_category": endo_proc["category"],
                    "teeth": [21],
                    "tooth_surface": "P",
                    "unit_price": 250.0,
                    "clinical_notes": "Necrosis pulpar por traumatismo",
                },
            )
            assert add_resp.status_code == 201
            created_list = add_resp.json()
            treatment_id = created_list[0]["id"]

            # 3. Check Clinical Timeline contains the TREATMENT_PLAN event
            timeline_resp = client.get(
                f"{BASE_URL}/api/v1/patients/{p_id}/timeline?event_type=TREATMENT_PLAN",
                headers=auth_header,
            )
            assert timeline_resp.status_code == 200
            events = timeline_resp.json()
            assert any("Endodoncia" in e["title"] for e in events)

            # 4. HU0023 CA4: Edit treatment (e.g. adjust price or notes)
            edit_resp = client.put(
                f"{BASE_URL}/api/v1/treatments/{treatment_id}",
                headers=auth_header,
                json={"price": 240.0, "clinical_notes": "Descuento acordado de S/. 10"},
            )
            assert edit_resp.status_code == 200
            assert edit_resp.json()["price"] == 240.0
            assert edit_resp.json()["clinical_notes"] == "Descuento acordado de S/. 10"

            # 5. Delete treatment
            del_resp = client.delete(
                f"{BASE_URL}/api/v1/treatments/{treatment_id}",
                headers=auth_header,
            )
            assert del_resp.status_code == 200

            # Verify treatment is deleted from list
            list_resp = client.get(f"{BASE_URL}/api/v1/patients/{p_id}/treatments", headers=auth_header)
            assert not any(t["id"] == treatment_id for t in list_resp.json())
        finally:
            clean_qa_user(dentist_email)
            if patient_email:
                clean_qa_user(patient_email)
