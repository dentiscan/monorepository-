"""
mask_restriction_v6.py
======================
Restricción visual geométrica V6 de máscaras Attention U-Net al interior del contorno dental
real generado por YOLO11-Tooth V12:
  mask_visual = mask_caries_original AND mask_tooth_associated

Garantías:
- Utiliza exclusivamente la máscara o polígono real del diente asociado (no sustituye
  silenciosamente por la caja rectangular del diente).
- Conserva intacta la salida original de Attention U-Net (máscara, polígonos, área) y
  almacena por separado el bloque `visual_restricted`.
- Ante asociación no confirmada, polígono dental inválido o intersección vacía: conserva
  la sospecha, registra advertencia explícita para revisión profesional y nunca interpreta
  una máscara vacía como ausencia de caries.
"""

from __future__ import annotations

from typing import Any, Dict, List, Optional, Tuple

import cv2
import numpy as np

from .panoramic_roi_builder_v2 import decode_row_major_rle_exact

DEFAULT_MASK_INTERIOR_POLICY = "TOOTH_POLYGON_INTERIOR_AND_V1"


def _encode_row_major_rle(binary_mask: np.ndarray) -> Dict[str, Any]:
    h, w = int(binary_mask.shape[0]), int(binary_mask.shape[1])
    flat = (binary_mask.reshape(-1) > 0).astype(np.uint8)
    counts: List[int] = []
    cur = 0
    run = 0
    for v in flat:
        iv = int(v)
        if iv == cur:
            run += 1
        else:
            counts.append(run)
            cur = iv
            run = 1
    counts.append(run)
    return {"order": "row_major", "size_hw": [h, w], "counts": counts}


def _extract_polygons_from_binary_mask(
    mask_u8: np.ndarray,
    orig_w: int,
    orig_h: int,
    *,
    offset_x: int = 0,
    offset_y: int = 0,
) -> Tuple[List[List[List[float]]], List[List[List[float]]]]:
    """Extrae polígonos externos en coordenadas globales pixel y normalizadas."""
    if int(np.sum(mask_u8 > 0)) == 0:
        return [], []
    contours, _ = cv2.findContours(
        (mask_u8 > 0).astype(np.uint8), cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_SIMPLE
    )
    px_polys: List[List[List[float]]] = []
    norm_polys: List[List[List[float]]] = []
    fw = float(max(1, orig_w))
    fh = float(max(1, orig_h))
    for cnt in contours:
        if len(cnt) == 0:
            continue
        pts = cnt.reshape(-1, 2)
        if len(pts) < 3:
            # Conservar componentes muy pequeños o lineales (>=1 px dentro del diente) como caja mínima validable
            x, y, bw, bh = cv2.boundingRect(cnt)
            gx1 = float(offset_x + x)
            gy1 = float(offset_y + y)
            gx2 = float(offset_x + x + bw)
            gy2 = float(offset_y + y + bh)
            poly_px = [[gx1, gy1], [gx2, gy1], [gx2, gy2], [gx1, gy2]]
        else:
            poly_px = [[float(offset_x + pt[0]), float(offset_y + pt[1])] for pt in pts]
        px_polys.append(poly_px)
        norm_polys.append([
            [round(max(0.0, min(1.0, p[0] / fw)), 6), round(max(0.0, min(1.0, p[1] / fh)), 6)]
            for p in poly_px
        ])
    return px_polys, norm_polys


def _rasterize_original_caries_mask(
    seg_block: Dict[str, Any],
    orig_w: int,
    orig_h: int,
) -> Tuple[np.ndarray, int]:
    """Reconstruye en coordenadas canónicas la máscara binaria original de Attention U-Net."""
    canvas = np.zeros((orig_h, orig_w), dtype=np.uint8)
    roi_bbox = seg_block.get("roi_bbox_xyxy")
    rle = seg_block.get("mask_rle")
    if isinstance(rle, dict) and isinstance(roi_bbox, (list, tuple)) and len(roi_bbox) == 4:
        rx1, ry1, rx2, ry2 = [int(v) for v in roi_bbox]
        rx1c, ry1c = max(0, rx1), max(0, ry1)
        rx2c, ry2c = min(orig_w, rx2), min(orig_h, ry2)
        if rx2 > rx1 and ry2 > ry1:
            m_roi = decode_row_major_rle_exact(rle, (ry2 - ry1, rx2 - rx1))
            if rx2c > rx1c and ry2c > ry1c:
                sub = m_roi[(ry1c - ry1) : (ry2c - ry1), (rx1c - rx1) : (rx2c - rx1)]
                canvas[ry1c:ry2c, rx1c:rx2c] = (sub > 0).astype(np.uint8)
            return canvas, int(np.sum(canvas > 0))

    polys = seg_block.get("polygons_pixel") or []
    for poly in polys:
        if isinstance(poly, list) and len(poly) >= 3:
            pts = np.round(np.array([[float(p[0]), float(p[1])] for p in poly])).astype(np.int32)
            cv2.fillPoly(canvas, [pts], 1)
    return canvas, int(np.sum(canvas > 0))


def _rasterize_tooth_polygon_mask(
    associated_tooth: Optional[Dict[str, Any]],
    orig_w: int,
    orig_h: int,
) -> Tuple[Optional[np.ndarray], List[List[float]], List[List[float]], int]:
    """Rasteriza exclusivamente el polígono dental real de YOLO11-Tooth (sin bbox sustituto)."""
    if not associated_tooth:
        return None, [], [], 0
    poly_px = associated_tooth.get("polygon_pixel") or associated_tooth.get("polygon_contour_px") or []
    if not isinstance(poly_px, list) or len(poly_px) < 3:
        return None, [], [], 0
    pts_clean = []
    for p in poly_px:
        if isinstance(p, (list, tuple)) and len(p) >= 2:
            pts_clean.append([
                max(0.0, min(float(orig_w), float(p[0]))),
                max(0.0, min(float(orig_h), float(p[1]))),
            ])
    if len(pts_clean) < 3:
        return None, [], [], 0

    tooth_mask = np.zeros((orig_h, orig_w), dtype=np.uint8)
    pts_i = np.round(np.array(pts_clean, dtype=np.float32)).astype(np.int32)
    cv2.fillPoly(tooth_mask, [pts_i], 1)
    area = int(np.sum(tooth_mask > 0))
    if area <= 0:
        return None, [], [], 0
    fw, fh = float(max(1, orig_w)), float(max(1, orig_h))
    poly_norm = [[round(p[0] / fw, 6), round(p[1] / fh, 6)] for p in pts_clean]
    return tooth_mask, pts_clean, poly_norm, area


def restrict_caries_mask_to_tooth(
    seg_block: Dict[str, Any],
    associated_tooth: Optional[Dict[str, Any]],
    association_status: str,
    *,
    orig_w: int,
    orig_h: int,
) -> Dict[str, Any]:
    """
    Calcula mask_visual = mask_caries_original AND mask_tooth_associated en coordenadas
    del raster canónico y devuelve el bloque auditable `visual_restricted` sin alterar la
    máscara original de Attention U-Net.
    """
    caries_mask, orig_area = _rasterize_original_caries_mask(seg_block, orig_w, orig_h)
    orig_polys_px = list(seg_block.get("polygons_pixel") or [])
    orig_polys_norm = list(seg_block.get("polygons_normalized") or [])
    if orig_area > 0 and not orig_polys_px:
        orig_polys_px, orig_polys_norm = _extract_polygons_from_binary_mask(
            caries_mask, orig_w, orig_h
        )

    confirmed = association_status in ("CONFIRMED", "CONFIRMED_SINGLE", "DOMINANT_WITH_NEIGHBORS")
    tooth_mask, tooth_poly_px, tooth_poly_norm, tooth_area = _rasterize_tooth_polygon_mask(
        associated_tooth, orig_w, orig_h
    )

    if not confirmed:
        return {
            "restriction_applied": False,
            "restriction_status": "UNCONFIRMED_TOOTH_ASSOCIATION",
            "warning": (
                f"Asociación dental no confirmada ({association_status}); se conserva la sospecha "
                "y no se renderiza contorno fuera de diente en modo restringido."
            ),
            "does_not_exclude_caries": True,
            "tooth_contour_used": False,
            "bbox_fallback_prohibited": True,
            "associated_fdi": associated_tooth.get("fdi") if associated_tooth else None,
            "original_area_pixels": orig_area,
            "tooth_mask_area_pixels": tooth_area,
            "restricted_area_pixels": 0,
            "outside_tooth_removed_area_pixels": 0,
            "outside_tooth_removed_pct": 0.0,
            "outside_pixels_in_visual_mask": 0,
            "original_polygons_pixel": orig_polys_px,
            "original_polygons_normalized": orig_polys_norm,
            "tooth_polygon_pixel": tooth_poly_px,
            "tooth_polygon_normalized": tooth_poly_norm,
            "restricted_polygons_pixel": [],
            "restricted_polygons_normalized": [],
            "restricted_mask_rle": None,
        }

    if tooth_mask is None:
        return {
            "restriction_applied": False,
            "restriction_status": "MISSING_OR_INVALID_TOOTH_CONTOUR",
            "warning": (
                "Polígono dental real no disponible para restringir máscara; "
                "no se sustituye por caja rectangular. Requiere revisión profesional."
            ),
            "does_not_exclude_caries": True,
            "tooth_contour_used": False,
            "bbox_fallback_prohibited": True,
            "associated_fdi": associated_tooth.get("fdi") if associated_tooth else None,
            "original_area_pixels": orig_area,
            "tooth_mask_area_pixels": 0,
            "restricted_area_pixels": 0,
            "outside_tooth_removed_area_pixels": 0,
            "outside_tooth_removed_pct": 0.0,
            "outside_pixels_in_visual_mask": 0,
            "original_polygons_pixel": orig_polys_px,
            "original_polygons_normalized": orig_polys_norm,
            "tooth_polygon_pixel": [],
            "tooth_polygon_normalized": [],
            "restricted_polygons_pixel": [],
            "restricted_polygons_normalized": [],
            "restricted_mask_rle": None,
        }

    if orig_area <= 0:
        return {
            "restriction_applied": True,
            "restriction_status": "ORIGINAL_MASK_EMPTY",
            "warning": "Máscara Attention U-Net original vacía; no descarta posible lesión cariosa.",
            "does_not_exclude_caries": True,
            "tooth_contour_used": True,
            "bbox_fallback_prohibited": True,
            "associated_fdi": associated_tooth.get("fdi"),
            "original_area_pixels": 0,
            "tooth_mask_area_pixels": tooth_area,
            "restricted_area_pixels": 0,
            "outside_tooth_removed_area_pixels": 0,
            "outside_tooth_removed_pct": 0.0,
            "outside_pixels_in_visual_mask": 0,
            "original_polygons_pixel": [],
            "original_polygons_normalized": [],
            "tooth_polygon_pixel": tooth_poly_px,
            "tooth_polygon_normalized": tooth_poly_norm,
            "restricted_polygons_pixel": [],
            "restricted_polygons_normalized": [],
            "restricted_mask_rle": None,
        }

    mask_visual = np.bitwise_and(caries_mask > 0, tooth_mask > 0).astype(np.uint8)
    restricted_area = int(np.sum(mask_visual > 0))
    outside_leak_check = int(np.sum(np.bitwise_and(mask_visual > 0, tooth_mask == 0)))
    removed_area = max(0, orig_area - restricted_area)
    removed_pct = round((100.0 * removed_area / float(orig_area)), 2) if orig_area > 0 else 0.0

    # Extraer contornos exclusivamente dentro del roi_bbox_xyxy si existe para RLE compacto
    rle_restricted: Optional[Dict[str, Any]] = None
    roi_bbox = seg_block.get("roi_bbox_xyxy")
    if isinstance(roi_bbox, (list, tuple)) and len(roi_bbox) == 4:
        rx1, ry1, rx2, ry2 = [int(v) for v in roi_bbox]
        rx1c, ry1c = max(0, rx1), max(0, ry1)
        rx2c, ry2c = min(orig_w, rx2), min(orig_h, ry2)
        if rx2c > rx1c and ry2c > ry1c:
            rle_restricted = _encode_row_major_rle(mask_visual[ry1c:ry2c, rx1c:rx2c])

    rest_polys_px, rest_polys_norm = _extract_polygons_from_binary_mask(
        mask_visual, orig_w, orig_h
    )
    if restricted_area == 0:
        status = "EMPTY_AFTER_TOOTH_RESTRICTION_REVIEW_REQUIRED"
        warning = (
            "La intersección entre la máscara U-Net y el contorno dental quedó vacía; "
            "se conserva la sospecha para revisión profesional (no indica ausencia de caries)."
        )
    elif removed_area > 0:
        status = "RESTRICTED_TO_TOOTH_CONTOUR_CLIPPED"
        warning = None
    else:
        status = "RESTRICTED_TO_TOOTH_CONTOUR_EXACT"
        warning = None

    return {
        "restriction_applied": True,
        "restriction_status": status,
        "warning": warning,
        "does_not_exclude_caries": True,
        "tooth_contour_used": True,
        "bbox_fallback_prohibited": True,
        "associated_fdi": associated_tooth.get("fdi"),
        "original_area_pixels": orig_area,
        "tooth_mask_area_pixels": tooth_area,
        "restricted_area_pixels": restricted_area,
        "outside_tooth_removed_area_pixels": removed_area,
        "outside_tooth_removed_pct": removed_pct,
        "outside_pixels_in_visual_mask": outside_leak_check,
        "original_polygons_pixel": orig_polys_px,
        "original_polygons_normalized": orig_polys_norm,
        "tooth_polygon_pixel": tooth_poly_px,
        "tooth_polygon_normalized": tooth_poly_norm,
        "restricted_polygons_pixel": rest_polys_px,
        "restricted_polygons_normalized": rest_polys_norm,
        "restricted_mask_rle": rle_restricted,
    }
