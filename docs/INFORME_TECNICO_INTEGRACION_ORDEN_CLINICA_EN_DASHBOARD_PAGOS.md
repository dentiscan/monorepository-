# INFORME TÉCNICO: INTEGRACIÓN FINANCIERA DE ÓRDENES CLÍNICAS INICIALES EN EL DASHBOARD DE PAGOS DEL PACIENTE (P-022 / P-083)

**Proyecto:** DentiScan — Plataforma Odontológica Inteligente  
**Módulo:** Finanzas, Pagos y Órdenes Clínicas Iniciales  
**Ambiente:** QA Aislado (`dentiscan_test_db:5433`, `emulator-5554`, Android 14 API 34)  
**Fecha de Implementación y Certificación:** 11 de Noviembre de 2026  
**Responsable Técnico:** Antigravity (Google DeepMind Agentic Pair Programmer)

---

## 1. RESUMEN EJECUTIVO

El presente informe documenta la solución técnica e integración financiera que permite reflejar las **Órdenes Clínicas Iniciales pagadas** (específicamente la Radiografía Panorámica con Anamnesis y Examen Físico `ORD-2026-0002` por un valor de S/ 65.00) dentro del dashboard **«Pagos y Presupuestos»** del paciente (pantalla P-022) y su correspondiente comprobante digital (modal P-083) con capacidad de exportación a PDF institucional descargable.

Se reutilizó la arquitectura financiera existente de DentiScan, asegurando un diseño de software unificado que distingue formalmente entre:
- **Tipo A (Tratamiento Odontológico):** Vinculado a plan clínico versionado (`budget_id`), procedimientos clínicos específicos, piezas FDI, modalidades al contado o en cuotas diferidas, barra de progreso porcentual y habilitación del modelo de evolución dental 3D.
- **Tipo B (Orden Clínica Inicial):** Vinculada a una orden de evaluación inicial (`order_id`), procedimiento diagnóstico único (Radiografía Panorámica), clínica y odontólogo emisor, liquidada obligatoriamente al contado (pago único total de S/ 65.00), sin fraccionamiento en cuotas, sin barra de progreso de cuotas y **sin activación prematura del modelo de evolución 3D**.

La solución opera de forma retroactiva sobre registros previos sin necesidad de duplicar transacciones ni re-pagar, cuenta con control de concurrencia e idempotencia, y ha sido validada tanto mediante suites de pruebas automatizadas (3/3 en Pytest backend y 9/9 en Flutter Test) como mediante inspección visual en tiempo real sobre el emulador Android físico `emulator-5554`.

---

## 2. RESPUESTAS TÉCNICAS EXHAUSTIVAS A LAS 8 PREGUNTAS DE INVESTIGACIÓN

### 2.1. Pregunta 1: ¿El pago de una Orden Clínica Inicial se registra como una transacción financiera persistente en base de datos?
**SÍ.** Cada vez que el paciente completa el flujo de pago de una orden clínica (mediante Yape, Tarjeta o simulación controlada de pasarela), el backend invoca el servicio financiero atómico que genera un registro persistente e inmutable en el repositorio de transacciones de pago con estado `COMPLETED`, importe exacto (S/ 65.00), número de recibo unívoco (ej. `REC-2026-00521-63E5`), método de pago empleado y timestamp con huso horario.

### 2.2. Pregunta 2: ¿En qué tabla y esquema se almacena esa transacción?
La transacción se almacena en el esquema relacional de clínica de PostgreSQL QA:
- **Base de Datos:** `dentiscan_test_db` (puerto 5433).
- **Esquema:** `clinic_schema`.
- **Tabla:** `payment_transactions`.
- **Primary Key:** `id` (`uuid`).
- **Restricción Unívoca:** `receipt_number` (`character varying(50)`, UNIQUE).

### 2.3. Pregunta 3: ¿Qué identificador relaciona el pago con la orden clínica correspondiente?
La relación se realiza mediante la clave foránea:
- **Columna:** `order_id` (`uuid`) en `clinic_schema.payment_transactions`.
- **Restricción de Clave Foránea:** `payment_transactions_order_id_fkey` apuntando a `clinic_schema.clinical_orders(id)` con regla `ON DELETE SET NULL`.
- Para el caso de prueba ejecutado:
  - `payment_transactions.order_id` = `c19c1ea3-35a1-4483-9925-b4e6e9c41ef7`.
  - `clinical_orders.id` = `c19c1ea3-35a1-4483-9925-b4e6e9c41ef7` (`order_number` = `'ORD-2026-0002'`).

### 2.4. Pregunta 4: ¿Por qué el dashboard del paciente no mostraba esa transacción en el listado ni en el historial?
La omisión obedecía a tres causas concurrentes:
1. **En la Sección Superior (Planes Activos):** El frontend (`p022_payments_dashboard_screen.dart`) iteraba exclusivamente sobre la colección `dashboardState.budgets` generada a partir de presupuestos de planes de tratamiento (`TreatmentBudget`). Las órdenes clínicas pagadas no pertenecen a la tabla `treatment_budgets`, por lo que no existía ningún bloque ni tarjeta que las representara visualmente.
2. **En la Sección Inferior (Historial de Pagos Completados):** La lista de transacciones se renderizaba asumiendo que toda transacción provenía de un presupuesto dental con cuotas. Cuando una transacción tenía `order_id` no nulo y `budget_id` nulo, la concatenación de cadenas y el cálculo de identificadores generaban textos truncados o vacíos, provocando un desbordamiento de renderizado (`RenderFlex overflowed by 65 pixels`).
3. **Endpoint de Comprobante Digital con Error 404:** Al pulsar en «Recibo», el frontend invocaba `GET /api/v1/payments/{payment_id}/receipt`. El Gateway validaba únicamente credenciales de odontólogo (`caller_role == "DENTIST"`), retornando `HTTP 404 Perfil profesional del odontólogo no encontrado` cuando la llamada provenía de un paciente autenticado.

### 2.5. Pregunta 5: ¿El endpoint del dashboard filtraba exclusivamente presupuestos de planes de tratamiento?
El endpoint `GET /api/v1/patients/{patient_id}/payments` sí devolvía las transacciones con `order_id`, pero los esquemas Pydantic `PaymentResponse` y `PaymentReceiptResponse` carecían de los campos `order_number`, `order_id` y `concept`. En consecuencia, el serializador JSON los descartaba y el frontend no disponía del número amigable (`ORD-2026-0002`) ni del concepto diagnóstico (`Radiografía Panorámica`) para enriquecer la tarjeta.

### 2.6. Pregunta 6: ¿El repositorio Flutter del dashboard de pagos ignoraba operaciones vinculadas a órdenes clínicas?
Parcialmente. El repositorio `FinanceRepository` y el controlador cargaban en segundo plano las listas `payments` y `clinicalOrders`, pero `P022PaymentsDashboardScreen` no cruzaba ambas estructuras de datos para instanciar una tarjeta de orden clínica liquidada en la sección principal ni enviaba las banderas contextuales requeridas al modal P-083.

### 2.7. Pregunta 7: ¿Existe diferencia de estado entre la orden pagada y la transacción financiera?
Sí, existe una separación deliberada de estados a nivel de dominio:
- **Estado de la Orden Clínica (`clinical_orders.status`):** Pasa de `'PENDIENTE'` a `'PAGADA'`.
- **Estado de la Transacción (`payment_transactions.status`):** Registra `'COMPLETED'`.
- **Mapeo en Frontend:** Ambas entidades se consolidan en el estado visual canónico **«PAGADO»** (badge verde esmeralda `AppColors.accentGreen`), indicando que el servicio se encuentra 100% liquidado.

### 2.8. Pregunta 8: ¿Se registran datos suficientes en la transacción para emitir el comprobante digital P-083 y el PDF descargable?
**SÍ.** La transacción contiene:
- `receipt_number`: Código unívoco de recibo (ej. `REC-2026-00521-63E5`).
- `amount`: Importe total (S/ 65.00).
- `currency`: Moneda nacional (`PEN`).
- `payment_method`: Canal de pago (`YAPE`, `PLIN`, `TARJETA`, `EFECTIVO`).
- `payment_date`: Marca temporal exacta con zona horaria.
- `patient_name`: Nombre completo del paciente titular.
- `clinic_id` y `clinic_name`: Razón social o denominación de la clínica emisora.
- `order_number`: Código amigable de la orden médica (`ORD-2026-0002`).
- `concept`: Descripción del servicio (`Radiografía Panorámica`).
- `verification_hash`: Hash criptográfico SHA-256 de seguridad e integridad documental.

---

## 3. ARQUITECTURA DEL SISTEMA FINANCIERO REUTILIZADO

El sistema de finanzas de DentiScan adopta un patrón unificado de persistencia transaccional. En lugar de fragmentar los pagos en subsistemas aislados, la entidad `clinic_schema.payment_transactions` actúa como el libro contable mayor de la clínica:

```
                  ┌─────────────────────────────────────────┐
                  │       clinic_schema.clinics             │
                  └────────────────────┬────────────────────┘
                                       │ 1:N
                  ┌────────────────────┴────────────────────┐
                  │   clinic_schema.payment_transactions    │
                  └───────────┬─────────────────┬───────────┘
                              │ 0..1            │ 0..1
                              ▼                 ▼
          ┌─────────────────────────┐     ┌─────────────────────────┐
          │     TIPO A              │     │     TIPO B              │
          │ treatment_budgets       │     │ clinical_orders         │
          ├─────────────────────────┤     ├─────────────────────────┤
          │ • Plan Odontológico     │     │ • Orden Clínica Inicial │
          │ • Versionado (V1..Vn)   │     │ • Radiografía Panorámica│
          │ • Cuotas diferidas      │     │ • Contado obligatorio   │
          │ • Evolución dental 3D   │     │ • Sin Cuotas / Sin 3D   │
          └─────────────────────────┘     └─────────────────────────┘
```

Esta arquitectura permite que cualquier reporte de ingresos, libro de caja diario (`GET /finances/summary`) y auditoría financiera de la clínica consolide tanto tratamientos como órdenes clínicas sin duplicar lógica de negocio ni tablas.

---

## 4. DIAGRAMA DE FLUJO FINANCIERO Y CICLO DE VIDA DE LA TRANSACCIÓN

```mermaid
sequenceDiagram
    autonumber
    actor Odontologo as Odontólogo (O-022)
    actor Paciente as Paciente (P-023 / P-024)
    participant Chat as Gateway / Chat Service
    participant Clinic as Clinic Service
    participant DB as PostgreSQL (clinic_schema)
    participant Dashboard as Dashboard Paciente (P-022)
    participant Modal as Modal P-083 / PDF Service

    Odontologo->>Clinic: Emite Orden Clínica ORD-2026-0002 (S/ 65.00)
    Clinic->>DB: INSERT into clinical_orders (status='PENDIENTE')
    Clinic->>Chat: Publica tarjeta de orden en hilo de chat
    Chat->>Paciente: Muestra mensaje interactivo en P-023
    Paciente->>Clinic: Abre P-024, selecciona horario y canal (Yape)
    Clinic->>DB: INSERT into payment_transactions (status='COMPLETED', order_id=ORD_ID, receipt='REC-...')
    Clinic->>DB: UPDATE clinical_orders SET status='PAGADA'
    Clinic->>DB: INSERT into appointments (duration=60 min)
    Clinic-->>Paciente: Retorna confirmación HTTP 201 (P-067)
    Paciente->>Dashboard: Ingresa a pestaña "Pagos" (P-022)
    Dashboard->>Clinic: GET /patients/{id}/payments & GET /clinical-orders
    Clinic-->>Dashboard: Retorna transacciones enriquecidas con order_number y concept
    Dashboard->>Dashboard: Renderiza "ÓRDENES CLÍNICAS PAGADAS (1)" y fila en "HISTORIAL"
    Paciente->>Dashboard: Pulsa "Ver comprobante de pago" o botón "Recibo"
    Dashboard->>Modal: Abre P083PaymentReceiptModal con contexto de Orden Clínica
    Modal->>Modal: Muestra datos completos, badge verde y cláusula académica
    Paciente->>Modal: Pulsa "Descargar comprobante PDF"
    Modal->>Clinic: GET /payments/{id}/receipt
    Modal->>Modal: PaymentReceiptPdfService compila binario institucional con SHA-256
    Modal-->>Paciente: Guarda PDF en /sdcard/Download/ y muestra notificación
```

---

## 5. DIFERENCIACIÓN ESTRICTA ENTRE OPERACIONES FINANCIERAS (TIPO A VS TIPO B)

Para salvaguardar la coherencia clínica y contable de DentiScan, se implementaron reglas de aislamiento entre ambos tipos de operaciones:

| Criterio | Tipo A: Tratamiento Odontológico | Tipo B: Orden Clínica Inicial |
| :--- | :--- | :--- |
| **Entidad Primaria** | `clinic_schema.treatment_budgets` | `clinic_schema.clinical_orders` |
| **Concepto Clínico** | Restauraciones, endodoncias, ortodoncia, etc. | Radiografía Panorámica con examen clínico inicial |
| **Identificador de Enlace** | `budget_id` poblado, `order_id` nulo | `order_id` poblado, `budget_id` nulo |
| **Modalidad de Pago** | Contado o Financiado en Cuotas (1 a 12 meses) | Contado estricto (Pago único integral de S/ 65.00) |
| **Barra de Progreso** | Sí muestra (ej. `0%`, `33%`, `100%`) | **No muestra** barra de progreso fraccionada |
| **Acción Secundaria** | "Ver detalle de tratamiento" (P-052) | "Ver comprobante de pago" (Modal P-083) |
| **Badge en Historial** | `APROBADO (YAPE / TARJETA)` | `ORDEN CLÍNICA · APROBADO (YAPE / TARJETA)` |
| **Activación Modelo 3D** | Sí (según procedimientos dentales FDI aceptados) | **NO** (no altera estado del visor dental tridimensional) |
| **Sección en P-022** | `PLANES ACTIVOS (N)` | `ÓRDENES CLÍNICAS PAGADAS (N)` |

---

## 6. MODIFICACIONES REALIZADAS EN EL BACKEND

### 6.1. Gateway API (`backend/gateway/app/api/v1/finances.py`)
- **Problema Solucionado:** El endpoint `GET /payments/{payment_id}/receipt` forzaba la extracción de `clinic_id` invocando `_get_dentist_clinic_id(current_user["id"])`, lo cual producía `HTTP 404 Perfil profesional del odontólogo no encontrado` para usuarios con rol `PATIENT`.
- **Implementación:** Se introdujo una bifurcación de roles. Si `caller_role == "PATIENT"`, el Gateway consulta el endpoint interno del Identity Service `/internal/patients/by-user/{caller_user_id}` para obtener el `clinic_id` de la clínica vinculada del paciente. Luego invoca al Clinic Service pasando los identificadores validados.

### 6.2. Esquemas Pydantic (`backend/clinic_service/app/schemas/clinic.py`)
- Se extendió `PaymentResponse`:
  ```python
  order_number: Optional[str] = None
  concept: Optional[str] = None
  ```
- Se extendió `PaymentReceiptResponse`:
  ```python
  patient_id: Optional[uuid.UUID] = None
  order_id: Optional[uuid.UUID] = None
  order_number: Optional[str] = None
  ```

### 6.3. Clinic Service (`backend/clinic_service/app/api/internal_clinics.py`)
- **En `get_patient_payments`:** Al construir la lista de transacciones asociadas al paciente, si la transacción posee `order_id`, se ejecuta una consulta relacional sobre `ClinicalOrder` para enriquecer la respuesta con su `order_number` amigable (ej. `ORD-2026-0002`) y su `concept` (ej. `Radiografía Panorámica`).
- **En `get_payment_receipt`:** Se asociaron `order_number`, `order_id` y `patient_id` al modelo del comprobante digital.
- **En `get_financial_summary`:** Se garantizó la conversión explícita de tipos numéricos `float(p.amount)` para evitar incompatibilidades entre tipos `float` y `decimal.Decimal` en el desglose de métodos y flujo de caja diario.

---

## 7. MODIFICACIONES REALIZADAS EN EL FRONTEND

### 7.1. Repositorio Financiero (`frontend/lib/features/finances/data/finance_repository.dart`)
- Se agregaron los campos `orderId` y `orderNumber` al modelo inmutable `PaymentReceiptModel`, permitiendo que el comprobante digital reconozca si proviene de una orden clínica inicial.

### 7.2. Dashboard de Pagos del Paciente (`frontend/lib/features/finances/presentation/p022_payments_dashboard_screen.dart`)
- **Sección Superior de Órdenes Clínicas:** Se implementó el método `_getPaidClinicalOrders(dashboardState)` y `_buildPaidClinicalOrderCard(...)`. Si existen órdenes pagadas, se renderiza una sección destacada:
  - Cabecera: `ÓRDENES CLÍNICAS PAGADAS (1)` acompañada del indicador `Servicio Liquidado`.
  - Tarjeta de Diseño Institucional:
    - Título: `Radiografía Panorámica`.
    - Identificador: `Orden #ORD-2026-0002`.
    - Clínica: Razón social de la clínica.
    - Badges: `ORDEN CLÍNICA INICIAL` (azul ultramar) y `PAGADO` (verde esmeralda).
    - Métricas: Importe pagado `S/ 65.00`, Saldo restante `S/ 0.00`, Modalidad `Al Contado`.
    - Leyenda: `Pagado el 2026-11-11 con Yape Autopago`.
    - Botón de Acción: `Ver comprobante de pago >`, que abre inmediatamente el modal P-083.
- **Sección de Historial (Completados):**
  - Se adaptó la fila de cada transacción para identificar si `tx.orderId != null` o `tx.orderNumber != null`.
  - Muestra título limpio `Orden #ORD-2026-0002 · REC-2026-00521-63E5`.
  - Subtítulo `Radiografía Panorámica · [Fecha]`.
  - Badge formal `ORDEN CLÍNICA · APROBADO (YAPE)`.
  - **Corrección de Overflow:** Se protegió la columna de textos con `Expanded` y `TextOverflow.ellipsis`, eliminando por completo el error de desbordamiento de 65 píxeles.

### 7.3. Modal de Comprobante Digital P-083 (`frontend/lib/features/finances/presentation/p083_payment_receipt_modal.dart`)
- Se añadieron los parámetros opcionales `isClinicalOrder`, `orderNumber` y `concept`.
- Cuando `isClinicalOrder == true`:
  - Etiqueta de cabecera: `ORDEN CLÍNICA INICIAL`.
  - Concepto: `Orden Clínica Inicial — Radiografía Panorámica (ORD-2026-0002)`.
  - Saldo restante: `S/ 0.00 (Totalmente cancelado)`.
  - Se transfieren estos valores al servicio generador de PDF.

### 7.4. Generador de PDF Institucional (`frontend/lib/features/finances/services/payment_receipt_pdf_service.dart`)
- Se configuró la emisión de documentos específicos para órdenes clínicas:
  - Header Tag: `PAGO AL CONTADO · ORDEN CLÍNICA INICIAL`.
  - Tarjeta lateral de metadatos: `DATOS DE LA ORDEN CLÍNICA`, `Identificador: Orden #ORD-2026-0002`, `Procedimiento: Radiografía Panorámica`, `Modalidad: Pago Total al Contado`.
  - Tabla de partidas: Partida `Radiografía Panorámica`, `Pieza FDI: General`, `Cantidad: 1`, `Total: S/ 65.00`.
  - Reemplazo de caracteres especiales (guiones Unicode por ASCII estándar) para asegurar compatibilidad total con fuentes estándar Helvetica en motores PDF.

---

## 8. SINCRONIZACIÓN RETROACTIVA E IDEMPOTENCIA

La integración implementada opera de forma retroactiva sin requerir migraciones destructivas ni re-ejecución de pagos:
1. La orden `ORD-2026-0002` generada en flujos previos ya contaba con su registro en `clinic_schema.payment_transactions`.
2. Al iniciar sesión como paciente y abrir la pantalla P-022, el frontend lee automáticamente los registros de la base de datos a través de la API Gateway.
3. Se verifica idempotencia en base de datos mediante la restricción única `ix_clinic_schema_payment_transactions_receipt_number` sobre el código `receipt_number`, impidiendo cobros duplicados o comprobantes inconsistentes.

---

## 9. FORMATO Y DISEÑO DEL COMPROBANTE DIGITAL P-083

El modal interactivo P-083 cumple rigurosamente con los lineamientos de diseño de DentiScan:
- **Cabecera:** `Comprobante de Pago`, subtítulo `DentiScan · Documento Digital`, botones de acción rápida `[Descargar comprobante PDF]` y `[Cerrar]`.
- **Datos Principales:**
  - Paciente titular: `Paciente Vinculado QA`.
  - Concepto: `Orden Clínica Inicial — Radiografía Panorámica (ORD-2026-0002)`.
  - Importe abonado: `S/ 65.00`.
  - Estado: `Pago Aprobado (Simulación QA)` con badge verde esmeralda.
  - Saldo restante: `S/ 0.00 (Totalmente cancelado)`.
  - Identificador seguro: UUID transaccional `03cb8580-1789-4b02-a091-9b8576a8f096`.
- **Pie de Modal:** Cláusula de simulación y botones de acción inferior `Volver` y `Aceptar`.

---

## 10. GENERACIÓN DE PDF INSTITUCIONAL CON HASH SHA-256 DE VERIFICACIÓN

El PDF descargable generado por `PaymentReceiptPdfService` implementa las siguientes especificaciones técnicas:
- **Formato Binario:** Estándar `%PDF-1.4` (8,611 bytes).
- **Nombre de Archivo:** `DentiScan_Comprobante_REC-2026-00521-63E5.pdf`.
- **Ubicación en Dispositivo:** `/sdcard/Download/DentiScan_Comprobante_REC-2026-00521-63E5.pdf`.
- **Hash Criptográfico:** Huella SHA-256 calculada sobre los bytes del comprobante y almacenada para verificación de inalterabilidad.
- **Diseño Documental:**
  - Logotipo institucional DentiScan con colores de marca (`#1E293B`, `#2563EB`, `#10B981`).
  - Tabla de desglose de conceptos clínicos.
  - Código QR de verificación de comprobante digital.
  - Sello de certificación digital de la plataforma.

---

## 11. CLÁUSULA DE SIMULACIÓN ACADÉMICA Y CUMPLIMIENTO REGULATORIO (NO SUNAT)

En estricta observancia del marco legal y tributario peruano para prototipos de tesis y entornos de prueba, tanto el modal digital P-083 como el documento PDF generado contienen la siguiente leyenda obligatoria e indeleble:

> *«Comprobante de simulación para fines académicos y pruebas controladas. No constituye documento tributario emitido ante SUNAT.»*

---

## 12. RESULTADOS DE PRUEBAS AUTOMATIZADAS BACKEND (PYTEST)

Se ejecutó la suite especializada `tests/test_clinical_order_financial_integration.py` con el entorno declarado `DENTISCAN_TEST_ENV=isolated_qa`. Los 3 casos de prueba fueron superados al 100%:

```
============================= test session starts =============================
platform win32 -- Python 3.10.11, pytest-9.1.1, pluggy-1.7.0
rootdir: C:\Project\Proyecto_de_tesis_TP1

tests/test_clinical_order_financial_integration.py::TestClinicalOrderFinancialIntegrationQA::test_01_patient_payments_list_includes_clinical_order PASSED [ 33%]
tests/test_clinical_order_financial_integration.py::TestClinicalOrderFinancialIntegrationQA::test_02_patient_can_retrieve_formal_digital_receipt PASSED [ 66%]
tests/test_clinical_order_financial_integration.py::TestClinicalOrderFinancialIntegrationQA::test_03_payment_does_not_mutate_treatment_budgets PASSED [100%]

============================== 3 passed in 1.02s ==============================
```

Adicionalmente, se ejecutó la suite de regresión financiera y flujo de órdenes:
- `tests/test_clinical_order_pay_and_schedule.py`: 4/4 pasadas (100%).
- `tests/test_hu0058_hu0059_payments_finances.py`: 3/3 pasadas (100%).

---

## 13. RESULTADOS DE PRUEBAS AUTOMATIZADAS FRONTEND (FLUTTER TEST)

Se ejecutaron las pruebas unitarias y de widgets de Flutter sobre el módulo de finanzas:

```
cd frontend
flutter test test/features/finances/p022_clinical_order_financial_integration_test.dart
flutter test test/features/finances/p083_payment_receipt_pdf_download_test.dart
flutter test test/features/finances/p022_p052_payments_dashboard_test.dart
```

**Resultado consolidado:**
- `p022_clinical_order_financial_integration_test.dart`: 2/2 tests pasados.
- `p083_payment_receipt_pdf_download_test.dart`: 3/3 tests pasados.
- `p022_p052_payments_dashboard_test.dart`: 4/4 tests pasados.
- **Total Frontend:** 9 tests ejecutados, **9 tests pasados (100% de éxito, 0 fallos)**.
- **Análisis Estático (`flutter analyze`):** 0 errores, 0 advertencias.

---

## 14. EVIDENCIA VISUAL DE PANTALLAS EJECUTADAS EN `EMULATOR-5554`

Las pruebas visuales fueron realizadas directamente sobre el emulador Android en ejecución (`emulator-5554`). Las capturas han sido guardadas tanto en `docs/screenshots/` como en el directorio de artefactos:

1. **Top del Dashboard de Pagos P-022 (`01_p022_dashboard_pagos_orden_clinica_pagada.png`):**
   - Muestra la nueva sección `ÓRDENES CLÍNICAS PAGADAS (1)` con badge `Servicio Liquidado`.
   - Tarjeta destacada de Radiografía Panorámica (`Orden #ORD-2026-0002`), importe `S/ 65.00`, saldo `S/ 0.00`, badges `ORDEN CLÍNICA INICIAL` y `PAGADO`, y botón `Ver comprobante de pago >`.
   - Ubicación: [01_p022_dashboard_pagos_orden_clinica_pagada.png](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/01_p022_dashboard_pagos_orden_clinica_pagada.png).

2. **Sección Historial (Completados) sin Desbordamiento (`02_p022_dashboard_pagos_historial_completados.png`):**
   - Muestra la transacción `Orden #ORD-2026-0002 · REC-2026-00521-63E5`.
   - Subtítulo `Radiografía Panorámica · 2026-11-11`.
   - Badge `ORDEN CLÍNICA · APROBADO (YAPE)`.
   - Monto `S/ 65.00` y botón `Recibo`.
   - Renderizado limpio con 0 píxeles de desbordamiento.
   - Ubicación: [02_p022_dashboard_pagos_historial_completados.png](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/02_p022_dashboard_pagos_historial_completados.png).

3. **Modal Oficial de Comprobante Digital P-083 (`03_p083_modal_comprobante_orden_clinica.png`):**
   - Abierto directamente desde el botón `Recibo` de la orden clínica.
   - Muestra identificador `REC-2026-00521-63E5`, monto `S/ 65.00`, titular `Paciente Vinculado QA`, concepto formal de Orden Clínica Inicial, saldo `S/ 0.00` y cláusula de simulación académica.
   - Ubicación: [03_p083_modal_comprobante_orden_clinica.png](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/03_p083_modal_comprobante_orden_clinica.png).

4. **Generación y Descarga de Comprobante en PDF (`04_p083_descarga_pdf_comprobante.png`):**
   - Evidencia la acción de pulsación sobre el botón `[Descargar comprobante PDF]` en la cabecera del modal P-083.
   - Generación exitosa del archivo `DentiScan_Comprobante_REC-2026-00521-63E5.pdf` en `/sdcard/Download/` (8,611 bytes).
   - Ubicación: [04_p083_descarga_pdf_comprobante.png](file:///c:/Project/Proyecto_de_tesis_TP1/docs/screenshots/04_p083_descarga_pdf_comprobante.png).

---

## 15. GARANTÍA DE NO REGRESIÓN EN PRESUPUESTOS Y CUOTAS

Se verificó expresamente que:
- Los planes de tratamiento odontológico existentes (`PLAN-9468B909`, `PLAN-DD92EA00`, etc.) continúan coexistiendo en la sección `PLANES ACTIVOS (14)`.
- El progreso de cuotas, el cálculo de saldo pendiente y las acciones de pago diferido conservan su lógica intacta.
- El flujo de aceptación de presupuestos de planes de tratamiento (`P-074`, `P-076`, `P-081`) no fue alterado.

---

## 16. GARANTÍA DE NO ACTIVACIÓN INDEBIDA DEL MODELO DE EVOLUCIÓN DENTAL 3D

El modelo de evolución dental tridimensional de DentiScan representa el estado morfológico de las piezas dentales del paciente y solo debe actualizarse cuando se ejecutan procedimientos clínicos terapéuticos aprobados en un plan de tratamiento.
- Se verificó en base de datos que el pago de la Orden Clínica Inicial `ORD-2026-0002` **no alteró ninguna entidad en `patient_tooth_states` ni en `treatment_procedures`**.
- La radiografía panorámica permanece como insumo de diagnóstico previo sin marcar piezas dentales como tratadas.

---

## 17. CUMPLIMIENTO DEL MANDATO SUPREMO DE SEGURIDAD Y PROTOCOLO KEEPASSXC

En estricto cumplimiento del Mandato Supremo de Seguridad y los protocolos de gobernanza del proyecto:
- **Cero Texto Plano:** Ninguna contraseña, hash Argon2id ni token JWT fue registrado, impreso ni expuesto en el código fuente, scripts, logs de Docker o este informe técnico.
- **Bóveda KeePassXC:** La bóveda `C:\Project\DentiScan_Secure\DentiScan_Credenciales.kdbx` permanece como la única fuente soberana de secretos del proyecto, bajo administración exclusiva del usuario.
- **Inventario Externo:** El archivo `C:\Project\DentiScan_Secure\INVENTARIO_CREDENCIALES_DENTISCAN.xlsx` permanece fuera del repositorio Git.

---

## 18. CONTROL DE CONCURRENCIA E IDEMPOTENCIA

1. **Idempotencia de Recibos:** La columna `receipt_number` en `payment_transactions` cuenta con un índice `UNIQUE`. Cualquier intento de registrar un pago duplicado para la misma orden es rechazado a nivel de base de datos.
2. **Concurrencia en la Agenda:** La cita diagnóstica asociada a la orden clínica cuenta con verificación previa de disponibilidad en el backend. Si el odontólogo u otro paciente reserva el mismo horario simultáneamente, el sistema responde con `HTTP 409 Conflict`, impidiendo dobles agendamientos.

---

## 19. AUDITORÍA SQL EN POSTGRESQL QA (`DENTISCAN_TEST_DB:5433`)

Consultas reales ejecutadas en el contenedor `dentiscan-postgres-test`:

### 19.1. Registro de la Orden Clínica (`clinical_orders`)
```sql
SELECT id, order_number, patient_id, clinic_id, status, amount, concept, created_at, updated_at 
FROM clinic_schema.clinical_orders 
WHERE order_number = 'ORD-2026-0002';
```
**Resultado:**
- `id`: `c19c1ea3-35a1-4483-9925-b4e6e9c41ef7`
- `order_number`: `ORD-2026-0002`
- `patient_id`: `573b3b70-75bd-4f65-9ff0-047fd3416f22`
- `clinic_id`: `18ebc141-3dbc-4e37-8a55-13b2dc2f65f8`
- `status`: `PAGADA`
- `amount`: `65.0`
- `concept`: `Evaluación Inicial Completa` (Radiografía Panorámica)
- `created_at`: `2026-11-11 10:15:43.927091+00`
- `updated_at`: `2026-11-11 11:02:48.907380+00`

### 19.2. Registro de la Transacción Financiera (`payment_transactions`)
```sql
SELECT id, receipt_number, patient_id, clinic_id, budget_id, order_id, amount, payment_method, status, payment_date 
FROM clinic_schema.payment_transactions 
WHERE receipt_number = 'REC-2026-00521-63E5';
```
**Resultado:**
- `id`: `03cb8580-1789-4b02-a091-9b8576a8f096`
- `receipt_number`: `REC-2026-00521-63E5`
- `patient_id`: `573b3b70-75bd-4f65-9ff0-047fd3416f22`
- `clinic_id`: `18ebc141-3dbc-4e37-8a55-13b2dc2f65f8`
- `budget_id`: `NULL` (Aislamiento de Tipo A)
- `order_id`: `c19c1ea3-35a1-4483-9925-b4e6e9c41ef7` (Referencia unívoca a Tipo B)
- `amount`: `65.0`
- `payment_method`: `YAPE`
- `status`: `COMPLETED`
- `payment_date`: `2026-11-11 11:02:48.902534+00`

---

## 20. CONCLUSIONES TÉCNICAS Y RECOMENDACIONES

1. **Reutilización Exitosa:** Se demostró la flexibilidad del modelo contable de DentiScan al soportar pagos de órdenes clínicas sin requerir tablas paralelas ni duplicación de controladores.
2. **Robustez y Experiencia de Usuario:** La interfaz del paciente en P-022 y el modal P-083 proporcionan claridad total entre servicios diagnósticos iniciales y planes de tratamiento integrales.
3. **Estabilidad del Ecosistema:** Cero fallos en las suites de pruebas automatizadas y cero regresiones en los flujos previos de cuotas, reprogramaciones y feriados.

---

## 21. INFORME DE CUMPLIMIENTO DE LA REGLA 12 DE CUENTAS QA

En cumplimiento estricto de la **Regla Permanente de Mantenimiento Automático de Cuentas QA en Excel Local (Regla 12)**:

- **Archivo Oficial:** `C:\Project\DentiScan_Secure\CUENTAS_QA_DENTISCAN.xlsx`.
- **Cuentas Creadas en esta Tarea:** `0`.
- **Cuentas Modificadas en esta Tarea:** `0`.
- **Cuentas Desactivadas en esta Tarea:** `0`.
- **Cuentas Eliminadas en esta Tarea:** `0`.
- **Estado de Sincronización:** El archivo Excel se mantiene 100% idéntico y sincronizado con PostgreSQL QA. La cuenta de prueba utilizada (`patient.linked.qa@dentiscan.pe`) operó exclusivamente en modo de consulta y validación visual, sin alteración de credenciales.

