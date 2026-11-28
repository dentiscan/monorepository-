"""
anatomical_priority_v6.py
=======================
Motor centralizado, configurable y trazable de prioridad operativa anatómica V6
para sospechas cariosas utilizando el catálogo completo de 35 clases de YOLO11-Findings
V29 A2 (IDs 0-34) y los polígonos/cuadrantes FDI de YOLO11-Tooth V12.

Reglas clave:
- Tabla configurable con las 35 clases oficiales (sin fusionar clases ni alterar class_id).
- No eleva prioridad por estructuras anatómicas normales, coronas, restauraciones, implantes
  ni tratamientos endodónticos previos (salvo regla contextual documentada explícita).
- Orientación por cuadrante/arcada:
  - Cuadrantes 1 y 2 (superior): asociación directa + proximidad superior/izquierda/derecha;
    evita cruzar con arcada inferior.
  - Cuadrantes 3 y 4 (inferior): asociación directa + proximidad inferior/izquierda/derecha;
    evita cruzar con arcada superior.
  - Nunca excluye hallazgos superpuestos con la pieza ni usa solo centro del bounding box.
- Distancia preferentemente entre contornos poligonales reales (respaldo documentado a bbox),
  normalizada por dimensión dental de referencia (<=0.5 Alta, <=1.5 Media, >1.5 Baja; no son mm).
- Diferencia explícitamente DEFAULT_LOW_NO_RELEVANT_FINDINGS de un fallo/indisponibilidad del
  modelo YOLO11-Findings (FINDINGS_MODEL_UNAVAILABLE_NOT_ABSENCE).
"""

from __future__ import annotations

import math
from typing import Any, Dict, List, Optional, Tuple

import cv2
import numpy as np

PRIORITY_ENGINE_VERSION = "V6_ANATOMICAL_PRIORITY_ENGINE_1.0"
DEFAULT_LOW_REASON_CODE = "DEFAULT_LOW_NO_RELEVANT_FINDINGS"
FINDINGS_UNAVAILABLE_REASON_CODE = "FINDINGS_MODEL_UNAVAILABLE_NOT_ABSENCE"

CATEGORY_RELEVANT_PATHOLOGY = "RELEVANT_PATHOLOGY"
CATEGORY_DENTAL_CONDITION = "DENTAL_CONDITION"
CATEGORY_PRIOR_TREATMENT_RESTORATION = "PRIOR_TREATMENT_RESTORATION"
CATEGORY_ANATOMICAL_STRUCTURE = "ANATOMICAL_STRUCTURE"
CATEGORY_CONTEXT_DEPENDENT = "CONTEXT_DEPENDENT"

# Tabla oficial configurable para las 35 clases (IDs 0..34) de YOLO11-Findings V29 A2
FINDINGS_35_CLASS_CATALOG_CONFIG: Dict[int, Dict[str, Any]] = {
    0: {"class_name": "abcess", "display_name_es": "Absceso (abcess)", "category": CATEGORY_RELEVANT_PATHOLOGY, "default_relevant": True},
    1: {"class_name": "ankylosed_teeth", "display_name_es": "Dientes anquilosados", "category": CATEGORY_DENTAL_CONDITION, "default_relevant": True},
    2: {"class_name": "ankyolised_teeth", "display_name_es": "Dientes anquilosados (ankyolised_teeth)", "category": CATEGORY_DENTAL_CONDITION, "default_relevant": True},
    3: {"class_name": "ankyolised_tooth", "display_name_es": "Diente anquilosado (ankyolised_tooth)", "category": CATEGORY_DENTAL_CONDITION, "default_relevant": True},
    4: {"class_name": "attrited_tooth", "display_name_es": "Diente con atrición / desgaste", "category": CATEGORY_DENTAL_CONDITION, "default_relevant": False},
    5: {"class_name": "bone_loss", "display_name_es": "Pérdida ósea", "category": CATEGORY_RELEVANT_PATHOLOGY, "default_relevant": True},
    6: {"class_name": "broken_tooth", "display_name_es": "Diente fracturado / roto", "category": CATEGORY_RELEVANT_PATHOLOGY, "default_relevant": True},
    7: {"class_name": "condyle", "display_name_es": "Cóndilo mandibular", "category": CATEGORY_ANATOMICAL_STRUCTURE, "default_relevant": False},
    8: {"class_name": "crown", "display_name_es": "Corona dental protésica", "category": CATEGORY_PRIOR_TREATMENT_RESTORATION, "default_relevant": False},
    9: {"class_name": "crown_and_bridge", "display_name_es": "Corona y puente dental", "category": CATEGORY_PRIOR_TREATMENT_RESTORATION, "default_relevant": False},
    10: {"class_name": "erupting_tooth", "display_name_es": "Diente en erupción", "category": CATEGORY_DENTAL_CONDITION, "default_relevant": False},
    11: {"class_name": "filling", "display_name_es": "Obturación / restauración directa", "category": CATEGORY_PRIOR_TREATMENT_RESTORATION, "default_relevant": False},
    12: {"class_name": "fracture", "display_name_es": "Fractura dental o radicular", "category": CATEGORY_RELEVANT_PATHOLOGY, "default_relevant": True},
    13: {"class_name": "furcation_involvement", "display_name_es": "Compromiso de furca", "category": CATEGORY_RELEVANT_PATHOLOGY, "default_relevant": True},
    14: {"class_name": "grossly_decayed_tooth", "display_name_es": "Destrucción cariosa extensa", "category": CATEGORY_RELEVANT_PATHOLOGY, "default_relevant": True},
    15: {"class_name": "hard_palate", "display_name_es": "Paladar duro", "category": CATEGORY_ANATOMICAL_STRUCTURE, "default_relevant": False},
    16: {"class_name": "impacted", "display_name_es": "Elemento dentario impactado", "category": CATEGORY_CONTEXT_DEPENDENT, "default_relevant": True},
    17: {"class_name": "impacted_tooth", "display_name_es": "Diente impactado", "category": CATEGORY_CONTEXT_DEPENDENT, "default_relevant": True},
    18: {"class_name": "implant", "display_name_es": "Implante dental", "category": CATEGORY_PRIOR_TREATMENT_RESTORATION, "default_relevant": False},
    19: {"class_name": "inferior_alveolar_nerve_canal", "display_name_es": "Conducto del nervio alveolar inferior", "category": CATEGORY_ANATOMICAL_STRUCTURE, "default_relevant": False, "contextual_rule": "LOWER_POSTERIOR_APICAL_CONTACT_WITH_PATHOLOGY"},
    20: {"class_name": "inferior_border_of_mandible", "display_name_es": "Borde inferior de la mandíbula", "category": CATEGORY_ANATOMICAL_STRUCTURE, "default_relevant": False},
    21: {"class_name": "maxillary_sinus", "display_name_es": "Seno maxilar", "category": CATEGORY_ANATOMICAL_STRUCTURE, "default_relevant": False, "contextual_rule": "UPPER_POSTERIOR_APICAL_CONTACT_WITH_PATHOLOGY"},
    22: {"class_name": "missing_teeth", "display_name_es": "Ausencia dentaria / espacio edéntulo", "category": CATEGORY_CONTEXT_DEPENDENT, "default_relevant": False},
    23: {"class_name": "periaphical_lesion", "display_name_es": "Lesión periapical (periaphical_lesion)", "category": CATEGORY_RELEVANT_PATHOLOGY, "default_relevant": True},
    24: {"class_name": "periapical_lesion", "display_name_es": "Lesión periapical", "category": CATEGORY_RELEVANT_PATHOLOGY, "default_relevant": True},
    25: {"class_name": "ramus_of_mandible", "display_name_es": "Rama mandibular", "category": CATEGORY_ANATOMICAL_STRUCTURE, "default_relevant": False},
    26: {"class_name": "residual_root", "display_name_es": "Resto radicular", "category": CATEGORY_RELEVANT_PATHOLOGY, "default_relevant": True},
    27: {"class_name": "restoration", "display_name_es": "Restauración dental", "category": CATEGORY_PRIOR_TREATMENT_RESTORATION, "default_relevant": False},
    28: {"class_name": "root_canal_beyond_apex", "display_name_es": "Sobreobturación endodóntica más allá del ápice", "category": CATEGORY_CONTEXT_DEPENDENT, "default_relevant": True},
    29: {"class_name": "root_canal_treated_tooth", "display_name_es": "Diente tratado endodónticamente", "category": CATEGORY_PRIOR_TREATMENT_RESTORATION, "default_relevant": False},
    30: {"class_name": "root_canal_treatment", "display_name_es": "Tratamiento de conducto radicular", "category": CATEGORY_PRIOR_TREATMENT_RESTORATION, "default_relevant": False},
    31: {"class_name": "root_piece", "display_name_es": "Fragmento radicular", "category": CATEGORY_RELEVANT_PATHOLOGY, "default_relevant": True},
    32: {"class_name": "root_stump", "display_name_es": "Remanente radicular", "category": CATEGORY_RELEVANT_PATHOLOGY, "default_relevant": True},
    33: {"class_name": "shortened_rct", "display_name_es": "Endodoncia subobturada / acortada", "category": CATEGORY_CONTEXT_DEPENDENT, "default_relevant": True},
    34: {"class_name": "vertical_bone_loss", "display_name_es": "Pérdida ósea vertical", "category": CATEGORY_RELEVANT_PATHOLOGY, "default_relevant": True},
}

DEFAULT_PRIORITY_THRESHOLDS = {
    "high_max_rel_dist": 0.5,
    "medium_max_rel_dist": 1.5,
}


def resolve_catalog_entry(finding: Dict[str, Any]) -> Dict[str, Any]:
    cid = finding.get("class_id")
    if cid is not None and int(cid) in FINDINGS_35_CLASS_CATALOG_CONFIG:
        cfg = FINDINGS_35_CLASS_CATALOG_CONFIG[int(cid)]
        return {"class_id": int(cid), **cfg}
    cname = str(finding.get("finding_type") or finding.get("class_name") or "").strip().lower()
    for kid, cfg in FINDINGS_35_CLASS_CATALOG_CONFIG.items():
        if cfg["class_name"].lower() == cname:
            return {"class_id": kid, **cfg}
    return {
        "class_id": cid,
        "class_name": finding.get("finding_type") or "unknown",
        "display_name_es": finding.get("display_name_es") or "Hallazgo complementario",
        "category": CATEGORY_CONTEXT_DEPENDENT,
        "default_relevant": False,
    }


def _fdi_quadrant_and_arch(fdi: Optional[str]) -> Tuple[Optional[int], str]:
    s = str(fdi or "").strip()
    if len(s) == 2 and s.isdigit():
        q = int(s[0])
        if q in (1, 2, 5, 6):
            return q, "upper"
        if q in (3, 4, 7, 8):
            return q, "lower"
    return None, "unknown"


def verify_panoramic_arch_orientation(teeth_list: List[Dict[str, Any]]) -> Dict[str, Any]:
    """Comprueba que las piezas superiores (Q1/Q2) están por encima (y menor) que inferiores (Q3/Q4)."""
    upper_ys: List[float] = []
    lower_ys: List[float] = []
    for t in teeth_list:
        box = t.get("box")
        if not isinstance(box, (list, tuple)) or len(box) < 4:
            continue
        _, arch = _fdi_quadrant_and_arch(t.get("fdi"))
        cy = (float(box[1]) + float(box[3])) / 2.0
        if arch == "upper":
            upper_ys.append(cy)
        elif arch == "lower":
            lower_ys.append(cy)
    if not upper_ys or not lower_ys:
        return {
            "orientation_verified": len(upper_ys) > 0 or len(lower_ys) > 0,
            "single_arch_only": True,
            "upper_mean_y": round(float(np.mean(upper_ys)), 2) if upper_ys else None,
            "lower_mean_y": round(float(np.mean(lower_ys)), 2) if lower_ys else None,
            "occlusal_split_y": None,
        }
    u_mean = float(np.mean(upper_ys))
    l_mean = float(np.mean(lower_ys))
    return {
        "orientation_verified": bool(u_mean < l_mean),
        "single_arch_only": False,
        "upper_mean_y": round(u_mean, 2),
        "lower_mean_y": round(l_mean, 2),
        "occlusal_split_y": round((u_mean + l_mean) / 2.0, 2),
    }


def _bboxes_overlap(b1: Tuple[float, float, float, float], b2: Tuple[float, float, float, float]) -> bool:
    return min(b1[2], b2[2]) > max(b1[0], b2[0]) and min(b1[3], b2[3]) > max(b1[1], b2[1])


def _bbox_distance_px(b1: Tuple[float, float, float, float], b2: Tuple[float, float, float, float]) -> float:
    dx = max(0.0, max(b1[0] - b2[2], b2[0] - b1[2]))
    dy = max(0.0, max(b1[1] - b2[3], b2[1] - b1[3]))
    return float(math.hypot(dx, dy))


def _point_to_segment_dist(px: float, py: float, x1: float, y1: float, x2: float, y2: float) -> float:
    vx, vy = x2 - x1, y2 - y1
    len2 = vx * vx + vy * vy
    if len2 <= 1e-12:
        return math.hypot(px - x1, py - y1)
    t = max(0.0, min(1.0, ((px - x1) * vx + (py - y1) * vy) / len2))
    proj_x = x1 + t * vx
    proj_y = y1 + t * vy
    return math.hypot(px - proj_x, py - proj_y)


def _polygon_contour_distance_px(
    poly_a: List[List[float]],
    poly_b: List[List[float]],
) -> float:
    """
    Calcula la distancia mínima exacta en píxeles entre dos polígonos 2D cerrados
    (0.0 si se superponen o uno está contenido en el otro).
    """
    pts_a = np.array([[float(p[0]), float(p[1])] for p in poly_a], dtype=np.float32)
    pts_b = np.array([[float(p[0]), float(p[1])] for p in poly_b], dtype=np.float32)

    # Comprobar intersección exacta mediante máscara local compacta si están próximos
    ax1, ay1 = float(np.min(pts_a[:, 0])), float(np.min(pts_a[:, 1]))
    ax2, ay2 = float(np.max(pts_a[:, 0])), float(np.max(pts_a[:, 1]))
    bx1, by1 = float(np.min(pts_b[:, 0])), float(np.min(pts_b[:, 1]))
    bx2, by2 = float(np.max(pts_b[:, 0])), float(np.max(pts_b[:, 1]))

    if _bboxes_overlap((ax1, ay1, ax2, ay2), (bx1, by1, bx2, by2)):
        for pt in pts_a:
            if cv2.pointPolygonTest(pts_b, (float(pt[0]), float(pt[1])), False) >= 0:
                return 0.0
        for pt in pts_b:
            if cv2.pointPolygonTest(pts_a, (float(pt[0]), float(pt[1])), False) >= 0:
                return 0.0
        ux1 = int(math.floor(min(ax1, bx1)))
        uy1 = int(math.floor(min(ay1, by1)))
        ux2 = int(math.ceil(max(ax2, bx2))) + 1
        uy2 = int(math.ceil(max(ay2, by2))) + 1
        lw, lh = max(1, ux2 - ux1), max(1, uy2 - uy1)
        if lw * lh <= 4_000_000:
            ma = np.zeros((lh, lw), dtype=np.uint8)
            mb = np.zeros((lh, lw), dtype=np.uint8)
            cv2.fillPoly(ma, [np.round(pts_a - np.array([[ux1, uy1]], dtype=np.float32)).astype(np.int32)], 1)
            cv2.fillPoly(mb, [np.round(pts_b - np.array([[ux1, uy1]], dtype=np.float32)).astype(np.int32)], 1)
            if np.any(np.bitwise_and(ma > 0, mb > 0)):
                return 0.0

    min_d = float("inf")
    na, nb = len(pts_a), len(pts_b)
    for i in range(na):
        px, py = float(pts_a[i][0]), float(pts_a[i][1])
        for j in range(nb):
            nj = (j + 1) % nb
            d = _point_to_segment_dist(
                px, py, float(pts_b[j][0]), float(pts_b[j][1]), float(pts_b[nj][0]), float(pts_b[nj][1])
            )
            if d < min_d:
                min_d = d
    for j in range(nb):
        px, py = float(pts_b[j][0]), float(pts_b[j][1])
        for i in range(na):
            ni = (i + 1) % na
            d = _point_to_segment_dist(
                px, py, float(pts_a[i][0]), float(pts_a[i][1]), float(pts_a[ni][0]), float(pts_a[ni][1])
            )
            if d < min_d:
                min_d = d
    return float(min_d)


def compute_geometry_distance_px(
    tooth_poly: List[List[float]],
    tooth_box: Tuple[float, float, float, float],
    finding_poly: List[List[float]],
    finding_box: Tuple[float, float, float, float],
) -> Tuple[float, str, bool]:
    """
    Calcula distancia entre contornos poligonales reales cuando ambos polígonos existen;
    caso contrario usa distancia entre bounding boxes como respaldo trazable.
    """
    if len(tooth_poly) >= 3 and len(finding_poly) >= 3:
        d = _polygon_contour_distance_px(tooth_poly, finding_poly)
        return round(d, 3), "POLYGON_CONTOUR", d == 0.0
    d = _bbox_distance_px(tooth_box, finding_box)
    return round(d, 3), "BOUNDING_BOX_FALLBACK", _bboxes_overlap(tooth_box, finding_box)


def evaluate_arch_direction_compatibility(
    *,
    tooth_fdi: Optional[str],
    tooth_arch: str,
    tooth_box: Tuple[float, float, float, float],
    finding: Dict[str, Any],
    finding_box: Tuple[float, float, float, float],
    overlaps_tooth: bool,
    orientation_info: Dict[str, Any],
) -> Tuple[bool, str]:
    """
    Evalúa compatibilidad direccional anatómica sin excluir hallazgos superpuestos ni decidir
    únicamente por el centro del bounding box.
    """
    f_assoc = finding.get("associated_fdi")
    if tooth_fdi and f_assoc and str(f_assoc) == str(tooth_fdi):
        return True, "DIRECT_SAME_FDI_ASSOCIATION"

    if overlaps_tooth:
        return True, "OVERLAPPING_TOOTH_GEOMETRY"

    if tooth_arch == "unknown" or not orientation_info.get("orientation_verified", False):
        return True, "ORIENTATION_UNVERIFIED_NON_RESTRICTIVE"

    _, f_arch = _fdi_quadrant_and_arch(f_assoc)
    if f_arch != "unknown" and f_arch != tooth_arch:
        return False, f"OPPOSING_ARCH_FDI_REJECTED ({f_arch} != {tooth_arch})"

    tx1, ty1, tx2, ty2 = tooth_box
    fx1, fy1, fx2, fy2 = finding_box
    th = max(1.0, ty2 - ty1)
    occlusal_split_y = orientation_info.get("occlusal_split_y")

    if tooth_arch == "upper":
        # Q1/Q2: raíz superior, corona inferior. Excluir lo que cae estrictamente debajo de la pieza en arcada inferior
        strictly_below_tooth = fy1 > (ty2 + 0.25 * th)
        in_lower_half = occlusal_split_y is not None and fy1 > float(occlusal_split_y)
        if strictly_below_tooth or in_lower_half:
            return False, "EXCLUDED_LOWER_ARCH_DIRECTION_FROM_UPPER_FDI"
        if fy2 < ty1:
            return True, "SUPERIOR_PROXIMITY_UPPER_ARCH"
        return True, "LATERAL_SAME_ARCH_UPPER"

    if tooth_arch == "lower":
        # Q3/Q4: corona superior, raíz inferior. Excluir lo que cae estrictamente encima de la pieza en arcada superior
        strictly_above_tooth = fy2 < (ty1 - 0.25 * th)
        in_upper_half = occlusal_split_y is not None and fy2 < float(occlusal_split_y)
        if strictly_above_tooth or in_upper_half:
            return False, "EXCLUDED_UPPER_ARCH_DIRECTION_FROM_LOWER_FDI"
        if fy1 > ty2:
            return True, "INFERIOR_PROXIMITY_LOWER_ARCH"
        return True, "LATERAL_SAME_ARCH_LOWER"

    return True, "SAME_ARCH_COMPATIBLE"


def compute_anatomical_priority_for_caries(
    caries_item: Dict[str, Any],
    teeth_list: List[Dict[str, Any]],
    other_findings: List[Dict[str, Any]],
    *,
    findings_status: str,
    orientation_info: Optional[Dict[str, Any]] = None,
    contextual_anatomical_rule_enabled: bool = True,
    thresholds: Optional[Dict[str, float]] = None,
) -> Dict[str, Any]:
    """
    Motor centralizado V6 de prioridad anatómica por lesión cariosa.
    No sustituye prioridad profesional manual ni debe interpretarse como urgencia clínica validada.
    """
    cfg_thresh = dict(DEFAULT_PRIORITY_THRESHOLDS)
    if thresholds:
        cfg_thresh.update(thresholds)
    high_thr = float(cfg_thresh["high_max_rel_dist"])
    med_thr = float(cfg_thresh["medium_max_rel_dist"])

    st_upper = str(findings_status or "NOT_RUN").upper()
    if st_upper in ("FAILED", "UNAVAILABLE", "NOT_RUN", "BLOCKED_INTEGRITY", "ERROR"):
        return {
            "engine_version": PRIORITY_ENGINE_VERSION,
            "level": "Baja",
            "reason_code": FINDINGS_UNAVAILABLE_REASON_CODE,
            "reason_text": (
                f"Prioridad operativa Baja por indisponibilidad de YOLO11-Findings ({st_upper}); "
                "no constituye evidencia de ausencia de hallazgos complementarios."
            ),
            "findings_model_status": st_upper,
            "is_findings_evidence_valid": False,
            "responsible_finding_id": None,
            "responsible_class_id": None,
            "responsible_class_name": None,
            "responsible_display_name_es": None,
            "responsible_category": None,
            "responsible_association": None,
            "distance_px": None,
            "relative_distance": None,
            "tooth_ref_dim_px": None,
            "distance_mode": None,
            "direction_relation": None,
            "quadrant": None,
            "arch": None,
            "rule_applied": "FALLBACK_FINDINGS_MODEL_UNAVAILABLE",
            "excluded_candidates_summary": {},
            "is_clinical_urgency_validated": False,
            "thresholds_applied": cfg_thresh,
        }

    orient = orientation_info or verify_panoramic_arch_orientation(teeth_list)
    assoc_fdi = caries_item.get("associated_fdi")
    quadrant, arch = _fdi_quadrant_and_arch(assoc_fdi)

    tooth_match: Optional[Dict[str, Any]] = None
    if assoc_fdi:
        for t in teeth_list:
            if str(t.get("fdi")) == str(assoc_fdi):
                tooth_match = t
                break

    if tooth_match and isinstance(tooth_match.get("box"), (list, tuple)) and len(tooth_match["box"]) >= 4:
        tooth_box = tuple(float(v) for v in tooth_match["box"][:4])
        tooth_poly = list(tooth_match.get("polygon_pixel") or tooth_match.get("polygon_contour_px") or [])
        anchor_mode = "ASSOCIATED_TOOTH_FDI"
    else:
        cbox = caries_item.get("box") or [0, 0, 1, 1]
        tooth_box = tuple(float(v) for v in cbox[:4])
        tooth_poly = []
        anchor_mode = "LESION_BOX_FALLBACK_NO_FDI"

    tooth_w = abs(tooth_box[2] - tooth_box[0])
    tooth_h = abs(tooth_box[3] - tooth_box[1])
    tooth_ref_dim = max(1.0, min(10000.0, max(tooth_w, tooth_h)))

    # Verificar si ya existe otra patología relevante sobre la pieza para reglas contextuales anatómicas
    has_direct_pathology_on_tooth = False
    for f in other_findings:
        cat = resolve_catalog_entry(f)
        if cat["category"] == CATEGORY_RELEVANT_PATHOLOGY:
            if assoc_fdi and str(f.get("associated_fdi") or "") == str(assoc_fdi):
                has_direct_pathology_on_tooth = True
                break

    excluded_summary: Dict[str, int] = {}
    candidates: List[Dict[str, Any]] = []

    for f in other_findings:
        fbox_raw = f.get("box")
        if not isinstance(fbox_raw, (list, tuple)) or len(fbox_raw) < 4:
            continue
        fbox = tuple(float(v) for v in fbox_raw[:4])
        fpoly = list(f.get("polygon_pixel") or f.get("mask_polygon") or [])
        cat_info = resolve_catalog_entry(f)
        category = cat_info["category"]
        is_rel = bool(cat_info["default_relevant"])
        rule_applied = f"CATALOG_{category}"

        # Filtro estricto por clase (estructuras normales, coronas, restauraciones, implantes, endodoncias previas)
        if not is_rel:
            # Regla contextual documentada para estructuras anatómicas críticas
            if (
                contextual_anatomical_rule_enabled
                and category == CATEGORY_ANATOMICAL_STRUCTURE
                and cat_info.get("contextual_rule")
                and has_direct_pathology_on_tooth
            ):
                cid_num = int(cat_info["class_id"])
                dist_px_ctx, mode_ctx, overlaps_ctx = compute_geometry_distance_px(
                    tooth_poly, tooth_box, fpoly, fbox
                )
                valid_upper_ctx = cid_num == 21 and arch == "upper" and quadrant in (1, 2) and str(assoc_fdi or "").endswith(("4", "5", "6", "7", "8")) and dist_px_ctx == 0.0
                valid_lower_ctx = cid_num == 19 and arch == "lower" and quadrant in (3, 4) and str(assoc_fdi or "").endswith(("4", "5", "6", "7", "8")) and dist_px_ctx == 0.0
                if valid_upper_ctx or valid_lower_ctx:
                    is_rel = True
                    rule_applied = str(cat_info["contextual_rule"])
                else:
                    excluded_summary[category] = excluded_summary.get(category, 0) + 1
                    continue
            else:
                excluded_summary[category] = excluded_summary.get(category, 0) + 1
                continue

        dist_px, dist_mode, overlaps_tooth = compute_geometry_distance_px(
            tooth_poly, tooth_box, fpoly, fbox
        )
        dir_ok, dir_reason = evaluate_arch_direction_compatibility(
            tooth_fdi=str(assoc_fdi) if assoc_fdi else None,
            tooth_arch=arch,
            tooth_box=tooth_box,
            finding=f,
            finding_box=fbox,
            overlaps_tooth=overlaps_tooth,
            orientation_info=orient,
        )
        if not dir_ok:
            excluded_summary[dir_reason] = excluded_summary.get(dir_reason, 0) + 1
            continue

        rel_dist = round(dist_px / tooth_ref_dim, 4)
        candidates.append({
            "finding": f,
            "catalog": cat_info,
            "distance_px": dist_px,
            "relative_distance": rel_dist,
            "distance_mode": dist_mode,
            "direction_relation": dir_reason,
            "rule_applied": rule_applied,
        })

    if not candidates:
        return {
            "engine_version": PRIORITY_ENGINE_VERSION,
            "level": "Baja",
            "reason_code": DEFAULT_LOW_REASON_CODE,
            "reason_text": "Prioridad Baja predeterminada: sin hallazgos complementarios relevantes próximos en la misma arcada.",
            "findings_model_status": st_upper,
            "is_findings_evidence_valid": True,
            "responsible_finding_id": None,
            "responsible_class_id": None,
            "responsible_class_name": None,
            "responsible_display_name_es": None,
            "responsible_category": None,
            "responsible_association": None,
            "distance_px": None,
            "relative_distance": None,
            "tooth_ref_dim_px": round(tooth_ref_dim, 2),
            "distance_mode": anchor_mode,
            "direction_relation": None,
            "quadrant": quadrant,
            "arch": arch,
            "rule_applied": DEFAULT_LOW_REASON_CODE,
            "excluded_candidates_summary": excluded_summary,
            "is_clinical_urgency_validated": False,
            "thresholds_applied": cfg_thresh,
        }

    # Priorizar el hallazgo relevante de menor distancia relativa (desempate por confianza del hallazgo)
    candidates.sort(
        key=lambda item: (
            item["relative_distance"],
            -float(item["finding"].get("confidence", 0.0)),
        )
    )
    best = candidates[0]
    bf = best["finding"]
    bc = best["catalog"]
    rel_d = float(best["relative_distance"])

    if rel_d <= high_thr:
        level = "Alta"
        reason_code = "RELEVANT_FINDING_HIGH_PROXIMITY"
        reason_text = (
            f"Prioridad Alta: {bc['display_name_es']} ({bc['class_name']}) próximo "
            f"(dist. rel. {rel_d:.2f} ≤ {high_thr}, {best['direction_relation']})"
        )
    elif rel_d <= med_thr:
        level = "Media"
        reason_code = "RELEVANT_FINDING_MEDIUM_PROXIMITY"
        reason_text = (
            f"Prioridad Media: {bc['display_name_es']} ({bc['class_name']}) a distancia "
            f"intermedia (dist. rel. {rel_d:.2f} ∈ ({high_thr}, {med_thr}], {best['direction_relation']})"
        )
    else:
        level = "Baja"
        reason_code = "RELEVANT_FINDING_FAR_DISTANCE"
        reason_text = (
            f"Prioridad Baja: hallazgo relevante {bc['display_name_es']} lejano "
            f"(dist. rel. {rel_d:.2f} > {med_thr})"
        )

    return {
        "engine_version": PRIORITY_ENGINE_VERSION,
        "level": level,
        "reason_code": reason_code,
        "reason_text": reason_text,
        "findings_model_status": st_upper,
        "is_findings_evidence_valid": True,
        "responsible_finding_id": bf.get("finding_id"),
        "responsible_class_id": bc.get("class_id"),
        "responsible_class_name": bc.get("class_name"),
        "responsible_display_name_es": bc.get("display_name_es"),
        "responsible_category": bc.get("category"),
        "responsible_association": bf.get("association_status"),
        "distance_px": best["distance_px"],
        "relative_distance": rel_d,
        "tooth_ref_dim_px": round(tooth_ref_dim, 2),
        "distance_mode": best["distance_mode"],
        "direction_relation": best["direction_relation"],
        "quadrant": quadrant,
        "arch": arch,
        "rule_applied": best["rule_applied"],
        "excluded_candidates_summary": excluded_summary,
        "is_clinical_urgency_validated": False,
        "thresholds_applied": cfg_thresh,
    }
