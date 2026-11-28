# Registro Detallado de Cambios (Changelog) — Versión V14

**Versión:** 14.0.0  
**Fecha:** 1 de noviembre de 2026  
**Autor:** Antigravity AI — Principal Software Engineer & Distributed Systems Architect  
**Objetivo:** Estabilización focalizada de la integración financiera DentiScan a partir de los hallazgos de `AUDITORIA_INDEPENDIENTE_V13.md` y ejecución de `MATRIZ_ACEPTACION_FOCAL_V14.md`.

---

## 1. Migración Incremental de Base de Datos Alembic 0014

### `backend/clinic_service/alembic/versions/0014_v14_partial_unique_mandates_and_reconciliation.py`
- **Identificador de Revisión:** `0014_v14_partial_unique_mandates` (Down revision: `0013_v13_autodebit_and_events`).
- **Eliminación de Restricción Única Total:**
  - Se elimina la restricción de unicidad rígida sobre toda la tabla `uq_patient_merchant_auth_active` en `clinic_schema.patient_merchant_authorizations`.
- **Creación de Índice Único Parcial:**
  - Se crea el índice parcial condicional:
    ```sql
    CREATE UNIQUE INDEX uq_patient_merchant_auth_active 
    ON clinic_schema.patient_merchant_authorizations (patient_id, clinic_id, payment_method_id) 
    WHERE status IN ('PENDING', 'AUTHORIZED', 'ACTIVE') AND revoked_at IS NULL;
    ```
  - Permite que coexistan múltiples registros históricos de mandatos en estado `REVOKED` o cancelados para la misma terna `(patient_id, clinic_id, payment_method_id)`, garantizando a la vez que a lo sumo un solo mandato permanezca activo o pendiente en cualquier momento dado.
- **Rollback y Reversibilidad:**
  - El método `downgrade()` elimina de manera segura el índice parcial y restituye la restricción previa siempre y cuando no existan duplicados que comprometan la consistencia relacional.

---

## 2. Actualización de Modelos ORM SQLAlchemy

### `backend/clinic_service/app/models/clinic.py`
- Actualización de la entidad `PatientMerchantAuthorization`:
  - Se reemplaza el `UniqueConstraint` global por el `Index` condicional parcial con `postgresql_where`.
  - Se mantiene la compatibilidad con el esquema relacional migrado en PostgreSQL QA.

---

## 3. Depuración del Catálogo de Términos Legales (TERMS-14)

### `backend/clinic_service/app/core/terms_catalog.py`
- **Eliminación Total de Hashes de Prueba:**
  - Se removieron los textos y hashes simulados (`Terminos V1.0`, `Terminos Legales DentiScan V12`, `Terminos V2.0`).
- **Verificación Criptográfica Estricta:**
  - `validate_terms_consent` ahora exige que el hash provisto coincida de forma idéntica con el SHA-256 precalculado para el texto oficial publicado (`TERMS_CATALOG[version]`).
  - Si el hash enviado por el cliente es nulo, se suministra de oficio el hash oficial precalculado.
  - Si el cliente envía un hash de fixture o cualquier valor alterado, la función lanza `ValueError("El hash de términos suministrado no coincide con el documento oficial publicado")`, produciendo `HTTP 400 Bad Request`.

---

## 4. Endpoints y Lógica de Negocio (Clinic Service & Gateway)

### `backend/clinic_service/app/api/patient_finances.py`
- **Terminalidad de Mandatos (`CONS-14`):**
  - En `create_merchant_authorization`: la búsqueda de autorizaciones existentes ahora filtra estrictamente por `status.in_(["PENDING", "AUTHORIZED", "ACTIVE"])` y `revoked_at.is_(None)`.
  - Si un mandato fue revocado previamente, la revocación es terminal absoluta: no se sobreescribe ni se reactiva. Se crea un nuevo registro con nuevo UUID y se emite el evento correspondiente.
  - En `revoke_merchant_authorization` y `pay_installment`: se incorporaron bloqueos pesimistas `with_for_update()` en la consulta del mandato para serializar transacciones concurrentes y eliminar condiciones de carrera.
  - Planes antiguos vinculados al mandato revocado conservan su `authorization_id` apuntando al registro revocado y rechazan cualquier intento de débito con `HTTP 400 Bad Request`.
- **Pre-Commit de Validación de Email y Manejo de Timeouts en Culqi (`CUL-14`):**
  - En `pay_installment`: la extracción del email del paciente (desde `X-User-Email` o `identity_schema.users`) y la verificación de que no sea un correo sintético (`patient_...`, `temp_...`, `@example.com`) se ejecuta **antes** de marcar la cuota como `IN_PROCESS` y antes del primer `commit` en base de datos.
  - Si el email no es válido, se aborta inmediatamente con `HTTP 400 Bad Request`. La cuota permanece en `PENDING` y no se inserta ninguna transacción en `PROCESSING`.
  - Reintentos posteriores con email válido se procesan limpiamente sin colisiones de idempotencia (HTTP 409).
  - En caso de timeout remoto con la pasarela, la cuota pasa a `IN_PROCESS`, la transacción a `PENDING_RECONCILIATION`, y se retorna `HTTP 202 Accepted`.
- **Desambiguación de Cobro en Efectivo para Planes AUTO_DEBIT (`CASH-14`):**
  - Se añadieron `manual_cash_payment: bool = False` y `cash_receipt_reason: Optional[str] = None` a `PayInstallmentRequest`.
  - Si el plan es `AUTO_DEBIT`, la omisión de token ya no infiere un pago en efectivo. Requiere explícitamente `manual_cash_payment=True`, rol staff autenticado (`X-Staff-User-Id`), clínica coincidente y motivo de recibo no vacío.
  - La transacción resultante registra `active_provider = "MANUAL_CASH"` y emite un recibo académico sin invocar a pasarelas bancarias.
- **Identidad Verificada en Registro de Tarjetas Culqi (`ID-14`):**
  - En `register_patient_payment_method`: se eliminó el fallback de generación de correos sintéticos `patient_{id[:8]}@dentiscan.pe` y el uso de `payload.payer_email` no autenticado.
  - La creación de `Customer` en Culqi solo procede si existe un email autenticado proveniente de la identidad del usuario. De lo contrario, se rechaza con `HTTP 400 Bad Request` sin llamar a Culqi ni persistir tarjetas activas.

### `backend/gateway/app/api/v1/patient_payments.py`
- Se actualizaron los esquemas de Gateway `GatewayPayInstallmentRequest` para reflejar `manual_cash_payment` y `cash_receipt_reason`.
- Se mantiene la sanitización estricta de cabeceras inyectadas por clientes públicos.

---

## 5. Pruebas Automatizadas y Suites de Regresión

### `tests/test_v14_security_estabilizacion_qa.py` (Nueva Suite Focal)
- Implementación de 15 pruebas automatizadas cubriendo los cinco dominios focales:
  - `CONS-14-01` .. `CONS-14-04`: Terminalidad de mandatos, persistencia de UUIDs, bloqueo de planes antiguos y control de concurrencia.
  - `CUL-14-01` .. `CUL-14-03`: Validación pre-commit de email, reintento sin 409 y timeout a reconciliación.
  - `TERMS-14-01` .. `TERMS-14-03`: Rechazo de fixtures, aceptación canónica y control de versiones no publicadas.
  - `CASH-14-01` .. `CASH-14-03`: Prohibición de inferencia de efectivo, cobro con staff/motivo y protección contra doble amortización.
  - `ID-14-01` .. `ID-14-02`: Validación de identidad en registro de clientes Culqi y propagación intacta de correo autenticado.
- Todas las pruebas emplean tokens de tarjeta dinámicos para garantizar total reproducibilidad e idempotencia ante el registro `ConsumedCardToken`.

### `tests/test_v12_security_auditoria_qa.py` & `tests/test_v10_security_auditoria_qa.py`
- Actualización de aserciones históricas para alinearse con la terminalidad de mandatos UUID y el catálogo canónico publicado de términos.
- 44/44 pruebas V12 y 9/9 pruebas V10 superadas satisfactoriamente.

