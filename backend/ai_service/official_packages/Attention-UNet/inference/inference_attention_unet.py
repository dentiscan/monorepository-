#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
inference_attention_unet.py — Standalone FP32 inference engine for DentiScan Attention U-Net
(EXP3.2 SEED42 Epoch 57). Completely decoupled from training scripts, dataset directories,
and absolute host paths.
"""

from __future__ import annotations

import base64
import binascii
import gc
import hashlib
import io
import json
import time
from pathlib import Path
from typing import Any, Dict, Optional, Union

import numpy as np
from PIL import Image, ImageOps, UnidentifiedImageError
import torch

from .attention_unet import AttentionUNet
from .letterbox_transforms import LetterboxTransform
from .postprocess_coordinates import (
    extract_segmented_components,
    inverse_letterbox_masks,
    validate_panoramic_context,
)


SUPPORTED_IMAGE_SUFFIXES = {".png", ".jpg", ".jpeg", ".bmp", ".tif", ".tiff", ".webp"}


class AttentionUNetError(Exception):
    """Base error with structured error code for service integration."""

    code: str = "ATTUNET_INTERNAL_ERROR"

    def __init__(self, message: str, code: Optional[str] = None) -> None:
        super().__init__(message)
        if code is not None:
            self.code = code


class CheckpointIntegrityError(AttentionUNetError):
    code = "CHECKPOINT_INTEGRITY_ERROR"


class UnsupportedImageError(AttentionUNetError):
    code = "UNSUPPORTED_IMAGE_FORMAT"


class CorruptImageError(AttentionUNetError):
    code = "CORRUPT_IMAGE_DATA"


class InvalidPanoramicContextError(AttentionUNetError):
    code = "INVALID_PANORAMIC_CONTEXT"


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with open(path, "rb") as f:
        while chunk := f.read(65536):
            h.update(chunk)
    return h.hexdigest().lower()


def _load_pil_grayscale_from_source(
    image_input: Union[str, Path, bytes, Image.Image, np.ndarray],
) -> Image.Image:
    """Load an image from path, bytes, PIL Image, or NumPy array into strict PIL 'L' mode."""
    if isinstance(image_input, (str, Path)):
        p = Path(image_input)
        if not p.exists() or not p.is_file():
            raise CorruptImageError(f"Image file does not exist: {p}")
        suffix = p.suffix.lower()
        if suffix and suffix not in SUPPORTED_IMAGE_SUFFIXES:
            raise UnsupportedImageError(
                f"Unsupported image extension '{suffix}'. Allowed: {sorted(SUPPORTED_IMAGE_SUFFIXES)}"
            )
        try:
            with Image.open(p) as img:
                img.load()
                img_exif = ImageOps.exif_transpose(img)
                return img_exif.convert("L")
        except (UnidentifiedImageError, OSError, SyntaxError, ValueError) as exc:
            raise CorruptImageError(f"Failed to decode image file '{p}': {exc}") from exc

    if isinstance(image_input, (bytes, bytearray)):
        if len(image_input) == 0:
            raise CorruptImageError("Empty image byte buffer.")
        try:
            with Image.open(io.BytesIO(bytes(image_input))) as img:
                img.load()
                img_exif = ImageOps.exif_transpose(img)
                return img_exif.convert("L")
        except (UnidentifiedImageError, OSError, SyntaxError, ValueError) as exc:
            raise CorruptImageError(f"Failed to decode image bytes: {exc}") from exc

    if isinstance(image_input, Image.Image):
        try:
            img_copy = image_input.copy()
            return ImageOps.exif_transpose(img_copy).convert("L")
        except Exception as exc:
            raise CorruptImageError(f"Invalid PIL.Image input: {exc}") from exc

    if isinstance(image_input, np.ndarray):
        arr = image_input
        if arr.ndim == 2:
            pass
        elif arr.ndim == 3 and arr.shape[2] in (1, 3, 4):
            if arr.shape[2] == 1:
                arr = arr[:, :, 0]
        else:
            raise UnsupportedImageError(
                f"Unsupported NumPy array shape {arr.shape}; expected (H, W) or (H, W, 1|3|4)."
            )
        if arr.shape[0] <= 0 or arr.shape[1] <= 0:
            raise UnsupportedImageError(f"Invalid empty image shape {arr.shape}.")
        if np.issubdtype(arr.dtype, np.floating):
            if not np.all(np.isfinite(arr)):
                raise CorruptImageError("Input NumPy array contains NaN or Inf.")
            if arr.max() <= 1.0 and arr.min() >= 0.0:
                arr = np.round(arr * 255.0).astype(np.uint8)
            else:
                arr = np.clip(np.round(arr), 0, 255).astype(np.uint8)
        elif np.issubdtype(arr.dtype, np.integer):
            arr = np.clip(arr, 0, 255).astype(np.uint8)
        else:
            raise UnsupportedImageError(f"Unsupported NumPy dtype '{arr.dtype}'.")
        return Image.fromarray(arr).convert("L")

    raise UnsupportedImageError(f"Unsupported image input type: {type(image_input).__name__}")


def decode_base64_image_bytes(b64_payload: str) -> bytes:
    """Decode plain base64 or data-URI base64 string into raw image bytes."""
    if not isinstance(b64_payload, str) or not b64_payload.strip():
        raise CorruptImageError("Empty base64 image string.")
    raw = b64_payload.strip()
    if "," in raw and raw.lower().startswith("data:"):
        raw = raw.split(",", 1)[1]
    try:
        return base64.b64decode(raw, validate=True)
    except (binascii.Error, ValueError) as exc:
        raise CorruptImageError(f"Invalid base64 image encoding: {exc}") from exc


class AttentionUNetPredictor:
    """
    Standalone FP32 segmentation predictor for DentiScan Attention U-Net (EXP3.2 SEED42).
    """

    def __init__(
        self,
        checkpoint_path: Optional[Union[str, Path]] = None,
        config_path: Optional[Union[str, Path]] = None,
        device: str = "auto",
        verify_sha256: Optional[bool] = None,
    ) -> None:
        self.package_root = Path(__file__).resolve().parent.parent
        self.config_path = (
            Path(config_path)
            if config_path is not None
            else self.package_root / "config" / "model_config.json"
        )
        if not self.config_path.exists():
            raise CheckpointIntegrityError(f"Missing model_config.json: {self.config_path}")

        with open(self.config_path, "r", encoding="utf-8") as f:
            self.config: Dict[str, Any] = json.load(f)

        weights_cfg = self.config["weights"]
        self.checkpoint_path = (
            Path(checkpoint_path)
            if checkpoint_path is not None
            else (self.package_root / weights_cfg["checkpoint_relpath"])
        )
        if not self.checkpoint_path.exists() or not self.checkpoint_path.is_file():
            raise CheckpointIntegrityError(f"Checkpoint file not found: {self.checkpoint_path}")

        self.checkpoint_size_bytes = self.checkpoint_path.stat().st_size
        self.checkpoint_sha256 = sha256_file(self.checkpoint_path)

        should_verify = (
            bool(weights_cfg.get("verify_sha256_on_load", True))
            if verify_sha256 is None
            else bool(verify_sha256)
        )
        expected_sha = str(weights_cfg.get("expected_sha256", "")).lower()
        if should_verify and expected_sha and self.checkpoint_sha256 != expected_sha:
            raise CheckpointIntegrityError(
                f"Checkpoint SHA-256 mismatch: expected {expected_sha}, got {self.checkpoint_sha256}"
            )

        self.device = self._resolve_device(device)
        arch_cfg = self.config["architecture"]
        prep_cfg = self.config["preprocessing"]
        inf_cfg = self.config["inference"]

        self.target_size = int(prep_cfg["letterbox_target_size"])
        self.default_threshold = float(inf_cfg["threshold"])
        self.letterbox = LetterboxTransform(target_size=self.target_size)

        self.model = AttentionUNet(
            in_channels=int(arch_cfg["in_channels"]),
            base_channels=int(arch_cfg["base_channels"]),
        )
        try:
            ckpt = torch.load(self.checkpoint_path, map_location="cpu", weights_only=False)
        except Exception as exc:
            raise CheckpointIntegrityError(f"Failed loading PyTorch checkpoint: {exc}") from exc

        state_dict = ckpt.get("model_state_dict") or ckpt.get("state_dict") or ckpt
        if not isinstance(state_dict, dict):
            raise CheckpointIntegrityError("Loaded checkpoint does not contain a state_dict dictionary.")

        load_res = self.model.load_state_dict(state_dict, strict=bool(weights_cfg.get("strict_load", True)))
        if load_res.missing_keys or load_res.unexpected_keys:
            raise CheckpointIntegrityError(
                f"State dict key mismatch: missing={load_res.missing_keys}, unexpected={load_res.unexpected_keys}"
            )

        # Verify numerical health of weights before moving to target device
        for pname, ptensor in self.model.state_dict().items():
            if torch.is_floating_point(ptensor):
                if torch.isnan(ptensor).any() or torch.isinf(ptensor).any():
                    raise CheckpointIntegrityError(f"Checkpoint tensor '{pname}' contains NaN or Inf.")

        self.checkpoint_epoch = ckpt.get("epoch", self.config.get("best_epoch"))
        self.model = self.model.to(device=self.device, dtype=torch.float32)
        self.model.eval()

    @staticmethod
    def _resolve_device(device: str) -> torch.device:
        req = str(device).strip().lower()
        if req == "auto":
            return torch.device("cuda:0" if torch.cuda.is_available() else "cpu")
        if req.startswith("cuda") and not torch.cuda.is_available():
            raise AttentionUNetError(
                f"CUDA device '{device}' requested but CUDA is not available.",
                code="CUDA_UNAVAILABLE",
            )
        return torch.device(req)

    def predict(
        self,
        image_input: Union[str, Path, bytes, Image.Image, np.ndarray],
        threshold: Optional[float] = None,
        return_prob_map: bool = False,
        panoramic_context: Optional[Dict[str, Any]] = None,
        max_polygon_points: int = 64,
    ) -> Dict[str, Any]:
        """Run single-image FP32 caries lesion segmentation with exact coordinate reprojection."""
        t0 = time.perf_counter()
        if self.model is None:
            raise AttentionUNetError("Predictor has been unloaded; initialize a new instance.")

        eff_threshold = self.default_threshold if threshold is None else float(threshold)
        if not (0.0 < eff_threshold < 1.0):
            raise AttentionUNetError(
                f"Invalid threshold {eff_threshold}; expected strictly in (0, 1).",
                code="INVALID_THRESHOLD",
            )

        try:
            validated_pano = validate_panoramic_context(panoramic_context)
        except Exception as exc:
            raise InvalidPanoramicContextError(str(exc)) from exc

        pil_gray = _load_pil_grayscale_from_source(image_input)
        orig_w, orig_h = pil_gray.size
        if orig_w <= 0 or orig_h <= 0:
            raise CorruptImageError(f"Decoded image has invalid dimensions: ({orig_w}, {orig_h})")

        # LetterboxTransform expects a synchronized PIL mask alongside the image
        img_t, _, _ = self.letterbox(pil_gray, Image.new("L", (1, 1), 0))
        img_tensor = img_t.unsqueeze(0).to(device=self.device, dtype=torch.float32)

        with torch.inference_mode():
            logits = self.model(img_tensor)
            probs = torch.sigmoid(logits)
            prob_canvas = probs[0, 0].detach().cpu().numpy().astype(np.float32)

        reproj = inverse_letterbox_masks(
            prob_canvas=prob_canvas,
            orig_w=orig_w,
            orig_h=orig_h,
            target_size=self.target_size,
            threshold=eff_threshold,
            return_prob_map=return_prob_map,
        )
        mask_orig = reproj["mask_orig"]
        prob_orig = reproj["prob_orig"]

        # Extract probabilities inside original ROI even if full prob_orig wasn't requested
        lb = reproj["letterbox_meta"]
        px1, py1, px2, py2 = lb["roi_bbox_canvas_xyxy"]
        prob_roi_pil = Image.fromarray(np.clip(prob_canvas[py1:py2, px1:px2], 0.0, 1.0), mode="F").resize(
            (int(orig_w), int(orig_h)), resample=Image.Resampling.BILINEAR
        )
        prob_orig_stats = np.clip(np.asarray(prob_roi_pil, dtype=np.float32), 0.0, 1.0)

        components = extract_segmented_components(
            mask_orig=mask_orig,
            prob_orig=prob_orig_stats,
            panoramic_context=validated_pano,
            max_polygon_points=max_polygon_points,
        )

        area_px = int(np.sum(mask_orig))
        total_orig_px = int(orig_w * orig_h)
        latency_ms = round((time.perf_counter() - t0) * 1000.0, 3)

        return {
            "empty_prediction": area_px == 0,
            "original_dimensions": {
                "width": int(orig_w),
                "height": int(orig_h),
                "total_pixels": total_orig_px,
            },
            "letterbox_meta": lb,
            "mask_orig": mask_orig,
            "prob_orig": prob_orig,
            "area_px": area_px,
            "foreground_fraction": round(float(area_px) / float(total_orig_px), 6),
            "padding_pixels_discarded": int(reproj["padding_pixels_discarded"]),
            "canvas_positive_pixels": int(reproj["canvas_positive_pixels"]),
            "roi_positive_pixels": int(reproj["roi_positive_pixels"]),
            "score_summary_raw": {
                "threshold_used": eff_threshold,
                "max_probability": round(float(np.max(prob_orig_stats)), 6),
                "mean_probability_all_pixels": round(float(np.mean(prob_orig_stats)), 6),
                "mean_probability_foreground": (
                    round(float(np.mean(prob_orig_stats[mask_orig > 0])), 6) if area_px > 0 else 0.0
                ),
            },
            "components": components,
            "panoramic_context_applied": validated_pano,
            "model_info": {
                "model_id": self.config["model_id"],
                "version": self.config["version"],
                "experiment": self.config["experiment"],
                "seed": self.config["seed"],
                "best_epoch": self.checkpoint_epoch,
                "checkpoint_sha256": self.checkpoint_sha256,
                "device_executed": str(self.device),
                "precision": "float32",
            },
            "processing_time_ms": latency_ms,
        }

    def unload(self) -> None:
        """Release model references and clean CUDA/CPU memory cleanly."""
        was_cuda = self.device.type == "cuda"
        self.model = None
        gc.collect()
        if was_cuda and torch.cuda.is_available():
            torch.cuda.synchronize(self.device)
            torch.cuda.empty_cache()
