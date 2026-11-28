# DENTISCAN — PROMPT DEFINITIVO V2 PARA ANTIGRAVITY
## Integración conjunta de las cinco IA oficiales con fichas de transferencia verificables
**Fecha:** 26 de noviembre de 2026  
**Repositorio existente:** `C:\Project\Proyecto_de_tesis_TP1`  
**Entregas oficiales:** `C:\Project\data set\ENTRENAMIETNO V2\ENVIO A PC\ENTREGA A CHAT GPT\1.ENVIO PARA LA APLICACION`  
**Dispositivo exclusivo de verificación Flutter:** `emulator-5554`  
**Alcance:** desarrollo técnico coordinado en la aplicación existente; no equivale a validación clínica externa.

## 0. Mandato principal — ejecutar integralmente

Antigravity: las cinco conversaciones de entrenamiento terminaron sus transferencias documentales. Adjuntaré sus cinco fichas oficiales, el documento técnico de Tooth y su prompt especializado, además del prompt maestro anterior del 26/11/2026. Esta V2 complementa y precisa dicho mandato y **prevalece cuando existe conflicto operativo con un ejemplo genérico**; los archivos oficiales de cada modelo prevalecen sobre cualquier resumen, siempre que se comprueben en disco. No inicies cinco tareas paralelas que editen los mismos archivos del repositorio: eres el único coordinador de la integración.

**Quiero implementación técnica completa en esta misma tarea**, no solamente un plan, auditoría o una primera fase. Puedes avanzar por fases internas sin pedirme confirmaciones intermedias sobre cada fase. Debes completar todas las partes técnica y científicamente justificadas, ejecutar las verificaciones y entregar informe final. Ante un bloqueo de integridad, seguridad o compatibilidad científica, **no falsees la activación de ese modelo**; continúa con los otros componentes compatibles, deja operativo el proyecto y detalla pruebas, pendientes y bloqueos. Ninguna ejecución/test ficticio. No afirmar “5/5 integrado” si falla alguno.

No reentrenar, no seleccionar otros pesos, no cambiar Test ni calcular nuevos umbrales a partir de Test; no borrar modelos provisionales ni análisis históricos; no recrear DentiScan; no modificar pagos, suscripciones, citas, chats, odontogramas y planes salvo un ajuste estrictamente requerido, probado y documentado para preservar compatibilidad. Haz respaldo selectivo, inspección de `git status` y plan de reversión antes de tocar archivos existentes. No sobrescribas trabajo no confirmado.

## 1. Entregables documentales: cinco fuentes independientes

Lee íntegramente antes de editar:

| Fuente de la entrega | Nombre incluido en este paquete de transferencia | Función |
|---|---|---|
| YOLO11-Tooth | `01_FICHA_YOLO11_TOOTH.md` y `01B_FICHA_OFICIAL_TOOTH.md` | Detección, segmentación y numeración FDI de 32 dientes |
| YOLO11-Findings | `02_FICHA_YOLO11_FINDINGS.md` | Segmentación de 35 clases de hallazgos complementarios |
| YOLO11-Caries | `03_FICHA_YOLO11_CARIES.md` | Detección focal de lesiones cariosas sospechosas |
| Attention U-Net | `04_FICHA_ATTENTION_UNET.md` | Segmentación binaria de lesiones en ROI |
| EfficientNet-B0 | `05_FICHA_EFFICIENTNET_B0.md` | Clasificación D0–D4 de ROI autorizados |
| Prompt especializado de Tooth | `01C_PROMPT_ESPECIALIZADO_TOOTH.md` | Referencia específica, **NO** orden para realizar una segunda implementación independiente |
| Prompt maestro original | `00_PROMPT_MAESTRO_ORIGINAL.md` | Mandato global de continuidad y prueba |

Todos los CHECKPOINTS deben verificarse **en el disco del PC** mediante tamaño y SHA-256. Los textos son fichas de transferencia, no demuestran que el pipeline ya funcione en el backend.

### 1.1 Identidad de las cinco entregas

| IA | Paquete/carpeta oficial | Checkpoint relativo | Bytes esperados | SHA-256 esperado |
|---|---|---|---:|---|
| Tooth | `YOLO11-Tooth\V12_A0_20261119` | `modelo\best.pt` | 20.522.404 | `26c1b4b13c48539e4ee11cea5d7e0fb9b69ec175212590ab934195ae7aaad587` |
| Findings | `YOLO11-Findings\V29_A2_20261125` | `modelo\best.pt` | 20.530.084 | `68ffd63c0e157ae8dceedb375a674d58f30789ee552b30fbe1ae92b77a522de5` |
| Caries | `YOLO11-Caries\VERSION_FINAL_A0_20261121` | `modelo\best.pt` | 19.263.194 | `193e65bc076ccfd63f0cd4c5e990e57aabf0407f442ac4db472511ebae5d88af` |
| Attention U-Net | `Attention-UNet\DENTISCAN_ATTENTION_UNET_MODELO_FINAL_INTEGRACION.zip` (verificar raíz interna) | `Attention-UNet\models\exp3_2_best.pt` | 22.118.451 | `4b0eda99edd3193bb684ca3da3cebdef1a15866a6d5b25eff2637053e8bd8a3f` |
| EfficientNet-B0 | `EfficientNet-B0\VERSION_A3_2_INTEGRACION_20261122` | `modelo\best.pt` | 48.648.331 | `6554f71223d0438d4c4f908e66eca2e2a89fe7125fda38f7a46c83bb380c1adc` |

Estas rutas proceden de las fichas: resolver si la carpeta o ZIP reside en otra ubicación real **sin inventar una instalación**. Cada archivo original está congelado. Copiar solo lo necesario a un directorio controlado y versionado para despliegue; nunca modificar las entregas científicas.

## 2. Contratos concretos — prohibido un wrapper genérico que los confunda

### Tooth V12
- Clase `DentiScanToothAdapterV12` (`adaptador/ADAPTADOR_INFERENCIA_V12.py`), método **`segment_teeth(image_path, conf_threshold=0.25, orientation='unknown', device='cpu', geometric_tolerance_px=2.5)`**. Recibe ruta local autorizada, **NO** `infer(img_bgr)`, ni ndarray directo. Checkpoint `YOLO11s-Seg` 32 clases FDI, `imgsz=640`; respetar mapeo exacto FDI y lateralidad del paciente.
- Respuesta nativa raíz `metadata`, `teeth_detections`: bbox y polígono de instancia ya en píxeles originales; no recalcular doble letterbox. No inferir “diente ausente” si no se detecta.
- Verificar 29/29 archivos, geometría degenerada, descarte duplicados, contador, coordenadas no finitas y orientación/EXIF. Reparaciones **solo en copia versionada de integración**.

### Findings V29 A2
- Clase **`YOLO11FindingsAdapter`** (`adaptador/adaptador_yolo11_findings.py`), `predict(image_source, *, image_id=None, confidence_threshold=None, iou_nms=None, imgsz=None, max_det=None, retina_masks=None, agnostic_nms=None, half=None, device=None, geometric_tolerance_px=2.5)`; admite bytes/array/PIL/ruta autorizados.
- `YOLO11s-seg`, 35 clases con IDs y etiquetas originales preservadas, panorámica **RGB uint8**, `imgsz=640`, `conf=0.30`, NMS `0.70`, `max_det=300`; salida en píxeles originales: polígonos de instancia, NO máscara binaria de Attention. No asumir conversión BGR automática para ndarray.
- El contrato nativo **v1.1.0** fija literalmente `implementation_status='PENDIENTE_INTEGRACION_CONJUNTA'`. **No mutar ese valor dentro del resultado validado**, registrar estado de despliegue real aparte en contrato agregado/backend.
- Revisar protección de token/árbitro GPU al fallar `unload()`, serialización del predictor, pruebas consecutivas `FP16 → FP16`, manejo CUDA, coexistencia de operaciones y clases escasas; no certificar todas las clases. No tiene Test independiente acreditado.

### Caries V26.1 — A0/V11
- Clase **`CariesInferenceAdapter`** (`adaptador/caries_adapter.py`) con `predict(image_input, operating_point='canonical', confidence_threshold=None, nms_iou_threshold=None, request_id=None)`.
- `YOLO11s` de **detección**, **una sola clase** nativa `item` (`class_id=0`) semánticamente `suspected_caries`, **NO** severidad D0–D4; panorámica completa, `imgsz=1024`, punto `canonical`: `conf=0.30`, `NMS=0.45`.
- Contrato 1.0.0, coordenadas en imagen original; el backend debe traducir éxito `SUCCESS` con `detections=[]` a un estado agregado vacío sin confundirlo con ausencia clínica; excepciones pueden propagarse.
- Si la imagen llega de OpenCV BGR, convertir correctamente a RGB antes de pasar ndarray al adaptador (que gestiona su conversión para Ultralytics); **no invertir canales dos veces**. Para 16 bits, el código aplica división por 257: verificar política fotométrica real antes de mezclar rasters distintos.
- La asociación FDI depende de Tooth y puede quedar nula, múltiple o ambigua. No suprimir detecciones de Findings mediante NMS global y no atribuir caries confirmada automáticamente.

### Attention U-Net V31 / EXP3.2 / SEED42
- Clase **`AttentionUNetIntegrationAdapter`** (`integration/adapter.py`); invocar **`process_request(payload)`**, no inventar `load_model()`; el constructor ya carga el peso. `unload()` cuando corresponda.
- `AttentionUNet(in_channels=1, base_channels=16)`; escala de grises Pillow L, `640×640`, `float32`, normalización `/255`, letterbox bilineal con padding negro, FP32 **sin AMP**, sin TTA, sin CLAHE ni ImageNet. Salida `sigmoid(logits) > 0.50` estricto; bloquear cambios de umbral desde API pública.
- ROI real debe prepararse desde panorámica autorizada, con contexto geométrico íntegro; tipo de recorte justificable (diente/lesión/contexto) sin inventar márgenes de expansión basados en Test. Salida `OK`, `EMPTY_PREDICTION`, `ERROR`; máscara RLE `row_major_start_zero` (**no RLE COCO column-major**). Reproyectar desde ROI con inversa de letterbox exactamente una vez; máscara de lesión distinta de polígono dental.
- Su Test de Dice macro ~0.504 evidencia limitación científica, no calibración del nuevo pipeline ni garantía clínica.

### EfficientNet-B0 A3.2 / Experimento C
- Clase **`EfficientNetB0SeverityAdapter`**, método **`predict(image_bytes, metadata=None, trusted_context=None)`**; usar `enforce_sha256=True`, `strict_provenance_enforced=True` y `VerifiedRoiContext` generado por servidor autorizado, jamás por Flutter.
- **No recibe panorámica completa:** recibe ROI RGB compatible con entrenamiento, letterbox negro 224×224, ToTensor y normalización ImageNet; clases en orden exacto **D0, D1, D2, D3, D4**. Softmax NO calibrado clínicamente, por lo que ningún umbral no validado convierte automáticamente una salida en decisión clínica. D4 no prueba afectación pulpar.
- **BLOQUEO CIENTÍFICO Y DE CONTRATO: `YOLO11_CARIES_ROI` NO está permitido en el adaptador A3.2**. Las entradas `YOLO11_FINDINGS_ROI` y `SEGMENTATION_PIPELINE` tampoco autorizan asignarse a cualquier imagen: investigar su semántica en el entrenamiento Exp C y en los scripts originales. Los identificadores `INTERNAL_TEST_HARNESS`, `UNIT_TEST_PIPELINE` e `INTERNAL_BENCHMARK_VALIDATION` NO pueden emplearse para saltear controles en producción.
- Verificar origen real del ROI, fotografía del recorte y raster, dimensiones, bbox, relación con estudio, SHA de bytes, distribución anatómica y protocolo de entrenamiento. Implementar enlace legítimo y versionado solamente si hay evidencia científica/técnica suficiente. **No falsificar `source_pipeline`, no cambiar listas de orígenes por conveniencia, no confundir pasar validación de código con equivalencia científica.**
- Si no se acredita, dejar componente `BLOCKED_PROVENANCE`/`NOT_RUN`/`UNAVAILABLE`, sin severidad falsa y sin asignar D0 por ausencia de ROI. Los demás cuatro pueden funcionar en modo parcial, explícitamente identificado.
- Atención a riesgos observados: recall Validation D1 40% y 61 errores D3→D0; jamás usar esta salida por sí sola para decidir tratamientos. Solo cargar `best.pt` local previamente verificado; el adaptador original usa `torch.load(weights_only=False)` y no debe aceptar checkpoints externos.

## 3. Orquestación integrada — una sola identidad de análisis

1. Inspeccionar y reutilizar el flujo vigente `O-007 → O-053 → O-058 → O-006`, API Gateway y servicio FastAPI panorámico. Identificar contrato actual (posiblemente `POST /api/v1/panoramic/analyze`), workers, tablas, endpoints, colas y política de estado. No suponer rutas de versiones antiguas como existentes.
2. Decodificar y anonimizar **una única radiografía clínica autorizada** mediante el proceso radiográfico ya implantado. Determinar raster de referencia, orientación, dimensiones reales y transformaciones; la imagen visible en Flutter debe concordar con el mismo sistema de coordenadas. Establecer conversiones de 8/16 bits **por adaptador**, no imponer un único tensor para los cinco.
3. Crear **`analysis_run_id` único por cada nuevo análisis solicitado**, aun si se usa exactamente la misma imagen; reintentos técnicos idempotentes de la misma solicitud no duplican resultados. Cada `model_run_id` tiene `model_id`, versión, SHA, configuración, timestamp, estado, duración, referencia a raster/ROI, warnings.
4. Ejecutar Tooth, Caries y Findings desde panorámica completa sin imponer un orden de dependencia falso; controlar GPU, memoria y concurrencia real. La fase de asociación odontológica relaciona FDI/lesión con incertidumbres y trazabilidad de predicciones originales. No inventar asociaciones. Mantener resultados de modelos que sí funcionaron si otro falla.
5. Construir ROI genuinos y trazables para Attention y, **solo si se demuestra compatibilidad**, ROI con origen y protocolo aceptados para EfficientNet. Las dos ramas no tienen que utilizar el mismo ROI ni los mismos preprocesamientos. Guardar procedencia, hash y geometría y respetar el contexto validado.
6. Traducir cada contrato nativo a **un contrato agregado versionado** que conserve las salidas originales y estados `SUCCESS`, `EMPTY`, `PARTIAL`, `FAILED`, `NOT_RUN`, `UNAVAILABLE`, `BLOCKED_INTEGRITY`, `BLOCKED_PROVENANCE`, etc. No presentar `EMPTY` como diagnóstico negativo ni `PARTIAL` como éxito de cinco modelos.
7. Conservar el resultado de IA como **predicción provisional**, separado de la revisión/aceptación/corrección/rechazo por odontólogo. Un profesional debe validar antes de consolidar hallazgos, plan y presupuesto. Reanalizar el mismo estudio no sobrescribe decisiones, pagos o planes anteriores.
8. Tras `Continuar al Análisis IA`, el frontend debe retornar al dashboard si ese es el flujo vigente y mostrar **«Analizando Radiografía (IA)»** mientras dure el procesamiento real. El backend debe actualizar la etiqueta a **«Confirmación de Diagnóstico»** cuando finalice el procesamiento suficiente para revisión profesional, sin requerir abrir antes el visor. Si es parcial, expresar advertencias sin afirmar falsamente análisis completo. Preservar notificaciones reales y enlaces correspondientes.
9. Flutter mantiene el visor original, la radiografía auténtica, overlays de detección/cajas, dientes, polígonos de Findings y máscara binaria de Attention. Mantener transformación común en `BoxFit.contain`, zoom, pan y selección FDI. No mostrar datos históricos de otro `analysis_run_id` por caché.
10. Preservar modelos anteriores como `legacy` con origen explícito y feature flags/versiones por componente; jamás presentar un respaldo provisional como oficial.

## 4. Seguridad, persistencia y entorno

- Identificar `user_id`, `patient_id`, `professional_id`, estudio, radiografía, clínica y permisos desde servidor autenticado; no confiar solo en los ID de Flutter. No permitir rutas de archivos arbitrarias ni fugas de PHI en logs, respuestas o screenshots.
- Auditar primero ORM, migraciones y esquemas existentes, sin recrear BD ni duplicar tablas. Cambios aditivos mínimos y ensayos con base QA; conservar todas las versiones de planes/presupuestos por `planId` y `analysis_run_id`, no globalmente por paciente. Las predicciones crudas y revisiones profesionales se guardan por separado e inmutables históricamente.
- Inspeccionar dependencias reales de Python/PyTorch/Torchvision/Ultralytics, CUDA, RAM/VRAM, workers, Docker, runtime Windows/containers. Las fichas citan versiones históricas distintas. No actualizar librerías globales ni quebrar otros servicios; evaluar entornos separados si es necesario y reproducir dependencias efectivas.
- Cargar pesos verificables una sola vez por worker cuando sea posible; gestionar locks/colas, errores y limpieza. Medir latencia warm/cold p50/p95, consumo CPU, RAM, GPU y VRAM del pipeline completo antes de decidir paralelismo.

## 5. QA real y criterios de activación (sin trabajos simulados)

Ejecutar y registrar resultados verificables, comandos, logs seguros y capturas para:

1. Integridad de los cinco modelos por tamaño y SHA-256, manifiestos y selección de checkpoint correcto.
2. Verificación de esquemas y llamadas nativas con inferencia de cada modelo sobre muestras autorizadas no reservadas para Test, más entradas sintéticas para pruebas de software (NO para afirmar eficacia clínica).
3. Contratos nativos y agregados, errores nativos, resultados vacíos, parciales, bloqueos y recuperación.
4. RGB/BGR, imágenes de 16 bits, EXIF y orientación radiográfica; cajas y máscaras en píxeles originales; FDI y lateralidad.
5. Tooth: integridad de 32 clases, contornos, duplicados; Findings: 35 clases, cleanup CUDA fail-closed y FP16 consecutivo; Caries: clase `item`/`suspected_caries` y cero detecciones; Attention: ROI + RLE row-major + umbral 0.5; Efficient: procedencia autenticada, compatibilidad científica y prueba negativa de contexto inventado.
6. Persistencia: dos nuevos análisis independientes de una misma radiografía vs reintentos idempotentes; sin contaminación de pacientes ni de resultados históricos; auditoría de correcciones odontológicas.
7. Regresión de O-007, O-053, O-058, O-006, O-022, historia clínica, visor, reportes PDF, etiquetas del dashboard, notificaciones, planes versionados, pagos y chat; no redefinir funcionalidad existente.
8. Flutter debug y, si procede, `emulator-5554` **únicamente**, previa comprobación ADB, sin usar dispositivo físico ni iniciar otro emulador. No introducir credenciales de QA en código o documentación.
9. Carga/memoria/latencias de inferencia real y recuperación frente a fallo de uno o varios modelos. No suponer que 12 GB de VRAM bastan para tener los cinco cargados simultáneamente.
10. Ensayo de rollback por proveedor sin pérdida de historial ni versiones erróneamente atribuidas.

Estado de cada check: `PASS`, `FAIL`, `BLOCKED`, `SKIPPED`, `NOT_RUN` con evidencia. Un script compilado o un test sintético aislado no equivale a un flujo clínico E2E.

**No activar en producción ni declarar los cinco modelos operativos si la compatibilidad de ROI y la ejecución completa no están verificadas**. Implementar lo posible y documentar bloqueos. «Oficial» en documentación significa checkpoint seleccionado por el proyecto, no validación clínica externa ni certificación sanitaria.

## 6. Figma, diseño y preservación de la app

Consultar los diseños y flujos de la aplicación en Figma, archivo TP1-FIGMA, página EXPORTACIONES. Trabajar exclusivamente en modo lectura y visualización. No crear, editar, mover ni eliminar elementos en Figma.

No rediseñar pantallas, rutas, modelos 3D, flujos de citas, pagos, órdenes clínicas o chats. Reutilizar el frontend y backend existentes y reparar solamente incompatibilidades reales de integración, con pruebas de no regresión.

## 7. Documentación final obligatoria

Crear en `C:\Project\Proyecto_de_tesis_TP1\docs`:

`INFORME_TECNICO_INTEGRACION_CONJUNTA_5_IA_DENTISCAN_V2.md`

Incluir:
- Inventario exacto de fuentes de los cinco modelos y respaldo del proyecto anterior.
- Hash esperado vs calculado y trazabilidad de cada archivo local.
- Arquitectura *realmente encontrada* y cambios concretos por archivo, con diff reproducible.
- Matriz de contratos nativos → contrato agregado, preprocesamiento y geometría.
- Decisión motivada sobre la procedencia del ROI de EfficientNet (fuente documental de entrenamiento, código, pruebas positivas/negativas), y estado de bloqueo si corresponde.
- Contratos/API FastAPI reales, migraciones DB y trazabilidad por análisis.
- Registro de pruebas con pasos/logs/resultados reales; screenshots no sensibles del emulador; benchmark VRAM/RAM/latencias.
- Tabla por modelo de estados: paquete verificado; adaptador conectado; inferencia real; persistencia; Flutter; pruebas cruzadas; activo QA; bloqueado/pendiente.
- Ensayo de reversión y guía reproducible de activación por configuración.
- Limites científicos declarados y controles de supervisión clínica.

**RESULTADO EXIGIDO:** ejecutar integralmente la integración **técnicamente posible** de los cinco modelos dentro del DentiScan real; distinguir claramente integración parcial, bloqueo y verificación completa; conservar los modelos provisionales y toda la funcionalidad que ya existe. No solicitar confirmación para continuar de una fase implementable a la siguiente, pero nunca sobrepasar controles científicos, clínicos, de seguridad o integridad.
