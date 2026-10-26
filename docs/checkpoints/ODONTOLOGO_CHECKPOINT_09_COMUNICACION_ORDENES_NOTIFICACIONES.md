# Checkpoint 09: Comunicación Segura Odontólogo-Paciente, Órdenes Clínicas y Centro de Notificaciones (HU0028, HU0054, HU0061)

**Estado de Implementación:** COMPLETADO AL 100% (Verificado con pruebas automatizadas Pytest y Flutter Test).  
**Condición PO:** **PENDIENTE DE VALIDACIÓN MANUAL DEL PRODUCT OWNER**.  
**Fecha:** 24 de Octubre de 2026  
**Rama:** `master`  
**Git Tag:** `checkpoint-odontologo-09-complete`

---

## 1. Alcance de Historias de Usuario Implementadas

### HU0028: Canal de Chat Seguro Odontólogo-Paciente
- **CA1 (Canal Encriptado y Trazabilidad):** Creación y mantenimiento de hilos de conversación (`ChatThread`) vinculados bidireccionalmente entre la clínica/odontólogo y el paciente, con badge explicativo de encriptación y trazabilidad en el expediente.
- **CA2 (Historial de Mensajes y Roles):** Despliegue de mensajes en burbujas diferenciadas (Odontólogo en la derecha con tono Cyan/Teal oscuro; Paciente en la izquierda con avatar e identificación).
- **CA3 (Estado de Lectura):** Control de lectura por rol con actualización de contador de no leídos (`unread_count_dentist`, `unread_count_patient`) y marcas visuales de lectura (doble check).
- **CA4 (Auditoría Médica):** Los mensajes quedan auditados y relacionados al expediente clínico del paciente.

### HU0054: Emisión de Órdenes Clínicas de Pago al Chat
- **CA1 (Generación de Orden Clínica):** Emisión formal de órdenes médicas de pago con concepto del procedimiento, monto en Soles (S/.) mayor a 0, descripción opcional e identificador correlativo (`ORD-2026-XXXX`).
- **CA2 (Inyección Automática en la Conversación):** Al crearse con `send_to_chat=True`, el sistema inyecta automáticamente una tarjeta interactiva en el chat con formato destacado de moneda, concepto, número de orden y chip de estado (`PENDING`, `PAID`, `CANCELLED`).
- **CA3 (Ciclo de Vida y Modificación de Monto):** Capacidad de modificar el concepto o importe antes de que la orden sea pagada. Al confirmarse el pago, se sella con fecha de pago y método utilizado.
- **CA4 (Integración con Línea de Tiempo):** La emisión de la orden clínica genera un evento `CLINICAL_ORDER_ISSUED` en el historial clínico del paciente.

### HU0061: Centro de Notificaciones Unificado
- **CA1 (Centro de Notificaciones Multi-Evento):** Recepción y agregación cronológica de eventos del sistema (`CHAT_MESSAGE`, `APPOINTMENT_REMINDER`, `BUDGET_SENT`, `CLINICAL_ORDER`).
- **CA2 (Contador y Estado de No Leídas):** Distinción visual inmediata de notificaciones no leídas con badge numérico en el AppBar y chips de filtro "Todas" vs "No leídas".
- **CA3 (Marcar como Leídas):** Soporte individual para marcar al hacer clic y acción masiva "Leer todas" para limpiar pendientes.
- **CA4 (Deep Navigation Contextual):** Al pulsar una notificación, se navega automáticamente al recurso de origen (`/chat/:patientId`, `/appointments`, `/patients/:id/budget`).

---

## 2. Artefactos Backend Creados y Modificados
- **Alembic Migration:**
  - `backend/clinic_service/alembic/versions/0008_create_chat_orders_notifications.py` (aplicada en Postgres en esquemas `clinic_schema.chat_threads`, `clinic_schema.chat_messages`, `clinic_schema.clinical_orders`, `clinic_schema.user_notifications`).
- **Modelos SQLAlchemy:**
  - `backend/clinic_service/app/models/clinic.py`: Modelos `ChatThread`, `ChatMessage`, `ClinicalOrder`, `UserNotification`.
- **Schemas Pydantic:**
  - `backend/clinic_service/app/schemas/clinic.py`:
    - Chat: `ChatMessageCreateRequest`, `ChatMessageResponse`, `ChatThreadResponse`, `ChatThreadListResponse`, `ChatThreadReadRequest`.
    - Órdenes: `ClinicalOrderCreateRequest`, `ClinicalOrderUpdateRequest`, `ClinicalOrderStatusUpdateRequest`, `ClinicalOrderResponse`, `ClinicalOrderListResponse`.
    - Notificaciones: `UserNotificationCreateRequest`, `UserNotificationResponse`, `UserNotificationListResponse`.
- **Endpoints Clinic Service (`internal_clinics.py`):**
  - `GET /internal/clinics/{clinic_id}/chat/threads`
  - `GET /internal/clinics/{clinic_id}/patients/{patient_id}/chat`
  - `POST /internal/clinics/{clinic_id}/patients/{patient_id}/chat/messages`
  - `PATCH /internal/clinics/{clinic_id}/chat/threads/{thread_id}/read`
  - `POST /internal/clinics/{clinic_id}/patients/{patient_id}/orders`
  - `GET /internal/clinics/{clinic_id}/patients/{patient_id}/orders`
  - `GET /internal/clinics/{clinic_id}/orders/{order_id}`
  - `PUT /internal/clinics/{clinic_id}/orders/{order_id}`
  - `PATCH /internal/clinics/{clinic_id}/orders/{order_id}/status`
  - `GET /internal/clinics/{clinic_id}/users/{user_id}/notifications`
  - `POST /internal/clinics/{clinic_id}/notifications`
  - `PATCH /internal/clinics/{clinic_id}/notifications/{notification_id}/read`
  - `POST /internal/clinics/{clinic_id}/users/{user_id}/notifications/read-all`
- **API Gateway BFF:**
  - `backend/gateway/app/api/v1/communications.py`: Rutas públicas para el odontólogo y paciente con inyección de JWT, clave interna de microservicio y resolución de clínica.
  - `backend/gateway/app/main.py`: Registro de `communications_router`.
- **Suite de Pruebas Pytest:**
  - `tests/test_hu0028_hu0054_hu0061_chat_orders_notifications.py` (3/3 tests PASS).

---

## 3. Artefactos Frontend Creados y Modificados
- **Configuración de Endpoints:**
  - `frontend/lib/core/config/api_config.dart`: Rutas `chatThreads`, `patientChat(id)`, `patientChatMessages(id)`, `chatThreadRead(id)`, `patientOrders(id)`, `order(id)`, `orderStatus(id)`, `notifications`, `notificationRead(id)`, `notificationsReadAll`.
- **Repositorio de Datos:**
  - `frontend/lib/features/communications/data/communication_repository.dart`: Modelos `ChatThreadModel`, `ChatMessageModel`, `ClinicalOrderModel`, `UserNotificationModel` con mock in-memory automático para entorno de testing (`Platform.environment.containsKey('FLUTTER_TEST')`) y método `resetMocks()`.
- **Pantallas y Componentes:**
  - `frontend/lib/features/communications/presentation/o070_patient_chat_screen.dart`: Pantalla de Chat Seguro (Figma O-070) con renderizado de mensajes, tarjetas interactivas de órdenes y envío bidireccional.
  - `frontend/lib/features/communications/presentation/o071_create_clinical_order_modal.dart`: Modal O-071 para emisión de órdenes de cobro con montos en S/. y switch de inyección al chat.
  - `frontend/lib/features/communications/presentation/o008_notifications_center_screen.dart`: Pantalla Centro de Notificaciones (Figma O-008: 1984:82704) con filtros y acción masiva de lectura.
- **Integración y Navegación:**
  - `frontend/lib/core/router/app_router.dart`: Rutas `/chat/:patientId` y `/notifications`.
  - `frontend/lib/features/patients/presentation/screens/o022_patient_clinical_profile_screen.dart`: Conexión de botones "Chat Seguro" y "Orden Clínica".
- **Suite de Pruebas Flutter:**
  - `frontend/test/hu0028_hu0054_hu0061_communications_test.dart` (4/4 tests PASS).

---

## 4. Resultados de Verificación Automatizada

### Pruebas de Integración Backend (Pytest):
- **Total:** 69 / 69 tests PASADOS (100%).
- **Resultado:** Cero fallos, cero regresiones.

### Pruebas de Interfaz y Flujos Frontend (Flutter Test):
- **Total:** 97 / 97 tests PASADOS (100%).
- **Linter (`flutter analyze`):** 0 issues encontrados.

---

## 5. Trazabilidad y Aceptación PO
Todas las capacidades de comunicación, órdenes de cobro y centro de notificaciones han sido implementadas de extremo a extremo respetando los tokens de diseño Figma, la arquitectura BFF y la regla de no simular diagnósticos de IA.  
**Estado:** PENDIENTE DE VALIDACIÓN MANUAL DEL PRODUCT OWNER.
