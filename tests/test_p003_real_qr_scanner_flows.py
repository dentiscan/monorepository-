import subprocess
import requests
import json
import time
import os
import pytest
from tests.qa_safety_guard import verify_all_guards

# Enforce QA isolation
verify_all_guards()

BASE_URL = os.environ.get("GATEWAY_QA_URL", "http://localhost:8005")
QA_CONTAINER = "dentiscan-postgres-test"
QA_DB = "dentiscan_test_db"
QA_USER = "dentiscan_test_admin"

def run_cmd(cmd):
    res = subprocess.run(cmd, capture_output=True, text=True, shell=True)
    return res.stdout.strip()

def run_psql(query):
    cmd = f'docker exec {QA_CONTAINER} psql -U {QA_USER} -d {QA_DB} -t -A -c "{query}"'
    return run_cmd(cmd)

def test_db_schema_version():
    """Verificar que la versión de Alembic clinic_schema cumple las restricciones."""
    alembic_ver = run_psql("SELECT version_num FROM clinic_schema.alembic_version;")
    assert alembic_ver == "0009_payments_and_finances", f"Violación de restricción Alembic: {alembic_ver}"

def test_validate_permanent_code():
    """Validar código permanente vía Gateway QA (O-090)."""
    perm_code = run_psql("SELECT code FROM clinic_schema.clinic_invitations WHERE type = 'SHARED' AND status = 'ACTIVE' LIMIT 1;")
    if not perm_code:
        # Create a test permanent code if not exists
        clinic_id = run_psql("SELECT id FROM clinic_schema.clinics LIMIT 1;")
        if clinic_id:
            perm_code = "CLNICATEST-001"
            run_psql(f"INSERT INTO clinic_schema.clinic_invitations (id, clinic_id, code, type, status, max_uses, current_uses, created_at) VALUES (gen_random_uuid(), '{clinic_id}', '{perm_code}', 'SHARED', 'ACTIVE', 50, 0, NOW());")
    
    assert perm_code, "Debe existir al menos un código permanente activo"
    r = requests.get(f"{BASE_URL}/api/v1/invitations/validate/{perm_code}")
    assert r.status_code == 200, f"Error validando código permanente: {r.status_code} {r.text}"
    data = r.json()
    assert data.get("is_valid") is True
    assert data.get("code_type") == "SHARED"

def test_validate_individual_active_code():
    """Validar código individual activo vía Gateway QA."""
    indiv_code = run_psql("SELECT code FROM clinic_schema.clinic_invitations WHERE type = 'INDIVIDUAL' AND status = 'ACTIVE' AND expires_at > NOW() LIMIT 1;")
    if indiv_code:
        r = requests.get(f"{BASE_URL}/api/v1/invitations/validate/{indiv_code}")
        assert r.status_code == 200, f"Error validando código individual: {r.status_code} {r.text}"
        data = r.json()
        assert data.get("is_valid") is True
        assert data.get("code_type") == "INDIVIDUAL"

def test_reject_used_code():
    """Validar que un código USED sea rechazado (Flujo 5)."""
    used_code = run_psql("SELECT code FROM clinic_schema.clinic_invitations WHERE status = 'USED' LIMIT 1;")
    if used_code:
        r = requests.get(f"{BASE_URL}/api/v1/invitations/validate/{used_code}")
        assert r.status_code in [400, 409, 410], f"Código usado no fue rechazado: {r.status_code}"

def test_reject_invalid_code():
    """Validar que un código inexistente sea rechazado (Flujo 4)."""
    r = requests.get(f"{BASE_URL}/api/v1/invitations/validate/NONEXISTENT-CODE-999")
    assert r.status_code in [400, 404], f"Código inexistente no fue rechazado: {r.status_code}"

def test_reject_expired_code():
    """Validar que un código expirado sea rechazado (Flujo 4)."""
    exp_code = run_psql("SELECT code FROM clinic_schema.clinic_invitations WHERE expires_at < NOW() LIMIT 1;")
    if not exp_code:
        # Create an expired code temporarily
        clinic_id = run_psql("SELECT id FROM clinic_schema.clinics LIMIT 1;")
        if clinic_id:
            exp_code = "INV-EXPIRED-TEST"
            run_psql(f"INSERT INTO clinic_schema.clinic_invitations (id, clinic_id, code, type, status, expires_at, created_at) VALUES (gen_random_uuid(), '{clinic_id}', '{exp_code}', 'INDIVIDUAL', 'ACTIVE', NOW() - INTERVAL '1 day', NOW() - INTERVAL '2 days');")
    
    if exp_code:
        try:
            r = requests.get(f"{BASE_URL}/api/v1/invitations/validate/{exp_code}")
            assert r.status_code in [400, 404, 409, 410], f"Código expirado no fue rechazado: {r.status_code}"
        finally:
            if exp_code == "INV-EXPIRED-TEST":
                run_psql(f"DELETE FROM clinic_schema.clinic_invitations WHERE code = '{exp_code}';")

def test_patient_medical_records_query():
    """Comprobar consulta de registros médicos en el esquema clínico."""
    count = run_psql("SELECT count(*) FROM clinic_schema.patient_medical_records;")
    assert count is not None and count.isdigit()

@pytest.mark.skipif(os.environ.get("RUN_ANDROID_TESTS") != "1", reason="Requiere emulador Android activo y RUN_ANDROID_TESTS=1")
def test_android_mlkit_qr_decoding():
    """Validación opcional en emulador Android para ML Kit."""
    test_cmd = 'cd frontend && flutter test integration_test/p003_qr_scanner_e2e_test.dart -d emulator-5554'
    res = subprocess.run(test_cmd, capture_output=True, text=True, shell=True)
    assert res.returncode == 0, f"Integration test falló:\n{res.stderr}"

if __name__ == "__main__":
    import pytest
    pytest.main([__file__, "-v"])
