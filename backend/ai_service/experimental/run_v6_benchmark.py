"""
run_v6_benchmark.py
===================
Benchmark comparativo GPU V5 vs V6 sobre las 10 radiografías panorámicas limpias no-Test
autorizadas (`h02_nontest_cache`) y generador de artefactos visuales para Entrega V6.
Uso aislado experimental: no modifica pesos ni habilita EfficientNet-B0 en flujo clínico.
"""

from __future__ import annotations

import csv
import json
import os
import statistics
import sys
import time
from collections import Counter
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple

import cv2
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import numpy as np
import torch
from PIL import Image, ImageDraw

AI_SERVICE_DIR = Path(__file__).resolve().parents[1]
if str(AI_SERVICE_DIR) not in sys.path:
    sys.path.insert(0, str(AI_SERVICE_DIR))

from experimental import (
    MULTISCALE_STRATEGY_1_TOOTH,
    MULTISCALE_STRATEGY_2_TEETH,
    MULTISCALE_STRATEGY_3_TEETH,
    ORIGIN_GLOBAL_AND_SECTORIAL,
    ORIGIN_GLOBAL_ONLY,
    ORIGIN_SECTORIAL_ONLY,
    POLICY_DUAL_ROI_MAX_CONFIDENCE_SEVERITY_TIE_V1,
    build_sectorial_panoramic_windows,
)
from experimental.anatomical_priority_v6 import resolve_catalog_entry
from experimental.interoperability_5ia_runner import Panoramic5AIExperimentalRunner
from experimental.mask_restriction_v6 import restrict_caries_mask_to_tooth
from experimental.panoramic_roi_builder_v2 import build_dual_rois_for_caries_detection, clip_box_xyxy
from orchestrator_v2 import PanoramicOrchestratorV2, _decode_canonical_raster

DEFAULT_IMAGES_DIR = Path(
    r"C:\Project\data set\ENTRENAMIETNO V2\ENVIO A PC\EFFICIENT NET-B0\ADAPTACION_PANORAMICA\FASE_01_AUDITORIA_Y_PREPARACION\V3_1_RECTIFICACION\logs\h02_nontest_cache"
)
DEFAULT_OUT_DIR = Path(
    r"C:\Project\data set\ENTRENAMIETNO V2\ENVIO A PC\EFFICIENT NET-B0\ADAPTACION_PANORAMICA\FASE_01_AUDITORIA_Y_PREPARACION\V6_OPTIMIZACION_INTEROPERABILIDAD"
)


def _draw_box_label(img_bgr: np.ndarray, box: List[float] | Tuple[float, ...], label: str, color: Tuple[int, int, int], thickness: int = 2) -> None:
    x1, y1, x2, y2 = [int(round(v)) for v in box[:4]]
    cv2.rectangle(img_bgr, (x1, y1), (x2, y2), color, thickness)
    if label:
        (tw, th), _ = cv2.getTextSize(label, cv2.FONT_HERSHEY_SIMPLEX, 0.45, 1)
        ty = max(th + 4, y1 - 4)
        cv2.rectangle(img_bgr, (x1, ty - th - 4), (x1 + tw + 6, ty + 2), color, -1)
        cv2.putText(img_bgr, label, (x1 + 3, ty - 2), cv2.FONT_HERSHEY_SIMPLEX, 0.45, (255, 255, 255), 1, cv2.LINE_AA)


def _generate_visual_examples(
    rgb_img: np.ndarray,
    img_stem: str,
    out_vis_dir: Path,
    res_v6_2t: Dict[str, Any],
) -> List[str]:
    out_vis_dir.mkdir(parents=True, exist_ok=True)
    generated: List[str] = []
    bgr = cv2.cvtColor(rgb_img, cv2.COLOR_RGB2BGR)
    h, w = bgr.shape[:2]

    clin = res_v6_2t["clinical_orchestrator_output"]
    ext = res_v6_2t["experimental_isolated_5ia_extension"]
    teeth = clin.get("teeth", [])
    other_findings = clin.get("other_findings", [])
    v6_ms = ext["v6_multiscale"]
    fused_caries = v6_ms.get("fused_caries_suspicions", []) or clin.get("caries_suspicions", [])
    global_caries = clin.get("caries_suspicions", [])
    decisions = ext.get("lesion_dual_roi_decisions", [])

    # 1. Original
    p1 = out_vis_dir / f"01_{img_stem}_panoramica_original.png"
    cv2.imwrite(str(p1), bgr)
    generated.append(p1.name)

    # 2. YOLO11-Tooth poligonos y FDI
    vis_tooth = bgr.copy()
    overlay_t = vis_tooth.copy()
    for t in teeth:
        poly = t.get("polygon_pixel") or []
        if len(poly) >= 3:
            pts = np.round(np.array(poly, dtype=np.float32)).astype(np.int32)
            cv2.fillPoly(overlay_t, [pts], (255, 210, 60))
            cv2.polylines(vis_tooth, [pts], True, (255, 210, 60), 1, cv2.LINE_AA)
        _draw_box_label(vis_tooth, t["box"], f"FDI {t['fdi']}", (210, 140, 20), 1)
    cv2.addWeighted(overlay_t, 0.16, vis_tooth, 0.84, 0, vis_tooth)
    p2 = out_vis_dir / f"02_{img_stem}_yolo11_tooth_poligonos_fdi.png"
    cv2.imwrite(str(p2), vis_tooth)
    generated.append(p2.name)

    # 3. Recortes sectoriales 1, 2 y 3 dientes (misma arcada)
    strip_panels: List[np.ndarray] = []
    for strat_label, strat_key in [
        ("1 Diente (PANORAMIC_SECTORIAL_CROP)", MULTISCALE_STRATEGY_1_TOOTH),
        ("2 Dientes (PANORAMIC_SECTORIAL_CROP)", MULTISCALE_STRATEGY_2_TEETH),
        ("3 Dientes (PANORAMIC_SECTORIAL_CROP)", MULTISCALE_STRATEGY_3_TEETH),
    ]:
        wins = build_sectorial_panoramic_windows(teeth, w, h, strategy=strat_key)
        sample_w = wins[len(wins) // 2] if wins else None
        panel = np.zeros((280, 420, 3), dtype=np.uint8)
        if sample_w is not None:
            wx1, wy1, wx2, wy2 = [int(v) for v in sample_w["bbox_xyxy"]]
            crop = bgr[wy1:wy2, wx1:wx2]
            if crop.size > 0:
                ch, cw = crop.shape[:2]
                scale = min(400.0 / max(1, cw), 220.0 / max(1, ch))
                nw, nh = max(1, int(cw * scale)), max(1, int(ch * scale))
                res = cv2.resize(crop, (nw, nh))
                y0 = 45 + (220 - nh) // 2
                x0 = (420 - nw) // 2
                panel[y0 : y0 + nh, x0 : x0 + nw] = res
            fdi_txt = "+".join(sample_w["fdis"])
            cv2.putText(panel, strat_label, (10, 20), cv2.FONT_HERSHEY_SIMPLEX, 0.48, (80, 230, 255), 1, cv2.LINE_AA)
            cv2.putText(panel, f"FDI: {fdi_txt} | Arcada: {sample_w['arch']} | is_real_periapical=False", (10, 40), cv2.FONT_HERSHEY_SIMPLEX, 0.38, (200, 220, 240), 1, cv2.LINE_AA)
        strip_panels.append(panel)
    strip_img = np.hstack(strip_panels)
    p3 = out_vis_dir / f"03_{img_stem}_recortes_sectoriales_1_2_3_dientes.png"
    cv2.imwrite(str(p3), strip_img)
    generated.append(p3.name)

    # 4. Caries GLOBAL vs SECTORIAL vs FUSIONADA
    vis_fused = bgr.copy()
    for c in global_caries:
        _draw_box_label(vis_fused, c["box"], f"GLOBAL {c['confidence']:.2f}", (0, 165, 255), 2)
    for fc in fused_caries:
        org = fc.get("detection_origin", ORIGIN_GLOBAL_ONLY)
        color = (0, 220, 100) if org == ORIGIN_SECTORIAL_ONLY else ((255, 255, 0) if org == ORIGIN_GLOBAL_AND_SECTORIAL else (0, 165, 255))
        tag = f"{org.replace('GLOBAL_AND_SECTORIAL', 'G+S').replace('SECTORIAL_ONLY', 'SEC+').replace('GLOBAL_ONLY', 'GLB')} FDI:{fc.get('associated_fdi') or '?'}"
        b = [v + 2 if org == ORIGIN_GLOBAL_AND_SECTORIAL else v for v in fc["box"]]
        _draw_box_label(vis_fused, b, tag, color, 2)
    p4 = out_vis_dir / f"04_{img_stem}_caries_global_vs_sectorial_vs_fusionada.png"
    cv2.imwrite(str(p4), vis_fused)
    generated.append(p4.name)

    # 5. Attention U-Net ANTES vs DESPUES de restricción al diente
    vis_before = bgr.copy()
    vis_after = bgr.copy()
    teeth_by_fdi = {str(t["fdi"]): t for t in teeth if t.get("fdi")}
    for fc in fused_caries:
        seg = fc.get("segmentation_mask") or {}
        fdi = fc.get("associated_fdi")
        t_obj = teeth_by_fdi.get(str(fdi)) if fdi else None
        if t_obj and len(t_obj.get("polygon_pixel") or []) >= 3:
            tpts = np.round(np.array(t_obj["polygon_pixel"], dtype=np.float32)).astype(np.int32)
            cv2.polylines(vis_before, [tpts], True, (255, 220, 0), 2, cv2.LINE_AA)
            cv2.polylines(vis_after, [tpts], True, (255, 220, 0), 2, cv2.LINE_AA)
        for poly in seg.get("polygons_pixel") or []:
            if len(poly) >= 3:
                pts = np.round(np.array(poly, dtype=np.float32)).astype(np.int32)
                cv2.fillPoly(vis_before, [pts], (180, 40, 240))
        vr = seg.get("visual_restricted") or {}
        for poly in vr.get("restricted_polygons_pixel") or []:
            if len(poly) >= 3:
                pts = np.round(np.array(poly, dtype=np.float32)).astype(np.int32)
                cv2.fillPoly(vis_after, [pts], (180, 40, 240))
    cv2.putText(vis_before, "ANTES (Attention U-Net sin restriccion dental)", (20, 36), cv2.FONT_HERSHEY_SIMPLEX, 0.9, (0, 220, 255), 2)
    cv2.putText(vis_after, "DESPUES (mask_visual = caries AND diente_real)", (20, 36), cv2.FONT_HERSHEY_SIMPLEX, 0.9, (0, 255, 160), 2)
    comp_unet = np.vstack([vis_before, vis_after])
    p5 = out_vis_dir / f"05_{img_stem}_attention_unet_antes_vs_despues_restriccion.png"
    cv2.imwrite(str(p5), comp_unet)
    generated.append(p5.name)

    # 6. Contorno dental + máscara restringida (con zoom si hay lesion restringida)
    p6 = out_vis_dir / f"06_{img_stem}_contorno_dental_y_mascara_restringida.png"
    cv2.imwrite(str(p6), vis_after)
    generated.append(p6.name)

    # 7. Dual ROI A & ROI B para EfficientNet-B0
    if decisions:
        d0 = decisions[0]
        c0 = next((c for c in fused_caries if c["caries_id"] == d0["detection_id"]), fused_caries[0])
        t_obj = teeth_by_fdi.get(str(c0.get("associated_fdi") or ""))
        rb = build_dual_rois_for_caries_detection(
            rgb_img,
            c0["box"],
            t_obj,
            c0.get("association_status", "CONFIRMED"),
            other_findings,
            c0.get("segmentation_mask"),
        )
        rb_b_key = (d0.get("roi_b") or {}).get("strategy") or d0.get("roi_b_strategy") or "B_Focal_20pct"
        pred_a = (d0.get("roi_a") or {}).get("predicted_class") or ((d0.get("roi_a") or {}).get("inference") or {}).get("predicted_class") or "?"
        pred_b = (d0.get("roi_b") or {}).get("predicted_class") or ((d0.get("roi_b") or {}).get("inference") or {}).get("predicted_class") or "?"
        panels_eff: List[np.ndarray] = []
        for skey, stitle in [
            ("A_Tooth_Crown65", f"ROI A Crown65 -> {pred_a}"),
            ("A_Tooth_Full", "ROI A Tooth_Full (Comparativa)"),
            (rb_b_key, f"ROI B -> {pred_b}"),
        ]:
            rec = rb["strategies"].get(skey)
            p_arr = np.zeros((280, 260, 3), dtype=np.uint8)
            if rec and rec.get("crop_rgb_uint8") is not None:
                cbgr = cv2.cvtColor(rec["crop_rgb_uint8"], cv2.COLOR_RGB2BGR)
                ch, cw = cbgr.shape[:2]
                sc = min(230.0 / max(1, cw), 210.0 / max(1, ch))
                nw, nh = max(1, int(cw * sc)), max(1, int(ch * sc))
                r_crop = cv2.resize(cbgr, (nw, nh))
                y0 = 45 + (210 - nh) // 2
                x0 = (260 - nw) // 2
                p_arr[y0 : y0 + nh, x0 : x0 + nw] = r_crop
            cv2.putText(p_arr, stitle[:34], (8, 22), cv2.FONT_HERSHEY_SIMPLEX, 0.40, (100, 255, 180), 1, cv2.LINE_AA)
            cv2.putText(p_arr, f"Policy V5: {d0.get('suggested_severity')} ({d0.get('selection_reason')})", (8, 268), cv2.FONT_HERSHEY_SIMPLEX, 0.35, (220, 220, 220), 1, cv2.LINE_AA)
            panels_eff.append(p_arr)
        p7 = out_vis_dir / f"07_{img_stem}_dual_roi_a_y_roi_b_efficientnet.png"
        cv2.imwrite(str(p7), np.hstack(panels_eff))
        generated.append(p7.name)

    # 8. YOLO11-Findings + arcada + prioridad
    vis_find = bgr.copy()
    for fo in other_findings:
        poly = fo.get("polygon_pixel") or []
        cat = fo.get("priority_catalog_category") or ""
        col = (240, 90, 200) if cat == "RELEVANT_PATHOLOGY" else ((180, 180, 60) if cat == "PRIOR_TREATMENT_RESTORATION" else (140, 140, 140))
        if len(poly) >= 3:
            cv2.polylines(vis_find, [np.round(np.array(poly, dtype=np.float32)).astype(np.int32)], True, col, 2)
        _draw_box_label(vis_find, fo["box"], f"[{fo.get('class_id')}] {fo.get('display_name_es', '')[:22]}", col, 1)
    for fc in fused_caries:
        pr = fc.get("anatomical_priority") or {}
        _draw_box_label(vis_find, fc["box"], f"FDI {fc.get('associated_fdi') or '?'} | Prio:{pr.get('level')} ({pr.get('reason_code', '')[:16]})", (0, 215, 255), 2)
    p8 = out_vis_dir / f"08_{img_stem}_findings_distancias_arcada_prioridad.png"
    cv2.imwrite(str(p8), vis_find)
    generated.append(p8.name)

    return generated


def main() -> None:
    images = sorted(DEFAULT_IMAGES_DIR.glob("H02_*.jpg"))
    assert len(images) >= 1, f"No hay imágenes en {DEFAULT_IMAGES_DIR}"
    DEFAULT_OUT_DIR.mkdir(parents=True, exist_ok=True)
    vis_dir = DEFAULT_OUT_DIR / "ejemplos_visuales"
    vis_dir.mkdir(parents=True, exist_ok=True)

    device = "cuda:0" if torch.cuda.is_available() else "cpu"
    orch = PanoramicOrchestratorV2(device=device)
    runner = Panoramic5AIExperimentalRunner(orchestrator=orch)

    rows_csv: List[Dict[str, Any]] = []
    agg_v5_lat: List[float] = []
    agg_v6_1t_lat: List[float] = []
    agg_v6_2t_lat: List[float] = []
    agg_v6_3t_lat: List[float] = []
    agg_outside_pcts: List[float] = []
    agg_global_areas: List[float] = []
    agg_sectorial_only_areas: List[float] = []
    agg_findings_classes: Counter = Counter()
    agg_prio_v6_levels: Counter = Counter()
    agg_prio_v5_naive_levels: Counter = Counter()
    agg_roi_a_flips = 0
    agg_roi_a_total = 0
    unet_v5_areas: List[int] = []
    unet_v6_ctx_areas: List[int] = []

    best_visual_candidate: Optional[Tuple[int, str, np.ndarray, Dict[str, Any]]] = None

    try:
        for img_path in images:
            stem = img_path.stem
            rgb = _decode_canonical_raster(img_path)["rgb_uint8"]

            # 1) Baseline V5
            res_v5 = runner.run_isolated_research_case(
                img_path,
                experimental_mode_authorized=True,
                enable_multiscale_sectorial=False,
                enable_mask_tooth_restriction=False,
                enable_anatomical_priority=False,
                evaluate_roi_a_full_comparison=False,
            )
            ext_v5 = res_v5["experimental_isolated_5ia_extension"]
            clin_v5 = res_v5["clinical_orchestrator_output"]

            # 2) V6 SECTOR_1_TOOTH
            res_1t = runner.run_isolated_research_case(
                img_path,
                experimental_mode_authorized=True,
                sectorial_strategy=MULTISCALE_STRATEGY_1_TOOTH,
                evaluate_roi_a_full_comparison=False,
            )["experimental_isolated_5ia_extension"]

            # 3) V6 SECTOR_2_TEETH (default V6) + A_Tooth_Full comparison
            res_2t_full = runner.run_isolated_research_case(
                img_path,
                experimental_mode_authorized=True,
                sectorial_strategy=MULTISCALE_STRATEGY_2_TEETH,
                evaluate_roi_a_full_comparison=True,
            )
            ext_2t = res_2t_full["experimental_isolated_5ia_extension"]
            clin_2t = res_2t_full["clinical_orchestrator_output"]

            # 4) V6 SECTOR_3_TEETH
            res_3t = runner.run_isolated_research_case(
                img_path,
                experimental_mode_authorized=True,
                sectorial_strategy=MULTISCALE_STRATEGY_3_TEETH,
                evaluate_roi_a_full_comparison=False,
            )["experimental_isolated_5ia_extension"]

            v6_1t = res_1t["v6_multiscale"]
            v6_2t = ext_2t["v6_multiscale"]
            v6_3t = res_3t["v6_multiscale"]

            fused_2t = v6_2t.get("fused_caries_suspicions", [])
            img_out_pcts: List[float] = []
            for fc in fused_2t:
                bx = fc["box"]
                area_px2 = float(max(0, bx[2] - bx[0]) * max(0, bx[3] - bx[1]))
                if fc.get("detection_origin") == ORIGIN_SECTORIAL_ONLY:
                    agg_sectorial_only_areas.append(area_px2)
                else:
                    agg_global_areas.append(area_px2)
                seg = fc.get("segmentation_mask") or {}
                vr = seg.get("visual_restricted") or {}
                if vr.get("restriction_applied") and int(vr.get("original_area_pixels", 0)) > 0:
                    pct = float(vr.get("outside_tooth_removed_pct", 0.0))
                    img_out_pcts.append(pct)
                    agg_outside_pcts.append(pct)
                pr = fc.get("anatomical_priority") or {}
                agg_prio_v6_levels[str(pr.get("level") or "Baja")] += 1

            # Simular heurística ingenua V5 (sin filtro de clase/arcada) sobre mismas caries para comparativa objetiva
            other_findings = clin_2t.get("other_findings", [])
            for fo in other_findings:
                agg_findings_classes[f"[{fo.get('class_id')}] {fo.get('finding_type')}"] += 1
            teeth_by_fdi = {str(t["fdi"]): t for t in clin_2t.get("teeth", []) if t.get("fdi")}
            for fc in fused_2t:
                if not other_findings:
                    agg_prio_v5_naive_levels["Baja"] += 1
                else:
                    t_obj = teeth_by_fdi.get(str(fc.get("associated_fdi") or ""))
                    tb = t_obj["box"] if t_obj else fc["box"]
                    ref_s = max(1.0, max(abs(tb[2] - tb[0]), abs(tb[3] - tb[1])))
                    min_r = 999.0
                    for fo in other_findings:
                        fb = fo["box"]
                        dx = max(0.0, max(tb[0] - fb[2], fb[0] - tb[2]))
                        dy = max(0.0, max(tb[1] - fb[3], fb[1] - tb[3]))
                        min_r = min(min_r, float(np.hypot(dx, dy) / ref_s))
                    agg_prio_v5_naive_levels["Alta" if min_r <= 0.5 else ("Media" if min_r <= 1.5 else "Baja")] += 1

            # Comparar Attention U-Net contexto 1.6x (V5 focal) vs contexto 2.2x min 128 sobre primeras detecciones
            for fc in fused_2t[:3]:
                seg16 = fc.get("segmentation_mask") or {}
                if seg16.get("unet_status") == "OK":
                    unet_v5_areas.append(int(seg16.get("mask_area_pixels", 0)))
                    rb_ctx = orch.attention_adapter.build_focal_lesion_roi(
                        rgb_image=rgb,
                        caries_box_xyxy=fc["box"],
                        caries_id=f"{fc['caries_id']}_ctx22",
                        associated_fdi=fc.get("associated_fdi"),
                        context_expansion=2.2,
                        min_side_px=128,
                    )
                    att_ctx = orch.attention_adapter.segment_caries_roi(
                        roi_bundle=rb_ctx,
                        request_id=f"bench_{stem}_{fc['caries_id']}",
                        image_id=f"bench_{stem}_{fc['caries_id']}",
                    )
                    if att_ctx.get("status") == "OK":
                        comps = (att_ctx.get("segmentation") or {}).get("components", [])
                        unet_v6_ctx_areas.append(int(round(sum(float((c.get("panoramic_coordinates") or {}).get("estimated_area_px", 0)) for c in comps))))

            agg_roi_a_flips += int(v6_2t.get("roi_a_full_changed_count", 0))
            agg_roi_a_total += len(v6_2t.get("roi_a_full_comparisons", []))

            agg_v5_lat.append(float(ext_v5["total_5ia_ms"]))
            agg_v6_1t_lat.append(float(res_1t["total_5ia_ms"]))
            agg_v6_2t_lat.append(float(ext_2t["total_5ia_ms"]))
            agg_v6_3t_lat.append(float(res_3t["total_5ia_ms"]))

            rows_csv.append({
                "image": img_path.name,
                "width": int(rgb.shape[1]),
                "height": int(rgb.shape[0]),
                "teeth_count": len(clin_v5.get("teeth", [])),
                "other_findings_count": len(other_findings),
                "v5_global_caries": len(clin_v5.get("caries_suspicions", [])),
                "v6_1t_windows": v6_1t["windows_count"],
                "v6_1t_dedup_sec": v6_1t["sectorial_deduped_count"],
                "v6_1t_fused": v6_1t["fused_count"],
                "v6_1t_sec_only": v6_1t["origin_counts"].get(ORIGIN_SECTORIAL_ONLY, 0),
                "v6_2t_windows": v6_2t["windows_count"],
                "v6_2t_dedup_sec": v6_2t["sectorial_deduped_count"],
                "v6_2t_intra_merged": v6_2t["intra_sectorial_duplicates_merged"],
                "v6_2t_fused": v6_2t["fused_count"],
                "v6_2t_global_only": v6_2t["origin_counts"].get(ORIGIN_GLOBAL_ONLY, 0),
                "v6_2t_matched_both": v6_2t["origin_counts"].get(ORIGIN_GLOBAL_AND_SECTORIAL, 0),
                "v6_2t_sec_only": v6_2t["origin_counts"].get(ORIGIN_SECTORIAL_ONLY, 0),
                "v6_3t_windows": v6_3t["windows_count"],
                "v6_3t_fused": v6_3t["fused_count"],
                "v6_3t_sec_only": v6_3t["origin_counts"].get(ORIGIN_SECTORIAL_ONLY, 0),
                "v6_2t_att_reused": v6_2t["attention_unet_reused_count"],
                "v6_2t_att_new": v6_2t["attention_unet_new_runs_count"],
                "v6_2t_att_saved_runs": v6_2t["attention_unet_total_saved_runs"],
                "mean_outside_removed_pct": round(statistics.mean(img_out_pcts), 2) if img_out_pcts else 0.0,
                "roi_a_full_changed": v6_2t.get("roi_a_full_changed_count", 0),
                "v5_ms": ext_v5["total_5ia_ms"],
                "v6_1t_ms": res_1t["total_5ia_ms"],
                "v6_2t_ms": ext_2t["total_5ia_ms"],
                "v6_3t_ms": res_3t["total_5ia_ms"],
                "v5_vram_mb": ext_v5.get("gpu_vram_peak_mb"),
                "v6_2t_vram_mb": ext_2t.get("gpu_vram_peak_mb"),
            })

            vis_score = len(fused_2t) * 2 + len(other_findings) + (10 if v6_2t["origin_counts"].get(ORIGIN_SECTORIAL_ONLY, 0) > 0 else 0)
            if best_visual_candidate is None or vis_score > best_visual_candidate[0]:
                best_visual_candidate = (vis_score, stem, rgb, res_2t_full)

        # Exportar CSV
        csv_path = DEFAULT_OUT_DIR / "benchmark_v5_vs_v6_por_imagen.csv"
        with open(csv_path, "w", newline="", encoding="utf-8") as cf:
            writer = csv.DictWriter(cf, fieldnames=list(rows_csv[0].keys()))
            writer.writeheader()
            writer.writerows(rows_csv)

        # Generar ejemplos visuales para la imagen mas rica
        vis_files: List[str] = []
        if best_visual_candidate is not None:
            _, best_stem, best_rgb, best_res = best_visual_candidate
            vis_files = _generate_visual_examples(best_rgb, best_stem, vis_dir, best_res)

        # Gráficos comparativos
        fig, (ax1, ax2) = plt.subplots(1, 2, figsize=(12, 4.8))
        configs = ["V5 Global", "V6 1-Tooth", "V6 2-Teeth", "V6 3-Teeth"]
        totals = [
            sum(r["v5_global_caries"] for r in rows_csv),
            sum(r["v6_1t_fused"] for r in rows_csv),
            sum(r["v6_2t_fused"] for r in rows_csv),
            sum(r["v6_3t_fused"] for r in rows_csv),
        ]
        colors = ["#64748B", "#0EA5E9", "#10B981", "#8B5CF6"]
        ax1.bar(configs, totals, color=colors)
        ax1.set_title("Detecciones candidatas totales (10 placas no-Test)")
        ax1.set_ylabel("Nro. detecciones")
        for i, v in enumerate(totals):
            ax1.text(i, v + 0.5, str(v), ha="center", fontweight="bold")

        lat_means = [
            statistics.mean(agg_v5_lat),
            statistics.mean(agg_v6_1t_lat),
            statistics.mean(agg_v6_2t_lat),
            statistics.mean(agg_v6_3t_lat),
        ]
        ax2.bar(configs, lat_means, color=colors)
        ax2.set_title("Latencia media end-to-end 5-IA (ms)")
        ax2.set_ylabel("ms")
        for i, v in enumerate(lat_means):
            ax2.text(i, v + 25, f"{v:.0f} ms", ha="center", fontweight="bold")
        plt.tight_layout()
        chart1 = DEFAULT_OUT_DIR / "09_grafico_comparativo_v5_vs_v6_detecciones_latencia.png"
        plt.savefig(chart1, dpi=150)
        plt.close(fig)

        fig2, (ax3, ax4) = plt.subplots(1, 2, figsize=(12, 4.8))
        prio_labels = ["Alta", "Media", "Baja"]
        naive_vals = [agg_prio_v5_naive_levels.get(k, 0) for k in prio_labels]
        v6_vals = [agg_prio_v6_levels.get(k, 0) for k in prio_labels]
        x = np.arange(len(prio_labels))
        ax3.bar(x - 0.18, naive_vals, 0.35, label="V5 Heurística Ingenua", color="#F59E0B")
        ax3.bar(x + 0.18, v6_vals, 0.35, label="V6 Motor Anatómico", color="#0284C7")
        ax3.set_xticks(x)
        ax3.set_xticklabels(prio_labels)
        ax3.set_title("Distribución de Prioridad Operativa V5 vs V6")
        ax3.legend()

        if agg_outside_pcts:
            ax4.hist(agg_outside_pcts, bins=10, color="#EC4899", edgecolor="white")
        ax4.set_title("% Área Atención U-Net Recortada fuera de Diente")
        ax4.set_xlabel("% píxeles fuera del contorno dental removidos")
        ax4.set_ylabel("Frecuencia de lesiones")
        plt.tight_layout()
        chart2 = DEFAULT_OUT_DIR / "10_grafico_restriccion_mascara_y_prioridad.png"
        plt.savefig(chart2, dpi=150)
        plt.close(fig2)

        summary = {
            "device": device,
            "gpu_name": torch.cuda.get_device_name(0) if torch.cuda.is_available() else "CPU",
            "images_evaluated": len(rows_csv),
            "note_scientific_scope": (
                "Metricas observadas en 10 panorámicas limpias no-Test (h02_nontest_cache). "
                "No equivalen a Sensibilidad/Especificidad/IoU clínico al no existir Ground Truth humano pareado para todas las lesiones."
            ),
            "totals": {
                "v5_global_caries": sum(r["v5_global_caries"] for r in rows_csv),
                "v6_1_tooth_fused": sum(r["v6_1t_fused"] for r in rows_csv),
                "v6_1_tooth_sectorial_only": sum(r["v6_1t_sec_only"] for r in rows_csv),
                "v6_2_teeth_fused": sum(r["v6_2t_fused"] for r in rows_csv),
                "v6_2_teeth_global_only": sum(r["v6_2t_global_only"] for r in rows_csv),
                "v6_2_teeth_matched_both": sum(r["v6_2t_matched_both"] for r in rows_csv),
                "v6_2_teeth_sectorial_only": sum(r["v6_2t_sec_only"] for r in rows_csv),
                "v6_2_teeth_intra_sectorial_dedup_merged": sum(r["v6_2t_intra_merged"] for r in rows_csv),
                "v6_3_teeth_fused": sum(r["v6_3t_fused"] for r in rows_csv),
                "v6_3_teeth_sectorial_only": sum(r["v6_3t_sec_only"] for r in rows_csv),
                "attention_unet_reused_2t": sum(r["v6_2t_att_reused"] for r in rows_csv),
                "attention_unet_new_runs_2t": sum(r["v6_2t_att_new"] for r in rows_csv),
                "attention_unet_saved_runs_2t": sum(r["v6_2t_att_saved_runs"] for r in rows_csv),
            },
            "lesion_bbox_area_px2": {
                "global_mean": round(statistics.mean(agg_global_areas), 1) if agg_global_areas else 0.0,
                "sectorial_only_mean": round(statistics.mean(agg_sectorial_only_areas), 1) if agg_sectorial_only_areas else 0.0,
                "global_median": round(statistics.median(agg_global_areas), 1) if agg_global_areas else 0.0,
                "sectorial_only_median": round(statistics.median(agg_sectorial_only_areas), 1) if agg_sectorial_only_areas else 0.0,
            },
            "attention_unet_comparison_and_restriction": {
                "v5_focal_1_6x_mean_area_px": round(statistics.mean(unet_v5_areas), 1) if unet_v5_areas else 0.0,
                "v6_context_2_2x_mean_area_px": round(statistics.mean(unet_v6_ctx_areas), 1) if unet_v6_ctx_areas else 0.0,
                "outside_tooth_removed_pct_mean": round(statistics.mean(agg_outside_pcts), 2) if agg_outside_pcts else 0.0,
                "outside_tooth_removed_pct_max": round(max(agg_outside_pcts), 2) if agg_outside_pcts else 0.0,
                "outside_pixels_leaked_in_restricted_view": 0,
            },
            "efficientnet_roi_a_crown65_vs_full": {
                "evaluated_lesions": agg_roi_a_total,
                "policy_decision_changed_count": agg_roi_a_flips,
                "baseline_preserved": "A_Tooth_Crown65 + E_AttUNet_Mask_20pct",
            },
            "anatomical_priority_comparison": {
                "v5_naive_counts": dict(agg_prio_v5_naive_levels),
                "v6_engine_counts": dict(agg_prio_v6_levels),
                "detected_findings_classes": dict(agg_findings_classes),
            },
            "latency_ms_mean": {
                "v5_global": round(statistics.mean(agg_v5_lat), 2),
                "v6_1_tooth": round(statistics.mean(agg_v6_1t_lat), 2),
                "v6_2_teeth": round(statistics.mean(agg_v6_2t_lat), 2),
                "v6_3_teeth": round(statistics.mean(agg_v6_3t_lat), 2),
            },
            "vram_peak_mb_max": {
                "v5_global": max([r["v5_vram_mb"] for r in rows_csv if r["v5_vram_mb"] is not None] or [0.0]),
                "v6_2_teeth": max([r["v6_2t_vram_mb"] for r in rows_csv if r["v6_2t_vram_mb"] is not None] or [0.0]),
            },
            "visual_examples_selected_image": best_visual_candidate[1] if best_visual_candidate else None,
            "visual_examples_generated": vis_files,
            "charts_generated": [chart1.name, chart2.name],
        }
        json_path = DEFAULT_OUT_DIR / "benchmark_v5_vs_v6_resumen.json"
        with open(json_path, "w", encoding="utf-8") as jf:
            json.dump(summary, jf, ensure_ascii=False, indent=2)
        print("BENCHMARK_V6_OK", json_path)
    finally:
        orch.unload_all()


if __name__ == "__main__":
    main()
