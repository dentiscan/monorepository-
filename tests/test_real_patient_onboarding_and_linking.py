import os
import sys
import uuid
import time
import subprocess
import requests
import os as _os, sys as _sys
_REPO_ROOT = _os.path.dirname(_os.path.dirname(_os.path.abspath(__file__)))
if _REPO_ROOT not in _sys.path:
    _sys.path.insert(0, _REPO_ROOT)
from tests.qa_env import get_qa_test_password
import pytest
from tests.qa_safety_guard import verify_all_guards, clean_qa_user, clean_qa_users_by_pattern

BASE_URL = os.environ.get("GATEWAY_QA_URL", "http://localhost:8005")
verify_all_guards(BASE_URL)

QA_CONTAINER = "dentiscan-postgres-test"
QA_DB = "dentiscan_test_db"
QA_USER = "dentiscan_test_admin"

def query_db(sql: str):
    """Ejecuta una consulta SQL en dentiscan-postgres-test vía docker exec."""
    cmd = [
        "docker", "exec", "-i", QA_CONTAINER,
        "psql", "-U", QA_USER, "-d", QA_DB,
        "-t", "-A", "-F\t", "-c", sql
    ]
    res = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, check=True)
    out = res.stdout.strip()
    if not out:
        return []
    lines = out.splitlines()
    rows = [[col.strip() for col in line.split("\t")] for line in lines]
    return rows

def execute_db(sql: str):
    cmd = [
        "docker", "exec", "-i", QA_CONTAINER,
        "psql", "-U", QA_USER, "-d", QA_DB,
        "-c", sql
    ]
    subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, check=True)

@pytest.fixture(scope="module")
def clinic_fixture():
    sql_clinic = """
        SELECT c.id, c.name, ci.code, ci.used_count, ci.max_uses, c.professional_id
        FROM clinic_schema.clinics c
        JOIN clinic_schema.clinic_invitations ci ON c.id = ci.clinic_id
        WHERE ci.type = 'SHARED' AND ci.status = 'ACTIVE'
        ORDER BY ci.created_at ASC
        LIMIT 1;
    """
    rows = query_db(sql_clinic)
    if not rows:
        pytest.skip("No se encontró clínica con código compartido activo en QA DB")
    clinic_id, clinic_name, shared_code, initial_used_count_str, max_uses_str, prof_id = rows[0]
    yield {
        "clinic_id": clinic_id,
        "clinic_name": clinic_name,
        "shared_code": shared_code,
        "initial_used_count": int(initial_used_count_str),
        "max_uses": int(max_uses_str),
        "prof_id": prof_id
    }

def test_onboarding_and_linking_full_flows(clinic_fixture):
    """Prueba integral de los escenarios A a E y casos de seguridad en el entorno QA aislado."""
    clinic_id = clinic_fixture["clinic_id"]
    clinic_name = clinic_fixture["clinic_name"]
    shared_code = clinic_fixture["shared_code"]
    initial_used_count = int(query_db(f"SELECT used_count FROM clinic_schema.clinic_invitations WHERE code = '{shared_code}';")[0][0])

    ts = int(time.time())
    email_normal = f"qa.paciente.normal.{ts}@dentiscan.pe"
    email_perm = f"qa.paciente.perm.{ts}@dentiscan.pe"
    email_indiv = f"qa.paciente.indiv.{ts}@dentiscan.pe"
    email_qr = f"qa.paciente.qr.{ts}@dentiscan.pe"
    email_dup = f"qa.paciente.dup.{ts}@dentiscan.pe"
    test_password = get_qa_test_password("QA_TEST_PATIENT_PASSWORD")

    try:
        # =========================================================================
        # ESCENARIO A — REGISTRO NORMAL (Sin clínica inicial)
        # =========================================================================
        reg_payload = {
            "full_name": "Valeria Ramos QA Normal",
            "email": email_normal,
            "password": test_password,
            "phone": "+51987111222",
            "consent_accepted": True,
            "consent_version": "1.0"
        }
        r = requests.post(f"{BASE_URL}/api/v1/registration/patient", json=reg_payload)
        assert r.status_code == 201, f"Fallo registro normal: {r.status_code} {r.text}"
        data_normal = r.json()
        token_normal = data_normal["access_token"]
        user_id_normal = data_normal["user_id"]

        # Verificar PostgreSQL: Usuario y perfil únicos
        u_rows = query_db(f"SELECT id, email, role, status FROM identity_schema.users WHERE email = '{email_normal}';")
        assert len(u_rows) == 1
        assert u_rows[0][2] == "PATIENT"

        p_rows = query_db(f"SELECT id, user_id, full_name, COALESCE(clinic_id::text, 'NONE'), COALESCE(clinic_name, 'NONE') FROM identity_schema.patient_profiles WHERE user_id = '{user_id_normal}';")
        assert len(p_rows) == 1
        p_id, _, full_name, p_clinic_id, p_clinic_name = p_rows[0]
        assert p_clinic_id == 'NONE'
        assert p_clinic_name == 'NONE'

        # Verificar sesión autenticada (/api/v1/auth/me)
        auth_headers = {"Authorization": f"Bearer {token_normal}"}
        r_me = requests.get(f"{BASE_URL}/api/v1/auth/me", headers=auth_headers)
        assert r_me.status_code == 200

        # =========================================================================
        # ESCENARIO B — REGISTRO CON CÓDIGO PERMANENTE
        # =========================================================================
        r_val = requests.get(f"{BASE_URL}/api/v1/invitations/validate/{shared_code}")
        assert r_val.status_code == 200
        val_data = r_val.json()
        assert str(val_data["clinic_id"]) == str(clinic_id)

        reg_perm_payload = {
            "full_name": "Carlos Mendoza QA Perm",
            "email": email_perm,
            "password": test_password,
            "phone": "+51987333444",
            "invitation_code": shared_code,
            "consent_accepted": True,
            "consent_version": "1.0"
        }
        r_perm = requests.post(f"{BASE_URL}/api/v1/registration/patient", json=reg_perm_payload)
        assert r_perm.status_code == 201
        data_perm = r_perm.json()
        user_id_perm = data_perm["user_id"]

        perm_prof = query_db(f"SELECT clinic_id, clinic_name FROM identity_schema.patient_profiles WHERE user_id = '{user_id_perm}';")[0]
        assert str(perm_prof[0]) == str(clinic_id)

        new_used_count = int(query_db(f"SELECT used_count FROM clinic_schema.clinic_invitations WHERE code = '{shared_code}';")[0][0])
        assert new_used_count == initial_used_count + 1

        # =========================================================================
        # ESCENARIO C — CÓDIGO INDIVIDUAL (48h)
        # =========================================================================
        indiv_code = f"INV-QA{ts % 1000000:06d}"
        qr_payload_str = f"dentiscan://invite/{indiv_code}"
        sql_create_indiv = f"""
            INSERT INTO clinic_schema.clinic_invitations (id, clinic_id, type, code, qr_payload, max_uses, used_count, patient_name, expires_at, status)
            VALUES (gen_random_uuid(), '{clinic_id}', 'INDIVIDUAL', '{indiv_code}', '{qr_payload_str}', 1, 0, 'Lucia Fernandez QA', NOW() + INTERVAL '48 hours', 'ACTIVE');
        """
        execute_db(sql_create_indiv)

        r_val_indiv = requests.get(f"{BASE_URL}/api/v1/invitations/validate/{indiv_code}")
        assert r_val_indiv.status_code == 200

        reg_indiv_payload = {
            "full_name": "Lucia Fernandez QA Indiv",
            "email": email_indiv,
            "password": test_password,
            "phone": "+51987555666",
            "invitation_code": indiv_code,
            "consent_accepted": True,
            "consent_version": "1.0"
        }
        r_indiv = requests.post(f"{BASE_URL}/api/v1/registration/patient", json=reg_indiv_payload)
        assert r_indiv.status_code == 201

        indiv_row = query_db(f"SELECT status, used_count FROM clinic_schema.clinic_invitations WHERE code = '{indiv_code}';")[0]
        assert indiv_row[0] == "USED"
        assert int(indiv_row[1]) == 1

        # Reutilización rechazada
        r_indiv_dup = requests.post(f"{BASE_URL}/api/v1/registration/patient", json={
            "full_name": "Segundo Paciente Intento",
            "email": email_dup,
            "password": test_password,
            "invitation_code": indiv_code,
            "consent_accepted": True,
        })
        assert r_indiv_dup.status_code in (400, 409, 410)

        # =========================================================================
        # ESCENARIO D — QR REAL
        # =========================================================================
        qr_code = f"INV-QR{ts % 1000000:06d}"
        qr_payload = f"dentiscan://invite/{qr_code}"
        sql_create_qr = f"""
            INSERT INTO clinic_schema.clinic_invitations (id, clinic_id, type, code, qr_payload, max_uses, used_count, patient_name, expires_at, status)
            VALUES (gen_random_uuid(), '{clinic_id}', 'INDIVIDUAL', '{qr_code}', '{qr_payload}', 1, 0, 'Marcos QR QA', NOW() + INTERVAL '48 hours', 'ACTIVE');
        """
        execute_db(sql_create_qr)

        clean_extracted_code = qr_payload.split("/")[-1]
        assert clean_extracted_code == qr_code

        r_val_qr = requests.get(f"{BASE_URL}/api/v1/invitations/validate/{clean_extracted_code}")
        assert r_val_qr.status_code == 200

        r_qr_reg = requests.post(f"{BASE_URL}/api/v1/registration/patient", json={
            "full_name": "Marcos QR QA",
            "email": email_qr,
            "password": test_password,
            "invitation_code": clean_extracted_code,
            "consent_accepted": True,
        })
        assert r_qr_reg.status_code == 201

        # =========================================================================
        # ESCENARIO E — PACIENTE EXISTENTE (Login previo -> Vincular clínica)
        # =========================================================================
        r_login = requests.post(f"{BASE_URL}/api/v1/auth/login", json={
            "email": email_normal,
            "password": test_password
        })
        assert r_login.status_code == 200
        token_existing = r_login.json()["access_token"]
        headers_existing = {"Authorization": f"Bearer {token_existing}"}

        count_before = int(query_db(f"SELECT used_count FROM clinic_schema.clinic_invitations WHERE code = '{shared_code}';")[0][0])

        r_link = requests.post(
            f"{BASE_URL}/api/v1/patients/me/link-invitation",
            headers=headers_existing,
            json={"code": shared_code}
        )
        assert r_link.status_code == 200
        link_data = r_link.json()
        assert link_data["status"] == "success"

        updated_prof = query_db(f"SELECT clinic_id FROM identity_schema.patient_profiles WHERE user_id = '{user_id_normal}';")[0]
        assert str(updated_prof[0]) == str(clinic_id)

        # Idempotencia
        r_relink = requests.post(
            f"{BASE_URL}/api/v1/patients/me/link-invitation",
            headers=headers_existing,
            json={"code": shared_code}
        )
        assert r_relink.status_code == 200
        assert r_relink.json()["status"] == "already_linked"

        count_after = int(query_db(f"SELECT used_count FROM clinic_schema.clinic_invitations WHERE code = '{shared_code}';")[0][0])
        assert count_after == count_before + 1

        # =========================================================================
        # CASOS DE ERROR Y SEGURIDAD
        # =========================================================================
        # 1. Correo duplicado -> HTTP 409
        r_dup_check = requests.post(f"{BASE_URL}/api/v1/registration/patient", json={
            "full_name": "Valeria Duplicada",
            "email": email_normal,
            "password": test_password,
            "consent_accepted": True,
        })
        assert r_dup_check.status_code == 409

        # 2. Credenciales erróneas -> HTTP 401
        r_wrong_pass = requests.post(f"{BASE_URL}/api/v1/auth/login", json={
            "email": email_normal,
            "password": "invalid_probe_value_999"
        })
        assert r_wrong_pass.status_code == 401

        # 3. Código inexistente -> 404
        r_invalid_code = requests.get(f"{BASE_URL}/api/v1/invitations/validate/CODIGO-FALSO-999")
        assert r_invalid_code.status_code in (404, 410)

        # 4. Consentimiento no aceptado -> 400
        r_no_consent = requests.post(f"{BASE_URL}/api/v1/registration/patient", json={
            "full_name": "Sin Consentimiento",
            "email": f"qa.noconsent.{ts}@test.com",
            "password": test_password,
            "consent_accepted": False,
        })
        assert r_no_consent.status_code == 400

        # 5. Recuperación OTP
        r_forgot = requests.post(f"{BASE_URL}/api/v1/auth/forgot-password", json={
            "email": email_normal
        })
        assert r_forgot.status_code == 200
        otp_rows = query_db(f"SELECT o.otp_code_dev FROM identity_schema.password_reset_otps o JOIN identity_schema.users u ON o.user_id = u.id WHERE u.email = '{email_normal}' ORDER BY o.created_at DESC LIMIT 1;")
        if otp_rows and otp_rows[0][0]:
            otp_code = otp_rows[0][0]
            r_v_otp = requests.post(f"{BASE_URL}/api/v1/auth/verify-otp", json={
                "email": email_normal,
                "otp": otp_code
            })
            assert r_v_otp.status_code == 200
            reset_token = r_v_otp.json()["reset_token"]

            new_pass = "NuevaPassword2026!"
            r_reset = requests.post(f"{BASE_URL}/api/v1/auth/reset-password", json={
                "email": email_normal,
                "reset_token": reset_token,
                "new_password": new_pass
            })
            assert r_reset.status_code == 200

            r_new_login = requests.post(f"{BASE_URL}/api/v1/auth/login", json={
                "email": email_normal,
                "password": new_pass
            })
            assert r_new_login.status_code == 200
    finally:
        clean_qa_user(email_normal)
        clean_qa_user(email_perm)
        clean_qa_user(email_indiv)
        clean_qa_user(email_qr)
        clean_qa_user(email_dup)
        clean_qa_user(f"qa.noconsent.{ts}@test.com")
        execute_db(f"DELETE FROM clinic_schema.clinic_invitations WHERE code IN ('{indiv_code}', '{qr_code}');")
