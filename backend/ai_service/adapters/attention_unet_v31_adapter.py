"""
backend/ai_service/adapters/attention_unet_v31_adapter.py
Adaptador de integración versionado para Attention U-Net V31 (EXP3.2 SEED42 Epoch 57).
Garantías contractuales y científicas:
- Llama estrictamente al adaptador oficial process_request(payload) (sin load_model() inventado).
- Bloquea threshold=0.50 del lado del servidor (prohíbe modificaciones externas).
- Ejecuta únicamente en FP32 sin AMP.
- Construye ROIs trazables desde detecciones panorámicas con panoramic_context íntegro
  para que la única inversa de letterbox y reproyección ocurra dentro del adaptador oficial.
"""

from __future__ import annotations

import base64
import hashlib
import io
import sys
import threading
from pathlib import Path
from typing import Any, Dict, Optional, Tuple

import numpy as np
import torch
from PIL import Image

from provider_registry import OFFICIAL_SPECS

_PKG_ROOT = OFFICIAL_SPECS["attention_unet"].package_root
LOCKED_THRESHOLD = 0.50

if str(_PKG_ROOT) not in sys.path:
    sys.path.insert(0, str(_PKG_ROOT))


def _import_official_attention_adapter():
    pkg_str = str(_PKG_ROOT)
    if pkg_str in sys.path:
        sys.path.remove(pkg_str)
    sys.path.insert(0, pkg_str)
    from integration.adapter import AttentionUNetIntegrationAdapter  # type: ignore
    return AttentionUNetIntegrationAdapter


class IntegratedAttentionUNetV31Adapter:
    """Wrapper thread-safe FP32 para Attention U-Net V31 EXP3.2 SEED42."""

    def __init__(self, device: str = "auto") -> None:
        self.spec = OFFICIAL_SPECS["attention_unet"]
        self._lock = threading.Lock()
        AttentionUNetIntegrationAdapter = _import_official_attention_adapter()
        resolved = "cuda:0" if str(device).startswith("cuda") and torch.cuda.is_available() else (
            "auto" if device == "auto" else "cpu"
        )
        self.native = AttentionUNetIntegrationAdapter(
            checkpoint_path=str(self.spec.checkpoint_path),
            config_path=str(self.spec.package_root / "config" / "model_config.json"),
            device=resolved,
            verify_sha256=True,
            validate_output=True,
        )
        self.device_executed = str(self.native.predictor.device)

    @staticmethod
    def build_focal_lesion_roi(
        rgb_image: np.ndarray,
        caries_box_xyxy: Tuple[float, float, float, float],
        caries_id: str,
        associated_fdi: Optional[str] = None,
        context_expansion: float = 1.6,
        min_side_px: int = 96,
    ) -> Dict[str, Any]:
        """
        Prepara un recorte cuadrado focal en escala de grises 'L' centrado en la sospecha
        de caries dentro del lienzo panorámico sin deformación de aspecto ni ajustes post-hoc.
        """
        img_h, img_w = rgb_image.shape[:2]
        x1, y1, x2, y2 = [float(v) for v in caries_box_xyxy]
        cw = max(1.0, x2 - x1)
        ch = max(1.0, y2 - y1)
        ccx = (x1 + x2) / 2.0
        ccy = (y1 + y2) / 2.0

        side = max(float(min_side_px), max(cw, ch) * float(context_expansion))
        side = min(side, float(max(img_w, img_h)))
        half = side / 2.0

        fx1 = max(0, int(round(ccx - half)))
        fy1 = max(0, int(round(ccy - half)))
        fx2 = min(img_w, int(round(ccx + half)))
        fy2 = min(img_h, int(round(ccy + half)))
        if fx2 <= fx1:
            fx2 = min(img_w, fx1 + 1)
        if fy2 <= fy1:
            fy2 = min(img_h, fy1 + 1)

        roi_rgb = rgb_image[fy1:fy2, fx1:fx2]
        roi_gray_pil = Image.fromarray(np.ascontiguousarray(roi_rgb, dtype=np.uint8), mode="RGB").convert("L")
        png_buf = io.BytesIO()
        roi_gray_pil.save(png_buf, format="PNG")
        roi_png_bytes = png_buf.getvalue()
        roi_sha256 = hashlib.sha256(roi_png_bytes).hexdigest()

        return {
            "roi_id": f"roi_{caries_id}",
            "caries_id": caries_id,
            "associated_fdi": associated_fdi,
            "source_pipeline": "YOLO11_CARIES_FOCAL_ROI",
            "roi_type": "focal_lesion_square_crop",
            "roi_bbox_xyxy": [fx1, fy1, fx2, fy2],
            "roi_width": fx2 - fx1,
            "roi_height": fy2 - fy1,
            "roi_sha256": roi_sha256,
            "roi_png_base64": base64.b64encode(roi_png_bytes).decode("ascii"),
            "panoramic_context": {
                "panoramic_width": int(img_w),
                "panoramic_height": int(img_h),
                "roi_bbox_xyxy": [fx1, fy1, fx2, fy2],
                "source_model": "YOLO11-Caries",
                "tooth_id": associated_fdi,
                "roi_id": f"roi_{caries_id}",
            },
        }

    def segment_caries_roi(
        self,
        roi_bundle: Dict[str, Any],
        request_id: str,
        image_id: str,
        requested_threshold: Optional[float] = None,
    ) -> Dict[str, Any]:
        """
        Ejecuta segmentación binaria FP32 bloqueada en threshold=0.50 y retorna respuesta
        validada por output_schema.json de Attention U-Net V31.
        """
        if requested_threshold is not None and abs(float(requested_threshold) - LOCKED_THRESHOLD) > 1e-9:
            raise ValueError(
                f"Política Attention U-Net V31: el umbral está bloqueado en {LOCKED_THRESHOLD}; "
                f"no se permite modificarlo a {requested_threshold}."
            )

        payload = {
            "request_id": request_id,
            "image_id": image_id,
            "image_base64": roi_bundle["roi_png_base64"],
            "panoramic_context": roi_bundle["panoramic_context"],
            "options": {
                "threshold": LOCKED_THRESHOLD,
                "return_prob_map": False,
                "include_mask_rle": True,
                "include_mask_png_base64": False,
                "max_polygon_points": 64,
            },
        }

        device_type = "cuda" if self.device_executed.startswith("cuda") else "cpu"
        with self._lock:
            with torch.amp.autocast(device_type=device_type, enabled=False):
                return self.native.process_request(payload)

    def unload(self) -> None:
        with self._lock:
            self.native.unload()
