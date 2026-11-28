# INFORME TÉCNICO: REQUISITO DEFINITIVO DE HORARIOS — MÁXIMO 8 EN O-020 Y TODOS EN O-021

**Fecha:** 10 de Noviembre de 2026  
**Proyecto:** DentiScan — Tesis TP1  
**Dispositivo de Prueba:** Android Emulator (`emulator-5554`, Android 14 API 34)  
**Backend:** FastAPI Microservices en Docker (`dentiscan-clinic-test`, `dentiscan-gateway-test:8005`, `dentiscan-postgres-test:5433`)  
**Odontólogo Evaluado:** Dr. Carlos Valdivia QA (`dr.controlled.qa@dentiscan.pe`)  
**Clínica:** Clínica Dental Controlada QA  
**Estado:** IMPLEMENTACIÓN, PRUEBAS Y VALIDACIÓN E2E 100% EXITOSAS

---

## 1. RESUMEN EJECUTIVO

Se implementó y validó la especificación definitiva solicitada para la visualización y selección de horarios en la agenda odontológica de DentiScan, resolviendo la discrepancia entre el formulario de agendamiento rápido (**O-020 · Agendar Nueva Cita**) y la vista de calendario maestro (**O-021 · Calendario de Horarios**):

1. **O-020 (`O020ScheduleAppointmentScreen`):**
   - Limita estrictamente la visualización inicial a un **máximo de 8 tarjetas de horarios disponibles**.
   - Orden cronológico ascendente estricto (ej. 09:00, 09:30, 10:00, 10:30, 11:00, 11:30, 14:00, 14:30).
   - Contador dinámico fidedigno:
     - Si hay más de 8: `"8 horarios mostrados de 12 disponibles"` (o `"8 horarios mostrados de 35 disponibles"`).
     - Si hay 8 o menos: `"N opciones disponibles"` (o `"1 horario disponible"`).
     - Si no hay horarios: Estado visual vacío informativo.
   - Enlace discreto bajo las tarjetas: `[Ver todos los horarios (N disponibles)]` con navegación directa a O-021 preconfigurado con la fecha y duración actuales.
   - Soporte de selección externa sin rechazo: si el odontólogo selecciona un horario posterior al 8º (ej. 15:00 o 15:30) desde O-021, al regresar a O-020 la selección **no se pierde ni se rechaza**. Se muestra una **tarjeta destacada dedicada**:
     `"Horario seleccionado desde el calendario completo"` indicando el bloque (ej. `'15:00 – 15:45 (45 min)'`) con botón de acción `'Cambiar'`, manteniendo el botón de confirmación activo y habilitado.

2. **O-021 (`O021ScheduleCalendarScreen`):**
   - Muestra **todos los intervalos de la jornada completa sin ningún límite artificial** (ni 8 ni 24).
   - Preserva la codificación de colores de Figma: Verde para disponibles/libres, Rojo para ocupados/citas previas, y Azul para el horario actualmente seleccionado.
   - Sincronización bidireccional inmediata con O-020 preservando la duración clínica elegida (30, 45, 60, 90 minutos).

---

## 2. MODIFICACIONES DE CÓDIGO REALIZADAS

### 2.1. Eliminación del Límite Truncado en el Repositorio
- **Archivo:** `frontend/lib/features/appointments/data/appointment_repository.dart`
- **Cambio:** En el método `_computeLocalAvailableSlots`, se retiró el corte estático `if (slots.length > 24) return slots.sublist(0, 24);`. Ahora el repositorio calcula y devuelve el 100% de los intervalos válidos según el horario comercial de la clínica, los feriados/excepciones, los solapamientos de citas y la duración requerida. Esto permite que O-020 conozca el total real (ej. 12, 22, 35) y O-021 presente la jornada completa.

### 2.2. Implementación de Límite Ergonómico de 8 y Banner Externo en O-020
- **Archivo:** `frontend/lib/features/appointments/presentation/o020_schedule_appointment_screen.dart`
- **Cambios Clave:**
  1. **Función de formateo de contador:**
     ```dart
     String _getSlotsCounterText(int totalSlots, int visibleSlotsCount) {
       if (totalSlots == 0) return 'No hay horarios disponibles para la fecha seleccionada';
       if (totalSlots > 8) return '$visibleSlotsCount horarios mostrados de $totalSlots disponibles';
       if (totalSlots == 1) return '1 horario disponible';
       return '$totalSlots opciones disponibles';
     }
     ```
  2. **Presentación de máximo 8 tarjetas en cuadrícula:**
     ```dart
     final visibleSlots = _availableSlots.take(8).toList();
     ```
  3. **Banner de selección externa destacada (`o020_external_selected_slot_card`):**
     Si el odontólogo retorna de O-021 con un horario que no está dentro de los primeros 8 (`!visibleSlots.contains(_selectedSlotStartTime)`):
     - Se renderiza un contenedor destacado con borde primario, icono de calendario verificado, texto `"Horario seleccionado desde el calendario completo"`, rango horario y botón `"Cambiar"` que reabre O-021.
  4. **Enlace discreto `[Ver todos los horarios (N disponibles)]`:**
     Ubicado inmediatamente después de las 8 tarjetas para acceder al calendario maestro O-021 si hay más de 8 slots.
  5. **Preservación de selección al volver:**
     En `_loadAvailableSlots`, si el horario seleccionado existe dentro de la lista completa recalculada, se preserva en lugar de resetearlo a `null`.

---

## 3. PRUEBAS AUTOMATIZADAS REALIZADAS

Se diseñó e integró la suite de pruebas automatizadas:
`frontend/test/features/appointments/o020_max_8_slots_and_o021_all_slots_test.dart`

### Resultados de la Suite (6 pruebas / 18 requisitos):
| ID | Prueba Automatizada | Resultado |
|---|---|:---:|
| T-01 | O-020 con 35 slots disponibles muestra exactamente 8 tarjetas y contador `"8 horarios mostrados de 35 disponibles"` | **PASÓ** |
| T-02 | O-020 con 6 slots disponibles muestra exactamente 6 tarjetas y contador `"6 opciones disponibles"` | **PASÓ** |
| T-03 | O-020 con 0 slots disponibles muestra el estado vacío informativo correspondiente | **PASÓ** |
| T-04 | Selección de horario posterior al 8º (15:00) en O-021 regresa a O-020 con banner destacado y botón de confirmación activo | **PASÓ** |
| T-05 | O-021 muestra todos los horarios de la jornada sin límite (35 slots) y conserva ocupados en rojo | **PASÓ** |
| T-06 | Sincronización de duración (45 min) y recálculo dinámico al cambiar a 90 min | **PASÓ** |

- **Análisis Estático:** `flutter analyze lib/features/appointments/` -> **0 issues found** (cero errores ni advertencias).
- **Pruebas del Módulo Appointments:** 35 de 35 pruebas unitarias y de widgets pasaron al 100%.

---

## 4. EVIDENCIAS OBJETIVAS EN EMULADOR (`emulator-5554`)

Todas las capturas fueron ejecutadas en vivo en el dispositivo `emulator-5554` con la aplicación compilada e instalada:

1. **`01_o020_max_8_horarios_mostrados.png`:**
   Muestra el formulario O-020 con el paciente seleccionado, la sección de Horarios Disponibles con el contador `"8 horarios mostrados de 12 disponibles"`, la cuadrícula de 8 tarjetas en orden cronológico (09:00 a 14:30) y el enlace `[Ver todos los horarios (12 disponibles)]`.
2. **`02_o020_enlace_ver_todos_los_horarios.png`:**
   Enfoque en la parte inferior de la cuadrícula de 8 tarjetas y el botón `[Ver todos los horarios (12 disponibles)]`.
3. **`03_o021_todos_los_horarios_completos.png`:**
   Pantalla O-021 abierta tras pulsar el enlace, mostrando la totalidad de intervalos disponibles (verde) y ocupados (rojo) sin ningún límite de 8 ni 24.
4. **`04_o021_seleccion_horario_posterior_al_octavo.png`:**
   En O-021, desplazamiento hacia la tarde y selección del horario `15:00` (muy por encima del 8º turno de la mañana), resaltado en azul activo con el botón inferior `"Confirmar Fecha y Hora"` habilitado.
5. **`05_o020_tarjeta_destacada_seleccion_externa.png`:**
   Retorno automático a O-020: se comprueba que el horario `15:00` no fue rechazado. Se visualiza la tarjeta destacada `"Horario seleccionado desde el calendario completo"` con `'15:00 – 16:30 (90 min)'` y botón `'Cambiar'`, con el botón `"Confirmar Cita"` activo.
6. **`06_o020_cambio_duracion_recalculo.png`:**
   Cambio de duración clínica, verificando la reactividad inmediata del cálculo de intervalos disponibles.
7. **`07_o020_confirmacion_exitosa_cita.png`:**
   Pulsación de `"Confirmar Cita"`, persistencia en la base de datos PostgreSQL QA y retorno a la agenda con la cita agendada.

---

## 5. CUMPLIMIENTO DEL PROTOCOLO DE GOBERNANZA DE CREDENCIALES (REGLA 12)

- **Archivo oficial evaluado:** `C:\Project\DentiScan_Secure\CUENTAS_QA_DENTISCAN.xlsx`
- **Operaciones realizadas sobre cuentas QA:**
  - Cuentas creadas: **0**
  - Cuentas modificadas: **0**
  - Cuentas desactivadas / eliminadas: **0**
- **Estado de secretos:** Cumplimiento total del Mandato Supremo de Seguridad (Cero contraseñas o secretos en texto plano en terminal, código fuente, commits ni reportes Markdown).

