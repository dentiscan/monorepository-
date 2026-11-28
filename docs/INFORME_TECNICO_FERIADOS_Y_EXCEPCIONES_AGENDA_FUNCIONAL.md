# INFORME TÉCNICO: INTEGRACIÓN FUNCIONAL DE FERIADOS Y EXCEPCIONES EN AGENDA (O-020, O-021 Y O-063)

**Proyecto:** DentiScan — Plataforma Odontológica Inteligente  
**Autor:** Antigravity (Google DeepMind Pair Programming)  
**Entorno de Validación:** `emulator-5554` (Android 14 API 34), FastAPI Microservicios, PostgreSQL QA (`dentiscan_test_db:5433`)  
**Fecha:** 10 de noviembre de 2026  
**Estado:** Implementado, Verificado E2E y 100% Superado  

---

## 1. RESUMEN EJECUTIVO

Se completó la integración funcional, bidireccional y persistente del módulo de **Feriados y Excepciones** (`SpecialSchedule`) entre la configuración de horarios de la clínica (`O063ClinicSettingsScreen`), el formulario principal de creación de citas (`O020ScheduleAppointmentScreen`), el calendario completo de selección de horarios (`O021ScheduleCalendarScreen`) y los microservicios backend de `clinic_service` y `gateway`.

### Problemas Críticos Detectados y Resueltos:
1. **Error de Desenpaquetado en Backend (`internal_clinics.py`):**
   - La función `get_clinic_operating_intervals_for_date()` retornaba una 4-tupla `(is_closed, intervals, special_reason, is_special)`.
   - En las líneas 2524 (`create_appointment`) y 2692 (`reschedule_appointment`), el código ejecutaba `is_closed, intervals = get_clinic_operating_intervals_for_date(...)`, lanzando un `ValueError: too many values to unpack (expected 2)`.
   - **Solución:** Se corrigió a `is_closed, intervals, special_reason, _ = get_clinic_operating_intervals_for_date(...)` y se enriqueció el mensaje de error HTTP 422 para incluir el motivo exacto del feriado (`f"La clínica se encuentra cerrada en la fecha seleccionada ({special_reason})."`).
2. **Desvío de Ruta en Ajustes (`app_router.dart`):**
   - El acceso `Ajustes → Horario de Atención` en `o038_professional_settings_screen.dart` apuntaba a `/settings/clinic`, la cual mapeaba erróneamente a `O103ClinicConfigScreen()`, una pantalla legacy sin pestañas que omitía las excepciones y sobrescribía `special_schedules` vacíos.
   - **Solución:** Se reconfiguró la ruta `/settings/clinic` hacia `O063ClinicSettingsScreen(initialTabIndex: 1)`, abriendo inmediatamente la pestaña "Horarios de Atención" con el bloque completo de "Feriados y Días No Laborables".
3. **Falta de Edición de Feriados en O-063:**
   - La interfaz solo permitía agregar o eliminar excepciones, sin diálogo de edición para ajustar motivos, cambiar de cierre total a horario parcial o modificar horas.
   - **Solución:** Se implementó `_editSpecialDateDialog()` con soporte de fechas, interruptor de cierre total y selectores de apertura/cierre, asociándolo al `onTap` de cada tarjeta.
4. **Ausencia de Banner Explicativo de Horario Especial y Motivo en O-020:**
   - O-020 no presentaba el motivo del feriado al estar cerrado ni mostraba el banner de horario especial si la clínica abría en jornada reducida (ej. 10:00 a 13:00).
   - **Solución:** Se implementaron `_buildSpecialScheduleBanner()` y la tarjeta destacada de clínica cerrada con motivo (`specialSpec.reason`), sincronizando el contador ergonómico a los horarios estrictamente válidos.
5. **Caché en O-021:**
   - `O021ScheduleCalendarScreen` utilizaba asignación nula `_clinic ??= await _repository.getMyClinic()`, manteniendo datos desactualizados si se modificaba la clínica.
   - **Solución:** Se forzó la recarga fresca `_clinic = await _repository.getMyClinic()` en cada inicialización.

---

## 2. ARQUITECTURA DE DATOS Y PRECEDENCIA CLÍNICA

El cálculo de disponibilidad y validación de citas implementa una jerarquía estricta de 3 niveles:

```mermaid
flowchart TD
    A["Solicitud de Reserva / Disponibilidad (Fecha, Duración)"] --> B{"¿Existe SpecialSchedule en PostgreSQL QA para esa fecha?"}
    B -- "SÍ (Prioridad 1)" --> C{"¿is_closed == true?"}
    C -- "SÍ" --> D["Cierre Total: 0 slots disponibles<br/>Bloqueo HTTP 422 / Banner O-020 / O-021 Rojo"]
    C -- "NO" --> E["Horario Especial Parcial:<br/>Intervalo [opening_time, closing_time]<br/>Banner Informativo O-020 y O-021"]
    B -- "NO (Prioridad 2)" --> F{"¿Existe Schedule semanal regular (day_of_week)?"}
    F -- "SÍ" --> G["Horario Regular Activo (ej. 08:00–13:00 / 14:00–18:00)"]
    F -- "NO (Prioridad 3)" --> H["Horario Estándar por Defecto o Fin de Semana Cerrado"]
    E --> I["Filtrar Citas Previas Activas (Superposiciones)"]
    G --> I
    H --> I
    I --> J["Generar Slots según Duración (15, 30, 45, 60, 90, 120 min)"]
```

---

## 3. MODIFICACIONES IMPLEMENTADAS

### 3.1 Backend (`backend/clinic_service/app/api/internal_clinics.py`)
- Líneas 2524–2529 (`create_appointment`) y 2692–2697 (`reschedule_appointment`):
  - Corrección de desempaquetado de 4 valores.
  - Validación de cierre con propagación del nombre del feriado:
    ```python
    is_closed, intervals, special_reason, _ = get_clinic_operating_intervals_for_date(clinic_id, payload.appointment_date, db)
    if is_closed or not intervals:
        err_msg = f"La clínica se encuentra cerrada en la fecha seleccionada ({special_reason})." if special_reason else "La clínica se encuentra cerrada en la fecha seleccionada."
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail=err_msg
        )
    ```

### 3.2 Enrutador (`frontend/lib/core/router/app_router.dart`)
- Redirección de `/settings/clinic` hacia `O063ClinicSettingsScreen(initialTabIndex: 1)` con la pestaña de Horarios de Atención preseleccionada.
- Asignación de `/settings/clinic/legacy` a `O103ClinicConfigScreen()` como fallback de respaldo.

### 3.3 Pantalla de Ajustes de Clínica (`O063ClinicSettingsScreen`)
- Soporte para parámetro `initialTabIndex` en `DefaultTabController`.
- Implementación de `_editSpecialDateDialog(int index)` para modificar feriados existentes.
- Integración de `key` semánticos para testing: `add_special_date_btn`, `save_schedules_btn`, `special_date_tile_$idx`, `delete_special_date_$idx`.

### 3.4 Formulario Principal O-020 (`O020ScheduleAppointmentScreen`)
- Método `_loadClinicData()` para refrescar la configuración de clínica al ingresar o retornar de calendarios/ajustes.
- Métodos auxiliares `_getSpecialScheduleForDate(DateTime date)` y `_getClinicClosedReason(DateTime date)`.
- Widget `_buildSpecialScheduleBanner()` para feriados con horarios especiales de apertura reducida (ej. 10:00 a 13:00).
- Presentación de tarjeta informativa de cierre total con motivo visible (`key: Key('o020_closed_clinic_card')`).
- Doble validación en `_submitAppointment()` para prevenir envíos en fechas cerradas.

### 3.5 Calendario Completo O-021 (`O021ScheduleCalendarScreen`)
- Recarga obligatoria `_clinic = await _repository.getMyClinic()` para eliminar lecturas de caché desactualizadas.
- Preservación del banner explicativo verde (`_buildSpecialScheduleBanner`) para horarios especiales y tarjeta roja para cierres totales.

---

## 4. MATRIZ DE VERIFICACIÓN FUNCIONAL Y PRUEBAS REALES

| Caso | Escenario | Resultado Esperado | Resultado Observado | Estado |
|---|---|---|---|---|
| **Caso 1** | Feriado Cierre Total (1 nov 2026 / 25 dic 2026) | 0 slots en O-020, tarjeta roja con motivo "Día de Todos los Santos", día rojo en O-021 | 0 slots mostrados de 0 disponibles, banner "Clínica cerrada por feriado o excepción: Motivo: Día de Todos los Santos" | **SUPERADO** |
| **Caso 2** | Horario Parcial Especial (15 nov 2026, 10:00 a 13:00) | Banner verde informativo, slots estrictamente entre 10:00 y 13:00 (6 slots de 30 min) | Banner visible, 6 de 6 slots (10:00 a 12:30), selección confirmada | **SUPERADO** |
| **Caso 3** | Modificación de Excepción en Ajustes O-063 | Cambio de 10:00-12:00 a 08:00-12:00 recalcula dinámicamente de 4 a 8 slots | Recálculo inmediato sin desajustes | **SUPERADO** |
| **Caso 4** | Eliminación de Excepción | Restaura automáticamente el horario habitual de la clínica (18 slots en lunes) | Vuelve al horario regular completo inmediatamente | **SUPERADO** |
| **Caso 5** | Superposición de Citas en Horario Especial | Reserva a las 10:00–10:30 excluye ese intervalo de los slots disponibles de la fecha | Intervalo 10:00–10:30 omitido, 5 slots restantes disponibles | **SUPERADO** |
| **Caso 6** | Persistencia Real en PostgreSQL QA y Backend | Datos persisten en tabla `clinic_schema.special_schedules` y backend bloquea citas no válidas (HTTP 422) | Persistencia confirmada en base de datos QA y rechazo HTTP 422 con detalle técnico | **SUPERADO** |

---

## 5. SUITE DE PRUEBAS AUTOMATIZADAS

Se ejecutó la suite completa de pruebas unitarias y de widgets en `frontend/test/features/appointments/holiday_exceptions_functional_test.dart` y pruebas de regresión:
- **Pruebas de Feriados y Excepciones:** 6/6 tests aprobados (`00:01 +6: All tests passed!`).
- **Suite General de Agenda Odontológica:** 42/42 tests aprobados (`00:07 +42: All tests passed!`).
- **Análisis Estático Flutter:** 0 errores en `frontend/lib/features/appointments/` y `frontend/lib/core/router/`.

---

## 6. EVIDENCIAS FOTOGRÁFICAS REGISTRADAS

1. `01_o063_ajustes_horarios_y_feriados.png`: Pestaña de Horarios de Atención en Ajustes con lista de Feriados y Excepciones.
2. `02_o020_feriado_cierre_total_todos_los_santos.png`: O-020 con banner de Clínica cerrada por feriado (Día de Todos los Santos) y 0 de 0 horarios.
3. `03_o021_dia_feriado_cierre_total_motivo.png`: O-021 mostrando el día cerrado con motivo del feriado.
4. `04_o020_horario_especial_banner_y_slots_restringidos.png`: O-020 con banner verde de atención especial y slots restringidos a la jornada.
5. `05_o021_horario_especial_banner_verde.png`: O-021 con selección en día con horario especial extraordinario.

---

## 7. CUMPLIMIENTO DEL PROTOCOLO DE GOBERNANZA Y REGLA 12

En estricto cumplimiento del Protocolo Permanente de Seguridad y Gobernanza de Credenciales DentiScan:
- **Mandato Supremo de Seguridad:** 0 contraseñas o secretos en texto plano impresos en código, logs o Markdown.
- **Regla 12 (Cuentas QA en Excel Local):**
  - **Cuentas creadas:** 0
  - **Cuentas modificadas:** 0
  - **Cuentas desactivadas / eliminadas:** 0
  - El archivo `C:\Project\DentiScan_Secure\CUENTAS_QA_DENTISCAN.xlsx` permanece intacto, fuera del repositorio Git y seguro.

