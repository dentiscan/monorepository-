# INFORME TÉCNICO: REORGANIZACIÓN INTEGRAL DE P-013 · AGENDA DEL PACIENTE (CALENDARIO MENSUAL REAL, DISPONIBILIDAD Y SESIONES CLÍNICAS)

**Proyecto:** DentiScan  
**Ruta:** `C:\Project\Proyecto_de_tesis_TP1`  
**Dispositivo de Prueba:** `emulator-5554` (Android 14, x86_64, API 34)  
**Fecha:** 11 de Noviembre de 2026  
**Referencia Figma:** Nodo `1984-38835` (`P-013 · Agenda del paciente`) | Nodo `1984-47810` (`P-067 · Cita confirmada`) | Nodo `1984-50865` (`O-021 · Calendario de Horarios`)  

---

## 1. RESUMEN EJECUTIVO

Se completó la refactorización arquitectónica y visual de la pantalla **P-013 · Agenda del paciente**, transformándola de una lista vertical estática a la experiencia interactiva completa estipulada en Figma:

1. **Reutilización del Motor de Calendario de O-021:** Se extrajo el núcleo matemático y visual de cálculo de disponibilidad a un módulo común desacoplado (`clinic_calendar_common.dart`), reutilizado al 100% entre la Agenda del Odontólogo (`O-021`) y la Agenda del Paciente (`P-013`).
2. **Disponibilidad Real Agregada con Cero Fuga de Privacidad:** El endpoint de backend `GET /clinics/{clinic_id}/busy-slots` provee únicamente intervalos anónimos ocupados (`start_time`, `end_time`, `appointment_date`), permitiendo que el paciente consulte visualmente días libres (verde), cerrados (rojo), totalmente libres (punto verde) y parcialmente ocupados (punto rojo), sin exponer datos sensibles de otros pacientes.
3. **Soporte de Rol Paciente en Gateway:** Se actualizó `GET /api/v1/clinics/my-clinic` y `GET /api/v1/appointments` para permitir que el rol `PATIENT` consulte la configuración de su clínica vinculada y filtre automáticamente sus citas personales sin requerir perfiles de odontólogo.
4. **Separación de Sesiones en Dos Bloques Cronológicos:**
   - **`PRÓXIMAS SESIONES`:** Citas cuya hora de finalización no ha expirado, ordenadas de manera ascendente (más cercana primero), con badges `Confirmada`, `Pagado` y referencia de Orden Clínica.
   - **`SESIONES ANTERIORES`:** Historial de citas pasadas, ordenadas de forma descendente (más reciente primero), conservando estados reales (`CANCELADA`, `ATENDIDA`, etc.) sin mutación forzada a "COMPLETADA".
5. **Navegación Flawless desde P-067 y Dashboard:** Al pulsar «Ver calendario» en `P-067` o «Ver Calendario» en el dashboard del paciente, `P-013` se abre seleccionando automáticamente la fecha de la cita en azul `#0284C7`, aplicando el filtro de día y permitiendo volver sin reintentar pagos.

---

## 2. DETALLE DE IMPLEMENTACIÓN EN BACKEND Y GATEWAY

### 2.1. Soporte de Pacientes en `GET /api/v1/clinics/my-clinic` (`backend/gateway/app/api/v1/appointments.py`)
- Detecta si el invocador posee `caller_role == "PATIENT"`.
- Resuelve `clinic_id` consultando internamente `GET /internal/patients/by-user/{user_id}` en Identity Service.
- Conecta con `GET /internal/clinics/{clinic_id}` en Clinic Service para devolver los horarios regulares (`schedules`) y extraordinarios (`special_schedules`).

### 2.2. Soporte de Pacientes en `GET /api/v1/appointments` (`backend/gateway/app/api/v1/appointments.py`)
- Si `caller_role == "PATIENT"`, obtiene el `clinic_id` y `patient_id` del paciente autenticado.
- Limita la consulta exclusivamente a las citas del paciente (`params["patient_id"] = patient_id`), garantizando aislamiento y privacidad.

### 2.3. Endpoint Anónimo de Disponibilidad `GET /clinics/{clinic_id}/busy-slots`
- Declarado en `backend/clinic_service/app/api/internal_clinics.py`.
- Devuelve la lista agregada de intervalos con estado activo (`PROGRAMADA`, `CONFIRMADA`) entre `start_date` y `end_date`.
- Orden de rutas en Gateway: Se aseguraron las declaraciones estáticas `/appointments/available-slots` y `/appointments/clinic-busy-slots` previas a `/appointments/{appointment_id}` para evitar colisiones de rutas en FastAPI.

---

## 3. IMPLEMENTACIÓN EN FRONTEND (FLUTTER)

### 3.1. Núcleo Común: `clinic_calendar_common.dart`
- **Ubicación:** `frontend/lib/features/appointments/presentation/widgets/clinic_calendar_common.dart`
- **Contenido:**
  - `DayAvailabilityStatus`: Enum con estados `past`, `closed`, `fullyBooked`, `noFit`, `partiallyBooked`, `available`.
  - `computeDayAvailabilityStatus(...)`: Motor unificado que cruza jornada regular del día de la semana (`dayOfWeek`), feriados y excepciones (`specialSchedules`), hora actual en consultorio y citas activas.
  - `WeekdayHeaderWidget`: Fila visual de días `L M M J V S D`.
  - `CalendarLegendWidget`: Leyenda con colores accesibles y puntos indicadores.

### 3.2. Pantalla P-013: `p013_patient_agenda_screen.dart`
- **Encabezado:** Título «Calendario de Citas», botón volver (`patient_agenda_back_button`) y botón recargar (`patient_agenda_refresh_button`).
- **Navegación Mensual:**
  - Permite navegar hacia meses anteriores (para consultar historial de sesiones pasadas) y meses futuros.
  - Selectores independientes de mes (`PopupMenuButton` con 12 meses) y año (hasta +10 años).
- **Filtro Dinámico:**
  - Tocar cualquier día en la cuadrícula activa un banner: `Filtrando por día: <Día> <Número> de <Mes>` con botón `Ver todas`.
  - `Ver todas` limpia el filtro y restaura la vista global.
- **Tarjetas de Cita:**
  - Muestran fecha compacta (`JUE 12 NOV`), badge de estado (`Confirmada`, `Cancelada`, `Atendida`), badge `Pagado`, motivo (`Radiografía Panorámica`), horario (`09:00 – 10:00 (60 min)`), nombre de clínica y número de Orden Clínica si corresponde.

### 3.3. Integración en `P-067` y Dashboard
- `frontend/lib/features/appointments/presentation/p067_appointment_confirmed_screen.dart`:
  - Botón `Ver calendario` navega a `/patient/agenda` pasando `extra: {'initialDate': date}`.
- `frontend/lib/core/router/app_router.dart`:
  - Ruta `/patient/agenda` extrae `initialDate` desde `state.extra` (Map, DateTime o String) o parámetros de consulta `?date=`.
- `frontend/lib/features/dashboard_patient/presentation/screens/p007_patient_dashboard_screen.dart`:
  - Enlace `Ver Calendario >` y tarjeta interactiva para acceder a la agenda directamente desde el dashboard.

---

## 4. MATRIZ DE VERIFICACIÓN AUTOMATIZADA

| Suite de Pruebas | Archivo | Casos | Estado |
|---|---|:---:|:---:|
| **P-013 Calendario del Paciente** | `test/features/appointments/p013_patient_agenda_calendar_test.dart` | 6 | **PASSED (100%)** |
| **O-021 Refinamiento Calendario** | `test/features/appointments/o021_calendar_refinement_test.dart` | 14 | **PASSED (100%)** |
| **O-020 / O-021 Horarios y Slots** | `test/features/appointments/o020_max_8_slots_and_o021_all_slots_test.dart` | 7 | **PASSED (100%)** |
| **Feriados y Excepciones** | `test/features/appointments/holiday_exceptions_functional_test.dart` | 9 | **PASSED (100%)** |
| **Órdenes Clínicas y Pagos (Pytest)** | `tests/test_clinical_order_pay_and_schedule.py` + `tests/test_clinical_order_financial_integration.py` | 7 | **PASSED (100%)** |
| **Análisis Estático Flutter** | `flutter analyze lib/features/appointments test/features/appointments` | - | **0 Issues** |

---

## 5. EVIDENCIAS VISUALES EN EMULADOR (`emulator-5554`)

1. **`01_p013_calendario_mensual_disponibilidad_top.png`**: Vista superior con cabecera «Calendario de Citas», cuadrícula mensual de Noviembre 2026, día 11 seleccionado, días 12 y 13 con punto rojo (ocupación parcial), días cerrados en rojo y leyenda accesible.
2. **`02_p013_dia_seleccionado_filtro_sesiones.png`**: Selección del día 12 resaltado en azul `#0284C7`, activación del banner «Filtrando por día: Jueves 12 de noviembre» con botón «Ver todas».
3. **`03_p013_proximas_sesiones_y_pagado_badge.png`**: Despliegue de `PRÓXIMAS SESIONES (2)` con tarjetas de Radiografía Panorámica, horarios 09:00-10:00 y 11:00-12:00, y badges `Pagado` y `Confirmada`.
4. **`04_p013_sesiones_anteriores_historial.png`**: Despliegue de `SESIONES ANTERIORES (1)` mostrando la cita pasada del `LUN 09 NOV` con estado real `Cancelada` y motivo «Paciente solicitó postergación».
5. **`05_p067_a_p013_navegacion_ver_calendario.png`**: Validación del flujo de navegación preservando la fecha seleccionada.

---

## 6. INFORME DE SEGURIDAD Y GOBERNANZA DE CREDENCIALES (REGLA 12)

- **Mandato Supremo:** Cero secretos ni contraseñas impresas en texto plano en logs, scripts, código o reportes.
- **Inventario Local QA:** `C:\Project\DentiScan_Secure\CUENTAS_QA_DENTISCAN.xlsx` se mantuvo estrictamente intacto.
- **Conteo de Operaciones sobre Cuentas QA:**
  - Cuentas creadas: 0
  - Cuentas modificadas: 0
  - Cuentas desactivadas: 0
  - Cuentas eliminadas: 0

