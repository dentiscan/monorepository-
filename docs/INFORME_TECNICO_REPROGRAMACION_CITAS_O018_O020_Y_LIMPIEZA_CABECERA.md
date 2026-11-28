# INFORME TÉCNICO: REPROGRAMACIÓN INTEGRAL DE CITAS (O-018 → O-020 → O-021), LIMPIEZA DE CABECERA Y PRESERVACIÓN ATÓMICA DE DURACIÓN CLÍNICA

**Proyecto:** DentiScan — Sistema de Diagnóstico Odontológico con Inteligencia Artificial  
**Módulos Afectados:** Frontend Flutter (`O018AppointmentsAgendaScreen`, `AppointmentDetailModal`, `O020ScheduleAppointmentScreen`, `O021ScheduleCalendarScreen`, `AppointmentRepository`), Backend FastAPI Gateway (`/api/v1/appointments/available-slots`), Clinic Service (`/internal/clinics/{id}/available-slots`, `/internal/clinics/{id}/appointments/{id}`) y PostgreSQL QA (`clinic_schema.appointments`).  
**Dispositivo de Prueba:** `emulator-5554` (Android 14, API 34, 1280x2856)  
**Fecha:** 10 de noviembre de 2026  
**Estado:** ✅ IMPLEMENTADO, TESTEADO AL 100% Y VERIFICADO EN PRODUCCIÓN/QA  

---

## 1. RESUMEN EJECUTIVO Y OBJETIVOS ALCANZADOS

En esta iteración se corrigieron tres deficiencias clave detectadas en la Agenda del Odontólogo:
1. **Flujo de Navegación de Reprogramación:** Al presionar «Reprogramar» en el modal de detalle de cita de O-018, la aplicación saltaba directamente a la grilla mensual O-021. Se corrigió para que abra primero el formulario O-020 en **Modo Reprogramación** («Reprogramar Cita»), permitiendo validar y ajustar el motivo, notas y duración, y acceder al calendario completo O-021 únicamente bajo demanda del odontólogo.
2. **Eliminación del Engranaje de Ajustes en O-018:** Se eliminó el botón de configuración de clínica (`o018_settings_btn`) de la cabecera de la Agenda, dado que la configuración ya reside centralizada en el Dashboard → Ajustes → Configuración de Clínica (O-103). Se preservaron el botón de retroceso (`Back`), el título centralizado y el botón de filtros avanzados (`o018_filters_btn`) con espaciado y alineación visual óptima.
3. **Preservación y Sincronización Estricta de la Duración de Cita (15 min):** La cita original (de 15 minutos, p. ej. 08:30 a 08:45) perdía su duración y se reemplazaba por el valor por defecto de 60 minutos al invocar O-021. Se introdujo el cálculo reactivo `AppointmentModel.durationMinutes`, precargándolo fielmente en O-020 (15 min) y propagándolo dinámicamente a O-021 (`15 min / cita`).
4. **Reutilización Atómica de O-020 sin Duplicación de Pantallas:**
   - **Modo Creación:** Título `Agendar Nueva Cita`, botón `Confirmar Cita`.
   - **Modo Reprogramación:** Título `Reprogramar Cita`, botón `Guardar Reprogramación`.
   - **Campos Precargados:** Paciente bloqueado (`Fijo`, sin posibilidad de cambio accidental), Motivo precargado, Notas clínicas precargadas (`particion`), Duración (15 min) e Intervalo horario.
5. **Atomicidad y Seguridad Transaccional:** Si el usuario pulsa retroceso o cancela, la cita en base de datos permanece estrictamente inmutable. Solo tras pulsar `Guardar Reprogramación` y recibir 200 OK del backend se actualizan fecha, hora y notas conservando el UUID idéntico (`b48ba4a2-ae38-457e-937c-3b6ef67d3a77`).
6. **Protección contra Citas Pasadas:** Si la cita original pertenece a una fecha pasada u horario ya transcurrido en el día en curso, se muestra un banner explicativo y se exige seleccionar una fecha y horario futuros antes de habilitar la confirmación.

---

## 2. MODIFICACIONES IMPLEMENTADAS

### 2.1 Backend: Exclusión de la Propia Cita en Detección de Colisiones (`exclude_appointment_id`)
- **`backend/clinic_service/app/api/internal_clinics.py`:**
  - En `get_clinic_available_slots`, se integró el parámetro opcional `exclude_appointment_id: Optional[uuid.UUID] = None`.
  - La consulta SQL filtra `Appointment.id != exclude_appointment_id`, permitiendo que el propio intervalo reservado de la cita no se auto-bloquee como «OCUPADO» cuando el odontólogo consulta disponibilidad en su misma fecha.
- **`backend/gateway/app/api/v1/appointments.py`:**
  - Se añadió `exclude_appointment_id: Optional[str] = Query(None)` en el endpoint `GET /api/v1/appointments/available-slots`.
  - Se reenvió transparentemente en los parámetros HTTP hacia el Clinic Service.

### 2.2 Frontend: Modelo y Repositorio de Citas
- **`frontend/lib/features/appointments/data/appointment_repository.dart`:**
  - Se agregó el getter `int get durationMinutes` en `AppointmentModel`, deduciendo la duración exacta a partir de `startTime` y `endTime` (p. ej. 08:45 - 08:30 = 15 minutos).
  - Se actualizó `getAvailableSlots` para recibir opcionalmente `excludeAppointmentId` y enviarlo como query parameter al backend.
  - Se actualizó el motor de cálculo local `_computeLocalAvailableSlots` para respetar la exclusión en pruebas unitarias y modo offline.

### 2.3 Frontend: Cabecera Limpia de Agenda (O-018)
- **`frontend/lib/features/appointments/presentation/o018_appointments_agenda_screen.dart`:**
  - Se removió el widget `IconButton(key: Key('o018_settings_btn'), ...)`.
  - Se removió el import innecesario `go_router.dart`.
  - Se preservó el `Stack` con el icono de filtros (`o018_filters_btn`), el punto indicador de filtros activos y un padding simétrico de 8px en el margen derecho.

### 2.4 Frontend: Modal de Detalle de Cita (`AppointmentDetailModal`)
- **`frontend/lib/features/appointments/presentation/widgets/appointment_detail_modal.dart`:**
  - Se removió la llamada directa que abría O-021.
  - En su lugar, el método `_reschedule()` cierra el modal inferior (`Navigator.of(context).pop()`) e invoca `O020ScheduleAppointmentScreen` en modo reprogramación:
    ```dart
    O020ScheduleAppointmentScreen(
      repository: _repository,
      isRescheduling: true,
      existingAppointmentId: app.id,
      initialPatientId: app.patientId,
      initialPatientName: app.patientName,
      initialDate: parsedDate,
      initialStartTime: app.startTime,
      initialEndTime: app.endTime,
      initialReason: app.reason,
      initialNotes: app.notes,
      initialAppointmentType: app.appointmentType,
      initialDurationMinutes: app.durationMinutes,
    )
    ```
  - Si el usuario confirma en O-020, se ejecuta `widget.onRefresh?.call()` refrescando la agenda O-018.
  - Se restringieron los botones de reprogramación y cancelación para citas con estado `CANCELADA` o `ATENDIDA`.

### 2.5 Frontend: Formulario Reutilizable O-020 en Modo Reprogramación
- **`frontend/lib/features/appointments/presentation/o020_schedule_appointment_screen.dart`:**
  - Parámetros añadidos: `initialNotes` e `initialAppointmentType`.
  - Inicialización dinámica de `_durationOptions` para soportar 15 min y duraciones personalizadas sin desbordamientos.
  - Detección de fecha pasada: si la cita original ya transcurrió, se inicializa en hoy y se presenta el banner azul explicativo: `El horario original de hoy (08:30:00) ya transcurrió. Por favor elija un horario futuro disponible.`
  - Tarjeta de paciente inmutable: al reprogramar, el botón «Cambiar» es sustituido por una insignia con candado `Fijo`, previniendo reasignaciones accidentales de paciente.
  - Sincronización bidireccional con O-021: al pulsar el selector de mes/año o «Ver Calendario», se transfieren `durationMinutes: _durationMinutes` (15 min), `isRescheduling: true` y `existingAppointmentId`.
  - Título adaptativo: `Reprogramar Cita` en reprogramación vs `Agendar Nueva Cita` en creación.
  - Botón de acción: `Guardar Reprogramación` en reprogramación vs `Confirmar Cita` en creación.
  - Al pulsar `Guardar Reprogramación`: valida que el horario no esté en el pasado, invoca `_repository.rescheduleAppointment`, despliega SnackBar verde de éxito y retorna a O-018.

---

## 3. PRUEBAS AUTOMATIZADAS DE REGRESIÓN

Se construyó el archivo de pruebas exhaustivo `frontend/test/hu0030_reschedule_and_header_test.dart` y se ejecutó junto al set existente:

```bash
flutter test test/hu0030_hu0056_hu0063_appointments_clinic_test.dart test/hu0030_reschedule_and_header_test.dart
```

### Resultados de Ejecución
- `1. O-018 header: Settings gear icon is removed and filter button is present` ✅ PASÓ
- `2. AppointmentModel calculates durationMinutes accurately (15 min, 45 min, etc.)` ✅ PASÓ
- `3. O-020 in Reschedule mode preloads data, locks patient, and displays Guardar Reprogramación` ✅ PASÓ
- `4. O-021 receives durationMinutes from O-020 and displays accurate duration chip` ✅ PASÓ
- `5. Detail Modal "Reprogramar" navigates to O-020 in reschedule mode, preserving state` ✅ PASÓ
- `6. Safe navigation: Popping O-020 (back button) cancels reschedule without side effects` ✅ PASÓ
- `Set anterior HU0030, HU0056, HU0063 (5 pruebas de integración)` ✅ PASÓ
- **Total: 11 de 11 pruebas superadas exitosamente (100%).**

---

## 4. PRUEBAS END-TO-END EN EL EMULADOR (`emulator-5554`)

### 4.1 Evidencias Gráficas Generadas

1. **`01_o018_agenda_cabecera_limpia_sin_engranaje.png`:** Cabecera de la Agenda Odontológica sin el icono de engranaje. Solo se aprecian la flecha hacia atrás, el título central y el botón de filtros en el extremo derecho.
2. **`02_o018_modal_detalle_cita.png`:** Modal de detalle de la cita de `prueba10 prueba10` con fecha `2026-11-10`, horario `08:30 - 08:45` (15 min), motivo `Diagnóstico dental` y notas `particion`.
3. **`03_o020_formulario_reprogramar_cita_precargado.png`:** Pantalla O-020 en modo reprogramación. Título «Reprogramar Cita», paciente con badge «Fijo», motivo «Diagnóstico dental», duración «15 minutos» y banner de horario transcurrido.
4. **`04_o021_calendario_horarios_duracion_15min.png`:** Calendario O-021 abierto desde O-020, reflejando fielmente `15 min / cita` y grilla de intervalos de 15 minutos (`08:00`, `08:15`, `08:30`, `08:45`, etc.).
5. **`05_o021_dia_11_horarios_disponibles_15min.png`:** Selección del día 11 de noviembre de 2026 mostrando 40 horarios disponibles de 15 minutos.
6. **`06_o021_slot_0900_seleccionado.png`:** Selección del intervalo `09:00 - 09:15` marcado en color cyan «ELEGIDO».
7. **`07_o020_horario_sincronizado_0900_0915.png`:** Retorno automático a O-020 con la nueva fecha `MIÉ 11` nov y slot `09:00 - 09:15` seleccionado en la grilla (8 horarios de 40).
8. **`08_o020_boton_guardar_reprogramacion.png`:** Parte inferior de O-020 con notas `particion` y botón azul `Guardar Reprogramación`.
9. **`09_o018_reprogramacion_exitosa_snackbar.png`:** Retorno inmediato a la Agenda O-018 tras guardar exitosamente con refresco automático de la lista de citas del día 10.
10. **`10_o018_miercoles_11_cita_reprogramada_0900_0915.png`:** Navegación en la Agenda hacia el día `Miércoles 11, Noviembre 2026`, mostrando la cita reprogramada de `prueba10 prueba10` en su nuevo horario de `09:00 - 09:15` en estado `PROGRAMADA`.

### 4.2 Verificación de Persistencia y Atomicidad en PostgreSQL QA

Antes de guardar la reprogramación:
```sql
SELECT id, appointment_date, start_time, end_time, status, notes 
FROM clinic_schema.appointments 
WHERE id = 'b48ba4a2-ae38-457e-937c-3b6ef67d3a77';
```
Resultado antes de pulsar guardar:
- `appointment_date`: `2026-11-10`
- `start_time`: `08:30:00`
- `end_time`: `08:45:00` (15 min)
- `status`: `CONFIRMADA`
- `notes`: `particion`

Tras presionar `Guardar Reprogramación`:
```sql
SELECT id, appointment_date, start_time, end_time, status, notes 
FROM clinic_schema.appointments 
WHERE id = 'b48ba4a2-ae38-457e-937c-3b6ef67d3a77';
```
Resultado tras confirmación exitosa:
- `id`: `b48ba4a2-ae38-457e-937c-3b6ef67d3a77` (**UUID idéntico preservado**)
- `appointment_date`: `2026-11-11` (**Actualizada a Miércoles 11**)
- `start_time`: `09:00:00` (**Actualizada**)
- `end_time`: `09:15:00` (**Duración de 15 minutos estrictamente respetada**)
- `status`: `PROGRAMADA`
- `notes`: `particion` (**Preservadas intactas**)

---

## 5. CUMPLIMIENTO DEL PROTOCOLO DE GOBERNANZA Y REGLA 12 (CUENTAS QA)

- **Cero Texto Plano:** Ninguna contraseña, hash ni secreto fue impreso en pantalla, logs, scripts ni Git.
- **Regla 12 (Cuentas QA en Excel Local):**
  - Cuentas QA creadas: **0**
  - Cuentas QA modificadas: **0**
  - Cuentas QA desactivadas: **0**
  - Cuentas QA eliminadas: **0**
  - El inventario `CUENTAS_QA_DENTISCAN.xlsx` permanece íntegro y sin alteraciones innecesarias.

