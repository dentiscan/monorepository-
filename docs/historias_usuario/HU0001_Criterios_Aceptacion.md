# HU0001 — Historia de Usuario: Registro del Paciente

## 1. IDENTIFICACIÓN OFICIAL DE LA HISTORIA
- **Código:** HU0001
- **Nombre:** Registro del Paciente
- **Rol:** Paciente
- **Necesidad:** Crear una cuenta en la aplicación ingresando mis datos personales y aceptando el consentimiento informado conforme a la Ley N° 29733.
- **Finalidad:** Acceder a la plataforma de teledentistería, revisar mi estado bucal y gestionar mis citas e historial clínico privado.
- **Fuente Oficial:** `docs/historias_usuario/TP202620055_Historias_de_Usuario_y_Criterios_de_Aceptacion_v1.0.xlsx`, hoja `HIstoria de Usuario`, HU0001 (filas 4–7).
- **Product Backlog:** `docs/historias_usuario/TP202620055_Product_Backlog_v1.0.xlsx`, ítem HU0001.

---

## 2. CUATRO CRITERIOS DE ACEPTACIÓN (ESCENARIOS OFICIALES)

### Criterio de Aceptación 1 (CA1): Registro exitoso
- **Contexto:** Dado que el paciente ingresa datos válidos (nombre completo, correo electrónico válido, teléfono opcional, contraseña segura de al menos 8 caracteres) y marca la casilla de consentimiento informado.
- **Evento:** Cuando presiona el botón "Crear cuenta" / "Crear mi cuenta".
- **Resultado esperado:** El sistema registra la cuenta de usuario con rol `PATIENT`, genera el perfil de paciente en base de datos sin clínica vinculada inicial (`clinic_id` es `NULL`), emite tokens JWT seguros y devuelve código HTTP 201 Created.

### Criterio de Aceptación 2 (CA2): Validación de consentimiento informado
- **Contexto:** Dado que el paciente intenta registrarse en la pantalla P-084.
- **Evento:** Cuando omite marcar la casilla de aceptación del consentimiento informado (Ley N° 29733).
- **Resultado esperado:** El botón de registro permanece inactivo/deshabilitado y se muestra una advertencia visual destacada indicando que debe aceptar el consentimiento para continuar. En el backend, cualquier solicitud sin consentimiento es rechazada con código HTTP 400 Bad Request.

### Criterio de Aceptación 3 (CA3): Validación de correo duplicado
- **Contexto:** Dado que el correo electrónico ingresado ya se encuentra registrado previamente en la plataforma por otro paciente o usuario.
- **Evento:** Cuando el paciente intenta enviar el formulario de registro.
- **Resultado esperado:** El sistema rechaza la solicitud con código HTTP 409 Conflict y la interfaz muestra un banner claro con el mensaje: *"Este correo ya se encuentra registrado"*, impidiendo registros duplicados.

### Criterio de Aceptación 4 (CA4): Navegación posterior al registro
- **Contexto:** Dado que el registro del paciente finaliza de forma exitosa en el servidor.
- **Evento:** Cuando culmina el procesamiento y recepción de los tokens de autenticación.
- **Resultado esperado:** La aplicación almacena la sesión de forma segura y redirige al paciente a la pantalla de bienvenida P-033 (`/patient/welcome`) mostrando su nombre, informando el estado *"Sin clínica vinculada (Pendiente de código o QR)"* y permitiéndole continuar hacia su expediente y dashboard privado P-007.

---

## 3. PANTALLAS OFICIALES DE FIGMA (PÁGINA EXPORTACIONES)

| Pantalla | Node ID | Enlace Oficial Figma | Descripción / Función en el Prototipo |
| :--- | :--- | :--- | :--- |
| **P-084 · Crear mi cuenta 2** | `1984:2816` | [1984:2816](https://www.figma.com/design/mmLaP2T5yfYsRBc6Z6oshL/TP1-FIGMA?node-id=1984-2816) | Formulario de registro inicial. Checkbox desmarcado, botón deshabilitado y banner con advertencia sobre la Ley N° 29733. |
| **P-036 · Registro - consentimiento aceptado 2** | `1984:2678` | [1984:2678](https://www.figma.com/design/mmLaP2T5yfYsRBc6Z6oshL/TP1-FIGMA?node-id=1984-2678) | Formulario con consentimiento aceptado, botón interactivo habilitado y enlace de retorno a inicio de sesión. |
| **P-033 · Bienvenido a DentiScan 2** | `1984:2595` | [1984:2595](https://www.figma.com/design/mmLaP2T5yfYsRBc6Z6oshL/TP1-FIGMA?node-id=1984-2595) | Pantalla de confirmación tras registro. Saludo con nombre del paciente, confirmación de cuenta creada, indicación de estado *"Sin clínica vinculada"* y botón hacia el portal del paciente. |

---

## 4. COMPONENTES FLUTTER Y BACKEND RELACIONADOS

### Frontend Flutter
- **Pantalla de Registro:** `frontend/lib/features/registration_patient/presentation/screens/p084_patient_register_screen.dart` (implementa P-084 y P-036 con validación reactiva de consentimiento, regex de email, fortaleza de contraseña y banner inline de error HTTP 409).
- **Pantalla de Bienvenida:** `frontend/lib/features/registration_patient/presentation/screens/p033_patient_welcome_screen.dart` (implementa P-033, estado de clínica pendiente y botón de navegación).
- **Controlador de Registro:** `frontend/lib/features/registration_patient/presentation/controllers/patient_registration_controller.dart`.
- **Repositorio de Registro:** `frontend/lib/features/registration_patient/data/repositories/patient_registration_repository.dart`.
- **Rutas de Navegación:** Configuradas en `frontend/lib/core/routing/app_router.dart` (`/patient/register` y `/patient/welcome`).

### Backend (Microservicios y Gateway)
- **API Gateway (`dentiscan-gateway`):**
  - Endpoint público: `POST /api/v1/registration/patient`.
  - Validación de esquema Pydantic: `PatientRegistrationRequest` (`consent_accepted: bool`).
  - Orquestación con `identity-service` y generación de tokens JWT.
- **Identity Service (`dentiscan-identity`):**
  - Endpoint interno: `POST /internal/patients`.
  - Endpoint de consulta: `GET /internal/patients/by-user/{user_id}`.
  - Modelo ORM: `PatientProfile` en `backend/identity_service/src/models/patient_profile.py`.
  - Modelo de Usuario: `User` con `role = UserRole.PATIENT`.
- **Migraciones Alembic:**
  - `backend/identity_service/alembic/versions/0002_add_patient_profiles_and_lockout.py`.
  - `backend/identity_service/alembic/versions/0003_add_clinic_id_and_nullable_clinic_name.py` (establece `clinic_id UUID NULL` sin datos ficticios hardcodeados).

---

## 5. RESULTADOS DE PERSISTENCIA Y BASE DE DATOS

- **Motor de Base de Datos:** PostgreSQL 16 (`dentiscan-postgres`).
- **Esquema:** `identity_schema`.
- **Tabla `identity_schema.users`:**
  - Registro creado con `role = 'PATIENT'`.
  - Contraseña encriptada mediante algoritmo Argon2id (`$argon2id$...`).
  - `is_active = TRUE`, `email_verified = FALSE` (o verificado según flujo).
- **Tabla `identity_schema.patient_profiles`:**
  - Columna `user_id`: Clave foránea referenciando a `identity_schema.users(id)`.
  - Columna `clinic_id`: `NULL` al momento del registro libre (respetando la regla de negocio de no asignar clínicas ficticias).
  - Columna `clinic_name`: `NULL` al momento del registro libre.
  - Columna `full_name`: Nombre completo ingresado por el paciente.
  - Columna `phone`: Teléfono de contacto registrado.
  - Columna `created_at`: Timestamp UTC del registro.

---

## 6. EVIDENCIAS DE PRUEBAS AUTOMATIZADAS

### Suite Backend (Pytest) — 4/4 Pruebas Aprobadas
Ubicación: `backend/tests/integration/test_hu0001_patient_registration.py`
- `test_hu0001_ca1_successful_patient_registration`: Verifica registro exitoso, emisión de JWT y perfil de paciente. **PASS**
- `test_hu0001_ca2_missing_consent_validation`: Verifica rechazo HTTP 400 cuando `consent_accepted` es falso. **PASS**
- `test_hu0001_ca3_duplicate_email_validation`: Verifica rechazo HTTP 409 Conflict ante intento de duplicar email. **PASS**
- `test_hu0001_ca4_token_generation_for_navigation`: Verifica generación de JWT con claims correctos de rol `PATIENT`. **PASS**

### Suite Frontend (Flutter Tests) — 5/5 Pruebas Aprobadas
Ubicación: `frontend/test/features/registration_patient/hu0001_patient_registration_test.dart`
- Formulario renderiza todos los campos de P-084. **PASS**
- Botón "Crear cuenta" permanece deshabilitado cuando consentimiento está desmarcado (CA2). **PASS**
- Marcar consentimiento habilita interactivamente el botón (P-036 / CA1). **PASS**
- Flujo de registro exitoso invoca repositorio y navega a pantalla de bienvenida P-033 (CA1/CA4). **PASS**
- Visualización de banner inline con HTTP 409 ante correo duplicado (CA3). **PASS**

---

## 7. CONSTANCIA DE PRUEBAS MANUALES SATISFACTORIAS

El usuario completó personalmente **12 pruebas manuales de aceptación** (6 de HU0001 y 6 de HU0003) en el emulador Android (`emulator-5554`) con la compilación oficial de DentiScan el **24/10/2026**.

Específicamente para HU0001, las 6 pruebas manuales resultaron **100% SATISFACTORIAS**:
1. **Acceso al Registro:** Navegación correcta desde la pantalla de login mediante el enlace *"¿Eres nuevo paciente? Regístrate aquí"*.
2. **Validación de Consentimiento (P-084 - CA2):** Confirmación visual de que el botón *"Crear cuenta"* permanece deshabilitado y la advertencia de la Ley N° 29733 se muestra destacada.
3. **Activación Interactiva (P-036 - CA1):** Al marcar el consentimiento, el botón cambia a estado habilitado y activo.
4. **Alta Exitosa (CA1):** Registro completado con datos reales, comunicándose con el API Gateway y PostgreSQL.
5. **Bienvenida y Desvinculación Inicial (P-033 - CA4):** Despliegue de bienvenida con datos del paciente y estado claro *"Sin clínica vinculada (Pendiente de código o QR)"*.
6. **Validación de Duplicidad (CA3):** Intento intencional de registrar la misma cuenta comprobando el mensaje *"Este correo ya se encuentra registrado"*.

---

## 8. ESTADO DE ACEPTACIÓN FINAL
- **Dictamen:** **APROBADA FORMALMENTE PARA EL PROTOTIPO DE TESIS**
- **Fecha de Aprobación:** 24 de Octubre de 2026
- **Checkpoints Git Asociados:**
  - `checkpoint-hu0001-hu0003-approved` (Commit de cierre formal).
- **Cumplimiento de Criterios:** 4 de 4 criterios de aceptación oficiales cumplidos y validados (100%).
