# DentiScan — Paquete de Auditoría Técnica de Código V10

**Fecha:** 31 de octubre de 2026  
**Versión:** V10.0.0 (Remediación Integral de Auditoría Independiente V9)  
**Veredicto de Integración:** **PASS EN ENTORNO QA AISLADO / PENDING INDEPENDENT AUDIT AUDITORÍA EXTERNA (NO-GO PARA COBROS EN VIVO HASTA RATIFICACIÓN DEL AUDITOR INDEPENDIENTE)**  
**Alcance de Producción:** dentiscan_db (PostgreSQL 16 en puerto 5432) **100% INTACTO**, 0 modificaciones, 0 ejecuciones de Alembic 0011 en la base principal.

---

## 1. Resumen Ejecutivo de Hallazgos Resueltos (V9-C01 a V9-M07)

| Código | Gravedad | Hallazgo Original V9 | Remediación Implementada en V10 | Estado |
|---|---|---|---|---|
| **V9-C01** | **CRÍTICO** | Consentimiento no verificable en débito automático; creación implícita de mandato al generar un plan de cuotas sin consentimiento informado y expreso del paciente | **Consentimiento Expreso Obligatorio:** En `patient_payments.py`, `consent_given` en `MerchantAuthorizationCreate` es ahora obligatorio (`Field(..., description="...")`) y se eliminó el valor por defecto `True`. En `patient_finances.py`, la creación de autorización rechaza `consent_given=False` con HTTP 400. En `create_patient_installment_plan()`, se eliminó la creación implícita de mandato; la modalidad `AUTO_DEBIT` requiere un mandato preexistente con consentimiento informado expreso (`consent_given=True`), rechazando con HTTP 400 si falta. | **CERRADO** |
| **V9-A02** | **ALTO** | Aislamiento de cliente Mercado Pago: si un customer remoto existía sin metadata de `patient_id` o con metadata ajena, el sistema lo reutilizaba erróneamente | **Aislamiento Criptográfico Estricto:** En `mercadopago_client.py`, `get_or_create_customer()` exige `patient_id` y verifica que `cust_meta.get("patient_id") == patient_id`. Si la metadata no existe, está vacía o pertenece a otro paciente, NUNCA se reutiliza el cliente remoto y se crea uno nuevo con `metadata={"patient_id": patient_id}`. | **CERRADO** |
| **V9-A03** | **ALTO** | Culqi Card-on-File activaba tarjetas en estado `ACTIVE` aun si la pasarela bancaria retornaba identificadores vacíos o nulos | **Fail-Closed en Identificadores Bancarios:** En `patient_finances.py`, `create_patient_payment_method()` valida rigurosamente que `customer.id` comience con `("cus_", "cst_")` y que `card.id` comience con `("crd_", "card_")`. Ante cualquier identificador nulo, vacío o malformado, la operación falla cerrado con HTTP 502 y la tarjeta jamás se persiste como `ACTIVE`. | **CERRADO** |
| **V9-A04** | **ALTO** | Webhook de pago autorizado recurrente (`subscription_authorized_payment`) procesaba transacciones sin verificar el vínculo de `preapproval_id` con el contrato local ni validar el plan en catálogo | **Validación Rigurosa de Vínculo de Contrato y Catálogo:** En `internal_subscriptions.py`, el webhook rechaza pagos sin `preapproval_id` (HTTP 400), verifica que el `preapproval_id` corresponda al contrato de la suscripción local registrada en `SubscriptionPayment`, busca el plan correspondiente en el catálogo de suscripciones rechazando con HTTP 400 si no existe (sin fallback arbitrario al monto entrante), y valida montos y divisas exactas. | **CERRADO** |
| **V9-A05** | **ALTO** | Solicitud de checkout de nuevo plan (upgrade/downgrade) degradaba la suscripción `ACTIVE` vigente del odontólogo antes de la confirmación del pago | **Preservación de Estado y Fechas Activas:** En `internal_subscriptions.py`, `checkout_subscription()` comprueba si la suscripción actual está `ACTIVE` y vigente. En caso afirmativo, no degrada el estado a `AUTHORIZED_PENDING_PAYMENT` ni altera las fechas de vigencia pagadas hasta que el webhook bancario confirme la acreditación efectiva del nuevo ciclo. | **CERRADO** |
| **V9-M06** | **MEDIO** | Ausencia de comprobación completa del ciclo bidireccional Alembic (upgrade -> downgrade -> upgrade) en base aislada y verificación de salvaguarda de datos | **Ciclo Completo y Salvaguarda de Auditoría:** Demostrado en `test_v10_m06_alembic_ephemeral_upgrade_downgrade_cycle_and_data_guard` sobre base de datos efímera aislada: upgrade a 0011, verificación de aborto en downgrade ante presencia de datos en `consumed_card_tokens`, downgrade limpio a 0010 con tablas vacías, y re-upgrade exitoso a 0011. | **CERRADO** |
| **V9-M07** | **MEDIO** | Falta de categorización formal estricta de las tipologías de prueba y reporte de cobros en vivo | **Categorización Formal y Aislamiento 100% Libre de LIVE:** Demostrado en `test_v10_m07_test_categorization_and_zero_live_transfers` y documentado en `evidence/TEST_RESULTS_V10.md`, clasificando formalmente las pruebas en `MOCK_UNIT`, `HTTP_QA`, `DB_QA`, `PROVIDER_TEST_AUTHENTICATED` y `BLOCKED_EXTERNAL`. Confirmación de cero cobros reales en vivo y bloqueo de pasarelas no autorizadas. | **CERRADO** |

---

## 2. Batería Consolidada de Pruebas Automatizadas

| Suite de Pruebas | Entorno | Casos Ejecutados | Casos Aprobados | Tasa de Éxito |
|---|---|---|---|---|
| `tests/test_v10_security_auditoria_qa.py` | Isolated QA (`localhost:5433`) | 9 | 9 | **100%** |
| `tests/test_v9_security_auditoria_qa.py` | Isolated QA (`localhost:5433`) | 11 | 11 | **100%** |
| `tests/test_v8_security_auditoria_qa.py` | Isolated QA (`localhost:5433` / `:8005`) | 10 | 10 | **100%** |
| `tests/test_v7_security_auditoria_qa.py` | Isolated QA (`localhost:5433` / `:8005`) | 10 | 10 | **100%** |
| `tests/test_v6_security_auditoria_qa.py` | Isolated QA (`localhost:5433` / `:8005`) | 15 | 15 | **100%** |
| `tests/test_v5_security_auditoria_qa.py` | Isolated QA (`localhost:5433` / `:8005`) | 8 | 8 | **100%** |
| `tests/test_mercadopago_security_and_webhooks_qa.py` | Isolated QA (`localhost:5433` / `:8005`) | 18 | 18 | **100%** |
| `frontend/test/subscription_v6_security_test.dart` | Flutter Test SDK | 3 | 3 | **100%** |
| **TOTAL CONSOLIDADO** | **QA AISLADO** | **84** | **84** | **100%** |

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

Se ratifica la directriz corporativa obligatoria: **NO-GO PARA COBROS EN VIVO (LIVE PAYMENTS)** hasta que el Product Owner y el Auditor Independiente validen formalmente el contenido del paquete de código V10. El entorno de producción permanece completamente sellado y las pasarelas operan estrictamente en modo TEST.

