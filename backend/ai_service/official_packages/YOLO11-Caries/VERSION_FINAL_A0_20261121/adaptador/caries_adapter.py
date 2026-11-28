"""
DentiScan - YOLO11-Caries Adapter
Módulo independiente de inferencia para detección de posibles lesiones cariosas.
Diseñado para integración con backend FastAPI y consumo desde frontend Flutter.

Versión de Entrega: VERSION_FINAL_A0_20261121
Modelo Oficial: YOLO11s (V26.1)
Checkpoint Canónico: best.pt
"""

import io
import os
import time
import uuid
import hashlib
from pathlib import Path
from typing import Union, Dict, Any, List, Optional, Tuple

import numpy as np
import torch
from PIL import Image

try:
    from ultralytics import YOLO
except ImportError:
    YOLO = None

# Constantes de Integridad Criptográfica del Checkpoint Oficial
EXPECTED_CHECKPOINT_BYTES: int = 19263194
EXPECTED_CHECKPOINT_SHA256: str = "193e65bc076ccfd63f0cd4c5e990e57aabf0407f442ac4db472511ebae5d88af"

# Puntos de Operación Oficiales Predefinidos
OPERATING_POINTS = {
    "canonical": {
        "confidence_threshold": 0.30,
        "nms_iou_threshold": 0.45,
        "description": "Punto operativo balanceado canónico (V26.1/V27.7)"
    },
    "screening": {
        "confidence_threshold": 0.25,
        "nms_iou_threshold": 0.50,
        "description": "Punto de alta sensibilidad para tamizaje o screening preliminar"
    },
    "high_sensitivity": {
        "confidence_threshold": 0.20,
        "nms_iou_threshold": 0.50,
        "description": "Punto de máxima sensibilidad para detección temprana"
    },
    "high_precision": {
        "confidence_threshold": 0.45,
        "nms_iou_threshold": 0.40,
        "description": "Punto de alta precisión para minimizar falsos positivos"
    },
    "custom": {
        "confidence_threshold": None,
        "nms_iou_threshold": None,
        "description": "Punto operativo personalizado; requiere umbrales explícitos"
    }
}

DEFAULT_IMGSZ: int = 1024
INTERNAL_CLASS_ID: int = 0
CONTRACT_CLASS_LABEL: str = "suspected_caries"
CLINICAL_DISCLAIMER: str = (
    "AVISO DE GOBERNANZA CLÍNICA: Las detecciones generadas por este modelo "
    "corresponden a regiones radiográficas con probabilidad algorítmica de presentar posibles lesiones cariosas. "
    "Una lista vacía de detecciones NO certifica la ausencia de caries en el paciente. "
    "Supervisión obligatoria del odontólogo. No autorizado para diagnóstico clínico autónomo."
)


class CariesAdapterError(Exception):
    """Excepción base para errores del adaptador de caries sin exposición de datos sensibles."""
    pass


class IntegrityVerificationError(CariesAdapterError):
    """Error al verificar la integridad criptográfica del checkpoint."""
    pass


class ImageValidationError(CariesAdapterError):
    """Error al validar formato, tamaño o dimensiones de la imagen de entrada."""
    pass


class CariesInferenceAdapter:
    """
    Adaptador de Inferencia desacoplado para YOLO11-Caries.
    Permite instanciación única (Singleton/Reutilizable) en servicios concurrentes.
    """

    def __init__(
        self,
        model_path: Optional[Union[str, Path]] = None,
        device: Optional[str] = None,
        verify_integrity: bool = True
    ):
        """
        Inicializa el adaptador validando integridad criptográfica y cargando pesos.
        
        :param model_path: Ruta al archivo best.pt. Si es None, busca en ../modelo/best.pt
        :param device: Dispositivo ('cpu', 'cuda', 'cuda:0'). Si es None, autodetecta respetando CPU por defecto en pruebas.
        :param verify_integrity: Si True, exige coincidencia exacta de SHA-256 y tamaño de archivo.
        """
        if YOLO is None:
            raise CariesAdapterError("La librería 'ultralytics' no se encuentra instalada en el entorno.")

        # Resolver ruta del modelo
        if model_path is None:
            # Ruta relativa al paquete: adaptador/ -> modelo/best.pt
            base_pkg = Path(__file__).resolve().parent.parent
            resolved_path = base_pkg / "modelo" / "best.pt"
        else:
            resolved_path = Path(model_path).resolve()

        if not resolved_path.is_file():
            raise FileNotFoundError(f"Checkpoint no encontrado en la ruta especificada: {resolved_path.name}")

        self.model_path = resolved_path

        # Verificación Criptográfica Fail-Closed
        if verify_integrity:
            self._verify_checkpoint_integrity(self.model_path)

        # Selección de dispositivo
        if device is None:
            self.device = "cuda:0" if torch.cuda.is_available() else "cpu"
        else:
            self.device = device

        # Carga del modelo en Ultralytics
        try:
            self.model = YOLO(str(self.model_path))
            # Validar arquitectura interna
            if hasattr(self.model, "names") and isinstance(self.model.names, dict):
                self.internal_names = self.model.names
            else:
                self.internal_names = {0: "item"}
        except Exception as e:
            raise CariesAdapterError(f"Fallo al inicializar el modelo YOLO11: {type(e).__name__}")

        self.imgsz = DEFAULT_IMGSZ

    @staticmethod
    def _verify_checkpoint_integrity(ckpt_path: Path) -> None:
        """Calcula tamaño y SHA-256 físicamente en disco y compara contra el canon oficial."""
        size_bytes = ckpt_path.stat().st_size
        if size_bytes != EXPECTED_CHECKPOINT_BYTES:
            raise IntegrityVerificationError(
                f"Discrepancia en tamaño de checkpoint: esperado {EXPECTED_CHECKPOINT_BYTES} bytes, obtenido {size_bytes} bytes."
            )

        sha = hashlib.sha256()
        with open(ckpt_path, "rb") as f:
            while chunk := f.read(1024 * 1024):
                sha.update(chunk)
        calc_sha = sha.hexdigest()

        if calc_sha != EXPECTED_CHECKPOINT_SHA256:
            raise IntegrityVerificationError(
                f"Discrepancia en hash SHA-256 de checkpoint: esperado {EXPECTED_CHECKPOINT_SHA256}, obtenido {calc_sha}."
            )

    def _prepare_image(self, image_input: Union[np.ndarray, Image.Image, bytes, io.BytesIO, str, Path]) -> Tuple[np.ndarray, int, int]:
        """
        Valida y normaliza la imagen de entrada a un array numpy de 3 canales en memoria (BGR contiguo para Ultralytics).
        No escribe ningún archivo temporal en disco.
        Aplica un procedimiento unificado y determinista para imágenes de 16 bits independientemente de si provienen
        de NumPy, PIL Image, archivo o bytes.
        """
        pil_img: Optional[Image.Image] = None

        if isinstance(image_input, (str, Path)):
            p = Path(image_input)
            if not p.is_file():
                raise ImageValidationError(f"Archivo de imagen no encontrado: {p.name}")
            try:
                with open(p, "rb") as f:
                    image_bytes = f.read()
                pil_img = Image.open(io.BytesIO(image_bytes))
            except Exception as e:
                raise ImageValidationError(f"Error al leer imagen desde archivo: {type(e).__name__}")

        elif isinstance(image_input, bytes):
            if len(image_input) == 0:
                raise ImageValidationError("Los bytes de imagen suministrados están vacíos.")
            try:
                pil_img = Image.open(io.BytesIO(image_input))
            except Exception as e:
                raise ImageValidationError(f"Bytes de imagen corruptos o formato no soportado: {type(e).__name__}")

        elif isinstance(image_input, io.BytesIO):
            try:
                image_input.seek(0)
                pil_img = Image.open(image_input)
            except Exception as e:
                raise ImageValidationError(f"Flujo BytesIO no contiene una imagen válida: {type(e).__name__}")

        elif isinstance(image_input, Image.Image):
            pil_img = image_input

        # Unificación de entrada PIL hacia array NumPy canónico sin transformaciones heurísticas
        if pil_img is not None:
            if pil_img.mode.startswith("I;16") or pil_img.mode in ("I", "I;16L", "I;16B", "I;16N"):
                arr16 = np.asarray(pil_img)
                if arr16.dtype == np.uint16:
                    image_input = arr16
                elif arr16.dtype in (np.int32, np.uint32) and np.all(arr16 >= 0) and np.all(arr16 <= 65535):
                    image_input = arr16.astype(np.uint16)
                else:
                    raise ImageValidationError(
                        f"Imagen de 16/32 bits con tipo '{arr16.dtype}' o rango no soportado. "
                        "Valores permitidos: enteros positivos en rango [0, 65535]."
                    )
            elif pil_img.mode == "L":
                image_input = np.asarray(pil_img, dtype=np.uint8)
            elif pil_img.mode == "RGB":
                image_input = np.asarray(pil_img, dtype=np.uint8)
            elif pil_img.mode == "RGBA":
                image_input = np.asarray(pil_img, dtype=np.uint8)[:, :, :3]
            else:
                image_input = np.asarray(pil_img.convert("RGB"), dtype=np.uint8)

        if not isinstance(image_input, np.ndarray):
            raise ImageValidationError(f"Tipo de entrada no admitido: {type(image_input).__name__}")

        # 1. Validar tamaño y valores finitos (sin NaN ni Inf)
        if image_input.size == 0:
            raise ImageValidationError("Array de imagen vacío.")
        if not np.all(np.isfinite(image_input)):
            raise ImageValidationError("El array numpy contiene valores no finitos (NaN o Inf).")

        # 2. Validación estricta de dtype y procedimiento determinista de 16-bit
        norm_arr = image_input
        if image_input.dtype == np.uint8:
            pass
        elif image_input.dtype == np.uint16:
            # Radiografías panorámicas de 16-bit (DICOM / OPG sensor raw).
            # Procedimiento unificado y determinista para 16 bits:
            # Mapeo canónico lineal (arr / 257.0).round().astype(np.uint8).
            # No se infiere la profundidad nominal a partir de valores de píxeles, garantizando
            # estricta equivalencia bit a bit e identidad de predicción entre NumPy uint16, PIL y PNG.
            norm_arr = (image_input / 257.0).round().astype(np.uint8)
        elif image_input.dtype in (np.float32, np.float64):
            min_val = float(np.min(image_input))
            max_val = float(np.max(image_input))
            if 0.0 <= min_val and max_val <= 1.0:
                norm_arr = (image_input * 255.0).round().astype(np.uint8)
            elif 0.0 <= min_val and max_val <= 255.0:
                norm_arr = image_input.round().astype(np.uint8)
            else:
                raise ImageValidationError(
                    f"Array numpy float fuera de rango admisible [{min_val:.2f}, {max_val:.2f}]. "
                    f"Se exige rango normalizado [0.0, 1.0] o intensidades [0.0, 255.0]."
                )
        else:
            raise ImageValidationError(
                f"Tipo de datos numpy '{image_input.dtype}' no admitido. "
                f"Tipos permitidos: uint8 (8-bit), uint16 (16-bit radiográfico) o float32/float64 acotado."
            )

        # 3. Validación de canales y dimensiones (construcción de array RGB canónico)
        if norm_arr.ndim == 2:
            arr_rgb = np.stack([norm_arr] * 3, axis=-1)
            h, w = arr_rgb.shape[:2]
        elif norm_arr.ndim == 3:
            h, w, c = norm_arr.shape
            if c == 1:
                arr_rgb = np.repeat(norm_arr, 3, axis=-1)
            elif c == 3:
                arr_rgb = norm_arr
            elif c == 4:
                arr_rgb = norm_arr[:, :, :3]
            else:
                raise ImageValidationError(f"Número de canales no soportado: {c}")
            h, w = arr_rgb.shape[:2]
        else:
            raise ImageValidationError(f"Dimensiones de array no válidas: {norm_arr.ndim}D")

        if w < 32 or h < 32:
            raise ImageValidationError(f"Dimensiones de imagen insuficientes: {w}x{h} (mínimo requerido 32x32 píxeles).")

        # Ultralytics 8.4.215 asume que los arrays NumPy suministrados a predict()
        # están en orden BGR (convención OpenCV) y los invierte internamente a RGB
        # antes de suministrarlos a la red neuronal. Para garantizar que el modelo
        # reciba exactamente los canales RGB originales, convertimos a BGR contiguo:
        arr_bgr = np.ascontiguousarray(arr_rgb[:, :, ::-1].astype(np.uint8))
        return arr_bgr, w, h

    def predict(
        self,
        image_input: Union[np.ndarray, Image.Image, bytes, io.BytesIO, str, Path],
        operating_point: str = "canonical",
        confidence_threshold: Optional[float] = None,
        nms_iou_threshold: Optional[float] = None,
        request_id: Optional[str] = None
    ) -> Dict[str, Any]:
        """
        Ejecuta la inferencia sobre una imagen y retorna la respuesta bajo el contrato formal DentiScan.
        
        :param image_input: Imagen en memoria (numpy, PIL, bytes) o ruta local.
        :param operating_point: 'canonical' (conf 0.30, iou 0.45) o 'screening' (conf 0.25, iou 0.50).
        :param confidence_threshold: Umbral opcional de confianza que sobreescribe el punto operativo.
        :param nms_iou_threshold: Umbral opcional NMS IoU que sobreescribe el punto operativo.
        :param request_id: Identificador seudonimizado de la petición.
        :return: Diccionario estructurado conforme a output.schema.json.
        """
        t_start = time.perf_counter()
        req_id = request_id or f"req_caries_{uuid.uuid4().hex[:12]}"

        # Resolver y validar estrictamente operating_point (fail-closed, sin fallback silencioso)
        if operating_point is None:
            operating_point = "canonical"

        if not isinstance(operating_point, str):
            raise CariesAdapterError(f"operating_point debe ser string, no {type(operating_point).__name__}.")

        op_name = operating_point.lower().strip()
        if op_name not in OPERATING_POINTS:
            raise CariesAdapterError(
                f"[RECHAZO PUNTO OPERATIVO] Punto operativo '{operating_point}' desconocido. "
                f"Puntos autorizados: {list(OPERATING_POINTS.keys())}."
            )

        if op_name == "custom":
            if confidence_threshold is None or nms_iou_threshold is None:
                raise CariesAdapterError(
                    "[RECHAZO PUNTO OPERATIVO] Para operating_point='custom' se deben especificar "
                    "explícitamente tanto 'confidence_threshold' como 'nms_iou_threshold'."
                )
            conf = float(confidence_threshold)
            iou = float(nms_iou_threshold)
        else:
            # Puntos operativos estándar provisionales (canonical, screening, high_sensitivity, high_precision)
            # RECHAZO FAIL-CLOSED: No permitir sobreescrituras silenciosas conservando el nombre estándar
            if confidence_threshold is not None or nms_iou_threshold is not None:
                raise CariesAdapterError(
                    f"[RECHAZO CONTRATO] No se permite suministrar umbrales personalizados "
                    f"('confidence_threshold' o 'nms_iou_threshold') bajo el punto operativo estándar '{op_name}'. "
                    f"Para utilizar umbrales personalizados declare explícitamente operating_point='custom'."
                )
            op_info = OPERATING_POINTS[op_name]
            conf = float(op_info["confidence_threshold"])
            iou = float(op_info["nms_iou_threshold"])

        if not (0.0 < conf < 1.0):
            raise CariesAdapterError(f"confidence_threshold fuera de rango válido (0.0, 1.0): {conf}")
        if not (0.0 < iou < 1.0):
            raise CariesAdapterError(f"nms_iou_threshold fuera de rango válido (0.0, 1.0): {iou}")

        # Preparar imagen en formato BGR contiguo para Ultralytics (imgsz=1024 mantenido)
        img_bgr, orig_w, orig_h = self._prepare_image(image_input)

        # Inferencia con Ultralytics
        try:
            results = self.model.predict(
                source=img_bgr,
                imgsz=self.imgsz,
                conf=conf,
                iou=iou,
                device=self.device,
                verbose=False,
                save=False
            )
        except Exception as e:
            raise CariesAdapterError(f"Error durante la inferencia YOLO11: {type(e).__name__}")

        t_elapsed_ms = (time.perf_counter() - t_start) * 1000.0

        detections: List[Dict[str, Any]] = []

        if len(results) > 0 and results[0].boxes is not None and len(results[0].boxes) > 0:
            boxes = results[0].boxes
            xyxy_tensor = boxes.xyxy.cpu().numpy()  # [N, 4] en píxeles originales
            conf_tensor = boxes.conf.cpu().numpy()  # [N]
            cls_tensor = boxes.cls.cpu().numpy()    # [N]

            for idx in range(len(xyxy_tensor)):
                x1, y1, x2, y2 = xyxy_tensor[idx]

                # Clamping estricto a las dimensiones originales
                x1_clamped = max(0.0, min(float(x1), float(orig_w)))
                y1_clamped = max(0.0, min(float(y1), float(orig_h)))
                x2_clamped = max(0.0, min(float(x2), float(orig_w)))
                y2_clamped = max(0.0, min(float(y2), float(orig_h)))

                # Coordenadas normalizadas en [0.0, 1.0]
                x1_norm = round(x1_clamped / orig_w, 6) if orig_w > 0 else 0.0
                y1_norm = round(y1_clamped / orig_h, 6) if orig_h > 0 else 0.0
                x2_norm = round(x2_clamped / orig_w, 6) if orig_w > 0 else 0.0
                y2_norm = round(y2_clamped / orig_h, 6) if orig_h > 0 else 0.0

                det_id = f"det_caries_{req_id[-6:]}_{idx + 1:03d}"
                c_score = round(float(conf_tensor[idx]), 4)
                c_id = int(cls_tensor[idx])

                detection_item = {
                    "detection_id": det_id,
                    "class_id": INTERNAL_CLASS_ID,
                    "class_label": CONTRACT_CLASS_LABEL,
                    "confidence": c_score,
                    "bbox_xyxy_pixels": [
                        round(x1_clamped, 2),
                        round(y1_clamped, 2),
                        round(x2_clamped, 2),
                        round(y2_clamped, 2)
                    ],
                    "bbox_xyxy_normalized": [x1_norm, y1_norm, x2_norm, y2_norm],
                    "area_pixels": round((x2_clamped - x1_clamped) * (y2_clamped - y1_clamped), 2),
                    # Campos previstos para futura asociación espacial con YOLO11-Tooth:
                    "associated_tooth_fdi": None,
                    "fdi_assignment_status": "UNASSIGNED_PENDING_TOOTH_MODEL"
                }
                detections.append(detection_item)

        warnings_list = [
            "AVISO METODOLÓGICO: Una lista vacía de detecciones NO implica ausencia de patología cariosa.",
            "REVISIÓN PROFESIONAL: Salida sujeta a corroboración visual y clínica por el odontólogo tratante."
        ]

        response_payload: Dict[str, Any] = {
            "contract_version": "1.0.0",
            "request_id": req_id,
            "status": "SUCCESS",
            "model_metadata": {
                "model_name": "DentiScan — YOLO11-Caries",
                "role": "Modelo oficial de detección de posibles lesiones cariosas",
                "training_version": "V26.1",
                "selection_status": "MODELO_OFICIAL_DENTISCAN",
                "selected_checkpoint": "best.pt, época 51",
                "current_implementation_status": "PENDIENTE_INTEGRACION_CONJUNTA",
                "delivery_package_version": "VERSION_FINAL_A0_20261121",
                "checkpoint_sha256": EXPECTED_CHECKPOINT_SHA256,
                "input_resolution_trained": DEFAULT_IMGSZ,
                "task": "object_detection"
            },
            "operating_point_used": {
                "name": operating_point.lower(),
                "confidence_threshold": float(conf),
                "nms_iou_threshold": float(iou)
            },
            "image_metadata": {
                "original_width_px": orig_w,
                "original_height_px": orig_h,
                "channels": 3
            },
            "inference_telemetry": {
                "device_used": self.device,
                "inference_time_ms": round(t_elapsed_ms, 2)
            },
            "summary": {
                "total_detections": len(detections),
                "has_suspected_caries": len(detections) > 0
            },
            "detections": detections,
            "warnings": warnings_list,
            "clinical_governance": {
                "regulatory_status": "INVESTIGATIONAL_USE_ONLY",
                "disclaimer": CLINICAL_DISCLAIMER,
                "patient_independence_certified": False,
                "validation_cohort_status": "VALIDACION_A0_CONGELADA"
            }
        }

        return response_payload
