# DENTISCAN — PROPUESTA DE ESQUEMA POSTGRESQL: NOTIFICACIONES PUSH REALES
**Documento Técnico para Aprobación del Product Owner**  
**Fecha:** 27 de Octubre de 2026  
**Estado:** PENDIENTE DE APROBACIÓN POR PRODUCT OWNER (Sin aplicar en base de datos)

---

## 1. OBJETIVO DEL ESQUEMA
Proveer persistencia duradera, soporte para múltiples dispositivos por usuario, rotación segura de tokens FCM, aislamiento estricto entre odontólogos y pacientes, reintentos controlados y prevención de duplicados (idempotencia) ante reinicios del backend.

---

## 2. TABLAS PROPUESTAS

### A. Tabla `user_device_tokens`
Almacena la asociación entre usuarios del sistema (`users`) y sus dispositivos móviles activos (tokens de registro FCM).

```sql
CREATE TABLE IF NOT EXISTS user_device_tokens (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    device_token VARCHAR(512) NOT NULL UNIQUE,
    platform VARCHAR(32) NOT NULL DEFAULT 'android', -- 'android', 'ios', 'web'
    device_model VARCHAR(128) NULL,                  -- ej. 'Pixel 8', 'Samsung S23'
    app_version VARCHAR(32) NULL,                   -- ej. '1.0.0'
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT CURRENT_TIMESTAMP,
    last_seen_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT CURRENT_TIMESTAMP
);

-- Índices para búsqueda rápida de tokens activos por usuario y unicidad de token
CREATE INDEX IF NOT EXISTS idx_device_tokens_user_active 
    ON user_device_tokens(user_id, is_active);

CREATE INDEX IF NOT EXISTS idx_device_tokens_token 
    ON user_device_tokens(device_token);
```

### B. Tabla `push_notification_outbox`
Gestiona la cola de salida, estado de entrega, prevención de duplicados (idempotencia) y reintentos ante caídas de red o errores de FCM.

```sql
CREATE TABLE IF NOT EXISTS push_notification_outbox (
    id UUID PRIMARY KEY, -- Coincide con el event_id para control de idempotencia
    recipient_user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    event_type VARCHAR(64) NOT NULL, -- ej. 'NEW_MESSAGE', 'APPOINTMENT_REQUEST', 'RADIOGRAPH_AVAILABLE'
    title VARCHAR(128) NOT NULL,     -- Título genérico no clínico
    body VARCHAR(256) NOT NULL,      -- Texto genérico predefinido (sin PHI)
    payload_data JSONB NOT NULL DEFAULT '{}'::jsonb, -- Contiene rutas seguras (/chat/:id) y metadatos
    status VARCHAR(32) NOT NULL DEFAULT 'PENDING',  -- 'PENDING', 'SENT', 'FAILED', 'SUPPRESSED'
    retry_count INT NOT NULL DEFAULT 0,
    max_retries INT NOT NULL DEFAULT 3,
    error_message TEXT NULL,
    delivered_at TIMESTAMP WITH TIME ZONE NULL,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT CURRENT_TIMESTAMP
);

-- Índices para despacho y consulta de notificaciones pendientes
CREATE INDEX IF NOT EXISTS idx_push_outbox_recipient_status 
    ON push_notification_outbox(recipient_user_id, status);

CREATE INDEX IF NOT EXISTS idx_push_outbox_created_at 
    ON push_notification_outbox(created_at DESC);
```

---

## 3. MECANISMO DE RETIRO Y REVOCACIÓN DE TOKENS
1. **Cierre de Sesión (Logout):**  
   Al ejecutar `POST /api/v1/devices/unregister`, el registro del dispositivo para el usuario actual pasa `is_active = FALSE`, evitando que notificaciones futuras lleguen al dispositivo tras desautenticarse.
2. **Respuesta de FCM de Token Inválido (`UnregisteredError` o `SenderIdMismatchError`):**  
   El backend detecta automáticamente la respuesta de Firebase y actualiza `is_active = FALSE`, eliminándolo de futuras transmisiones.
3. **Múltiples Dispositivos:**  
   Un odontólogo o paciente puede tener sesión abierta simultáneamente en una tablet clínica y en su teléfono móvil. La relación 1-a-N permite notificar a todos los dispositivos registrados activos del destinatario.
