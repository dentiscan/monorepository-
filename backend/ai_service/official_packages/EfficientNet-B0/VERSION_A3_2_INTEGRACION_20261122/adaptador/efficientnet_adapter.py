"""
DentiScan - EfficientNet-B0 Severity Classification Adapter (Versión A3.1 Blindada)
Módulo independiente de inferencia para clasificación de severidad de caries dental (D0 - D4).
Diseñado para integración con backend FastAPI y consumo desde frontend Flutter bajo modelo de confianza cero.

Denominación Oficial:
"EfficientNet-B0 — Modelo oficial seleccionado para la clasificación de severidad de lesiones cariosas de DentiScan."

Estados Oficiales:
- Selección: MODELO_OFICIAL_DENTISCAN
- Entrenamiento: ENTRENAMIENTO_FINALIZADO
- Implementación: LISTO_PARA_INTEGRACION_DENTISCAN
- Condición Operativa: PENDIENTE_INTEGRACION_CONJUNTA
- Certificación Clínica: NO CERTIFICADA

Versión de Entrega: VERSION_A3_1_INTEGRACION_20261122
Checkpoint Canónico: best.pt (Época 76, Macro-F1: 0.787404, Exactitud: 87.40%)
"""

import io
import os
import re
import math
import time
import uuid
import json
import base64
import hashlib
from dataclasses import dataclass, FrozenInstanceError
from pathlib import Path
from typing import Union, Dict, Any, List, Optional, Tuple

import numpy as np
import torch
import torch.nn as nn
from PIL import Image

try:
    import torchvision.models as models
    import torchvision.transforms as T
except ImportError:
    models = None
    T = None

try:
    import jsonschema
    HAS_JSONSCHEMA = True
except ImportError:
    HAS_JSONSCHEMA = False

# ==============================================================================
# CONSTANTES CRIPTOGRÁFICAS Y LÍMITES DE SEGURIDAD
# ==============================================================================
EXPECTED_CHECKPOINT_BYTES: int = 48648331
EXPECTED_CHECKPOINT_SHA256: str = "6554f71223d0438d4c4f908e66eca2e2a89fe7125fda38f7a46c83bb380c1adc"
MODEL_ARCHITECTURE: str = "efficientnet_b0"
NUM_CLASSES: int = 5
INPUT_RESOLUTION: int = 224

# Límites de seguridad para imágenes
MAX_IMAGE_FILE_BYTES: int = 10 * 1024 * 1024  # 10 MB máximo
MIN_IMAGE_DIMENSION: int = 32                  # 32 px mínimo
MAX_IMAGE_DIMENSION: int = 4096                # 4096 px máximo

# Formatos de imagen estrictamente autorizados
SUPPORTED_IMAGE_FORMATS: Tuple[str, ...] = ("PNG", "JPEG", "TIFF", "BMP")

# Mapeo oficial de clases canónicas
SEVERITY_CLASSES: Dict[int, Dict[str, str]] = {
    0: {"code": "D0", "name": "Sano / Sin Caries"},
    1: {"code": "D1", "name": "Caries de Esmalte Inicial"},
    2: {"code": "D2", "name": "Caries de Esmalte Avanzada"},
    3: {"code": "D3", "name": "Caries Dentinaria"},
    4: {"code": "D4", "name": "Caries Dentinaria Profunda / Lesión Pulpar"}
}

# Tabla de Métricas Oficiales Históricas
BENCHMARK_METRICS_OFFICIAL = {
    "V3": {
        "epoch": 12,
        "accuracy": 0.864926,
        "macro_f1": 0.775883,
        "d3_to_d0_errors": 54,
        "status": "HISTORICO"
    },
    "Exp_B": {
        "epoch": 14,
        "max_epochs": 19,
        "accuracy": 0.864359,
        "macro_f1": 0.766794,
        "d3_to_d0_errors": 46,
        "status": "HISTORICO"
    },
    "Exp_C": {
        "epoch": 76,
        "max_epochs": 200,
        "accuracy": 0.874007,
        "macro_f1": 0.787404,
        "balanced_accuracy": 0.775096,
        "d3_to_d0_errors": 61,
        "per_class_f1": {
            "D0": 0.896027,
            "D1": 0.492308,
            "D2": 0.952275,
            "D3": 0.846411,
            "D4": 0.750000
        },
        "status": "SELECCION_OFICIAL"
    }
}


# ==============================================================================
# JERARQUÍA DE EXCEPCIONES TÉCNICAS FAIL-CLOSED
# ==============================================================================
class EfficientNetAdapterError(Exception):
    """Excepción base para fallas en el adaptador de severidad EfficientNet-B0."""
    pass

class CheckpointIntegrityError(EfficientNetAdapterError):
    """Excepción lanzada cuando el checkpoint no coincide en hash SHA-256 o tamaño exacto."""
    pass

class UnsupportedImageFormatError(EfficientNetAdapterError, ValueError):
    """Excepción lanzada cuando el formato de imagen no está en la lista de formatos estrictamente permitidos."""
    pass

class PanoramicImageRejectedError(EfficientNetAdapterError, ValueError):
    """Excepción lanzada cuando se intenta enviar una radiografía panorámica completa en lugar de un ROI dental."""
    pass

class ImageValidationError(EfficientNetAdapterError, ValueError):
    """Excepción lanzada cuando los bytes o dimensiones de la imagen son inválidos."""
    pass

class MetadataValidationError(ImageValidationError):
    """Excepción lanzada cuando los metadatos suministrados no cumplen las restricciones de tipo, rango o esquema."""
    pass

class InvalidRoiHashError(MetadataValidationError):
    """Excepción lanzada cuando el hash SHA-256 del ROI está ausente, no es de 64 caracteres hex o está malformado."""
    pass

class ToothIdMismatchError(MetadataValidationError):
    """Excepción lanzada cuando el tooth_id del llamador discrepa del tooth_id certificado en el contexto de confianza."""
    pass

class ArbitraryPathAccessError(EfficientNetAdapterError, PermissionError):
    """Excepción lanzada cuando se intenta proporcionar rutas locales en la interfaz pública."""
    pass

class BoundingBoxValidationError(EfficientNetAdapterError, ValueError):
    """Excepción lanzada cuando las coordenadas de la bounding box son inconsistentes o fuera de límites."""
    pass

class UnauthorizedRoiBoundingBoxError(BoundingBoxValidationError):
    """Excepción lanzada cuando un llamador envía un bbox no autorizado para un ROI previamente certificado."""
    pass

class UnverifiedRoiProvenanceError(EfficientNetAdapterError, ValueError):
    """Excepción lanzada cuando el ROI no cuenta con procedencia verificada del flujo interno de detección."""
    pass

class ClientSelfCertificationError(UnverifiedRoiProvenanceError):
    """Excepción lanzada cuando un cliente externo intenta autodeclarar su propio estado de verificación."""
    pass


# ==============================================================================
# CONTEXTO DE CONFIANZA INMUTABLE (PROVENANCE TRUST CONTEXT V-A3.1)
# ==============================================================================
@dataclass(frozen=True)
class VerifiedRoiContext:
    """
    Contexto de confianza inmutable generado exclusivamente por el backend interno de DentiScan
    (FastAPI / detector YOLO11-Findings) tras verificar la autenticidad, pertenencia y hash del ROI.
    
    FRONTERA DE CONFIANZA Y AUDITORÍA CRÍTICA (V-A3.2):
    1. El hash SHA-256 acredita EXCLUSIVAMENTE la igualdad de bytes respecto al valor esperado; la autenticidad
       de la procedencia y la autorización clínica dependen de una consulta confiable en la base de datos del backend.
    2. La mera instanciación de este objeto en memoria NO constituye una certificación criptográfica independiente
       ni sustituye la verificación de sesión, paciente y permisos del estudio por el servidor FastAPI.
    3. El backend del servidor debe recuperar los bytes o el hash autorizado desde el almacén auditado ANTES de
       construir este contexto y transferirlo a la inferencia.
    4. Ninguna caja delimitadora (bbox) declarada por el cliente puede modificar el contenido ni recortar un ROI verificado.
    """
    roi_id: str
    roi_sha256: str
    source_pipeline: str
    tooth_id: Optional[str] = None
    study_id: Optional[str] = None
    study_bbox: Optional[Tuple[float, float, float, float]] = None
    crop_bbox: Optional[Tuple[float, float, float, float]] = None
    coordinate_space: Optional[str] = "ABSOLUTE_PIXEL"
    certified_by: str = "DENTISCAN_INTERNAL_SERVER"
    certification_timestamp: Optional[float] = None

    def __init__(
        self,
        roi_id: str,
        source_pipeline: str,
        roi_sha256: Optional[str] = None,
        image_sha256: Optional[str] = None,
        tooth_id: Optional[Union[str, int]] = None,
        study_id: Optional[str] = None,
        study_bbox: Optional[Union[Tuple[float, float, float, float], List[float]]] = None,
        crop_bbox: Optional[Union[Tuple[float, float, float, float], List[float]]] = None,
        coordinate_space: Optional[str] = "ABSOLUTE_PIXEL",
        certified_by: str = "DENTISCAN_INTERNAL_SERVER",
        certification_timestamp: Optional[float] = None
    ):
        if not isinstance(roi_id, str) or not roi_id.strip():
            raise MetadataValidationError("roi_id en VerifiedRoiContext debe ser una cadena no vacía.")

        eff_sha = roi_sha256 if roi_sha256 is not None else image_sha256
        if not eff_sha or not isinstance(eff_sha, str) or not re.match(r"^[a-fA-F0-9]{64}$", eff_sha.strip()):
            raise InvalidRoiHashError(
                f"roi_sha256 es obligatorio y debe ser un hash SHA-256 hexadecimal válido de 64 caracteres. "
                f"Recibido: {repr(eff_sha)}."
            )

        valid_pipelines = (
            "YOLO11_FINDINGS_ROI",
            "SEGMENTATION_PIPELINE",
            "INTERNAL_TEST_HARNESS",
            "UNIT_TEST_PIPELINE",
            "INTERNAL_BENCHMARK_VALIDATION"
        )
        if source_pipeline not in valid_pipelines:
            raise UnverifiedRoiProvenanceError(
                f"source_pipeline '{source_pipeline}' no autorizada. Pipelines válidos: {', '.join(valid_pipelines)}."
            )

        object.__setattr__(self, "roi_id", roi_id.strip())
        object.__setattr__(self, "roi_sha256", eff_sha.strip().lower())
        object.__setattr__(self, "source_pipeline", source_pipeline)
        object.__setattr__(self, "tooth_id", str(tooth_id).strip() if tooth_id is not None else None)
        object.__setattr__(self, "study_id", study_id)
        object.__setattr__(self, "study_bbox", tuple(study_bbox) if study_bbox else None)
        object.__setattr__(self, "crop_bbox", tuple(crop_bbox) if crop_bbox else None)
        object.__setattr__(self, "coordinate_space", coordinate_space)
        object.__setattr__(self, "certified_by", certified_by)
        object.__setattr__(self, "certification_timestamp", certification_timestamp if certification_timestamp is not None else time.time())



    @property
    def image_sha256(self) -> str:
        """Alias compatible para roi_sha256."""
        return self.roi_sha256

    def to_dict(self) -> Dict[str, Any]:
        return {
            "roi_id": self.roi_id,
            "roi_sha256": self.roi_sha256,
            "image_sha256": self.roi_sha256,
            "source_pipeline": self.source_pipeline,
            "study_id": self.study_id,
            "tooth_id": self.tooth_id,
            "study_bbox": list(self.study_bbox) if self.study_bbox else None,
            "crop_bbox": list(self.crop_bbox) if self.crop_bbox else None,
            "coordinate_space": self.coordinate_space,
            "verified_by": self.certified_by,
            "certified_by": self.certified_by,
            "certification_timestamp": self.certification_timestamp
        }


# ==============================================================================
# PREPROCESAMIENTO IDÉNTICO A EXP C (VALIDACIÓN OFICIAL)
# ==============================================================================
class LetterboxResize:
    """Redimensionamiento letterbox preservando relación de aspecto con relleno negro (idéntico a Exp C)."""
    def __init__(self, target_size: int = 224, fill: int = 0):
        self.target_size = target_size
        self.fill = fill

    def __call__(self, img: Image.Image) -> Image.Image:
        w, h = img.size
        scale = self.target_size / max(w, h)
        nw, nh = max(1, int(round(w * scale))), max(1, int(round(h * scale)))
        resized = img.resize((nw, nh), Image.Resampling.BILINEAR)
        new_img = Image.new("RGB", (self.target_size, self.target_size), (self.fill, self.fill, self.fill))
        dx = (self.target_size - nw) // 2
        dy = (self.target_size - nh) // 2
        new_img.paste(resized, (dx, dy))
        return new_img


# ==============================================================================
# ADAPTADOR OFICIAL EFFICIENTNET-B0 (VERSIÓN A3.1)
# ==============================================================================
class EfficientNetB0SeverityAdapter:
    """
    Adaptador oficial de inferencia para clasificación de severidad de caries en DentiScan (V-A3.2).
    Garantiza:
    1. Contexto de confianza inmutable (`VerifiedRoiContext`) con hash SHA-256 obligatorio.
    2. Prioridad estricta al `tooth_id` verificado y rechazo de discrepancias del llamador (`ToothIdMismatchError`).
    3. Protección contra alteración de recorte: un bbox libre no puede reclasificar un ROI certificado (`UnauthorizedRoiBoundingBoxError`).
    4. Validación estricta contra `input_metadata.schema.json`.
    5. Prohibición absoluta de acceso por rutas en la interfaz pública (únicamente bytes en memoria).
    """
    def __init__(
        self,
        model_path: Optional[Union[str, Path]] = None,
        device: Optional[str] = None,
        enforce_sha256: bool = True,
        strict_provenance_enforced: bool = True
    ):
        if models is None or T is None:
            raise ImportError("PyTorch y torchvision deben estar instalados para usar EfficientNetB0SeverityAdapter.")

        if model_path is None:
            default_path = Path(__file__).resolve().parent.parent / "modelo" / "best.pt"
            self.model_path = default_path
        else:
            self.model_path = Path(model_path)

        if not self.model_path.is_file():
            raise FileNotFoundError(f"Checkpoint no encontrado en: {self.model_path}")

        # Verificación criptográfica estricta previa a la carga
        if enforce_sha256:
            self._verify_checkpoint_integrity()

        # Selección de dispositivo
        if device is not None:
            self.device = torch.device(device)
        else:
            self.device = torch.device("cuda" if torch.cuda.is_available() else "cpu")

        self.strict_provenance_enforced = strict_provenance_enforced

        # Cargar esquema JSON si está disponible
        self.input_schema: Optional[Dict[str, Any]] = self._load_input_schema()

        # Construir y cargar la arquitectura oficial
        self.model = self._build_architecture()
        self._load_weights()
        self.model.eval()

        # Configurar transformaciones de inferencia (Exp C)
        self.letterbox = LetterboxResize(target_size=INPUT_RESOLUTION, fill=0)
        self.transform = T.Compose([
            T.ToTensor(),
            T.Normalize(mean=[0.485, 0.456, 0.406], std=[0.229, 0.224, 0.225])
        ])

        # Metadatos auditables del checkpoint
        self.checkpoint_epoch = 76
        self.checkpoint_macro_f1 = 0.787404
        self.checkpoint_accuracy = 0.874007
        self.checkpoint_balanced_accuracy = 0.775096

    def _load_input_schema(self) -> Optional[Dict[str, Any]]:
        schema_path = Path(__file__).resolve().parent.parent / "configuracion" / "input_metadata.schema.json"
        if schema_path.is_file():
            try:
                with open(schema_path, "r", encoding="utf-8") as f:
                    return json.load(f)
            except Exception:
                return None
        return None

    def _verify_checkpoint_integrity(self) -> None:
        file_size = self.model_path.stat().st_size
        if file_size != EXPECTED_CHECKPOINT_BYTES:
            raise CheckpointIntegrityError(
                f"Tamaño inválido para checkpoint {self.model_path.name}: "
                f"esperado {EXPECTED_CHECKPOINT_BYTES} bytes, obtenido {file_size} bytes."
            )

        sha256_hash = hashlib.sha256()
        with open(self.model_path, "rb") as f:
            for byte_block in iter(lambda: f.read(65536), b""):
                sha256_hash.update(byte_block)
        calculated_sha = sha256_hash.hexdigest().lower()

        if calculated_sha != EXPECTED_CHECKPOINT_SHA256:
            raise CheckpointIntegrityError(
                f"Hash SHA-256 corrupto o no autorizado para {self.model_path.name}: "
                f"esperado {EXPECTED_CHECKPOINT_SHA256}, calculado {calculated_sha}."
            )

    def _build_architecture(self) -> nn.Module:
        model = models.efficientnet_b0(weights=None)
        in_features = model.classifier[1].in_features
        model.classifier[1] = nn.Linear(in_features, NUM_CLASSES)
        return model.to(self.device)

    def _load_weights(self) -> None:
        checkpoint = torch.load(self.model_path, map_location=self.device, weights_only=False)
        if isinstance(checkpoint, dict) and "model_state_dict" in checkpoint:
            state_dict = checkpoint["model_state_dict"]
        elif isinstance(checkpoint, dict) and "state_dict" in checkpoint:
            state_dict = checkpoint["state_dict"]
        elif isinstance(checkpoint, dict):
            state_dict = checkpoint
        else:
            raise CheckpointIntegrityError("Formato de checkpoint incompatible. No se encontró state_dict.")

        clean_state_dict = {}
        for k, v in state_dict.items():
            clean_k = k[7:] if k.startswith("module.") else k
            clean_state_dict[clean_k] = v

        self.model.load_state_dict(clean_state_dict)

    def _validate_input_metadata_schema(self, metadata: Any) -> None:
        """Valida que los metadatos suministrados cumplan estrictamente input_metadata.schema.json."""
        if not isinstance(metadata, dict):
            raise MetadataValidationError(f"Los metadatos deben ser un objeto JSON (dict). Recibido: {type(metadata).__name__}.")

        # Validación formal con jsonschema si está disponible
        if HAS_JSONSCHEMA and self.input_schema is not None:
            try:
                jsonschema.validate(instance=metadata, schema=self.input_schema)
            except jsonschema.exceptions.ValidationError as ve:
                raise MetadataValidationError(f"Fallo de validación de esquema JSON: {ve.message}") from ve

        # Validación estricta incorporada (Fail-Closed sin dependencias)
        allowed_keys = {"roi_id", "tooth_id", "bbox", "coordinate_space"}
        extra_keys = set(metadata.keys()) - allowed_keys
        if extra_keys:
            raise MetadataValidationError(
                f"Metadatos contienen campos no autorizados por el esquema: {sorted(list(extra_keys))}."
            )

        if "roi_id" not in metadata:
            raise MetadataValidationError("El campo 'roi_id' es obligatorio según el esquema de metadatos.")

        roi_id_val = metadata["roi_id"]
        if not isinstance(roi_id_val, str) or not roi_id_val.strip():
            raise MetadataValidationError(f"'roi_id' debe ser una cadena no vacía. Recibido: {repr(roi_id_val)}.")

        tooth_id_val = metadata.get("tooth_id")
        if tooth_id_val is not None and not isinstance(tooth_id_val, (str, int)):
            raise MetadataValidationError(f"'tooth_id' debe ser una cadena o null. Recibido: {type(tooth_id_val).__name__}.")

        bbox_val = metadata.get("bbox")
        if bbox_val is not None:
            if not isinstance(bbox_val, (list, tuple)) or len(bbox_val) != 4:
                raise MetadataValidationError(f"'bbox' debe ser una lista de 4 números. Recibido: {bbox_val}.")
            if "coordinate_space" not in metadata or metadata["coordinate_space"] not in ("ABSOLUTE_PIXEL", "NORMALIZED_0_1"):
                raise MetadataValidationError(
                    "Si 'bbox' está presente, 'coordinate_space' es obligatorio y debe ser 'ABSOLUTE_PIXEL' o 'NORMALIZED_0_1'."
                )

    def _validate_and_load_bytes(self, image_bytes: bytes) -> Image.Image:
        """Valida tamaño, formato y dimensiones de los bytes sin acceder a disco."""
        if not image_bytes or len(image_bytes) == 0:
            raise ImageValidationError("Buffer de imagen vacío: se recibieron 0 bytes.")

        if len(image_bytes) > MAX_IMAGE_FILE_BYTES:
            raise ImageValidationError(
                f"El archivo ({len(image_bytes)} bytes) excede el límite máximo de {MAX_IMAGE_FILE_BYTES} bytes (10 MB)."
            )

        try:
            stream = io.BytesIO(image_bytes)
            img = Image.open(stream)
            img_format = img.format
            if img_format not in SUPPORTED_IMAGE_FORMATS:
                raise UnsupportedImageFormatError(
                    f"Formato '{img_format}' no autorizado. Formatos permitidos: {', '.join(SUPPORTED_IMAGE_FORMATS)}."
                )

            w, h = img.size
            if w < MIN_IMAGE_DIMENSION or h < MIN_IMAGE_DIMENSION:
                raise ImageValidationError(
                    f"Dimensiones insuficientes ({w}x{h}). El tamaño mínimo autorizado es {MIN_IMAGE_DIMENSION}x{MIN_IMAGE_DIMENSION} px."
                )

            if w > MAX_IMAGE_DIMENSION or h > MAX_IMAGE_DIMENSION:
                raise ImageValidationError(
                    f"Dimensiones excesivas ({w}x{h}). El tamaño máximo autorizado es {MAX_IMAGE_DIMENSION}x{MAX_IMAGE_DIMENSION} px."
                )

            # Sanity Pre-check: Detección preventiva de panorámicas completas
            aspect_ratio = max(w, h) / max(min(w, h), 1)
            if (w >= 1600 or h >= 1600) and aspect_ratio > 1.8:
                raise PanoramicImageRejectedError(
                    f"Imagen con dimensiones panorámicas ({w}x{h}, aspect ratio {aspect_ratio:.2f}) rechazada. "
                    "EfficientNet-B0 clasifica exclusivamente recortes locales (ROIs) de piezas dentales."
                )

            img_rgb = img.convert("RGB")
            return img_rgb
        except (UnsupportedImageFormatError, ImageValidationError, PanoramicImageRejectedError):
            raise
        except Exception as e:
            raise ImageValidationError(f"Fallo al decodificar la imagen: {str(e)}") from e

    def _validate_bbox(
        self,
        bbox: Optional[Union[List[float], Tuple[float, ...]]],
        img_w: int,
        img_h: int,
        coordinate_space: Optional[str] = None
    ) -> Optional[Dict[str, Any]]:
        """Valida que la bounding box sea finita, ordenada y esté dentro de los límites estrictos de la imagen."""
        if bbox is None:
            return None
        if not isinstance(bbox, (list, tuple)) or len(bbox) != 4:
            raise BoundingBoxValidationError(f"bbox debe ser una lista de 4 números [x_min, y_min, x_max, y_max]. Recibido: {bbox}")

        if coordinate_space not in ("ABSOLUTE_PIXEL", "NORMALIZED_0_1"):
            raise BoundingBoxValidationError(
                f"Espacio de coordenadas '{coordinate_space}' no reconocido o ausente. "
                "Debe ser estrictamente 'ABSOLUTE_PIXEL' o 'NORMALIZED_0_1'."
            )

        coords: List[float] = []
        for idx, val in enumerate(bbox):
            try:
                fval = float(val)
            except (ValueError, TypeError) as e:
                raise BoundingBoxValidationError(f"Valor no numérico en bbox[{idx}]: {val}")
            if math.isnan(fval) or math.isinf(fval):
                raise BoundingBoxValidationError(f"Valor no finito (NaN o Inf) detectado en bbox[{idx}]: {val}")
            coords.append(fval)

        x_min, y_min, x_max, y_max = coords

        if x_min >= x_max or y_min >= y_max:
            raise BoundingBoxValidationError(
                f"Coordenadas de bbox invertidas o vacías: x_min={x_min}, x_max={x_max}, y_min={y_min}, y_max={y_max}"
            )

        if x_min < 0 or y_min < 0:
            raise BoundingBoxValidationError(f"Coordenadas de bbox no pueden ser negativas: {[x_min, y_min, x_max, y_max]}")

        if coordinate_space == "NORMALIZED_0_1":
            if not (0.0 <= x_min < x_max <= 1.0 and 0.0 <= y_min < y_max <= 1.0):
                raise BoundingBoxValidationError(
                    f"Coordenadas normalizadas fuera del rango estricto [0.0, 1.0]: {[x_min, y_min, x_max, y_max]}"
                )
        elif coordinate_space == "ABSOLUTE_PIXEL":
            if x_max > img_w or y_max > img_h:
                raise BoundingBoxValidationError(
                    f"Coordenadas de píxeles {[x_min, y_min, x_max, y_max]} exceden las dimensiones reales de la imagen ({img_w}x{img_h})."
                )

        return {
            "coordinates": [x_min, y_min, x_max, y_max],
            "coordinate_space": coordinate_space
        }

    def _execute_inference(self, img_pil: Image.Image) -> Tuple[np.ndarray, int, float]:
        """Ejecuta inferencia sobre imagen PIL recortada usando el pipeline oficial de Exp C."""
        letterboxed = self.letterbox(img_pil)
        tensor_in = self.transform(letterboxed).unsqueeze(0).to(self.device)

        with torch.no_grad():
            logits = self.model(tensor_in)
            probs = torch.softmax(logits, dim=1).cpu().numpy()[0]

        pred_idx = int(np.argmax(probs))
        confidence = float(probs[pred_idx])
        return probs, pred_idx, confidence

    def predict(
        self,
        image_bytes: Union[bytes, io.BytesIO],
        metadata: Optional[Dict[str, Any]] = None,
        trusted_context: Optional[VerifiedRoiContext] = None
    ) -> Dict[str, Any]:
        """
        Interfaz pública de inferencia para backend FastAPI / frontend Flutter (V-A3.2).
        
        Restricciones de seguridad y contrato de confianza:
        1. Acepta exclusivamente bytes en memoria (bytes/BytesIO). Prohíbe rutas de archivos.
        2. Rechaza cualquier intento de auto-certificación por el cliente (`ClientSelfCertificationError`).
        3. Valida estrictamente metadatos contra `input_metadata.schema.json`.
        4. Exige VerifiedRoiContext con hash SHA-256 obligatorio para `provenance_verified=True`.
        5. Otorga prioridad absoluta al `tooth_id` verificado y rechaza discrepancias del llamador (`ToothIdMismatchError`).
        6. Prohíbe que un bbox arbitrario del llamador altere la región certificada (`UnauthorizedRoiBoundingBoxError`).
        """
        if isinstance(image_bytes, (str, Path)):
            raise ArbitraryPathAccessError(
                "La interfaz pública de inferencia únicamente acepta bytes binarios en memoria (bytes/BytesIO). "
                "El acceso mediante rutas del sistema de archivos está prohibido en el contrato público."
            )

        if isinstance(image_bytes, io.BytesIO):
            raw_bytes = image_bytes.getvalue()
        elif isinstance(image_bytes, (bytes, bytearray)):
            raw_bytes = bytes(image_bytes)
        else:
            raise TypeError(f"image_bytes debe ser de tipo bytes o io.BytesIO. Recibido: {type(image_bytes)}")

        meta_dict = dict(metadata) if isinstance(metadata, dict) else {}

        # RECHAZO DE AUTOCERTIFICACIÓN
        if "provenance_status" in meta_dict or "provenance_verified" in meta_dict:
            raise ClientSelfCertificationError(
                "El cliente externo no tiene autorización para autodeclarar 'provenance_status' o 'provenance_verified'. "
                "La certificación de procedencia requiere un VerifiedRoiContext generado por el backend."
            )

        # Validación formal contra input_metadata.schema.json si se suministraron metadatos
        if metadata is not None:
            self._validate_input_metadata_schema(metadata)

        # Control estricto de procedencia
        provenance_verified = False
        provenance_status = "UNVERIFIED_EXTERNAL_REQUEST"
        context_payload: Optional[Dict[str, Any]] = None
        effective_tooth_id: Optional[str] = None

        if trusted_context is not None:
            if not isinstance(trusted_context, VerifiedRoiContext):
                raise UnverifiedRoiProvenanceError("trusted_context debe ser una instancia de VerifiedRoiContext.")
            
            # Verificación criptográfica exacta de los bytes del ROI
            calc_sha = hashlib.sha256(raw_bytes).hexdigest().lower()
            if calc_sha != trusted_context.roi_sha256.lower():
                raise UnverifiedRoiProvenanceError(
                    f"Discrepancia en hash del ROI: esperado {trusted_context.roi_sha256}, calculado {calc_sha}."
                )

            # Verificación de coincidencia de roi_id
            if meta_dict.get("roi_id") is not None and meta_dict["roi_id"] != trusted_context.roi_id:
                raise UnverifiedRoiProvenanceError(
                    f"Discrepancia de identificador: roi_id declarado ({meta_dict['roi_id']}) "
                    f"difiere del contexto de confianza ({trusted_context.roi_id})."
                )

            # PRIORIDAD Y VALIDACIÓN DE TOOTH_ID: El contexto verificado manda
            effective_tooth_id = trusted_context.tooth_id
            caller_tooth_id = meta_dict.get("tooth_id")
            if caller_tooth_id is not None and effective_tooth_id is not None:
                if str(caller_tooth_id).strip() != str(effective_tooth_id).strip():
                    raise ToothIdMismatchError(
                        f"Discrepancia crítica de diente: el llamador declaró tooth_id={caller_tooth_id}, "
                        f"pero el contexto verificado autoriza exclusivamente tooth_id={effective_tooth_id}."
                    )

        # Procesamiento y decodificación de imagen temprana para validación geométrica
        t0 = time.time()
        img_pil = self._validate_and_load_bytes(raw_bytes)
        img_w, img_h = img_pil.size

        coord_space = meta_dict.get("coordinate_space")
        bbox_raw = meta_dict.get("bbox")
        bbox_validated = self._validate_bbox(bbox_raw, img_w, img_h, coordinate_space=coord_space)

        if trusted_context is not None:
            # CONTROL ESTRICTO DE BOUNDING BOX AUTORIZADO (V-A3.2):
            # 1. En presencia de trusted_context, los bytes de entrada ya son el recorte autorizado.
            # 2. Ninguna caja aportada por el cliente puede modificar ni re-recortar el ROI verificado.
            # 3. No se permite que cambiar coordinate_space omita la validación de geometría.
            caller_bbox = meta_dict.get("bbox")
            if caller_bbox is not None:
                caller_space = meta_dict.get("coordinate_space", "ABSOLUTE_PIXEL")
                if trusted_context.crop_bbox is not None:
                    ctx_space = getattr(trusted_context, "coordinate_space", "ABSOLUTE_PIXEL") or "ABSOLUTE_PIXEL"
                    if caller_space == ctx_space:
                        tol = 1e-4 if caller_space == "NORMALIZED_0_1" else 1.0
                        diffs = [abs(a - b) for a, b in zip(caller_bbox, trusted_context.crop_bbox)]
                        if any(d > tol for d in diffs):
                            raise UnauthorizedRoiBoundingBoxError(
                                f"Bounding box no autorizada: bbox declarado {caller_bbox} difiere de la región "
                                f"certificada en el contexto de confianza {trusted_context.crop_bbox}."
                            )
                    else:
                        # Espacio de coordenadas diferente: transformar utilizando dimensiones verificadas del ROI
                        if caller_space == "NORMALIZED_0_1" and ctx_space == "ABSOLUTE_PIXEL":
                            conv_bbox = [caller_bbox[0] * img_w, caller_bbox[1] * img_h, caller_bbox[2] * img_w, caller_bbox[3] * img_h]
                            diffs = [abs(a - b) for a, b in zip(conv_bbox, trusted_context.crop_bbox)]
                            if any(d > 1.0 for d in diffs):
                                raise UnauthorizedRoiBoundingBoxError(
                                    f"Bounding box no autorizada: bbox normalizado {caller_bbox} transformado a absoluto {conv_bbox} "
                                    f"difiere de la región certificada {trusted_context.crop_bbox}."
                                )
                        elif caller_space == "ABSOLUTE_PIXEL" and ctx_space == "NORMALIZED_0_1":
                            conv_bbox = [caller_bbox[0] / img_w, caller_bbox[1] / img_h, caller_bbox[2] / img_w, caller_bbox[3] / img_h]
                            diffs = [abs(a - b) for a, b in zip(conv_bbox, trusted_context.crop_bbox)]
                            if any(d > 1e-4 for d in diffs):
                                raise UnauthorizedRoiBoundingBoxError(
                                    f"Bounding box no autorizada: bbox absoluto {caller_bbox} transformado a normalizado {conv_bbox} "
                                    f"difiere de la región certificada {trusted_context.crop_bbox}."
                                )
                        else:
                            raise UnauthorizedRoiBoundingBoxError(
                                f"Espacios de coordenadas incompatibles para conversión: {caller_space} vs {ctx_space}."
                            )
                elif trusted_context.study_bbox is not None:
                    ctx_space = getattr(trusted_context, "coordinate_space", "ABSOLUTE_PIXEL") or "ABSOLUTE_PIXEL"
                    if caller_space == ctx_space:
                        tol = 1e-4 if caller_space == "NORMALIZED_0_1" else 1.0
                        diffs = [abs(a - b) for a, b in zip(caller_bbox, trusted_context.study_bbox)]
                        if any(d > tol for d in diffs):
                            raise UnauthorizedRoiBoundingBoxError(
                                f"Bounding box no autorizada: bbox declarado {caller_bbox} difiere de la región "
                                f"certificada en el estudio {trusted_context.study_bbox}."
                            )
                    else:
                        # Espacios de coordenadas diferentes para study_bbox:
                        # Las dimensiones del estudio original no están disponibles en los bytes del ROI recortado.
                        # Conforme a la regla de auditoría: si no existe información suficiente para la transformación, rechazar.
                        raise UnauthorizedRoiBoundingBoxError(
                            f"Discrepancia geométrica no convertible: el llamador envió bbox={caller_bbox} en coordinate_space='{caller_space}', "
                            f"pero el estudio autorizado define study_bbox={trusted_context.study_bbox} en coordinate_space='{ctx_space}'. "
                            "No se puede omitir la validación de geometría ni transformar espacios sin dimensiones de estudio "
                            "certificadas por backend. Solicitud rechazada por contrato de confianza de geometría."
                        )
                else:
                    # El contexto verificado no autoriza ninguna bounding box adicional
                    raise UnauthorizedRoiBoundingBoxError(
                        f"Bounding box no autorizada: el llamador envió bbox={caller_bbox}, pero el contexto de confianza "
                        "no autoriza ninguna caja delimitadora adicional para este ROI."
                    )

            provenance_verified = True
            provenance_status = "VERIFIED_INTERNAL_WORKFLOW"
            context_payload = trusted_context.to_dict()
            effective_roi_id = trusted_context.roi_id
        else:
            if self.strict_provenance_enforced:
                raise UnverifiedRoiProvenanceError(
                    "Procedencia no verificada: Solicitud rechazada porque no cuenta con un VerifiedRoiContext "
                    "emitido por el backend interno de detección/segmentación."
                )
            effective_roi_id = meta_dict.get("roi_id") if meta_dict.get("roi_id") is not None else f"UNVERIFIED_{uuid.uuid4().hex[:8]}"
            effective_tooth_id = str(meta_dict["tooth_id"]).strip() if meta_dict.get("tooth_id") is not None else None

        # PRESERVACIÓN RIGUROSA DEL RECORTE AUTORIZADO (V-A3.2):
        # En presencia de trusted_context, los bytes de entrada ya son el recorte autorizado (ROI).
        # Ningún bbox del llamador puede modificar ni re-recortar la imagen.
        # El recorte SOLO se permite en modo no verificado (trusted_context is None).
        roi_img = img_pil
        if bbox_validated is not None and trusted_context is None:
            c = bbox_validated["coordinates"]
            if bbox_validated["coordinate_space"] == "NORMALIZED_0_1":
                box = (int(c[0] * img_w), int(c[1] * img_h), int(c[2] * img_w), int(c[3] * img_h))
            else:
                box = (int(c[0]), int(c[1]), int(c[2]), int(c[3]))
            if box[2] > box[0] and box[3] > box[1]:
                roi_img = img_pil.crop(box)

        probs, pred_idx, confidence = self._execute_inference(roi_img)
        inference_time_ms = round((time.time() - t0) * 1000.0, 2)

        class_info = SEVERITY_CLASSES[pred_idx]
        softmax_dict = {SEVERITY_CLASSES[i]["code"]: float(probs[i]) for i in range(NUM_CLASSES)}
        underestimation_warning = pred_idx in (2, 3) and (float(probs[0]) > 0.10)

        response: Dict[str, Any] = {
            "prediction_id": f"pred_{uuid.uuid4().hex[:12]}",
            "roi_id": effective_roi_id,
            "tooth_id": effective_tooth_id,
            "severity_code": class_info["code"],
            "severity_name": class_info["name"],
            "severity_index": pred_idx,
            "softmax_probabilities": softmax_dict,
            "confidence": round(confidence, 4),
            "is_calibrated": False,
            "calibration_note": (
                "Probabilidades directas de softmax sin calibración isotónica o escalado de temperatura. "
                "No representan riesgos clínicos directos ni probabilidades epidemiológicas calibradas."
            ),
            "clinical_notes": (
                "Orientación técnica de severidad basada en aprendizaje profundo sobre radiografías panorámicas. "
                "Cualquier decisión de tratamiento debe basarse en la examinación clínica odontológica presencial."
            ),
            "disclaimer": (
                "Dispositivo de apoyo a la investigación no homologado para diagnóstico clínico autónomo. "
                "El uso de DentiScan en entornos clínicos reales requiere validación y supervisión profesional."
            ),
            "underestimation_warning": underestimation_warning,
            "provenance_verified": provenance_verified,
            "provenance_status": provenance_status,
            "model_metadata": {
                "architecture": MODEL_ARCHITECTURE,
                "input_resolution": f"{INPUT_RESOLUTION}x{INPUT_RESOLUTION}",
                "checkpoint_canonical_sha256": EXPECTED_CHECKPOINT_SHA256,
                "checkpoint_epoch": self.checkpoint_epoch,
                "macro_f1": self.checkpoint_macro_f1,
                "accuracy": self.checkpoint_accuracy,
                "balanced_accuracy": self.checkpoint_balanced_accuracy,
                "inference_time_ms": inference_time_ms,
                "device_used": str(self.device),
                "adapter_version": "A3.2_20261122"
            }
        }

        if context_payload is not None:
            response["provenance_context"] = context_payload
        if bbox_validated is not None:
            response["bbox_info"] = bbox_validated

        return response
