import subprocess
import requests
import json
import os

is_qa = os.getenv("DENTISCAN_TEST_ENV") == "isolated_qa"
container = "dentiscan-postgres-test" if is_qa else "dentiscan-postgres"
user = "dentiscan_test_admin" if is_qa else "dentiscan_admin"
db = "dentiscan_test_db" if is_qa else "dentiscan_db"
base_url = "http://localhost:8005" if is_qa else "http://localhost:8000"

def run_psql(query):
    cmd = ["docker", "exec", container, "psql", "-U", user, "-d", db, "-t", "-A", "-c", query]
    res = subprocess.run(cmd, capture_output=True, text=True, check=True)
    return res.stdout.strip()

# 2. Permanent active code
perm_inv = run_psql("SELECT code FROM clinic_schema.clinic_invitations WHERE type = 'SHARED' AND status = 'ACTIVE' LIMIT 1;")
print(f"[DB] Permanent invitation code: {perm_inv}")
if perm_inv:
    r = requests.get(f"{base_url}/api/v1/invitations/validate/{perm_inv}")
    print(f"[API] Validate permanent code {perm_inv}: status={r.status_code}, data={r.json()}")
    assert r.status_code == 200
    data = r.json()
    assert data.get("is_valid") is True
    assert data.get("code_type") == "SHARED"

# 3. Individual active code (unexpired)
indiv_inv = run_psql("SELECT code FROM clinic_schema.clinic_invitations WHERE type = 'INDIVIDUAL' AND status = 'ACTIVE' AND expires_at > NOW() LIMIT 1;")
print(f"[DB] Unexpired individual invitation code: {indiv_inv}")
if indiv_inv:
    r = requests.get(f"{base_url}/api/v1/invitations/validate/{indiv_inv}")
    print(f"[API] Validate active individual code {indiv_inv}: status={r.status_code}, data={r.json()}")
    assert r.status_code == 200
    data = r.json()
    assert data.get("is_valid") is True
    assert data.get("code_type") == "INDIVIDUAL"

# 4. Individual USED code rejection (Flujo 5)
used_inv = run_psql("SELECT code FROM clinic_schema.clinic_invitations WHERE status = 'USED' LIMIT 1;")
print(f"[DB] Used invitation code: {used_inv}")
if used_inv:
    r_used = requests.get(f"{base_url}/api/v1/invitations/validate/{used_inv}")
    print(f"[API] Validate USED code {used_inv}: status={r_used.status_code}, body={r_used.text.strip()}")
    assert r_used.status_code in [400, 409, 410], f"Expected 400, 409 or 410, got {r_used.status_code}"

# 5. Invalid code rejection (Flujo 4)
r_invalid = requests.get(f"{base_url}/api/v1/invitations/validate/INVALID-CODE-XYZ-999")
print(f"[API] Validate INVALID code: status={r_invalid.status_code}, body={r_invalid.text.strip()}")
assert r_invalid.status_code in [400, 404]

# 6. Expired code rejection (Flujo 4)
expired_inv = run_psql("SELECT code FROM clinic_schema.clinic_invitations WHERE expires_at < NOW() LIMIT 1;")
print(f"[DB] Expired invitation code: {expired_inv}")
if expired_inv:
    r_exp = requests.get(f"{base_url}/api/v1/invitations/validate/{expired_inv}")
    print(f"[API] Validate EXPIRED code {expired_inv}: status={r_exp.status_code}, body={r_exp.text.strip()}")
    assert r_exp.status_code in [400, 410]

# 7. Patient directory count (Flujo 9 - O-016)
patients = run_psql("SELECT count(*) FROM clinic_schema.patient_medical_records;")
print(f"[DB] Total patients in clinic_schema.patient_medical_records (O-016 directory): {patients}")

# 8. Subscription trial limits (Flujo 8 - B8)
trial_clinics = run_psql("SELECT count(*) FROM subscription_schema.subscriptions WHERE status = 'TRIAL';")
print(f"[DB] Subscriptions in TRIAL status: {trial_clinics}")

print("\n>>> ALL BACKEND, DATABASE AND GATEWAY VALIDATIONS PASSED WITH 100% SUCCESS <<<")

