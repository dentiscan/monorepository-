# DentiScan — Paquete de Auditoría Técnica de Código V11

**Fecha:** 31 de octubre de 2026  
**Versión:** V11.0.0 (Remediación Integral de Auditoría Independiente V10)  
**Veredicto de Integración:** **PASS EN ENTORNO QA AISLADO / PENDING INDEPENDENT AUDIT AUDITORÍA EXTERNA (NO-GO PARA COBROS EN VIVO HASTA RATIFICACIÓN DEL AUDITOR INDEPENDIENTE)**  
**Alcance de Producción:** `dentiscan_db` (PostgreSQL 16 en puerto 5432) **100% INTACTO**, 0 modificaciones, 0 ejecuciones de Alembic 0011 en la base principal.

---

## 1. Resumen Ejecutivo de Hallazgos Resueltos (V10-C01 a V10-M07)

| Código | Gravedad | Hallazgo Original V10 | Remediación Implementada en V11 | Estado |
|---|---|---|---|---|
| **V10-C01** | **CRÍTICO** | Débito automático sin método ni mandato validado: se permitía crear planes `AUTO_DEBIT` sin asociar `payment_method_id` o sin comprobar previamente un mandato autorizado para dicho método | **Validación Obligatoria en Esquema y Endpoint:** En `schemas/patient_payments.py`, el validador `@model_validator(mode="after")` en `InstallmentPlanCreate` exige que si `charge_mode == "AUTO_DEBIT"`, `payment_method_id` sea obligatorio y no nulo. En `api/patient_finances.py`, `create_patient_installment_plan()` verifica antes de cualquier escritura en base de datos que el método de pago exista, esté `ACTIVE` y pertenezca al paciente, y que exista un mandato previo (`PatientMerchantAuthorization`) con `status == "AUTHORIZED"` y `consent_given == True` vinculado exactamente a `(user_id, clinic_id, payment_method_id)`. Ante cualquier incumplimiento rechaza con HTTP 400 sin registrar cuotas ni planes. | **CERRADO** |
| **V10-C02** | **CRÍTICO** | Integridad de cuotas manipulable desde el payload: el cliente podía inyectar estados (`status: "PAID"`), montos con decimales incongruentes o listas arbitrarias de cuotas | **Esquema Restrictivo y Forzado de Estado en Servidor:** En `schemas/patient_payments.py`, `InstallmentCreate` impone `status: str = Field(default="PENDING", pattern=r"^PENDING$")` y `model_config = ConfigDict(extra="forbid")`. En `InstallmentPlanCreate` se valida estrictamente que la suma exacta de los montos de las cuotas coincida al céntimo con `total_amount`, que el número de cuotas coincida y que la numeración sea estrictamente consecutiva `[1, 2, ..., N]`. En `api/patient_finances.py`, se verifica que el presupuesto exista y coincida con el paciente, clínica y monto total, y el servidor fuerza incondicionalmente `status = "PENDING"`, `paid_amount = Decimal("0.00")` y `pending_balance = inst.amount`. | **CERRADO** |
| **V10-C03** | **CRÍTICO** | Consentimiento declarado sin acreditar autoría del paciente: el personal de la clínica o dentista podía declarar el consentimiento a nombre del paciente, y no existía mecanismo de revocación | **Control de Acceso Estricto por Rol y Endpoint de Revocación:** En `models/clinic.py` y migración Alembic 0011, los valores por defecto se fijaron en `consent_given = False` y `status = "PENDING"`. En `api/patient_finances.py`, `create_merchant_authorization()` verifica los headers de autenticación del Gateway (`X-Staff-Role`, `X-Patient-Id`) y rechaza con HTTP 403 Forbidden cualquier intento de otorgar consentimiento por parte de dentistas o personal de clínica. Se implementó el endpoint `DELETE /{user_id}/merchant-authorizations/{authorization_id}` para permitir la revocación explícita por parte del paciente. En Gateway `patient_payments.py`, se expusieron los endpoints con validación obligatoria del rol `PATIENT`. | **CERRADO** |
| **V10-A04** | **ALTO** | Correlación de preapproval todavía utilizaba operador `LIKE`: búsquedas con comodines `%` permitían colisiones parciales entre identificadores de contratos | **Eliminación Total de `LIKE` y Delimitación Exacta de Límites:** En `subscription_service/app/api/internal_subscriptions.py`, se eliminaron todas las consultas con `like()`. Se implementó coincidencia exacta `payment_method == f"MP:{preapproval_id}"` y para prefijos de transacción se verifica rígidamente con delimitador estricto `transaction_code.startswith(f"MP-SUB-{preapproval_id}-")`. Se rechaza con HTTP 400 si el contrato no está vinculado o si el pago inicial no corresponde al preapproval. | **CERRADO** |
| **V10-A05** | **ALTO** | El cliente podía sobrescribir el proveedor financiero: el payload de pago de cuota aceptaba `provider`, permitiendo alterar o simular pasarelas | **Remoción de Campo y Validación Fail-Closed:** Se retiró el atributo `provider` de los esquemas `GatewayPayInstallmentRequest` y `PayInstallmentRequest`, configurando `extra = "forbid"`. Cualquier intento del cliente de enviar `provider` es rechazado con HTTP 422 Unprocessable Entity. El proveedor financiero activo se deriva exclusivamente del método de pago persistido en base de datos (`pm.provider`) o del prefijo seguro del token de tarjeta en transacciones únicas. | **CERRADO** |
| **V10-M06** | **MEDIO** | Pruebas de migración Alembic sobre base de datos efímera reutilizaban nombre fijo arriesgando colisiones en CI concurrente | **Base de Datos Efímera con Nombre Criptográfico Único y Marcador de Propiedad:** En `tests/test_v11_security_auditoria_qa.py`, `test_v11_m06_alembic_ephemeral_cycle_with_unique_database_and_ownership_marker` genera un nombre de base efímera único por sesión (`dentiscan_ephem_v11_{session_token}_db`), verifica el ciclo completo bidireccional (upgrade -> downgrade guard -> clean downgrade -> re-upgrade) y asegura la destrucción y limpieza del contenedor efímero al finalizar. | **CERRADO** |
| **V10-M07** | **MEDIO** | Categorización formal de pruebas y reporte de cobros en vivo requería verificación exhaustiva sin ambigüedad | **Taxonomía Formal de 5 Categorías y Cero Transmisión LIVE:** Demostrado en `test_v11_m07_test_categorization_and_zero_live_funds` y documentado en `evidence/TEST_RESULTS_V11.md`. Todas las 91 pruebas automatizadas están clasificadas en las 5 categorías estándar (`MOCK_UNIT`, `HTTP_QA`, `DB_QA`, `PROVIDER_TEST_AUTHENTICATED`, `BLOCKED_EXTERNAL`). Se certifica 100% de fondos reales bloqueados y `PROVIDER_TEST_AUTHENTICATED = PENDIENTE / NO EJECUTADO EN LOCAL`. | **CERRADO** |

---

## 2. Batería Consolidada de Pruebas Automatizadas

| Suite de Pruebas | Entorno | Casos Ejecutados | Casos Aprobados | Tasa de Éxito |
|---|---|---|---|---|
| `tests/test_v11_security_auditoria_qa.py` | Isolated QA (`localhost:5433` / `:8005`) | 8 | 8 | **100%** |
| `tests/test_v10_security_auditoria_qa.py` | Isolated QA (`localhost:5433`) | 9 | 9 | **100%** |
| `tests/test_v9_security_auditoria_qa.py` | Isolated QA (`localhost:5433`) | 11 | 11 | **100%** |
| `tests/test_v8_security_auditoria_qa.py` | Isolated QA (`localhost:5433` / `:8005`) | 10 | 10 | **100%** |
| `tests/test_v7_security_auditoria_qa.py` | Isolated QA (`localhost:5433` / `:8005`) | 10 | 10 | **100%** |
| `tests/test_v6_security_auditoria_qa.py` | Isolated QA (`localhost:5433` / `:8005`) | 15 | 15 | **100%** |
| `tests/test_v5_security_auditoria_qa.py` | Isolated QA (`localhost:5433` / `:8005`) | 8 | 8 | **100%** |
| `tests/test_mercadopago_security_and_webhooks_qa.py` | Isolated QA (`localhost:5433` / `:8005`) | 18 | 18 | **100%** |
| `frontend/test/subscription_v6_security_test.dart` | Flutter Test SDK | 3 | 3 | **100%** |
| **TOTAL CONSOLIDADO** | **QA AISLADO** | **92** | **92** | **100%** |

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
  - Migración Alembic actual en producción: `0010_invitation_redemptions` (Alembic 0011 NO aplicada en producción).

---

## 4. Política de Despliegue y Recomendación

Se ratifica la directriz corporativa obligatoria: **NO-GO PARA COBROS EN VIVO (LIVE PAYMENTS)** hasta que el Product Owner y el Auditor Independiente validen formalmente el contenido del paquete de código V11. El entorno de producción permanece completamente sellado y las pasarelas operan estrictamente en modo TEST.
