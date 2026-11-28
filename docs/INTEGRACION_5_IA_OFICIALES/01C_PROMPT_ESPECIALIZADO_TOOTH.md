# ANTIGRAVITY — IMPLEMENTACIÓN CONTROLADA DEL MODELO OFICIAL YOLO11-TOOTH EN DENTISCAN

## Mandato

Integra el componente **`YOLO11-Tooth — MODELO_OFICIAL_DENTISCAN`** en el sistema real de DentiScan, con backend FastAPI, Flutter y su base de datos EXISTENTE. Este modelo sirve para **segmentar, localizar y numerar 32 dientes permanentes FDI** sobre radiografías panorámicas; NO diagnostica caries ni severidad.

**Ya autorizo iniciar la implementación técnica coordinada**, pero NO se permite reemplazar ciegamente la infraestructura existente ni activarlo para pacientes reales sin superar los criterios de aceptación. Los otros cuatro modelos serán integrados mediante sus propias fichas oficiales; no sustituir ni modificar sus checkpoints en esta tarea. Evita romper flujos ya operativos. Trabaja primero con inventario y respaldo, luego cambios versionados y pruebas; si hay un bloqueo crítico documenta el bloqueo y detén la activación, sin inventar un resultado exitoso.

## Rutas

Repositorio principal:

```text
C:\Project\Proyecto_de_tesis_TP1
```

Entrega congelada y verificada de Tooth:

```text
C:\Project\data set\ENTRENAMIETNO V2\ENVIO A PC\ENTREGA A CHAT GPT\1.ENVIO PARA LA APLICACION\YOLO11-Tooth\V12_A0_20261119
```

Archivos clave:

```text
modelo\best.pt
adaptador\ADAPTADOR_INFERENCIA_V12.py
adaptador\CONTRATO_INFERENCIA_V12.json
adaptador\dependencias_v12.txt
documentacion\MAPEO_INDICES_FDI.json
documentacion\GUIA_INTEGRACION_DENTISCAN.md
documentacion\OBSERVACIONES_ADAPTADOR_V12.md
scripts\COMPROBAR_ENTREGA_PC.ps1
MANIFIESTO_INSTALACION.json
```

Checkpoint `best.pt`: **20.522.404 bytes**, **época 36**, SHA-256 obligatorio:

```text
26c1b4b13c48539e4ee11cea5d7e0fb9b69ec175212590ab934195ae7aaad587
```

Arquitectura **YOLO11s-Seg**, 32 clases; inferencia oficial del adaptador a `imgsz=640`, `conf_threshold=0.25` de referencia. El entrenamiento concluyó a 76/200 épocas por early stopping. No usar `last.pt` ni checkpoints anteriores para la ruta oficial.

## FASE 0 — Auditoría de compatibilidad obligatoria ANTES DE ESCRIBIR

1. Comprueba si la rama de trabajo contiene cambios sin confirmar; preserva el estado de los archivos, ofrece y prepara restauración/rollback. No sobrescribas ni revivas código antiguo accidentalmente.
2. Verifica los 29/29 hashes del paquete con `scripts\COMPROBAR_ENTREGA_PC.ps1` y el SHA-256 exacto del `best.pt`. Si algo falla, detener incorporación.
3. Verifica que el `best.pt` se carga como tarea `segment`, que hay exactamente 32 clases, y compara `model.names` índice por índice con `documentacion\MAPEO_INDICES_FDI.json`.
4. Verifica Python, PyTorch, Ultralytics, CUDA y dependencias realmente instaladas en el entorno que ejecutará FastAPI. No instalar dependencias globalmente ni romper los otros modelos. Los mínimos documentados son Python≥3.10, torch≥2.0, ultralytics≥8.3, jsonschema≥4.20, Pillow≥10 y numpy≥1.24; congelar **versiones realmente probadas**, no inventarlas.
5. Inspecciona (sin suponer que siguen vigentes): `backend\ai_service\main.py`, `IA\DENTISCAN_AI_HANDOFF_LAPTOP_TO_PC_v1\inference\panoramic\panoramic_pipeline.py`, componentes de asociación anatómica, `radiograph_repository.dart`, `o032_ai_panoramic_viewer_screen.dart`, `PanoramicOverlayPainter` y el contrato general `dentist_panoramic_schema.json` si existe.
6. Localiza qué checkpoint provisional de Tooth se utiliza realmente. Históricamente se reportó `best_yolo11_tooth_fdi.pt` (solo cajas, `imgsz=1024`); **confirma ruta real, consumidor y comportamiento**. No borrarlo: debe quedar como respaldo identificable y opción explícita de rollback, no como sustitución silenciosa del oficial.
7. Inspecciona la **base de datos real**: motor, ORM, esquemas, entidades, claves, migraciones, relaciones clínicas, estados de análisis, auditoría, planes y versiones. No asumir tablas ni crear una base de datos nueva; entregar el mapa de trazabilidad previo a cambios.
8. Inspecciona los diseños/flows de `TP1-FIGMA`, página `EXPORTACIONES`, exclusivamente en modo lectura; no modificar Figma ni rediseñar pantallas existentes.
9. Revisa las fichas oficiales disponibles de otros cuatro modelos antes de decidir la orquestación global. Si no están todas presentes, limitar la tarea a Tooth mediante una interfaz preparada para integrarse con ellas.

## FASE 1 — Adaptación específica de YOLO11-Tooth

La clase real es `DentiScanToothAdapterV12`. Su firma comprobada es:

```python
def segment_teeth(
    self,
    image_path: str | Path,
    conf_threshold: float = 0.25,
    orientation: str = "unknown",
    device: str = "cpu",
    geometric_tolerance_px: float = 2.5,
) -> dict:
    ...
```

Constructor:

```python
DentiScanToothAdapterV12(checkpoint_path, expected_sha256=..., schema_path=..., session_secret=None)
```

**PROHIBIDO** llamar a `infer(img_bgr, ...)`: esa interfaz no existe en V12.

- Cargar una vez por worker controlado; manejar multiproceso/concurrencia y consumo real de GPU RTX 4070 12 GB junto a otros modelos. Preferir cola/semaforo/serialización frente a cargas redundantes; medir y no suponer VRAM disponible.
- Reutilizar la subida de radiografías actual. Si el pipeline entrega `numpy.ndarray`, crear un **puente explícito** a archivo temporal seguro después de validación, con permisos restrictivos y eliminación conforme a política. No modificar el adaptador histórico para simular que admite arrays.
- Admitir JPEG/PNG autorizados y orientación controlada. Si existe DICOM, utilizar el proceso real de conversión validado antes del adaptador; no asumir soporte DICOM nativo. **No invertir/rotar** automáticamente para forzar lateralidad FDI.
- Garantizar imagen, coordenadas, tamaño original y transformaciones coherentes entre modelo, backend, persistencia y Flutter.
- Invocar `segment_teeth(..., imgsz interno 640)` con dispositivo explícito verificado (`cuda:0` o `cpu`) y preservar `conf_threshold=0.25` salvo criterio documentado y aprobado. No usar Test para afinarlo.
- Inspeccionar y resolver en **copia versionada del adaptador para integración**, sin tocar entrega V12 congelada, las observaciones documentadas: infracuento de duplicados descartados, vértices no finitos, clamping demasiado permisivo, polígonos geométricamente inválidos, orientación EXIF, deduplicación por FDI y ejemplo sintético con área incorrecta. Cualquier corrección debe llevar pruebas unitarias y registro de diferencias. Un esquema JSON válido NO demuestra por sí solo geometría válida.
- Mantener máxima una predicción por clase FDI en respuesta oficial V12 solo según su política actual; registrar cuando haya duplicados e impedir decisiones clínicas automáticas basadas en descartes.

### Mapeo FDI invariable

```text
0..7=11,12,13,14,15,16,17,18
8..15=21,22,23,24,25,26,27,28
16..23=31,32,33,34,35,36,37,38
24..31=41,42,43,44,45,46,47,48
```

La lateralidad corresponde al paciente. Nunca marcar una pieza como ausente o extraída porque no se detectó.

## FASE 2 — Interoperabilidad y API existentes

- Priorizar extender **`POST /api/v1/panoramic/analyze`**, si la inspección confirma que es el endpoint vigente. Evitar introducir endpoints o pipelines paralelos que dupliquen lógica de consentimiento, autenticación, asociación, persistencia y errores. Un endpoint Tooth adicional solo con justificación y compatibilidad demostradas.
- Definir capa traductora `respuesta V12 → contrato panorámico existente` sin romper consumidores Flutter. Conservar payload crudo y geometría original junto a campos normalizados que necesite el visor; documentar pérdida de precisión o cambios de unidades.
- **Campos exactos originales V12:** raíz `{metadata, teeth_detections}`; `metadata` incluye `model_name`, `model_version`, `model_sha256`, `image_id`, `image_width_px`, `image_height_px`, `coordinate_units`, `orientation`, `clinical_scope`, `periapical_compatibility_certified`, `bitewing_compatibility_certified`, `patient_independence_certified`, `device_used`, `inference_time_ms`, `total_teeth_detected`, `discarded_detections_count`, `geometric_tolerance_px`, `duplicate_teeth_found`. Detección incluye `instance_id`, `fdi_code`, `fdi_quadrant`, `anatomical_description`, `confidence`, `bounding_box_px`, `polygon_contour_px`, `polygon_area_px2`, `bbox_polygon_consistent`, `fdi_quadrant_consistent`.
- `coordinate_units="original_image_pixels"`; cajas `{x_min,y_min,x_max,y_max}` y polígonos `[[x,y],...]`. Asegurar `BoxFit.contain`, zoom, pan, transformación y hit testing sobre el mismo raster de la inferencia. No mezclar coordenadas 640/768/1024 con píxeles originales.
- Conservar texto original de versión en JSON V12 (`model_version="V12-Production-Ready"`) para no romper su esquema `const`. Registrar estado **`MODELO_OFICIAL_DENTISCAN`**, versión de artefacto y activación aparte en el registro del backend. Nombre `Production-Ready` **no es certificación clínica**.
- Permitir interoperar con asociaciones Tooth↔Caries↔lesión/ROI y Findings; Attention U-Net segmenta lesiones en su ROI, NO la máscara dental de Tooth; EfficientNet-B0 solo aporta severidad si su contrato/validación lo permite. No inventar contratos de los cuatro restantes.
- Cuando cualquier modelo no pueda ejecutarse, devolver un estado distinguible y no fingir detecciones oficiales mediante un checkpoint provisional. Si se usa el respaldo por política explícita, etiquetarlo con nombre/hash/versión reales; no fusionar silenciosamente resultados de modelos distintos.
- Controlar errores HTTP, timeouts, permisos, tamaño/tipo de entrada, concurrencia y rutas; no filtrar datos personales ni filesystem al cliente.

## FASE 3 — Base de datos y trazabilidad clínica

**Inspeccionar el esquema antes de migrar; reutilizar servicios/entidades existentes.** Construir migraciones aditivas solamente si faltan campos necesarios, con ensayo y rollback sobre una base de QA con datos desidentificados. No borrar/reescribir información histórica, migrar a ciegas ni borrar modelos provisionales.

Garantizar mediante las entidades actuales o extensiones mínimas estas relaciones:

```text
paciente / estudio radiográfico
    └─ ejecución de análisis (ID único por intento, incluso misma imagen)
         ├─ ejecución de modelo (nombre, versión, SHA, parámetros, estado, tiempo)
         ├─ predicciones originales (FDI, bbox, polígono, coordenadas, confianza, descartes)
         ├─ asociación con lesión/hallazgo y modelo fuente cuando exista
         └─ revisión odontológica (aceptada / corregida / rechazada + usuario/fecha/razón)
                └─ resultado clínico confirmado / odontograma / planes versionados
```

- Mantener la predicción automática **inmutable** y persistir aparte las correcciones humanas con auditoría; el informe final y el odontograma deben distinguir IA propuesta de validación profesional.
- Registrar versión y checksum del modelo **por ejecución**. No usar `metadata.image_id` aleatorio de V12 como PK de paciente/estudio/análisis; el backend usa su `analysis_id` seguro y autorizado.
- Al reprocesar la misma radiografía crear otra ejecución. No sobrescribir diagnósticos, historial, planes ni presupuestos de versiones previas.
- Si una pieza no se detecta, persistir ausencia de predicción, no ausencia clínica. Dejar asociación de lesión a FDI como pendiente cuando sea ambigua.
- Proteger imagen, geometría y datos del estudio con autenticación por rol y recursos, privacidad, retención, logs sin PHI, acceso mínimo, cifrado y auditoría.

## FASE 4 — Flutter y flujos existentes

- Reutilizar `PanoramicOverlayPainter`, visor y odontograma actuales; NO rediseñar pantallas ni modificar Figma.
- Mostrar polígono de dientes y bbox sobre imagen bajo la misma transformacion `BoxFit.contain`; mantener superposiciones ya existentes de Caries, Findings y Attention U-Net, evitando confundir máscaras de dientes con máscaras de caries.
- El profesional puede seleccionar una pieza y verificar/corregir el código FDI. Toda salida inicia como sugerencia pendiente; no confirmar automáticamente.
- No cambiar contratos consumidos por pacientes ni filtrar hallazgos no aprobados a pantallas clínicas definitivas.
- Comprobar que el frontend no dibuja datos de un análisis anterior tras refresco, cambio de radiografía o regreso a pantalla.

## FASE 5 — Pruebas y activación por etapas

Realizar pruebas reales y documentar comandos, logs **sin datos clínicos sensibles**, resultados y evidencias:

1. Integridad 29/29, SHA exacto de `best.pt`, carga `segment` 32 clases y orden FDI.
2. Inferencia autorizada de imagen panorámica real de Validation y casos sintéticos; NO Test para ajustes ni calibración.
3. Contrato JSON completo, schema `Draft202012Validator`; detección vacía y resultados con dientes.
4. Imágenes de varios tamaños, JPEG/PNG válidos, EXIF orientado, giradas, casos de orientación incierta; entradas inválidas, archivos enormes, errores de lectura.
5. Máscaras ausentes, polígonos degenerados/autocruzados, NaNs/Infs, cajas invertidas/fuera de límites, contadores de descarte y deduplicación.
6. Asignación FDI de 32 clases, lateralidad radiográfica, piezas ausentes/impactadas, predicciones múltiples sin confundirlas con diagnóstico.
7. Transformación inversa a píxeles originales, bbox/polígono en `PanoramicOverlayPainter`, zoom, pan y toques sobre el odontograma.
8. Asociación Tooth↔Caries conservando coordenadas de la imagen base. Si otros modelos aún no están conectados, mocks etiquetados para pruebas técnicas, nunca resultados clínicos.
9. Endpoints existentes, autenticación 401/403, validación 400/413/422, 503 por peso inválido, timeouts y recuperación de errores.
10. Pruebas sobre base QA de persistencia, reprocesamiento con mismo `radiograph_id` y distintos `analysis_id`, versionado de revisión, rollback de migraciones y regresión del historial/planes/presupuestos.
11. Benchmarks reproducibles de latencia p50/p95, carga, VRAM/RAM reales en servicio IA con RTX 4070; no inferir tiempos end-to-end del reporte antiguo de V5.
12. Regresión funcional y visual del frontend existente y rutas del odontólogo/paciente; asegurar supervisión clínica obligatoria.
13. Ejercicio de rollback desde versión oficial en staging al modelo anterior etiquetado como provisonal, sin pérdida de datos.

**Activación:** feature flag/config de Tooth `off → staging → verificación integral → activación explícita`. No dejar el backup provisional actuando como oficial. Una vez estén las cinco fichas y pruebas cruzadas aprobadas, habilitar la integración conjunta. No activar diagnóstico automático ni uso autónomo.

## Prohibiciones

- NO reentrenar ni modificar `best.pt`, `last.pt`, datasets, etiquetas o resultados históricos.
- NO abrir Test para tuning ni usar imágenes/pacientes sin permiso.
- NO sobrescribir las entregas de los otros cuatro modelos ni alterar el orquestador de entrenamiento.
- NO reconstruir DentiScan, destruir la base de datos, reescribir servicios completos por conveniencia, crear pipelines aislados o romper contratos del frontend.
- NO introducir lógica que determine una ausencia dental o tratamiento sin confirmación profesional.
- NO modificar `TP1-FIGMA/EXPORTACIONES` (solo visualización).
- NO escribir secretos ni datos clínicos a repositorios, logs o entregables públicos.

## Informe y criterios de aceptación finales

Entregar un reporte técnico y un diff/inventario de cambios reales que incluya:

1. Mapas **ANTES/DESPUÉS** de modelos provisionales vs oficiales, con rutas, identificadores de servicio, versión, pesos y SHA.
2. Lista exacta de archivos de backend, adaptadores, configuración, migraciones de DB y Flutter creados/modificados y propósito de cada uno.
3. Verificación de hash y prueba de carga/inferencia de Tooth, pruebas de contrato, geometría y FDI con resultados **PASS/FAIL reales**.
4. Esquema DB efectivamente inspeccionado, migraciones, estado de persistencia y reversión.
5. Compatibilidad confirmada con el endpoint panorámico y pantalla/odontograma existentes; capturas técnicas no identificables de QA.
6. Demostración de dos análisis distintos sobre una misma radiografía, con IDs, predicción original, correcciones del odontólogo y trazabilidad correctos.
7. Latencias y memoria medidas (CPU/GPU) y estrategia de concurrencia; sin cifras estimadas presentadas como mediciones.
8. Riesgos V12 resueltos en copia de integración o problemas pendientes con bloqueo explícito.
9. Configuración y guía reproducible de despliegue, salud del servicio, entorno fijado, feature flag y rollback ensayado.
10. Estado final preciso: `INTEGRACION_TECNICA_EN_STAGING`, `PENDIENTE_INTEGRACION_CONJUNTA`, `INTEGRACION_VERIFICADA` o `BLOQUEADO_POR_FALLO`, según pruebas efectivas; nunca afirmar seguridad clínica sin estudio correspondiente.

**Empieza con auditoría real del repositorio y la base de datos; luego implementa incrementalmente Tooth.** No solicites rehacer pantallas que ya funcionan. Mantén accesible el sistema actual durante la transición y entrega evidencia de que lo has preservado.
