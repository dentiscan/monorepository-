# INFORME TÉCNICO DENTISCAN — CORRECCIÓN DE PRÓXIMA CITA EN P-015 Y O-027, SINCRONIZACIÓN DE CALENDARIOS Y CANCELACIÓN CON MOTIVO OBLIGATORIO

**Proyecto:** DentiScan — Plataforma Clínica Odontológica con IA y Modelos 3D  
**Fecha:** 14 de Noviembre de 2026  
**Autor:** Antigravity (Google DeepMind Agent)  
**Entorno de Pruebas:** Emulador Android `emulator-5554` (Pixel 10 Pro / API 35)  
**Backend:** FastAPI Microservicios (Docker: `dentiscan-gateway-test`, `dentiscan-clinic-test`, `dentiscan-postgres-test:5433`)  
**Frontend:** Flutter SDK 3.x / Dart / GoRouter  
**Documento:** `docs/INFORME_TECNICO_PROXIMA_CITA_P015_O027_CONFIRMACION_CANCELACION.md`

---

## 1. RESUMEN EJECUTIVO

El presente informe documenta la solución integral a la sección **Próxima Cita** en las pantallas:
- **`P-015 · Mi Recuperación Dental`** (Rol: Paciente, `isDentistView: false`).
- **`O-027 · Tratamiento Dental`** (Rol: Odontólogo, `isDentistView: true`).

Se reemplazó el botón genérico previo («Ver Calendario») por la arquitectura de doble área interactiva independiente validada en **`P-007` (Dashboard Inicio del paciente)**:
1. **Área Superior (Cita):** Fecha, horario formateado, motivo de consulta, badge de estado dinámico (`PROGRAMADA` o `CONFIRMADA`) y flecha chevron derecha que abre el calendario correspondiente (`/patient/agenda` para paciente, `/appointments` con preselección de paciente para odontólogo).
2. **Área Inferior (Ubicación de la Clínica):** Icono institucional de ubicación, dirección física real de la clínica y flecha chevron derecha independiente que abre la información y mapa interactivo de la sede (`/patient/clinic-info` para paciente, o ficha clínica para odontólogo).
3. **Estado Vacío Discreto:** Cuando no existen citas futuras válidas, se presenta una tarjeta adaptada por rol con icono de calendario y flecha derecha para agendar o consultar la agenda.

Adicionalmente, se completó la gobernanza de citas en backend y frontend:
- **Confirmación Soberana por el Paciente:** Solo el paciente puede confirmar su propia cita desde `PatientAppointmentConfirmModal`. La cita pasa de `PROGRAMADA` a `CONFIRMADA`, se persiste en PostgreSQL QA, genera evento clínico y notificación al odontólogo, y no permite confirmaciones duplicadas.
- **Cancelación con Motivo Obligatorio:** El paciente puede cancelar citas próximas vigentes. Se desplegó un modal inferior con chips de motivos sugeridos y campo editable. Se valida que el motivo no esté vacío. Al cancelar, el estado pasa a `CANCELADA`, se registra el motivo y actor (`cancelled_by_role="PATIENT"`), se notifica al odontólogo tratante y se libera de inmediato el horario en el calendario.
- **Incoherencia Temporal Resuelta:** Se corrigió el selector de citas para comparar en tiempo real contra `DateTime.now()`, impidiendo que citas pasadas o vencidas aparezcan indebidamente como "próximas".
- **Auditoría de Cancelaciones Históricas:** Se determinó el origen exacto del motivo predeterminado `"Paciente solicitó postergación"` en el código fuente.

---

## 2. ORIGEN DEL MOTIVO HISTÓRICO "PACIENTE SOLICITÓ POSTERGACIÓN"

Durante la auditoría inicial de citas en la base de datos (`clinic_schema.appointments`), se observó la cita histórica `81aae941-f1f1-4c40-aab5-5fd077ac7bd0` con estado `CANCELADA` y motivo `"Paciente solicitó postergación"`.

### Hallazgos de la Investigación de Código:
1. **Archivo de Origen:**  
   [o117_cancel_appointment_dialog.dart](file:///C:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/appointments/presentation/o117_cancel_appointment_dialog.dart#L43)
2. **Línea de Código Previa:**
   ```dart
   final TextEditingController _reasonCtrl = TextEditingController(text: 'Paciente solicitó postergación');
   ```
3. **Causa Técnica:**  
   El diálogo de cancelación del odontólogo (`O-017 / O-117`) inicializaba el campo de texto con ese valor predeterminado como placeholder rígido. Cuando un profesional abría el diálogo y pulsaba directamente «Confirmar Cancelación» sin modificar el texto, o durante la ejecución de las pruebas automatizadas (e.g. HU0030 CA4), ese string se enviaba tal cual al backend.
4. **Ausencia de Cron Job:**  
   Se verificó que **NO existe ningún proceso en segundo plano, daemon ni cron job** que cancele citas vencidas o no confirmadas. Las citas creadas por el odontólogo permanecen indefinidamente en `PROGRAMADA` salvo acción explícita de uno de los actores.
5. **Corrección Aplicada:**  
   Se eliminó el texto hardcodeado en `o117_cancel_appointment_dialog.dart`, iniciando `_reasonCtrl = TextEditingController()`, implementando chips sugeridos rápidos y agregando validación estricta de obligatoriedad.

---

## 3. CORRECCIÓN DE LA INCOHERENCIA TEMPORAL DE CITAS

### Problema Detectado:
En las consultas de `upcomingAppointment` tanto en `PatientDashboardController` como en `P015PatientRecoveryScreen`, se filtraban citas con `status != 'CANCELADA' && status != 'COMPLETADA'`, pero se ordenaban por fecha ascendente sin validar si la cita ya había transcurrido en el día o en días anteriores. Esto causaba que una cita de las 09:00 AM continuara mostrándose como "Próxima Cita" a las 11:45 AM.

### Solución Implementada:
Se incorporó el filtro de tiempo real exacto calculando la fecha/hora de fin de la cita (`apptEnd`):

```dart
final now = DateTime.now();
final activeAppointments = appointments.where((a) {
  if (a.isCancelled || a.status == 'CANCELADA' || a.status == 'ATENDIDA' || a.status == 'COMPLETADA') {
    return false;
  }
  final date = a.appointmentDate;
  final timeStr = a.endTime ?? a.startTime;
  final parts = timeStr.split(':');
  final hour = int.tryParse(parts[0]) ?? 0;
  final min = parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0;
  final apptEnd = DateTime(date.year, date.month, date.day, hour, min);
  return !apptEnd.isBefore(now);
}).toList();
```

Con esta corrección:
- Las citas pasadas van exclusivamente a la sección **Sesiones Anteriores** del calendario (P-013 / O-018).
- La sección **Próxima Cita** únicamente selecciona turnos vigentes futuros.

---

## 4. ARQUITECTURA DE DOBLE ÁREA INDEPENDIENTE EN P-015 Y O-027

En [p015_patient_recovery_screen.dart](file:///C:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/patients/presentation/screens/p015_patient_recovery_screen.dart), el método `_buildUpcomingAppointmentCard` fue refactorizado para replicar la estructura ergonómica de `P-007`:

```
┌────────────────────────────────────────────────────────────────────────┐
│  📅  2026-11-18 · 10:00 - 10:30                      [ CONFIRMADA ]  › │
│      Control de evolución y ajuste                                     │
├────────────────────────────────────────────────────────────────────────┤
│  📍  plaza san miguel , lima, peru                                   › │
└────────────────────────────────────────────────────────────────────────┘
```

### Comportamiento por Rol:

| Componente | Rol: Paciente (`P-015`) | Rol: Odontólogo (`O-027`) |
| :--- | :--- | :--- |
| **Área Cita (Fila 1)** | Abre `/patient/agenda` (Calendario P-013) con la cita destacada. | Abre `/appointments` (Agenda O-018) transmitiendo `patient_id` y `patient_name`. |
| **Área Ubicación (Fila 2)** | Abre `/patient/clinic-info` con mapa interactivo y datos de la clínica. | Abre detalle de sede/clínica con retorno limpio a O-027. |
| **Estado Vacío** | Tarjeta discreta: *"No tienes citas programadas · Pulsa para abrir tu calendario"*. | Tarjeta discreta: *"Sin citas programadas con este paciente · Pulsa para abrir tu agenda"*. |
| **Estilo Visual** | Fondo blanco card / texto oscuro (`AppColors.surfaceWhite`). | Modo oscuro profesional (`#1A2232` y acentos cian/azules). |

---

## 5. CONFIRMACIÓN Y CANCELACIÓN DE CITAS

### Flujo de Confirmación:
1. La cita creada por el odontólogo inicia en estado `PROGRAMADA`.
2. El paciente visualiza su tarjeta en P-007 y P-015, o en el calendario P-013.
3. Al pulsar la cita en P-013, se abre [PatientAppointmentConfirmModal](file:///C:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/appointments/presentation/widgets/patient_appointment_confirm_modal.dart).
4. El paciente presiona **«Confirmar Cita»**.
5. Se invoca `PUT /api/v1/appointments/{id}/confirm` a través del Gateway.
6. En PostgreSQL QA (`clinic_schema.appointments`), el estado transiciona a `CONFIRMADA`.
7. Se genera un `ClinicalEvent` (`APPOINTMENT`, title: `Cita Confirmada`) y una notificación `UserNotification` (`recipient_role="DENTIST"`).
8. La UI se actualiza inmediatamente mostrando el badge verde `CONFIRMADA`, y el botón «Confirmar Cita» desaparece permanentemente para evitar duplicados.

### Flujo de Cancelación con Motivo Obligatorio:
1. En `PatientAppointmentConfirmModal`, se encuentra habilitado el botón **«Cancelar Cita»** (para citas no atendidas ni canceladas).
2. Al presionarlo, se despliega un bottom sheet modal con:
   - Resumen de la cita (Fecha, Horario, Motivo de consulta, Clínica).
   - Chips sugeridos: *"No podré asistir"*, *"Problemas de salud"*, *"Motivos personales"*, *"Conflicto de horario"*, *"Necesito postergar la consulta"*, *"Otro motivo"*.
   - Campo de texto editable (`Key('patient_cancellation_reason_input')`).
   - Botón **«Volver»** y botón **«Confirmar Cancelación»**.
3. **Validación:** Si el paciente pulsa confirmar sin escribir ni seleccionar un motivo, la acción se bloquea mostrando: `El motivo de cancelación es obligatorio. No puede estar vacío.`
4. Al confirmar, se invoca `PUT /api/v1/appointments/{id}/cancel` enviando `{"cancellation_reason": "Problemas de salud", "cancelled_by_role": "PATIENT"}`.
5. El backend valida el estado, actualiza la cita a `CANCELADA`, persiste el motivo, registra el evento clínico y notifica al odontólogo.
6. En el calendario P-013, el día 18 pasa de inmediato a `totalmente libre disponible`, y la tarjeta de la sesión se marca como `Cancelada` con su respectivo motivo.

---

## 6. MODIFICACIONES EN EL BACKEND

### A. API Gateway (`backend/gateway/app/api/v1/appointments.py`):
- Se amplió la función `_resolve_caller_identity_and_clinic` para permitir que el rol `PATIENT` autenticado cancele citas donde `appointment.patient_id == entity_id`.
- Se reenvía el parámetro `cancelled_by_role="PATIENT"` al microservicio Clinic Service.

### B. Schemas Clinic Service (`backend/clinic_service/app/schemas/clinic.py`):
- Se agregó el campo `cancelled_by_role: Optional[str] = "DENTIST"` a `AppointmentCancel`.

### C. Endpoints Clinic Service (`backend/clinic_service/app/api/internal_clinics.py`):
- Se protegió la ruta de cancelación impidiendo transiciones inválidas (e.g. cancelar citas ya atendidas o canceladas).
- Se implementó la creación de `ClinicalEvent` dinámico:
  - Si cancela el paciente: `title="Cita Cancelada por Paciente"`.
  - Si cancela el odontólogo: `title="Cita Cancelada por Odontólogo"`.
- Se implementó la emisión de `UserNotification` dirigida al odontólogo (`recipient_role="DENTIST"`):
  - Mensaje: `"El paciente {patient_name} canceló su cita del {fecha}. Motivo: {motivo}."`.

---

## 7. MODIFICACIONES EN EL FRONTEND

1. [patient_appointment_confirm_modal.dart](file:///C:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/appointments/presentation/widgets/patient_appointment_confirm_modal.dart):
   - Agregado botón «Cancelar Cita» (`Key('patient_cancel_appointment_btn')`).
   - Implementado `_showCancellationBottomSheet` con chips sugeridos, validación de motivo no vacío y confirmación vía repositorio.
   - Callback `onCancelled` integrado para refresco de pantalla padre.
2. [o117_cancel_appointment_dialog.dart](file:///C:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/appointments/presentation/o117_cancel_appointment_dialog.dart):
   - Eliminado string default `'Paciente solicitó postergación'`.
   - Agregada validación de obligatoriedad y chips de motivos sugeridos.
3. [p015_patient_recovery_screen.dart](file:///C:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/patients/presentation/screens/p015_patient_recovery_screen.dart):
   - Refactorizado `_buildUpcomingAppointmentCard` con dos filas independientes y estado vacío discreto.
   - Filtro de tiempo real descartando citas vencidas.
   - Navegación diferenciada según `isDentistView`.
4. [patient_dashboard_controller.dart](file:///C:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/dashboard_patient/presentation/controllers/patient_dashboard_controller.dart):
   - Filtro en tiempo real en `upcomingAppointment` descartando citas cuyo horario de fin ya ocurrió.

---

## 8. PRESERVACIÓN DE HISTORIAL CLÍNICO Y FINANCIERO

Se auditó exhaustivamente la base de datos PostgreSQL QA (`dentiscan_test_db:5433`) antes y después de las operaciones de confirmación y cancelación:

```sql
-- Órdenes clínicas del paciente 573b3b70-75bd-4f65-9ff0-047fd3416f22
SELECT id, order_number, concept, amount, currency, status 
FROM clinic_schema.clinical_orders 
WHERE patient_id = '573b3b70-75bd-4f65-9ff0-047fd3416f22';
```

**Resultado:**
- `ORD-2026-0002`: S/ 65.00 (`PAGADA`) — **Intacta**.
- `ORD-2026-0005`: S/ 60.00 (`PAGADA`) — **Intacta**.
- Presupuesto Integral v24 (`68139254-2488-4dea-bbc8-a04a00fe1d4d`): S/ 100.00 (`APPROVED`) — **Intacto**.

**Gobernanza:** Las confirmaciones y cancelaciones operan exclusivamente sobre la capa de agenda y eventos clínicos, sin mutar comprobantes, montos pagados, estados de transacciones ni presupuestos aceptados.

---

## 9. RESULTADOS DE PRUEBAS AUTOMATIZADAS

### A. Pruebas de Pantalla P-015 (`test/p015_patient_recovery_screen_test.dart`):
```
00:02 +7: All tests passed!
- Prueba 1: Aceptar presupuesto en chat y pulsar «Consultar mi plan» abre P-015 -> PASÓ
- Prueba 2 y 3: Carrusel horizontal de piezas dentales -> PASÓ
- Prueba 4, 5, 6 y 7: Colores D1-D4 según severidad y anotaciones clínicas -> PASÓ
- Prueba 8: Estado vacío discreto idéntico a P-007 cuando no hay citas -> PASÓ
- Prueba 9: Manejo de Próxima Cita con fecha, horario, clínica y accesos independientes -> PASÓ
- Prueba 10, 11, 12 y 14: Presupuesto exacto S/ 100.00 y cálculo de progreso real -> PASÓ
- Prueba 13 y 15: Acceso alternativo desde P-007 y retorno sin efectos colaterales -> PASÓ
```

### B. Pruebas de Confirmación y Cancelación (`test/appointment_confirmation_flow_test.dart`):
```
00:01 +11: All tests passed!
- 1.1: No muestra botón Confirmar Asistencia del Paciente en cita PROGRAMADA del odontólogo -> PASÓ
- 1.2: Muestra Marcar Consulta como Atendida únicamente en cita CONFIRMADA -> PASÓ
- 2.1: Cita PROGRAMADA muestra datos reales, botón Confirmar Cita y Volver -> PASÓ
- 2.2: Confirmar Cita ejecuta la transición a CONFIRMADA -> PASÓ
- 2.3: Cita CONFIRMADA muestra estado y NO muestra botón Confirmar Cita -> PASÓ
- 2.4: Cita CANCELADA muestra motivo y NO permite confirmar -> PASÓ
- 2.5: Sesión Anterior (isPast: true) NO permite confirmar cita antigua -> PASÓ
- 2.6: Cita cancelable muestra botón Cancelar Cita y abre modal de cancelación -> PASÓ
- 2.7: Cancelar con motivo vacío es bloqueado por validación obligatoria -> PASÓ
- 2.8: Cancelar con chip sugerido o texto libre ejecuta la cancelación -> PASÓ
- 3.1: confirmAppointment actualiza correctamente el estado en repositorio -> PASÓ
```

---

## 10. EVIDENCIAS VISUALES EN EMULADOR ANDROID (`emulator-5554`)

Todas las capturas fueron obtenidas en vivo en el dispositivo `emulator-5554` y almacenadas en [docs/screenshots_proxima_cita/](file:///C:/Project/Proyecto_de_tesis_TP1/docs/screenshots_proxima_cita):

| Captura | Archivo | Descripción |
| :--- | :--- | :--- |
| **01** | `01_patient_dashboard.png` | Dashboard P-007 del paciente con clínica asociada y resumen. |
| **06** | `06_p007_future_appointment.png` | Próxima Cita en P-007 con dos áreas independientes (Cita y Ubicación). |
| **10** | `10_patient_confirm_modal_open.png` | Modal `PatientAppointmentConfirmModal` con cita `PROGRAMADA` y botón «Confirmar Cita». |
| **11** | `11_after_confirm_snackbar.png` | Transición a `CONFIRMADA`, snackbar verde de confirmación exitosa. |
| **12** | `12_modal_confirmada_estado.png` | Modal tras confirmar: badge verde `CONFIRMADA`, «Confirmar Cita» ya no existe, «Cancelar Cita» activo. |
| **13** | `13_cancel_bottom_sheet_abierto.png` | Bottom sheet de cancelación con chips sugeridos y campo editable. |
| **14** | `14_cancel_error_motivo_vacio.png` | Validación activa: *"El motivo de cancelación es obligatorio. No puede estar vacío."* |
| **15** | `15_cancel_chip_problemas_salud.png` | Selección del chip *"Problemas de salud"* poblando el input y limpiando el error. |
| **16** | `16_cancel_confirmada_snackbar.png` | Cancelación confirmada y snackbar de cita cancelada. |
| **17** | `17_p013_dia18_cancelada.png` | P-013 mostrando día 18 libre y tarjeta marcada como `Cancelada` con motivo. |
| **18** | `18_p015_after_cancel_empty.png` | P-015 mostrando tarjeta de estado vacío discreto *"No tienes citas programadas"*. |
| **21** | `21_p015_tap_empty_card_nav.png` | Pulsar la tarjeta de estado vacío abre limpiamente el calendario del paciente. |
| **22** | `22_dentist_dashboard.png` | Inicio del odontólogo (`dr.controlled.qa@dentiscan.pe`). |
| **24** | `24_o022_perfil_clinico.png` | Perfil O-022 mostrando historial con cancelación, motivo y confirmación. |
| **25** | `25_o026_modelo_3d.png` | Visor 3D O-026 del odontólogo con acceso a planes de tratamiento. |
| **26** | `26_o027_screen_opened.png` | O-027 con Próxima Cita en modo oscuro profesional y estado adaptado. |
| **27** | `27_o027_nav_agenda_dentist.png` | Pulsar Próxima Cita en O-027 abre la agenda del odontólogo con el paciente preseleccionado. |
| **28** | `28_o018_agenda_odontologica.png` | Agenda O-018 del odontólogo con filtros y citas vigentes. |

---

## 11. TRAZABILIDAD DE ARCHIVOS MODIFICADOS

| Ruta del Archivo | Tipo de Cambio | Propósito |
| :--- | :--- | :--- |
| `backend/gateway/app/api/v1/appointments.py` | Modificado | Autorización para rol `PATIENT` en cancelación y reenvío de `cancelled_by_role`. |
| `backend/clinic_service/app/schemas/clinic.py` | Modificado | Inclusión de `cancelled_by_role` en schema `AppointmentCancel`. |
| `backend/clinic_service/app/api/internal_clinics.py` | Modificado | Notificación al odontólogo y registro de `ClinicalEvent` diferenciado. |
| `frontend/lib/features/patients/presentation/screens/p015_patient_recovery_screen.dart` | Modificado | Doble área interactiva independiente, filtro temporal en tiempo real y estado vacío discreto. |
| `frontend/lib/features/appointments/presentation/widgets/patient_appointment_confirm_modal.dart` | Modificado | Botón «Cancelar Cita», bottom sheet con chips, validación obligatoria y callback `onCancelled`. |
| `frontend/lib/features/appointments/presentation/o117_cancel_appointment_dialog.dart` | Modificado | Eliminación de motivo hardcodeado, validación y chips sugeridos. |
| `frontend/lib/features/dashboard_patient/presentation/controllers/patient_dashboard_controller.dart` | Modificado | Filtro temporal en tiempo real para descartar citas vencidas. |
| `frontend/test/p015_patient_recovery_screen_test.dart` | Modificado | Pruebas unitarias actualizadas para doble área y estado vacío discreto (7/7). |
| `frontend/test/appointment_confirmation_flow_test.dart` | Creado | Pruebas integrales de flujo de confirmación y cancelación con motivo (11/11). |

---

## 12. CONCLUSIÓN Y ESTADO FINAL

La sección **Próxima Cita** en `P-015` y `O-027` ha quedado completamente alineada al diseño institucional de `P-007`, con independencia de navegación para la cita y para la ubicación física de la clínica.

El ciclo de vida de citas cuenta ahora con validaciones estrictas:
1. El paciente confirma sus propias citas (`PROGRAMADA` -> `CONFIRMADA`).
2. El paciente puede cancelar turnos vigentes ingresando obligatoriamente un motivo justificado.
3. Se notifica de inmediato al odontólogo tratante sin modificar los comprobantes ni planes de pago aceptados.
4. Se eliminaron textos predeterminados ambiguos como *"Paciente solicitó postergación"*.
5. La totalidad de las pruebas unitarias y de integración pasaron satisfactoriamente (18/18 pruebas en total), con verificación en vivo y persistencia auditada en PostgreSQL QA.
