# DENTISCAN — INFORME TÉCNICO Y AUDITORÍA FINAL
## CHECKPOINT C: IMPLEMENTACIÓN DEL BACKEND DE HU0002 (REGISTRO DEL ODONTÓLOGO)

---

### 1. RESUMEN EJECUTIVO Y ESTADO GENERAL

El Checkpoint C ha culminado con la implementación funcional, persistente y desacoplada del flujo de registro del odontólogo (HU0002) y la autenticación sobre una arquitectura de microservicios.

- **Stack Tecnológico:** FastAPI, PostgreSQL 16 (5 esquemas independientes), SQLAlchemy 2.0, Alembic, Argon2id, PyJWT, Docker Compose.
- **Microservicios Activos:** `dentiscan-gateway`, `dentiscan-identity`, `dentiscan-professional`, `dentiscan-clinic`, `dentiscan-subscription`, `dentiscan-postgres`.
- **Estado de Contenedores:** Todos en ejecución continua y estado `Up (healthy)`.
- **Pruebas Automatizadas:** 13 pruebas aprobadas con Pytest (6 unitarias y 7 de integración extremo a extremo contra PostgreSQL y contenedores Docker en vivo) con 0 fallos y 0 advertencias.
- **Frontend Flutter:** No modificado. Permanece intacto en `frontend/` listo para el Checkpoint D.

---

### 2. ARCHIVOS IMPLEMENTADOS Y MODIFICADOS

#### A. Documentación y Especificación
- `docs/historias_usuario/HU0002_Criterios_Aceptacion.md`: Ordenamiento de los 4 escenarios de aceptación oficiales del Excel (filas 8–11).
- `docs/checkpoints/Checkpoint_C_HU0002_Backend.md`: Documento de auditoría y entrega final del Checkpoint C.

#### B. API Gateway y Coordinador de Saga (`backend/gateway/`)
- `app/models/saga.py`: Modelo `RegistrationSaga` en `saga_schema` con huella digital SHA256 (`request_fingerprint_sha256`), estado de máquina de estados (`PENDING`, `COMPLETED`, `FAILED`, `COMPENSATING`) y payloads sanitizados con contraseña enmascarada (`[REDACTED]`).
- `app/schemas/registration.py`: Schemas Pydantic para registro multipart, subida de documentos y login.
- `app/services/saga.py`: Orquestador de la Saga distribuida en 5 fases secuenciales con manejo de idempotencia (`Idempotency-Key`) y compensación inversa ante errores.
- `app/api/v1/registration.py`: Endpoints públicos `POST /api/v1/registration/dentist` y `GET /api/v1/registration/status/{idempotency_key}`.
- `app/api/v1/auth.py`: Endpoints públicos `POST /api/v1/auth/login` y `GET /api/v1/auth/me`.
- `app/core/security.py`: Validación de tokens Bearer JWT en el Gateway.
- `app/main.py`: Configuración CORS, inclusión de routers y health check profundo (`/health`).
- `alembic/versions/0001_initial_saga_schema.py`: Migración DDL para `saga_schema.registration_sagas`.
- `requirements.txt`: Dependencias con `email-validator>=2.1.0`.

#### C. Identity Service (`backend/identity_service/`)
- `app/models/user.py`: Modelos `User` y `RefreshToken` en `identity_schema`.
- `app/schemas/user.py`: Schemas Pydantic de usuarios y autenticación.
- `app/core/security.py`: Hashing seguro de contraseñas con Argon2id (`time_cost=3`, `memory_cost=65536`, `parallelism=4`), emisión de access tokens JWT y refresh tokens criptográficos (persistidos únicamente por su hash SHA256).
- `app/core/dependencies.py`: Protección de endpoints internos mediante `X-Internal-Service-Key`.
- `app/api/internal_users.py`: Endpoints internos para creación en estado `PENDING_SETUP`, activación a `ACTIVE`, verificación de credenciales con rechazo de no-activos, y compensación/eliminación idempotente.
- `alembic/versions/0001_initial_identity_schema.py`: Migración DDL para `identity_schema`.
- `requirements.txt`: Inclusión de `argon2-cffi`, `pyjwt`, `email-validator`.

#### D. Professional Service (`backend/professional_service/`)
- `app/models/professional.py`: Modelos `Professional` y `CredentialDocument` en `professional_schema`.
- `app/schemas/professional.py`: Schemas Pydantic de respuesta y metadatos de documentos.
- `app/services/storage.py`: Validación binaria de documentos (máximo 5 MB, comprobación de magic bytes para PDF `%PDF-`, JPEG `\xff\xd8\xff`, PNG `\x89PNG`), cálculo de checksum SHA256, persistencia en volumen `/app/storage/credentials` y eliminación física compensatoria.
- `app/core/dependencies.py`: Protección interna con `X-Internal-Service-Key`.
- `app/api/internal_professionals.py`: Creación de perfiles, validación de formato COP configurable por regex (`COP_VALIDATION_REGEX`), verificación de unicidad, consulta y compensación (limpieza en BD y disco).
- `alembic/versions/0001_initial_professional_schema.py`: Migración DDL para `professional_schema`.

#### E. Clinic Service (`backend/clinic_service/`)
- `app/models/clinic.py`: Modelos `Clinic`, `Schedule` (horarios semanales con soporte para múltiples intervalos por día y días cerrados) y `SpecialSchedule` en `clinic_schema`.
- `app/schemas/clinic.py`: Schemas Pydantic de creación y consulta.
- `app/core/dependencies.py`: Seguridad interna con `X-Internal-Service-Key`.
- `app/api/internal_clinics.py`: Validación de coherencia temporal (hora de apertura anterior a hora de cierre), registro de clínica con coordenadas, consulta y compensación en cascada.
- `alembic/versions/0001_initial_clinic_schema.py`: Migración DDL para `clinic_schema`.

#### F. Subscription Service (`backend/subscription_service/`)
- `app/models/subscription.py`: Modelos `Plan` y `Subscription` en `subscription_schema`.
- `app/schemas/subscription.py`: Schemas Pydantic de planes y suscripciones.
- `app/api/internal_subscriptions.py`: Activación de periodo de prueba TRIAL calculando dinámicamente 6 meses calendario exactos con `dateutil.relativedelta`, consulta de estado y compensación.
- `alembic/versions/0001_initial_subscription_schema.py`: Migración DDL conservada con su definición original de Checkpoint B.
- `alembic/versions/0002_clean_trial_plan_features.py`: Nueva migración incremental que actualiza el plan TRIAL a `features = '{}'::jsonb`, eliminando cualquier límite comercial arbitrario según la regla de HU0002.

#### G. Pruebas y Scripts de Auditoría
- `tests/test_backend_units.py`: Suite de 6 pruebas unitarias.
- `tests/test_hu0002_integration.py`: Suite de 7 pruebas de integración extremo a extremo.
- `scripts/verify_db_counts.py`: Script de consulta de estado de sagas y tablas sin exposición de secretos.
- `scripts/audit_live_hu0002_flow.py`: Script de auditoría de los 10 pasos en vivo.

---

### 3. ENDPOINTS Y CONTRATOS API

| Servicio | Método | Ruta | Acceso | Contrato / Propósito |
| :--- | :--- | :--- | :--- | :--- |
| **Gateway** | `POST` | `/api/v1/registration/dentist` | Público | Formulario multipart (`email`, `password`, `first_name`, `last_name`, `cop_number`, `clinic_name`, `clinic_address`, `clinic_latitude`, `clinic_longitude`, `schedules_json`, `credential_file`). Requiere cabecera `Idempotency-Key`. Retorna 201 Created con metadatos consolidados. |
| **Gateway** | `GET` | `/api/v1/registration/status/{idempotency_key}` | Público | Retorna estado de la saga (`PENDING`, `COMPLETED`, `FAILED`), paso actual y mensaje de error si aplica. |
| **Gateway** | `POST` | `/api/v1/auth/login` | Público | JSON (`email`, `password`). Retorna Access Token JWT (HS256), objeto de usuario, suscripción y booleano `dashboard_access_allowed`. |
| **Gateway** | `GET` | `/api/v1/auth/me` | Bearer Token | Retorna perfil consolidado: `user`, `professional`, `clinic`, `subscription`. |
| **Gateway** | `GET` | `/health` | Público | Monitoreo profundo de salud de PostgreSQL y los 4 microservicios internos. |
| **Identity** | `POST` | `/internal/users` | Interno | Crea cuenta con contraseña en hash Argon2id en estado `PENDING_SETUP`. |
| **Identity** | `PATCH` | `/internal/users/{id}/status` | Interno | Actualiza estado a `ACTIVE` al finalizar la saga. |
| **Identity** | `POST` | `/internal/auth/verify-credentials` | Interno | Verifica hash Argon2id y rechaza cuentas que no estén `ACTIVE`. Genera JWT y refresh token persistido por hash. |
| **Identity** | `DELETE` | `/internal/users/{id}` | Interno | Compensación: elimina usuario de forma idempotente ante fallos posteriores. |
| **Professional** | `POST` | `/internal/professionals` | Interno | Valida formato COP con regex, valida duplicados, valida magic bytes y tamaño del archivo (<= 5 MB) y lo guarda en disco persistente. |
| **Professional** | `DELETE` | `/internal/professionals/{id}` | Interno | Compensación: elimina registro en BD y remueve físicamente el archivo del volumen. |
| **Clinic** | `POST` | `/internal/clinics` | Interno | Valida que apertura < cierre en turnos activos, persiste clínica, coordenadas y horarios semanales con intervalos. |
| **Clinic** | `DELETE` | `/internal/clinics/{id}` | Interno | Compensación: elimina clínica y horarios asociados en cascada. |
| **Subscription** | `POST` | `/internal/subscriptions/trial` | Interno | Activa suscripción TRIAL con inicio hoy y fin en `hoy + relativedelta(months=6)`. |
| **Subscription** | `GET` | `/internal/subscriptions/by-user/{user_id}` | Interno | Retorna suscripción, cálculo de días/meses restantes y `is_active`. |
| **Subscription** | `DELETE` | `/internal/subscriptions/{id}` | Interno | Compensación: elimina suscripción de forma idempotente. |

---

### 4. RESULTADOS DE PRUEBAS AUTOMATIZADAS (PYTEST)

Resultado de la ejecución de `pytest -v tests/`:

```text
============================= test session starts =============================
platform win32 -- Python 3.10.11, pytest-9.1.1, pluggy-1.7.0 -- C:\Users\bruce\AppData\Local\Programs\Python\Python310\python.exe
cachedir: .pytest_cache
rootdir: C:\Project\Proyecto_de_tesis_TP1
plugins: anyio-4.14.2
collecting ... collected 13 items

tests/test_backend_units.py::test_argon2id_hashing PASSED                [  7%]
tests/test_backend_units.py::test_jwt_access_token PASSED                [ 15%]
tests/test_backend_units.py::test_cop_regex_validation PASSED            [ 23%]
tests/test_backend_units.py::test_storage_magic_bytes_detection PASSED   [ 30%]
tests/test_backend_units.py::test_six_calendar_months_calculation PASSED [ 38%]
tests/test_backend_units.py::test_request_fingerprint_sha256 PASSED      [ 46%]
tests/test_hu0002_integration.py::test_01_gateway_health PASSED          [ 53%]
tests/test_hu0002_integration.py::test_02_registration_successful_ca1 PASSED [ 61%]
tests/test_hu0002_integration.py::test_03_cop_validation_ca2 PASSED      [ 69%]
tests/test_hu0002_integration.py::test_04_clinic_data_and_schedules_ca3 PASSED [ 76%]
tests/test_hu0002_integration.py::test_05_subsequent_access_ca4 PASSED   [ 84%]
tests/test_hu0002_integration.py::test_06_idempotency_mismatch_and_status PASSED [ 92%]
tests/test_hu0002_integration.py::test_07_saga_compensation_on_clinic_failure PASSED [100%]

============================= 13 passed in 2.13s ==============================
```

#### Clasificación Técnica de las Pruebas:
1. **Pruebas Unitarias Aisladas (6 pruebas):**
   - `test_argon2id_hashing`: Comprueba hashing y verificación con Argon2id, y rechazo de contraseña incorrecta.
   - `test_jwt_access_token`: Comprueba firma HS256, expiración y rechazo por firma alterada.
   - `test_cop_regex_validation`: Comprueba regex configurable contra formatos válidos (4 a 6 dígitos) y formatos inválidos (`MED-849201`, `123`, `ABC45`, etc.).
   - `test_storage_magic_bytes_detection`: Comprueba detección binaria de PDF (`%PDF-`), JPEG (`\xff\xd8\xff`) y PNG (`\x89PNG`), y bloqueo de ejecutables disfrazados.
   - `test_six_calendar_months_calculation`: Comprueba suma de 6 meses calendario exactos con `relativedelta`, bisiestos y fin de mes.
   - `test_request_fingerprint_sha256`: Comprueba que la huella SHA256 sea determinista e insensible a espacios en blanco.

2. **Pruebas de Integración de Servicios y E2E de API con PostgreSQL Real (7 pruebas):**
   - `test_01_gateway_health`: Comprueba conectividad real del Gateway con PostgreSQL y con los 4 microservicios.
   - `test_02_registration_successful_ca1`: Ejecuta la Saga completa de registro de extremo a extremo, persistiendo filas en `saga_schema`, `identity_schema`, `professional_schema`, `clinic_schema` y `subscription_schema`, subiendo un archivo PDF al volumen y activando el plan TRIAL de 6 meses.
   - `test_03_cop_validation_ca2`: Valida rechazo 422 por formato y rechazo 409 por COP duplicado consultando PostgreSQL.
   - `test_04_clinic_data_and_schedules_ca3`: Valida obligatoriedad de nombre y dirección y coherencia de horarios.
   - `test_05_subsequent_access_ca4`: Autentica vía HTTP en `/api/v1/auth/login`, verifica emisión de JWT, consulta `/api/v1/auth/me` y confirma que `dashboard_access_allowed: True` está condicionado a la suscripción activa.
   - `test_06_idempotency_mismatch_and_status`: Comprueba que enviar la misma clave con distinto payload responde 422, y consulta el estado en `saga_schema`.
   - `test_07_saga_compensation_on_clinic_failure`: Fuerza un fallo en el paso 3 (clínica con hora apertura > hora cierre) y comprueba que la Saga ejecuta el rollback inverso, eliminando el usuario y perfil en BD y marcando la saga como `FAILED`.

*(Nota: Ninguna de estas pruebas involucra Flutter; corresponden estrictamente al backend y la API REST).*

---

### 5. HISTORIAL Y AUDITORÍA DE MIGRACIONES ALEMBIC

#### Análisis de la migración `0001_initial_subscription_schema.py`:
- En el Checkpoint B se creó `0001_initial_subs` incluyendo la creación de tablas `plans` y `subscriptions` y un seed inicial con `{"max_patients": 50, "ai_radiograph_analysis": true}`.
- Durante el Checkpoint C, para cumplir la instrucción de no inventar límites comerciales, se restauró la integridad histórica de `0001_initial_subscription_schema.py`.
- Se creó formalmente la migración incremental:
  `0002_clean_trial_plan_features.py` con `down_revision = "0001_initial_subs"`, la cual ejecuta:
  ```sql
  UPDATE subscription_schema.plans SET features = '{}'::jsonb WHERE code = 'TRIAL';
  ```
- Se aplicó `alembic upgrade head` en `subscription-service`. La tabla `subscription_schema.plans` ahora contiene `features: {}`.
- **Prueba en entorno limpio y aislado:** Se levantó un contenedor PostgreSQL temporal (`dentiscan-audit-pg`) con volumen independiente, ejecutando `01_init.sh` y `alembic upgrade head` para los 5 microservicios. Todas las migraciones (0001 para identity, prof, clinic, saga; y 0001 + 0002 para subscription) se aplicaron consecutivamente sin errores.
- **Integridad de datos preexistentes:** La base de datos principal `dentiscan_pgdata` conservó intactos todos los registros de sagas y usuarios previamente creados.

---

### 6. VALIDACIÓN EN VIVO DEL FLUJO HU0002 (10 PASOS)

Ejecución del script `scripts/audit_live_hu0002_flow.py` con HTTP y verificación directa en PostgreSQL:

1. **Creación de Odontólogo Válido:** Cuenta creada con UUID `f57bc1d9-2335-452c-b913-45995e5c81ad`.
2. **Datos Profesionales:** Perfil creado con UUID `0dde74a6-366a-4345-8bcd-8d025da1ba12`, COP `38871` y documento `certificado_cop_audit.pdf` almacenado en `/app/storage/credentials`.
3. **Clínica y Horarios:** Clínica `Centro Odontológico Valdivia` creada con UUID `6b248b24-e801-4cb9-a130-73b97217db14`, coordenadas `(-9.9285, -76.2398)` y 4 intervalos semanales persistidos.
4. **Suscripción TRIAL:** Activada con UUID `c3f2ff6e-ce83-4e94-bfe0-af88312d2179`, vigente desde `2026-10-23` hasta `2027-04-23` (6 meses calendario exactos) y `features: {}`.
5. **Estado de Cuenta:** Confirmada en `ACTIVE` en `identity_schema.users`.
6. **Inicio de Sesión:** `POST /api/v1/auth/login` emite JWT válido y retorna `dashboard_access_allowed: True`.
7. **Consulta de Perfil:** `GET /api/v1/auth/me` con Bearer Token recupera perfil consolidado con odontólogo, clínica y plan activo.
8. **Rechazo de COP Inválido:** Petición con COP `MED-849201` rechazada con HTTP 422: `"El número de colegiatura COP 'MED-849201' no tiene un formato válido (debe contener entre 4 y 6 dígitos numéricos)"`.
9. **Idempotencia:** Envío repetido con la misma `Idempotency-Key` devuelve la respuesta idéntica en caché sin insertar filas duplicadas en PostgreSQL.
10. **Compensación Distribuida:** Petición con horario inválido (apertura 19:00 > cierre 08:00) es capturada en el paso 3 con HTTP 400. La Saga ejecuta compensación en orden inverso, elimina el usuario de `identity_schema.users` (comprobado: `Compensated User in DB: None`) y marca la saga como `FAILED`.

---

### 7. REVISIÓN DE SEGURIDAD

- **Propietario de Credenciales:** `identity-service` es el único microservicio con la lógica de hashing y verificación Argon2id. Ningún otro servicio maneja contraseñas en crudo.
- **Sin Contraseñas en Texto Claro:** Las contraseñas en `identity_schema.users` se almacenan en formato `$argon2id$v=19$m=65536,t=3,p=4$...`. En la tabla de la saga (`saga_schema.registration_sagas`), el campo `sanitized_request_payload` almacena explícitamente `"password": "[REDACTED]"`.
- **Autorización Inter-Servicios:** Todos los endpoints bajo `/internal/*` están protegidos mediante la cabecera `X-Internal-Service-Key`. Peticiones no autorizadas son rechazadas con HTTP 401.
- **Aislamiento de Archivos:** El directorio `/app/storage/credentials` reside en el volumen privado `dentiscan_credentials_data` de Docker y no está expuesto públicamente a través de ningún endpoint estático.
- **Aislamiento de Base de Datos:** Cada servicio posee su propio usuario PostgreSQL (`gateway_user`, `identity_user`, `prof_user`, `clinic_user`, `subs_user`) con permisos restringidos exclusivamente a su esquema correspondiente.
- **Compensación Segura:** Las acciones de compensación invocan rutas `DELETE` parametrizadas por UUID específico, eliminando únicamente los registros creados durante esa ejecución fallida sin afectar datos preexistentes.

---

### 8. ESTADO DE LOS CONTENEDORES DOCKER

Estado reportado por `docker compose --env-file .env.local ps`:

| Contenedor | Imagen | Servicio | Estado | Puertos |
| :--- | :--- | :--- | :--- | :--- |
| `dentiscan-postgres` | `postgres:16-alpine` | `postgres` | Up (healthy) | `5432/tcp` (red interna) |
| `dentiscan-identity` | `dentiscan-stack-identity-service` | `identity-service` | Up (healthy) | Interno (`8001`) |
| `dentiscan-professional` | `dentiscan-stack-professional-service` | `professional-service` | Up (healthy) | Interno (`8002`) |
| `dentiscan-clinic` | `dentiscan-stack-clinic-service` | `clinic-service` | Up (healthy) | Interno (`8003`) |
| `dentiscan-subscription` | `dentiscan-stack-subscription-service` | `subscription-service` | Up (healthy) | Interno (`8004`) |
| `dentiscan-gateway` | `dentiscan-stack-gateway` | `gateway` | Up (healthy) | `0.0.0.0:8000->8000/tcp` |

---

### 9. MATRIZ DE CUMPLIMIENTO DE CRITERIOS DE ACEPTACIÓN (HU0002)

| Criterio Original (Excel Filas 8–11) | Escenario HU0002 | Estado | Evidencia de Cumplimiento |
| :--- | :--- | :--- | :--- |
| **Criterio 1: Registro exitoso** | Escenario 1: Registro exitoso | **CUMPLIDO** | Se crea cuenta de odontólogo, perfil profesional con archivo de credenciales validado, clínica con horarios, y se activa el periodo de prueba TRIAL por 6 meses calendario exactos. Estado final de la cuenta: `ACTIVE`. |
| **Criterio 2: Validación COP** | Escenario 2: Validación COP | **CUMPLIDO** | Validación mediante regex configurable (`^[0-9]{4,6}$`). Rechaza con HTTP 422 formatos incorrectos (`MED-849201`, `123`, etc.). Rechaza con HTTP 409 números de COP duplicados. |
| **Criterio 3: Datos de clínica** | Escenario 3: Datos de clínica | **CUMPLIDO** | Exige nombre y dirección. Almacena coordenadas geográficas y horarios semanales con soporte para múltiples intervalos por día y días cerrados. Asociado unívocamente al profesional. |
| **Criterio 4: Acceso posterior** | Escenario 4: Acceso posterior | **CUMPLIDO** | Endpoint `POST /api/v1/auth/login` verifica credenciales con Argon2id, genera JWT y evalúa `dashboard_access_allowed: True` condicionado a la vigencia de la suscripción. Endpoint `GET /api/v1/auth/me` entrega el perfil consolidado al odontólogo autenticado. |

---

### 10. PROBLEMAS ENCONTRADOS Y RESOLUCIONES

1. **Dependencia `email-validator`:** Pydantic `EmailStr` requería el paquete `email-validator>=2.1.0`. Se incorporó en `requirements.txt` de Gateway e Identity Service y se reconstruyeron las imágenes.
2. **Advertencias de longitud de clave HMAC:** Se ajustaron las claves de prueba en tests unitarios a más de 32 bytes (`256 bits`), alcanzando 0 advertencias de Pytest.
3. **Integridad de Migraciones en `subscription_service`:** Se restauró la migración `0001` a su estado original de Checkpoint B y se creó formalmente la migración `0002_clean_trial_plan_features.py` para limpiar el plan TRIAL en PostgreSQL sin alterar el historial previo.

---

### 11. LIMITACIONES PENDIENTES Y PASOS FUTUROS

1. **Validación COP:** Es de formato sintáctico y unicidad local (provisional). No realiza verificación en línea contra el Colegio Odontológico del Perú al ser un servicio externo no provisto.
2. **Paso al Checkpoint D:** El backend se encuentra completamente probado y a la espera de la autorización explícita para comenzar el Checkpoint D (Conexión e Integración de las Pantallas Flutter de EXPORTACIONES con el Backend).
