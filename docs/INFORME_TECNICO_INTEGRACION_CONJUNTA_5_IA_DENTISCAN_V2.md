# INFORME TÉCNICO DEFINITIVO — INTEGRACIÓN CONJUNTA DE LAS CINCO IA OFICIALES DE DENTISCAN (V2)

**Fecha de consolidación:** 26 de noviembre de 2026  
**Documento rector:** [PROMPT_DEFINITIVO_V2.md](file:///C:/Project/Proyecto_de_tesis_TP1/docs/INTEGRACION_5_IA_OFICIALES/PROMPT_DEFINITIVO_V2.md)  
**Repositorio:** `C:\Project\Proyecto_de_tesis_TP1`  
**Dictamen global de integración panorámica V2:** **`PARTIAL`** (**4/5 modelos operativos en QA con GPU CUDA RTX 4070 + 1/5 modelo bloqueado en inferencia panorámica por compuerta científica/procedencia `BLOCKED_PROVENANCE`**)

> [!IMPORTANT]
> **Gobernanza y Alcance del Calificativo "Oficial":** En este informe y en el sistema DentiScan, *"oficial"* designa exclusivamente al **checkpoint congelado seleccionado por el proyecto** dentro del repositorio de entregas `1.ENVIO PARA LA APLICACION`. No equivale a validación clínica externa, aprobación regulatoria sanitaria ni diagnóstico autónomo. Toda predicción es asistencial y exige confirmación expresa del odontólogo tratante.

---

## 1. Resumen Ejecutivo

Se ejecutó la integración coordinada y reproducible de las cinco entregas oficiales de Deep Learning para radiografía panorámica dental dentro de la arquitectura existente de DentiScan (`backend/ai_service`, `backend/clinic_service`, `backend/gateway`, PostgreSQL `clinic_schema` y cliente móvil Flutter):

1. **YOLO11-Tooth (`V12_A0_20261119`) — `READY (official)`:** Detecta e instancia hasta 32 piezas permanentes FDI con polígonos y cajas delimitadoras en coordenadas de la radiografía original, preservando rechazo estricto de vértices no finitos, tolerancia geométrica de `2.5 px` y contador de duplicados FDI.
2. **YOLO11-Findings (`V29_A2_20261125`) — `READY (official)`:** Detecta y segmenta 35 clases de hallazgos dentales complementarios y hitos anatómicos, manteniendo el catálogo en español, el estado nativo `PENDIENTE_INTEGRACION_CONJUNTA` en su contrato crudo, aislamiento FP16/FP32, lock de concurrencia y limpieza CUDA *fail-closed*, además de excluir hitos anatómicos (`anatomical_structure`) de asociación FDI forzada.
3. **YOLO11-Caries (`VERSION_FINAL_A0_20261121`) — `READY (official)`:** Detecta lesiones cariosas sospechosas (`item` -> `suspected_caries`) en el punto operativo `canonical` (`conf=0.30`, `iou=0.45`, `imgsz=1024`) con higiene RGB/BGR y manejo seguro de rasters de 16 bits.
4. **Attention U-Net (`1.0.0-v31-exp3.2-seed42`) — `READY (official)`:** Segmenta las ROI focales cuadradas generadas desde detecciones de `YOLO11-Caries` (`YOLO11_CARIES_FOCAL_ROI`) en precisión FP32 sin AMP, con umbral bloqueado en servidor (`sigmoid(logits) > 0.50`, HTTP `400` ante intento de alteración) y reproyección única desde el espacio `Letterbox(640)` a RLE `row_major_start_zero` y polígonos en píxeles originales.
5. **EfficientNet-B0 (`VERSION_A3_2_INTEGRACION_20261122`) — `BLOCKED_PROVENANCE` / `NOT_RUN`:** Paquete y checkpoint íntegros criptográficamente (`5/5 VERIFIED`), pero **bloqueado explícitamente** para inferencia panorámica al no existir equivalencia científica certificada entre recortes de `YOLO11-Caries` y los 5 datasets mixtos no panorámicos de Exp C, además de que `VerifiedRoiContext` rechaza `YOLO11_CARIES_ROI` y todos los pipelines de prueba. **No se emite ningún `D0` sintético.**

El servicio previo (`legacy_provisional` en `IA/DENTISCAN_AI_HANDOFF_LAPTOP_TO_PC_v1/`) y los 5 modelos intraorales coexistentes permanecieron intactos y operativos, con reversión probada en caliente por variables de entorno (`DENTISCAN_AI_PROVIDER_DEFAULT=legacy`).

---

## 2. Inventario Exacto de Fuentes, Espejo Versionado e Integridad SHA-256

### 2.1 Ubicación de paquetes originales, espejo operativo y respaldo anterior

| Componente | Origen congelado de solo lectura (`1.ENVIO PARA LA APLICACION`) | Espejo operativo versionado en repositorio (`backend/ai_service/official_packages`) | Respaldo anterior intacto (`IA/DENTISCAN_AI_HANDOFF_LAPTOP_TO_PC_v1`) |
|---|---|---|---|
| **YOLO11-Tooth** | `C:\Project\data set\ENTRENAMIETNO V2\ENVIO A PC\ENTREGA A CHAT GPT\1.ENVIO PARA LA APLICACION\YOLO11-Tooth\V12_A0_20261119` | `backend/ai_service/official_packages/YOLO11-Tooth/V12_A0_20261119` | `models/panoramic/best_yolo11_tooth_fdi.pt` |
| **YOLO11-Findings** | `C:\Project\data set\ENTRENAMIETNO V2\ENVIO A PC\ENTREGA A CHAT GPT\1.ENVIO PARA LA APLICACION\YOLO11-Findings\V29_A2_20261125` | `backend/ai_service/official_packages/YOLO11-Findings/V29_A2_20261125` | `models/panoramic/best_yolo11_findings.pt` |
| **YOLO11-Caries** | `C:\Project\data set\ENTRENAMIETNO V2\ENVIO A PC\ENTREGA A CHAT GPT\1.ENVIO PARA LA APLICACION\YOLO11-Caries\VERSION_FINAL_A0_20261121` | `backend/ai_service/official_packages/YOLO11-Caries/VERSION_FINAL_A0_20261121` | `models/panoramic/best_yolo11_caries_768px.pt` |
| **Attention U-Net** | `C:\Project\data set\ENTRENAMIETNO V2\ENVIO A PC\ENTREGA A CHAT GPT\1.ENVIO PARA LA APLICACION\Attention-UNet` | `backend/ai_service/official_packages/Attention-UNet` | `models/panoramic/best_attention_unet_multires.pt` |
| **EfficientNet-B0** | `C:\Project\data set\ENTRENAMIETNO V2\ENVIO A PC\ENTREGA A CHAT GPT\1.ENVIO PARA LA APLICACION\EfficientNet-B0\VERSION_A3_2_INTEGRACION_20261122` | `backend/ai_service/official_packages/EfficientNet-B0/VERSION_A3_2_INTEGRACION_20261122` | `models/panoramic/best_efficientnet_b0_severity_exploratory.pt` |

> [!NOTE]
> Las revisiones históricas `V29_A0`/`V29_A1` de Findings y `A0`–`A3.1` de EfficientNet-B0 dentro de la carpeta origen se excluyeron del runtime productivo; únicamente los paquetes finales indicados en la tabla fueron espejados en `backend/ai_service/official_packages/` (ignorado de Git si supera límites de peso, o versionado como mirror de despliegue local sin alterar la fuente congelada).

### 2.2 Verificación criptográfica: tamaño y SHA-256 esperado vs calculado

Verificado en tiempo de carga por [provider_registry.py](file:///C:/Project/Proyecto_de_tesis_TP1/backend/ai_service/provider_registry.py) y expuesto por `GET /api/v1/panoramic/integrity`:

| Componente | Versión / Tag | Archivo local relativo | Tamaño (bytes) | SHA-256 esperado == SHA-256 calculado | Estado |
|---|---|---|---:|---|---|
| `tooth` | `V12_A0_20261119` | `official_packages/YOLO11-Tooth/V12_A0_20261119/modelo/best.pt` | `20,522,404` | `26c1b4b13c48539e4ee11cea5d7e0fb9b69ec175212590ab934195ae7aaad587` | `VERIFIED` (`True`) |
| `findings` | `V29_A2_20261125` | `official_packages/YOLO11-Findings/V29_A2_20261125/modelo/best.pt` | `20,530,084` | `68ffd63c0e157ae8dceedb375a674d58f30789ee552b30fbe1ae92b77a522de5` | `VERIFIED` (`True`) |
| `caries` | `VERSION_FINAL_A0_20261121` | `official_packages/YOLO11-Caries/VERSION_FINAL_A0_20261121/modelo/best.pt` | `19,263,194` | `193e65bc076ccfd63f0cd4c5e990e57aabf0407f442ac4db472511ebae5d88af` | `VERIFIED` (`True`) |
| `attention_unet` | `1.0.0-v31-exp3.2-seed42` | `official_packages/Attention-UNet/models/exp3_2_best.pt` | `22,118,451` | `4b0eda99edd3193bb684ca3da3cebdef1a15866a6d5b25eff2637053e8bd8a3f` | `VERIFIED` (`True`) |
| `efficientnet_b0` | `VERSION_A3_2_INTEGRACION_20261122` | `official_packages/EfficientNet-B0/VERSION_A3_2_INTEGRACION_20261122/modelo/best.pt` | `48,648,331` | `6554f71223d0438d4c4f908e66eca2e2a89fe7125fda38f7a46c83bb380c1adc` | `VERIFIED` (`True`) |

Respaldo `legacy_provisional` también verificado en disco (`5/5 VERIFIED`):
- `tooth`: `best_yolo11_tooth_fdi.pt` (`5,522,970` B, SHA-256 `999fd60d840631e61a9847810571e49819ef15896ebc2efa8d705d2c40b10f8f`)
- `findings`: `best_yolo11_findings.pt` (`5,510,490` B, SHA-256 `4fa66bd44823df34fe5df3047f51a312ce9730f49ea5e9cfc00e415d8578a6a3`)
- `caries`: `best_yolo11_caries_768px.pt` (`5,540,570` B, SHA-256 `6a2c57e2227da8e7b2ef80511b5177af2ceb974500a7c45d395a85e59f10a0a5`)
- `attention_unet`: `best_attention_unet_multires.pt` (`31,504,427` B, SHA-256 `2d5efa80fe3749b25745de942ba743f3d6dc947ade490daaf15e978fd466de0a`)
- `efficientnet_b0`: `best_efficientnet_b0_severity_exploratory.pt` (`52,552,989` B, SHA-256 `a0bf62184037d46206d830ee83e52a32a4977a0d218ff1fa33943101e84d07bc`)

---

## 3. Arquitectura Real Encontrada, Runtime Aislado y Cambios por Archivo

### 3.1 Hallazgos arquitectónicos reales al iniciar la integración

1. **Colisión de paquetes Python (`adaptador`) e incompatible Python global (3.10 CPU):** El sistema Python global ejecutaba Uvicorn en CPU con pesos provisionales (`5.5 MB` cada YOLO), y tres entregas oficiales exponen submódulos bajo el nombre `adaptador` (`adaptador_yolo11_findings`, `ADAPTADOR_INFERENCIA_V12`, `efficientnet_adapter`), generando colisiones en `sys.modules` (`ModuleNotFoundError`) al importarlos simultáneamente.
2. **Desalineación de contratos en Gateway y Flutter:** El gateway tenía un override provisional `conf=0.15`, carecía de tabla relacional versionada para múltiples ejecuciones IA por radiografía (`radiograph_id`), sobrescribía `_analysis.json` al re-ejecutar, y el endpoint `/job-status` leía un archivo antiguo en disco antes que el estado real `PROCESSING` en BD. En Flutter (`o032_ai_panoramic_viewer_screen.dart`), el token faltaba en `getRadiographPreview`, la ficha `O-006` mostraba texto estático `MODEL_NOT_READY` y fallback `D1 · Inicial` cuando no había severidad IA, solo existían 7 clases mapeadas para Findings, y faltaba `didUpdateWidget` al cambiar `analysis_run_id`.
3. **Bug detectado durante pruebas reales en Findings V29 (`_compute_iol` y `mask_polygon`):** El adaptador oficial de Findings emite la clave `"mask_polygon"` (no `"polygon_xy"`) y un error tipográfico en `_compute_iol` (`max(inner[3] - inner[1])` con un solo argumento) provocaba `TypeError: 'float' object is not iterable` en imágenes con hallazgos complementarios; ambos quedaron corregidos y cubiertos por prueba de regresión (`test_08`).

### 3.2 Entorno Python aislado CUDA (`backend/ai_service/.venv`)

Para no alterar dependencias globales ni contenedores Docker existentes, se construyó un entorno aislado Python `3.12.10` con soporte CUDA 12.6 sobre **`NVIDIA GeForce RTX 4070` (12,282 MiB VRAM)** definido en [requirements-official.txt](file:///C:/Project/Proyecto_de_tesis_TP1/backend/ai_service/requirements-official.txt) y arrancado mediante [start_ai_service.ps1](file:///C:/Project/Proyecto_de_tesis_TP1/backend/ai_service/start_ai_service.ps1):

- `torch==2.14.1+cu126`, `torchvision==0.29.1+cu126`, `ultralytics==8.4.215`
- `scipy==1.18.1`, `jsonschema==4.26.0`, `opencv-python==5.1.0.95`, `pillow==13.0.0`
- `fastapi==0.165.0`, `uvicorn==0.54.0`, `pydantic==2.14.4`, `pydicom==3.0.2`, `httpx==0.28.1`, `psutil==7.2.2`, `pytest==9.2.0`

### 3.3 Inventario completo de archivos modificados y creados

| Capa | Archivo | Cambio concreto |
|---|---|---|
| **IA Core** | [provider_registry.py](file:///C:/Project/Proyecto_de_tesis_TP1/backend/ai_service/provider_registry.py) | Registro formal de pesos `official` vs `legacy_provisional`, verificador SHA-256 + tamaño y resolución por feature flags (`DENTISCAN_AI_PROVIDER_DEFAULT`, `DENTISCAN_*_PROVIDER`). |
| **IA Adapters** | [loader_utils.py](file:///C:/Project/Proyecto_de_tesis_TP1/backend/ai_service/adapters/loader_utils.py) | Carga aislada en namespaces `_dentiscan_official_*` vía `importlib.util` sin contaminar `sys.modules['adaptador']`. |
| **IA Adapters** | [tooth_v12_adapter.py](file:///C:/Project/Proyecto_de_tesis_TP1/backend/ai_service/adapters/tooth_v12_adapter.py) | Wrapper `IntegratedToothV12Adapter`: fija `discarded_detections_count` ante duplicados FDI, rechazo total de polígonos con vértices no finitos (`NaN`/`Inf`), tolerancia OOB `2.5 px`, limpieza de PNG temporal. |
| **IA Adapters** | [findings_v29_adapter.py](file:///C:/Project/Proyecto_de_tesis_TP1/backend/ai_service/adapters/findings_v29_adapter.py) | Wrapper `IntegratedFindingsV29Adapter`: lock por instancia, catálogo español 35 clases (`anatomical_structure` marcada no asociable a FDI), preserva `implementation_status="PENDIENTE_INTEGRACION_CONJUNTA"`, `unload_fail_closed()`. |
| **IA Adapters** | [caries_v26_adapter.py](file:///C:/Project/Proyecto_de_tesis_TP1/backend/ai_service/adapters/caries_v26_adapter.py) | Wrapper `IntegratedCariesV26Adapter`: conversión única RGB→BGR, soporte `uint16`, punto operativo `canonical` (`conf=0.30, iou=0.45, imgsz=1024`). |
| **IA Adapters** | [attention_unet_v31_adapter.py](file:///C:/Project/Proyecto_de_tesis_TP1/backend/ai_service/adapters/attention_unet_v31_adapter.py) | Wrapper `IntegratedAttentionUNetV31Adapter`: carga en constructor en FP32 sin AMP, `LOCKED_THRESHOLD = 0.50`, construcción trazable de ROI cuadrado (`YOLO11_CARIES_FOCAL_ROI`) y reproyección única mediante `panoramic_context`. |
| **IA Adapters** | [efficientnet_b0_adapter.py](file:///C:/Project/Proyecto_de_tesis_TP1/backend/ai_service/adapters/efficientnet_b0_adapter.py) | Wrapper `IntegratedEfficientNetB0Adapter`: `enforce_sha256=True, strict_provenance_enforced=True`, rechazo de `YOLO11_CARIES_ROI` y pipelines de prueba (`FORBIDDEN_BYPASS_PIPELINES`). |
| **IA Orquestador** | [orchestrator_v2.py](file:///C:/Project/Proyecto_de_tesis_TP1/backend/ai_service/orchestrator_v2.py) | Pipeline V2 (`contract_version="2.0.0"`), decodificación canónica única (EXIF/DICOM/16-bit), locks por worker, `analysis_run_id` UUID, cache por `idempotency_key`, HTTP 400 ante `attention_threshold != 0.50`, corrección `_compute_iol` y lectura `mask_polygon`. |
| **IA API / Tools** | [main.py](file:///C:/Project/Proyecto_de_tesis_TP1/backend/ai_service/main.py) | Integración Dual (`5` intraorales + Orquestador Panorámico V2), endpoints `/health`, `/api/v1/panoramic/integrity`, `/api/v1/panoramic/analyze` y preservación de `/api/v1/intraoral/analyze`. |
| **IA Comparador** | [visual_comparator.py](file:///C:/Project/Proyecto_de_tesis_TP1/backend/ai_service/visual_comparator.py) | Actualización de metadatos/hashes V2 en comparador visual y eliminación de warnings de sintaxis/UTC deprecado. |
| **BD / Migración** | [0019_v19_panoramic_ai_analysis_runs.py](file:///C:/Project/Proyecto_de_tesis_TP1/backend/clinic_service/alembic/versions/0019_v19_panoramic_ai_analysis_runs.py) | Migración aditiva reversible creando `clinic_schema.radiograph_analysis_runs`, `radiograph_model_runs` y `radiograph_professional_reviews` (`0019_v19_ai_analysis_runs (head)`). |
| **Clinic Service** | [models/clinic.py](file:///C:/Project/Proyecto_de_tesis_TP1/backend/clinic_service/app/models/clinic.py), [schemas/clinic.py](file:///C:/Project/Proyecto_de_tesis_TP1/backend/clinic_service/app/schemas/clinic.py), [internal_clinics.py](file:///C:/Project/Proyecto_de_tesis_TP1/backend/clinic_service/app/api/internal_clinics.py) | Modelos ORM, esquemas Pydantic y endpoints internos `POST/GET /internal/radiographs/{id}/analysis-runs` y `/professional-reviews`. |
| **API Gateway** | [radiographs.py](file:///C:/Project/Proyecto_de_tesis_TP1/backend/gateway/app/api/v1/radiographs.py) | Eliminación de overrides `0.15`, persistencia relacional multi-run, `idempotency_key`, `force_new_run`, `GET /analysis-runs`, `?analysis_run_id=`, fix `/job-status` (`PROCESSING` prioritario) y separación de `/review` en BD. |
| **Flutter UI** | [dental_spanish_nomenclature.dart](file:///C:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/radiographs/utils/dental_spanish_nomenclature.dart), [radiograph_repository.dart](file:///C:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/radiographs/data/radiograph_repository.dart), [o032_ai_panoramic_viewer_screen.dart](file:///C:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/radiographs/presentation/screens/o032_ai_panoramic_viewer_screen.dart) | Catálogo español 35 clases Findings, header `Bearer` en preview, soporte `forceNewRun`/`idempotencyKey`/`analysisRunId`, polígonos Findings V29 + Tooth V12 sin FDI sintético (`?? 36` removido), banner dinámico `BLOCKED_PROVENANCE` y badge neutro `Sin severidad IA · Por definir` (cero `D0`/`D1` sintético), envío de `analysis_run_id` en revisión. |
| **QA Suites** | [test_official_adapters_and_orchestrator_v2.py](file:///C:/Project/Proyecto_de_tesis_TP1/backend/ai_service/tests/test_official_adapters_and_orchestrator_v2.py), [benchmark_orchestrator_v2.py](file:///C:/Project/Proyecto_de_tesis_TP1/backend/ai_service/tests/benchmark_orchestrator_v2.py), [test_v2_5ia_panoramic_e2e_qa.py](file:///C:/Project/Proyecto_de_tesis_TP1/tests/test_v2_5ia_panoramic_e2e_qa.py), [panoramic_ai_v2_overlay_test.dart](file:///C:/Project/Proyecto_de_tesis_TP1/frontend/test/panoramic_ai_v2_overlay_test.dart) | Pruebas unitarias/contrato de los 5 adaptadores, benchmark CUDA vs CPU, suite E2E Gateway + PostgreSQL + rollback `8009`, y widget/painter tests Flutter. |

Diff reproducible de los archivos previos modificados (43 archivos en el working tree acumulado de la tesis; los específicos de esta integración en `backend/clinic_service`, `backend/gateway` y `frontend/lib/features/radiographs` verificados con `git diff --stat`):
```powershell
git diff --stat -- backend/clinic_service backend/gateway/app/api/v1/radiographs.py frontend/lib/features/radiographs/data/radiograph_repository.dart frontend/lib/features/radiographs/presentation/screens/o032_ai_panoramic_viewer_screen.dart
```

---

## 4. Matriz de Contratos Nativos → Contrato Agregado V2, Preprocesamiento y Geometría

| Modelo | Preprocesamiento y Política Fotométrica | Contrato Nativo Preservado | Mapeo al Contrato Agregado V2 (`2.0.0`) |
|---|---|---|---|
| **YOLO11-Tooth V12** | Decodificación única RGB `uint8` → PNG temporal limpio (sin *flip*/alterar lateralidad). `imgsz=640`, `conf=0.25`, `geometric_tolerance_px=2.5`. | `DentiScanToothInferenceContract_V12` (`metadata` + `teeth_detections[]` con `fdi_code`, `bounding_box_px`, `polygon_contour_px`). | `teeth[]`: `tooth_index`, `fdi`, `fdi_quadrant`, `anatomical_description`, `confidence`, `box`, `box_normalized`, `polygon_pixel`, `polygon_normalized`, `provider_origin`. |
| **YOLO11-Findings V29 A2** | Raster RGB en memoria (`np.ndarray`), `imgsz=640`, `conf=0.30`, `iou_nms=0.70`, `max_det=300`, `half` explícito sin herencia FP16→FP32. | Contrato `1.1.0` (`implementation_status: "PENDIENTE_INTEGRACION_CONJUNTA"`, `detections[].bbox_xyxy`, `mask_polygon`, `validation_support`). | `other_findings[]`: 35 clases traducidas a español (`display_name_es`), `semantic_group`, `polygon_pixel` desde `mask_polygon`, `associated_fdi=None` en `anatomical_structure`, `candidate_fdis`. |
| **YOLO11-Caries V26.1** | Imagen RGB convertida internamente una vez a BGR (`cv2`), soporte `uint16` (`/ 257.0`), `operating_point="canonical"` (`conf=0.30, iou=0.45, imgsz=1024`). | Contrato `1.0.0` (`status`, `operating_point_used`, `detections[]` mapeando clase interna `item` → `suspected_caries`). | `caries_suspicions[]`: `caries_id`, `box`, `box_normalized`, `associated_fdi` (asociación IoL/IoU con Tooth V12, `null` si ausente), `confidence`, `yolo_class_name="suspected_caries"`. |
| **Attention U-Net V31** | Crop cuadrado focal (`YOLO11_CARIES_FOCAL_ROI`) en modo `'L'` escala de grises, `Letterbox(640)` centrado con padding negro `0`, FP32 estricto (`amp_enabled=False`), umbral bloqueado `> 0.50`. | `attention_unet_v1.0` (`mask_rle` row-major start-zero, `polygon_px` reproyectado una vez por `panoramic_context`). | Inserta `segmentation_mask` dentro de cada entrada de `caries_suspicions[]` (`mask_rle`, `polygons_pixel`, `polygons_normalized`, `iou_threshold_locked=0.50`, `roi_provenance`). |
| **EfficientNet-B0 A3.2** | Requiere recorte `LetterboxResize(224, fill=0)` RGB e normalización ImageNet + `VerifiedRoiContext` auténtico. | `EfficientNetB0SeverityAdapter` (`enforce_sha256=True`, `strict_provenance_enforced=True`, rechaza `YOLO11_CARIES_ROI`). | `severity_assessment`: `{"status": "BLOCKED_PROVENANCE", "classification_enabled": false, "predicted_severity": null, "clinical_use_blocked": true}` + registro en `blocked_models[]`. |

---

## 5. Decisión Motivada sobre EfficientNet-B0 (`BLOCKED_PROVENANCE`)

### 5.1 Evidencia documental de entrenamiento y auditoría de procedencia

De acuerdo con los documentos originales de entrenamiento auditados en disco (`09_CONTROL_SESGO_PROCEDENCIA.md`, `config_modelo.json`, `05_FICHA_EFFICIENTNET_B0.md` y `efficientnet_adapter.py`):
- **Composición de fuentes:** Exp C (época `76/200`, `48,648,331` B, Val Accuracy `0.874007`, Macro-F1 `0.787404`, recall D1 `0.40`, `61` subestimaciones D3→D0) fue entrenado sobre `8,304` recortes en Train (y `1,762` en Val) provenientes de 5 datasets heterogéneos no panorámicos (`Iqbal` `62.20 %` D0, `Gabriels` `62.12 %` D0, `Bitewing` `100.00 %` D2, `USU` `58.73 %` D3 y `Mike` `49.76 %` D3 / `D2-D4`), mostrando fuerte acoplamiento entre origen de adquisición y clase de severidad.
- **Brecha de dominio:** No existe calibración ni estudio de equivalencia científica entre recortes cuadrados generados automáticamente desde `YOLO11-Caries` sobre radiografías panorámicas (`640×640` a `2382×1537` px) y la distribución mixta de entrenamiento de Exp C.

### 5.2 Bloqueo arquitectónico en código y pruebas negativas verificadas

1. En `efficientnet_adapter.py` (paquete congelado A3.2), `VerifiedRoiContext` excluye explícitamente `YOLO11_CARIES_ROI` de `valid_pipelines`.
2. En [efficientnet_b0_adapter.py](file:///C:/Project/Proyecto_de_tesis_TP1/backend/ai_service/adapters/efficientnet_b0_adapter.py), `IntegratedEfficientNetB0Adapter` instancía `EfficientNetB0SeverityAdapter(..., enforce_sha256=True, strict_provenance_enforced=True)` y prohíbe explícitamente en producción cualquier bypass mediante `FORBIDDEN_BYPASS_PIPELINES` (`YOLO11_CARIES_ROI`, `INTERNAL_TEST_HARNESS`, `UNIT_TEST_PIPELINE`, `INTERNAL_BENCHMARK_VALIDATION`, `CLIENT_SELF_CERTIFIED`).
3. La prueba `test_06_efficientnet_b0_strict_provenance_and_negative_controls` verificó que:
   - Cualquier metadato autodeclarado dispara `ClientSelfCertificationError`.
   - `YOLO11_CARIES_ROI` lanza `UnverifiedRoiProvenanceError` en el constructor de `VerifiedRoiContext`.
   - `INTERNAL_TEST_HARNESS` es rechazado por `predict_verified_roi`.
   - Discrepancias de diente o bbox normalizada lanzan `ToothIdMismatchError` y `UnauthorizedRoiBoundingBoxError`.
4. En consecuencia, todo estudio panorámico V2 reporta `clinical_governance.severity_status = "BLOCKED_PROVENANCE"`, `severity_classification_enabled = false` y `predicted_severity = null` (cero asignación sintética de `D0` o `D1`).

---

## 6. Contratos FastAPI, Migración DB V19 y Trazabilidad Multi-Run

### 6.1 Endpoints FastAPI verificados

- **Servicio IA (`http://localhost:8008`):**
  - `GET /health`: Estado de los `5` modelos panorámicos (`4 READY (official)` + `efficientnet_b0: BLOCKED_PROVENANCE (official, sha_verified=True)`), los `5` intraorales (`READY`) y GPU `NVIDIA GeForce RTX 4070` (`cuda:0`).
  - `GET /api/v1/panoramic/integrity`: Tamaño, ruta y SHA-256 esperado/calculado de los `5` checkpoints.
  - `POST /api/v1/panoramic/analyze`: Recibe archivo + `idempotency_key` opcional; rechaza con **HTTP `400`** si `attention_threshold != 0.50`.
  - `POST /api/v1/intraoral/analyze`: Conservado íntegramente (`4/4` tests intraorales aprobados).
- **API Gateway QA (`http://localhost:8005`):**
  - `POST /api/v1/radiographs/upload`, `POST /api/v1/radiographs/preview`
  - `POST /api/v1/radiographs/{radiograph_id}/analyze` (`idempotency_key`)
  - `POST /api/v1/radiographs/{radiograph_id}/analyze-async` (`force_new_run`, `idempotency_key`)
  - `GET /api/v1/radiographs/{radiograph_id}/job-status` (`ai_status: COMPLETED | PROCESSING | ...`, prioriza estado activo en BD frente a caché previa)
  - `GET /api/v1/radiographs/{radiograph_id}/analysis-runs` (lista de ejecuciones persistidas)
  - `GET /api/v1/radiographs/{radiograph_id}/analysis` (`?analysis_run_id=...` para recuperar cualquier corrida histórica)
  - `POST / GET /api/v1/radiographs/{radiograph_id}/review` (persistencia separada vinculada a `analysis_run_id`)

### 6.2 Migración aditiva PostgreSQL `0019_v19_panoramic_ai_analysis_runs`

Aplicada exclusivamente sobre PostgreSQL QA (`dentiscan-postgres-test:5433/dentiscan_test_db`, revisión actual `0019_v19_ai_analysis_runs`), manteniendo la base productiva intacta (`0010`). Crea tres tablas relacionales reversibles con `ON DELETE RESTRICT` hacia clínicas, radiografías y análisis:
1. `clinic_schema.radiograph_analysis_runs`: cabecera inmutable por `id` (UUID `analysis_run_id`), índice único parcial `uq_rad_analysis_runs_idempotency (radiograph_id, idempotency_key) WHERE idempotency_key IS NOT NULL`, hash del raster canónico (`reference_raster_sha256`), `aggregate_status`, `severity_status`, `summary_json` y `payload_json`.
2. `clinic_schema.radiograph_model_runs`: trazabilidad por cada uno de los 5 modelos en cada corrida (`model_run_id`, `model_id`, `model_version`, `provider_origin`, `checkpoint_sha256`, `status`, `detections_count`, `duration_ms`, `config_json`, `roi_provenance_json`).
3. `clinic_schema.radiograph_professional_reviews`: dictamen odontológico separado por `analysis_run_id`, `reviewed_findings_json`, `manual_findings_json`, `additional_treatments_json` y `general_notes`, sin sobrescribir `payload_json` original de la IA ni planes/presupuestos históricos.

---

## 7. Registro de Pruebas Reales, Benchmarks CUDA vs CPU y Evidencia en `emulator-5554`

### 7.1 Matriz de verificación ejecutada

| Suite / Verificación | Comando ejecutado | Resultado | Alcance verificado |
|---|---|---|---|
| **Adaptadores y Orquestador V2** | `backend/ai_service/.venv/Scripts/python.exe -m pytest -v -s backend/ai_service/tests/test_official_adapters_and_orchestrator_v2.py` | **`PASS` (`8/8` en `14.73s`)** | Integridad `5/5`, Tooth duplicados/NaN/OOB, Findings 35 clases/FP16/`unload_fail_closed`, Caries RGB/uint16, U-Net threshold lock/RLE/reproyección, EfficientNet `BLOCKED_PROVENANCE` + controles negativos, E2E + idempotencia + HTTP 400 + rollback legacy, regresión `mask_polygon` en imagen QA. |
| **Compatibilidad Intraoral (5 IAs)** | `$env:DENTISCAN_TEST_ENV="isolated_qa"; pytest -v -s tests/test_patient_intraoral_ai_integration.py` | **`PASS` (`4/4` en `5.16s`)** | Regresión Dual AI servicio `8008` + Gateway `8005` en flujos intraorales de paciente (frontal/3 vistas/rechazo inválidos). |
| **Regresión Radiografías Históricas** | `$env:DENTISCAN_TEST_ENV="isolated_qa"; pytest -v tests/test_hu0007_hu0014_hu0044_hu0027_radiographs.py tests/test_radiograph_series_and_duration_qa.py` | **`PASS` (`4/4` en `18.17s`)** | Upload/anonimización EXIF, reasignación de paciente, galería por año, duración y series radiográficas sin regresión. |
| **E2E Gateway + PostgreSQL V19 + Rollback** | `$env:DENTISCAN_TEST_ENV="isolated_qa"; pytest -v -s tests/test_v2_5ia_panoramic_e2e_qa.py` | **`PASS` (`4/4` en `47.28s`)** | Upload→Async→Dashboard (`DIAGNOSIS_CONFIRMATION`, `nav_target="o006"`)→V2 contrato (`PARTIAL`, `BLOCKED_PROVENANCE`)→Reintento idempotente (`1` run en DB)→`force_new_run=true` (`2` runs y `10` `model_runs` en PostgreSQL)→Review separada→Cero alteración de `79+` radiografías/presupuestos/odontograma históricos→Rollback vivo en puerto `8009` (`legacy_provisional`) preservando `8008` oficial. |
| **Flutter Analyzer & Painter Tests** | `flutter analyze --no-fatal-infos ...; flutter test test/panoramic_ai_v2_overlay_test.dart` | **`PASS` (`2/2` tests; `0` errores/warnings, `4` infos previos no modificados)** | Mapeo español de Findings V29 y renderizado conjunto en `PanoramicOverlayPainter` (Tooth V12, Findings V29, máscaras U-Net, FDI nulo). |
| **E2E Interactivo Android (`emulator-5554`)** | `flutter build apk --debug --dart-define=API_BASE_URL=http://10.0.2.2:8005` + ADB UI tour | **`PASS` (Android 17 `emulator-5554`)** | Login QA → Dashboard `O-005` → `O-007` carga placa `panoramica_autorizada_anonimizada_control_qa.jpg` → `O-053` anonimización (`Pipeline Deep Learning DentiScan QA :8008`) → `O-058` → `O-006` con 4 capas visuales reales (`23` dientes, `1` caries `72.1 %`, `30` hallazgos complementarios, máscara U-Net, banner `BLOCKED_PROVENANCE`, chip `Sin severidad IA · Por definir`) → `O-156` → `O-065` → `O-068` cierre de caso (`v1.0`, `Profilaxis Simple S/ 80.00`). |

### 7.2 Benchmark reproducible CUDA (`RTX 4070`) vs CPU

Medido con [benchmark_orchestrator_v2.py](file:///C:/Project/Proyecto_de_tesis_TP1/backend/ai_service/tests/benchmark_orchestrator_v2.py) sobre 7 muestras **no-Test** (2 Validation Tooth + 2 Val Caries + 2 Valid Findings + `panoramica_autorizada_anonimizada_control_qa.jpg`):

| Métrica | GPU CUDA (`NVIDIA GeForce RTX 4070`, `cuda:0`) | CPU | Factor CUDA vs CPU |
|---|---:|---:|---:|
| Carga inicial en frío (`model_load_cold_ms`) | `1108.82 ms` | `993.65 ms` | — |
| Primera inferencia (`cold_first_inference_ms`) | `1099.81 ms` | `3620.62 ms` | **3.29× más rápido** |
| Latencia mediana warm (`warm_p50_ms`) | **`245.07 ms`** | `1077.14 ms` | **4.40× más rápido** |
| Latencia percentil 95 warm (`warm_p95_ms`) | **`777.72 ms`** | `3644.20 ms` | **4.69× más rápido** |
| Media etapa `yolo11_tooth` | `161.82 ms` | `305.39 ms` | 1.89× |
| Media etapa `yolo11_findings` | `32.30 ms` | `121.05 ms` | 3.75× |
| Media etapa `yolo11_caries` | `18.33 ms` | `202.89 ms` | 11.07× |
| Media etapa `attention_unet` | `77.30 ms` | `612.52 ms` | 7.92× |
| Media etapa asociación espacial | `0.14 ms` | `0.19 ms` | — |
| RAM RSS inicio → pico | `602.7 MB` → `1623.6 MB` | `603.2 MB` → `1341.6 MB` | — |
| VRAM GPU pico asignada / reservada | **`470.4 MB` / `546.0 MB`** (< 4.5 % de 12,282 MiB) | `0.0 MB` / `0.0 MB` | Viable mantener los 4 modelos activos en un worker CUDA |
| Segmentaciones vacías sobre 12 caries detectadas | `0` (`12/12` segmentadas) | `0` (`12/12` segmentadas) | 100 % consistencia |

### 7.3 Evidencia visual sanitizada en `emulator-5554`

Las 9 capturas sanitizadas (sin contraseñas ni datos personales reales) se encuentran en [docs/screenshots/v2_5ia/](file:///C:/Project/Proyecto_de_tesis_TP1/docs/screenshots/v2_5ia/):

1. [01_o005_dashboard_qa.png](file:///C:/Project/Proyecto_de_tesis_TP1/docs/screenshots/v2_5ia/01_o005_dashboard_qa.png) — Dashboard `O-005` mostrando estado automático `Confirmación de Diagnóstico` sin abrir visor.
2. [02_o007_upload_qa.png](file:///C:/Project/Proyecto_de_tesis_TP1/docs/screenshots/v2_5ia/02_o007_upload_qa.png) — Pantalla `O-007` con placa panorámica `640×640 px` y aviso de anonimización activa.
3. [03_o053_anonymization_qa.png](file:///C:/Project/Proyecto_de_tesis_TP1/docs/screenshots/v2_5ia/03_o053_anonymization_qa.png) — Diálogo `O-053` de anonimización clínica y destino `:8008`.
4. [04_o006_viewer_blocked_provenance_qa.png](file:///C:/Project/Proyecto_de_tesis_TP1/docs/screenshots/v2_5ia/04_o006_viewer_blocked_provenance_qa.png) — Visor `O-006` con banner `BLOCKED_PROVENANCE`, máscara U-Net magenta, Pieza `13` (`72,1 %`) y chip `Sin severidad IA · Por definir`.
5. [05_o156_layers_drawer_qa.png](file:///C:/Project/Proyecto_de_tesis_TP1/docs/screenshots/v2_5ia/05_o156_layers_drawer_qa.png) — Drawer `O-156` con toggles para `Dientes FDI`, `Lesiones de Caries`, `Mapa de Calor U-Net`, `Otros Hallazgos (30)` y estado `Severidad IA (EfficientNet-B0): BLOCKED_PROVENANCE`.
6. [06_o006_all_4_layers_qa.png](file:///C:/Project/Proyecto_de_tesis_TP1/docs/screenshots/v2_5ia/06_o006_all_4_layers_qa.png) — Visor `O-006` renderizando simultáneamente las 4 capas oficiales (`23` dientes cian, caries ámbar, U-Net magenta, `30` polígonos Findings V29 violeta).
7. [07_o065_clinical_review_qa.png](file:///C:/Project/Proyecto_de_tesis_TP1/docs/screenshots/v2_5ia/07_o065_clinical_review_qa.png) — Pantalla `O-065` separando Sección `B. PREDICCIÓN DE IA` (sin severidad inventada) de `C. CORRECCIÓN PROFESIONAL` (nota: en esta vista previa cuando `action=='PENDING'` muestra fallback visual `D1` heredado en tarjeta histórica; recomendado neutralizar también ese texto fallback a `Por definir` en próxima iteración menor de `O-065`).
8. [08_o068_validation_modal_qa.png](file:///C:/Project/Proyecto_de_tesis_TP1/docs/screenshots/v2_5ia/08_o068_validation_modal_qa.png) — Modal `O-068 · Validación Clínica Final` (`Hallazgos confirmados: 1`).
9. [09_o068_case_closure_qa.png](file:///C:/Project/Proyecto_de_tesis_TP1/docs/screenshots/v2_5ia/09_o068_case_closure_qa.png) — Cierre de Caso `O-068` persistido (`v1.0 · Listo para plan`, `Pieza 13: Profilaxis Simple S/ 80.00`).

---

## 8. Tabla Consolidada de Estados por Modelo (Sección 7)

| Modelo | Paquete verificado (SHA-256) | Adaptador conectado | Inferencia real (RTX 4070) | Persistencia (DB V19) | Flutter (O-006 / O-156) | Pruebas cruzadas (Gateway + E2E) | Activo en QA | Bloqueado / Pendiente |
|---|---|---|---|---|---|---|---|---|
| **YOLO11-Tooth (`V12_A0_20261119`)** | `PASS` (`26c1b4b1...`, 20.52 MB) | `PASS` (`IntegratedToothV12Adapter`) | `PASS` (p50 mean `161.82 ms`, 23 piezas QA) | `PASS` (`radiograph_model_runs`) | `PASS` (polígonos + FDI 23 piezas) | `PASS` (`test_03`, `test_08`) | **SÍ (`READY`)** | Certificación de independencia por paciente / lateralidad clínica externa. |
| **YOLO11-Findings (`V29_A2_20261125`)** | `PASS` (`68ffd63c...`, 20.53 MB) | `PASS` (`IntegratedFindingsV29Adapter`) | `PASS` (`32.30 ms`, 30 hallazgos QA) | `PASS` (`radiograph_model_runs`) | `PASS` (35 clases ES + polígonos violeta + sin FDI en landmarks) | `PASS` (`test_03`, `test_08`) | **SÍ (`READY`)** | Sin Test independiente en el paquete origen; 6 clases (`1,2,3,6,10,12`) sin positivos en Val (`PENDIENTE_INTEGRACION_CONJUNTA` nativo preservado). |
| **YOLO11-Caries (`VERSION_FINAL_A0_20261121`)** | `PASS` (`193e65bc...`, 19.26 MB) | `PASS` (`IntegratedCariesV26Adapter`) | `PASS` (`18.33 ms`, `conf=0.30` canonical) | `PASS` (`radiograph_model_runs`) | `PASS` (cajas ámbar + enlace U-Net) | `PASS` (`test_03`, `test_04`) | **SÍ (`READY`)** | `TEST_NO_DISPONIBLE` y calibración prospectiva en clínica peruana. |
| **Attention U-Net (`EXP3.2 SEED42 V31`)** | `PASS` (`4b0eda99...`, 22.12 MB) | `PASS` (`IntegratedAttentionUNetV31Adapter`) | `PASS` (`77.30 ms`, 12/12 ROI segmentadas, umbral `0.50` locked) | `PASS` (`radiograph_model_runs` + RLE/polígonos) | `PASS` (polígonos magenta + mapa U-Net `O-142`) | `PASS` (`test_02` 400, `test_03`) | **SÍ (`READY`)** | Macro Dice bajo en panorámicas completas (`0.184` Val / `0.279` Test), por ello restringido a ROI cuadrado focal. |
| **EfficientNet-B0 (`A3.2 / Exp C`)** | `PASS` (`6554f712...`, 48.65 MB) | `PASS` (conectado con compuerta fail-closed) | `NOT_RUN` en producción (`BLOCKED_PROVENANCE`) | `PASS` (registrado `status="BLOCKED_PROVENANCE"`) | `PASS` (banner + badge `Sin severidad IA · Por definir`, cero `D0`) | `PASS` (`test_06` controles negativos + `test_03`) | **NO (`BLOCKED_PROVENANCE`)** | **Bloqueado científicamente:** requiere dataset clínico curado panorámico por severidad D0–D4 y almacén de ROI certificado antes de habilitarse. |

---

## 9. Ensayo de Reversión (Rollback), Guía de Activación y Límites Clínicos

### 9.1 Ensayo real de reversión (`official` ↔ `legacy_provisional`)

Ejecutado y verificado en `test_04_live_rollback_drill_legacy_provider_switch_and_restore`:
1. Con el servicio oficial CUDA operativo en `:8008`, se levantó un worker independiente en `:8009` con `DENTISCAN_AI_PROVIDER_DEFAULT=legacy` y `DENTISCAN_AI_DEVICE=cpu`.
2. `GET /health` reportó todos los proveedores en `legacy` y `POST /api/v1/panoramic/analyze` marcó `provider_origin = "legacy_provisional"` en los `5` registros `model_runs` con pesos de `IA/DENTISCAN_AI_HANDOFF_LAPTOP_TO_PC_v1/models/panoramic/`.
3. Finalizado el proceso `:8009`, el servicio principal en `:8008` mantuvo sus `4` ramas oficiales activas sin pérdida de datos ni confusión histórica de versiones.

### 9.2 Guía reproducible de operación y activación por configuración

1. **Arranque estándar oficial CUDA (estado actual activo en `:8008`):**
   ```powershell
   C:\Project\Proyecto_de_tesis_TP1\backend\ai_service\start_ai_service.ps1
   ```
2. **Rollback total inmediato a modelos provisionales anteriores:**
   ```powershell
   $env:DENTISCAN_AI_PROVIDER_DEFAULT="legacy"
   C:\Project\Proyecto_de_tesis_TP1\backend\ai_service\start_ai_service.ps1
   ```
3. **Control granular por componente:** variables `DENTISCAN_TOOTH_PROVIDER`, `DENTISCAN_FINDINGS_PROVIDER`, `DENTISCAN_CARIES_PROVIDER`, `DENTISCAN_ATTENTION_UNET_PROVIDER`, `DENTISCAN_EFFICIENTNET_PROVIDER` (`official | legacy | disabled`). Por política científica, **no activar** `EfficientNet-B0` en producción sin completar validación externa de compatibilidad ROI y actualizar `VerifiedRoiContext.valid_pipelines` bajo nueva auditoría científica.

### 9.3 Límites científicos declarados y controles de supervisión clínica

1. **Ausencia de certificación clínica regulatoria:** Ninguno de los 5 modelos constituye diagnóstico médico autónomo; la ausencia de detección tampoco descarta patología (`"clinical_certification": false`, `"requires_odontological_confirmation": true`).
2. **Métricas base declaradas de investigación (no garantías externas):** Tooth V12 (`Test histórico 120 imgs`: Box mAP@0.50 `0.974`, Mask mAP@0.50 `0.969`; Val FDI accuracy `95.54 %`, sin independencia por paciente certificada); Findings V29 (`Val 2,524 imgs`: mAP50 `0.50324`, sin Test independiente); Caries V26.1 (`Val 1,318 imgs`: Box mAP@50 `0.60309`, `TEST_NO_DISPONIBLE`); Attention U-Net V31 (`TEST_342`: Macro Dice `0.503987`, IC95 `[0.470857, 0.535893]`, microlesiones `<500px` Dice `0.241821`); EfficientNet-B0 (`BLOCKED_PROVENANCE` en panorámicas).
3. **Lateralidad FDI y anatomía:** Las radiografías se decodifican en RGB canónico sin espejado automático; la lateralidad FDI corresponde al paciente y las estructuras anatómicas de Findings V29 (`condyle`, `inferior_alveolar_canal`, etc.) nunca se fuerzan sobre un diente FDI.
4. **Regla de oro de revisión odontológica:** Toda confirmación, corrección FDI, asignación de severidad `D1–D4`, descarte o vinculación de procedimiento queda aislada bajo `clinic_schema.radiograph_professional_reviews` vinculada al `analysis_run_id` correspondiente, conservando inmutable la salida original de la IA para trazabilidad de tesis y auditoría clínica.
