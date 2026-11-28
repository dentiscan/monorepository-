"""
interoperability_5ia_runner.py
==============================
Puente EXPERIMENTAL ESTRICTAMENTE AISLADO que demuestra la interoperabilidad técnica
conjunta de las cinco IA oficiales de DentiScan:
  1. YOLO11-Tooth V12 A0
  2. YOLO11-Findings V29 A2
  3. YOLO11-Caries V26.1 A0/V11
  4. Attention U-Net V31 EXP3.2 SEED42
  5. EfficientNet-B0 A3.2 (Exp C época 76) con doble ROI y política DUAL_ROI_MAX_SEVERITY_V1

Condiciones de seguridad invulnerables:
- Desactivado por defecto (`experimental_mode_authorized=False` rechaza ejecución).
- Exige contrato estricto `CONTRACT_MODE_LIVE_STRICT` con verificación completa de identidad
  de radiografía, raster SHA-256, análisis, detección, ROI IDs/hashes, dimensiones A3.2 y clasificador.
- NO desactiva `strict_provenance_enforced` ni `enforce_sha256` en el adaptador oficial.
- NO falsifica `source_pipeline` ni utiliza `INTERNAL_TEST_HARNESS` para simular autorización.
- Mantiene intacta la salida clínica (`BLOCKED_PROVENANCE / NOT_RUN`, `PARTIAL — 4/5`) y NUNCA persiste
  predicciones experimentales en PostgreSQL/Gateway.
"""

from __future__ import annotations

import time
import uuid
from collections import Counter
from pathlib import Path
from typing import Any, Dict, List, Optional, Union

import numpy as np
import torch
from PIL import Image

from adapters.attention_unet_v31_adapter import LOCKED_THRESHOLD
from adapters.efficientnet_b0_adapter import (
    IntegratedEfficientNetB0Adapter,
    UnverifiedRoiProvenanceError,
    VerifiedRoiContext,
)
from orchestrator_v2 import PanoramicOrchestratorV2, _decode_canonical_raster

from .anatomical_priority_v6 import compute_anatomical_priority_for_caries
from .dual_roi_max_severity import (
    CONTRACT_MODE_LIVE_STRICT,
    DEFAULT_EXPERIMENTAL_PAIR,
    DEFAULT_QA_EXPERIMENTAL_POLICY,
    OFFICIAL_CLASSIFIER_SHA256,
    OFFICIAL_CLASSIFIER_VERSION,
    POLICY_DUAL_ROI_MAX_CONFIDENCE_SEVERITY_TIE_V1,
    POLICY_DUAL_ROI_MAX_CONFIDENCE_SEVERITY_TIE_VERSION,
    POLICY_DUAL_ROI_MAX_SEVERITY_V1,
    SEVERITY_ORDER,
    evaluate_dual_roi_max_confidence_severity_tie_v1,
    evaluate_dual_roi_max_severity_v1,
)
from .mask_restriction_v6 import restrict_caries_mask_to_tooth
from .multiscale_caries_v6 import (
    DEFAULT_V6_SECTORIAL_STRATEGY,
    ORIGIN_GLOBAL_AND_SECTORIAL,
    ORIGIN_GLOBAL_ONLY,
    SUPPORTED_SECTORIAL_STRATEGIES,
    fuse_global_and_sectorial_detections,
    run_sectorial_caries_inference,
)
from .panoramic_roi_builder_v2 import (
    box_iou,
    build_dual_rois_for_caries_detection,
    crown65_box,
    extract_raw_crop_record,
)


def _segment_single_caries_attention_unet(
    attention_adapter: Any,
    rgb_img: np.ndarray,
    *,
    c_box: tuple[float, float, float, float] | List[float],
    c_id: str,
    assoc_fdi: Optional[str],
    run_id: str,
    orig_w: int,
    orig_h: int,
) -> Dict[str, Any]:
    """Ejecuta Attention U-Net V31 sobre una sola detección focal evitando duplicación."""
    roi_bundle = attention_adapter.build_focal_lesion_roi(
        rgb_image=rgb_img,
        caries_box_xyxy=c_box,
        caries_id=c_id,
        associated_fdi=assoc_fdi,
        context_expansion=1.6,
        min_side_px=96,
    )
    att_resp = attention_adapter.segment_caries_roi(
        roi_bundle=roi_bundle,
        request_id=f"{run_id}_v6_{c_id}",
        image_id=f"{run_id}_{c_id}",
    )
    att_st = att_resp.get("status", "ERROR")
    if att_st == "OK":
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
        return {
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
            "model_version": attention_adapter.spec.version_tag,
        }
    if att_st == "EMPTY_PREDICTION":
        return {
            "polygons_pixel": [],
            "polygons_normalized": [],
            "mask_area_pixels": 0,
            "roi_mask_area_pixels": 0,
            "mask_rle": (att_resp.get("segmentation") or {}).get("mask_rle"),
            "roi_bbox_xyxy": roi_bundle["roi_bbox_xyxy"],
            "roi_sha256": roi_bundle["roi_sha256"],
            "unet_status": "EMPTY_PREDICTION",
            "threshold_used": LOCKED_THRESHOLD,
            "provider_origin": "official",
            "model_version": attention_adapter.spec.version_tag,
        }
    return {
        "polygons_pixel": [],
        "polygons_normalized": [],
        "mask_area_pixels": 0,
        "mask_rle": None,
        "unet_status": "ERROR",
        "threshold_used": LOCKED_THRESHOLD,
        "error": att_resp.get("error"),
    }


def _compute_entropy(probs: np.ndarray) -> float:
    p = np.clip(probs, 1e-12, 1.0)
    return float(-np.sum(p * np.log(p)))


def _verify_fail_closed_clinical_locks(eff_adapter: IntegratedEfficientNetB0Adapter) -> Dict[str, Any]:
    """Valida que las compuertas oficiales fail-closed permanecen intactas antes de experimentar."""
    if eff_adapter.integrity.get("sha256") != OFFICIAL_CLASSIFIER_SHA256:
        raise RuntimeError("SHA-256 del checkpoint oficial EfficientNet-B0 no coincide con Exp C época 76.")
    if not getattr(eff_adapter.native, "strict_provenance_enforced", False):
        raise RuntimeError("strict_provenance_enforced fue alterado; abortando fail-closed.")

    gate = eff_adapter.evaluate_panoramic_compatibility(
        source_pipeline="YOLO11_CARIES_ROI",
        certified_clinical_roi_store=False,
    )
    if gate.get("component_status") != "BLOCKED_PROVENANCE" or gate.get("classification_enabled") is not False:
        raise RuntimeError("La compuerta clínica panorámica no devolvió BLOCKED_PROVENANCE.")

    caries_ctx_rejected = False
    try:
        VerifiedRoiContext(roi_id="LOCK_PROBE", roi_sha256="0" * 64, source_pipeline="YOLO11_CARIES_ROI")
    except UnverifiedRoiProvenanceError:
        caries_ctx_rejected = True
    if not caries_ctx_rejected:
        raise RuntimeError("VerifiedRoiContext aceptó YOLO11_CARIES_ROI indebidamente.")

    return {
        "checkpoint_sha256": eff_adapter.integrity["sha256"],
        "checkpoint_size_bytes": eff_adapter.integrity["size_bytes"],
        "strict_provenance_enforced": True,
        "clinical_gate_status": gate["component_status"],
        "yolo11_caries_roi_rejected": True,
    }


def _run_frozen_effnet_on_crop(
    eff_adapter: IntegratedEfficientNetB0Adapter,
    crop_record: Optional[Dict[str, Any]],
    *,
    radiograph_id: str,
    analysis_id: str,
    roi_id: str,
    run_id: str,
    det_id: str,
    ref_raster_sha: str,
    fdi: Optional[str],
    fdi_assoc_status: str,
) -> Dict[str, Any]:
    """
    Ejecuta una inferencia única sobre píxeles RGB crudos con preprocesamiento congelado Exp C,
    devolviendo siempre un contrato estructurado completo apto para LIVE_STRICT incluso en rechazos.
    """
    common_meta = {
        "radiograph_id": radiograph_id,
        "reference_raster_sha256": ref_raster_sha,
        "analysis_id": analysis_id,
        "analysis_run_id": run_id,
        "detection_id": det_id,
        "roi_id": roi_id,
        "fdi_code": fdi,
        "fdi_assoc_status": fdi_assoc_status,
        "classifier_version": OFFICIAL_CLASSIFIER_VERSION,
        "checkpoint_sha256": OFFICIAL_CLASSIFIER_SHA256,
        "clinical_status": "EXPERIMENTAL_ISOLATED_UNVALIDATED_NOT_FOR_CLINICAL_USE",
    }
    if crop_record is None:
        return {
            **common_meta,
            "applicable": True,
            "orig_coords_xyxy": None,
            "dimensions_wh": None,
            "aspect_ratio": None,
            "roi_sha256": None,
            "generation_mode": "MISSING_GEOMETRY",
            "acceptance_status": "REJECTED_MISSING_BRANCH",
            "inference": None,
        }

    base = {
        **common_meta,
        "applicable": True,
        "orig_coords_xyxy": crop_record["bbox_xyxy"],
        "dimensions_wh": crop_record["dimensions_wh"],
        "aspect_ratio": crop_record["aspect_ratio"],
        "roi_sha256": crop_record["roi_sha256"],
        "generation_mode": crop_record["generation_mode"],
        "transforms": "raw_canonical_rgb_crop -> RGB -> LetterboxResize(224,fill=0,bilinear) -> ToTensor -> ImageNetNormalize",
    }
    if crop_record["panoramic_rejected"]:
        return {**base, "acceptance_status": "REJECTED_PANORAMIC_ASPECT", "inference": None}
    if crop_record["lt_32px"]:
        return {**base, "acceptance_status": "REJECTED_LT_32PX_A3_2_CONTRACT", "inference": None}

    pil_crop = Image.fromarray(crop_record["crop_rgb_uint8"], mode="RGB")
    probs, pred_idx, conf = eff_adapter.native._execute_inference(pil_crop)
    pred_cls = SEVERITY_ORDER[int(pred_idx)]
    # Conservar probabilidades originales exactas sin redondeo para comparacion justa entre ramas
    unrounded_conf = float(probs[int(pred_idx)]) if len(probs) == 5 else float(conf)
    return {
        **base,
        "acceptance_status": "ACCEPTED_EXPERIMENTAL_ISOLATED",
        "inference": {
            "predicted_class": pred_cls,
            "predicted_index": int(pred_idx),
            "confidence": unrounded_conf,
            "softmax_entropy": _compute_entropy(probs),
            "softmax_probabilities": {SEVERITY_ORDER[i]: float(probs[i]) for i in range(5)},
            "is_calibrated": False,
        },
    }


class Panoramic5AIExperimentalRunner:
    """
    Ejecutor experimental aislado para comprobar la interoperabilidad técnica de las 5 IA.
    Permanece desconectado del endpoint clínico y desactivado por defecto.
    """

    def __init__(self, orchestrator: Optional[PanoramicOrchestratorV2] = None, device: Optional[str] = None) -> None:
        self._owns_orch = orchestrator is None
        if orchestrator is not None:
            self.orchestrator = orchestrator
        else:
            dev = device or "cpu"
            self.orchestrator = PanoramicOrchestratorV2(device=dev)

        if self.orchestrator.efficientnet_adapter is None:
            raise RuntimeError("IntegratedEfficientNetB0Adapter no inicializado en el orquestador.")
        self.eff_adapter: IntegratedEfficientNetB0Adapter = self.orchestrator.efficientnet_adapter
        self.locks_verified = _verify_fail_closed_clinical_locks(self.eff_adapter)

    def run_isolated_research_case(
        self,
        image_input: Union[str, Path, bytes, np.ndarray, Image.Image],
        *,
        experimental_mode_authorized: bool = False,
        radiograph_id: Optional[str] = None,
        analysis_run_id: Optional[str] = None,
        policy_id: str = DEFAULT_QA_EXPERIMENTAL_POLICY,
        roi_a_strategy: str = DEFAULT_EXPERIMENTAL_PAIR[0],
        roi_b_strategy: str = DEFAULT_EXPERIMENTAL_PAIR[1],
        allow_focal_fallback_to_b20: bool = True,
        require_confirmed_association: bool = True,
        evaluate_unflagged_controls: bool = True,
        save_crops_dir: Optional[Union[str, Path]] = None,
        conf_tooth: Optional[float] = None,
        conf_caries: Optional[float] = None,
        conf_findings: Optional[float] = None,
        enable_multiscale_sectorial: bool = True,
        sectorial_strategy: str = DEFAULT_V6_SECTORIAL_STRATEGY,
        enable_mask_tooth_restriction: bool = True,
        enable_anatomical_priority: bool = True,
        evaluate_roi_a_full_comparison: bool = True,
    ) -> Dict[str, Any]:
        """
        Ejecuta el flujo clínico V2 intacto (4/5 modelos activos + EfficientNet BLOCKED_PROVENANCE)
        y, solo si `experimental_mode_authorized=True`, ejecuta el experimento aislado de Doble-ROI
        (predeterminada QA: DUAL_ROI_MAX_CONFIDENCE_SEVERITY_TIE_V1) junto con mejoras reversibles V6
        (detección multiescala sectorial, restricción a contorno dental y prioridad anatómica)
        bajo contrato LIVE_STRICT sobre píxeles RGB canónicos sin persistencia clínica en BD.
        """
        if not experimental_mode_authorized:
            raise PermissionError(
                "Modalidad experimental 5-IA desactivada por defecto. "
                "Pase experimental_mode_authorized=True únicamente en entorno aislado autorizado."
            )
        if policy_id not in (
            POLICY_DUAL_ROI_MAX_CONFIDENCE_SEVERITY_TIE_V1,
            POLICY_DUAL_ROI_MAX_SEVERITY_V1,
        ):
            raise ValueError(f"Política experimental Doble-ROI no soportada: {policy_id!r}")
        if enable_multiscale_sectorial and sectorial_strategy not in SUPPORTED_SECTORIAL_STRATEGIES:
            raise ValueError(f"Estrategia multiescala sectorial no soportada: {sectorial_strategy!r}")

        t_total0 = time.perf_counter()
        use_cuda_metrics = torch.cuda.is_available() and str(getattr(self.orchestrator, "device", "")).startswith("cuda")
        if use_cuda_metrics:
            try:
                torch.cuda.reset_peak_memory_stats()
            except Exception:
                use_cuda_metrics = False

        raster = _decode_canonical_raster(image_input)
        rgb_img = raster["rgb_uint8"]
        orig_h, orig_w = rgb_img.shape[:2]
        ref_sha = raster["reference_raster_sha256"]
        eff_radiograph_id = (
            radiograph_id
            or (Path(image_input).stem if isinstance(image_input, (str, Path)) else None)
            or f"rad_{ref_sha[:12]}"
        )
        experimental_internal_run_id = f"exp5ia_{uuid.uuid4().hex[:12]}"

        t_clin0 = time.perf_counter()
        clinical_res = self.orchestrator.analyze(
            image_input=image_input,
            radiograph_id=eff_radiograph_id,
            analysis_run_id=analysis_run_id,
            conf_tooth=conf_tooth,
            conf_caries=conf_caries,
            conf_findings=conf_findings,
            enable_tooth_mask_restriction=enable_mask_tooth_restriction,
            enable_anatomical_priority=enable_anatomical_priority,
        )
        clinical_ms = round((time.perf_counter() - t_clin0) * 1000.0, 2)
        if clinical_res["clinical_governance"]["severity_status"] != "BLOCKED_PROVENANCE":
            raise RuntimeError("Fallo crítico: salida clínica perdió estado BLOCKED_PROVENANCE.")

        crops_out_dir: Optional[Path] = Path(save_crops_dir) if save_crops_dir is not None else None
        if crops_out_dir is not None:
            crops_out_dir.mkdir(parents=True, exist_ok=True)

        run_id = str(analysis_run_id or clinical_res["analysis_run_id"])
        clinical_res["analysis_run_id"] = run_id
        analysis_id = clinical_res["analysis_id"]

        teeth_by_fdi = {str(t["fdi"]): t for t in clinical_res.get("teeth", []) if t.get("fdi")}
        raw_att_by_caries: Dict[str, Dict[str, Any]] = {}
        att_raw = clinical_res.get("raw_native_contracts", {}).get("attention_unet") or []
        for idx_c, c_susp in enumerate(clinical_res.get("caries_suspicions", [])):
            cid = c_susp["caries_id"]
            seg = dict(c_susp.get("segmentation_mask") or c_susp.get("segmentation") or {})
            if idx_c < len(att_raw) and not seg.get("mask_rle"):
                seg["mask_rle"] = (att_raw[idx_c].get("segmentation") or {}).get("mask_rle")
            raw_att_by_caries[cid] = seg

        v6_multiscale_summary: Dict[str, Any] = {
            "enabled": False,
            "strategy": None,
            "windows_count": 0,
            "global_count": len(clinical_res.get("caries_suspicions", [])),
            "sectorial_deduped_count": 0,
            "intra_sectorial_duplicates_merged": 0,
            "fused_count": len(clinical_res.get("caries_suspicions", [])),
            "origin_counts": {
                ORIGIN_GLOBAL_ONLY: len(clinical_res.get("caries_suspicions", [])),
                ORIGIN_GLOBAL_AND_SECTORIAL: 0,
                "SECTORIAL_ONLY": 0,
            },
            "attention_unet_reused_count": len(clinical_res.get("caries_suspicions", [])),
            "attention_unet_new_runs_count": 0,
            "attention_unet_total_saved_runs": 0,
            "sectorial_duration_ms": 0.0,
            "fused_caries_suspicions": [],
            "roi_a_full_comparisons": [],
            "roi_a_full_changed_count": 0,
        }
        active_lesions_for_effnet = list(clinical_res.get("caries_suspicions", []))
        eff_att_map = dict(raw_att_by_caries)

        if enable_multiscale_sectorial and self.orchestrator.caries_adapter is not None:
            global_for_fusion = [
                {
                    "id": c["caries_id"],
                    "box": tuple(float(v) for v in c["box"]),
                    "conf": float(c["confidence"]),
                    "class_label": c.get("class_label", "suspected_caries"),
                }
                for c in clinical_res.get("caries_suspicions", [])
            ]
            sec_out = run_sectorial_caries_inference(
                rgb_img,
                self.orchestrator.caries_adapter,
                clinical_res.get("teeth", []),
                strategy=sectorial_strategy,
                operating_point="canonical",
                request_id_prefix=f"{run_id}_sec",
            )
            fusion_out = fuse_global_and_sectorial_detections(
                global_for_fusion,
                sec_out["deduped_sectorial_detections"],
                clinical_res.get("teeth", []),
                orig_w=orig_w,
                orig_h=orig_h,
            )
            clin_by_id = {c["caries_id"]: c for c in clinical_res.get("caries_suspicions", [])}
            findings_status = (
                clinical_res.get("v6_clinical_enhancements", {}).get("findings_status")
                or ("SUCCESS" if clinical_res.get("other_findings") else "EMPTY")
            )
            eff_sev_template = (
                dict(clinical_res["caries_suspicions"][0]["severity_assessment"])
                if clinical_res.get("caries_suspicions")
                else {
                    "model": "efficientnet_b0_a32_exp_c_ep76",
                    "status": "BLOCKED_PROVENANCE",
                    "predicted_severity": None,
                    "clinical_use_blocked": True,
                    "reason": "Clasificador EfficientNet-B0 bloqueado en compuerta clínica.",
                }
            )
            fused_caries_list: List[Dict[str, Any]] = []
            fused_att_map: Dict[str, Dict[str, Any]] = {}
            att_reused = 0
            att_new = 0
            for fdet in fusion_out["fused_detections"]:
                fcid = fdet["id"]
                fbox = [int(round(v)) for v in fdet["box"]]
                assoc_fdi = fdet.get("associated_fdi")
                assoc_status = fdet.get("association_status", "ORPHAN_UNASSOCIATED")
                t_match = teeth_by_fdi.get(str(assoc_fdi)) if assoc_fdi else None

                reused_seg: Optional[Dict[str, Any]] = None
                if fdet.get("global_detection_ids"):
                    orig_c = clin_by_id.get(fdet["global_detection_ids"][0])
                    if orig_c is not None and box_iou(tuple(float(v) for v in fdet["box"]), tuple(float(v) for v in orig_c["box"])) >= 0.75:
                        reused_seg = dict(raw_att_by_caries.get(orig_c["caries_id"]) or orig_c.get("segmentation_mask") or {})

                if reused_seg is not None:
                    seg_block = reused_seg
                    att_reused += 1
                    seg_block["attention_unet_dedup_reused"] = True
                elif self.orchestrator.attention_adapter is not None:
                    seg_block = _segment_single_caries_attention_unet(
                        self.orchestrator.attention_adapter,
                        rgb_img,
                        c_box=fdet["box"],
                        c_id=fcid,
                        assoc_fdi=assoc_fdi,
                        run_id=run_id,
                        orig_w=orig_w,
                        orig_h=orig_h,
                    )
                    seg_block["attention_unet_dedup_reused"] = False
                    att_new += 1
                else:
                    seg_block = {
                        "polygons_pixel": [],
                        "polygons_normalized": [],
                        "mask_area_pixels": 0,
                        "unet_status": "NOT_RUN",
                        "threshold_used": LOCKED_THRESHOLD,
                    }

                if enable_mask_tooth_restriction:
                    existing_vr = seg_block.get("visual_restricted")
                    same_fdi = isinstance(existing_vr, dict) and str(existing_vr.get("associated_fdi") or "") == str(assoc_fdi or "")
                    if not (reused_seg is not None and same_fdi):
                        seg_block["visual_restricted"] = restrict_caries_mask_to_tooth(
                            seg_block,
                            t_match,
                            assoc_status,
                            orig_w=orig_w,
                            orig_h=orig_h,
                        )

                cross_findings = False
                for fo in clinical_res.get("other_findings", []):
                    if box_iou(tuple(float(v) for v in fdet["box"]), tuple(float(v) for v in fo["box"])) > 0.25:
                        cross_findings = True
                        break

                fused_item: Dict[str, Any] = {
                    "caries_id": fcid,
                    "class_label": fdet.get("class_label", "suspected_caries"),
                    "confidence": round(float(fdet["conf"]), 4),
                    "box": fbox,
                    "box_normalized": fdet["box_normalized"],
                    "associated_fdi": assoc_fdi,
                    "candidate_fdis": fdet.get("candidate_fdis", []),
                    "association_confidence": fdet.get("association_score", 0.0),
                    "association_status": assoc_status,
                    "detection_origin": fdet["detection_origin"],
                    "global_detection_ids": fdet.get("global_detection_ids", []),
                    "sectorial_detection_ids": fdet.get("sectorial_detection_ids", []),
                    "member_detections": fdet.get("member_detections", []),
                    "crop_origin_type": "PANORAMIC_SECTORIAL_CROP" if fdet["detection_origin"] != ORIGIN_GLOBAL_ONLY else "PANORAMIC_FULL",
                    "is_real_periapical": False,
                    "findings_cross_detected": cross_findings,
                    "segmentation_mask": seg_block,
                    "severity_assessment": dict(eff_sev_template),
                    "provider_origin": "official",
                }
                if enable_anatomical_priority:
                    fused_item["anatomical_priority"] = compute_anatomical_priority_for_caries(
                        fused_item,
                        clinical_res.get("teeth", []),
                        clinical_res.get("other_findings", []),
                        findings_status=findings_status,
                        orientation_info=clinical_res.get("arch_orientation"),
                    )
                fused_caries_list.append(fused_item)
                fused_att_map[fcid] = seg_block

            active_lesions_for_effnet = fused_caries_list
            eff_att_map = fused_att_map
            v6_multiscale_summary = {
                "enabled": True,
                "strategy": sectorial_strategy,
                "windows_count": sec_out["windows_count"],
                "global_count": fusion_out["global_count"],
                "sectorial_deduped_count": fusion_out["sectorial_deduped_count"],
                "intra_sectorial_duplicates_merged": sec_out["intra_sectorial_duplicates_merged"],
                "fused_count": fusion_out["fused_count"],
                "origin_counts": fusion_out["origin_counts"],
                "attention_unet_reused_count": att_reused,
                "attention_unet_new_runs_count": att_new,
                "attention_unet_total_saved_runs": sec_out["intra_sectorial_duplicates_merged"] + fusion_out["matched_both_branches_count"],
                "sectorial_duration_ms": sec_out["duration_ms"],
                "fused_caries_suspicions": fused_caries_list,
                "roi_a_full_comparisons": [],
                "roi_a_full_changed_count": 0,
            }

        flagged_fdis = set()
        t_exp0 = time.perf_counter()
        dual_lesion_results: List[Dict[str, Any]] = []
        roi_a_full_comparisons: List[Dict[str, Any]] = []
        policy_counts: Counter = Counter()

        for c_susp in active_lesions_for_effnet:
            cid = c_susp["caries_id"]
            cbox = c_susp["box"]
            assoc_fdi = c_susp.get("associated_fdi")
            assoc_status = c_susp.get("association_status", "ORPHAN_UNASSOCIATED")
            if assoc_fdi:
                flagged_fdis.add(str(assoc_fdi))
            t_match = teeth_by_fdi.get(str(assoc_fdi)) if assoc_fdi else None

            roi_bundle = build_dual_rois_for_caries_detection(
                rgb_canvas=rgb_img,
                caries_box=cbox,
                associated_tooth=t_match,
                assoc_status=assoc_status,
                other_findings=clinical_res.get("other_findings", []),
                att_segmentation=eff_att_map.get(cid),
                allow_focal_fallback_to_b20=allow_focal_fallback_to_b20,
            )

            eff_b_key = roi_b_strategy
            fallback_used = False
            fallback_reason = None
            if roi_b_strategy == "E_AttUNet_Mask_20pct" and roi_bundle["focal_fallback_used"]:
                eff_b_key = roi_bundle["preferred_focal_strategy"]
                fallback_used = True
                fallback_reason = roi_bundle["focal_fallback_reason"]

            ev_a = _run_frozen_effnet_on_crop(
                self.eff_adapter,
                roi_bundle["strategies"].get(roi_a_strategy),
                radiograph_id=eff_radiograph_id,
                analysis_id=analysis_id,
                roi_id=f"{analysis_id}__{cid}__{roi_a_strategy}",
                run_id=run_id,
                det_id=cid,
                ref_raster_sha=ref_sha,
                fdi=assoc_fdi,
                fdi_assoc_status=assoc_status,
            )
            ev_b = _run_frozen_effnet_on_crop(
                self.eff_adapter,
                roi_bundle["strategies"].get(eff_b_key),
                radiograph_id=eff_radiograph_id,
                analysis_id=analysis_id,
                roi_id=f"{analysis_id}__{cid}__{eff_b_key}",
                run_id=run_id,
                det_id=cid,
                ref_raster_sha=ref_sha,
                fdi=assoc_fdi,
                fdi_assoc_status=assoc_status,
            )

            eval_fn = (
                evaluate_dual_roi_max_confidence_severity_tie_v1
                if policy_id == POLICY_DUAL_ROI_MAX_CONFIDENCE_SEVERITY_TIE_V1
                else evaluate_dual_roi_max_severity_v1
            )
            decision = eval_fn(
                ev_a,
                ev_b,
                contract_mode=CONTRACT_MODE_LIVE_STRICT,
                roi_a_strategy=roi_a_strategy,
                roi_b_strategy=eff_b_key,
                radiograph_id=eff_radiograph_id,
                reference_raster_sha256=ref_sha,
                analysis_id=analysis_id,
                analysis_run_id=run_id,
                detection_id=cid,
                associated_fdi=assoc_fdi,
                fdi_assoc_status=assoc_status,
                require_confirmed_association=require_confirmed_association,
                fallback_used=fallback_used,
                fallback_reason=fallback_reason,
            )
            decision["experimental_internal_run_id"] = experimental_internal_run_id
            decision["run_id_linkage"] = {
                "persisted_analysis_run_id": run_id,
                "experimental_internal_run_id": experimental_internal_run_id,
                "linked": True,
            }
            decision["overlapping_findings_count"] = len(roi_bundle["overlapping_findings"])
            decision["tooth_polygon_used"] = roi_bundle["tooth_polygon_used"]
            decision["att_unet_mask_coord_verified"] = roi_bundle["att_unet_mask_coord_verified"]
            decision["efficientnet_version"] = self.eff_adapter.integrity.get("version_tag") or OFFICIAL_CLASSIFIER_VERSION
            decision["efficientnet_sha256"] = OFFICIAL_CLASSIFIER_SHA256
            decision["experimental_status"] = "EXPERIMENTAL_QA_ONLY_UNVALIDATED"
            decision["clinical_gate_preserved"] = clinical_res["clinical_governance"]["severity_status"]
            decision["detection_origin"] = c_susp.get("detection_origin", ORIGIN_GLOBAL_ONLY)
            decision["global_detection_ids"] = c_susp.get("global_detection_ids", [cid])
            decision["sectorial_detection_ids"] = c_susp.get("sectorial_detection_ids", [])

            if evaluate_roi_a_full_comparison:
                ev_a_full = _run_frozen_effnet_on_crop(
                    self.eff_adapter,
                    roi_bundle["strategies"].get("A_Tooth_Full"),
                    radiograph_id=eff_radiograph_id,
                    analysis_id=analysis_id,
                    roi_id=f"{analysis_id}__{cid}__A_Tooth_Full",
                    run_id=run_id,
                    det_id=cid,
                    ref_raster_sha=ref_sha,
                    fdi=assoc_fdi,
                    fdi_assoc_status=assoc_status,
                )
                dec_full = eval_fn(
                    ev_a_full,
                    ev_b,
                    contract_mode=CONTRACT_MODE_LIVE_STRICT,
                    roi_a_strategy="A_Tooth_Full",
                    roi_b_strategy=eff_b_key,
                    radiograph_id=eff_radiograph_id,
                    reference_raster_sha256=ref_sha,
                    analysis_id=analysis_id,
                    analysis_run_id=run_id,
                    detection_id=cid,
                    associated_fdi=assoc_fdi,
                    fdi_assoc_status=assoc_status,
                    require_confirmed_association=require_confirmed_association,
                    fallback_used=fallback_used,
                    fallback_reason=fallback_reason,
                )
                inf_a_c = ev_a.get("inference") or {}
                inf_a_f = ev_a_full.get("inference") or {}
                roi_a_full_comparisons.append({
                    "detection_id": cid,
                    "associated_fdi": assoc_fdi,
                    "crown65_acceptance": ev_a.get("acceptance_status"),
                    "crown65_roi_a_severity": inf_a_c.get("predicted_class"),
                    "crown65_roi_a_conf": inf_a_c.get("confidence"),
                    "full_acceptance": ev_a_full.get("acceptance_status"),
                    "full_roi_a_severity": inf_a_f.get("predicted_class"),
                    "full_roi_a_conf": inf_a_f.get("confidence"),
                    "policy_suggested_with_crown65": decision.get("suggested_severity"),
                    "policy_suggested_with_full": dec_full.get("suggested_severity"),
                    "changed_policy_suggestion": decision.get("suggested_severity") != dec_full.get("suggested_severity"),
                })

            if crops_out_dir is not None:
                crop_a_rec = roi_bundle["strategies"].get(roi_a_strategy)
                crop_b_rec = roi_bundle["strategies"].get(eff_b_key)
                if crop_a_rec and crop_a_rec.get("crop_rgb_uint8") is not None:
                    fname_a = f"{run_id}_{cid}_roi_a_{roi_a_strategy}.png"
                    Image.fromarray(crop_a_rec["crop_rgb_uint8"], mode="RGB").save(crops_out_dir / fname_a, format="PNG")
                    decision["roi_a"]["crop_png_filename"] = fname_a
                    decision["roi_a"]["crop_png_path"] = str(crops_out_dir / fname_a)
                if crop_b_rec and crop_b_rec.get("crop_rgb_uint8") is not None:
                    fname_b = f"{run_id}_{cid}_roi_b_{eff_b_key}.png"
                    Image.fromarray(crop_b_rec["crop_rgb_uint8"], mode="RGB").save(crops_out_dir / fname_b, format="PNG")
                    decision["roi_b"]["crop_png_filename"] = fname_b
                    decision["roi_b"]["crop_png_path"] = str(crops_out_dir / fname_b)

            dual_lesion_results.append(decision)
            policy_counts[decision["suggested_severity"] or "ABSTAINED"] += 1

        control_teeth_results: List[Dict[str, Any]] = []
        if evaluate_unflagged_controls:
            for t in clinical_res.get("teeth", []):
                fdi_val = str(t.get("fdi") or "")
                if not fdi_val or fdi_val in flagged_fdis:
                    continue
                c_box, c_mode = crown65_box(t["box"], fdi_val, "CONFIRMED", orig_w, orig_h)
                crop_ctrl = extract_raw_crop_record(rgb_img, c_box, "A_Tooth_Crown65", c_mode != "SKIPPED_NO_TOOTH", c_mode)
                ev_ctrl = _run_frozen_effnet_on_crop(
                    self.eff_adapter,
                    crop_ctrl,
                    radiograph_id=eff_radiograph_id,
                    analysis_id=analysis_id,
                    roi_id=f"{analysis_id}__CTRL_{fdi_val}__A_Tooth_Crown65",
                    run_id=run_id,
                    det_id="NONE_CONTROL_NO_CARIES",
                    ref_raster_sha=ref_sha,
                    fdi=fdi_val,
                    fdi_assoc_status="NO_CARIES_DETECTED_CONTROL",
                )
                control_teeth_results.append({
                    "fdi": fdi_val,
                    "focal_status": "NO_APLICABLE",
                    "roi_a_eval": ev_ctrl,
                    "warning": "Ausencia de deteccion YOLO11-Caries no equivale a D0 ni aplica politica focal.",
                })

        exp_ms = round((time.perf_counter() - t_exp0) * 1000.0, 2)
        total_ms = round((time.perf_counter() - t_total0) * 1000.0, 2)
        peak_vram_mb = (
            round(float(torch.cuda.max_memory_allocated()) / (1024.0 * 1024.0), 2)
            if use_cuda_metrics
            else None
        )
        v6_multiscale_summary["roi_a_full_comparisons"] = roi_a_full_comparisons
        v6_multiscale_summary["roi_a_full_changed_count"] = sum(
            1 for item in roi_a_full_comparisons if item.get("changed_policy_suggestion")
        )
        return {
            "clinical_orchestrator_output": clinical_res,
            "experimental_isolated_5ia_extension": {
                "scope": "EXPERIMENTAL_ISOLATED_UNVALIDATED_NOT_FOR_CLINICAL_USE",
                "qa_only": True,
                "clinical_certification": False,
                "contract_mode": CONTRACT_MODE_LIVE_STRICT,
                "radiograph_id": eff_radiograph_id,
                "analysis_run_id": run_id,
                "experimental_internal_run_id": experimental_internal_run_id,
                "run_id_linkage": {
                    "persisted_analysis_run_id": run_id,
                    "experimental_internal_run_id": experimental_internal_run_id,
                    "linked": True,
                },
                "reference_raster_sha256": ref_sha,
                "persisted_to_clinical_db": False,
                "persisted_as_clinical_prediction": False,
                "single_efficientnet_instance_reused": True,
                "locks_verified": self.locks_verified,
                "policy_id": policy_id,
                "policy_version": (
                    POLICY_DUAL_ROI_MAX_CONFIDENCE_SEVERITY_TIE_VERSION
                    if policy_id == POLICY_DUAL_ROI_MAX_CONFIDENCE_SEVERITY_TIE_V1
                    else "1.0.0"
                ),
                "selection_reason_counts": dict(
                    Counter(str(d.get("selection_reason") or "LEGACY") for d in dual_lesion_results)
                ),
                "efficientnet_version": self.eff_adapter.integrity.get("version_tag") or OFFICIAL_CLASSIFIER_VERSION,
                "efficientnet_sha256": OFFICIAL_CLASSIFIER_SHA256,
                "selected_strategies": {"roi_a": roi_a_strategy, "roi_b_requested": roi_b_strategy},
                "v6_config": {
                    "enable_multiscale_sectorial": bool(enable_multiscale_sectorial),
                    "sectorial_strategy": sectorial_strategy if enable_multiscale_sectorial else None,
                    "enable_mask_tooth_restriction": bool(enable_mask_tooth_restriction),
                    "enable_anatomical_priority": bool(enable_anatomical_priority),
                    "evaluate_roi_a_full_comparison": bool(evaluate_roi_a_full_comparison),
                },
                "v6_multiscale": v6_multiscale_summary,
                "clinical_4ia_ms": clinical_ms,
                "experimental_inference_ms": exp_ms,
                "total_5ia_ms": total_ms,
                "gpu_vram_peak_mb": peak_vram_mb,
                "qa_crops_dir": str(crops_out_dir) if crops_out_dir is not None else None,
                "models_executed_technically": [
                    "YOLO11-Tooth V12 A0",
                    "YOLO11-Findings V29 A2",
                    "YOLO11-Caries V26.1 A0",
                    "Attention U-Net V31 EXP3.2",
                    "EfficientNet-B0 A3.2 Exp C ep76 (EXPERIMENTAL ISOLATED)",
                ],
                "clinical_pipeline_status_preserved": clinical_res["status"],
                "clinical_efficientnet_status_preserved": clinical_res["clinical_governance"]["severity_status"],
                "lesion_dual_roi_decisions": dual_lesion_results,
                "lesion_suggested_severity_counts": dict(policy_counts),
                "control_dental_regions_count": len(control_teeth_results),
                "control_dental_regions_sample": control_teeth_results[:6],
            },
        }
