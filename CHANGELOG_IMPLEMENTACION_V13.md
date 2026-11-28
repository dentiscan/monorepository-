# Registro Detallado de Cambios (Changelog) — Versión V13

**Versión:** 13.0.0  
**Fecha:** 1 de noviembre de 2026  
**Autor:** Antigravity AI — Principal Software Engineer & Distributed Systems Architect  
**Objetivo:** Cierre definitivo de los hallazgos de `AUDITORIA_INDEPENDIENTE_V12.md` y ejecución de la matriz `MATRIZ_CIERRE_V13.md`.

---

## 1. Migración Incremental de Base de Datos Alembic

### `backend/clinic_service/alembic/versions/0013_v13_enforce_autodebit_constraints_and_event_guards.py`
- **Identificador de Revisión:** `0013_v13_autodebit_and_events` (Down revision: `0012_v12_mandates_and_plans`).
- **Restricción CHECK Condicional:**
  - Se añade la restricción `ck_installment_plans_autodebit_fks_required` sobre `clinic_schema.installment_plans`:
    ```sql
    CHECK (
        (charge_mode != 'AUTO_DEBIT') OR 
        (payment_method_id IS NOT NULL AND authorization_id IS NOT NULL)
    )
    ```
  - Impide a nivel de motor PostgreSQL que cualquier transacción inserte o modifique un registro de débito automático sin vincular explícitamente una tarjeta (`payment_method_id`) y un mandato autorizado (`authorization_id`).
- **Trigger de Inmutabilidad PL/pgSQL:**
  - Se crea la función `clinic_schema.fn_prevent_pmae_mutation()` que arroja excepción SQL con código `55000` (`OBJECT_NOT_IN_PREREQUISITE_STATE`) ante intentos de `UPDATE` o `DELETE`.
  - Se vincula el trigger `trg_pmae_prevent_mutation` a la tabla `clinic_schema.patient_merchant_authorization_events`.
  - Garantiza que la bitácora de consentimientos sea estrictamente append-only.
- **Rollback y Reversibilidad:**
  - Se implementaron métodos `downgrade()` limpios que eliminan la restricción CHECK, el trigger y la función PL/pgSQL sin corromper datos históricos.

---

## 2. Catálogo Canónico de Términos y Consentimiento Criptográfico

### `backend/clinic_service/app/core/terms_catalog.py` (Nuevo Módulo)
- Creación de un catálogo estático inmutable con las versiones publicadas de términos legales para débito automático odontológico (`v1.0`, `v1.2-2026`, `v2.0`).
- Precomputación del hash criptográfico SHA-256 sobre el texto oficial normalizado en codificación UTF-8.
- Implementación de la función `validate_terms_consent(terms_version: str, client_provided_hash: Optional[str] = None)`:
  - Valida que `terms_version` exista en el catálogo oficial publicado.
  - Descarta hashes arbitrarios generados por el cliente y asigna el SHA-256 canónico verificado por el backend.
  - Arroja excepción controlada si el cliente envía un hash que no coincide con el oficial o solicita una versión inexistente.

---

## 3. Schemas de Validación Pydantic (Clinic Service & Gateway)

### `backend/clinic_service/app/schemas/patient_payments.py`
- **Rechazo de Notación Científica en `validate_monetary_amount`:**
  - Se evalúa la representación en cadena del valor antes de la conversión a `Decimal`. Si contiene los caracteres `"e"` o `"E"`, se rechaza con `ValueError("Exponential/scientific notation is not permitted for monetary amounts")` (`HTTP 422`).
- **`budget_version` Obligatorio y Positivo en `InstallmentPlanCreate`:**
  - Modificado de `Optional[int] = None` a:
    ```python
    budget_version: int = Field(..., ge=1, description="Versión exacta del presupuesto clínico para control de concurrencia optimista")
    ```
  - Si el cliente omite el campo o envía `null`, FastAPI rechaza de inmediato con `HTTP 422 Unprocessable Entity`.
- **Validación Cruzada de Métodos y Mandatos en `AUTO_DEBIT`:**
  - En `validate_plan_consistency`, si `charge_mode == InstallmentChargeMode.AUTO_DEBIT`, se exige obligatoriamente la presencia conjunta de `payment_method_id` y `authorization_id`.
- **Validación Canónica en `MerchantAuthorizationCreate`:**
  - Se conecta con `validate_terms_consent` para asegurar que el registro de mandatos utilice versiones y huellas aprobadas.

### `backend/gateway/app/api/v1/patient_payments.py`
- Sincronización de `validate_monetary_amount` para rechazar de forma idéntica cadenas con notación exponencial (`1e2`, `1e-2`).
- Enrutamiento y propagación transparente de `X-Patient-Id` y cabeceras de rol de odontólogo extraídas del JWT verificado en `get_patient_installment_plan_by_id_gateway`.

---

## 4. Modelos de Datos y Relaciones SQLAlchemy

### `backend/clinic_service/app/models/clinic.py`
- En el modelo `PatientMerchantAuthorization`:
  - Se eliminó la cláusula `delete-orphan` en la relación `events`.
  - Se reconfiguró como:
    ```python
    events = relationship(
        "PatientMerchantAuthorizationEvent",
        back_populates="authorization",
        cascade="save-update, merge",
        passive_deletes=True,
    )
    ```
  - Evita que SQLAlchemy intente emitir sentencias `DELETE` o `UPDATE NULL` en la tabla de auditoría ante operaciones sobre la entidad padre.

---

## 5. Endpoints y Lógica de Negocio Financiera

### `backend/clinic_service/app/api/patient_finances.py`
- **Prevención de IDOR en `get_installment_plan_by_id`:**
  - Se verifica la presencia obligatoria de identidad autenticada (`X-Patient-Id` o `X-Staff-User-Id`). Si ambas faltan, se rechaza de inmediato con `HTTP 401 Unauthorized`.
  - Si el solicitante es paciente, se comprueba `str(plan.patient_id) == x_patient_id`. Si no coincide, se deniega con `HTTP 403 Forbidden`.
  - Si el solicitante es staff, se valida que esté asociado a la clínica propietaria (`plan.clinic_id`). En caso contrario, se deniega con `HTTP 403 Forbidden`.
- **Control de Concurrencia Optimista Estricto en `create_patient_installment_plan`:**
  - Bajo bloqueo pesimista `SELECT ... FOR UPDATE` sobre el presupuesto clínico, se compara:
    ```python
    current_version = getattr(budget, "version", 1)
    if payload.budget_version != current_version:
        raise HTTPException(status_code=409, detail=f"Budget version mismatch: payload has {payload.budget_version}, current is {current_version}")
    ```
- **Invarianza de Tarjeta y Mandato en `pay_installment`:**
  - Para planes `AUTO_DEBIT`, se exige que el pago use exclusivamente `plan.payment_method_id`. Si el cuerpo de la petición contiene un `payment_method_id` diferente, se rechaza inmediatamente con `HTTP 400 Bad Request`.
  - Se verifica que el mandato asociado `plan.authorization_id` esté activo. Si fue revocado o cancelado, se rechaza con `HTTP 400 Bad Request` sin reasignar silenciosamente otros mandatos del paciente.
- **Eliminación de Correos Sintéticos en Pagos Culqi:**
  - Se eliminó la asignación `patient_{uuid[:8]}@dentiscan.pe`.
  - El sistema deriva el correo real desde la cabecera `X-User-Email` o consultando `identity_schema.users`.
  - Si no existe un correo real verificado o si pertenece al dominio `@dentiscan.pe`, la solicitud falla de forma cerrada con `HTTP 400 Bad Request`.

---

## 6. Suites de Prueba Automatizadas

### `tests/test_v13_security_cierre_qa.py` (Nuevo)
- Implementación de los 18 escenarios de cierre de la matriz V13 (`SEC-01..03`, `PAY-01..02`, `DB-01..02`, `CONS-01..03`, `BUD-01..02`, `MON-01`, `CUL-01..02`, `QA-01`, `EXT-01`, `PROD-01`).
- Pruebas negativas que reproducen los defectos de V12 y confirman su subsanación efectiva.
- 17 pruebas con resultado **PASS**, 1 prueba con resultado **NOT_RUN / BLOCKED_EXTERNAL** (`EXT-01`).

### Ajustes en Suites de Regresión V12, V11 y V10
- Actualización de los generadores de payloads de prueba para incluir el campo mandatorio `budget_version: 1` y mandatos válidos, manteniendo la integridad de las aserciones de seguridad originales.
- 100% de aprobación en todas las suites sin degradación.

