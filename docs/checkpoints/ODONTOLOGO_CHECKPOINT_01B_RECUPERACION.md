# CHECKPOINT 01-B — RECUPERACIÓN DE CUENTA DEL ODONTÓLOGO (HU0006)

- **Proyecto:** DentiScan — Sistema de Teledentistería y Diagnóstico Asistido por IA
- **Fecha de Implementación:** 24 de Octubre de 2026
- **Rol Prioritario:** Odontólogo (Flujo Profesional)
- **Historia de Usuario Implementada:** **HU0006 — Recuperación de Cuenta mediante Código OTP al Correo**.
- **Estado de Aceptación:** **PENDIENTE DE VALIDACIÓN MANUAL POR EL PRODUCT OWNER**.

---

## 1. CUATRO CRITERIOS DE ACEPTACIÓN IDENTIFICADOS Y VERIFICADOS

### CA1 — Restablecimiento Exitoso de Contraseña
- **Contexto:** Dado que el odontólogo ha validado satisfactoriamente el código OTP de 6 dígitos.
- **Evento:** Cuando ingresa y confirma su nueva contraseña (mínimo 8 caracteres) en la pantalla O-011 (`/reset-password`).
- **Resultado Técnico:** El backend cifra la contraseña bajo el estándar de grado clínico **Argon2id** (`ph.hash(new_password)`), actualiza `identity_schema.users.password_hash`, invalida el OTP (`is_used = True`) y revoca las sesiones de refresh tokens previas. La respuesta devuelve confirmación formal y redirige a la pantalla O-051.

### CA2 — Integridad de Datos Clínicos y Profesionales
- **Contexto:** Dado que el odontólogo actualizó su contraseña.
- **Evento:** Cuando inicia sesión en O-001 con su nueva contraseña.
- **Resultado Técnico:** El inicio de sesión se procesa con éxito emitiendo nuevos tokens JWT. Las consultas protegidas a `/api/v1/auth/me` demuestran que los datos del perfil profesional (nombres, colegiatura COP), datos de la clínica asociada y el estado de la suscripción TRIAL se mantienen completamente intactos. Cualquier intento de inicio de sesión con la contraseña antigua es rechazado estrictamente con `HTTP 401 Unauthorized`.

### CA3 — Solicitud y Generación de Código OTP
- **Contexto:** Dado que el odontólogo ingresa su correo en la pantalla O-002 (`/forgot-password`).
- **Evento:** Cuando presiona el botón "Enviar Código de Verificación".
- **Resultado Técnico:** El backend genera un código criptográfico pseudoaleatorio de 6 dígitos con vigencia temporal estricta de 15 minutos en `identity_schema.password_reset_otps`. En entorno de desarrollo, el código se registra de manera segura para su comprobación controlada.

### CA4 — Bloqueo de Seguridad Temporal tras 5 Intentos Fallidos
- **Contexto:** Dado que se ingresan códigos erróneos para intentar vulnerar el OTP.
- **Evento:** Cuando se acumulan 5 intentos fallidos consecutivos en O-010 (`/verify-otp`).
- **Resultado Técnico:** El backend establece un bloqueo temporal de 15 minutos (`locked_until = now + 15m`) y responde con código `HTTP 423 Locked`. El frontend captura este estado y redirige de inmediato a la pantalla O-052 (*Acceso Temporalmente Bloqueado*), protegiendo la confidencialidad de la cuenta conforme a la Ley N° 29733.

---

## 2. PANTALLAS OFICIALES FIGMA IMPLEMENTADAS

| Pantalla | Denominación Oficial | Ruta GoRouter | Función en el Flujo |
| :---: | :--- | :--- | :--- |
| **O-002** | Recuperar Cuenta | `/forgot-password` | Formulario de solicitud de código OTP ingresando correo electrónico. |
| **O-010** | Verificar Código OTP | `/verify-otp` | Campo de 6 dígitos numéricos con validación de caducidad y contador de intentos. |
| **O-011** | Nueva Contraseña | `/reset-password` | Formulario de definición de nueva contraseña con validación de 8 caracteres y visibilidad. |
| **O-051** | Cuenta Recuperada | `/reset-success` | Confirmación visual con checkmark verde y botón para retornar al inicio de sesión. |
| **O-052** | Acceso Bloqueado | `/account-locked` | Advertencia de seguridad tras 5 intentos fallidos con escudo de bloqueo y mensaje de espera. |

---

## 3. ARQUITECTURA TÉCNICA Y BASE DE DATOS

1. **Migración Alembic:**
   - Archivo: `backend/identity_service/alembic/versions/0004_create_password_reset_otps.py`
   - Tabla: `identity_schema.password_reset_otps`
   - Columnas: `id` (UUID PK), `user_id` (UUID FK), `email` (VARCHAR), `otp_hash` (VARCHAR), `otp_code_dev` (VARCHAR), `reset_token` (VARCHAR), `failed_attempts` (INT), `locked_until` (TIMESTAMPTZ), `expires_at` (TIMESTAMPTZ), `is_used` (BOOL), `created_at` (TIMESTAMPTZ).
2. **Endpoints Backend:**
   - Gateway:
     - `POST /api/v1/auth/forgot-password`
     - `POST /api/v1/auth/verify-otp`
     - `POST /api/v1/auth/reset-password`
   - Identity Service:
     - `POST /internal/auth/request-otp`
     - `POST /internal/auth/verify-otp`
     - `POST /internal/auth/reset-password`
3. **Frontend:**
   - [AuthRepository](file:///c:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/auth/data/auth_repository.dart): `requestPasswordResetOtp()`, `verifyPasswordResetOtp()`, `resetPassword()`.
   - [AuthController](file:///c:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/auth/presentation/controllers/auth_controller.dart): Manejo reactivo de estado `isLockedOut`, `isRecoverySuccess`, `resetToken`.
   - [AppRouter](file:///c:/Project/Proyecto_de_tesis_TP1/frontend/lib/core/router/app_router.dart): Enrutamiento declarativo para O-002, O-010, O-011, O-051, O-052.

---

## 4. EVIDENCIAS TÉCNICAS AUTOMATIZADAS

- **Backend Pytest:** **43/43 tests PASSED (100%)**
  - Ubicación de suite HU0006: [test_hu0006_password_recovery.py](file:///c:/Project/Proyecto_de_tesis_TP1/tests/test_hu0006_password_recovery.py)
  - `test_hu0006_ca3_request_otp_success`: **PASS**
  - `test_hu0006_ca4_five_failed_attempts_locks_recovery`: **PASS**
  - `test_hu0006_ca1_and_ca2_successful_recovery_and_data_integrity`: **PASS**
- **Frontend Flutter Tests:** **60/60 tests PASSED (100%)**
  - Ubicación de suite HU0006: [hu0006_password_recovery_test.dart](file:///c:/Project/Proyecto_de_tesis_TP1/frontend/test/hu0006_password_recovery_test.dart)
  - `HU0006 CA3: O-002 renders, validates email format and requests OTP`: **PASS**
  - `HU0006 CA1: O-010 verifies 6-digit OTP and navigates to O-011`: **PASS**
  - `HU0006 CA4: Lockout state navigates to O-052 Locked Screen`: **PASS**
  - `HU0006 CA1 & CA2: O-011 validates passwords, resets and O-051 confirms success`: **PASS**
- **Análisis Estático:** `flutter analyze` reporta **0 issues found!**

---

## 5. LIMITACIONES Y SEGURIDAD

- **Proveedor SMTP Externo:** En esta fase de desarrollo y prototipado, el código OTP es generado y resuelto de forma segura por el microservicio de identidad (`dev_otp` en logs y respuestas de desarrollo). La integración con un proveedor SMTP transaccional en producción (como AWS SES o SendGrid) queda desacoplada y pendiente de configuración de credenciales del cliente.
- **Argon2id:** Se verifica que las contraseñas se hashean con parámetros seguros (`time_cost=2, memory_cost=64MB, parallelism=2`), sin almacenar jamás contraseñas en texto claro.
