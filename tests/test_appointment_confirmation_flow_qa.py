import os
import sys
import unittest
from unittest.mock import patch, MagicMock
from datetime import date, datetime, timedelta
from zoneinfo import ZoneInfo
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

LIMA_TZ = ZoneInfo("America/Lima")

class TestAppointmentConfirmationFlowQA(unittest.TestCase):
    def tearDown(self):
        app.dependency_overrides.clear()

    @patch("app.api.v1.appointments._resolve_caller_identity_and_clinic")
    @patch("httpx.Client")
    def test_patient_can_confirm_scheduled_appointment(self, mock_httpx_cls, mock_resolve):
        """El paciente propietario autenticado puede confirmar una cita en estado PROGRAMADA."""
        patient_id = "patient-uuid-111"
        clinic_id = "clinic-uuid-aaa"
        appointment_id = "appt-uuid-999"

        # Simular usuario paciente autenticado
        app.dependency_overrides[verify_bearer_token] = lambda: {
            "sub": "user-uuid-pat-1",
            "role": "PATIENT",
        }
        mock_resolve.return_value = ("PATIENT", clinic_id, patient_id, {})

        mock_client = MagicMock()
        mock_httpx_cls.return_value.__enter__.return_value = mock_client

        # Mock GET cita existente en clinic_service (PROGRAMADA para una fecha futura)
        future_date = (datetime.now(LIMA_TZ) + timedelta(days=2)).strftime("%Y-%m-%d")
        existing_appt = {
            "id": appointment_id,
            "clinic_id": clinic_id,
            "patient_id": patient_id,
            "appointment_date": future_date,
            "start_time": "10:00:00",
            "end_time": "10:30:00",
            "status": "PROGRAMADA",
        }
        mock_get_resp = MagicMock(status_code=200)
        mock_get_resp.json.return_value = existing_appt

        # Mock PATCH status a CONFIRMADA
        confirmed_appt = dict(existing_appt, status="CONFIRMADA")
        mock_patch_resp = MagicMock(status_code=200)
        mock_patch_resp.json.return_value = confirmed_appt

        def mock_dispatch(method, url, **kwargs):
            if "/appointments/" in url:
                if method == "GET":
                    return mock_get_resp
                elif method == "PATCH":
                    return mock_patch_resp
            return MagicMock(status_code=404)

        mock_client.get.side_effect = lambda url, **kwargs: mock_dispatch("GET", url, **kwargs)
        mock_client.patch.side_effect = lambda url, **kwargs: mock_dispatch("PATCH", url, **kwargs)

        response = client.post(f"/api/v1/appointments/{appointment_id}/confirm")
        self.assertEqual(response.status_code, 200)
        data = response.json()
        self.assertEqual(data["status"], "CONFIRMADA")
        self.assertEqual(data["id"], appointment_id)

    @patch("app.api.v1.appointments._resolve_caller_identity_and_clinic")
    @patch("httpx.Client")
    def test_reject_confirmation_by_non_patient_role(self, mock_httpx_cls, mock_resolve):
        """Un odontólogo o rol distinto a PATIENT NO puede confirmar cita por este endpoint."""
        app.dependency_overrides[verify_bearer_token] = lambda: {
            "sub": "dentist-uuid-222",
            "role": "DENTIST",
        }
        mock_resolve.return_value = ("DENTIST", "clinic-uuid-aaa", "dentist-prof-222", {})

        response = client.post("/api/v1/appointments/appt-123/confirm")
        self.assertEqual(response.status_code, 403)
        self.assertIn("exclusivamente por el paciente", response.json()["detail"].lower())

    @patch("app.api.v1.appointments._resolve_caller_identity_and_clinic")
    @patch("httpx.Client")
    def test_reject_confirmation_when_appointment_belongs_to_another_patient(self, mock_httpx_cls, mock_resolve):
        """Rechazo 403 si la cita pertenece a otro paciente."""
        app.dependency_overrides[verify_bearer_token] = lambda: {
            "sub": "user-uuid-intruder",
            "role": "PATIENT",
        }
        mock_resolve.return_value = ("PATIENT", "clinic-uuid-aaa", "patient-uuid-intruder", {})

        mock_client = MagicMock()
        mock_httpx_cls.return_value.__enter__.return_value = mock_client

        mock_get_resp = MagicMock(status_code=200)
        mock_get_resp.json.return_value = {
            "id": "appt-victim",
            "clinic_id": "clinic-uuid-aaa",
            "patient_id": "patient-uuid-legit", # Otro paciente
            "appointment_date": "2026-11-20",
            "start_time": "10:00:00",
            "status": "PROGRAMADA",
        }
        mock_client.get.return_value = mock_get_resp

        response = client.post("/api/v1/appointments/appt-victim/confirm")
        self.assertEqual(response.status_code, 403)
        self.assertIn("citas de otro paciente", response.json()["detail"].lower())

    @patch("app.api.v1.appointments._resolve_caller_identity_and_clinic")
    @patch("httpx.Client")
    def test_idempotent_confirmation_when_already_confirmed(self, mock_httpx_cls, mock_resolve):
        """Idempotencia: si la cita ya está CONFIRMADA, retorna 200 sin lanzar error."""
        patient_id = "patient-uuid-111"
        clinic_id = "clinic-uuid-aaa"
        appointment_id = "appt-uuid-999"

        app.dependency_overrides[verify_bearer_token] = lambda: {
            "sub": "user-uuid-pat-1",
            "role": "PATIENT",
        }
        mock_resolve.return_value = ("PATIENT", clinic_id, patient_id, {})

        mock_client = MagicMock()
        mock_httpx_cls.return_value.__enter__.return_value = mock_client

        future_date = (datetime.now(LIMA_TZ) + timedelta(days=2)).strftime("%Y-%m-%d")
        existing_appt = {
            "id": appointment_id,
            "clinic_id": clinic_id,
            "patient_id": patient_id,
            "appointment_date": future_date,
            "start_time": "10:00:00",
            "status": "CONFIRMADA", # Ya confirmada previamente
        }
        mock_client.get.return_value = MagicMock(status_code=200, json=lambda: existing_appt)

        response = client.post(f"/api/v1/appointments/{appointment_id}/confirm")
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json()["status"], "CONFIRMADA")
        # Verificar que no se llamó a PATCH innecesariamente
        mock_client.patch.assert_not_called()

    @patch("app.api.v1.appointments._resolve_caller_identity_and_clinic")
    @patch("httpx.Client")
    def test_reject_confirmation_when_appointment_is_cancelled(self, mock_httpx_cls, mock_resolve):
        """Rechazo 400 si la cita está CANCELADA."""
        patient_id = "patient-uuid-111"
        clinic_id = "clinic-uuid-aaa"
        appointment_id = "appt-uuid-999"

        app.dependency_overrides[verify_bearer_token] = lambda: {
            "sub": "user-uuid-pat-1",
            "role": "PATIENT",
        }
        mock_resolve.return_value = ("PATIENT", clinic_id, patient_id, {})

        mock_client = MagicMock()
        mock_httpx_cls.return_value.__enter__.return_value = mock_client

        existing_appt = {
            "id": appointment_id,
            "clinic_id": clinic_id,
            "patient_id": patient_id,
            "appointment_date": "2026-11-20",
            "start_time": "10:00:00",
            "status": "CANCELADA",
        }
        mock_client.get.return_value = MagicMock(status_code=200, json=lambda: existing_appt)

        response = client.post(f"/api/v1/appointments/{appointment_id}/confirm")
        self.assertEqual(response.status_code, 400)
        self.assertIn("cancelada", response.json()["detail"].lower())

    @patch("app.api.v1.appointments._resolve_caller_identity_and_clinic")
    @patch("httpx.Client")
    def test_reject_confirmation_when_appointment_in_the_past(self, mock_httpx_cls, mock_resolve):
        """Rechazo 400 si la fecha/hora de la cita ya pasó en el tiempo."""
        patient_id = "patient-uuid-111"
        clinic_id = "clinic-uuid-aaa"
        appointment_id = "appt-uuid-999"

        app.dependency_overrides[verify_bearer_token] = lambda: {
            "sub": "user-uuid-pat-1",
            "role": "PATIENT",
        }
        mock_resolve.return_value = ("PATIENT", clinic_id, patient_id, {})

        mock_client = MagicMock()
        mock_httpx_cls.return_value.__enter__.return_value = mock_client

        past_date = (datetime.now(LIMA_TZ) - timedelta(days=2)).strftime("%Y-%m-%d")
        existing_appt = {
            "id": appointment_id,
            "clinic_id": clinic_id,
            "patient_id": patient_id,
            "appointment_date": past_date,
            "start_time": "10:00:00",
            "status": "PROGRAMADA",
        }
        mock_client.get.return_value = MagicMock(status_code=200, json=lambda: existing_appt)

        response = client.post(f"/api/v1/appointments/{appointment_id}/confirm")
        self.assertEqual(response.status_code, 400)
        self.assertIn("ya ha pasado", response.json()["detail"].lower())

    @patch("app.api.v1.appointments._resolve_caller_identity_and_clinic")
    @patch("httpx.Client")
    def test_patient_patch_status_delegates_to_confirm_logic(self, mock_httpx_cls, mock_resolve):
        """Si un paciente invoca PATCH /status solicitando CONFIRMADA, valida pertenencia y confirma."""
        patient_id = "patient-uuid-111"
        clinic_id = "clinic-uuid-aaa"
        appointment_id = "appt-uuid-999"

        app.dependency_overrides[verify_bearer_token] = lambda: {
            "sub": "user-uuid-pat-1",
            "role": "PATIENT",
        }
        mock_resolve.return_value = ("PATIENT", clinic_id, patient_id, {})

        mock_client = MagicMock()
        mock_httpx_cls.return_value.__enter__.return_value = mock_client

        future_date = (datetime.now(LIMA_TZ) + timedelta(days=3)).strftime("%Y-%m-%d")
        existing_appt = {
            "id": appointment_id,
            "clinic_id": clinic_id,
            "patient_id": patient_id,
            "appointment_date": future_date,
            "start_time": "15:00:00",
            "end_time": "15:30:00",
            "status": "PROGRAMADA",
        }
        confirmed_appt = dict(existing_appt, status="CONFIRMADA")

        def mock_dispatch(method, url, **kwargs):
            if method == "GET":
                return MagicMock(status_code=200, json=lambda: existing_appt)
            if method == "PATCH":
                return MagicMock(status_code=200, json=lambda: confirmed_appt)
            return MagicMock(status_code=404)

        mock_client.get.side_effect = lambda url, **kwargs: mock_dispatch("GET", url, **kwargs)
        mock_client.patch.side_effect = lambda url, **kwargs: mock_dispatch("PATCH", url, **kwargs)

        response = client.patch(
            f"/api/v1/appointments/{appointment_id}/status",
            json={"status": "CONFIRMADA"}
        )
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json()["status"], "CONFIRMADA")

    @patch("app.api.v1.appointments._resolve_caller_identity_and_clinic")
    @patch("httpx.Client")
    def test_patient_patch_status_rejects_unauthorized_status(self, mock_httpx_cls, mock_resolve):
        """Un paciente NO puede cambiar el estado a ATENDIDA u otro estado clínico."""
        app.dependency_overrides[verify_bearer_token] = lambda: {
            "sub": "user-uuid-pat-1",
            "role": "PATIENT",
        }
        mock_resolve.return_value = ("PATIENT", "clinic-uuid-aaa", "patient-uuid-111", {})

        response = client.patch(
            "/api/v1/appointments/appt-999/status",
            json={"status": "ATENDIDA"}
        )
        self.assertEqual(response.status_code, 403)
        self.assertIn("confirmar", response.json()["detail"].lower())

if __name__ == "__main__":
    unittest.main()
