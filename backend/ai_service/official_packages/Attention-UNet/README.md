# DentiScan — Attention U-Net (`EXP3.2 SEED42`) Integration Package

Standalone, dataset-independent inference and integration package for the frozen **Attention U-Net** caries segmentation model selected in **DentiScan V31**.

> **Clinical Scope Warning:** This model is an **experimental research segmentation assistant**. It performs **binary caries lesion segmentation only** (no severity classification or clinical diagnosis), requires mandatory dentist supervision, and does **not** hold clinical certification (`clinical_certification: false`, `review_required: true`).

---

## 1. Frozen Model Specification
- **Experiment / Seed / Epoch:** `EXP3.2`, `SEED42`, Best Epoch `57` (of `77`)
- **Architecture:** `AttentionUNet(in_channels=1, base_channels=16)` (`1,833,613` parameters)
- **Weights File:** `models/exp3_2_best.pt` (`22,118,451` bytes)
- **Weights SHA-256:** `4b0eda99edd3193bb684ca3da3cebdef1a15866a6d5b25eff2637053e8bd8a3f`
- **Protocol:** Grayscale `'L'`, `LetterboxTransform(640)` (`BILINEAR`, black centered padding, `[0.0, 1.0]`), `FP32` strict (`no AMP`, `no TTA`, `no morphological filters`), threshold `sigmoid(logits) > 0.50`
- **Verified Benchmarks:**
  - `Val537 SEED42`: Macro Dice `0.479082` | Macro IoU `0.368837` (3-seed mean: `0.475935 ± 0.004378`, `CV = 0.92%`)
  - Reserved `TEST_342`: Macro Dice `0.503987` (`95% exploratory CI: [0.470857, 0.535893]`) | Macro IoU `0.391838` | Pixel F1 `0.660944` | `32.01 img/s` (`31.243 ms/img` on RTX 4070 FP32)

---

## 2. Package Structure
```text
Attention-UNet/
├── models/exp3_2_best.pt                # Frozen PyTorch checkpoint (verified SHA-256)
├── inference/
│   ├── attention_unet.py                # Frozen U-Net + Attention Gate model definition
│   ├── letterbox_transforms.py          # Aspect-ratio-preserving 640x640 Letterbox transform
│   ├── inference_attention_unet.py      # Standalone CPU/GPU FP32 predictor
│   └── postprocess_coordinates.py       # Inverse Letterbox, panoramic ROI offset, RLE & contours
├── config/model_config.json             # Frozen configuration & clinical guardrails
├── integration/
│   ├── adapter.py                       # Schema-validated DentiScan integration adapter
│   ├── input_schema.json                # JSON Schema Draft 2020-12 request contract
│   └── output_schema.json               # JSON Schema Draft 2020-12 response contract
├── evaluation/
│   ├── validation_metrics.json          # Multi-seed Val537 metrics
│   ├── test_metrics.json                # Frozen TEST_342 metrics & comparisons
│   ├── scientific_report.md             # Full Spanish technical & scientific report
│   └── english_summary_short_paper.md   # English scientific summary for thesis/short paper
├── examples/
│   ├── example_request_single_roi.json
│   ├── example_request_panoramic_crop.json
│   └── run_example.py
├── tests/
│   └── test_attention_unet_package.py   # Self-contained functional test suite
├── requirements.txt
├── MODEL_CARD.md
├── README.md
└── MANIFEST_SHA256.txt
```

---

## 3. Quick Usage & Panoramic Pipeline Integration

```python
from integration.adapter import AttentionUNetIntegrationAdapter

adapter = AttentionUNetIntegrationAdapter(device="auto")  # verifies SHA-256 on load
response = adapter.process_request({
    "request_id": "req-001",
    "image_id": "tooth_roi_36",
    "image_path": "path/to/tooth_crop.png",
    "panoramic_context": {
        "panoramic_width": 2900,
        "panoramic_height": 1400,
        "roi_bbox_xyxy": [920, 410, 1320, 710],
        "source_model": "YOLO11-Tooth",
        "tooth_id": "FDI-36"
    },
    "options": {
        "threshold": 0.5,
        "return_prob_map": False,
        "include_mask_rle": True
    }
})
adapter.unload()
```

### Connecting to `DentiScan` AI Service (`Proyecto_de_tesis_TP1`)
In a follow-up integration milestone (without altering active services right now):
1. Replace the legacy `256x256 RGB (in_channels=3, base_features=32)` Attention U-Net loader in `panoramic_pipeline.py` with `AttentionUNetIntegrationAdapter` (`in_channels=1`, `base_channels=16`, `640x640` grayscale Letterbox).
2. Always pass tight tooth/lesion crops produced by `YOLO11-Tooth` / `YOLO11-Caries` together with `panoramic_context` (`roi_bbox_xyxy`, `panoramic_width`, `panoramic_height`) rather than raw uncropped panoramic radiographs (`Val537 panoramic_28`: `0.184229` Dice; `Test342 1280x1280`: `0.278977` Dice).
3. Propagate `response["clinical_guardrails"]` to the FastAPI payload and Flutter UI so clinicians always receive explicit uncertainty and human-review notices.

---

## 4. Running Self-Contained Demo & Functional Tests
```bash
python examples/run_example.py
python tests/test_attention_unet_package.py
```
To test a real non-Test radiograph on CPU and CUDA without bundling private radiographs:
```bash
python tests/test_attention_unet_package.py --non-test-image path/to/val_image.jpg
```
