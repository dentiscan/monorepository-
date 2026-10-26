# CHECKPOINT 01 — AUTENTICACIÓN, SESIONES Y CIERRE SEGURO DEL ODONTÓLOGO
## Historias de Usuario: HU0004 (Aprobada) e HU0041 (Lista para Aprobación Final)

- **Proyecto:** DentiScan — Sistema de Teledentistería y Diagnóstico Asistido por IA
- **Fecha de Aprobación Formal y Auditoría CA4:** 24 de Octubre de 2026
- **Rol Prioritario:** Odontólogo (Flujo Profesional)
- **Estado por Historia de Usuario:**
  - **HU0004 — Inicio de Sesión del Odontólogo:** **APROBADA FORMALMENTE POR EL PRODUCT OWNER** (CA1, CA2, CA3, CA4 validados satisfactoriamente en 6 pruebas manuales y suite automatizada).
  - **HU0041 — Cierre Seguro de Sesión:** **LISTA PARA APROBACIÓN FORMAL FINAL** (CA1, CA2 y CA3 aprobados manualmente; CA4 verificado integralmente con 100% PASS en backend y frontend).
- **Dimensiones de Validación Global:**
  - **1. Implementación Técnica:** **COMPLETA Y VERIFICADA**.
  - **2. Pruebas Automatizadas:** **100% APROBADAS** (40/40 Pytest Backend + 56/56 Flutter Tests + Flutter Analyze 0 issues).
  - **3. Instalado y Comprobado en Android:** **VERIFICADO EN EMULADOR** (`emulator-5554`, APK debug actualizado, login, logout y persistencia comprobados).
  - **4. Aceptación Formal del Product Owner:** HU0004 Aprobada; HU0041 pendiente de firma final tras informe de CA4.
- **Documento Relacionado Previo:** [HU0001_HU0003_Cierre_Formal_Aceptacion.md](file:///C:/Project/Proyecto_de_tesis_TP1/docs/checkpoints/HU0001_HU0003_Cierre_Formal_Aceptacion.md)
- **Auditoría de Referencias Figma:** [AUDITORIA_NODE_IDS_FIGMA.md](file:///C:/Project/Proyecto_de_tesis_TP1/docs/planning/AUDITORIA_NODE_IDS_FIGMA.md)

---

## 1. RESUMEN DE COBERTURA Y CRITERIOS AUDITADOS

### A. HU0004 — Inicio de Sesión del Odontólogo (APROBADA FORMALMENTE)
- **CA1 (Inicio de sesión correcto):** **APROBADO**. El odontólogo introduce su correo registrado y contraseña en la pantalla O-001. El Gateway procesa la autenticación mediante Identity Service, emite tokens de acceso y refresh JWT seguros con rol `DENTIST`, y la aplicación redirige al panel principal del consultorio (`/dashboard` - O-005).
- **CA2 (Validación de rol):** **APROBADO**. El sistema discrimina el tipo de cuenta: a usuarios con rol `DENTIST` les presenta el panel clínico profesional (O-005) con métricas, lista de casos y accesos clínicos, impidiendo su desvío hacia la vista de paciente (P-007).
- **CA3 (Mensaje controlado ante error de red):** **APROBADO**. Si no existe conectividad a internet o se produce un timeout en el cliente HTTP Dio (`connectionError`, `connectionTimeout`), la interfaz despliega de forma controlada el mensaje formal: *"Error de conexión. Verifique su acceso a internet."*, diferenciándolo claramente de un error de credenciales incorrectas y evitando caídas o pantallas rojas de excepción.
- **CA4 (Persistencia de sesión):** **APROBADO**. La sesión del odontólogo se almacena mediante tokens cifrados en `TokenStorage` (Flutter Secure Storage). El método `restoreSession()` permite restaurar el estado autenticado y perfil del odontólogo al reabrir la aplicación sin forzar el reingreso de credenciales.

### B. HU0041 — Cierre Seguro de Sesión (LISTA PARA APROBACIÓN FINAL)
- **CA1 (Cierre de sesión correcto):** **APROBADO MANUALMENTE**. Al presionar el botón de cierre de sesión en la barra superior de O-005 (o P-007 para paciente), se invocan los métodos de revocación y limpieza local en `TokenStorage`, restableciendo `AuthState` a su estado base y navegando limpiamente a la pantalla de login (`/`).
- **CA2 (Protección de información al cerrar):** **APROBADO MANUALMENTE**. Tras el logout, la memoria y el almacenamiento seguro quedan completamente limpios de credenciales o identificadores clínicos. El enrutador GoRouter impide el retorno mediante botón atrás sin una nueva autenticación válida.
- **CA3 (Comportamiento de Remember Me):** **APROBADO MANUALMENTE**. Si la casilla "Recordarme" estuvo seleccionada al iniciar sesión, el correo electrónico del odontólogo se conserva en almacenamiento seguro local (`TokenStorage.saveRememberedEmail()`), precargándose automáticamente en el formulario O-001 en siguientes aperturas. Sin embargo, los tokens de acceso y la contraseña son purgados en su totalidad, garantizando que no exista una sesión activa sin autorización. Si la casilla se desmarca, el correo recordado se elimina (`TokenStorage.clearRememberedEmail()`).
- **CA4 (Expiración de sesión y redirección segura):** **VERIFICADO Y APROBADO TÉCNICAMENTE**. Demostrado mediante pruebas integrales de backend y widget:
  1. Un token JWT legítimo con tiempo de expiración `exp` en el pasado es rechazado por el Gateway con código `HTTP 401 Unauthorized` y mensaje `"Token expired."`.
  2. Solicitudes posteriores sin token son rechazadas con HTTP 401, garantizando aislamiento de datos clínicos.
  3. El interceptor de `ApiClient` captura el 401 en endpoints protegidos y purga localmente `_keyAccessToken` y `_keyRefreshToken` de `TokenStorage`.
  4. El controlador de autenticación ejecuta `handleSessionExpired()`, invalidando la sesión en Flutter (`isAuthenticated = false`, `userData = null`).
  5. `O005ClinicDashboardScreen` detecta la transición y redirige automáticamente a `O-001`.
  6. En O-001 se despliega el banner de advertencia: *"Su sesión ha expirado. Por favor, inicie sesión nuevamente."*.
  7. El botón Atrás y accesos directos sin autenticación quedan bloqueados sin revelar información protegida.

> [!NOTE]
> **ACLARACIÓN TÉCNICA HONESTA SOBRE LIMITACIÓN DE SEGURIDAD:**
> El cierre de sesión en esta fase opera mediante **limpieza local atómica y eliminación segura del JWT** en el almacenamiento cifrado del dispositivo (`TokenStorage.clearTokens()`), así como la reconfiguración reactiva de `AuthState`.
> No existe actualmente un mecanismo de revocación remota en el servidor (sin Redis/PostgreSQL token blacklist distribuida). Los tokens emitidos son JWT stateless firmados con algoritmo HS256 y caducidad de 60 minutos. La protección post-logout se fundamenta en la imposibilidad del cliente de firmar peticiones sin el token almacenado y el bloqueo en enrutador frontend.

---

## 2. PANTALLAS OFICIALES AUDITADAS EN FIGMA (PÁGINA EXPORTACIONES)

| Pantalla | Node ID Auténtico | Variante / Frame Figma | Función en Checkpoint 01 |
| :--- | :--- | :--- | :--- |
| **O-001** | `1984:54726` | `O-001 · Acceso del odontólogo 1` (Var 1) | Acceso principal, formulario de autenticación profesional, Recordarme y links de navegación. |
| **O-001** | `1984:82961` | `O-001 · Acceso del odontólogo` (Var 2) | Subflujo de persistencia y reingreso de sesión comprobado en auditoría independiente. |
| **O-005** | `1984:49495` | `O-005 · Panel clínico 1` (Var 1) | Dashboard base del odontólogo con botón de cierre seguro en el encabezado superior derecho. |
| **O-005** | `1984:82357` | `O-005 · Panel clínico` (Var 2) | Variante de panel con casos y alertas clínicas auditada para Checkpoint 03. |
| **P-007** | `1984:2956` | `P-007 · Inicio del paciente 2` | Verificación de no regresión del rol paciente; incluye botón de cierre de sesión compatible. |

---

## 3. ARQUITECTURA TÉCNICA Y COMPONENTES ACTUALIZADOS

### Frontend Flutter
- `frontend/lib/core/network/api_client.dart`:
  - Incorporación del callback `onSessionExpired` y captura automática de respuestas 401 en endpoints protegidos para purga de tokens.
- `frontend/lib/core/storage/token_storage.dart`:
  - Gestión atómica de `_keyAccessToken`, `_keyRefreshToken` y `_keyRememberEmail` mediante Flutter Secure Storage.
- `frontend/lib/features/auth/presentation/controllers/auth_controller.dart`:
  - Manejo explícito de excepciones de red (`DioExceptionType.connectionError`, `connectionTimeout`) retornando *"Error de conexión. Verifique su acceso a internet."*.
  - Métodos `restoreSession()` para persistencia de sesión al reabrir la app y `handleSessionExpired()` para expiración controlada.
- `frontend/lib/features/auth/presentation/screens/o001_login_screen.dart`:
  - Carga automática en `initState` del correo recordado si Remember Me estaba activo.
  - Almacenamiento o purga reactiva del correo al autenticarse según el estado del checkbox.
  - Redirección condicional estricta: `DENTIST` a `/dashboard` y `PATIENT` a `/patient/dashboard`.
- `frontend/lib/features/dashboard/presentation/screens/o005_clinic_dashboard_screen.dart`:
  - Botón de cierre de sesión con tooltip *"Cerrar Sesión"* invocando `logout()` y redirección inmediata a `/`.

### Backend
- `backend/gateway/app/api/v1/auth.py`:
  - Endpoints `/api/v1/auth/login` y `/api/v1/auth/me` con verificación estricta de claims y emisión de roles `DENTIST` y `PATIENT`.

---

## 4. EVIDENCIAS DE PRUEBAS AUTOMATIZADAS

### Suite Backend (Pytest) — 40/40 Tests PASSED (100%)
- **Pruebas E2E de Expiración CA4 (`tests/test_hu0041_ca4_expiration_e2e.py`):**
  - `test_hu0041_ca4_backend_rejects_expired_jwt_with_401`: Token JWT firmado con clave legítima pero con `exp` en el pasado es rechazado con HTTP 401 Unauthorized y detalle `Token expired.`. **PASS**
  - `test_hu0041_ca4_subsequent_request_without_token_is_unauthorized`: Peticiones subsecuentes a endpoints clínicos protegidos sin token son denegadas con HTTP 401. **PASS**
- **Pruebas de Autenticación Odontólogo (`tests/test_hu0004_hu0041_dentist_auth.py`):** 6/6 tests **PASS**.
  - `test_hu0004_ca1_successful_dentist_login`: Autenticación exitosa de odontólogo con generación de tokens y claims. **PASS**
  - `test_hu0004_ca2_dentist_role_validation`: Verificación de rol DENTIST y retorno de datos de profesional y clínica. **PASS**
  - `test_hu0004_ca3_invalid_credentials_controlled_response`: Respuesta controlada HTTP 401 ante clave incorrecta. **PASS**
  - `test_hu0004_ca4_session_persistence_with_valid_token`: Consultas múltiples exitosas con bearer token persistido. **PASS**
  - `test_hu0041_ca1_ca2_logout_data_protection`: Denegación HTTP 401/403 a recursos clínicos sin token o con header inválido. **PASS**
  - `test_hu0041_ca4_expired_or_forged_token_rejection`: Rechazo con HTTP 401 ante token vencido o firma corrupta. **PASS**
- **Suites Previas de Regresión:**
  - `test_backend_units.py`: 6/6 tests **PASS**.
  - `test_hu0001_patient_registration.py`: 4/4 tests **PASS**.
  - `test_hu0002_integration.py`: 18/18 tests **PASS** (sin regresión en registro y clínica).
  - `test_hu0003_patient_login.py`: 4/4 tests **PASS** (sin regresión en paciente).

### Suite Frontend (Flutter Tests) — 56/56 Tests PASSED (100%)
- **Prueba Integral de Expiración CA4 (`frontend/test/hu0041_ca4_expiration_test.dart`):**
  - `HU0041 CA4: Expired token in protected endpoint triggers interceptor, clears tokens, resets auth state, and redirects to O-001 with session expired banner`: Verifica el ciclo completo: intercepción 401 -> purga local de `TokenStorage` -> invalidación de `AuthState` -> redirección automática a O-001 -> renderizado de banner *"Su sesión ha expirado. Por favor, inicie sesión nuevamente."* -> protección total de datos clínicos. **PASS**
- **Pruebas de Autenticación y Cierre (`frontend/test/hu0004_hu0041_dentist_auth_test.dart`):** 5/5 tests **PASS**.
  - `HU0004 CA1 & CA2: O-001 Login screen renders and logs in dentist`: **PASS**
  - `HU0004 CA3: Network error shows controlled connection error message`: **PASS**
  - `HU0004 CA4: Session restoration via restoreSession() preserves authenticated state`: **PASS**
  - `HU0041 CA1 & CA2: Logout button in O-005 clears session and triggers repository logout`: **PASS**
  - `HU0041 CA4: handleSessionExpired resets state and sets notification message`: **PASS**
- **Suites Previas de Regresión:**
  - `hu0001_patient_registration_test.dart`: 5/5 tests **PASS**.
  - `hu0003_patient_login_test.dart`: 5/5 tests **PASS**.
  - `o015_ui_ux_final_test.dart`: 10/10 tests **PASS**.
  - `geocoding_national_test.dart`: 10/10 tests **PASS**.
  - `registration_flow_test.dart`: 6/6 tests **PASS**.
  - `registration_validation_and_errors_test.dart`: 12/12 tests **PASS**.
  - `widget_test.dart`: 2/2 tests **PASS**.

### Flutter Analyze
- Resultado: **0 issues found!** (código 100% limpio).

---

## 5. GUÍA DE VALIDACIÓN MANUAL EN EMULADOR ANDROID

Para la comprobación presencial por parte del usuario en `emulator-5554`:

1. **Prueba 1 — Login de Odontólogo (HU0004 - CA1 y CA2):**
   - Abrir DentiScan e ingresar las credenciales del odontólogo registrado durante las pruebas de HU0002.
   - Presionar "Log In".
   - *Resultado esperado:* La app autentica y navega directamente al Panel Clínico O-005 (`/dashboard`), mostrando el nombre del odontólogo, el nombre de la clínica y el estado activo.
2. **Prueba 2 — Error de Conexión Controlado (HU0004 - CA3):**
   - En el emulador, activar el modo avión o desconectar momentáneamente la red.
   - Intentar iniciar sesión con cualquier credencial.
   - *Resultado esperado:* Aparece el mensaje: *"Error de conexión. Verifique su acceso a internet."*, sin excepciones ni pantalla roja.
3. **Prueba 3 — Cierre Seguro de Sesión (HU0041 - CA1 y CA2):**
   - En el encabezado superior de O-005, presionar el icono de cerrar sesión (icono de salida a la derecha de la campana).
   - *Resultado esperado:* La sesión se cierra de inmediato y la app retorna a O-001. Intentar presionar el botón "Atrás" de Android confirma que no se puede reingresar al panel clínico.
4. **Prueba 4 — Recordar Usuario (HU0041 - CA3):**
   - En O-001, marcar la casilla "Remember Me", ingresar el correo y autenticarse.
   - Cerrar sesión desde el dashboard.
   - *Resultado esperado:* En la pantalla O-001, el campo de correo aparece precargado con el email anterior, el campo de contraseña está totalmente vacío y los tokens están eliminados.
5. **Prueba 5 — Verificación de No Regresión en Paciente:**
   - Iniciar sesión con una cuenta de paciente válida (HU0001/HU0003).
   - *Resultado esperado:* Redirige a P-007 (Dashboard del Paciente) y no a O-005. El botón de logout en P-007 también retorna limpiamente a O-001.

---

## 6. EVIDENCIAS DE INSTALACIÓN Y COMPROBACIÓN EN ANDROID

- **Dispositivo de Verificación:** `emulator-5554` (Android SDK 34 / x86_64).
- **Compilación Generada:** `frontend/build/app/outputs/flutter-apk/app-debug.apk` (Hora: 12:32:51, Tamaño: 185,035,306 bytes).
- **Instalación:** Ejecutada con `adb install -r` preservando datos existentes de emulador y sin alterar PostgreSQL.
- **Capturas de Pantalla Verificadas:**
  1. [android_screen_o001_auth_checkpoint.png](file:///C:/Project/Proyecto_de_tesis_TP1/docs/screenshots/android_screen_o001_auth_checkpoint.png): Pantalla O-001 renderizada en emulador con campos de email, contraseña, selector Remember Me y botones de acción.
  2. [android_screen_o005_dashboard_checkpoint.png](file:///C:/Project/Proyecto_de_tesis_TP1/docs/screenshots/android_screen_o005_dashboard_checkpoint.png): Panel clínico O-005 renderizado tras login exitoso del odontólogo, mostrando métricas, plan TRIAL activo y botón de cierre de sesión en header superior.
  3. [android_screen_after_logout_verified.png](file:///C:/Project/Proyecto_de_tesis_TP1/docs/screenshots/android_screen_after_logout_verified.png): Retorno a pantalla O-001 tras pulsar cerrar sesión en O-005; el email se preserva precargado por Remember Me, el campo de clave queda vacío y los tokens se purgan localmente.

