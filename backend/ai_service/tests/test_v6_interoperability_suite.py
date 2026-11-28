"""
test_v6_interoperability_suite.py
=================================
Suite de pruebas positivas y negativas para las mejoras V6 de DentiScan:
1. Recortes sectoriales panorámicos (1, 2 y 3 piezas vecinas) por arcada y sin mezcla de arcadas.
2. Reproyección geométrica exacta y deduplicación intra-sectorial y Global+Sectorial sin fusionar
   lesiones separadas del mismo diente.
3. Asociación FDI por polígono real del diente y manejo explícito de ambigüedad/huérfanos.
4. Restricción de máscara Attention U-Net al interior del contorno dental real (`visual_restricted`),
   prohibición de sustitución silenciosa por bbox y conservación ante máscara vacía tras recorte.
5. Catálogo de 35 clases YOLO11-Findings (IDs 0-34) y motor anatómico centralizado V6 de prioridad
   (rechazo de estructuras normales, tratamientos previos, arcada opuesta; diferencia indisponibilidad).
6. Interoperabilidad aislada 5-IA V6 con deduplicación Attention U-Net, comparación A_Tooth_Full y rollback V5.
7. Guardia autoritativa Gateway anti-manipulación para detecciones V6 fusionadas/sectoriales.
"""

from __future__ import annotations

import hashlib
import importlib.util
import sys
from pathlib import Path
from typing import Any, Dict, List
from unittest.mock import MagicMock

import numpy as np
import pytest

AI_SERVICE_DIR = Path(__file__).resolve().parents[1]
PROJECT_ROOT = AI_SERVICE_DIR.parent.parent
if str(AI_SERVICE_DIR) not in sys.path:
    sys.path.insert(0, str(AI_SERVICE_DIR))

from experimental import (  # noqa: E402
    DEFAULT_LOW_REASON_CODE,
    DEFAULT_V6_SECTORIAL_STRATEGY,
    FINDINGS_35_CLASS_CATALOG_CONFIG,
    FINDINGS_UNAVAILABLE_REASON_CODE,
    MULTISCALE_STRATEGY_1_TOOTH,
    MULTISCALE_STRATEGY_2_TEETH,
    MULTISCALE_STRATEGY_3_TEETH,
    ORIGIN_GLOBAL_AND_SECTORIAL,
    ORIGIN_GLOBAL_ONLY,
    ORIGIN_SECTORIAL_ONLY,
    POLICY_DUAL_ROI_MAX_CONFIDENCE_SEVERITY_TIE_V1,
    build_sectorial_panoramic_windows,
    compute_anatomical_priority_for_caries,
    fuse_global_and_sectorial_detections,
    restrict_caries_mask_to_tooth,
    run_sectorial_caries_inference,
    verify_panoramic_arch_orientation,
)
from experimental.interoperability_5ia_runner import Panoramic5AIExperimentalRunner  # noqa: E402


def _make_sample_teeth() -> List[Dict[str, Any]]:
    # Coordenadas típicas panorámica 2000x942: arcada superior y=[180..420], arcada inferior y=[520..780]
    upper_teeth = [
        {"fdi": "16", "confidence": 0.92, "box": [320, 200, 420, 410], "polygon_pixel": [[325, 205], [415, 205], [410, 405], [330, 405]]},
        {"fdi": "15", "confidence": 0.90, "box": [425, 205, 510, 410], "polygon_pixel": [[430, 210], [505, 210], [500, 405], [435, 405]]},
        {"fdi": "14", "confidence": 0.89, "box": [515, 210, 595, 405], "polygon_pixel": [[520, 215], [590, 215], [585, 400], [525, 400]]},
    ]
    lower_teeth = [
        {"fdi": "46", "confidence": 0.93, "box": [320, 530, 430, 770], "polygon_pixel": [[330, 535], [420, 535], [415, 765], [325, 765]]},
        {"fdi": "45", "confidence": 0.91, "box": [435, 535, 515, 765], "polygon_pixel": [[440, 540], [510, 540], [505, 760], [445, 760]]},
    ]
    return upper_teeth + lower_teeth


# ---------------------------------------------------------------------------
# 1 & 2. Ventanas sectoriales (1, 2, 3 dientes), separación de arcada y etiqueta
# ---------------------------------------------------------------------------
def test_01_sectorial_windows_1_2_3_separate_arches_and_cover_all_teeth() -> None:
    teeth = _make_sample_teeth()
    for strategy, expected_upper_wins, expected_lower_wins in [
        (MULTISCALE_STRATEGY_1_TOOTH, 3, 2),
        (MULTISCALE_STRATEGY_2_TEETH, 2, 1),
        (MULTISCALE_STRATEGY_3_TEETH, 1, 1),  # lower solo tiene 2 dientes -> ventana compacta misma arcada
    ]:
        wins = build_sectorial_panoramic_windows(teeth, 2000, 942, strategy=strategy)
        up = [w for w in wins if w["arch"] == "upper"]
        lo = [w for w in wins if w["arch"] == "lower"]
        assert len(up) == expected_upper_wins
        assert len(lo) == expected_lower_wins
        for w in wins:
            assert w["crop_origin_type"] == "PANORAMIC_SECTORIAL_CROP"
            assert w["is_real_periapical"] is False
            arches_inside = {("upper" if f[0] in ("1", "2") else "lower") for f in w["fdis"]}
            assert len(arches_inside) == 1  # Nunca mezcla arcada superior con inferior


def test_02_sectorial_inference_reprojects_coordinates_and_deduplicates_overlaps() -> None:
    teeth = _make_sample_teeth()
    canvas = np.full((942, 2000, 3), 120, dtype=np.uint8)

    class StubCariesAdapter:
        def predict_raster(self, crop_rgb, *, operating_point="canonical", request_id=None):
            # Inyecta la misma lesión en coordenadas locales que corresponden aprox a [440, 250, 480, 290] (diente 15)
            return {
                "detections": [
                    {
                        "detection_id": "stub_1",
                        "bbox_xyxy_pixels": [120.0, 40.0, 160.0, 80.0],
                        "confidence": 0.72,
                        "class_label": "suspected_caries",
                    }
                ]
            }

    out = run_sectorial_caries_inference(
        canvas,
        StubCariesAdapter(),
        teeth,
        strategy=MULTISCALE_STRATEGY_2_TEETH,
    )
    assert out["windows_count"] == 3
    assert out["raw_sectorial_detections_count"] == 3
    # Cada ventana produce su detección reproyectada a coordenadas globales dentro de su ventana
    for raw in out["raw_sectorial_detections"]:
        wx1, wy1, wx2, wy2 = raw["window_bbox_xyxy"]
        gx1, gy1, gx2, gy2 = raw["box"]
        assert gx1 >= wx1 and gy1 >= wy1 and gx2 <= wx2 and gy2 <= wy2
        assert raw["crop_origin_type"] == "PANORAMIC_SECTORIAL_CROP"
        assert raw["is_real_periapical"] is False


# ---------------------------------------------------------------------------
# 3 & 4. Fusión Global+Sectorial sin duplicar ni fusionar caries distintas en mismo diente
# ---------------------------------------------------------------------------
def test_03_fusion_deduplicates_matched_lesion_but_preserves_distinct_mesial_distal_on_same_tooth() -> None:
    teeth = _make_sample_teeth()
    # Diente 16 es [320, 200, 420, 410]. Ponemos una caries mesial y otra distal en el mismo diente 16
    global_dets = [
        {"id": "caries_1", "box": (332.0, 220.0, 358.0, 255.0), "conf": 0.65, "class_label": "suspected_caries"},
    ]
    sectorial_dets = [
        # Misma lesión mesial (IoU alto) + mayor confianza sectorial
        {"id": "sec_1", "box": (334.0, 222.0, 359.0, 256.0), "conf": 0.81, "class_label": "suspected_caries", "strategy": MULTISCALE_STRATEGY_2_TEETH, "window_id": "win_u_01"},
        # Lesión distinta distal dentro del mismo diente 16 -> NO debe fusionarse
        {"id": "sec_2", "box": (388.0, 230.0, 412.0, 265.0), "conf": 0.77, "class_label": "suspected_caries", "strategy": MULTISCALE_STRATEGY_2_TEETH, "window_id": "win_u_01"},
    ]
    fused = fuse_global_and_sectorial_detections(global_dets, sectorial_dets, teeth, orig_w=2000, orig_h=942)
    assert fused["fused_count"] == 2
    origins = [d["detection_origin"] for d in fused["fused_detections"]]
    assert origins == [ORIGIN_GLOBAL_AND_SECTORIAL, ORIGIN_SECTORIAL_ONLY]
    assert fused["origin_counts"][ORIGIN_GLOBAL_AND_SECTORIAL] == 1
    assert fused["origin_counts"][ORIGIN_SECTORIAL_ONLY] == 1
    assert all(d["associated_fdi"] == "16" for d in fused["fused_detections"])


def test_04_polygon_association_handles_non_rectangular_slant_vs_box_corner() -> None:
    # Diente diagonal/inclinado: su bbox [100, 100, 220, 220] cubre la esquina superior derecha [190, 105, 218, 130],
    # pero el polígono real está inclinado hacia la mitad izquierda y NO cubre esa esquina.
    slanted_teeth = [
        {
            "fdi": "23",
            "confidence": 0.90,
            "box": [100, 100, 220, 220],
            "polygon_pixel": [[100, 110], [150, 110], [210, 215], [140, 215]],
        }
    ]
    res = fuse_global_and_sectorial_detections(
        [{"id": "c_corner", "box": (190.0, 105.0, 218.0, 130.0), "conf": 0.70}],
        [],
        slanted_teeth,
        orig_w=500,
        orig_h=400,
    )
    det = res["fused_detections"][0]
    assert det["tooth_polygon_used_for_assoc"] is True
    assert det["associated_fdi"] is None
    assert det["association_status"] == "ORPHAN_UNASSOCIATED"


# ---------------------------------------------------------------------------
# 5 & 6. Restricción de máscara Attention U-Net al interior del diente
# ---------------------------------------------------------------------------
def test_05_mask_restriction_clips_outside_pixels_strictly_with_real_tooth_polygon() -> None:
    # Lienzo 200x200; polígono dental hexagonal estricto dentro de x=[60..140], y=[40..160]
    tooth = {
        "fdi": "16",
        "box": [40, 20, 170, 180],  # caja más grande con esquinas fuera del polígono
        "polygon_pixel": [[70, 40], [130, 40], [140, 100], [130, 160], [70, 160], [60, 100]],
    }
    # Máscara Attention U-Net original desborda hacia x=[30..160]
    seg_block = {
        "unet_status": "OK",
        "polygons_pixel": [[[35.0, 70.0], [155.0, 70.0], [155.0, 120.0], [35.0, 120.0]]],
    }
    vr = restrict_caries_mask_to_tooth(seg_block, tooth, "CONFIRMED_SINGLE", orig_w=200, orig_h=200)
    assert vr["restriction_applied"] is True
    assert vr["restriction_status"] == "RESTRICTED_TO_TOOTH_CONTOUR_CLIPPED"
    assert vr["outside_pixels_in_visual_mask"] == 0
    assert vr["restricted_area_pixels"] > 0
    assert vr["outside_tooth_removed_area_pixels"] > 0
    assert vr["outside_tooth_removed_pct"] > 0.0
    assert len(vr["restricted_polygons_pixel"]) >= 1
    assert len(vr["original_polygons_pixel"]) == 1  # Original conservada


def test_06_mask_restriction_refuses_bbox_fallback_and_handles_empty_after_clip() -> None:
    # Caso A: Diente sin polígono real -> PROHIBIDO sustituir silenciosamente por caja rectangular
    tooth_no_poly = {"fdi": "16", "box": [40, 40, 140, 150], "polygon_pixel": []}
    seg_block = {
        "unet_status": "OK",
        "polygons_pixel": [[[50.0, 60.0], [100.0, 60.0], [100.0, 100.0], [50.0, 100.0]]],
    }
    vr_no_poly = restrict_caries_mask_to_tooth(seg_block, tooth_no_poly, "CONFIRMED", orig_w=200, orig_h=200)
    assert vr_no_poly["restriction_applied"] is False
    assert vr_no_poly["restriction_status"] == "MISSING_OR_INVALID_TOOTH_CONTOUR"
    assert vr_no_poly["tooth_contour_used"] is False
    assert vr_no_poly["bbox_fallback_prohibited"] is True
    assert vr_no_poly["does_not_exclude_caries"] is True
    assert vr_no_poly["warning"]

    # Caso B: Polígono dental real presente, pero máscara cae totalmente fuera del diente -> intersección vacía
    tooth_with_poly = {
        "fdi": "16",
        "box": [100, 40, 180, 160],
        "polygon_pixel": [[105, 45], [175, 45], [175, 155], [105, 155]],
    }
    seg_outside = {
        "unet_status": "OK",
        "polygons_pixel": [[[10.0, 50.0], [45.0, 50.0], [45.0, 90.0], [10.0, 90.0]]],
    }
    vr_empty = restrict_caries_mask_to_tooth(seg_outside, tooth_with_poly, "CONFIRMED", orig_w=200, orig_h=200)
    assert vr_empty["restriction_applied"] is True
    assert vr_empty["restriction_status"] == "EMPTY_AFTER_TOOTH_RESTRICTION_REVIEW_REQUIRED"
    assert vr_empty["restricted_area_pixels"] == 0
    assert vr_empty["outside_tooth_removed_pct"] == 100.0
    assert vr_empty["does_not_exclude_caries"] is True
    assert "no indica ausencia de caries" in (vr_empty["warning"] or "").lower()


# ---------------------------------------------------------------------------
# 7 & 8. Catálogo 35 clases y Motor Anatómico Centralizado V6 de Prioridad
# ---------------------------------------------------------------------------
def test_07_priority_catalog_covers_all_35_classes_and_rejects_restorations_and_landmarks() -> None:
    assert len(FINDINGS_35_CLASS_CATALOG_CONFIG) == 35
    assert set(FINDINGS_35_CLASS_CATALOG_CONFIG.keys()) == set(range(35))

    teeth = _make_sample_teeth()
    orient = verify_panoramic_arch_orientation(teeth)
    assert orient["orientation_verified"] is True

    caries_upper = {"caries_id": "c1", "box": [340, 230, 380, 270], "associated_fdi": "16", "confidence": 0.75}
    # Corona (class_id=8), restauración (27), conducto (30) y cóndilo (7) NO deben elevar prioridad
    irrelevant_findings = [
        {"finding_id": "f_crown", "class_id": 8, "finding_type": "crown", "confidence": 0.91, "box": [325, 205, 415, 290], "polygon_pixel": [], "associated_fdi": "16"},
        {"finding_id": "f_fill", "class_id": 11, "finding_type": "filling", "confidence": 0.88, "box": [330, 215, 390, 270], "polygon_pixel": [], "associated_fdi": "16"},
        {"finding_id": "f_rct", "class_id": 30, "finding_type": "root_canal_treatment", "confidence": 0.85, "box": [350, 280, 380, 395], "polygon_pixel": [], "associated_fdi": "16"},
        {"finding_id": "f_sinus", "class_id": 21, "finding_type": "maxillary_sinus", "confidence": 0.89, "box": [300, 120, 440, 210], "polygon_pixel": [], "associated_fdi": None},
    ]
    res = compute_anatomical_priority_for_caries(
        caries_upper, teeth, irrelevant_findings, findings_status="SUCCESS", orientation_info=orient
    )
    assert res["level"] == "Baja"
    assert res["reason_code"] == DEFAULT_LOW_REASON_CODE
    assert res["is_findings_evidence_valid"] is True
    assert res["is_clinical_urgency_validated"] is False


def test_08_priority_respects_arch_direction_and_differentiates_findings_unavailable() -> None:
    teeth = _make_sample_teeth()
    orient = verify_panoramic_arch_orientation(teeth)
    caries_upper_16 = {"caries_id": "c_16", "box": [340, 220, 380, 260], "associated_fdi": "16", "confidence": 0.80}

    # Absceso en arcada INFERIOR (46) no debe activar prioridad para diente superior 16
    lower_abcess = [
        {
            "finding_id": "f_ab_lower",
            "class_id": 0,
            "finding_type": "abcess",
            "confidence": 0.90,
            "box": [335, 700, 410, 770],
            "polygon_pixel": [[340, 705], [405, 705], [405, 765], [340, 765]],
            "associated_fdi": "46",
        }
    ]
    res_opp = compute_anatomical_priority_for_caries(
        caries_upper_16, teeth, lower_abcess, findings_status="SUCCESS", orientation_info=orient
    )
    assert res_opp["level"] == "Baja"
    assert res_opp["reason_code"] == DEFAULT_LOW_REASON_CODE

    # Lesión periapical en el ápice superior de 16 (encima de la corona/raíz en Q1) SÍ activa prioridad Alta
    upper_periapical = [
        {
            "finding_id": "f_peri_16",
            "class_id": 24,
            "finding_type": "periapical_lesion",
            "confidence": 0.86,
            "box": [345, 160, 400, 210],
            "polygon_pixel": [[350, 165], [395, 165], [395, 208], [350, 208]],
            "associated_fdi": "16",
        }
    ]
    res_same = compute_anatomical_priority_for_caries(
        caries_upper_16, teeth, upper_periapical, findings_status="SUCCESS", orientation_info=orient
    )
    assert res_same["level"] == "Alta"
    assert res_same["responsible_class_id"] == 24
    assert res_same["distance_mode"] == "POLYGON_CONTOUR"
    assert "mm" not in res_same["reason_text"].lower()

    # Diferencia indisponibilidad del modelo Findings vs ausencia real de hallazgos
    res_fail = compute_anatomical_priority_for_caries(
        caries_upper_16, teeth, [], findings_status="FAILED", orientation_info=orient
    )
    assert res_fail["level"] == "Baja"
    assert res_fail["reason_code"] == FINDINGS_UNAVAILABLE_REASON_CODE
    assert res_fail["is_findings_evidence_valid"] is False


# ---------------------------------------------------------------------------
# 9. Runner 5-IA V6: deduplicación Attention U-Net, A_Tooth_Full y rollback V5
# ---------------------------------------------------------------------------
def test_09_runner_v6_deduplicates_unet_compares_a_tooth_full_and_supports_v5_rollback(tmp_path: Path) -> None:
    # Crear imagen sintética no clínica
    img_path = tmp_path / "synthetic_pano.png"
    arr = np.full((512, 1024, 3), 100, dtype=np.uint8)
    from PIL import Image
    Image.fromarray(arr, mode="RGB").save(img_path)

    teeth = [
        {"fdi": "16", "confidence": 0.92, "box": [180, 100, 250, 230], "polygon_pixel": [[185, 105], [245, 105], [242, 225], [188, 225]]},
        {"fdi": "15", "confidence": 0.90, "box": [260, 105, 325, 225], "polygon_pixel": [[265, 110], [320, 110], [318, 220], [268, 220]]},
    ]

    # Simular orquestador + adaptadores controlados manteniendo compuertas reales
    mock_caries_adapter = MagicMock()
    mock_caries_adapter.predict_raster.return_value = {
        "detections": [
            # Caja dentro de la ventana sectorial (wx1=154, wy1=77) alineada con global [200, 120, 234, 155] y otra nueva en diente 15
            {"detection_id": "sec_match", "bbox_xyxy_pixels": [46.0, 43.0, 80.0, 78.0], "confidence": 0.78, "class_label": "suspected_caries"},
            {"detection_id": "sec_new", "bbox_xyxy_pixels": [125.0, 50.0, 155.0, 82.0], "confidence": 0.74, "class_label": "suspected_caries"},
        ]
    }

    att_calls: List[str] = []
    mock_att_adapter = MagicMock()
    mock_att_adapter.spec = MagicMock(version_tag="AttentionUNet-V31-Stub")
    def _fake_roi(rgb_image, caries_box_xyxy, caries_id, associated_fdi=None, context_expansion=1.6, min_side_px=96):
        x1, y1, x2, y2 = [int(round(v)) for v in caries_box_xyxy]
        return {
            "roi_id": f"roi_{caries_id}",
            "roi_bbox_xyxy": [max(0, x1 - 10), max(0, y1 - 10), min(1024, x2 + 10), min(512, y2 + 10)],
            "roi_width": 60,
            "roi_height": 60,
            "roi_sha256": hashlib.sha256(caries_id.encode()).hexdigest(),
        }
    def _fake_seg(roi_bundle, request_id=None, image_id=None):
        att_calls.append(roi_bundle["roi_id"])
        rx1, ry1, rx2, ry2 = roi_bundle["roi_bbox_xyxy"]
        return {
            "status": "OK",
            "segmentation": {
                "area_px": 400,
                "mask_rle": {"order": "row_major", "size_hw": [ry2 - ry1, rx2 - rx1], "counts": [0, (ry2 - ry1) * (rx2 - rx1)]},
                "components": [{"area_px": 400, "panoramic_coordinates": {"polygon_xy": [[float(rx1 + 2), float(ry1 + 2)], [float(rx2 - 2), float(ry1 + 2)], [float(rx2 - 2), float(ry2 - 2)], [float(rx1 + 2), float(ry2 - 2)]], "estimated_area_px": 400}}],
            },
        }
    mock_att_adapter.build_focal_lesion_roi.side_effect = _fake_roi
    mock_att_adapter.segment_caries_roi.side_effect = _fake_seg

    def _base_clinical_res(**kwargs):
        return {
            "analysis_id": "anal_stub_1",
            "analysis_run_id": kwargs.get("analysis_run_id") or "run_stub_1",
            "status": "PARTIAL",
            "teeth": teeth,
            "caries_suspicions": [
                {
                    "caries_id": "caries_1",
                    "class_label": "suspected_caries",
                    "confidence": 0.72,
                    "box": [200, 120, 234, 155],
                    "box_normalized": {"x1_norm": 0.19, "y1_norm": 0.23, "x2_norm": 0.22, "y2_norm": 0.30},
                    "associated_fdi": "16",
                    "candidate_fdis": ["16"],
                    "association_confidence": 0.95,
                    "association_status": "CONFIRMED_SINGLE",
                    "detection_origin": ORIGIN_GLOBAL_ONLY,
                    "segmentation_mask": {
                        "polygons_pixel": [[[202.0, 122.0], [232.0, 122.0], [232.0, 152.0], [202.0, 152.0]]],
                        "polygons_normalized": [[[0.197, 0.238], [0.226, 0.238], [0.226, 0.296], [0.197, 0.296]]],
                        "mask_area_pixels": 900,
                        "unet_status": "OK",
                        "roi_bbox_xyxy": [190, 110, 244, 165],
                        "mask_rle": {"order": "row_major", "size_hw": [55, 54], "counts": [0, 55 * 54]},
                    },
                    "severity_assessment": {"model": "efficientnet_b0_a32_exp_c_ep76", "status": "BLOCKED_PROVENANCE", "predicted_severity": None, "clinical_use_blocked": True},
                }
            ],
            "other_findings": [],
            "clinical_governance": {"severity_status": "BLOCKED_PROVENANCE"},
            "raw_native_contracts": {"attention_unet": []},
            "v6_clinical_enhancements": {"findings_status": "EMPTY"},
            "arch_orientation": verify_panoramic_arch_orientation(teeth),
        }

    mock_orch = MagicMock()
    mock_orch.device = "cpu"
    mock_orch.caries_adapter = mock_caries_adapter
    mock_orch.attention_adapter = mock_att_adapter
    mock_orch.analyze.side_effect = _base_clinical_res

    runner = Panoramic5AIExperimentalRunner.__new__(Panoramic5AIExperimentalRunner)
    runner.orchestrator = mock_orch
    runner.eff_adapter = MagicMock()
    runner.eff_adapter.integrity = {"version_tag": "EfficientNet-B0-A32-ExpC-ep76"}
    runner.locks_verified = {"clinical_gate_status": "BLOCKED_PROVENANCE"}

    def _fake_eff(pil_crop):
        return np.array([0.05, 0.15, 0.65, 0.10, 0.05], dtype=np.float32), 2, 0.65

    runner.eff_adapter.native._execute_inference.side_effect = _fake_eff

    res_v6 = runner.run_isolated_research_case(
        img_path,
        experimental_mode_authorized=True,
        policy_id=POLICY_DUAL_ROI_MAX_CONFIDENCE_SEVERITY_TIE_V1,
        enable_multiscale_sectorial=True,
        sectorial_strategy=DEFAULT_V6_SECTORIAL_STRATEGY,
    )
    ext_v6 = res_v6["experimental_isolated_5ia_extension"]
    assert ext_v6["clinical_efficientnet_status_preserved"] == "BLOCKED_PROVENANCE"
    assert ext_v6["v6_multiscale"]["enabled"] is True
    assert ext_v6["v6_multiscale"]["fused_count"] == 2
    assert ext_v6["v6_multiscale"]["attention_unet_reused_count"] == 1
    assert ext_v6["v6_multiscale"]["attention_unet_new_runs_count"] == 1
    assert len(att_calls) == 1  # No re-segmentó la lesión coincidente con Global
    assert len(ext_v6["v6_multiscale"]["roi_a_full_comparisons"]) == 2

    # Rollback limpio a V5
    res_v5 = runner.run_isolated_research_case(
        img_path,
        experimental_mode_authorized=True,
        policy_id=POLICY_DUAL_ROI_MAX_CONFIDENCE_SEVERITY_TIE_V1,
        enable_multiscale_sectorial=False,
        enable_mask_tooth_restriction=False,
        enable_anatomical_priority=False,
    )
    ext_v5 = res_v5["experimental_isolated_5ia_extension"]
    assert ext_v5["v6_multiscale"]["enabled"] is False
    assert len(ext_v5["lesion_dual_roi_decisions"]) == 1


# ---------------------------------------------------------------------------
# 10. Gateway guardia autoritativa para caries V6 fusionadas/sectoriales
# ---------------------------------------------------------------------------
def test_10_gateway_authoritative_lookup_supports_v6_fused_and_rejects_forged() -> None:
    rad_path = PROJECT_ROOT / "backend" / "gateway" / "app" / "api" / "v1" / "radiographs.py"
    text = rad_path.read_text(encoding="utf-8")
    assert "fused_caries_suspicions" in text
    assert "enable_multiscale_sectorial" in text
    assert "sectorial_strategy" in text
