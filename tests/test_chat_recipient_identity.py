import os
import uuid
import os as _os, sys as _sys
_REPO_ROOT = _os.path.dirname(_os.path.dirname(_os.path.abspath(__file__)))
if _REPO_ROOT not in _sys.path:
    _sys.path.insert(0, _REPO_ROOT)
from tests.qa_env import get_qa_test_password
import pytest
import httpx
from tests.qa_safety_guard import verify_all_guards
from tests.test_hu0028_hu0054_hu0061_chat_orders_notifications import (
    _register_dentist,
    _create_and_link_patient,
)

BASE_URL = os.environ.get("GATEWAY_QA_URL", "http://localhost:8005")
verify_all_guards(BASE_URL)


def test_chat_recipient_identities_bilateral():
    """Verifica que el encabezado y participante del chat muestre estrictamente
    la contraparte (paciente para el odontólogo, odontólogo para el paciente)."""
    with httpx.Client(timeout=15.0) as client:
        # 1. Registrar odontólogo
        dentist_token, clinic_id, dentist_email = _register_dentist(client, "drrecipient")

        # 2. Crear y vincular paciente
        unique_id = uuid.uuid4().hex[:6]
        expected_patient_name = f"Paciente Test Recipient {unique_id}"
        patient_id, patient_email = _create_and_link_patient(client, dentist_token, expected_patient_name)

        # Login del paciente para obtener su token
        pat_login = client.post(
            f"{BASE_URL}/api/v1/auth/login",
            json={"email": patient_email, "password": get_qa_test_password("QA_TEST_PATIENT_PASSWORD"), "role": "PATIENT"},
        )
        assert pat_login.status_code == 200, f"Login paciente falló: {pat_login.text}"
        patient_token = pat_login.json()["access_token"]

        # 3. Odontólogo consulta el chat del paciente
        dentist_headers = {"Authorization": f"Bearer {dentist_token}"}
        resp_dentist = client.get(
            f"{BASE_URL}/api/v1/patients/{patient_id}/chat",
            headers=dentist_headers,
        )
        assert resp_dentist.status_code == 200, f"Error chat odontólogo: {resp_dentist.text}"
        data_d = resp_dentist.json()
        assert data_d["patient_name"] == expected_patient_name
        assert data_d["recipient_name"] == expected_patient_name
        assert data_d["thread"]["patient_name"] == expected_patient_name
        assert not data_d["thread"]["patient_name"].startswith("Dr.")

        # 4. Odontólogo envía un mensaje
        send_resp = client.post(
            f"{BASE_URL}/api/v1/patients/{patient_id}/chat/messages",
            headers=dentist_headers,
            json={"content": "Hola paciente, bienvenido a la clínica."},
        )
        assert send_resp.status_code == 201

        # 5. Paciente consulta el mismo chat
        patient_headers = {"Authorization": f"Bearer {patient_token}"}
        resp_patient = client.get(
            f"{BASE_URL}/api/v1/patients/{patient_id}/chat",
            headers=patient_headers,
        )
        assert resp_patient.status_code == 200, f"Error chat paciente: {resp_patient.text}"
        data_p = resp_patient.json()
        # Para el paciente, el destinatario debe ser el ODONTÓLOGO
        assert data_p["recipient_name"] != expected_patient_name
        assert "Drrecipient" in data_p["recipient_name"]
        assert data_p["thread"]["patient_name"] == expected_patient_name
        assert data_p["dentist_name"] == data_p["recipient_name"]
        assert data_p["clinic_name"] is not None and len(data_p["clinic_name"]) > 0

        # 6. Paciente envía respuesta
        pat_send_resp = client.post(
            f"{BASE_URL}/api/v1/patients/{patient_id}/chat/messages",
            headers=patient_headers,
            json={"content": "Gracias doctor, nos vemos en consulta."},
        )
        assert pat_send_resp.status_code == 201

        # 7. Odontólogo vuelve a consultar el chat (el destinatario NO debe cambiar tras recibir mensaje)
        resp_dentist_after = client.get(
            f"{BASE_URL}/api/v1/patients/{patient_id}/chat",
            headers=dentist_headers,
        )
        assert resp_dentist_after.status_code == 200
        data_d_after = resp_dentist_after.json()
        assert data_d_after["recipient_name"] == expected_patient_name
        assert data_d_after["patient_name"] == expected_patient_name
        assert len(data_d_after["messages"]) >= 2
