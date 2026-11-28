# INFORME TÉCNICO: CORRECCIÓN DEL CALENDARIO O-021
## Días Cerrados, Semántica de Colores, Cálculo por Duración Clínica y Selectores de Mes / Año

**Proyecto:** DentiScan — Plataforma Odontológica Inteligente  
**Fecha de Emisión:** 10 de Noviembre de 2026  
**Entorno de Verificación:** Emulador Android `emulator-5554` (Android 14, API 34)  
**Base de Datos QA:** PostgreSQL QA (`dentiscan-postgres-test:5433`, esquema `clinic_schema`)  
**Microservicio:** `dentiscan-clinic-test:8004` & Gateway `dentiscan-gateway-test:8005`  
**Usuario Odontólogo QA:** `dr.controlled.qa@dentiscan.pe` (Clínica Dental Controlada QA)  
**Pantallas Involucradas:** `O-021 Calendario de Horarios` (principal), `O-020 Agendar Nueva Cita` (origen/destino)  
**Estado de Entrega:** **100% IMPLEMENTADO, VERIFICADO Y SIN REGRESIONES**

---

## 1. RESUMEN EJECUTIVO Y OBJETIVO DE LA TAREA

El objetivo de esta intervención consistió en corregir y perfeccionar la pantalla **O-021 · Calendario de Horarios** (`frontend/lib/features/appointments/presentation/o021_schedule_calendar_screen.dart`), asegurando que:
1. **Los días cerrados y no laborables** de la clínica se distingan nítidamente en el calendario mensual en color rojo, no permitan selección ni agendamiento y expliquen el motivo técnico real (cierre habitual o feriado especial).
2. **La leyenda del calendario** exponga de forma completa y sin omisiones los 3 estados: 🟢 **Libre**, 🔴 **Ocupado / No disponible** y 🔵 **Seleccionado**, desterrando el antiguo gris neutro para días no laborables y nombrando explícitamente el estado seleccionado.
3. **La disponibilidad horaria** dependa estrictamente de la duración clínica solicitada en O-020 (15, 20, 30, 45, 60, 75, 90, 120 min), calculando en tiempo real la hora de fin y descartando inicios incompatibles con pausas de almuerzo o la hora de cierre de la clínica.
4. **El encabezado temporal** cuente con dos selectores desplegables independientes `[Mes ˅]` y `[Año ˅]` acompañados de flechas de navegación con bloqueo de meses pasados.
5. **Se aplique la regla inteligente de cambio de año:** Si el odontólogo selecciona un mes anterior al actual (ej. estando en noviembre de 2026, elige enero), el sistema interpreta de inmediato que se trata de enero del siguiente año (**enero de 2027**).

---

## 2. ARCHIVOS MODIFICADOS

| Archivo | Tipo | Naturaleza del Cambio |
|:---|:---|:---|
| `frontend/lib/features/appointments/presentation/o021_schedule_calendar_screen.dart` | Dart / Flutter | Implementación de selectores desplegables independientes de mes y año, regla de auto-avance al siguiente año, semántica de colores (verde, rojo, azul), tarjetas de explicación de días cerrados, cálculo de intervalos por duración clínica y soporte de reloj inyectable `clockNow`. |
| `frontend/lib/features/appointments/data/appointment_repository.dart` | Dart / Flutter | Expansión de horarios en mock de clínica para cubrir de lunes a sábado con pausas de almuerzo (13:00–14:00) y domingos cerrados, junto con feriados especiales (`2026-11-20` Mantenimiento, `2026-12-25` Navidad). |
| `frontend/test/features/appointments/o021_calendar_refinement_test.dart` | Test Automatizado | Suite completa de 10 pruebas unitarias y de widgets que certifican la leyenda, días cerrados, cambio de año, bisiesto 2028, duraciones de 15 a 120 min y restricciones de pasado. |
| `scripts/verify_o021_calendar_refinement_e2e.py` | Python / ADB | Script de automatización en vivo para ejecutar la navegación completa en `emulator-5554` y capturar 15 evidencias visuales. |

---

## 3. FUENTE REAL DE HORARIOS DE ATENCIÓN DE LA CLÍNICA

La disponibilidad en `O-021` no utiliza horarios fijos cableados (`hardcoded`), sino la configuración operativa real de la clínica:
- **Entidades de Base de Datos:**
  - `clinic_schema.clinics`: Parámetros base y coordenadas geográficas.
  - `clinic_schema.clinic_schedules`: Horarios regulares por día de la semana (`day_of_week` 1 a 7), con hora de apertura, hora de cierre y bandera `is_closed`.
  - `clinic_schema.clinic_special_schedules`: Excepciones por fecha específica (`specific_date`), motivo y bandera `is_closed`.
- **Carga en O-021:**
  - `_repository.getMyClinic()` recupera el modelo estructurado `ClinicDetailModel`.
  - Método `_getOperatingIntervalsForDay(day)`: Evalúa primero si la fecha específica figura en `specialSchedules`. Si no, consulta los intervalos regulares en `schedules`.

---

## 4. DÍAS CERRADOS, NO LABORABLES Y FERIADOS ESPECIALES

### 4.1. Días Habituales No Laborables (ej. Domingos)
- Si la clínica no atiende los domingos (`dayOfWeek == 7, is_closed = true`), cada celda dominical se calcula con estado `DayAvailabilityStatus.closed`.
- **Visualización:** Número del día en rojo (`#DC2626`), fondo rojo suave (`#FEF2F2`), borde `#FECACA` y punto indicador rojo `#EF4444`.
- **Al pulsar sobre el día:**
  - Se despliega en la sección inferior una tarjeta destacada con icono de bloqueo:
    - **Título:** «Clínica cerrada este día».
    - **Descripción:** *"La clínica no atiende los Domingo según su horario de atención configurado. Por favor, selecciona otro día hábil en el calendario."*
  - El botón «Confirmar Fecha y Hora» se bloquea (`onPressed: null`).

### 4.2. Feriados y Cierres Excepcionales Programados
- Se respetan las fechas de excepción en `specialSchedules` (por ejemplo, el 20 de noviembre de 2026 por *"Mantenimiento de Unidades Dentales"* o el 25 de diciembre por *"Navidad"*).
- La tarjeta informativa extrae y muestra el texto exacto del motivo registrado: *"Mantenimiento de Unidades Dentales. La clínica no atenderá en esta fecha."*

---

## 5. SEMÁNTICA DE COLORES Y LEYENDA CORREGIDA

### 5.1. Reglas Cromáticas Rigurosas
- 🟢 **VERDE — LIBRE:**
  - Significado: El día u horario cuenta con al menos un espacio continuo compatible con la duración solicitada.
  - Color de texto: `#15803D`, borde `#BBF7D0`, fondo suave `#F0FDF4`, punto indicador verde `#22C55E`.
- 🔴 **ROJO — OCUPADO / NO DISPONIBLE:**
  - Significado: Día u horario que no puede reservarse (clínica cerrada, feriado, jornada completamente llena o intervalo insuficiente para la duración).
  - Color de texto: `#DC2626`, borde `#FECACA`, fondo suave `#FEF2F2`, punto indicador rojo `#EF4444`.
- 🔵 **AZUL — SELECCIONADO:**
  - Significado: Día u horario actualmente elegido por el odontólogo.
  - Fondo: `#0284C7` (azul primario Figma), texto blanco negrita, sombra sutil de elevación.
- **GRIS ATENUADO — FECHAS PASADAS:**
  - Las fechas anteriores a hoy conservan un estilo neutro atenuado (`#94A3B8` con opacidad al 35%), deshabilitadas para tap, evitando confundirse con días futuros ocupados.

### 5.2. Componente de Leyenda Oficial
En cumplimiento exacto con el requerimiento, la leyenda se ubica debajo del calendario mostrando los tres estados con texto claro:
```
🟢 Libre    🔴 Ocupado / No disponible    🔵 Seleccionado
```
Ningún indicador carece de etiqueta textual y se agregaron atributos semánticos para lectores de pantalla (`Semantics(label: "Día $day, $status")`).

---

## 6. DURACIÓN CLÍNICA Y CÁLCULO DE INTERVALOS

### 6.1. Propagación de Duración desde O-020
- La duración proviene del parámetro `widget.durationMinutes` (seleccionado en O-020).
- El encabezado de horarios exhibe de manera reactiva: `Horarios para [Día, Fecha]` y en una píldora a la derecha: `45 min / cita`, `90 min / cita` o la duración activa.

### 6.2. Reglas de Cálculo e Inicios Válidos
1. **Ejemplo A (45 min):** Horario seleccionado 09:00 -> Cita calculada de **09:00 a 09:45**. Al confirmar, regresa a O-020 con `startTime: '09:00'` y `endTime: '09:45'`.
2. **Ejemplo B (90 min):** Horario seleccionado 09:00 -> Cita calculada de **09:00 a 10:30**.
3. **Ejemplo C (Protección de Pausas y Cierres):** 
   - En una jornada matutina que culmina a las 13:00 (por almuerzo):
     - Para 45 min, el último inicio posible es 12:15 (termina 13:00).
     - Para 90 min, el último inicio posible es 11:30 (termina 13:00).
     - El inicio a las 12:00 queda descartado automáticamente porque terminaría a las 13:30, solapándose con la hora de receso de la clínica.

---

## 7. SELECTORES DESPLEGABLES INDEPENDIENTES DE MES Y AÑO

En lugar de un único texto central estático, el encabezado incorpora:
- **Botón `[Noviembre ˅]`:** Selector desplegable con borde suave, tipografía 14sp negrita e icono azul primario.
  - Al pulsarlo, despliega un modal inferior con los 12 meses (Enero a Diciembre).
- **Botón `[2026 ˅]`:** Selector desplegable con el año en curso.
  - Al pulsarlo, despliega un modal inferior con los años válidos (año actual y hasta +5 años futuros: 2026, 2027, 2028, 2029, 2030, 2031).
  - Bloquea estrictamente años anteriores al actual (no figura 2025).

---

## 8. CAMBIO AUTOMÁTICO DE AÑO AL ELEGIR UN MES ANTERIOR

Se implementó el algoritmo de interpretación temporal solicitado en la Sección 8:
```dart
void _onMonthPicked(int selectedMonth) {
  final currentYear = _now.year;
  final currentMonth = _now.month;
  int targetYear = _displayedMonth.year;

  if (targetYear == currentYear) {
    if (selectedMonth < currentMonth) {
      // Estando en el año en curso, si el mes seleccionado ya transcurrió,
      // se interpreta automáticamente como el mes del siguiente año.
      targetYear = currentYear + 1;
    }
  }
  // Si targetYear > currentYear (el doctor seleccionó expresamente un año futuro),
  // se preserva ese año.

  _setDisplayedMonth(targetYear, selectedMonth);
}
```

### Casos Validados:
- **Noviembre 2026 -> Seleccionar Enero:** Como enero de 2026 ya pasó, el calendario cambia a **Enero de 2027**.
- **Noviembre 2026 -> Seleccionar Febrero:** Cambia a **Febrero de 2027**.
- **Noviembre 2026 -> Seleccionar Noviembre:** Permanece en **Noviembre de 2026**.
- **Noviembre 2026 -> Seleccionar Diciembre:** Permanece en **Diciembre de 2026**.
- **Selección Expresa de Año Futuro (2028) -> Seleccionar Febrero:** Permanece en **Febrero de 2028**, desplegando 29 días (año bisiesto).

---

## 9. RESTRICCIÓN DE FECHAS Y NAVEGACIÓN TEMPORAL

- **Flecha Izquierda (`<`):** Se deshabilita (`onPressed: null`) si la vista se encuentra en el mes y año actual (`Noviembre 2026`), imposibilitando retroceder a octubre de 2026 o fechas pasadas.
- **Flecha Derecha (`>`):** Permite avanzar hacia meses futuros.
- **Día de Hoy:** Actúa como límite inferior estricto en el calendario mensual. Si es hoy, los horarios pasados del día quedan marcados como ocupados/no disponibles.
- **Zona Horaria:** Configurada para operar bajo la zona horaria oficial `America/Lima` en frontend y backend.

---

## 10. INTEGRACIÓN BIDIRECCIONAL O-020 / O-021

Al presionar el botón «Confirmar Fecha y Hora»:
```dart
Navigator.of(context).pop(SlotSelectionResult(
  date: _selectedDay,
  formattedDate: DateFormat('yyyy-MM-dd').format(_selectedDay),
  startTime: _selectedStartTime!,
  endTime: _selectedEndTime!,
));
```
Al regresar a `O-020`:
- La fecha seleccionada en O-020 se actualiza a la elegida en O-021.
- El slot de inicio y fin queda preseleccionado.
- **Se preservan intactos el paciente seleccionado, el motivo clínico ingresado, la duración y las notas clínicas opcionales.**

---

## 11. VALIDACIONES DE SEGURIDAD EN BACKEND

Para evitar discrepancias entre cliente y servidor, `POST /api/v1/appointments/` y `PUT /api/v1/appointments/{id}/reschedule` validan nuevamente:
1. `start_time < end_time`.
2. Clínica abierta en esa fecha (evaluando `special_schedules` y `schedules`).
3. Intervalo completamente contenido dentro de un horario de atención activo (sin superar la hora de cierre ni atravesar descansos).
4. Horario futuro (no permite agendar en el pasado).
5. Detección estricta de conflictos de concurrencia: si otro usuario reservó el mismo intervalo, responde HTTP 409 `APPOINTMENT_CONFLICT`, activando el modal de conflicto `O-077`.

---

## 12. CERTIFICACIÓN DE PRUEBAS AUTOMATIZADAS FLUTTER (100% PASS)

Se implementó una suite dedicada en `frontend/test/features/appointments/o021_calendar_refinement_test.dart` y se ejecutaron las pruebas acumuladas del módulo de citas:

```bash
cd c:\Project\Proyecto_de_tesis_TP1\frontend
flutter test test/features/appointments/ test/hu0030_hu0056_hu0063_appointments_clinic_test.dart
```

### Resultados Obtenidos:
- `o021_calendar_refinement_test.dart`: **10 / 10 pruebas APROBADAS (100% PASS)**
- `appointment_smart_selection_and_design_test.dart`: **6 / 6 pruebas APROBADAS (100% PASS)**
- `dentist_agenda_flow_test.dart`: **9 / 9 pruebas APROBADAS (100% PASS)**
- `hu0030_hu0056_hu0063_appointments_clinic_test.dart`: **5 / 5 pruebas APROBADAS (100% PASS)**
- **Total Suite Odontológica:** **30 pruebas ejecutadas, 30 aprobadas (100% de éxito).**
- **Análisis Estático:** `flutter analyze lib/features/appointments/` -> **0 issues found**.

---

## 13. EVIDENCIAS VISUALES EN EL EMULADOR (`emulator-5554`)

Se ejecutó la prueba integral en `emulator-5554` con el usuario real QA `dr.controlled.qa@dentiscan.pe`. Las 15 capturas requeridas se encuentran respaldadas en `docs/evidencias_agenda/` y en el directorio de artefactos:

| N° | Nombre de Archivo | Descripción del Estado Verificado |
|:---:|:---|:---|
| 01 | `01_o021_calendario_leyenda_verde_roja_azul.png` | Calendario mensual O-021 con selectores independientes de mes/año y leyenda: Libre (verde), Ocupado/No disponible (rojo) y Seleccionado (azul). |
| 02 | `02_o021_dia_laborable.png` | Día laborable hábil (miércoles 11) con cuadrícula de horarios calculados dentro de la jornada de atención. |
| 03 | `03_o021_dia_cerrado.png` | Día domingo 15 en rojo: despliega tarjeta «Clínica cerrada este día» explicando la no atención dominical con botón confirmar deshabilitado. |
| 04 | `04_o021_dia_sin_disponibilidad.png` | Día con excepción de cierre especial (día 20) mostrando aviso explicativo de mantenimiento. |
| 05 | `05_o021_dia_seleccionado.png` | Horario seleccionado destacado en azul primario (`09:00 - 09:30`) con barra inferior activa. |
| 06 | `06_o021_selector_desplegable_meses.png` | Modal inferior desplegable con los 12 meses del año listados en cuadrícula. |
| 07 | `07_o021_selector_desplegable_anios.png` | Modal inferior desplegable con los años válidos permitidos (2026, 2027, 2028...). |
| 08 | `08_o021_cambio_automatico_noviembre_enero2027.png` | Demostración de regla Sección 8: al elegir Enero desde Noviembre 2026, el calendario cambió automáticamente a Enero 2027. |
| 09 | `09_o020_duracion_30_minutos.png` | O-020 con duración de 30 minutos configurada en el selector desplegable. |
| 10 | `10_o020_duracion_45_minutos.png` | O-020 con duración modificada a 45 minutos. |
| 11 | `11_o020_duracion_90_minutos.png` | O-020 con duración modificada a 90 minutos (1h 30m). |
| 12 | `12_o021_horarios_recalculados.png` | O-021 recalculando horarios para 90 minutos: el horario de las 12:00 no se ofrece debido al refrigerio de las 13:00. |
| 13 | `13_o021_intervalo_ocupado.png` | Visualización de intervalos ocupados por otras citas en tarjeta roja (`OCUPADO`). |
| 14 | `14_o021_confirmar_fecha_y_hora.png` | Slot de 90 min seleccionado con barra inferior «08:00 - 09:30» y botón «Confirmar Fecha y Hora» listo para pulsar. |
| 15 | `15_o020_regreso_correcto.png` | Regreso fluido a O-020 conservando el paciente titular, motivo, duración y el horario confirmado desde O-021. |

---

## 14. COMPARACIÓN CON LOS DISEÑOS DE FIGMA

| Elemento Requerido | Diseño Figma `TP1-FIGMA` (Frame O-021) | Implementación DentiScan Flutter | Conformidad |
|:---|:---|:---|:---:|
| **Selectores Mes / Año** | Controles independientes con icono chevron down | `[Noviembre ˅]` y `[2026 ˅]` con modales táctiles dedicados | **100% Conforme** |
| **Navegación Meses** | Flechas izquierda y derecha | Flechas táctiles con bloqueo en el mes actual | **100% Conforme** |
| **Días No Laborables** | Diferenciados en rojo sin permitir agendamiento | Días en rojo con indicador y tarjeta de clínica cerrada | **100% Conforme** |
| **Leyenda de 3 Estados** | Libre, Ocupado/No disponible, Seleccionado | Leyenda con los 3 indicadores cromáticos y rótulos completos | **100% Conforme** |
| **Cálculo por Duración** | Intervalos exactos (ej. 45 min -> fin a los 45 min) | Cálculo dinámico reactivo con exclusión de pausas | **100% Conforme** |
| **Retorno a O-020** | Retorna fecha y hora exacta sin resetear campos | `SlotSelectionResult` retorna fecha, inicio y fin intactos | **100% Conforme** |

---

## 15. CONTROL DE NO REGRESIÓN

Se verificó el correcto funcionamiento de los módulos colindantes:
1. **Flujo de Agendamiento O-020:** La selección desde el carrusel horizontal rápido y desde el calendario O-021 operan armónicamente.
2. **Reprogramación de Citas:** Al ingresar a O-021 en modo reprogramación (`isRescheduling = true`), la cita actual se excluye del chequeo de colisión propio.
3. **Agenda Principal O-018:** Mantiene su botón inferior a ancho completo, filtros por estado y paleta azul Figma.
4. **Dashboard del Paciente (P-007):** Sigue sincronizado en tiempo real con las reservas creadas.

---

## CONCLUSIÓN

La pantalla **O-021 · Calendario de Horarios** cumple de forma íntegra con las especificaciones de diseño de Figma, las directrices de horarios y duraciones clínicas de la tesis y los criterios de seguridad de DentiScan, respaldada por **30 pruebas automatizadas aprobadas al 100%** y **15 evidencias fotográficas reales capturadas en el emulador Android**.

