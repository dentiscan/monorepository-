# Checkpoint 08: Agendamiento de Citas, Filtros Avanzados y Configuración de Clínica (HU0030, HU0056, HU0063)

**Estado de Implementación:** COMPLETADO AL 100% (Verificado con pruebas automatizadas Pytest y Flutter Test).  
**Condición PO:** **PENDIENTE DE VALIDACIÓN MANUAL DEL PRODUCT OWNER**.  
**Fecha:** 24 de Octubre de 2026  
**Rama:** `master`  
**Git Tag:** `checkpoint-odontologo-08-complete`

---

## 1. Alcance de Historias de Usuario Implementadas

### HU0030: Agendamiento y Gestión de Citas Odontológicas
- **CA1 (Programación con Disponibilidad):** Agendamiento de citas asociadas a pacientes de la clínica con fecha, hora inicio, hora fin, tipo de atención (`EVALUACION`, `TRATAMIENTO`, `CONTROL`, `URGENCIA`) y motivo.
- **CA2 (Visualización Cronológica):** Despliegue de citas del día ordenadas cronológicamente con badges distintivos de estado (`PROGRAMADA`, `CONFIRMADA`, `ATENDIDA`, `CANCELADA`).
- **CA3 (Prevención Estricta de Cruces / Solapamientos Horarios):** Detección algorítmica de solapamiento (`start_time < new_end AND end_time > new_start`). En caso de conflicto de horario en la misma clínica y fecha, rechaza la operación inmediatamente con `HTTP 409 CONFLICT` y mensaje explicativo amigable, previniendo duplicidades.
- **CA4 (Reprogramación y Cancelación con Liberación de Turno):** Modificación de fecha/hora verificando no solapamiento y cancelación formal con motivo obligatorio, liberando de inmediato el intervalo para nuevos turnos e integrando eventos de trazabilidad en la línea de tiempo clínica (`ClinicalEvent`).

### HU0056: Filtros Avanzados de Agenda
- **CA1 (Filtro por Estado):** Filtrado multidimensional por estados `PROGRAMADA`, `CONFIRMADA`, `ATENDIDA`, `CANCELADA`.
- **CA2 (Filtro por Tipo de Cita):** Segmentación por tipología de consulta (`EVALUACION`, `TRATAMIENTO`, `CONTROL`, `URGENCIA`).
- **CA3 (Filtro por Bloques Horarios):** Agrupación temporal dinámica en bloques `MANANA` (< 13:00), `TARDE` (13:00 a 19:00) y `NOCHE` (>= 19:00) con chips de acceso rápido.
- **CA4 (Modal O-061 y Persistencia de Filtros):** Modal interactivo para combinar filtros y botón de limpieza rápida restaurando la vista diaria completa.

### HU0063: Ajustes de Ubicación Física, Coordenadas y Horarios de Clínica
- **CA1 (Actualización de Dirección y Datos):** Modificación del nombre comercial, dirección, ciudad, distrito y referencia con confirmación inmediata.
- **CA2 (Matriz de Horarios Semanales):** Edición granular por días (Lunes a Domingo), switches de abierto/cerrado e intervalos horarios.
- **CA3 (Excepciones y Feriados No Laborables):** Registro y eliminación de fechas festivas o cierres especiales por motivo institucional.
- **CA4 (Coordenadas de Geolocalización y Mapa):** Entrada de latitud y longitud con contenedor de previsualización esquemática para geolocalización de pacientes.

---

## 2. Artefactos Backend Creados y Modificados
- **Alembic Migration:** `backend/clinic_service/alembic/versions/0007_create_appointments.py` (creada y ejecutada en esquema `clinic_schema.appointments`).
- **Modelos SQLAlchemy:**
  - `backend/clinic_service/app/models/clinic.py`: Modelo `Appointment`.
- **Schemas Pydantic:**
  - `backend/clinic_service/app/schemas/clinic.py`: `AppointmentCreate`, `AppointmentReschedule`, `AppointmentCancel`, `AppointmentStatusUpdate`, `AppointmentResponse`, `ClinicUpdateInternal`, `ClinicSchedulesUpdateRequest`, `ClinicFullDetailResponse`.
- **Endpoints Clinic Service:**
  - `POST /internal/clinics/{clinic_id}/appointments`: Creación con verificación estricta de cruce (`HTTP 409`).
  - `GET /internal/clinics/{clinic_id}/appointments`: Listado con filtros de fecha, estado, tipo y bloque horario.
  - `GET /internal/clinics/{clinic_id}/appointments/{appointment_id}`: Detalle de cita.
  - `PUT /internal/clinics/{clinic_id}/appointments/{appointment_id}`: Reprogramación con control de no-solapamiento.
  - `PATCH /internal/clinics/{clinic_id}/appointments/{appointment_id}/cancel`: Cancelación con liberación de turno y registro de motivo.
  - `PATCH /internal/clinics/{clinic_id}/appointments/{appointment_id}/status`: Actualización de estado (`CONFIRMADA`, `ATENDIDA`).
  - `GET /internal/clinics/{clinic_id}/full-detail`: Detalle integral de sede física, horarios y feriados.
  - `PUT /internal/clinics/{clinic_id}/settings`: Actualización de sede y coordenadas.
  - `PUT /internal/clinics/{clinic_id}/schedules`: Actualización de horarios semanales y excepciones.
- **API Gateway BFF:**
  - `backend/gateway/app/api/v1/appointments.py`: Enrutador seguro con inyección de credenciales internas y mapeo de tokens JWT de odontólogo.
  - `backend/gateway/app/main.py`: Registro de `appointments_router`.
- **Suite de Pruebas Pytest:**
  - `tests/test_hu0030_hu0056_hu0063_appointments_clinic.py` (4/4 tests PASS).
  - Suite de integración global: **66/66 tests PASS** (100% cobertura sin regresiones).

---

## 3. Artefactos Frontend Creados y Modificados
- **Configuración de Endpoints:**
  - `frontend/lib/core/config/api_config.dart`: Rutas `appointments`, `appointment(id)`, `appointmentCancel(id)`, `appointmentStatus(id)`, `myClinicSettings`, `myClinicSchedules`.
- **Repositorio de Citas y Clínica:**
  - `frontend/lib/features/appointments/data/appointment_repository.dart`: Modelos `AppointmentModel`, `ClinicDetailModel`, `ClinicScheduleItem`, `ClinicSpecialScheduleItem` con soporte mock para entorno `FLUTTER_TEST`.
- **Pantallas de Presentación:**
  - `frontend/lib/features/appointments/presentation/o018_appointments_agenda_screen.dart` (Figma O-018: 1984:83492): Agenda diaria interactiva, chips rápidos de mañana/tarde/noche, modal de agendamiento con detección visual de solapamiento, reprogramación y cancelación.
  - `frontend/lib/features/appointments/presentation/widgets/o061_agenda_filters_modal.dart` (Figma O-061): Modal de filtros avanzados por bloques horarios, estados y tipologías.
  - `frontend/lib/features/appointments/presentation/o063_clinic_settings_screen.dart` (Figma O-029: 1984:55199, 1984:55333): Configuración de clínica en pestañas (Ubicación/Mapa GPS y Horarios/Feriados).
  - `frontend/lib/features/patients/presentation/screens/o022_patient_clinical_profile_screen.dart`: Enlace directo desde botón 'Agendar Cita' hacia `/appointments`.
  - `frontend/lib/core/router/app_router.dart`: Rutas `/appointments` y `/settings/clinic`.
- **Suite de Pruebas Flutter:**
  - `frontend/test/hu0030_hu0056_hu0063_appointments_clinic_test.dart` (5/5 tests PASS).
  - Suite global Flutter: **93/93 tests PASS** (100% de éxito).
  - Análisis estático: `flutter analyze` reporta **0 issues**.

---

## 4. Matriz de Criterios de Aceptación

| HU | Criterio de Aceptación | Estado | Evidencia de Validación |
| :--- | :--- | :---: | :--- |
| **HU0030** | CA1: Agendar cita asociando paciente, fecha y tipo | Cumplido | Modal O-018 y `POST /api/v1/appointments` (201 Created) |
| **HU0030** | CA2: Ver agenda diaria en orden cronológico | Cumplido | Card list ordenada por hora con badges de estado |
| **HU0030** | CA3: Prevención estricta de solapamiento horario | Cumplido | Rechazo con `HTTP 409 Conflict` ante solapamiento de intervalos |
| **HU0030** | CA4: Reprogramar y cancelar liberando turno | Cumplido | Modificación con no-cruce y cancelación con liberación demostrada |
| **HU0056** | CA1: Filtrar por estados (Programada, Confirmada, etc.) | Cumplido | Parámetro `status` en API y chips en O-061 |
| **HU0056** | CA2: Filtrar por tipo de atención | Cumplido | Parámetro `appointment_type` en API y selector en O-061 |
| **HU0056** | CA3: Agrupación en bloques Mañana, Tarde, Noche | Cumplido | Chips rápidos en O-018 y filtro `< 13:00`, `13:00-19:00`, `>= 19:00` |
| **HU0056** | CA4: Modal O-061 y reset de filtros | Cumplido | Modal bottom sheet con botón 'Limpiar Todo' |
| **HU0063** | CA1: Actualizar nombre, dirección y referencia de clínica | Cumplido | Tab 1 de O-063 y `PUT /api/v1/clinics/my-clinic` |
| **HU0063** | CA2: Modificar matriz de horarios regulares (L-D) | Cumplido | Tab 2 con switches y rangos de apertura/cierre |
| **HU0063** | CA3: Gestión de feriados y excepciones | Cumplido | Diálogo de agregar feriado y persistencia en DB |
| **HU0063** | CA4: Coordenadas de mapa y visualización GPS | Cumplido | Campos de latitud/longitud y contenedor de previsualización |
