# INFORME TÉCNICO DE AUDITORÍA Y CORRECCIÓN: PRIORIDADES OPERATIVAS EN CASOS ENTRANTES (O-005 / O-014)

**Proyecto:** DentiScan — Tesis TP1  
**Módulos Afectados:**  
- `O-005 · Panel Clínico / Casos Entrantes` (Dashboard Odontólogo)  
- `O-014 · Filtros de Búsqueda y Prioridades Operativas`  
- `Clinic Service & Gateway API` (Microservicios Backend)  
**Fecha de Emisión:** 16 de Noviembre de 2026  
**Estado:** Corrección Integral Completada y Verificada al 100% en `emulator-5554`  
**Dispositivo de Prueba:** `emulator-5554` (Android API 34, 1280x2856)

---

## 1. RESUMEN EJECUTIVO Y DIAGNÓSTICO DE CAUSA RAÍZ

Durante la auditoría clínica de la pantalla **O-005 · Panel Clínico**, se detectó una inconsistencia de modelado visual y funcional en el apartado **Casos Entrantes**:

1. **Confusión entre Riesgo Clínico y Prioridad Operativa:**
   - La esquina superior derecha de las tarjetas mostraba la etiqueta de **Riesgo Clínico** (`risk_level`: `ALTO RIESGO`, `MODERADO RIESGO`, `BAJO RIESGO`) calculada por la inferencia patológica del modelo 3D o radiográfico.
   - Cuando un paciente se encontraba en etapas como *Sin proceso clínico activo* (`NO_ACTIVE_PROCESS`) o pendiente de estudios diagnósticos, el backend asignaba `null` al riesgo clínico, lo que provocaba que la interfaz mostrara la leyenda desconcertante **«Riesgo no determinado»**.
2. **Divergencia con el Filtro O-014:**
   - Mientras el filtro avanzado O-014 permitía filtrar por **Prioridad Operativa** (`HIGH`, `MEDIUM`, `LOW_STABLE`), las tarjetas del dashboard visualizaban una dimensión clínica distinta, impidiendo que el odontólogo reconociera a simple vista qué pacientes requerían intervención urgente según su estado en el flujo asistencial.

### Solución Implementada
Se unificó la **Prioridad Operativa** como la **Única Fuente de Verdad** tanto para las tarjetas de **Casos Entrantes en O-005** como para el **Filtro O-014**:
- Se reemplazó la visualización de «Riesgo no determinado» en la esquina superior derecha por el rótulo exacto de prioridad: **`PRIORIDAD ALTA`**, **`PRIORIDAD MEDIA`** o **`PRIORIDAD BAJA`**.
- Se preservaron íntegramente los datos de riesgo clínico objetivo (`risk_level`, diagnósticos D1–D4, caries profunda) en PostgreSQL y el expediente del paciente (`O-022` / `O-035`), sin alteraciones ni borrado de información médica.

---

## 2. MATRIZ DEFINITIVA DE PRIORIDADES OPERATIVAS (FUENTE ÚNICA DE VERDAD)

La prioridad operativa se calcula determinísticamente a partir de la etapa clínica activa (`clinical_stage`) en la que se encuentra el paciente:

| Etapa Clínica (`clinical_stage`) | Etiqueta de Etapa (Inferior) | Prioridad Operativa (`operational_priority`) | Rótulo Superior O-005 (`op_priority_label`) | Fondo (Modo Claro / Oscuro) | Texto (Modo Claro / Oscuro) |
|---|---|---|---|---|---|
| `DIAGNOSIS_CONFIRMATION` | **Confirmación de Diagnóstico** | `HIGH` | **`PRIORIDAD ALTA`** | `#FEE2E2` / `#450A0A` | `#DC2626` / `#F87171` |
| `XRAY_PENDING` | **Radiografía Pendiente** | `MEDIUM` | **`PRIORIDAD MEDIA`** | `#FEF3C7` / `#451A03` | `#D97706` / `#FBBF24` |
| `PRE_EVALUATED_AI` | **Pre-evaluado por IA** | `MEDIUM` | **`PRIORIDAD MEDIA`** | `#FEF3C7` / `#451A03` | `#D97706` / `#FBBF24` |
| `XRAY_ORDER_SENT` | **Orden de Radiografía Enviada** | `LOW_STABLE` | **`PRIORIDAD BAJA`** | `#DCFCE7` / `#064E3B` | `#16A34A` / `#34D399` |
| `ANALYZING_XRAY_AI` | **Analizando Radiografía (IA)** | `LOW_STABLE` | **`PRIORIDAD BAJA`** | `#DCFCE7` / `#064E3B` | `#16A34A` / `#34D399` |
| `TREATMENT_PLAN_SENT` | **Plan de Tratamiento Enviado** | `LOW_STABLE` | **`PRIORIDAD BAJA`** | `#DCFCE7` / `#064E3B` | `#16A34A` / `#34D399` |
| `TREATMENT_ACCEPTED` | **Tratamiento Aceptado** | `LOW_STABLE` | **`PRIORIDAD BAJA`** | `#DCFCE7` / `#064E3B` | `#16A34A` / `#34D399` |
| `NO_ACTIVE_PROCESS` | **Sin proceso clínico activo** | `LOW_STABLE` | **`PRIORIDAD BAJA`** | `#DCFCE7` / `#064E3B` | `#16A34A` / `#34D399` |

> **Regla de Oro:** Ningún caso muestra «Riesgo no determinado» en la esquina superior derecha. Casos sin procedimiento activo (como `prueba09`) se presentan honestamente como **`PRIORIDAD BAJA`** en tono verde claro.

---

## 3. COHERENCIA BIDIRECCIONAL CON EL FILTRO O-014

El filtro O-014 mantiene una sincronización estricta 1:1 con las etiquetas mostradas en el dashboard O-005:

- **Alta Prioridad (Crítico)** en O-014 (`HIGH`) $\iff$ **`PRIORIDAD ALTA`** en O-005. Filtra pacientes en *Confirmación de Diagnóstico*, donde el odontólogo debe validar urgentemente hallazgos de IA.
- **Prioridad Media** en O-014 (`MEDIUM`) $\iff$ **`PRIORIDAD MEDIA`** en O-005. Filtra pacientes en *Radiografía Pendiente* y *Pre-evaluado por IA*.
- **Estable / Revisión** en O-014 (`LOW_STABLE`) $\iff$ **`PRIORIDAD BAJA`** en O-005. Filtra pacientes en etapas estables, en espera de toma de placa externa, con planes enviados o sin proceso clínico activo.

---

## 4. AUDITORÍA DE ARCHIVOS MODIFICADOS

### Backend

1. **`backend/clinic_service/app/api/internal_clinics.py`**:
   - Se estandarizó el campo `operational_priority_label` con los valores exactos `"PRIORIDAD ALTA"`, `"PRIORIDAD MEDIA"` y `"PRIORIDAD BAJA"`.
   - Se refactorizó la lógica de filtrado por prioridad en el endpoint `/internal/clinics/{clinic_id}/incoming-cases` para que evalúe estrictamente `operational_priority` (`HIGH`, `MEDIUM`, `LOW_STABLE`), eliminando fallbacks obsoletos al riesgo patológico.
2. **`backend/gateway/app/api/v1/patients.py`**:
   - En la auto-sanación de casos entrantes con radiografía completada (`ANALYZING_XRAY_AI` $\to$ `DIAGNOSIS_CONFIRMATION`), se asigna automáticamente `operational_priority = "HIGH"` y `operational_priority_label = "PRIORIDAD ALTA"`.
3. **`backend/clinic_service/app/test_incoming_cases_api.py`**:
   - Se crearon pruebas unitarias para los filtros `priority=HIGH`, `priority=MEDIUM` y `priority=LOW_STABLE`, validando el esquema y la presencia de `operational_priority_label`.

### Frontend Flutter

1. **`frontend/lib/features/dashboard/presentation/screens/o005_clinic_dashboard_screen.dart`**:
   - En `_buildCaseCard`, se sustituyó la lectura de `riskLabel` por `opPriorityLabel`.
   - Se implementó la resolución dinámica mediante `opPriority` (`HIGH`, `MEDIUM`, `LOW_STABLE`).
   - Se configuraron los colores de fondo y texto para modos claro y oscuro según las directrices de Figma.
   - Se agregó `Expanded` en la columna de identidad del paciente (`full_name`, ID y fecha) para prevenir desbordamientos visuales (*overflows*) frente a nombres largos.
2. **`frontend/lib/features/dashboard/presentation/controllers/dashboard_controller.dart`**:
   - Se actualizó el método `_computeFilteredCases` para que el filtrado por prioridad se base exclusivamente en `c['operational_priority']`, con fallback determinístico por `clinical_stage`.
3. **Suites de Pruebas Automatizadas de Flutter**:
   - `test/hu0050_hu0051_dashboard_test.dart`: Validaciones de prioridades y ausencia de "Riesgo no determinado".
   - `test/features/dashboard/o005_casos_entrantes_functional_test.dart`: 10 tests de función pura y renderizado de tarjetas.
   - `test/features/dashboard/o014_filters_and_synchronization_test.dart`: Pruebas de integración del modal O-014 y sincronización.
   - `test/o005_o016_reproducible_flow_test.dart`: Suite completa de 14 pruebas de integración reproducible.

---

## 5. COMPROBACIÓN EXHAUSTIVA DE PACIENTES QA OBJETIVO

Verificación realizada directamente en el emulador `emulator-5554` contra el backend PostgreSQL QA:

| Paciente QA | Identificador | Etapa Clínica Real | Prioridad Operativa Mostrada | Estado Previo | Resultado Actual |
|---|---|---|---|---|---|
| **`prueba05 prueba5`** | `#F63F806E` | Pre-evaluado por IA | **`PRIORIDAD MEDIA`** (Amarillo suave) | Riesgo no determinado | **CORREGIDO** |
| **`prueba06 prueba6`** | `#2FBCE3EB` | Tratamiento Aceptado | **`PRIORIDAD BAJA`** (Verde suave) | Riesgo no determinado | **CORREGIDO** |
| **`prueba07 prueba7`** | `#4B6DBD26` | Confirmación de Diagnóstico | **`PRIORIDAD ALTA`** (Rojo suave) | Analizando IA / Riesgo | **CORREGIDO** |
| **`prueba08 prueba8`** | `#4D0BA228` | Confirmación de Diagnóstico | **`PRIORIDAD ALTA`** (Rojo suave) | Riesgo no determinado | **CORREGIDO** |
| **`prueba09 prueba9`** | `#9D798327` | Sin proceso clínico activo | **`PRIORIDAD BAJA`** (Verde suave) | Riesgo no determinado | **CORREGIDO** |

---

## 6. RESULTADOS DE PRUEBAS AUTOMATIZADAS

### Pruebas Frontend Flutter (100% Aprobadas)

```text
Ran 4 test suites:
- test/features/dashboard/o005_casos_entrantes_functional_test.dart: 10/10 PASSED
- test/features/dashboard/o014_filters_and_synchronization_test.dart: 6/6 PASSED
- test/hu0050_hu0051_dashboard_test.dart: 3/3 PASSED
- test/o005_o016_reproducible_flow_test.dart: 14/14 PASSED

Total: 33/33 Tests PASSED (0 failures, 0 errors)
```

### Pruebas Backend FastAPI (100% Aprobadas)

```text
test_incoming_cases_endpoint_authorized ... ok
test_incoming_cases_endpoint_unauthorized ... ok
test_incoming_cases_filters_plan_states ... ok
test_incoming_cases_filters_priority_high ... ok
test_incoming_cases_filters_priority_low ... ok
test_incoming_cases_filters_priority_medium ... ok
test_incoming_cases_filters_time_range ... ok

----------------------------------------------------------------------
Ran 7 tests in 0.955s
OK (7/7 PASSED)
```

---

## 7. CATÁLOGO DE EVIDENCIAS FOTOGRÁFICAS EN `emulator-5554`

Todas las evidencias se encuentran archivadas en alta resolución (1280x2856) en `docs/screenshots_prioridades_o005/`:

1. **`01_o005_prioridades_operativas_cards.png`**:  
   Muestra el dashboard O-005 con `prueba05` (`PRIORIDAD MEDIA`), `prueba06` (`PRIORIDAD BAJA`), `prueba07` (`PRIORIDAD ALTA`) y `prueba08` (`PRIORIDAD ALTA`).  
   [Ver Imagen](file:///C:/Project/Proyecto_de_tesis_TP1/docs/screenshots_prioridades_o005/01_o005_prioridades_operativas_cards.png)

2. **`02_o005_todos_los_pacientes_objetivo_p05_a_p09.png`**:  
   Captura simultánea del scroll que incluye a `prueba09 prueba9` (`#9D798327`) con su badge **`PRIORIDAD BAJA`** en verde claro y etapa *Sin proceso clínico activo*, erradicando de forma definitiva la leyenda de "Riesgo no determinado".  
   [Ver Imagen](file:///C:/Project/Proyecto_de_tesis_TP1/docs/screenshots_prioridades_o005/02_o005_todos_los_pacientes_objetivo_p05_a_p09.png)

3. **`03_o005_cabecera_casos_entrantes_y_filtro.png`**:  
   Muestra el encabezado de Casos Entrantes con el icono de sintonización/filtro (`Icons.tune`).  
   [Ver Imagen](file:///C:/Project/Proyecto_de_tesis_TP1/docs/screenshots_prioridades_o005/03_o005_cabecera_casos_entrantes_y_filtro.png)

4. **`04_o014_modal_filtros_prioridades.png`**:  
   Modal interactivo O-014 desplegado con las tres opciones de prioridad operativa: *Alta Prioridad (Crítico)*, *Prioridad Media* y *Estable / Revisión*.  
   [Ver Imagen](file:///C:/Project/Proyecto_de_tesis_TP1/docs/screenshots_prioridades_o005/04_o014_modal_filtros_prioridades.png)

5. **`05_o005_filtro_activo_alta_prioridad.png`**:  
   Dashboard con el banner reactivo `Filtros activos (1)` aplicado para `Alta Prioridad (Crítico)`.  
   [Ver Imagen](file:///C:/Project/Proyecto_de_tesis_TP1/docs/screenshots_prioridades_o005/05_o005_filtro_activo_alta_prioridad.png)

6. **`06_o005_filtrado_alta_prioridad_prueba07.png`**:  
   Lista filtrada en vivo mostrando exclusivamente pacientes en `PRIORIDAD ALTA`, incluyendo a `prueba07 prueba7` (`Confirmación de Diagnóstico`).  
   [Ver Imagen](file:///C:/Project/Proyecto_de_tesis_TP1/docs/screenshots_prioridades_o005/06_o005_filtrado_alta_prioridad_prueba07.png)

---

## 8. CUMPLIMIENTO DEL MANDATO SUPREMO DE SEGURIDAD Y GOBERNANZA

- **Cero Texto Plano:** Ninguna contraseña, hash ni credencial de acceso fue impresa en logs, pruebas, Markdown o commits de Git.
- **Inventario QA Intacto:** Todas las cuentas QA y sus credenciales continúan centralizadas de forma soberana y segura en `C:\Project\DentiScan_Secure\CUENTAS_QA_DENTISCAN.xlsx`.
- **Modificaciones de Cuentas:** Durante el desarrollo y validación de esta tarea **no se crearon, modificaron, desactivaron ni eliminaron cuentas QA**. La totalidad de los datos analizados correspondieron a las cuentas preexistentes en la base de datos de pruebas QA (`dentiscan_test_db:5433`).
- **Integridad de Figma:** Todas las intervenciones de diseño respetaron estrictamente las especificaciones del archivo Figma oficial `TP1-FIGMA` en modo lectura y visualización.
