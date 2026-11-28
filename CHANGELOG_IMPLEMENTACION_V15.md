# Registro Detallado de Cambios (Changelog) — Versión V15

**Versión:** 15.0.0  
**Fecha:** 1 de noviembre de 2026  
**Autor:** Antigravity AI — Principal Software Engineer & Distributed Systems Architect  
**Objetivo:** Cierre definitivo de los seis hallazgos de `AUDITORIA_INDEPENDIENTE_V14.md` y ejecución de `MATRIZ_CIERRE_FOCAL_V15.md`.

---

## 1. Modificaciones en Clinic Service (`backend/clinic_service`)

### `backend/clinic_service/app/api/patient_finances.py`
- **Desacoplamiento de Revocaciones Históricas (`V14-A01`):**
  - Se eliminó la consulta que buscaba mandatos revocados históricos para la terna `(patient_id, clinic_id, payment_method_id)`.
  - La verificación de mandato revocado para planes `AUTO_DEBIT` se circunscribe exclusivamente al identificador exacto contratado en `plan.authorization_id`.
  - Un nuevo plan (Q) asociado a un nuevo mandato activo (B) ya no es bloqueado por la presencia de un mandato revocado previo (A).
- **Confirmación Estricta de Pago en Caja (`V14-A02`):**
  - Se exige `manual_cash_payment=True` explícito para cualquier amortización en ventanilla, tanto en modalidad `MANUAL` como en `AUTO_DEBIT`.
  - Cuerpos vacíos `{}` enviados por personal staff en planes `MANUAL` son rechazados con `HTTP 400 Bad Request`, manteniendo la cuota en `PENDING`.
  - La presencia de `cash_receipt_reason` sin `manual_cash_payment=True` se rechaza con `HTTP 400 Bad Request`.
  - Solicitudes contradictorias que incluyan `manual_cash_payment=True` junto con token de tarjeta o método electrónico son rechazadas con `HTTP 400 Bad Request`.
- **Pre-Commit de Identidad y Exclusión de Fallbacks en Mercado Pago (`V14-A03`):**
  - Se implementó la validación pre-commit de correo autenticado para Mercado Pago: se verifica `x_user_email` del JWT o se realiza lookup en `identity_schema.users` antes del primer commit transaccional.
  - Se rechazaron formalmente correos sintéticos (`@dentiscan.pe`, `@example.com`) y correos no autenticados enviados en el payload (`payload.payer_email`).
  - Si no existe correo verificado, la solicitud se aborta con `HTTP 400 Bad Request` antes de persistir `PROCESSING` y sin invocar al cliente de Mercado Pago.
  - La llamada a `create_card_payment` utiliza estrictamente `payer_email = auth_patient_email`.
- **Preservación de Auditoría de Efectivo en `PaymentTransaction` (`V14-M04`):**
  - Tanto en la transacción inicial en `PROCESSING` como en la liquidación en `COMPLETED`, se asigna:
    - `notes = f"Pago manual en caja: {payload.cash_receipt_reason.strip()}"`
    - `provider = "MANUAL_CASH"`
    - `payment_method = "EFECTIVO"`
    - `registered_by = uuid.UUID(x_staff_user_id)`
  - Se garantiza que `payload.notes` no sobreescriba la razón obligatoria de caja.
- **Idempotencia Terminal en Revocación de Mandatos (`V14-M06`):**
  - En `revoke_merchant_authorization`, si el mandato ya se encuentra en estado `REVOKED`, el endpoint responde inmediatamente con `status: "revoked"` sin modificar `auth.revoked_at` y sin emitir eventos duplicados en la bitácora `patient_merchant_authorization_events`.
- **Función Utilitaria de Identidad:**
  - Se incorporó `_is_synthetic_email(email: Optional[str]) -> bool` para centralizar la detección fail-closed de direcciones no verificadas.

---

## 2. Modificaciones en API Gateway (`backend/gateway`)

### `backend/gateway/app/api/v1/patient_payments.py`
- **Propagación Segura de Contexto de Clínica (`V14-M05`):**
  - En `pay_patient_installment`, para roles de clínica (`DENTIST`, `CLINIC_ADMIN`, `RECEPTIONIST`, `STAFF`), se extrae `clinic_id` del token JWT verificado y se propaga la cabecera interna confiable:
    ```python
    clinic_id = token_payload.get("clinic_id") or token_payload.get("clinicId")
    if clinic_id:
        headers["X-Staff-Clinic-Id"] = str(clinic_id)
    ```
  - Permite a Clinic Service autorizar a recepcionistas legítimas de la clínica acreedora y rechazar con `HTTP 403 Forbidden` al personal de clínicas no vinculadas.
- **Limpieza de Esquema:**
  - Depuración de campos duplicados en `GatewayPayInstallmentRequest`.

---

## 3. Pruebas Automatizadas y Validación

### `tests/test_v15_security_cierre_qa.py` (Nueva Suite Focal V15)
- Creación de 12 pruebas automatizadas HTTP/BD cubriendo exhaustivamente los escenarios `V15-01` a `V15-12`:
  - `V15-01`: Desbloqueo de plan nuevo Q tras mandato A revocado.
  - `V15-02`: Rechazo terminal de plan P vinculado a mandato A revocado.
  - `V15-03`: Rechazo de cuerpo vacío `{}` en plan MANUAL por staff.
  - `V15-04`: Rechazo de motivo sin confirmación en plan AUTO_DEBIT.
  - `V15-05`: Abono manual autorizado para MANUAL y AUTO_DEBIT.
  - `V15-06`: Rechazo por canal contradictorio (efectivo + token).
  - `V15-07`: Verificación SQL en PostgreSQL de motivo, operador, clínica y provider MANUAL_CASH.
  - `V15-08`: Rechazo pre-commit en Mercado Pago por email no verificado.
  - `V15-09`: Transferencia intacta de email verificado al adaptador Mercado Pago.
  - `V15-10`: Propagación de clínica por Gateway y verificación de membresía (403 para clínica ajena).
  - `V15-11`: Idempotencia en doble revocación (mismo timestamp, 1 solo evento).
  - `V15-12`: Reconciliación diferida y replay idempotente ante timeout remoto.
- 12/12 pruebas superadas al 100%.

### `PRUEBAS_ESTATICAS_REPRODUCIBLES_V14.py`
- Ejecución del script de auditoría AST de V14: las siete (7) comprobaciones pasaron a estado **`false`**, demostrando que las condiciones defectuosas ya no se reproducen en el código fuente.

