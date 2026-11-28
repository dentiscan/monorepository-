"""
backend/ai_service/adapters/tooth_v12_adapter.py
Adaptador de integración versionado para YOLO11-Tooth V12 (V12_A0_20261119).
Envuelve el paquete congelado e incorpora las correcciones de contrato V12:
- Rechazo completo de detección ante vértices no finitos (NaN/Inf).
- Tolerancia estricta de límites OOB respecto a geometric_tolerance_px.
- Conteo exacto de discarded_detections_count al reemplazar duplicados FDI.
- Puente seguro por archivo temporal con limpieza garantizada para rasters en memoria.
"""

from __future__ import annotations

import math
import os
import sys
import tempfile
import threading
import time
from pathlib import Path
from typing import Any, Dict, Optional

import jsonschema
import numpy as np
from PIL import Image

from adapters.loader_utils import load_isolated_package_module
from provider_registry import OFFICIAL_SPECS

_PKG_ROOT = OFFICIAL_SPECS["tooth"].package_root
_tooth_mod = load_isolated_package_module(
    "_dentiscan_official_tooth_v12",
    _PKG_ROOT / "adaptador",
    ["ADAPTADOR_INFERENCIA_V12"],
    "ADAPTADOR_INFERENCIA_V12",
)

DEFAULT_TOLERANCE_PX = _tooth_mod.DEFAULT_TOLERANCE_PX
DentiScanToothAdapterV12 = _tooth_mod.DentiScanToothAdapterV12
FDI_ANATOMICAL_DESCRIPTIONS = _tooth_mod.FDI_ANATOMICAL_DESCRIPTIONS
VALID_FDI_CODES = _tooth_mod.VALID_FDI_CODES
calcular_area_poligono_shoelace = _tooth_mod.calcular_area_poligono_shoelace
verificar_consistencia_bbox_poligono = _tooth_mod.verificar_consistencia_bbox_poligono


class IntegratedToothV12Adapter:
    """Wrapper thread-safe y fail-closed para YOLO11-Tooth V12 en DentiScan."""

    def __init__(
        self,
        device: str = "cpu",
        session_secret: Optional[bytes] = None,
    ) -> None:
        self.spec = OFFICIAL_SPECS["tooth"]
        self.device = device
        self._lock = threading.Lock()
        schema_path = self.spec.package_root / "adaptador" / "CONTRATO_INFERENCIA_V12.json"
        self.native = DentiScanToothAdapterV12(
            checkpoint_path=self.spec.checkpoint_path,
            expected_sha256=self.spec.expected_sha256,
            schema_path=schema_path,
            session_secret=session_secret,
        )

    def segment_teeth_file(
        self,
        image_path: str | Path,
        conf_threshold: float = 0.25,
        orientation: str = "unknown",
        geometric_tolerance_px: float = DEFAULT_TOLERANCE_PX,
        device: Optional[str] = None,
    ) -> Dict[str, Any]:
        """Ejecuta inferencia Tooth V12 sobre un archivo autorizado aplicando reglas corregidas."""
        if not (0.0 <= conf_threshold <= 1.0):
            raise ValueError(f"conf_threshold fuera de rango [0, 1]: {conf_threshold}")
        if orientation not in ("unknown", "standard_radiographic"):
            raise ValueError(f"Orientación inválida: {orientation}")

        img_p = Path(image_path).resolve()
        if not img_p.is_file():
            raise FileNotFoundError(f"Imagen no encontrada: {img_p}")

        target_device = device or self.device
        self.native.check_exif_orientation(img_p)
        im_bytes = img_p.read_bytes()
        pseudonym = self.native.generate_image_id(im_bytes)

        with Image.open(img_p) as pil_img:
            pil_w, pil_h = pil_img.size
        if pil_w <= 0 or pil_h <= 0:
            raise ValueError(f"Dimensiones inválidas: {pil_w}x{pil_h}")

        with self._lock:
            t0 = time.perf_counter()
            results = self.native.model.predict(
                source=str(img_p),
                conf=conf_threshold,
                imgsz=640,
                device=target_device,
                verbose=False,
            )
            elapsed_ms = (time.perf_counter() - t0) * 1000.0

        raw_detections = []
        discarded_count = 0

        if results and len(results) > 0:
            res = results[0]
            orig_shape = getattr(res, "orig_shape", None)
            if orig_shape is not None:
                u_h, u_w = int(orig_shape[0]), int(orig_shape[1])
                if u_w != pil_w or u_h != pil_h:
                    raise ValueError(
                        f"Desalineación PIL ({pil_w}x{pil_h}) vs orig_shape ({u_w}x{u_h})"
                    )

            boxes = res.boxes
            masks = res.masks
            if boxes is not None and len(boxes) > 0 and masks is not None:
                xyxy_boxes = boxes.xyxy.cpu().numpy()
                confs = boxes.conf.cpu().numpy()
                classes = boxes.cls.cpu().numpy().astype(int)
                polygons = masks.xy

                for i in range(len(boxes)):
                    cls_idx = int(classes[i])
                    fdi_code = str(self.native.class_names.get(cls_idx, ""))
                    if fdi_code not in VALID_FDI_CODES:
                        discarded_count += 1
                        continue

                    conf = float(confs[i])
                    box = xyxy_boxes[i]
                    poly = polygons[i] if (polygons is not None and i < len(polygons)) else None

                    if not all(math.isfinite(float(c)) for c in box[:4]):
                        discarded_count += 1
                        continue

                    x_min, y_min, x_max, y_max = (float(box[0]), float(box[1]), float(box[2]), float(box[3]))
                    if x_min >= x_max or y_min >= y_max:
                        discarded_count += 1
                        continue

                    # Corrección V12: rechazar cajas que excedan geometric_tolerance_px fuera del lienzo
                    if (
                        x_min < -geometric_tolerance_px
                        or y_min < -geometric_tolerance_px
                        or x_max > float(pil_w) + geometric_tolerance_px
                        or y_max > float(pil_h) + geometric_tolerance_px
                    ):
                        discarded_count += 1
                        continue

                    x_min = max(0.0, min(float(pil_w), x_min))
                    y_min = max(0.0, min(float(pil_h), y_min))
                    x_max = max(0.0, min(float(pil_w), x_max))
                    y_max = max(0.0, min(float(pil_h), y_max))
                    if x_min >= x_max or y_min >= y_max:
                        discarded_count += 1
                        continue

                    if poly is None or len(poly) < 3:
                        discarded_count += 1
                        continue

                    # Corrección V12: cualquier vértice malformado o no finito invalida la detección completa
                    valid_vertices = []
                    poly_invalid = False
                    for pt in poly:
                        if len(pt) < 2:
                            poly_invalid = True
                            break
                        px, py = float(pt[0]), float(pt[1])
                        if not (math.isfinite(px) and math.isfinite(py)):
                            poly_invalid = True
                            break
                        if (
                            px < -geometric_tolerance_px
                            or py < -geometric_tolerance_px
                            or px > float(pil_w) + geometric_tolerance_px
                            or py > float(pil_h) + geometric_tolerance_px
                        ):
                            poly_invalid = True
                            break
                        px_c = max(0.0, min(float(pil_w), px))
                        py_c = max(0.0, min(float(pil_h), py))
                        valid_vertices.append([round(px_c, 2), round(py_c, 2)])

                    if poly_invalid:
                        discarded_count += 1
                        continue

                    distinct_vertices = {(v[0], v[1]) for v in valid_vertices}
                    if len(distinct_vertices) < 3:
                        discarded_count += 1
                        continue

                    poly_area = calcular_area_poligono_shoelace(valid_vertices)
                    if poly_area <= 0.0:
                        discarded_count += 1
                        continue

                    bbox_dict = {
                        "x_min": round(x_min, 2),
                        "y_min": round(y_min, 2),
                        "x_max": round(x_max, 2),
                        "y_max": round(y_max, 2),
                    }
                    if not verificar_consistencia_bbox_poligono(
                        bbox_dict, valid_vertices, margen_tol_px=geometric_tolerance_px
                    ):
                        discarded_count += 1
                        continue

                    quadrant = int(fdi_code[0])
                    if not (1 <= quadrant <= 4):
                        discarded_count += 1
                        continue

                    raw_detections.append(
                        {
                            "fdi_code": fdi_code,
                            "fdi_quadrant": quadrant,
                            "anatomical_description": FDI_ANATOMICAL_DESCRIPTIONS.get(
                                fdi_code, f"diente FDI {fdi_code}"
                            ),
                            "confidence": round(conf, 4),
                            "bounding_box_px": bbox_dict,
                            "polygon_contour_px": valid_vertices,
                            "polygon_area_px2": round(poly_area, 2),
                            "bbox_polygon_consistent": True,
                            "fdi_quadrant_consistent": True,
                        }
                    )

        duplicate_found = False
        dedup_map: Dict[str, Dict[str, Any]] = {}
        for det in raw_detections:
            code = det["fdi_code"]
            if code in dedup_map:
                duplicate_found = True
                # Corrección V12: tanto el reemplazo como el rechazo descartan una instancia duplicada
                discarded_count += 1
                if det["confidence"] > dedup_map[code]["confidence"]:
                    dedup_map[code] = det
            else:
                dedup_map[code] = det

        teeth_detections = sorted(dedup_map.values(), key=lambda d: int(d["fdi_code"]))
        for idx, d in enumerate(teeth_detections):
            d["instance_id"] = idx + 1

        response = {
            "metadata": {
                "model_name": self.native.model_name,
                "model_version": self.native.model_version,
                "model_sha256": self.native.sha256,
                "image_id": pseudonym,
                "image_width_px": int(pil_w),
                "image_height_px": int(pil_h),
                "coordinate_units": "original_image_pixels",
                "orientation": orientation,
                "clinical_scope": "panoramic_dental_segmentation",
                "periapical_compatibility_certified": False,
                "bitewing_compatibility_certified": False,
                "patient_independence_certified": False,
                "device_used": str(target_device),
                "inference_time_ms": round(elapsed_ms, 2),
                "total_teeth_detected": len(teeth_detections),
                "discarded_detections_count": int(discarded_count),
                "geometric_tolerance_px": float(geometric_tolerance_px),
                "duplicate_teeth_found": bool(duplicate_found),
            },
            "teeth_detections": teeth_detections,
        }

        try:
            self.native.validator.validate(response)
        except jsonschema.ValidationError as ve:
            raise ValueError(f"Contrato Tooth V12 inválido: {ve.message}") from ve

        return response

    def predict_raster(
        self,
        rgb_image: np.ndarray,
        conf_threshold: float = 0.25,
        orientation: str = "unknown",
        geometric_tolerance_px: float = DEFAULT_TOLERANCE_PX,
    ) -> Dict[str, Any]:
        """Ejecuta Tooth V12 desde un raster RGB uint8 usando un PNG temporal seguro."""
        pil = Image.fromarray(rgb_image.astype(np.uint8), mode="RGB")
        tmp_path: Optional[str] = None
        try:
            with tempfile.NamedTemporaryFile(delete=False, suffix=".png") as tmp:
                tmp_path = tmp.name
            pil.save(tmp_path, format="PNG")
            return self.segment_teeth_file(
                image_path=tmp_path,
                conf_threshold=conf_threshold,
                orientation=orientation,
                geometric_tolerance_px=geometric_tolerance_px,
                device=self.device,
            )
        finally:
            if tmp_path:
                try:
                    os.unlink(tmp_path)
                except OSError:
                    pass
