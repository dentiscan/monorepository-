# CHANGELOG — Implementación Técnica V9 (Auditoría V8)

Todas las correcciones fueron verificadas en código fuente real y probadas en el entorno aislado de QA (`localhost:5433` / `localhost:8005`).

---

### [9.0.0] - 2026-10-31

#### Corregido
- **[V8-C01] Resolución de `NameError: name 'payment' is not defined` e import de `Decimal`:**
  - Archivo modificado: `backend/subscription_service/app/api/internal_subscriptions.py`.
  - Se corrigió la asignación de variable unificada: `settled_payment = initial_payment or renewal_payment or failed_renewal`.
  - Se aseguró el retorno de `settled_payment.status if settled_payment else "FAILED"` en la respuesta JSON del webhook.
  - Se añadió `from decimal import Decimal` para evitar fallos de cálculo aritmético monetario.
  - Endpoint `/internal/subscriptions/webhooks/mercadopago` responde HTTP 200 consistentemente.

- **[V8-C02] Actualización Atómica de `plan_id` en Primera Acreditación SaaS:**
  - Archivo modificado: `backend/subscription_service/app/api/internal_subscriptions.py`.
  - En la acreditación inicial (`is_first_charge`), se actualiza atómicamente `target_sub.plan_id = initial_payment.plan_id`.
  - La suscripción transiciona de forma irreversible de `TRIAL` al plan contratado (`PRO_MONTHLY` o `CLINIC_ANNUAL`).

- **[V8-C03] Evolución de Estados (`FAILED`/`PENDING` -> `PAID`) e Idempotencia:**
  - Archivo modificado: `backend/subscription_service/app/api/internal_subscriptions.py`.
  - Se permite la transición de estado hacia `PAID` ante la llegada de notificaciones aprobadas tardías o reintentos de webhook.
  - Entregas duplicadas de pagos ya consolidados (`status == "PAID"`) se detectan de inmediato y retornan HTTP 200 idempotente (`already_processed`), previniendo cobros duplicados y desplazamientos indeseados de `end_date`.

- **[V8-A04] Soporte para Identificadores `attempt_id` con Caracteres Especiales:**
  - Archivo modificado: `backend/subscription_service/app/api/internal_subscriptions.py`.
  - Se cambió `ext_ref.split("_")` por `ext_ref.split("_", 2)`.
  - Garantiza que identificadores que contienen guiones bajos y medios no sean truncados durante la correlación con la base de datos.

- **[V8-A05] Unificación de Registro Card-on-File en Culqi y Estado `ACTIVE`:**
  - Archivo modificado: `backend/clinic_service/app/api/patient_finances.py`.
  - Se consolidó la creación de tarjeta en Culqi a un único bloque de ejecución.
  - Se asigna de forma directa y atómica el estado `method_status = "ACTIVE"` tan pronto como el proveedor bancario retorna el identificador de tarjeta.

- **[V8-A06] Aislamiento de Clientes de Mercado Pago por Paciente:**
  - Archivo modificado: `backend/clinic_service/app/services/mercadopago_client.py`.
  - Se introdujo el parámetro obligatorio `patient_id` en `get_or_create_customer` y `create_customer`.
  - Se almacena `metadata={"patient_id": patient_id}` en la cuenta remota y se verifica la titularidad antes de reutilizar un cliente existente, impidiendo la mezcla de cuentas de prueba entre pacientes distintos.
  - Archivo modificado: `backend/clinic_service/app/api/patient_finances.py` consume `X-User-Email` inyectado por el API Gateway.

- **[V8-A07] Reversibilidad Segura en Migración Alembic 0011:**
  - Archivo modificado: `backend/clinic_service/alembic/versions/0011_create_patient_payment_methods_and_installment_plans.py`.
  - La función `downgrade()` valida si la tabla `consumed_card_tokens` contiene registros antes de proceder, evitando pérdida inadvertida de datos de auditoría. Si la tabla está vacía, procede a eliminar `uq_consumed_card_tokens_hash` y la tabla limpiamente.

- **[V8-A08] Verificación Directa contra Endpoints de Suscripción en QA:**
  - Archivo creado: `tests/test_v9_security_auditoria_qa.py`.
  - Se implementó la invocación real mediante `TestClient(app)` al endpoint `/internal/subscriptions/webhooks/mercadopago` con cálculo de firma HMAC en header `x-signature="ts=...,v1=..."`.

- **[V8-M09] Generación Limpia y Exacta de `MANIFEST.json`:**
  - Se adaptó el generador de manifiesto para excluir a `MANIFEST.json` de su propio diccionario de hashes, eliminando la discrepancia recursiva de verificación SHA-256.

#### Modelos y Persistencia
- Archivo modificado: `backend/subscription_service/app/models/subscription.py`.
  - Se añadió `extend_existing: True` en `__table_args__`.
  - Se convirtieron las declaraciones de relación a objetos de clase directos para evitar colisiones de rutas de importación durante ejecuciones de pruebas integradas.

