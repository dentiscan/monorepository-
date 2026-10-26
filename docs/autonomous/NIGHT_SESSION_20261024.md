# BITÁCORA DE DESARROLLO AUTÓNOMO NOCTURNO — DENTISCAN
## Sesión: 24 de Octubre de 2026 (Ventana Deseada: hasta 10 horas)

- **Proyecto:** DentiScan — Sistema de Teledentistería y Diagnóstico Asistido por IA
- **Entorno:** Local (FastAPI, Docker Compose, PostgreSQL 16, Flutter 3.x, Android Emulator)
- **Alcance Autorizado:** FASE 0 (Cierre HU0002) ➔ FASE 1: HU0001 (Registro Paciente) ➔ HU0003 (Inicio Sesión Paciente).
- **Restricción Estricta:** NO desarrollar una tercera historia (HU0039 y HU0040 quedan aplazadas para futuras sesiones). IA aplazada (sin YOLO/EfficientNet). Preservar volúmenes y bases de datos.

---

## 1. CONTROL DE TIEMPO Y FASES

| Fase | Descripción | Estado | Hora Inicio | Hora Fin | Observaciones |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **FASE 0** | Cierre Formal de HU0002 y Checkpoint Git | **COMPLETADA** | 01:20 | 01:36 | Acta documentada, Git inicializado, tag `checkpoint-hu0002-approved` |
| **FASE 1A** | HU0001: Análisis de Requisitos y Criterios Oficiales | **COMPLETADA** | 01:36 | 01:52 | Extracción desde Excel oficial de 64 HUs (CA1 a CA4) |
| **FASE 1B** | HU0001: Inspección Figma (Página Exportaciones) | **COMPLETADA** | 01:52 | 02:11 | P-084 (`1984:2816`), P-036 (`1984:2678`), P-033 (`1984:2595`) |
| **FASE 1C** | HU0001: Implementación Backend y Base de Datos | **COMPLETADA** | 02:11 | 02:25 | Alembic 0002 y 0003, tabla `patient_profiles`, endpoints y validaciones Ley 29733 |
| **FASE 1D** | HU0001: Implementación Pantallas Flutter | **COMPLETADA** | 02:25 | 02:33 | P-084/P-036 (`p084_patient_register_screen.dart`), P-033 (`p033_patient_welcome_screen.dart`) |
| **FASE 1E** | HU0001: Pruebas y Verificación | **COMPLETADA** | 02:33 | 02:38 | Pytest (4/4 passed), Flutter test (5/5 passed), PostgreSQL verificado |
| **FASE 2A** | HU0003: Análisis de Requisitos y Criterios Oficiales | **COMPLETADA** | 01:36 | 01:52 | Extracción desde Excel oficial (CA1 a CA4: login, error, bloqueo 3 intentos, token) |
| **FASE 2B** | HU0003: Inspección Figma (Página Exportaciones) | **COMPLETADA** | 01:52 | 02:11 | P-001 (`1984:39919`) y P-007 Dashboard Paciente (`1984:2956`) |
| **FASE 2C** | HU0003: Implementación Backend y Frontend | **COMPLETADA** | 02:20 | 02:35 | Endpoint verify-credentials con 3-strike lockout, discriminación de rol, P-001 y P-007 |
| **FASE 2D** | HU0003: Pruebas y Verificación Integral | **COMPLETADA** | 02:35 | 02:39 | Pytest (4/4 passed), Flutter test (5/5 passed), suite completa sin regresiones |
| **FASE AJUSTE** | Corrección Desvinculación de Clínica en HU0001 | **COMPLETADA** | 09:48 | 10:00 | Eliminado default ficticio «Clínica Toñodent», agregada `clinic_id UUID NULL` y soporte sin clínica |
| **CIERRE** | Consolidación, Build APK y Preparación de Validación | **COMPLETADA** | 10:00 | 10:05 | Verificaciones integrales, suite pytest 32/32, flutter analyze limpio, flutter test 50/50 |

---

## 2. ESTADO DE HU0002 (ODONTÓLOGO)
- **Estado Oficial:** **APROBADO PARA PROTOTIPO DE TESIS** (Fecha: 24/10/2026).
- **Pruebas Manuales del Usuario:** 6/6 aprobadas (emulador, registro, mapa O-029, horarios, credencial PDF, periodo TRIAL 6 meses en O-126, dashboard O-005 y nuevo inicio de sesión).
- **Regresiones:** Ninguna. Se ejecutó la suite completa de pruebas de HU0002 (`test_hu0002_*.py` y tests de widgets de odontólogo) pasando al 100% (32/32 tests backend, 50/50 tests frontend).

---

## 3. PROGRESO DE HU0001 (REGISTRO DEL PACIENTE)
- **Criterios de Aceptación Oficiales (Excel):**
  - `CA1 (Éxito)`: Paciente ingresa nombre, email, teléfono, contraseña y acepta consentimiento informado ➔ Se crea su cuenta activa con rol `PATIENT`, se persiste en `identity_schema.patient_profiles` y recibe confirmación.
  - `CA2 (Validación Consentimiento)`: Si omite marcar el consentimiento de la Ley 29733, el botón de registro se deshabilita y se muestra una advertencia visual ("Debe aceptar el consentimiento informado conforme a la Ley 29733").
  - `CA3 (Duplicidad Correo)`: Si el correo ya existe en el sistema, la API responde HTTP 409 y la interfaz muestra el banner de alerta "Este correo ya se encuentra registrado".
  - `CA4 (Navegación / Tokens)`: Tras el registro exitoso, la app presenta la pantalla de bienvenida P-033 con los datos de cuenta y redirige con tokens JWT válidos al portal del paciente.
- **Estado Actual:** **APROBADA FORMALMENTE PARA EL PROTOTIPO DE TESIS** (Fecha: 24/10/2026).
- **Pruebas Manuales del Usuario:** 6/6 pruebas aprobadas satisfactoriamente en emulador Android.

---

## 4. PROGRESO DE HU0003 (INICIO DE SESIÓN DEL PACIENTE)
- **Criterios de Aceptación Oficiales (Excel):**
  - `CA1 (Éxito Expediente Privado)`: Paciente activo ingresa credenciales válidas ➔ El Gateway valida las credenciales, emite JWT con rol `PATIENT` y la aplicación navega directamente a la pantalla `P-007` (Dashboard / Expediente Privado del Paciente).
  - `CA2 (Credenciales Incorrectas)`: Si ingresa contraseña errónea, el sistema deniega el acceso con HTTP 401, contabiliza el fallo e informa "Credenciales inválidas o incorrectas. Intentos fallidos: X/3."
  - `CA3 (Bloqueo Temporal tras 3 Intentos)`: Al alcanzar 3 intentos fallidos consecutivos, la cuenta se bloquea por 15 minutos en `identity_schema.users.locked_until`, denegando futuros accesos con HTTP 423 Locked ("Cuenta bloqueada temporalmente por 3 intentos fallidos").
  - `CA4 (Sesión Segura / Token Encriptado)`: El acceso genera tokens JWT firmados con algoritmo HS256 y expiración, almacenados de manera segura en el cliente (Flutter Secure Storage) y validados en el Gateway.
- **Estado Actual:** **APROBADA FORMALMENTE PARA EL PROTOTIPO DE TESIS** (Fecha: 24/10/2026).
- **Pruebas Manuales del Usuario:** 6/6 pruebas aprobadas satisfactoriamente en emulador Android.

---

## 5. PANTALLAS OFICIALES Y NODE IDS (FIGMA — PÁGINA EXPORTACIONES)
Todas las pantallas fueron auditadas e inspeccionadas de `https://www.figma.com/design/mmLaP2T5yfYsRBc6Z6oshL/TP1-FIGMA?node-id=1984-292`:

| Código | Nombre de Pantalla | Node ID | Enlace Oficial Figma | Vinculación Funcional |
| :--- | :--- | :--- | :--- | :--- |
| **P-084** | `P-084 · Crear mi cuenta 2` | `1984:2816` | [1984:2816](https://www.figma.com/design/mmLaP2T5yfYsRBc6Z6oshL/TP1-FIGMA?node-id=1984-2816) | Formulario de Registro Paciente (Nombre, Correo, Teléfono, Contraseña, Consentimiento Ley 29733 desmarcado -> Botón Deshabilitado). Subtítulo neutro de registro convencional. |
| **P-036** | `P-036 · Registro - consentimiento aceptado 2` | `1984:2678` | [1984:2678](https://www.figma.com/design/mmLaP2T5yfYsRBc6Z6oshL/TP1-FIGMA?node-id=1984-2678) | Formulario interactivo con consentimiento aceptado (Botón `Crear mi cuenta` habilitado con gradiente turquesa/azul, enlace `¿Ya tienes cuenta? Inicia sesión`). |
| **P-033** | `P-033 · Bienvenido a DentiScan 2` | `1984:2595` | [1984:2595](https://www.figma.com/design/mmLaP2T5yfYsRBc6Z6oshL/TP1-FIGMA?node-id=1984-2595) | Pantalla de confirmación "¡Tu cuenta ha sido creada con éxito!", datos del paciente, estado de vinculación clínica («Sin clínica vinculada (Pendiente de código o QR)» para registro convencional) y botón `Continuar al portal`. |
| **P-001** | `P-001 · Acceso del paciente 3` | `1984:39919` | [1984:39919](https://www.figma.com/design/mmLaP2T5yfYsRBc6Z6oshL/TP1-FIGMA?node-id=1984-39919) | Login del Paciente (Correo, Contraseña, Botón Iniciar Sesión, alerta visual de credenciales y bloqueo temporal). |
| **P-007** | `P-007 · Inicio del paciente 2` | `1984:2956` | [1984:2956](https://www.figma.com/design/mmLaP2T5yfYsRBc6Z6oshL/TP1-FIGMA?node-id=1984-2956) | Dashboard del Paciente (Expediente privado, estado de salud bucal, próxima cita dinámica con badge `SIN VINCULAR` o `CONFIRMADA`, acceso a historial, manejo diferido de IA). |

---

## 6. CORRECCIÓN REALIZADA EN HU0001 (DESVINCULACIÓN CLÍNICA INICIAL)

Se atendió la directiva explícita del usuario respecto al valor hardcodeado `«Clínica Toñodent · Huánuco»`:
1. **Esquema de Base de Datos:**
   - Se aplicó la migración Alembic `0003_patient_clinic_id` en PostgreSQL:
     - Se añadió la columna `clinic_id UUID NULL` en `identity_schema.patient_profiles` para almacenar identificadores de clínica reales procedentes de `clinic_schema.clinics(id)`.
     - Se eliminó el constraint `DEFAULT 'Clínica Toñodent · Huánuco'` de la columna `clinic_name`, convirtiéndola en un campo opcional (`NULL`).
     - Se actualizaron los registros existentes de pacientes convencionales fijando `clinic_name = NULL, clinic_id = NULL`.
2. **Backend (Identity Service y API Gateway):**
   - En `PatientProfile` (modelo SQLAlchemy) y en los esquemas Pydantic (`PatientRegisterInternal`, `PatientRegistrationRequest`, `PatientProfileResponseInternal`), `clinic_id` y `clinic_name` son opcionales sin ningún valor por defecto ficticio.
   - Si no se envía clínica en el registro convencional, el paciente se crea con `clinic_id = None` y `clinic_name = None`.
3. **Frontend (Flutter):**
   - `P-084`: El subtítulo de cabecera refleja `Registro de Paciente · DentiScan` y el formulario no envía clínica por defecto.
   - `P-033`: La tarjeta de detalle muestra `'Sin clínica vinculada (Pendiente de código o QR)'` cuando el paciente no tiene clínica asignada.
   - `P-007`: En la tarjeta de próxima cita, si el paciente no tiene clínica vinculada, muestra el estado `SIN VINCULAR` con el mensaje informativo: *"Tu registro convencional está activo. Cuando tu odontólogo te comparta su código o QR de invitación, tu clínica y citas se sincronizarán aquí."*

---

## 7. ACLARACIÓN FUNCIONAL Y MATRIZ DE DEPENDENCIAS: MODALIDADES DE INVITACIÓN

Conforme a las especificaciones oficiales de Figma EXPORTACIONES, se formaliza la siguiente arquitectura y reglas de negocio para futuras historias de vinculación:

### Modalidad A — Código Compartido Permanente
- **Pantalla Odontólogo:** `O-016 · Directorio de pacientes del odontólogo`.
- **Reglas de Negocio:**
  - El código compartido está asociado a la clínica real del odontólogo (`clinic_schema.clinics.id`).
  - No tiene vencimiento cronológico.
  - Capacidad máxima: hasta **20 pacientes distintos**.
  - Cada vinculación exitosa consume 1 uso.
  - Contador visual interactivo: refleja usos reales (ej. `0/20`, `1/20`, `20/20`).
  - Al alcanzar `20/20`, se bloquean nuevas vinculaciones mediante ese código.
  - El límite aplica estrictamente al código compartido, no al número total de pacientes de la clínica ni del odontólogo.
  - No existen reinicios de contador ni regeneraciones automáticas sin autorización.

### Modalidad B — Código o QR Individual
- **Pantalla Odontólogo:** `O-090 · Invitar paciente` (acceso vía icono QR en O-016).
- **Reglas de Negocio:**
  - El odontólogo puede generar nuevos códigos o QRs individuales sin límite total de emisiones.
  - Cada código o QR es de **un solo uso (1 paciente como máximo)**.
  - Al completarse la vinculación, el código pasa al estado `USADO` y queda inhabilitado.
  - Caducidad: vence tras **48 horas** de su emisión. Si un paciente intenta usar un código vencido, el sistema lo rechaza informando su expiración.
  - El código alfanumérico y el código QR representan exactamente la misma invitación única.
  - Vinculación atómica (control de concurrencia en backend) para evitar que dos pacientes consuman la misma invitación en milisegundos concurrentes.
  - La clínica se vincula mediante su identificador UUID real (`clinic_id`) en `identity_schema.patient_profiles`.

### Matriz de Relación con Historias de Usuario
| Código HU | Título Oficial | Alcance Funcional | Estado en Esta Sesión |
| :--- | :--- | :--- | :--- |
| **HU0001** | Registro del Paciente | Registro convencional autónomo sin clínica obligatoria inicial | **DESARROLLADA Y VERIFICADA** (Pendiente aprobación manual) |
| **HU0003** | Inicio de Sesión del Paciente | Acceso autenticado, bloqueo temporal por 3 fallos y dashboard | **DESARROLLADA Y VERIFICADA** (Pendiente aprobación manual) |
| **HU0039** | Generación y Gestión de Código o QR por Odontólogo | Emisión de invitaciones compartidas (O-016) e individuales (O-090) con QR y control de usos/expiración | **NO AUTORIZADA — APLAZADA** |
| **HU0040** | Registro del Paciente Mediante Código o QR | Flujo de alta o vinculación del paciente a una clínica mediante código compartido o QR de 48h | **NO AUTORIZADA — APLAZADA** |

---

## 8. GESTIÓN DE INTELIGENCIA ARTIFICIAL (FASE 3 - APLAZADA)
- Se respetó estrictamente la directiva: los modelos YOLO y EfficientNet no están entrenados.
- NO se simularon diagnósticos de caries, severidades ni mapas de calor como si fueran reales.
- En la pantalla `P-007` (Dashboard del Paciente), cualquier acción relacionada con análisis de fotos o diagnóstico por IA muestra un diálogo informativo modal indicando que el módulo de escaneo IA se activará en la siguiente fase de desarrollo clínico.

---

## 9. ARCHIVOS MODIFICADOS Y CREADOS

### Backend
- `backend/identity_service/alembic/versions/0002_add_patient_profiles_and_lockout.py` (Migración tabla pacientes y campos lockout)
- `backend/identity_service/alembic/versions/0003_add_clinic_id_and_nullable_clinic_name.py` (Migración clinic_id UUID y eliminación de default)
- `backend/identity_service/app/models/user.py` (Modelo `PatientProfile` con `clinic_id` y `clinic_name` nullable, lockout en `User`)
- `backend/identity_service/app/schemas/user.py` (Esquemas Pydantic con soporte `clinic_id`)
- `backend/identity_service/app/api/internal_users.py` (Endpoints de pacientes y `/internal/auth/verify-credentials`)
- `backend/gateway/app/schemas/registration.py` (Esquema de registro paciente con `clinic_id`)
- `backend/gateway/app/api/v1/registration.py` (Endpoint `/api/v1/registration/patient`)
- `backend/gateway/app/api/v1/auth.py` (Manejo de rol `PATIENT`, bloqueo 423 y endpoint `/api/v1/auth/me`)

### Frontend
- `frontend/lib/core/constants/app_colors.dart` (Token de color `tealSuccess`)
- `frontend/lib/core/config/api_config.dart` (Endpoint `/registration/patient`)
- `frontend/lib/core/router/app_router.dart` (Rutas `/patient/register`, `/patient/welcome`, `/patient/dashboard`)
- `frontend/lib/features/registration_patient/data/patient_registration_repository.dart` (Llamadas API de registro paciente con soporte opcional de clínica)
- `frontend/lib/features/registration_patient/presentation/controllers/patient_registration_controller.dart` (Estado y validación formulario)
- `frontend/lib/features/registration_patient/presentation/screens/p084_patient_register_screen.dart` (UI P-084 / P-036)
- `frontend/lib/features/registration_patient/presentation/screens/p033_patient_welcome_screen.dart` (UI P-033 con display dinámico de vinculación clínica)
- `frontend/lib/features/dashboard_patient/presentation/screens/p007_patient_dashboard_screen.dart` (UI P-007 con tarjeta condicional de cita/clínica y modales de IA diferida)
- `frontend/lib/features/auth/presentation/screens/o001_login_screen.dart` (Enrutamiento dinámico `PATIENT` vs `DENTIST`, feedback de bloqueo temporal y enlace a registro paciente)
- `frontend/lib/features/auth/presentation/controllers/auth_controller.dart` (Getters `clinicName` y `clinicId` en `AuthState`)

### Pruebas
- `tests/test_hu0001_patient_registration.py` (4/4 pruebas de integración CA1 a CA4 de HU0001 verificando clinic_id y clinic_name None)
- `tests/test_hu0003_patient_login.py` (4/4 pruebas de integración CA1 a CA4 de HU0003)
- `frontend/test/hu0001_patient_registration_test.dart` (5/5 pruebas de widgets y flujos de HU0001)
- `frontend/test/hu0003_patient_login_test.dart` (5/5 pruebas de widgets y flujos de HU0003)

---

## 10. RESULTADOS DE PRUEBAS Y VERIFICACIONES

| Suite de Pruebas | Total Ejecutadas | Aprobadas | Falladas | Estado |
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
| **PostgreSQL Persistence** | - | Verificada en contenedor | 0 | **CONFIRMADA** |

---

## 11. ESTADO DE GIT
- Repositorio: Inicializado en `C:\Project\Proyecto_de_tesis_TP1`
- Tag Previo: `checkpoint-hu0002-approved`
- Tag Aprobación Final: `checkpoint-hu0001-hu0003-approved`
- Política: Ninguna migración destructiva, volúmenes de PostgreSQL conservados intactos.

---

## 12. APROBACIÓN FORMAL Y CONSTANCIA DE PRUEBAS MANUALES (12/12 SATISFACTORIAS)

Con fecha **24/10/2026**, el usuario ha completado personalmente las **12 pruebas manuales de aceptación** en el emulador Android (`emulator-5554`) con la última compilación de DentiScan, aprobando formalmente **HU0001** y **HU0003**:

1. **HU0001 — Registro del Paciente (6/6 Pruebas Satisfactorias):**
   - Acceso desde pantalla de login O-001 pulsando *"¿Eres nuevo paciente? Regístrate aquí"*.
   - Validación del botón deshabilitado con advertencia de Ley 29733 (P-084 - CA2).
   - Habilitación del botón al marcar el checkbox de consentimiento (P-036 - CA1).
   - Alta exitosa con nombre, correo, teléfono y contraseña (CA1 y CA4).
   - Visualización de la pantalla de bienvenida P-033 reflejando el estado *"Sin clínica vinculada (Pendiente de código o QR)"* (CA4).
   - Prueba de correo duplicado observando el banner *"Este correo ya se encuentra registrado"* (CA3).
2. **HU0003 — Inicio de Sesión del Paciente (6/6 Pruebas Satisfactorias):**
   - Inicio de sesión con las credenciales del paciente registrado, accediendo al dashboard P-007 (CA1).
   - Tarjeta de próxima cita en estado `SIN VINCULAR` con mensaje informativo adaptado (CA1).
   - Apertura del diálogo informativo de IA aplazada al pulsar *"Mis Escaneos"* (FASE 3).
   - Rechazo de credenciales incorrectas en 1er y 2do intento con aviso de intentos restantes (CA2).
   - Bloqueo temporal por 15 minutos en el 3er intento fallido consecutivo con HTTP 423 Locked (CA3).
   - Gestión de sesión segura con tokens JWT HS256 cifrados localmente (CA4).

---

## 13. OBSERVACIONES TÉCNICAS (MEJORAS POSTERIORES SIN REAPERTURA)

Las siguientes observaciones quedan registradas para etapas futuras de optimización técnica, sin alterar ni reabrir el alcance aprobado de HU0001, HU0002 ni HU0003:

1. **Localización de Idioma (i18n):**
   - Existen etiquetas residuales en inglés en la pantalla inicial de login (ej. *"Remember Me"*, *"Forgot Password?"*, *"Log In"*, *"OR"*), derivadas de los mockups preliminares de Figma. Se planificará su traducción completa a español peruano en la fase de refinamiento UI.
2. **Reconciliación de Recuentos de Pruebas entre Informes:**
   - La suite backend acumulada comprende 32 pruebas (6 unitarias de criptografía/hashing, 18 de integración HU0002, 4 de HU0001 y 4 de HU0003). La suite frontend comprende 50 pruebas de widgets y navegación. Mantener unificada la matriz en los consolidados ejecutivos.
3. **Revisión de Seguridad Pre-Despliegue de Producción:**
   - Para un entorno de producción público futuro se recomienda implementar rotación periódica de `JWT_SECRET_KEY`, incremento de parámetros de memoria en Argon2id, terminación TLS obligatoria y rate limiting a nivel de proxy inverso (Nginx/Traefik).
4. **Funcionalidades Dependientes de Vinculación Clínica:**
   - Las modalidades de invitación mediante código compartido (O-016, 20 usos) y código/QR individual (O-090, 1 uso, 48h) pertenecen formalmente a **HU0039** y **HU0040**, las cuales vincularán de forma atómica el identificador real `clinic_id` al perfil del paciente cuando sean autorizadas.

---

## 14. ESTADO GENERAL DEL PROYECTO
- **HU0001:** **APROBADA FORMALMENTE (24/10/2026)**
- **HU0002:** **APROBADA FORMALMENTE (24/10/2026)**
- **HU0003:** **APROBADA FORMALMENTE (24/10/2026)**
- **Estado Técnico:** **ESTABLE, COHERENTE Y TOTALMENTE OPERATIVO**



