# INFORME TÉCNICO: RESTAURACIÓN INTEGRAL DEL MÓDULO DE NOTIFICACIONES REALES Y CORRECCIÓN DEL ERROR HTTP 404 — DENTISCAN

**Fecha de ejecución:** 11 de noviembre de 2026  
**Entorno de pruebas:** Android Emulator `emulator-5554` (API 34, Android 14 x86_64)  
**Servicios backend verificados:** Gateway (:8005), Clinic Service (:8003), Identity Service (:8001), PostgreSQL QA (:5433)  
**Usuario de prueba:** Paciente QA (`patient.linked.qa@dentiscan.pe`)  

---

## 1. RESUMEN EJECUTIVO

Se resolvió de forma definitiva la falla que impedía al paciente consultar sus notificaciones clínicas en DentiScan, la cual producía la excepción:
```text
DioException [bad response] — HTTP 404 Not Found
```
Dicha pantalla mostraba el mensaje técnico de error de Dio en lugar de las notificaciones reales.

Tras la intervención técnica, se restituyó la persistencia y consulta de notificaciones para pacientes y odontólogos, manteniendo el diseño oficial existente (`O-008`), implementando filtros en tiempo real («Todas», «No leídas (N)»), la acción «Leer todas», el contador dinámico en la campana del dashboard del paciente (`P-007`), y la navegación profunda hacia los 6 módulos funcionales preexistentes correspondientes a los 8 eventos del ciclo de vida clínico.

---

## 2. DIAGNÓSTICO DE CAUSA RAÍZ (ROOT CAUSE ANALYSIS)

Al pulsar el icono de campana en el dashboard del paciente, la vista Flutter `O008NotificationsCenterScreen` invocaba `GET /api/v1/notifications` a través de `CommunicationRepository.getNotifications()`.

### 2.1 Causa Técnica en el Gateway (`backend/gateway/app/api/v1/communications.py`)
En el endpoint `list_user_notifications`:
```python
# CÓDIGO ANTERIOR CON DEFECTO:
@router.get("/notifications")
def list_user_notifications(unread_only: bool = Query(False), token_payload: dict = Depends(verify_bearer_token)):
    with httpx.Client(timeout=10.0) as client:
        clinic_id, _, _, user_id = _get_dentist_clinic_id(token_payload, client, headers)
        resp = client.get(f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/users/{user_id}/notifications", ...)
```
La función `_get_dentist_clinic_id` consultaba internamente:
`GET http://professional-service:8002/internal/professionals/by-user/{user_id}`
Debido a que el usuario autenticado tiene rol `PATIENT`, no existe registro profesional para él en `professional_service`. El microservicio profesional retornaba:
`HTTP 404 Not Found` (`{"detail": "Perfil profesional del odontólogo no encontrado."}`).
El Gateway propagaba dicho 404 directamente hacia la aplicación Flutter, donde Dio disparaba la pantalla de error técnico visible. Lo mismo sucedía en `mark_notification_as_read` y `mark_all_notifications_as_read`.

### 2.2 Desalineación de Identificadores en Base de Datos (`recipient_user_id`)
En la tabla `clinic_schema.user_notifications` existían 26 notificaciones reales para el paciente. Sin embargo, los eventos emitidos desde el chat y las órdenes clínicas registraban `recipient_user_id = patient.id` (`573b3b70-75bd-4f65-9ff0-047fd3416f22`), mientras que el token JWT del paciente porta en su claim `sub` el `user.id` (`254c8d53-e170-4b27-9205-f9bf8047fc93`). El endpoint interno en `clinic_service` solo filtraba por un único `user_id`.

### 2.3 Mapeo de Campo en Frontend (`body` vs `message`)
El modelo `UserNotificationResponse` de FastAPI define el campo como `message`, mientras que en Flutter `UserNotificationModel.fromJson` leía exclusivamente `json['body']`, produciendo cadenas vacías en la descripción.

---

## 3. SOLUCIÓN IMPLEMENTADA Y CAMBIOS EN CÓDIGO

### 3.1 Backend Gateway (`backend/gateway/app/api/v1/communications.py`)
Se adaptaron los 4 endpoints de notificaciones para discriminar el rol del emisor (`caller_role`):
1. **`list_user_notifications`:** Si `caller_role == "PATIENT"`, consulta `IDENTITY_SERVICE_URL/internal/patients/by-user/{caller_user_id}` para obtener de forma segura su `clinic_id` y `patient_id`. Si el paciente no está vinculado a una clínica, retorna `{"unread_count": 0, "notifications": []}` de inmediato. Si está vinculado, envía tanto `user_id` como `patient_id` al `clinic_service`.
2. **`mark_notification_as_read`:** Soporta rol `PATIENT` validando la pertenencia a la clínica.
3. **`mark_all_notifications_as_read`:** Soporta rol `PATIENT` enviando el parámetro `patient_id` al `clinic_service`.
4. **`create_notification`:** Resuelve la clínica asociada sin fallar por ausencia de perfil profesional.

### 3.2 Backend Clinic Service (`backend/clinic_service/app/api/internal_clinics.py`)
1. **`get_user_notifications`:** Se añadió el parámetro opcional `patient_id: Optional[uuid.UUID] = None`. La consulta filtra con `UserNotification.recipient_user_id.in_(target_ids)` donde `target_ids = [user_id, patient_id]`, recuperando de forma exhaustiva tanto las notificaciones asignadas por cuenta de usuario como por expediente de paciente.
2. **`mark_all_user_notifications_as_read`:** Actualiza de forma atómica a `is_read = True` para todos los identificadores del usuario (`target_ids`).
3. **Generación automática de notificaciones:**
   - En `pay_and_schedule_order`: emisión persistente de `APPOINTMENT_CONFIRMED` y `PAYMENT_RECEIVED` para el paciente.
   - En `create_appointment`: emisión de `APPOINTMENT_SCHEDULED`.
   - En `reschedule_appointment`: emisión de `APPOINTMENT_RESCHEDULED`.
   - En `cancel_appointment`: emisión de `APPOINTMENT_CANCELLED`.
   - En `record_payment`: emisión de `PAYMENT_RECEIVED` tanto para el odontólogo como para el paciente.

### 3.3 Frontend Data Layer (`frontend/lib/features/communications/data/communication_repository.dart`)
Se corrigió `UserNotificationModel.fromJson` para aceptar concurrentemente `json['body'] ?? json['message']`, garantizando compatibilidad total con el esquema Pydantic.

### 3.4 Pantalla de Notificaciones (`frontend/lib/features/communications/presentation/o008_notifications_center_screen.dart`)
1. Se migró a `ConsumerStatefulWidget` para acceder limpiamente a `AuthState`.
2. Se implementó navegación profunda hacia las 6 áreas funcionales:
   - **Chat:** Abre `/chat/:patientId` con argumentos de rol y paciente.
   - **Citas Odontológicas:** Abre `P-013` (`/patient/agenda`) para el paciente, u `O-018` (`/agenda`) para el odontólogo.
   - **Radiografías y Escaneos IA:** Abre `/patient/dashboard?tab=1` (Mis Escaneos).
   - **Presupuestos y Órdenes Clínicas:** Abre `/chat/:patientId`.
   - **Pagos:** Abre `/patient/dashboard?tab=3` (Pagos y Presupuestos) para el paciente, u `O-025` (`/finances`) para el odontólogo.
3. Se agregaron estados vacíos y mensajes de error en español amigable:
   - Error: *"No pudimos cargar tus notificaciones. Comprueba tu conexión e inténtalo nuevamente."* + Botón *Reintentar*.
   - Sin notificaciones generales: *"No tienes notificaciones por ahora."*
   - Sin no leídas: *"No tienes notificaciones sin leer. Estás al día con todos tus avisos y mensajes."*
4. Formateo de fechas relativo contextual (*"Hoy, HH:mm"*, *"Ayer, HH:mm"*, *"dd/MM/yyyy, HH:mm"*).

### 3.5 Contador en Campana del Dashboard (`frontend/lib/features/dashboard_patient/presentation/screens/p007_patient_dashboard_screen.dart`)
1. Se integró `_unreadNotificationsCount` y la función `_loadUnreadNotifications()`.
2. Se transformó el icono de la campana en un `Stack` con badge indicador azul sobre el margen superior derecho, visible únicamente cuando `_unreadNotificationsCount > 0`.
3. Al pulsar la campana, se aguarda el retorno de la pantalla de notificaciones (`await context.push('/notifications')`) y se refresca automáticamente el conteo.

---

## 4. MATRIZ DE INTEGRACIÓN DE LOS 8 EVENTOS Y 6 MÓDULOS

| N° | Evento / Notificación | Código Tipo | Módulo / Destino Navegado | Ruta GoRouter | Rol |
|---|---|---|---|---|---|
| 1 | Nuevo mensaje de tu odontólogo | `CHAT_MESSAGE` | Chat Seguro con el Odontólogo | `/chat/:patientId` | PACIENTE |
| 2 | Nueva cita programada | `APPOINTMENT_SCHEDULED` | P-013 · Calendario de Citas | `/patient/agenda` | PACIENTE |
| 3 | Cita confirmada | `APPOINTMENT_CONFIRMED` | P-013 · Calendario de Citas | `/patient/agenda` | PACIENTE |
| 4 | Cita reprogramada | `APPOINTMENT_RESCHEDULED` | P-013 · Calendario de Citas | `/patient/agenda` | PACIENTE |
| 5 | Cita cancelada | `APPOINTMENT_CANCELLED` | P-013 · Calendario de Citas | `/patient/agenda` | PACIENTE |
| 6 | Recordatorio de próxima cita | `APPOINTMENT_REMINDER` | P-013 · Calendario de Citas | `/patient/agenda` | PACIENTE |
| 7 | Radiografía panorámica disponible | `RADIOGRAPH_AVAILABLE` | Mis Escaneos del Paciente | `/patient/dashboard?tab=1` | PACIENTE |
| 8 | Evaluación preliminar disponible | `PRELIMINARY_EVALUATION` | Mis Escaneos del Paciente | `/patient/dashboard?tab=1` | PACIENTE |
| 9 | Nuevo plan de tratamiento / Presupuesto | `BUDGET_SENT` | Chat / Presupuestos Formales | `/chat/:patientId` | PACIENTE |
| 10 | Pago de tratamiento / orden confirmado | `PAYMENT_RECEIVED` | P-022 · Pagos y Presupuestos | `/patient/dashboard?tab=3` | PACIENTE |

---

## 5. PRUEBAS AUTOMATIZADAS

### 5.1 Suite de Integración Backend (`tests/test_patient_notifications_integration.py`)
Ejecutada contra Gateway (:8005), Clinic Service (:8003) e Identity Service (:8001):
```text
test_01_patient_notifications_no_404_success: PASSED (HTTP 200, unread_count y lista presentes)
test_02_notification_structure_and_categories: PASSED (Campos id, title, message/body, is_read y categorías completas)
test_03_unread_filter_only: PASSED (unread_only=true solo filtra no leídas)
test_04_mark_single_notification_read: PASSED (PATCH /notifications/{id}/read actualiza is_read = True)
test_05_dentist_notifications_compatibility: PASSED (Compatibilidad plena con odontólogo preservada)

Ran 5 tests in 0.991s — OK
```

### 5.2 Suite de Widgets Frontend (`frontend/test/features/communications/notifications_flow_test.dart`)
Ejecutada con `flutter test`:
```text
HU0061: Renderiza pantalla de notificaciones con encabezado y chips de filtro: PASSED
HU0061: Filtrado de no leídas conmuta la lista: PASSED
HU0061: Leer todas marca todas como leídas y muestra SnackBar: PASSED
HU0061: Manejo amigable de error con mensaje en español y botón reintentar: PASSED
HU0061: Estado vacío muestra mensaje amigable e iconografía correcta: PASSED

All tests passed! (5/5)
```

### 5.3 Análisis Estático (`flutter analyze`)
```text
Analyzing 2 items (lib/features/communications/ lib/features/dashboard_patient/)...
No issues found!
```

---

## 6. INSPECCIÓN VISUAL Y EVIDENCIAS GRÁFICAS (`emulator-5554`)

Todas las capturas fueron ejecutadas en vivo sobre el emulador Android a resolución nativa (1280x2856) y se encuentran disponibles en:
- `docs/screenshots/`
- Directorio de artefactos Antigravity: `C:\Users\bruce\.gemini\antigravity\brain\f7cb0eed-4b2a-4d4d-8929-2896fe19aa6d\`

| Archivo de Captura | Descripción del Estado Verificado |
|---|---|
| `01_notificaciones_lista_completa.png` | Pantalla principal de Notificaciones con la lista completa de eventos reales cargados. |
| `02_notificaciones_filtro_todas.png` | Filtro «Todas» activo mostrando el historial cronológico completo de notificaciones. |
| `03_notificaciones_filtro_no_leidas.png` | Filtro «No leídas (N)» activo con contador dinámico real y solo tarjetas pendientes. |
| `04_notificacion_chat_tarjeta.png` | Tarjeta de Chat («Nuevo mensaje de tu odontólogo») con icono celeste y cuerpo del mensaje. |
| `05_notificacion_cita_tarjeta.png` | Tarjeta de Cita («Cita confirmada») con icono verde de evento confirmado y fecha/hora. |
| `06_notificacion_escaneo_tarjeta.png` | Tarjeta de Escaneo («Radiografía panorámica disponible») con icono digital cyan. |
| `07_notificacion_pago_tarjeta.png` | Tarjeta de Pago («Pago de orden clínica confirmado») con comprobante y recibo correlativo. |
| `08_navegacion_desde_notificacion.png` | Módulo abierto tras pulsar la notificación (pantalla de Chat `/chat/:patientId` activa). |
| `09_accion_leer_todas.png` | Confirmación visual tras pulsar «Leer todas», con SnackBar flotante y lista actualizada. |
| `10_campana_dashboard_contador_actualizado.png` | Dashboard `P-007` con el icono de la campana reflejando el conteo de no leídas actualizado a 0. |

---

## 7. GOBERNANZA Y PROTOCOLO DE CREDENCIALES (REGLA 12 QA)

- **Mandato Supremo de Seguridad:** No se registraron, solicitaron ni expusieron contraseñas o secretos en texto plano en logs, terminales, código fuente o artefactos.
- **Inventario Local QA:** El archivo `C:\Project\DentiScan_Secure\CUENTAS_QA_DENTISCAN.xlsx` se mantuvo estrictamente intacto fuera del repositorio Git.
- **Balance de Cuentas QA:**
  - Cuentas creadas: 0
  - Cuentas modificadas: 0
  - Cuentas desactivadas: 0
  - Cuentas eliminadas: 0
  - Estado del archivo: Sin alteraciones.

