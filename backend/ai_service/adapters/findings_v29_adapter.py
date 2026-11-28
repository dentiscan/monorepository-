"""
backend/ai_service/adapters/findings_v29_adapter.py
Adaptador de integración versionado para YOLO11-Findings V29 A2 (35 clases).
Preserva intacto el contrato nativo v1.1.0 (incluyendo implementation_status nativo),
serializa llamadas concurrentes por instancia, garantiza limpieza fail-closed en CUDA
y expone metadatos en español de las 35 clases sin alterar canonical class_name.
"""

from __future__ import annotations

import gc
import json
import sys
import threading
from pathlib import Path
from typing import Any, Dict, Optional, Union

import numpy as np
import torch
from PIL import Image

from adapters.loader_utils import load_isolated_package_module
from provider_registry import OFFICIAL_SPECS

_PKG_ROOT = OFFICIAL_SPECS["findings"].package_root
_findings_mod = load_isolated_package_module(
    "_dentiscan_official_findings_v29",
    _PKG_ROOT / "adaptador",
    ["schema_validator", "adaptador_yolo11_findings"],
    "adaptador_yolo11_findings",
)
YOLO11FindingsAdapter = _findings_mod.YOLO11FindingsAdapter

NON_TOOTH_ANATOMICAL_GROUP = "anatomical_structure"


class IntegratedFindingsV29Adapter:
    """Wrapper seguro para YOLO11-Findings V29 A2 en DentiScan."""

    def __init__(self, device: str = "cpu") -> None:
        self.spec = OFFICIAL_SPECS["findings"]
        self.device = "cuda:0" if str(device).startswith("cuda") else "cpu"
        self._lock = threading.Lock()
        self.native = YOLO11FindingsAdapter(
            package_root=self.spec.package_root,
            device=self.device,
            auto_load=True,
        )
        self.spanish_catalog = self._load_spanish_catalog()

    def _load_spanish_catalog(self) -> Dict[str, Dict[str, Any]]:
        path = self.spec.package_root / "configuracion" / "etiquetas_es_referencia.json"
        if not path.is_file():
            return {}
        data = json.loads(path.read_text(encoding="utf-8"))
        return data.get("labels_by_class_id", {})

    def translate_class(self, class_id: int, canonical_name: str) -> Dict[str, Any]:
        entry = self.spanish_catalog.get(str(class_id), {})
        semantic_group = entry.get("semantic_group", "clinical_finding")
        display_es = entry.get("display_name_es") or canonical_name
        return {
            "class_id": class_id,
            "canonical_class_name": canonical_name,
            "display_name_es": display_es,
            "semantic_group": semantic_group,
            "tooth_association_applicable": semantic_group != NON_TOOTH_ANATOMICAL_GROUP,
        }

    def predict_raster(
        self,
        image_source: Union[np.ndarray, Image.Image, bytes],
        image_id: str,
        confidence_threshold: Optional[float] = None,
        iou_nms: Optional[float] = None,
        imgsz: Optional[int] = None,
        max_det: Optional[int] = None,
        half: Optional[bool] = None,
    ) -> Dict[str, Any]:
        """Ejecuta inferencia thread-safe respetando defaults V29 A2 y contrato v1.1.0."""
        effective_half = bool(half) if half is not None else False
        with self._lock:
            return self.native.predict(
                image_source=image_source,
                image_id=image_id,
                confidence_threshold=confidence_threshold,
                iou_nms=iou_nms,
                imgsz=imgsz,
                max_det=max_det,
                half=effective_half,
                device=self.device,
            )

    def unload_fail_closed(self) -> Dict[str, Any]:
        """Libera recursos y caches CUDA garantizando estado limpio aun ante errores."""
        with self._lock:
            err: Optional[str] = None
            result: Dict[str, Any] = {}
            try:
                result = self.native.unload()
            except Exception as exc:
                err = str(exc)
                try:
                    self.native._model = None  # noqa: SLF001 - fail-closed ref cleanup
                except Exception:
                    pass
                gc.collect()
                if self.device.startswith("cuda") and torch.cuda.is_available():
                    try:
                        torch.cuda.synchronize()
                    except Exception:
                        pass
                    try:
                        torch.cuda.empty_cache()
                        torch.cuda.ipc_collect()
                    except Exception:
                        pass
            if err is not None:
                result["unload_warning"] = err
                result["fail_closed_cleanup"] = True
            return result
