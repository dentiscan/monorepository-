# INFORME DE INCIDENCIA CRÍTICA — HU0002
## Resolución Definitiva: Error HTTP 500 al Crear Cuenta de Odontólogo desde Android

- **Proyecto:** DentiScan — Sistema de Teledentistería y Diagnóstico Asistido por IA
- **Historia de Usuario:** HU0002 — Registro e Inicio de Sesión del Odontólogo
- **Fecha de Cierre de Incidencia:** 24 de Octubre de 2026
- **Estado de Incidencia:** **RESUELTA Y VERIFICADA EN EMULADOR ANDROID Y POSTGRESQL**
- **Archivo de Reporte:** `docs/checkpoints/HU0002_Incidencia_HTTP500_Registro.md`

---

## 1. DESCRIPCIÓN DEL DEFECTO

Durante la prueba manual en el emulador Android de la pantalla **O-015 (Registro del Odontólogo)**, tras completar los campos del profesional, confirmar la ubicación de la clínica en el mapa (**O-029**), configurar los horarios semanales y fechas especiales, adjuntar el documento de colegiatura profesional (PDF) y marcar la casilla de consentimiento de datos personales (Ley N.° 29733), el usuario presionó el botón **«Crear Cuenta de Odontólogo»**.

La aplicación falló de forma crítica mostrando una pantalla roja de error de Flutter (*Red Screen of Death*) con una excepción de Dio:

```text
DioException [bad response]: The request returned an invalid status code of 500.
Server error - the server failed to fulfill an apparently valid request.
```

Este defecto bloqueó por completo el flujo de incorporación de odontólogos al sistema.

---

## 2. CONDICIONES DE REPRODUCCIÓN

1. Desplegar el stack de backend con Docker Compose (`gateway`, `identity-service`, `professional-service`, `clinic-service`, `subscription-service`, `postgres`).
2. Abrir la aplicación DentiScan en el emulador Android (`Pixel 9 Pro XL API 34`).
3. Navegar a **O-015: Registra tu Clínica**.
4. Completar los datos:
   - Nombre: Nombre del odontólogo.
   - Número COP: 5 dígitos válidos.
   - Clínica: Nombre y dirección.
   - Ubicación: Seleccionar y confirmar en el mapa O-029.
   - Horarios de atención: Días de semana y fechas especiales/feriados (ej. 25 de diciembre).
   - Credenciales: Adjuntar un archivo PDF.
   - Marcar el consentimiento de la Ley N.° 29733.
5. Presionar **«Crear Cuenta de Odontólogo»**.
6. **Resultado no deseado:** Petición HTTP rechazada con `HTTP 500 Internal Server Error`, compensación de base de datos rota y pantalla roja en Flutter.

---

## 3. DIAGNÓSTICO DE CAUSA RAÍZ COMPROBADA

A través del análisis detallado de los logs de los contenedores Docker, la inspección de tráfico entre microservicios y la depuración del código fuente, se identificó una cadena de causas raíz interconectadas entre Frontend, Gateway y Microservicios:

```
[Flutter Frontend]
  Enviaba {'date': '2026-12-25'} en SpecialDateItem.toJson()
  (Omitía la clave 'specific_date' esperada por backend)
          │
          ▼
[API Gateway: /api/v1/registration/dentist]
  Parseaba special_schedules_json y lo transfería sin normalizar
          │
          ▼
[Clinic Service: POST /internal/clinics]
  Pydantic validaba contra SpecialScheduleItem:
  'specific_date: date' era requerido.
  Como venía solo 'date', Pydantic arrojó HTTP 422:
  [{'loc': ['body', 'special_schedules', 0, 'specific_date'], 'msg': 'Field required'}]
          │
          ▼
[Saga Coordinator: _compensate()]
  Al recibir status != 201, capturó detail (una lista de diccionarios) y ejecutó:
  saga.error_detail = detail
  self.db.commit()
          │
          💥 CRASH EN POSTGRESQL DRIVER (psycopg2):
  psycopg2.ProgrammingError: can't adapt type 'dict'
  (La columna saga_schema.registration_sagas.error_detail es de tipo TEXT,
   no admite estructuras dict/list de Python sin serialización previa)
          │
          ▼
[FastAPI Unhandled Exception Middleware]
  El fallo en _compensate abortó las llamadas de compensación pendientes,
  enmascaró el error 422 real y devolvió HTTP 500 al cliente.
          │
          ▼
[Flutter UI]
  Falta de bloque try/catch seguro y ausencia de ErrorWidget personalizado
  provocó la pantalla roja con DioException [status code 500].
```

Adicionalmente, se detectaron los siguientes defectos complementarios:
1. **Manejo de Reintentos Idénticos:** Si el usuario reintentaba la petición con la misma `idempotency_key`, el orquestador llamaba a `self.db.add(new_saga)` provocando una violación de unicidad en `registration_sagas_idempotency_key_key`.
2. **Discrepancia en Validación de Contraseñas:** En Frontend se validaba una longitud mínima de 6 caracteres, mientras que `Identity Service` exigía 8 caracteres (`min_length=8`), causando rechazos 422 en contraseñas cortas que antes derivaban en el mismo error 500 por la adaptación de tipos de `psycopg2`.

---

## 4. MICROSERVICIOS Y CAPAS RESPONSABLES

| Componente | Capa | Responsabilidad en la Incidencia |
| :--- | :--- | :--- |
| **API Gateway** | Orquestación / Saga | Guardaba objetos complejos (`dict`/`list`) en la columna `Text` `error_detail` sin formatear; abortaba compensaciones con HTTP 500; no actualizaba sagas en reintentos idénticos. |
| **Frontend (Flutter)** | Dominio / Serialización | `SpecialDateItem.toJson()` no incluía la clave `'specific_date'`, enviando solo `'date'`. |
| **Clinic Service** | API Interna / Esquemas | `SpecialScheduleItem` no contaba con alias o validador para admitir el campo alternativo `'date'`. |
| **Frontend (Flutter)** | Presentación / UI | No contaba con visualización de errores controlados ni `ErrorWidget.builder`, mostrando pantalla roja de Dio. |

---

## 5. ARCHIVOS CORREGIDOS

### 5.1. Backend

1. **`backend/gateway/app/services/saga.py`**
   - Se implementó la función auxiliar `format_error_detail(detail)` para serializar de forma segura cualquier diccionario, lista o string de error antes de asignarlo a `saga.error_detail`.
   - Se blindó el método `_compensate()` con bloques `try/except` individuales para cada paso de compensación, garantizando que el rollback siempre se complete incluso ante fallos de red.
   - Se corrigió la lógica de reintento idempotente: cuando se detecta un reintento con la misma clave y payload idéntico, se reutiliza y actualiza la entidad existente en la base de datos en lugar de hacer `db.add()`.

2. **`backend/gateway/app/api/v1/registration.py`**
   - Se incorporó normalización preventiva en `special_schedules_list`, garantizando la existencia sincronizada de tanto `specific_date` como `date` en cada elemento del JSON.
   - Se agregaron validaciones tempranas con códigos HTTP 422 controlados para contraseña (< 8 caracteres), COP (4-6 dígitos), nombre completo (mínimo nombre y apellido) y datos de clínica.

3. **`backend/clinic_service/app/schemas/clinic.py`**
   - Se añadió un `@model_validator(mode="before")` en `SpecialScheduleItem` para mapear automáticamente el campo `date` a `specific_date` si este último no viene explícito.

### 5.2. Frontend

1. **`frontend/lib/features/registration/domain/registration_state.dart`**
   - Se actualizó `SpecialDateItem.toJson()` para exportar tanto `'specific_date': isoDate` como `'date': isoDate`.
   - Se agregaron campos de error a nivel de atributo en `RegistrationState`: `nameError`, `copError`, `clinicError`, `emailError`, `passwordError` y `lastSubmittedFingerprint`.

2. **`frontend/lib/features/registration/data/registration_repository.dart`**
   - Se limpió la separación de nombres y apellidos evitando valores por defecto arbitrarios y manteniendo fidelidad con el contrato.

3. **`frontend/lib/features/registration/presentation/controllers/registration_controller.dart`**
   - Se implementaron validaciones previas al envío (contraseña >= 8 caracteres, nombre con al menos un apellido, COP de 4 a 6 dígitos numéricos, ubicación confirmada en mapa, consentimiento marcado).
   - Se añadió manejo seguro de excepciones Dio capturando respuestas HTTP 400, 409, 422 y 500, asignando los errores a los campos correspondientes sin propagar excepciones no controladas.
   - Se integró verificación de estado de Saga (`/status/{idempotency_key}`) antes de reportar un fallo en caso de desconexión de red.

4. **`frontend/lib/features/registration/presentation/screens/o015_register_clinic_screen.dart`**
   - Se incorporaron bordes rojos y textos de error debajo de cada campo individual (`_buildFieldError`).
   - Se integró un banner de advertencia/error flotante estilizado encima del botón de envío.
   - Se eliminaron diálogos intrusivos reemplazándolos por `SnackBar` flotantes y preservando en todo momento los datos ya ingresados en el formulario.

5. **`frontend/lib/main.dart`**
   - Se configuró `ErrorWidget.builder` con una tarjeta amigable que muestra el mensaje institucional:
     *«No pudimos completar tu registro. Inténtalo nuevamente o verifica tus datos»*, eliminando por completo cualquier riesgo de pantalla roja en el dispositivo móvil.

---

## 6. PRUEBAS DE REGRESIÓN EJECUTADAS Y RESULTADOS

### 6.1. Pruebas Automatizadas de Backend (`pytest -v tests/`)
Se ejecutaron 24 pruebas unitarias y de integración que validan todos los criterios de aceptación y los escenarios de la incidencia:

```text
tests/test_backend_units.py::test_argon2id_hashing PASSED                [  4%]
tests/test_backend_units.py::test_jwt_access_token PASSED                [  8%]
tests/test_backend_units.py::test_cop_regex_validation PASSED            [ 12%]
tests/test_backend_units.py::test_storage_magic_bytes_detection PASSED   [ 16%]
tests/test_backend_units.py::test_six_calendar_months_calculation PASSED [ 20%]
tests/test_backend_units.py::test_request_fingerprint_sha256 PASSED      [ 25%]
tests/test_hu0002_integration.py::test_01_gateway_health PASSED          [ 29%]
tests/test_hu0002_integration.py::test_02_registration_successful_ca1 PASSED [ 33%]
tests/test_hu0002_integration.py::test_03_cop_validation_ca2 PASSED      [ 37%]
tests/test_hu0002_integration.py::test_04_clinic_data_and_schedules_ca3 PASSED [ 41%]
tests/test_hu0002_integration.py::test_05_subsequent_access_ca4 PASSED   [ 45%]
tests/test_hu0002_integration.py::test_06_idempotency_mismatch_and_status PASSED [ 50%]
tests/test_hu0002_integration.py::test_07_saga_compensation_on_clinic_failure PASSED [ 54%]
tests/test_hu0002_integration.py::test_08_consent_mandatory_validation PASSED [ 58%]
tests/test_hu0002_integration.py::test_09_special_schedules_persistence_and_past_dates PASSED [ 62%]
tests/test_hu0002_integration.py::test_10_special_schedules_duplicate_rejection PASSED [ 66%]
tests/test_hu0002_integration.py::test_11_malformed_pdf_header_only_rejected PASSED [ 70%]
tests/test_hu0002_integration.py::test_12_malformed_pdf_truncated_no_eof_rejected PASSED [ 75%]
tests/test_hu0002_integration.py::test_13_valid_pdf_document_accepted PASSED [ 79%]
tests/test_hu0002_integration.py::test_14_registration_status_public_endpoint_security PASSED [ 83%]
tests/test_hu0002_integration.py::test_15_password_short_rejected_controlled_422_not_500 PASSED [ 87%]
tests/test_hu0002_integration.py::test_16_single_word_name_or_empty_rejected_422 PASSED [ 91%]
tests/test_hu0002_integration.py::test_17_identical_retry_with_same_idempotency_key_succeeds PASSED [ 95%]
tests/test_hu0002_integration.py::test_18_duplicate_email_rejected_409_clean_compensation PASSED [100%]

============================= 24 passed in 3.04s ==============================
```

### 6.2. Pruebas Automatizadas de Frontend (`flutter test`)
Se ejecutaron 40 pruebas de widgets, controladores, validaciones y geocodificación nacional:

```text
00:03 +40: All tests passed!
```

### 6.3. Análisis Estático (`flutter analyze`)
```text
Analyzing frontend...
No issues found! (ran in 31.5s)
```

### 6.4. Compilación e Instalación del APK
- Se generó el paquete debug: `build\app\outputs\flutter-apk\app-debug.apk`
- Se instaló exitosamente en el emulador Android: `adb install -r ...` -> `Success`

---

## 7. PRUEBA REAL EN EL EMULADOR ANDROID

Se ejecutó el flujo completo de registro en el emulador `Pixel 9 Pro XL API 34` con los siguientes datos:
- **Nombre Completo:** `Maria Perez Lopez`
- **Número COP:** `78912`
- **Nombre de la Clínica:** `Clinica Dental Sonrisa`
- **Dirección de la Clínica:** `Jr. Dos de Mayo 450, Huanuco`
- **Ubicación en Mapa (O-029):** Confirmada con geocodificación (-10.0767, -76.6326) y distintivo verde en O-015.
- **Horarios de Atención:** 7 horarios semanales configurados + 2 fechas especiales (Día de Todos los Santos y Navidad).
- **Correo Electrónico:** `maria.perez.hu0002@dentiscan.pe`
- **Contraseña:** `DentiScan2026!#` (15 caracteres, cumple todas las políticas).
- **Credenciales Profesionales:** Archivo PDF válido (`colegiatura_valida.pdf`).
- **Consentimiento:** Casilla Ley N.° 29733 marcada.

### 7.1. Comportamiento Observado
1. Al pulsar **«Crear Cuenta de Odontólogo»**, la aplicación mostró el indicador de carga.
2. La petición HTTP hacia el API Gateway respondió con código `201 Created`.
3. La aplicación navegó suavemente y de inmediato a la pantalla **O-126: Periodo de prueba**:
   - «Mes 1 de 6»
   - «Prueba gratuita restante: 6 meses»
   - «Herramientas: IA, agenda y otros campos habilitados»
4. Al presionar **«Ir a Inicio»**, la aplicación abrió el **Panel Clínico O-005**:
   - Encabezado: «Odontólogo Maria Perez Lopez» / «Clinica Dental Sonrisa».
   - Distintivo: «Plan TRIAL Activo (6 meses)».
   - Acceso habilitado a «Subir Radiografía Panorámica».

---

## 8. EVIDENCIA DE PERSISTENCIA CORRECTA EN POSTGRESQL

Se consultaron directamente las tablas en `dentiscan_db` verificando que las 5 etapas de la Saga se completaron y se persistieron los registros con total integridad referencial:

### 8.1. `identity_schema.users`
```sql
SELECT id, email, role, status, created_at FROM identity_schema.users WHERE email='maria.perez.hu0002@dentiscan.pe';
```
| id | email | role | status | created_at |
| :--- | :--- | :--- | :--- | :--- |
| `db98abba-2575-417a-8a84-4e5eb1b6998b` | `maria.perez.hu0002@dentiscan.pe` | `DENTIST` | `ACTIVE` | `2026-10-24 05:17:14.297905+00` |

### 8.2. `professional_schema.professionals` y `credential_documents`
```sql
SELECT id, cop_number, first_name, last_name, status, consent_version, consent_accepted_at FROM professional_schema.professionals WHERE cop_number='78912';
```
| id | cop_number | first_name | last_name | status | consent_version | consent_accepted_at |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| `319c7071-87ae-4498-805b-3fd80cb0a44c` | `78912` | `Maria` | `Perez Lopez` | `REGISTERED` | `1.0` | `2026-10-24 05:17:14.314593+00` |

```sql
SELECT original_filename, mime_type, file_size_bytes, storage_key, sha256_checksum FROM professional_schema.credential_documents WHERE professional_id='319c7071-87ae-4498-805b-3fd80cb0a44c';
```
| original_filename | mime_type | file_size_bytes | storage_key | sha256_checksum |
| :--- | :--- | :--- | :--- | :--- |
| `colegiatura_valida.pdf` | `application/pdf` | `107` | `7d4fbbbb-bd33-4243-9c67-afa367656459.pdf` | `38a1ca7b0b73e2a9c37383c9a478eb66288f54ec4cf17c79810d2863cbc583de` |

### 8.3. `clinic_schema.clinics`, `schedules` y `special_schedules`
```sql
SELECT id, name, address, latitude, longitude, is_active FROM clinic_schema.clinics WHERE name='Clinica Dental Sonrisa';
```
| id | name | address | latitude | longitude | is_active |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `42edc0ab-9e76-4ff0-998b-6f730cb82a5e` | `Clinica Dental Sonrisa` | `Jr. Dos de Mayo 450, Huanuco` | `-10.0767252` | `-76.6325745` | `true` |

- **Horarios semanales registrados:** 7 registros en `clinic_schema.schedules`.
- **Fechas especiales registradas:** 2 registros en `clinic_schema.special_schedules` (`2026-11-01` y `2026-12-25`).

### 8.4. `subscription_schema.subscriptions`
```sql
SELECT s.id, p.name AS plan_name, s.status, s.start_date, s.end_date FROM subscription_schema.subscriptions s JOIN subscription_schema.plans p ON s.plan_id = p.id WHERE s.user_id='db98abba-2575-417a-8a84-4e5eb1b6998b';
```
| id | plan_name | status | start_date | end_date |
| :--- | :--- | :--- | :--- | :--- |
| `607641ce-d2d8-419c-9ab0-03e0d7cc0468` | `Periodo de Prueba Profesional` | `TRIAL` | `2026-10-24 05:17:14.349999+00` | `2027-04-24 05:17:14.349999+00` |

### 8.5. `saga_schema.registration_sagas`
```sql
SELECT idempotency_key, current_step, status, user_id, professional_id, clinic_id, subscription_id, error_detail FROM saga_schema.registration_sagas WHERE user_id='db98abba-2575-417a-8a84-4e5eb1b6998b';
```
| idempotency_key | current_step | status | user_id | professional_id | clinic_id | subscription_id | error_detail |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| `aa1c9396-ebef-465b-9a3d-b3ecad99b9b8` | `USER_ACTIVATED` | **`COMPLETED`** | `db98abba-...` | `319c7071-...` | `42edc0ab-...` | `607641ce-...` | *NULL* |

---

## 9. CAPTURAS DEL RESULTADO EN EL EMULADOR ANDROID

Las capturas obtenidas directamente del emulador Android durante la verificación final se encuentran resguardadas en `docs/checkpoints/screenshots_hu0002_incidencia/`:

1. **`01_o015_form_ready.png`**: Pantalla O-015 con todos los datos ingresados, ubicación confirmada en el mapa con badge verde, PDF válido adjuntado y consentimiento marcado.
2. **`02_o126_trial_success.png`**: Pantalla O-126 con el mensaje de confirmación del periodo de prueba gratuito de 6 meses activado.
3. **`03_o005_dashboard_active.png`**: Pantalla O-005 con el Panel Clínico activo a nombre de la odontóloga y el plan TRIAL activo.
4. **`04_controlled_error_handling.png`**: Demostración de control de errores: cuando se probó un PDF incompleto o corrupto, el sistema mostró un mensaje seguro y amigable en una tarjeta roja sin arrojar HTTP 500 ni pantalla roja de Dio.

---

## 10. RIESGOS O LIMITACIONES RESTANTES

- **Ninguno detectado para HU0002:** El flujo completo de registro, validación de COP, geocodificación nacional, orquestación Saga distribuida, compensaciones transaccionales, almacenamiento seguro de credenciales y activación de suscripción de 6 meses opera de forma estable, segura y tolerante a fallos.
- **Alcance preservado:** No se modificaron historias de usuario posteriores ni se crearon dependencias con el siguiente checkpoint.

---

## 11. CONCLUSIÓN Y CIERRE DE LA INCIDENCIA

La incidencia crítica por **HTTP 500 al crear cuenta de odontólogo desde Android** queda formalmente **CORREGIDA, VERIFICADA Y CERRADA**. 

Quedamos a la espera de la prueba manual personal del usuario.
