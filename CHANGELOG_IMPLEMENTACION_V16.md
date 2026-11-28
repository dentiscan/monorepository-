# Registro de Cambios Técnicos — V16 (DentiScan-Payments-v1.0.0-QA)

**Versión:** `DentiScan-Payments-v1.0.0-QA` (V16.0.0)  
**Fecha:** 1 de noviembre de 2026  
**Commit Base:** `bdf6b0369fc6ecfa265489c1ed58ae0f307b70e2`  
**Tipo de Entrega:** Rectificación y Cierre Definitivo del Módulo Financiero  

---

## 1. Rectificaciones Focales V16 Implementadas

### A. Resolución del Correo Canónico del Paciente Pagador (AV15-A01)
- **`backend/clinic_service/app/api/patient_finances.py`:**
  - Se implementó la resolución estricta del correo del pagador a partir de `identity_schema.users WHERE id = plan.patient_id`.
  - Cuando la transacción es gestionada por personal (`is_staff=True`), se desactiva cualquier fallback al encabezado del operador, garantizando que Mercado Pago (`payer.email`) y Culqi (`email`) reciban siempre el correo canónico del paciente titular.
  - Se incorporó la validación pre-commit que aborta con HTTP 422 si el correo canónico está ausente o utiliza un dominio sintético (`@dentiscan.pe`), antes de invocar a las pasarelas.
- **`backend/gateway/app/api/v1/patient_payments.py`:**
  - Se configuró la inyección de `X-Staff-Email` y `X-Staff-Clinic-Id` cuando el actor es personal de recepción/administrativo, impidiendo que su correo usurpe el encabezado `X-User-Email` del paciente.

### B. Gestión Segura de Credenciales y Aislamiento de Red QA (AV15-A02)
- **`tests/qa_safety_guard.py`:**
  - Se reemplazó el uso de contraseñas codificadas en texto plano por la extracción dinámica desde variables de entorno (`os.environ.get("QA_DB_PASS")` y `os.environ.get("POSTGRES_PASSWORD")`).
- **`docker-compose.test.yml`:**
  - Se restringió el binding del puerto 5433 a la interfaz loopback local: `127.0.0.1:5433:5432`, impidiendo exposición remota en la red local o externa.
- **`tests/conftest.py`:**
  - Se estandarizó la inyección de variables de entorno seguras durante el ciclo de vida de pytest.

### C. Verificación de Membresía y Estado Activo de Personal (AV15-M03)
- **`backend/clinic_service/app/api/patient_finances.py`:**
  - Se añadió la verificación en base de datos (`identity_schema.users`) para operadores de caja y personal: si el usuario no tiene `status == 'ACTIVE'`, se rechaza la operación inmediatamente con **HTTP 403 Forbidden**.
  - Se mantiene la validación estricta de sede clínica (`plan.clinic_id == staff_clinic_id`).

### D. Integridad del Paquete de Entrega y Puntos de Entrada (AV15-M04)
- Se incorporaron formalmente en los paquetes ZIP de auditoría los archivos esenciales de arranque:
  - `backend/clinic_service/app/main.py`
  - `backend/gateway/app/main.py`
  - `tests/test_v16_security_rectificacion_qa.py`

### E. Precisión del Alcance de Integridad de Base de Datos Principal (AV15-M05)
- Se documentó con precisión en `evidence/TEST_RESULTS_V16.md` y `tests/dentiscan_db_integrity.py` que la salvaguarda verifica la correspondencia de agregados numéricos (`COUNT(*)`) y la versión de migración Alembic `0010_invitation_redemptions` en `dentiscan_db` (5432).

### F. Categorización Formal de Pruebas Externas LIVE (AV15-M06)
- Se diferenció técnicamente la conectividad HTTPS/TLS hacia los Sandboxes del estado de cargos reales con dinero, registrando estos últimos como `BLOCKED_EXTERNAL / NOT_RUN` debido a la falta de contrato mercantil adquirente.

---

## 2. Cambios de Base Consolidados (V10 a V15)

- **Dominio de Finanzas (`clinic_service`):**
  - Validación de cuotas consecutivas y sumatorias en centavos exactos (`Decimal`).
  - Registro inmutable de eventos de consentimiento en `merchant_authorization_events` con triggers de denegación de UPDATE/DELETE.
  - Obligatoriedad estricta de `manual_cash_payment=True` con registro persistente de cajero, clínica, notas y proveedor `MANUAL_CASH`.
  - Idempotencia terminal en revocaciones de mandatos sin degradación de evidencias históricas.
- **Dominio de Suscripciones (`subscription_service`):**
  - Validación de periodos de gracia, aislamiento de clínicas y contratos de suscripción recurrente con Mercado Pago.
- **Frontend Móvil (`frontend`):**
  - Sanitización en cliente de datos sensibles de tarjetas (PAN/CVV).
  - Manejo de precisión decimal en Dart impidiendo redondeos silenciosos.
