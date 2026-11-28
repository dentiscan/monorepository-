# DentiScan — Ficha técnica oficial de YOLO11-Tooth

**Fecha de preparación:** 26/11/2026  
**Responsabilidad:** exclusivamente YOLO11-Tooth.  
**Selección arquitectónica:** `MODELO_OFICIAL_DENTISCAN`.  
**Entrenamiento:** `ENTRENAMIENTO_FINALIZADO`.  
**Entrega técnica:** `LISTO_PARA_INTEGRACION_DENTISCAN` — a partir de la verificación anterior en el PC; requiere comprobación de integridad previa a activación.  
**Implementación de la versión oficial:** no verificada aún en el repositorio de la aplicación; las ejecuciones anteriores se hacían con modelos provisionales.

## 1. Finalidad exacta

YOLO11-Tooth detecta y segmenta instancias de dientes permanentes en **radiografías panorámicas**, y asigna el código FDI de cada pieza. Es un componente para localizar anatómicamente posibles lesiones detectadas por otros modelos. **No detecta por sí solo caries, no determina severidad, no diagnostica y no prescribe tratamientos.** La salida debe estar sujeta a revisión y aprobación odontológica.

## 2. Identidad reproducible

| Campo | Valor documentado |
|---|---|
| Arquitectura | YOLO11s-Seg (Ultralytics YOLO11, segmentación por instancia) |
| Framework | PyTorch + Ultralytics |
| Identificador de entrenamiento | `train_rtx4070_200ep_20261118_135300` |
| Fecha de entrenamiento | 18/11/2026 |
| Entrenamiento ejecutado | 76 épocas de 200 máximas; early stopping, paciencia 40 |
| Checkpoint seleccionado | `best.pt`, mejor época 36 |
| Optimización | AdamW; `batch=4`, `imgsz=640`, AMP, `seed=42` |
| Restricciones de aumento | `fliplr=0`, `flipud=0`, `mosaic=0`, `mixup=0`, `copy_paste=0` |
| Clases | 32 dientes permanentes FDI |
| Entrada del adaptador | Ruta a imagen panorámica autorizada JPEG/PNG compatible con PIL y Ultralytics |
| Resolución de inferencia | `imgsz=640`, gestionada por Ultralytics |
| Confianza inicial | `conf_threshold=0.25`, parámetro por defecto del adaptador |
| Adaptador | `DentiScanToothAdapterV12` en `ADAPTADOR_INFERENCIA_V12.py` |
| Esquema | `CONTRATO_INFERENCIA_V12.json`, JSON Schema Draft 2020-12 |
| Checkpoint, bytes | 20.522.404 |
| Checkpoint, SHA-256 | `26c1b4b13c48539e4ee11cea5d7e0fb9b69ec175212590ab934195ae7aaad587` |
| Estado clínico | No constituye certificación clínica, aprobación regulatoria ni uso autónomo |

**Ubicación instalada reportada y verificada en el PC por Antigravity (19/11):**

```text
C:\Project\data set\ENTRENAMIETNO V2\ENVIO A PC\ENTREGA A CHAT GPT\1.ENVIO PARA LA APLICACION\YOLO11-Tooth\V12_A0_20261119
```

Peso: `modelo/best.pt`; adaptador: `adaptador/ADAPTADOR_INFERENCIA_V12.py`; esquema: `adaptador/CONTRATO_INFERENCIA_V12.json`; índices FDI: `documentacion/MAPEO_INDICES_FDI.json`.

**Origen histórico** (no utilizar como dependencia permanente del despliegue):

```text
C:\Project\data set\ENTRENAMIETNO V2\ENVIO A PC\YOLO11-Tooth\ENTRENAMIENTO_PC\V1\runs\train_rtx4070_200ep_20261118_135300\weights\best.pt
```

**Versiones de entorno:** el registro histórico V4 informó `torch=2.14.1+cu126` y `ultralytics=8.4.215`, mientras la revisión local posterior informó Python 3.12. Los archivos `dependencias_v12.txt` declaran únicamente mínimos: Python ≥3.10, torch ≥2.0.0, ultralytics ≥8.3.0, jsonschema ≥4.20.0, Pillow ≥10.0.0, numpy ≥1.24.0. **Las versiones instaladas actuales y su compatibilidad con el backend permanecen: `NO VERIFICADO — REQUIERE INSPECCIÓN DEL ARCHIVO REAL` y del entorno activo.** No instalar paquetes globalmente ni suponer compatibilidad.

**Dataset histórico identificado:** `07_DATASET_UNIFICADO_YOLO11_TOOTH_EXPERIMENTAL_V0_1`; el informe de entrenamiento V4 registra 1.454 imágenes Train y 154 Validation, y el Test histórico V5 identifica 120. La independencia por paciente no está certificada.

## 3. Mapeo FDI — orden exacto

```text
0–7:   11 12 13 14 15 16 17 18   (superior derecha del paciente)
8–15:  21 22 23 24 25 26 27 28   (superior izquierda del paciente)
16–23: 31 32 33 34 35 36 37 38   (inferior izquierda del paciente)
24–31: 41 42 43 44 45 46 47 48   (inferior derecha del paciente)
```

El adaptador comprueba en su constructor que `model.names` coincida con las 32 entradas. La lateralidad FDI es **del paciente**, no del observador. No invertir radiografías automáticamente para decidir FDI. No inferir la ausencia anatómica de una pieza por la falta de detección.

## 4. Contrato auténtico, carga y ejecución

Código extraído de la entrega V12 (resumen de la interfaz, no un servicio HTTP):

```python
from ADAPTADOR_INFERENCIA_V12 import DentiScanToothAdapterV12

adapter = DentiScanToothAdapterV12(
    checkpoint_path=entrega / 'modelo' / 'best.pt',
    schema_path=entrega / 'adaptador' / 'CONTRATO_INFERENCIA_V12.json',
)
resultado = adapter.segment_teeth(
    image_path=ruta_panoramica_autorizada,
    conf_threshold=0.25,
    orientation='unknown',
    device='cuda:0',  # usar solo si CUDA del worker está disponible y probado
    geometric_tolerance_px=2.5,
)
```

Firma verificada en `ADAPTADOR_INFERENCIA_V12.py`:

```python
def segment_teeth(
    self,
    image_path: str | Path,
    conf_threshold: float = 0.25,
    orientation: str = 'unknown',
    device: str = 'cpu',
    geometric_tolerance_px: float = 2.5,
) -> dict:
    ...
```

**No existe** la llamada `infer(img_bgr, ...)`. El modelo no recibe directamente un `numpy.ndarray` mediante esa firma. El adaptador toma una ruta local validada. En el interior invoca `self.model.predict(source=str(img_p), conf=..., imgsz=640, device=..., verbose=False)` y utiliza `res.boxes.xyxy`, `res.boxes.conf`, `res.boxes.cls` y `res.masks.xy`. La decodificación, normalización interna y letterboxing dependen de la versión concreta de Ultralytics; el backend **no debe preaplicar** letterboxing ni dividir coordenadas sin analizar la ruta real de preprocesamiento.

Orientaciones autorizadas por la firma: `unknown` y `standard_radiographic`. El adaptador lee una etiqueta EXIF de orientación, pero **no corrige ni certifica lateralidad anatómica**. La correspondencia de dimensiones PIL vs `res.orig_shape` se comprueba solo cuando `orig_shape` está disponible. Convertir DICOM si corresponde mediante el flujo validado existente; no pasar archivos DICOM sin comprobar compatibilidad.

## 5. Respuesta exacta del adaptador V12

El objeto raíz contiene **`metadata`** y **`teeth_detections`**, y se valida contra el JSON Schema V12.

`metadata` contiene: `model_name`, `model_version`, `model_sha256`, `image_id`, `image_width_px`, `image_height_px`, `coordinate_units`, `orientation`, `clinical_scope`, `periapical_compatibility_certified`, `bitewing_compatibility_certified`, `patient_independence_certified`, `device_used`, `inference_time_ms`, `total_teeth_detected`, `discarded_detections_count`, `geometric_tolerance_px`, `duplicate_teeth_found`.

Cada elemento de `teeth_detections` contiene: `instance_id`, `fdi_code`, `fdi_quadrant`, `anatomical_description`, `confidence`, `bounding_box_px`, `polygon_contour_px`, `polygon_area_px2`, `bbox_polygon_consistent`, `fdi_quadrant_consistent`.

`bounding_box_px = {x_min, y_min, x_max, y_max}`. `polygon_contour_px` contiene coordenadas `[x, y]`. `coordinate_units='original_image_pixels'` señala la imagen original que ingresó al modelo; se deben aplicar las mismas transformaciones que al raster visible en Flutter (contain, zoom, pan, orientación). `confidence` no es una probabilidad clínica calibrada. `image_id` pseudonimizado NO es la PK de paciente, estudio ni ejecución del backend.

Las constantes históricas del contrato son `model_name='DentiScan-YOLO11-Tooth-Seg'` y `model_version='V12-Production-Ready'`. **No modificar las constantes del JSON Schema congelado para introducir la nomenclatura oficial**; registrar `MODELO_OFICIAL_DENTISCAN` y el estado técnico en metadatos de despliegue/versionado de DentiScan. `Production-Ready` es una etiqueta histórica del adaptador, no aprobación clínica.

La desduplicación por FDI conserva la detección con mayor score. Esto permite que la respuesta tenga máximo una instancia por código FDI, pero oculta predicciones alternativas; no confundir deduplicación con prueba de ausencia o presencia real.

## 6. Métricas verificadas documentalmente (no mezclar split ni denominadores)

| Split | Métrica | Resultado |
|---|---|---:|
| Validation A0, 154 radiografías | Dientes GT | 3.936 |
| Validation A0, 640 px | Dice medio de instancias emparejadas (IoU ≥ 0,25) | 0,8956408 |
| Validation A0, 640 px | Exactitud FDI entre 3.923 pares | 3.748/3.923 = 95,54 % |
| Validation A0, 640 px | Precisión FDI global entre 4.175 predicciones | 3.748/4.175 = 89,77 % |
| Validation A0, 640 px | Recall FDI global entre GT | 3.748/3.936 = 95,22 % |
| Test histórico V5, 120 radiografías | Box mAP@0,50 | 0,9741212 |
| Test histórico V5, 120 radiografías | Box mAP@0,50:0,95 | 0,7363381 |
| Test histórico V5, 120 radiografías | Mask mAP@0,50 | 0,9688690 |
| Test histórico V5, 120 radiografías | Mask mAP@0,50:0,95 | 0,6357451 |

A0 contiene 3.923 parejas, 13 GT sin emparejar, 252 predicciones adicionales, 175 errores FDI entre pares. La evaluación a 896 px fue inferior a 640 con estos pesos. **Ni el Dice ni mAP deben mostrarse como confianza de un diente particular.** No reusar Test para calibrar, seleccionar umbrales o implementar filtros.

En `RENDIMIENTO_INFERENCIA.json` de V5 hay una medición histórica por imagen en evaluación por lotes, pero **NO es un benchmark extremo a extremo del servicio DentiScan**. Latencia de FastAPI, VRAM pico del pipeline conjunto y tiempos Flutter: `NO VERIFICADO — REQUIERE BENCHMARK REAL`.

## 7. Integración dentro del sistema ya construido

El informe de inspección del 19/11 identifica como elementos existentes (confirmación actual pendiente):

- `backend/ai_service/main.py` y `POST /api/v1/panoramic/analyze`.
- `IA/DENTISCAN_AI_HANDOFF_LAPTOP_TO_PC_v1/inference/panoramic/panoramic_pipeline.py` (`PanoramicRadiographPipeline`).
- `ToothLesionAssociationService` del pipeline.
- `frontend/lib/features/radiographs/data/radiograph_repository.dart`.
- `frontend/lib/features/radiographs/presentation/screens/o032_ai_panoramic_viewer_screen.dart`, con `PanoramicOverlayPainter`.
- Un modelo dental **provisional antiguo** `best_yolo11_tooth_fdi.pt`, asociado a cajas y `imgsz=1024`.

Se requiere inspección del código vigente para sustituir **de forma controlada** el adaptador dental provisional por V12. Mantener versión anterior disponible como respaldo explícito y rollback; no continuar usando el modelo provisional ocultamente como si fuese el oficial. Reutilizar el endpoint panorámico y el painter existentes, con una capa de traducción de contrato que conserve formatos previos y añada geometría poligonal.

Interoperabilidad: Tooth produce FDI + cajas y polígonos en coordenadas originales; Caries entrega candidatos de lesiones; servicio de asociación relaciona lesiones con piezas; Attention U-Net puede refinar ROIs de caries según su contrato; Findings entrega hallazgos complementarios; EfficientNet-B0 proporciona severidad únicamente cuando sus condiciones documentadas permiten activarlo. **La orquestación concreta no se decide aquí**, sino al inspeccionar las cinco fichas oficiales.

## 8. Base de datos y gobierno clínico

**No disponemos de un esquema SQL/ORM actual inspeccionado en este chat.** Las siguientes son condiciones funcionales, no tablas existentes confirmadas:

- Preservar asociación `paciente → estudio radiográfico → ejecución independiente del análisis → ejecución de modelo y versión SHA → predicciones originales → revisión odontológica → resultado confirmado → planes/historial`.
- Guardar la predicción cruda e inmutable de Tooth y la geometría con dimensiones/orientación y procedencia; guardar la corrección clínica en entidad/registro separado y auditable.
- No sobrescribir una ejecución anterior al analizar nuevamente la misma imagen; no sobrescribir confirmaciones, planes ni versiones de presupuesto existentes.
- Usar el identificador clínico de análisis del backend, **no** el `image_id` aleatorio del adaptador como clave primaria de estudio.
- La ausencia de salida o una FDI desconocida no autoriza declarar extracción, agenesia o ausencia clínica.
- Migrations aditivas y rollback compatible con base de datos actual, **solo después de inspeccionar** ORM, schema, migraciones y entorno; no duplicar tablas existentes. Control estricto de acceso y privacidad de datos clínicos.

## 9. Riesgos conocidos del V12 congelado

1. `discarded_detections_count` infracuenta una rama de reemplazo de duplicados con mejor score.
2. Se descartan vértices no finitos individualmente, lo que podría conservar un polígono parcialmente alterado; falta rechazo íntegro del contorno inválido.
3. El clamping de cajas puede aceptar excedencias fuera de imagen sin comprobar magnitud subpíxel.
4. La comparación de dimensiones y la etiqueta EXIF no certifican orientación/lateralidad.
5. La desduplicación por código puede esconder múltiples candidatos de un diente; evaluar casos ambiguos.
6. El ejemplo sintético V12 histórico contiene `polygon_area_px2` inconsistente con sus vértices; no usarlo como oráculo geométrico.
7. La suite histórica V12 no cubre todas las rutas reales del adaptador; ampliar pruebas sin modificar evidencias congeladas.
8. Dependencias mínimas no constituyen un lock reproducible; el backend necesita entorno verificado.
9. El validador de esquema verifica tipos/estructura, no por sí mismo todos los invariantes geométricos ni anatómicos.
10. La posición de FDI no demuestra clínicamente correcta identidad, especialmente en imágenes rotadas o pacientes con variaciones dentales.

Cualquier corrección de código del adaptador debe hacerse en **copia versionada de integración**, manteniendo inalterables V12, el checkpoint y sus informes históricos. No modificar el formato JSON congelado sin contrato de compatibilidad y tests.

## 10. Pruebas previas a habilitar el modelo oficial

- Hash SHA-256 y tamaño exacto; comprobar 29/29 archivos y `model.names` 32 códigos FDI.
- Importación en servicio IA real y carga singleton / política de workers; CUDA real y fallback CPU.
- Entradas panorama JPEG/PNG en distintas dimensiones y orientaciones, imágenes inválidas/EXIF, archivos voluminosos.
- Salidas vacías, duplicados, descartes, puntuaciones no finitas, polígonos degenerados/fuera de límites, bbox invertido, geometría autocruzada.
- Correspondencia bbox/máscara, mapeo original↔pantalla con zoom y `BoxFit.contain`, revisión anatómica FDI.
- Controles de autenticación, autorización por profesional/estudio y sanitización de logs.
- Persistencia de dos análisis de una misma radiografía sin sobrescritura; predicción original vs corrección odontológica; migraciones y rollback.
- Regresión de los endpoints y flujos existentes con el modelo provisional sin alteraciones.
- Pruebas de integración multicomponente después de recibir las fichas de las cinco IA.
- Medición reproducible de latencia/VRAM end-to-end con entradas autorizadas, sin Test para tuning.
- Figma `TP1-FIGMA / EXPORTACIONES` exclusivamente consulta; no modificar diseños.

**Resultado deseado de la etapa de implementación:** módulo oficial técnicamente integrado y verificable mediante feature flag, sin suponer validación clínica ni activar diagnóstico automático.
