# Frozen Test Evaluation and Integration Readiness of Attention U-Net for Dental Caries Segmentation (DentiScan V31)

## 1. Objective and Experimental Protocol
To establish an unbiased benchmark for automated dental caries lesion segmentation within the DentiScan multi-stage system, we froze the optimal multi-seed Attention U-Net checkpoint trained under protocol **EXP3.2** (`SEED42`, Best Epoch `57` of `77` epochs under 20-epoch early stopping) and performed a **single-pass**, strict FP32 evaluation on the held-out reserved test partition **TEST_342** (`n=342` positive dental radiographs).

Dataset curation (`V12.1`) enforces strict separation across `Train` (`4,172`), `Val537` (`537`), and `TEST_342` (`342`), verified pre-inference by cryptographic SHA-256 and ID overlap checks (`0` image/mask/ID duplicates, `0` corrupt or empty GT masks). Patient identifiers are unavailable across public curation sources (`patient_independence_certified: false`); consequently, image-level confidence intervals are reported strictly as exploratory estimates.

The frozen model uses `AttentionUNet(in_channels=1, base_channels=16)` (`1,833,613` parameters; checkpoint `exp3_2_best.pt`, SHA-256 `4b0eda99edd3193bb684ca3da3cebdef1a15866a6d5b25eff2637053e8bd8a3f`). Inputs are converted to single-channel grayscale (`L`), padded with aspect-ratio-preserving centered `LetterboxTransform(640)` (`BILINEAR` interpolation, `[0, 1]` normalization), and evaluated in `float32` without mixed precision, test-time augmentation, threshold calibration, or morphological post-processing (`sigmoid(logits) > 0.50`).

## 2. Quantitative Results
Across 3 training seeds (`42, 43, 44`) on `Val537`, EXP3.2 achieved highly consistent reproducibility: Macro Dice `0.475935 ± 0.004378` (`CV = 0.92%`) and Macro IoU `0.368422 ± 0.002852` (`CV = 0.77%`), with `SEED42` reaching `0.479082` Macro Dice and `0.368837` Macro IoU (`87/537 = 16.20%` zero-Dice failures).

On the frozen single pass over `TEST_342` (RTX 4070 FP32, total elapsed `10.685 s`, `31.243 ms/image`, `32.01 img/s`), the primary `640x640` canvas and auxiliary ROI-only unpadded metrics were identical (`padding_pixels_removed = 0`) because all `342` test images possess a `1:1` aspect ratio:
- **Macro Dice:** `0.503987` (`SD = 0.304180`, `Median = 0.586380`, `IQR = [0.247515, 0.762381]`, `95% exploratory image bootstrap CI: [0.470857, 0.535893]`)
- **Macro IoU:** `0.391838` (`SD = 0.274998`, `Median = 0.414807`, `95% exploratory CI: [0.362285, 0.421072]`)
- **Micro / Pixel-Accumulated Metrics (`140,083,200` pixels):** Pixel Precision `0.653011`, Pixel Recall `0.669072`, Pixel Specificity `0.993635` (within positive-lesion cohort), Pixel F1 (`Global Dice`) `0.660944`, Global IoU `0.493589`.
- **Error Stratification:** `38 / 342` (`11.11%`) images scored `Dice = 0.0` (`1` complete empty-mask omission and `37` non-overlapping false localizations), while `112` (`32.75%`) reached `Dice >= 0.70` (maximum `0.957877`).

## 3. Subgroup Sensitivity, Failure Modes, and Generalization Analysis
Stratified analysis reveals two dominant failure factors rather than generic overfitting:
1. **Annotated Positive Area (`640x640` total image GT area):** Performance dropped sharply from `0.631815` Macro Dice for `>=2000 px` images (`n=224`, `Dice=0: 2.23%`) to `0.274708` for `500–<2000 px` (`n=70`, `Dice=0: 20.00%`) and `0.241821` for `<500 px` microlesion cases (`n=48`, `Dice=0: 39.58%`).
2. **Acquisition Field-of-View / Source Domain Shift:** While `640x640` close-up radiographs (`n=235`, dominated by `07_abarnas_cari_xray_v9` with `n=204` at `0.658491`) achieved `0.606438` Macro Dice, `1280x1280` images (`n=107`, exclusively from `09_panoramic_xray_anomalies_v2`) dropped to `0.278977` Macro Dice (`24.30%` zero-Dice). Qualitative inspection confirms that `09_panoramic_xray_anomalies_v2` samples contain full panoramic radiographs embedded inside square canvases, causing severe lesion downscaling at `640x640`.

Accordingly, the apparent `+0.024905` Macro Dice gap between `TEST_342` (`0.503987`) and `Val537` (`0.479082`) reflects composition differences (`Val537` contains `28` rectangular panoramic images scoring `0.184229` Dice vs. `0` in `TEST_342`; on square images alone, `Val537` obtained `0.495301` vs. `0.503987` on `TEST_342`).

## 4. Scope Boundaries and Clinical Disclaimer
This frozen Attention U-Net module performs **binary lesion segmentation exclusively**; it does **not** perform caries severity staging or multi-class dental pathology classification. Because small lesions (`<500 px`), panoramic radiographs, and zero-overlap false positives remain substantial limitations, and external patient-independent clinical validation is absent, the exported standalone package is restricted strictly to **experimental research assistance under mandatory clinician supervision**.
