# CHECKPOINT 11: SUSCRIPCIONES DE CLÍNICA Y AJUSTES FINALES
**Historias de Usuario:** HU0034, HU0035, HU0036, HU0037, HU0038, HU0062, HU0064  
**Rol:** Odontólogo / Director de Clínica Dental  
**Fecha:** 2026-10-24  
**Estado:** **PENDIENTE DE VALIDACIÓN MANUAL DEL PRODUCT OWNER**  
**Tag Git:** `checkpoint-odontologo-11-complete`

---

## 1. Resumen Ejecutivo
El Checkpoint 11 concluye el ciclo funcional de extremo a extremo de la plataforma DentiScan para el flujo completo del Odontólogo, implementando los módulos de monetización SaaS, facturación tributaria SUNAT, control de vigencia y modo sólo lectura, junto con la gestión avanzada de perfil profesional y preferencias de usuario.

Todas las funcionalidades fueron diseñadas de forma modular y desacoplada respetando la arquitectura de microservicios, el Gateway FastAPI, la autenticación JWT y las interfaces de usuario de alta fidelidad basadas en Figma O-084 a O-089.

---

## 2. Historias de Usuario Implementadas

### HU0034: Indicador de Vigencia de Período de Prueba
- **Criterios de Aceptación Cubiertos:**
  - Visualización del banner de período de prueba profesional activo (120 días iniciales).
  - Estado de advertencia visual si la vigencia restante es menor o igual a 3 días.
  - Ocultamiento inteligente del banner para suscriptores de pago activo.
  - Cálculo preciso de días y meses restantes con `math.ceil` para evitar desfases de tiempo.

### HU0035: Selección de Planes de Suscripción (Figma O-084)
- **Criterios de Aceptación Cubiertos:**
  - Catálogo público/autenticado de planes: `Plan Profesional Mensual` (S/ 79.00 / mes) y `Plan Clínica Anual` (S/ 790.00 / año - Ahorra 2 meses).
  - Comparativa detallada de características: almacenamiento de radiografías panorámicas, odontograma interactivo 3D, chat clínico seguro, reportes formales y múltiples sillones odontológicos.
  - Navegación reactiva hacia el flujo de pago con el plan seleccionado precargado.

### HU0036: Pasarela de Pago y Activación Inmediata (Figma O-085)
- **Criterios de Aceptación Cubiertos:**
  - Formulario seguro con validación de tarjeta de crédito (16 dígitos, MM/AA, CVV) y datos de facturación (RUC/DNI, Razón Social, Dirección Fiscal).
  - Simulación bancaria con detección de rechazo (HTTP 402 Payment Required para tarjetas terminadas en `0002`).
  - Activación inmediata de vigencia (+1 mes o +1 año) y levantamiento en tiempo real del modo sólo lectura.
  - Emisión de comprobante electrónico correlativo `FAC-2026-XXXX`.

### HU0037: Historial de Facturación Electrónica (Figma O-086)
- **Criterios de Aceptación Cubiertos:**
  - Historial de facturas emitidas por la plataforma hacia la clínica.
  - Modal con desglose de Base Imponible (Operación Gravada), I.G.V. (18%) y Total Cancelado.
  - Simulación y endpoint de descarga de comprobante fiscal en formato PDF y HTML compatible con SUNAT.

### HU0038: Bloqueo de Funcionalidad al Expirar Suscripción (Modo Sólo Lectura)
- **Criterios de Aceptación Cubiertos:**
  - Transición automática a `is_read_only = true` al expirar los días de prueba o la suscripción sin renovación.
  - Banner rojo de alerta con candado y botón de llamada a la acción para renovación.
  - Acceso garantizado a consultas de expedientes históricos, pero bloqueo de mutaciones (nuevos diagnósticos, presupuestos o tratamientos).
  - Simulador `/simulate-expiry` para pruebas automatizadas y soporte de tareas programadas (cron).

### HU0062: Perfil del Odontólogo y Configuración de Especialidad (Figma O-088)
- **Criterios de Aceptación Cubiertos:**
  - Consulta y edición de datos profesionales: nombres, apellidos, colegiatura COP (bloqueada/sólo lectura de auditoría).
  - Selector de especialidades odontológicas: Odontología General, Ortodoncia, Endodoncia, Periodoncia, Cirugía Maxilofacial, Odontopediatría, Rehabilitación Oral.
  - Teléfono secundario, biografía/reseña profesional y configuración de visibilidad pública de email y teléfono.

### HU0064: Preferencias y Configuración del Sistema (Figma O-089)
- **Criterios de Aceptación Cubiertos:**
  - Selector de Tema Visual: Modo Sistema, Modo Claro y Modo Oscuro.
  - Toggles granulares de notificaciones: Push en dispositivo, Correo electrónico y Recordatorios automáticos de citas 24h antes.
  - Toggle de privacidad para compartir telemetría anónima de uso.
  - Modal emergente con el **Protocolo de Privacidad y Términos** en estricto cumplimiento de la Ley N° 29733 (Ley de Protección de Datos Personales del Perú).
  - Botón de restablecimiento de preferencias a los valores por defecto del sistema.

---

## 3. Arquitectura y Cambios Técnicos

### 3.1. Migraciones y Base de Datos (PostgreSQL)
1. **`subscription_service` (`subscription_schema`):**
   - Migración Alembic: `0003_plans_payments_invoices.py`.
   - Tablas: `subscription_payments` y `subscription_invoices`.
   - Siembra de planes en `plans`: `PRO_MONTHLY` (price_cents: 7900) y `CLINIC_ANNUAL` (price_cents: 79000).
2. **`professional_service` (`professional_schema`):**
   - Migración Alembic: `0003_specialty_and_bio.py`.
   - Nuevos campos en `professionals`: `specialty`, `bio`, `secondary_phone`, `email_visible`, `phone_visible`.
3. **`identity_service` (`identity_schema`):**
   - Migración Alembic: `0006_user_preferences.py`.
   - Tabla: `user_preferences` vinculada por llave foránea a `users.id`.

### 3.2. Endpoints Backend & Gateway BFF
- `GET /api/v1/subscriptions/current`: Estado de vigencia, días restantes, flags `is_trial`, `is_warning`, `is_read_only`.
- `GET /api/v1/subscriptions/plans`: Catálogo comercial de planes.
- `POST /api/v1/subscriptions/checkout`: Procesamiento de pagos, rechazos simulados y extensión de vigencia.
- `GET /api/v1/subscriptions/invoices`: Listado de facturas electrónicas de la clínica.
- `GET /api/v1/subscriptions/invoices/{id}/download`: Descarga de comprobante fiscal SUNAT (HTML/PDF).
- `POST /api/v1/subscriptions/simulate-expiry`: Simulador de expiración para QA y cron.
- `GET /api/v1/dentist/profile`: Consulta de perfil profesional y especialidad.
- `PUT /api/v1/dentist/profile`: Actualización de perfil con validación de obligatoriedad de nombres.
- `GET /api/v1/account/preferences`: Lectura de configuración de usuario.
- `PUT /api/v1/account/preferences`: Guardado de tema y switches de notificación.
- `POST /api/v1/account/preferences/reset`: Reversión a valores estándar.

### 3.3. Componentes Frontend (Flutter)
- `frontend/lib/features/subscriptions/presentation/o005_trial_banner_widget.dart`
- `frontend/lib/features/subscriptions/presentation/o084_subscription_plans_screen.dart`
- `frontend/lib/features/subscriptions/presentation/o085_subscription_checkout_screen.dart`
- `frontend/lib/features/subscriptions/presentation/o086_subscription_invoices_screen.dart`
- `frontend/lib/features/account/presentation/o088_dentist_profile_screen.dart`
- `frontend/lib/features/account/presentation/o089_preferences_screen.dart`

---

## 4. Resultados de Verificación

| Suite de Pruebas | Módulo / Archivo | Pruebas | Resultado |
| :--- | :--- | :---: | :---: |
| **Pytest Backend (CP11)** | `backend/gateway/tests/test_hu0034_to_hu0038_subscriptions.py` | 6 | **6/6 PASSED** |
| **Pytest Global Backend** | Suite global de integración (todos los checkpoints) | 78 | **78/78 PASSED (100%)** |
| **Flutter Test (CP11)** | `frontend/test/hu0034_to_hu0038_subscriptions_test.dart` | 6 | **6/6 PASSED** |
| **Flutter Analyze** | Análisis estático completo (`flutter analyze`) | N/A | **0 issues (Clean)** |

---

## 5. Declaración Formal
> [!IMPORTANT]
> **ESTADO DE VALIDACIÓN:**  
> Todas las historias de usuario de este checkpoint (HU0034, HU0035, HU0036, HU0037, HU0038, HU0062, HU0064) se encuentran completamente implementadas, integradas y verificadas de forma automatizada, quedando **PENDIENTES DE VALIDACIÓN MANUAL DEL PRODUCT OWNER**.
