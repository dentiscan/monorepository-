import os
import sys
import unittest
from unittest.mock import patch, MagicMock
from fastapi.testclient import TestClient
import os as _os, sys as _sys
_REPO_ROOT = _os.path.dirname(_os.path.dirname(_os.path.abspath(__file__)))
if _REPO_ROOT not in _sys.path:
    _sys.path.insert(0, _REPO_ROOT)
from tests.qa_env import build_mock_db_url, get_test_secret

# Add gateway to python path and set dummy env vars for Settings
gateway_dir = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "backend", "gateway"))
if "app" in sys.modules:
    app_file = getattr(sys.modules["app"], "__file__", "") or ""
    if "gateway" not in app_file:
        for mod in list(sys.modules.keys()):
            if mod == "app" or mod.startswith("app."):
                del sys.modules[mod]
if gateway_dir not in sys.path:
    sys.path.insert(0, gateway_dir)
os.environ.setdefault("DATABASE_URL", build_mock_db_url())
os.environ.setdefault("INTERNAL_SERVICE_SECRET", get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_mock_internal_secret"))
os.environ.setdefault("JWT_SECRET_KEY", get_test_secret("JWT_SECRET_KEY", "placeholder_mock_jwt_key"))

from app.main import app
from app.core.security import verify_bearer_token

client = TestClient(app)

class TestAppointmentsClinicAuthorization(unittest.TestCase):
    def setUp(self):
        # Override JWT token dependency with mock dentist payload
        app.dependency_overrides[verify_bearer_token] = lambda: {
            "sub": "dentist-user-uuid-1234",
            "role": "DENTIST",
        }

    def tearDown(self):
        app.dependency_overrides.clear()

    @patch("app.api.v1.appointments._get_dentist_clinic_id")
    @patch("httpx.Client")
    def test_create_appointment_authorized_patient(self, mock_httpx_cls, mock_get_clinic):
        """Un odontólogo autorizado puede agendar cita para un paciente de su clínica."""
        mock_get_clinic.return_value = ("clinic-aaa", "dentist-prof-111", {})
        
        mock_client = MagicMock()
        mock_httpx_cls.return_value.__enter__.return_value = mock_client

        # Mock response from identity service for patient verification (belongs to clinic-aaa)
        patient_resp = MagicMock()
        patient_resp.status_code = 200
        patient_resp.json.return_value = {
            "id": "patient-111",
            "full_name": "Carlos Mendoza Prado",
            "clinic_id": "clinic-aaa",
        }

        # Mock response from clinic service for appointment creation
        appt_resp = MagicMock()
        appt_resp.status_code = 201
        appt_resp.json.return_value = {
            "id": "appt-999",
            "patient_id": "patient-111",
            "appointment_date": "2026-11-15",
            "start_time": "10:00:00",
            "end_time": "11:00:00",
        }

        def mock_get(url, **kwargs):
            if "/internal/patients/" in url:
                return patient_resp
            if "/internal/professionals/" in url:
                return MagicMock(status_code=200, json=lambda: {"id": "dentist-prof-111"})
            if "/internal/clinics/by-professional/" in url:
                return MagicMock(status_code=200, json=lambda: {"id": "clinic-aaa"})
            return MagicMock(status_code=404)

        def mock_post(url, **kwargs):
            if "/internal/clinics/clinic-aaa/appointments" in url:
                return appt_resp
            return MagicMock(status_code=404)

        mock_client.get.side_effect = mock_get
        mock_client.post.side_effect = mock_post

        response = client.post(
            "/api/v1/appointments",
            headers={"Authorization": "Bearer mock-token"},
            json={
                "patient_id": "patient-111",
                "patient_name": "Carlos Mendoza Prado",
                "appointment_date": "2026-11-15",
                "start_time": "10:00",
                "end_time": "11:00",
                "appointment_type": "EVALUACION",
            },
        )
        self.assertEqual(response.status_code, 201)
        self.assertEqual(response.json()["id"], "appt-999")

    @patch("app.api.v1.appointments._get_dentist_clinic_id")
    @patch("httpx.Client")
    def test_create_appointment_unauthorized_patient_returns_403(self, mock_httpx_cls, mock_get_clinic):
        """Un odontólogo NO puede agendar cita para un paciente de otra clínica (HTTP 403)."""
        mock_get_clinic.return_value = ("clinic-aaa", "dentist-prof-111", {})

        mock_client = MagicMock()
        mock_httpx_cls.return_value.__enter__.return_value = mock_client

        # Mock response from identity service: patient belongs to clinic-OTHER
        patient_resp = MagicMock()
        patient_resp.status_code = 200
        patient_resp.json.return_value = {
            "id": "patient-other-222",
            "full_name": "Paciente De Otra Clínica",
            "clinic_id": "clinic-OTHER-bbb",
        }
        mock_client.get.return_value = patient_resp

        response = client.post(
            "/api/v1/appointments",
            headers={"Authorization": "Bearer mock-token"},
            json={
                "patient_id": "patient-other-222",
                "patient_name": "Paciente De Otra Clínica",
                "appointment_date": "2026-11-15",
                "start_time": "10:00",
                "end_time": "11:00",
                "appointment_type": "EVALUACION",
            },
        )
        self.assertEqual(response.status_code, 403)
        self.assertIn("No tiene autorización", response.json()["detail"])

    @patch("app.api.v1.appointments._get_dentist_clinic_id")
    @patch("httpx.Client")
    def test_list_appointments_unauthorized_patient_filter_returns_403(self, mock_httpx_cls, mock_get_clinic):
        """Un odontólogo NO puede consultar citas filtrando por un paciente ajeno (HTTP 403)."""
        mock_get_clinic.return_value = ("clinic-aaa", "dentist-prof-111", {})

        mock_client = MagicMock()
        mock_httpx_cls.return_value.__enter__.return_value = mock_client

        # Patient belongs to clinic-OTHER-bbb
        patient_resp = MagicMock()
        patient_resp.status_code = 200
        patient_resp.json.return_value = {
            "id": "patient-alien",
            "full_name": "Paciente Alien",
            "clinic_id": "clinic-OTHER-bbb",
        }
        mock_client.get.return_value = patient_resp

        response = client.get(
            "/api/v1/appointments?patient_id=patient-alien",
            headers={"Authorization": "Bearer mock-token"},
        )
        self.assertEqual(response.status_code, 403)
        self.assertIn("No tiene autorización", response.json()["detail"])

    @patch("app.api.v1.appointments._get_dentist_clinic_id")
    @patch("httpx.Client")
    def test_list_appointments_authorized_patient_filter_returns_200(self, mock_httpx_cls, mock_get_clinic):
        """Un odontólogo autorizado puede consultar citas de su paciente (HTTP 200)."""
        mock_get_clinic.return_value = ("clinic-aaa", "dentist-prof-111", {})

        mock_client = MagicMock()
        mock_httpx_cls.return_value.__enter__.return_value = mock_client

        # Patient belongs to clinic-aaa
        patient_resp = MagicMock()
        patient_resp.status_code = 200
        patient_resp.json.return_value = {
            "id": "patient-my-clinic",
            "full_name": "Paciente Mío",
            "clinic_id": "clinic-aaa",
        }

        clinic_appts_resp = MagicMock()
        clinic_appts_resp.status_code = 200
        clinic_appts_resp.json.return_value = [
            {
                "id": "appt-1",
                "patient_id": "patient-my-clinic",
                "appointment_date": "2026-11-15",
                "start_time": "10:00:00",
                "end_time": "11:00:00",
            }
        ]

        def mock_get(url, **kwargs):
            if "/internal/patients/" in url:
                return patient_resp
            if "/internal/professionals/" in url:
                return MagicMock(status_code=200, json=lambda: {"id": "dentist-prof-111"})
            if "/internal/clinics/by-professional/" in url:
                return MagicMock(status_code=200, json=lambda: {"id": "clinic-aaa"})
            if "/internal/clinics/clinic-aaa/appointments" in url:
                return clinic_appts_resp
            return MagicMock(status_code=404)

        mock_client.get.side_effect = mock_get

        response = client.get(
            "/api/v1/appointments?patient_id=patient-my-clinic",
            headers={"Authorization": "Bearer mock-token"},
        )
        self.assertEqual(response.status_code, 200)
        self.assertEqual(len(response.json()), 1)

if __name__ == "__main__":
    unittest.main()
