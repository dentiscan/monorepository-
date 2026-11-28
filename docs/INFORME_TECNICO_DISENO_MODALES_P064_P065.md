# INFORME TÉCNICO: CORRECCIÓN DE DISEÑO DE VENTANAS FLOTANTES P-064 Y P-065 SEGÚN FIGMA

**Proyecto:** DentiScan — Sistema Odontológico con Inteligencia Artificial  
**Referencia de Diseño:** Figma **TP1-FIGMA**, página **EXPORTACIONES**  
- **P-064 (Confirmar tratamiento / Plan aceptado):** Nodos `1984:952` y `1984:1008`  
- **P-065 (Plan actualizado / Nueva versión):** Nodo `1984:980`  
- **Contexto de Flujo:** P-074 / P-075 (Revisión previa) y P-081 (Tarjeta en chat)  
**Fecha:** 7 de noviembre de 2026  
**Estado:** Corrección completada y verificada al 100% (Análisis estático limpio y 16/16 pruebas Flutter aprobadas)

---

## 1. COMPARACIÓN VISUAL: IMPLEMENTACIÓN ANTERIOR VS. FIGMA OFICIAL

| Componente | Implementación Anterior | Rediseño Oficial Figma (Implementado) |
| :--- | :--- | :--- |
| **P-064 — Formato de Pantalla** | `AlertDialog` genérico básico sin tarjetas estilizadas. | **Ventana flotante (`AlertDialog`)** estilizada con bordes redondeados (`20px`), fondo blanco/oscuro y padding proporcional (`18px`). |
| **P-064 — Encabezado** | Texto plano simple «¡Plan Aceptado!». | Encabezado jerárquico oficial: **«Confirmar tratamiento»** (16.5px, bold) + subtítulo **«DENTISCAN AI · SALUD BUCAL»** (10px, uppercase, tracking 0.8). |
| **P-064 — Bloque Principal** | Círculo verde aislado con icono y texto largo en un solo bloque. | **Tarjeta verde claro (`#DCFCE7` / `#064E3B`)** con borde redondeado (`14px`), medalla circular blanca con check verde centrado (`#16A34A`), título **«¡Plan de tratamiento aceptado!»** y texto descriptivo clínico oficial. |
| **P-064 — Resumen de Datos** | Párrafo de texto concatenando versión y total. | **Tarjeta blanca estructurada con 3 apartados** y divisores sutiles: **N.º del plan** (ID real + versión), **Procedimientos** (conteo dinámico) y **Presupuesto** (importe exacto destacado en verde `#15803D`). |
| **P-064 — Botones de Acción** | Un botón azul «Continuar a Pagos (P-026)» y texto «Cerrar». | Dos botones oficiales Figma: **«Continuar al pago»** (botón primario verde `#16A34A`, 44px) y **«Consultar mi plan»** (botón secundario blanco con borde celeste `#BAE6FD` y texto azul `#0284C7`, 42px). |
| **P-065 — Formato de Pantalla** | `AlertDialog` con icono superior aislado y lista vertical. | **Ventana flotante (`AlertDialog`)** compacta con bordes redondeados (`20px`), adaptada a pantallas móviles. |
| **P-065 — Encabezado** | Título «Hay una nueva versión del presupuesto» como título de diálogo. | Encabezado oficial Figma: **«Plan actualizado»** (16.5px, bold) + subtítulo **«DENTISCAN · PACIENTE»** (10px, uppercase, tracking 0.8). |
| **P-065 — Tarjeta de Advertencia** | Círculo amarillo superior aislado flotando fuera del contexto. | **Tarjeta amarilla de advertencia (`#FEF3C7` / `#78350F`)** con borde (`#FDE68A`), medalla blanca con icono de actualización naranja (`#D97706`), título y descripción de pérdida de vigencia. |
| **P-065 — Sección de Comparación** | Fila compacta con badges grises y verdes. | **Rótulo formal «DETALLE»** (10.5px, tracking 1.0) seguido de una **tarjeta blanca con 3 apartados divididos**: 1) `Versión anterior` (tachada), 2) `Versión vigente` (con total S/) y 3) `Estado` (**«Esperando tu aprobación»** en naranja `#EA580C`). |
| **P-065 — Botones de Acción** | Botón verde «Revisar versión», botón gris «Consultar plan» y botón «Volver al chat». | Estructura Figma de **2 botones dinámicos**: Primario naranja **«Revisar versión [N]»** (`#EA580C`) y Secundario naranja sutil **«Consultar plan»** (borde `#FED7AA`). Cierre mediante barrera modal o botón Atrás. |

---

## 2. ARCHIVOS MODIFICADOS Y CREADOS

1. **[`p064_treatment_accepted_modal.dart`](file:///C:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/communications/presentation/p064_treatment_accepted_modal.dart):**
   - Archivo creado e implementado desde cero para encapsular el diseño oficial P-064 de Figma.
   - Contiene la clase `P064TreatmentAcceptedModal` con constructor estático `.show(...)` y propiedades obligatorias: `planId`, `version`, `procedureCount`, `totalAmount`, `onContinueToPayment` y `onViewMyPlan`.
   - Implementa `ConstrainedBox` (`maxWidth: 400`) y `Flexible` en cada apartado para garantizar tolerancia total a resoluciones compactas sin desbordamientos.

2. **[`p065_outdated_plan_modal.dart`](file:///C:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/communications/presentation/p065_outdated_plan_modal.dart):**
   - Rediseñado completamente para adherirse a la pantalla P-065 del Figma.
   - Integra el bloque contenedor amarillo con medalla circular blanca, rótulo en mayúsculas `DETALLE`, tarjeta de 3 filas con divisores y botón primario naranja con versión dinámica.
   - Eliminado el tercer botón redundante «Volver al chat» respetando la regla de 2 botones de Figma.

3. **[`o070_patient_chat_screen.dart`](file:///C:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/communications/presentation/o070_patient_chat_screen.dart):**
   - Importación de `p064_treatment_accepted_modal.dart`.
   - Actualización de `_showPlanAcceptedConfirmationModal` para invocar el nuevo modal P-064 con el identificador real de plan (`planId`), conteo dinámico de procedimientos y monto real en Soles (`PEN`).
   - Mantenimiento estricto de la distinción entre **Estado A (Revisión previa)** y **Estado B (Confirmación exitosa P-064)** tras la respuesta 200 OK del servidor.
   - Integración defensiva de GoRouter en `onContinueToPayment` (`/patient/dashboard?tab=3`) y apertura en solo lectura mediante `onViewMyPlan`.

4. **[`budget_repository.dart`](file:///C:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/patients/data/budget_repository.dart):**
   - Ajuste en el simulador en memoria para pruebas de Flutter: al emitirse una versión V(N+1) en una serie existente, marca las versiones anteriores como `isCurrent: false` y `status: 'SUPERSEDED'`, asegurando que cualquier intento posterior de aprobación lance el error simulado `409 Conflict (BUDGET_SUPERSEDED)`.

5. **[`p064_p065_modal_responsive_test.dart`](file:///C:/Project/Proyecto_de_tesis_TP1/frontend/test/p064_p065_modal_responsive_test.dart):**
   - Suite completa de 9 pruebas de responsividad y renderizado sin desbordamiento across resoluciones (360x640, 390x844, 412x915, 600x1024 y accesibilidad con `TextScaler.linear(1.3)`).

6. **[`p065_budget_versioning_and_chat_flow_test.dart`](file:///C:/Project/Proyecto_de_tesis_TP1/frontend/test/p065_budget_versioning_and_chat_flow_test.dart):**
   - Actualización de aserciones para verificar la cabecera P-065, rótulo DETALLE, botones P-064 y transición de confirmación.

7. **[`p081_patient_budget_card_flow_test.dart`](file:///C:/Project/Proyecto_de_tesis_TP1/frontend/test/p081_patient_budget_card_flow_test.dart):**
   - Actualización de la prueba de aceptación para validar los textos y claves oficiales de P-064.

8. **[`capture_p065_versioning_screenshots_test.dart`](file:///C:/Project/Proyecto_de_tesis_TP1/frontend/test/capture_p065_versioning_screenshots_test.dart):**
   - Extensión para capturar tanto la revisión previa (`217_p074_pre_acceptance_review_modal.png`) como la confirmación exitosa P-064 (`216_p064_treatment_accepted_modal.png`) y el nuevo P-065 (`214_p065_outdated_plan_modal.png`).

---

## 3. CAMBIOS EN EL MODAL DE REVISIÓN PREVIA (ESTADO A — P-074 / P-075)

El paciente no puede ser llevado directamente a una confirmación sin haber otorgado su consentimiento explícito e informado:

1. **Jerarquía visual:**
   - Título: **«Revisión del Plan Vigente»** acompañado del icono clínico verde en medalla suave (`#DCFCE7`).
   - Subtítulo: **«Plan Odontológico · Versión [N]»** en azul (`#0284C7`).
2. **Desglose de procedimientos activos:**
   - Lista detallada con el nombre del procedimiento, el número de pieza FDI (si aplica) y el costo individual en Soles (`PEN`).
3. **Costo total consolidado:**
   - Fila de total con tipografía ultra-pesada (`w900`) en verde clínico (`#15803D`).
4. **Nota de consentimiento:**
   - Cuadro informativo recordando que la aceptación formal no realiza cobros automáticos sin previa confirmación en la pasarela de pagos.
5. **Botones de decisión:**
   - `Cancelar` (cierra sin modificar estado).
   - `Confirmar Aceptación` (dispara la petición HTTP al backend).

---

## 4. NUEVO DISEÑO P-064 DE ACEPTACIÓN EXITOSA (ESTADO B)

Una vez que el backend responde `200 OK` (actualizando `status: APPROVED` y guardando `approved_at`), el diálogo anterior se sustituye automáticamente por el nuevo modal **P-064**:

1. **Encabezado Figma:**
   - **«Confirmar tratamiento»**
   - **«DENTISCAN AI · SALUD BUCAL»**
2. **Tarjeta principal verde:**
   - Contenedor con borde `#BBF7D0` y fondo `#DCFCE7`.
   - Medalla circular blanca con sombra y check verde centrado (`#16A34A`).
   - Texto principal: **«¡Plan de tratamiento aceptado!»**.
   - Texto descriptivo: **«Tu odontólogo recibió la confirmación. Puedes consultar los procedimientos y continuar con el pago.»**.
3. **Tarjeta de información (3 apartados con divisores):**
   - **N.º del plan:** Código real recuperado del backend (ej: `Plan v1 · #TX-01` o `Plan v2 · #MOCK-BUD`).
   - **Procedimientos:** Número real de procedimientos incluidos (ej: `2 tratamientos`).
   - **Presupuesto:** Monto total real en Soles (ej: `S/ 120.00`) destacado en verde.
4. **Botón Principal:**
   - **«Continuar al pago»** (`#16A34A`, texto blanco, esquinas redondeadas).
5. **Botón Secundario:**
   - **«Consultar mi plan»** (fondo blanco, borde celeste `#BAE6FD`, texto azul `#0284C7`).

---

## 5. NUEVO DISEÑO P-065 DE VERSIÓN OBSOLETA

Cuando el paciente pulsa sobre una tarjeta sustituida en el chat o cuando el backend responde `409 Conflict (BUDGET_SUPERSEDED)`:

1. **Encabezado:**
   - **«Plan actualizado»**
   - **«DENTISCAN · PACIENTE»**
2. **Tarjeta amarilla de advertencia:**
   - Contenedor con borde `#FDE68A` y fondo `#FEF3C7`.
   - Medalla blanca con icono de reloj/actualización (`#D97706`).
   - Título: **«Hay una nueva versión del presupuesto»**.
   - Subtítulo: **«La propuesta anterior queda sin vigencia y debe revisarse de nuevo.»**.
3. **Rótulo DETALLE:**
   - Texto en mayúsculas `DETALLE`, negrita y espaciado de tracking `1.0`.
4. **Tarjeta de 3 apartados:**
   - **Versión anterior:** Muestra `V[N] · No aceptable` con texto tachado.
   - **Versión vigente:** Muestra `V[M] · S/ [TOTAL]`.
   - **Estado:** Muestra **«Esperando tu aprobación»** en color naranja `#EA580C`.
5. **Botones de acción:**
   - Primario naranja: **«Revisar versión [M]»** (`Key('p065_review_current_version_btn')`).
   - Secundario sutil: **«Consultar plan»** (`Key('p065_view_historical_plan_btn')`).

---

## 6. CONSERVACIÓN DEL FORMATO MODAL (NO SCAFFOLD)

- Ambos componentes se implementaron utilizando **`AlertDialog` flotante** (`Dialog`), conservando la vista del chat subyacente oscurecida por la barrera semitransparente.
- **Sin reemplazo por Scaffold:** No se modificaron las rutas maestras de navegación ni se convirtieron los modales en pantallas completas.
- **Cierre nativo:** Se mantiene la capacidad de cerrar la ventana flotante tocando la barrera exterior o mediante el botón Atrás de Android sin perder el scroll del chat.

---

## 7. NAVEGACIÓN Y ACCIÓN DE CADA BOTÓN

| Modal | Botón | Clave de Widget (`Key`) | Destino / Acción |
| :--- | :--- | :--- | :--- |
| **Revisión Previa** | `Cancelar` | `p081_cancel_review_btn` | Cierra el diálogo sin invocar al backend. |
| **Revisión Previa** | `Confirmar Aceptación` | `p081_confirm_acceptance_btn` | Envía `PATCH /api/v1/budgets/{id}/status` con `APPROVED`. |
| **P-064** | `Continuar al pago` | `p064_continue_to_payment_btn` | Cierra el modal y navega a `/patient/dashboard?tab=3` (Módulo de Pagos). |
| **P-064** | `Consultar mi plan` | `p064_view_my_plan_btn` | Cierra el modal y despliega la consulta en solo lectura del plan aceptado. |
| **P-065** | `Revisar versión [N]` | `p065_review_current_version_btn` | Cierra P-065 y despliega la revisión de la versión vigente más reciente. |
| **P-065** | `Consultar plan` | `p065_view_historical_plan_btn` | Cierra P-065 y abre el modal de consulta histórica en modo solo lectura. |

---

## 8. VALIDACIONES FUNCIONALES PRESERVADAS

1. **Consentimiento explícito:** No se muestra la confirmación de éxito antes de que el servidor retorne `200 OK`.
2. **Rechazo HTTP 409 Conflict:** Si un paciente intenta aceptar un presupuesto que ya fue sustituido por el odontólogo, el backend bloquea la transacción y el cliente despliega de inmediato P-065.
3. **Cero texto plano y seguridad de credenciales:** Ninguna credencial ni token fue expuesto en logs, código o scripts.
4. **Prevención de cobros LIVE:** Ningún modal genera cobros automáticos a tarjetas de crédito o pasarelas reales.
5. **Datos reales dinámicos:** Los identificadores, recuentos de tratamientos e importes monetarios proceden 100% de la carga del presupuesto.

---

## 9. RESULTADOS DE PRUEBAS AUTOMATIZADAS FLUTTER

### A. Pruebas de Responsividad (`p064_p065_modal_responsive_test.dart`)
- **Resolución 360x640 (Android Compacto):** P-064 y P-065 aprobados sin RenderFlex overflow.
- **Resolución 390x844 (Dispositivo Estándar):** P-064 y P-065 aprobados sin RenderFlex overflow.
- **Resolución 412x915 (Pixel / Pantalla Grande):** P-064 y P-065 aprobados sin RenderFlex overflow.
- **Resolución 600x1024 (Tableta):** P-064 y P-065 aprobados sin RenderFlex overflow.
- **Accesibilidad (`TextScaler` 1.3x):** Aprobado sin desbordamientos de texto.
- **Total:** 9 / 9 pruebas aprobadas.

### B. Pruebas de Flujo y Versionado (`p065_budget_versioning_and_chat_flow_test.dart`)
- **1. Vista Odontólogo (O-013 / O-150):** Aprobada.
- **2. Tarjeta V1 sustituida abre Modal P-065:** Aprobada.
- **3. Paciente acepta V2 y confirma formalmente (P-074 -> P-064):** Aprobada.
- **4. Rechazo 409 Conflict abre P-065 automáticamente:** Aprobada.
- **Total:** 4 / 4 pruebas aprobadas.

### C. Pruebas de Tarjeta en Chat (`p081_patient_budget_card_flow_test.dart`)
- **1. Renderizado de tarjeta de presupuesto en paciente:** Aprobada.
- **2. Flujo completo de aceptación con confirmación oficial P-064:** Aprobada.
- **3. Vista de odontólogo preservada:** Aprobada.
- **Total:** 3 / 3 pruebas aprobadas.

### D. Análisis Estático (`flutter analyze`)
- Código analizado: `lib/features/communications/`, `lib/features/patients/data/budget_repository.dart` y los archivos de test asociados.
- **Resultado:** `No issues found!` (0 errores, 0 advertencias, 0 sugerencias).

---

## 10. EVIDENCIAS VISUALES GENERADAS

Las capturas generadas mediante el arnés de pruebas de widgets con tipografías reales del sistema se encuentran archivadas en el directorio de artefactos:

````carousel
![P-065 Modal Actualizado](/C:/Users/bruce/.gemini/antigravity/brain/f7cb0eed-4b2a-4d4d-8929-2896fe19aa6d/214_p065_outdated_plan_modal.png)
<!-- slide -->
![P-064 Modal Plan Aceptado](/C:/Users/bruce/.gemini/antigravity/brain/f7cb0eed-4b2a-4d4d-8929-2896fe19aa6d/216_p064_treatment_accepted_modal.png)
<!-- slide -->
![P-074 Revisión Previa del Plan](/C:/Users/bruce/.gemini/antigravity/brain/f7cb0eed-4b2a-4d4d-8929-2896fe19aa6d/217_p074_pre_acceptance_review_modal.png)
<!-- slide -->
![P-065 Consulta Histórica](/C:/Users/bruce/.gemini/antigravity/brain/f7cb0eed-4b2a-4d4d-8929-2896fe19aa6d/215_p065_historical_plan_readonly_modal.png)
<!-- slide -->
![P-081 Tarjeta Sustituida en Chat](/C:/Users/bruce/.gemini/antigravity/brain/f7cb0eed-4b2a-4d4d-8929-2896fe19aa6d/213_p081_patient_chat_superseded_card.png)
<!-- slide -->
![O-013 Botones de Odontólogo](/C:/Users/bruce/.gemini/antigravity/brain/f7cb0eed-4b2a-4d4d-8929-2896fe19aa6d/212_o013_dentist_chat_buttons.png)
````

*Nota de rigor técnico: Las capturas anteriores fueron generadas a través del entorno automatizado de Flutter Widget Testing con fuentes nativas Roboto y MaterialIcons renderizadas en RepaintBoundary.*

---

## 11. ERRORES RESTANTES

- **Ninguno.** Todos los criterios de aceptación especificados en el prompt se encuentran cubiertos, el análisis estático es completamente limpio (`0 issues found`) y la totalidad de las 16 pruebas automatizadas pasan de forma consistente.
