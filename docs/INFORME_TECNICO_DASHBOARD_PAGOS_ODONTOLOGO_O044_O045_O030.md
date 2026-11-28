# INFORME TÉCNICO: IMPLEMENTACIÓN DEL DASHBOARD DE PAGOS DEL ODONTÓLOGO SEGÚN FIGMA (O-044, O-045, O-030)

**Proyecto:** DentiScan — Plataforma Odontológica Inteligente  
**Módulo:** Pagos del Odontólogo (Dashboard Odontólogo → Pagos)  
**Pantallas Implementadas:**
- **O-044 · Historial de Pagos** (Figma node-id: `1984-54025`, `1984-54202`, `1984-54379`)
- **O-045 · Filtros de pagos** (Figma node-id: `1984-53429`, `1984-53331`)
- **O-030 · Finanzas del Paciente** (Figma node-id: `1984-53234`)
- **O-031 · Conversación con el paciente** (Figma node-id: `1984-54668` — Integración directa con Chat)
- **O-025 · Finanzas y Flujo de Caja** (Preservada íntegramente como vista secundaria analítica vía `/finances/analytics`)  
**Fecha de Verificación Final:** 13 de Noviembre de 2026  
**Dispositivo Exclusivo de Verificación:** `emulator-5554` (Pixel 10 Pro, Android 14) — *Celular físico `c7cf2194` excluido estrictamente*.  
**Entorno de Datos:** PostgreSQL QA (`dentiscan_test_db:5433`), API Gateway (`localhost:8005`), Clinic Service (`localhost:8003`).  
**Gobernanza de Seguridad:** Reglas 1 y 2 cumplidas estrictamente (Cero Secretos en Texto Plano, gestión segura mediante `CUENTAS_QA_DENTISCAN.xlsx`).

---

## 1. RESUMEN EJECUTIVO Y OBJETIVOS ALCANZADOS

Se implementó de manera completa, verificable y conforme al diseño de Figma (`TP1-FIGMA`, página `EXPORTACIONES`) el nuevo flujo del módulo de **Pagos del Odontólogo**:

1. **Ruta por Defecto de Pagos (O-044):** Al presionar la pestaña **Pagos** (índice 4 en `DentistBottomNavBar`), la aplicación abre por defecto **Historial de Pagos O-044**, mostrando:
   - Encabezado con título formal `Historial de Pagos`.
   - Botón de acceso a **Análisis Financiero y Flujo de Caja** (conservando íntegramente la pantalla O-025 previa).
   - Botón de **Filtros de Pagos** con indicador visual dinámico.
   - Barra de búsqueda interactiva en vivo con debounce: `"Buscar por paciente, concepto o TRX..."`.
   - Dos tarjetas de métricas financieras clave: **INGRESOS HOY** (calculado rigurosamente en zona horaria `America/Lima` UTC-5) y **POR COBRAR** (saldo pendiente global).
   - Sección **TRANSACCIONES RECIENTES** con conteo dinámico de operaciones y tarjetas detalladas por paciente.
   - Estados dinámicos con badges cromáticos: `SOLICITADO` (ámbar), `EN PROCESO x/y` (cian/turquesa con progreso de cuotas), `PAGADO` (esmeralda) y `CANCELADO` (rojo).
   - Acciones contextuales seguras de **Cancelar** y **Restaurar** con diálogos de confirmación y captura opcional de motivo.

2. **Búsqueda Dinámica con Recálculo por Paciente (Figma O-044):**
   - Al buscar por paciente (ej. `prueba06`), el sistema filtra inmediatamente la lista de operaciones y **recalcula dinámicamente las tarjetas de INGRESOS HOY y POR COBRAR exclusivamente para ese paciente**, desplegando un banner informativo: `"Mostrando finanzas de: prueba06 prueba6"`.
   - Al limpiar la búsqueda mediante el botón `(x)`, los indicadores regresan de forma automática a los totales consolidados de la clínica.

3. **Modal de Filtros de Pagos O-045:**
   - Modal Bottom Sheet moderno con tema oscuro nativo y controles:
     - **Rango de Fechas:** Chips seleccionables `Todos`, `Hoy`, `7 días`, `Este mes`, `Personalizado` (con selectores de fecha `Desde` y `Hasta`).
     - **Estado de Pago:** Chips `Todos los estados`, `Pagado`, `En proceso`, `Solicitado`, `Cancelado`.
     - **Método de Pago:** Chips `Todos`, `Cuotas (Tarjeta)`, `Tarjeta`, `Yape`.
     - Botones de acción: `Restablecer` (outlined) y `Aplicar Filtros` (elevated teal), con ajuste responsivo (`FittedBox`) para evitar desbordes de texto.

4. **Finanzas del Paciente O-030 e Integración con Chat O-031:**
   - Al tocar cualquier tarjeta de operación en O-044, se navega hacia **Finanzas del Paciente O-030** (`/patients/:id/finances`).
   - Muestra: Nombre del paciente, Caso Clínico `#CC-2FBCE3`, métricas consolidadas **TOTAL PAGADO** y **DEUDA PENDIENTE**.
   - Botón de chat en el encabezado que abre directamente la conversación clínica con el paciente (**O-031 / O070PatientChatScreen**).
   - **Planes de Tratamiento:** Tarjetas con versión, estado y monto total.
   - **Cuotas Activas:** Desglose del cronograma de cuotas con número (`Cuota 1 de 3`), fecha de vencimiento, método y badge de estado (`PAGADA`, `SOLICITADA`, `PENDIENTE`, `VENCIDA`).
   - Botón contextual **Recordar pago**: Envía de forma automática un mensaje de cobranza al chat clínico del paciente y despacha una notificación push a su cuenta.
   - **Cobros Independientes:** Muestra órdenes clínicas (ej. radiografías) con opción de recordar si están pendientes.
   - **Historial de Transacciones:** Lista correlativa de pagos completados con fecha, método y recibos correlativos.

5. **Preservación de Pantallas Previas (O-025):**
   - La pantalla `O025FinancialDashboardScreen` (Finanzas y Flujo de Caja) se conservó sin alterar ninguna de sus fórmulas contables, exportación de reportes ni gráficos diarios, manteniéndose accesible vía el botón de analítica en el header de O-044 o en la ruta `/finances/analytics`.

---

## 2. ARQUITECTURA Y CAMBIOS REALIZADOS

### 2.1 Backend — Clinic Service & Gateway
- **`backend/clinic_service/app/schemas/clinic.py`:**
  - Esquemas Pydantic: `FinancialOperationItem`, `FinancialOperationsSummary`, `FinancialOperationsResponse`, `PatientTreatmentPlanSummary`, `PatientInstallmentScheduleItem`, `PatientInstallmentPlanDetail`, `PatientOrderSummary`, `PatientFinancialProfileResponse`, `CancelOperationRequest`, `RemindPaymentRequest`.
- **`backend/clinic_service/app/api/internal_clinics.py`:**
  - `GET /internal/clinics/{clinic_id}/finances/operations`: Agregación determinista de `InstallmentPlan`, presupuestos de `TreatmentBudget`, y `ClinicalOrder`. Cálculo dinámico de `ingresos_hoy` (en zona horaria `America/Lima`) y `por_cobrar`. Búsqueda textual y filtros avanzados.
  - `GET /internal/clinics/{clinic_id}/patients/{patient_id}/financial-profile`: Agregación integral del perfil financiero del paciente, total pagado, deuda pendiente, cronograma de cuotas y órdenes independientes.
  - `POST /internal/clinics/{clinic_id}/finances/operations/{operation_id}/cancel`: Cancelación lógica segura de órdenes clínicas (`PENDIENTE` → `CANCELADA`), planes de cuotas (`ACTIVE` → `CANCELLED`) o presupuestos (`APPROVED` → `CANCELLED`).
  - `POST /internal/clinics/{clinic_id}/finances/operations/{operation_id}/restore`: Restauración lógica de operaciones canceladas.
  - `POST /internal/clinics/{clinic_id}/patients/{patient_id}/remind-payment`: Creación/actualización de `ChatThread`, inserción de `ChatMessage` formal del odontólogo y generación de `UserNotification`.
- **`backend/gateway/app/api/v1/finances.py`:**
  - Endpoints públicos autenticados:
    - `GET /api/v1/finances/operations`
    - `GET /api/v1/patients/{patient_id}/finances`
    - `POST /api/v1/finances/operations/{operation_id}/cancel`
    - `POST /api/v1/finances/operations/{operation_id}/restore`
    - `POST /api/v1/patients/{patient_id}/remind-payment` (con despacho push).

### 2.2 Frontend — Flutter
- **`frontend/lib/core/config/api_config.dart`:**
  - Rutas añadidas: `financialOperations`, `patientFinancialProfile(id)`, `cancelFinancialOperation(id)`, `restoreFinancialOperation(id)`, `remindPayment(id)`.
- **`frontend/lib/features/finances/data/finance_repository.dart`:**
  - Modelos Flutter: `FinancialOperationModel`, `FinancialOperationsSummaryModel`, `FinancialOperationsResultModel`, `PatientTreatmentPlanSummaryModel`, `PatientInstallmentScheduleItemModel`, `PatientInstallmentPlanDetailModel`, `PatientOrderSummaryModel`, `PatientFinancialProfileModel`.
  - Integración nativa con `ApiClient`: Manejo transparente de token JWT, auto-refresco en caso de expiración (HTTP 401) y fallback a `10.0.2.2` / `127.0.0.1`.
- **`frontend/lib/features/finances/presentation/widgets/o045_payment_filters_modal.dart`:**
  - Modal Bottom Sheet con ajuste responsivo `FittedBox` en botones `Restablecer` y `Aplicar Filtros`.
- **`frontend/lib/features/finances/presentation/o044_payment_history_screen.dart`:**
  - Pantalla principal O-044 con barra de búsqueda con debounce de 350 ms, tarjetas de métricas reactivas, lista de transacciones recientes, badges cromáticos y diálogos de cancelación/restauración.
- **`frontend/lib/features/finances/presentation/o030_patient_finances_screen.dart`:**
  - Perfil financiero O-030 con acceso al chat O-031, desglose de planes y cuotas, y botones interactivos de "Recordar pago".
- **`frontend/lib/core/router/app_router.dart`:**
  - `/finances` mapeado por defecto a `O044PaymentHistoryScreen()`.
  - `/finances/analytics` mapeado a `O025FinancialDashboardScreen()`.
  - `/patients/:id/finances` mapeado a `O030PatientFinancesScreen()`.

---

## 3. EVIDENCIAS VISUALES AUTÉNTICAS (`emulator-5554`)

Todas las capturas fueron tomadas directamente en el emulador Android activo (`emulator-5554`) con la sesión del Odontólogo Dr. Carlos Valdivia QA:

| N° | Captura | Descripción Técnica |
| :---: | :--- | :--- |
| **01** | ![01_o044_historial_pagos_general.png](file:///C:/Users/bruce/.gemini/antigravity/brain/f7cb0eed-4b2a-4d4d-8929-2896fe19aa6d/01_o044_historial_pagos_general.png) | **O-044 Historial de Pagos:** Vista principal por defecto al pulsar la pestaña Pagos. Muestra header, barra de búsqueda, métricas `INGRESOS HOY (S/ 0.00)` y `POR COBRAR (S/ 169,311.66)`, sección de transacciones recientes con badges `EN PROCESO 1/3` y `PAGADO`. |
| **02** | ![02_o044_busqueda_dinamica_paciente.png](file:///C:/Users/bruce/.gemini/antigravity/brain/f7cb0eed-4b2a-4d4d-8929-2896fe19aa6d/02_o044_busqueda_dinamica_paciente.png) | **O-044 Búsqueda Dinámica:** Al filtrar por `prueba06`, se despliega el banner `"Mostrando finanzas de: prueba06 prueba6"` y se recalculan dinámicamente las métricas: `POR COBRAR: S/ 400.00` y `1 operación`. |
| **03** | ![03_o045_modal_filtros_pagos.png](file:///C:/Users/bruce/.gemini/antigravity/brain/f7cb0eed-4b2a-4d4d-8929-2896fe19aa6d/03_o045_modal_filtros_pagos.png) | **O-045 Modal de Filtros:** Bottom sheet modal abierto con las 3 secciones: Rango de Fechas, Estado de Pago y Método de Pago. Botones `Restablecer` y `Aplicar Filtros` ajustados y sin desborde. |
| **04** | ![04_o045_filtrado_en_proceso.png](file:///C:/Users/bruce/.gemini/antigravity/brain/f7cb0eed-4b2a-4d4d-8929-2896fe19aa6d/04_o045_filtrado_en_proceso.png) | **O-044 Filtros Aplicados:** Vista tras aplicar el filtro de estado `En proceso`, mostrando indicador verde en el botón de filtros y filtrando a 27 operaciones con badge `EN PROCESO 1/3`. |
| **05** | ![05_o044_modal_cancelar_confirmacion.png](file:///C:/Users/bruce/.gemini/antigravity/brain/f7cb0eed-4b2a-4d4d-8929-2896fe19aa6d/05_o044_modal_cancelar_confirmacion.png) | **O-044 Confirmación de Cancelación:** Diálogo modal seguro de confirmación al presionar "Cancelar" en la operación de cuotas de prueba06. |
| **06** | ![06_o030_finanzas_paciente_detalle.png](file:///C:/Users/bruce/.gemini/antigravity/brain/f7cb0eed-4b2a-4d4d-8929-2896fe19aa6d/06_o030_finanzas_paciente_detalle.png) | **O-030 Finanzas del Paciente:** Perfil financiero detallado del paciente `prueba06 prueba6`. Muestra Caso Clínico `#CC-2FBCE3`, botón de chat, tarjetas `TOTAL PAGADO (S/ 200.00)` y `DEUDA PENDIENTE (S/ 400.00)`, cuotas activas (Cuota 1 Pagada, Cuota 2 Vencida, Cuota 3 Pendiente) y botones "Recordar pago". |
| **07** | ![07_o031_navegacion_chat_paciente.png](file:///C:/Users/bruce/.gemini/antigravity/brain/f7cb0eed-4b2a-4d4d-8929-2896fe19aa6d/07_o031_navegacion_chat_paciente.png) | **O-031 Chat Clínico:** Pantalla de conversación clínica abierta directamente desde el ícono de chat en el encabezado de O-030. |
| **08** | ![08_o025_finanzas_flujo_caja_analitica.png](file:///C:/Users/bruce/.gemini/antigravity/brain/f7cb0eed-4b2a-4d4d-8929-2896fe19aa6d/08_o025_finanzas_flujo_caja_analitica.png) | **O-025 Analítica Preservada:** Pantalla de Finanzas y Flujo de Caja abierta al pulsar el botón de analítica (gráfico) en el header de O-044. |

---

## 4. RESULTADOS DE PRUEBAS AUTOMATIZADAS

### 4.1 Pytest Backend (`tests/test_o044_o045_o030_dentist_payments_qa.py`)
```text
tests/test_o044_o045_o030_dentist_payments_qa.py::TestDentistPaymentsDashboardO044O045O030::test_01_get_financial_operations_summary_and_list PASSED [ 12%]
tests/test_o044_o045_o030_dentist_payments_qa.py::TestDentistPaymentsDashboardO044O045O030::test_02_dynamic_search_recalculates_patient_metrics PASSED [ 25%]
tests/test_o044_o045_o030_dentist_payments_qa.py::TestDentistPaymentsDashboardO044O045O030::test_03_payment_status_filter_o045 PASSED [ 37%]
tests/test_o044_o045_o030_dentist_payments_qa.py::TestDentistPaymentsDashboardO044O045O030::test_04_payment_method_filter_o045 PASSED [ 50%]
tests/test_o044_o045_o030_dentist_payments_qa.py::TestDentistPaymentsDashboardO044O045O030::test_05_date_range_filter_o045 PASSED [ 62%]
tests/test_o044_o045_o030_dentist_payments_qa.py::TestDentistPaymentsDashboardO044O045O030::test_06_patient_financial_profile_o030 PASSED [ 75%]
tests/test_o044_o045_o030_dentist_payments_qa.py::TestDentistPaymentsDashboardO044O045O030::test_07_remind_payment_notification PASSED [ 87%]
tests/test_o044_o045_o030_dentist_payments_qa.py::TestDentistPaymentsDashboardO044O045O030::test_08_cancel_and_restore_operation PASSED [100%]

============================== 8 passed in 2.73s ==============================
```

### 4.2 Flutter Widget & Unit Tests (`frontend/test/o044_o045_o030_payments_dashboard_test.dart`)
```text
00:00 +0: Figma O-044 · Historial de Pagos Tests Renders header, search bar, metric cards and operations
00:00 +1: Figma O-044 · Historial de Pagos Tests Live search filters operations and recalculates metrics
00:01 +2: Figma O-044 · Historial de Pagos Tests Modal O-045 opens and allows resetting and applying filters
00:01 +3: Figma O-044 · Historial de Pagos Tests Cancel and restore dialogs work safely
00:01 +4: Figma O-030 · Finanzas del Paciente Tests Renders patient profile, summary cards, treatment plans, installments and reminder button
00:01 +5: All tests passed!
```
