"""
Pruebas positivas y negativas reales de DUAL_ROI_MAX_SEVERITY_V1, contrato estricto
LIVE_STRICT vs RETROSPECTIVE_HISTORICAL, e interoperabilidad aislada de las 5 IA oficiales.
"""

from __future__ import annotations

import copy
import json
import sys
from pathlib import Path

import numpy as np
import pytest
import torch

AI_SERVICE_DIR = Path(__file__).resolve().parent.parent
if str(AI_SERVICE_DIR) not in sys.path:
    sys.path.insert(0, str(AI_SERVICE_DIR))

from experimental import (
    CONTRACT_MODE_LIVE_STRICT,
    CONTRACT_MODE_RETROSPECTIVE,
    DEFAULT_QA_EXPERIMENTAL_POLICY,
    DualRoiContractError,
    POLICY_DUAL_ROI_MAX_CONFIDENCE_SEVERITY_TIE_V1,
    POLICY_DUAL_ROI_MAX_SEVERITY_V1,
    SELECTION_REASON_ABSTAINED,
    SELECTION_REASON_EQUAL_CONF_HIGHER_SEV_A,
    SELECTION_REASON_EQUAL_CONF_HIGHER_SEV_B,
    SELECTION_REASON_EXACT_AGREEMENT,
    SELECTION_REASON_HIGHER_CONFIDENCE_A,
    SELECTION_REASON_HIGHER_CONFIDENCE_B,
    apply_dual_roi_policy,
    build_dual_rois_for_caries_detection,
    evaluate_dual_roi_max_confidence_severity_tie_v1,
    evaluate_dual_roi_max_severity_v1,
)
from experimental.dual_roi_max_severity import OFFICIAL_CLASSIFIER_SHA256, OFFICIAL_CLASSIFIER_VERSION
from experimental.interoperability_5ia_runner import Panoramic5AIExperimentalRunner
from orchestrator_v2 import PanoramicOrchestratorV2


def _mock_live_branch(
    sev: str,
    roi_sha: str,
    *,
    roi_id: str = "roi_branch_1",
    radiograph_id: str = "rad_001",
    raster_sha: str = "a" * 64,
    analysis_id: str = "anal_001",
    run_id: str = "run_001",
    det_id: str = "det_1",
    min_dim: int = 80,
    status: str = "ACCEPTED_EXPERIMENTAL_ISOLATED",
):
    classes = ["D0", "D1", "D2", "D3", "D4"]
    idx = classes.index(sev)
    return {
        "applicable": True,
        "radiograph_id": radiograph_id,
        "reference_raster_sha256": raster_sha,
        "analysis_id": analysis_id,
        "analysis_run_id": run_id,
        "detection_id": det_id,
        "roi_id": roi_id,
        "fdi_code": "46",
        "fdi_assoc_status": "CONFIRMED",
        "classifier_version": OFFICIAL_CLASSIFIER_VERSION,
        "checkpoint_sha256": OFFICIAL_CLASSIFIER_SHA256,
        "roi_sha256": roi_sha,
        "orig_coords_xyxy": [10, 10, 10 + min_dim, 10 + min_dim],
        "dimensions_wh": [min_dim, min_dim],
        "acceptance_status": status,
        "inference": {
            "predicted_class": sev,
            "predicted_index": idx,
            "confidence": 0.91,
            "softmax_probabilities": {c: (0.91 if c == sev else 0.0225) for c in classes},
            "is_calibrated": False,
        },
    }


def _eval_live(ea, eb, **kw):
    defaults = dict(
        contract_mode=CONTRACT_MODE_LIVE_STRICT,
        radiograph_id="rad_001",
        reference_raster_sha256="a" * 64,
        analysis_id="anal_001",
        analysis_run_id="run_001",
        detection_id="det_1",
        fdi_assoc_status="CONFIRMED",
    )
    defaults.update(kw)
    return evaluate_dual_roi_max_severity_v1(ea, eb, **defaults)


@pytest.mark.parametrize(
    "sev_a,sev_b,expected,exp_concordance,exp_major",
    [
        ("D1", "D3", "D3", "MAJOR_DISCREPANCY_GE2_REQUIRES_REVIEW", True),
        ("D3", "D2", "D3", "MINOR_DISCREPANCY_1_GRADE", False),
        ("D2", "D4", "D4", "MAJOR_DISCREPANCY_GE2_REQUIRES_REVIEW", True),
        ("D3", "D3", "D3", "EXACT_AGREEMENT", False),
        ("D4", "D1", "D4", "MAJOR_DISCREPANCY_GE2_REQUIRES_REVIEW", True),
    ],
)
def test_01_live_strict_ordinal_examples_and_discrepancies(sev_a, sev_b, expected, exp_concordance, exp_major):
    ea = _mock_live_branch(sev_a, "1" * 64, roi_id="roi_a_1")
    eb = _mock_live_branch(sev_b, "2" * 64, roi_id="roi_b_1")
    out = _eval_live(ea, eb)
    assert out["contract_mode"] == CONTRACT_MODE_LIVE_STRICT
    assert out["policy_id"] == POLICY_DUAL_ROI_MAX_SEVERITY_V1
    assert out["suggested_severity"] == expected
    assert out["concordance_status"] == exp_concordance
    assert out["major_discrepancy_flag"] is exp_major
    assert out["requires_professional_review"] is True
    assert out["professional_review_separation"]["auto_generate_procedures_or_budgets"] is False
    assert out["professional_review_separation"]["dentist_confirmed_or_corrected_severity"] is None


def test_02_negative_live_strict_rejects_missing_or_mismatched_identity_and_cross_entities():
    ea = _mock_live_branch("D1", "1" * 64, roi_id="roi_a_1")
    eb = _mock_live_branch("D3", "2" * 64, roi_id="roi_b_1")

    # 1. Falta radiograph_id / raster_sha / analysis_id / analysis_run_id / detection_id en llamada
    for missing_kw in (
        {"radiograph_id": None},
        {"reference_raster_sha256": "invalid_sha"},
        {"analysis_id": ""},
        {"analysis_run_id": None},
        {"detection_id": ""},
    ):
        with pytest.raises(DualRoiContractError):
            _eval_live(ea, eb, **missing_kw)

    # 2. Mezcla entre diferentes radiografias, analisis, corridas o detecciones
    for cross_field, bad_val in (
        ("radiograph_id", "rad_OTHER"),
        ("reference_raster_sha256", "b" * 64),
        ("analysis_id", "anal_OTHER"),
        ("analysis_run_id", "run_OTHER"),
        ("detection_id", "det_OTHER"),
    ):
        eb_cross = copy.deepcopy(eb)
        eb_cross[cross_field] = bad_val
        with pytest.raises(DualRoiContractError):
            _eval_live(ea, eb_cross)

    # 3. ROI_A y ROI_B con el mismo roi_id o roi_sha256 invalido
    eb_same_roi = copy.deepcopy(eb)
    eb_same_roi["roi_id"] = "roi_a_1"
    with pytest.raises(DualRoiContractError):
        _eval_live(ea, eb_same_roi)

    eb_bad_roi_sha = copy.deepcopy(eb)
    eb_bad_roi_sha["roi_sha256"] = "not_sha256"
    with pytest.raises(DualRoiContractError):
        _eval_live(ea, eb_bad_roi_sha)


def test_03_negative_live_strict_rejects_invalid_classifier_dimensions_and_probabilities():
    ea = _mock_live_branch("D1", "1" * 64, roi_id="roi_a_1")
    eb = _mock_live_branch("D3", "2" * 64, roi_id="roi_b_1")

    # 1. Version o hash SHA-256 de clasificador adulterado
    eb_bad_ver = copy.deepcopy(eb)
    eb_bad_ver["classifier_version"] = "FAKE_VERSION"
    with pytest.raises(DualRoiContractError):
        _eval_live(ea, eb_bad_ver)

    eb_bad_hash = copy.deepcopy(eb)
    eb_bad_hash["checkpoint_sha256"] = "f" * 64
    with pytest.raises(DualRoiContractError):
        _eval_live(ea, eb_bad_hash)

    # 2. Dimensiones ausentes o incoherentes (<32px marcado como ACCEPTED)
    eb_no_dim = copy.deepcopy(eb)
    eb_no_dim["dimensions_wh"] = None
    with pytest.raises(DualRoiContractError):
        _eval_live(ea, eb_no_dim)

    eb_cheat_dim = copy.deepcopy(eb)
    eb_cheat_dim["dimensions_wh"] = [20, 40]  # status sigue ACCEPTED
    with pytest.raises(DualRoiContractError):
        _eval_live(ea, eb_cheat_dim)

    # 3. Probabilidades Softmax invalidas (suma != 1.0, argmax inconsistente, clase faltante)
    eb_bad_sum = copy.deepcopy(eb)
    eb_bad_sum["inference"]["softmax_probabilities"]["D3"] = 0.20
    with pytest.raises(DualRoiContractError):
        _eval_live(ea, eb_bad_sum)

    eb_bad_argmax = copy.deepcopy(eb)
    eb_bad_argmax["inference"]["predicted_class"] = "D0"
    eb_bad_argmax["inference"]["predicted_index"] = 0
    with pytest.raises(DualRoiContractError):
        _eval_live(ea, eb_bad_argmax)

    eb_missing_cls = copy.deepcopy(eb)
    del eb_missing_cls["inference"]["softmax_probabilities"]["D4"]
    with pytest.raises(DualRoiContractError):
        _eval_live(ea, eb_missing_cls)


def test_04_fail_closed_abstentions_and_retrospective_vs_live_separation():
    ea = _mock_live_branch("D1", "1" * 64, roi_id="roi_a_1")
    eb_lt32 = _mock_live_branch("D3", "2" * 64, roi_id="roi_b_1", min_dim=20, status="REJECTED_LT_32PX_A3_2_CONTRACT")

    # <32px correctamente marcado como REJECTED_LT_32PX -> abstiene limpiamente sin lanzar error
    out_dim = _eval_live(ea, eb_lt32)
    assert out_dim["suggested_severity"] is None
    assert out_dim["concordance_status"] == "ABSTAINED"

    # Asociacion no confirmada -> abstiene limpiamente sin fabricar severidad
    eb_ok = _mock_live_branch("D3", "2" * 64, roi_id="roi_b_1")
    out_amb = _eval_live(ea, eb_ok, fdi_assoc_status="AMBIGUOUS_INTERPROXIMAL")
    assert out_amb["suggested_severity"] is None
    assert "UNCONFIRMED_LESION_ASSOCIATION" in out_amb["abstention_reason"]

    # Control dental sin ROI focal -> abstiene en DUAL_ROI_MAX_SEVERITY_V1
    eb_na = copy.deepcopy(eb_ok)
    eb_na["applicable"] = False
    eb_na["acceptance_status"] = "NO_APLICABLE"
    eb_na["inference"] = None
    out_ctrl = _eval_live(ea, eb_na)
    assert out_ctrl["suggested_severity"] is None

    # Diferenciacion historica: registro sin radiograph_id/analysis_id/classifier_version
    # debe fallar en LIVE_STRICT pero funcionar sin fabricar metadatos en RETROSPECTIVE_HISTORICAL
    hist_a = {
        "acceptance_status": "ACCEPTED_EXPERIMENTAL_ISOLATED",
        "dimensions_wh": [120, 140],
        "fdi_assoc_status": "CONFIRMED",
        "inference": ea["inference"],
    }
    hist_b = {
        "acceptance_status": "ACCEPTED_EXPERIMENTAL_ISOLATED",
        "dimensions_wh": [110, 120],
        "inference": eb_ok["inference"],
    }
    with pytest.raises(DualRoiContractError):
        evaluate_dual_roi_max_severity_v1(hist_a, hist_b, contract_mode=CONTRACT_MODE_LIVE_STRICT)

    res_retro = evaluate_dual_roi_max_severity_v1(hist_a, hist_b, contract_mode=CONTRACT_MODE_RETROSPECTIVE)
    assert res_retro["suggested_severity"] == "D3"
    assert res_retro["radiograph_id"] is None  # Nunca inventa metadatos historicos ausentes
    assert res_retro["analysis_id"] is None


def test_05_raw_rgb_crop_builder_ignores_annotations_and_supports_all_variants():
    rgb = np.zeros((300, 400, 3), dtype=np.uint8)
    rgb[50:190, 100:180] = 140
    tooth = {"fdi": "46", "box": [100, 50, 180, 190], "polygon_pixel": [[105, 55], [175, 55], [175, 185], [105, 185]]}
    bundle = build_dual_rois_for_caries_detection(
        rgb_canvas=rgb,
        caries_box=[120, 70, 160, 115],
        associated_tooth=tooth,
        assoc_status="CONFIRMED",
        other_findings=[{"finding_id": "f1", "finding_type": "restoration", "box": [118, 68, 162, 118], "confidence": 0.9}],
        att_segmentation=None,
    )
    for k in ("A_Tooth_Full", "A_Tooth_Margin08", "A_Tooth_Margin15", "A_Tooth_Crown65", "B_Focal_20pct", "C_Combined"):
        assert bundle["strategies"][k] is not None
        assert bundle["strategies"][k]["a3_2_contract_compliant"] is True
    assert bundle["preferred_focal_strategy"] == "B_Focal_20pct"
    assert bundle["focal_fallback_used"] is True
    assert len(bundle["overlapping_findings"]) == 1


def test_06_isolated_5ia_interoperability_preserves_clinical_blocked_provenance():
    clean_h02 = Path(
        r"C:\Project\data set\ENTRENAMIETNO V2\ENVIO A PC\EFFICIENT NET-B0\ADAPTACION_PANORAMICA\FASE_01_AUDITORIA_Y_PREPARACION\V3_1_RECTIFICACION\logs\h02_nontest_cache\H02_067310a32e78.jpg"
    )
    if not clean_h02.is_file():
        pytest.skip(f"Clean authorized sample missing: {clean_h02}")

    device = "cuda:0" if torch.cuda.is_available() else "cpu"
    orch = PanoramicOrchestratorV2(device=device)
    runner = Panoramic5AIExperimentalRunner(orchestrator=orch)
    try:
        with pytest.raises(PermissionError):
            runner.run_isolated_research_case(clean_h02, experimental_mode_authorized=False)

        out = runner.run_isolated_research_case(clean_h02, experimental_mode_authorized=True)
        clin = out["clinical_orchestrator_output"]
        exp = out["experimental_isolated_5ia_extension"]

        assert clin["status"] == "PARTIAL"
        assert clin["active_models_operational"] == 4
        assert clin["clinical_governance"]["severity_status"] == "BLOCKED_PROVENANCE"
        for cs in clin["caries_suspicions"]:
            assert cs["severity_assessment"]["classification_enabled"] is False
            assert cs["severity_assessment"]["predicted_severity"] is None

        assert exp["contract_mode"] == CONTRACT_MODE_LIVE_STRICT
        assert exp["persisted_to_clinical_db"] is False
        assert exp["single_efficientnet_instance_reused"] is True
        assert exp["locks_verified"]["strict_provenance_enforced"] is True
        assert exp["locks_verified"]["yolo11_caries_roi_rejected"] is True
        assert exp["policy_id"] == DEFAULT_QA_EXPERIMENTAL_POLICY
        assert exp["policy_id"] == POLICY_DUAL_ROI_MAX_CONFIDENCE_SEVERITY_TIE_V1
        assert exp["v6_multiscale"]["enabled"] is True
        assert len(exp["lesion_dual_roi_decisions"]) == len(exp["v6_multiscale"]["fused_caries_suspicions"])
        assert len(exp["lesion_dual_roi_decisions"]) >= len(clin["caries_suspicions"])
        assert any(d["att_unet_mask_coord_verified"] is True for d in exp["lesion_dual_roi_decisions"])

        # Rollback explícito a V5 reproduce exactamente el conteo global de caries_suspicions
        out_v5 = runner.run_isolated_research_case(
            clean_h02,
            experimental_mode_authorized=True,
            enable_multiscale_sectorial=False,
        )
        exp_v5 = out_v5["experimental_isolated_5ia_extension"]
        assert exp_v5["v6_multiscale"]["enabled"] is False
        assert len(exp_v5["lesion_dual_roi_decisions"]) == len(out_v5["clinical_orchestrator_output"]["caries_suspicions"])
    finally:
        orch.unload_all()


def _mock_live_branch_with_conf(sev: str, conf: float, roi_sha: str, *, roi_id: str, fdi_assoc_status: str = "CONFIRMED"):
    classes = ["D0", "D1", "D2", "D3", "D4"]
    idx = classes.index(sev)
    rem = max(0.0, 1.0 - float(conf)) / 4.0
    probs = {c: (float(conf) if c == sev else rem) for c in classes}
    return {
        "applicable": True,
        "radiograph_id": "rad_v5",
        "reference_raster_sha256": "a" * 64,
        "analysis_id": "anal_v5",
        "analysis_run_id": "run_v5",
        "detection_id": "det_v5",
        "roi_id": roi_id,
        "fdi_code": "36",
        "fdi_assoc_status": fdi_assoc_status,
        "classifier_version": OFFICIAL_CLASSIFIER_VERSION,
        "checkpoint_sha256": OFFICIAL_CLASSIFIER_SHA256,
        "roi_sha256": roi_sha,
        "orig_coords_xyxy": [10, 10, 90, 90],
        "dimensions_wh": [80, 80],
        "acceptance_status": "ACCEPTED_EXPERIMENTAL_ISOLATED",
        "inference": {
            "predicted_class": sev,
            "predicted_index": idx,
            "confidence": float(conf),
            "softmax_probabilities": probs,
            "is_calibrated": False,
        },
    }


def _eval_v5_live(ea, eb, **kw):
    defaults = dict(
        contract_mode=CONTRACT_MODE_LIVE_STRICT,
        radiograph_id="rad_v5",
        reference_raster_sha256="a" * 64,
        analysis_id="anal_v5",
        analysis_run_id="run_v5",
        detection_id="det_v5",
        fdi_assoc_status="CONFIRMED",
    )
    defaults.update(kw)
    return evaluate_dual_roi_max_confidence_severity_tie_v1(ea, eb, **defaults)


@pytest.mark.parametrize(
    "sev_a,conf_a,sev_b,conf_b,exp_sev,exp_conf,exp_branch,exp_reason,exp_tie,exp_tie_sev,exp_conc,exp_major",
    [
        # 6 ejemplos obligatorios de V5 (Sección 4.4)
        ("D1", 0.90, "D3", 0.65, "D1", 0.90, "ROI_A", SELECTION_REASON_HIGHER_CONFIDENCE_A, False, False, "MAJOR_DISCREPANCY_GE2_REQUIRES_REVIEW", True),
        ("D4", 0.70, "D2", 0.95, "D2", 0.95, "ROI_B", SELECTION_REASON_HIGHER_CONFIDENCE_B, False, False, "MAJOR_DISCREPANCY_GE2_REQUIRES_REVIEW", True),
        ("D1", 0.30, "D3", 0.30, "D3", 0.30, "ROI_B", SELECTION_REASON_EQUAL_CONF_HIGHER_SEV_B, True, True, "MAJOR_DISCREPANCY_GE2_REQUIRES_REVIEW", True),
        ("D2", 0.80, "D4", 0.80, "D4", 0.80, "ROI_B", SELECTION_REASON_EQUAL_CONF_HIGHER_SEV_B, True, True, "MAJOR_DISCREPANCY_GE2_REQUIRES_REVIEW", True),
        ("D1", 0.99, "D4", 0.30, "D1", 0.99, "ROI_A", SELECTION_REASON_HIGHER_CONFIDENCE_A, False, False, "MAJOR_DISCREPANCY_GE2_REQUIRES_REVIEW", True),
        ("D3", 0.85, "D3", 0.95, "D3", 0.95, "ROI_B", SELECTION_REASON_HIGHER_CONFIDENCE_B, False, False, "EXACT_CLASS_DIFFERENT_CONFIDENCE", False),
        # Casos adicionales obligatorios de Sección 12
        ("D4", 0.80, "D2", 0.80, "D4", 0.80, "ROI_A", SELECTION_REASON_EQUAL_CONF_HIGHER_SEV_A, True, True, "MAJOR_DISCREPANCY_GE2_REQUIRES_REVIEW", True),
        ("D3", 0.95, "D3", 0.95, "D3", 0.95, "ROI_A_AND_ROI_B_EXACT", SELECTION_REASON_EXACT_AGREEMENT, True, False, "EXACT_AGREEMENT", False),
        # Confianzas muy próximas sin redondeo ni tolerancias arbitrarias
        ("D1", 0.800001, "D4", 0.800000, "D1", 0.800001, "ROI_A", SELECTION_REASON_HIGHER_CONFIDENCE_A, False, False, "MAJOR_DISCREPANCY_GE2_REQUIRES_REVIEW", True),
        ("D1", 0.8000001, "D4", 0.8000004, "D4", 0.8000004, "ROI_B", SELECTION_REASON_HIGHER_CONFIDENCE_B, False, False, "MAJOR_DISCREPANCY_GE2_REQUIRES_REVIEW", True),
    ],
)
def test_07_v5_max_confidence_severity_tie_mandatory_examples(
    sev_a,
    conf_a,
    sev_b,
    conf_b,
    exp_sev,
    exp_conf,
    exp_branch,
    exp_reason,
    exp_tie,
    exp_tie_sev,
    exp_conc,
    exp_major,
):
    ea = _mock_live_branch_with_conf(sev_a, conf_a, "1" * 64, roi_id="roi_a_v5")
    eb = _mock_live_branch_with_conf(sev_b, conf_b, "2" * 64, roi_id="roi_b_v5")
    out = _eval_v5_live(ea, eb)
    assert out["policy_id"] == POLICY_DUAL_ROI_MAX_CONFIDENCE_SEVERITY_TIE_V1
    assert out["suggested_severity"] == exp_sev
    assert out["selected_confidence"] == pytest.approx(exp_conf, rel=0.0, abs=1e-12)
    assert out["selected_branch"] == exp_branch
    assert out["selection_reason"] == exp_reason
    assert out["is_confidence_tie"] is exp_tie
    assert out["tie_broken_by_severity"] is exp_tie_sev
    assert out["concordance_status"] == exp_conc
    assert out["major_discrepancy_flag"] is exp_major
    assert out["professional_review_separation"]["auto_generate_procedures_or_budgets"] is False
    assert out["professional_review_separation"]["ai_selected_confidence"] == pytest.approx(exp_conf, rel=0.0, abs=1e-12)
    assert out["professional_review_separation"]["dentist_confirmed_or_corrected_severity"] is None


def test_08_v5_policy_negative_fail_closed_and_unrounded_precision():
    ea = _mock_live_branch_with_conf("D1", 0.90, "1" * 64, roi_id="roi_a_v5")
    eb = _mock_live_branch_with_conf("D3", 0.65, "2" * 64, roi_id="roi_b_v5")

    # 1. Asociación FDI ambigua -> abstiene limpiamente (nunca elige solo ROI A ni fabrica D0)
    out_amb = _eval_v5_live(ea, eb, fdi_assoc_status="AMBIGUOUS_INTERPROXIMAL")
    assert out_amb["suggested_severity"] is None
    assert out_amb["selected_branch"] == "ABSTAINED"
    assert out_amb["selection_reason"] == SELECTION_REASON_ABSTAINED
    assert "UNCONFIRMED_LESION_ASSOCIATION" in out_amb["abstention_reason"]

    # 2. Rama B faltante / no aplicable -> abstiene sin caer a una sola rama
    eb_na = copy.deepcopy(eb)
    eb_na["applicable"] = False
    eb_na["acceptance_status"] = "NO_APLICABLE"
    eb_na["inference"] = None
    out_missing = _eval_v5_live(ea, eb_na)
    assert out_missing["suggested_severity"] is None
    assert out_missing["selection_reason"] == SELECTION_REASON_ABSTAINED

    # 3. Probabilidades inválidas o manipuladas -> error LIVE_STRICT
    eb_bad_conf = copy.deepcopy(eb)
    eb_bad_conf["inference"]["confidence"] = 0.99  # discrepa con softmax D3=0.65
    with pytest.raises(DualRoiContractError):
        _eval_v5_live(ea, eb_bad_conf)

    eb_nan = copy.deepcopy(eb)
    eb_nan["inference"]["softmax_probabilities"]["D3"] = float("nan")
    with pytest.raises(DualRoiContractError):
        _eval_v5_live(ea, eb_nan)

    # 4. Metadatos/hashes inconsistentes o cruce de entidades -> error LIVE_STRICT
    eb_bad_hash = copy.deepcopy(eb)
    eb_bad_hash["checkpoint_sha256"] = "0" * 64
    with pytest.raises(DualRoiContractError):
        _eval_v5_live(ea, eb_bad_hash)

    eb_cross = copy.deepcopy(eb)
    eb_cross["analysis_run_id"] = "run_OTHER"
    with pytest.raises(DualRoiContractError):
        _eval_v5_live(ea, eb_cross)

    # 5. Política histórica DUAL_ROI_MAX_SEVERITY_V1 conservada intacta frente a la nueva en las mismas ramas
    sev_hist_live = evaluate_dual_roi_max_severity_v1(
        ea,
        eb,
        contract_mode=CONTRACT_MODE_LIVE_STRICT,
        radiograph_id="rad_v5",
        reference_raster_sha256="a" * 64,
        analysis_id="anal_v5",
        analysis_run_id="run_v5",
        detection_id="det_v5",
        fdi_assoc_status="CONFIRMED",
    )
    assert sev_hist_live["suggested_severity"] == "D3"
    sev_hist_retro, _ = apply_dual_roi_policy(
        {"A_Tooth_Crown65": ea, "E_AttUNet_Mask_20pct": eb},
        POLICY_DUAL_ROI_MAX_SEVERITY_V1,
        contract_mode=CONTRACT_MODE_RETROSPECTIVE,
    )
    sev_v5_retro, reason_v5 = apply_dual_roi_policy(
        {"A_Tooth_Crown65": ea, "E_AttUNet_Mask_20pct": eb},
        POLICY_DUAL_ROI_MAX_CONFIDENCE_SEVERITY_TIE_V1,
        contract_mode=CONTRACT_MODE_RETROSPECTIVE,
    )
    assert sev_hist_retro == "D3"
    assert sev_v5_retro == "D1"
    assert reason_v5 == SELECTION_REASON_HIGHER_CONFIDENCE_A

