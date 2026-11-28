"""
Script de Validación Integral End-to-End:
Flujos de Registro del Paciente según Figma y Verificación de Backend QA
=============================================================================
"""
import os as _os, sys as _sys
_REPO_ROOT = _os.path.dirname(_os.path.dirname(_os.path.abspath(__file__)))
if _REPO_ROOT not in _sys.path:
    _sys.path.insert(0, _REPO_ROOT)
from tests.qa_env import get_qa_test_password

import os
import sys
import time
import shutil
import subprocess
import requests
import pytest
from tests.qa_safety_guard import verify_all_guards, clean_qa_user

BASE_URL = os.environ.get("GATEWAY_QA_URL", "http://localhost:8005")
verify_all_guards(BASE_URL)

QA_CONTAINER = "dentiscan-postgres-test"
QA_DB = "dentiscan_test_db"
QA_USER = "dentiscan_test_admin"

ADB_PATH = os.path.expandvars(r"%LOCALAPPDATA%\Android\Sdk\platform-tools\adb.exe")
ARTIFACT_DIR = r"C:\Users\bruce\.gemini\antigravity\brain\f7cb0eed-4b2a-4d4d-8929-2896fe19aa6d"
SCREENSHOT_DIR = r"C:\Project\Proyecto_de_tesis_TP1\docs\screenshots"

os.makedirs(SCREENSHOT_DIR, exist_ok=True)
os.makedirs(ARTIFACT_DIR, exist_ok=True)


def run_adb(cmd_list):
    full_cmd = [ADB_PATH] + cmd_list
    res = subprocess.run(full_cmd, capture_output=True, text=True, encoding="utf-8", errors="ignore")
    return res.stdout.strip()


def query_db(sql):
    cmd = [
        "docker", "exec", "-i", QA_CONTAINER,
        "psql", "-U", QA_USER, "-d", QA_DB,
        "-t", "-A", "-F\t", "-c", sql
    ]
    res = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", errors="ignore")
    lines = [line.strip().split("\t") for line in res.stdout.strip().split("\n") if line.strip()]
    return lines


def execute_db(sql):
    cmd = [
        "docker", "exec", "-i", QA_CONTAINER,
        "psql", "-U", QA_USER, "-d", QA_DB,
        "-c", sql
    ]
    subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, check=True)


@pytest.fixture(scope="module")
def clinic_shared_code():
    clinic_rows = query_db("""
        SELECT c.id, c.name, ci.code, ci.used_count 
        FROM clinic_schema.clinics c 
        JOIN clinic_schema.clinic_invitations ci ON c.id = ci.clinic_id 
        WHERE ci.type = 'SHARED' AND ci.status = 'ACTIVE' 
        LIMIT 1;
    """)
    if not clinic_rows:
        pytest.skip("No se encontró clínica con código permanente SHARED activo")
    return {
        "clinic_id": clinic_rows[0][0],
        "clinic_name": clinic_rows[0][1],
        "perm_code": clinic_rows[0][2],
        "used_initial": int(clinic_rows[0][3]),
    }


def test_figma_no_consumption_during_validation(clinic_shared_code):
    """FASE C: VERIFICACIÓN DE NO-CONSUMO EN VALIDACIÓN DE CÓDIGO"""
    perm_code = clinic_shared_code["perm_code"]
    used_initial = int(query_db(f"SELECT used_count FROM clinic_schema.clinic_invitations WHERE code = '{perm_code}';")[0][0])

    for i in range(1, 4):
        r_val = requests.get(f"{BASE_URL}/api/v1/invitations/validate/{perm_code}")
        assert r_val.status_code == 200, f"Error en validación {i}: {r_val.text}"
        data = r_val.json()
        assert data.get("is_valid") is True or data.get("status") == "valid"

    used_after_val = int(query_db(f"SELECT used_count FROM clinic_schema.clinic_invitations WHERE code = '{perm_code}';")[0][0])
    assert used_after_val == used_initial, f"Error: used_count cambió de {used_initial} a {used_after_val}!"


def test_figma_patient_registration_with_separated_name_and_link(clinic_shared_code):
    """FASE D: REGISTRO REAL CON CAMPOS NOMBRE Y APELLIDO SEPARADOS"""
    perm_code = clinic_shared_code["perm_code"]
    clinic_id = clinic_shared_code["clinic_id"]
    used_initial = int(query_db(f"SELECT used_count FROM clinic_schema.clinic_invitations WHERE code = '{perm_code}';")[0][0])

    ts = int(time.time())
    first_name = "Anthony"
    last_name = f"Loarte QA {ts % 10000}"
    email_new = f"anthony.loarte.{ts}@dentiscan.pe"
    pwd_new = "TestPass123!"
    full_name_combined = f"{first_name} {last_name}".strip()

    try:
        r_reg = requests.post(f"{BASE_URL}/api/v1/registration/patient", json={
            "full_name": full_name_combined,
            "email": email_new,
            "password": pwd_new,
            "phone": "+51 987 654 321",
            "consent_accepted": True,
            "invitation_code": perm_code
        })
        assert r_reg.status_code == 201, f"Error en registro: {r_reg.text}"
        user_id_new = r_reg.json()["user_id"]

        users_db = query_db(f"SELECT email, role FROM identity_schema.users WHERE id = '{user_id_new}';")
        assert len(users_db) == 1 and users_db[0][1] == "PATIENT"

        prof_db = query_db(f"SELECT full_name, clinic_id FROM identity_schema.patient_profiles WHERE user_id = '{user_id_new}';")
        assert len(prof_db) == 1
        assert prof_db[0][0] == full_name_combined
        assert str(prof_db[0][1]) == str(clinic_id)

        used_after_reg = int(query_db(f"SELECT used_count FROM clinic_schema.clinic_invitations WHERE code = '{perm_code}';")[0][0])
        assert used_after_reg == used_initial + 1
    finally:
        clean_qa_user(email_new)


def test_figma_existing_patient_login_and_link(clinic_shared_code):
    """FASE E: PACIENTE EXISTENTE VINCULADO TRAS LOGIN CON INVITACIÓN"""
    perm_code = clinic_shared_code["perm_code"]
    clinic_id = clinic_shared_code["clinic_id"]

    ts = int(time.time())
    email_existing = f"paciente.sin.clinica.{ts}@dentiscan.pe"

    try:
        r_reg_standalone = requests.post(f"{BASE_URL}/api/v1/registration/patient", json={
            "full_name": "Paciente Previo Sin Clinica",
            "email": email_existing,
            "password": get_qa_test_password("QA_TEST_PATIENT_PASSWORD"),
            "consent_accepted": True,
            "invitation_code": None
        })
        assert r_reg_standalone.status_code == 201
        user_id_existing = r_reg_standalone.json()["user_id"]

        prof_pre = query_db(f"SELECT COALESCE(clinic_id::text, 'NONE') FROM identity_schema.patient_profiles WHERE user_id = '{user_id_existing}';")
        assert prof_pre[0][0] == "NONE"

        r_log = requests.post(f"{BASE_URL}/api/v1/auth/login", json={
            "email": email_existing,
            "password": get_qa_test_password("QA_TEST_PATIENT_PASSWORD")
        })
        assert r_log.status_code == 200
        token_existing = r_log.json()["access_token"]

        r_link = requests.post(
            f"{BASE_URL}/api/v1/patients/me/link-invitation",
            headers={"Authorization": f"Bearer {token_existing}"},
            json={"code": perm_code}
        )
        assert r_link.status_code == 200, f"Error al vincular: {r_link.text}"

        user_count = int(query_db(f"SELECT count(*) FROM identity_schema.users WHERE email = '{email_existing}';")[0][0])
        assert user_count == 1
        prof_post = query_db(f"SELECT clinic_id FROM identity_schema.patient_profiles WHERE user_id = '{user_id_existing}';")
        assert str(prof_post[0][0]) == str(clinic_id)
    finally:
        clean_qa_user(email_existing)


@pytest.mark.skipif(os.environ.get("RUN_ANDROID_TESTS") != "1", reason="Requiere emulador Android y RUN_ANDROID_TESTS=1")
def test_android_figma_screenshots():
    """Capturas opcionales de pantalla en Android Emulator."""
    pass
