"""
Suite exhaustiva de verificación técnica para la integración conjunta de los 5 modelos IA
de DentiScan (NO usa particiones Test; utiliza entradas sintéticas y muestra Val no-Test).
"""

from __future__ import annotations

import hashlib
import io
import math
import sys
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import MagicMock

import numpy as np
import pytest
import torch
from fastapi.testclient import TestClient
from PIL import Image

AI_SERVICE_DIR = Path(__file__).resolve().parent.parent
if str(AI_SERVICE_DIR) not in sys.path:
    sys.path.insert(0, str(AI_SERVICE_DIR))

from adapters.attention_unet_v31_adapter import IntegratedAttentionUNetV31Adapter, LOCKED_THRESHOLD
from adapters.caries_v26_adapter import IntegratedCariesV26Adapter
from adapters.efficientnet_b0_adapter import (
    ClientSelfCertificationError,
    IntegratedEfficientNetB0Adapter,
    ToothIdMismatchError,
    UnauthorizedRoiBoundingBoxError,
    UnverifiedRoiProvenanceError,
    VerifiedRoiContext,
)
from adapters.findings_v29_adapter import IntegratedFindingsV29Adapter
from adapters.tooth_v12_adapter import IntegratedToothV12Adapter
from inference.postprocess_coordinates import decode_binary_mask_rle
from orchestrator_v2 import PanoramicOrchestratorV2
from provider_registry import (
    LEGACY_SPECS,
    OFFICIAL_SPECS,
    ModelArtifactSpec,
    verify_checkpoint_integrity,
)

VAL_PANORAMIC_DIR = Path(r"C:\Project\data set\ENTRENAMIETNO V2\ENVIO A PC\YOLO11-Tooth\dataset\images\val")


def _get_val_sample_path() -> Optional[Path]:
    if not VAL_PANORAMIC_DIR.is_dir():
        return None
    files = sorted(VAL_PANORAMIC_DIR.glob("*.png"))
    return files[0] if files else None


def _make_synthetic_rgb(w: int = 640, h: int = 360, seed: int = 7) -> np.ndarray:
    rng = np.random.default_rng(seed)
    return rng.integers(30, 210, size=(h, w, 3), dtype=np.uint8)


def test_01_all_5_official_and_legacy_checkpoints_integrity():
    for key, spec in OFFICIAL_SPECS.items():
        res = verify_checkpoint_integrity(spec)
        assert res["ok"] is True, f"Integrity failed for official {key}: {res}"
        assert res["status"] == "VERIFIED"

    for key, spec in LEGACY_SPECS.items():
        res = verify_checkpoint_integrity(spec)
        assert res["ok"] is True, f"Integrity failed for legacy {key}: {res}"

    tampered = ModelArtifactSpec(
        component_key="tooth",
        display_name="Tampered",
        version_tag="bad",
        provider_origin="official",
        package_root=OFFICIAL_SPECS["tooth"].package_root,
        checkpoint_path=OFFICIAL_SPECS["tooth"].checkpoint_path,
        expected_size_bytes=OFFICIAL_SPECS["tooth"].expected_size_bytes,
        expected_sha256="0" * 64,
    )
    bad = verify_checkpoint_integrity(tampered)
    assert bad["ok"] is False
    assert bad["status"] == "BLOCKED_INTEGRITY"


def test_02_tooth_v12_fixes_nan_vertices_oob_and_duplicate_counter(tmp_path: Path):
    adapter = IntegratedToothV12Adapter(device="cpu")
    img_path = tmp_path / "tooth_synth.png"
    Image.fromarray(_make_synthetic_rgb(400, 200)).save(img_path, format="PNG")

    # Mock predictor outputs covering:
    # det 0: valid tooth '16' conf 0.80
    # det 1: duplicate tooth '16' conf 0.90 (should replace and count +1 discarded)
    # det 2: polygon with a NaN vertex (entire detection must be rejected -> +1 discarded)
    # det 3: box exceeding geometric_tolerance_px OOB (-10.0) -> +1 discarded
    class _FakeBoxes:
        def __init__(self, xyxy, conf, cls):
            self.xyxy = xyxy
            self.conf = conf
            self.cls = cls

        def __len__(self):
            return int(self.xyxy.shape[0])

    fake_boxes = _FakeBoxes(
        xyxy=torch.tensor([
            [50.0, 40.0, 100.0, 110.0],
            [52.0, 42.0, 102.0, 112.0],
            [120.0, 40.0, 170.0, 110.0],
            [-10.0, 40.0, 30.0, 110.0],
        ]),
        conf=torch.tensor([0.80, 0.90, 0.88, 0.77]),
        cls=torch.tensor([5, 5, 6, 7]),  # 5->16, 6->17, 7->18 in EXPECTED_INDEX_FDI
    )
    fake_masks = SimpleNamespace(
        xy=[
            np.array([[55.0, 45.0], [95.0, 45.0], [95.0, 105.0], [55.0, 105.0]]),
            np.array([[56.0, 46.0], [98.0, 46.0], [98.0, 108.0], [56.0, 108.0]]),
            np.array([[125.0, 45.0], [float("nan"), 45.0], [165.0, 105.0], [125.0, 105.0]]),
            np.array([[2.0, 45.0], [25.0, 45.0], [25.0, 105.0], [2.0, 105.0]]),
        ]
    )
    fake_res = SimpleNamespace(orig_shape=(200, 400), boxes=fake_boxes, masks=fake_masks)

    orig_predict = adapter.native.model.predict
    adapter.native.model.predict = MagicMock(return_value=[fake_res])
    try:
        out = adapter.segment_teeth_file(img_path, conf_threshold=0.25, geometric_tolerance_px=2.5, device="cpu")
    finally:
        adapter.native.model.predict = orig_predict

    assert out["metadata"]["total_teeth_detected"] == 1
    assert out["metadata"]["duplicate_teeth_found"] is True
    assert out["metadata"]["discarded_detections_count"] == 3
    assert out["teeth_detections"][0]["fdi_code"] == "16"
    assert out["teeth_detections"][0]["confidence"] == pytest.approx(0.90, abs=1e-4)


def test_03_findings_v29_contract_35_classes_fp16_sequence_and_fail_closed_unload():
    dev = "cuda:0" if torch.cuda.is_available() else "cpu"
    adapter = IntegratedFindingsV29Adapter(device=dev)
    assert len(adapter.spanish_catalog) == 35
    condyle = adapter.translate_class(7, "condyle")
    assert condyle["tooth_association_applicable"] is False
    periapical = adapter.translate_class(24, "periapical_lesion")
    assert periapical["tooth_association_applicable"] is True

    rgb = _make_synthetic_rgb(640, 360)
    r1 = adapter.predict_raster(rgb, image_id="synth_fp16_1", half=(dev.startswith("cuda")))
    assert r1["implementation_status"] == "PENDIENTE_INTEGRACION_CONJUNTA"

    if dev.startswith("cuda"):
        r2 = adapter.predict_raster(rgb, image_id="synth_fp16_2", half=True)
        r3 = adapter.predict_raster(rgb, image_id="synth_fp32_3", half=False)
        assert r2["inference_parameters"]["half_precision_applied"] is True
        assert r3["inference_parameters"]["half_precision_applied"] is False

    # Fail-closed unload if native unload throws
    adapter.native.unload = MagicMock(side_effect=RuntimeError("simulated cuda unload glitch"))
    cleanup = adapter.unload_fail_closed()
    assert cleanup["fail_closed_cleanup"] is True
    assert adapter.native._model is None


def test_04_caries_v26_rgb_hygiene_uint16_and_empty_handling():
    dev = "cuda:0" if torch.cuda.is_available() else "cpu"
    adapter = IntegratedCariesV26Adapter(device=dev)
    rgb = _make_synthetic_rgb(640, 360)
    res_empty = adapter.predict_raster(rgb, operating_point="canonical", request_id="caries_empty_test")
    assert res_empty["contract_version"] == "1.0.0"
    assert res_empty["operating_point_used"]["name"] == "canonical"
    assert res_empty["operating_point_used"]["confidence_threshold"] == pytest.approx(0.30)
    assert res_empty["status"] in ("SUCCESS", "NO_DETECTIONS")

    arr16 = (rgb.astype(np.uint16) * 257)
    res_16 = adapter.predict_raster(arr16, operating_point="canonical", request_id="caries_16bit_test")
    assert res_16["status"] in ("SUCCESS", "NO_DETECTIONS")


def test_05_attention_unet_v31_threshold_locked_rle_row_major_and_reprojection():
    dev = "cuda:0" if torch.cuda.is_available() else "cpu"
    adapter = IntegratedAttentionUNetV31Adapter(device=dev)
    rgb = _make_synthetic_rgb(800, 450)
    roi = adapter.build_focal_lesion_roi(
        rgb_image=rgb,
        caries_box_xyxy=(300, 150, 350, 210),
        caries_id="c_test_1",
        associated_fdi="36",
    )
    assert roi["roi_width"] == roi["roi_height"] or roi["roi_width"] >= 96

    with pytest.raises(ValueError):
        adapter.segment_caries_roi(roi, request_id="r_bad", image_id="i_bad", requested_threshold=0.35)

    resp = adapter.segment_caries_roi(roi, request_id="r_ok", image_id="i_ok")
    assert resp["status"] in ("OK", "EMPTY_PREDICTION")
    assert resp["clinical_guardrails"]["review_required"] is True
    assert resp["clinical_guardrails"]["clinical_certification"] is False
    rle = resp["segmentation"]["mask_rle"]
    assert rle["order"] == "row_major_start_zero"
    decoded = decode_binary_mask_rle(rle)
    assert decoded.shape == (roi["roi_height"], roi["roi_width"])
    adapter.unload()


def test_06_efficientnet_b0_strict_provenance_and_negative_controls():
    eff = IntegratedEfficientNetB0Adapter(device="cpu")
    gate = eff.evaluate_panoramic_compatibility(source_pipeline="YOLO11_CARIES_ROI")
    assert gate["component_status"] == "BLOCKED_PROVENANCE"
    assert gate["classification_enabled"] is False
    assert gate["predicted_severity"] is None

    img_buf = io.BytesIO()
    Image.fromarray(_make_synthetic_rgb(128, 128)).save(img_buf, format="PNG")
    img_bytes = img_buf.getvalue()
    sha = hashlib.sha256(img_bytes).hexdigest()

    # 1. Self-certification metadata must fail
    with pytest.raises(ClientSelfCertificationError):
        eff.native.predict(img_bytes, metadata={"roi_id": "R1", "provenance_status": "VERIFIED_INTERNAL_WORKFLOW"})

    # 2. YOLO11_CARIES_ROI is rejected by VerifiedRoiContext constructor itself
    with pytest.raises(UnverifiedRoiProvenanceError):
        VerifiedRoiContext(roi_id="R2", roi_sha256=sha, source_pipeline="YOLO11_CARIES_ROI")

    # 3. Production wrapper rejects test-harness pipelines
    ctx_test = VerifiedRoiContext(roi_id="R3", roi_sha256=sha, source_pipeline="INTERNAL_TEST_HARNESS", tooth_id="36")
    with pytest.raises(UnverifiedRoiProvenanceError):
        eff.predict_verified_roi(img_bytes, {"roi_id": "R3", "tooth_id": "36"}, ctx_test)

    # 4. ToothIdMismatch & UnauthorizedRoiBoundingBox
    ctx_real = VerifiedRoiContext(
        roi_id="R4",
        roi_sha256=sha,
        source_pipeline="YOLO11_FINDINGS_ROI",
        tooth_id="36",
        study_bbox=(10.0, 10.0, 138.0, 138.0),
        coordinate_space="ABSOLUTE_PIXEL",
    )
    with pytest.raises(ToothIdMismatchError):
        eff.predict_verified_roi(img_bytes, {"roi_id": "R4", "tooth_id": "46"}, ctx_real)

    with pytest.raises(UnauthorizedRoiBoundingBoxError):
        eff.predict_verified_roi(
            img_bytes,
            {"roi_id": "R4", "tooth_id": "36", "bbox": [0.1, 0.1, 0.5, 0.5], "coordinate_space": "NORMALIZED_0_1"},
            ctx_real,
        )


def test_07_orchestrator_v2_end_to_end_and_idempotency_and_rollback():
    val_img = _get_val_sample_path()
    image_input = val_img if val_img is not None else _make_synthetic_rgb(1024, 512)

    orch = PanoramicOrchestratorV2(device="cuda:0" if torch.cuda.is_available() else "cpu")
    res1 = orch.analyze(image_input=image_input, patient_id="pat_qa", radiograph_id="rad_qa", odontologist_id="doc_qa")
    res2 = orch.analyze(image_input=image_input, patient_id="pat_qa", radiograph_id="rad_qa", odontologist_id="doc_qa")

    assert res1["contract_version"] == "2.0.0"
    assert res1["analysis_run_id"] != res2["analysis_run_id"]
    assert res1["status"] == "PARTIAL"
    assert res1["clinical_governance"]["severity_status"] == "BLOCKED_PROVENANCE"
    assert res1["clinical_governance"]["clinical_certification"] is False
    assert "findings" in res1["raw_native_contracts"]
    assert res1["raw_native_contracts"]["findings"]["implementation_status"] == "PENDIENTE_INTEGRACION_CONJUNTA"

    # Anatomical landmarks in other_findings must never force an FDI tooth
    for f in res1["other_findings"]:
        if f.get("semantic_group") == "anatomical_structure":
            assert f["associated_fdi"] is None

    # Caries severity must never be synthetic D0
    for c in res1["caries_suspicions"]:
        assert c["severity_assessment"]["classification_enabled"] is False
        assert c["severity_assessment"]["predicted_severity"] is None

    # FastAPI endpoints & idempotency key test
    import main as ai_main

    ai_main._orchestrator = orch
    client = TestClient(ai_main.app)
    health = client.get("/health").json()
    assert "yolo11_findings" in health["panoramic_models"]
    integ = client.get("/api/v1/panoramic/integrity").json()
    assert all(v["ok"] for v in integ.values())

    buf = io.BytesIO()
    Image.fromarray(_make_synthetic_rgb(320, 180)).save(buf, format="PNG")
    r_idemp1 = client.post(
        "/api/v1/panoramic/analyze",
        files={"file": ("pano.png", buf.getvalue(), "image/png")},
        data={"idempotency_key": "idem-qa-001"},
    )
    r_idemp2 = client.post(
        "/api/v1/panoramic/analyze",
        files={"file": ("pano.png", buf.getvalue(), "image/png")},
        data={"idempotency_key": "idem-qa-001"},
    )
    assert r_idemp1.status_code == 200
    assert r_idemp1.json()["analysis_run_id"] == r_idemp2.json()["analysis_run_id"]

    # Reject attention threshold tampering via HTTP
    r_bad_thr = client.post(
        "/api/v1/panoramic/analyze",
        files={"file": ("pano.png", buf.getvalue(), "image/png")},
        data={"attention_threshold": "0.35"},
    )
    assert r_bad_thr.status_code == 400

    orch.unload_all()

    # Rollback to legacy verification
    orch_legacy = PanoramicOrchestratorV2(
        device="cpu",
        provider_overrides={
            "tooth": "legacy",
            "findings": "legacy",
            "caries": "legacy",
            "attention_unet": "legacy",
            "efficientnet_b0": "legacy",
        },
    )
    res_leg = orch_legacy.analyze(image_input=_make_synthetic_rgb(512, 256))
    assert res_leg["provider_selection"]["tooth"] == "legacy"
    for mr in res_leg["model_runs"]:
        assert mr["provider_origin"] == "legacy_provisional"
    orch_legacy.unload_all()


def test_08_orchestrator_v2_findings_v29_polygons_and_qa_panoramic():
    qa_pano = Path(__file__).resolve().parents[3] / "frontend" / "assets" / "images" / "panoramica_autorizada_anonimizada_control_qa.jpg"
    assert qa_pano.is_file(), f"Missing QA control image: {qa_pano}"

    orch = PanoramicOrchestratorV2(device="cuda:0" if torch.cuda.is_available() else "cpu")
    try:
        res = orch.analyze(image_input=qa_pano, patient_id="pat_qa", radiograph_id="rad_qa", odontologist_id="doc_qa")
        assert res["status"] == "PARTIAL"
        assert res["clinical_governance"]["severity_status"] == "BLOCKED_PROVENANCE"
        model_map = {m["model_id"]: m for m in res["model_runs"]}
        assert model_map["yolo11_tooth"]["status"] == "SUCCESS"
        assert model_map["yolo11_findings"]["status"] == "SUCCESS"
        assert model_map["yolo11_caries"]["status"] in ("SUCCESS", "EMPTY")
        assert model_map["efficientnet_b0"]["status"] == "BLOCKED_PROVENANCE"

        assert len(res["other_findings"]) > 0
        assert any(len(f.get("polygon_pixel") or []) >= 3 for f in res["other_findings"])
        for f in res["other_findings"]:
            if f.get("semantic_group") == "anatomical_structure":
                assert f["associated_fdi"] is None
                assert f["association_status"] == "NOT_APPLICABLE_ANATOMICAL_LANDMARK"
    finally:
        orch.unload_all()

