# INFORME TÉCNICO: LÍNEA AZUL DE HORA ACTUAL Y REGLA DE VISIBILIDAD DE ETIQUETAS EN O-018 (AGENDA ODONTOLÓGICA)

**Fecha:** 11 de Noviembre de 2026  
**Proyecto:** DentiScan — Sistema Integral Odontológico  
**Dispositivo de Validación:** Emulador Android `emulator-5554` (API 34 · 1280x2856)  
**Pantalla:** O-018 · Agenda Odontológica (Figma TP1-FIGMA)  
**Cuenta Odontológica QA:** `dr.controlled.qa@dentiscan.pe` (`Clínica Dental Controlada QA`)  

---

## 1. RESUMEN EJECUTIVO

Se implementó de manera completa y rigurosa la especificación de diseño y comportamiento funcional solicitada para la pantalla **O-018 · Agenda Odontológica**:

1. **Línea Azul de Hora Actual en Tiempo Real:**
   - Se diseñó el widget especializado `CurrentTimeIndicatorLine` que reproduce exactamente la línea horizontal azul de Figma (cápsula izquierda con punto indicador y hora `HH:mm`, junto a una línea azul continua extendida horizontalmente hasta el margen derecho).
   - Basada en la hora de consultorio en zona horaria peruana (`America/Lima`, UTC-5).
   - Se actualiza de forma automática cada minuto mediante un temporizador sincronizado al segundo exacto de cambio de minuto (`_startMinuteTimer()`), sin parpadeos, sin fugas de memoria y con cancelación limpia en `dispose()`.
   - Se inserta cronológicamente en la agenda respetando los cuatro escenarios definidos:
     - **Caso A (Hora previa a la 1ª cita):** Se renderiza antes de la primera cita.
     - **Caso B (Hora entre dos citas):** Se posiciona en el intervalo exacto entre el fin de una cita y el inicio de la siguiente.
     - **Caso C (Hora durante una cita activa / ongoing):** Se integra visualmente en la cabecera interna de la tarjeta de la cita en curso, resaltando el borde de la tarjeta con color primario sin obstruir datos ni botones.
     - **Caso D (Hora posterior a la última cita):** Se ubica después de la última tarjeta.
   - **Visibilidad estricta solo en "Hoy":** La línea azul se muestra exclusivamente cuando el odontólogo consulta el día en curso (`isToday`). Si navega a ayer, mañana o fechas futuras, la línea se oculta por completo; al pulsar el botón `Hoy` o retornar a la fecha actual, la línea reaparece inmediatamente en su posición cronológica.

2. **Regla de Ocultamiento de Etiquetas de Estado en Citas Pasadas:**
   - Las etiquetas de estado (`PROGRAMADA`, `CONFIRMADA`, `CANCELADA`) se muestran **únicamente** en citas que aún no han culminado (`fin_de_cita > fecha_y_hora_actual`).
   - Si `fin_de_cita <= fecha_y_hora_actual`, la etiqueta se oculta en la tarjeta de la lista.
   - Citas en curso y citas futuras conservan visible su etiqueta de estado.
   - **Inmutabilidad de Base de Datos e Integridad del Modal:** La base de datos PostgreSQL (`clinic_schema.appointments`) y el backend conservan intacto su estado original. Al pulsar «Ver» en cualquier cita pasada, el modal `AppointmentDetailModal` se despliega mostrando el estado auténtico (`CONFIRMADA`, `CANCELADA`, etc.), junto al motivo clínico, notas y opciones de gestión.

---

## 2. ARQUITECTURA Y ARCHIVOS MODIFICADOS

### 2.1. Frontend Flutter
- **`frontend/lib/features/appointments/presentation/o018_appointments_agenda_screen.dart`**:
  - Incorporación del parámetro `currentTimeProvider` para inyección determinística de tiempo en tests unitarios y de widgets.
  - Creación del método `_getCurrentTime()` con normalización a hora local (`America/Lima`, UTC-5) garantizando comparabilidad directa con las fechas de citas sin discrepancias de `isUtc`.
  - Creación de `_isAppointmentPast(AppointmentModel app, DateTime currentDateTime)` tolerante a fechas ISO con sufijos `T00:00:00` y tiempos con microsegundos.
  - Implementación de `_buildTimelineView(...)` que evalúa dinámicamente Casos A, B, C y D, así como estados vacíos preservando el scroll libre de `ListView`.
  - Renderizado condicional de `_buildStatusBadge` solo cuando `!isPast`.
  - Construcción del widget `CurrentTimeIndicatorLine`.

### 2.2. Suite Automatizada de Pruebas
- **`frontend/test/o018_current_time_line_and_status_badges_test.dart`**:
  - 35 casos de prueba unitarios y de integración exhaustivos, cubriendo posicionamiento Caso A, B, C, D, ocultamiento en ayer y mañana, restauración con botón Hoy, inmutabilidad de datos en modal, casos de borde en minutos exactos y desmontaje sin fugas.
  - **Resultado:** 35/35 pruebas superadas exitosamente (100% de éxito).
- **`frontend/test/hu0030_reschedule_and_header_test.dart`**:
  - Verificación de no regresión en flujo de reprogramación y cabecera limpia.
  - **Resultado:** 6/6 pruebas superadas exitosamente.

---

## 3. EVIDENCIAS VISUALES EN EMULADOR (`emulator-5554`)

Las evidencias fueron capturadas en vivo sobre el emulador Android API 34 a resolución nativa 1280x2856:

| Evidencia | Archivo | Descripción Técnica |
|---|---|---|
| **01** | `01_o018_hoy_linea_tiempo_actual.png` | **Día de Hoy (11 Nov 2026):** Cita previa Elena Rosales QA (00:30-00:45) con etiqueta de estado oculta; Línea azul en tiempo real `01:39` en posición cronológica (Caso B); Cita futura `09:00-09:15` con etiqueta `PROGRAMADA` visible. |
| **02** | `02_o018_modal_detalle_cita_pasada_status_intacto.png` | **Integridad del Modal:** Al pulsar «Ver» en la cita pasada (Elena Rosales QA), el modal abre mostrando el estado original `CONFIRMADA`, notas clínicas intactas y sin alteración en base de datos. |
| **03** | `03_o018_ayer_sin_linea_etiquetas_ocultas.png` | **Ayer (10 Nov 2026):** Sin línea azul; Citas pasadas tienen sus etiquetas de estado completamente ocultas; Botón de retorno `Hoy` activo en la cabecera. |
| **04** | `04_o018_manana_sin_linea_etiquetas_visibles.png` | **Mañana (12 Nov 2026):** Sin línea azul; Cita futura (Carlos Auditor QA) muestra su etiqueta de estado `PROGRAMADA`. |
| **05** | `05_o018_volver_a_hoy_linea_restaurada.png` | **Retorno a Hoy:** Al pulsar el botón `Hoy`, la agenda retorna a la fecha actual y la línea azul reaparece en su posición exacta con la hora actualizada al minuto actual (`01:45`). |

---

## 4. INFORME DE GOBERNANZA Y PROTOCOLO QA (REGLA 12)

En estricto cumplimiento de la Regla Permanente de Mantenimiento de Cuentas QA y el Protocolo de Seguridad (Cero Texto Plano):
- **Cuentas QA Creadas:** 0
- **Cuentas QA Modificadas:** 0
- **Cuentas QA Desactivadas:** 0
- **Cuentas QA Eliminadas:** 0
- **Estado del Inventario Excel (`CUENTAS_QA_DENTISCAN.xlsx`):** Íntegro y sin modificaciones de estructura ni de credenciales.
- **Base de Datos PostgreSQL QA (`dentiscan_test_db`):** Estados de citas en `clinic_schema.appointments` preservados sin alteraciones destructivas.

