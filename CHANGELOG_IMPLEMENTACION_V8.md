# Changelog de Implementación Técnica — Versión V8.0.0

Todas las modificaciones técnicas implementadas para resolver los hallazgos de la Auditoría Independiente V7 se detallan a continuación por componente y archivo:

---

### 1. `backend/clinic_service/app/models/clinic.py`
- **Tabla `ConsumedCardToken`:** Se definió el modelo relacional `ConsumedCardToken` (`clinic_schema.consumed_card_tokens`) con `id`, `token_hash` (`VARCHAR(64)`, `unique=True`, `index=True`), `patient_id` (`UUID`), `attempt_id` (`VARCHAR(64)`), y `created_at`.
- **Propósito:** Registrar criptográficamente los tokens efímeros consumidos sin almacenar su representación en texto claro, previniendo el reuso de tokens de un solo uso.

---

### 2. `backend/clinic_service/alembic/versions/0011_create_patient_payment_methods_and_installment_plans.py`
- **Definición DDL:** Se incorporó la creación de la tabla `clinic_schema.consumed_card_tokens` con índice único sobre `token_hash` para entornos QA/Testing.
- **Rollback seguro:** Se añadió `op.drop_table('consumed_card_tokens', schema='clinic_schema')` en la función `downgrade()`.

---

### 3. `backend/clinic_service/app/api/patient_finances.py`
- **Remediación V7-C01:** Se eliminó la concatenación del token canario en `reference_code`. Ahora se persiste estrictamente como `PROC-{attempt_id}`.
- **Detección Criptográfica de Reuso:** Se calcula `token_hash = sha256(f"dentiscan_token_salt_{card_token_consumed}")` y se consulta `ConsumedCardToken`. Si el hash ya existe, se rechaza inmediatamente con HTTP 400. Se preservó compatibilidad de lectura con transacciones históricas legadas.
- **Remediación V7-C02:** Para métodos guardados (`pm and pm.type == "TARJETA"`), se requiere obligatoriamente `payload.card_token`. Si está ausente, la solicitud falla con HTTP 400 (`Token fresco requerido...`).
- **Remediación V7-A05:** En cobros de cuotas con métodos guardados, se valida rigurosamente la titularidad: `if str(pm.user_id) != str(plan.patient_id): raise HTTPException(403)`.
- **Remediación V7-A06:** Se valida que los tokens no vengan preformateados (`cust:card`); ante ausencia de proveedor activo se rechazan identificadores sintéticos.

---

### 4. `backend/clinic_service/app/services/mercadopago_client.py`
- **Excepción `MercadoPagoValidationError`:** Creada para validaciones de contrato fail-closed.
- **Remediación V7-C02:** En `create_card_payment`, se exige que `token` sea una cadena no vacía. Si se envía `card_id` sin `token`, se lanza `MercadoPagoValidationError("Para pagos Card-on-File con card_id, es obligatorio suministrar un card_token fresco con CVV...")`.

---

### 5. `backend/subscription_service/app/api/internal_subscriptions.py`
- **Remediación V7-C03 (Idempotencia y Unicidad de Cobros):**
  - Se consulta si `MP-AUTH-{auth_payment_id}` ya existe en `SubscriptionPayment`.
  - Si ya existe para la suscripción actual, devuelve respuesta idempotente HTTP 200 con `status="already_processed"`.
  - Si existe asociado a otra suscripción ajena, rechaza inmediatamente con HTTP 409 Conflict.
- **Remediación V7-C03 (Preservación de Fecha de Inicio en Renovación):**
  - Para renovaciones mensuales subsecuentes, se crea un registro dedicado `SubscriptionPayment` con `transaction_code = f"MP-AUTH-{auth_payment_id}"`.
  - Se actualiza `sub.end_date = sub.end_date + INTERVAL '1 month'` preservando intacto el `sub.start_date` original de la suscripción.
- **Invariante de Monotonicidad:** Eventos tardíos con estados no aprobados (`rejected`, `cancelled`) no pueden degradar una suscripción activa ni modificar pagos en estado `PAID`.
- **Remediación V7-A04 (Cancelación y Pausa Estrictas):**
  - Se exige que la respuesta del proveedor contenga explícitamente `status in ("cancelled", "canceled")` o `status == "paused"`.
  - Si la respuesta contiene `id` pero el status no es explícitamente cancelado/pausado, se verifica contra la API `get_preapproval_subscription`. Si persiste la ambigüedad, se transiciona a `CANCELLATION_PENDING` o `PAUSE_PENDING`.

---

### 6. `backend/subscription_service/app/services/mercadopago_client.py`
- Se agregó el método alias `get_preapproval` enrutando a `get_preapproval_subscription` para consultas de estado de acuerdos recurrentes.

---

### 7. `backend/gateway/app/api/v1/patient_payments.py`
- **Aislamiento de Identidad (V7-A05):** Se extrae el email verificado del JWT (`token_payload.get("email")`) y se propaga en el header `X-User-Email` hacia los microservicios internos.
- **Bloqueo de Identificadores Preformateados (V7-A06):** Si un token de registro contiene `:` (formato sintético `customer:card`), se rechaza con HTTP 400.
- **Estado de Registro:** En ausencia de credenciales de pasarela, las tarjetas se crean en estado `PENDING_VERIFICATION` (o `DEMO` si el token es de demostración), nunca como `ACTIVE`.

---

### 8. `tests/test_v8_security_auditoria_qa.py`
- Se implementó la suite completa de 10 pruebas automatizadas cubriendo los hallazgos V7-C01 a V7-A07:
  1. `test_v8_c01_canary_token_never_persisted_in_database_or_response`: Token canario nunca presente en transacciones, notas ni respuestas JSON.
  2. `test_v8_c01_single_use_token_reuse_blocked_via_consumed_hash`: Bloqueo inmediato de reutilización de tokens efímeros vía hash SHA-256.
  3. `test_v8_c02_saved_card_payment_requires_fresh_token_rejected_without_it`: Cobro Card-on-File rechazado si falta token fresco con CVV.
  4. `test_v8_c02_client_create_card_payment_raises_if_token_missing`: Excepción en cliente Python al invocar `card_id` sin token.
  5. `test_v8_c03_webhook_duplicate_event_is_strictly_idempotent`: Idempotencia estricta en webhooks recurrentes.
  6. `test_v8_c03_webhook_second_monthly_renewal_creates_dedicated_payment_and_preserves_start_date`: Renovación mensual extiende vigencia sin alterar fecha de inicio.
  7. `test_v8_a04_remote_response_with_id_and_authorized_sets_cancellation_pending`: Cancelación remota ambigua no finge éxito inmediato.
  8. `test_v8_a05_cross_patient_saved_card_rejected`: Bloqueo de cobros cruzados entre pacientes no propietarios.
  9. `test_v8_a06_preformatted_customer_card_identifier_rejected`: Rechazo de identificadores preformateados no autorizados.
  10. `test_v8_production_database_untouched`: Verificación de integridad absoluta de `dentiscan_db`.

