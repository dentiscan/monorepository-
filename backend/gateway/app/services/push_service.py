import os
import json
import uuid
import logging
from typing import Optional, List, Dict, Any, Set
from datetime import datetime, timezone
import threading
import httpx
from app.core.config import settings

logger = logging.getLogger("dentiscan.push_service")

# Lock para operaciones seguras entre hilos
_lock = threading.Lock()

# Archivo de persistencia local duradera (asegura recuperación ante reinicio sin requerir migración DB prematura)
_STORAGE_DIR = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "data")
_STORAGE_FILE = os.path.join(_STORAGE_DIR, "device_tokens_store.json")

# Registro en memoria con respaldo persistente
# Token -> device_info
_device_registry: Dict[str, Dict[str, Any]] = {}
# Mapeo: user_id -> set de tokens activos
_user_to_tokens: Dict[str, Set[str]] = {}
# Cola de salida de notificaciones: user_id -> list de eventos
_pending_notifications: Dict[str, List[Dict[str, Any]]] = {}
# Set de IDs de eventos procesados para idempotencia estricta
_processed_event_ids: Set[str] = set()

# Plantillas de notificaciones predefinidas y genéricas (Protección clínica estricta, sin listas negras)
GENERIC_NOTIFICATION_TEMPLATES: Dict[str, Dict[str, str]] = {
    "CHAT_MESSAGE": {
        "title": "DentiScan",
        "body": "Tienes un nuevo mensaje.",
    },
    "NEW_MESSAGE": {
        "title": "DentiScan",
        "body": "Tienes un nuevo mensaje.",
    },
    "APPOINTMENT_REQUEST": {
        "title": "DentiScan Citas",
        "body": "Tienes una nueva solicitud de cita.",
    },
    "APPOINTMENT_CONFIRMED": {
        "title": "DentiScan Citas",
        "body": "Tienes una actualización de tu cita.",
    },
    "APPOINTMENT_RESCHEDULED": {
        "title": "DentiScan Citas",
        "body": "Tienes una actualización de tu cita.",
    },
    "RADIOGRAPH_AVAILABLE": {
        "title": "DentiScan Radiografías",
        "body": "El resultado de una radiografía está disponible.",
    },
    "BUDGET_AVAILABLE": {
        "title": "DentiScan Presupuestos",
        "body": "Tienes un nuevo presupuesto.",
    },
    "BUDGET_APPROVED": {
        "title": "DentiScan Presupuestos",
        "body": "Tienes una actualización de presupuesto.",
    },
    "CLINICAL_ORDER": {
        "title": "DentiScan Notificaciones",
        "body": "Tienes una nueva orden clínica disponible.",
    },
    "PATIENT_LINKED": {
        "title": "DentiScan Pacientes",
        "body": "Tienes un nuevo paciente vinculado.",
    },
    "PAYMENT_CONFIRMED": {
        "title": "DentiScan Pagos",
        "body": "Se ha confirmado un pago en tu cuenta.",
    },
    "DEMO_PAYMENT_CONFIRMED": {
        "title": "DentiScan Pagos (DEMO)",
        "body": "Se ha confirmado un pago de prueba (DEMO) en tu cuenta.",
    },
    "DEFAULT": {
        "title": "DentiScan",
        "body": "Tienes una nueva notificación.",
    },
}

# Variable para rastreo de instancia Firebase Admin SDK
_firebase_initialized = False
_firebase_init_attempted = False


def _get_generic_content(event_type: str, fallback_title: str = "", fallback_body: str = "") -> tuple[str, str]:
    """
    Retorna título y cuerpo predefinidos estrictamente genéricos.
    Garantiza que ningún dato clínico o texto conversacional privado se exponga en la pantalla de bloqueo.
    """
    key = event_type.upper().strip() if event_type else "DEFAULT"
    if key in GENERIC_NOTIFICATION_TEMPLATES:
        template = GENERIC_NOTIFICATION_TEMPLATES[key]
        return template["title"], template["body"]
    
    # Si no coincide exactamente pero tiene palabras clave
    if "MESSAGE" in key or "CHAT" in key:
        return GENERIC_NOTIFICATION_TEMPLATES["NEW_MESSAGE"]["title"], GENERIC_NOTIFICATION_TEMPLATES["NEW_MESSAGE"]["body"]
    if "APPOINTMENT" in key or "CITA" in key:
        return GENERIC_NOTIFICATION_TEMPLATES["APPOINTMENT_REQUEST"]["title"], GENERIC_NOTIFICATION_TEMPLATES["APPOINTMENT_REQUEST"]["body"]
    if "RADIOGRAPH" in key or "RADIO" in key:
        return GENERIC_NOTIFICATION_TEMPLATES["RADIOGRAPH_AVAILABLE"]["title"], GENERIC_NOTIFICATION_TEMPLATES["RADIOGRAPH_AVAILABLE"]["body"]
    if "BUDGET" in key or "PRESUPUESTO" in key:
        return GENERIC_NOTIFICATION_TEMPLATES["BUDGET_AVAILABLE"]["title"], GENERIC_NOTIFICATION_TEMPLATES["BUDGET_AVAILABLE"]["body"]

    return GENERIC_NOTIFICATION_TEMPLATES["DEFAULT"]["title"], GENERIC_NOTIFICATION_TEMPLATES["DEFAULT"]["body"]


def _init_firebase_admin_if_available():
    """Inicializa Firebase Admin SDK si las credenciales externas fueron provistas en variables de entorno."""
    global _firebase_initialized, _firebase_init_attempted
    if _firebase_initialized or _firebase_init_attempted:
        return _firebase_initialized

    _firebase_init_attempted = True
    cred_path = (
        os.environ.get("DENTISCAN_FIREBASE_CREDENTIALS") or
        os.environ.get("FIREBASE_CREDENTIALS_PATH") or
        os.environ.get("GOOGLE_APPLICATION_CREDENTIALS")
    )

    if not cred_path or not os.path.exists(cred_path):
        logger.info("[FCM] Credenciales externas de Firebase Admin no detectadas en entorno. Modo local/preparado activo.")
        return False

    try:
        import firebase_admin
        from firebase_admin import credentials
        cred = credentials.Certificate(cred_path)
        firebase_admin.initialize_app(cred)
        _firebase_initialized = True
        logger.info(f"[FCM] Firebase Admin SDK inicializado exitosamente con credenciales desde: {cred_path}")
        return True
    except Exception as e:
        logger.warning(f"[FCM] Error inicializando Firebase Admin SDK: {e}")
        return False


def _save_storage_unlocked():
    """Guarda el estado duradero a disco (debe llamarse dentro de _lock)."""
    try:
        os.makedirs(_STORAGE_DIR, exist_ok=True)
        data = {
            "device_registry": _device_registry,
            "user_to_tokens": {k: list(v) for k, v in _user_to_tokens.items()},
            "pending_notifications": _pending_notifications,
            "processed_event_ids": list(_processed_event_ids)[-2000:],  # Guardar últimos 2000 eventos
        }
        with open(_STORAGE_FILE, "w", encoding="utf-8") as f:
            json.dump(data, f, ensure_ascii=False, indent=2)
    except Exception as e:
        logger.warning(f"[PUSH] Error al persistir almacenamiento duradero: {e}")


def _load_storage():
    """Carga el estado previo desde disco al iniciar."""
    global _device_registry, _user_to_tokens, _pending_notifications, _processed_event_ids
    if not os.path.exists(_STORAGE_FILE):
        return
    try:
        with open(_STORAGE_FILE, "r", encoding="utf-8") as f:
            data = json.load(f)
            _device_registry = data.get("device_registry", {})
            _user_to_tokens = {k: set(v) for k, v in data.get("user_to_tokens", {}).items()}
            _pending_notifications = data.get("pending_notifications", {})
            _processed_event_ids = set(data.get("processed_event_ids", []))
            logger.info(f"[PUSH] Almacenamiento duradero cargado: {len(_device_registry)} tokens, {len(_pending_notifications)} colas.")
    except Exception as e:
        logger.warning(f"[PUSH] Error al leer archivo de almacenamiento persistente: {e}")


# Cargar almacenamiento duradero al importar el módulo
_load_storage()


def is_authentic_fcm_token(token: str) -> bool:
    """Verifica si el token corresponde al formato auténtico de Firebase Cloud Messaging."""
    if not token or token.startswith("dts_android_") or token.startswith("dts_"):
        return False
    # Tokens auténticos de FCM para Android tienen >= 80 caracteres
    return len(token) >= 80


def register_device_token(
    user_id: str,
    role: str,
    device_token: str,
    platform: str = "android",
    device_model: Optional[str] = None,
    app_version: Optional[str] = None,
) -> Dict[str, Any]:
    """Registra o actualiza el token de un dispositivo para el usuario autenticado."""
    clean_token = device_token.strip()
    clean_user = str(user_id).strip()
    is_fcm = is_authentic_fcm_token(clean_token)

    with _lock:
        now = datetime.now(timezone.utc).isoformat()
        _device_registry[clean_token] = {
            "user_id": clean_user,
            "role": role.upper() if role else "DENTIST",
            "platform": platform.lower(),
            "device_model": device_model,
            "app_version": app_version,
            "is_active": True,
            "is_fcm": is_fcm,
            "token_type": "FCM" if is_fcm else "LOCAL_FALLBACK",
            "updated_at": now,
        }

        if clean_user not in _user_to_tokens:
            _user_to_tokens[clean_user] = set()
        _user_to_tokens[clean_user].add(clean_token)
        _save_storage_unlocked()

    logger.info(f"[PUSH] Token de dispositivo registrado para usuario {clean_user} (platform={platform}, is_fcm={is_fcm})")
    return {
        "status": "success",
        "message": "Dispositivo registrado exitosamente para notificaciones push.",
        "user_id": clean_user,
        "is_fcm": is_fcm,
        "token_type": "FCM" if is_fcm else "LOCAL_FALLBACK",
        "token_suffix": clean_token[-8:] if len(clean_token) >= 8 else clean_token,
        "platform": platform,
    }


def unregister_device_token(user_id: str, device_token: Optional[str] = None) -> Dict[str, Any]:
    """Elimina o desactiva la asociación del dispositivo al cerrar sesión o desactivar en O-038."""
    clean_user = str(user_id).strip()

    with _lock:
        if device_token:
            clean_token = device_token.strip()
            if clean_token in _device_registry:
                _device_registry[clean_token]["is_active"] = False
            if clean_user in _user_to_tokens and clean_token in _user_to_tokens[clean_user]:
                _user_to_tokens[clean_user].remove(clean_token)
        else:
            # Desactivar todos los tokens del usuario (ej: logout de todos los dispositivos)
            tokens = _user_to_tokens.get(clean_user, set())
            for t in list(tokens):
                if t in _device_registry:
                    _device_registry[t]["is_active"] = False
            _user_to_tokens[clean_user] = set()
        _save_storage_unlocked()

    logger.info(f"[PUSH] Tokens desvinculados para usuario {clean_user}")
    return {
        "status": "success",
        "message": "Dispositivo desvinculado de las notificaciones push.",
        "user_id": clean_user,
    }


def get_active_tokens(user_id: str) -> List[str]:
    """Retorna los tokens activos asociados a un usuario."""
    clean_user = str(user_id).strip()
    with _lock:
        tokens = _user_to_tokens.get(clean_user, set())
        return [
            t for t in tokens
            if t in _device_registry and _device_registry[t].get("is_active", False)
        ]


def check_user_push_preference(user_id: str, client: Optional[httpx.Client] = None, headers: Optional[dict] = None) -> bool:
    """Verifica en identity_service si el usuario tiene push_notifications_enabled activado."""
    clean_user = str(user_id).strip()
    url = f"{settings.IDENTITY_SERVICE_URL}/internal/users/{clean_user}/preferences"
    req_headers = headers or {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}

    try:
        if client:
            resp = client.get(url, headers=req_headers, timeout=3.0)
        else:
            with httpx.Client(timeout=3.0) as default_client:
                resp = default_client.get(url, headers=req_headers)

        if resp.status_code == 200:
            prefs = resp.json()
            return bool(prefs.get("push_notifications_enabled", True))
    except Exception as e:
        logger.warning(f"[PUSH] No se pudo consultar preferencia de usuario {clean_user}: {e}. Se asume activo.")

    return True


def _send_fcm_messages(tokens: List[str], title: str, body: str, payload_data: Dict[str, Any]) -> Dict[str, Any]:
    """Envía notificación remota real vía Firebase Admin SDK exclusivamente a tokens auténticos."""
    fcm_tokens = [t for t in tokens if is_authentic_fcm_token(t)]
    if not fcm_tokens:
        logger.info("[FCM] Omitiendo despacho FCM: No hay tokens FCM auténticos (identificadores locales no se envían a Google).")
        return {
            "fcm_delivery": "no_authentic_fcm_tokens",
            "message": "Ningún token registrado califica como token FCM auténtico.",
        }

    if not _init_firebase_admin_if_available():
        return {
            "fcm_delivery": "pending_firebase_setup",
            "message": "Credenciales de Firebase Admin pendientes de configuración externa.",
        }

    try:
        from firebase_admin import messaging
        # Convertir todos los valores del payload data a strings como requiere FCM
        string_data = {str(k): str(v) for k, v in payload_data.items()}

        fcm_notification = messaging.Notification(
            title=title,
            body=body,
        )

        android_config = messaging.AndroidConfig(
            priority="high",
            notification=messaging.AndroidNotification(
                channel_id="dentiscan_clinical_channel",
                priority="max",
                default_sound=True,
                default_vibrate_timings=True,
                icon="@mipmap/ic_launcher",
            ),
        )

        message = messaging.MulticastMessage(
            tokens=fcm_tokens,
            notification=fcm_notification,
            data=string_data,
            android=android_config,
        )

        response = messaging.send_each_for_multicast(message)
        logger.info(f"[FCM] Despacho FCM completado: {response.success_count} exitosos, {response.failure_count} fallidos.")

        # Manejo de tokens inválidos o desregistrados
        if response.failure_count > 0:
            for idx, resp in enumerate(response.responses):
                if not resp.success:
                    err = resp.exception
                    bad_token = fcm_tokens[idx]
                    logger.warning(f"[FCM] Error en token {bad_token[-8:]}: {err}")
                    # Desactivar token si Firebase indica que ya no es válido
                    if isinstance(err, (messaging.UnregisteredError, messaging.SenderIdMismatchError)):
                        with _lock:
                            if bad_token in _device_registry:
                                _device_registry[bad_token]["is_active"] = False
                            _save_storage_unlocked()

        message_ids = [resp.message_id for resp in response.responses if resp.success]
        return {
            "fcm_delivery": "sent",
            "success_count": response.success_count,
            "failure_count": response.failure_count,
            "message_ids": message_ids,
        }
    except Exception as e:
        logger.error(f"[FCM] Excepción al despachar notificación FCM: {e}")
        return {
            "fcm_delivery": "error",
            "error": str(e),
        }


def dispatch_push_notification(
    recipient_user_id: str,
    title: str = "",
    body: str = "",
    payload_data: Optional[Dict[str, Any]] = None,
    event_id: Optional[str] = None,
    event_type: Optional[str] = None,
    client: Optional[httpx.Client] = None,
    headers: Optional[dict] = None,
) -> Dict[str, Any]:
    """
    Despacha una notificación push al usuario destinatario:
    1. Verifica la preferencia O-038 del usuario (si está desactivado, se suprime).
    2. Evita duplicados mediante event_id idempotente.
    3. Aplica texto predefinido estrictamente genérico (protección PHI total).
    4. Envía vía FCM a tokens registrados si Firebase está configurado.
    5. Persiste el evento en la cola duradera para entrega activa.
    """
    clean_recipient = str(recipient_user_id).strip()
    payload = payload_data or {}

    # 1. Determinar tipo de evento y aplicar texto genérico predefinido
    detected_type = event_type or payload.get("type") or payload.get("event_type") or "DEFAULT"
    generic_title, generic_body = _get_generic_content(detected_type, title, body)

    # 2. Verificar preferencia O-038 del usuario
    if not check_user_push_preference(clean_recipient, client, headers):
        logger.info(f"[PUSH] Notificación suprimida: El usuario {clean_recipient} tiene Notificaciones Push desactivadas en Ajustes (O-038).")
        return {
            "status": "suppressed",
            "reason": "user_preferences_disabled",
            "recipient_user_id": clean_recipient,
        }

    # 3. Control de duplicados (Idempotencia)
    dedup_id = event_id or payload.get("notification_id") or str(uuid.uuid4())
    with _lock:
        if dedup_id in _processed_event_ids:
            logger.info(f"[PUSH] Evento duplicado ignorado: {dedup_id}")
            return {
                "status": "duplicate_ignored",
                "event_id": dedup_id,
                "recipient_user_id": clean_recipient,
            }
        _processed_event_ids.add(dedup_id)

    notif_event = {
        "notification_id": dedup_id,
        "recipient_user_id": clean_recipient,
        "event_type": detected_type,
        "title": generic_title,
        "body": generic_body,
        "payload": payload,
        "created_at": datetime.now(timezone.utc).isoformat(),
        "delivered": False,
    }

    # 4. Encolar y persistir localmente de manera duradera
    with _lock:
        if clean_recipient not in _pending_notifications:
            _pending_notifications[clean_recipient] = []
        _pending_notifications[clean_recipient].append(notif_event)
        _save_storage_unlocked()

    active_tokens = get_active_tokens(clean_recipient)
    logger.info(f"[PUSH_DISPATCH] Notificación {dedup_id} para {clean_recipient} encolada. Dispositivos activos: {len(active_tokens)}")

    # 5. Envío FCM a tokens remotos si existen dispositivos activos
    fcm_result = {}
    if active_tokens:
        fcm_result = _send_fcm_messages(active_tokens, generic_title, generic_body, payload)
    else:
        fcm_result = {"fcm_delivery": "no_active_tokens"}

    return {
        "status": "dispatched",
        "notification_id": dedup_id,
        "recipient_user_id": clean_recipient,
        "event_type": detected_type,
        "title": generic_title,
        "body": generic_body,
        "active_devices_count": len(active_tokens),
        "fcm_status": fcm_result.get("fcm_delivery", "pending_setup"),
        "fcm_details": fcm_result,
    }


def get_pending_pushes_for_user(user_id: str, mark_as_delivered: bool = True) -> List[Dict[str, Any]]:
    """Obtiene y opcionalmente marca como entregadas las notificaciones pendientes para el dispositivo."""
    clean_user = str(user_id).strip()
    with _lock:
        events = _pending_notifications.get(clean_user, [])
        undelivered = [e for e in events if not e.get("delivered", False)]
        if mark_as_delivered:
            for e in undelivered:
                e["delivered"] = True
                e["delivered_at"] = datetime.now(timezone.utc).isoformat()
            _save_storage_unlocked()
        return undelivered


def get_debug_device_registry() -> Dict[str, Any]:
    """Retorna una copia segura del registro para inspección y pruebas."""
    with _lock:
        return {
            "total_registered_tokens": len(_device_registry),
            "users_with_devices": len(_user_to_tokens),
            "firebase_admin_ready": _firebase_initialized,
            "tokens": [
                {
                    "user_id": v["user_id"],
                    "platform": v["platform"],
                    "is_active": v["is_active"],
                    "updated_at": v["updated_at"],
                    "token_suffix": k[-8:] if len(k) >= 8 else k,
                }
                for k, v in _device_registry.items()
            ],
        }
