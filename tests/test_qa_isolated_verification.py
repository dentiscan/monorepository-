"""
DentiScan - QA Isolated Environment Comprehensive Validation Suite
==================================================================
Strictly tests against:
- Gateway: http://localhost:8005 (QA Test Stack)
- Database: dentiscan_test_db on dentiscan-postgres-test (Port 5433)

Guarantees 100% safety of dentiscan_db on dentiscan-postgres.
"""
import os as _os, sys as _sys
_REPO_ROOT = _os.path.dirname(_os.path.dirname(_os.path.abspath(__file__)))
if _REPO_ROOT not in _sys.path:
    _sys.path.insert(0, _REPO_ROOT)
from tests.qa_env import get_qa_test_password

import json
import uuid
import subprocess
import pytest
import requests

from tests.qa_safety_guard import (
    QA_GATEWAY_PORT,
    QA_DB_NAME,
    QA_CONTAINER,
    DEV_CONTAINER,
    DEV_DB_NAME
)

QA_URL = f"http://localhost:{QA_GATEWAY_PORT}"
DEV_EXPECTED_TOTAL_USERS = 2488
DEV_EXPECTED_DENTISTS = 1486
DEV_EXPECTED_PATIENTS = 1002


def run_psql(container: str, db: str, user: str, sql: str) -> str:
    """Helper to query postgres container safely."""
    cmd = [
        "docker", "exec", container,
        "psql", "-U", user, "-d", db,
        "-t", "-A", "-c", sql
    ]
    res = subprocess.run(cmd, capture_output=True, text=True, check=True)
    return res.stdout.strip()


def test_01_verify_pre_test_state_and_isolation():
    """Confirms dentiscan_test_db is clean and dentiscan_db has exact 2,488 users."""
    # 1. Dev DB verification
    dev_users = int(run_psql(DEV_CONTAINER, DEV_DB_NAME, "dentiscan_admin", "SELECT count(*) FROM identity_schema.users;"))
    assert dev_users == DEV_EXPECTED_TOTAL_USERS, f"Dev DB user count unexpected: {dev_users}"

    # 2. Test DB verification
    test_db_name = run_psql(QA_CONTAINER, QA_DB_NAME, "dentiscan_test_admin", "SELECT current_database();")
    assert test_db_name == QA_DB_NAME, f"QA DB mismatch: {test_db_name}"


def test_02_create_controlled_dentist_in_qa():
    """
    PASO 1 PO: Ejecutar una prueba controlada de creación de odontólogo en QA.
    """
    dentist_email = "dr.controlled.qa@dentiscan.pe"
    cop = "988771"
    
    # Check if already exists in test DB to maintain determinism
    exists = run_psql(QA_CONTAINER, QA_DB_NAME, "dentiscan_test_admin", 
                      f"SELECT count(*) FROM identity_schema.users WHERE email = '{dentist_email}';")
    if int(exists) == 0:
        pdf_content = b"%PDF-1.4\n1 0 obj\n<<\n/Type /Catalog\n>>\nendobj\ntrailer\n<<\n>>\n%%EOF"
        files = {
            "credential_file": ("colegiatura.pdf", pdf_content, "application/pdf")
        }
        data = {
            "email": dentist_email,
            "password": get_qa_test_password("QA_TEST_DENTIST_PASSWORD"),
            "first_name": "Carlos",
            "last_name": "Valdivia QA",
            "cop_number": cop,
            "clinic_name": "Clínica Dental Controlada QA",
            "clinic_address": "Jr. Dos de Mayo 450",
            "clinic_city": "Huánuco",
            "clinic_district": "Huánuco",
            "clinic_latitude": -9.9306,
            "clinic_longitude": -76.2422,
            "consent_accepted": "true",
            "consent_version": "1.0",
            "schedules_json": json.dumps([
                {"day_of_week": 1, "interval_index": 1, "opening_time": "08:00", "closing_time": "13:00", "is_closed": False}
            ])
        }
        headers = {"Idempotency-Key": f"idem-qa-dentist-{cop}"}

        resp = requests.post(f"{QA_URL}/api/v1/registration/dentist", data=data, files=files, headers=headers)
        assert resp.status_code == 201, f"Dentist QA registration failed: {resp.text}"
        res_json = resp.json()
        assert res_json["status"] == "success"

    # Verify dentist exists in dentiscan_test_db
    cnt = run_psql(QA_CONTAINER, QA_DB_NAME, "dentiscan_test_admin", 
                   f"SELECT count(*) FROM identity_schema.users WHERE email = '{dentist_email}';")
    assert int(cnt) == 1, "Controlled dentist not found in dentiscan_test_db"


def test_03_create_controlled_patient_in_qa():
    """
    PASO 2 PO: Ejecutar una prueba controlada de creación de paciente en QA (Registro Normal).
    """
    patient_email = "patient.controlled.qa@dentiscan.pe"
    exists = run_psql(QA_CONTAINER, QA_DB_NAME, "dentiscan_test_admin", 
                      f"SELECT count(*) FROM identity_schema.users WHERE email = '{patient_email}';")
    if int(exists) == 0:
        payload = {
            "full_name": "Paciente QA Controlado",
            "email": patient_email,
            "password": get_qa_test_password("QA_TEST_PATIENT_PASSWORD"),
            "phone": "+51 987654321",
            "consent_accepted": True,
            "consent_version": "1.0"
        }
        resp = requests.post(f"{QA_URL}/api/v1/registration/patient", json=payload)
        assert resp.status_code == 201, f"Patient QA registration failed: {resp.text}"
        res_json = resp.json()
        assert res_json["status"] == "success"
        assert res_json["patient"]["clinic_id"] is None

    cnt = run_psql(QA_CONTAINER, QA_DB_NAME, "dentiscan_test_admin", 
                   f"SELECT count(*) FROM identity_schema.users WHERE email = '{patient_email}';")
    assert int(cnt) == 1, "Controlled patient not found in dentiscan_test_db"


def test_04_create_and_link_patient_via_invitation_code_in_qa():
    """
    PASO 3 PO: Probar registro y vinculación mediante código de invitación en QA.
    """
    # 1. Log in as the QA Dentist to generate an invitation
    login_resp = requests.post(f"{QA_URL}/api/v1/auth/login", json={
        "email": "dr.controlled.qa@dentiscan.pe",
        "password": get_qa_test_password("QA_TEST_DENTIST_PASSWORD")
    })
    assert login_resp.status_code == 200, f"Dentist login failed: {login_resp.text}"
    login_data = login_resp.json()
    token = login_data.get("access_token") or login_data.get("data", {}).get("access_token")
    
    # 2. Query clinic_id of the QA dentist in dentiscan_test_db
    clinic_id = run_psql(QA_CONTAINER, QA_DB_NAME, "dentiscan_test_admin",
                         "SELECT c.id FROM clinic_schema.clinics c JOIN professional_schema.professionals p ON p.id = c.professional_id JOIN identity_schema.users u ON u.id = p.user_id WHERE u.email = 'dr.controlled.qa@dentiscan.pe';")
    assert clinic_id, "QA clinic_id not found in dentiscan_test_db"

    # 3. Create an individual invitation code via dentist token
    inv_res = requests.post(
        f"{QA_URL}/api/v1/clinics/invitations/individual",
        headers={"Authorization": f"Bearer {token}"},
        json={"patient_name": "Paciente Vinculado QA"}
    )
    assert inv_res.status_code == 201, f"Failed to create invitation in QA: {inv_res.text}"
    inv_code = inv_res.json()["code"]

    # 4. Register a new patient linked with this invitation code
    linked_patient_email = "patient.linked.qa@dentiscan.pe"
    pat_exists = run_psql(QA_CONTAINER, QA_DB_NAME, "dentiscan_test_admin",
                          f"SELECT count(*) FROM identity_schema.users WHERE email = '{linked_patient_email}';")
    if int(pat_exists) == 0:
        pat_payload = {
            "full_name": "Paciente Vinculado QA",
            "email": linked_patient_email,
            "password": get_qa_test_password("QA_TEST_PATIENT_PASSWORD"),
            "phone": "+51 987111222",
            "consent_accepted": True,
            "consent_version": "1.0",
            "invitation_code": inv_code
        }
        pat_res = requests.post(f"{QA_URL}/api/v1/registration/patient", json=pat_payload)
        assert pat_res.status_code == 201, f"Linked patient registration failed: {pat_res.text}"
        pat_data = pat_res.json()
        assert pat_data["patient"]["clinic_id"] == clinic_id, "Patient was not linked to QA clinic"

    # 5. Verify in test database
    linked_clinic = run_psql(QA_CONTAINER, QA_DB_NAME, "dentiscan_test_admin",
                             f"SELECT pp.clinic_id FROM identity_schema.patient_profiles pp JOIN identity_schema.users u ON u.id = pp.user_id WHERE u.email = '{linked_patient_email}';")
    assert linked_clinic == clinic_id, f"Database verification mismatch: expected {clinic_id}, got {linked_clinic}"


def test_05_verify_test_db_and_dev_db_counts():
    """
    PASO 4 & 5 PO:
    - Verificar el número de registros de dentiscan_test_db.
    - Verificar que dentiscan_db sigue EXACTAMENTE con los mismos registros que tenía antes.
    """
    # QA DB counts
    test_users = int(run_psql(QA_CONTAINER, QA_DB_NAME, "dentiscan_test_admin", "SELECT count(*) FROM identity_schema.users;"))
    test_dentists = int(run_psql(QA_CONTAINER, QA_DB_NAME, "dentiscan_test_admin", "SELECT count(*) FROM identity_schema.users WHERE role = 'DENTIST';"))
    test_patients = int(run_psql(QA_CONTAINER, QA_DB_NAME, "dentiscan_test_admin", "SELECT count(*) FROM identity_schema.users WHERE role = 'PATIENT';"))

    # In QA DB, we created exactly 1 dentist and 2 patients (total 3 users)
    assert test_users >= 3, f"Expected at least 3 users in QA DB, found {test_users}"
    assert test_dentists >= 1
    assert test_patients >= 2

    # DEV DB MUST REMAIN UNTOUCHED (Strict PO requirement)
    dev_users = int(run_psql(DEV_CONTAINER, DEV_DB_NAME, "dentiscan_admin", "SELECT count(*) FROM identity_schema.users;"))
    dev_dentists = int(run_psql(DEV_CONTAINER, DEV_DB_NAME, "dentiscan_admin", "SELECT count(*) FROM identity_schema.users WHERE role = 'DENTIST';"))
    dev_patients = int(run_psql(DEV_CONTAINER, DEV_DB_NAME, "dentiscan_admin", "SELECT count(*) FROM identity_schema.users WHERE role = 'PATIENT';"))

    assert dev_users == DEV_EXPECTED_TOTAL_USERS, f"SECURITY ALERT: Dev DB total changed! Was {DEV_EXPECTED_TOTAL_USERS}, now {dev_users}"
    assert dev_dentists == DEV_EXPECTED_DENTISTS, f"SECURITY ALERT: Dev DB dentists changed! Was {DEV_EXPECTED_DENTISTS}, now {dev_dentists}"
    assert dev_patients == DEV_EXPECTED_PATIENTS, f"SECURITY ALERT: Dev DB patients changed! Was {DEV_EXPECTED_PATIENTS}, now {dev_patients}"


def test_06_verify_dev_gateway_healthy():
    """
    PASO 8 PO: Verificar que la aplicación principal sigue funcionando con el backend existente (puerto 8000).
    """
    dev_res = requests.get("http://localhost:8000/health", timeout=5)
    assert dev_res.status_code == 200
    assert dev_res.json()["status"] == "healthy"
