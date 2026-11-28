# PROMPT MAESTRO PARA ANTIGRAVITY — INTEGRACIÓN CONJUNTA DE LAS CINCO IA OFICIALES DE DENTISCAN

**Fecha de consolidación:** 26/11/2026  
**Destino:** Google Antigravity, sobre el repositorio local de DentiScan  
**Estado de esta especificación:** integración solicitada; **ningún checkpoint, archivo local, endpoint o prueba se declara verificado por ChatGPT**. Todos los hashes, rutas, versiones y métricas siguientes proceden de documentos de entrega de los cinco entrenamientos y deben auditarse directamente.

## 0. MANDATO Y ALCANCE

Antigravity, integra **de forma coordinada los CINCO modelos oficiales entrenados** para DentiScan en su infraestructura real ya implementada, sin reconstruir el proyecto ni desarrollar cinco pipelines independientes. Realiza una auditoría de solo lectura de los contratos y del repositorio, define una única estrategia compatible y **ejecuta todas las fases implementables en esta misma tarea**: preparación, adaptación de los cinco modelos, orquestación, persistencia, API, compatibilidad Flutter, pruebas, despliegue exclusivo QA en `emulator-5554` e informes. No te detengas solamente al entregar un plan o al concluir el primer componente. Puedes desarrollar por etapas internamente, pero trabaja sobre el alcance total. Si existe un bloqueo objetivo de integridad, incompatibilidad científica de ROI, corrupción, datos o seguridad, **detén únicamente la activación afectada**, preserva el estado funcional y documenta explícitamente qué quedó implementado, qué no y por qué; nunca simules éxito ni fuerces la activación.

Repositorio: `C:\Project\Proyecto_de_tesis_TP1`.

Entrega de modelos: `C:\Project\data set\ENTRENAMIETNO V2\ENVIO A PC\ENTREGA A CHAT GPT\1.ENVIO PARA LA APLICACION`.

La plataforma existente usa Flutter y backend FastAPI; verifica cuáles son los servicios, rutas, esquemas y bases de datos **realmente vigentes**. La implementación anterior empleaba IA provisional. Conserva los pesos, adaptadores, endpoints, análisis históricos y funcionalidades actuales como respaldo etiquetado, sin adjudicarles la identidad de los modelos oficiales. La selección interna de un modelo como "oficial" NO equivale a validación clínica externa, certificación sanitaria ni autorización de diagnóstico autónomo.

## 1. INVENTARIO OFICIAL A VERIFICAR — NO REEMPLAZAR POR OTROS PESOS

### 1.1 YOLO11-Tooth — segmentación e identidad FDI

Carpeta: `...\YOLO11-Tooth\V12_A0_20261119`.

- Checkpoint: `modelo\best.pt`; **20.522.404 bytes**; **SHA-256:** `26c1b4b13c48539e4ee11cea5d7e0fb9b69ec175212590ab934195ae7aaad587`.
- YOLO11s-Seg, tarea `segment`, 32 clases permanentes FDI, mejor época 36; adaptador V12, imagen panorámica completa, `imgsz=640`, confianza 0.25.
- Adaptador: `adaptador\ADAPTADOR_INFERENCIA_V12.py`; clase `DentiScanToothAdapterV12`; método `segment_teeth(image_path, conf_threshold=0.25, orientation="unknown", device="cpu", geometric_tolerance_px=2.5)`. **Recibe una ruta física de imagen**, no un ndarray directo.
- Contrato: `adaptador\CONTRATO_INFERENCIA_V12.json`; mapeo: `documentacion\MAPEO_INDICES_FDI.json`. Índices `0..7 → 11..18`, `8..15 → 21..28`, `16..23 → 31..38`, `24..31 → 41..48` en ese orden.
- Verificación de paquete: `scripts\COMPROBAR_ENTREGA_PC.ps1`, incluidos sus 29 checksums documentados.
- Resultado de origen: `metadata`, `teeth_detections` con FDI, confianza, bbox, contorno de instancia y coordenadas de píxeles originales.
- Riesgos V12 conocidos: geometría/polígonos degenerados, valores no finitos, caja fuera de límites, deduplicación por FDI, contador de descartes, EXIF y lateralidad. Resolver en **copia de integración versionada** y con pruebas, sin modificar el paquete congelado. El modelo no diagnostica caries ni severidad.

### 1.2 YOLO11-Findings-V1 — hallazgos complementarios

Carpeta: `...\YOLO11-Findings\V29_A2_20261125`.

- Checkpoint: `modelo\best.pt`; **20.530.084 bytes**; **SHA-256:** `68ffd63c0e157ae8dceedb375a674d58f30789ee552b30fbe1ae92b77a522de5`.
- YOLO11s-Seg, 35 clases, `imgsz=640`, piloto final seleccionado candidato A, mejor época 12 de 15; contrato **v1.1.0**.
- Adaptador: `adaptador\adaptador_yolo11_findings.py`; clase `YOLO11FindingsAdapter`, métodos `load_model`, `predict`, `predict_image`, `unload`.
- Configuración: `configuracion\configuracion_inferencia_v29_a2.json`; confianza 0.30, NMS IoU 0.70, max_det 300. No ajustar con Test.
- Catálogo inmutable: `configuracion\catalogo_35_clases.json`; **respetar IDs, orden y etiquetas incluso con errores ortográficos históricos**. Usar el catálogo español solo en presentación. Distinguir estructuras anatómicas, restauraciones, alteraciones y hallazgos potencialmente patológicos; no denominar enfermedad a todo hallazgo.
- Contratos: `contratos\contrato_entrada_v1_1.schema.json`, `contratos\contrato_salida_v1_1.schema.json`. Entrada: panorámica completa anonimizada; salida: cajas, polígonos, scores, grupo semántico y estado de procesamiento en píxeles originales.
- No tiene Test independiente acreditado; seis clases carecen de ejemplos positivos en Validation. Un modelo de hallazgos complementarios **no sustituye** la detección focal de caries.

### 1.3 YOLO11-Caries — localización de caries sospechosas

Carpeta: `...\YOLO11-Caries\VERSION_FINAL_A0_20261121`.

- Checkpoint: `modelo\best.pt`; **19.263.194 bytes**; **SHA-256:** `193e65bc076ccfd63f0cd4c5e990e57aabf0407f442ac4db472511ebae5d88af`.
- YOLO11s, detección de objetos, V26.1; mejor época 51, 81/200 épocas ejecutadas; `imgsz=1024`.
- Adaptador: `adaptador\caries_adapter.py`; clase `CariesInferenceAdapter`; método `predict(image_input, operating_point, confidence_threshold, nms_iou_threshold, request_id)` conforme a su firma efectiva.
- Configuración: `configuracion\model_config.json`, `configuracion\input.schema.json`, `configuracion\output.schema.json`, `MANIFIESTO_INSTALACION.json`.
- Una clase original `0: item`, con significado contractual `suspected_caries`. **No asumir que `item` es otra clase ni renumerar el entrenamiento**.
- Entrada: panorámica completa, sin necesidad de ROI de Tooth. Conservar preprocesamiento Ultralytics `imgsz=1024` y transformaciones originales; comprobar rutas RGB/BGR y 16 bits.
- Punto operativo `canonical`: confianza 0.30, NMS 0.45; `screening`: 0.25, NMS 0.50. Conservar la política versionada y distinguir calibración exploratoria de evidencia clínica.
- Salida: detecciones candidatas con cajas `bbox_xyxy_pixels`, `confidence`, identificación de modelo y posible asociación FDI; asociación dental debe derivarse de Tooth y no inventarse por orden visual.

### 1.4 Attention U-Net — segmentación binaria de posibles lesiones

Carpeta del paquete: `...\Attention-UNet`; ZIP `DENTISCAN_ATTENTION_UNET_MODELO_FINAL_INTEGRACION.zip`.

- ZIP documentado: **SHA-256** `15f4ef32ef18f1a846819127f53cf5423dc302782c3c146ab0ab65894cdaaf45`.
- Checkpoint dentro del paquete: `models\exp3_2_best.pt`; **22.118.451 bytes**; **SHA-256:** `4b0eda99edd3193bb684ca3da3cebdef1a15866a6d5b25eff2637053e8bd8a3f`.
- Versión de modelo **V31 / EXP3.2 / SEED42**, mejor época 57 de 77; arquitectura `AttentionUNet(in_channels=1, base_channels=16)`, 1.833.613 parámetros.
- Código y contratos: `inference\attention_unet.py`, `inference\letterbox_transforms.py`, `inference\inference_attention_unet.py`, `inference\postprocess_coordinates.py`, `integration\adapter.py`, `integration\input_schema.json`, `integration\output_schema.json`, `config\model_config.json`.
- `AttentionUNetIntegrationAdapter.process_request(payload)`; entrada grayscale L 640×640 con letterbox bilineal, padding negro, tensor de un canal float32 [0,1]; salida logits → sigmoid → **máscara binaria con `probability > 0.50`**. FP32. Nada de ImageNet, CLAHE extra, AMP, TTA o umbrales nuevos.
- Máscaras ROI en RLE `row_major_start_zero` o PNG; transformación inversa con eliminación de padding, NEAREST para máscara binaria y reubicación en la panorámica original según el ROI documentado. La máscara ROI **NO** es una máscara de tamaño panorámico sin reproyección.
- `OK`, `EMPTY_PREDICTION`, `ERROR` deben mapearse sin convertir vacío en ausencia clínica de caries. Si Caries detectó una lesión y Attention no segmentó, conservar la candidata de Caries con discrepancia documentada.
- La estrategia exacta para extraer ROI debe justificarse frente al entrenamiento y verificarse con Tooth/Caries. No asumir que una panorámica completa y un recorte focal tienen rendimiento equivalente.
- Métricas del paquete: Macro Dice TEST_342 ~0.504 y Macro IoU ~0.392; rendimiento limitado, especialmente en regiones pequeñas. No repetir ni usar TEST_342 para optimizar integración o umbrales. No equivale a diagnóstico clínico.

### 1.5 EfficientNet-B0 — clasificación D0–D4 sobre ROI validado

Carpeta: `...\EfficientNet-B0\VERSION_A3_2_INTEGRACION_20261122`.

- Paquete `DENTISCAN_EFFICIENTNET_B0_INTEGRACION_A3_2.zip`; SHA del paquete documentado `9177b14c50bc9e6061c0691be4ae70ce94ee97a89b01e5a10c2ce27f4883e12d`.
- Checkpoint: `modelo\best.pt`; **48.648.331 bytes**; **SHA-256:** `6554f71223d0438d4c4f908e66eca2e2a89fe7125fda38f7a46c83bb380c1adc`.
- Experimento C; EfficientNet-B0, clases **D0,D1,D2,D3,D4** con índices 0–4; mejor época 76 de 200. **No usar un checkpoint de Exp B ni pesos genéricos ImageNet como sustitutos.**
- Adaptador: `adaptador\efficientnet_adapter.py`; clase `EfficientNetB0SeverityAdapter`; `predict(image_bytes, metadata=None, trusted_context=None)`. Contexto confiable `VerifiedRoiContext`, emitido **solo por backend**, nunca certificado por Flutter.
- Entrada: **ROI dental válido y trazable**; RGB, tamaño transformado con `LetterboxResize(224, fill=0)`, ToTensor y Normalize ImageNet `mean=(0.485,0.456,0.406)`, `std=(0.229,0.224,0.225)`. Salida logits, Softmax, argmax D0–D4; confianza NO calibrada clínicamente.
- **BLOQUEO DE INTEGRACIÓN CRÍTICO A INVESTIGAR**: el paquete A3.2 admite identificadores `source_pipeline` tales como `YOLO11_FINDINGS_ROI` y `SEGMENTATION_PIPELINE`. El candidato ROI de YOLO11-Caries o Tooth podría **NO** coincidir con ese origen ni con la distribución de recortes de entrenamiento. Verificar el manifiesto de entrenamiento `02_MANIFIESTO_CANDIDATOS_APTOS_SUPERGRUPOS_RESTAURADOS_V1.csv` y el adaptador real. **PROHIBIDO etiquetar un ROI de Caries como `YOLO11_FINDINGS_ROI` para eludir validación.** Si no se demuestra compatibilidad semántica, geométrica y de distribución de entrada, dejar clasificación oficial `UNAVAILABLE/REVIEW_REQUIRED` y registrar un bloqueo verificable. Solo resolver con adaptador puente de procedencia auténtica o nueva versión de contrato legítimamente documentada; no alterar A3.2 congelado.
- Precisión VAL ~87.40%, pero recall D1 ~40.00%; NO presentar la clasificación como diagnóstico definitivo ni mapear D0–D4 a ICDAS certificado. No etiquetar un error o falta de ROI como D0.

**Regla de integridad transversal:** calcula cada SHA-256 sobre el archivo real y compara con el valor documentado. Confirma existencia, tamaño, arquitectura, carga, clases, esquema y dependencias. Si no coincide, deja el componente en `BLOCKED_INTEGRITY`, no reemplaces el peso arbitrariamente y no declares el resultado como oficial. Identifica los hashes como valores documentales hasta verificarlos localmente.

## 2. AUDITORÍA DEL REPOSITORIO Y CONTRATOS EFECTIVOS

Antes de editar, inventaría con ruta y referencia de código: backend/gateway/ai_service, routers FastAPI, procesos asíncronos, Docker si existe, mecanismos de auth, base de datos/migraciones, almacenamiento anonimizado, modelos legacy y activos, pipelines de IA, flujo O-007 → O-053 → O-058 → O-006, visor y overlays, clínica, plan versionado, PDF, historial y pantallas del paciente.

Como pistas históricas, inspecciona la existencia real de `PanoramicRadiographPipeline`, `backend\ai_service\main.py`, `IA\DENTISCAN_AI_HANDOFF_LAPTOP_TO_PC_v1\inference\panoramic\panoramic_pipeline.py`, `ToothLesionAssociationService`, `POST /api/v1/panoramic/analyze`, `radiograph_repository.dart`, `o032_ai_panoramic_viewer_screen.dart` y `PanoramicOverlayPainter`. No supongas rutas ni métodos vigentes sin encontrarlos.

Entrega una matriz interna **modelo oficial → pesos → adaptador nativo → preprocesamiento → salida → traductor → contrato agregado existente → persistencia → widgets consumidores**. También **legacy → modelo oficial sustituto → posibilidad de reversión**. Preserva cambios no confirmados del usuario; prohíbo `git reset --hard`, limpieza destructiva, renombrados indiscriminados y cambios de rama que sobrescriban trabajo. Respalda migraciones y archivos que vayas a tocar; no copies datos clínicos identificables a entregables.

Verifica la disponibilidad real del hardware. La RTX 4070 de 12 GB, i9-12900F y 48 GB son referencias de documentos de entrenamiento, no garantías del equipo que ejecutará el backend actual. Confirma entorno y CUDA con comandos reales y fija dependencias compatibles; algunos manifiestos consignan versiones que deben comprobarse antes de instalarlas. No actualices Python/PyTorch/Torchvision/Ultralytics globalmente ni rompas otros modelos. Usa aislamiento/worker solo si lo exige la compatibilidad. No desarmes el orquestador de entrenamiento ni interfieras con procesos de GPU activos.

## 3. DISEÑO DE UN PIPELINE UNIFICADO — SIN FUSIONAR EVIDENCIAS INDEBIDAMENTE

El backend debe procesar un **raster panorámico de referencia común**, derivado de la imagen autorizada y anonimizada. Registra dimensiones reales, espacio de coordenadas, orientación, transforms, hash del raster, `study_id`, `radiograph_id`, `analysis_run_id`, instante y solicitante autorizado.

La arquitectura lógica deseada, condicionada por los contratos verificados, es:

```text
Radiografía panorámica autorizada y anonimizada
        │
        ├─ YOLO11-Tooth (640) ───── piezas FDI + bbox + polígonos
        ├─ YOLO11-Findings (640) ── hallazgos complementarios + máscaras
        └─ YOLO11-Caries (1024) ── lesiones candidatas + bbox
                                      │
                       Asociación espacial trazable con Tooth
                                      │
                        ROI(s) validadas geométricamente
                              │                  │
                   Attention U-Net         EfficientNet-B0
                    máscara binaria        D0–D4 solo si ROI
                     de posible lesión     y procedencia cumplen A3.2
                              │                  │
                              └─────────┬────────┘
                                        │
                        Consolidación NO destructiva
                                        │
                         revisión por odontólogo
                                        │
                    resultados clínicos y planes versionados
```

Este esquema es una **hipótesis de orquestación**, no una declaración de que todos los contratos ya coinciden. Valida qué modelos pueden correr en paralelo, cuándo es necesario un ROI, si el ROI debe ser de diente o lesión, su relación con el conjunto de entrenamiento, límites, padding y transformaciones. El origen del ROI de EfficientNet es condición de activación, no un campo que pueda falsificarse. Si Attention o EfficientNet no puede ejecutarse, conserva predicciones auténticas de los otros componentes, indica `PARTIAL` y justifica qué falta; no inventes máscara, FDI, D0 ni diagnóstico.

**No hacer NMS entre resultados de modelos distintos**. Mantener predicciones originales por modelo y referencias cruzadas cuando correspondan. No fusionar dos patologías por cercanía. No contar dos veces un mismo episodio clínico por coincidencia aparente. Lesiones interproximales pueden estar asociadas a varios dientes; manejar `null`, uno o varios FDI según contrato. Ni una máscara vacía ni una ausencia de predicción prueban que no haya enfermedad.

Respetar los espacios geométricos: raster original → letterbox de cada modelo → resultado original por adaptador → ROI real → reproyección panorámica → `BoxFit.contain`/zoom/pan en Flutter. Documentar exactamente una inversión de transformaciones (evitar aplicar doble inverse letterbox), y prueba con imágenes rectangulares, diferentes dimensiones y orientación. No reflejar lateralidad dental por conveniencia.

## 4. TRADUCTORES, ERRORES Y RESULTADO AGREGADO

Reutiliza interfaces y rutas actualmente funcionales de FastAPI/Flutter. Define adaptadores de borde para transformar el JSON nativo de cada paquete a un contrato **agregado versionado** compatible con el contrato público previo. Conserva la salida cruda o referencia inmutable y un mapa de transformaciones/identificadores.

Conserva por modelo: `model_id`, versión del paquete, `checkpoint_sha256`, versión del contrato, configuración y umbrales efectivos, duración, dispositivo, estado, entradas autorizadas, IDs de detecciones, geometría, scores, limitaciones y advertencias.

Estados separados y no ambiguos: `NOT_RUN`, `RUNNING`, `SUCCESS`, `EMPTY`, `PARTIAL`, `FAILED`, `UNAVAILABLE`, `BLOCKED_INTEGRITY`, `BLOCKED_PROVENANCE`, o mapearlos al sistema real sin perder estas distinciones. No tratar un fallo como “sin lesiones”. Estado clínico independiente: `PENDING_REVIEW`, `CONFIRMED`, `CORRECTED`, `REJECTED` o sus equivalentes verificados en el proyecto. Nunca declarar aprobado por el mero éxito de inferencia.

Endpoint existente de análisis panorámico si sigue vigente; no duplicar auth, persistencia o procesamiento creando rutas incompatibles. Controlar acceso de odontólogo al paciente/estudio, límites de archivos, payload, timeout, workers y tareas. No exponer rutas del servidor, secretos o imágenes en logs públicos. `torch.load(weights_only=False)` solo para los pesos locales confiables verificados, nunca para archivos arbitrarios de clientes.

## 5. PERSISTENCIA, REINTENTOS Y VERSIONES

Inspecciona la base de datos y ORM existentes. No recrear esquemas ni asumir nombres de tablas. Propón cambios solo si falta capacidad real; migraciones aditivas, respaldadas, ensayadas en QA y reversibles.

Preserva relaciones: **paciente → estudio → radiografía → ejecución independiente del análisis → ejecuciones de cada modelo → predicciones inmutables → revisión odontológica separada → resultado validado → plan clínico correspondiente y sus versiones**. Una nueva solicitud de análisis de la misma imagen crea un nuevo `analysis_run_id`, independientemente de su hash; un reintento técnico de la MISMA solicitud utiliza idempotency key y no debe duplicar ejecuciones ni pagos. No mezclar resultados de estudios distintos ni alterar versiones históricas de presupuesto.

Distinguir clínicamente entre lo que la IA propuso, lo que el odontólogo confirmó, lo que el paciente aceptó y lo que realmente se pagó. Nunca autopoblar tratamientos desde D1–D4 sin acción del odontólogo. No modificar pagos, órdenes clínicas, citas, membresías o chat salvo para reparar una incompatibilidad demostrada por pruebas.

## 6. FLUJO REAL EN LA APP Y SINCRONIZACIÓN DE ANÁLISIS

Conservar el flujo existente del odontólogo: O-007 subir radiografía, O-053 protección/anonimización, O-058 procesamiento, O-006 visor de hallazgos, revisión/corrección profesional y generación de plan. En el sistema ya se trabajó para que **después de «Continuar al Análisis IA» la app pueda regresar al dashboard** y el caso se muestre **«Analizando Radiografía (IA)»** mientras el backend ejecuta. Cuando el trabajo termina efectivamente, el estado debe actualizarse **sin exigir que el odontólogo abra primero la pantalla de análisis**, a **«Confirmación de Diagnóstico»** (o estado equivalente comprobado), con notificación y navegación válidas. No activar automáticamente el visor de diagnóstico como sustituto de la pantalla principal ni mostrar éxito antes de la finalización real de los cinco componentes requeridos. Si la ejecución concluye parcialmente, mostrar estado parcial y necesidad de revisión sin falsear resultados.

Deben continuar funcionando carga de archivos reales, vista panorámica real (no imagen sintética), capas seleccionables y alineadas, zoom/traslación, selección FDI, hallazgos, revisión odontológica, planes/presupuestos versionados, expediente, PDF, notificaciones, modalidades paciente/odontólogo, 3D y el tema visual por cuenta. La selección/confirmación clínica sigue siendo humana. No rediseñar interfaces para resolver problemas de IA.

Consultar los diseños y flujos de la aplicación en Figma, archivo TP1-FIGMA, página EXPORTACIONES. Trabajar exclusivamente en modo lectura y visualización. No crear, editar, mover ni eliminar elementos en Figma.

## 7. PRUEBAS OBLIGATORIAS Y BLOQUEOS

Ejecutar pruebas automáticas y de extremo a extremo; ningún `PASS` sin comando, log, salida y evidencia reales. Incluir al menos:

1. Integridad de **los cinco pesos oficiales** y archivos auxiliares; carga correcta de los 5 adaptadores, configuración, orden de clases y versiones; rechazo explícito de hash incorrecto.
2. Inferencia individual con imágenes técnicas sintéticas y muestras clínicas **autorizadas fuera de Test reservado**; tipos PNG/JPG, escala de grises, RGB, distintos tamaños, EXIF, corruptos, vacíos y dimensiones extremas. Usar datos sintéticos para validar software, no para reclamar eficacia científica.
3. Contratos y estados exactos: Tooth 32 FDI y polígonos; Findings 35 clases y máscaras; Caries `suspected_caries` y bbox a resolución 1024; Attention máscara ROI RLE y umbral estrictamente `>0.50`; EfficientNet 5 clases D0–D4 y `VerifiedRoiContext` real.
4. **Prueba de procedencia EfficientNet**: ROI originado legítimamente del detector elegido, coincide con el protocolo del entrenamiento y tiene hash, estudio y FDI coherentes. Prueba negativa para ROI falso o etiquetado con identificador de `source_pipeline` incorrecto; el sistema debe rechazarlo, no simular clasificación. Si falta compatibilidad, mantener clasificación bloqueada y reportar por qué.
5. Pruebas de geometría y transformación desde detecciones individuales hasta píxeles originales, ROI, máscara reproyectada y overlays del visor Flutter con zoom, pan y lateralidad FDI.
6. Múltiples lesiones, hallazgos superpuestos, ambigüedad de FDI, dientes ausentes/no detectados, segmentos vacíos, desacuerdos, fallo de un modelo y estado global parcial.
7. Persistencia auditada, dos solicitudes de análisis independientes para la misma radiografía, reintentos idempotentes, registro de cinco versiones/checkpoints por análisis, predicción cruda versus corrección profesional, trazabilidad con planes y presupuestos anteriores.
8. Seguridad: auth, autorización por recurso y clínica, carga de archivos, path traversal, límites, fugas de rutas y PHI, errores 401/403/4xx/5xx, concurrencia, almacenamiento.
9. Benchmarks REALES en el entorno de servicio: latencia cold/warm por modelo, carga, CPU/GPU, p50/p95, RAM/VRAM y costo extremo a extremo. No atribuir a DentiScan métricas históricas de entrenamiento.
10. Regresión de backend y Flutter; lectura/edición odontológica, dashboard, carga, procesamiento, visor, plan, pagos, chat, notificaciones, historiales; no cambiar los flujos ya funcionales.
11. APK debug, si corresponde, e instalación/verificación **solo en `emulator-5554`**, comprobando primero que existe; no arrancar otros emuladores ni utilizar el dispositivo físico conectado. No escribir credenciales QA en código, pruebas ni informes.
12. Ensayo de **rollback** y desactivación del proveedor oficial sin pérdida de datos o atribución errónea de predicciones.

Matriz de resultados por prueba: `PASS`, `FAIL`, `SKIPPED`, `BLOCKED`, `NOT_RUN`, con evidencia y motivo. No utilizar Test para calibración ni mejorar umbrales. Mantener constancia de limitaciones científicas: Findings sin Test independiente, Attention U-Net Dice macro cercano a 0,50, EfficientNet D1 recall 40%, Tooth sin independencia por paciente acreditada. No presentar estas métricas como validación clínica externa.

## 8. ACTIVACIÓN GLOBAL, CONFIGURACIÓN Y ROLLBACK

Implementar un mecanismo explícito y auditable de proveedor/versionado: legado identificado versus oficial por componente. Preparar y probar primero en QA/staging. **No activar públicamente como pipeline oficial de cinco IA si alguno está pendiente, bloqueado, no probado o utiliza pesos falsos**. Si cuatro funcionan y el quinto está bloqueado, entregar integración parcial técnicamente útil con su estado preciso, sin fingir el resultado quinto ni publicar un análisis “5/5 completo”. Registro de selección, versiones, hashes, migración y rollback. Cualquier cambio de runtime oficial afecta solo futuras ejecuciones, no reescribe análisis históricos.

La función de clasificar severidad oficial debe quedar claramente marcada como **no disponible** hasta resolver legítimamente la procedencia y representatividad del ROI de EfficientNet. No resolver un bloqueo científico o de integridad falseando metadatos. El modo respaldo solo puede utilizarse mediante política explícita, etiquetando origen/versión reales y sin confundir con modelo oficial.

## 9. ARCHIVOS E INFORME FINAL

Crear en `C:\Project\Proyecto_de_tesis_TP1\docs` un informe maestro, por ejemplo `INFORME_TECNICO_INTEGRACION_CONJUNTA_5_IA_DENTISCAN.md`, y una carpeta organizada de evidencias no sensibles. Incluir:

- Inventario antes/después, rutas y archivos efectivamente verificados; hashes esperados y calculados.
- Tabla de diferencias de dependencias y compatibilidad; elección real de CUDA/CPU y workers.
- Matriz de los cinco contratos nativos y contrato FastAPI agregado.
- Análisis de ROI y su procedencia; **decisión explícita sobre compatibilidad de EfficientNet** basada en archivo original del entrenamiento y código del adaptador, no suposiciones.
- Diseño de la orquestación real y dependencias/rangos de concurrencia.
- Mapas de componentes Flutter y endpoints; lista exacta de archivos modificados.
- Migraciones y verificaciones de base de datos, sin perder historial.
- Tests y resultados reales, logs, capturas sin datos personales, benchmarks y limitaciones.
- Evidencia de ejecución desde carga panorámica hasta resultados revisables y almacenamiento; imágenes reales autorizadas y sin overlays ficticios.
- Lista de modelos oficiales implementados, probados, activados y bloqueados con estado individual.
- Plan de reversión y procedimiento reproducible de inicio del sistema.
- Problemas descubiertos y pendientes, con acciones necesarias, sin esconderlos.

Si el formato de entrega local ya establece una carpeta bajo `...\ENTREGA A CHAT GPT\NUEVO formato de envio`, **respeta la organización existente y crea un nuevo paquete de integración sin sobrescribir las entregas científicas congeladas**, sin copiar innecesariamente datasets, bases de datos, credenciales ni información identificable.

## 10. REGLAS ABSOLUTAS

- NO reentrenar ningún modelo. NO tocar Train/Validation/Test oficiales para reoptimización o calibración.
- NO cambiar checkpoints, hash, arquitectura, clases, normalización, umbrales congelados ni evidencia científica.
- NO usar datos sintéticos para fingir diagnóstico ni para reportar exactitud científica.
- NO editar Figma. NO rehacer ni rediseñar DentiScan.
- NO sobrescribir trabajo no confirmado, reiniciar ni destruir bases de datos, borrar versiones clínicas, eliminar checkpoints legacy ni alterar presupuestos/pagos reales.
- NO instalar librerías en entornos globales sin justificación; NO prometer capacidad GPU sin medición.
- NO simular que cinco IA funcionan cuando alguna no está conectada; NO ocultar una IA provisional como oficial.
- NO presentar resultados de IA pendientes como hallazgos confirmados ni prescribir tratamientos automáticamente.
- NO usar el `source_pipeline` equivocado para aprobar un ROI de EfficientNet.
- NO ejecutar operaciones sobre el dispositivo físico; limitar los tests de Android a `emulator-5554`.
- NO detener toda la tarea tras una simple planificación si las fases restantes son implementables y seguras.

**RESULTADO EXIGIDO:** una única integración técnica **real y trazable** de los modelos oficiales Tooth V12, Findings V29 A2, Caries V26.1, Attention U-Net V31 y EfficientNet-B0 A3.2 dentro de la aplicación y backend actuales, con medidas de seguridad, compatibilidad, pruebas y rollback. Implementa los cinco componentes y todas las fases compatibles de forma coordinada, pero habilita cada componente y el pipeline global únicamente cuando estén objetivamente verificados. Cuando algo esté bloqueado, deja el resto estable y especifica el bloqueo con evidencia; nunca declares una integración clínica completa sin haberla conseguido.
