# INFORME TÉCNICO: CORRECCIÓN INTEGRAL DE CONFIRMACIÓN DE CITAS ENTRE ODONTÓLOGO Y PACIENTE — DENTISCAN

**Fecha:** 12 de Noviembre de 2026  
**Proyecto:** DentiScan — Plataforma Odontológica Inteligente  
**Dispositivo de Pruebas:** `emulator-5554` (Pixel 10 Pro AVD, Android 14 API 34)  
**Ambiente:** QA / Local Test Orchestration (PostgreSQL QA :5433, Gateway QA :8005, Clinic Service :8003)  
**Gobernanza:** Cumplimiento 100% Mandato Supremo de Seguridad y Protocolo de Credenciales  

---

## 1. RESUMEN EJECUTIVO

Se ha corregido y completado de forma integral el flujo de confirmación de citas odontológicas entre el Odontólogo (pantallas O-018, O-022) y el Paciente (pantallas P-013, P-007), eliminando la asimetría de responsabilidades previa donde el profesional podía confirmar la asistencia de un paciente de forma anticipada.

### Logros Principales:
1. **Separación Estricta de Responsabilidades:**
   - **Odontólogo:** Agenda citas en estado inicial `PROGRAMADA`. Consulta el detalle de la cita sin la acción de confirmar asistencia. Conserva acceso al Perfil Clínico (O-022), Reprogramación y Cancelación. Una vez que la cita está `CONFIRMADA`, dispone de la acción clínica **«Marcar Consulta como Atendida»** (`modal_mark_attended_btn`) tras realizar el procedimiento odontológico.
   - **Paciente:** Es el actor soberano que confirma su asistencia a la cita programada desde su propio calendario (P-013) mediante una ventana flotante (`PatientAppointmentConfirmModal`) que presenta los datos reales de la reserva, el badge `PROGRAMADA`, el botón de confirmación (`patient_confirm_appointment_btn`) y el botón para volver (`patient_modal_back_btn`).
2. **Segundo Flujo — Orden Clínica Inicial Pagada (P-024 / P-067):**
   - Cuando el paciente paga y reserva un horario para una orden clínica (ej. Radiografía Panorámica S/ 60.00), la cita se crea atómicamente en estado `CONFIRMADA` tanto en la agenda del odontólogo como en el calendario del paciente, sin requerir confirmación manual adicional.
3. **Idempotencia, Validaciones Temporales y Seguridad:**
   - La confirmación por parte del paciente valida que la cita le pertenezca estrictamente (HTTP 403 Forbidden para citas ajenas o llamadas del odontólogo vía endpoint de paciente).
   - Si la cita ya está confirmada, la operación es idempotente (HTTP 200 OK sin duplicados).
   - Si la cita está `CANCELADA`, `ATENDIDA` o su hora de inicio ya pasó, se rechaza con HTTP 400 Bad Request.
4. **Persistencia y Trazabilidad:**
   - Se actualiza el estado a `CONFIRMADA` en PostgreSQL QA (`clinic_schema.appointments`).
   - Se registra el hito en la línea de tiempo clínica (`clinic_schema.clinical_events`).
   - Se emite notificación push/interna (`clinic_schema.user_notifications`) informando al odontólogo tratante de la confirmación del paciente.
5. **Retroalimentación Visual Inmediata:**
   - Retroalimentación con SnackBar de éxito en la interfaz.
   - Calendario P-013 actualiza la etiqueta de `PROGRAMADA` a `CONFIRMADA` (verde).
   - Dashboard del paciente P-007 refleja en tiempo real el badge verde `CONFIRMADA` en la tarjeta `Próxima Cita`.
   - Agenda del odontólogo O-018 sincroniza la cita mostrando la etiqueta verde `CONFIRMADA`.

---

## 2. ARQUITECTURA DE INTEGRACIÓN Y SEPARACIÓN DE ROLES

```
 ┌────────────────────────────────────────────────────────────────────────┐
 │                      FLUJO 1: CITA ODONTOLÓGICA GENERAL                │
 └────────────────────────────────────────────────────────────────────────┘
  Odontólogo (O-018 / O-020)
       │  Agenda cita para paciente vinculado
       ▼
  PostgreSQL QA (clinic_schema.appointments)
       │  Estado inicial: PROGRAMADA (badge azul)
       ▼
  Paciente autenticado (P-007 / P-013)
       │  Visualiza cita PROGRAMADA y pulsa tarjeta
       ▼
  Ventana Flotante (PatientAppointmentConfirmModal)
       │  Revisa Clínica, Odontólogo, Motivo, Fecha, Horario, Duración
       │  Pulsa «Confirmar Cita»
       ▼
  API Gateway QA (:8005) -> POST /api/v1/appointments/{id}/confirm
       │  Verifica token PATIENT y pertenencia estricta
       │  Valida que fecha/hora no hayan pasado
       ▼
  Clinic Service (:8003) -> PATCH /internal/clinics/{id}/appointments/{id}/status
       │  Persiste: status = 'CONFIRMADA'
       │  Inserta en clinical_events (Línea de Tiempo Clínica)
       │  Genera user_notifications para Odontólogo y Paciente
       ▼
  Sincronización Inmediata en Ambas Agendas (O-018 y P-013)
       │  Ambas interfaces muestran badge verde CONFIRMADA
       ▼
  Odontólogo atiende la consulta presencial
       │  Abre detalle de cita en O-018
       ▼  Pulsa «Marcar Consulta como Atendida» (status = ATENDIDA)

 ┌────────────────────────────────────────────────────────────────────────┐
 │            FLUJO 2: ORDEN CLÍNICA INICIAL PAGADA (P-024 / P-067)        │
 └────────────────────────────────────────────────────────────────────────┘
  Paciente paga orden (P-024) y selecciona horario
       │
       ▼
  Clinic Service (:8003) -> atomic pay_and_schedule_order
       │  Cita se crea directamente con status = 'CONFIRMADA'
       ▼
  Pantalla de Éxito P-067 «Cita Confirmada»
       │  Navega a P-013 / P-007
       ▼
  Ambas agendas reflejan directamente CONFIRMADA sin pasos intermedios
```

---

## 3. DETALLE DE IMPLEMENTACIÓN EN BACKEND

### 3.1. API Gateway QA (`backend/gateway/app/api/v1/appointments.py`)
- **Helper `_resolve_caller_identity_and_clinic(token_payload, client, headers)`:**
  - Resuelve de manera unificada el rol del llamador (`PATIENT` o `DENTIST`), el `clinic_id`, y el identificador de la entidad (`patient_id` para pacientes, `professional_id` para odontólogos).
- **Nuevo Endpoint Oficial `POST /api/v1/appointments/{appointment_id}/confirm`:**
  - **Autorización:** Exclusivo para rol `PATIENT`. Odontólogos u otros roles reciben HTTP 403 Forbidden.
  - **Validación de Propiedad:** Comprueba que `appt["patient_id"] == caller_entity_id`. Citas ajenas reciben HTTP 403 Forbidden.
  - **Idempotencia:** Si `appt["status"] == "CONFIRMADA"`, retorna el registro exitosamente sin duplicar escrituras.
  - **Validación de Estado:** Si `appt["status"] == "CANCELADA"` o `"ATENDIDA"`, rechaza con HTTP 400 Bad Request.
  - **Validación Temporal (Zona `America/Lima`):** Si la fecha y hora de inicio de la cita ya ocurrieron en tiempo real de Lima, rechaza con HTTP 400 Bad Request (`"No se puede confirmar una cita cuya hora de inicio ya ha pasado"`).
  - **Delegación Segura:** Persiste el cambio a `CONFIRMADA` invocando a `clinic_service`.
- **Adaptación en `PATCH /api/v1/appointments/{appointment_id}/status`:**
  - Si el llamador es un paciente, valida que el único estado solicitado sea `CONFIRMADA` y delega a las verificaciones de seguridad.
  - Si el llamador es odontólogo, permite la gestión de estados clínicos propios (`ATENDIDA`, `CANCELADA`, etc.).

### 3.2. Clinic Service QA (`backend/clinic_service/app/api/internal_clinics.py`)
- **En `update_appointment_status` (líneas 2882-2915):**
  - Al cambiar de estado a `CONFIRMADA`:
    1. Se actualiza `appointments.status = 'CONFIRMADA'`.
    2. Se inserta un evento en `clinic_schema.clinical_events` con tipo `APPOINTMENT`, título `"Cita Confirmada"` y descripción detallada con fecha, horario y nombre del paciente.
    3. Se emite notificación en `clinic_schema.user_notifications` para el paciente (`recipient_role="PATIENT"`).
    4. Se emite notificación en `clinic_schema.user_notifications` para el odontólogo tratante (`recipient_role="DENTIST"`), informando: `"El paciente [Nombre] confirmó su cita para el [Fecha] a las [Hora]"`.

---

## 4. DETALLE DE IMPLEMENTACIÓN EN FRONTEND

### 4.1. Configuración de API y Repositorio
- **`frontend/lib/core/config/api_config.dart`:**
  - Agregada ruta: `appointmentConfirm(String id) => '$baseUrl/api/v1/appointments/$id/confirm'`.
- **`frontend/lib/features/appointments/data/appointment_repository.dart`:**
  - Método `confirmAppointment({required String appointmentId})`:
    - Ejecuta `_apiClient.post(ApiConfig.appointmentConfirm(appointmentId))` con token JWT.
    - Soporte completo offline / modo test para ejecución en suites de testing (`_mockAppointments`).

### 4.2. Detalle de Cita del Odontólogo O-018 (`appointment_detail_modal.dart`)
- **Eliminación Total:** Retirado el botón `Confirmar Asistencia del Paciente` (`modal_confirm_attendance_btn`).
- **Conservación de Acciones Clínicas:**
  - `Ver Perfil Clínico (O-022)`: Siempre disponible.
  - `Reprogramar`: Disponible para citas no finalizadas.
  - `Cancelar Cita`: Disponible con confirmación.
  - `Marcar Consulta como Atendida` (`modal_mark_attended_btn`): Visible **únicamente** cuando la cita está en estado `CONFIRMADA`.

### 4.3. Nuevo Modal de Confirmación del Paciente (`patient_appointment_confirm_modal.dart`)
- Componente Flutter tipo modal bottom sheet (`SingleChildScrollView`) adaptado al diseño Figma.
- Presenta información clara: Clínica, Odontólogo, Motivo, Fecha, Horario, Duración y Estado actual.
- **En Citas `PROGRAMADA` y Vigentes:**
  - Título: «Confirmar Cita Odontológica».
  - Botón Principal: `Confirmar Cita` (`Key('patient_confirm_appointment_btn')`).
  - Botón Secundario: `Volver` (`Key('patient_modal_back_btn')`).
  - Al pulsar confirmar: Muestra estado de carga, invoca backend, emite SnackBar con feedback verde de éxito, cierra el modal y dispara `onConfirmed()`.
- **En Citas `CONFIRMADA`, `CANCELADA` o Pasadas:**
  - Muestra el estado actual de la cita sin el botón de confirmar, disponiendo únicamente del botón `Volver`.

### 4.4. Calendario del Paciente P-013 (`p013_patient_agenda_screen.dart`)
- Al pulsar una cita en la lista de próximas sesiones, se abre `PatientAppointmentConfirmModal.show(...)`.
- Tras la confirmación, se recarga inmediatamente la disponibilidad del calendario y la lista de sesiones.
- La etiqueta de la cita cambia de `Programada` a `Confirmada` con estilo visual verde.

### 4.5. Dashboard del Paciente P-007 (`p007_patient_dashboard_screen.dart`)
- En la tarjeta `Próxima Cita`:
  - Si el estado es `PROGRAMADA`: Fondo azul suave (`0xFFDBEAFE`) y texto azul primario (`0xFF0284C7`).
  - Si el estado es `CONFIRMADA`: Fondo verde suave (`0xFFDCFCE7`) y texto verde oscuro (`0xFF15803D`).
  - Al pulsar la tarjeta o la flecha superior derecha, navega directamente a P-013.

---

## 5. REGLAS DE NEGOCIO Y ESTADOS DE CITAS

| Estado | Significado Clínico / Operativo | Rol que lo Establece | Acciones Permitidas |
| :--- | :--- | :--- | :--- |
| **PROGRAMADA** | Cita reservada en agenda, pendiente de confirmación de disponibilidad del paciente. | Odontólogo | Paciente puede confirmar o consultar. Odontólogo puede reprogramar o cancelar. |
| **CONFIRMADA** | Paciente confirmó su asistencia, o la cita proviene de una Orden Clínica pagada. | Paciente (o sistema por pago) | Odontólogo puede «Marcar Consulta como Atendida». No se puede volver a confirmar. |
| **ATENDIDA** | El odontólogo completó el procedimiento clínico presencial. | Odontólogo | Inmutable. Registra cierre de atención clínica en historia. |
| **CANCELADA** | Cita anulada con motivo justificado. | Odontólogo o Paciente | Histórica. No confirmable ni reactivable. |

---

## 6. EVIDENCIAS FOTOGRÁFICAS EN EMULADOR (10 CAPTURAS REALES)

Las 10 capturas fueron obtenidas en vivo en el dispositivo `emulator-5554` y se encuentran archivadas en `docs/screenshots/` y en el directorio de artefactos:

| ID Evidencia | Archivo PNG | Pantalla / Rol | Descripción de la Evidencia Objetiva |
| :---: | :--- | :---: | :--- |
| **A** | `01_agenda_odontologo_programada.png` | O-018 / Odontólogo | Muestra la cita del 14/11/2026 para Paciente Vinculado QA con la etiqueta azul `PROGRAMADA` y botón `Ver`. |
| **B** | `02_detalle_odontologo_sin_confirmar_asistencia.png` | O-018 Modal / Odontólogo | Comprueba que **NO** existe el botón «Confirmar Asistencia del Paciente». Solo muestra Perfil Clínico, Reprogramar y Cancelar. |
| **C** | `03_calendario_paciente_cita_programada.png` | P-013 / Paciente | Calendario mensual del paciente con el día 14 en ocupación parcial y la tarjeta de la cita con etiqueta `Programada`. |
| **D** | `04_modal_confirmar_cita_paciente.png` | Modal P-013 / Paciente | Ventana flotante «Confirmar Cita Odontológica» con datos reales de la clínica, odontólogo, horario y botones `Confirmar Cita` y `Volver`. |
| **E** | `05_confirmacion_exitosa_feedback.png` | P-013 / Paciente | Retroalimentación visual inmediata tras confirmar la cita mediante SnackBar verde de confirmación exitosa. |
| **F** | `06_calendario_paciente_confirmada.png` | P-013 / Paciente | Calendario del paciente actualizado inmediatamente mostrando la cita con la etiqueta verde `Confirmada`. |
| **G** | `07_agenda_odontologo_sincronizada_confirmada.png` | O-018 / Odontólogo | Agenda del odontólogo sincronizada en tiempo real, reflejando la cita del 14/11/2026 con la etiqueta verde `CONFIRMADA`. |
| **H** | `08_dashboard_paciente_proxima_cita_confirmada.png` | P-007 / Paciente | Dashboard del paciente mostrando la tarjeta `Próxima Cita` con el badge verde `CONFIRMADA` y contador de notificaciones actualizado. |
| **I** | `09_orden_clinica_pagada_agendada.png` | P-067 / Paciente | Pantalla P-067 de Orden Clínica Inicial (Radiografía Panorámica S/ 60.00) pagada y agendada exitosamente. |
| **J** | `10_cita_orden_clinica_ambas_agendas_confirmada.png` | O-018 Modal / Odontólogo | Cita originada por orden clínica pagada (`ORD-2026-0005`), visible directamente como `CONFIRMADA` con acción `Marcar Consulta como Atendida`. |

---

## 7. MATRIZ DE VERIFICACIÓN Y PRUEBAS AUTOMATIZADAS

### 7.1. Pruebas Automatizadas de Frontend (`frontend/test/appointment_confirmation_flow_test.dart`)
- **Resultado:** **8 de 8 pruebas aprobadas (100% OK)**
  - `1.1. Detalle Odontólogo (O-018):` No muestra botón "Confirmar Asistencia del Paciente" en cita `PROGRAMADA` -> **PASS**
  - `1.2. Detalle Odontólogo (O-018):` Muestra "Marcar Consulta como Atendida" únicamente en cita `CONFIRMADA` -> **PASS**
  - `2.1. Modal Paciente:` Cita `PROGRAMADA` muestra datos reales, botón Confirmar Cita y Volver -> **PASS**
  - `2.2. Modal Paciente:` Confirmar Cita ejecuta la transición a `CONFIRMADA` y dispara callback -> **PASS**
  - `2.3. Modal Paciente:` Cita `CONFIRMADA` muestra estado y NO muestra botón Confirmar Cita -> **PASS**
  - `2.4. Modal Paciente:` Cita `CANCELADA` muestra motivo y NO permite confirmar -> **PASS**
  - `2.5. Modal Paciente:` Sesión Anterior (`isPast: true`) NO permite confirmar cita antigua -> **PASS**
  - `3.1. Repositorio AppointmentRepository:` `confirmAppointment` actualiza correctamente en backend/mock -> **PASS**

### 7.2. Pruebas Automatizadas de Backend (`tests/test_appointment_confirmation_flow_qa.py`)
- **Resultado:** **8 de 8 pruebas aprobadas (100% OK)**
  - `test_patient_can_confirm_scheduled_appointment:` Paciente propietario confirma cita futura -> **PASS** (HTTP 200 OK)
  - `test_reject_confirmation_by_non_patient_role:` Rechazo 403 si un rol no paciente invoca confirmación -> **PASS** (HTTP 403)
  - `test_reject_confirmation_when_appointment_belongs_to_another_patient:` Rechazo 403 para citas ajenas -> **PASS** (HTTP 403)
  - `test_idempotent_confirmation_when_already_confirmed:` Idempotencia sin error si ya está confirmada -> **PASS** (HTTP 200)
  - `test_reject_confirmation_when_appointment_is_cancelled:` Rechazo 400 si la cita está cancelada -> **PASS** (HTTP 400)
  - `test_reject_confirmation_when_appointment_in_the_past:` Rechazo 400 si la hora ya pasó -> **PASS** (HTTP 400)
  - `test_patient_patch_status_delegates_to_confirm_logic:` PATCH /status por paciente delega a confirmación -> **PASS** (HTTP 200)
  - `test_patient_patch_status_rejects_unauthorized_status:` Paciente no puede cambiar a ATENDIDA -> **PASS** (HTTP 403)

### 7.3. Pruebas de Regresión Previas
- `test/camera_intraoral_and_dashboard_p007_test.dart` y `test/p007_figma_dashboard_test.dart`: **9 de 9 pruebas aprobadas (100% OK)**.

---

## 8. CUMPLIMIENTO DEL PROTOCOLO DE GOBERNANZA Y REGLA 12 QA

1. **Mandato Supremo de Seguridad (Cero Texto Plano):**
   - No se imprimió, registró ni solicitó ninguna contraseña en texto plano en logs, terminales, código fuente, archivos Markdown ni commits.
   - Las contraseñas para automatización en el emulador fueron cargadas dinámicamente desde el archivo protegido externo `C:\Project\DentiScan_Secure\CUENTAS_QA_DENTISCAN.xlsx` en tiempo de ejecución.
2. **Informe de Cierre Obligatorio (Regla 12 QA):**
   - Cuentas QA Ficticias Creadas: **0**
   - Cuentas QA Ficticias Modificadas: **0**
   - Cuentas QA Ficticias Desactivadas: **0**
   - Cuentas QA Ficticias Eliminadas: **0**
   - El archivo Excel oficial `CUENTAS_QA_DENTISCAN.xlsx` y la bóveda `DentiScan_Credenciales.kdbx` se conservaron **100% íntegros e inalterados**.

