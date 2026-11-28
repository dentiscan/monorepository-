"""
backend/ai_service/orchestrator_v2.py
Orquestador coordinado v2 de los 5 modelos de Deep Learning para radiografía panorámica:
1. YOLO11-Tooth V12 (segmentación + 32 FDI)
2. YOLO11-Findings V29 A2 (segmentación de 35 hallazgos complementarios)
3. YOLO11-Caries V26.1 A0 (detección focal primaria 'suspected_caries')
4. Attention U-Net V31 EXP3.2 SEED42 (segmentación binaria FP32 threshold=0.50 en ROI)
5. EfficientNet-B0 A3.2 Exp C (compuerta Fail-Closed / BLOCKED_PROVENANCE en panorámica)

Incluye soporte explícito de rollback granular por componente hacia los modelos
legacy provisionales (IA/DENTISCAN_AI_HANDOFF_LAPTOP_TO_PC_v1).
"""

from __future__ import annotations

import hashlib
import io
import os
import sys
import tempfile
import threading
import time
import uuid
from datetime import datetime, timezone
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple, Union

import cv2
import numpy as np
import torch
from PIL import Image, ImageOps

from adapters.attention_unet_v31_adapter import IntegratedAttentionUNetV31Adapter, LOCKED_THRESHOLD
from adapters.caries_v26_adapter import IntegratedCariesV26Adapter
from adapters.efficientnet_b0_adapter import IntegratedEfficientNetB0Adapter
from adapters.findings_v29_adapter import IntegratedFindingsV29Adapter
from adapters.tooth_v12_adapter import IntegratedToothV12Adapter
from experimental.anatomical_priority_v6 import (
    compute_anatomical_priority_for_caries,
    resolve_catalog_entry,
    verify_panoramic_arch_orientation,
)
from experimental.mask_restriction_v6 import restrict_caries_mask_to_tooth
from experimental.multiscale_caries_v6 import ORIGIN_GLOBAL_ONLY
from provider_registry import (
    AI_SERVICE_DIR,
    LEGACY_SPECS,
    OFFICIAL_SPECS,
    PROJECT_ROOT,
    resolve_provider_selection,
    verify_checkpoint_integrity,
)

AI_PKG_ROOT = PROJECT_ROOT / "IA" / "DENTISCAN_AI_HANDOFF_LAPTOP_TO_PC_v1"
PANORAMIC_LEGACY_DIR = AI_PKG_ROOT / "inference" / "panoramic"
if str(PANORAMIC_LEGACY_DIR) not in sys.path:
    sys.path.insert(0, str(PANORAMIC_LEGACY_DIR))

from tooth_association import ToothLesionAssociationService  # type: ignore


def _utc_iso() -> str:
    return datetime.now(timezone.utc).isoformat()


def _compute_box_iou(a: Tuple[float, float, float, float], b: Tuple[float, float, float, float]) -> float:
    x1 = max(a[0], b[0])
    y1 = max(a[1], b[1])
    x2 = min(a[2], b[2])
    y2 = min(a[3], b[3])
    inter = max(0.0, x2 - x1) * max(0.0, y2 - y1)
    if inter <= 0.0:
        return 0.0
    area_a = max(0.0, a[2] - a[0]) * max(0.0, a[3] - a[1])
    area_b = max(0.0, b[2] - b[0]) * max(0.0, b[3] - b[1])
    denom = area_a + area_b - inter
    return inter / denom if denom > 0.0 else 0.0


def _compute_iol(inner: Tuple[float, float, float, float], outer: Tuple[float, float, float, float]) -> float:
    x1 = max(inner[0], outer[0])
    y1 = max(inner[1], outer[1])
    x2 = min(inner[2], outer[2])
    y2 = min(inner[3], outer[3])
    inter = max(0.0, x2 - x1) * max(0.0, y2 - y1)
    area_inner = max(0.0, inner[2] - inner[0]) * max(0.0, inner[3] - inner[1])
    return inter / area_inner if area_inner > 0.0 else 0.0


def _norm_box(box: List[float] | Tuple[float, float, float, float], w: int, h: int) -> Dict[str, float]:
    fw = float(max(1, w))
    fh = float(max(1, h))
    return {
        "x1_norm": round(max(0.0, min(1.0, float(box[0]) / fw)), 6),
        "y1_norm": round(max(0.0, min(1.0, float(box[1]) / fh)), 6),
        "x2_norm": round(max(0.0, min(1.0, float(box[2]) / fw)), 6),
        "y2_norm": round(max(0.0, min(1.0, float(box[3]) / fh)), 6),
    }


def _decode_canonical_raster(
    image_input: Union[str, Path, bytes, np.ndarray, Image.Image],
) -> Dict[str, Any]:
    """
    Decodifica la radiografía una única vez a espacio RGB uint8 canónico sin alteración
    de lateralidad. Registra EXIF orientation y política fotométrica para 8/16 bits.
    """
    exif_orientation = 1
    photometric_policy = "uint8_direct_srgb_neutral"
    source_bit_depth = 8

    if isinstance(image_input, (str, Path)):
        p = Path(image_input)
        if not p.is_file():
            raise FileNotFoundError(f"Archivo de radiografía no encontrado: {p}")
        raw_bytes = p.read_bytes()
        suffix = p.suffix.lower()
        if suffix == ".dcm":
            import pydicom

            ds = pydicom.dcmread(str(p))
            arr = ds.pixel_array.astype(np.float64)
            source_bit_depth = int(getattr(ds, "BitsStored", 16) or 16)
            photometric_policy = f"dicom_{source_bit_depth}bit_minmax_to_uint8"
            arr_u8 = ((arr - arr.min()) / (arr.max() - arr.min() + 1e-8) * 255.0).clip(0, 255).astype(np.uint8)
            rgb = np.stack([arr_u8, arr_u8, arr_u8], axis=-1)
        else:
            return _decode_canonical_raster(raw_bytes)
    elif isinstance(image_input, (bytes, bytearray)):
        raw_bytes = bytes(image_input)
        if raw_bytes[:4] == b"DICM" or (len(raw_bytes) > 132 and raw_bytes[128:132] == b"DICM"):
            import pydicom

            ds = pydicom.dcmread(io.BytesIO(raw_bytes))
            arr = ds.pixel_array.astype(np.float64)
            source_bit_depth = int(getattr(ds, "BitsStored", 16) or 16)
            photometric_policy = f"dicom_{source_bit_depth}bit_minmax_to_uint8"
            arr_u8 = ((arr - arr.min()) / (arr.max() - arr.min() + 1e-8) * 255.0).clip(0, 255).astype(np.uint8)
            rgb = np.stack([arr_u8, arr_u8, arr_u8], axis=-1)
        else:
            with Image.open(io.BytesIO(raw_bytes)) as im:
                exif = im.getexif()
                if exif:
                    exif_orientation = int(exif.get(274, 1) or 1)
                if im.mode in ("I;16", "I;16B", "I;16L", "I"):
                    source_bit_depth = 16
                    photometric_policy = "tiff_png_16bit_div257_to_uint8"
                    arr16 = np.asarray(im, dtype=np.float32)
                    arr_u8 = np.clip(np.round(arr16 / 257.0), 0, 255).astype(np.uint8)
                    rgb = np.stack([arr_u8, arr_u8, arr_u8], axis=-1)
                else:
                    im_clean = ImageOps.exif_transpose(im) if exif_orientation != 1 else im
                    if exif_orientation != 1:
                        photometric_policy = f"exif_orientation_{exif_orientation}_normalized_once"
                    rgb = np.ascontiguousarray(np.asarray(im_clean.convert("RGB"), dtype=np.uint8))
    elif isinstance(image_input, Image.Image):
        exif = image_input.getexif()
        exif_orientation = int(exif.get(274, 1) or 1) if exif else 1
        im_clean = ImageOps.exif_transpose(image_input) if exif_orientation != 1 else image_input
        rgb = np.ascontiguousarray(np.asarray(im_clean.convert("RGB"), dtype=np.uint8))
        raw_bytes = rgb.tobytes()
    elif isinstance(image_input, np.ndarray):
        arr = image_input
        if arr.dtype == np.uint16:
            source_bit_depth = 16
            photometric_policy = "ndarray_uint16_div257_to_uint8"
            arr = np.clip(np.round(arr.astype(np.float32) / 257.0), 0, 255).astype(np.uint8)
        else:
            arr = np.ascontiguousarray(arr, dtype=np.uint8)
        if arr.ndim == 2:
            rgb = np.stack([arr, arr, arr], axis=-1)
        elif arr.ndim == 3 and arr.shape[2] == 3:
            rgb = arr
        elif arr.ndim == 3 and arr.shape[2] == 4:
            rgb = arr[:, :, :3]
        else:
            raise ValueError(f"Shape de imagen no compatible: {arr.shape}")
        raw_bytes = rgb.tobytes()
    else:
        raise ValueError(f"Tipo de entrada no soportado: {type(image_input).__name__}")

    h, w = rgb.shape[:2]
    if min(h, w) < 64:
        raise ValueError(f"Dimensiones insuficientes para análisis panorámico: {w}x{h}")

    png_buf = io.BytesIO()
    Image.fromarray(rgb, mode="RGB").save(png_buf, format="PNG")
    canonical_png_bytes = png_buf.getvalue()

    return {
        "rgb_uint8": rgb,
        "canonical_png_bytes": canonical_png_bytes,
        "width": int(w),
        "height": int(h),
        "reference_raster_sha256": hashlib.sha256(canonical_png_bytes).hexdigest(),
        "input_bytes_sha256": hashlib.sha256(raw_bytes).hexdigest(),
        "exif_orientation": int(exif_orientation),
        "source_bit_depth": int(source_bit_depth),
        "photometric_policy": photometric_policy,
    }


class PanoramicOrchestratorV2:
    """
    Orquestador panorámico unificado v2 con verificación de checksums,
    trazabilidad por run/modelo y rollback granular oficial <-> legacy.
    """

    def __init__(
        self,
        device: Optional[str] = None,
        provider_overrides: Optional[Dict[str, str]] = None,
    ) -> None:
        self.device = device or ("cuda:0" if torch.cuda.is_available() else "cpu")
        self.providers = resolve_provider_selection(provider_overrides)
        self.integrity_report: Dict[str, Any] = {}
        self.init_errors: Dict[str, str] = {}
        self._pipeline_lock = threading.Lock()
        self.tooth_assoc = ToothLesionAssociationService(
            min_iol_threshold=0.15,
            ambiguity_delta=0.12,
            min_tooth_conf=0.25,
        )

        # Inicializar proveedores oficiales verificados o legacy explícitamente etiquetados
        self.tooth_adapter: Any = None
        self.findings_adapter: Any = None
        self.caries_adapter: Any = None
        self.attention_adapter: Any = None
        self.efficientnet_adapter: Any = None
        self._legacy_pipeline: Any = None

        self._load_components()

    def _ensure_legacy_pipeline(self):
        if self._legacy_pipeline is None:
            from panoramic_pipeline import PanoramicRadiographPipeline  # type: ignore

            legacy_device = "cuda" if self.device.startswith("cuda") else "cpu"
            self._legacy_pipeline = PanoramicRadiographPipeline(
                models_dir=LEGACY_SPECS["tooth"].checkpoint_path.parent,
                device=legacy_device,
            )
        return self._legacy_pipeline

    def _load_components(self) -> None:
        # 1. Tooth
        mode = self.providers["tooth"]
        if mode == "official":
            chk = verify_checkpoint_integrity(OFFICIAL_SPECS["tooth"])
            self.integrity_report["tooth"] = chk
            if chk["ok"]:
                try:
                    self.tooth_adapter = IntegratedToothV12Adapter(device=self.device)
                except Exception as exc:
                    self.init_errors["tooth"] = str(exc)
            else:
                self.init_errors["tooth"] = chk["reason"]
        elif mode == "legacy":
            self.integrity_report["tooth"] = verify_checkpoint_integrity(LEGACY_SPECS["tooth"])
            try:
                self._ensure_legacy_pipeline()
            except Exception as exc:
                self.init_errors["tooth"] = str(exc)

        # 2. Findings
        mode = self.providers["findings"]
        if mode == "official":
            chk = verify_checkpoint_integrity(OFFICIAL_SPECS["findings"])
            self.integrity_report["findings"] = chk
            if chk["ok"]:
                try:
                    self.findings_adapter = IntegratedFindingsV29Adapter(device=self.device)
                except Exception as exc:
                    self.init_errors["findings"] = str(exc)
            else:
                self.init_errors["findings"] = chk["reason"]
        elif mode == "legacy":
            self.integrity_report["findings"] = verify_checkpoint_integrity(LEGACY_SPECS["findings"])
            try:
                self._ensure_legacy_pipeline()
            except Exception as exc:
                self.init_errors["findings"] = str(exc)

        # 3. Caries
        mode = self.providers["caries"]
        if mode == "official":
            chk = verify_checkpoint_integrity(OFFICIAL_SPECS["caries"])
            self.integrity_report["caries"] = chk
            if chk["ok"]:
                try:
                    self.caries_adapter = IntegratedCariesV26Adapter(device=self.device)
                except Exception as exc:
                    self.init_errors["caries"] = str(exc)
            else:
                self.init_errors["caries"] = chk["reason"]
        elif mode == "legacy":
            self.integrity_report["caries"] = verify_checkpoint_integrity(LEGACY_SPECS["caries"])
            try:
                self._ensure_legacy_pipeline()
            except Exception as exc:
                self.init_errors["caries"] = str(exc)

        # 4. Attention U-Net
        mode = self.providers["attention_unet"]
        if mode == "official":
            chk = verify_checkpoint_integrity(OFFICIAL_SPECS["attention_unet"])
            self.integrity_report["attention_unet"] = chk
            if chk["ok"]:
                try:
                    self.attention_adapter = IntegratedAttentionUNetV31Adapter(device=self.device)
                except Exception as exc:
                    self.init_errors["attention_unet"] = str(exc)
            else:
                self.init_errors["attention_unet"] = chk["reason"]
        elif mode == "legacy":
            self.integrity_report["attention_unet"] = verify_checkpoint_integrity(LEGACY_SPECS["attention_unet"])
            try:
                self._ensure_legacy_pipeline()
            except Exception as exc:
                self.init_errors["attention_unet"] = str(exc)

        # 5. EfficientNet-B0
        mode = self.providers["efficientnet_b0"]
        if mode == "official":
            chk = verify_checkpoint_integrity(OFFICIAL_SPECS["efficientnet_b0"])
            self.integrity_report["efficientnet_b0"] = chk
            if chk["ok"]:
                try:
                    self.efficientnet_adapter = IntegratedEfficientNetB0Adapter(device=self.device)
                except Exception as exc:
                    self.init_errors["efficientnet_b0"] = str(exc)
            else:
                self.init_errors["efficientnet_b0"] = chk["reason"]
        elif mode == "legacy":
            self.integrity_report["efficientnet_b0"] = verify_checkpoint_integrity(LEGACY_SPECS["efficientnet_b0"])

    def get_health_summary(self) -> Dict[str, Any]:
        """Estado auditable de salud para endpoint /health."""
        cuda_avail = torch.cuda.is_available()
        device_name = torch.cuda.get_device_name(0) if cuda_avail else "CPU"
        statuses = {}
        for comp in ("tooth", "findings", "caries", "attention_unet", "efficientnet_b0"):
            mode = self.providers[comp]
            chk = self.integrity_report.get(comp, {})
            if mode == "disabled":
                statuses[comp] = "DISABLED"
            elif comp in self.init_errors:
                statuses[comp] = f"{chk.get('status', 'UNAVAILABLE')}: {self.init_errors[comp]}"
            elif comp == "efficientnet_b0":
                statuses[comp] = f"BLOCKED_PROVENANCE ({mode}, sha_verified={chk.get('ok', False)})"
            else:
                statuses[comp] = f"READY ({mode})"

        return {
            "orchestrator_version": "2.0.0",
            "device": self.device,
            "hardware_accelerated": cuda_avail,
            "device_name": device_name,
            "providers": dict(self.providers),
            "component_statuses": statuses,
            "integrity": self.integrity_report,
        }

    def analyze(
        self,
        image_input: Union[str, Path, bytes, np.ndarray, Image.Image],
        request_id: Optional[str] = None,
        analysis_run_id: Optional[str] = None,
        patient_id: Optional[str] = None,
        radiograph_id: Optional[str] = None,
        odontologist_id: Optional[str] = None,
        conf_tooth: Optional[float] = None,
        conf_caries: Optional[float] = None,
        conf_findings: Optional[float] = None,
        iou_threshold: Optional[float] = None,
        attention_threshold: Optional[float] = None,
        enable_tooth_mask_restriction: bool = True,
        enable_anatomical_priority: bool = True,
    ) -> Dict[str, Any]:
        """Ejecuta el pipeline coordinado v2 retornando contrato versionado + metadatos por modelo."""
        t_start = time.perf_counter()
        if attention_threshold is not None and abs(float(attention_threshold) - LOCKED_THRESHOLD) > 1e-9:
            raise ValueError(
                f"No se permite modificar el umbral de Attention U-Net ({LOCKED_THRESHOLD}) desde API pública."
            )

        run_id = analysis_run_id or f"run_{uuid.uuid4().hex[:16]}"
        analysis_id = f"pano_anal_{uuid.uuid4().hex[:12]}"
        req_id = request_id or f"req_{uuid.uuid4().hex[:12]}"

        raster = _decode_canonical_raster(image_input)
        rgb_img = raster["rgb_uint8"]
        orig_w, orig_h = raster["width"], raster["height"]
        ref_sha = raster["reference_raster_sha256"]

        model_runs: List[Dict[str, Any]] = []
        raw_native_contracts: Dict[str, Any] = {}
        roi_provenance_records: List[Dict[str, Any]] = []
        warnings: List[str] = []
        timings_ms: Dict[str, float] = {}

        # ---------------- 1. YOLO11-Tooth ----------------
        teeth_list: List[Dict[str, Any]] = []
        tooth_status = "NOT_RUN"
        tooth_mode = self.providers["tooth"]
        t0 = time.perf_counter()
        mrun_tooth_id = f"mrun_tooth_{uuid.uuid4().hex[:10]}"
        tooth_started = _utc_iso()
        if tooth_mode == "disabled":
            tooth_status = "NOT_RUN"
        elif "tooth" in self.init_errors:
            tooth_status = self.integrity_report.get("tooth", {}).get("status", "UNAVAILABLE")
            if tooth_status == "VERIFIED":
                tooth_status = "UNAVAILABLE"
            warnings.append(f"Tooth ({tooth_mode}): {self.init_errors['tooth']}")
        elif tooth_mode == "official" and self.tooth_adapter is not None:
            try:
                eff_conf = 0.25 if conf_tooth is None else float(conf_tooth)
                native_tooth = self.tooth_adapter.predict_raster(
                    rgb_img, conf_threshold=eff_conf, orientation="unknown"
                )
                raw_native_contracts["tooth"] = native_tooth
                for idx, td in enumerate(native_tooth.get("teeth_detections", []), 1):
                    bb = td["bounding_box_px"]
                    box_px = [int(round(bb["x_min"])), int(round(bb["y_min"])), int(round(bb["x_max"])), int(round(bb["y_max"]))]
                    poly_px = td.get("polygon_contour_px", [])
                    poly_norm = [
                        [round(pt[0] / max(1, orig_w), 6), round(pt[1] / max(1, orig_h), 6)]
                        for pt in poly_px
                    ]
                    teeth_list.append({
                        "tooth_index": td.get("instance_id", idx),
                        "fdi": td["fdi_code"],
                        "fdi_quadrant": td["fdi_quadrant"],
                        "anatomical_description": td["anatomical_description"],
                        "confidence": td["confidence"],
                        "box": box_px,
                        "box_normalized": _norm_box(
                            [bb["x_min"], bb["y_min"], bb["x_max"], bb["y_max"]], orig_w, orig_h
                        ),
                        "polygon_pixel": poly_px,
                        "polygon_normalized": poly_norm,
                        "polygon_area_px2": td.get("polygon_area_px2", 0.0),
                        "provider_origin": "official",
                        "model_version": self.tooth_adapter.spec.version_tag,
                    })
                tooth_status = "SUCCESS" if teeth_list else "EMPTY"
            except Exception as exc:
                tooth_status = "FAILED"
                warnings.append(f"Tooth V12 falló: {exc}")
        elif tooth_mode == "legacy":
            try:
                pipe = self._ensure_legacy_pipeline()
                eff_conf = 0.25 if conf_tooth is None else float(conf_tooth)
                img_bgr = cv2.cvtColor(rgb_img, cv2.COLOR_RGB2BGR)
                raw_legacy = pipe.detect_teeth(img_bgr, orig_w, orig_h, conf=eff_conf, iou=0.45)
                raw_native_contracts["tooth_legacy"] = raw_legacy
                for idx, td in enumerate(raw_legacy, 1):
                    bx = td["box"]
                    teeth_list.append({
                        "tooth_index": idx,
                        "fdi": str(td["fdi"]),
                        "confidence": round(float(td["conf"]), 4),
                        "box": [int(v) for v in bx],
                        "box_normalized": _norm_box(bx, orig_w, orig_h),
                        "provider_origin": "legacy_provisional",
                        "model_version": LEGACY_SPECS["tooth"].version_tag,
                    })
                tooth_status = "SUCCESS" if teeth_list else "EMPTY"
            except Exception as exc:
                tooth_status = "FAILED"
                warnings.append(f"Tooth legacy falló: {exc}")

        tooth_ms = round((time.perf_counter() - t0) * 1000.0, 2)
        timings_ms["yolo11_tooth_ms"] = tooth_ms
        spec_tooth = OFFICIAL_SPECS["tooth"] if tooth_mode == "official" else LEGACY_SPECS["tooth"]
        model_runs.append({
            "model_run_id": mrun_tooth_id,
            "model_id": "yolo11_tooth",
            "model_version": spec_tooth.version_tag,
            "provider_origin": spec_tooth.provider_origin if tooth_mode != "disabled" else "disabled",
            "checkpoint_sha256": self.integrity_report.get("tooth", {}).get("sha256"),
            "status": tooth_status,
            "config": {"conf_threshold": 0.25 if conf_tooth is None else conf_tooth, "imgsz": 640},
            "reference_raster_sha256": ref_sha,
            "detections_count": len(teeth_list),
            "started_at": tooth_started,
            "finished_at": _utc_iso(),
            "duration_ms": tooth_ms,
        })

        # ---------------- 2. YOLO11-Findings ----------------
        other_findings: List[Dict[str, Any]] = []
        findings_status = "NOT_RUN"
        findings_mode = self.providers["findings"]
        t0 = time.perf_counter()
        mrun_findings_id = f"mrun_findings_{uuid.uuid4().hex[:10]}"
        findings_started = _utc_iso()
        if findings_mode == "disabled":
            findings_status = "NOT_RUN"
        elif "findings" in self.init_errors:
            findings_status = self.integrity_report.get("findings", {}).get("status", "UNAVAILABLE")
            if findings_status == "VERIFIED":
                findings_status = "UNAVAILABLE"
            warnings.append(f"Findings ({findings_mode}): {self.init_errors['findings']}")
        elif findings_mode == "official" and self.findings_adapter is not None:
            try:
                native_findings = self.findings_adapter.predict_raster(
                    rgb_img,
                    image_id=f"{run_id}_pano",
                    confidence_threshold=conf_findings,
                    iou_nms=iou_threshold if iou_threshold is not None else None,
                )
                # Contrato nativo preservado sin mutar implementation_status
                raw_native_contracts["findings"] = native_findings
                for idx, fd in enumerate(native_findings.get("detections", []), 1):
                    cid = int(fd["class_id"])
                    cname = str(fd["class_name"])
                    tr = self.findings_adapter.translate_class(cid, cname)
                    bx = [float(v) for v in fd["bbox_xyxy"]]
                    raw_poly = fd.get("mask_polygon") or fd.get("polygon_xy") or []
                    poly_px = [
                        [float(pt[0]), float(pt[1])]
                        for pt in raw_poly
                        if isinstance(pt, (list, tuple)) and len(pt) >= 2
                    ]
                    poly_norm = [
                        [round(pt[0] / max(1, orig_w), 6), round(pt[1] / max(1, orig_h), 6)]
                        for pt in poly_px
                    ]

                    # Asociación espacial opcional no destructiva para hallazgos aplicables
                    assoc_fdi: Optional[str] = None
                    cand_fdis: List[str] = []
                    assoc_status = "NOT_APPLICABLE_ANATOMICAL_LANDMARK"
                    if tr["tooth_association_applicable"] and teeth_list:
                        scored = []
                        for t in teeth_list:
                            tb = tuple(float(v) for v in t["box"])
                            iol = _compute_iol(tuple(bx), tb)
                            iou = _compute_box_iou(tuple(bx), tb)
                            if iol >= 0.15 or iou >= 0.10:
                                scored.append((iol * 0.7 + iou * 0.3, str(t["fdi"])))
                        scored.sort(reverse=True)
                        if len(scored) == 1:
                            assoc_fdi = scored[0][1]
                            cand_fdis = [assoc_fdi]
                            assoc_status = "CONFIRMED_SINGLE"
                        elif len(scored) > 1:
                            cand_fdis = [f for _, f in scored[:4]]
                            if (scored[0][0] - scored[1][0]) >= 0.15:
                                assoc_fdi = scored[0][1]
                                assoc_status = "DOMINANT_WITH_NEIGHBORS"
                            else:
                                assoc_fdi = None
                                assoc_status = "MULTIPLE_AMBIGUOUS"
                        else:
                            assoc_status = "UNASSOCIATED"
                    elif not teeth_list and tr["tooth_association_applicable"]:
                        assoc_status = "UNASSIGNED_TOOTH_UNAVAILABLE"

                    cat_info = resolve_catalog_entry({"class_id": cid, "finding_type": cname})
                    has_real_mask = len(poly_px) >= 3
                    assoc_arch: Optional[str] = None
                    if assoc_fdi and len(str(assoc_fdi)) >= 1:
                        q_char = str(assoc_fdi)[0]
                        if q_char in ("1", "2", "5", "6"):
                            assoc_arch = "upper"
                        elif q_char in ("3", "4", "7", "8"):
                            assoc_arch = "lower"

                    other_findings.append({
                        "finding_id": fd.get("detection_id", f"find_{idx:03d}"),
                        "class_id": cid,
                        "finding_type": cname,
                        "display_name_es": tr["display_name_es"],
                        "semantic_group": tr["semantic_group"],
                        "confidence": round(float(fd["confidence"]), 4),
                        "box": [int(round(v)) for v in bx],
                        "box_normalized": _norm_box(bx, orig_w, orig_h),
                        "polygon_pixel": poly_px,
                        "polygon_normalized": poly_norm,
                        "has_real_segmentation_mask": has_real_mask,
                        "geometry_source": "POLYGON_MASK" if has_real_mask else "BOUNDING_BOX_FALLBACK",
                        "priority_catalog_category": cat_info.get("category"),
                        "priority_catalog_relevant_default": bool(cat_info.get("default_relevant", False)),
                        "anatomical_arch": assoc_arch,
                        "associated_fdi": assoc_fdi,
                        "candidate_fdis": cand_fdis,
                        "association_status": assoc_status,
                        "clinical_status": "PROVISIONAL_FINDING_REQUIRES_CONFIRMATION",
                        "provider_origin": "official",
                        "model_version": self.findings_adapter.spec.version_tag,
                    })
                findings_status = "SUCCESS" if other_findings else "EMPTY"
            except Exception as exc:
                findings_status = "FAILED"
                warnings.append(f"Findings V29 falló: {exc}")
        elif findings_mode == "legacy":
            try:
                pipe = self._ensure_legacy_pipeline()
                eff_conf = 0.25 if conf_findings is None else float(conf_findings)
                img_bgr = cv2.cvtColor(rgb_img, cv2.COLOR_RGB2BGR)
                raw_legacy = pipe.detect_findings(img_bgr, orig_w, orig_h, conf=eff_conf, iou=0.45)
                raw_native_contracts["findings_legacy"] = raw_legacy
                for idx, fd in enumerate(raw_legacy, 1):
                    bx = fd["box"]
                    other_findings.append({
                        "finding_id": f"find_legacy_{idx}",
                        "finding_type": fd["finding_type"],
                        "display_name_es": fd["finding_type"],
                        "confidence": round(float(fd["conf"]), 4),
                        "box": [int(v) for v in bx],
                        "box_normalized": _norm_box(bx, orig_w, orig_h),
                        "clinical_status": "PROVISIONAL_FINDING_REQUIRES_CONFIRMATION",
                        "provider_origin": "legacy_provisional",
                        "model_version": LEGACY_SPECS["findings"].version_tag,
                    })
                findings_status = "SUCCESS" if other_findings else "EMPTY"
            except Exception as exc:
                findings_status = "FAILED"
                warnings.append(f"Findings legacy falló: {exc}")

        findings_ms = round((time.perf_counter() - t0) * 1000.0, 2)
        timings_ms["yolo11_findings_ms"] = findings_ms
        spec_findings = OFFICIAL_SPECS["findings"] if findings_mode == "official" else LEGACY_SPECS["findings"]
        model_runs.append({
            "model_run_id": mrun_findings_id,
            "model_id": "yolo11_findings",
            "model_version": spec_findings.version_tag,
            "provider_origin": spec_findings.provider_origin if findings_mode != "disabled" else "disabled",
            "checkpoint_sha256": self.integrity_report.get("findings", {}).get("sha256"),
            "status": findings_status,
            "config": {
                "confidence_threshold": 0.30 if conf_findings is None else conf_findings,
                "iou_nms": 0.70 if iou_threshold is None else iou_threshold,
                "imgsz": 640,
            },
            "native_implementation_status": raw_native_contracts.get("findings", {}).get("implementation_status"),
            "reference_raster_sha256": ref_sha,
            "detections_count": len(other_findings),
            "started_at": findings_started,
            "finished_at": _utc_iso(),
            "duration_ms": findings_ms,
        })

        # ---------------- 3. YOLO11-Caries ----------------
        caries_raw_items: List[Dict[str, Any]] = []
        caries_status = "NOT_RUN"
        caries_mode = self.providers["caries"]
        t0 = time.perf_counter()
        mrun_caries_id = f"mrun_caries_{uuid.uuid4().hex[:10]}"
        caries_started = _utc_iso()
        if caries_mode == "disabled":
            caries_status = "NOT_RUN"
        elif "caries" in self.init_errors:
            caries_status = self.integrity_report.get("caries", {}).get("status", "UNAVAILABLE")
            if caries_status == "VERIFIED":
                caries_status = "UNAVAILABLE"
            warnings.append(f"Caries ({caries_mode}): {self.init_errors['caries']}")
        elif caries_mode == "official" and self.caries_adapter is not None:
            try:
                native_caries = self.caries_adapter.predict_raster(
                    rgb_img,
                    operating_point="canonical",
                    confidence_threshold=conf_caries,
                    nms_iou_threshold=iou_threshold,
                    request_id=req_id,
                )
                raw_native_contracts["caries"] = native_caries
                for idx, cd in enumerate(native_caries.get("detections", []), 1):
                    bx = cd["bbox_xyxy_pixels"]
                    caries_raw_items.append({
                        "id": cd.get("detection_id", f"caries_{idx}"),
                        "box": (float(bx[0]), float(bx[1]), float(bx[2]), float(bx[3])),
                        "conf": float(cd["confidence"]),
                        "class_label": cd.get("class_label", "suspected_caries"),
                    })
                caries_status = "SUCCESS" if caries_raw_items else "EMPTY"
            except Exception as exc:
                caries_status = "FAILED"
                warnings.append(f"Caries V26.1 falló: {exc}")
        elif caries_mode == "legacy":
            try:
                pipe = self._ensure_legacy_pipeline()
                eff_conf = 0.30 if conf_caries is None else float(conf_caries)
                img_bgr = cv2.cvtColor(rgb_img, cv2.COLOR_RGB2BGR)
                raw_legacy = pipe.detect_caries(img_bgr, orig_w, orig_h, conf=eff_conf, iou=0.45)
                raw_native_contracts["caries_legacy"] = raw_legacy
                for cd in raw_legacy:
                    bx = cd["box"]
                    caries_raw_items.append({
                        "id": cd["id"],
                        "box": (float(bx[0]), float(bx[1]), float(bx[2]), float(bx[3])),
                        "conf": float(cd["conf"]),
                        "class_label": "suspected_caries",
                    })
                caries_status = "SUCCESS" if caries_raw_items else "EMPTY"
            except Exception as exc:
                caries_status = "FAILED"
                warnings.append(f"Caries legacy falló: {exc}")

        caries_ms = round((time.perf_counter() - t0) * 1000.0, 2)
        timings_ms["yolo11_caries_ms"] = caries_ms
        spec_caries = OFFICIAL_SPECS["caries"] if caries_mode == "official" else LEGACY_SPECS["caries"]
        model_runs.append({
            "model_run_id": mrun_caries_id,
            "model_id": "yolo11_caries",
            "model_version": spec_caries.version_tag,
            "provider_origin": spec_caries.provider_origin if caries_mode != "disabled" else "disabled",
            "checkpoint_sha256": self.integrity_report.get("caries", {}).get("sha256"),
            "status": caries_status,
            "config": {
                "operating_point": "canonical",
                "confidence_threshold": 0.30 if conf_caries is None else conf_caries,
                "iou_threshold": 0.45 if iou_threshold is None else iou_threshold,
                "imgsz": 1024 if caries_mode == "official" else 768,
            },
            "reference_raster_sha256": ref_sha,
            "detections_count": len(caries_raw_items),
            "started_at": caries_started,
            "finished_at": _utc_iso(),
            "duration_ms": caries_ms,
        })

        # ---------------- Asociación Caries <-> Tooth (sin inventar FDI) ----------------
        t0 = time.perf_counter()
        teeth_for_assoc = [
            {"fdi": str(t["fdi"]), "box": tuple(float(v) for v in t["box"]), "conf": float(t["confidence"])}
            for t in teeth_list
        ]
        assoc_res = self.tooth_assoc.associate_lesions_to_teeth(
            caries_detections=caries_raw_items,
            tooth_detections=teeth_for_assoc,
            image_shape=(orig_h, orig_w),
        )
        assoc_by_id = {a["caries_id"]: a for a in assoc_res.get("associations", [])}
        timings_ms["association_ms"] = round((time.perf_counter() - t0) * 1000.0, 2)

        # ---------------- 4. Attention U-Net V31 + 5. EfficientNet-B0 Compuerta ----------------
        attention_mode = self.providers["attention_unet"]
        efficient_mode = self.providers["efficientnet_b0"]
        t0 = time.perf_counter()
        mrun_att_id = f"mrun_attunet_{uuid.uuid4().hex[:10]}"
        att_started = _utc_iso()
        mrun_eff_id = f"mrun_effnet_{uuid.uuid4().hex[:10]}"
        eff_started = _utc_iso()

        # Dictamen EfficientNet-B0 en panorámica (BLOCKED_PROVENANCE Fail-Closed)
        if efficient_mode == "official" and self.efficientnet_adapter is not None:
            eff_gate = self.efficientnet_adapter.evaluate_panoramic_compatibility(
                source_pipeline="YOLO11_CARIES_ROI",
                certified_clinical_roi_store=False,
            )
            eff_status = eff_gate["component_status"]
            eff_severity_template = eff_gate["severity_assessment"]
            warnings.append(eff_severity_template["reason"])
        else:
            eff_status = "BLOCKED_PROVENANCE" if efficient_mode != "disabled" else "NOT_RUN"
            eff_severity_template = {
                "status": "MODEL_NOT_READY",
                "classification_enabled": False,
                "predicted_severity": None,
                "clinical_use_blocked": True,
                "reason": "Clasificador EfficientNet-B0 bloqueado o deshabilitado en modo solo-soporte.",
                "disclaimer": "Clasificación automática no disponible; evaluación odontológica obligatoria.",
            }

        teeth_by_fdi: Dict[str, Dict[str, Any]] = {
            str(t["fdi"]): t for t in teeth_list if t.get("fdi")
        }
        arch_orientation_info = verify_panoramic_arch_orientation(teeth_list)
        att_native_responses: List[Dict[str, Any]] = []
        caries_suspicions: List[Dict[str, Any]] = []
        att_ok_count = 0
        att_empty_count = 0
        att_error_count = 0

        for idx, c_item in enumerate(caries_raw_items, 1):
            c_id = c_item["id"]
            c_box = c_item["box"]
            c_conf = c_item["conf"]
            assoc = assoc_by_id.get(c_id, {})
            assoc_fdi = assoc.get("associated_fdi")
            if not teeth_list:
                assoc_fdi = None
                assoc_status_val = "UNASSIGNED_TOOTH_UNAVAILABLE"
            else:
                assoc_status_val = assoc.get("association_status", "ORPHAN_UNASSOCIATED")

            # Cross-check informativo no destructivo contra Findings (sin fusionar entidades)
            cross_findings_match = False
            for fo in other_findings:
                fb = tuple(float(v) for v in fo["box"])
                if _compute_box_iou(c_box, fb) > 0.25:
                    cross_findings_match = True
                    break

            seg_block: Dict[str, Any] = {
                "polygons_pixel": [],
                "polygons_normalized": [],
                "mask_area_pixels": 0,
                "mask_rle": None,
                "unet_status": "NOT_RUN",
                "threshold_used": LOCKED_THRESHOLD,
            }

            if attention_mode == "official" and self.attention_adapter is not None:
                roi_bundle = self.attention_adapter.build_focal_lesion_roi(
                    rgb_image=rgb_img,
                    caries_box_xyxy=c_box,
                    caries_id=c_id,
                    associated_fdi=assoc_fdi,
                    context_expansion=1.6,
                    min_side_px=96,
                )
                roi_provenance_records.append({
                    "roi_id": roi_bundle["roi_id"],
                    "caries_id": c_id,
                    "associated_fdi": assoc_fdi,
                    "source_pipeline": roi_bundle["source_pipeline"],
                    "roi_type": roi_bundle["roi_type"],
                    "roi_bbox_xyxy": roi_bundle["roi_bbox_xyxy"],
                    "roi_dimensions": [roi_bundle["roi_width"], roi_bundle["roi_height"]],
                    "roi_sha256": roi_bundle["roi_sha256"],
                    "reference_raster_sha256": ref_sha,
                    "for_model": "attention_unet_v31",
                })

                att_resp = self.attention_adapter.segment_caries_roi(
                    roi_bundle=roi_bundle,
                    request_id=f"{req_id}_c{idx}",
                    image_id=f"{run_id}_{c_id}",
                )
                att_native_responses.append(att_resp)
                att_st = att_resp.get("status", "ERROR")
                if att_st == "OK":
                    att_ok_count += 1
                    seg_raw = att_resp["segmentation"]
                    comps = seg_raw.get("components", [])
                    pano_polys: List[List[List[float]]] = []
                    norm_polys: List[List[List[float]]] = []
                    est_area_px = 0.0
                    for comp in comps:
                        pc = comp.get("panoramic_coordinates") or {}
                        px_pts = pc.get("polygon_xy", [])
                        if px_pts and len(px_pts) >= 3:
                            pano_polys.append(px_pts)
                            norm_polys.append([
                                [round(pt[0] / max(1, orig_w), 6), round(pt[1] / max(1, orig_h), 6)]
                                for pt in px_pts
                            ])
                        est_area_px += float(pc.get("estimated_area_px", comp.get("area_px", 0)))
                    seg_block = {
                        "polygons_pixel": pano_polys,
                        "polygons_normalized": norm_polys,
                        "mask_area_pixels": int(round(est_area_px)),
                        "roi_mask_area_pixels": int(seg_raw.get("area_px", 0)),
                        "mask_rle": seg_raw.get("mask_rle"),
                        "roi_bbox_xyxy": roi_bundle["roi_bbox_xyxy"],
                        "roi_sha256": roi_bundle["roi_sha256"],
                        "unet_status": "OK",
                        "threshold_used": LOCKED_THRESHOLD,
                        "provider_origin": "official",
                        "model_version": self.attention_adapter.spec.version_tag,
                    }
                elif att_st == "EMPTY_PREDICTION":
                    att_empty_count += 1
                    seg_block["unet_status"] = "EMPTY_PREDICTION"
                    seg_block["roi_bbox_xyxy"] = roi_bundle["roi_bbox_xyxy"]
                    seg_block["roi_sha256"] = roi_bundle["roi_sha256"]
                    seg_block["mask_rle"] = att_resp.get("segmentation", {}).get("mask_rle")
                else:
                    att_error_count += 1
                    seg_block["unet_status"] = "ERROR"
                    seg_block["error"] = att_resp.get("error")
            elif attention_mode == "legacy":
                try:
                    pipe = self._ensure_legacy_pipeline()
                    img_bgr = cv2.cvtColor(rgb_img, cv2.COLOR_RGB2BGR)
                    roi_leg = pipe.roi_service.extract_focal_caries_roi(
                        panorama_image=img_bgr,
                        caries_box_global=c_box,
                        caries_id=c_id,
                        caries_conf=c_conf,
                    )
                    seg_leg = pipe.segment_focal_caries_roi(roi_leg["model_input_256"])
                    from coordinate_transform import CoordinateTransformService  # type: ignore

                    fx1, fy1, fx2, fy2 = roi_leg["focal_box_global"]
                    rw, rh = fx2 - fx1, fy2 - fy1
                    bmask = cv2.resize(seg_leg["binary_mask"], (rw, rh), interpolation=cv2.INTER_NEAREST)
                    g_polys, n_polys = CoordinateTransformService.contours_to_global_polygons(
                        bmask, (fx1, fy1), (orig_w, orig_h)
                    )
                    seg_block = {
                        "polygons_pixel": g_polys,
                        "polygons_normalized": n_polys,
                        "mask_area_pixels": int(np.sum(bmask)),
                        "unet_status": "OK" if int(np.sum(bmask)) > 0 else "EMPTY_PREDICTION",
                        "provider_origin": "legacy_provisional",
                        "model_version": LEGACY_SPECS["attention_unet"].version_tag,
                    }
                    if seg_block["unet_status"] == "OK":
                        att_ok_count += 1
                    else:
                        att_empty_count += 1
                except Exception as exc:
                    att_error_count += 1
                    seg_block["unet_status"] = "ERROR"
                    seg_block["error"] = str(exc)

            t_match = teeth_by_fdi.get(str(assoc_fdi)) if assoc_fdi else None
            if enable_tooth_mask_restriction:
                seg_block["visual_restricted"] = restrict_caries_mask_to_tooth(
                    seg_block,
                    t_match,
                    assoc_status_val,
                    orig_w=orig_w,
                    orig_h=orig_h,
                )

            caries_entry: Dict[str, Any] = {
                "caries_id": c_id,
                "class_label": "suspected_caries",
                "confidence": round(c_conf, 4),
                "box": [int(round(v)) for v in c_box],
                "box_normalized": _norm_box(c_box, orig_w, orig_h),
                "associated_fdi": assoc_fdi,
                "candidate_fdis": assoc.get("candidate_fdis", []),
                "association_confidence": assoc.get("association_score", 0.0),
                "association_status": assoc_status_val,
                "detection_origin": ORIGIN_GLOBAL_ONLY,
                "findings_cross_detected": cross_findings_match,
                "segmentation_mask": seg_block,
                "severity_assessment": dict(eff_severity_template),
                "provider_origin": "official" if caries_mode == "official" else caries_mode,
            }
            if enable_anatomical_priority:
                caries_entry["anatomical_priority"] = compute_anatomical_priority_for_caries(
                    caries_entry,
                    teeth_list,
                    other_findings,
                    findings_status=findings_status,
                    orientation_info=arch_orientation_info,
                )
            caries_suspicions.append(caries_entry)

        att_ms = round((time.perf_counter() - t0) * 1000.0, 2)
        timings_ms["unet_segmentation_ms"] = att_ms
        if attention_mode == "disabled":
            att_final_status = "NOT_RUN"
        elif "attention_unet" in self.init_errors:
            att_final_status = self.integrity_report.get("attention_unet", {}).get("status", "UNAVAILABLE")
            if att_final_status == "VERIFIED":
                att_final_status = "UNAVAILABLE"
        elif len(caries_raw_items) == 0:
            att_final_status = "NOT_RUN"
        elif att_error_count == len(caries_raw_items):
            att_final_status = "FAILED"
        elif att_ok_count > 0:
            att_final_status = "SUCCESS"
        else:
            att_final_status = "EMPTY"

        raw_native_contracts["attention_unet"] = att_native_responses
        spec_att = OFFICIAL_SPECS["attention_unet"] if attention_mode == "official" else LEGACY_SPECS["attention_unet"]
        model_runs.append({
            "model_run_id": mrun_att_id,
            "model_id": "attention_unet",
            "model_version": spec_att.version_tag,
            "provider_origin": spec_att.provider_origin if attention_mode != "disabled" else "disabled",
            "checkpoint_sha256": self.integrity_report.get("attention_unet", {}).get("sha256"),
            "status": att_final_status,
            "config": {"threshold_locked": LOCKED_THRESHOLD, "precision": "float32", "letterbox_size": 640},
            "reference_raster_sha256": ref_sha,
            "rois_evaluated": len(att_native_responses),
            "positive_masks_count": att_ok_count,
            "empty_masks_count": att_empty_count,
            "error_count": att_error_count,
            "started_at": att_started,
            "finished_at": _utc_iso(),
            "duration_ms": att_ms,
        })

        spec_eff = OFFICIAL_SPECS["efficientnet_b0"] if efficient_mode == "official" else LEGACY_SPECS["efficientnet_b0"]
        model_runs.append({
            "model_run_id": mrun_eff_id,
            "model_id": "efficientnet_b0",
            "model_version": spec_eff.version_tag,
            "provider_origin": spec_eff.provider_origin if efficient_mode != "disabled" else "disabled",
            "checkpoint_sha256": self.integrity_report.get("efficientnet_b0", {}).get("sha256"),
            "status": eff_status,
            "config": {"enforce_sha256": True, "strict_provenance_enforced": True},
            "reference_raster_sha256": ref_sha,
            "detections_count": 0,
            "reason": eff_severity_template["reason"],
            "started_at": eff_started,
            "finished_at": _utc_iso(),
            "duration_ms": 0.0,
        })

        total_ms = round((time.perf_counter() - t_start) * 1000.0, 2)
        timings_ms["total_pipeline_ms"] = total_ms

        core_statuses = {tooth_status, findings_status, caries_status}
        active_ok_count = sum(1 for st in (tooth_status, findings_status, caries_status, att_final_status) if st in ("SUCCESS", "EMPTY"))
        if all(st in ("FAILED", "UNAVAILABLE", "BLOCKED_INTEGRITY") for st in core_statuses):
            aggregate_status = "FAILED"
        elif eff_status in ("BLOCKED_PROVENANCE", "BLOCKED_INTEGRITY", "NOT_RUN", "UNAVAILABLE") or any(
            st in ("FAILED", "UNAVAILABLE", "BLOCKED_INTEGRITY") for st in (tooth_status, findings_status, caries_status, att_final_status)
        ):
            aggregate_status = "PARTIAL"
        else:
            aggregate_status = "SUCCESS"

        blocked_models = [
            mr["model_id"]
            for mr in model_runs
            if mr["status"] in ("BLOCKED_PROVENANCE", "BLOCKED_INTEGRITY", "FAILED", "UNAVAILABLE")
        ]

        return {
            "contract_version": "2.0.0",
            "analysis_id": analysis_id,
            "analysis_run_id": run_id,
            "request_id": req_id,
            "patient_id": patient_id,
            "radiograph_id": radiograph_id,
            "odontologist_id": odontologist_id,
            "pipeline": "PANORAMIC",
            "status": aggregate_status,
            "aggregate_status": aggregate_status,
            "active_models_operational": active_ok_count,
            "total_models_registered": 5,
            "blocked_models": blocked_models,
            "provider_selection": dict(self.providers),
            "image_metadata": {
                "width": orig_w,
                "height": orig_h,
                "aspect_ratio": round(float(orig_w) / max(1, orig_h), 4),
                "modality": "panoramic_radiograph",
                "reference_raster_sha256": ref_sha,
                "input_bytes_sha256": raster["input_bytes_sha256"],
                "exif_orientation": raster["exif_orientation"],
                "source_bit_depth": raster["source_bit_depth"],
                "photometric_policy": raster["photometric_policy"],
            },
            "teeth": teeth_list,
            "caries_suspicions": caries_suspicions,
            "other_findings": other_findings,
            "summary": {
                "teeth_count": len(teeth_list),
                "caries_count": len(caries_suspicions),
                "other_findings_count": len(other_findings),
                "segmented_caries_count": att_ok_count,
                "empty_segmentations_count": att_empty_count,
            },
            "clinical_governance": {
                "requires_odontological_confirmation": True,
                "autonomous_diagnosis": False,
                "clinical_certification": False,
                "severity_status": eff_status,
                "severity_classification_enabled": False,
                "review_status": "MANDATORY_ODONTOLOGICAL_REVIEW_REQUIRED",
                "partial_execution_notice": (
                    "Ejecución parcial coordinada (4/5 ramas operativas: Tooth V12, Findings V29 A2, Caries V26.1, Attention U-Net V31). "
                    "EfficientNet-B0 permanece bloqueado por compuerta científica/procedencia (BLOCKED_PROVENANCE); "
                    "no se asigna severidad D0-D4 sintética."
                    if eff_status == "BLOCKED_PROVENANCE"
                    else None
                ),
                "disclaimer": (
                    "Resultados de asistencia IA preliminares y no certificados clínicamente. "
                    "Una salida vacía no descarta patología. Toda decisión requiere validación odontológica presencial."
                ),
            },
            "model_runs": model_runs,
            "roi_provenance": roi_provenance_records,
            "arch_orientation": arch_orientation_info,
            "v6_clinical_enhancements": {
                "tooth_mask_restriction_enabled": bool(enable_tooth_mask_restriction),
                "anatomical_priority_enabled": bool(enable_anatomical_priority),
                "findings_status": findings_status,
            },
            "raw_native_contracts": raw_native_contracts,
            "warnings": warnings,
            "timings_ms": timings_ms,
            "device": self.device,
        }

    def unload_all(self) -> None:
        if self.findings_adapter is not None:
            self.findings_adapter.unload_fail_closed()
        if self.attention_adapter is not None:
            self.attention_adapter.unload()
