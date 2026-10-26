# MATRIZ DE TRAZABILIDAD Y PRODUCT BACKLOG DE SEGUIMIENTO — DENTISCAN
**Fecha de Actualización:** 24 de Octubre de 2026  
**Proyecto:** DentiScan — Sistema de Teledentistería y Diagnóstico Asistido por IA  
**Fuente de Requisitos:** `TP202620055_Historias_de_Usuario_y_Criterios_de_Aceptacion_v1.0.xlsx` y `TP202620055_Product_Backlog_v1.0.xlsx`  

---

## 1. RESUMEN DE ESTADO DEL PRODUCT BACKLOG (HISTORIAS PRINCIPALES)

| Código | Historia de Usuario | Rol | Criterios Oficiales | Pantallas Figma (EXPORTACIONES) | Estado de Aceptación |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **HU0001** | Registro del Paciente | Paciente | CA1, CA2, CA3, CA4 | P-084 (`1984:2816`), P-036 (`1984:2678`), P-033 (`1984:2595`) | **APROBADA FORMALMENTE (24/10/2026)** |
| **HU0002** | Registro e Inicio de Sesión del Odontólogo | Odontólogo | CA1, CA2, CA3, CA4 | O-001 (`1984:39919`), O-015 (`1984:55199`), O-029 (`1984:55199`), O-046, O-126, O-005 (`1984:49495`) | **APROBADA FORMALMENTE (24/10/2026)** |
| **HU0003** | Inicio de Sesión del Paciente | Paciente | CA1, CA2, CA3, CA4 | P-001 (`1984:39919`), P-007 (`1984:2956`) | **APROBADA FORMALMENTE (24/10/2026)** |
| **HU0039** | Generación y Gestión de Código o QR por Odontólogo | Odontólogo | - | O-016 (Directorio), O-090 (Invitar Paciente) | **NO AUTORIZADA — PENDIENTE** |
| **HU0040** | Registro del Paciente Mediante Código o QR | Paciente | - | Pantallas de canje y vinculación | **NO AUTORIZADA — PENDIENTE** |
| **HU0004–HU0064** | Demás Historias del Backlog | Varios | Según matriz Excel | Según mapa de navegación | **PENDIENTES / NO INICIADAS** |

---

## 2. MATRIZ DE TRAZABILIDAD TÉCNICA (HISTORIAS APROBADAS)

### HU0001 — Registro del Paciente
- **Criterio CA1 (Éxito):**
  - Backend: `POST /api/v1/registration/patient` en `gateway` ➔ `POST /internal/patients` en `identity-service`. Persistencia en `identity_schema.patient_profiles`.
  - Frontend: `P084PatientRegisterScreen` (P-036 habilitado con consentimiento) ➔ `PatientRegistrationController.register()` ➔ `PatientRegistrationRepository`.
  - Pruebas: `test_hu0001_patient_registration.py::test_hu0001_ca1_successful_patient_registration`, `hu0001_patient_registration_test.dart` (test 3).
- **Criterio CA2 (Validación Consentimiento):**
  - Backend: Validación en `gateway` (rechazo HTTP 400 si `consent_accepted=False`).
  - Frontend: Checkbox desmarcado deshabilita botón *"Crear cuenta"* con advertencia visual (P-084).
  - Pruebas: `test_hu0001_ca2_missing_consent_validation`, `hu0001_patient_registration_test.dart` (test 2).
- **Criterio CA3 (Duplicidad Correo):**
  - Backend: Verificación en `identity_service` con HTTP 409 Conflict y mensaje *"Correo ya registrado"*.
  - Frontend: Banner inline de alerta roja en `P084PatientRegisterScreen`.
  - Pruebas: `test_hu0001_ca3_duplicate_email_validation`.
- **Criterio CA4 (Navegación / Tokens):**
  - Backend: Emisión de tokens JWT con rol `PATIENT`.
  - Frontend: Redirección automática a `P033PatientWelcomeScreen` (`/patient/welcome`) y enlace al portal.
  - Pruebas: `test_hu0001_ca4_token_generation_for_navigation`, `hu0001_patient_registration_test.dart` (tests 4 y 5).

### HU0002 — Registro e Inicio de Sesión del Odontólogo
- **Criterio CA1 (Registro Profesional y Plan):**
  - Backend: Orquestador Saga (`saga_schema`) creando usuario, profesional, clínica y suscripción TRIAL de 6 meses.
  - Frontend: `O015RegisterClinicScreen` ➔ `O126TrialPeriodScreen`.
  - Pruebas: `test_02_registration_successful_ca1`, `test_17_identical_retry_with_same_idempotency_key_succeeds`.
- **Criterio CA2 (Validación COP):**
  - Backend: Regex COP (5-6 dígitos) y validación de credencial PDF/JPG con SHA-256.
  - Frontend: `O046CopErrorScreen`.
  - Pruebas: `test_03_cop_validation_ca2`, `test_11_malformed_pdf_header_only_rejected`, `test_13_valid_pdf_document_accepted`.
- **Criterio CA3 (Datos de Clínica, Mapa y Horarios):**
  - Backend: Almacenamiento en `clinic_schema.clinics` y `clinic_schema.schedules`.
  - Frontend: Mapa `O029ClinicMapScreen` con geocodificación nacional peruana (`countrycodes=pe`) y horarios en `O015SchedulesScreen`.
  - Pruebas: `test_04_clinic_data_and_schedules_ca3`, `test_09_special_schedules_persistence_and_past_dates`.
- **Criterio CA4 (Acceso Posterior al Dashboard):**
  - Backend: `POST /api/v1/auth/login` emitiendo JWT con rol `DENTIST` y verificación de plan activo.
  - Frontend: `O001LoginScreen` ➔ `O005ClinicDashboardScreen` (`/dashboard`).
  - Pruebas: `test_05_subsequent_access_ca4`.

### HU0003 — Inicio de Sesión del Paciente
- **Criterio CA1 (Acceso a Expediente Privado):**
  - Backend: Login discriminando rol `PATIENT` en `gateway` y consulta `/api/v1/auth/me`.
  - Frontend: `O001LoginScreen` ➔ redirección directa a `P007PatientDashboardScreen` (`/patient/dashboard`).
  - Pruebas: `test_hu0003_ca1_successful_patient_login`, `hu0003_patient_login_test.dart` (test 3).
- **Criterio CA2 (Credenciales Incorrectas):**
  - Backend: `identity-service` retorna HTTP 401 con intentos fallidos acumulados.
  - Frontend: Alerta visual mediante SnackBar y mensaje de intentos restantes.
  - Pruebas: `test_hu0003_ca2_invalid_credentials_denial`, `hu0003_patient_login_test.dart` (test 2).
- **Criterio CA3 (Bloqueo Temporal tras 3 Intentos):**
  - Backend: Columna `failed_login_attempts` en `identity_schema.users` alcanza 3 ➔ `locked_until` fijado a `NOW() + 15 minutos` (HTTP 423 Locked).
  - Frontend: Alerta visual de cuenta bloqueada.
  - Pruebas: `test_hu0003_ca3_temporal_lockout_after_3_failures`.
- **Criterio CA4 (Sesión Segura y Cifrado):**
  - Backend: Tokens JWT HS256 firmados con expiración.
  - Frontend: Almacenamiento seguro en cliente mediante `TokenStorage` (Flutter Secure Storage).
  - Pruebas: `test_hu0003_ca4_secure_encrypted_token`.

---

## 3. CONTROL DE VERSIONES Y RECUPERACIÓN

- **Checkpoint Formal HU0002:** `checkpoint-hu0002-approved` (Commit `f5c2f8c`).
- **Checkpoint Formal HU0001 y HU0003:** `checkpoint-hu0001-hu0003-approved` (Commit actual).
- **Archivos Originales Excel:** Se conservan intactos en sus rutas oficiales sin alteraciones.
