# Informe Científico y de Integración V31 — DentiScan Attention U-Net (EXP3.2)

## 1. Resumen Ejecutivo
Se ejecutó el preflight de integridad, la congelación formal del checkpoint seleccionado (**EXP3.2, SEED42, época 57**, `exp3_2_best.pt`, SHA-256 `4b0eda99edd3193bb684ca3da3cebdef1a15866a6d5b25eff2637053e8bd8a3f`) y la evaluación científica **única** en FP32 estricto sobre la partición reservada **TEST_342** (`n=342` radiografías positivas, nunca vistas durante entrenamiento, optimización ni selección).

El modelo alcanza en `TEST_342` un **Macro Dice de `0.503987`** (IC bootstrap exploratorio por imagen al 95%: `[0.470857, 0.535893]`) y un **Macro IoU de `0.391838`** (IC 95%: `[0.362285, 0.421072]`), con **F1 global por píxel de `0.660944`**, **precisión por píxel de `0.653011`** y **recall por píxel de `0.669072`**. La comprobación auxiliar ROI-only coincide exactamente con el resultado primario (`padding_fp_pixels_removed = 0`) porque las 342 imágenes de Test presentan relación de aspecto `1:1`.

El modelo se entrega como un **componente experimental de segmentación semántica binaria** sujeto obligatoriamente a supervisión odontológica, sin certificación clínica ni capacidad de clasificación de severidad de caries.

---

## 2. Preflight de Integridad, Congelación y Protocolo
- **Modelo congelado:** `AttentionUNet(in_channels=1, base_channels=16)` (`1,833,613` parámetros), carga `strict=True`, `0` NaN, `0` Inf.
- **Integridad de particiones (`PREFLIGHT_TEST_342.json`):**
  - `Train = 4,172`, `Val = 537`, `Test = 342`.
  - Solapamiento exacto entre Train/Val/Test por ID, SHA-256 de imagen y SHA-256 de máscara: **0**.
  - Imágenes o máscaras faltantes o corruptas: **0**.
  - Máscaras de referencia positivas en Test: **342 / 342** (`0` vacías).
  - **Independencia por paciente (`patient_independence_certified`):** **`false`** — los metadatos de Roboflow carecen de identificador de paciente; no se inventaron IDs ni se afirma independencia entre pacientes.
- **Protocolo congelado de inferencia:** escala de grises `'L'`, `LetterboxTransform(640)` (interpolación bilineal, relleno negro centrado, normalización `[0.0, 1.0]`), precisión `FP32` sin `AMP`, sin `TTA`, sin filtros morfológicos post-hoc, umbral fijo `sigmoid(logits) > 0.50`.
- **Telemetría de ejecución (`cuda:0`, RTX 4070 FP32, `batch_size=16`, `num_workers=0`):**
  - Inicio: `2026-11-25T19:35:52.322114` | Fin: `2026-11-25T19:36:03.255780` | PID: `2208`.
  - Duración total: **`10.685 s`** (`31.243 ms/imagen`, `32.01 img/s`).
  - VRAM pico asignada / reservada PyTorch: `3783.03 / 5156.0 MiB`; temperatura GPU `48.12 -> 48.22 °C`; liberación final verificada (`arbiter_final_status = FREE`).

---

## 3. Resultados Definitivos sobre TEST_342 y Análisis de Errores

| Métrica | Valor TEST_342 (n=342) | Notas Metodológicas |
|---|---:|---|
| **Macro Dice (Primario 640x640 = ROI-only)** | **0.503987** | Media por imagen; SD = `0.304180`; Mediana = `0.586380`; IQR = `[0.247515, 0.762381]`; Min = `0.0`, Max = `0.957877` |
| **IC 95% Bootstrap Macro Dice (exploratorio)** | `[0.470857, 0.535893]` | 10,000 remuestreos por imagen (`seed=42`, sin ID de paciente) |
| **Macro IoU** | **0.391838** | SD = `0.274998`; Mediana = `0.414807`; IC 95%: `[0.362285, 0.421072]` |
| **Precisión por píxel** | **0.653011** | `TP / (TP + FP)` sobre `140,083,200` px totales (`TP=1,648,439`, `FP=875,928`) |
| **Recall (Sensibilidad por píxel)** | **0.669072** | `TP / (TP + FN)` (`FN=815,331`); no equivale a sensibilidad por lesión o por paciente |
| **Especificidad por píxel** | **0.993635** | Calculada dentro de cohorte donde las 342 imágenes son positivas (`TN=136,743,502`) |
| **F1 por píxel / Dice global acumulado** | **0.660944** | Métrica micro/acumulada (distinta de Macro Dice) |
| **IoU global por píxel** | **0.493589** | Métrica micro/acumulada |
| **Imágenes con Dice = 0** | **38 (11.11%)** | `1` omisión completa (`pred_pixels=0`, `caries_cf289c64...`) + `37` falsas localizaciones sin solapamiento |
| **Pérdida de GT en Letterbox 640** | **0** | Ninguna máscara GT quedó vacía tras `LetterboxTransform(640)` |
| **FP eliminados por ROI-only** | **0 px** | Las 342 imágenes Test son cuadradas (`235` de `640x640` + `107` de `1280x1280`) |

### Distribución de Dice por Intervalos en TEST_342
- `Dice = 0`: **38** (`11.11%`)
- `0 < Dice < 0.2`: **40** (`11.70%`)
- `0.2 <= Dice < 0.5`: **68** (`19.88%`)
- `0.5 <= Dice < 0.7`: **84** (`24.56%`)
- `Dice >= 0.7`: **112** (`32.75%`)

---

## 4. Comparación Científica Val537 vs TEST_342

| Métrica | Val537 SEED42 (n=537) | TEST_342 (n=342) | Diferencia (Test - Val) |
|---|---:|---:|---:|
| **Macro Dice** | 0.479082 | **0.503987** | **+0.024905** |
| **Macro IoU** | 0.368837 | **0.391838** | **+0.023001** |
| **Precisión por píxel** | 0.658422 | 0.653011 | -0.005411 |
| **Recall por píxel** | 0.665249 | 0.669072 | +0.003823 |
| **Dice área < 500 px** | 0.207222 (n=129) | **0.241821** (n=48) | **+0.034599** |
| **Dice panorámicas no cuadradas** | 0.184229 (n=28) | N/A (n=0) | N/A |
| **Imágenes con Dice = 0 (%)** | 16.20% (87/537) | **11.11%** (38/342) | **-5.09 pp** |

### Explicación de la Diferencia Observada
1. **No debe interpretarse Test > Val (+0.0249 Dice) como mejora real de capacidad clínica:** la composición muestral difiere sustancialmente. `Val537` contiene `28` radiografías panorámicas no cuadradas (`Macro Dice = 0.184229`) y una proporción mayor de microlesiones `<500 px` (`129/537 = 24.0%`), mientras que `TEST_342` tiene `0` imágenes no cuadradas y menor proporción de `<500 px` (`48/342 = 14.0%`).
2. **Al comparar el subgrupo homogéneo de imágenes cuadradas**, `Val537 (square_509)` obtuvo **`0.495301` Macro Dice** y `TEST_342 (n=342)` obtuvo **`0.503987` Macro Dice** (`+0.008686`), confirmando una generalización consistente sin señales de sobreajuste ni degradación catastrófica respecto al rango multisemilla (`0.470935–0.479082`, `CV=0.92%`).
3. **Heterogeneidad crítica por fuente y resolución dentro de TEST_342:**
   - En `640x640` (`n=235`, dominado por `07_abarnas_cari_xray_v9` con `n=204` → `0.658491`), el Macro Dice asciende a **`0.606438`**.
   - En `1280x1280` cuadrado (`n=107`, 100% provenientes de `09_panoramic_xray_anomalies_v2`), el Macro Dice cae a **`0.278977`** (`24.30%` con `Dice=0`), ya que la inspección visual demuestra que estas muestras son panorámicas completas encuadradas dentro de lienzos cuadrados `1280x1280` que al reescalarse a `640x640` reducen las caries focales a manchas submilimétricas.

---

## 5. Limitaciones Científicas y Supervisión Clínica Obligatoria
- **Uso restringido a asistencia experimental:** NO sustituye al odontólogo ni constituye diagnóstico clínico autónomo.
- **No clasifica severidad:** realiza únicamente segmentación binaria (`caries` vs `fondo`); no estima profundidad ni estadio ICDAS.
- **Pérdida severa en lesiones pequeñas:** en `<500 px` el Macro Dice es `0.241821` con `39.58%` de casos con `Dice=0`.
- **Limitación en panorámicas:** bajo desempeño tanto en panorámicas rectangulares (`Val537`: `0.184229`) como en panorámicas cuadradas `1280x1280` (`Test342`: `0.278977`).
- **Falsos positivos frecuentes:** `99.42%` (`340/342`) de imágenes presentan al menos un píxel falso positivo (`2,561 px/imagen` en media), y `37` casos exhiben falsa localización totalmente desalineada (`Dice=0`).
- **Sin certificación clínica ni independencia de pacientes demostrada:** la estabilidad multisemilla (`CV=0.92%`) refleja repetibilidad numérica del entrenamiento, **no** validación clínica externa ni independencia por paciente.

---

## 6. Arquitectura e Integración Técnica en DentiScan

### Relación con el Servicio Existente (`Proyecto_de_tesis_TP1`)
La inspección no invasiva del servicio de IA en `Proyecto_de_tesis_TP1/IA/DENTISCAN_AI_HANDOFF_LAPTOP_TO_PC_v1/inference/panoramic/panoramic_pipeline.py` evidenció una especificación heredada desactualizada que esperaba un Attention U-Net de `in_channels=3`, `base_features=32` y entrada `256x256`.

Este paquete independiente (`Attention-UNet/`) entrega el **adaptador actualizado `AttentionUNetIntegrationAdapter`** (`integration/adapter.py`) alineado al modelo oficial congelado (`in_channels=1`, `base_channels=16`, `Letterbox 640x640`), sin alterar aún los servicios vivos ni otros modelos.

### Flujo de Conexión Recomendado
1. Instanciar `AttentionUNetIntegrationAdapter(device="auto")` al iniciar el trabajador FastAPI (cargando `models/exp3_2_best.pt` y verificando su SHA-256 sin tocar datasets).
2. Enviar radiografías periapicales/bitewing directamente o recortes ROI producidos por `YOLO11-Tooth` / `YOLO11-Caries` acompañados de `panoramic_context = {"panoramic_width", "panoramic_height", "roi_bbox_xyxy"}`.
3. `postprocess_coordinates.inverse_letterbox_masks()` recorta estrictamente la zona activa `[pad_top:pad_top+new_h, pad_left:pad_left+new_w]` (descartando bandas negras de Letterbox) y reescala la máscara binaria (`NEAREST`) a `(orig_w, orig_h)` junto con componentes conexos (`bbox_xyxy`, `polygon_xy`, `area_px`).
4. Si existe `panoramic_context`, `reproject_xy_to_panoramic()` traslada cajas, centroides y polígonos al lienzo panorámico completo manteniendo los metadatos de advertencia clínica (`clinical_guardrails.review_required = true`).
