"""
panoramic_roi_builder_v2.py
===========================
Constructor experimental de recortes ROI A (pieza dental con contexto) y ROI B
(lesión focalizada / máscara Attention U-Net) directamente sobre píxeles RGB canónicos.

Reutiliza las reglas geométricas validadas en V3.1 (panoramic_roi_builder.py) e
incorpora la trazabilidad complementaria de polígonos dentales de YOLO11-Tooth y
hallazgos superpuestos de YOLO11-Findings, sin dibujar overlays ni texto sobre el
raster de entrada entregado a EfficientNet-B0.
"""

from __future__ import annotations

import hashlib
import math
from typing import Any, Dict, List, Optional, Tuple

import numpy as np

EXPERIMENTAL_BUILDER_VERSION = "panoramic_roi_builder_v2_experimental_isolated"
A3_2_MIN_SIDE_PX = 32
HARD_MIN_SIDE_PX = 16


def clip_box_xyxy(
    box: Tuple[float, float, float, float],
    width: int,
    height: int,
) -> Optional[Tuple[int, int, int, int]]:
    """Recorta coordenadas xyxy a los límites enteros de la radiografía."""
    x1 = max(0, int(math.floor(float(box[0]))))
    y1 = max(0, int(math.floor(float(box[1]))))
    x2 = min(width, int(math.ceil(float(box[2]))))
    y2 = min(height, int(math.ceil(float(box[3]))))
    if x2 <= x1 or y2 <= y1:
        return None
    return x1, y1, x2, y2


def expand_box_xyxy(
    box: Tuple[float, float, float, float],
    pad_frac: float,
    width: int,
    height: int,
) -> Optional[Tuple[int, int, int, int]]:
    """Expande un bounding box proporcionalmente por lado sin deformar proporción original."""
    x1, y1, x2, y2 = [float(v) for v in box]
    bw, bh = max(1.0, x2 - x1), max(1.0, y2 - y1)
    dx, dy = bw * pad_frac, bh * pad_frac
    return clip_box_xyxy((x1 - dx, y1 - dy, x2 + dx, y2 + dy), width, height)


def union_box_xyxy(
    b1: Tuple[float, float, float, float],
    b2: Tuple[float, float, float, float],
    width: int,
    height: int,
) -> Optional[Tuple[int, int, int, int]]:
    """Calcula la caja envolvente unión de dos bounding boxes."""
    return clip_box_xyxy(
        (min(b1[0], b2[0]), min(b1[1], b2[1]), max(b1[2], b2[2]), max(b1[3], b2[3])),
        width,
        height,
    )


def box_iou(b1: Tuple[float, float, float, float] | List[float], b2: Tuple[float, float, float, float] | List[float]) -> float:
    """Intersection-over-Union entre dos cajas xyxy."""
    ix1, iy1 = max(float(b1[0]), float(b2[0])), max(float(b1[1]), float(b2[1]))
    ix2, iy2 = min(float(b1[2]), float(b2[2])), min(float(b1[3]), float(b2[3]))
    inter = max(0.0, ix2 - ix1) * max(0.0, iy2 - iy1)
    if inter <= 0.0:
        return 0.0
    a1 = max(0.0, (float(b1[2]) - float(b1[0])) * (float(b1[3]) - float(b1[1])))
    a2 = max(0.0, (float(b2[2]) - float(b2[0])) * (float(b2[3]) - float(b2[1])))
    denom = a1 + a2 - inter
    return inter / denom if denom > 1e-6 else 0.0


def box_iof(inner: Tuple[float, float, float, float] | List[float], outer: Tuple[float, float, float, float] | List[float]) -> float:
    """Intersection-over-Inner-Area entre dos cajas xyxy."""
    ix1, iy1 = max(float(inner[0]), float(outer[0])), max(float(inner[1]), float(outer[1]))
    ix2, iy2 = min(float(inner[2]), float(outer[2])), min(float(inner[3]), float(outer[3]))
    inter = max(0.0, ix2 - ix1) * max(0.0, iy2 - iy1)
    area_in = max(1e-6, (float(inner[2]) - float(inner[0])) * (float(inner[3]) - float(inner[1])))
    return inter / area_in


def decode_row_major_rle_exact(mask_rle: Dict[str, Any], expected_hw: Tuple[int, int]) -> np.ndarray:
    """Decodifica mask_rle row-major exigiendo coincidencia exacta size_hw == expected_hw."""
    h, w = int(mask_rle["size_hw"][0]), int(mask_rle["size_hw"][1])
    if (h, w) != expected_hw:
        raise ValueError(f"Mismatch RLE size_hw={(h, w)} vs roi_hw={expected_hw} (fail-closed sin reescalado)")
    counts = mask_rle["counts"]
    flat = np.zeros(h * w, dtype=np.uint8)
    idx = 0
    val = 0
    for c in counts:
        c_int = int(c)
        if val == 1 and c_int > 0:
            flat[idx:idx + c_int] = 1
        idx += c_int
        val = 1 - val
    if idx != h * w:
        raise ValueError(f"Longitud RLE decodificada ({idx}) != esperada ({h * w})")
    return flat.reshape((h, w))


def crown65_box(
    tooth_box: Optional[Tuple[float, float, float, float] | List[float]],
    fdi: Optional[str],
    assoc_status: str,
    width: int,
    height: int,
) -> Tuple[Optional[Tuple[int, int, int, int]], str]:
    """
    Calcula ROI coronal (65%) sin sesgo mandibular: solo recorta 65% si FDI y asociación están confirmados;
    ante FDI nulo o asociación ambigua conserva la pieza completa (FALLBACK_FULL_TOOTH_AMBIGUOUS_FDI).
    """
    if tooth_box is None:
        return None, "SKIPPED_NO_TOOTH"
    tx1, ty1, tx2, ty2 = [float(v) for v in tooth_box]
    th = max(1.0, ty2 - ty1)
    fdi_s = str(fdi or "").strip()
    confirmed = assoc_status in ("CONFIRMED", "CONFIRMED_SINGLE")
    if confirmed and len(fdi_s) == 2 and fdi_s.isdigit():
        if fdi_s[0] in ("1", "2"):
            return clip_box_xyxy((tx1, ty1 + 0.35 * th, tx2, ty2), width, height), "CROWN65_MAXILLARY"
        if fdi_s[0] in ("3", "4"):
            return clip_box_xyxy((tx1, ty1, tx2, ty1 + 0.65 * th), width, height), "CROWN65_MANDIBULAR"
    return clip_box_xyxy((tx1, ty1, tx2, ty2), width, height), "FALLBACK_FULL_TOOTH_AMBIGUOUS_FDI"


def extract_raw_crop_record(
    rgb_canvas: np.ndarray,
    bbox: Optional[Tuple[int, int, int, int]],
    strategy_name: str,
    scientific_ok: bool,
    generation_mode: str,
) -> Optional[Dict[str, Any]]:
    """
    Extrae un recorte exclusivamente desde rgb_canvas crudo sin overlays ni anotaciones gráficas
    y registra dimensiones, proporción, compatibilidad A3.2 (>=32 px) y hash SHA-256 determinístico.
    """
    if bbox is None:
        return None
    x1, y1, x2, y2 = bbox
    crop = np.ascontiguousarray(rgb_canvas[y1:y2, x1:x2], dtype=np.uint8)
    cw, ch = int(crop.shape[1]), int(crop.shape[0])
    if cw <= 0 or ch <= 0:
        return None
    min_dim = min(cw, ch)
    max_dim = max(cw, ch)
    ar = round(max_dim / max(1, min_dim), 3)
    roi_sha = hashlib.sha256(crop.tobytes() + f"|{cw}x{ch}".encode("ascii")).hexdigest()
    panoramic_rejected = (max_dim >= 1600 and ar > 1.8)
    a3_2_ok = (min_dim >= A3_2_MIN_SIDE_PX) and (not panoramic_rejected)
    return {
        "strategy": strategy_name,
        "bbox_xyxy": [x1, y1, x2, y2],
        "crop_w": cw,
        "crop_h": ch,
        "dimensions_wh": [cw, ch],
        "min_dim": min_dim,
        "aspect_ratio": ar,
        "area_px2": cw * ch,
        "roi_sha256": roi_sha,
        "crop_rgb_uint8": crop,
        "generation_mode": generation_mode,
        "lt_16px": min_dim < HARD_MIN_SIDE_PX,
        "lt_32px": min_dim < A3_2_MIN_SIDE_PX,
        "panoramic_rejected": panoramic_rejected,
        "a3_2_contract_compliant": a3_2_ok,
        "scientifically_compatible": bool(scientific_ok and min_dim >= HARD_MIN_SIDE_PX and not panoramic_rejected),
        "clinically_evaluable": bool(scientific_ok and a3_2_ok),
    }


def _resolve_tooth_polygon_bbox(tooth: Dict[str, Any], width: int, height: int) -> Optional[Tuple[int, int, int, int]]:
    poly = tooth.get("polygon_pixel") or tooth.get("polygon_contour_px") or []
    pts = [(float(pt[0]), float(pt[1])) for pt in poly if isinstance(pt, (list, tuple)) and len(pt) >= 2]
    if len(pts) < 3:
        return None
    xs = [p[0] for p in pts]
    ys = [p[1] for p in pts]
    return clip_box_xyxy((min(xs), min(ys), max(xs), max(ys)), width, height)


def build_dual_rois_for_caries_detection(
    rgb_canvas: np.ndarray,
    caries_box: Tuple[float, float, float, float] | List[float],
    associated_tooth: Optional[Dict[str, Any]],
    assoc_status: str,
    other_findings: List[Dict[str, Any]],
    att_segmentation: Optional[Dict[str, Any]],
    allow_focal_fallback_to_b20: bool = True,
) -> Dict[str, Any]:
    """
    Genera variantes ROI A (diente/corona), ROI B (focal/Attention U-Net) y C_Combined
    desde píxeles RGB canónicos usando las salidas reales de Tooth, Caries, Findings y Attention U-Net.
    """
    h, w = rgb_canvas.shape[:2]
    cbox = tuple(float(v) for v in caries_box)
    fdi = str(associated_tooth["fdi"]) if associated_tooth and associated_tooth.get("fdi") else None
    tbox: Optional[Tuple[float, float, float, float]] = None
    poly_bbox: Optional[Tuple[int, int, int, int]] = None
    if associated_tooth and associated_tooth.get("box") is not None:
        tbox = tuple(float(v) for v in associated_tooth["box"])
        poly_bbox = _resolve_tooth_polygon_bbox(associated_tooth, w, h)

    # Utilizar la envolvente combinada box+poligono solo si poligono valido no reduce cobertura dental
    anchor_tbox = tbox
    if tbox is not None and poly_bbox is not None:
        anchor_tbox = (
            min(tbox[0], float(poly_bbox[0])),
            min(tbox[1], float(poly_bbox[1])),
            max(tbox[2], float(poly_bbox[2])),
            max(tbox[3], float(poly_bbox[3])),
        )

    confirmed = assoc_status in ("CONFIRMED", "CONFIRMED_SINGLE", "DOMINANT_WITH_NEIGHBORS")

    # ROI A variantes
    a_full_box = clip_box_xyxy(anchor_tbox, w, h) if anchor_tbox is not None else None
    a_m08_box = expand_box_xyxy(anchor_tbox, 0.08, w, h) if anchor_tbox is not None else None
    a_m15_box = expand_box_xyxy(anchor_tbox, 0.15, w, h) if anchor_tbox is not None else None
    a_crown_box, a_crown_mode = crown65_box(
        anchor_tbox,
        fdi,
        "CONFIRMED" if confirmed else assoc_status,
        w,
        h,
    )

    # ROI B variantes (YOLO11-Caries + refinamiento Attention U-Net RLE sin reescalado)
    b0_box = clip_box_xyxy(cbox, w, h)
    b20_box = expand_box_xyxy(cbox, 0.20, w, h)
    b40_box = expand_box_xyxy(cbox, 0.40, w, h)

    e0_box = None
    e20_box = None
    mask_verified = False
    mask_error = ""
    mask_area_px = 0
    if att_segmentation and isinstance(att_segmentation.get("mask_rle"), dict):
        roi_bbox = att_segmentation.get("roi_bbox_xyxy")
        if roi_bbox and len(roi_bbox) == 4:
            rx1, ry1, rx2, ry2 = [int(v) for v in roi_bbox]
            try:
                m_roi = decode_row_major_rle_exact(att_segmentation["mask_rle"], (ry2 - ry1, rx2 - rx1))
                ys, xs = np.where(m_roi > 0)
                mask_verified = True
                mask_area_px = int(len(xs))
                if mask_area_px > 0:
                    gx1 = rx1 + int(xs.min())
                    gy1 = ry1 + int(ys.min())
                    gx2 = rx1 + int(xs.max()) + 1
                    gy2 = ry1 + int(ys.max()) + 1
                    if gx1 < 0 or gy1 < 0 or gx2 > w or gy2 > h:
                        raise ValueError(f"Mascara reproyectada [{gx1},{gy1},{gx2},{gy2}] fuera de limites")
                    e0_box = clip_box_xyxy((gx1, gy1, gx2, gy2), w, h)
                    e20_box = expand_box_xyxy((gx1, gy1, gx2, gy2), 0.20, w, h)
                else:
                    mask_error = "EMPTY_UNET_MASK"
            except Exception as exc:
                mask_verified = False
                mask_error = str(exc)
        else:
            mask_error = "MISSING_UNET_ROI_BBOX"
    else:
        mask_error = f"UNET_UNAVAILABLE ({(att_segmentation or {}).get('unet_status', 'NONE')})"

    # C_Combined (union dental + caries o fallback B40)
    if anchor_tbox is not None:
        c_box = union_box_xyxy(anchor_tbox, cbox, w, h)
        c_mode = "TOOTH_PLUS_CARIES_CONFIRMED" if confirmed else "TOOTH_PLUS_CARIES_UNCONFIRMED_FDI"
    else:
        c_box = b40_box
        c_mode = "FALLBACK_B_FOCAL_40PCT"

    # Informacion complementaria de YOLO11-Findings superpuesta (no destruye pixeles)
    overlap_findings: List[Dict[str, Any]] = []
    for fo in other_findings:
        fbox = fo.get("box") or []
        if len(fbox) != 4:
            continue
        iou_val = box_iou(cbox, fbox)
        iof_val = box_iof(cbox, fbox)
        t_iou = box_iou(anchor_tbox, fbox) if anchor_tbox is not None else 0.0
        if iou_val > 0.02 or iof_val > 0.15 or t_iou > 0.10:
            overlap_findings.append({
                "finding_id": fo.get("finding_id"),
                "finding_type": fo.get("finding_type"),
                "display_name_es": fo.get("display_name_es"),
                "semantic_group": fo.get("semantic_group"),
                "confidence": fo.get("confidence"),
                "associated_fdi": fo.get("associated_fdi"),
                "caries_iou": round(iou_val, 4),
            })

    tooth_sci = confirmed
    crown_sci = a_crown_mode in ("CROWN65_MAXILLARY", "CROWN65_MANDIBULAR")

    strategies = {
        "A_Tooth_Full": extract_raw_crop_record(rgb_canvas, a_full_box, "A_Tooth_Full", tooth_sci, assoc_status),
        "A_Tooth_Margin08": extract_raw_crop_record(rgb_canvas, a_m08_box, "A_Tooth_Margin08", tooth_sci, f"{assoc_status}_PAD08"),
        "A_Tooth_Margin15": extract_raw_crop_record(rgb_canvas, a_m15_box, "A_Tooth_Margin15", tooth_sci, f"{assoc_status}_PAD15"),
        "A_Tooth_Crown65": extract_raw_crop_record(rgb_canvas, a_crown_box, "A_Tooth_Crown65", crown_sci, a_crown_mode),
        "B_Focal_0pct": extract_raw_crop_record(rgb_canvas, b0_box, "B_Focal_0pct", True, "CARIES_RAW"),
        "B_Focal_20pct": extract_raw_crop_record(rgb_canvas, b20_box, "B_Focal_20pct", True, "CARIES_PAD20"),
        "B_Focal_40pct": extract_raw_crop_record(rgb_canvas, b40_box, "B_Focal_40pct", True, "CARIES_PAD40"),
        "E_AttUNet_Mask_0pct": extract_raw_crop_record(rgb_canvas, e0_box, "E_AttUNet_Mask_0pct", mask_verified, "MASK_RLE_EXACT"),
        "E_AttUNet_Mask_20pct": extract_raw_crop_record(rgb_canvas, e20_box, "E_AttUNet_Mask_20pct", mask_verified, "MASK_RLE_PAD20"),
        "C_Combined": extract_raw_crop_record(rgb_canvas, c_box, "C_Combined", c_mode == "TOOTH_PLUS_CARIES_CONFIRMED", c_mode),
    }

    # Registrar fallback autorizado experimentalmente para ROI B (E_AttUNet_Mask_20pct -> B_Focal_20pct)
    e20_rec = strategies["E_AttUNet_Mask_20pct"]
    b20_rec = strategies["B_Focal_20pct"]
    preferred_focal_strategy = "E_AttUNet_Mask_20pct"
    focal_fallback_used = False
    focal_fallback_reason: Optional[str] = None
    if e20_rec is None or not e20_rec["a3_2_contract_compliant"]:
        if allow_focal_fallback_to_b20 and b20_rec is not None and b20_rec["a3_2_contract_compliant"]:
            preferred_focal_strategy = "B_Focal_20pct"
            focal_fallback_used = True
            focal_fallback_reason = (
                f"FALLBACK_E_ATTUNET_TO_B_FOCAL_20PCT: mask_err={mask_error or 'NONE'}, "
                f"e20_min_dim={e20_rec['min_dim'] if e20_rec else None}"
            )
        else:
            focal_fallback_reason = f"NO_VALID_FOCAL_ROI: {mask_error or 'LT_32PX'}"

    return {
        "builder_version": EXPERIMENTAL_BUILDER_VERSION,
        "fdi": fdi,
        "fdi_assoc_status": assoc_status,
        "tooth_polygon_used": poly_bbox is not None,
        "tooth_polygon_bbox_xyxy": list(poly_bbox) if poly_bbox else None,
        "overlapping_findings": overlap_findings,
        "att_unet_mask_coord_verified": mask_verified,
        "att_unet_mask_area_px": mask_area_px,
        "att_unet_mask_error": mask_error or None,
        "preferred_focal_strategy": preferred_focal_strategy,
        "focal_fallback_used": focal_fallback_used,
        "focal_fallback_reason": focal_fallback_reason,
        "strategies": strategies,
    }
