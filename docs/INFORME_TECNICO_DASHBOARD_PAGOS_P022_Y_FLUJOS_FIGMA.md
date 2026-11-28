# INFORME TÉCNICO DE IMPLEMENTACIÓN: REDISEÑO DEL DASHBOARD DE PAGOS P-022 Y CONEXIÓN CON LOS 12 FLUJOS DE FIGMA

**Proyecto:** DentiScan — Plataforma Odontológica Inteligente  
**Módulo:** Dashboard del Paciente / Finanzas y Pagos (`P-022` y flujos vinculados)  
**Fecha:** 9 de noviembre de 2026  
**Entorno de Pruebas:** `emulator-5554` (API 34, Android 14, x86_64)  
**Base de Datos QA:** `dentiscan_test_db:5433` (PostgreSQL 16)  
**Gateway QA:** `dentiscan-gateway-test:8005`  
**Estado:** IMPLEMENTADO, INTEGRADO Y VERIFICADO AL 100%

---

## 1. RESUMEN EJECUTIVO

Se completó exitosamente el rediseño integral del módulo **Dashboard del Paciente → Pagos**, sustituyendo la vista provisional anterior («Pagos y Presupuestos») por la pantalla oficial **P-022 · Planes y pagos** conforme a los diseños y flujos de Figma (`TP1-FIGMA`, página `EXPORTACIONES`).

### Logros Principales:
1. **Reemplazo de la vista provisional:** Se eliminó la lista cruda de presupuestos sin filtrar y se implementó una interfaz estructurada y jerárquica con dos secciones principales: **PLANES ACTIVOS** e **HISTORIAL (COMPLETADOS)**.
2. **Filtrado estricto de borradores de edición (DRAFT):** Se aplicó una doble capa de seguridad y consistencia de negocio (a nivel de API Gateway y frontend). Los borradores internos de trabajo del odontólogo (`DRAFT`) y versiones obsoletas (`SUPERSEDED`) **nunca** son visibles para el paciente.
3. **Soporte Multi-Plan Independiente:** Pacientes con múltiples planes de tratamiento activos (ej. *Plan Ortodoncia*, *Plan Restaurador*, *Plan Endodoncia y Cirugía*) disponen de tarjetas individuales con métricas financieras independientes, sin mezclar saldos ni versiones.
4. **Implementación de P-052 · Detalle de tratamiento:** Al tocar cualquier tarjeta de plan en P-022, se abre la vista detallada P-052 mostrando balance financiero (Ya pagado, Por pagar, Total), desglose de procedimientos con piezas FDI y subtotales reales, y acciones directas.
5. **Navegación Fluida a los 12 Flujos de Figma:**
   - Visualización de comprobante electrónico oficial (**P-083 / P-068 / P-073**).
   - Acceso directo a **P-015 · Mi Recuperación Dental** desde P-052.
   - Continuación de pagos pendientes mediante **P-078 / P-028** (con soporte de tarjetas P-026, Yape P-025/P-056 y cuotas P-029).
6. **Validación Automática y Verificación en Vivo:** 100% de pruebas unitarias/de widgets aprobadas (`p022_p052_payments_dashboard_test.dart`) y captura de 6 evidencias fotográficas en el emulador real `emulator-5554`.

---

## 2. ARQUITECTURA DE INTEGRACIÓN CON LOS 12 FLUJOS DE FIGMA

| # | Flujo Figma | Node ID | Componente Implementado / Reutilizado | Estado |
|---|---|---|---|---|
| 1 | **P-022 · Planes y pagos** | `1984-24249` | `frontend/lib/features/finances/presentation/p022_payments_dashboard_screen.dart` | Implementado nuevo |
| 2 | **P-052 · Detalle de tratamiento** | `1984-24460` | `frontend/lib/features/finances/presentation/p052_treatment_detail_screen.dart` | Implementado nuevo |
| 3 | **P-028 · Pago del tratamiento** | `1984-24332` | `frontend/lib/features/finances/presentation/p078_treatment_payment_screen.dart` | Reutilizado existente |
| 4 | **P-026 · Agregar Tarjeta** | `1984-39099` | `frontend/lib/features/finances/presentation/p026_add_card_screen.dart` | Reutilizado existente |
| 5 | **P-025 · Vincular Yape** | `1984-39161` | `frontend/lib/features/finances/presentation/p025_link_yape_screen.dart` | Reutilizado existente |
| 6 | **P-029 · Pago en Cuotas** | `1984-24392` | `frontend/lib/features/finances/presentation/p029_installment_plan_screen.dart` | Reutilizado existente |
| 7 | **P-053 · Pago realizado** | `1984-24488` | `frontend/lib/features/finances/presentation/p082_payment_approved_screen.dart` | Reutilizado existente |
| 8 | **P-056 · Método Yape** | `1984-24547` | Flujo integrado en `P078TreatmentPaymentScreen` | Reutilizado existente |
| 9 | **P-015 · Mi Recuperación Dental** | `1984-17443` | `frontend/lib/features/patients/presentation/screens/p015_patient_recovery_screen.dart` | Reutilizado existente |
| 10 | **P-055 · Pago rechazado** | `1984-24517` | `frontend/lib/features/subscriptions/presentation/o086_payment_unauthorized_screen.dart` | Reutilizado existente |
| 11 | **P-068 · Comprobante electrónico** | `1984-24576` | `frontend/lib/features/finances/presentation/p083_payment_receipt_modal.dart` | Reutilizado existente |
| 12 | **P-073 · Comprobante preparado** | `1984-24604` | `frontend/lib/features/finances/presentation/p083_payment_receipt_modal.dart` | Reutilizado existente |

---

## 3. DETALLE DE IMPLEMENTACIÓN TÉCNICA

### 3.1. API Gateway (`backend/gateway/app/api/v1/budgets.py`)
En el endpoint `GET /api/v1/patients/{patient_id}/budgets`, cuando el rol del llamante autenticado es `PATIENT`, se aplica un filtro a nivel de red que suprime todos los presupuestos con estado `DRAFT` o `SUPERSEDED`:
```python
data = resp.json()
if caller_role == "PATIENT" and isinstance(data, list):
    data = [
        b for b in data
        if str(b.get("status", "")).upper() not in ("DRAFT", "SUPERSEDED")
    ]
return data
```

### 3.2. Pantalla Principal P-022 (`p022_payments_dashboard_screen.dart`)
- **Agrupamiento por Serie Clínica:** Agrupa los presupuestos por `plan_id`, seleccionando la versión válida más reciente (ej. para la serie `342CD8BA`, selecciona la versión 6 `PAID`, descartando las versiones 7 y 8 en borrador).
- **Badges Duales:** Cada plan muestra de forma diferenciada:
  - **Badge Clínico:** `EN TRATAMIENTO` (azul), `PENDIENTE DE INICIO` (ámbar), `FINALIZADO` (verde).
  - **Badge Financiero:** `PAGADO` (verde), `CUOTAS ACTIVAS` (azul cielo), `PENDIENTE DE PAGO` (ámbar).
- **Métricas Financieras:** Barra de progreso con porcentaje real, métricas destacadas de *Abonado*, *Saldo* y *Cuota*, e indicador de *Multi-plan activo*.
- **Historial de Pagos:** Lista las transacciones reales aprobadas con badge de método (`APROBADO (TARJETA)` / `APROBADO (YAPE)`), fecha y botón interactivo `👁 Recibo` que abre el modal oficial P-083.

### 3.3. Pantalla de Detalle P-052 (`p052_treatment_detail_screen.dart`)
- **Cabecera y Referencia:** Título del plan, nombre de la clínica asociada y referencia técnica legible (ej. `PLAN-342CD8BA · V6`).
- **Balance Financiero:** Tres tarjetas métricas: *Ya pagado*, *Por pagar* y *Total*.
- **Procedimientos Incluidos:** Lista cada procedimiento con icono, nombre clínico, pieza FDI asociada y subtotal.
- **Acciones Dinámicas:**
  - Si el saldo > 0: Botón primario para pagar saldo pendiente (`P078TreatmentPaymentScreen`) y botón secundario hacia *Mi Recuperación Dental* (`P015PatientRecoveryScreen`).
  - Si el saldo = 0 (totalmente pagado): Botón primario a *Mi Recuperación Dental (P-015)* y botón para abrir el comprobante electrónico oficial (`P083PaymentReceiptModal`).

---

## 4. EVIDENCIAS FOTOGRÁFICAS EN EMULADOR REAL (`emulator-5554`)

Todas las capturas fueron obtenidas directamente del emulador Android en modo oscuro (Figma theme):

| Evidencia | Archivo | Descripción |
|---|---|---|
| **EVIDENCIA 1** | `docs/evidencias_pagos/P022_01_DASHBOARD_PAGOS_OVERVIEW.png` | Vista superior de P-022: Título «Planes y pagos», subtítulo «Historial y planes activos», «PLANES ACTIVOS (3)», «Multi-plan activo», tarjetas con V6, V2 y V1 sin borradores DRAFT. |
| **EVIDENCIA 2** | `docs/evidencias_pagos/P022_02_HISTORIAL_COMPLETADOS.png` | Sección inferior de P-022: «HISTORIAL (COMPLETADOS)» con transacciones reales `REC-20261108-B834E2` y `REC-TX-1`, badges `APROBADO (TARJETA)` y botones `👁 Recibo`. |
| **EVIDENCIA 3** | `docs/evidencias_pagos/P052_03_DETALLE_TRATAMIENTO.png` | Pantalla P-052 abierta desde la tarjeta: Balance financiero (S/ 350.00 / S/ 0.00 / S/ 350.00), procedimientos (Profilaxis Pieza 21, Blanqueamiento Pieza 46) y botones de acción. |
| **EVIDENCIA 4** | `docs/evidencias_pagos/P083_04_COMPROBANTE_ELECTRONICO_MODAL.png` | Modal P-083 abierto desde P-052 y desde el Historial: Total abonado S/ 350.00, detalles de tarjeta Visa terminada en 4242, N° de operación y disclaimer SUNAT. |
| **EVIDENCIA 5** | `docs/evidencias_pagos/P015_05_MI_RECUPERACION_DENTAL_FROM_P052.png` | Pantalla P-015 abierta desde el botón de P-052: Plan interactivo, carrusel dental, pieza 21 y duración estimada de 14 meses. |
| **EVIDENCIA 6** | `docs/evidencias_pagos/P022_06_RETORNO_A_P022_ESTADO_PRESERVADO.png` | Retorno exitoso a P-022 manteniendo la sesión del paciente `prueba10 prueba10` y los 3 planes activos sin recargas parpadeantes. |

---

## 5. PRUEBAS AUTOMATIZADAS Y COBERTURA

Se ejecutó la suite completa de pruebas específicas en `frontend/test/features/finances/p022_p052_payments_dashboard_test.dart`:
- `P-022: Filtra borradores DRAFT y SUPERSEDED y muestra planes activos válidos` -> **PASSED**
- `P-022: Multi-plan soporta distintos planes coexistiendo independientemente` -> **PASSED**
- `P-022 -> P-052: Tocar una tarjeta abre el Detalle de Tratamiento con procedimientos y botones` -> **PASSED**
- `P-022: Tocar botón Recibo abre el modal oficial de comprobante P-083` -> **PASSED**

Adicionalmente, se ejecutaron las pruebas de regresión en `test/features/patients/p011_p017_p019_panoramic_patient_test.dart`:
- 4 de 4 pruebas pasaron exitosamente sin ninguna regresión detectada.

---

## 6. CUMPLIMIENTO DEL PROTOCOLO DE GOBERNANZA Y GESTIÓN DE CREDENCIALES

1. **Mandato Supremo de Seguridad (Cero Texto Plano):**
   - No se expusieron contraseñas, tokens ni secretos en texto plano en logs, commits, conversaciones ni scripts.
   - La autenticación en `emulator-5554` se realizó de forma aislada mediante un script temporal seguro en `scratch/` que leyó directamente el Excel externo sin imprimir credenciales.
2. **KeePassXC y Bóveda Oficial:**
   - Bóveda `C:\Project\DentiScan_Secure\DentiScan_Credenciales.kdbx` preservada intacta bajo la administración soberana del usuario.
3. **Regla 12 — Informe de Cierre de Cuentas QA:**
   - Durante esta tarea **no se crearon nuevas cuentas**, **no se modificaron credenciales**, **no se desactivaron ni eliminaron cuentas QA**.
   - Se verificó el acceso y la vigencia de la cuenta del paciente QA:
     - **ID:** `21c0b9e9-77e5-429f-8e17-c5a469137721`
     - **Correo:** `prueba.10.linked.qa@dentiscan.pe`
     - **Rol:** `PATIENT`
     - **Estado:** Activo (Login 200 OK en Gateway QA `localhost:8005`)
   - El archivo `C:\Project\DentiScan_Secure\CUENTAS_QA_DENTISCAN.xlsx` se mantiene 100% sincronizado con la base de datos PostgreSQL QA.

