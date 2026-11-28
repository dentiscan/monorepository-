# DENTISCAN — INFORME TÉCNICO DE CORRECCIÓN DE SEVERIDAD Y VERIFICACIÓN DE LAS 4 IA OPERATIVAS EN QA (V3)

**Fecha de emisión:** `2026-11-26`  
**Proyecto:** DentiScan (`C:\Project\Proyecto_de_tesis_TP1`)  
**Estado global de integración V2 en QA:** **`PARTIAL — 4/5 MODELOS OFICIALES OPERATIVOS EN QA`**  
**Estado de EfficientNet-B0 A3.2 en panorámica:** **`BLOCKED_PROVENANCE` / `NOT_RUN`** *(Compuerta Fail-Closed íntegra y activa)*

---

## 1. Causa Raíz del `D1` Predeterminado y del Fallo de Persistencia en Edición Directa (`O-009 → O-068`)

La auditoría técnica de extremo a extremo identificó **tres causas raíz superpuestas**:

1. **Autoadjudicación / valores por defecto en ausencia de severidad (`null` / `BLOCKED_PROVENANCE`):**
   - Cuando `EfficientNet-B0 A3.2` bloqueaba la inferencia panorámica (`predicted_severity: null`, `severity_status: "BLOCKED_PROVENANCE"`), múltiples pantallas y constructores de payload (tanto en Flutter como en el mapeador de evolución 3D) caían por defecto en **`D1`**, **`Inicial (D1)`**, **`Moderada (D2)`** o preseleccionaban `D1` en formularios (`O-009`).
   - Adicionalmente, en `O-035` y flujos de catálogo/presupuesto (`O-011`, `O-012`, `O-064`, `O-070`, `O-022`, `O-036`) podían propagarse etiquetas sintéticas aun cuando el hallazgo provenía de un detector sin clasificador de severidad o de un servicio general sin pieza dental.
2. **Mezcla semántica entre procedencia IA vs. dictamen del odontólogo:**
   - El sistema no separaba con campos explícitos la predicción automática original (`ai_severity`) del dictamen manual clínico (`severity`) ni distinguía los estados **`BLOCKED_PROVENANCE`**, **`UNDETERMINED`**, **`AI_PREDICTED`**, **`PROFESSIONAL_CONFIRMED`** y **`PROFESSIONAL_CORRECTED`**.
3. **Pérdida silenciosa al aprobar directamente tras editar en `O-009` (`O-032`):**
   - En la verificación en vivo sobre `emulator-5554`, al editar un hallazgo pendiente (`PENDING`) desde `O-009`, `_editAiFinding` en `o032_ai_panoramic_viewer_screen.dart` marcaba `'visual_status': 'EDITED'`, pero **conservaba `'action': 'PENDING'`**. Luego `_openFinalValidationDialog` y `_saveReviewAndNavigateToCaseClosing` filtraban exclusivamente `action == 'CONFIRMED'`, provocando que `O-068` mostrara **`Hallazgos confirmados: 0`** y persistiera **`reviewed_findings_json = []`** en PostgreSQL si el odontólogo no pulsaba previamente el botón de check manual (`_acceptFinding`).

---

## 2. Archivos Modificados y Arquitectura de la Corrección (Backend, Frontend y Persistencia)

### 2.1. Backend FastAPI Gateway (`C:\Project\Proyecto_de_tesis_TP1\backend\gateway\app\api\v1\`)
- **[radiographs.py](file:///C:/Project/Proyecto_de_tesis_TP1/backend/gateway/app/api/v1/radiographs.py):**
  - `ReviewedFindingItem` (`L463–L480`): separa explícitamente `severity: Optional[str]` (dictamen del odontólogo, `None` si pendiente/por definir), `ai_severity: Optional[str]` (predicción IA original), `severity_status` (`BLOCKED_PROVENANCE | UNDETERMINED | AI_PREDICTED | PROFESSIONAL_CONFIRMED | PROFESSIONAL_CORRECTED`) y `severity_source`.
  - `_persist_panoramic_analysis_run` (`L564`): persiste `severity_status` real (`"BLOCKED_PROVENANCE"` desde `clinical_governance`), sin fabricar `D1`. En resúmenes de texto (`L1312`), solo añade `[Severidad: ...]` cuando `f.severity` existe realmente.
- **[patient_3d_model.py](file:///C:/Project/Proyecto_de_tesis_TP1/backend/gateway/app/api/v1/patient_3d_model.py):**
  - `_parse_severity` (`L123–L137`): devuelve **`"NONE"`** cuando falta clasificación explícita o cuando aparece `"SIN SEVERIDAD"`, `"POR DEFINIR"` o `"NO CLASIFICAD"`, sin recurrir a `"D1"` (`L316–L318`, `L395` `severity_rank`).

### 2.2. Frontend Flutter (`C:\Project\Proyecto_de_tesis_TP1\frontend\lib\features\`)
- **[o032_ai_panoramic_viewer_screen.dart](file:///C:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/radiographs/presentation/screens/o032_ai_panoramic_viewer_screen.dart):**
  - Estado explícito `_severityStatus` (`L136`, `L242–L296`, `L1035–L1041`), renderizado de **`Sin severidad IA · Por definir`** cuando el estado es `BLOCKED_PROVENANCE` / `NOT_RUN` / `UNAVAILABLE` / `UNDETERMINED` (`L2539–L2540`, `L3256–L3266`, `L4469–L4470`) y banner institucional Fail-Closed (`L2631–L2635`).
  - Corrección quirúrgica del flujo `O-009 → O-068`: `_editAiFinding` transiciona `'PENDING'` a **`'CORRECTED'`** cuando el odontólogo edita/confirma hallazgo o severidad (`L1392–L1428`), y `_openFinalValidationDialog` / `_saveReviewAndNavigateToCaseClosing` contabilizan y guardan tanto `'CONFIRMED'` como `'CORRECTED'` (`L1833`, `L2039`, `L2080`), además de aceptar `MANUAL_EDITED` / `CORRECTED` en restauración desde servidor.
- **[o065_findings_review_screen.dart](file:///C:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/radiographs/presentation/screens/o065_findings_review_screen.dart):**
  - Nunca asigna `D1` ante valores vacíos (`L434–L453`); muestra **`Severidad IA: Sin severidad IA · Por definir`** (`L705–L712`) cuando `item['ai_severity'] == null` y diferencia `AI_PREDICTED`, `PROFESSIONAL_CONFIRMED`, `PROFESSIONAL_CORRECTED`, `BLOCKED_PROVENANCE` y `UNDETERMINED`.
- **[o009_add_treatment_screen.dart](file:///C:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/patients/presentation/screens/o009_add_treatment_screen.dart):**
  - `_selectedSeverity` inicializa en **`null`** (`L147`, `L177–L178`) cuando no existe severidad previa válida, sin preseleccionar `D1`–`D4`.
- **[o011_treatment_plan_screen.dart](file:///C:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/patients/presentation/screens/o011_treatment_plan_screen.dart)** (`L1187`), **[o012_treatment_budget_screen.dart](file:///C:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/patients/presentation/screens/o012_treatment_budget_screen.dart)** (`L323`, `L1037`), **[o064_add_treatment_condition_screen.dart](file:///C:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/patients/presentation/screens/o064_add_treatment_condition_screen.dart)** (`L708`), **[o070_patient_chat_screen.dart](file:///C:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/communications/presentation/o070_patient_chat_screen.dart)** (`L2554`): muestran `'Sin severidad · Por definir'` y evitan inventar severidades en servicios generales.
- **[o022_patient_clinical_profile_screen.dart](file:///C:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/patients/presentation/screens/o022_patient_clinical_profile_screen.dart)** (`L1764–L1776`), **[o035_radiographs_reception_screen.dart](file:///C:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/patients/presentation/screens/o035_radiographs_reception_screen.dart)** (`L139`, `L223–L235`, `L682`), **[o036_treatment_plan_screen.dart](file:///C:/Project/Proyecto_de_tesis_TP1/frontend/lib/features/patients/presentation/screens/o036_treatment_plan_screen.dart)** (`L104`): erradican el mock `'Inicial (D1)'` / `'Moderada (D2)'` y reflejan `'Sin severidad IA · Por definir'` / `'Por definir'`.

### 2.3. Cobertura en Tests Agregada
- **[o065_severity_governance_test.dart](file:///C:/Project/Proyecto_de_tesis_TP1/frontend/test/o065_severity_governance_test.dart)** y **[test_o065_default_d1_fix_qa.py](file:///C:/Project/Proyecto_de_tesis_TP1/tests/test_o065_default_d1_fix_qa.py)** verifican que `ai_severity: null` no fabrica `D1` ni en visor, ni en `O-065`, ni en el modelo 3D, y que editar `D3` en `O-009` permite aprobar en `O-068` conservando `ai_severity: null`.

---

## 3. Verificación en Emulador Android (`emulator-5554`), PostgreSQL QA y Pruebas Automatizadas

### 3.1. Flujo E2E Real en `emulator-5554` y Persistencia en `dentiscan_test_db:5433`
- **Evidencia visual capturada (`docs/screenshots/v3_qa/`):**
  - `01_o006_visor_sin_severidad_ia.png`: Visor `O-006` con banner `BLOCKED_PROVENANCE` y badge `Sin severidad IA · Por definir`.
  - `02_o065_revision_sin_d1_default.png`: Auditoría `O-065` sin `D1` fabricado (`Severidad IA: Sin severidad IA · Por definir`).
  - `03_o156_capas_ia.png`: Selector de capas IA (`O-156`) reflejando los 4 modelos activos y EfficientNet bloqueado.
  - `04_o009_sin_d1_preseleccionado.png`: Formulario `O-009` sin ningún chip `D1–D4` preseleccionado.
  - `05_o006_manual_d3.png`, `06_o065_manual_d3_audit.png`, `07_o068_cierre_caso.png`, `08_o035_sin_mock_d1.png`: Verificación visual de clasificación manual `D3`, auditoría `O-065` y recepción `O-035` sin mocks `D1`.
  - **`09_o068_cierre_post_fix_d3.png`** *(post-fix `O-032`)*: Caso `#23F47B23` editado directamente en `O-009` (`D3` + `Resina Compuesta` `S/ 120.00`) → `O-068 · Validación Clínica Final` mostró **`Hallazgos confirmados: 1`** → `Cierre de Caso` (`Listo para plan`, `v1.0 · 26/11/2026 13:58 (PET)`).
  - **PostgreSQL QA verificada (`clinic_schema.radiograph_professional_reviews`, `review_id = 4b17b1fa-b678-4a03-bbd9-26881b68ddab`, `radiograph_id = 87878456-3689-44cc-aaaf-a15039fca53d`):**
    - `status: "VALIDATED_BY_DENTIST"`
    - `action: "CORRECTED"`, **`severity: "D3"`**, **`ai_severity: null`**, **`severity_source: null`**, `severity_status: "PROFESSIONAL_CONFIRMED"`, `procedure: "Resina Compuesta"`, `price: 120.0`, `visual_status: "EDITED"`.
  - **`10_persistencia_post_restart_o006.png`:** Tras `adb shell am force-stop com.dentiscan.frontend`, relanzar la app y reabrir el caso, `O-006` reconstruyó exactamente **`D3 · Confirmado`**, **`MODIFICADO`**, **`Resina Compuesta · S/ 120.00`** sin autoadjudicar severidad IA.

### 3.2. Resultados de Suites Ejecutadas Tras el Último Cambio

| Suite / Alcance | Comando | Resultado Exacto Observado |
| :--- | :--- | :--- |
| **Flutter Widgets y Flujo (`5` archivos)** | `flutter test test/o065_severity_governance_test.dart test/panoramic_ai_v2_overlay_test.dart test/clinical_data_consistency_test.dart test/o064_o009_general_vs_finding_test.dart test/o011_o012_full_figma_flow_test.dart` | **`+28: All tests passed!`** (`0` fallos, `0` skips) |
| **Backend IA Service V2 (Adapters + Orquestador)** | `backend\ai_service\.venv\Scripts\python.exe -m pytest backend\ai_service\tests\test_official_adapters_and_orchestrator_v2.py -v` | **`8 passed in 14.66s`** (`0` fallos) |
| **QA Aislado (`dentiscan_test_db:5433` + Gateway `8005` + AI `8008`)** | `$env:DENTISCAN_TEST_ENV='isolated_qa'; python -m pytest tests\test_o065_default_d1_fix_qa.py tests\test_patient_3d_model_security_and_evolution_qa.py tests\test_patient_intraoral_ai_integration.py tests\test_v2_5ia_panoramic_e2e_qa.py -v` | **`16 passed in 84.60s`** (`0` fallos, incluye prueba live de rollback legacy/oficial) |

---

## 4. Verificación Individual de los 5 Modelos Oficiales en GPU CUDA (`docs/qa_evidence_v3/4ia_technical_verification.json`)

**Hardware y rendimiento global en inferencia conjunta (`/api/v1/panoramic/analyze`):**
- **Dispositivo:** `cuda:0` — **NVIDIA GeForce RTX 4070**
- **Consumo VRAM medido:** Antes `0.0 MB` → Modelos cargados `61.37 MB` → **Pico VRAM `639.43 MB`** → Tras descarga `100.96 MB`
- **Latencia total de ejecución simple:** **`1054.53 ms`**
- **Estado global devuelto:** `pipeline_status: "PARTIAL"`, `active_models_operational: 4`, `blocked_models: ["efficientnet_b0"]`

| Modelo Oficial | Versión Activa | SHA-256 Verificado (1.ENVIO = Repo TP1) | Estado en QA | Detecciones / Salida y Latencia (`4ia_technical_verification.json`) |
| :--- | :--- | :--- | :---: | :--- |
| **`YOLO11-Tooth`** | `V12_A0_20261119` (`20,522,404 B`) | `26c1b4b13c48539e4ee11cea5d7e0fb9b69ec175212590ab934195ae7aaad587` | **`READY / SUCCESS`** | `23` piezas dentales FDI detectadas en **`599.18 ms`** |
| **`YOLO11-Findings`** | `V29_A2_20261125` (`20,530,084 B`) | `68ffd63c0e157ae8dceedb375a674d58f30789ee552b30fbe1ae92b77a522de5` | **`READY / SUCCESS`** | `30` hallazgos detectados en **`121.45 ms`**; contrato FP16 verificando secuencia `fp16_1=true, fp16_2=true, fp32_3=false` |
| **`YOLO11-Caries`** | `VERSION_FINAL_A0_20261121` (`19,263,194 B`) | `193e65bc076ccfd63f0cd4c5e990e57aabf0407f442ac4db472511ebae5d88af` | **`READY / SUCCESS`** | `1` sospecha (`det_caries_bcbea1_001`) en **`215.82 ms`**; caso vacío devuelve `0` (`empty_caries_status: "SUCCESS"`) |
| **`Attention U-Net`** | `1.0.0-v31-exp3.2-seed42` (`22,118,451 B`) | `4b0eda99edd3193bb684ca3da3cebdef1a15866a6d5b25eff2637053e8bd8a3f` | **`READY técnico / SUCCESS`** | **`73.39 ms`**; máscara no vacía (`unet_status: "OK"`, `mask_area_pixels: 593`, `decoded_roi_pixels: 593` RLE exacto, `LOCKED_THRESHOLD=0.50`, `autocast enabled=False`) |
| **`EfficientNet-B0`** | `VERSION_A3_2_INTEGRACION_20261122` (`48,648,331 B`) | `6554f71223d0438d4c4f908e66eca2e2a89fe7125fda38f7a46c83bb380c1adc` | **`BLOCKED_PROVENANCE` / `NOT_RUN`** | **`0.0 ms`**, `predicted_severity: null`, `severity_classification_enabled: false`, bloqueado por compuerta Fail-Closed (`FORBIDDEN_BYPASS_PIPELINES`) |

### Controles Adicionales Verificados (`4ia_technical_verification.json`)
- **Asociación Tooth–Caries (`ToothLesionAssociationService`):** `det_caries_bcbea1_001` → `associated_fdi: "13"`, `association_status: "CONFIRMED"`, `candidate_fdis: ["13"]`. En la cohorte adicional no-Test de 26 OPGs (`80` detecciones): `69 CONFIRMED`, `5 AMBIGUOUS_INTERPROXIMAL`, `6 ORPHAN_UNASSOCIATED`.
- **Concurrencia (`concurrency_2threads`):** `2` hilos simultáneos completaron con respuesta idéntica estable (`idx=1` y `idx=2`: `status="PARTIAL", teeth=23, caries=1, findings=30`).
- **Regresión, Rollback y Gobernanza:** Confirmados mediante `test_04_live_rollback_drill_legacy_provider_switch_and_restore` y `clinical_governance` (`requires_odontological_confirmation: true`, `autonomous_diagnosis: false`, `clinical_certification: false`).

---

## 5. Geometría de ROIs Actuales y Evidencia Científica Complementaria (`V3_REVISION_20261126`)

- **ROI Focal Actual en Producción/QA V2 (`attention_unet_v31_adapter.py`):** Recibe `YOLO11_CARIES_FOCAL_ROI` generado mediante `build_focal_lesion_roi(..., context_expansion=1.6, min_side_px=96)` en escala de grises (`L`), sin modificar mientras no concluya la Fase 2.
- **Comparativa Geométrica Empírica A–E en RTX 4070 CUDA (`logs/03_benchmark_centralizado_roi_no_test.json`, pico VRAM `452.68 MB`, `26` OPGs no-Test / `80` caries):**
  - `B_Focal_0pct` (`YOLO11-Caries` bruto): mediana `27.5 px`, **`61.25% < 32 px`** (`30.00% < 16 px`) → incompatible directamente con `MIN_IMAGE_DIMENSION = 32` de A3.2.
  - **`C_Combined`** (`Tooth Crown65 ∪ Caries Focal`): **`80/80 (100%)` cobertura**, mediana `60.0 px`, **`0.00% < 16 px`**, razón de aspecto `1.765` → **estrategia candidata primaria para Fase 2**.
  - `D_Findings`: solo **`18/80 (22.50%)`** de intersección con caries reales (incluyendo `8 filling`, `4 bone_loss`, `3 implant`, `1 crown`, `1 root_piece`, `1 periapical_lesion`) → descarta sustituir `YOLO11-Caries` por `Findings`.
  - **`E_AttUNet_Mask_20pct`**: `79/80 (98.75%)`, mediana `62.0 px`, **`8.86% < 32 px`**, razón de aspecto `1.333` (`1` máscara vacía requiere respaldo `C_Combined`).
- **Compuerta Científica de Protección a EfficientNet-B0:** Existen **`0` etiquetas reales `D0–D4` sobre radiografías panorámicas** en todo el PC/repositorio (los `11,824` ROIs de EfficientNet-B0 son 100% `Categoría G` intraoral/bitewing con sesgo de escala/fuente comprobado por control negativo y `61` subestimaciones `D3 → D0` en `Exp C`). Por tanto, **la compuerta `BLOCKED_PROVENANCE` permanece intacta** hasta completar la revisión odontológica piloto de Fase 2 (`1,200 ROIs` vía `05_PLANTILLA_ANOTACION_ODONTOLOGICA.xlsx`).

---

## 6. Respuestas Verificables de Cierre (Preguntas `1–20`, Sección 23 del Prompt V3)

1. **Composición real de EfficientNet-B0 (estrategia, fuente, clase y split):** `11,824` ROIs totales (`8,304 Train / 1,762 Val / 1,758 Test sellado`, `0` fugas por supergrupo), `100% Categoría G` intraoral/bitewing/diente-único (`0` OPGs): `STRAT_A_REGION_DENTAL` (`6,010`: `Iqbal 4,199`, `Gabriels 1,615`, `USU 196`) aporta **`100%` de `D0` (`3,636`), `100%` de `D1` (`582`)** y `1,792 D3`; `STRAT_B_LESION_LOCALIZADA` (`5,814`: `Bitewing_v1 1,042`, `Mike_v4 4,772`) aporta **`100%` de `D2` (`3,112`, mediana `14–17 px`, hasta `100% < 32 px`)**, `2,396 D3` y **`100%` de `D4` (`306`, mediana `88 px`)**.
2. **Contexto visual real de `Attention U-Net V31`:** En `Train (4,172)`, **`61.03%` (`2,546`)** son recortes intraorales/sectoriales (`abarnas 2,335`, `tcc 137`, `deneme 74`) y **`38.97%` (`1,626`)** son OPGs reencuadradas en lienzo cuadrado `1:1` (`panoramic_xray_anomalies 1,551`, `shuimoo 39`, `mouth 17`, `anno 15`, `face 4`), con **`0%` OPGs rectangulares nativas en Train**; en `val_537_clean_v19` (`10` IDs cuarentenados de `547` físicos), hay `313` intraorales/parciales, `196` OPGs `1:1` y **`28` OPGs rectangulares nativas** (`1615x840`).
3. **Imágenes y contexto de `YOLO11-Caries`:** `10,537` Train (`31,283` cajas) y `1,318` Val (`3,895` cajas) mayormente OPGs (`Liodon 4,700/588`, `panoramic_anomalies 2,980/373`, `ShuiMoo 1,579/197`, `opg_caries_v1 780/98`, `Pediatric 59/7`, subconjuntos India OPG) más `Deneme` (`112/14` parcial sectorial, no OPG). Predominan microlesiones: **`56.53%` Train / `56.69%` Val** miden **`< 32 px` nativos** (`67.54% / 67.47%` reescaladas a `1024 px`).
4. **Evidencia geométrica que aporta `YOLO11-Findings`:** Sobre `35,922` Train (`293,185` instancias: `268,487` máscara / `24,698` `box_only`) y `2,524` Val (`18,578`: `16,417` máscara / `2,161` `box_only`), tiene `6` clases sin soporte Val (`[1,2,3,6,10,12]`) y en el benchmark sobre `80` caries reales solo solapa **`18/80 (22.50%)`** (8 `filling`, 4 `bone_loss`, 3 `implant`, 1 `crown`, 1 `root_piece`, 1 `periapical_lesion`), aportando **contexto periférico complementario** (restauraciones/lesión periapical para prioridad), **no localización primaria ni sustituto de `YOLO11-Caries`**.
5. **ROIs dentales construibles con `YOLO11-Tooth V12`:** A partir de `1,454` Train (`38,873` polígonos FDI) y `154` Val (`3,936`, mediana `76 px` ancho y razón `H/W = 2.43`, `2.15%` pares `IoU>=0.10`), construye `A_Tooth_Full`, **`A_Tooth_Crown65`** (`92.5%` cobertura, `60.0 px` med, ideal para candidatos sanos `D0`) y, combinado con Caries Focal, **`C_Combined`** (`100%` cobertura `80/80`, `0% < 16 px`, `60.0 px` med).
6. **Significado histórico de `YOLO11_FINDINGS_ROI`:** Etiqueta de `source_pipeline` diseñada en el chat especializado de EfficientNet-B0 (`V-A3`, `CONTRATO_INTERFAZ_TECNICA.md`) bajo la premisa de que `YOLO11-Findings` recortaría los dientes con hallazgos antes de invocar al clasificador de severidad; no refleja la arquitectura real posterior del orquestador V2 (`YOLO11_CARIES_ROI`).
7. **Significado histórico de `SEGMENTATION_PIPELINE`:** Segundo identificador admitido en `VerifiedRoiContext` de A3.2 pensando en un flujo genérico de segmentación previa del diente/lesión; en TP1 no debe usarse como alias artificial de `YOLO11_CARIES_ROI` ni puenteo sin validación clínica panorámica.
8. **Reutilización de constructor compartido de ROI sin alterar contratos:** **Sí.** `PanoramicRoiConstructor` (`19_PROPUESTA_CONSTRUCTOR_CENTRALIZADO_ROI.md`) puede consumir salidas estables de `Tooth`, `Caries`, `Attention U-Net` y `Findings` dejando intactos `attention_unet_v31_adapter.py` (`YOLO11_CARIES_FOCAL_ROI`, `1.6x`, `96 px`) y las firmas A3.2 de EfficientNet-B0.
9. **Panorámicas únicas y autorizadas:** En `09_ESTIMACION_DATOS...json`: `74,120` registros panorámicos válidos (`88,885` escaneados con `38` archivos `0 B`), **`56,927` OPG únicas `SHA-256`** (`23,114` clusters perceptuales `r=0.985`), de las cuales **`51,159` SHAs / `21,066` clusters** están estrictamente **fuera del Test sellado 5-IA (`5,543` SHAs)**; en QA local hay además `3` archivos pixel-únicos OPG autorizados (`Q01_TP1_QA_Assets`, funcionales únicamente). Para uso comercial limpio fuera de Test y tras excluir `K01`, `NTU` y `OralXrays-9 (CC BY-NC 4.0)` quedan **`2,650` clusters perceptuales con caries** sujetos a limpieza de PII visual y confirmación de licencia CC BY/MIT/CC0.
10. **Panorámicas con anotaciones de detección o segmentación:** `13,896` OPGs únicas `SHA-256` / `7,953` clusters perceptuales fuera de Test contienen anotaciones de caries (`646,609` anotaciones canónicas totales sumando las `34` fuentes: `C=130,545` FDI, `E=222,767` AU-OPG OBB, `D=169,889` Findings sin caries, `B=62,377` OPGs con caries).
11. **Panorámicas con etiquetas fiables de severidad `D0–D4`:** **`0` (`cero`).** Ninguna OPG en disco tiene hoy etiquetas reales `D0–D4`.
12. **Pacientes independientes verificables:** Ninguna fuente pública incluye IDs longitudinales verificables de paciente; la máxima aproximación independiente reproducible son **`23,114` clusters perceptuales globales (`21,066` fuera de Test 5-IA; `7,953` con caries fuera de Test)** más `3` OPGs QA en TP1 (`1` duplicado perceptual de ShuiMoo/F03/C06/K01 y `1` idéntico a `F01/val`).
13. **Regiones que requieren revisión odontológica:** Para el piloto mínimo de factibilidad (`09_ESTIMACION_DATOS...`), **`1,200` ROIs** (`D0=300, D1=180, D2=260, D3=300, D4=160`; `40` candidatas piloto iniciales no-Test ya cargadas en `05_PLANTILLA_ANOTACION_ODONTOLOGICA.xlsx`), escalando a **`3,500` ROIs** (`D0=900, D1=550, D2=750, D3=900, D4=400`) si se requiere fine-tuning panorámico completo.
14. **Datos que faltan para evaluar A3.2:** Faltan el **`100%` (`1,200` piloto / `3,500` completa)** de etiquetas `D0–D4` panorámicas validadas por doble lectura odontológica ciega ($\kappa \ge 0.70$) sobre ROIs estandarizados (`C_Combined` / `E_AttUNet_Mask_20pct`).
15. **Estrategias a comparar en la siguiente fase:** **`C_Combined` (`Tooth Crown65 ∪ Caries Focal`)**, **`E_AttUNet_Mask_20pct` (con fallback a `C_Combined`)**, **`A_Tooth_Crown65`** (especialmente útil en `D0` y lesiones extensas asociadas) y **`B_Focal_20pct`** frente a `B_Focal_0pct` como línea base, siempre agrupando splits por `perceptual_cluster_id`.
16. **¿Se corrigió completamente el `D1` predeterminado?** **Sí**, en backend (`patient_3d_model.py`, `radiographs.py`) y Flutter (`O-006`, `O-065`, `O-068`, `O-009`, `O-011`, `O-012`, `O-022`, `O-035`, `O-036`, `O-064`, `O-070` y transición `CORRECTED` en `O-032`), verificado por `+28` tests Flutter, `16` tests QA, `8` tests IA service y prueba E2E + reinicio en `emulator-5554` y PostgreSQL QA.
17. **¿Las cuatro IA continúan operativas en QA?** **Sí:** `YOLO11-Tooth V12 A0`, `YOLO11-Findings V29 A2`, `YOLO11-Caries V26.1 A0` y `Attention U-Net V31 EXP3.2 SEED42` (`READY` / `SUCCESS` en GPU RTX 4070 CUDA, `PARTIAL — 4/5`).
18. **¿Se conservaron los checkpoints originales?** **Sí**, al 100% sin reentrenamiento ni modificación (`10_RUTAS_Y_HASHES_CHECKPOINTS.json` confirma igualdad exacta de bytes y SHA-256 entre entrenamiento, `1.ENVIO PARA LA APLICACION` y `Repo TP1`).
19. **¿Evaluación directa de A3.2 o nueva cohorte etiquetada primero?** **Requiere primero construir y validar la cohorte panorámica piloto etiquetada (`1,200 ROIs` D0–D4 reales)** antes de medir `A3.2` *zero-shot*; desbloquearlo hoy sin verdad terreno panorámica violaría la validez científica (y es muy probable que tras medir la cohorte piloto haga falta adaptación/calibración en Fase 3).
20. **Limitaciones que permanecen:** `0` etiquetas OPG `D0–D4` actuales; sesgo de escala/origen en Categoría G; baja sensibilidad `D1` (`40.00%`) y `61` errores `D3 → D0` en `Exp C`; ausencia de OPGs rectangulares nativas en `Train` de `Attention U-Net`; `56.69%` de cajas `YOLO11-Caries < 32 px`; `6` clases sin soporte Val y supervisión mixta en `Findings`; PII visual quemada en subconjuntos India; restricciones no comerciales en `OralXrays-9` (`CC BY-NC`) y falta de licencia primaria en `LokiSilvres`/`Mostafa`; ausencia de certificación clínica regulatoria.
