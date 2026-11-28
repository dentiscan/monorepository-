"""
inference/intraoral/intraoral_pipeline.py
Pipeline desacoplado y portable para el análisis de Fotografías Intraorales (Flujo Paciente).
Orquesta los 5 modelos YOLO11 entrenados para fotografía RGB dental móvil:
1. Segmentación de instancias (Dientes, Caries, Cavidad, Fisura).
2. Detección Intraoral Cam (Caries, Cavidad, Empaste, Normal, Placa, Tinción).
3. Detección dedicada Caries 2 (Caries visual).
4. Detección de patología oral (Cálculo, Cáncer [suprimido], Caries, Gingivitis, Úlcera).
5. Clasificación global de escena / triaje.
"""

import os
import sys
import time
import uuid
from pathlib import Path
from typing import Dict, List, Any, Tuple, Optional, Union
from PIL import Image
import numpy as np
import torch
from ultralytics import YOLO

# Imports locales robustos
current_dir = Path(__file__).resolve().parent
if str(current_dir) not in sys.path:
    sys.path.insert(0, str(current_dir))

handoff_root = current_dir.parent.parent
shared_dir = handoff_root / "inference" / "shared"
if str(shared_dir) not in sys.path:
    sys.path.insert(0, str(shared_dir))

from geometry import (
    compute_iou,
    clamp_box,
    normalize_box,
    polygons_to_normalized
)
from exceptions import ModelLoadingError
from image_validator import IntraoralImageValidator, ImageValidationError
from clinical_filter import IntraoralClinicalFilter, CLINICAL_DISCLAIMER_TEXT


class IntraoralPhotoPipeline:
    """
    Pipeline de análisis visual para fotografías intraorales capturadas con smartphone.
    
    Principios de Operación para el Flujo del PACIENTE:
    1. Desacoplamiento total del flujo radiográfico: no aplica numeración FDI ni severidad D1-D3.
    2. Filtrado bioético: suprime afirmaciones oncológicas ('cancer') por falta de recall suficiente.
    3. Reconciliación multifactor: un resultado global 'Normal' no anula detecciones focales de placa o caries.
    4. Toda inferencia requiere revisión odontológica presencial (requires_odontological_review = True).
    5. Coordenadas duales: píxeles nativos y normalizados [0.0, 1.0] para CustomPaint en Flutter.
    """

    SUPPORTED_VIEWS = {"frontal", "superior", "inferior", "unspecified"}

    # Definición anatómica formal de Región de Interés (ROI) bucal por vista
    # Coordenadas normalizadas [x_min, y_min, x_max, y_max] sobre fotografía canónica vertical
    # Regla: 100% del ancho canónico (x: 0.0 a 1.0) para captar piezas posteriores y molares sin recorte artificial.
    # Franjas verticales: franja superior excluye rostro/nariz, franja inferior excluye mentón/cuello.
    DEFAULT_VIEW_ROIS = {
        "frontal": {
            "x_min": 0.0,
            "y_min": 0.28,
            "x_max": 1.0,
            "y_max": 0.74,
            "description": "Región bucal central frontal de ancho completo: dientes anteriores y posteriores, encías; excluye nariz (arriba), mentón y cuello (abajo)"
        },
        "superior": {
            "x_min": 0.0,
            "y_min": 0.22,
            "x_max": 1.0,
            "y_max": 0.78,
            "description": "Arcada superior y paladar de ancho completo: abarca superficie oclusal y vestibular completa; excluye nariz y tercio facial superior"
        },
        "inferior": {
            "x_min": 0.0,
            "y_min": 0.24,
            "x_max": 1.0,
            "y_max": 0.76,
            "description": "Arcada inferior de ancho completo: abarca dientes y encías inferiores en toda la extensión; excluye mentón y cuello"
        }
    }

    def __init__(self,
                 models_dir: Optional[Union[str, Path]] = None,
                 device: Optional[str] = None):
        """
        Inicializa los modelos YOLO11 intraorales.
        """
        if models_dir is None:
            self.models_dir = handoff_root / "models" / "intraoral"
        else:
            self.models_dir = Path(models_dir)

        if device is None:
            self.device = "cuda" if torch.cuda.is_available() else "cpu"
        else:
            self.device = device

        self.seg_weights = self.models_dir / "best_intraoral_caries_segmentation.pt"
        self.cam_weights = self.models_dir / "best_intraoral_cam_detection.pt"
        self.caries2_weights = self.models_dir / "best_intraoral_caries2_detection.pt"
        self.disease_weights = self.models_dir / "best_oral_disease_detection.pt"
        self.cls_weights = self.models_dir / "best_oral_image_classification.pt"

        self._load_models()

    def _load_models(self):
        """Carga en memoria los 5 modelos YOLO11."""
        for p in [self.seg_weights, self.cam_weights, self.caries2_weights, self.disease_weights, self.cls_weights]:
            if not p.exists():
                raise ModelLoadingError(f"Checkpoint intraoral no encontrado: {p}")

        self.seg_model = YOLO(str(self.seg_weights))
        self.cam_model = YOLO(str(self.cam_weights))
        self.caries2_model = YOLO(str(self.caries2_weights))
        self.disease_model = YOLO(str(self.disease_weights))
        self.cls_model = YOLO(str(self.cls_weights))

    def analyze(self,
                image_input: Union[bytes, str, Path, Image.Image],
                photo_view: str = "frontal",
                conf_threshold: float = 0.25,
                iou_threshold: float = 0.45,
                allow_research_mode: bool = False,
                request_id: Optional[str] = None,
                patient_id: Optional[str] = None,
                image_id: Optional[str] = None,
                custom_roi: Optional[Dict[str, float]] = None,
                roi_applied: bool = False) -> Dict[str, Any]:
        """
        Ejecuta el análisis combinado de los 5 modelos sobre una fotografía intraoral,
        restringiendo estrictamente la inferencia a una Región de Interés (ROI) bucal.
        Excluye nariz, mentón, ojos, frente y tejidos faciales externos antes de la IA.
        """
        t_start = time.perf_counter()

        # 1. Validación de vista
        norm_view = photo_view.lower().strip()
        if norm_view not in self.SUPPORTED_VIEWS:
            norm_view = "unspecified"

        # 2. Validación de imagen y metadatos de calidad (después de exif_transpose)
        img_pil, metadata = IntraoralImageValidator.validate_and_decode(image_input, modality="intraoral_photo")
        img_w = metadata["processed_width"]
        img_h = metadata["processed_height"]

        # 2.1 Extracción de Región de Interés (ROI) bucal para eliminar nariz, mentón y mejillas
        is_framed_clinical = bool(
            custom_roi and custom_roi.get("image_coordinate_space") == "FRAMED_CLINICAL"
        )
        is_pre_cropped = (
            not is_framed_clinical and (
                roi_applied or
                (custom_roi and (
                    custom_roi.get("roi_applied") is True or
                    custom_roi.get("image_coordinate_space") == "CLINICAL_CROP" or
                    (float(custom_roi.get("x_min", -1)) == 0.0 and
                     float(custom_roi.get("y_min", -1)) == 0.0 and
                     float(custom_roi.get("x_max", -1)) == 1.0 and
                     float(custom_roi.get("y_max", -1)) == 1.0)
                ))
            )
        )

        if is_pre_cropped:
            roi_spec = {
                "x_min": 0.0,
                "y_min": 0.0,
                "x_max": 1.0,
                "y_max": 1.0,
                "description": f"Recorte clinico previo de ancho completo para vista {norm_view} (sin segundo recorte)",
                "roi_applied": True
            }
        else:
            roi_spec = self.DEFAULT_VIEW_ROIS.get(norm_view, self.DEFAULT_VIEW_ROIS["frontal"]).copy()

        if custom_roi and isinstance(custom_roi, dict) and not is_pre_cropped:
            try:
                c_xmin = float(custom_roi.get("x_min", roi_spec["x_min"]))
                c_ymin = float(custom_roi.get("y_min", roi_spec["y_min"]))
                c_xmax = float(custom_roi.get("x_max", roi_spec["x_max"]))
                c_ymax = float(custom_roi.get("y_max", roi_spec["y_max"]))
                roi_spec["x_min"] = max(0.0, min(1.0, c_xmin))
                roi_spec["y_min"] = max(0.0, min(1.0, c_ymin))
                roi_spec["x_max"] = max(roi_spec["x_min"], min(1.0, c_xmax))
                roi_spec["y_max"] = max(roi_spec["y_min"], min(1.0, c_ymax))
                roi_spec["description"] = f"ROI bucal ZONA B para vista {norm_view} sobre fotografia clinica ZONA A"
                roi_spec["coordinate_space"] = "FRAMED_CLINICAL"
            except Exception:
                pass

        roi_x1 = max(0, int(img_w * roi_spec["x_min"]))
        roi_y1 = max(0, int(img_h * roi_spec["y_min"]))
        roi_x2 = min(img_w, int(img_w * roi_spec["x_max"]))
        roi_y2 = min(img_h, int(img_h * roi_spec["y_max"]))
        roi_w = max(1, roi_x2 - roi_x1)
        roi_h = max(1, roi_y2 - roi_y1)

        # Recorte anatómico real: la IA solo recibe la cavidad bucal
        img_roi = img_pil.crop((roi_x1, roi_y1, roi_x2, roi_y2))

        timings = {}

        # 3. Clasificación Global / Triaje (YOLO11n-cls, 224px sobre ROI bucal)
        t0 = time.perf_counter()
        cls_results = self.cls_model.predict(
            source=img_roi,
            imgsz=224,
            device=self.device,
            verbose=False
        )[0]
        timings["classification_ms"] = round((time.perf_counter() - t0) * 1000, 2)

        cls_probs = {}
        top1_name = "Normal"
        top1_conf = 0.0
        if cls_results.probs is not None:
            probs_data = cls_results.probs.data.cpu().numpy()
            for idx, p_val in enumerate(probs_data):
                c_name = self.cls_model.names.get(idx, f"class_{idx}")
                cls_probs[c_name] = round(float(p_val), 4)
            top1_idx = int(cls_results.probs.top1)
            top1_name = self.cls_model.names.get(top1_idx, "Normal")
            top1_conf = round(float(cls_results.probs.top1conf.cpu().item()), 4)

        # 4. Segmentación de Instancias (YOLO11n-seg, 640px sobre ROI bucal)
        t0 = time.perf_counter()
        seg_results = self.seg_model.predict(
            source=img_roi,
            conf=conf_threshold,
            iou=iou_threshold,
            imgsz=640,
            device=self.device,
            verbose=False
        )[0]
        timings["segmentation_ms"] = round((time.perf_counter() - t0) * 1000, 2)

        segmentation_items = []
        raw_candidates = []

        if seg_results.boxes is not None and len(seg_results.boxes) > 0:
            boxes_data = seg_results.boxes
            has_masks = seg_results.masks is not None
            for idx, b in enumerate(boxes_data):
                coords = b.xyxy[0].cpu().numpy().tolist()
                clamped_roi = clamp_box(coords, (roi_h, roi_w))
                # Reproyección matemática exacta ROI -> Imagen Canónica Original
                orig_coords = [
                    roi_x1 + clamped_roi[0],
                    roi_y1 + clamped_roi[1],
                    roi_x1 + clamped_roi[2],
                    roi_y1 + clamped_roi[3],
                ]
                clamped_orig = clamp_box(orig_coords, (img_h, img_w))
                norm_box = normalize_box(clamped_orig, img_w, img_h)
                norm_roi_box = normalize_box(clamped_roi, roi_w, roi_h)

                cls_id = int(b.cls[0].cpu().item())
                label = self.seg_model.names.get(cls_id, f"seg_{cls_id}")
                conf = float(b.conf[0].cpu().item())

                polys_px = []
                polys_norm = []
                if has_masks and idx < len(seg_results.masks):
                    m_poly = seg_results.masks[idx].xy
                    for p_arr in m_poly:
                        if len(p_arr) >= 3:
                            r_pts = p_arr.astype(int).tolist()
                            orig_pts = [[roi_x1 + pt[0], roi_y1 + pt[1]] for pt in r_pts]
                            polys_px.append(orig_pts)
                    polys_norm = polygons_to_normalized(polys_px, img_w, img_h)

                item = {
                    "label": label,
                    "confidence": round(conf, 4),
                    "box": list(clamped_orig),
                    "box_normalized": norm_box,
                    "roi_box": list(clamped_roi),
                    "roi_box_normalized": norm_roi_box,
                    "polygons_pixel": polys_px,
                    "polygons_normalized": polys_norm,
                    "source_model": "yolo11n_seg_caries_tooth"
                }

                if label.lower() == "tooth":
                    segmentation_items.append(item)
                else:
                    raw_candidates.append(item)

        # 5. Detección Intraoral Cam (YOLO11n, 640px sobre ROI bucal)
        t0 = time.perf_counter()
        cam_results = self.cam_model.predict(
            source=img_roi,
            conf=conf_threshold,
            iou=iou_threshold,
            imgsz=640,
            device=self.device,
            verbose=False
        )[0]
        timings["intraoral_cam_ms"] = round((time.perf_counter() - t0) * 1000, 2)

        if cam_results.boxes is not None:
            for b in cam_results.boxes:
                coords = b.xyxy[0].cpu().numpy().tolist()
                clamped_roi = clamp_box(coords, (roi_h, roi_w))
                orig_coords = [
                    roi_x1 + clamped_roi[0],
                    roi_y1 + clamped_roi[1],
                    roi_x1 + clamped_roi[2],
                    roi_y1 + clamped_roi[3],
                ]
                clamped_orig = clamp_box(orig_coords, (img_h, img_w))
                cls_id = int(b.cls[0].cpu().item())
                label = self.cam_model.names.get(cls_id, f"cam_{cls_id}")
                conf = float(b.conf[0].cpu().item())
                if label.lower() != "normal":
                    raw_candidates.append({
                        "label": label,
                        "confidence": round(conf, 4),
                        "box": list(clamped_orig),
                        "box_normalized": normalize_box(clamped_orig, img_w, img_h),
                        "roi_box": list(clamped_roi),
                        "roi_box_normalized": normalize_box(clamped_roi, roi_w, roi_h),
                        "polygons_pixel": [],
                        "polygons_normalized": [],
                        "source_model": "yolo11n_intraoral_cam"
                    })

        # 6. Detección Caries 2 dedicada (YOLO11n, 640px sobre ROI bucal)
        t0 = time.perf_counter()
        caries2_results = self.caries2_model.predict(
            source=img_roi,
            conf=conf_threshold,
            iou=iou_threshold,
            imgsz=640,
            device=self.device,
            verbose=False
        )[0]
        timings["caries2_ms"] = round((time.perf_counter() - t0) * 1000, 2)

        if caries2_results.boxes is not None:
            for b in caries2_results.boxes:
                coords = b.xyxy[0].cpu().numpy().tolist()
                clamped_roi = clamp_box(coords, (roi_h, roi_w))
                orig_coords = [
                    roi_x1 + clamped_roi[0],
                    roi_y1 + clamped_roi[1],
                    roi_x1 + clamped_roi[2],
                    roi_y1 + clamped_roi[3],
                ]
                clamped_orig = clamp_box(orig_coords, (img_h, img_w))
                conf = float(b.conf[0].cpu().item())
                raw_candidates.append({
                    "label": "Caries",
                    "confidence": round(conf, 4),
                    "box": list(clamped_orig),
                    "box_normalized": normalize_box(clamped_orig, img_w, img_h),
                    "roi_box": list(clamped_roi),
                    "roi_box_normalized": normalize_box(clamped_roi, roi_w, roi_h),
                    "polygons_pixel": [],
                    "polygons_normalized": [],
                    "source_model": "yolo11n_caries2_dedicated"
                })

        # 7. Detección Oral Disease (YOLO11n, 640px sobre ROI bucal)
        t0 = time.perf_counter()
        disease_results = self.disease_model.predict(
            source=img_roi,
            conf=conf_threshold,
            iou=iou_threshold,
            imgsz=640,
            device=self.device,
            verbose=False
        )[0]
        timings["oral_disease_ms"] = round((time.perf_counter() - t0) * 1000, 2)

        if disease_results.boxes is not None:
            for b in disease_results.boxes:
                coords = b.xyxy[0].cpu().numpy().tolist()
                clamped_roi = clamp_box(coords, (roi_h, roi_w))
                orig_coords = [
                    roi_x1 + clamped_roi[0],
                    roi_y1 + clamped_roi[1],
                    roi_x1 + clamped_roi[2],
                    roi_y1 + clamped_roi[3],
                ]
                clamped_orig = clamp_box(orig_coords, (img_h, img_w))
                cls_id = int(b.cls[0].cpu().item())
                label = self.disease_model.names.get(cls_id, f"disease_{cls_id}")
                conf = float(b.conf[0].cpu().item())
                raw_candidates.append({
                    "label": label,
                    "confidence": round(conf, 4),
                    "box": list(clamped_orig),
                    "box_normalized": normalize_box(clamped_orig, img_w, img_h),
                    "roi_box": list(clamped_roi),
                    "roi_box_normalized": normalize_box(clamped_roi, roi_w, roi_h),
                    "polygons_pixel": [],
                    "polygons_normalized": [],
                    "source_model": "yolo11n_oral_disease"
                })

        # 8. Supresión de duplicados (NMS inter-modelo) y Filtro Clínico
        deduped_candidates = self._deduplicate_findings(raw_candidates, iou_thresh=0.50)
        filtered_findings, cancer_count, safety_advisories = IntraoralClinicalFilter.filter_findings(
            deduped_candidates, allow_research_mode=allow_research_mode
        )

        # 9. Reconciliación con triaje global
        detected_labels = [f["label"] for f in filtered_findings]
        clinical_notes = IntraoralClinicalFilter.reconcile(top1_name, detected_labels)
        clinical_notes.extend(safety_advisories)

        # 10. Métrica de extensión de caries orientativa
        def _check_box_overlap(b_tooth, b_find):
            ix1 = max(b_tooth[0], b_find[0])
            iy1 = max(b_tooth[1], b_find[1])
            ix2 = min(b_tooth[2], b_find[2])
            iy2 = min(b_tooth[3], b_find[3])
            if ix2 > ix1 and iy2 > iy1:
                inter = (ix2 - ix1) * (iy2 - iy1)
                a_find = (b_find[2] - b_find[0]) * (b_find[3] - b_find[1])
                return (inter / float(a_find) > 0.15) if a_find > 0 else False
            return False

        evaluable_teeth = len(segmentation_items)
        caries_findings = [f for f in filtered_findings if f["label"].lower() in {"caries", "cavity", "crack"}]

        if evaluable_teeth > 0:
            teeth_with_caries = 0
            for t in segmentation_items:
                if any(_check_box_overlap(t["box"], cf["box"]) for cf in caries_findings):
                    teeth_with_caries += 1
            extension_pct = round((teeth_with_caries / float(evaluable_teeth)) * 100.0, 1)
            is_calculable = True
            if extension_pct == 0.0:
                level_code = "SIN_SOSPECHAS"
                level_label = "Sin sospechas detectadas"
            elif extension_pct <= 15.0:
                level_code = "ATENCION_BAJA"
                level_label = "Atención baja"
            elif extension_pct <= 30.0:
                level_code = "ATENCION_MODERADA"
                level_label = "Atención moderada"
            elif extension_pct <= 50.0:
                level_code = "ATENCION_ALTA"
                level_label = "Atención alta"
            else:
                level_code = "ATENCION_MUY_ALTA"
                level_label = "Atención muy alta"
            calc_explanation = f"{teeth_with_caries} de {evaluable_teeth} piezas evaluables observadas con sospecha de caries ({extension_pct}%)."
        else:
            teeth_with_caries = 0
            extension_pct = None
            is_calculable = False
            level_code = "EVALUACION_INSUFICIENTE"
            level_label = "Extensión no calculable"
            calc_explanation = "No fue posible establecer de manera fiable el número de piezas evaluables. Se muestran los hallazgos preliminares detectados."

        caries_extension_info = {
            "is_calculable": is_calculable,
            "percentage": extension_pct,
            "teeth_evaluated_count": evaluable_teeth,
            "teeth_with_caries_count": teeth_with_caries,
            "attention_level": level_code,
            "attention_label": level_label,
            "explanation": calc_explanation,
            "clinical_advisory": "Métrica orientativa de extensión de hallazgos preliminares (NO VALIDADA CLÍNICAMENTE). No constituye prevalencia epidemiológica ni diagnóstico formal."
        }

        # 11. Agrupación clínica de hallazgos de las 5 IA
        grouped_findings = {
            "posibles_caries": [f for f in filtered_findings if f["label"].lower() in {"caries", "cavity", "crack"}],
            "placa_sarro": [f for f in filtered_findings if f["label"].lower() in {"plaque", "calculus", "stain"}],
            "inflamacion_gingival": [f for f in filtered_findings if f["label"].lower() in {"gingivitis", "ulcer"}],
            "otras_observaciones": [f for f in filtered_findings if f["label"].lower() not in {"caries", "cavity", "crack", "plaque", "calculus", "stain", "gingivitis", "ulcer"}]
        }

        total_ms = round((time.perf_counter() - t_start) * 1000, 2)
        timings["total_pipeline_ms"] = total_ms

        return {
            "analysis_id": f"intra_anal_{uuid.uuid4().hex[:12]}",
            "request_id": request_id or f"req_{uuid.uuid4().hex[:8]}",
            "patient_id": patient_id,
            "image_id": image_id,
            "pipeline": "INTRAORAL",
            "photo_view": norm_view,
            "status": "COMPLETED",
            "roi": {
                "photo_view": norm_view,
                "x_min": round(roi_spec["x_min"], 4),
                "y_min": round(roi_spec["y_min"], 4),
                "x_max": round(roi_spec["x_max"], 4),
                "y_max": round(roi_spec["y_max"], 4),
                "pixel_box": [roi_x1, roi_y1, roi_x2, roi_y2],
                "roi_width": roi_w,
                "roi_height": roi_h,
                "description": roi_spec.get("description", "")
            },
            "image_quality": {
                "quality_grade": metadata["image_quality_grade"],
                "is_resolution_sufficient": metadata["is_resolution_sufficient"],
                "width": metadata["original_width"],
                "height": metadata["original_height"],
                "was_rescaled": metadata["was_rescaled"],
                "is_grayscale_suspect": metadata["is_grayscale_suspect"],
                "advisory": metadata["quality_advisory"]
            },
            "triage_classification": {
                "top_prediction": top1_name,
                "confidence": top1_conf,
                "class_probabilities": cls_probs
            },
            "findings": filtered_findings,
            "tooth_segmentations": segmentation_items,
            "caries_extension": caries_extension_info,
            "grouped_findings": grouped_findings,
            "summary": {
                "findings_count": len(filtered_findings),
                "teeth_segmented_count": len(segmentation_items),
                "suppressed_cancer_alerts": cancer_count,
                "caries_extension": caries_extension_info,
                "grouped_findings_counts": {
                    "posibles_caries": len(grouped_findings["posibles_caries"]),
                    "placa_sarro": len(grouped_findings["placa_sarro"]),
                    "inflamacion_gingival": len(grouped_findings["inflamacion_gingival"]),
                    "otras_observaciones": len(grouped_findings["otras_observaciones"])
                }
            },
            "clinical_governance": {
                "requires_odontological_review": True,
                "preliminary_screening_only": True,
                "disclaimer": CLINICAL_DISCLAIMER_TEXT,
                "clinical_notes": clinical_notes
            },
            "limitations": [
                "Las fotografías móviles capturan únicamente superficies dentales visibles; no detectan caries interproximales ni lesiones subgingivales.",
                "La iluminación deficiente, reflejos de flash o presencia de saliva pueden ocasionar artefactos visuales.",
                "Los modelos intraorales no asignan numeración dental FDI; la numeración requiere análisis radiográfico.",
                "Toda sospecha debe ser evaluada en clínica por un odontólogo antes de tomar decisiones terapéuticas."
            ],
            "timings_ms": timings,
            "device": self.device
        }

    @staticmethod
    def _deduplicate_findings(findings: List[Dict[str, Any]], iou_thresh: float = 0.50) -> List[Dict[str, Any]]:
        """Deduplica detecciones coincidentes de múltiples modelos conservando la de mayor confianza."""
        if not findings:
            return []

        sorted_f = sorted(findings, key=lambda x: x["confidence"], reverse=True)
        keep = []

        while sorted_f:
            best = sorted_f.pop(0)
            keep.append(best)
            remaining = []
            for other in sorted_f:
                iou = compute_iou(best["box"], other["box"])
                # Si se superponen significativamente y son de clase similar
                if iou > iou_thresh and best["label"].lower() == other["label"].lower():
                    # Fusionar información si el otro tenía polígonos y best no
                    if not best.get("polygons_pixel") and other.get("polygons_pixel"):
                        best["polygons_pixel"] = other["polygons_pixel"]
                        best["polygons_normalized"] = other["polygons_normalized"]
                else:
                    remaining.append(other)
            sorted_f = remaining

        return keep
