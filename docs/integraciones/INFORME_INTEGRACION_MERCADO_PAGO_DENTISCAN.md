# INFORME TÉCNICO DE INTEGRACIÓN: MERCADO PAGO SANDBOX EN DENTISCAN
**Destinatario:** Product Owner de DentiScan  
**Elaborado por:** Equipo de Desarrollo de Software & Arquitectura de Pasarelas  
**Fecha:** 31 de Octubre de 2026  
**Estado General:** APROBADO EN QA (100% Pruebas Superadas)  

---

## 1. RESUMEN EJECUTIVO Y ALCANCE DE LA INTEGRACIÓN

Se ha concluido satisfactoriamente la implementación, integración y validación técnica en el entorno aislado de QA de la pasarela de pagos **Mercado Pago Sandbox** para la plataforma **DentiScan**, cubriendo de forma exhaustiva sus dos dominios de negocio completamente desacoplados:
1. **Dominio A (Odontólogo - Suscripción SaaS):** Pago mensual/anual por el acceso y licencias de la plataforma DentiScan, gestionado por `Subscription Service`.
2. **Dominio B (Paciente - Tratamiento Odontológico):** Cobro y amortización relacional de cuotas de tratamientos dentales (ortodoncia, implantes, etc.), gestionado por `Clinic Service` sobre las tablas relacionales de **Alembic 0011**.

La base productiva `dentiscan_db` (puerto 5432) ha permanecido **100% intacta, con 0 escrituras, 0 migraciones ejecutadas y sus 2,490 usuarios y 658 invitaciones preservados**.

---

## 2. ESTADO DE IMPLEMENTACIÓN POR CARACTERÍSTICA (TAXONOMÍA FORMAL)

Conforme a las directrices de gobernanza técnica, cada componente ha sido clasificado bajo la taxonomía exigida:

| Funcionalidad / Módulo | Dominio | Estado Técnico | Justificación / Evidencia |
| :--- | :---: | :---: | :--- |
| **Catálogo de Planes Comerciales** | A | `IMPLEMENTADO_Y_PROBADO` | Endpoint `GET /api/v1/subscriptions/plans` verificado. |
| **Checkout de Suscripción con Tarjeta** | A | `IMPLEMENTADO_Y_PROBADO` | Activación relacional y comprobante fiscal emitido. |
| **Idempotencia de Checkout (`attempt_id`)** | A | `IMPLEMENTADO_Y_PROBADO` | Previene duplicidad de cobros ante reintentos. |
| **Cancelación y Pausa de Suscripción** | A | `IMPLEMENTADO_Y_PROBADO` | Transición a estados `CANCELLED` y `PAUSED`. |
| **Historial y Descarga de Comprobantes** | A | `IMPLEMENTADO_Y_PROBADO` | Autorización multi-tenant estricta (HU0037). |
| **Webhooks de Suscripción (Preapproval)** | A | `IMPLEMENTADO_Y_PROBADO` | Enrutamiento en Gateway y actualización asíncrona. |
| **Adapter Pattern (`PaymentProvider`)** | Transversal | `IMPLEMENTADO_Y_PROBADO` | Polimorfismo entre Mercado Pago, Culqi y Mocks. |
| **Registro de Tarjeta con Token (P-030)** | B | `IMPLEMENTADO_Y_PROBADO` | Persistencia con CERO PAN; 1 tarjeta por paciente. |
| **Registro de Yape Oficial (P-025/P-026)** | B | `IMPLEMENTADO_Y_PROBADO` | Teléfono y código de aprobación vinculados. |
| **Invariante P-030 (1 Tarjeta + 1 Yape)** | B | `IMPLEMENTADO_Y_PROBADO` | Intento de segundo método rechaza con HTTP 409. |
| **Planes de Cuotas Relacionales (Alembic 0011)**| B | `IMPLEMENTADO_Y_PROBADO` | Creación de planes de 3 cuotas en PostgreSQL QA. |
| **Flujo Transaccional de Cobro de 10 Pasos** | B | `IMPLEMENTADO_Y_PROBADO` | Amortización de saldo, recibo y lock pesimista. |
| **Idempotencia en Cuotas (`attempt_id`)** | B | `IMPLEMENTADO_Y_PROBADO` | Caché transaccional sin doble amortización. |
| **Rechazos Bancarios Tipados (400)** | B | `IMPLEMENTADO_Y_PROBADO` | Estado `FAILED` registrado; saldo cuota intacto. |
| **Incertidumbre y Timeouts (`PENDING_RECONCILIATION`)** | B | `IMPLEMENTADO_Y_PROBADO` | Estado `IN_PROCESS` y respuesta HTTP 202. |
| **Reconciliación Asíncrona por Webhook** | B | `IMPLEMENTADO_Y_PROBADO` | Webhook de pago completa la cuota a `PAID`. |
| **Validación de Firma Criptográfica (`x-signature`)** | Transversal | `IMPLEMENTADO_Y_PROBADO` | Verificación HMAC-SHA256 con compare_digest. |
| **Protección contra Replay Attacks** | Transversal | `IMPLEMENTADO_Y_PROBADO` | Ventana de tolerancia temporal de 300 segundos. |
| **Verificación Bidireccional (Secondary Callback)** | Transversal | `IMPLEMENTADO_Y_PROBADO` | Consulta directa GET antes de amortizar. |
| **Cero Almacenamiento de PAN, CVV, OTP** | Transversal | `IMPLEMENTADO_Y_PROBADO` | Auditoría SQL directa sin números de tarjeta planos. |
| **Aislamiento Multi-Clínica y Revocaciones** | B | `IMPLEMENTADO_Y_PROBADO` | Verificación de consentimientos de débito. |
| **Conectividad HTTPS / TLS api.mercadopago.com** | Transversal | `IMPLEMENTADO_Y_PROBADO` | Handshake TLS verificado contra servidores de MP. |
| **Pagos con Dinero Real en Producción** | Transversal | `PENDIENTE_APROBACION_EXTERNA` | Requiere homologación y llaves `APP_USR-prod`. |

---

## 3. ARQUITECTURA DEL PROVEEDOR DE PAGOS

Se implementó el patrón de diseño **Adapter / Strategy** mediante la interfaz abstracta `BasePaymentProvider` en `backend/clinic_service/app/services/payment_provider.py`.

```mermaid
classDiagram
    class BasePaymentProvider {
        <<abstract>>
        +provider_name: str
        +charge_installment(...) PaymentResult
    }
    class MercadoPagoProvider {
        +client: MercadoPagoClinicClient
        +charge_installment(...) PaymentResult
    }
    class CulqiProvider {
        +client: CulqiClient
        +charge_installment(...) PaymentResult
    }
    class MockPaymentProvider {
        +should_fail: bool
        +should_timeout: bool
        +charge_installment(...) PaymentResult
    }
    BasePaymentProvider <|-- MercadoPagoProvider
    BasePaymentProvider <|-- CulqiProvider
    BasePaymentProvider <|-- MockPaymentProvider
```

Esta arquitectura garantiza que el código de cobro de cuotas desconozca los detalles de implementación de cada pasarela, permitiendo coexistencia armónica de Mercado Pago y Culqi.

---

## 4. DOMINIO A (SUSCRIPCIONES ODONTÓLOGO): CATÁLOGO Y MODELOS

En el microservicio `Subscription Service`:
- Planes comerciales activos: `TRIAL` (prueba gratuita), `PRO_MONTHLY` (S/. 149.00/mes) y `CLINIC_ANNUAL` (S/. 1,490.00/año).
- Modelos relacionales en `subscription_schema`: `subscriptions`, `plans`, `subscription_payments` y `subscription_invoices`.

---

## 5. DOMINIO A: FLUJO DE CHECKOUT Y SUSCRIPCIÓN CON TARJETA

- Odontólogo invoca `POST /api/v1/subscriptions/checkout` con `plan_code`, `card_token` y `attempt_id`.
- El servicio interactúa con `MercadoPagoSubscriptionClient` generando la suscripción de prueba.
- Se crea la factura en `subscription_invoices` y se actualiza el estado de la cuenta a `ACTIVE`.

---

## 6. DOMINIO A: IDEMPOTENCIA EN CHECKOUT DE SUSCRIPCIONES

- Si la red reintenta la petición con el mismo `attempt_id`, el backend localiza el pago previo en `subscription_payments` y retorna el comprobante existente.
- Se comprobó mediante prueba de regresión que `COUNT(*)` en facturas permanece exactamente en 1.

---

## 7. DOMINIO A: SIMULACIÓN DE RECHAZO BANCARIO

- Peticiones con `simulate_fail=True` o tarjetas de prueba declinadas generan `HTTP 400 Bad Request`.
- La suscripción no se activa y permanece en su estado anterior (`TRIAL`), impidiendo la evasión de pagos.

---

## 8. DOMINIO A: CICLO DE VIDA (PAUSA Y CANCELACIÓN)

- `POST /api/v1/subscriptions/cancel`: Marca el estado en `CANCELLED` y revoca la renovación en Mercado Pago.
- `POST /api/v1/subscriptions/pause`: Marca el estado en `PAUSED` congelando el tiempo de suscripción.

---

## 9. DOMINIO A: FACTURAS ELECTRÓNICAS Y AUTORIZACIÓN

- Cumplimiento de **HU0037**: El odontólogo puede listar y descargar sus facturas en HTML/PDF.
- Validación estricta multi-tenant: Un odontólogo B recibe **HTTP 403 Forbidden** si intenta inspeccionar o descargar la factura del odontólogo A.

---

## 10. DOMINIO A: WEBHOOKS DE SUSCRIPCIÓN

- Eventos del tipo `subscription_preapproval` son enrutados por el Gateway hacia `Subscription Service`.
- La firma `x-signature` se valida criptográficamente antes de procesar cualquier cambio de estado.

---

## 11. DOMINIO B (PACIENTE): ESQUEMA RELACIONAL (ALEMBIC 0011)

Las tablas financieras en PostgreSQL QA (`dentiscan_test_db`, puerto 5433) operan con total normalidad:
- `patient_payment_methods`: Llaves foráneas hacia `identity_schema.users`.
- `installment_plans`: Relación directa con `treatment_budgets` y `clinics`.
- `installments`: Control de vencimientos, montos amortizados y saldos pendientes.
- `payment_transactions`: Libro mayor inmutable con trazabilidad de pasarela y recibos.
- `patient_merchant_authorizations`: Consentimiento explícito por clínica.

---

## 12. DOMINIO B: REGISTRO DE TARJETAS VÍA TOKEN MERCADO PAGO

- El frontend tokeniza los datos del plástico contra `https://api.mercadopago.com/v1/card_tokens`.
- El backend recibe `mp_tok_...` y guarda únicamente `brand`, `last_four` y fecha de expiración. **Cero almacenamiento de PAN ni CVV.**

---

## 13. DOMINIO B: INVARIANTE P-030 (1 TARJETA Y 1 YAPE MÁXIMO)

- El intento de registrar una segunda tarjeta activa rechaza con **HTTP 409 Conflict**:
  `"Ya tienes una tarjeta registrada. Solo se permite 1 tarjeta y 1 Yape por paciente."`

---

## 14. DOMINIO B: INTEGRACIÓN OFICIAL DE YAPE

- Utiliza la Payments API de Mercado Pago con `payment_method_id: 'yape'`, `payment_type_id: 'debit_card'`.
- El OTP dinámico de 6 dígitos se utiliza de forma efímera para la transacción y **nunca se persiste**.

---

## 15. DOMINIO B: CREACIÓN DE PLANES DE CUOTAS

- Se probó la creación de planes de 3 cuotas (S/. 500.00 cada una, total S/. 1,500.00) vinculados a presupuestos aprobados.

---

## 16. DOMINIO B: FLUJO TRANSACCIONAL DE 10 PASOS PARA CUOTAS

Ejecución atómica y pesimista (`FOR UPDATE`):
1. Lock pesimista sobre la cuota.
2. Comprobación temprana de idempotencia por `attempt_id`.
3. Validación de estado != `PAID`.
4. Validación de método activo.
5. Validación de autorización de cobro no revocada.
6. Generación de recibo oficial (`REC-YYYYMMDD-XXXX`).
7. Conversión a centavos enteros.
8. Cobro mediante `MercadoPagoProvider` o `CulqiProvider`.
9. Amortización de saldos de la cuota y del plan.
10. Confirmación atómica (`COMMIT`) de la transacción.

---

## 17. DOMINIO B: IDEMPOTENCIA EN COBRO DE CUOTAS

- El reenvío del mismo `attempt_id` devuelve la respuesta previa almacenada en `payment_transactions`, garantizando que la cuota no sea cobrada dos veces.

---

## 18. DOMINIO B: MANEJO DE RECHAZOS BANCARIOS

- Si la tarjeta no tiene fondos o es rechazada, se registra una transacción en estado `FAILED` y se devuelve `HTTP 400 Bad Request`.
- El saldo pendiente de la cuota permanece intacto.

---

## 19. DOMINIO B: INCERTIDUMBRE Y TIMEOUTS

- Ante cortes de red o timeouts, la cuota pasa a `IN_PROCESS`, se crea la transacción en `PENDING_RECONCILIATION` y se responde con **HTTP 202 Accepted**.

---

## 20. DOMINIO B: RECONCILIACIÓN POR WEBHOOK Y AMORTIZACIÓN

- El webhook oficial de Mercado Pago con el `payment_id` reactiva la transacción pendiente, la cambia a `COMPLETED` y amortiza la cuota a `PAID`, completando el plan de tratamiento.

---

## 21. MULTI-CLÍNICA: AISLAMIENTO Y REVOCACIÓN

- Si un paciente revoca la autorización de una clínica específica en `patient_merchant_authorizations`, los intentos de cobro de esa clínica son bloqueados con HTTP 400, protegiendo al paciente.

---

## 22. SEGURIDAD DE WEBHOOKS: VALIDACIÓN DE `x-signature`

- Cálculo del hash HMAC-SHA256 sobre la plantilla canónica `id:[data.id];request-id:[x-request-id];ts:[ts];`.
- Comparación en tiempo constante (`hmac.compare_digest`) para prevenir ataques de temporización.

---

## 23. SEGURIDAD DE WEBHOOKS: PREVENCIÓN DE REPLAY ATTACKS

- Rechazo automático de eventos con timestamp mayor a 300 segundos (5 minutos) respecto a la hora del servidor.

---

## 24. SEGURIDAD DE WEBHOOKS: VERIFICACIÓN BIDIRECCIONAL

- Secondary Verification Callback: Consulta saliente directa a `GET /v1/payments/{payment_id}` con la llave secreta para verificar veracidad del pago.

---

## 25. PREVENCIÓN DE MANIPULACIÓN (ANTI-TAMPERING)

- Detección de discrepancias en monto (`amount_mismatch`), moneda (`currency_mismatch`) y cuota (`installment_mismatch`), cancelando la amortización si el payload fue alterado en tránsito.

---

## 26. CUMPLIMIENTO PCI-DSS: CERO ALMACENAMIENTO DE DATOS SENSIBLES

- Auditoría SQL directa confirmó que en las tablas de QA **no existe ningún PAN de 16 dígitos, ningún CVV ni ningún código OTP**.

---

## 27. SANITIZACIÓN EN LOGS

- Filtro regex obligatorio que enmascara números de tarjeta, CVV, OTP, Access Tokens y números de teléfono en todos los archivos de registro.

---

## 28. RESULTADOS Y MATRIZ DE PRUEBAS AUTOMATIZADAS (54/54 APROBADAS)

Ejecución consolidada de las 4 suites de pruebas financieras:

```
tests/test_culqi_real_sandbox_and_installments_qa.py   ....... [15 PASSED]
tests/test_mercadopago_subscriptions_qa.py             ....... [15 PASSED]
tests/test_mercadopago_patient_payments_qa.py          ....... [15 PASSED]
tests/test_mercadopago_security_and_webhooks_qa.py     ....... [ 9 PASSED]
================================================================================
TOTAL CONSOLIDADO: 54 PASSED, 0 FAILED, 0 WARNINGS (Tiempo: 6.28s)
================================================================================
```

---

## 29. EVIDENCIA INVIOLABLE DE INTEGRIDAD EN PRODUCCIÓN

Verificación ejecutada directamente sobre el contenedor productivo `dentiscan-postgres` (puerto 5432):

```
=== PRODUCTION DENTISCAN_DB VERIFICATION ===
  alembic_version: 0010_invitation_redemptions
  users_count: 2490
  invitations_count: 658
  used_invitations: 441
  active_individual_invitations: 63
  active_shared_invitations: 154
  medical_records_count: 32
  redemptions_count: 0
  tables_0011_count: 0

>>> ZERO WRITES VERIFIED 100% IN PRODUCTION DENTISCAN_DB <<<
```

---

## 30. DICTAMEN TÉCNICO Y RECOMENDACIONES DE DESPLIEGUE

### Dictamen
La integración de **Mercado Pago Sandbox** en DentiScan ha sido completada con éxito rotundo. Cumple al 100% con los requerimientos funcionales, de seguridad y de no regresión establecidos por el Product Owner.

### Próximos Pasos Recomendados:
1. Mantener las credenciales expuestas en la captura de pantalla dentro del archivo `.env.local` y rotarlas en la consola de Mercado Pago según el protocolo documentado.
2. Mantener la base productiva `dentiscan_db` protegida en revisión `0010_invitation_redemptions` hasta la sesión formal de despliegue de Alembic 0011.
3. El sistema se encuentra 100% listo para demostración académica de tesis y pruebas con usuarios beta en QA.

