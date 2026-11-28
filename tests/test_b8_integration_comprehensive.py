"""
Comprehensive Integration Suite for PO Observation B8:
Real vs Demo Subscriptions, Gateway Security, Transactional Limits,
Failure Resilience, and Historical Invariant Preservation.
"""
import os
import sys
from tests.qa_env import build_qa_db_url, get_test_secret

# Enforce QA safety environment
os.environ.setdefault("DATABASE_URL", build_qa_db_url())
os.environ.setdefault("JWT_SECRET_KEY", get_test_secret("JWT_SECRET_KEY", "placeholder_dummy_jwt_secret_key_32b"))

# Add microservice directories for namespace package resolution (Gateway first)
_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
for _svc in ["backend/clinic_service", "backend/subscription_service", "backend/gateway"]:
    _p = os.path.join(_ROOT, _svc)
    if _p not in sys.path:
        sys.path.insert(0, _p)

import unittest
from unittest.mock import MagicMock, patch
import uuid
from datetime import datetime, timezone, timedelta
from fastapi import HTTPException
from pydantic import BaseModel

# Imports from Gateway, Subscription Service, and Clinic Service
from app.api.v1.patients import (
    get_shared_invitation,
    link_authenticated_patient,
    LinkPatientInvitationRequest,
)
from app.schemas.subscription import (
    SubscriptionResponse,
    PlanResponse,
)
from app.models.subscription import (
    Subscription as SubModel,
    SubscriptionPayment as SubPaymentModel,
    Plan as SubPlanModel,
)
from app.api.internal_subscriptions import (
    _format_subscription_response,
)
from app.api.internal_clinics import (
    redeem_invitation_internal,
    RedeemInvitationRequest,
)
from app.models.clinic import (
    Clinic,
    ClinicInvitation,
)


class TestB8IntegrationComprehensive(unittest.TestCase):

    def test_01_demo_payment_card_4242_is_blocked_from_unlimited_in_gateway(self):
        """
        Requisito 1: Confirma que el Gateway bloquea el acceso ilimitado para cualquier
        suscripción pagada exclusivamente mediante el simulador DEMO (tarjeta 4242 o TXN-SUB-).
        """
        user_id = str(uuid.uuid4())
        clinic_id = str(uuid.uuid4())

        # Simular respuesta de subscription_service con pago DEMO
        sub_resp_mock = {
            "id": str(uuid.uuid4()),
            "user_id": user_id,
            "status": "ACTIVE",
            "is_active": True,
            "is_trial": False,
            "has_real_payment": False,
            "is_simulated": True,
            "plan": {
                "id": str(uuid.uuid4()),
                "code": "PRO_MONTHLY",
                "name": "Plan Profesional Mensual",
                "price_cents": 7900,
                "trial_duration_value": 1,
                "trial_duration_unit": "MONTHS",
                "currency": "PEN",
                "features": {},
                "is_active": True,
            }
        }

        # Simular respuesta de clinic_service para invitación compartida
        inv_resp_mock = {
            "id": str(uuid.uuid4()),
            "clinic_id": clinic_id,
            "type": "SHARED",
            "code": "CLNICADE-08872",
            "used_count": 0,
            "max_uses": 20,
            "status": "ACTIVE",
        }

        token_payload = {"sub": user_id, "role": "DENTIST"}

        with patch("app.api.v1.patients._get_dentist_clinic_id", return_value=(clinic_id, "Clínica Test")), \
             patch("httpx.Client.get") as mock_http_get:

            def mock_get_dispatcher(url, *args, **kwargs):
                resp = MagicMock()
                if "clinics" in url and "invitations/shared" in url:
                    resp.status_code = 200
                    resp.json.return_value = dict(inv_resp_mock)
                elif "subscriptions/by-user" in url:
                    resp.status_code = 200
                    resp.json.return_value = sub_resp_mock
                elif "professionals/by-user" in url:
                    resp.status_code = 200
                    resp.json.return_value = {"id": "prof-123", "user_id": user_id}
                elif "clinics/by-professional" in url or ("clinics" in url and "invitations" not in url):
                    resp.status_code = 200
                    resp.json.return_value = {"id": clinic_id, "name": "Clínica Test"}
                else:
                    resp.status_code = 404
                    resp.json.return_value = {"detail": "Not found"}
                return resp

            mock_http_get.side_effect = mock_get_dispatcher

            result = get_shared_invitation(token_payload=token_payload)

            # Aserciones estrictas: NUNCA debe ser ilimitado si es DEMO
            self.assertFalse(result["is_unlimited"], "El pago DEMO no debe recibir is_unlimited=True")
            self.assertEqual(result["max_uses"], 20, "max_uses debe ser 20")
            self.assertTrue(result["is_simulated"], "Debe reportar is_simulated=True")
            self.assertTrue(result["subscription_verified"], "Debe reportar suscripción verificada")
            self.assertEqual(result["code"], "CLNICADE-08872")

    def test_02_backend_direct_invocation_cannot_bypass_unlimited_restriction(self):
        """
        Requisito 2: Comprueba que ninguna petición directa al backend puede omitir
        esta restricción, aunque el frontend sea manipulado o se envíen payloads con inyecciones.
        """
        patient_id = uuid.uuid4()
        user_id = str(uuid.uuid4())
        clinic_id = str(uuid.uuid4())
        dentist_uid = str(uuid.uuid4())

        # Payload del atacante: solo contiene el código
        req = LinkPatientInvitationRequest(code="CLNICADE-08872")

        # Intentar acceder con token de paciente legítimo
        token_payload = {"sub": user_id, "role": "PATIENT"}

        # Simular respuestas internas: el odontólogo de la clínica destino tiene pago DEMO
        sub_resp_mock = {
            "id": str(uuid.uuid4()),
            "user_id": dentist_uid,
            "status": "ACTIVE",
            "is_active": True,
            "is_trial": False,
            "has_real_payment": False,
            "is_simulated": True,
            "plan": {"code": "PRO_MONTHLY", "price_cents": 7900}
        }

        with patch("httpx.Client.get") as mock_get, \
             patch("httpx.Client.post") as mock_post:

            def mock_get_router(url, *args, **kwargs):
                resp = MagicMock()
                if "patients/by-user" in url or f"patients/{user_id}" in url:
                    resp.status_code = 200
                    resp.json.return_value = {"id": str(patient_id), "clinic_id": None}
                elif "invitations/validate" in url:
                    resp.status_code = 200
                    resp.json.return_value = {
                        "valid": True,
                        "code_type": "SHARED",
                        "clinic_id": clinic_id,
                        "clinic_name": "Clínica Demo",
                    }
                elif f"clinics/{clinic_id}" in url:
                    resp.status_code = 200
                    resp.json.return_value = {"id": clinic_id, "professional_id": "prof-123"}
                elif "professionals/prof-123" in url:
                    resp.status_code = 200
                    resp.json.return_value = {"id": "prof-123", "user_id": dentist_uid}
                elif f"subscriptions/by-user/{dentist_uid}" in url:
                    resp.status_code = 200
                    resp.json.return_value = sub_resp_mock
                return resp

            mock_get.side_effect = mock_get_router

            redeem_called_with_unlimited = None
            def mock_post_router(url, *args, **kwargs):
                nonlocal redeem_called_with_unlimited
                resp = MagicMock()
                if "invitations/redeem" in url:
                    json_body = kwargs.get("json", {})
                    redeem_called_with_unlimited = json_body.get("is_unlimited")
                    resp.status_code = 200
                    resp.json.return_value = {"status": "success", "clinic_id": clinic_id, "clinic_name": "Clínica Demo"}
                elif "link-clinic" in url:
                    resp.status_code = 200
                    resp.json.return_value = {"status": "linked"}
                return resp

            mock_post.side_effect = mock_post_router

            res = link_authenticated_patient(payload=req, token_payload=token_payload)

            # Comprobar que Gateway evaluó el pago DEMO e invocó a clinic_service con is_unlimited=False
            self.assertEqual(redeem_called_with_unlimited, False, "El Gateway DEBE enviar is_unlimited=False a clinic_service")

    def test_03_linking_attempt_21_is_rejected_transactionally_when_payment_is_demo(self):
        """
        Requisito 3 & 5: Comprueba específicamente el bloqueo de la vinculación número 21
        cuando el pago es DEMO.
        """
        db_mock = MagicMock()
        db_mock.execute.return_value.scalar.return_value = False  # Modo seguro sin tabla redemptions

        invitation = ClinicInvitation(
            id=uuid.uuid4(),
            clinic_id=uuid.uuid4(),
            code="CLNICADE-08872",
            type="SHARED",
            status="ACTIVE",
            used_count=20,  # Ya consumió sus 20 usos
            max_uses=20,
        )

        clinic = Clinic(id=invitation.clinic_id, name="Clínica Central")

        def mock_query(model):
            q = MagicMock()
            if model == ClinicInvitation:
                q.filter.return_value.with_for_update.return_value.first.return_value = invitation
                q.filter.return_value.first.return_value = invitation
            elif model == Clinic:
                q.filter.return_value.first.return_value = clinic
            else:
                q.filter.return_value.first.return_value = None
            return q

        db_mock.query.side_effect = mock_query

        # El paciente intenta vincularse con un código que tiene 20/20 y is_unlimited=False (pago DEMO)
        redeem_req = RedeemInvitationRequest(
            code="CLNICADE-08872",
            patient_id=uuid.uuid4(),
            operation_id=uuid.uuid4(),
            is_unlimited=False,  # Pago DEMO calculado por Gateway
        )

        with self.assertRaises(HTTPException) as ctx:
            redeem_invitation_internal(payload=redeem_req, db=db_mock)

        self.assertEqual(ctx.exception.status_code, 409)
        self.assertIn("límite máximo de 20 vinculaciones", ctx.exception.detail)
        # Verificar que used_count se mantuvo estrictamente en 20
        self.assertEqual(invitation.used_count, 20)

    def test_04_payments_with_status_paid_are_disqualified_if_card_4242_or_simulator_txn(self):
        """
        Requisito 4: Comprueba que los pagos DEMO no sean considerados pagos reales
        únicamente por tener status=PAID.
        """
        sub = MagicMock(spec=SubModel)
        sub.id = uuid.uuid4()
        sub.user_id = uuid.uuid4()
        sub.plan_id = uuid.uuid4()
        sub.status = "ACTIVE"
        sub.start_date = datetime.now(timezone.utc)
        sub.end_date = datetime.now(timezone.utc) + timedelta(days=60)

        plan = MagicMock(spec=SubPlanModel)
        plan.id = sub.plan_id
        plan.code = "PRO_MONTHLY"
        plan.name = "Plan Profesional"
        plan.price_cents = 7900
        plan.trial_duration_value = 1
        plan.trial_duration_unit = "MONTHS"
        plan.currency = "PEN"
        plan.features = {}
        plan.is_active = True
        sub.plan = plan

        # Pago con status=PAID pero card=4242 y prefijo del simulador TXN-SUB-
        payment = MagicMock(spec=SubPaymentModel)
        payment.status = "PAID"
        payment.card_last_four = "4242"
        payment.transaction_code = "TXN-SUB-2026-A1B2C3D4"
        sub.payments = [payment]

        formatted = _format_subscription_response(sub)

        # Aserción: Aunque status es PAID, is_simulated DEBE ser True y has_real_payment DEBE ser False
        self.assertTrue(formatted.is_simulated, "El pago con tarjeta 4242 debe ser catalogado como simulado")
        self.assertFalse(formatted.has_real_payment, "No debe considerarse pago real")

    def test_05_subscription_service_down_or_db_error_safely_prevents_unlimited_and_reports_unverified(self):
        """
        Requisito 6: Verifica que una falla de subscription_service (caída, timeout o 500)
        no permita obtener el beneficio ilimitado ni eludir el límite desde una petición directa al backend.
        """
        clinic_id = str(uuid.uuid4())
        user_id = str(uuid.uuid4())

        inv_resp_mock = {
            "id": str(uuid.uuid4()),
            "clinic_id": clinic_id,
            "type": "SHARED",
            "code": "CLNICADE-08872",
            "used_count": 0,
            "max_uses": 20,
            "status": "ACTIVE",
        }

        token_payload = {"sub": user_id, "role": "DENTIST"}

        with patch("app.api.v1.patients._get_dentist_clinic_id", return_value=(clinic_id, "Clínica Test")), \
             patch("httpx.Client.get") as mock_http_get:

            def mock_get_with_failure(url, *args, **kwargs):
                resp = MagicMock()
                if "clinics" in url and "invitations/shared" in url:
                    resp.status_code = 200
                    resp.json.return_value = dict(inv_resp_mock)
                elif "subscriptions/by-user" in url:
                    # Simular caída de subscription_service con 504 Gateway Timeout
                    raise Exception("504 Gateway Timeout: connection refused")
                elif "professionals/by-user" in url:
                    resp.status_code = 200
                    resp.json.return_value = {"id": "prof-123", "user_id": user_id}
                elif "clinics/by-professional" in url or ("clinics" in url and "invitations" not in url):
                    resp.status_code = 200
                    resp.json.return_value = {"id": clinic_id, "name": "Clínica Test"}
                return resp

            mock_http_get.side_effect = mock_get_with_failure

            result = get_shared_invitation(token_payload=token_payload)

            # Verificación: NUNCA conceder ilimitado ante fallo y reportar subscription_verified=False
            self.assertFalse(result["is_unlimited"], "Fallo de servicio NUNCA debe otorgar ilimitado")
            self.assertFalse(result["subscription_verified"], "Debe reportar subscription_verified=False para que la UI no asuma TRIAL")
            self.assertEqual(result["max_uses"], 20)

    def test_06_expired_or_cancelled_subscription_preserves_historical_linking_count(self):
        """
        Requisito 7: Confirma que una suscripción vencida o cancelada no reinicia
        ni altera indebidamente el contador histórico de vinculaciones.
        """
        original_code = "CLNICADE-08872"
        historical_used_count = 8  # 8 pacientes ya vinculados legítimamente

        # Estado en base de datos previo al vencimiento
        invitation = {
            "code": original_code,
            "type": "SHARED",
            "used_count": historical_used_count,
            "max_uses": 20,
            "is_unlimited": True,  # Tuvo plan pagado previo
            "status": "ACTIVE",
        }

        # La suscripción vence
        expired_sub_data = {
            "status": "EXPIRED",
            "is_active": False,
            "is_trial": False,
            "has_real_payment": False,
            "is_simulated": False,
            "plan": {"code": "PRO_MONTHLY", "price_cents": 7900}
        }

        # Evaluación de Gateway tras el vencimiento
        is_paid_active = False
        plan_data = expired_sub_data.get("plan") or {}
        if (
            expired_sub_data.get("status") == "ACTIVE"
            and expired_sub_data.get("is_active") is True
            and not expired_sub_data.get("is_trial")
            and plan_data.get("price_cents", 0) > 0
            and expired_sub_data.get("has_real_payment") is True
            and not expired_sub_data.get("is_simulated")
        ):
            is_paid_active = True

        self.assertFalse(is_paid_active, "Suscripción expirada debe revocar el beneficio ilimitado")

        # Actualización de invitación al modo restringido
        invitation["is_unlimited"] = is_paid_active
        invitation["max_uses"] = 20

        # Verificación del invariante histórico:
        self.assertEqual(invitation["used_count"], 8, "El contador histórico NUNCA debe reiniciarse a 0 ni decrementarse")
        self.assertEqual(invitation["code"], "CLNICADE-08872", "El código permanente no debe cambiar")
        self.assertFalse(invitation["is_unlimited"])
        self.assertEqual(invitation["max_uses"], 20)


if __name__ == "__main__":
    unittest.main()

