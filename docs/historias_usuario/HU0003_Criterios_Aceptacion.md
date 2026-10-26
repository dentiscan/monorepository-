# HU0003 — Historia de Usuario: Inicio de Sesión del Paciente

## 1. IDENTIFICACIÓN OFICIAL DE LA HISTORIA
- **Código:** HU0003
- **Nombre:** Inicio de Sesión del Paciente
- **Rol:** Paciente
- **Necesidad:** Iniciar sesión con mi correo electrónico y contraseña previamente registrados.
- **Finalidad:** Acceder de manera segura a mi expediente clínico privado, consultar el estado de mi salud bucal y visualizar mis citas.
- **Fuente Oficial:** `docs/historias_usuario/TP202620055_Historias_de_Usuario_y_Criterios_de_Aceptacion_v1.0.xlsx`, hoja `HIstoria de Usuario`, HU0003 (filas 12–15).
- **Product Backlog:** `docs/historias_usuario/TP202620055_Product_Backlog_v1.0.xlsx`, ítem HU0003.

---

## 2. CUATRO CRITERIOS DE ACEPTACIÓN (ESCENARIOS OFICIALES)

### Criterio de Aceptación 1 (CA1): Acceso correcto al panel privado
- **Contexto:** Dado que el paciente cuenta con una cuenta activa en el sistema.
- **Evento:** Cuando ingresa su correo electrónico y su contraseña correctos y presiona el botón "Log In".
- **Resultado esperado:** El Gateway autentica las credenciales mediante Identity Service, emite tokens de sesión con rol `PATIENT` y la aplicación navega directamente a la pantalla `P-007` (Dashboard / Expediente Privado del Paciente), diferenciándolo del portal del odontólogo (`O-005`).

### Criterio de Aceptación 2 (CA2): Rechazo de credenciales incorrectas
- **Contexto:** Dado que el paciente se encuentra en la pantalla de inicio de sesión P-001.
- **Evento:** Cuando ingresa una contraseña errónea o credenciales inválidas.
- **Resultado esperado:** El sistema deniega el acceso con código HTTP 401 Unauthorized, contabiliza el fallo en base de datos e informa de manera visible en la interfaz: *"Credenciales inválidas o incorrectas. Intentos fallidos: X/3."*

### Criterio de Aceptación 3 (CA3): Bloqueo temporal tras tres intentos fallidos
- **Contexto:** Dado que el paciente olvida o introduce erróneamente su clave 3 veces consecutivas.
- **Evento:** Cuando falla por tercera vez consecutiva en el intento de autenticación.
- **Resultado esperado:** La cuenta se bloquea por seguridad temporalmente durante 15 minutos en la base de datos (`identity_schema.users.locked_until`), denegando accesos posteriores con código HTTP 423 Locked y alertando de manera destacada en la pantalla que la cuenta está bloqueada temporalmente.

### Criterio de Aceptación 4 (CA4): Gestión de autenticación y sesión
- **Contexto:** Dado que la sesión del paciente inicia exitosamente.
- **Evento:** Cuando el paciente accede a la aplicación.
- **Resultado esperado:** El sistema genera tokens de seguridad encriptados JWT (algoritmo HS256) con expiración definida y refresh tokens, almacenados con cifrado local mediante Flutter Secure Storage, manteniendo la persistencia segura de la sesión.

---

## 3. PANTALLAS OFICIALES DE FIGMA (PÁGINA EXPORTACIONES)

| Pantalla | Node ID | Enlace Oficial Figma | Descripción / Función en el Prototipo |
| :--- | :--- | :--- | :--- |
| **P-001 · Acceso del paciente 3** | `1984:39919` | [1984:39919](https://www.figma.com/design/mmLaP2T5yfYsRBc6Z6oshL/TP1-FIGMA?node-id=1984-39919) | Pantalla de inicio de sesión unificada. Validación de email y clave, contador visual de intentos fallidos, banner de bloqueo temporal HTTP 423 y enlace directo al registro de nuevos pacientes. |
| **P-007 · Inicio del paciente 2** | `1984:2956` | [1984:2956](https://www.figma.com/design/mmLaP2T5yfYsRBc6Z6oshL/TP1-FIGMA?node-id=1984-2956) | Dashboard y expediente privado del paciente. Resumen de salud bucal, tarjeta de próxima cita con indicador dinámico de vinculación (`SIN VINCULAR` o `CONFIRMADA`), navegación inferior y modales informativos de IA diferida. |

---

## 4. COMPONENTES FLUTTER Y BACKEND RELACIONADOS

### Frontend Flutter
- **Pantalla de Login:** `frontend/lib/features/auth/presentation/screens/o001_login_screen.dart` (pantalla unificada de login adaptada para roles `PATIENT` y `DENTIST`, gestión de bloqueo y conteo de fallos).
- **Pantalla de Dashboard del Paciente:** `frontend/lib/features/dashboard_patient/presentation/screens/p007_patient_dashboard_screen.dart` (implementa P-007 con resumen, citas dinámicas, estado de clínica y modal informativo para módulos de IA diferida).
- **Controlador de Autenticación:** `frontend/lib/features/auth/presentation/controllers/auth_controller.dart`.
- **Repositorio de Autenticación:** `frontend/lib/features/auth/data/repositories/auth_repository.dart`.
- **Almacenamiento Seguro:** `frontend/lib/core/storage/token_storage.dart` (Flutter Secure Storage con cifrado Keystore en Android).
- **Enrutador:** `frontend/lib/core/routing/app_router.dart` (redirección a `/patient/dashboard` según rol `PATIENT`).

### Backend (Microservicios y Gateway)
- **API Gateway (`dentiscan-gateway`):**
  - Endpoint: `POST /api/v1/auth/login`.
  - Endpoint: `GET /api/v1/auth/me`.
  - Validación de credenciales y propagación de códigos HTTP 401 y 423.
- **Identity Service (`dentiscan-identity`):**
  - Endpoint interno: `POST /internal/auth/verify-credentials`.
  - Manejo de columnas `failed_login_attempts` y `locked_until` en modelo `User`.
  - Lógica de bloqueo de 15 minutos al tercer intento fallido.
- **Migraciones Alembic:**
  - `backend/identity_service/alembic/versions/0002_add_patient_profiles_and_lockout.py`.

---

## 5. RESULTADOS DE PERSISTENCIA Y BASE DE DATOS

- **Motor de Base de Datos:** PostgreSQL 16 (`dentiscan-postgres`).
- **Esquema:** `identity_schema`.
- **Tabla `identity_schema.users`:**
  - Columna `failed_login_attempts`: Entero incremental que registra fallos consecutivos (reseteado a 0 tras login exitoso).
  - Columna `locked_until`: Timestamp con zona horaria UTC que almacena el momento exacto en que expira el bloqueo (fijado a `NOW() + 15 minutos` al alcanzar 3 intentos).
  - Columna `last_login_at`: Timestamp de la última autenticación exitosa.
- **Almacenamiento Local en Dispositivo:**
  - `FlutterSecureStorage` almacenando `access_token` y `refresh_token` cifrados con AES-256 en Android Keystore.

---

## 6. EVIDENCIAS DE PRUEBAS AUTOMATIZADAS

### Suite Backend (Pytest) — 4/4 Pruebas Aprobadas
Ubicación: `backend/tests/integration/test_hu0003_patient_login.py`
- `test_hu0003_ca1_successful_patient_login`: Autenticación con credenciales válidas y rol `PATIENT`. **PASS**
- `test_hu0003_ca2_invalid_credentials_denial`: Denegación con HTTP 401 ante clave incorrecta e incremento de contador de fallos. **PASS**
- `test_hu0003_ca3_temporal_lockout_after_3_failures`: Bloqueo automático temporal tras 3 fallos consecutivos retornando HTTP 423 Locked. **PASS**
- `test_hu0003_ca4_secure_encrypted_token`: Verificación de estructura, expiración y algoritmo HS256 en token JWT. **PASS**

### Suite Frontend (Flutter Tests) — 5/5 Pruebas Aprobadas
Ubicación: `frontend/test/features/dashboard_patient/hu0003_patient_login_test.dart`
- Formulario de login renderiza correctamente campos y botones (P-001). **PASS**
- Login con clave incorrecta muestra mensaje de credenciales inválidas y contador de intentos (CA2). **PASS**
- Login exitoso navega al Dashboard del Paciente P-007 (CA1). **PASS**
- Dashboard P-007 muestra tarjeta con estado `SIN VINCULAR` para paciente sin clínica. **PASS**
- Intentos fallidos repetidos activan advertencia de bloqueo de cuenta (CA3). **PASS**

---

## 7. CONSTANCIA DE PRUEBAS MANUALES SATISFACTORIAS

El usuario completó personalmente **12 pruebas manuales de aceptación** (6 de HU0001 y 6 de HU0003) en el emulador Android (`emulator-5554`) con la compilación oficial de DentiScan el **24/10/2026**.

Específicamente para HU0003, las 6 pruebas manuales resultaron **100% SATISFACTORIAS**:
1. **Acceso al Panel Privado (P-001 ➔ P-007 - CA1):** Inicio de sesión con credenciales de paciente registrado, accediendo al dashboard exclusivo de paciente y diferenciándolo del panel de odontólogo.
2. **Tarjeta de Cita Dinámica (P-007):** Visualización del badge `SIN VINCULAR` con el texto explicativo indicando que las citas se sincronizarán al vincularse con un odontólogo vía código o QR.
3. **Manejo de IA Diferida:** Al pulsar sobre *"Mis Escaneos"*, despliegue del modal formal explicando que los modelos YOLO y EfficientNet serán activados en la fase clínica correspondiente.
4. **Rechazo de Credenciales Incorrectas (CA2):** Ingreso de clave errónea en 1er y 2do intento, comprobando el bloqueo de acceso con HTTP 401 y el conteo de fallos en interfaz.
5. **Bloqueo Temporal por Seguridad (CA3):** Ejecución del 3er fallo consecutivo, verificando el bloqueo de la cuenta por 15 minutos en PostgreSQL (HTTP 423 Locked) y la alerta visual en el login.
6. **Gestión de Sesión Segura y Cierre (CA4):** Persistencia de sesión segura cifrada en cliente y retorno limpio a la pantalla de acceso al pulsar cerrar sesión.

---

## 8. ESTADO DE ACEPTACIÓN FINAL
- **Dictamen:** **APROBADA FORMALMENTE PARA EL PROTOTIPO DE TESIS**
- **Fecha de Aprobación:** 24 de Octubre de 2026
- **Checkpoints Git Asociados:**
  - `checkpoint-hu0001-hu0003-approved` (Commit de cierre formal).
- **Cumplimiento de Criterios:** 4 de 4 criterios de aceptación oficiales cumplidos y validados (100%).
