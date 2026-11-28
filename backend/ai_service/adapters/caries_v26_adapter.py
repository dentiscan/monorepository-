"""
backend/ai_service/adapters/caries_v26_adapter.py
Adaptador de integración versionado para YOLO11-Caries V26.1 (VERSION_FINAL_A0_20261121).
Respeta conversión única RGB -> BGR interna (prohíbe doble inversión), punto canonical
(conf=0.30, iou=0.45, imgsz=1024) y diferenciación de respuesta vacía sin falso negativo clínico.
"""

from __future__ import annotations

import sys
import threading
from typing import Any, Dict, Optional, Union

import numpy as np
from PIL import Image

from adapters.loader_utils import load_isolated_package_module
from provider_registry import OFFICIAL_SPECS

_PKG_ROOT = OFFICIAL_SPECS["caries"].package_root
_caries_mod = load_isolated_package_module(
    "_dentiscan_official_caries_v26",
    _PKG_ROOT / "adaptador",
    ["caries_adapter"],
    "caries_adapter",
)
CariesInferenceAdapter = _caries_mod.CariesInferenceAdapter


class IntegratedCariesV26Adapter:
    """Wrapper seguro para YOLO11-Caries V26.1."""

    def __init__(self, device: str = "cpu") -> None:
        self.spec = OFFICIAL_SPECS["caries"]
        self.device = "cuda:0" if str(device).startswith("cuda") else "cpu"
        self._lock = threading.Lock()
        self.native = CariesInferenceAdapter(
            model_path=self.spec.checkpoint_path,
            device=self.device,
            verify_integrity=True,
        )

    def predict_raster(
        self,
        rgb_image: Union[np.ndarray, Image.Image, bytes],
        operating_point: str = "canonical",
        confidence_threshold: Optional[float] = None,
        nms_iou_threshold: Optional[float] = None,
        request_id: Optional[str] = None,
    ) -> Dict[str, Any]:
        """
        Ejecuta detección primaria de sospechas de caries sobre RGB uint8.
        Nota: caries_adapter.py espera ndarray RGB y realiza internamente RGB->BGR una sola vez.
        """
        if isinstance(rgb_image, np.ndarray):
            if rgb_image.dtype == np.uint16:
                arr = rgb_image
            else:
                arr = np.ascontiguousarray(rgb_image, dtype=np.uint8)
            inp: Any = arr
        else:
            inp = rgb_image

        with self._lock:
            return self.native.predict(
                image_input=inp,
                operating_point=operating_point,
                confidence_threshold=confidence_threshold,
                nms_iou_threshold=nms_iou_threshold,
                request_id=request_id,
            )
