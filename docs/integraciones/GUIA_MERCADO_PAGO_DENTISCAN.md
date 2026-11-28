# GUÍA DE INTEGRACIÓN OFICIAL: MERCADO PAGO SANDBOX EN DENTISCAN
**Documento de Referencia Técnica y Académica para Proyecto de Tesis TP1**  
**Versión:** 1.0.0 — Octubre 2026  
**Área:** Arquitectura de Software & Pasarelas de Pago  

---

## TABLA DE CONTENIDOS (25 PUNTOS)

1. [Propósito de la Guía y Contexto Académico / Tesis DentiScan](#1-propósito-de-la-guía-y-contexto-académico)
2. [Entorno de Pruebas Oficial (Mercado Pago Developers Perú)](#2-entorno-de-pruebas-oficial-mercado-pago-perú)
3. [Credenciales de Integración y Seguridad (Gestión en variables de entorno)](#3-credenciales-de-integración-y-seguridad)
4. [Protocolo de Rotación de Credenciales Expuestas](#4-protocolo-de-rotación-de-credenciales-expuestas)
5. [Separación Estricta de Dominios Financieros: Dominio A vs Dominio B](#5-separación-estricta-de-dominios-financieros)
6. [Arquitectura del Proveedor de Pagos (Patrón Adapter y Factory)](#6-arquitectura-del-proveedor-de-pagos)
7. [Dominio A: Catálogo de Planes SaaS de DentiScan](#7-dominio-a-catálogo-de-planes-saas-de-dentiscan)
8. [Dominio A: Flujo de Checkout y Activación de Suscripción SaaS](#8-dominio-a-flujo-de-checkout-y-activación-saas)
9. [Dominio A: Cancelación y Pausa de Suscripción SaaS](#9-dominio-a-cancelación-y-pausa-de-suscripción)
10. [Dominio A: Historial y Descarga de Comprobantes Electrónicos](#10-dominio-a-historial-y-comprobantes-electrónicos)
11. [Dominio B: Persistencia Relacional con PostgreSQL (Alembic 0011)](#11-dominio-b-persistencia-relacional-alembic-0011)
12. [Dominio B: Registro y Tokenización de Tarjetas de Paciente (P-030)](#12-dominio-b-registro-y-tokenización-de-tarjetas)
13. [Dominio B: Integración Oficial de Yape (Single-Use OTP)](#13-dominio-b-integración-oficial-de-yape)
14. [Dominio B: Flujo Transaccional de 10 Pasos para Cobro de Cuotas](#14-dominio-b-flujo-transaccional-de-10-pasos)
15. [Dominio B: Manejo de Idempotencia mediante `attempt_id`](#15-dominio-b-manejo-de-idempotencia)
16. [Dominio B: Gestión de Errores Tipados de Pasarela](#16-dominio-b-gestión-de-errores-tipados)
17. [Dominio B: Manejo de Incertidumbre y Timeouts (`PENDING_RECONCILIATION`)](#17-dominio-b-manejo-de-incertidumbre-y-timeouts)
18. [Multi-Clínica: Aislamiento y Revocación de Autorizaciones Comerciales](#18-multi-clínica-aislamiento-y-revocaciones)
19. [Webhooks de Mercado Pago: Enrutamiento Inteligente en API Gateway](#19-webhooks-de-mercado-pago-enrutamiento-en-gateway)
20. [Seguridad Criptográfica de Webhooks: Validación de `x-signature` (HMAC-SHA256)](#20-seguridad-criptográfica-de-webhooks-x-signature)
21. [Protección contra Ataques de Repetición (Replay Attacks)](#21-protección-contra-ataques-de-repetición)
22. [Verificación Bidireccional Obligatoria (Secondary Verification Callback)](#22-verificación-bidireccional-obligatoria-callback)
23. [Cero Almacenamiento de Datos Sensibles (Cumplimiento PCI-DSS)](#23-cero-almacenamiento-de-datos-sensibles-pci-dss)
24. [Usuarios de Prueba y Tarjetas de Prueba Oficiales de Mercado Pago](#24-usuarios-de-prueba-y-tarjetas-de-prueba)
25. [Pasos para Ejecución de Pruebas Automatizadas en Entorno Aislado QA](#25-pasos-para-ejecución-de-pruebas-en-qa)

---

### 1. PROPÓSITO DE LA GUÍA Y CONTEXTO ACADÉMICO

Esta guía documenta la implementación e integración oficial de **Mercado Pago Sandbox** en la plataforma **DentiScan** (Proyecto de Tesis de Ingeniería de Sistemas / Software). Describe en detalle la coexistencia armónica de pasarelas (Mercado Pago y Culqi) bajo un patrón arquitectónico desacoplado, asegurando cumplimiento estricto de estándares financieros internacionales (**PCI-DSS**, **ISO 27001**, **HMAC-SHA256**) y las reglas de negocio aprobadas por el Product Owner.

---

### 2. ENTORNO DE PRUEBAS OFICIAL (MERCADO PAGO PERÚ)

Mercado Pago opera bajo dominios REST seguros en HTTPS:
- **Base URL API Oficial:** `https://api.mercadopago.com`
- **Documentación de Desarrolladores:** [https://www.mercadopago.com.pe/developers](https://www.mercadopago.com.pe/developers)
- **Modo Sandbox / Integración:** Los pagos y suscripciones de prueba no debitan dinero real de cuentas bancarias. Operan con tarjetas ficticias y números de teléfono simulados.

---

### 3. CREDENCIALES DE INTEGRACIÓN Y SEGURIDAD

DentiScan utiliza pares de llaves configuradas exclusivamente vía variables de entorno en archivos `.env.local` y variables del contenedor Docker:

| Variable de Entorno | Propósito | Ejemplo / Tipo |
| :--- | :--- | :--- |
| `MERCADOPAGO_ENVIRONMENT` | Modo de ejecución | `test` (o `production`) |
| `MERCADOPAGO_PUBLIC_KEY` | Tokenización en cliente Flutter | `<CONFIGURAR_TU_MERCADOPAGO_PUBLIC_KEY>` |
| `MERCADOPAGO_ACCESS_TOKEN`| Token privado servidor backend | `<CONFIGURAR_TU_MERCADOPAGO_ACCESS_TOKEN>` |
| `MERCADOPAGO_WEBHOOK_SECRET`| Llave HMAC para verificar x-signature | Secreta de consola de desarrolladores |

> [!CAUTION]
> **Regla Inviolable:** Jamás almacenar el `ACCESS_TOKEN` o el `WEBHOOK_SECRET` en repositorios Git, archivos `.dart`, código JavaScript del frontend ni registros de auditoría (`logger`).

---

### 4. PROTOCOLO DE ROTACIÓN DE CREDENCIALES EXPUESTAS

Si las credenciales de prueba aparecen en capturas de pantalla, correos o reportes compartidos, deben considerarse potencialmente comprometidas. Para rotarlas:

1. Ingresar al Panel de Desarrolladores de Mercado Pago: [https://www.mercadopago.com.pe/developers/panel/app](https://www.mercadopago.com.pe/developers/panel/app).
2. Seleccionar la aplicación correspondiente (ej. N.º `[ID_DE_TU_APLICACION]`).
3. Navegar a **Credenciales de prueba** y pulsar el botón **Renovar credenciales**.
4. Actualizar el archivo `.env.local` en la raíz del proyecto y reiniciar los contenedores de prueba:
   ```powershell
   docker restart dentiscan-subscription-test dentiscan-clinic-test dentiscan-gateway-test
   ```

---

### 5. SEPARACIÓN ESTRICTA DE DOMINIOS FINANCIEROS

DentiScan prohíbe terminantemente la mezcla de contextos comerciales:

```
┌────────────────────────────────────────────────────────┐
│                      DENTISCAN                         │
├───────────────────────────┬────────────────────────────┤
│ DOMINIO A: SUSCRIPCIÓN    │ DOMINIO B: CUOTAS CLÍNICAS │
│ (Dentist SaaS Access)     │ (Patient Dental Treatment) │
├───────────────────────────┼────────────────────────────┤
│ • Odontólogo paga a Denti │ • Paciente paga a la       │
│   Scan por uso de app     │   clínica por brackets     │
│ • Servicio: subscription_ │ • Servicio: clinic_service │
│   service                 │ • Esquema: clinic_schema   │
│ • Esquema: subscription_  │   (Alembic 0011)           │
│   schema                  │ • Tablas: installments,    │
│ • Tablas: subscriptions,  │   installment_plans,       │
│   subscription_invoices   │   payment_transactions     │
│ • Prohibido relacionar con│ • Prohibido relacionar con │
│   installment_id          │   subscription_id          │
└───────────────────────────┴────────────────────────────┘
```

---

### 6. ARQUITECTURA DEL PROVEEDOR DE PAGOS

Implementada bajo el patrón **Adapter / Factory** en `backend/clinic_service/app/services/payment_provider.py`:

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

Permite alternar entre Mercado Pago, Culqi o simuladores en memoria sin modificar la lógica del controlador de cuotas.

---

### 7. DOMINIO A: CATÁLOGO DE PLANES SAAS DE DENTISCAN

Gestionado en `subscription_schema.plans`:
1. `TRIAL`: Periodo de prueba gratuito (6 meses) asignado automáticamente al registrar un nuevo odontólogo.
2. `PRO_MONTHLY`: Plan Profesional Mensual (S/. 149.00 / mes) con diagnósticos IA ilimitados y módulo de periodoncia.
3. `CLINIC_ANNUAL`: Plan Clínica Anual (S/. 1,490.00 / año) para consultorios con múltiples sillones y odontólogos asociados.

---

### 8. DOMINIO A: FLUJO DE CHECKOUT Y ACTIVACIÓN SAAS

1. Odontólogo autenticado consulta `GET /api/v1/subscriptions/plans`.
2. Envía `POST /api/v1/subscriptions/checkout` con `plan_code`, `card_token` y `attempt_id`.
3. Gateway valida JWT y delega a `Subscription Service`.
4. El servicio invoca `MercadoPagoSubscriptionClient` para registrar la suscripción.
5. Se genera una factura en `subscription_schema.subscription_invoices` con número de serie fiscal (ej. `B001-00000001`).
6. La suscripción cambia a estado `ACTIVE` con fecha de término a 30 días o 365 días.

---

### 9. DOMINIO A: CANCELACIÓN Y PAUSA DE SUSCRIPCIÓN

- **Cancelación:** `POST /api/v1/subscriptions/cancel` actualiza el estado a `CANCELLED`, desactiva la renovación automática y revoca el cobro recurrente en Mercado Pago.
- **Pausa Temporal:** `POST /api/v1/subscriptions/pause` actualiza el estado a `PAUSED` (por ejemplo, vacaciones del odontólogo), congelando el cómputo de días restantes.

---

### 10. DOMINIO A: HISTORIAL Y COMPROBANTES ELECTRÓNICOS

- `GET /api/v1/subscriptions/invoices`: Lista comprobantes emitidos para el odontólogo autenticado.
- `GET /api/v1/subscriptions/invoices/{id}`: Detalle del comprobante con validación de propiedad multi-tenant (el odontólogo B recibe HTTP 403 al intentar acceder al comprobante del odontólogo A).
- `GET /api/v1/subscriptions/invoices/{id}/download`: Renderizado HTML del comprobante listo para impresión o exportación PDF.

---

### 11. DOMINIO B: PERSISTENCIA RELACIONAL (ALEMBIC 0011)

Las tablas financieras en PostgreSQL QA (`dentiscan_test_db`, puerto 5433) son:
- `clinic_schema.patient_payment_methods`: Métodos guardados (1 tarjeta y 1 Yape por paciente).
- `clinic_schema.installment_plans`: Planes de financiamiento asociados a presupuestos clínicos (`treatment_budgets`).
- `clinic_schema.installments`: Cuotas individuales con estados (`PENDING`, `IN_PROCESS`, `PAID`, `OVERDUE`).
- `clinic_schema.payment_transactions`: Libro mayor de transacciones con trazabilidad de pasarela e idempotencia.
- `clinic_schema.patient_merchant_authorizations`: Autorizaciones comerciales explícitas hacia clínicas receptoras.

---

### 12. DOMINIO B: REGISTRO Y TOKENIZACIÓN DE TARJETAS (P-030)

En la pantalla **P-030** de Flutter:
1. El SDK cliente de Mercado Pago tokeniza el número de tarjeta y CVV hacia `https://api.mercadopago.com/v1/card_tokens`.
2. DentiScan recibe únicamente el token temporal (ej. `mp_tok_...`).
3. El Gateway invoca `POST /internal/patients/{user_id}/payment-methods`.
4. Si el paciente ya tiene una tarjeta activa, se rechaza inmediatamente con **HTTP 409 Conflict** (Invariante P-030).
5. Se guardan únicamente `last_four`, `brand`, fecha de expiración y el token. **CERO PAN** es almacenado.

---

### 13. DOMINIO B: INTEGRACIÓN OFICIAL DE YAPE

Mercado Pago Perú soporta cobros mediante Yape en la Payments API (`/v1/payments`):
- `payment_method_id`: `"yape"`
- `payment_type_id`: `"debit_card"`
- `payer.phone`: Código de área `51` y número de 9 dígitos.
- `token`: Token de autorización con el código OTP de 6 dígitos ingresado por el paciente.
- **Regla PO:** El código OTP es de un solo uso por transacción y tiene vida útil máxima de 90 segundos. **Queda terminantemente prohibido almacenar el OTP en bases de datos o logs.**

---

### 14. DOMINIO B: FLUJO TRANSACCIONAL DE 10 PASOS PARA CUOTAS

```mermaid
sequenceDiagram
    autonumber
    actor Paciente
    participant Gateway
    participant ClinicService
    participant MercadoPago
    participant PostgreSQL_QA

    Paciente->>Gateway: POST /api/v1/patient/installments/{id}/pay
    Gateway->>ClinicService: POST /internal/patients/installments/{id}/pay
    ClinicService->>PostgreSQL_QA: 1. SELECT cuota FOR UPDATE (Lock pesimista)
    ClinicService->>PostgreSQL_QA: 2. Validar attempt_id (Idempotencia temprana)
    ClinicService->>PostgreSQL_QA: 3. Validar estado cuota != 'PAID'
    ClinicService->>PostgreSQL_QA: 4. Validar método de pago activo
    ClinicService->>PostgreSQL_QA: 5. Validar autorización clínica vigente
    ClinicService->>PostgreSQL_QA: 6. Generar REC-YYYYMMDD-XXXX
    ClinicService->>PostgreSQL_QA: 7. Convertir monto exacto a centavos
    ClinicService->>MercadoPago: 8. POST /v1/payments (Tarjetas o Yape)
    MercadoPago-->>ClinicService: 8b. Respuesta (approved / in_process / rejected)
    ClinicService->>PostgreSQL_QA: 9. Amortizar cuota (paid_amount, pending_balance)
    ClinicService->>PostgreSQL_QA: 10. INSERT PaymentTransaction (COMPLETED) + COMMIT
    ClinicService-->>Gateway: 200 OK con recibo y saldos actualizados
    Gateway-->>Paciente: Confirmación exitosa en pantalla Flutter
```

---

### 15. DOMINIO B: MANEJO DE IDEMPOTENCIA MEDIANTE `attempt_id`

Para prevenir dobles cobros ante reintentos de red del paciente:
- El cliente móvil envía un `attempt_id` único (UUID v4).
- En el Paso 2, `Clinic Service` busca en `clinic_schema.payment_transactions` si existe una transacción con `idempotency_key == attempt_id`.
- Si ya existe y está `COMPLETED`, devuelve inmediatamente la respuesta almacenada sin invocar a Mercado Pago ni alterar los saldos de la cuota.

---

### 16. DOMINIO B: GESTIÓN DE ERRORES TIPADOS

Cuando el emisor rechaza el cobro:
- **Tarjeta declinada o fondos insuficientes:** Se captura `MercadoPagoPaymentDeclinedError`, se registra una transacción en estado `FAILED` para auditoría, se realiza `rollback` de la cuota y se retorna **HTTP 400 Bad Request** con el motivo bancario.
- El saldo de la cuota y del plan permanece intacto.

---

### 17. DOMINIO B: MANEJO DE INCERTIDUMBRE Y TIMEOUTS

Si ocurre un `TimeoutException` al conectar con Mercado Pago:
1. La cuota se coloca en estado transitorio `IN_PROCESS`.
2. Se registra la transacción como `PENDING_RECONCILIATION`.
3. El servicio responde con **HTTP 202 Accepted** informando al usuario que el pago está en verificación.
4. El webhook de confirmación o un worker de reconciliación asíncrona completará la amortización una vez recibido el evento de Mercado Pago.

---

### 18. MULTI-CLÍNICA: AISLAMIENTO Y REVOCACIONES

- Los métodos de pago pertenecen al paciente (`user_id`).
- Para autorizar a una clínica a debitar cuotas de tratamiento, se crea un registro en `clinic_schema.patient_merchant_authorizations`.
- Si el paciente revoca el consentimiento (`status = 'REVOKED'`), cualquier intento de cobro automático por parte de dicha clínica es bloqueado en el Paso 5 con HTTP 400.

---

### 19. WEBHOOKS DE MERCADO PAGO: ENRUTAMIENTO EN GATEWAY

El Gateway expone un receptor único en `POST /api/v1/webhooks/mercadopago`:
- Inspecciona el parámetro `type`, `topic` o campo `action`.
- Si el evento corresponde a suscripciones (`subscription_preapproval`, `subscription_authorized_payment`), lo reenvía a `Subscription Service`.
- Si corresponde a pagos de cuotas (`payment`, `payment.created`, `payment.updated`), lo reenvía a `Clinic Service`.

---

### 20. SEGURIDAD CRIPTOGRÁFICA DE WEBHOOKS (`x-signature`)

Mercado Pago envía la cabecera `x-signature: ts=[timestamp],v1=[hash]` junto a `x-request-id`.

Algoritmo de validación implementado:
1. Extraer `ts` y `v1`.
2. Extraer `data.id` (o parámetro de la URL).
3. Construir la plantilla: `id:[data.id];request-id:[x-request-id];ts:[ts];`.
4. Calcular el HMAC-SHA256 utilizando `MERCADOPAGO_WEBHOOK_SECRET`.
5. Comparar el hash obtenido con `v1` utilizando `hmac.compare_digest` en tiempo constante (protección contra ataques de canal lateral / timing attacks).

---

### 21. PROTECCIÓN CONTRA ATAQUES DE REPETICIÓN

El backend calcula:
$$\Delta t = |t_{\text{servidor}} - t_{\text{ts}}|$$
Si $\Delta t > 300\text{ segundos}$ (5 minutos), el webhook se descarta automáticamente con HTTP 401 Unauthorized, impidiendo que un atacante capture un paquete de red legítimo y lo retransmita para duplicar amortizaciones.

---

### 22. VERIFICACIÓN BIDIRECCIONAL OBLIGATORIA (CALLBACK)

**Regla de Oro:** DentiScan jamás confía únicamente en el contenido de un webhook entrante.
Antes de amortizar en PostgreSQL:
1. El backend realiza una llamada HTTPS saliente con su `ACCESS_TOKEN` privado a `GET /v1/payments/{payment_id}`.
2. Comprueba que el estado oficial sea `approved` o `accredited`.
3. Comprueba que el monto coincida exactamente con la cuota.
4. Comprueba que la moneda sea `PEN`.
5. Comprueba que `metadata.installment_id` coincida con la cuota de la base de datos.
Si cualquiera de estas comprobaciones falla, la amortización es cancelada inmediatamente.

---

### 23. CERO ALMACENAMIENTO DE DATOS SENSIBLES (PCI-DSS)

- **Cero PAN (Primary Account Number):** Sólo se almacenan los últimos 4 dígitos (`last_four`) y la marca comercial (`brand`).
- **Cero CVV / CVC:** Descartado inmediatamente tras la tokenización.
- **Cero OTP:** Códigos de Yape efímeros en memoria, nunca persistidos en disco.
- **Enmascaramiento en logs:** Filtro regex que reemplaza números de tarjeta, CVV, OTP y Access Tokens por `***MASKED***`.

---

### 24. USUARIOS DE PRUEBA Y TARJETAS DE PRUEBA

Mercado Pago provee tarjetas oficiales de prueba para Perú:

| Marca | Número de Tarjeta | Vencimiento | CVV | Resultado Esperado |
| :--- | :--- | :--- | :--- | :--- |
| **Visa (Aprobada)** | `4242 4242 4242 4242` | `11/29` | `123` | Pago aprobado (Status: `approved`) |
| **Mastercard (Aprobada)** | `5555 5555 5555 5555` | `12/30` | `456` | Pago aprobado (Status: `approved`) |
| **Tarjeta Declinada** | `4000 0000 0000 0002` | `10/28` | `789` | Fondos insuficientes / rechazo bancario |

**Cuenta de prueba de Mercado Pago Perú:**
- App ID: `[CONFIGURADO_EN_ENV]`
- Usuario de prueba: `TESTUSER_SAMPLE`

---

### 25. PASOS PARA EJECUCIÓN DE PRUEBAS EN QA

Para reproducir la batería completa de pruebas automatizadas:

1. Abrir terminal de PowerShell en la raíz del proyecto.
2. Definir el cerrojo de seguridad de QA:
   ```cmd
   set DENTISCAN_TEST_ENV=isolated_qa&& pytest tests/test_mercadopago_subscriptions_qa.py tests/test_mercadopago_patient_payments_qa.py tests/test_mercadopago_security_and_webhooks_qa.py -v
   ```
3. Verificar que las **39 pruebas de Mercado Pago** (y las 15 de Culqi, para un total de **54 pruebas**) resulten en `PASSED` al 100%.
4. Comprobar que la base productiva `dentiscan_db` (puerto 5432) permanezca completamente intacta:
   ```powershell
   python scratch/verify_production_untouched.py
   ```

