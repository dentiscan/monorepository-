# ACTA DE CIERRE FORMAL Y ACEPTACIÓN DE HISTORIAS DE USUARIO
## HU0001 (Registro del Paciente) y HU0003 (Inicio de Sesión del Paciente)

- **Proyecto:** DentiScan — Sistema de Teledentistería y Diagnóstico Asistido por IA
- **Historias de Usuario:**
  - **HU0001:** Registro del Paciente
  - **HU0003:** Inicio de Sesión del Paciente
- **Fecha de Aprobación Formal:** 24 de Octubre de 2026
- **Aprobado por:** Usuario / Investigador Principal de Tesis (Pruebas manuales presenciales en emulador Android)
- **Estado Oficial:** **APROBADAS PARA EL PROTOTIPO DE TESIS (100% COMPLETADAS)**
- **Documento Relacionado Previo:** [HU0002_Cierre_Formal_Aceptacion.md](file:///c:/Project/Proyecto_de_tesis_TP1/docs/checkpoints/HU0002_Cierre_Formal_Aceptacion.md)

---

## 1. DECLARACIÓN FORMAL DE ACEPTACIÓN MANUAL

Con fecha **24/10/2026**, el usuario ha completado personalmente **12 pruebas manuales de aceptación** (6 para HU0001 y 6 para HU0003) en el emulador Android (`emulator-5554`) con la última compilación instalada de DentiScan, declarando **TODAS LAS PRUEBAS COMO TOTALMENTE SATISFACTORIAS**:

### A. Pruebas Manuales de HU0001 (Registro del Paciente) — 6/6 Aprobadas
1. **Acceso Inicial:** Navegación desde la pantalla de login mediante el enlace *"¿Eres nuevo paciente? Regístrate aquí"*.
2. **Validación de Consentimiento (P-084 - CA2):** Verificación de que el botón *"Crear cuenta"* permanece deshabilitado y se muestra la advertencia visual destacada mientras el checkbox de la Ley N° 29733 está desmarcado.
3. **Activación Interactiva (P-036 - CA1):** Al marcar la casilla de consentimiento, el botón se habilita inmediatamente con estilo visual interactivo.
4. **Alta Exitosa (CA1 y CA4):** Ingreso de datos válidos (nombre, email, teléfono, contraseña segura de 8+ caracteres), procesamiento rápido y redirección fluida a la pantalla de bienvenida.
5. **Confirmación y Desvinculación Clínica (P-033 - CA4):** Presentación del nombre del paciente, credenciales y visualización correcta del estado *"Sin clínica vinculada (Pendiente de código o QR)"*, confirmando que el registro convencional no asigna clínicas ficticias.
6. **Validación de Correo Duplicado (CA3):** Intento intencional de re-registro con el mismo correo electrónico, comprobando el despliegue del banner inline *"Este correo ya se encuentra registrado"*.

### B. Pruebas Manuales de HU0003 (Inicio de Sesión del Paciente) — 6/6 Aprobadas
1. **Acceso al Expediente Privado (P-001 ➔ P-007 - CA1):** Inicio de sesión con las credenciales del paciente registrado, ingresando directamente a su Dashboard de Salud Bucal y diferenciándolo del panel del odontólogo (O-005).
2. **Tarjeta de Próxima Cita Dinámica (P-007):** Visualización del badge `SIN VINCULAR` con el texto explicativo indicando que las citas se sincronizarán al vincularse con un odontólogo vía código o QR.
3. **Manejo de IA Diferida (FASE 3):** Al pulsar sobre *"Mis Escaneos"*, despliegue del modal informativo formal explicando que los modelos YOLO y EfficientNet serán activados en la fase clínica correspondiente, sin diagnósticos falsos.
4. **Rechazo de Credenciales Incorrectas (CA2):** Ingreso de clave errónea en 1er y 2do intento, verificando el bloqueo de acceso con HTTP 401 y el conteo de fallos en interfaz (*"Credenciales inválidas o incorrectas. Intentos fallidos: X/3."*).
5. **Bloqueo Temporal por Seguridad (CA3):** Ejecución del 3er fallo consecutivo, verificando el bloqueo automático de la cuenta por 15 minutos en base de datos (código HTTP 423 Locked) y la alerta visual en el formulario de login.
6. **Sesión Segura y Cierre (CA4):** Verificación de almacenamiento cifrado de tokens JWT y cierre de sesión seguro retornando al login.

---

## 2. CRITERIOS DE ACEPTACIÓN OFICIALES CUMPLIDOS

### HU0001 — Registro del Paciente
- **CA1 (Registro exitoso):** Registro persistido en PostgreSQL, rol `PATIENT`, sin clínica asignada por defecto y tokens emitidos.
- **CA2 (Validación consentimiento):** Bloqueo de registro y advertencia de Ley 29733 si no se acepta el consentimiento.
- **CA3 (Duplicidad correo):** Control en base de datos con HTTP 409 y mensaje de interfaz *"Correo ya registrado"*.
- **CA4 (Navegación / Tokens):** Redirección a bienvenida P-033 y posterior acceso al expediente P-007 con tokens válidos.

### HU0003 — Inicio de Sesión del Paciente
- **CA1 (Acceso expediente privado):** Validación en Gateway, emisión de JWT y navegación a P-007.
- **CA2 (Credenciales incorrectas):** Denegación 401 y alerta de fallos acumulados.
- **CA3 (Bloqueo temporal 3 intentos):** Bloqueo de 15 minutos en `identity_schema.users.locked_until` y respuesta 423 Locked.
- **CA4 (Sesión segura):** Firma HS256, expiración controlada, refresh tokens y cifrado local en Flutter Secure Storage.

---

## 3. PANTALLAS OFICIALES DE FIGMA (PÁGINA EXPORTACIONES)

| Pantalla | Node ID | Enlace Oficial Figma | Función en el Sistema |
| :--- | :--- | :--- | :--- |
| **P-084** | `1984:2816` | [1984:2816](https://www.figma.com/design/mmLaP2T5yfYsRBc6Z6oshL/TP1-FIGMA?node-id=1984-2816) | Formulario de registro con consentimiento desmarcado y advertencia. |
| **P-036** | `1984:2678` | [1984:2678](https://www.figma.com/design/mmLaP2T5yfYsRBc6Z6oshL/TP1-FIGMA?node-id=1984-2678) | Formulario con consentimiento aceptado y botón de creación interactivo. |
| **P-033** | `1984:2595` | [1984:2595](https://www.figma.com/design/mmLaP2T5yfYsRBc6Z6oshL/TP1-FIGMA?node-id=1984-2595) | Pantalla de confirmación con estado de vinculación clínica. |
| **P-001** | `1984:39919` | [1984:39919](https://www.figma.com/design/mmLaP2T5yfYsRBc6Z6oshL/TP1-FIGMA?node-id=1984-39919) | Login unificado con control de intentos, bloqueo y discriminación de rol. |
| **P-007** | `1984:2956` | [1984:2956](https://www.figma.com/design/mmLaP2T5yfYsRBc6Z6oshL/TP1-FIGMA?node-id=1984-2956) | Dashboard y expediente privado del paciente con próxima cita dinámica. |

---

## 4. COMPONENTES Y ARQUITECTURA TÉCNICA

### Backend
- **Migraciones Alembic:**
  - `0002_add_patient_profiles_and_lockout.py`: Creación de `identity_schema.patient_profiles` y columnas `failed_login_attempts`, `locked_until` en `users`.
  - `0003_add_clinic_id_and_nullable_clinic_name.py`: Adición de `clinic_id UUID NULL` y remoción de valor por defecto hardcodeado.
- **Microservicio Identity (`dentiscan-identity`):**
  - Modelo `PatientProfile` y métodos de verificación con bloqueo temporal.
  - Endpoints: `POST /internal/patients`, `GET /internal/patients/by-user/{user_id}`, `POST /internal/auth/verify-credentials`.
- **API Gateway (`dentiscan-gateway`):**
  - Endpoint `POST /api/v1/registration/patient`.
  - Endpoints `POST /api/v1/auth/login` y `GET /api/v1/auth/me` con soporte del rol `PATIENT`.

### Frontend Flutter
- `features/registration_patient/`:
  - `PatientRegistrationRepository` y `PatientRegistrationController`.
  - `p084_patient_register_screen.dart` (P-084 / P-036).
  - `p033_patient_welcome_screen.dart` (P-033).
- `features/dashboard_patient/`:
  - `p007_patient_dashboard_screen.dart` (P-007).
- `features/auth/`:
  - `o001_login_screen.dart` adaptada para redirigir `PATIENT` a `/patient/dashboard` y `DENTIST` a `/dashboard`.

---

## 5. EVIDENCIAS DE PRUEBAS AUTOMATIZADAS

| Tipo de Prueba | Total | Aprobadas | Falladas | Estado |
| :--- | :--- | :--- | :--- | :--- |
| **Backend Pytest (Integral)** | 32 | 32 | 0 | **100% PASS** |
| - HU0001 (Registro Paciente) | 4 | 4 | 0 | PASS |
| - HU0003 (Login Paciente) | 4 | 4 | 0 | PASS |
| - HU0002 (Odontólogo - Regresión) | 24 | 24 | 0 | PASS (Sin regresiones) |
| **Frontend Flutter Tests** | 50 | 50 | 0 | **100% PASS** |
| - HU0001 Widgets & Flow | 5 | 5 | 0 | PASS |
| - HU0003 Widgets & Flow | 5 | 5 | 0 | PASS |
| - Auth & Dentist Dashboard Tests | 40 | 40 | 0 | PASS (Sin regresiones) |
| **Flutter Analyze** | - | 0 issues | 0 | **CLEAN** |
| **Persistencia en PostgreSQL** | - | Verificada | 0 | **CONFIRMADA** |

---

## 6. OBSERVACIONES TÉCNICAS (MEJORAS POSTERIORES SIN REAPERTURA)

Las siguientes observaciones quedan registradas para etapas futuras de optimización técnica, sin alterar ni reabrir el alcance aprobado de HU0001, HU0002 ni HU0003:

1. **Localización de Idioma (i18n):**
   - Existen etiquetas residuales en inglés en la pantalla inicial de login (ej. *"Remember Me"*, *"Forgot Password?"*, *"Log In"*, *"OR"*), derivadas de los mockups preliminares de Figma. Se planificará su traducción completa a español peruano en la fase de refinamiento UI.
2. **Reconciliación de Recuentos de Pruebas entre Informes:**
   - La suite backend acumulada comprende 32 pruebas (6 unitarias de criptografía/hashing, 18 de integración HU0002, 4 de HU0001 y 4 de HU0003). La suite frontend comprende 50 pruebas de widgets y navegación. Mantener unificada la matriz en los consolidados ejecutivos.
3. **Revisión de Seguridad Pre-Despliegue de Producción:**
   - Para un entorno de producción público futuro se recomienda implementar rotación periódica de `JWT_SECRET_KEY`, incremento de parámetros de memoria en Argon2id, terminación TLS obligatoria y rate limiting a nivel de proxy inverso (Nginx/Traefik).
4. **Funcionalidades Dependientes de Vinculación Clínica:**
   - Las modalidades de invitación mediante código compartido (O-016, 20 usos) y código/QR individual (O-090, 1 uso, 48h) pertenecen formalmente a **HU0039** y **HU0040**, las cuales vincularán de forma atómica el identificador real `clinic_id` al perfil del paciente cuando sean autorizadas.
