# CHANGELOG — Implementación Técnica V11 (Auditoría V10)

Todas las remediaciones técnicas fueron verificadas directamente en el código fuente de los microservicios y validadas mediante pruebas automatizadas en el entorno aislado de QA (`localhost:5433` / `localhost:8005`).

---

### [11.0.0] - 2026-10-31

#### Corregido
- **[V10-C01] Validación de Método y Mandato Previo en Planes de Débito Automático:**
  - Archivo modificado: `backend/clinic_service/app/schemas/patient_payments.py`.
    - En `InstallmentPlanCreate`: se agregó `@model_validator(mode="after")` que exige que si `charge_mode == "AUTO_DEBIT"`, `payment_method_id` no sea nulo ni vacío.
    - Se configuró `model_config = ConfigDict(extra="forbid")`.
  - Archivo modificado: `backend/clinic_service/app/api/patient_finances.py`.
    - En `create_patient_installment_plan()`: se incorporó una comprobación atómica previa a cualquier escritura en base de datos. Si el modo es `AUTO_DEBIT`, se verifica que el método de pago exista, esté `ACTIVE`, pertenezca al `patient_id`, y que exista un registro `PatientMerchantAuthorization` con `status == "AUTHORIZED"` y `consent_given == True` asociado a la terna `(patient_id, clinic_id, payment_method_id)`. Ante cualquier incumplimiento, la solicitud es rechazada con HTTP 400 Bad Request garantizando 0 escrituras espurias en la base de datos.

- **[V10-C02] Blindaje contra Manipulación de Integridad de Cuotas:**
  - Archivo modificado: `backend/clinic_service/app/schemas/patient_payments.py`.
    - En `InstallmentCreate`: se configuró `model_config = ConfigDict(extra="forbid")` y se restringió el estado a `status: str = Field(default="PENDING", pattern=r"^PENDING$")`. Cualquier intento del cliente de enviar `PAID`, `CANCELLED` o campos extras falla con HTTP 422.
    - En `InstallmentPlanCreate`: se valida que `len(installments) == number_of_installments`, que la suma de los montos de las cuotas coincida exactamente con `total_amount` al centavo (`sum_cents == total_cents`), y que la numeración de cuotas sea consecutiva `[1, 2, ..., N]`.
  - Archivo modificado: `backend/clinic_service/app/api/patient_finances.py`.
    - En `create_patient_installment_plan()`: se verifica que el presupuesto exista, pertenezca al paciente y clínica indicados, y que su monto total coincida con el del plan. En la inserción de las cuotas en la base de datos, el servidor fuerza incondicionalmente `status = "PENDING"`, `paid_amount = Decimal("0.00")` y `pending_balance = inst.amount`.

- **[V10-C03] Control de Autoría del Paciente en Consentimiento de Débito y Revocabilidad:**
  - Archivo modificado: `backend/clinic_service/app/models/clinic.py`.
    - En `PatientMerchantAuthorization`: se modificaron los valores por defecto a `consent_given = Column(Boolean, default=False, nullable=False)` y `status = Column(String(20), default="PENDING", nullable=False)`.
  - Archivo modificado: `backend/clinic_service/alembic/versions/0011_create_patient_payment_methods_and_installment_plans.py`.
    - Se actualizaron los `server_default` a `sa.text("false")` y `sa.text("'PENDING'")`.
  - Archivo modificado: `backend/clinic_service/app/api/patient_finances.py`.
    - En `create_merchant_authorization()`: se verifica `X-Staff-Role`. Si la petición proviene de un dentista o staff de clínica (`"CLINIC_ADMIN"`, `"DENTIST"`, `"RECEPTIONIST"`), la solicitud se rechaza con HTTP 403 Forbidden. Solo el paciente autenticado puede otorgar su consentimiento. Se valida además que `X-Patient-Id == user_id`.
    - Se implementó el endpoint `DELETE /{user_id}/merchant-authorizations/{authorization_id}`, permitiendo la revocación formal del mandato por parte del paciente autenticado.
  - Archivo modificado: `backend/gateway/app/api/v1/patient_payments.py`.
    - Se expusieron los endpoints de creación y revocación de autorizaciones de débito requiriendo explícitamente el rol `PATIENT` en el token JWT.

- **[V10-A04] Supresión de Búsquedas Parciales `LIKE` en Preapprovals de Suscripciones:**
  - Archivo modificado: `backend/subscription_service/app/api/internal_subscriptions.py`.
    - Se eliminaron todas las cláusulas `like()` en las consultas SQL de conciliación y webhooks de suscripciones.
    - Se implementó coincidencia exacta `payment_method == f"MP:{preapproval_id}"` y para prefijos de transacción se verifica con delimitador de límite estricto `transaction_code.startswith(f"MP-SUB-{preapproval_id}-")`.
    - Se rechaza con HTTP 400 ante discrepancias de contrato o pagos iniciales vinculados a otros preapprovals.
    - En la gestión de cobros iniciales fallidos, se actualizó la persistencia para registrar `initial_payment.payment_method = f"MP:{preapproval_id}"`.

- **[V10-A05] Bloqueo de Inyección de Proveedor Financiero por Parte del Cliente:**
  - Archivo modificado: `backend/gateway/app/api/v1/patient_payments.py`.
    - En `GatewayPayInstallmentRequest`: se eliminó el campo `provider` y se configuró `model_config = ConfigDict(extra="forbid")`. Cualquier intento del cliente de especificar `provider` es rechazado por Pydantic con HTTP 422 Unprocessable Entity.
  - Archivo modificado: `backend/clinic_service/app/schemas/patient_payments.py`.
    - En `PayInstallmentRequest`: se eliminó el campo `provider` y se fijó `extra="forbid"`.
  - Archivo modificado: `backend/clinic_service/app/api/patient_finances.py`.
    - En `pay_patient_installment()`: el proveedor de pago se determina exclusivamente en el backend a partir del método de pago persistido (`pm.provider`) o del prefijo del token criptográfico de tarjeta de un solo uso.

- **[V10-M06] Aislamiento Dinámico de Base de Datos Efímera en Pruebas de Migración Alembic:**
  - Archivo modificado: `tests/test_v11_security_auditoria_qa.py`.
    - En `test_v11_m06_alembic_ephemeral_cycle_with_unique_database_and_ownership_marker`: se genera un nombre de base de datos aleatorio y único (`dentiscan_ephem_v11_{session_token}_db`) con marcador de propiedad en metadata para evitar cualquier conflicto de nombres en pipelines paralelos o reintentos locales.
    - Se valida el ciclo completo bidireccional (0010 -> 0011 -> aborto de downgrade con datos en `consumed_card_tokens` -> downgrade limpio a 0010 -> re-upgrade a 0011) y posterior destrucción limpia de la base efímera.

- **[V10-M07] Categorización Formal de Pruebas y Aislamiento 100% de Fondos LIVE:**
  - Archivo modificado: `tests/test_v11_security_auditoria_qa.py`.
  - Documento de evidencia: `evidence/TEST_RESULTS_V11.md`.
  - Se formalizó la taxonomía en cinco categorías obligatorias (`MOCK_UNIT`, `HTTP_QA`, `DB_QA`, `PROVIDER_TEST_AUTHENTICATED`, `BLOCKED_EXTERNAL`).
  - Se certifica la ausencia total de credenciales reales, transacciones monetarias en vivo y llamadas externas desprotegidas.

