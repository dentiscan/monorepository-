#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
adapter.py — DentiScan integration adapter for frozen Attention U-Net (EXP3.2 SEED42).
Handles JSON schema input/output validation, inverse Letterbox & panoramic coordinate mapping,
explicit structured error responses, and clinical scope guardrails.
"""

from __future__ import annotations

import base64
import io
import json
import time
import uuid
from pathlib import Path
from typing import Any, Dict, Optional

import jsonschema
import numpy as np

from inference.inference_attention_unet import (
    AttentionUNetError,
    AttentionUNetPredictor,
    decode_base64_image_bytes,
)
from inference.postprocess_coordinates import (
    encode_binary_mask_rle,
    encode_mask_png_base64,
)


SCHEMA_VERSION = "attention_unet_v1.0"


class AttentionUNetIntegrationAdapter:
    """Service-ready integration wrapper over AttentionUNetPredictor."""

    def __init__(
        self,
        checkpoint_path: Optional[str] = None,
        config_path: Optional[str] = None,
        device: str = "auto",
        verify_sha256: bool = True,
        validate_output: bool = True,
    ) -> None:
        self.package_root = Path(__file__).resolve().parent.parent
        self.integration_dir = Path(__file__).resolve().parent
        with open(self.integration_dir / "input_schema.json", "r", encoding="utf-8") as f:
            self.input_schema: Dict[str, Any] = json.load(f)
        with open(self.integration_dir / "output_schema.json", "r", encoding="utf-8") as f:
            self.output_schema: Dict[str, Any] = json.load(f)

        self.validate_output = bool(validate_output)
        self.predictor = AttentionUNetPredictor(
            checkpoint_path=checkpoint_path,
            config_path=config_path,
            device=device,
            verify_sha256=verify_sha256,
        )

    def _default_guardrails(self) -> Dict[str, Any]:
        return {
            "task_type": "semantic_segmentation_only",
            "review_required": True,
            "autonomous_diagnosis": False,
            "clinical_certification": False,
            "severity_classification_supported": False,
            "disclaimer": (
                "Experimental research caries segmentation output only. Does not replace dental review, "
                "does not grade lesion severity, and requires professional verification."
            ),
        }

    def _model_summary(self) -> Dict[str, Any]:
        cfg = self.predictor.config
        return {
            "model_id": cfg["model_id"],
            "version": cfg["version"],
            "experiment": cfg["experiment"],
            "seed": int(cfg["seed"]),
            "best_epoch": self.predictor.checkpoint_epoch,
            "checkpoint_sha256": self.predictor.checkpoint_sha256,
            "device_executed": str(self.predictor.device),
            "precision": "float32",
        }

    def _build_error_response(
        self,
        request_id: Optional[str],
        image_id: str,
        code: str,
        message: str,
        elapsed_ms: float,
    ) -> Dict[str, Any]:
        resp: Dict[str, Any] = {
            "schema_version": SCHEMA_VERSION,
            "request_id": request_id,
            "image_id": image_id,
            "status": "ERROR",
            "model_info": self._model_summary(),
            "processing_time_ms": round(elapsed_ms, 3),
            "original_dimensions": None,
            "letterbox_meta": None,
            "segmentation": None,
            "panoramic_context_applied": None,
            "error": {
                "code": str(code),
                "message": str(message),
            },
            "clinical_guardrails": self._default_guardrails(),
        }
        if self.validate_output:
            jsonschema.validate(instance=resp, schema=self.output_schema)
        return resp

    def process_request(self, payload: Dict[str, Any]) -> Dict[str, Any]:
        """Validate JSON request, run segmentation + reprojection, and return schema-validated response."""
        t0 = time.perf_counter()
        raw_req_id = payload.get("request_id") if isinstance(payload, dict) else None
        req_id = str(raw_req_id) if raw_req_id else f"attunet-{uuid.uuid4().hex[:12]}"
        image_id = (
            str(payload.get("image_id"))
            if isinstance(payload, dict) and payload.get("image_id")
            else "unknown"
        )

        try:
            jsonschema.validate(instance=payload, schema=self.input_schema)
        except jsonschema.ValidationError as exc:
            return self._build_error_response(
                req_id,
                image_id,
                "INPUT_SCHEMA_VALIDATION_ERROR",
                f"Invalid input contract: {exc.message}",
                (time.perf_counter() - t0) * 1000.0,
            )

        options = payload.get("options") or {}
        threshold = options.get("threshold", None)
        return_prob_map = bool(options.get("return_prob_map", False))
        include_rle = bool(options.get("include_mask_rle", True))
        include_png_b64 = bool(options.get("include_mask_png_base64", False))
        max_poly = int(options.get("max_polygon_points", 64))
        pano_ctx = payload.get("panoramic_context")

        try:
            if "image_path" in payload:
                source_obj: Any = payload["image_path"]
            elif "image_base64" in payload:
                source_obj = decode_base64_image_bytes(payload["image_base64"])
            else:
                source_obj = np.asarray(payload["image_array"])

            pred = self.predictor.predict(
                image_input=source_obj,
                threshold=threshold,
                return_prob_map=return_prob_map,
                panoramic_context=pano_ctx,
                max_polygon_points=max_poly,
            )
        except AttentionUNetError as exc:
            return self._build_error_response(
                req_id,
                image_id,
                exc.code,
                str(exc),
                (time.perf_counter() - t0) * 1000.0,
            )
        except Exception as exc:
            return self._build_error_response(
                req_id,
                image_id,
                "UNEXPECTED_INFERENCE_ERROR",
                str(exc),
                (time.perf_counter() - t0) * 1000.0,
            )

        mask_orig = pred["mask_orig"]
        prob_orig = pred["prob_orig"]
        prob_b64: Optional[str] = None
        prob_shape: Optional[list[int]] = None
        if return_prob_map and prob_orig is not None:
            buf = io.BytesIO()
            np.save(buf, prob_orig.astype(np.float32), allow_pickle=False)
            prob_b64 = base64.b64encode(buf.getvalue()).decode("ascii")
            prob_shape = [int(prob_orig.shape[0]), int(prob_orig.shape[1])]

        seg_block: Dict[str, Any] = {
            "empty_prediction": bool(pred["empty_prediction"]),
            "area_px": int(pred["area_px"]),
            "foreground_fraction": float(pred["foreground_fraction"]),
            "padding_pixels_discarded": int(pred["padding_pixels_discarded"]),
            "component_count": len(pred["components"]),
            "components": pred["components"],
            "score_summary_raw": pred["score_summary_raw"],
            "mask_rle": encode_binary_mask_rle(mask_orig) if include_rle else None,
            "mask_png_base64": encode_mask_png_base64(mask_orig) if include_png_b64 else None,
            "probability_map_shape_hw": prob_shape,
            "probability_map_npy_base64": prob_b64,
        }

        status = "EMPTY_PREDICTION" if pred["empty_prediction"] else "OK"
        resp: Dict[str, Any] = {
            "schema_version": SCHEMA_VERSION,
            "request_id": req_id,
            "image_id": image_id,
            "status": status,
            "model_info": pred["model_info"],
            "processing_time_ms": round((time.perf_counter() - t0) * 1000.0, 3),
            "original_dimensions": pred["original_dimensions"],
            "letterbox_meta": pred["letterbox_meta"],
            "segmentation": seg_block,
            "panoramic_context_applied": pred["panoramic_context_applied"],
            "error": None,
            "clinical_guardrails": self._default_guardrails(),
        }
        if self.validate_output:
            jsonschema.validate(instance=resp, schema=self.output_schema)
        return resp

    def unload(self) -> None:
        self.predictor.unload()
