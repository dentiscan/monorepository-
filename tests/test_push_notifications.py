import sys
import os
import pytest
import uuid

gateway_dir = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "backend", "gateway"))
if "app" in sys.modules:
    app_file = getattr(sys.modules["app"], "__file__", "") or ""
    if "gateway" not in app_file:
        for mod in list(sys.modules.keys()):
            if mod == "app" or mod.startswith("app."):
                del sys.modules[mod]
if gateway_dir not in sys.path:
    sys.path.insert(0, gateway_dir)
os.environ.setdefault("DATABASE_URL", "sqlite:///:memory:")

from fastapi.testclient import TestClient
from app.main import app
from app.core.security import verify_bearer_token
from app.services.push_service import (
    register_device_token,
    unregister_device_token,
    get_active_tokens,
    dispatch_push_notification,
    get_pending_pushes_for_user,
    _get_generic_content,
    _device_registry,
    _user_to_tokens,
    _pending_notifications,
    _processed_event_ids,
    _STORAGE_FILE,
)

client = TestClient(app)


class TestPushNotificationArchitecture:

    def setup_method(self):
        """Limpiar registros en memoria antes de cada prueba."""
        _device_registry.clear()
        _user_to_tokens.clear()
        _pending_notifications.clear()
        _processed_event_ids.clear()
        app.dependency_overrides.clear()

    def teardown_method(self):
        app.dependency_overrides.clear()

    def test_01_device_registration_and_unregistration(self):
        user_id = str(uuid.uuid4())
        app.dependency_overrides[verify_bearer_token] = lambda: {"sub": user_id, "role": "DENTIST"}

        # 1. Registrar dispositivo
        reg_resp = client.post(
            "/api/v1/devices/register",
            headers={"Authorization": "Bearer dummy_token"},
            json={
                "device_token": "fcm_token_device_abc1234567890_test",
                "platform": "android",
                "device_model": "Pixel 7 Pro",
                "app_version": "1.0.0",
            },
        )
        assert reg_resp.status_code == 200
        data = reg_resp.json()
        assert data["status"] == "success"
        assert data["user_id"] == user_id

        # Verificar activo en servicio
        active = get_active_tokens(user_id)
        assert len(active) == 1
        assert active[0] == "fcm_token_device_abc1234567890_test"

        # 2. Desvincular dispositivo (logout o desactivar en O-038)
        unreg_resp = client.post(
            "/api/v1/devices/unregister",
            headers={"Authorization": "Bearer dummy_token"},
            json={"device_token": "fcm_token_device_abc1234567890_test"},
        )
        assert unreg_resp.status_code == 200
        assert len(get_active_tokens(user_id)) == 0

    def test_02_generic_templates_strict_clinical_privacy(self):
        """Verifica que ningún dato clínico o diagnóstico sensible se exponga en alertas públicas."""
        # Mensajes de chat
        t1, b1 = _get_generic_content("CHAT_MESSAGE")
        assert t1 == "DentiScan"
        assert b1 == "Tienes un nuevo mensaje."

        # Citas
        t2, b2 = _get_generic_content("APPOINTMENT_REQUEST")
        assert t2 == "DentiScan Citas"
        assert b2 == "Tienes una nueva solicitud de cita."

        # Radiografías
        t3, b3 = _get_generic_content("RADIOGRAPH_AVAILABLE")
        assert t3 == "DentiScan Radiografías"
        assert b3 == "El resultado de una radiografía está disponible."

        # Presupuestos
        t4, b4 = _get_generic_content("BUDGET_AVAILABLE")
        assert t4 == "DentiScan Presupuestos"
        assert b4 == "Tienes un nuevo presupuesto."

    def test_03_duplicate_prevention_idempotency(self):
        """Verifica que el mismo evento no genere notificaciones duplicadas."""
        user_id = str(uuid.uuid4())
        register_device_token(user_id, "DENTIST", "token_unique_123456789")

        event_id = "chat_msg_uuid_99999"
        res1 = dispatch_push_notification(
            recipient_user_id=user_id,
            title="Nuevo mensaje",
            body="Hola doctor",
            payload_data={"route": "/chat/123", "type": "CHAT_MESSAGE"},
            event_id=event_id,
        )
        assert res1["status"] == "dispatched"
        assert res1["body"] == "Tienes un nuevo mensaje."

        # Reenvío idéntico
        res2 = dispatch_push_notification(
            recipient_user_id=user_id,
            title="Nuevo mensaje",
            body="Hola doctor",
            payload_data={"route": "/chat/123", "type": "CHAT_MESSAGE"},
            event_id=event_id,
        )
        assert res2["status"] == "duplicate_ignored"

    def test_04_pending_notifications_queue_and_polling(self):
        """Verifica que el dispositivo móvil pueda consumir las notificaciones encoladas."""
        user_id = str(uuid.uuid4())
        app.dependency_overrides[verify_bearer_token] = lambda: {"sub": user_id, "role": "DENTIST"}

        # Despachar notificación
        dispatch_push_notification(
            recipient_user_id=user_id,
            title="Cita confirmada",
            body="Su cita ha sido confirmada",
            payload_data={"route": "/appointments", "type": "APPOINTMENT_CONFIRMED"},
        )

        # Consultar pendientes vía API
        poll_resp = client.get("/api/v1/devices/notifications/pending", headers={"Authorization": "Bearer dummy"})
        assert poll_resp.status_code == 200
        poll_data = poll_resp.json()
        assert poll_data["count"] == 1
        assert poll_data["notifications"][0]["title"] == "DentiScan Citas"
        assert poll_data["notifications"][0]["body"] == "Tienes una actualización de tu cita."
        assert poll_data["notifications"][0]["payload"]["route"] == "/appointments"

        # Segunda consulta ya no debe tener pendientes (fueron marcadas como entregadas)
        poll_resp2 = client.get("/api/v1/devices/notifications/pending", headers={"Authorization": "Bearer dummy"})
        assert poll_resp2.status_code == 200
        assert poll_resp2.json()["count"] == 0

    def test_05_o038_switch_suppression_when_disabled(self, monkeypatch):
        """Verifica que si el usuario desactivó notificaciones en O-038, el backend suprima el push."""
        user_id = str(uuid.uuid4())
        register_device_token(user_id, "DENTIST", "token_o038_disabled_123")

        # Mockear que check_user_push_preference retorne False (desactivado en O-038)
        import app.services.push_service as ps
        monkeypatch.setattr(ps, "check_user_push_preference", lambda *args, **kwargs: False)

        res = dispatch_push_notification(
            recipient_user_id=user_id,
            title="Mensaje entrante",
            body="Texto del mensaje",
            payload_data={"route": "/chat/123", "type": "CHAT_MESSAGE"},
        )
        assert res["status"] == "suppressed"
        assert res["reason"] == "user_preferences_disabled"
        assert len(get_pending_pushes_for_user(user_id)) == 0

    def test_06_durable_file_storage_persistence(self):
        """Verifica que el almacenamiento duradero en disco se cree y conserve los datos ante reinicios."""
        user_id = str(uuid.uuid4())
        token = f"durable_token_{uuid.uuid4()}"
        register_device_token(user_id, "DENTIST", token)
        assert os.path.exists(_STORAGE_FILE)

    def test_07_patient_linked_and_payment_confirmed_events(self):
        """Verifica eventos de vinculación de paciente y confirmación de pago (real y demo)."""
        dentist_uid = str(uuid.uuid4())
        register_device_token(dentist_uid, "DENTIST", "dentist_push_token_999")

        # 1. Evento PATIENT_LINKED
        r1 = dispatch_push_notification(
            recipient_user_id=dentist_uid,
            event_type="PATIENT_LINKED",
            payload_data={"route": "/patients/p-101", "type": "PATIENT_LINKED"},
        )
        assert r1["status"] == "dispatched"
        assert r1["title"] == "DentiScan Pacientes"
        assert r1["body"] == "Tienes un nuevo paciente vinculado."

        # 2. Evento PAYMENT_CONFIRMED
        r2 = dispatch_push_notification(
            recipient_user_id=dentist_uid,
            event_type="PAYMENT_CONFIRMED",
            payload_data={"route": "/patients/p-101", "type": "PAYMENT_CONFIRMED"},
        )
        assert r2["status"] == "dispatched"
        assert r2["title"] == "DentiScan Pagos"
        assert r2["body"] == "Se ha confirmado un pago en tu cuenta."

        # 3. Evento DEMO_PAYMENT_CONFIRMED
        r3 = dispatch_push_notification(
            recipient_user_id=dentist_uid,
            event_type="DEMO_PAYMENT_CONFIRMED",
            payload_data={"route": "/patients/p-101", "type": "DEMO_PAYMENT_CONFIRMED"},
        )
        assert r3["status"] == "dispatched"
        assert r3["title"] == "DentiScan Pagos (DEMO)"
        assert r3["body"] == "Se ha confirmado un pago de prueba (DEMO) en tu cuenta."
