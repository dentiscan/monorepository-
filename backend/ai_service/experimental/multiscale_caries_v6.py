"""
multiscale_caries_v6.py
=====================
Detección multiescala experimental V6 con YOLO11-Caries V26.1 (mismo checkpoint oficial,
pesos y umbrales intactos) mediante:
1. Rama GLOBAL: detección sobre radiografía panorámica canónica completa (baseline V5).
2. Rama SECTORIAL: recortes panorámicos sectoriales de 1, 2 o 3 piezas vecinas extraídos
   directamente del raster RGB canónico usando las detecciones de YOLO11-Tooth V12,
   con ventanas deslizantes superpuestas por arcada (sin mezclar superior/inferior ni limitar
   a piezas ya sospechosas), reproyección exacta a coordenadas originales y deduplicación.
3. Fusión GLOBAL + SECTORIAL sin duplicar una misma lesión ni fusionar lesiones distintas
   del mismo diente, registrando procedencia exacta y asociación anatómica FDI por máscara/caja.
"""

from __future__ import annotations

import time
import uuid
from typing import Any, Dict, List, Optional, Tuple

import cv2
import numpy as np
import torch

from adapters.caries_v26_adapter import IntegratedCariesV26Adapter

from .panoramic_roi_builder_v2 import box_iof, box_iou, clip_box_xyxy

MULTISCALE_STRATEGY_1_TOOTH = "SECTOR_1_TOOTH"
MULTISCALE_STRATEGY_2_TEETH = "SECTOR_2_TEETH"
MULTISCALE_STRATEGY_3_TEETH = "SECTOR_3_TEETH"
SUPPORTED_SECTORIAL_STRATEGIES = (
    MULTISCALE_STRATEGY_1_TOOTH,
    MULTISCALE_STRATEGY_2_TEETH,
    MULTISCALE_STRATEGY_3_TEETH,
)
DEFAULT_V6_SECTORIAL_STRATEGY = MULTISCALE_STRATEGY_2_TEETH

ORIGIN_GLOBAL_ONLY = "GLOBAL_ONLY"
ORIGIN_SECTORIAL_ONLY = "SECTORIAL_ONLY"
ORIGIN_GLOBAL_AND_SECTORIAL = "GLOBAL_AND_SECTORIAL"


def _tooth_arch(fdi: str) -> str:
    s = str(fdi or "").strip()
    if len(s) == 2 and s.isdigit():
        if s[0] in ("1", "2", "5", "6"):
            return "upper"
        if s[0] in ("3", "4", "7", "8"):
            return "lower"
    return "unknown"


def _box_center(box: Tuple[float, float, float, float]) -> Tuple[float, float]:
    return (box[0] + box[2]) / 2.0, (box[1] + box[3]) / 2.0


def _normalized_center_distance(
    a: Tuple[float, float, float, float],
    b: Tuple[float, float, float, float],
) -> float:
    ax, ay = _box_center(a)
    bx, by = _box_center(b)
    da = float(np.hypot(max(1.0, a[2] - a[0]), max(1.0, a[3] - a[1])))
    db = float(np.hypot(max(1.0, b[2] - b[0]), max(1.0, b[3] - b[1])))
    ref_diag = max(1.0, min(da, db))
    return float(np.hypot(ax - bx, ay - by) / ref_diag)


def build_sectorial_panoramic_windows(
    teeth_list: List[Dict[str, Any]],
    image_width: int,
    image_height: int,
    strategy: str = DEFAULT_V6_SECTORIAL_STRATEGY,
) -> List[Dict[str, Any]]:
    """
    Construye ventanas sectoriales panorámicas superpuestas directamente en coordenadas
    canónicas separando estrictamente arcada superior e inferior (Q1/Q2 vs Q3/Q4),
    recorriendo TODAS las piezas dentales detectadas por YOLO11-Tooth.
    """
    if strategy not in SUPPORTED_SECTORIAL_STRATEGIES:
        raise ValueError(f"Estrategia sectorial no soportada: {strategy!r}")

    window_size = {
        MULTISCALE_STRATEGY_1_TOOTH: 1,
        MULTISCALE_STRATEGY_2_TEETH: 2,
        MULTISCALE_STRATEGY_3_TEETH: 3,
    }[strategy]
    pad_frac = {
        MULTISCALE_STRATEGY_1_TOOTH: 0.25,
        MULTISCALE_STRATEGY_2_TEETH: 0.18,
        MULTISCALE_STRATEGY_3_TEETH: 0.15,
    }[strategy]
    min_side_px = 96

    by_arch: Dict[str, List[Dict[str, Any]]] = {"upper": [], "lower": []}
    for t in teeth_list:
        box = t.get("box")
        fdi = str(t.get("fdi") or "").strip()
        if not isinstance(box, (list, tuple)) or len(box) < 4:
            continue
        arch = _tooth_arch(fdi)
        if arch not in by_arch:
            continue
        by_arch[arch].append({
            "fdi": fdi,
            "box": (float(box[0]), float(box[1]), float(box[2]), float(box[3])),
            "confidence": float(t.get("confidence", 1.0)),
            "x_center": (float(box[0]) + float(box[2])) / 2.0,
        })

    windows: List[Dict[str, Any]] = []
    for arch_name in ("upper", "lower"):
        arch_teeth = sorted(by_arch[arch_name], key=lambda item: item["x_center"])
        if not arch_teeth:
            continue
        n = len(arch_teeth)
        if window_size == 1:
            groups = [[t] for t in arch_teeth]
        elif n <= window_size:
            groups = [arch_teeth]
        else:
            groups = [arch_teeth[i : i + window_size] for i in range(0, n - window_size + 1)]

        for g_idx, grp in enumerate(groups, 1):
            x1 = min(item["box"][0] for item in grp)
            y1 = min(item["box"][1] for item in grp)
            x2 = max(item["box"][2] for item in grp)
            y2 = max(item["box"][3] for item in grp)
            bw = max(1.0, x2 - x1)
            bh = max(1.0, y2 - y1)
            pad_x = bw * pad_frac
            pad_y = bh * pad_frac
            rx1, ry1, rx2, ry2 = x1 - pad_x, y1 - pad_y, x2 + pad_x, y2 + pad_y
            if (rx2 - rx1) < min_side_px:
                need = (min_side_px - (rx2 - rx1)) / 2.0
                rx1 -= need
                rx2 += need
            if (ry2 - ry1) < min_side_px:
                need = (min_side_px - (ry2 - ry1)) / 2.0
                ry1 -= need
                ry2 += need
            clipped = clip_box_xyxy((rx1, ry1, rx2, ry2), image_width, image_height)
            if clipped is None:
                continue
            fdis = [item["fdi"] for item in grp]
            windows.append({
                "window_id": f"{strategy}_{arch_name}_{g_idx:02d}_{'_'.join(fdis)}",
                "strategy": strategy,
                "window_teeth_count": window_size,
                "actual_teeth_in_window": len(grp),
                "arch": arch_name,
                "fdis": fdis,
                "bbox_xyxy": list(clipped),
                "crop_origin_type": "PANORAMIC_SECTORIAL_CROP",
                "is_real_periapical": False,
                "canonical_source": True,
            })
    return windows


def _pair_is_same_lesion(
    det_a: Dict[str, Any],
    det_b: Dict[str, Any],
    *,
    iou_thresh: float = 0.35,
    iof_thresh: float = 0.60,
    max_norm_dist: float = 0.45,
) -> Tuple[bool, Dict[str, float]]:
    """
    Determina si dos detecciones corresponden geométricamente a una misma lesión física.
    Evita fusionar automáticamente dos caries distintas ubicadas en el mismo diente
    (ej. mesial vs distal) cuando sus cajas y centros están separados.
    """
    ba = tuple(float(v) for v in det_a["box"])
    bb = tuple(float(v) for v in det_b["box"])
    fdi_a = det_a.get("associated_fdi")
    fdi_b = det_b.get("associated_fdi")
    stat_a = str(det_a.get("association_status") or "")
    stat_b = str(det_b.get("association_status") or "")
    confirmed_a = stat_a in ("CONFIRMED", "CONFIRMED_SINGLE", "DOMINANT_WITH_NEIGHBORS")
    confirmed_b = stat_b in ("CONFIRMED", "CONFIRMED_SINGLE", "DOMINANT_WITH_NEIGHBORS")

    if confirmed_a and confirmed_b and fdi_a and fdi_b and str(fdi_a) != str(fdi_b):
        return False, {"iou": 0.0, "iof_small": 0.0, "norm_center_dist": 999.0}

    iou = float(box_iou(ba, bb))
    area_a = max(1.0, (ba[2] - ba[0]) * (ba[3] - ba[1]))
    area_b = max(1.0, (bb[2] - bb[0]) * (bb[3] - bb[1]))
    iof_small = float(box_iof(ba, bb) if area_a <= area_b else box_iof(bb, ba))
    norm_dist = _normalized_center_distance(ba, bb)
    same = (iou >= iou_thresh) or (iof_small >= iof_thresh and norm_dist <= max_norm_dist)
    return same, {
        "iou": round(iou, 4),
        "iof_small": round(iof_small, 4),
        "norm_center_dist": round(norm_dist, 4),
    }


def _polygon_iol_and_center_in_poly(
    caries_box: Tuple[float, float, float, float],
    tooth_poly_px: List[List[float]],
    tooth_bbox: Tuple[float, float, float, float],
) -> Tuple[float, bool]:
    """Calcula solapamiento sobre el polígono dental real cuando existe contorno válido."""
    cx, cy = _box_center(caries_box)
    if not tooth_poly_px or len(tooth_poly_px) < 3:
        x1, y1, x2, y2 = tooth_bbox
        inter_x = max(0.0, min(caries_box[2], x2) - max(caries_box[0], x1))
        inter_y = max(0.0, min(caries_box[3], y2) - max(caries_box[1], y1))
        area_c = max(1e-6, (caries_box[2] - caries_box[0]) * (caries_box[3] - caries_box[1]))
        return float((inter_x * inter_y) / area_c), bool(x1 <= cx <= x2 and y1 <= cy <= y2)

    pts = np.array([[float(p[0]), float(p[1])] for p in tooth_poly_px], dtype=np.float32)
    center_inside = bool(cv2.pointPolygonTest(pts, (float(cx), float(cy)), False) >= 0)

    ux1 = int(np.floor(min(caries_box[0], float(np.min(pts[:, 0])))))
    uy1 = int(np.floor(min(caries_box[1], float(np.min(pts[:, 1])))))
    ux2 = int(np.ceil(max(caries_box[2], float(np.max(pts[:, 0])))))
    uy2 = int(np.ceil(max(caries_box[3], float(np.max(pts[:, 1])))))
    lw = max(1, ux2 - ux1)
    lh = max(1, uy2 - uy1)

    m_tooth = np.zeros((lh, lw), dtype=np.uint8)
    shifted = np.round(pts - np.array([[ux1, uy1]], dtype=np.float32)).astype(np.int32)
    cv2.fillPoly(m_tooth, [shifted], 1)

    m_caries = np.zeros((lh, lw), dtype=np.uint8)
    cx1 = max(0, int(np.floor(caries_box[0])) - ux1)
    cy1 = max(0, int(np.floor(caries_box[1])) - uy1)
    cx2 = min(lw, int(np.ceil(caries_box[2])) - ux1)
    cy2 = min(lh, int(np.ceil(caries_box[3])) - uy1)
    if cx2 > cx1 and cy2 > cy1:
        m_caries[cy1:cy2, cx1:cx2] = 1
    c_area = int(np.sum(m_caries > 0))
    if c_area <= 0:
        return 0.0, center_inside
    inter_area = int(np.sum(np.bitwise_and(m_tooth > 0, m_caries > 0)))
    return float(inter_area / float(c_area)), center_inside


def associate_lesions_with_tooth_polygons(
    lesions: List[Dict[str, Any]],
    teeth_list: List[Dict[str, Any]],
    *,
    min_iol_threshold: float = 0.15,
    ambiguity_delta: float = 0.12,
    min_tooth_conf: float = 0.25,
) -> Dict[str, Dict[str, Any]]:
    """
    Asocia lesiones a piezas FDI usando polígonos reales de YOLO11-Tooth cuando
    existen (con respaldo al bounding box cuando no hay polígono), manteniendo estados
    CONFIRMED, AMBIGUOUS_INTERPROXIMAL, LOW_CONFIDENCE_TOOTH y ORPHAN_UNASSOCIATED
    sin inventar ni forzar FDI.
    """
    out: Dict[str, Dict[str, Any]] = {}
    for idx, lesion in enumerate(lesions):
        cid = str(lesion.get("id") or lesion.get("caries_id") or f"caries_{idx}")
        cbox = tuple(float(v) for v in lesion["box"])
        cx, cy = _box_center(cbox)
        if not teeth_list:
            out[cid] = {
                "caries_id": cid,
                "associated_fdi": None,
                "candidate_fdis": [],
                "association_status": "UNASSIGNED_TOOTH_UNAVAILABLE",
                "association_score": 0.0,
                "iol": 0.0,
                "tooth_polygon_used_for_assoc": False,
            }
            continue

        candidates: List[Dict[str, Any]] = []
        any_poly_used = False
        for t in teeth_list:
            tbox = tuple(float(v) for v in t["box"])
            fdi = str(t["fdi"])
            tconf = float(t.get("confidence", 1.0))
            poly_px = t.get("polygon_pixel") or t.get("polygon_contour_px") or []
            if len(poly_px) >= 3:
                any_poly_used = True
            iol, center_inside = _polygon_iol_and_center_in_poly(cbox, poly_px, tbox)
            tcx, tcy = _box_center(tbox)
            tdiag = float(np.hypot(max(1.0, tbox[2] - tbox[0]), max(1.0, tbox[3] - tbox[1])))
            dist_norm = float(np.hypot(cx - tcx, cy - tcy) / tdiag)
            prox_score = max(0.0, 1.0 - dist_norm)
            score = (iol * 0.60) + (0.25 if center_inside else 0.0) + (prox_score * 0.10) + (tconf * 0.05)
            if iol >= min_iol_threshold or center_inside:
                candidates.append({
                    "fdi": fdi,
                    "tconf": tconf,
                    "iol": iol,
                    "center_inside": center_inside,
                    "score": score,
                })

        candidates.sort(key=lambda c: c["score"], reverse=True)
        if not candidates:
            out[cid] = {
                "caries_id": cid,
                "associated_fdi": None,
                "candidate_fdis": [],
                "association_status": "ORPHAN_UNASSOCIATED",
                "association_score": 0.0,
                "iol": 0.0,
                "tooth_polygon_used_for_assoc": any_poly_used,
            }
        elif len(candidates) == 1:
            b = candidates[0]
            st = "CONFIRMED" if b["tconf"] >= min_tooth_conf else "LOW_CONFIDENCE_TOOTH"
            out[cid] = {
                "caries_id": cid,
                "associated_fdi": b["fdi"],
                "candidate_fdis": [b["fdi"]],
                "association_status": st,
                "association_score": round(b["score"], 4),
                "iol": round(b["iol"], 4),
                "tooth_polygon_used_for_assoc": any_poly_used,
            }
        else:
            b, s = candidates[0], candidates[1]
            if (b["score"] - s["score"]) < ambiguity_delta and s["iol"] >= min_iol_threshold:
                out[cid] = {
                    "caries_id": cid,
                    "associated_fdi": None,
                    "candidate_fdis": [b["fdi"], s["fdi"]],
                    "association_status": "AMBIGUOUS_INTERPROXIMAL",
                    "association_score": round(b["score"], 4),
                    "iol": round(b["iol"], 4),
                    "tooth_polygon_used_for_assoc": any_poly_used,
                }
            else:
                st = "CONFIRMED" if b["tconf"] >= min_tooth_conf else "LOW_CONFIDENCE_TOOTH"
                out[cid] = {
                    "caries_id": cid,
                    "associated_fdi": b["fdi"],
                    "candidate_fdis": [b["fdi"]],
                    "association_status": st,
                    "association_score": round(b["score"], 4),
                    "iol": round(b["iol"], 4),
                    "tooth_polygon_used_for_assoc": any_poly_used,
                }
    return out


def run_sectorial_caries_inference(
    rgb_canvas: np.ndarray,
    caries_adapter: IntegratedCariesV26Adapter,
    teeth_list: List[Dict[str, Any]],
    *,
    strategy: str = DEFAULT_V6_SECTORIAL_STRATEGY,
    operating_point: str = "canonical",
    request_id_prefix: Optional[str] = None,
) -> Dict[str, Any]:
    """
    Ejecuta YOLO11-Caries oficial sobre todos los recortes sectoriales generados a partir
    de YOLO11-Tooth (sin filtrar por caries globales previas) y reproyecta cada detección al
    espacio canónico original.
    """
    orig_h, orig_w = rgb_canvas.shape[:2]
    windows = build_sectorial_panoramic_windows(teeth_list, orig_w, orig_h, strategy=strategy)
    req_prefix = request_id_prefix or f"sec_{uuid.uuid4().hex[:8]}"

    t0 = time.perf_counter()
    raw_detections: List[Dict[str, Any]] = []
    for idx, win in enumerate(windows, 1):
        wx1, wy1, wx2, wy2 = [int(v) for v in win["bbox_xyxy"]]
        crop_rgb = np.ascontiguousarray(rgb_canvas[wy1:wy2, wx1:wx2], dtype=np.uint8)
        cw, ch = crop_rgb.shape[1], crop_rgb.shape[0]
        if min(cw, ch) < 32:
            continue
        resp = caries_adapter.predict_raster(
            crop_rgb,
            operating_point=operating_point,
            request_id=f"{req_prefix}_{idx:02d}",
        )
        for d_idx, det in enumerate(resp.get("detections", []), 1):
            lx1, ly1, lx2, ly2 = [float(v) for v in det["bbox_xyxy_pixels"]]
            gx1 = max(0.0, min(float(orig_w), float(wx1) + lx1))
            gy1 = max(0.0, min(float(orig_h), float(wy1) + ly1))
            gx2 = max(0.0, min(float(orig_w), float(wx1) + lx2))
            gy2 = max(0.0, min(float(orig_h), float(wy1) + ly2))
            if gx2 <= gx1 or gy2 <= gy1:
                continue
            raw_detections.append({
                "id": f"sec_{win['window_id']}_{d_idx:02d}",
                "box": (round(gx1, 2), round(gy1, 2), round(gx2, 2), round(gy2, 2)),
                "local_bbox_xyxy": [round(lx1, 2), round(ly1, 2), round(lx2, 2), round(ly2, 2)],
                "conf": float(det["confidence"]),
                "class_label": det.get("class_label", "suspected_caries"),
                "strategy": strategy,
                "window_id": win["window_id"],
                "window_bbox_xyxy": list(win["bbox_xyxy"]),
                "window_fdis": list(win["fdis"]),
                "arch": win["arch"],
                "crop_origin_type": "PANORAMIC_SECTORIAL_CROP",
                "is_real_periapical": False,
                "area_px2": round((gx2 - gx1) * (gy2 - gy1), 2),
            })

    # Pre-asociación por polígono dental para proteger lesiones distintas en dientes vecinos o en un mismo diente
    assoc_raw = associate_lesions_with_tooth_polygons(raw_detections, teeth_list)
    for det in raw_detections:
        a = assoc_raw.get(det["id"], {})
        det["associated_fdi"] = a.get("associated_fdi")
        det["candidate_fdis"] = a.get("candidate_fdis", [])
        det["association_status"] = a.get("association_status", "ORPHAN_UNASSOCIATED")

    # Deduplicación intra-sectorial entre ventanas superpuestas
    sorted_raw = sorted(raw_detections, key=lambda d: d["conf"], reverse=True)
    deduped: List[Dict[str, Any]] = []
    intra_duplicates_merged = 0
    for cand in sorted_raw:
        matched_cluster: Optional[Dict[str, Any]] = None
        for existing in deduped:
            same, _ = _pair_is_same_lesion(
                cand, existing, iou_thresh=0.40, iof_thresh=0.70, max_norm_dist=0.35
            )
            if same:
                matched_cluster = existing
                break
        if matched_cluster is None:
            entry = dict(cand)
            entry["sectorial_member_ids"] = [cand["id"]]
            entry["sectorial_windows"] = [cand["window_id"]]
            deduped.append(entry)
        else:
            intra_duplicates_merged += 1
            matched_cluster["sectorial_member_ids"].append(cand["id"])
            if cand["window_id"] not in matched_cluster["sectorial_windows"]:
                matched_cluster["sectorial_windows"].append(cand["window_id"])

    elapsed_ms = round((time.perf_counter() - t0) * 1000.0, 2)
    return {
        "strategy": strategy,
        "operating_point": operating_point,
        "windows_count": len(windows),
        "windows": windows,
        "raw_sectorial_detections_count": len(raw_detections),
        "raw_sectorial_detections": raw_detections,
        "deduped_sectorial_detections_count": len(deduped),
        "deduped_sectorial_detections": deduped,
        "intra_sectorial_duplicates_merged": intra_duplicates_merged,
        "duration_ms": elapsed_ms,
    }


def fuse_global_and_sectorial_detections(
    global_detections: List[Dict[str, Any]],
    sectorial_detections: List[Dict[str, Any]],
    teeth_list: List[Dict[str, Any]],
    *,
    orig_w: int,
    orig_h: int,
    iou_thresh: float = 0.35,
    iof_thresh: float = 0.60,
    max_norm_dist: float = 0.45,
) -> Dict[str, Any]:
    """
    Fusiona las detecciones globales (baseline V5) con las sectoriales reproyectadas
    sin descartar hallazgos válidos presentes solo en una rama y conservando trazabilidad completa.
    """
    global_items = [dict(g) for g in global_detections]
    assoc_global = associate_lesions_with_tooth_polygons(global_items, teeth_list)
    for g in global_items:
        a = assoc_global.get(str(g["id"]), {})
        g["associated_fdi"] = a.get("associated_fdi")
        g["candidate_fdis"] = a.get("candidate_fdis", [])
        g["association_status"] = a.get("association_status", "ORPHAN_UNASSOCIATED")

    sec_items = [dict(s) for s in sectorial_detections]
    assoc_sec = associate_lesions_with_tooth_polygons(sec_items, teeth_list)
    for s in sec_items:
        a = assoc_sec.get(str(s["id"]), {})
        s["associated_fdi"] = a.get("associated_fdi")
        s["candidate_fdis"] = a.get("candidate_fdis", [])
        s["association_status"] = a.get("association_status", "ORPHAN_UNASSOCIATED")

    used_sec_indices = set()
    fused_records: List[Dict[str, Any]] = []
    match_links: List[Dict[str, Any]] = []

    for g in global_items:
        best_s_idx: Optional[int] = None
        best_score = -1.0
        best_metrics: Dict[str, float] = {}
        for s_idx, s in enumerate(sec_items):
            if s_idx in used_sec_indices:
                continue
            same, metrics = _pair_is_same_lesion(
                g, s, iou_thresh=iou_thresh, iof_thresh=iof_thresh, max_norm_dist=max_norm_dist
            )
            if same:
                score = metrics["iou"] + metrics["iof_small"] * 0.5 - metrics["norm_center_dist"] * 0.1
                if score > best_score:
                    best_score = score
                    best_s_idx = s_idx
                    best_metrics = metrics

        if best_s_idx is not None:
            used_sec_indices.add(best_s_idx)
            s = sec_items[best_s_idx]
            # Conservar geometría del miembro de mayor confianza sin deformar cajas ni inventar cajas
            if float(s["conf"]) > float(g["conf"]):
                rep_box = tuple(float(v) for v in s["box"])
            else:
                rep_box = tuple(float(v) for v in g["box"])
            rep_conf = max(float(g["conf"]), float(s["conf"]))
            fused_id = str(g["id"])
            match_links.append({
                "fused_id": fused_id,
                "global_id": g["id"],
                "sectorial_id": s["id"],
                **best_metrics,
            })
            fused_records.append({
                "id": fused_id,
                "box": rep_box,
                "conf": rep_conf,
                "class_label": g.get("class_label", "suspected_caries"),
                "detection_origin": ORIGIN_GLOBAL_AND_SECTORIAL,
                "global_detection_ids": [g["id"]],
                "sectorial_detection_ids": s.get("sectorial_member_ids", [s["id"]]),
                "member_detections": [
                    {
                        "branch": "GLOBAL",
                        "id": g["id"],
                        "confidence": round(float(g["conf"]), 4),
                        "box": [round(float(v), 2) for v in g["box"]],
                        "crop_origin_type": "PANORAMIC_FULL",
                    },
                    {
                        "branch": "SECTORIAL",
                        "id": s["id"],
                        "confidence": round(float(s["conf"]), 4),
                        "box": [round(float(v), 2) for v in s["box"]],
                        "strategy": s.get("strategy"),
                        "window_id": s.get("window_id"),
                        "crop_origin_type": "PANORAMIC_SECTORIAL_CROP",
                    },
                ],
                "branch_match_metrics": best_metrics,
            })
        else:
            fused_records.append({
                "id": str(g["id"]),
                "box": tuple(float(v) for v in g["box"]),
                "conf": float(g["conf"]),
                "class_label": g.get("class_label", "suspected_caries"),
                "detection_origin": ORIGIN_GLOBAL_ONLY,
                "global_detection_ids": [g["id"]],
                "sectorial_detection_ids": [],
                "member_detections": [
                    {
                        "branch": "GLOBAL",
                        "id": g["id"],
                        "confidence": round(float(g["conf"]), 4),
                        "box": [round(float(v), 2) for v in g["box"]],
                        "crop_origin_type": "PANORAMIC_FULL",
                    }
                ],
                "branch_match_metrics": None,
            })

    for s_idx, s in enumerate(sec_items):
        if s_idx in used_sec_indices:
            continue
        fused_id = f"det_caries_sec_{s_idx + 1:03d}"
        fused_records.append({
            "id": fused_id,
            "box": tuple(float(v) for v in s["box"]),
            "conf": float(s["conf"]),
            "class_label": s.get("class_label", "suspected_caries"),
            "detection_origin": ORIGIN_SECTORIAL_ONLY,
            "global_detection_ids": [],
            "sectorial_detection_ids": s.get("sectorial_member_ids", [s["id"]]),
            "member_detections": [
                {
                    "branch": "SECTORIAL",
                    "id": s["id"],
                    "confidence": round(float(s["conf"]), 4),
                    "box": [round(float(v), 2) for v in s["box"]],
                    "strategy": s.get("strategy"),
                    "window_id": s.get("window_id"),
                    "crop_origin_type": "PANORAMIC_SECTORIAL_CROP",
                }
            ],
            "branch_match_metrics": None,
        })

    # Re-asociar entidades fusionadas usando polígonos reales de Tooth
    fused_assoc = associate_lesions_with_tooth_polygons(fused_records, teeth_list)
    origin_counts = {
        ORIGIN_GLOBAL_ONLY: 0,
        ORIGIN_SECTORIAL_ONLY: 0,
        ORIGIN_GLOBAL_AND_SECTORIAL: 0,
    }
    for rec in fused_records:
        origin_counts[rec["detection_origin"]] += 1
        a = fused_assoc.get(rec["id"], {})
        rec["associated_fdi"] = a.get("associated_fdi")
        rec["candidate_fdis"] = a.get("candidate_fdis", [])
        rec["association_score"] = a.get("association_score", 0.0)
        rec["association_status"] = a.get("association_status", "ORPHAN_UNASSOCIATED")
        rec["iol"] = a.get("iol", 0.0)
        rec["tooth_polygon_used_for_assoc"] = a.get("tooth_polygon_used_for_assoc", False)
        bx = rec["box"]
        rec["area_px2"] = round((bx[2] - bx[0]) * (bx[3] - bx[1]), 2)
        rec["box_normalized"] = {
            "x1_norm": round(max(0.0, min(1.0, bx[0] / max(1, orig_w))), 6),
            "y1_norm": round(max(0.0, min(1.0, bx[1] / max(1, orig_h))), 6),
            "x2_norm": round(max(0.0, min(1.0, bx[2] / max(1, orig_w))), 6),
            "y2_norm": round(max(0.0, min(1.0, bx[3] / max(1, orig_h))), 6),
        }

    return {
        "fused_detections": fused_records,
        "origin_counts": origin_counts,
        "global_count": len(global_items),
        "sectorial_deduped_count": len(sec_items),
        "fused_count": len(fused_records),
        "additional_sectorial_only_count": origin_counts[ORIGIN_SECTORIAL_ONLY],
        "matched_both_branches_count": origin_counts[ORIGIN_GLOBAL_AND_SECTORIAL],
        "global_only_count": origin_counts[ORIGIN_GLOBAL_ONLY],
        "match_links": match_links,
    }
