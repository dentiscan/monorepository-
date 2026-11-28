import json
import urllib.request
from datetime import datetime, timedelta
import openpyxl

from qa_target_guard import assert_safe_qa_api

EXCEL_PATH = r"C:\Project\DentiScan_Secure\CUENTAS_QA_DENTISCAN.xlsx"
GATEWAY_URL = "http://localhost:8005/api/v1"
assert_safe_qa_api("http://localhost:8005", allow_staging=False, require_live_health=True)

def get_creds(email_frag):
    wb = openpyxl.load_workbook(EXCEL_PATH, data_only=True)
    ws = wb.active
    for row in ws.iter_rows(min_row=2, values_only=True):
        if row[3] and email_frag in str(row[3]):
            return row[3], row[4]
    raise ValueError(f"Credentials for {email_frag} not found")

def post_json(url, data, headers=None):
    if headers is None:
        headers = {}
    headers["Content-Type"] = "application/json"
    req = urllib.request.Request(url, data=json.dumps(data).encode("utf-8"), headers=headers, method="POST")
    with urllib.request.urlopen(req) as resp:
        return resp.status, json.loads(resp.read().decode("utf-8"))

def seed():
    d_email, d_pwd = get_creds("dr.controlled.qa")
    p_email, p_pwd = get_creds("patient.linked.qa")

    # 1. Login patient
    status, p_data = post_json(f"{GATEWAY_URL}/auth/login", {"email": p_email, "password": p_pwd})
    user_info = p_data.get("user") or {}
    patient_id = (p_data.get("patient") or {}).get("id") or (user_info.get("patient_profile") or {}).get("id")
    patient_name = (p_data.get("patient") or {}).get("full_name") or "Paciente Vinculado QA"

    print(f"Patient ID: {patient_id}, Name: {patient_name}")

    # 2. Login dentist
    status, d_data = post_json(f"{GATEWAY_URL}/auth/login", {"email": d_email, "password": d_pwd})
    dentist_token = d_data["access_token"]
    d_headers = {"Authorization": f"Bearer {dentist_token}"}

    # Appointment date: in 3 days
    apt_date = (datetime.now() + timedelta(days=3)).strftime("%Y-%m-%d")

    payload = {
        "patient_id": patient_id,
        "patient_name": patient_name,
        "appointment_date": apt_date,
        "start_time": "10:00",
        "end_time": "10:30",
        "appointment_type": "EVALUACION",
        "reason": "Evaluación preventiva y control",
        "notes": "Control semestral regular",
    }

    try:
        status, apt = post_json(f"{GATEWAY_URL}/appointments", payload, headers=d_headers)
        print(f"Successfully created appointment {apt.get('id')} for {apt_date} 10:00!")
    except Exception as e:
        print(f"Error creating appointment: {e}")

if __name__ == "__main__":
    seed()
