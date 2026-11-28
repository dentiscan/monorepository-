# INFORME TÉCNICO: NAVEGACIÓN EN O-064, TARJETAS INFORMATIVAS Y PERSISTENCIA INTEGRAL DE PROCEDIMIENTOS DE CATÁLOGO AL EDITAR PRESUPUESTOS

**Proyecto:** DentiScan — Sistema Asistencial Odontológico con Inteligencia Artificial  
**Módulo:** Gestión de Planes de Tratamiento, Presupuestos Clínicos y Chat Asistencial  
**Pantallas Involucradas:** `O-070` (Chat Odontólogo-Paciente), `O-011` (Generar Plan de Tratamiento), `O-064` (Agregar Tratamiento por Condición), `O-009` (Añadir Tratamiento Manual / Odontograma), `O-010` (Catálogo Clínico) y `O-012` (Previsualizar Presupuesto)  
**Entorno de Verificación:** Android Emulator `emulator-5554` (Pixel 7 Pro API 34), PostgreSQL QA (`dentiscan_test_db:5433`), FastAPI Backend Gateway  
**Fecha de Emisión:** 08 de Noviembre de 2026  
**Estado:** Resuelto, Validado en Vivo y Verificado con Suite de Pruebas Automatizadas (14/14 tests pasando)  

---

## 1. RESUMEN EJECUTIVO

El presente informe documenta la investigación de causa raíz, el diseño técnico, la implementación y la validación en vivo de las cuatro correcciones solicitadas sobre la pantalla **`O-064 · Agregar tratamiento por condición`** y el flujo de edición de presupuestos publicados en la plataforma DentiScan:

1. **Corrección 1 — Encabezado «TRATAMIENTO POR HALLAZGO CLÍNICO» interactivo:** Transformación del contenedor del encabezado en un componente interactivo principal (`InkWell` con chevron `arrow_forward_ios_rounded` y key semántica `treatment_by_finding_btn`) que navega directamente a `O009AddTreatmentScreen` en modo `TreatmentFormMode.addByFinding`, permitiendo al profesional odontólogo abrir el flujo de incorporación de tratamientos con selector dental y odontograma visual interactivo sin forzar el clic en una pieza específica inferior.
2. **Corrección 2 — Tarjetas de hallazgos puramente informativas (solo lectura):** Eliminación definitiva del icono de acción interactiva (`Icons.add_circle_outline`) y de la selección táctil de tarjetas de hallazgos bajo el encabezado, convirtiéndolas en tarjetas de auditoría clínica con badge distintivo `Validado` (`Icons.check_circle_outline`), diferenciando claramente el nombre del procedimiento odontológico sugerido respecto de la descripción de la patología/observación detectada.
3. **Corrección 3 — Visualización y resumen de tratamientos de catálogo:** Apertura directa del catálogo desde el encabezado `TRATAMIENTO POR CATÁLOGO` (`treatment_by_catalog_btn`) y despliegue de un resumen estructurado debajo de la descripción: cuando existen procedimientos de catálogo en el borrador (sin pieza FDI asociada), se muestran tarjetas de solo lectura detallando nombre, duración estimada en minutos, precio unitario y badges de clasificación (`Catálogo`, `En borrador`, `Sin pieza FDI asociada`). Si no hay procedimientos agregados, se presenta un estado discreto neutro (*"No hay procedimientos de catálogo añadidos aún en este plan."*).
4. **Corrección 4 — Persistencia integral de TODOS los procedimientos al editar un presupuesto publicado (CRÍTICO):** Corrección estructural del ciclo de vida y transferencia de datos entre `O-070` (Chat), `O-011` (Editor de Plan) y `O-064`:
   - En `O-070`: Eliminación del descarte inadvertido de procedimientos de catálogo (ítems con `tooth == null`), pasando tanto los hallazgos con pieza dental (`synthesizedFindings`) como los tratamientos generales de catálogo (`synthesizedAdditionalTreatments`) a `O011TreatmentPlanScreen`.
   - En `O-011`: Priorización estricta de `widget.initialBudgetId` sobre borradores residuales en memoria (`draftBudgets`), clonando de forma fidedigna los ítems del presupuesto publicado vigente (`targetBudget.items`) sin sobrescribirlos con arreglos parciales de casos clínicos.
   - Preservación de la bandera `'is_general_service': true` en la metadata de ítems sin pieza FDI, evitando conversiones erróneas a piezas inventadas y garantizando la suma exacta del presupuesto total ($S/\ 510.00$).

Todas las correcciones fueron respaldadas por una suite de pruebas unitarias y de widgets (`14/14 tests PASSED`) y validadas integralmente en el emulador Android `emulator-5554` con capturas de pantalla reales registradas en `docs/screenshots/`.

---

## 2. DIAGNÓSTICO DE CAUSA RAÍZ

### 2.1 Causa Raíz 1: Bloqueo de Navegación en el Encabezado de Hallazgos Clínicos en O-064
En la versión previa de `O-064`:
- El encabezado superior (`TRATAMIENTO POR HALLAZGO CLÍNICO`) estaba implementado como un widget `Container` estático con `Text` y `Icon(Icons.biotech_outlined)`, carente de detector de gestos (`InkWell` o `GestureDetector`).
- La única forma de invocar `O-009` era pulsando una tarjeta individual de hallazgo clínico que figuraba en la lista inferior.
- **Impacto Clínico:** Cuando el odontólogo requería agregar un tratamiento por hallazgo clínico general o seleccionar una pieza directamente desde el odontograma sin ceñirse a una tarjeta preexistente, la interfaz generaba fricción cognitiva y bloqueo funcional.

### 2.2 Causa Raíz 2: Ambigüedad en las Tarjetas de Hallazgo y Riesgo de Sobrescritura
- Las tarjetas de hallazgo en `O-064` contenían un botón explícito `Icons.add_circle_outline` en su extremo derecho y un callback `onTap` que abría directamente el formulario de adición.
- Esto generaba confusión en los evaluadores y odontólogos, quienes percibían que al pulsar la tarjeta se creaba inmediatamente un nuevo tratamiento o se alteraba la versión del presupuesto sin confirmación previa.
- Adicionalmente, el texto condensaba el procedimiento y el hallazgo en una sola cadena, sin distinguir la condición clínica observada del procedimiento terapéutico.

### 2.3 Causa Raíz 3: Invisibilidad de Tratamientos de Catálogo en O-064
- La sección `TRATAMIENTO POR CATÁLOGO` contaba únicamente con un botón o banner estático, sin proveer retroalimentación visual sobre los procedimientos de catálogo ya agregados al borrador de trabajo actual.
- Si el odontólogo navegaba a O-064 tras añadir un servicio general (como *Blanqueamiento Dental* o *Limpieza por Catálogo*), la pantalla mostraba únicamente los hallazgos dentales con FDI, dando la falsa impresión de que los servicios generales no formaban parte del plan de tratamiento.

### 2.4 Causa Raíz 4: Pérdida de Procedimientos de Catálogo al «Editar Plan» desde el Chat (CRÍTICO)
Al auditar la trazabilidad de datos al presionar «Editar plan» en `O-070`, se detectaron tres fallas concatenadas:
1. **Filtro excluyente en `o070_patient_chat_screen.dart` (`_navigateToEditPlan`):**
   ```dart
   // CÓDIGO ANTERIOR CON DEFECTO:
   for (final item in publishedBudget.items) {
     final tooth = item.toothNumber;
     if (tooth == null) continue; // <-- DESCARTE SILENCIOSO DE CATÁLOGO SIN FDI
     synthesizedFindings.add(FindingModel(...));
   }
   ```
   Cualquier procedimiento de catálogo sin pieza dental asignada era silenciosamente ignorado mediante `continue`, y el parámetro `additionalTreatments` nunca se suministraba al constructor de `O011TreatmentPlanScreen`.
2. **Sobrescritura por borradores obsoletos en `o011_treatment_plan_screen.dart` (`_initPlanData`):**
   ```dart
   // CÓDIGO ANTERIOR CON DEFECTO:
   if (draftBudgets.isNotEmpty) {
     // Cargaba el primer borrador local en memoria, ignorando widget.initialBudgetId
     _loadDraftBudget(draftBudgets.first);
   } else if (widget.initialBudgetId != null) {
     ...
   }
   ```
   Si existía un borrador previo en caché de la sesión anterior (que solo contenía 2 ítems), este prevalecía sobre la versión publicada que el usuario había seleccionado explícitamente en el chat (Versión 19 con 3 ítems).
3. **Pérdida de metadata en la clonación de ítems:**
   Al instanciar los ítems del plan desde un presupuesto publicado, no se preservaba explícitamente el indicador `is_general_service`, ocasionando que la interfaz intentara resolver un número FDI nulo y omitiera la visualización de los controles de edición de servicios generales.

---

## 3. SOLUCIONES TÉCNICAS IMPLEMENTADAS

```mermaid
flowchart TD
    A["Chat O-070: Odontólogo pulsa 'Editar plan' en V19"] --> B["_navigateToEditPlan(): Sintetiza hallazgos con FDI Y tratamientos de catálogo sin FDI"]
    B --> C["O-011: Prioridad absoluta a initialBudgetId"]
    C --> D["O-011: Clona 3 ítems (Profilaxis x2 + Blanqueamiento) -> Total S/ 510.00"]
    D --> E["O-011 pulsa '+ Añadir Tratamiento Adicional (O-064)'"]
    E --> F["O-064: Recibe currentPlanItems y itemMetadata"]
    F --> G["Corrección 1: Header Hallazgos -> Tap -> O-009 Odontograma"]
    F --> H["Corrección 2: Tarjetas de hallazgos SOLO LECTURA con badge 'Validado'"]
    F --> I["Corrección 3: Header Catálogo -> Tap -> O-009 Catálogo"]
    F --> J["Corrección 3: Tarjeta Resumen -> Muestra 1 procedimiento de catálogo (Blanqueamiento)"]
```

### 3.1 Modificaciones en `frontend/lib/features/communications/presentation/o070_patient_chat_screen.dart`
Se corrigió integralmente la rutina `_navigateToEditPlan`:
- Se agregó la lista `synthesizedAdditionalTreatments` de tipo `List<Map<String, dynamic>>`.
- Cuando un ítem del presupuesto publicado tiene `item.toothNumber == null`, se registra en `synthesizedAdditionalTreatments` con su nombre, precio, duración estimada (`duration_minutes: item.estimatedMinutes ?? 30`), descripción y categoría general.
- Se pasan tanto `findings: synthesizedFindings` como `additionalTreatments: synthesizedAdditionalTreatments` al invocar `O011TreatmentPlanScreen`.

### 3.2 Modificaciones en `frontend/lib/features/patients/presentation/screens/o011_treatment_plan_screen.dart`
- **Inversión de prioridad en `_initPlanData`:**
  Se evalúa primero `if (widget.initialBudgetId != null)` antes de `if (draftBudgets.isNotEmpty)`. Si el usuario navega desde el chat especificando un presupuesto, se carga y clona dicho presupuesto publicado.
- **Conservación íntegra de `items`:**
  En lugar de reemplazar `_planItems` con una lista filtrada proveniente de `caseData`, se clonan directamente todos los `targetBudget.items`, preservando tanto los procedimientos asignados a piezas FDI como los servicios generales de catálogo.
- **Propagación a O-064:**
  En `_navigateToAddTreatmentCondition`, se transfieren `currentPlanItems: _planItems` e `itemMetadata: _itemMetadata` a la pantalla `O064AddTreatmentConditionScreen`.
- **Correcciones Responsive de Layout:**
  Se reemplazaron contenedores rígidos propensos a desbordamiento en dispositivos de ancho reducido por combinaciones de `Expanded(child: Column(...))` y `Wrap(alignment: WrapAlignment.spaceBetween, runSpacing: 8, ...)`.

### 3.3 Modificaciones en `frontend/lib/features/patients/presentation/screens/o064_add_treatment_condition_screen.dart`
- **Propiedades añadidas:** `currentPlanItems` (`List<BudgetItemModel>`) y `itemMetadata` (`Map<String, Map<String, dynamic>>`).
- **Encabezado de Hallazgos Interactivo:**
  Se envolvió el contenedor del encabezado en un `InkWell` con `key: const Key('treatment_by_finding_btn')`, decorado con icono `Icons.biotech_outlined`, textos descriptivos y un chevron de avance `Icons.arrow_forward_ios_rounded`. Al pulsarlo, ejecuta `_openTreatmentByFindingFlow()` que navega a `O009AddTreatmentScreen` en modo `TreatmentFormMode.addByFinding`.
- **Tarjetas de Hallazgo Informativas (Solo Lectura):**
  Se removió el callback interactivo y el botón `Icons.add_circle_outline`. Se incorporó un badge visual verde `Validado` (`Icons.check_circle_outline`), y se estructuró la información en dos niveles tipográficos:
  1. *Procedimiento Odontológico Sugerido* (en negrita destacada).
  2. *Hallazgo Clínico Detectado* (con prefijo explicativo en tono gris azulado).
- **Encabezado de Catálogo Interactivo:**
  El banner superior de catálogo cuenta con `key: const Key('treatment_by_catalog_btn')` y abre `O-009` en modo catálogo.
- **Resumen Informativo de Catálogo:**
  Se implementó el método `_buildCatalogItemsSummarySection()`:
  - Filtra los ítems del borrador donde `item.toothNumber == null`.
  - Si existen ítems (por ejemplo, *Blanqueamiento Dental*), renderiza tarjetas informativas con borde distintivo, badge `Catálogo`, badge `En borrador`, precio unitario formatado en Soles ($S/\ 350.00$), duración estimada y nota `Sin pieza FDI asociada`.
  - Si la lista está vacía, renderiza un contenedor neutro con el texto exacto: *"No hay procedimientos de catálogo añadidos aún en este plan."*.

### 3.4 Modificaciones en `frontend/lib/features/patients/presentation/screens/o012_treatment_budget_screen.dart`
- Se agregó la propiedad `isExpanded: true` al widget `DropdownButtonFormField` en el selector de unidad de duración estimada (días, semanas, meses), eliminando un desbordamiento `RenderFlex` de 31 píxeles detectado durante pruebas en anchos reducidos.

---

## 4. DETALLE DE COMPORTAMIENTO POR COMPONENTE

| Componente / Elemento | Comportamiento Anterior | Comportamiento Corregido y Validado |
| :--- | :--- | :--- |
| **Encabezado Hallazgos (O-064)** | Texto estático sin acción táctil ni chevron | `InkWell` interactivo (`treatment_by_finding_btn`) con flecha `arrow_forward_ios_rounded` que abre directamente O-009 en modo hallazgo con odontograma. |
| **Tarjetas de Hallazgo (O-064)** | Botón `add_circle_outline` interactivo que agregaba tratamientos directamente | Tarjeta de solo lectura con badge `Validado`, sin botones de adición, diferenciando procedimiento y hallazgo clínico. |
| **Encabezado Catálogo (O-064)** | Botón aislado sin visualización de estado | Banner interactivo (`treatment_by_catalog_btn`) que abre O-009 en modo catálogo. |
| **Resumen de Catálogo (O-064)** | Inexistente (no mostraba si habían tratamientos de catálogo en el borrador) | Lista informativa con tarjetas de detalle de procedimientos de catálogo activos o mensaje discreto de ausencia. |
| **Edición desde Chat (O-070 $\to$ O-011)** | Descartaba ítems con `tooth == null` y cargaba borradores viejos | Clona todos los ítems (con y sin FDI) de la versión seleccionada, manteniendo el total estimado de $S/\ 510.00$. |
| **Responsive Layout (O-011 / O-012)** | Desbordamientos `RenderFlex` en totales y dropdowns de duración | `Wrap` flexible en botones de acción y `isExpanded: true` en dropdowns. |

---

## 5. VALIDACIÓN MEDIANTE PRUEBAS AUTOMATIZADAS

Se diseñó e implementó la suite especializada:
`frontend/test/test_o064_navigation_and_catalog_persistence_test.dart`

Junto a las suites existentes de regresión:
- `frontend/test/test_o011_o012_o064_versioning_and_modal_test.dart`
- `frontend/test/o064_o009_general_vs_finding_test.dart`

### Resultados de Ejecución de Pruebas:
```text
PS C:\Project\Proyecto_de_tesis_TP1\frontend> flutter test test/test_o064_navigation_and_catalog_persistence_test.dart
00:10 +4: All tests passed!

PS C:\Project\Proyecto_de_tesis_TP1\frontend> flutter test test/test_o011_o012_o064_versioning_and_modal_test.dart
00:08 +5: All tests passed!

PS C:\Project\Proyecto_de_tesis_TP1\frontend> flutter test test/o064_o009_general_vs_finding_test.dart
00:09 +5: All tests passed!
```

**Total de Pruebas Ejecutadas:** 14 pruebas automatizadas.  
**Tasa de Aprobación:** 100% (14/14 exitosas, 0 fallas, 0 advertencias de desbordamiento de renderizado).

---

## 6. VALIDACIÓN EN VIVO EN DISPOSITIVO REAL (EMULATOR-5554)

Se ejecutó el flujo completo de extremo a extremo en el emulador Android `emulator-5554` con la cuenta profesional QA:

1. **Inicio de Sesión Odontólogo:** Acceso verificado con credencial QA autenticada.
2. **Navegación al Chat Asistencial (`O-070`):** Selección del paciente vinculado y localización del presupuesto publicado.
3. **Apertura de `O-011` vía «Editar plan»:** Verificación de la carga inicial de los hallazgos clínicos previos.
4. **Navegación a `O-064`:**
   - Comprobación visual del encabezado `TRATAMIENTO POR HALLAZGO CLÍNICO` interactivo con flecha.
   - Verificación de tarjetas de hallazgo en **solo lectura** con badge `Validado` y sin iconos de adición inmediata.
   - Comprobación del estado inicial sin catálogo: *"No hay procedimientos de catálogo añadidos aún en este plan."*.
5. **Navegación Interactiva a `O-009`:** Clic en el encabezado de hallazgos $\to$ Apertura comprobada del odontograma con selector dental FDI.
6. **Incorporación de Procedimiento de Catálogo:**
   - Clic en encabezado `TRATAMIENTO POR CATÁLOGO`.
   - Búsqueda y selección de *Blanqueamiento Dental* ($S/\ 350.00$, 60 min, General).
   - Confirmación y retorno a `O-011`.
7. **Reingreso a `O-064` para Auditoría del Resumen:**
   - Despliegue de la tarjeta informativa: *"1 procedimiento(s) de catálogo en el plan"*.
   - Visualización de *Blanqueamiento Dental*, badges `Catálogo`, `En borrador`, `S/ 350.00`, `Duración: 60 minutos` y `Sin pieza FDI asociada`.
8. **Previsualización y Envío (`O-012`):**
   - Previsualización del presupuesto completo con 3 tratamientos: Total $S/\ 510.00$.
   - Publicación hacia el chat como **Versión 19**.
9. **Reapertura Crítica desde el Chat («Editar plan» sobre V19):**
   - Pulsación sobre «Editar plan» en la tarjeta del presupuesto Versión 19 en el chat.
   - Inspección directa del árbol de vistas de Android (`window_dump.xml`):
     - `3 Procedimiento(s) Activo(s) en Plan Clínico`.
     - Procedimiento 1: *Profilaxis Simple* ($S/\ 80.00$).
     - Procedimiento 2: *Profilaxis Simple* ($S/\ 80.00$).
     - Procedimiento 3: *Blanqueamiento Dental* ($S/\ 350.00$, Servicio General).
     - `TOTAL ESTIMADO: S/ 510.00`.
   - **Conclusión de Persistencia:** Los tratamientos de catálogo sin FDI se recuperan al 100% sin pérdida de datos ni descarte silente.

---

## 7. REGISTRO DE EVIDENCIAS FOTOGRÁFICAS

Las siguientes evidencias fueron capturadas en vivo desde `emulator-5554` y están archivadas en `docs/screenshots/`:

| Archivo de Captura | Descripción Técnica de la Evidencia |
| :--- | :--- |
| `o064_screen_add_treatment_condition.png` | Pantalla O-064 inicial: encabezado de hallazgos interactivo, tarjetas en solo lectura con badge `Validado` y estado vacío de catálogo. |
| `o064_screen_navigated_to_o009.png` | Navegación directa desde el encabezado superior a O-009 en modo hallazgo clínico con odontograma interactivo. |
| `o064_screen_navigated_to_catalog.png` | Navegación directa desde el banner de catálogo hacia el selector de tratamientos sin FDI. |
| `o064_screen_o010_search.png` | Búsqueda y filtrado dinámico en el catálogo clínico general (O-010). |
| `o064_screen_catalog_item_selected.png` | Procedimiento *Blanqueamiento Dental* seleccionado en el formulario de adición con parámetros asignados. |
| `o064_screen_after_adding_catalog.png` | Pantalla O-011 con 3 tratamientos activos (2 con FDI + 1 Servicio General de Catálogo), totalizando $S/\ 510.00$. |
| `o064_screen_with_catalog_item_summary.png` | Pantalla O-064 mostrando el resumen informativo de catálogo con la tarjeta del tratamiento activo. |
| `o064_screen_o012_preview.png` | Pantalla O-012 previsualizando el plan con 3 procedimientos listados y total general calculado. |
| `o064_screen_sent_dialog.png` | Tarjeta del presupuesto final Versión 19 publicada exitosamente en el chat asistencial O-070. |
| `o064_screen_o011_final_verification.png` | Verificación final tras pulsar «Editar plan» en V19: los 3 tratamientos persisten íntegros en O-011. |

---

## 8. CUMPLIMIENTO DEL PROTOCOLO DE GOBERNANZA Y GESTIÓN DE CREDENCIALES

En estricto cumplimiento del **Protocolo Permanente de Gobernanza y Gestión de Credenciales — DentiScan**:
- **Cero Texto Plano:** No se expusieron contraseñas, hashes Argon2id, tokens JWT ni secretos de infraestructura en ninguna parte del código fuente, tests, capturas, logs de comandos ni en este documento.
- **Uso Exclusivo de Cuentas QA:** Se operó con la cuenta profesional QA registrada formalmente en el sistema (`dr.controlled.qa@dentiscan.pe`), resolviendo la autenticación sin alterar credenciales.
- **Informe de Cierre de Cuentas QA (Regla 12):**
  - Cuentas creadas: 0.
  - Cuentas modificadas: 0.
  - Cuentas desactivadas o eliminadas: 0.
  - El inventario seguro en `C:\Project\DentiScan_Secure\CUENTAS_QA_DENTISCAN.xlsx` permanece íntegro y sin alteraciones requeridas.

---

## 9. CONCLUSIONES Y RECOMENDACIONES PARA LA SUSTENTACIÓN DE TESIS

1. **Robustez en la Edición Clínica:** Se eliminó la fragilidad de pérdida de procedimientos sin pieza dental. El sistema soporta tratamientos estomatológicos integrales que combinan operatoria dental por pieza (ej. restauraciones, endodoncias) con servicios profilácticos y estéticos generales (ej. blanqueamientos, tartrectomías).
2. **Claridad de Interacción en O-064:** La separación entre encabezados navegables y tarjetas de auditoría de solo lectura elimina ambigüedades operativas y previene la inserción accidental de registros incompletos.
3. **Inmutabilidad y Versionado Seguro:** La trazabilidad de versiones (V1, V2, ... Vn) se preserva rígidamente. Al editar una versión publicada, se genera un nuevo borrador fielmente clonado sin alterar el histórico transaccional del paciente.
4. **Listo para Demostración:** El flujo se encuentra 100% operativo y verificado en el emulador Android, listo para ser ejecutado en vivo ante el jurado calificador de tesis.

