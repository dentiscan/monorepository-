# DentiScan — Changelog Detallado de Implementación V12

**Versión:** 12.0.0  
**Fecha:** 31 de octubre de 2026 / 1 de noviembre de 2026  
**Referencia:** Subsanación de `AUDITORIA_INDEPENDIENTE_V11.md` y ejecución de `MATRIZ_ACEPTACION_V12.md`  

---

## 1. Migraciones de Base de Datos (Alembic)

### `backend/clinic_service/alembic/versions/0012_v12_financial_mandates_and_plans_schema.py`
- **Adición de Columnas a `clinic_schema.installment_plans`:**
  - `charge_mode` (VARCHAR(20), server_default 'MANUAL', CHECK IN ('MANUAL', 'AUTO_DEBIT')).
  - `payment_method_id` (UUID, nullable, Foreign Key hacia `clinic_schema.patient_payment_methods.id` con `ON DELETE RESTRICT`).
  - `authorization_id` (UUID, nullable, Foreign Key hacia `clinic_schema.patient_merchant_authorizations.id` con `ON DELETE RESTRICT`).
  - `currency` (VARCHAR(3), server_default 'PEN', CHECK IN ('PEN')).
  - `budget_version` (INTEGER, server_default '1').
  - Creación de índices relacionales `ix_installment_plans_payment_method_id` y `ix_installment_plans_authorization_id`.
- **Modificación de Columnas y Restricciones en `clinic_schema.patient_merchant_authorizations`:**
  - Alteración de valor por defecto de `status`: server_default 'PENDING' (subsanando V11-M07).
  - Alteración de valor por defecto de `consent_given`: server_default 'false' (subsanando V11-M07).
  - Adición de `terms_version` (VARCHAR(50), nullable).
  - Adición de `terms_hash` (VARCHAR(64), nullable, almacena SHA-256 del texto legal).
  - Adición de `actor_id` (UUID, nullable, FK lógica al usuario paciente que otorgó el consentimiento).
  - Adición de `channel` (VARCHAR(50), server_default 'MOBILE_APP').
- **Nueva Tabla Append-Only para Auditoría Inmutable (V11-M08):**
  - Creación de `clinic_schema.patient_merchant_authorization_events`:
    - `id` (UUID, Primary Key).
    - `authorization_id` (UUID, FK a `patient_merchant_authorizations.id` con `ON DELETE CASCADE`).
    - `event_type` (VARCHAR(50), NOT NULL, ej: 'CONSENT_GRANTED', 'CONSENT_REVOKED').
    - `terms_version` (VARCHAR(50), nullable).
    - `terms_hash` (VARCHAR(64), nullable).
    - `actor_id` (UUID, NOT NULL).
    - `channel` (VARCHAR(50), server_default 'MOBILE_APP').
    - `notes` (TEXT, nullable).
    - `created_at` (TIMESTAMPTZ, server_default NOW()).
  - Creación de índice `ix_pma_events_auth_id` para trazabilidad cronológica.
- **Guardia Anti-Destrucción en Downgrade:**
  - Implementación de chequeo preventivo: si existen registros en `patient_merchant_authorization_events` o planes en modalidad `AUTO_DEBIT`, el downgrade aborta inmediatamente con `RuntimeError` para proteger la evidencia de auditoría y evitar huérfanos financieros.

---

## 2. Modelos ORM (SQLAlchemy)

### `backend/clinic_service/app/models/clinic.py`
- Actualización de `InstallmentPlan`:
  - Declaración de campos `charge_mode`, `payment_method_id`, `authorization_id`, `currency`, `budget_version`.
  - Definición de relaciones `payment_method` y `authorization`.
- Actualización de `PatientMerchantAuthorization`:
  - Declaración de `terms_version`, `terms_hash`, `actor_id`, `channel`.
  - Declaración de relación `events = relationship("PatientMerchantAuthorizationEvent", back_populates="authorization", cascade="all, delete-orphan")`.
- Nuevo Modelo `PatientMerchantAuthorizationEvent`:
  - Mapeo completo de la tabla `clinic_schema.patient_merchant_authorization_events`.

---

## 3. Esquemas de Datos y Validación (Pydantic V2)

### `backend/clinic_service/app/schemas/patient_payments.py`
- **Validador Monetario Estricto (`MonetaryAmount`):**
  - Implementación de `validate_monetary_amount` con `BeforeValidator`:
    - Prohíbe valores nulos, cadenas vacías, `"NaN"`, `"Infinity"`, `"-Infinity"`.
    - Prohíbe valores exponenciales infinitos o no numéricos.
    - Prohíbe valores negativos o cero (`dec <= 0`).
    - Prohíbe más de dos posiciones decimales (`exponent < -2`, milésimas rechazadas con 422).
    - Control de límite superior para `NUMERIC(12,2)`.
- **Actualización de `InstallmentPlanCreate`:**
  - Incorporación de `payment_method_id: Optional[uuid.UUID]`.
  - Incorporación de `authorization_id: Optional[uuid.UUID]`.
  - Incorporación de `charge_mode: str = Field(default="MANUAL", pattern="^(AUTO_DEBIT|MANUAL)$")`.
  - Incorporación de `budget_version: Optional[int] = 1`.
  - `validate_plan_consistency`: Valida correspondencia estricta de cuotas consecutivas y suma exacta en `Decimal` al céntimo.
- **Actualización de `InstallmentPlanResponse` e `InstallmentResponse`:**
  - Serializadores `@field_serializer` para conversión limpia de `Decimal` a `float` en respuestas JSON sin pérdida de precisión interna.

---

## 4. Endpoints y Lógica de Negocio (Clinic Service & Subscription Service)

### `backend/clinic_service/app/api/patient_finances.py`
- **`create_patient_installment_plan`:**
  - Bloqueo pesimista `with_for_update()` sobre `TreatmentBudget`.
  - Verificación de estado `budget.status == 'APPROVED'`; rechazo con `HTTP 409 Conflict` si es `DRAFT`, `SENT` o `REJECTED` (V11-C01 / BUD-01..03).
  - Verificación de concordancia de versión del presupuesto (`payload.budget_version == budget.version`) evitando carreras de modificación concurrentes (BUD-07).
  - Verificación estricta de moneda (`currency == "PEN"`) (BUD-06).
  - Verificación de que en `AUTO_DEBIT` el método de pago esté activo, pertenezca al paciente autenticado y cuente con un mandato vigente y específico (`consent_given=True`, `status in ('AUTHORIZED', 'ACTIVE')`) otorgado a la clínica acreedora (V11-C02 / PLAN-01..03).
  - Persistencia completa de `charge_mode`, `payment_method_id` y `authorization_id` (V11-C03 / PLAN-04..06).
- **`create_merchant_authorization`:**
  - Exigencia estricta de `X-Patient-Id` coincidente con el paciente autenticado (AUTH-01, AUTH-02).
  - Rechazo de personal clínico u odontólogos intentando otorgar consentimiento por el paciente (AUTH-03 / 403 Forbidden).
  - Registro append-only en `patient_merchant_authorization_events` con `event_type="CONSENT_GRANTED"`, `terms_version` y `terms_hash` (AUTH-06).
  - Retorno unificado conteniendo tanto `id` como `authorization_id` y `status`.
- **`revoke_merchant_authorization`:**
  - Transición a `status="REVOKED"` y `consent_given=False`.
  - Registro de evento inmutable `event_type="CONSENT_REVOKED"` sin eliminar eventos históricos previos (AUTH-07).
- **`pay_installment`:**
  - Fail-closed ante omisión de token fresco en pagos manuales con tarjeta guardada (PLAN-09).
  - Bloqueo de cobros automáticos si el mandato subyacente ha sido revocado, protegiendo las cuotas históricas ya pagadas (PLAN-07, AUTH-08).

### `backend/subscription_service/app/api/internal_subscriptions.py`
- **`mercadopago_subscription_webhook_internal`:**
  - Vinculación contractual estricta: verificación obligatoria de que el contrato `event_id` corresponda a la suscripción local mediante `SubscriptionPayment` (`payment_method == f"MP:{event_id}"` o delimitador estricto). Se rechazan preapprovals con `external_reference` ajena (V11-A04 / MP-01, MP-02).
  - Idempotencia garantizada ante webhooks legítimos concurrentes (MP-03).
  - Anti-downgrade y monotonicidad: un evento tardío `authorized` no degrada el estado de una suscripción que ya se encuentra en `ACTIVE`, `PAID` o `CANCELLED` (MP-04).
  - Conciliación estricta de cobros autorizados: verificación de monto exacto y moneda (`PEN`) (MP-05).
  - Renovación de ciclo sin duplicación de extensión de fechas (MP-06).

---

## 5. API Gateway (`backend/gateway/app/api/v1/patient_payments.py`)

- Sanitización incondicional de cabeceras entrantes: eliminación de cualquier intento del cliente de inyectar `X-Patient-Id`, `X-Staff-Role`, `X-Staff-User-Id` o `X-Internal-Service-Key` (AUTH-04).
- Extracción de la identidad del paciente directamente desde el token JWT criptográficamente verificado.
- Nuevos endpoints de proxy seguro:
  - `POST /api/v1/patient/installment-plans`
  - `GET /api/v1/patient/installment-plans`
  - `GET /api/v1/patient/installment-plans/{plan_id}`
  - `POST /api/v1/patient/merchant-authorizations`
  - `DELETE /api/v1/patient/merchant-authorizations/{authorization_id}`

---

## 6. Aplicación Móvil Flutter

### `frontend/lib/features/finances/data/patient_payment_repository.dart`
- Implementación de modelos cliente `PatientInstallmentPlan`, `PatientInstallmentItem` y `PatientMerchantAuthorizationModel`.
- `FinancialDecimalHelper`: formateo y redondeo seguro en centavos sin truncamiento silencioso.
- Métodos de repositorio: `createInstallmentPlan`, `getInstallmentPlans`, `getInstallmentPlanDetail`, `grantMerchantAuthorization`, `revokeMerchantAuthorization`.
- Suite automatizada `frontend/test/patient_financials_v12_security_test.dart` (6 pruebas unitarias Dart aprobadas al 100%).

