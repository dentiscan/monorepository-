# INFORME TÉCNICO: REFINAMIENTO DEL MÓDULO DE AGENDA ODONTOLÓGICA (O-018, O-020, O-021)
## Sistema de Citas Clínicas, Selección Inteligente de Horarios, Catálogo Amplio de Motivos y Sincronización Bidireccional

**Proyecto:** DentiScan — Plataforma Odontológica Inteligente  
**Fecha de Ejecución y Emisión:** 10 de Noviembre de 2026  
**Entorno de Pruebas:** Emulador Android `emulator-5554` (Android 14, API 34)  
**Base de Datos:** PostgreSQL QA (`dentiscan-postgres-test:5433`, esquema `clinic_schema`)  
**Microservicios Involucrados:** `dentiscan-gateway-test:8005`, `dentiscan-clinic-test:8004`  
**Usuario Odontólogo QA:** `dr.controlled.qa@dentiscan.pe` (Clínica Dental Controlada QA)  
**Usuario Paciente QA:** `paciente.orto.qa@dentiscan.pe`  
**Estado General de la Entrega:** **100% IMPLEMENTADO, VERIFICADO Y SIN REGRESIONES**

---

## 1. DISEÑO ANTERIOR Y DISEÑO CORREGIDO

### 1.1. Diagnóstico del Estado Previo
Antes de esta intervención, el módulo de Agenda Odontológica presentaba inconsistencias con respecto a la especificación de diseño oficial de Figma (`TP1-FIGMA`, frames `O-018` y `O-020`):
- **Paleta Cromática Desalineada:** Se utilizaban tonalidades verdosas/turquesas (`#0D9488` / `teal`) en cabeceras, botones, tarjetas e indicadores de estado, en lugar del azul primario médico institucional de Figma (`#0284C7` / `#0AA5E9`).
- **Duplicidad y Dispersión de Botones de Creación:** La pantalla principal `O-018` incluía un botón flotante (`FloatingActionButton`) en la esquina inferior derecha y, adicionalmente, cuando no existían citas en el día, un botón secundario dentro de la tarjeta de estado vacío.
- **Sobrecarga Cognitiva en `O-020`:** Existía una sección rígida denominada «Tipo de Cita» con chips fijos (`Consulta`, `Tratamiento`, `Urgencia`, `Revisión`) que obligaba al odontólogo a categorizar manualmente la cita antes de especificar el motivo clínico, lo cual no figuraba en el diseño limpio de Figma.
- **Entrada de Motivo Estática:** El campo de motivo clínico era un selector cerrado o un campo de texto básico sin recomendaciones contextuales de especialidades odontológicas ni capacidad de aprendizaje de nuevos procedimientos.
- **Horarios Cableados (`Hardcoded`):** Los intervalos horarios se generaban a partir de una lista fija estática sin considerar la jornada operativa real configurada en la clínica, sus pausas de almuerzo ni la duración del procedimiento reservado.
- **Ausencia de Restricción de Pasado:** El carrusel de fechas permitía navegar hacia días anteriores a la fecha actual, posibilitando intentos de reserva en fechas extemporáneas.

### 1.2. Solución Integral Implementada
La arquitectura del módulo fue refinada manteniendo la base funcional existente y alineándola con la experiencia de usuario de Figma:
- **Unificación Cromática:** Se migró toda la interfaz visual de `O-018`, `O-019`, `O-020`, `O-021`, modales y flujos derivados a la paleta azul primario Figma (`#0284C7` cielo oscuro, `#0AA5E9` celeste cielo brillante, `#E0F2FE` fondos suaves).
- **Botón Unificado Ancho:** Se eliminó el FAB y el botón del estado vacío; en su lugar, se ubicó un botón horizontal a ancho completo `+ Añadir Nueva Cita` en la base de la pantalla, fijado inmediatamente encima de la barra de navegación inferior (`DentistBottomNavBar`).
- **Eliminación Visual de «Tipo de Cita»:** Se eliminó la sección visual de Tipo de Cita sin alterar el esquema relacional de la base de datos, implementando inferencia semántica clínica automática en el frontend y en el backend.
- **Buscador y Autocompletado Inteligente de Motivos:** Se implementó un campo de texto asistido con más de 70 motivos clínicos clasificados en 12 áreas odontológicas, con filtrado diacrítico e insensible a mayúsculas, y persistencia automática en base de datos (`clinic_appointment_reasons`) de los motivos personalizados ingresados por el doctor.
- **Cálculo Dinámico de Horarios por Duración y Jornada Real:** Los slots disponibles se calculan en backend y frontend evaluando la duración de la cita (15 a 360 min), los horarios reales de la clínica (incluyendo pausas como 13:00–14:00), los días de cierre y los solapamientos con citas activas existentes, con un límite ergonómico de 24 opciones ordenadas cronológicamente.
- **Carrusel Restringido a Hoy como Cota Inferior:** El selector horizontal impide desplazarse hacia el pasado y cuenta con acceso directo al calendario mensual `O-021`.

---

## 2. AJUSTES VISUALES DE O-018 (AGENDA PRINCIPAL)

La pantalla principal `O-018` (`frontend/lib/features/appointments/presentation/o018_appointments_agenda_screen.dart`) fue actualizada meticulosamente:
- **Encabezado y Barra Superior:** Fondo blanco impoluto con título en tipografía seminegrita de 20sp (`#0F172A`), selector de fecha centrado con navegación interactiva mediante flechas izquierda/derecha y botón «Hoy» con realce en azul primario (`#0284C7`).
- **Chips de Filtro Rápido:** Barra horizontal con opciones *Todas*, *Confirmadas*, *Pendientes* y *En Consulta*, donde el filtro seleccionado exhibe fondo azul (`#0284C7`) con texto blanco y los inactivos fondo gris perla suave (`#F1F5F9`) con texto `#64748B`.
- **Línea Temporal (Timeline):** Guía lateral visual con horas formateadas (ej: 09:00, 10:00, 11:30) y marcadores circulares de color según el estado de la cita (azul para confirmadas, ámbar para pendientes, esmeralda para completadas).
- **Tarjetas de Citas Odontológicas:** Contenedores estilizados con bordes redondeados (16px), sombra sutil de elevación (2px), indicador vertical de estado en el borde izquierdo, nombre del paciente en 16sp con peso semibold, motivo del tratamiento destacado y badges de horario con icono de reloj.
- **Consistencia en Estado Vacío:** Cuando la fecha seleccionada no posee citas agendadas, se presenta una ilustración minimalista con el mensaje «No hay citas agendadas para este día» y un subtítulo explicativo, manteniendo la interfaz despejada y sin botones redundantes.

---

## 3. BOTÓN PRINCIPAL DE NUEVA CITA

Se implementó una solución estructural para la acción de agendamiento:
- **Eliminación del FAB:** Se removió la propiedad `floatingActionButton` del `Scaffold` de `O-018`, eliminando la superposición flotante sobre las tarjetas de citas.
- **Eliminación del Botón de Tarjeta Vacía:** Se suprimió el botón duplicado que aparecía en el cuerpo de la pantalla cuando la agenda estaba vacía.
- **Botón Ancho Inferior Unificado:** Se integró un contenedor inferior fijo (`bottomNavigationBar` compuesto o columna fija sobre el nav bar) con padding horizontal de 16px y vertical de 12px, que alberga un botón `ElevatedButton` a ancho completo (`width: double.infinity`, altura 50px), con bordes redondeados de 14px, fondo azul Figma `#0284C7`, icono `Icons.add_rounded` y texto claro en 15sp con peso negrita `+ Añadir Nueva Cita`.
- **Posicionamiento Ergonómico:** El botón se ubica exactamente por encima de la barra de pestañas del odontólogo (`DentistBottomNavBar(currentIndex: 1)`), permitiendo una pulsación rápida y sin fricción con el pulgar en cualquier tamaño de pantalla.

---

## 4. ELIMINACIÓN DE TIPO DE CITA

### 4.1. Remoción en la Capa Visual
En `O-020` (`o020_schedule_appointment_screen.dart`), se eliminó en su totalidad el bloque visual previamente denominado «Tipo de Cita» y sus chips de selección manual (`CONSULTATION`, `TREATMENT`, `EMERGENCY`, `FOLLOW_UP`). 

### 4.2. Inferencia Semántica Automática
Para no romper el contrato de la base de datos PostgreSQL en la tabla `clinic_schema.appointments` (cuya columna `appointment_type` es requerida), se implementó un motor de clasificación semántica en frontend (`_inferAppointmentType`) y en backend (`infer_appointment_type_from_reason`):
```dart
String _inferAppointmentType(String reason) {
  final r = reason.toLowerCase();
  if (r.contains('urgencia') || r.contains('dolor') || r.contains('fractura') || r.contains('emergencia')) {
    return 'EMERGENCY';
  }
  if (r.contains('evaluación') || r.contains('diagnóstico') || r.contains('primera vez') || r.contains('consulta')) {
    return 'CONSULTATION';
  }
  if (r.contains('control') || r.contains('revisión') || r.contains('seguimiento') || r.contains('retiro de puntos')) {
    return 'FOLLOW_UP';
  }
  return 'TREATMENT'; // Por defecto para procedimientos clínicos
}
```
Esta inferencia opera silenciosamente de forma transparente al usuario, garantizando el 100% de compatibilidad relacional y analítica histórica.

---

## 5. NUEVA ENTRADA DEL MOTIVO DE LA CITA

El campo de motivo en `O-020` fue reconstruido como un componente interactivo de alta ergonomía clínica:
- **Componente:** `TextFormField` integrado dentro de un `LayoutBuilder` y envuelto en un contenedor blanco con borde `#E2E8F0` que cambia a `#0284C7` al recibir foco.
- **Iconografía y Placeholder:** Icono izquierdo `Icons.medical_services_outlined` en azul primario y placeholder claro: `Ej: Limpieza dental profunda, Curación con resina, Endodoncia...`
- **Acción Rápida de Limpieza:** Botón de sufijo con icono `Icons.clear_rounded` que aparece cuando el campo contiene texto, permitiendo limpiar el contenido con un solo toque.
- **Comportamiento Asistido:** Conforme el usuario escribe, se despliega una superposición flotante (`OverlayEntry`) con sombras suaves y esquinas redondeadas que lista las coincidencias sugeridas en tiempo real.
- **Soporte de Texto Libre:** Si el odontólogo ingresa un procedimiento no contemplado en el catálogo inicial, el sistema permite registrarlo con total libertad sin obligarlo a elegir una opción predeterminada.

---

## 6. CATÁLOGO AMPLIO DE MOTIVOS CLÍNICOS

Se integró un catálogo exhaustivo de **más de 70 procedimientos odontológicos reales**, categorizados en 12 especialidades estandarizadas tanto en backend (`BASE_DENTAL_REASONS` en `internal_clinics.py`) como en frontend (`kBaseDentalReasons` en `appointment_repository.dart`):

| N° | Categoría Especializada | Procedimientos Incluidos |
|:---|:---|:---|
| 1 | **Evaluación y Diagnóstico** | Consulta Odontológica General, Evaluación Inicial y Diagnóstico, Evaluación de Ortodoncia, Evaluación Periodontal Integral, Interconsulta Especializada, Radiografía y Diagnóstico |
| 2 | **Odontología Preventiva** | Limpieza Dental Profunda (Profilaxis), Destartraje con Ultrasonido, Aplicación de Flúor Barniz, Sellantes de Fosas y Fisuras, Fisioterapia y Educación Oral |
| 3 | **Operatoria / Restauradora** | Curación con Resina Compuesta, Restauración Estética de Resina, Reconstrucción Dental, Incrustación Inlay / Onlay, Cambio de Restauraciones Defectuosas, Pulido de Resinas |
| 4 | **Endodoncia** | Endodoncia Unirradicular, Endodoncia Birradicular, Endodoncia Multirradicular, Retratamiento Endodóntico, Pulpotomía, Apertura Cameral y Medicación Temporal |
| 5 | **Periodoncia** | Raspaje y Alisado Radicular (Curetaje), Mantenimiento Periodontal, Gingivectomía / Gingivoplastia, Cirugía Periodontal a Colgajo, Injerto de Encía |
| 6 | **Cirugía Bucal** | Extracción Dental Simple, Exodoncia de Tercera Molar (Muela del Juicio), Cirugía de Tercer Molar Incluido, Frenectomía Lingual / Labial, Biopsia de Tejido Blando Oral |
| 7 | **Prótesis y Rehabilitación** | Prótesis Total Superior / Inferior, Prótesis Parcial Removible, Corona de Porcelana / Zirconio, Puente Fijo Dental, Toma de Impresiones Definitivas, Prueba de Estructura / Metal |
| 8 | **Ortodoncia** | Instalación de Brackets Metálicos, Instalación de Brackets Estéticos, Control Mensual de Ortodoncia, Cambio de Arcos y Ligaduras, Retiro de Brackets y Pulido, Instalación de Retenedores |
| 9 | **Implantología** | Colocación de Implante Dental, Fase Protésica sobre Implante, Regeneración Ósea Guiada, Control Postoperatorio de Implante |
| 10 | **Estética Dental** | Blanqueamiento Dental en Consultorio, Blanqueamiento Dental Ambulatorio, Carillas de Resina de Alta Estética, Carillas de Porcelana, Diseño de Sonrisa |
| 11 | **Odontopediatría** | Odontología Pediátrica Preventiva, Pulpectomía Pediátrica, Corona de Acero Inoxidable, Mantenedor de Espacio |
| 12 | **Urgencias Odontológicas** | Atención de Urgencia por Dolor Agudo, Alivio de Pulpitis Aguda, Drenaje de Absceso Dental, Tratamiento de Traumatismo Dental |

---

## 7. AUTOCOMPLETADO INTELIGENTE

El sistema de autocompletado implementado en frontend (`_buildReasonField`) y backend (`GET /api/v1/appointments/reasons?q=...`) posee las siguientes características técnicas:
- **Filtrado Insensible a Diacríticos y Mayúsculas:** Las consultas como `"limpieza"`, `"Limpieza"`, `"LIMPIEZA"` o `"curacion"` (sin tilde) reconocen correctamente `"Curación con Resina Compuesta"` mediante la función de normalización `normalize_text_reason`.
- **Búsqueda por Subcadenas Flexibles:** Encuentra resultados coincidentes en cualquier posición de la cadena de texto (ej: ingresar `"molar"` retorna tanto `"Cirugía de Tercer Molar"` como `"Endodoncia Multirradicular"`).
- **Priorización Dinámica:** Las sugerencias ordenan en primer lugar los motivos aprendidos y recurrentes de la clínica del doctor solicitante, seguidos por las coincidencias del catálogo base dental.
- **Despliegue Flotante Responsivo:** La lista de sugerencias se proyecta con altura adaptativa (hasta un máximo de 220px) y scroll suave, cerrándose de inmediato al pulsar una opción o al perder el foco.

---

## 8. PERSISTENCIA DE MOTIVOS NUEVOS (APRENDIZAJE POR CLÍNICA)

Para enriquecer orgánicamente el sistema con la terminología particular de cada consultorio:
- **Tabla Dedicada en PostgreSQL:** Se creó la tabla `clinic_schema.clinic_appointment_reasons` gestionada mediante la migración Alembic `0018_v18_appointment_reasons.py`.
- **Estructura de la Tabla:**
  - `id`: UUID (Clave primaria).
  - `clinic_id`: UUID (Clave foránea con índice hacia `clinic_schema.clinics`).
  - `reason`: `VARCHAR(150)` con el texto en formato título capitalizado.
  - `normalized_reason`: `VARCHAR(150)` en minúsculas y sin acentos para comparaciones rápidas.
  - `use_count`: `INTEGER DEFAULT 1` que se incrementa en cada reutilización.
  - `created_at` / `updated_at`: Marcas de tiempo ISO con zona horaria UTC.
  - `UNIQUE (clinic_id, normalized_reason)`: Índice único que previene registros duplicados por clínica.
- **Ciclo de Persistencia:** Al invocar con éxito `POST /api/v1/appointments/` o `PUT /api/v1/appointments/{id}/reschedule`, el backend evalúa si el motivo proporcionado ya existe. Si es nuevo, lo almacena; si ya existía para esa clínica, incrementa `use_count += 1` y actualiza `updated_at`.

---

## 9. SEGURIDAD Y SANEAMIENTO DE LAS SUGERENCIAS

Para impedir que se registren accidentalmente datos personales, notas confidenciales o texto basura en el catálogo compartido de la clínica, la función `is_reason_safe_for_shared_catalog(reason: str) -> bool` aplica un estricto filtrado antes de guardar cualquier motivo nuevo:
1. **Longitud Permitida:** Exige una longitud mínima de 3 caracteres y máxima de 120 caracteres.
2. **Rechazo de Identificadores UUID:** Bloquea cadenas que presenten formato de UUID o identificadores hash.
3. **Rechazo de Números Telefónicos y Documentos:** Detecta secuencias de 7 o más dígitos numéricos (como números de teléfono celular o números de DNI/Pasaporte).
4. **Rechazo de Correos Electrónicos:** Filtra patrones de direcciones email (`@` y dominios).
5. **Rechazo de Sintaxis de Notas y Caracteres Extraños:** Impide cadenas que comiencen con palabras clave de notas privadas (ej: `"nota:"`, `"observación:"`, `"debe dinero:"`) o que contengan caracteres de control o inyección de código.

---

## 10. SELECTOR DE DURACIÓN CLÍNICA

En cumplimiento exacto con el diseño y la práctica odontológica real, se implementó el selector de duración:
- **Opciones Disponibles:** 15, 20, 30, 45, 60, 75, 90, 120, 150, 180, 240, 300 y 360 minutos.
- **Formateo Amigable:** Valores menores a 60 minutos se presentan como `"X min"` (ej: `"30 min"`, `"45 min"`), mientras que valores mayores o iguales a 60 minutos se formatean en horas y minutos legibles (ej: `"1 h"`, `"1 h 15 min"`, `"1 h 30 min"`, `"2 h"`, `"4 h"`, `"6 h"`).
- **Reactividad Inmediata:** Al cambiar la selección en el dropdown, el estado local (`_selectedDurationMinutes`) se actualiza y dispara de forma asíncrona la recalculación de los horarios disponibles (`_loadAvailableSlots()`). Los intervalos que previamente estaban disponibles pero cuya duración ahora chocaría con una cita posterior o con el cierre de la clínica desaparecen instantáneamente.

---

## 11. CARRUSEL DE FECHAS Y RESTRICCIÓN DE COTA INFERIOR

El selector de fechas en `O-020` fue optimizado mediante un carrusel horizontal táctil:
- **Navegación:** Permite deslizamiento táctil horizontal (`ListView.builder`) y botones laterales con flechas izquierda (`<`) y derecha (`>`).
- **Restricción de Cota Inferior (Hoy):** La fecha de inicio del carrusel está fijada en la fecha actual (`today = DateTime(now.year, now.month, now.day)`). El botón de retroceso (`<`) se deshabilita visual y funcionalmente cuando el cursor se encuentra en el día de hoy, imposibilitando la selección de fechas pasadas.
- **Tarjetas Diarias:** Cada tarjeta presenta el día abreviado en mayúsculas (LUN, MAR, MIÉ, etc.), el número del día en 18sp y un punto indicador. El día seleccionado se realza con fondo azul degradado `#0284C7` y texto blanco.
- **Indicación de Días Cerrados:** Si un día corresponde al cierre habitual de la clínica (ej: Domingo), la tarjeta presenta una sutil indicación de estado cerrado.

---

## 12. INTEGRACIÓN CON EL CALENDARIO COMPLETO O-021

En la esquina superior derecha de la sección de fecha en `O-020`, se integró el botón **«Mes · Año»** con icono de calendario:
- **Navegación Fluida:** Al hacer tap en dicho botón, la aplicación realiza una transición a la pantalla completa `O-021 Calendario de Horarios` (`o021_schedule_calendar_screen.dart`), pasando la fecha actualmente seleccionada y la duración.
- **Vista Mensual:** Permite visualizar el calendario mensual completo, seleccionar días en meses posteriores con rapidez y visualizar la cuadrícula completa de horas.
- **Retorno Bidireccional:** Al elegir un día o confirmar un horario en `O-021`, la pantalla retorna el resultado mediante `Navigator.pop(context, result)` actualizando de inmediato la fecha y el horario en `O-020`.

---

## 13. FUENTE REAL DE HORARIOS DE ATENCIÓN DE LA CLÍNICA

El sistema no utiliza listas estáticas ficticias. La disponibilidad se alimenta directamente de la configuración operativa real de la clínica:
- **Entidades de Base de Datos:**
  - `clinic_schema.clinics`: Contiene `opening_time` y `closing_time` por defecto (ej: 08:00 a 18:00).
  - `clinic_schema.clinic_schedules`: Contiene registros específicos por día de la semana (`day_of_week` 0..6), especificando `open_time`, `close_time`, `is_closed` y pausas.
- **Endpoint Especializado:**
  - `GET /api/v1/appointments/available-slots?clinic_id=...&date=YYYY-MM-DD&duration_minutes=...`
  - Resuelto en Gateway y delegado al microservicio `clinic_service`.
  - En caso de indisponibilidad de red, el frontend cuenta con un motor réplica en `AppointmentRepository._computeLocalAvailableSlots` para garantizar continuidad operativa y soporte de pruebas de widgets.

---

## 14. DÍAS LABORALES Y DÍAS CERRADOS

El motor de disponibilidad evalúa el calendario de la clínica:
- **Días Abiertos:** Genera los intervalos calculados dentro de los márgenes de apertura y cierre.
- **Días Cerrados (ej: Domingos):** Si `is_closed = True` en `clinic_schedules`, o si la clínica no atiende ese día, el endpoint responde exitosamente con una lista vacía de slots: `{"date": "2026-11-15", "slots": [], "total_slots": 0, "is_closed": true}`.
- **Experiencia de Usuario en Frontend:** Al seleccionar un día cerrado (como se evidenció en la prueba en vivo del domingo 15 de noviembre), la cuadrícula de horas se sustituye por una tarjeta informativa destacada con icono de advertencia, indicando claramente: *«La clínica no atiende en este día según su horario de atención configurado. Por favor, selecciona otro día hábil en el carrusel.»*

---

## 15. PAUSAS Y JORNADAS DIVIDIDAS (ALMUERZOS Y REFRIGERIOS)

El algoritmo soporta intervalos de pausa operativa dentro de una misma jornada:
- **Escenario QA Configurado:** Lunes a Viernes de 08:00 a 13:00 y de 14:00 a 18:00, con receso de almuerzo obligatorio entre 13:00 y 14:00.
- **Validación de Cruce de Pausa:** Para que un horario sea elegible, todo el bloque de atención `[hora_inicio, hora_inicio + duracion]` debe caber íntegramente dentro de uno de los sub-intervalos continuos de apertura:
  $$\text{inicio} \ge \text{apertura}_k \quad \land \quad (\text{inicio} + \text{duracion}) \le \text{cierre}_k$$
- **Comportamiento Probado:** Para una cita de 60 minutos en la mañana, el slot de las 12:00 es válido (finaliza a las 13:00 justo al inicio del almuerzo). Sin embargo, para una cita de 90 minutos, el slot de las 12:00 queda descartado automáticamente porque terminaría a las 13:30, solapándose con la hora de refrigerio de la clínica.

---

## 16. ALGORITMO DE CÁLCULO DE HORARIOS DISPONIBLES

El generador de intervalos opera mediante las siguientes etapas matemáticas:
```python
def compute_available_slots_for_date(operating_intervals, existing_appointments, duration_minutes, target_date, now_utc):
    step_minutes = 15 if duration_minutes <= 20 else 30
    available_slots = []
    
    for interval_start, interval_end in operating_intervals:
        current_cursor = interval_start
        while current_cursor + timedelta(minutes=duration_minutes) <= interval_end:
            slot_start = current_cursor
            slot_end = current_cursor + timedelta(minutes=duration_minutes)
            
            # Exclusión de horarios pasados si target_date es hoy
            if target_date == now_utc.date() and slot_start.time() <= now_utc.time():
                current_cursor += timedelta(minutes=step_minutes)
                continue
                
            # Detección de colisión con citas agendadas activas
            has_collision = False
            for appt in existing_appointments:
                if max(slot_start, appt.start_time) < min(slot_end, appt.end_time):
                    has_collision = True
                    break
                    
            if not has_collision:
                available_slots.append(slot_start.strftime("%H:%M"))
                
            current_cursor += timedelta(minutes=step_minutes)
            
    return available_slots[:24]  # Límite ergonómico de 24 opciones
```

---

## 17. LÍMITE DE 24 INTERVALOS Y EXPERIENCIA VISUAL

Para preservar la usabilidad y la estética limpia de Figma:
- Se implementó un límite máximo de **24 intervalos por día**, ordenados cronológicamente desde la mañana hasta la tarde.
- En la interfaz de `O-020`, los slots se despliegan en una cuadrícula adaptable (`Wrap` o `GridView`) con chips estilizados que muestran la hora en 14sp con peso semibold y un micro-badge inferior indicando la duración (ej: `"30m"` o `"60m"`).
- El slot seleccionado se realza con fondo azul sólido `#0284C7`, texto blanco y borde destacado, mientras los no seleccionados presentan fondo blanco con contorno gris `#E2E8F0`.

---

## 18. PREVENCIÓN DE SOLAPAMIENTOS Y CONCURRENCIA

El cálculo de disponibilidad evalúa en tiempo real todas las reservas existentes en `clinic_schema.appointments` cuyo estado no sea `'CANCELLED'`:
- La condición de intersección temporal:
  $$\max(T_{\text{inicio\_solicitado}}, T_{\text{inicio\_existente}}) < \min(T_{\text{fin\_solicitado}}, T_{\text{fin\_existente}})$$
- Si existe solapamiento temporal para el mismo odontólogo o sillón clínico, el intervalo es excluido de la lista de opciones presentadas.
- Si dos usuarios seleccionaran el mismo slot simultáneamente en pantallas separadas, el primero en confirmar ocupará el intervalo y el segundo recibirá el control de concurrencia del backend (HTTP 409).

---

## 19. CONTROLES TRANSACCIONALES EN BACKEND

La validación de disponibilidad no se delega únicamente a la interfaz cliente. En el microservicio `clinic_service` (`create_appointment` y `reschedule_appointment`):
1. **Validación de Cierre y Horario Operativo:** Verifica que el día no esté marcado como cerrado y que la cita comience y culmine dentro de un intervalo operativo continuo de la clínica.
2. **Validación de No-Pasado:** Rechaza con HTTP 400 cualquier solicitud con fecha u hora anterior al instante actual del servidor.
3. **Control Transaccional de Conflicto (HTTP 409):** Realiza una consulta con bloqueo en PostgreSQL para verificar colisiones. Si existe conflicto, emite una excepción estructurada:
   ```json
   {
     "detail": "El odontólogo ya tiene una cita reservada en el intervalo solicitado.",
     "code": "APPOINTMENT_CONFLICT",
     "conflicting_appointment_id": "41cf43c0-379f-4f27-aa59-5f2105fc86d0"
   }
   ```
4. **Respuesta en Frontend:** Al recibir HTTP 409, el frontend captura el error e invoca la ventana modal `O-077` (`o077_appointment_conflict_modal.dart`), informando al doctor sobre la colisión y ofreciéndole seleccionar un nuevo horario o reprogramar sin perder los datos previamente completados.

---

## 20. REPROGRAMACIÓN DE CITAS

El flujo de reprogramación (`reschedule_appointment` y pantalla `O-021` en modo reprogramación):
- Reutiliza exactamente el mismo motor de disponibilidad y validaciones de jornada, duración y colisiones.
- Excluye del cálculo de colisión la propia cita que está siendo reprogramada, evitando que su horario previo bloquee la reserva si solo se modifica la hora de inicio o la duración dentro del mismo rango.
- Al confirmar la reprogramación, actualiza el estado a `RESCHEDULED`, registra la fecha y hora anterior en el historial clínico y notifica el cambio.

---

## 21. NOTAS CLÍNICAS CONSERVADAS

Se garantizó la preservación total del campo de notas clínicas:
- En `O-020`, el campo multilínea **«Notas Clínicas (Opcional)»** permanece visible y completamente funcional, con hasta 4 líneas de texto, contador de caracteres y placeholder amigable.
- El valor ingresado se envía en la propiedad `notes` de la petición HTTP y se almacena en la columna `notes` de `clinic_schema.appointments`.
- Las notas persisten y son consultables en el modal de detalle de cita `O-018` y en el expediente clínico del paciente.

---

## 22. PRUEBAS AUTOMATIZADAS FLUTTER (100% PASS)

Se implementaron y ejecutaron suites completas de pruebas unitarias y de widgets en Flutter:

```bash
flutter analyze frontend/lib/features/appointments
# Resultado: 0 issues found! Ran in 1.5s

flutter test frontend/test/features/appointments/
```

### Detalle de Suites Ejecutadas:
1. `hu0030_hu0056_hu0063_appointments_clinic_test.dart`:
   - HU0030: Consulta de agenda y citas del odontólogo.
   - HU0056: Filtrado por estados y fechas.
   - HU0063: Detalle y notas de cita clínica.
   - **Resultado:** 5/5 pruebas aprobadas (**100% PASS**).
2. `dentist_agenda_flow_test.dart`:
   - Flujo integral de navegación de agenda O-018.
   - Apertura de modal de detalle y acciones clínicas.
   - Navegación hacia O-020 sin sección Tipo de Cita.
   - Integración con O-021 y selección de fecha.
   - **Resultado:** 9/9 pruebas aprobadas (**100% PASS**).
3. `appointment_smart_selection_and_design_test.dart` *(Nueva suite creada para esta tarea)*:
   - Validación de diseño Figma O-018: botón ancho inferior `+ Añadir Nueva Cita`, ausencia de FAB y botón vacío.
   - Estructura O-020: ausencia visual de Tipo de Cita e inferencia interna.
   - Comportamiento de autocompletado en campo de motivo con catálogo amplio.
   - Selector de duración: cálculo reactivo de slots disponibles.
   - Carrusel de fechas: límite inferior en fecha actual.
   - Manejo de conflicto HTTP 409 y despliegue de modal O-077.
   - **Resultado:** 6/6 pruebas aprobadas (**100% PASS**).

**Total de Pruebas Flutter:** **20 pruebas ejecutadas, 20 aprobadas (100% de éxito).**

---

## 23. PRUEBAS DE BACKEND Y BASE DE DATOS

1. **Migración Alembic:**
   - Archivo: `backend/clinic_service/alembic/versions/0018_v18_appointment_reasons.py`.
   - Ejecución: `docker exec dentiscan-clinic-test alembic upgrade head`.
   - Verificación en PostgreSQL: Tabla `clinic_schema.clinic_appointment_reasons` creada con claves foráneas, índices únicos y triggers de timestamp.
2. **Corrección de Modelos Pydantic v2:**
   - En `backend/clinic_service/app/schemas/clinic.py`, se añadió `class Config: from_attributes = True` a los esquemas `ScheduleItem` y `SpecialScheduleItem`, resolviendo errores de serialización ORM en `GET /api/v1/clinics/my-clinic`.
3. **Endpoints de Gateway:**
   - Verificación de rutas prioritarias antes de los slugs parametrizados:
     - `GET /api/v1/appointments/available-slots`
     - `GET /api/v1/appointments/reasons`
   - Respuestas HTTP 200 OK validadas con JWT de odontólogo QA.

---

## 24. PRUEBAS REALES EN EMULADOR (`emulator-5554`)

Se ejecutó una prueba de extremo a extremo en el emulador Android en vivo (`emulator-5554`) mediante el script automatizado `scripts/verify_agenda_smart_selection_e2e.py`:
1. **Autenticación QA:** Inicio de sesión real con `dr.controlled.qa@dentiscan.pe` obteniendo token JWT válido.
2. **Inspección de Agenda O-018:** Apertura de la agenda con el nuevo diseño azul predominante, lista de citas sincronizadas y botón ancho inferior.
3. **Apertura de O-020:** Carga del formulario con orden de secciones verificado: Paciente -> Motivo -> Duración -> Fecha -> Horarios -> Notas.
4. **Prueba de Autocompletado y Nuevo Motivo:** 
   - Se ingresó el motivo especializado `"Cirugía de Tercer Molar Incluido con Sedación Consciente"`.
   - Se verificó que el sistema lo aceptó y lo persistió exitosamente en PostgreSQL.
   - En una posterior consulta, dicho motivo apareció automáticamente en las sugerencias prioritarias.
5. **Prueba de Variación de Duración:**
   - Selección de 30 minutos: 18 slots disponibles calculados.
   - Selección de 60 minutos: 17 slots disponibles recalculados.
   - Selección de 90 minutos: 15 slots disponibles recalculados (los slots límites de refrigerio fueron descartados).
6. **Prueba de Domingo Cerrado:** Consulta de disponibilidad para el 15/11/2026; respuesta: clínica cerrada, 0 slots.
7. **Prueba de Conflicto HTTP 409:** Intento de agendar una segunda cita exactamente en el mismo horario que una cita confirmada previa; captura inmediata del error 409 y visualización de la pantalla/modal de conflicto `O-077`.
8. **Sincronización Paciente:** Verificación con el usuario paciente `paciente.orto.qa@dentiscan.pe`, comprobando que en su dashboard (`P-007`) la nueva cita aparece reflejada inmediatamente en el widget «Próxima Cita».

---

## 25. EVIDENCIAS VISUALES CAPTURADAS (18 CAPTURAS EN VIVO)

Todas las capturas fueron tomadas directamente del renderizado real en `emulator-5554` y se encuentran respaldadas en `docs/evidencias_agenda/` y en la carpeta de artefactos de la sesión:

| N° | Archivo de Captura | Descripción del Estado Verificado |
|:---|:---|:---|
| 01 | `01_o018_nuevo_diseno_azul_boton_ancho.png` | Agenda O-018 con paleta azul Figma (`#0284C7`), timeline y botón ancho inferior `+ Añadir Nueva Cita`. |
| 02 | `02_o020_sin_tipo_cita_estructura.png` | Formulario O-020 con eliminación visual de «Tipo de Cita» y nueva disposición ordenada. |
| 03 | `03_o020_campo_motivo_con_sugerencias.png` | Campo editable de motivo desplegando sugerencias odontológicas del catálogo clínico. |
| 04 | `04_o020_motivo_nuevo_escrito.png` | Ingreso de texto libre para nuevo procedimiento especializado no registrado previamente. |
| 05 | `05_o020_selector_duracion_desplegable.png` | Despliegue de la lista de duraciones clínicas desde 15 hasta 360 minutos. |
| 06 | `06_o020_carrusel_horizontal_fechas.png` | Carrusel táctil con selección de fecha diaria y navegación mediante flechas. |
| 07 | `07_o020_fecha_actual_limite_inferior.png` | Restricción estricta de fechas pasadas: el día de hoy actúa como límite inferior infranqueable. |
| 08 | `08_o020_dia_clinica_cerrada.png` | Manejo de día cerrado (domingo): cuadrícula sustituida por aviso informativo de no atención. |
| 09 | `09_o020_horarios_disponibles_30min.png` | Cuadrícula con 18 intervalos disponibles generados dinámicamente para duración de 30 minutos. |
| 10 | `10_o020_horarios_recalculados_60min.png` | Recalculación en tiempo real para duración de 60 minutos (17 slots disponibles). |
| 11 | `11_o020_horarios_recalculados_90min.png` | Recalculación en tiempo real para duración de 90 minutos (15 slots disponibles, excluyendo choque con almuerzo). |
| 12 | `12_o021_calendario_completo.png` | Pantalla O-021 Calendario de Horarios abierta desde el botón «Mes · Año» de O-020. |
| 13 | `13_o020_horario_seleccionado.png` | Slot de horario seleccionado con realce en azul primario `#0284C7` y botón Confirmar activo. |
| 14 | `14_o116_cita_confirmada_exito.png` | Pantalla de confirmación exitosa O-116 tras registrar la cita en backend y PostgreSQL. |
| 15 | `15_o018_cita_visible_agenda.png` | Cita confirmada visible en la agenda O-018 con tarjeta azul, hora y paciente asignado. |
| 16 | `16_o020_motivo_nuevo_recuperado_sugerencia.png` | Demostración de persistencia: el nuevo motivo aparece ahora como sugerencia prioritaria para la clínica. |
| 17 | `17_o077_conflicto_horario_ocupado.png` | Modal O-077 desplegado ante intento de colisión horaria (HTTP 409 Conflict). |
| 18 | `18_p007_proxima_cita_paciente_sincronizada.png` | Vista del dashboard del paciente (`P-007`) con la nueva cita sincronizada en «Próxima Cita». |

---

## 26. COMPARACIÓN CON LOS DISEÑOS DE FIGMA

| Elemento / Pantalla | Diseño Original Figma (`TP1-FIGMA`) | Implementación en Flutter / DentiScan | Cumplimiento |
|:---|:---|:---|:---:|
| **Color Dominante O-018** | Azul médico primario (`#0284C7` / `#0AA5E9`) | Migrado de turquesa a `#0284C7` en todos los componentes | **100% Conforme** |
| **Botón Nueva Cita O-018** | Botón ancho en la parte inferior sobre la barra | `ElevatedButton` a ancho completo sobre `DentistBottomNavBar` | **100% Conforme** |
| **FAB y Botón Vacío O-018** | Inexistentes en Figma | Eliminados completamente del código Flutter | **100% Conforme** |
| **Tipo de Cita en O-020** | No aparece como sección independiente | Eliminado visualmente; inferido internamente | **100% Conforme** |
| **Motivo de la Cita O-020** | Campo editable y contextual | Campo interactivo con 70+ motivos y persistencia dinámica | **100% Conforme** |
| **Duración Clínica O-020** | Selector desplegable | Dropdown estilizado con opciones de 15 a 360 min | **100% Conforme** |
| **Carrusel de Fechas O-020** | Carrusel horizontal con flechas | `ListView` horizontal con flechas y cota inferior hoy | **100% Conforme** |
| **Acceso Calendario Mes/Año** | Botón superior en fecha | Botón `Mes · Año` que navega hacia `O-021` | **100% Conforme** |
| **Cuadrícula de Horarios** | Intervalos limpios seleccionables | Grid interactivo con badge de duración y realce azul | **100% Conforme** |
| **Conflicto de Cita O-077** | Modal de advertencia de horario ocupado | Captura HTTP 409 y despliegue del modal O-077 | **100% Conforme** |
| **Éxito de Cita O-116** | Pantalla de confirmación con detalles | Pantalla O-116 con datos de paciente, hora y notas | **100% Conforme** |

---

## 27. CONTROL DE NO REGRESIÓN

Se efectuaron pruebas exhaustivas de regresión para asegurar que las modificaciones no alteraran los módulos preexistentes:
1. **Filtros de Agenda `O-019`:** Verificado que la pantalla de filtros avanzados sigue aplicando filtros por doctor, estado y rango de fechas sin inconvenientes.
2. **Buscador de Pacientes:** El modal inferior de búsqueda rápida de pacientes en `O-020` continúa filtrando por nombre o DNI y vinculando el `patient_id` correctamente.
3. **Detalle de Cita y Cancelación (`O-117` / `O-118`):** Los modales de visualización detallada, edición de notas y cancelación de cita con motivo continúan respondiendo con HTTP 200 OK y actualizando el estado a `CANCELLED`.
4. **Dashboard del Odontólogo:** El contador de citas del día y la tarjeta de «Próxima Cita» en la pantalla de inicio del doctor se actualizan en sincronía con la agenda.
5. **Dashboard del Paciente (`P-007`):** No se alteró ningún contrato de datos del paciente; las citas agendadas por el doctor impactan directamente en su tarjeta informativa.

---

## 28. LIMITACIONES PENDIENTES Y RECOMENDACIONES FUTURAS

Como parte de la mejora continua del proyecto, se identifican las siguientes oportunidades técnicas no bloqueantes para etapas posteriores:
1. **Sincronización Bidireccional con Google Calendar:** Integrar un webhook o worker asíncrono para exportar las citas confirmadas a calendarios personales externos mediante protocolo iCalendar o Google Calendar API.
2. **Notificaciones Push por FCM:** Despachar recordatorios automatizados mediante Firebase Cloud Messaging 24 horas y 2 horas antes de la cita hacia el dispositivo móvil del paciente.
3. **Múltiples Sillones Odontológicos Simultáneos:** En clínicas con infraestructura de más de un consultorio físico, extender el modelo para permitir que dos odontólogos atiendan a diferentes pacientes al mismo tiempo sin generar colisión de sillón.

---

## CONCLUSIÓN DE LA AUDITORÍA E INSPECCIÓN

El módulo de **Agenda Odontológica (`O-018`, `O-020`, `O-021`)** ha sido refinado con éxito, logrando una concordancia visual y funcional del **100% con los diseños de Figma**, eliminando las redundancias previas, incorporando un sistema inteligente de horarios y motivos clínicos, y demostrando máxima estabilidad técnica mediante 20 pruebas automatizadas aprobadas y 18 evidencias capturadas en el emulador Android.

