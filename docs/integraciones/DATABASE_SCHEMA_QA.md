# ESQUEMA RELACIONAL FINANCIERO EN POSTGRESQL QA (ALEMBIC 0011)
**Ambiente:** `dentiscan_test_db` (Puerto 5433)  
**Revisión Alembic QA:** `0011_create_patient_payment_methods_and_installment_plans`  

---

## 1. TABLAS FINANCIERAS EN `clinic_schema`

### `clinic_schema.patient_payment_methods`
Almacena tarjetas y cuentas Yape vinculadas a pacientes (cumpliendo la regla P-030 de máximo 1 tarjeta y 1 Yape):
- `id` (UUID, PK)
- `user_id` (UUID, FK -> `identity_schema.users.id`)
- `patient_id` (UUID, FK -> `identity_schema.users.id`)
- `type` (VARCHAR(10)) - `'TARJETA'` o `'YAPE'`
- `provider` (VARCHAR(30)) - `'MERCADOPAGO'`, `'CULQI'` o `'MANUAL'`
- `provider_token` (VARCHAR(150)) - Token opaco (ej. `mp_tok_...`, `crd_...`). **CERO PAN.**
- `brand` (VARCHAR(30)) - `'Visa'`, `'Mastercard'`
- `last_four` (VARCHAR(4)) - Últimos 4 dígitos para visualización
- `holder_name` (VARCHAR(150))
- `exp_month` (VARCHAR(2))
- `exp_year` (VARCHAR(4))
- `phone_number` (VARCHAR(20)) - Teléfono de Yape
- `status` (VARCHAR(30)) - `'ACTIVE'`, `'REVOKED'`, `'EXPIRED'`, `'LEGACY_UNVERIFIED'`
- `created_at`, `updated_at`, `revoked_at` (TIMESTAMPTZ)

### `clinic_schema.installment_plans`
Planes de financiamiento para presupuestos de tratamiento:
- `id` (UUID, PK)
- `clinic_id` (UUID, FK -> `clinic_schema.clinics.id`)
- `patient_id` (UUID, FK -> `identity_schema.users.id`)
- `budget_id` (UUID, FK -> `clinic_schema.treatment_budgets.id`)
- `total_amount` (NUMERIC(10, 2))
- `number_of_installments` (INT)
- `status` (VARCHAR(20)) - `'ACTIVE'`, `'COMPLETED'`, `'CANCELLED'`
- `pending_balance` (NUMERIC(10, 2))
- `created_at`, `updated_at` (TIMESTAMPTZ)

### `clinic_schema.installments`
Cuotas individuales de cada plan:
- `id` (UUID, PK)
- `plan_id` (UUID, FK -> `clinic_schema.installment_plans.id`)
- `installment_number` (INT)
- `amount` (NUMERIC(10, 2))
- `due_date` (TIMESTAMPTZ)
- `paid_amount` (NUMERIC(10, 2))
- `pending_balance` (NUMERIC(10, 2))
- `status` (VARCHAR(20)) - `'PENDING'`, `'IN_PROCESS'`, `'PAID'`, `'OVERDUE'`
- `paid_at` (TIMESTAMPTZ)
- `created_at`, `updated_at` (TIMESTAMPTZ)

### `clinic_schema.payment_transactions`
Libro mayor inmutable de cobros y transacciones:
- `id` (UUID, PK)
- `clinic_id`, `patient_id`, `budget_id`, `installment_id`, `payment_method_id`
- `receipt_number` (VARCHAR(50)) - Número oficial correlativo `REC-YYYYMMDD-XXXX`
- `amount` (NUMERIC(10, 2))
- `currency` (VARCHAR(3)) - `'PEN'`
- `payment_method` (VARCHAR(20)) - `'TARJETA'`, `'YAPE'`, `'EFECTIVO'`
- `reference_code` (VARCHAR(100))
- `status` (VARCHAR(30)) - `'COMPLETED'`, `'PENDING_RECONCILIATION'`, `'FAILED'`
- `provider` (VARCHAR(30)) - `'MERCADOPAGO'`, `'CULQI'`, `'MANUAL'`
- `idempotency_key` (VARCHAR(100))
- `payment_date`, `created_at` (TIMESTAMPTZ)

### `clinic_schema.patient_merchant_authorizations`
Autorización explícita por clínica para débitos automáticos:
- `id`, `patient_id`, `payment_method_id`, `clinic_id`
- `status` - `'AUTHORIZED'`, `'REVOKED'`
- `consent_given` (BOOLEAN)
- `consent_timestamp` (TIMESTAMPTZ)

---

## 2. ESQUEMA EN `subscription_schema` (DOMINIO A)

- `subscription_schema.subscriptions`: Estado de suscripción SaaS (`TRIAL`, `ACTIVE`, `CANCELLED`, `PAUSED`, `EXPIRED`).
- `subscription_schema.plans`: Catálogo de planes comerciales (`TRIAL`, `PRO_MONTHLY`, `CLINIC_ANNUAL`).
- `subscription_schema.subscription_payments`: Trazabilidad de cobros de suscripción.
- `subscription_schema.subscription_invoices`: Comprobantes fiscales internos de demostración con serie `B001-XXXX` / `F001-XXXX`.

