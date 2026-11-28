# DentiScan — Paquete de Auditoría Técnica de Código V8

**Fecha:** 31 de octubre de 2026  
**Versión:** V8.0.0 (Remediación Integral de Auditoría Independiente V7)  
**Veredicto de Integración:** **PASS EN ENTORNO QA AISLADO / PENDING INDEPENDENT AUDIT AUDITORÍA EXTERNA**  
**Alcance de Producción:** dentiscan_db (PostgreSQL 16 en puerto 5432) **100% INTACTO**, 0 modificaciones, 0 ejecuciones de Alembic 0011 en producción.

---

## 1. Resumen Ejecutivo de Hallazgos Resueltos (V7-C01 a V7-A07)

| Código | Gravedad | Hallazgo Original V7 | Remediación Implementada en V8 | Estado |
|---|---|---|---|---|
| **V7-C01** | **CRÍTICO** | Token canario de tarjeta persistido en libro mayor (`reference_code = PROC-{attempt_id}-{tok}`) | **Eliminación Absoluta de Tokens en Ledger:** El campo `reference_code` se normalizó a `PROC-{attempt_id}`. Se implementó la tabla relacional `consumed_card_tokens` con hash SHA-256 (`token_hash = sha256(salt + token)`) para el bloqueo de reutilización sin almacenar ni reflejar tokens en texto claro. Base de datos QA sanitizada. | **CERRADO** |
| **V7-C02** | **CRÍTICO** | Cobros Card-on-File sin token de seguridad fresco generado por SDK cliente | **Fresh Token Mandatory:** En `MercadoPagoClinicClient.create_card_payment` y `patient_finances.py` se exige obligatoriamente un `card_token` fresco con CVV para cada cobro de cuota con tarjeta guardada. Falla cerrado con HTTP 400 (`Token fresco requerido...`) si se omite. | **CERRADO** |
| **V7-C03** | **CRÍTICO** | Idempotencia deficiente y alteración de fechas en `subscription_authorized_payment` | **Idempotencia Estricta y Modelo Monotónico de Renovación:** Se indexó `MP-AUTH-{auth_payment_id}`. Solicitudes duplicadas devuelven HTTP 200 idempotente (`already_processed`). La renovación mensual genera un `SubscriptionPayment` dedicado, preserva `start_date` original y extiende `end_date` un período comercial. Invariante monotónica que impide degradar suscripciones activas. | **CERRADO** |
| **V7-A04** | **ALTO** | Cancelación y pausa establecían estados finales ante respuestas remotas ambiguas | **Validación Remota Estricta:** Se eliminó la aceptación ciega de respuestas con solo `id`. Se exige status explícito `canceled`/`paused` o confirmación via `get_preapproval_subscription`. Respuestas ambiguas transicionan a `CANCELLATION_PENDING` o `PAUSE_PENDING`. | **CERRADO** |
| **V7-A05** | **ALTO** | Riesgo de cobro cruzado y falta de aislamiento de identidad en cuotas | **Enforcement de Pertenencia y Header JWT:** Gateway inyecta `X-User-Email` autenticado desde el JWT. Clinic Service valida que `pm.user_id == plan.patient_id` (HTTP 403 Forbidden en caso contrario), impidiendo cobros con tarjetas ajenas. | **CERRADO** |
| **V7-A06** | **ALTO** | Registro de tarjetas sin token bancario o preformateadas marcadas falsamente como ACTIVE | **Fail-Closed en Registro de Tarjetas:** Se rechazan tokens preformateados (`cust:card`) con HTTP 400. Sin credenciales bancarias activas del proveedor, la tarjeta queda en `PENDING_VERIFICATION`, nunca como `ACTIVE`. | **CERRADO** |
| **V7-A07** | **MEDIO** | Integridad de variables de entorno y ejecución controlada de suites | **Aislamiento Seguro y Fail-Closed:** Guardias de seguridad fail-closed (`qa_safety_guard.py` y `dentiscan_db_integrity.py`), bloqueo explícito sin `DENTISCAN_TEST_ENV=isolated_qa`, y cero secretos en artefactos exportables. | **CERRADO** |

---

## 2. Verificación Automatizada de Seguridad (Suites QA)

Se ejecutó la batería completa de pruebas automatizadas contra los servicios contenerizados en Docker (`localhost:8005` Gateway, `localhost:5433` PostgreSQL QA):

- `tests/test_v8_security_auditoria_qa.py`: **10 / 10 PASSED**
- `tests/test_v7_security_auditoria_qa.py`: **10 / 10 PASSED**
- `tests/test_v6_security_auditoria_qa.py`: **15 / 15 PASSED**
- `tests/test_v5_security_auditoria_qa.py`: **8 / 8 PASSED**
- `tests/test_mercadopago_security_and_webhooks_qa.py`: **18 / 18 PASSED**
- `frontend/test/subscription_v6_security_test.dart`: **3 / 3 PASSED**
- **TOTAL:** **64 / 64 PRUEBAS DE SEGURIDAD APROBADAS (100%)**

---

## 3. Estado de la Base de Datos Productiva

- **Base de datos:** `dentiscan_db` (PostgreSQL 16, contenedor `dentiscan-postgres`, puerto 5432)
- **Verificación de Integridad:** Ejecutada mediante `tests/dentiscan_db_integrity.py`.
- **Resultado:** **0 modificaciones detectadas (100% INTACTO)**.
- **Detalle de entidades preservadas:**
  - Usuarios: 2,490
  - Invitaciones clínicas: 658
  - Registros médicos de pacientes: 32
  - Transacciones de pago: 54
  - Migración Alembic actual: 0010 (Alembic 0011 NO aplicada en producción).

---

## 4. Política de Activación de Pagos LIVE

> [!IMPORTANT]
> El entorno de producción permanece estrictamente en modo **NO-GO para pagos bancarios reales** hasta la revisión y aprobación formal del informe de auditoría independiente. No se han configurado llaves de producción ni se han procesado transacciones con dinero real.

