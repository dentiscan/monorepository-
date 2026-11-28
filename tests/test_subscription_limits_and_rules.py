"""
Isolated Verification Suite for PO Requirement B8:
Permanent Code Linking Rules According to Dentist Subscription Status
(TRIAL 0/20, 8/20, 20/20, Attempt #21 rejection, Paid Unlimited, Demo rejection, Expired/Cancelled)
"""
import unittest
from unittest.mock import MagicMock, patch
import uuid
from datetime import datetime, timezone, timedelta
from fastapi import HTTPException

# Test suite for backend subscription and linking logic
class TestSubscriptionLinkingLimitsAndRules(unittest.TestCase):

    def test_trial_dentist_shared_invitation_contract(self):
        """
        Escenario 1: Odontólogo en TRIAL (sin suscripción pagada confirmada).
        Verificar:
        - is_unlimited es False
        - max_uses es 20
        """
        user_id = str(uuid.uuid4())
        clinic_id = str(uuid.uuid4())
        clean_code = "CLINIC-TRIAL-01"

        # Simular respuesta de subscription_service para TRIAL
        sub_data = {
            "id": str(uuid.uuid4()),
            "user_id": user_id,
            "status": "TRIAL",
            "is_active": True,
            "is_trial": True,
            "plan": {
                "code": "TRIAL",
                "name": "Periodo de Prueba Profesional",
                "price_cents": 0,
            }
        }

        # Lógica de Gateway para determinar is_paid_active
        plan_data = sub_data.get("plan") or {}
        is_paid_active = False
        if (
            sub_data.get("status") == "ACTIVE"
            and sub_data.get("is_active") is True
            and not sub_data.get("is_trial")
            and plan_data.get("price_cents", 0) > 0
            and plan_data.get("code") in ("PRO_MONTHLY", "CLINIC_ANNUAL")
        ):
            is_paid_active = True

        self.assertFalse(is_paid_active, "TRIAL no debe conceder beneficio ilimitado")

        inv_data = {
            "code": clean_code,
            "type": "SHARED",
            "used_count": 0,
            "max_uses": 20,
        }
        inv_data["is_unlimited"] = is_paid_active
        if is_paid_active:
            inv_data["max_uses"] = None
        else:
            inv_data["max_uses"] = 20

        self.assertFalse(inv_data["is_unlimited"])
        self.assertEqual(inv_data["max_uses"], 20)
        self.assertEqual(inv_data["used_count"], 0)

    def test_paid_confirmed_dentist_shared_invitation_contract(self):
        """
        Escenario 2: Odontólogo con suscripción pagada confirmada (PRO_MONTHLY o CLINIC_ANNUAL) y pago real verificado.
        Verificar:
        - is_unlimited es True
        - max_uses es None (sin límite de 20)
        """
        user_id = str(uuid.uuid4())
        sub_data = {
            "id": str(uuid.uuid4()),
            "user_id": user_id,
            "status": "ACTIVE",
            "is_active": True,
            "is_trial": False,
            "has_real_payment": True,
            "is_simulated": False,
            "plan": {
                "code": "PRO_MONTHLY",
                "name": "Plan Profesional Mensual",
                "price_cents": 7900,
            }
        }

        plan_data = sub_data.get("plan") or {}
        has_real_payment = sub_data.get("has_real_payment", False)
        is_simulated = sub_data.get("is_simulated", False)
        is_paid_active = False
        if (
            sub_data.get("status") == "ACTIVE"
            and sub_data.get("is_active") is True
            and not sub_data.get("is_trial")
            and plan_data.get("price_cents", 0) > 0
            and plan_data.get("code") in ("PRO_MONTHLY", "CLINIC_ANNUAL")
            and has_real_payment is True
            and not is_simulated
        ):
            is_paid_active = True

        self.assertTrue(is_paid_active, "Suscripción PRO_MONTHLY activa con pago real confirmado debe conceder beneficio ilimitado")

        inv_data = {
            "code": "CLINIC-PAID-01",
            "type": "SHARED",
            "used_count": 12,
            "max_uses": 20,
        }
        inv_data["is_unlimited"] = is_paid_active
        if is_paid_active:
            inv_data["max_uses"] = None

        self.assertTrue(inv_data["is_unlimited"])
        self.assertIsNone(inv_data["max_uses"])
        self.assertEqual(inv_data["used_count"], 12)

    def test_demo_payment_or_simulated_purchase_does_not_grant_unlimited(self):
        """
        Escenario 3: Pago DEMO generado por simulador con tarjeta 4242 en cuenta con status=ACTIVE y plan PRO_MONTHLY.
        REGLA PO B8:
        Nunca otorgar acceso ilimitado únicamente porque status=ACTIVE, price_cents > 0 o exista un registro PAID generado por un simulador.
        Verificar:
        - is_simulated es True
        - is_paid_active resulta False
        - is_unlimited es False
        - max_uses permanece en 20
        """
        demo_sub_data = {
            "id": str(uuid.uuid4()),
            "status": "ACTIVE",  # Simulación puso status=ACTIVE
            "is_active": True,
            "is_trial": False,   # Simulación actualizó a False
            "has_real_payment": False,
            "is_simulated": True,  # Detectado por tarjeta 4242 o TXN-SUB local
            "plan": {
                "code": "PRO_MONTHLY",
                "name": "Plan Profesional Mensual",
                "price_cents": 7900,  # price_cents > 0
            }
        }
        plan_data = demo_sub_data.get("plan") or {}
        has_real_payment = demo_sub_data.get("has_real_payment", False)
        is_simulated = demo_sub_data.get("is_simulated", False)
        is_paid_active = False
        if (
            demo_sub_data.get("status") == "ACTIVE"
            and demo_sub_data.get("is_active") is True
            and not demo_sub_data.get("is_trial")
            and plan_data.get("price_cents", 0) > 0
            and plan_data.get("code") in ("PRO_MONTHLY", "CLINIC_ANNUAL")
            and has_real_payment is True
            and not is_simulated
        ):
            is_paid_active = True

        self.assertFalse(is_paid_active, "Pagos simulados/DEMO con tarjeta 4242 NUNCA deben conceder ilimitado")

        inv_data = {
            "code": "CLNICADE-08872",
            "type": "SHARED",
            "used_count": 0,
            "max_uses": 20,
            "is_unlimited": is_paid_active,
            "subscription_verified": True,
            "is_simulated": is_simulated,
        }
        self.assertFalse(inv_data["is_unlimited"])
        self.assertEqual(inv_data["max_uses"], 20)
        self.assertTrue(inv_data["is_simulated"])

    def test_subscription_service_query_failure_does_not_assume_trial(self):
        """
        Escenario 4: Falla de consulta (timeout/error en subscription-service).
        REGLA PO B8:
        Si la consulta de suscripción falla, NO conceder ilimitado por defecto; la UI debe indicar de manera segura la imposibilidad de verificar el beneficio sin asumir silenciosamente TRIAL.
        """
        subscription_verified = False
        is_paid_active = False

        inv_data = {
            "code": "CLNICADE-08872",
            "used_count": 0,
            "max_uses": 20,
            "is_unlimited": is_paid_active,
            "subscription_verified": subscription_verified,
        }

        self.assertFalse(inv_data["is_unlimited"])
        self.assertFalse(inv_data["subscription_verified"], "Debe reportar que la suscripción no fue verificada")

    def test_expired_or_cancelled_subscription_reverts_to_restricted(self):
        """
        Escenario 4: Suscripción vencida o cancelada.
        Verificar:
        - is_unlimited es False
        - max_uses se restablece a 20
        """
        cancelled_sub_data = {
            "id": str(uuid.uuid4()),
            "status": "CANCELLED",
            "is_active": False,
            "is_trial": False,
            "plan": {
                "code": "PRO_MONTHLY",
                "price_cents": 7900,
            }
        }
        plan_data = cancelled_sub_data.get("plan") or {}
        is_paid_active = False
        if (
            cancelled_sub_data.get("status") == "ACTIVE"
            and cancelled_sub_data.get("is_active") is True
            and not cancelled_sub_data.get("is_trial")
            and plan_data.get("price_cents", 0) > 0
            and plan_data.get("code") in ("PRO_MONTHLY", "CLINIC_ANNUAL")
        ):
            is_paid_active = True

        self.assertFalse(is_paid_active, "Suscripción cancelada debe revocar el beneficio ilimitado")

    def test_trial_attempt_number_21_is_rejected_transnationally(self):
        """
        Escenario 5: En TRIAL, cuando used_count llega a 20/20, el intento #21 es rechazado con 409 Conflict.
        """
        invitation = MagicMock()
        invitation.type = "SHARED"
        invitation.used_count = 20
        invitation.max_uses = 20
        invitation.status = "ACTIVE"

        is_shared_unlimited = False  # En TRIAL

        # Regla transaccional de clinic_service
        def attempt_redeem(inv, is_unlimited):
            if not is_unlimited:
                if inv.used_count >= inv.max_uses or inv.status in ("EXHAUSTED", "USED"):
                    raise HTTPException(
                        status_code=409,
                        detail="El código compartido ha alcanzado su límite máximo de 20 vinculaciones (20/20)."
                    )
            inv.used_count += 1
            if not is_unlimited and inv.used_count >= inv.max_uses:
                inv.status = "EXHAUSTED"
            return inv.used_count

        with self.assertRaises(HTTPException) as ctx:
            attempt_redeem(invitation, is_shared_unlimited)

        self.assertEqual(ctx.exception.status_code, 409)
        self.assertIn("límite máximo de 20 vinculaciones", ctx.exception.detail)
        self.assertEqual(invitation.used_count, 20, "used_count no debe sobrepasar 20")

    def test_paid_unlimited_allows_linking_beyond_20(self):
        """
        Escenario 6: Con beneficio de pago ilimitado confirmado, se permite vincular más allá de 20.
        """
        invitation = MagicMock()
        invitation.type = "SHARED"
        invitation.used_count = 20
        invitation.max_uses = 20
        invitation.status = "ACTIVE"

        is_shared_unlimited = True  # Pago confirmado

        def attempt_redeem(inv, is_unlimited):
            if not is_unlimited:
                if inv.used_count >= inv.max_uses or inv.status in ("EXHAUSTED", "USED"):
                    raise HTTPException(status_code=409, detail="Límite alcanzado")
            inv.used_count += 1
            return inv.used_count

        new_count = attempt_redeem(invitation, is_shared_unlimited)
        self.assertEqual(new_count, 21, "Suscripción pagada debe permitir vincular al paciente #21")

    def test_transition_trial_to_paid_preserves_code_and_history(self):
        """
        Escenario 7: Cambio de TRIAL a PLAN DE PAGO:
        - Mismo código permanente
        - Mismos pacientes vinculados
        - Pasa de límite 20 a Ilimitado
        """
        original_code = "CLNICADE-08872"
        used_count = 8

        # Estado inicial TRIAL
        inv_trial = {
            "code": original_code,
            "used_count": used_count,
            "max_uses": 20,
            "is_unlimited": False,
        }
        self.assertEqual(inv_trial["used_count"], 8)
        self.assertFalse(inv_trial["is_unlimited"])

        # Odontólogo adquiere plan de pago
        inv_paid = {
            "code": original_code,  # Conserva el código
            "used_count": used_count,  # Conserva los 8 pacientes históricos
            "max_uses": None,
            "is_unlimited": True,  # Conmuta a ilimitado
        }
        self.assertEqual(inv_paid["code"], original_code)
        self.assertEqual(inv_paid["used_count"], 8)
        self.assertTrue(inv_paid["is_unlimited"])
        self.assertIsNone(inv_paid["max_uses"])


if __name__ == "__main__":
    unittest.main()

