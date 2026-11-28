"""
inference/panoramic/panoramic_pipeline.py
Pipeline desacoplado y portable para el análisis de Radiografías Panorámicas (Flujo Odontólogo).
Integra los 4 modelos activos + motor de severidad en gobernanza fail-closed (MODEL_NOT_READY).
Diseñado para ejecución tanto en CPU como GPU (CUDA) sin dependencias a rutas absolutas.
"""

import os
import sys
import time
import uuid
from pathlib import Path
from typing import Dict, List, Any, Tuple, Optional, Union
import numpy as np
import cv2
import torch
from PIL import Image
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
    mask_to_polygons,
    polygons_to_normalized
)
from exceptions import ModelLoadingError, ImageValidationError
from attention_unet_model import AttentionUNet
from tooth_association import ToothLesionAssociationService
from roi_extraction import RoiExtractionService
from coordinate_transform import CoordinateTransformService
from servicio_severidad_fail_closed import FailClosedSeverityService


class PanoramicRadiographPipeline:
    """
    Orquestador principal del pipeline panorámico de DentiScan para el flujo del ODONTÓLOGO.
    
    Principios de Seguridad y Ética Clínica:
    1. YOLO11-Caries es la fuente primaria exclusiva de regiones de interés (ROIs) para Attention U-Net.
    2. Detecciones exclusivas de YOLO11-Findings en caries se aíslan como sospechas sin segmentación.
    3. Ningún detector incrementa artificialmente la confianza del otro por consenso.
    4. La revisión odontológica es 100% obligatoria en todos los casos (requires_odontological_confirmation = True).
    5. EfficientNet-B0 se ejecuta en modo estricto de gobernanza fail-closed, retornando 'MODEL_NOT_READY'.
    6. Se entregan coordenadas normalizadas [0.0, 1.0] y dimensiones nativas para renderizado exacto en Flutter.
    """

    def __init__(self,
                 models_dir: Optional[Union[str, Path]] = None,
                 device: Optional[str] = None):
        """
        Inicializa y carga los modelos de inferencia.
        Si models_dir no se especifica, busca en ../../models/panoramic respecto a este archivo.
        """
        if models_dir is None:
            self.models_dir = handoff_root / "models" / "panoramic"
        else:
            self.models_dir = Path(models_dir)

        # Configuración de hardware
        if device is None:
            self.device = "cuda" if torch.cuda.is_available() else "cpu"
        else:
            self.device = device

        self.tooth_weights = self.models_dir / "best_yolo11_tooth_fdi.pt"
        self.caries_weights = self.models_dir / "best_yolo11_caries_768px.pt"
        self.unet_weights = self.models_dir / "best_attention_unet_multires.pt"
        self.findings_weights = self.models_dir / "best_yolo11_findings.pt"
        self.severity_weights = self.models_dir / "best_efficientnet_b0_severity_exploratory.pt"

        self._load_models()

    def _load_models(self):
        """Carga en memoria y valida los checkpoints."""
        for p in [self.tooth_weights, self.caries_weights, self.unet_weights, self.findings_weights]:
            if not p.exists():
                raise ModelLoadingError(f"Checkpoint no encontrado en: {p}")

        # 1. YOLO11-Tooth (32 clases FDI)
        self.tooth_model = YOLO(str(self.tooth_weights))
        
        # 2. YOLO11-Caries (Detector primario)
        self.caries_model = YOLO(str(self.caries_weights))
        
        # 3. Attention U-Net (Segmentación de caries 256x256)
        self.unet_model = AttentionUNet(in_channels=3, out_channels=1, base_features=32).to(self.device)
        unet_ckpt = torch.load(str(self.unet_weights), map_location=self.device, weights_only=True)
        if isinstance(unet_ckpt, dict) and "model_state_dict" in unet_ckpt:
            self.unet_model.load_state_dict(unet_ckpt["model_state_dict"])
        elif isinstance(unet_ckpt, dict):
            self.unet_model.load_state_dict(unet_ckpt)
        else:
            self.unet_model = unet_ckpt
        self.unet_model.eval()

        # 4. YOLO11-Findings (Hallazgos complementarios)
        self.findings_model = YOLO(str(self.findings_weights))

        # 5. Servicios auxiliares
        self.association_service = ToothLesionAssociationService(min_iol_threshold=0.15, ambiguity_delta=0.12)
        self.roi_service = RoiExtractionService(unet_input_size=256)
        
        # 6. Motor de severidad con gobernanza fail-closed
        self.severity_service = FailClosedSeverityService(
            checkpoint_path=str(self.severity_weights) if self.severity_weights.exists() else None,
            device=self.device
        )

    def analyze(self,
                image_input: Union[str, Path, np.ndarray, Image.Image],
                conf_tooth: float = 0.25,
                conf_caries: float = 0.25,
                conf_findings: float = 0.25,
                iou_threshold: float = 0.45,
                request_id: Optional[str] = None,
                patient_id: Optional[str] = None,
                radiograph_id: Optional[str] = None,
                odontologist_id: Optional[str] = None) -> Dict[str, Any]:
        """
        Ejecuta el análisis integral de la radiografía panorámica.
        """
        t_start = time.perf_counter()

        # Validación y carga de imagen
        img_bgr, (orig_h, orig_w) = self._prepare_image(image_input)

        timings = {}

        # 1. Detección de Dientes FDI
        t0 = time.perf_counter()
        tooth_results = self.tooth_model.predict(
            source=img_bgr,
            conf=conf_tooth,
            iou=iou_threshold,
            imgsz=1024,
            device=self.device,
            verbose=False
        )[0]
        timings["tooth_detection_ms"] = round((time.perf_counter() - t0) * 1000, 2)

        teeth_list = []
        for i, box in enumerate(tooth_results.boxes):
            coords = box.xyxy[0].cpu().numpy().tolist()
            cls_idx = int(box.cls[0].cpu().item())
            fdi_code = self.tooth_model.names.get(cls_idx, str(cls_idx))
            conf_val = float(box.conf[0].cpu().item())
            clamped = clamp_box(coords, (orig_h, orig_w))
            norm = normalize_box(clamped, orig_w, orig_h)
            teeth_list.append({
                "tooth_index": i,
                "fdi": fdi_code,
                "confidence": round(conf_val, 4),
                "box": [clamped[0], clamped[1], clamped[2], clamped[3]],
                "box_normalized": norm
            })

        # 2. Detección Primaria de Caries
        t0 = time.perf_counter()
        caries_results = self.caries_model.predict(
            source=img_bgr,
            conf=conf_caries,
            iou=iou_threshold,
            imgsz=768,
            device=self.device,
            verbose=False
        )[0]
        timings["caries_detection_ms"] = round((time.perf_counter() - t0) * 1000, 2)

        raw_caries = []
        for i, box in enumerate(caries_results.boxes):
            coords = box.xyxy[0].cpu().numpy().tolist()
            conf_val = float(box.conf[0].cpu().item())
            clamped = clamp_box(coords, (orig_h, orig_w))
            raw_caries.append({
                "id": f"caries_{i+1}",
                "box": clamped,
                "conf": conf_val
            })

        # 3. Detección de Hallazgos Complementarios
        t0 = time.perf_counter()
        findings_results = self.findings_model.predict(
            source=img_bgr,
            conf=conf_findings,
            iou=iou_threshold,
            imgsz=768,
            device=self.device,
            verbose=False
        )[0]
        timings["findings_detection_ms"] = round((time.perf_counter() - t0) * 1000, 2)

        other_findings = []
        findings_caries_boxes = []
        for i, box in enumerate(findings_results.boxes):
            coords = box.xyxy[0].cpu().numpy().tolist()
            cls_idx = int(box.cls[0].cpu().item())
            cls_name = self.findings_model.names.get(cls_idx, str(cls_idx))
            conf_val = float(box.conf[0].cpu().item())
            clamped = clamp_box(coords, (orig_h, orig_w))
            norm = normalize_box(clamped, orig_w, orig_h)

            if cls_name == "caries":
                findings_caries_boxes.append((clamped, conf_val))
            else:
                other_findings.append({
                    "finding_id": f"finding_{i+1}",
                    "finding_type": cls_name,
                    "confidence": round(conf_val, 4),
                    "box": [clamped[0], clamped[1], clamped[2], clamped[3]],
                    "box_normalized": norm,
                    "clinical_status": "PROVISIONAL_FINDING_REQUIRES_CONFIRMATION"
                })

        # 4. Asociación Anatómica Diente-Lesión
        t0 = time.perf_counter()
        teeth_for_assoc = [
            {"id": t["tooth_index"], "fdi": t["fdi"], "box": t["box"], "conf": t["confidence"]}
            for t in teeth_list
        ]
        associations = self.association_service.associate_lesions_to_teeth(
            caries_detections=raw_caries,
            tooth_detections=teeth_for_assoc,
            image_shape=(orig_h, orig_w)
        )
        timings["tooth_association_ms"] = round((time.perf_counter() - t0) * 1000, 2)

        assoc_map = {a.get("caries_id", a.get("lesion_id")): a for a in associations.get("associations", [])}

        # 5. Segmentación con Attention U-Net y Consulta a Motor de Severidad
        t0 = time.perf_counter()
        caries_suspicions = []
        img_rgb = cv2.cvtColor(img_bgr, cv2.COLOR_BGR2RGB)

        for c in raw_caries:
            c_id = c["id"]
            box = c["box"]
            conf = c["conf"]
            norm_box = normalize_box(box, orig_w, orig_h)
            assoc = assoc_map.get(c_id, {})
            associated_fdi = assoc.get("associated_fdi", assoc.get("assigned_fdi", "UNASSOCIATED"))

            # Extracción del parche focal con contexto
            focal_info = self.roi_service.extract_focal_caries_roi(
                panorama_image=img_rgb,
                caries_box_global=box,
                caries_id=c_id,
                caries_conf=conf
            )
            focal_crop = focal_info["raw_focal_crop"]
            crop_origin = (focal_info["focal_box_global"][0], focal_info["focal_box_global"][1])
            crop_resized = focal_info["model_input_256"]
            crop_tensor = torch.from_numpy(crop_resized).permute(2, 0, 1).float() / 255.0
            crop_tensor = crop_tensor.unsqueeze(0).to(self.device)

            with torch.no_grad():
                unet_out = self.unet_model(crop_tensor)
                prob_mask = torch.sigmoid(unet_out).squeeze().cpu().numpy()
                binary_mask = (prob_mask > 0.5).astype(np.uint8)

            # Reproyección espacial a la escala original del recorte focal
            crop_h, crop_w = focal_crop.shape[:2]
            mask_local = cv2.resize(binary_mask, (crop_w, crop_h), interpolation=cv2.INTER_NEAREST)

            # Extraer polígonos vectoriales en coordenadas globales
            raw_polygons = mask_to_polygons(mask_local, min_area=8.0)
            global_polygons = []
            for poly in raw_polygons:
                g_poly = [[pt[0] + crop_origin[0], pt[1] + crop_origin[1]] for pt in poly]
                global_polygons.append(g_poly)

            norm_polygons = polygons_to_normalized(global_polygons, orig_w, orig_h)

            # Consulta de Severidad (Gobernanza Fail-Closed)
            # EfficientNet-B0 devuelve estrictamente MODEL_NOT_READY para uso clínico
            patch_pil = Image.fromarray(focal_crop)
            severity_response = self.severity_service.infer_crop(
                image_input=patch_pil,
                allow_research_mode=False
            )

            # Comprobar si hubo confirmación cruzada con YOLO11-Findings (sin inflar confianza)
            findings_cross_check = False
            for fb, fconf in findings_caries_boxes:
                if compute_iou(box, fb) > 0.3:
                    findings_cross_check = True
                    break

            caries_suspicions.append({
                "caries_id": c_id,
                "confidence": round(conf, 4),
                "box": [box[0], box[1], box[2], box[3]],
                "box_normalized": norm_box,
                "associated_fdi": associated_fdi,
                "association_confidence": assoc.get("association_score", assoc.get("confidence", 0.0)),
                "association_status": assoc.get("association_status", assoc.get("status", "UNASSIGNED")),
                "findings_cross_detected": findings_cross_check,
                "segmentation_mask": {
                    "polygons_pixel": global_polygons,
                    "polygons_normalized": norm_polygons,
                    "mask_area_pixels": int(np.sum(binary_mask))
                },
                "severity_assessment": {
                    "status": severity_response.get("model_status", "MODEL_NOT_READY"),
                    "classification_enabled": severity_response.get("severity_classification_enabled", False),
                    "disclaimer": severity_response.get("clinical_disclaimer", ""),
                    "reason": "El clasificador de severidad EfficientNet-B0 requiere validación con Ground Truth clínico odontológico."
                }
            })

        timings["unet_segmentation_ms"] = round((time.perf_counter() - t0) * 1000, 2)
        total_pipeline_ms = round((time.perf_counter() - t_start) * 1000, 2)
        timings["total_pipeline_ms"] = total_pipeline_ms

        return {
            "analysis_id": f"pano_anal_{uuid.uuid4().hex[:12]}",
            "request_id": request_id or f"req_{uuid.uuid4().hex[:8]}",
            "patient_id": patient_id,
            "radiograph_id": radiograph_id,
            "odontologist_id": odontologist_id,
            "pipeline": "PANORAMIC",
            "status": "COMPLETED",
            "image_metadata": {
                "width": orig_w,
                "height": orig_h,
                "aspect_ratio": round(float(orig_w) / max(1, orig_h), 4),
                "modality": "panoramic_radiograph"
            },
            "teeth": teeth_list,
            "caries_suspicions": caries_suspicions,
            "other_findings": other_findings,
            "summary": {
                "teeth_count": len(teeth_list),
                "caries_count": len(caries_suspicions),
                "other_findings_count": len(other_findings)
            },
            "clinical_governance": {
                "requires_odontological_confirmation": True,
                "severity_status": "MODEL_NOT_READY",
                "disclaimer": "Resultados de detección preliminares para asistencia diagnóstica. Toda lesión sospechosa debe ser confirmada o rectificada por el cirujano dentista tratante."
            },
            "timings_ms": timings,
            "device": self.device
        }

    @staticmethod
    def _prepare_image(image_input: Union[str, Path, np.ndarray, Image.Image]) -> Tuple[np.ndarray, Tuple[int, int]]:
        """Valida y convierte la entrada a arreglo BGR de OpenCV."""
        if isinstance(image_input, (str, Path)):
            p = Path(image_input)
            if not p.exists():
                raise ImageValidationError(f"Archivo de imagen no encontrado: {p}")
            if p.suffix.lower() == ".dcm":
                try:
                    import pydicom
                    ds = pydicom.dcmread(str(p))
                    arr = ds.pixel_array.astype(float)
                    arr_norm = (arr - arr.min()) / (arr.max() - arr.min() + 1e-8) * 255.0
                    gray = arr_norm.astype(np.uint8)
                    img_bgr = cv2.cvtColor(gray, cv2.COLOR_GRAY2BGR)
                except Exception as de:
                    raise ImageValidationError(f"Error al decodificar archivo DICOM: {de}")
            else:
                img_bgr = cv2.imread(str(p))
            if img_bgr is None:
                raise ImageValidationError(f"No se pudo decodificar la imagen: {p}")
        elif isinstance(image_input, Image.Image):
            rgb = np.array(image_input.convert("RGB"))
            img_bgr = cv2.cvtColor(rgb, cv2.COLOR_RGB2BGR)
        elif isinstance(image_input, np.ndarray):
            if image_input.ndim == 2:
                img_bgr = cv2.cvtColor(image_input, cv2.COLOR_GRAY2BGR)
            elif image_input.ndim == 3 and image_input.shape[2] == 3:
                img_bgr = image_input.copy()
            else:
                raise ImageValidationError(f"Formato de arreglo de imagen no compatible: shape {image_input.shape}")
        else:
            raise ImageValidationError(f"Tipo de entrada de imagen no soportado: {type(image_input)}")

        h, w = img_bgr.shape[:2]
        if min(h, w) < 64:
            raise ImageValidationError(f"Dimensiones de imagen demasiado pequeñas: {w}x{h}")
        return img_bgr, (h, w)
