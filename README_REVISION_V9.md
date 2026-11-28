# DentiScan — Paquete de Auditoría Técnica de Código V9

**Fecha:** 31 de octubre de 2026  
**Versión:** V9.0.0 (Remediación Integral de Auditoría Independiente V8)  
**Veredicto de Integración:** **PASS EN ENTORNO QA AISLADO / PENDING INDEPENDENT AUDIT AUDITORÍA EXTERNA (NO-GO PARA COBROS EN VIVO HASTA RATIFICACIÓN DEL AUDITOR INDEPENDIENTE)**  
**Alcance de Producción:** dentiscan_db (PostgreSQL 16 en puerto 5432) **100% INTACTO**, 0 modificaciones, 0 ejecuciones de Alembic 0011 en la base principal.

---

## 1. Resumen Ejecutivo de Hallazgos Resueltos (V8-C01 a V8-M09)

| Código | Gravedad | Hallazgo Original V8 | Remediación Implementada en V9 | Estado |
|---|---|---|---|---|
| **V8-C01** | **CRÍTICO** | NameError `payment` no definido y ausencia de importación `Decimal` causaban HTTP 500 en webhook `subscription_authorized_payment` | **Resolución de Referencia y Manejo Tipado:** Se importó `from decimal import Decimal` y se asignó la variable `settled_payment = initial_payment or renewal_payment or failed_renewal`, retornando `settled_payment.status if settled_payment else "FAILED"`. El endpoint responde HTTP 200 de forma consistente. | **CERRADO** |
| **V8-C02** | **CRÍTICO** | La primera acreditación bancaria SaaS dejaba la suscripción estancada en plan `TRIAL` | **Actualización Atómica de Plan:** En la primera acreditación aprobada de `subscription_authorized_payment`, se asigna de manera atómica `target_sub.plan_id = initial_payment.plan_id`, promoviendo la cuenta de `TRIAL` a `PRO_MONTHLY` o `CLINIC_ANNUAL`. | **CERRADO** |
| **V8-C03** | **CRÍTICO** | Inconsistencia de estados: webhooks tardíos o reintentos no evolucionaban estados `FAILED`/`PENDING` a `PAID`, y eventos duplicados corrían riesgo de desplazar fechas | **Evolución de Estados e Idempotencia Estricta:** Se implementó la evolución atómica de `FAILED`/`PENDING` a `PAID` si el webhook autorizado llega con status `approved`. Duplicados ya procesados devuelven HTTP 200 idempotente (`already_processed`) sin alterar `end_date` ni generar cobros dobles. | **CERRADO** |
| **V8-A04** | **ALTO** | El split de `external_reference` con guiones bajos o medios (`ext_ref.split("_")`) rompía identificadores complejos de `attempt_id` | **Split Limitado y Robusto:** Se modificó la partición a `ext_ref.split("_", 2)`, preservando intactos todos los guiones bajos y medios del `attempt_id` UUIDv4 o nanoid. | **CERRADO** |
| **V8-A05** | **ALTO** | Culqi Card-on-File ejecutaba registro redundante y dejaba las tarjetas en estado `PENDING_VERIFICATION` | **Unificación y Activación Inmediata:** Se unificó el flujo a una única invocación de creación de tarjeta en Culqi, asignando `method_status = "ACTIVE"` inmediatamente tras la respuesta bancaria aprobada. | **CERRADO** |
| **V8-A06** | **ALTO** | Clientes de Mercado Pago reutilizaban `customer_id` por correo sin aislar al paciente | **Aislamiento Criptográfico y Multitenancy:** `get_or_create_customer` ahora exige `patient_id` y lo almacena en `metadata={"patient_id": patient_id}`. Valida coincidencia estricta de pertenencia y consume el correo autenticado mediante el encabezado `X-User-Email`. | **CERRADO** |
| **V8-A07** | **ALTO** | `alembic downgrade -1` en migración 0011 fallaba al remover constraints y la tabla `consumed_card_tokens` | **Reversibilidad Limpia y Protección de Datos:** El método `downgrade()` verifica si `consumed_card_tokens` contiene registros activos para prevenir pérdida accidental de auditoría, eliminando la constraint `uq_consumed_card_tokens_hash` y la tabla limpiamente si está vacía. | **CERRADO** |
| **V8-A08** | **ALTO** | Ausencia de pruebas que invoquen directamente los endpoints HTTP del servicio en QA | **Batería de Pruebas Endpoint Real con HMAC:** Se incorporó en `test_v9_security_auditoria_qa.py` la invocación directa de `/internal/subscriptions/webhooks/mercadopago` mediante `TestClient(app)` con cálculo exacto de firma HMAC (`x-signature="ts=...,v1=..."`). | **CERRADO** |
| **V8-M09** | **MEDIO** | Discrepancia de checksum en `MANIFEST.json` por incluirse a sí mismo en la lista hash | **Eliminación de Autorreferencia Recursiva:** El generador de manifiesto excluye a `MANIFEST.json` de su propio diccionario de hashes, manteniendo integridad criptográfica SHA-256 perfecta en todos los archivos del archivo ZIP. | **CERRADO** |

---

## 2. Batería de Pruebas Automatizadas Ejecutadas

| Suite de Pruebas | Entorno | Casos Ejecutados | Casos Aprobados | Tasa de Éxito |
|---|---|---|---|---|
| `tests/test_v9_security_auditoria_qa.py` | Isolated QA (`localhost:5433`) | 11 | 11 (10 funcionales + 1 integridad manifiesto) | **100%** |
| `tests/test_v8_security_auditoria_qa.py` | Isolated QA (`localhost:5433` / `:8005`) | 10 | 10 | **100%** |
| `tests/test_v7_security_auditoria_qa.py` | Isolated QA (`localhost:5433` / `:8005`) | 10 | 10 | **100%** |
| `tests/test_v6_security_auditoria_qa.py` | Isolated QA (`localhost:5433` / `:8005`) | 15 | 15 | **100%** |
| `tests/test_v5_security_auditoria_qa.py` | Isolated QA (`localhost:5433` / `:8005`) | 8 | 8 | **100%** |
| `tests/test_mercadopago_security_and_webhooks_qa.py` | Isolated QA (`localhost:5433` / `:8005`) | 18 | 18 | **100%** |
| `frontend/test/subscription_v6_security_test.dart` | Flutter Test SDK | 3 | 3 | **100%** |
| **TOTAL CONSOLIDADO** | **QA AISLADO** | **75** | **75** | **100%** |

---

## 3. Estado de la Base de Datos Productiva

- **Base de datos:** `dentiscan_db` (PostgreSQL 16, contenedor `dentiscan-postgres`, puerto 5432)
- **Script de Verificación:** `tests/dentiscan_db_integrity.py`
- **Resultado:** **0 modificaciones detectadas (100% INTACTO)**.
- **Métricas de Integridad de Entidades:**
  - Usuarios: 2,490
  - Invitaciones clínicas: 658
  - Registros médicos de pacientes: 32
  - Transacciones de pago históricas: 54
  - Migración Alembic actual: 0010 (Alembic 0011 NO aplicada en producción).

---

## 4. Política de Despliegue y Recomendación

Se mantiene la directriz corporativa: **NO-GO PARA COBROS EN VIVO (LIVE PAYMENTS)** hasta que el Product Owner y el Auditor Independiente validen formalmente el contenido del paquete de código V9. El entorno de producción permanece completamente sellado y las pasarelas operan estrictamente en modo TEST.

