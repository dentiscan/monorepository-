# INFORME TÉCNICO DE CORRECCIÓN: MODELO 3D EVOLUTIVO (P-020)
## Carrusel con Profundidad Tridimensional, Avance Temporal Real, Vista Clínica Conjunta Multi-Plan y Fidelidad Estricta a Figma

**Proyecto:** DentiScan — Tesis TP1  
**Fecha:** 8 de noviembre de 2026  
**Entorno de Verificación:** Android Emulador `emulator-5554` (API 34, x86_64)  
**Backend QA:** PostgreSQL QA (`dentiscan-postgres-test:5433`), Gateway QA (`http://localhost:8005`)  
**Paciente Auditado:** `prueba.10.linked.qa@dentiscan.pe` (UUID `6801209a-d5d8-47c9-b445-c6f981a30b1f`, Patient ID `21c0b9e9-77e5-429f-8e17-c5a469137721`)  
**Diseños de Referencia Oficiales de Figma:**
- `P-020 · Modelo dental evolutivo 5` (Node ID `1984:3883`)
- `P-050 · Evolución bucal 5` (Node ID `1984:17293`)
- `P-049 · Modelo dental 3D 5` (Node ID `1984:17265`)
- `P-015 · Progreso del tratamiento 5` (Node ID `1984:17328`)
- `P-072 · Sobre la vista 3D` (Node ID `1984:17300`)

---

## 1. RESUMEN EJECUTIVO

Se ejecutó una refactorización arquitectural integral del módulo **Modelo 3D Evolutivo del Paciente (P-020)** tanto en el frontend Flutter como en el backend FastAPI y la base de datos PostgreSQL QA. 

La implementación previa sufría de tres limitaciones críticas identificadas por el usuario:
1. **Carrusel plano convencional:** Se utilizaba un `PageView` horizontal estándar que mostraba tarjetas una al lado de la otra sin perspectiva de profundidad ni solapamiento tridimensional.
2. **Visión fragmentada mono-plan:** Cada vez que el paciente cambiaba de plan, la vista dental se recalculaba únicamente para ese plan, ocultando los diagnósticos, hallazgos y tratamientos de los demás planes pagados o en cuotas activas.
3. **Simulación temporal ficticia ("Avanzar mes"):** Se incluía un control interactivo manual que alteraba artificialmente el porcentaje de evolución dental, en contradicción con los principios éticos de fidelidad diagnóstica de la tesis.

### Solución Implementada:
- **Carrusel en Pila Tridimensional de Profundidad (Stack con Z-Order):** Las tarjetas se renderizan ordenadas por distancia focal inversa (`diffAbs` descendente). La pieza central se dibuja al frente con escala `1.0`, elevación superior y opacidad total, mientras que las piezas laterales se meten detrás con escalas decrecientes (`~0.82` y `~0.64`), reproduciendo el diseño exacto de Figma `1984:3883`.
- **Rotación Anatómica Diferenciada:**
  - Arcada Superior (16 piezas: 18..28): rota visualmente hacia la **derecha** (`>`).
  - Arcada Inferior (16 piezas: 48..38): rota visualmente hacia la **izquierda** (`<`).
- **Flechas Laterales Flanqueando la Pila:** Dos botones circulares integrados simétricamente a la misma altura vertical del carrusel (`[Flecha Izquierda - Pila Carrusel - Flecha Derecha]`).
- **Botón Circular Verde Play / Pausa Reubicado:** Ubicado en la cabecera de la sección inferior **Progreso de Alineación**, controlando exclusivamente la rotación automática anatómica continúa (sin alterar meses ni porcentajes).
- **Cálculo Temporal Basado en Fechas Reales del Calendario:** Se eliminó el botón "Avanzar mes". La barra longitudinal calcula el tiempo transcurrido real entre `clinical_start_date` y la fecha de hoy (`Pendiente de inicio · 0%` cuando no ha iniciado el tratamiento clínico).
- **Vista 3D Clínica Conjunta (Multi-Plan Simultáneo):** El backend sintetiza en `aggregated_teeth` los hallazgos de TODOS los planes pagados y con cuotas activas del paciente.
- **Segmentación Bicolor (50/50) y Tricolor (33/33/33) de Prioridades:**
  - Diente con 2 planes (ej. Pieza 21): perímetro y anillo segmentado 50% Verde (`#10B981`) y 50% Rojo (`#EF4444`).
  - Diente con 3 planes (ej. Pieza 46): perímetro y anillo segmentado 33.3% Verde (`#10B981`), 33.3% Ámbar (`#F59E0B`) y 33.3% Rojo (`#EF4444`).
- **Despliegue Completo de Tratamientos por Pieza:** Tanto la tarjeta clínica inferior como el modal `P-050` y la pantalla `P-049` detallan individualmente todos los procedimientos asociados a cada plan para la pieza seleccionada.
- **Sección "Ver Plan de Tratamiento":** Lista tarjetas individuales de cada plan clínico activo con etiquetas de comprobante auténticas (`Plan #342CD8BA · Versión 6 · PAGADO`, `Plan #3251E030 · Versión 2 · PAGADO`, `Plan #B834E219 · Versión 1 · PAGADO`). Al pulsar una tarjeta, navega directamente a la pantalla `P-015 Mi Recuperación Dental` de dicho plan.
- **Selector de Plan en la Barra Temporal:** Chips compactos que permiten alternar el cronograma longitudinal del plan seleccionado sin ocultar ni alterar las piezas dentales del modelo 3D.

---

## 2. AUDITORÍA DETALLADA DE LOS 24 PUNTOS DE REQUISITOS

| N° | Requisito Auditado | Estado | Implementación Técnica y Verificación |
|---|---|---|---|
| 1 | **Fidelidad Estricta a Figma P-020 (`1984:3883`)** | **Cumplido** | Carrusel con tarjeta focal al frente y piezas adyacentes tuckeadas detrás con perspectiva de profundidad. |
| 2 | **Perspectiva de Profundidad (Escalas 1.0, 0.82, 0.64)** | **Cumplido** | Calculado mediante función suave `scale = 1.0 - (diffAbs * 0.18)` y opacidad `1.0 - (diffAbs * 0.22)`. |
| 3 | **Z-Order de Pintado en Flutter (`Stack`)** | **Cumplido** | `visibleCards.sort((a,b) => b.diffAbs.compareTo(a.diffAbs))` asegura que la tarjeta central (`diffAbs ~ 0`) se pinte al final, quedando arriba de las adyacentes. |
| 4 | **Rotación Superior a la Derecha (`>`)** | **Cumplido** | `_advanceCarouselDirectional(forward: true)` avanza a la derecha en Arcada Superior respetando el orden anatómico 18..28. |
| 5 | **Rotación Inferior a la Izquierda (`<`)** | **Cumplido** | Al alternar a Arcada Inferior, el avance automático invierte su dirección visual hacia la izquierda respetando 48..38. |
| 6 | **Flechas Laterales Flanqueando el Carrusel** | **Cumplido** | `Row(children: [leftArrow, Expanded(child: depthCarousel), rightArrow])` centradas a `y=879`. |
| 7 | **Botón Circular Verde Play/Pausa** | **Cumplido** | Botón de 44x44 dp con color `#10B981` y sombra verde reubicado a la derecha de la cabecera "Progreso de Alineación". |
| 8 | **Modelado Anatómico 3D Realista** | **Cumplido** | `StylizedTooth3DPainter` renderiza siluetas anatómicas diferenciadas para incisivos, caninos, premolares y molares con gradientes lineales y surcos oclusales. |
| 9 | **Ubicación de la Barra de Tiempo** | **Cumplido** | Ubicada inmediatamente debajo del carrusel e identificación FDI (`y=1434`), con chips selectores integrados. |
| 10 | **Eliminación de "Avanzar mes"** | **Cumplido** | El avance temporal manual fue eliminado de la vista del paciente. Se calculan meses reales del calendario. |
| 11 | **Estado "Pendiente de inicio" (0%)** | **Cumplido** | Si la fecha de inicio es igual o posterior a hoy, o no hay citas ejecutadas, muestra `Pendiente de inicio` con 0% de avance. |
| 12 | **Diferenciación Temporal vs. Clínica** | **Cumplido** | Se separa el progreso temporal (meses transcurridos) del progreso clínico (procedimientos ejecutados). |
| 13 | **Vista 3D Clínica Conjunta (Multi-Plan)** | **Cumplido** | El endpoint del backend sintetiza en `aggregated_teeth` los hallazgos de todos los planes pagados simultáneamente. |
| 14 | **Borde Segmentado Bicolor 50/50 (2 Planes)** | **Cumplido** | `SegmentedBorderPainter` divide el perímetro del rectángulo redondeado en mitades exactas (Verde / Rojo en Pieza 21). |
| 15 | **Borde Segmentado Tricolor 33/33/33 (3 Planes)** | **Cumplido** | `SegmentedBorderPainter` divide el perímetro en 3 tercios iguales (33.3% Verde, 33.3% Ámbar, 33.3% Rojo en Pieza 46). |
| 16 | **Anillo Segmentado Interior del Diente** | **Cumplido** | `drawArc` traza sectores angulares proporcionales dentro del canvas del diente para 2 y 3 prioridades simultáneas. |
| 17 | **Etiquetas de Severidad Diferenciadas por Plan** | **Cumplido** | Muestra badges compuestos: `D1 · Plan #342CD8BA (BAJA)`, `D2 · Plan #3251E030 (MEDIA)`, `D3 · Plan #B834E219 (ALTA)`. |
| 18 | **Despliegue Multi-Tratamiento en Tarjeta Clínica** | **Cumplido** | Tarjeta clínica inferior lista los 3 procedimientos de la Pieza 46 con sus respectivos nombres de plan y notas clínicas. |
| 19 | **Sección "Ver Plan de Tratamiento" Multi-Plan** | **Cumplido** | Sección debajo de las notas clínicas que lista tarjetas para cada uno de los planes pagados del paciente. |
| 20 | **Etiquetas de Comprobante Auténticas** | **Cumplido** | Formato estricto: `Plan #342CD8BA · Versión 6 · PAGADO`, `Plan #3251E030 · Versión 2 · PAGADO`, etc. |
| 21 | **Navegación a P-015 Mi Recuperación Dental** | **Cumplido** | Al pulsar una tarjeta en "Ver Plan de Tratamiento", navega a P-015 parametrizando el plan específico y su odontograma. |
| 22 | **Modal P-050 Evolución Bucal** | **Cumplido** | Modal `P-050` muestra la evolución clínica conjunta de la pieza con los 3 planes y enlace a `P-049`. |
| 23 | **Pantalla P-049 Detalle Clínico** | **Cumplido** | Pantalla completa con diagnóstico clínico detallado, tiempos estimados y anotaciones odontológicas por plan. |
| 24 | **Modal P-072 Sobre la Vista 3D (Ética)** | **Cumplido** | Modal con disclaimers éticos, escala FDI de severidad diagnóstica (D1..D4) y prioridades clínicas. |

---

## 3. MODIFICACIONES EN EL BACKEND FASTAPI Y POSTGRESQL QA

### 3.1. Endpoint de Modelo 3D Evolutivo (`backend/gateway/app/api/v1/patient_3d_model.py`)
- **Desduplicación de Series Clínicas:** Se agrupan los presupuestos por `plan_id` conservando exclusivamente la versión activa o pagada más reciente.
- **Síntesis de Vista Conjunta (`aggregated_teeth`):**
  - Mapea los 32 dientes anatómicos (FDI 11..18, 21..28, 31..38, 41..48).
  - Si un diente tiene intervenciones en múltiples planes, sintetiza:
    - `plan_entries`: Lista de objetos `ToothPlanEntry` con `plan_id`, `plan_title`, `version`, `priority`, `severity`, `treatment_name`, `notes`.
    - `priorities`: Conjunto ordenado de prioridades detectadas (`['BAJA', 'MEDIA', 'ALTA']`).
    - `severity_tags`: Lista de cadenas formateadas (`['D1 · Plan #342CD8BA', 'D2 · Plan #3251E030', ...]`).
    - `all_treatments`: Lista agregada de todos los procedimientos programados.
- **Cálculo Temporal Longitudinal:**
  - `elapsed_months`: `max(0, (now.year - start.year) * 12 + now.month - start.month)`.
  - `temporal_status_label`: `"Pendiente de inicio"` si `elapsed_months == 0`.

### 3.2. Datos en PostgreSQL QA (`dentiscan_test_db:5433`)
Para el paciente `prueba.10.linked.qa@dentiscan.pe` (`21c0b9e9-77e5-429f-8e17-c5a469137721`):
1. **Plan 1 (`Plan #342CD8BA · Versión 6`):**
   - Estado: `PAID`, Total: S/ 350.00, Duración: 14 meses.
   - Pieza 46: *Blanqueamiento Dental* (Prioridad Baja D1).
   - Pieza 21: *Profilaxis y Limpieza* (Prioridad Baja D1).
2. **Plan 2 (`Plan #3251E030 · Versión 2`):**
   - Estado: `PAID` (cuotas completadas), Total: S/ 120.00, Duración: 24 meses.
   - Pieza 46: *Resina Compuesta* (Prioridad Media D2).
3. **Plan 3 (`Plan #B834E219 · Versión 1`):**
   - Estado: `PAID` (transacción `REC-20261108-B834E2`), Total: S/ 450.00, Duración: 18 meses.
   - Pieza 46: *Endodoncia Multirradicular* (Prioridad Alta Urgente D3).
   - Pieza 21: *Carilla Cerámica* (Prioridad Alta D2).

---

## 4. MODIFICACIONES EN EL FRONTEND FLUTTER

### 4.1. `frontend/lib/features/patients/presentation/widgets/tooth_3d_card_widget.dart`
- **Pintor `SegmentedBorderPainter`:**
  Utiliza `ui.PathMetric.extractPath(start, end)` sobre el perímetro completo del `RRect` para dividir el borde de la tarjeta en mitades (50/50) o tercios (33.3/33.3/33.3) exactos, aplicando los colores clínicos correspondientes:
  - Verde `#10B981` (Prioridad Baja)
  - Ámbar/Naranja `#F59E0B` (Prioridad Media)
  - Rojo `#EF4444` (Prioridad Alta)
- **Pintor `StylizedTooth3DPainter`:**
  Renderiza las siluetas dentales tridimensionales (incisivo, canino, premolar, molar) con arcos segmentados concéntricos de prioridad clínica.
- **Protección Antidesbordamiento (`FittedBox`):**
  Ajusta dinámicamente los chips de cabecera en tarjetas escaladas para evitar `RenderFlex overflow`.

### 4.2. `frontend/lib/features/patients/presentation/screens/p020_evolutionary_3d_model_screen.dart`
- **Carrusel en Pila de Profundidad (`_buildDepthCarousel`):**
  - Calcula la distancia de cada pieza al centro (`diffAbs = (i - _currentIndex).abs()`).
  - Asigna escala, traslación horizontal y opacidad en base a `diffAbs`.
  - Ordena la lista de tarjetas visibles de mayor a menor `diffAbs` para garantizar el Z-Order tridimensional nativo de Flutter.
- **Flechas Laterales Flanqueantes:**
  - Botones circulares con borde sutil centrados verticalmente a los extremos de la fila del carrusel.
- **Reubicación de Play / Pausa:**
  - Botón circular verde (`#10B981`) de 44x44 dp colocado a la derecha del título "Progreso de Alineación".
- **Barra de Tiempo Longitudinal Inmediata:**
  - Colocada directamente bajo el identificador FDI con chips para alternar el cronograma del plan activo.
- **Sección "Ver Plan de Tratamiento":**
  - Tarjetas individuales con número de plan, versión, estado de pago y botón directo a `P-015 Mi Recuperación Dental`.

### 4.3. `frontend/lib/features/patients/presentation/screens/p050_buccal_evolution_modal.dart` y `p049_tooth_clinical_detail_screen.dart`
- Adaptados para listar múltiples diagnósticos y procedimientos cuando la pieza dental está involucrada en más de un plan clínico.

---

## 5. EVIDENCIAS VISUALES CAPTURADAS EN `emulator-5554`

Todas las evidencias fueron capturadas en tiempo real directamente sobre el emulador Android ejecutando la aplicación instalada con el APK oficial (`com.dentiscan.frontend`):

```carousel
![EVIDENCIA 01: Carrusel 3D con Profundidad en Arcada Superior](/docs/evidencias_3d/EVIDENCIA_01_P020_CARRUSEL_SUPERIOR.png)
<!-- slide -->
![EVIDENCIA 02: Pieza 21 Bicolor 50/50 (2 Planes)](/docs/evidencias_3d/EVIDENCIA_02_P020_PIEZA_21_BICOLOR_2_PLANES.png)
<!-- slide -->
![EVIDENCIA 03: Pieza 46 Tricolor 33/33/33 (3 Planes)](/docs/evidencias_3d/EVIDENCIA_03_P020_PIEZA_46_TRICOLOR_3_PLANES.png)
<!-- slide -->
![EVIDENCIA 04: Detalle Clínico Multi-Plan y Sección Ver Plan de Tratamiento](/docs/evidencias_3d/EVIDENCIA_04_P020_DETALLE_CLINICO_Y_VER_PLANES.png)
<!-- slide -->
![EVIDENCIA 05: Modal P-050 Evolución Bucal con 3 Planes](/docs/evidencias_3d/EVIDENCIA_05_P050_MODAL_EVOLUCION_BUCAL.png)
<!-- slide -->
![EVIDENCIA 06: Pantalla P-049 Detalle Clínico de la Pieza 46](/docs/evidencias_3d/EVIDENCIA_06_P049_DETALLE_CLINICO_PIEZA_46.png)
<!-- slide -->
![EVIDENCIA 07: Navegación a P-015 Mi Recuperación Dental](/docs/evidencias_3d/EVIDENCIA_07_P015_RECUPERACION_DENTAL_PLAN_342CD8BA.png)
<!-- slide -->
![EVIDENCIA 08: Modal P-072 Sobre la Vista 3D (Disclaimers Éticos)](/docs/evidencias_3d/EVIDENCIA_08_P072_MODAL_SOBRE_LA_VISTA_3D.png)
<!-- slide -->
![EVIDENCIA 09: Botón Circular Verde Play/Pausa en Progreso de Alineación](/docs/evidencias_3d/EVIDENCIA_09_P020_BOTON_CIRCULAR_VERDE_PLAY.png)
<!-- slide -->
![EVIDENCIA 10: Alternancia de Cronograma en Barra Temporal](/docs/evidencias_3d/EVIDENCIA_10_P020_CAMBIO_SELECTOR_PLAN_TEMPORAL.png)
```

---

## 6. RESULTADOS DE PRUEBAS AUTOMATIZADAS

### 6.1. Backend (`pytest tests/test_patient_3d_model_security_and_evolution_qa.py`)
- `test_01_plan_accepted_without_payment_leaves_3d_locked`: **PASSED**
- `test_02_plan_accepted_with_full_payment_unlocks_3d`: **PASSED**
- `test_03_active_installments_with_first_paid_unlocks_with_cuotas_activas`: **PASSED**
- `test_04_multiple_paid_plans_coexist_in_selector`: **PASSED**
- `test_05_cross_patient_security_rejection`: **PASSED**
- `test_06_aggregated_teeth_joint_view_and_three_priority_sectors`: **PASSED**
**Resultado Global Backend:** 6/6 pruebas pasadas en 39.63 segundos.

### 6.2. Frontend Flutter (`flutter test test/p020_evolutionary_3d_model_test.dart`)
- `1. Vista bloqueada cuando no hay planes aprobados con pago`: **PASSED**
- `2. Vista conjunta agregada con profundidad, flechas integradas y lista de planes en "Ver Plan de Tratamiento"`: **PASSED**
- `3. Cambio de Arcada Superior a Arcada Inferior actualiza las 16 piezas`: **PASSED**
- `4. Selector temporal alterna la duración del plan sin ocultar piezas del modelo`: **PASSED**
- `5. Controles de reproducción: botón circular verde Play / Pausa y flechas laterales`: **PASSED**
- `6. Apertura del Modal P-072: Sobre la vista 3D con disclaimer clínico ético`: **PASSED**
- `7. Apertura del Modal P-050 Evolución Bucal y navegación a P-049 Detalle`: **PASSED**
- `8. Barra longitudinal con fechas reales y estado Pendiente de inicio`: **PASSED**
- `9. Tarjeta 3D con colores de prioridad segmentados (50/50 y 33/33/33)`: **PASSED**
- `10. Tarjeta 3D con tres prioridades segmentadas (33/33/33: Verde, Naranja, Rojo)`: **PASSED**
**Resultado Global Frontend:** 10/10 pruebas pasadas en 1.4 segundos.

---

## 7. CUMPLIMIENTO DEL PROTOCOLO DE GOBERNANZA Y REGLA 12

1. **Mandato Supremo de Seguridad (Cero Texto Plano):**
   - Ninguna contraseña fue impresa en consola, logs ni incluida en código fuente o archivos Git.
   - Las operaciones de autenticación en el emulador se realizaron mediante `scripts/patient_3d_navigator.py` leyendo la contraseña directamente desde `C:\Project\DentiScan_Secure\CUENTAS_QA_DENTISCAN.xlsx`.
2. **Informe de Cuentas QA (Regla 12):**
   - **Cuentas creadas:** 0 (Se reutilizó la cuenta existente `prueba.10.linked.qa@dentiscan.pe`).
   - **Cuentas modificadas:** 0 (Las credenciales de acceso permanecieron inalteradas).
   - **Cuentas desactivadas o eliminadas:** 0.
   - **Planes clínicos configurados en PostgreSQL QA:** Se agregó el `Plan #B834E219` en `clinic_schema.treatment_budgets` para asociar la 3ra prioridad clínica a la pieza 46 y 2da a la pieza 21, manteniendo la coherencia referencial del entorno QA.

