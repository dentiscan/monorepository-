#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
postprocess_coordinates.py — Deterministic inverse Letterbox transform, optional panoramic ROI
reprojection, RLE/PNG mask encoding, and connected-component polygon/bbox extraction
using pure NumPy + SciPy + Pillow (no OpenCV runtime dependency required).
"""

from __future__ import annotations

import base64
import io
from typing import Any, Dict, List, Optional, Tuple

import numpy as np
from PIL import Image
from scipy import ndimage


def compute_letterbox_meta(orig_w: int, orig_h: int, target_size: int = 640) -> Dict[str, Any]:
    """Compute exact centered Letterbox geometry matching LetterboxTransform."""
    if orig_w <= 0 or orig_h <= 0:
        raise ValueError(f"Invalid original image dimensions: ({orig_w}, {orig_h})")
    if target_size <= 0:
        raise ValueError(f"Invalid target_size: {target_size}")

    scale = min(float(target_size) / float(orig_w), float(target_size) / float(orig_h))
    new_w = max(1, min(int(round(orig_w * scale)), target_size))
    new_h = max(1, min(int(round(orig_h * scale)), target_size))
    pad_left = (target_size - new_w) // 2
    pad_top = (target_size - new_h) // 2

    return {
        "orig_width": int(orig_w),
        "orig_height": int(orig_h),
        "target_size": int(target_size),
        "scale": float(scale),
        "new_width": int(new_w),
        "new_height": int(new_h),
        "pad_left": int(pad_left),
        "pad_top": int(pad_top),
        "roi_bbox_canvas_xyxy": [
            int(pad_left),
            int(pad_top),
            int(pad_left + new_w),
            int(pad_top + new_h),
        ],
    }


def inverse_letterbox_masks(
    prob_canvas: np.ndarray,
    orig_w: int,
    orig_h: int,
    target_size: int = 640,
    threshold: float = 0.50,
    return_prob_map: bool = False,
) -> Dict[str, Any]:
    """
    Invert centered Letterbox back to original image dimensions (orig_h, orig_w):
      1. Extract exact active ROI [pad_top : pad_top + new_h, pad_left : pad_left + new_w],
         removing black padding bands cleanly and counting any discarded padding pixels.
      2. Reproject binary mask via NEAREST interpolation directly onto (orig_w, orig_h)
         (strict {0, 1} uint8).
      3. Optionally reproject probability map via BILINEAR interpolation onto (orig_w, orig_h).
    """
    if prob_canvas.ndim != 2 or prob_canvas.shape != (target_size, target_size):
        raise ValueError(
            f"Expected 2D ({target_size}, {target_size}) prob_canvas, got {prob_canvas.shape}"
        )

    lb_meta = compute_letterbox_meta(orig_w, orig_h, target_size=target_size)
    px1, py1, px2, py2 = lb_meta["roi_bbox_canvas_xyxy"]

    pred_canvas_u8 = (prob_canvas > threshold).astype(np.uint8)
    pred_roi_u8 = pred_canvas_u8[py1:py2, px1:px2]
    padding_pixels_discarded = int(np.sum(pred_canvas_u8) - np.sum(pred_roi_u8))

    # Reproject binary ROI mask to exact original resolution using NEAREST interpolation
    roi_pil_bin = Image.fromarray((pred_roi_u8 * 255).astype(np.uint8), mode="L")
    orig_pil_bin = roi_pil_bin.resize((int(orig_w), int(orig_h)), resample=Image.Resampling.NEAREST)
    mask_orig_u8 = (np.asarray(orig_pil_bin, dtype=np.uint8) > 127).astype(np.uint8)

    prob_orig_f32: Optional[np.ndarray] = None
    if return_prob_map:
        prob_roi_f32 = np.clip(prob_canvas[py1:py2, px1:px2].astype(np.float32), 0.0, 1.0)
        roi_pil_prob = Image.fromarray(prob_roi_f32, mode="F")
        orig_pil_prob = roi_pil_prob.resize(
            (int(orig_w), int(orig_h)), resample=Image.Resampling.BILINEAR
        )
        prob_orig_f32 = np.clip(np.asarray(orig_pil_prob, dtype=np.float32), 0.0, 1.0)

    return {
        "mask_orig": mask_orig_u8,
        "prob_orig": prob_orig_f32,
        "letterbox_meta": lb_meta,
        "canvas_positive_pixels": int(np.sum(pred_canvas_u8)),
        "roi_positive_pixels": int(np.sum(pred_roi_u8)),
        "padding_pixels_discarded": padding_pixels_discarded,
    }


def validate_panoramic_context(
    panoramic_context: Optional[Dict[str, Any]],
) -> Optional[Dict[str, Any]]:
    """Validate optional panoramic crop bounding box metadata from YOLO11-Tooth/YOLO11-Caries."""
    if panoramic_context is None:
        return None
    if not isinstance(panoramic_context, dict):
        raise ValueError("panoramic_context must be a dictionary when provided.")

    pano_w = int(panoramic_context["panoramic_width"])
    pano_h = int(panoramic_context["panoramic_height"])
    bbox = panoramic_context["roi_bbox_xyxy"]
    if len(bbox) != 4:
        raise ValueError("roi_bbox_xyxy must contain 4 numbers: [x1, y1, x2, y2].")

    ox1, oy1, ox2, oy2 = [float(v) for v in bbox]
    if pano_w <= 0 or pano_h <= 0:
        raise ValueError(f"Invalid panoramic dimensions: ({pano_w}, {pano_h})")
    if not (0.0 <= ox1 < ox2 <= float(pano_w) and 0.0 <= oy1 < oy2 <= float(pano_h)):
        raise ValueError(
            f"roi_bbox_xyxy={[ox1, oy1, ox2, oy2]} exceeds panoramic dimensions ({pano_w}, {pano_h})."
        )

    validated = dict(panoramic_context)
    validated["panoramic_width"] = pano_w
    validated["panoramic_height"] = pano_h
    validated["roi_bbox_xyxy"] = [ox1, oy1, ox2, oy2]
    return validated


def reproject_xy_to_panoramic(
    x_orig: float,
    y_orig: float,
    orig_w: int,
    orig_h: int,
    panoramic_context: Dict[str, Any],
) -> Tuple[float, float]:
    """Map coordinate (x_orig, y_orig) inside an input ROI back onto full panoramic canvas."""
    ox1, oy1, ox2, oy2 = panoramic_context["roi_bbox_xyxy"]
    sx = (ox2 - ox1) / float(orig_w)
    sy = (oy2 - oy1) / float(orig_h)
    pano_w = float(panoramic_context["panoramic_width"])
    pano_h = float(panoramic_context["panoramic_height"])
    px = float(np.clip(ox1 + float(x_orig) * sx, 0.0, pano_w))
    py = float(np.clip(oy1 + float(y_orig) * sy, 0.0, pano_h))
    return px, py


def _moore_neighbor_contour(submask: np.ndarray, max_points: int = 64) -> List[List[int]]:
    """
    Trace outer contour of a single foreground connected component in local (h, w) mask.
    Returns ordered [[x, y], ...] coordinates in local submask space using pure NumPy.
    """
    h, w = submask.shape
    if int(np.sum(submask)) <= 1:
        ys, xs = np.where(submask)
        x0, y0 = int(xs[0]), int(ys[0])
        return [[x0, y0], [x0 + 1, y0], [x0 + 1, y0 + 1], [x0, y0 + 1]]

    padded = np.pad(submask.astype(np.uint8), pad_width=1, mode="constant", constant_values=0)
    ys, xs = np.where(padded > 0)
    start_r, start_c = int(ys[0]), int(xs[0])

    # Clockwise 8-neighborhood starting from West (index 0)
    dirs = [(0, -1), (-1, -1), (-1, 0), (-1, 1), (0, 1), (1, 1), (1, 0), (1, -1)]
    r, c = start_r, start_c
    back_dir = 0  # came from padded[start_r, start_c - 1], which is guaranteed 0
    boundary: List[Tuple[int, int]] = [(r - 1, c - 1)]
    visited_states = {(r, c, back_dir)}
    max_steps = max(32, 4 * h * w + 16)

    for _ in range(max_steps):
        found_next = False
        for offset in range(1, 9):
            d_idx = (back_dir + offset) % 8
            nr = r + dirs[d_idx][0]
            nc = c + dirs[d_idx][1]
            if padded[nr, nc] > 0:
                new_back = (d_idx + 4) % 8
                # Step to neighbor; backtracking direction points from new pixel to previous empty/entry slot
                prev_empty_dir = (d_idx - 1) % 8
                new_enter = (prev_empty_dir - d_idx + 4) % 8  # unused directly; compute exact entry dir:
                # In standard Moore-Neighbor, next search starts clockwise from the prior background cell:
                pr = r + dirs[(d_idx - 1) % 8][0]
                pc = c + dirs[(d_idx - 1) % 8][1]
                # Find index of (pr - nr, pc - nc) in dirs
                delta = (pr - nr, pc - nc)
                if delta in dirs:
                    next_back = dirs.index(delta)
                else:
                    next_back = new_back

                state = (nr, nc, next_back)
                if nr == start_r and nc == start_c and state in visited_states:
                    found_next = False
                    break
                if state in visited_states:
                    found_next = False
                    break
                visited_states.add(state)
                r, c, back_dir = nr, nc, next_back
                if (r - 1, c - 1) != boundary[-1]:
                    boundary.append((r - 1, c - 1))
                found_next = True
                break
        if not found_next:
            break

    if len(boundary) < 3:
        return [[0, 0], [w, 0], [w, h], [0, h]]

    if len(boundary) > max_points:
        idxs = np.linspace(0, len(boundary) - 1, num=max_points, dtype=int)
        boundary = [boundary[i] for i in idxs]

    return [[int(cx), int(ry)] for ry, cx in boundary]


def extract_segmented_components(
    mask_orig: np.ndarray,
    prob_orig: Optional[np.ndarray] = None,
    panoramic_context: Optional[Dict[str, Any]] = None,
    max_polygon_points: int = 64,
) -> List[Dict[str, Any]]:
    """
    Extract 8-connected components on the reprojected original-resolution binary mask.
    Returns bounding boxes, polygons, centroids, areas, and optional panoramic coordinates.
    """
    if mask_orig.ndim != 2:
        raise ValueError(f"mask_orig must be 2D, got shape {mask_orig.shape}")

    orig_h, orig_w = mask_orig.shape
    structure = np.ones((3, 3), dtype=np.int32)
    labeled, num_features = ndimage.label(mask_orig > 0, structure=structure)
    if num_features == 0:
        return []

    slices = ndimage.find_objects(labeled)
    raw_components: List[Dict[str, Any]] = []

    for label_idx in range(1, num_features + 1):
        sl = slices[label_idx - 1]
        if sl is None:
            continue
        sy, sx = sl
        y1, y2 = int(sy.start), int(sy.stop)
        x1, x2 = int(sx.start), int(sx.stop)
        submask = (labeled[sy, sx] == label_idx)
        area_px = int(np.sum(submask))
        if area_px <= 0:
            continue

        ys_loc, xs_loc = np.where(submask)
        centroid_x = float(x1 + np.mean(xs_loc))
        centroid_y = float(y1 + np.mean(ys_loc))

        local_poly = _moore_neighbor_contour(submask, max_points=max_polygon_points)
        polygon_xy = [[round(float(x1 + px), 2), round(float(y1 + py), 2)] for px, py in local_poly]
        polygon_norm = [
            [round(px / float(orig_w), 6), round(py / float(orig_h), 6)] for px, py in polygon_xy
        ]

        comp: Dict[str, Any] = {
            "component_id": 0,  # Assigned after sorting by descending area
            "area_px": area_px,
            "area_ratio": round(float(area_px) / float(orig_w * orig_h), 6),
            "bbox_xyxy": [x1, y1, x2, y2],
            "bbox_xywh": [x1, y1, x2 - x1, y2 - y1],
            "bbox_normalized_xyxy": [
                round(x1 / float(orig_w), 6),
                round(y1 / float(orig_h), 6),
                round(x2 / float(orig_w), 6),
                round(y2 / float(orig_h), 6),
            ],
            "centroid_xy": [round(centroid_x, 2), round(centroid_y, 2)],
            "polygon_xy": polygon_xy,
            "polygon_normalized_xy": polygon_norm,
        }

        if prob_orig is not None:
            subprob = prob_orig[sy, sx][submask]
            comp["mean_probability_raw"] = round(float(np.mean(subprob)), 6)
            comp["max_probability_raw"] = round(float(np.max(subprob)), 6)

        if panoramic_context is not None:
            pano_w = panoramic_context["panoramic_width"]
            pano_h = panoramic_context["panoramic_height"]
            px1, py1 = reproject_xy_to_panoramic(x1, y1, orig_w, orig_h, panoramic_context)
            px2, py2 = reproject_xy_to_panoramic(x2, y2, orig_w, orig_h, panoramic_context)
            pcx, pcy = reproject_xy_to_panoramic(centroid_x, centroid_y, orig_w, orig_h, panoramic_context)
            pano_poly = [
                [round(vx, 2), round(vy, 2)]
                for vx, vy in (
                    reproject_xy_to_panoramic(pt[0], pt[1], orig_w, orig_h, panoramic_context)
                    for pt in polygon_xy
                )
            ]
            ox1, oy1, ox2, oy2 = panoramic_context["roi_bbox_xyxy"]
            scale_area = ((ox2 - ox1) / float(orig_w)) * ((oy2 - oy1) / float(orig_h))
            comp["panoramic_coordinates"] = {
                "panoramic_width": pano_w,
                "panoramic_height": pano_h,
                "bbox_xyxy": [round(px1, 2), round(py1, 2), round(px2, 2), round(py2, 2)],
                "bbox_normalized_xyxy": [
                    round(px1 / float(pano_w), 6),
                    round(py1 / float(pano_h), 6),
                    round(px2 / float(pano_w), 6),
                    round(py2 / float(pano_h), 6),
                ],
                "centroid_xy": [round(pcx, 2), round(pcy, 2)],
                "polygon_xy": pano_poly,
                "estimated_area_px": round(float(area_px) * scale_area, 2),
            }

        raw_components.append(comp)

    raw_components.sort(key=lambda item: item["area_px"], reverse=True)
    for idx, comp in enumerate(raw_components, start=1):
        comp["component_id"] = idx
    return raw_components


def encode_binary_mask_rle(mask_u8: np.ndarray) -> Dict[str, Any]:
    """Encode 2D {0, 1} binary mask as row-major Run-Length Encoding starting with background (0)."""
    flat = (mask_u8.reshape(-1) > 0).astype(np.uint8)
    h, w = mask_u8.shape
    if flat.size == 0:
        return {"size_hw": [int(h), int(w)], "order": "row_major_start_zero", "counts": []}

    changes = np.nonzero(flat[1:] != flat[:-1])[0] + 1
    starts = np.concatenate(([0], changes))
    ends = np.concatenate((changes, [flat.size]))
    lengths = (ends - starts).tolist()
    if int(flat[0]) == 1:
        lengths = [0] + lengths
    return {
        "size_hw": [int(h), int(w)],
        "order": "row_major_start_zero",
        "counts": [int(v) for v in lengths],
    }


def decode_binary_mask_rle(rle: Dict[str, Any]) -> np.ndarray:
    """Decode row-major RLE back into 2D {0, 1} uint8 binary mask."""
    h, w = [int(v) for v in rle["size_hw"]]
    counts = [int(v) for v in rle["counts"]]
    out = np.zeros(h * w, dtype=np.uint8)
    pos = 0
    val = 0
    for c in counts:
        if c > 0 and val == 1:
            out[pos : pos + c] = 1
        pos += c
        val = 1 - val
    return out.reshape((h, w))


def encode_mask_png_base64(mask_u8: np.ndarray) -> str:
    """Encode binary {0, 1} mask as lossless PNG base64 string (0 and 255 grayscale)."""
    buf = io.BytesIO()
    Image.fromarray((mask_u8 > 0).astype(np.uint8) * 255, mode="L").save(buf, format="PNG")
    return base64.b64encode(buf.getvalue()).decode("ascii")
