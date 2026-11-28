# MODEL CARD — DentiScan Attention U-Net (EXP3.2 SEED42)

## Model Details
- **Model ID:** `dentiscan-attention-unet-caries-seg`
- **Version:** `1.0.0-v31-exp3.2-seed42`
- **Architecture:** `AttentionUNet(in_channels=1, base_channels=16)` (`1,833,613` parameters; FP32 `torch.float32`)
- **Selected Checkpoint:** `models/exp3_2_best.pt` (EXP3.2, `SEED42`, Best Epoch `57` of `77` executed, Early Stopping patience `20/20`)
- **Checkpoint SHA-256:** `4b0eda99edd3193bb684ca3da3cebdef1a15866a6d5b25eff2637053e8bd8a3f` (`22,118,451` bytes)
- **Architecture Module SHA-256:** `965fa59745fd69b4477f85dd1ebf8bada779f84ca436e684d985a6617be0ad44`
- **Preprocessing:** Grayscale (`L`) → centered `LetterboxTransform(target_size=640)` (`BILINEAR` for image, `0` black padding, normalization `[0.0, 1.0]`)
- **Inference Protocol:** Deterministic FP32 (`amp_enabled=False`, `tta_enabled=False`), `sigmoid(logits) > 0.50`, no morphological post-processing.

## Intended Use & Scope
- **Intended Task:** Binary **semantic segmentation** of suspected carious lesion pixels in cropped/square dental radiographs (primarily periapical / bitewing / tooth ROI crops) as an **experimental dental AI assistance component**.
- **Out-of-Scope / NOT Supported:**
  - NOT an autonomous clinical diagnostic system.
  - NOT clinically certified (`clinical_certification: false`, `review_required: true`).
  - Does **NOT** classify caries severity, stage, ICDAS depth, or tooth pathology type (segmentation only).
  - Do **NOT** deploy on full wide-field panoramic radiographs without prior tooth/ROI cropping or panoramic-specific retraining/calibration.

## Training & Validation Data
- **Train Split:** `4,172` images (annotated caries masks)
- **Validation Split (`Val537`):** `537` images (`509` square, `28` non-square panoramic; multi-source Roboflow dental curation V12.1)
- **Reserved Test Split (`TEST_342`):** `342` images (`235` at `640x640`, `107` at `1280x1280` square from `09_panoramic_xray_anomalies_v2`, `0` non-square panoramics; all `342` contain positive GT masks)
- **Isolation & Patient Independence:** Exact image/mask SHA-256 and ID preflight confirmed `0` cross-split duplicates (`4172 / 537 / 342`). However, dataset metadata lacks patient identifiers (`patient_independence_certified: false`); patient-level independence across splits cannot be verified.

## Quantitative Performance Summary (FP32, Threshold > 0.50)

### 1. Multi-Seed Validation Reproducibility (`Val537`, `n=537`)
- **SEED42 (Selected, Ep 57):** Macro Dice `0.479082` | Macro IoU `0.368837` | Pixel Precision `0.658422` | Pixel Recall `0.665249` | `Dice=0`: `87 (16.20%)`
- **SEED43 (Ep 77):** Macro Dice `0.470935` | Macro IoU `0.365385` | `Dice=0`: `94`
- **SEED44 (Ep 90):** Macro Dice `0.477788` | Macro IoU `0.371044` | `Dice=0`: `89`
- **3-Seed Mean ± Std:** Macro Dice `0.475935 ± 0.004378` (`CV = 0.92%`) | Macro IoU `0.368422 ± 0.002852` (`CV = 0.77%`)

### 2. Frozen Single-Pass Reserved Test Evaluation (`TEST_342`, `n=342`)
- **Primary `640x640` == ROI-Only (`0` padding FP pixels):**
  - **Macro Dice:** `0.503987` (`SD = 0.304180`, `Median = 0.586380`, `IQR = [0.247515, 0.762381]`, `Min = 0.0`, `Max = 0.957877`, 95% exploratory image bootstrap CI: `[0.470857, 0.535893]`)
  - **Macro IoU:** `0.391838` (`SD = 0.274998`, `Median = 0.414807`, `Max = 0.919159`, 95% exploratory image bootstrap CI: `[0.362285, 0.421072]`)
  - **Pixel-level Totals (`140,083,200` px):** Precision `0.653011` | Recall `0.669072` | Specificity `0.993635` (within positive-lesion cohort) | Pixel F1 / Global Dice `0.660944` | Global Pixel IoU `0.493589`
  - **Zero-Dice Errors:** `38 / 342 (11.11%)` (`1` complete omission with `pred_pixels=0`; `37` zero-overlap false localizations)
  - **Subgroup Area Sensitivity (`640x640` GT total image area):**
    - `< 500 px` (`n=48`): Macro Dice `0.241821` (`Dice=0`: `39.58%`)
    - `500–<2000 px` (`n=70`): Macro Dice `0.274708` (`Dice=0`: `20.00%`)
    - `>= 2000 px` (`n=224`): Macro Dice `0.631815` (`Dice=0`: `2.23%`)
  - **Subgroup Source / Resolution Heterogeneity:**
    - `640x640` (`n=235`, mainly `07_abarnas_cari_xray_v9` with `n=204` at `0.658491`): Macro Dice `0.606438`
    - `1280x1280` square (`n=107`, all `09_panoramic_xray_anomalies_v2` full panoramic views inside square frames): Macro Dice `0.278977`

## Ethical & Clinical Limitations
1. **Experimental Research Status Only:** Must never operate unsupervised or serve as a standalone clinical decision tool.
2. **Misses Small / Early Lesions:** Substantial failure rate when total annotated lesion area `< 500 px` (`0.241821` Macro Dice, `39.58%` Dice=0).
3. **Panoramic Degradation:** Low generalization on full panoramic radiographs (`Val537 panoramic_28`: `0.184229`; `Test342 09_panoramic_xray_anomalies_v2` `1280x1280`: `0.278977`).
4. **False Positives:** `340 / 342` (`99.42%`) images exhibited at least one false-positive pixel, including `37` completely misaligned false localizations (`Dice=0`).
5. **No Calibration to Clinical Severity:** Raw sigmoid scores `[0, 1]` are NOT calibrated clinical probabilities or caries severity grades.
6. **External Validation Required:** No multi-center external clinical validation or patient-independent split certification exists.
