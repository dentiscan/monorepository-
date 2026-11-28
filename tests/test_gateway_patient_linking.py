import sys
import os
from pathlib import Path
import os as _os, sys as _sys
_REPO_ROOT = _os.path.dirname(_os.path.dirname(_os.path.abspath(__file__)))
if _REPO_ROOT not in _sys.path:
    _sys.path.insert(0, _REPO_ROOT)
from tests.qa_env import build_mock_db_url, get_test_secret

os.environ.setdefault("DATABASE_URL", build_mock_db_url())
os.environ.setdefault("SECRET_KEY", get_test_secret("JWT_SECRET_KEY", "placeholder_dummy_jwt_secret_key"))
os.environ.setdefault("JWT_SECRET_KEY", get_test_secret("JWT_SECRET_KEY", "placeholder_dummy_jwt_secret_key"))

gateway_path = str(Path(__file__).resolve().parent.parent / "backend" / "gateway")
# Unload any previously loaded 'app' modules from another microservice to prevent collision
for mod in list(sys.modules.keys()):
    if mod == "app" or mod.startswith("app."):
        del sys.modules[mod]
if gateway_path not in sys.path:
    sys.path.insert(0, gateway_path)

import unittest
from unittest.mock import MagicMock, patch
import uuid
import httpx
from fastapi import HTTPException

from app.api.v1.patients import (
    link_authenticated_patient,
    LinkPatientInvitationRequest,
)


class TestGatewayPatientLinking(unittest.TestCase):
    def test_rejects_non_patient_roles(self):
        token_payload = {"sub": str(uuid.uuid4()), "role": "DENTIST"}
        req = LinkPatientInvitationRequest(code="INV-TEST123")

        with self.assertRaises(HTTPException) as ctx:
            link_authenticated_patient(payload=req, token_payload=token_payload)

        self.assertEqual(ctx.exception.status_code, 403)
        self.assertIn("solo los pacientes", ctx.exception.detail.lower())

    @patch("app.api.v1.patients.httpx.Client")
    def test_idempotent_when_patient_already_linked_to_same_clinic(self, mock_client_cls):
        user_id = str(uuid.uuid4())
        clinic_id = str(uuid.uuid4())
        token_payload = {"sub": user_id, "role": "PATIENT"}

        mock_client = MagicMock()
        mock_client_cls.return_value.__enter__.return_value = mock_client

        mock_pat_resp = MagicMock(status_code=200)
        mock_pat_resp.json.return_value = {
            "id": str(uuid.uuid4()),
            "clinic_id": clinic_id,
            "clinic_name": "Clínica Dental San Juan",
        }

        mock_val_resp = MagicMock(status_code=200)
        mock_val_resp.json.return_value = {
            "status": "valid",
            "clinic_id": clinic_id,
            "clinic_name": "Clínica Dental San Juan",
            "code_type": "INDIVIDUAL",
        }

        def mock_get(url, *args, **kwargs):
            if "internal/patients" in url:
                return mock_pat_resp
            if "validate" in url:
                return mock_val_resp
            return MagicMock(status_code=404)

        mock_client.get.side_effect = mock_get

        req = LinkPatientInvitationRequest(code="INV-TEST123")
        result = link_authenticated_patient(payload=req, token_payload=token_payload)

        self.assertEqual(result["status"], "already_linked")
        mock_client.post.assert_not_called()

    @patch("app.api.v1.patients.httpx.Client")
    def test_conflict_when_patient_belongs_to_different_clinic(self, mock_client_cls):
        user_id = str(uuid.uuid4())
        current_clinic_id = str(uuid.uuid4())
        target_clinic_id = str(uuid.uuid4())
        token_payload = {"sub": user_id, "role": "PATIENT"}

        mock_client = MagicMock()
        mock_client_cls.return_value.__enter__.return_value = mock_client

        mock_pat_resp = MagicMock(status_code=200)
        mock_pat_resp.json.return_value = {
            "id": str(uuid.uuid4()),
            "clinic_id": current_clinic_id,
            "clinic_name": "Clínica Odontológica Existente",
        }

        mock_val_resp = MagicMock(status_code=200)
        mock_val_resp.json.return_value = {
            "status": "valid",
            "clinic_id": target_clinic_id,
            "clinic_name": "Nueva Clínica Dental",
            "code_type": "INDIVIDUAL",
        }

        def mock_get(url, *args, **kwargs):
            if "internal/patients" in url:
                return mock_pat_resp
            if "validate" in url:
                return mock_val_resp
            return MagicMock(status_code=404)

        mock_client.get.side_effect = mock_get

        req = LinkPatientInvitationRequest(code="INV-DIFF123")
        with self.assertRaises(HTTPException) as ctx:
            link_authenticated_patient(payload=req, token_payload=token_payload)

        self.assertEqual(ctx.exception.status_code, 409)
        self.assertIn("no es posible sustituir silenciosamente", ctx.exception.detail.lower())
        mock_client.post.assert_not_called()

    @patch("app.api.v1.patients.httpx.Client")
    def test_successful_linking_for_unlinked_patient(self, mock_client_cls):
        user_id = str(uuid.uuid4())
        patient_id = str(uuid.uuid4())
        target_clinic_id = str(uuid.uuid4())
        token_payload = {"sub": user_id, "role": "PATIENT"}

        mock_client = MagicMock()
        mock_client_cls.return_value.__enter__.return_value = mock_client

        mock_pat_resp = MagicMock(status_code=200)
        mock_pat_resp.json.return_value = {
            "id": patient_id,
            "clinic_id": None,
            "clinic_name": None,
        }

        mock_val_resp = MagicMock(status_code=200)
        mock_val_resp.json.return_value = {
            "status": "valid",
            "clinic_id": target_clinic_id,
            "clinic_name": "Clínica Bienestar Dental",
            "code_type": "INDIVIDUAL",
        }

        def mock_get(url, *args, **kwargs):
            if "internal/patients" in url:
                return mock_pat_resp
            if "validate" in url:
                return mock_val_resp
            return MagicMock(status_code=404)

        mock_client.get.side_effect = mock_get

        mock_redeem_resp = MagicMock(status_code=200)
        mock_redeem_resp.json.return_value = {"status": "success", "clinic_id": target_clinic_id}
        mock_link_resp = MagicMock(status_code=200)

        def mock_post(url, *args, **kwargs):
            if "redeem" in url:
                return mock_redeem_resp
            if "link-clinic" in url:
                return mock_link_resp
            return MagicMock(status_code=404)

        mock_client.post.side_effect = mock_post

        req = LinkPatientInvitationRequest(code="INV-SUCCESS123")
        result = link_authenticated_patient(payload=req, token_payload=token_payload)

        self.assertEqual(result["status"], "success")
        self.assertEqual(result["clinic_id"], target_clinic_id)
        self.assertEqual(result["clinic_name"], "Clínica Bienestar Dental")

    @patch("app.api.v1.patients.httpx.Client")
    def test_timeout_after_successful_linking_prevents_ghost_rollback(self, mock_client_cls):
        """Timeout: Si identity_service logró vincular a pesar de timeout, se reconcilia como éxito sin rollback."""
        user_id = str(uuid.uuid4())
        patient_id = str(uuid.uuid4())
        target_clinic_id = str(uuid.uuid4())
        token_payload = {"sub": user_id, "role": "PATIENT"}

        mock_client = MagicMock()
        mock_client_cls.return_value.__enter__.return_value = mock_client

        # Primera consulta: paciente sin clínica
        mock_pat_resp_initial = MagicMock(status_code=200)
        mock_pat_resp_initial.json.return_value = {"id": patient_id, "clinic_id": None}

        # Segunda consulta (Reconciliación): paciente ya vinculado a target_clinic_id
        mock_pat_resp_reconciled = MagicMock(status_code=200)
        mock_pat_resp_reconciled.json.return_value = {
            "id": patient_id,
            "clinic_id": target_clinic_id,
            "clinic_name": "Clínica Bienestar Dental",
        }

        mock_val_resp = MagicMock(status_code=200)
        mock_val_resp.json.return_value = {
            "status": "valid",
            "clinic_id": target_clinic_id,
            "clinic_name": "Clínica Bienestar Dental",
            "code_type": "INDIVIDUAL",
        }

        get_call_count = 0

        def mock_get(url, *args, **kwargs):
            nonlocal get_call_count
            if "internal/patients" in url:
                get_call_count += 1
                if get_call_count == 1:
                    return mock_pat_resp_initial
                else:
                    return mock_pat_resp_reconciled
            return mock_val_resp

        mock_client.get.side_effect = mock_get

        mock_redeem_resp = MagicMock(status_code=200)
        mock_redeem_resp.json.return_value = {"status": "success", "clinic_id": target_clinic_id}

        post_calls = []

        def mock_post(url, *args, **kwargs):
            post_calls.append(url)
            if "redeem" in url:
                return mock_redeem_resp
            if "link-clinic" in url:
                # Simular Timeout de red en la llamada HTTP
                raise httpx.ReadTimeout("Timeout al contactar identity_service")
            return MagicMock(status_code=404)

        mock_client.post.side_effect = mock_post

        req = LinkPatientInvitationRequest(code="INV-TIMEOUT123")
        # Debe completar con éxito reconciliado sin lanzar excepción
        result = link_authenticated_patient(payload=req, token_payload=token_payload)

        self.assertEqual(result["status"], "success")
        self.assertIn("Reconciliado", result["message"])

        # Verificar que rollback NO fue llamado (se evitó el ghost rollback)
        self.assertFalse(any("rollback-redeem" in url for url in post_calls))

    @patch("app.api.v1.patients.httpx.Client")
    def test_triggers_compensating_rollback_if_link_clinic_truly_fails(self, mock_client_cls):
        user_id = str(uuid.uuid4())
        patient_id = str(uuid.uuid4())
        target_clinic_id = str(uuid.uuid4())
        token_payload = {"sub": user_id, "role": "PATIENT"}

        mock_client = MagicMock()
        mock_client_cls.return_value.__enter__.return_value = mock_client

        mock_pat_resp = MagicMock(status_code=200)
        mock_pat_resp.json.return_value = {"id": patient_id, "clinic_id": None}
        mock_val_resp = MagicMock(status_code=200)
        mock_val_resp.json.return_value = {
            "status": "valid",
            "clinic_id": target_clinic_id,
            "clinic_name": "Clínica Bienestar Dental",
            "code_type": "INDIVIDUAL",
        }

        def mock_get(url, *args, **kwargs):
            if "internal/patients" in url:
                return mock_pat_resp
            return mock_val_resp

        mock_client.get.side_effect = mock_get

        mock_redeem_resp = MagicMock(status_code=200)
        mock_link_resp = MagicMock(status_code=500, text="Internal DB error")
        mock_link_resp.json.return_value = {"detail": "Internal DB error"}
        mock_rollback_resp = MagicMock(status_code=200)

        post_calls = []

        def mock_post(url, *args, **kwargs):
            post_calls.append(url)
            if "redeem" in url:
                return mock_redeem_resp
            if "link-clinic" in url:
                return mock_link_resp
            if "rollback-redeem" in url:
                return mock_rollback_resp
            return MagicMock(status_code=404)

        mock_client.post.side_effect = mock_post

        req = LinkPatientInvitationRequest(code="INV-FAILRECOVER")
        with self.assertRaises(HTTPException) as ctx:
            link_authenticated_patient(payload=req, token_payload=token_payload)

        self.assertEqual(ctx.exception.status_code, 500)
        self.assertIn("sin consumir su uso", ctx.exception.detail.lower())
        self.assertTrue(any("rollback-redeem" in call_url for call_url in post_calls))


if __name__ == "__main__":
    unittest.main()
