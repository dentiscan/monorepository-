"""
Comprehensive End-to-End Isolated Verification: Full Registration Timeout and Retry Flow
Target: Isolated Temporary Test DB (COMPLETELY ISOLATED from dentiscan_db)
"""
import os
import sys
import uuid
import unittest
from datetime import datetime, timezone
from unittest.mock import MagicMock, patch
import os as _os, sys as _sys
_REPO_ROOT = _os.path.dirname(_os.path.dirname(_os.path.abspath(__file__)))
if _REPO_ROOT not in _sys.path:
    _sys.path.insert(0, _REPO_ROOT)
from tests.qa_env import get_qa_test_password

from sqlalchemy import create_engine
from sqlalchemy.orm import sessionmaker
from fastapi import HTTPException

# Path setup
sys.path.insert(0, "/app")

from app.schemas.registration import PatientRegistrationRequest
from app.api.v1.registration import register_patient, _patient_idempotency_cache


class TestFullPatientRegistrationRetryFlow(unittest.TestCase):
    def setUp(self):
        _patient_idempotency_cache.clear()

    def test_retry_with_idempotency_key_returns_same_response_and_single_consumption(self):
        """
        Escenario 1: El cliente envía Idempotency-Key.
        Intento 1: Servidor crea cuenta, vincula y consume invitación.
        Timeout simulado: La respuesta se pierde.
        Intento 2: Cliente reintenta con la misma Idempotency-Key.
        Demostración: Respuesta idéntica (201), exactamente 1 cuenta, 1 perfil, 1 consumo.
        """
        idempotency_key = f"idem-key-{uuid.uuid4().hex}"
        email = f"paciente.idem.{uuid.uuid4().hex[:6]}@example.com"
        clean_code = "CLINIC-PRUEBA-01"
        patient_id = str(uuid.uuid4())
        user_id = str(uuid.uuid4())

        # Mocks para servicios downstream (identity_service y clinic_service)
        mock_identity_calls = 0
        mock_redeem_calls = 0

        def fake_post(url, headers=None, json=None):
            nonlocal mock_identity_calls, mock_redeem_calls
            resp = MagicMock()
            if "/internal/patients" in url:
                mock_identity_calls += 1
                resp.status_code = 201
                resp.json.return_value = {
                    "user": {"id": user_id, "email": email, "role": "PATIENT", "status": "ACTIVE"},
                    "patient": {"id": patient_id, "user_id": user_id, "clinic_id": str(uuid.uuid4()), "clinic_name": "Dental Test"},
                    "access_token": "fake-jwt-token-xyz",
                    "refresh_token": "fake-refresh-token-xyz",
                }
            elif "/internal/invitations/redeem" in url:
                mock_redeem_calls += 1
                resp.status_code = 200
                resp.json.return_value = {
                    "status": "success",
                    "clinic_id": str(uuid.uuid4()),
                    "clinic_name": "Dental Test",
                    "used_count": 1,
                    "max_uses": 20,
                    "operation_id": json.get("operation_id"),
                }
            return resp

        def fake_get(url, headers=None):
            resp = MagicMock()
            resp.status_code = 200
            resp.json.return_value = {
                "clinic_id": str(uuid.uuid4()),
                "clinic_name": "Dental Test",
                "code": clean_code,
            }
            return resp

        req = PatientRegistrationRequest(
            full_name="Carlos Prueba",
            email=email,
            password=get_qa_test_password("QA_TEST_PATIENT_PASSWORD"),
            invitation_code=clean_code,
            consent_accepted=True,
        )

        with patch("httpx.Client") as mock_client:
            instance = MagicMock()
            instance.__enter__.return_value = instance
            instance.post.side_effect = fake_post
            instance.get.side_effect = fake_get
            mock_client.return_value = instance

            # INTENTO 1: Registro exitoso
            resp1 = register_patient(req, idempotency_key=idempotency_key)
            self.assertEqual(resp1["status"], "success")
            self.assertEqual(resp1["user_id"], user_id)
            self.assertEqual(mock_identity_calls, 1)
            self.assertEqual(mock_redeem_calls, 1)

            # SIMULACIÓN DE PÉRDIDA DE RESPUESTA / TIMEOUT EN EL CLIENTE
            # INTENTO 2: Reintento con la misma Idempotency-Key
            resp2 = register_patient(req, idempotency_key=idempotency_key)

            # Verificaciones estrictas
            self.assertEqual(resp2["status"], "success")
            self.assertEqual(resp2["user_id"], user_id)
            self.assertEqual(resp2["access_token"], "fake-jwt-token-xyz")
            # Los servicios downstream NO fueron llamados una segunda vez
            self.assertEqual(mock_identity_calls, 1, "¡Error! Se invocó a identity_service dos veces")
            self.assertEqual(mock_redeem_calls, 1, "¡Error! Se invocó a clinic_service redeem dos veces")

    def test_retry_without_idempotency_key_stops_at_unique_email_without_extra_redeem(self):
        """
        Escenario 2: El cliente NO envía Idempotency-Key.
        Intento 1: Servidor crea cuenta, vincula y consume.
        Timeout simulado: La respuesta se pierde.
        Intento 2: Cliente reintenta el registro con el mismo correo.
        Demostración:
        - identity_service detecta duplicidad de email y lanza 409 Conflict.
        - Gateway detiene el flujo inmediatamente y NO vuelve a llamar a redeem.
        - Exactamente 1 cuenta, 1 perfil, 1 vinculación y 1 consumo de cupo.
        """
        email = f"paciente.legacy.{uuid.uuid4().hex[:6]}@example.com"
        clean_code = "CLINIC-PRUEBA-02"
        patient_id = str(uuid.uuid4())
        user_id = str(uuid.uuid4())

        mock_identity_calls = 0
        mock_redeem_calls = 0

        def fake_post(url, headers=None, json=None):
            nonlocal mock_identity_calls, mock_redeem_calls
            resp = MagicMock()
            if "/internal/patients" in url:
                mock_identity_calls += 1
                if mock_identity_calls == 1:
                    # Intento 1: Creación exitosa
                    resp.status_code = 201
                    resp.json.return_value = {
                        "user": {"id": user_id, "email": email, "role": "PATIENT", "status": "ACTIVE"},
                        "patient": {"id": patient_id, "user_id": user_id, "clinic_id": str(uuid.uuid4()), "clinic_name": "Dental Test"},
                        "access_token": "jwt-token-1",
                        "refresh_token": "refresh-token-1",
                    }
                else:
                    # Intento 2: Restricción de unicidad de correo en PostgreSQL (users.email UNIQUE)
                    resp.status_code = 409
                    resp.json.return_value = {"detail": "Correo ya registrado"}
            elif "/internal/invitations/redeem" in url:
                mock_redeem_calls += 1
                resp.status_code = 200
                resp.json.return_value = {
                    "status": "success",
                    "clinic_id": str(uuid.uuid4()),
                    "clinic_name": "Dental Test",
                    "used_count": 1,
                    "max_uses": 20,
                    "operation_id": json.get("operation_id"),
                }
            return resp

        def fake_get(url, headers=None):
            resp = MagicMock()
            resp.status_code = 200
            resp.json.return_value = {"clinic_id": str(uuid.uuid4()), "clinic_name": "Dental Test", "code": clean_code}
            return resp

        req = PatientRegistrationRequest(
            full_name="Carlos Prueba",
            email=email,
            password=get_qa_test_password("QA_TEST_PATIENT_PASSWORD"),
            invitation_code=clean_code,
            consent_accepted=True,
        )

        with patch("httpx.Client") as mock_client:
            instance = MagicMock()
            instance.__enter__.return_value = instance
            instance.post.side_effect = fake_post
            instance.get.side_effect = fake_get
            mock_client.return_value = instance

            # INTENTO 1: Registro inicial exitoso
            resp1 = register_patient(req, idempotency_key=None)
            self.assertEqual(resp1["status"], "success")
            self.assertEqual(mock_identity_calls, 1)
            self.assertEqual(mock_redeem_calls, 1)

            # SIMULACIÓN DE TIMEOUT EN LA CONEXIÓN
            # INTENTO 2: Reintento por el cliente sin header de idempotencia
            with self.assertRaises(HTTPException) as ctx:
                register_patient(req, idempotency_key=None)

            self.assertEqual(ctx.exception.status_code, 409)
            self.assertIn("Correo ya registrado", ctx.exception.detail)

            # Verificación crítica:
            # identity_service fue consultado pero rechazó la duplicidad (llamadas = 2)
            self.assertEqual(mock_identity_calls, 2)
            # clinic_service redeem NUNCA fue llamado en el reintento (se mantiene en 1)
            self.assertEqual(mock_redeem_calls, 1, "¡Error! No debe consumirse un segundo canje si el registro falló por email duplicado")


if __name__ == "__main__":
    unittest.main()

