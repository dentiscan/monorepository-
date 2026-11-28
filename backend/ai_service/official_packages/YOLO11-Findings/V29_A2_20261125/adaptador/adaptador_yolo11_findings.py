"""
Adaptador autonomo de inferencia para YOLO11-Findings (DentiScan V29_A2_20261125).

Componente oficial: YOLO11-Findings — Modelo oficial de identificacion de hallazgos
odontologicos complementarios de DentiScan.
Arquitectura: YOLO11s-seg (35 clases oficiales, tarea segment).
Checkpoint congelado: Candidato A (piloto Fase 2, epoca 12).

Garantias V29_A2:
1. Diferenciacion estricta de estados v1.1.0 (OK_WITH_DETECTIONS, OK_PARTIAL_DETECTIONS,
   OK_NO_DETECTIONS y ALL_DETECTIONS_DISCARDED fail-closed).
2. Alineacion obligatoria 1:1 cajas/IDs/scores/mascaras antes de zip().
3. Configuracion efectiva conectada a configuracion_inferencia_v29_a2.json y ciclo de vida
   ONE_INSTANCE_PER_DEVICE.
4. Envio explicito del booleano ``half`` al motor, reconstruccion limpia ante cambios FP16<->FP32
   para impedir herencia de FP16 en solicitudes FP32, verificacion directa sobre AutoBackend
   (predictor.model) y liberacion fail-closed de recursos CUDA en unload().
"""

from __future__ import annotations

import gc
import hashlib
import io
import json
import math
import secrets
import time
from dataclasses import dataclass
from pathlib import Path
from typing import Any, Mapping, Optional, Sequence, Union

import numpy as np
import torch
from PIL import ExifTags, Image, UnidentifiedImageError

try:
    from .schema_validator import validate_against_schema
except ImportError:  # pragma: no cover - soporte de importacion directa desde adaptador
    from schema_validator import validate_against_schema  # type: ignore


SCHEMA_VERSION = "1.1.0"
MODEL_ID = "yolo11_findings"
MODEL_OFFICIAL_NAME = (
    "YOLO11-Findings — Modelo oficial de identificacion de hallazgos "
    "odontologicos complementarios de DentiScan."
)
MODEL_VERSION = "V29_A2_20261125"
RESEARCH_MODEL_ID = "YOLO11-Findings-V1"
CANDIDATE_ID = "Candidato A (Piloto Fase 2)"
BEST_EPOCH = 12
EXPECTED_ARCHITECTURE = "YOLO11s-seg"
EXPECTED_TASK = "segment"
EXPECTED_NUM_CLASSES = 35
EXPECTED_WEIGHTS_SIZE_BYTES = 20530084
EXPECTED_WEIGHTS_SHA256 = "68ffd63c0e157ae8dceedb375a674d58f30789ee552b30fbe1ae92b77a522de5"
SELECTION_STATUS = "MODELO_OFICIAL_DENTISCAN"
TRAINING_STATUS = "ENTRENAMIENTO_FINALIZADO"
IMPLEMENTATION_STATUS = "PENDIENTE_INTEGRACION_CONJUNTA"
DEVICE_LIFECYCLE_POLICY = "ONE_INSTANCE_PER_DEVICE"

DEFAULT_GEOMETRIC_TOLERANCE_PX = 2.5
SUPPORTED_DEVICES = {"cpu", "cuda", "cuda:0"}
SUPPORTED_IMAGE_SUFFIXES = {".png", ".jpg", ".jpeg", ".bmp", ".tif", ".tiff", ".webp"}
MAX_IMAGE_DIMENSION_PX = 12000
MIN_IMAGE_DIMENSION_PX = 16

REQUIRED_CONFIG_KEYS = {
    "imgsz",
    "confidence_threshold",
    "iou_nms",
    "max_det",
    "retina_masks",
    "half_precision_cpu",
    "half_precision_cuda_allowed",
    "agnostic_nms",
    "preserve_raw_scores",
    "per_class_thresholds_enabled",
}

OFFICIAL_LIMITATIONS = [
    "No existe actualmente un Test independiente acreditado para YOLO11-Findings.",
    "Las 342 imagenes de Test de Attention U-Net estan excluidas y NO son Test valido para Findings.",
    "La independencia completa por paciente no se encuentra acreditada.",
    "Seis clases del catalogo (IDs 1, 2, 3, 6, 10, 12) carecen de soporte positivo en Validation.",
    "La calibracion V29 es estrictamente exploratoria sobre cajas en Validation y no constituye calibracion probabilistica clinica.",
    "Los scores de confianza son salidas brutas de la red neuronal, no probabilidades clinicas calibradas.",
    "Una respuesta sin detecciones (OK_NO_DETECTIONS) no certifica ausencia de hallazgos ni normalidad clinica.",
    "No existe certificacion clinica ni autorizacion para diagnostico autonomo; revision obligatoria por odontologo.",
]


class FindingsAdapterError(RuntimeError):
    """Excepcion base estructurada y sanitizada del adaptador YOLO11-Findings."""

    def __init__(self, error_code: str, message: str, details: Optional[dict[str, Any]] = None) -> None:
        super().__init__(message)
        self.error_code = error_code
        self.message = message
        self.details = details or {}


class IntegrityCheckError(FindingsAdapterError):
    def __init__(self, message: str, details: Optional[dict[str, Any]] = None) -> None:
        super().__init__("INTEGRITY_CHECK_FAILED", message, details)


class ModelNotLoadedError(FindingsAdapterError):
    def __init__(self, message: str) -> None:
        super().__init__("MODEL_NOT_LOADED", message)


class InvalidInputError(FindingsAdapterError):
    def __init__(self, error_code: str, message: str, details: Optional[dict[str, Any]] = None) -> None:
        super().__init__(error_code, message, details)


class InferenceExecutionError(FindingsAdapterError):
    def __init__(self, message: str, error_code: str = "INFERENCE_ERROR", details: Optional[dict[str, Any]] = None) -> None:
        super().__init__(error_code, message, details)


class BoxMaskAlignmentError(InferenceExecutionError):
    def __init__(self, message: str, details: Optional[dict[str, Any]] = None) -> None:
        super().__init__(message, error_code="BOX_MASK_ALIGNMENT_ERROR", details=details)


class AllDetectionsDiscardedError(InferenceExecutionError):
    def __init__(self, message: str, details: Optional[dict[str, Any]] = None) -> None:
        super().__init__(message, error_code="ALL_DETECTIONS_DISCARDED", details=details)


def compute_sha256(file_path: Union[str, Path]) -> tuple[int, str]:
    """Calcula tamano en bytes y digest SHA-256 sin cargar el archivo completo en memoria."""
    path = Path(file_path)
    if not path.is_file():
        raise IntegrityCheckError(f"Archivo de pesos no encontrado: {path.name}")
    digest = hashlib.sha256()
    size_bytes = 0
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1024 * 1024), b""):
            size_bytes += len(chunk)
            digest.update(chunk)
    return size_bytes, digest.hexdigest().lower()


def polygon_shoelace_area(coords: Sequence[Sequence[float]]) -> float:
    """Calcula el area geometrica 2D de un poligono cerrado mediante formula de Gauss."""
    n = len(coords)
    if n < 3:
        return 0.0
    acc = 0.0
    for i in range(n):
        x1, y1 = float(coords[i][0]), float(coords[i][1])
        x2, y2 = float(coords[(i + 1) % n][0]), float(coords[(i + 1) % n][1])
        acc += x1 * y2 - x2 * y1
    return abs(acc) * 0.5


def sanitize_image_id(image_id: Optional[str]) -> str:
    """Valida o genera un identificador pseudonimo seguro sin rutas ni PII."""
    if image_id is None or not str(image_id).strip():
        return f"findings_{secrets.token_hex(8)}"
    cleaned = str(image_id).strip()
    if len(cleaned) > 128 or any(sep in cleaned for sep in ("/", "\\", ":", "..")):
        raise InvalidInputError("INVALID_INPUT", "image_id contiene caracteres de ruta o longitud invalida.")
    return cleaned


def _extract_exif_orientation(image: Image.Image) -> Optional[int]:
    try:
        exif = image.getexif()
        if not exif:
            return None
        for tag_id, val in exif.items():
            if ExifTags.TAGS.get(tag_id) == "Orientation":
                return int(val)
    except Exception:
        return None
    return None


@dataclass(frozen=True)
class LoadedImageData:
    rgb_array: np.ndarray
    width: int
    height: int
    exif_orientation_tag: Optional[int]


class YOLO11FindingsAdapter:
    """
    Adaptador autonomo de inferencia para YOLO11-Findings (V29_A2_20261125).

    Ciclo de vida: ``ONE_INSTANCE_PER_DEVICE`` (cada instancia queda vinculada a
    ``cpu`` o ``cuda:0``; solicitudes en otro dispositivo se rechazan fail-closed).
    Soporta cambios explicitos FP16 <-> FP32 en CUDA sin herencia de precision.
    """

    def __init__(
        self,
        package_root: Optional[Union[str, Path]] = None,
        checkpoint_path: Optional[Union[str, Path]] = None,
        catalog_path: Optional[Union[str, Path]] = None,
        config_path: Optional[Union[str, Path]] = None,
        output_schema_path: Optional[Union[str, Path]] = None,
        manifest_path: Optional[Union[str, Path]] = None,
        expected_sha256: str = EXPECTED_WEIGHTS_SHA256,
        expected_size_bytes: int = EXPECTED_WEIGHTS_SIZE_BYTES,
        device: str = "cpu",
        auto_load: bool = True,
    ) -> None:
        self.package_root = (
            Path(package_root).resolve()
            if package_root is not None
            else Path(__file__).resolve().parent.parent
        )
        self.checkpoint_path = Path(checkpoint_path) if checkpoint_path else self.package_root / "modelo" / "best.pt"
        self.catalog_path = (
            Path(catalog_path)
            if catalog_path
            else self.package_root / "configuracion" / "catalogo_35_clases.json"
        )
        self.config_path = (
            Path(config_path)
            if config_path
            else self.package_root / "configuracion" / "configuracion_inferencia_v29_a2.json"
        )
        self.output_schema_path = (
            Path(output_schema_path)
            if output_schema_path
            else self.package_root / "contratos" / "contrato_salida_v1_1.schema.json"
        )
        self.manifest_path = (
            Path(manifest_path) if manifest_path else self.package_root / "MANIFIESTO_INSTALACION.json"
        )
        self.expected_sha256 = str(expected_sha256).lower().strip()
        self.expected_size_bytes = int(expected_size_bytes)
        self.device = self._normalize_and_validate_device(device)

        self._model: Any = None
        self._verified_weights_sha256: Optional[str] = None
        self._verified_weights_size: Optional[int] = None
        self._class_catalog: dict[int, dict[str, Any]] = {}
        self._inference_defaults: dict[str, Any] = {}
        self._output_schema: dict[str, Any] = {}
        self._last_schema_validator_backend: str = "not_run"
        self._last_effective_predict_kwargs: dict[str, Any] = {}
        self._last_predict_half: Optional[bool] = None
        self._last_runtime_verification: dict[str, Any] = {}

        self._load_static_artifacts()
        if auto_load:
            self.load_model()

    @staticmethod
    def _normalize_and_validate_device(device: str) -> str:
        dev = str(device).strip()
        if dev not in SUPPORTED_DEVICES:
            raise InvalidInputError(
                "DEVICE_UNAVAILABLE",
                f"Dispositivo no permitido: {dev!r}. Permitidos: {sorted(SUPPORTED_DEVICES)}.",
            )
        if dev == "cuda":
            dev = "cuda:0"
        if dev.startswith("cuda") and not torch.cuda.is_available():
            raise InvalidInputError(
                "DEVICE_UNAVAILABLE",
                "CUDA solicitado pero torch.cuda.is_available() es False en este proceso.",
            )
        return dev

    def _validate_loaded_config_defaults(self, defaults: dict[str, Any]) -> dict[str, Any]:
        missing = sorted(REQUIRED_CONFIG_KEYS - set(defaults.keys()))
        if missing:
            raise FindingsAdapterError(
                "CONFIG_INVALID",
                f"Faltan claves obligatorias en configuracion de inferencia: {missing}.",
            )
        if bool(defaults["per_class_thresholds_enabled"]):
            raise FindingsAdapterError(
                "CONFIG_INVALID",
                "per_class_thresholds_enabled debe mantenerse en False segun politica V29 aprobada.",
            )
        if not bool(defaults["preserve_raw_scores"]):
            raise FindingsAdapterError(
                "CONFIG_INVALID",
                "preserve_raw_scores debe ser True; prohibido reescalar scores.",
            )
        if bool(defaults["half_precision_cpu"]):
            raise FindingsAdapterError(
                "CONFIG_INVALID",
                "half_precision_cpu=True invalido en politica fail-closed para CPU.",
            )
        imgsz = int(defaults["imgsz"])
        conf = float(defaults["confidence_threshold"])
        iou = float(defaults["iou_nms"])
        max_det = int(defaults["max_det"])
        if imgsz < 64 or imgsz > 2048 or imgsz % 32 != 0:
            raise FindingsAdapterError("CONFIG_INVALID", f"imgsz invalido en configuracion: {imgsz}.")
        if not math.isfinite(conf) or conf <= 0.0 or conf > 1.0:
            raise FindingsAdapterError("CONFIG_INVALID", f"confidence_threshold invalido en configuracion: {conf}.")
        if not math.isfinite(iou) or iou <= 0.0 or iou > 1.0:
            raise FindingsAdapterError("CONFIG_INVALID", f"iou_nms invalido en configuracion: {iou}.")
        if max_det < 1 or max_det > 1000:
            raise FindingsAdapterError("CONFIG_INVALID", f"max_det invalido en configuracion: {max_det}.")

        return {
            "imgsz": imgsz,
            "confidence_threshold": conf,
            "iou_nms": iou,
            "max_det": max_det,
            "retina_masks": bool(defaults["retina_masks"]),
            "half_precision_cpu": bool(defaults["half_precision_cpu"]),
            "half_precision_cuda_allowed": bool(defaults["half_precision_cuda_allowed"]),
            "agnostic_nms": bool(defaults["agnostic_nms"]),
            "preserve_raw_scores": True,
            "per_class_thresholds_enabled": False,
        }

    def _load_static_artifacts(self) -> None:
        if not self.catalog_path.is_file():
            raise FindingsAdapterError("CONFIG_MISSING", "No se encontro configuracion/catalogo_35_clases.json.")
        catalog_doc = json.loads(self.catalog_path.read_text(encoding="utf-8"))
        classes = catalog_doc.get("classes", [])
        if len(classes) != EXPECTED_NUM_CLASSES:
            raise IntegrityCheckError(f"Catalogo invalido: se esperaban {EXPECTED_NUM_CLASSES} clases.")
        self._class_catalog = {int(item["class_id"]): item for item in classes}

        if not self.config_path.is_file():
            raise FindingsAdapterError("CONFIG_MISSING", "No se encontro configuracion_inferencia_v29_a2.json.")
        config_doc = json.loads(self.config_path.read_text(encoding="utf-8"))
        raw_defaults = config_doc.get("inference_defaults")
        if not isinstance(raw_defaults, dict):
            raise FindingsAdapterError("CONFIG_INVALID", "Falta objeto inference_defaults en archivo de configuracion.")
        self._inference_defaults = self._validate_loaded_config_defaults(raw_defaults)

        if not self.output_schema_path.is_file():
            raise FindingsAdapterError("CONFIG_MISSING", "No se encontro contratos/contrato_salida_v1_1.schema.json.")
        self._output_schema = json.loads(self.output_schema_path.read_text(encoding="utf-8"))

    def _read_technical_status(self) -> str:
        if self.manifest_path.is_file():
            try:
                manifest = json.loads(self.manifest_path.read_text(encoding="utf-8"))
                status = str(manifest.get("standardized_statuses", {}).get("technical_status", "")).strip()
                if status in {"PENDIENTE_DE_COMPLETAR", "LISTO_PARA_INTEGRACION_DENTISCAN"}:
                    return status
            except Exception:
                pass
        return "PENDIENTE_DE_COMPLETAR"

    def get_effective_config(self) -> dict[str, Any]:
        """Retorna la configuracion efectiva cargada desde el JSON oficial."""
        return dict(self._inference_defaults)

    def get_last_runtime_verification(self) -> dict[str, Any]:
        """Retorna la ultima telemetria verificada del AutoBackend (predictor.model)."""
        return dict(self._last_runtime_verification)

    def verify_integrity(self) -> dict[str, Any]:
        """Verifica tamano fisico y hash SHA-256 del checkpoint en modo fail-closed."""
        size_bytes, actual_sha = compute_sha256(self.checkpoint_path)
        if size_bytes != self.expected_size_bytes:
            raise IntegrityCheckError(
                f"Tamano de pesos inesperado: actual={size_bytes} != esperado={self.expected_size_bytes}."
            )
        if actual_sha != self.expected_sha256:
            raise IntegrityCheckError(
                f"SHA-256 de pesos no coincide: actual={actual_sha} != esperado={self.expected_sha256}."
            )
        self._verified_weights_size = size_bytes
        self._verified_weights_sha256 = actual_sha
        return {
            "status": "OK",
            "size_bytes": size_bytes,
            "sha256": actual_sha,
        }

    def load_model(self) -> None:
        """Verifica SHA-256 primero y luego inicializa el modelo Ultralytics YOLO11s-seg una sola vez."""
        if self._model is not None:
            return
        self.verify_integrity()
        try:
            from ultralytics import YOLO
        except ImportError as exc:  # pragma: no cover
            raise FindingsAdapterError("DEPENDENCY_MISSING", f"No se pudo importar ultralytics: {exc}") from exc

        try:
            model = YOLO(str(self.checkpoint_path), task=EXPECTED_TASK)
        except Exception as exc:
            raise FindingsAdapterError("MODEL_LOAD_FAILED", f"Fallo al deserializar checkpoint: {exc}") from exc

        if getattr(model, "task", None) != EXPECTED_TASK:
            raise IntegrityCheckError(f"Tarea del modelo incompatible: {getattr(model, 'task', None)!r}")

        raw_names = getattr(model, "names", None)
        if not isinstance(raw_names, Mapping) or len(raw_names) != EXPECTED_NUM_CLASSES:
            raise IntegrityCheckError(
                f"Numero de clases del checkpoint incompatible: {len(raw_names) if raw_names else 0}."
            )

        for cid in range(EXPECTED_NUM_CLASSES):
            ckpt_name = raw_names.get(cid)
            expected_name = self._class_catalog[cid]["class_name"]
            if ckpt_name != expected_name:
                raise IntegrityCheckError(
                    f"Desajuste de clase ID {cid}: checkpoint={ckpt_name!r} vs catalogo={expected_name!r}."
                )

        if hasattr(model, "model") and model.model is not None:
            model.model.float()
            model.model.to(torch.device(self.device))
            model.model.eval()
            for param in model.model.parameters():
                param.requires_grad_(False)

        self._model = model
        self._last_predict_half = None

    def unload(self) -> dict[str, Any]:
        """Libera el modelo, predictor interno y caches CUDA de forma segura (fail-closed)."""
        had_model = self._model is not None
        if self._model is not None:
            pred = getattr(self._model, "predictor", None)
            if pred is not None:
                for attr in ("results", "batch", "im"):
                    if hasattr(pred, attr):
                        try:
                            setattr(pred, attr, None)
                        except Exception:
                            pass
                pred_model = getattr(pred, "model", None)
                if pred_model is not None and hasattr(pred_model, "cpu"):
                    try:
                        pred_model.cpu()
                    except Exception:
                        pass
                try:
                    self._model.predictor = None
                except Exception:
                    pass
            base_model = getattr(self._model, "model", None)
            if base_model is not None and hasattr(base_model, "cpu"):
                try:
                    base_model.cpu()
                except Exception:
                    pass
            self._model = None

        self._last_predict_half = None
        gc.collect()
        cuda_allocated_after = 0
        if self.device.startswith("cuda") and torch.cuda.is_available():
            torch.cuda.synchronize()
            if hasattr(torch._C, "_cuda_clearCublasWorkspaces"):
                torch._C._cuda_clearCublasWorkspaces()
            torch.cuda.empty_cache()
            torch.cuda.ipc_collect()
            cuda_allocated_after = int(torch.cuda.memory_allocated(0))
        return {
            "unloaded": True,
            "had_model": had_model,
            "device": self.device,
            "cuda_memory_allocated_bytes": cuda_allocated_after,
        }

    def is_loaded(self) -> bool:
        return self._model is not None

    def get_model_info(self) -> dict[str, Any]:
        """Retorna metadatos completos de procedencia, configuracion y estado sin exponer rutas sensibles."""
        import ultralytics

        return {
            "schema_version": SCHEMA_VERSION,
            "model_id": MODEL_ID,
            "model_official_name": MODEL_OFFICIAL_NAME,
            "model_version": MODEL_VERSION,
            "research_model_id": RESEARCH_MODEL_ID,
            "architecture": EXPECTED_ARCHITECTURE,
            "task": EXPECTED_TASK,
            "num_classes": EXPECTED_NUM_CLASSES,
            "selection_status": SELECTION_STATUS,
            "training_status": TRAINING_STATUS,
            "technical_status": self._read_technical_status(),
            "implementation_status": IMPLEMENTATION_STATUS,
            "weights_sha256": self._verified_weights_sha256 or self.expected_sha256,
            "weights_size_bytes": self._verified_weights_size or self.expected_size_bytes,
            "model_loaded": self.is_loaded(),
            "device_configured": self.device,
            "device_lifecycle_policy": DEVICE_LIFECYCLE_POLICY,
            "inference_defaults": dict(self._inference_defaults),
            "runtime_versions": {
                "torch": torch.__version__,
                "ultralytics": ultralytics.__version__,
                "numpy": np.__version__,
            },
            "clinical_certification": False,
            "independent_test_available": False,
            "review_required": True,
        }

    def _decode_image_source(self, image_source: Union[str, Path, bytes, bytearray, Image.Image, np.ndarray]) -> LoadedImageData:
        exif_tag: Optional[int] = None
        if isinstance(image_source, (str, Path)):
            path = Path(image_source)
            if not path.exists() or not path.is_file():
                raise InvalidInputError("IMAGE_NOT_FOUND", "La imagen solicitada no existe o no es un archivo accesible.")
            suffix = path.suffix.lower()
            if suffix not in SUPPORTED_IMAGE_SUFFIXES:
                raise InvalidInputError(
                    "UNSUPPORTED_IMAGE_FORMAT",
                    f"Extension no soportada: {suffix!r}. Permitidas: {sorted(SUPPORTED_IMAGE_SUFFIXES)}.",
                )
            try:
                with Image.open(path) as pil_img:
                    exif_tag = _extract_exif_orientation(pil_img)
                    rgb_img = pil_img.convert("RGB")
                    arr = np.ascontiguousarray(np.asarray(rgb_img, dtype=np.uint8))
            except UnidentifiedImageError as exc:
                raise InvalidInputError("INVALID_INPUT", "Archivo de imagen corrupto o no decodificable.") from exc
            except OSError as exc:
                raise InvalidInputError("INVALID_INPUT", f"Error leyendo imagen: {exc}") from exc
        elif isinstance(image_source, (bytes, bytearray)):
            if len(image_source) == 0:
                raise InvalidInputError("INVALID_INPUT", "Buffer de imagen vacio.")
            try:
                with Image.open(io.BytesIO(bytes(image_source))) as pil_img:
                    exif_tag = _extract_exif_orientation(pil_img)
                    rgb_img = pil_img.convert("RGB")
                    arr = np.ascontiguousarray(np.asarray(rgb_img, dtype=np.uint8))
            except Exception as exc:
                raise InvalidInputError("INVALID_INPUT", f"Bytes de imagen invalidos: {exc}") from exc
        elif isinstance(image_source, Image.Image):
            exif_tag = _extract_exif_orientation(image_source)
            rgb_img = image_source.convert("RGB")
            arr = np.ascontiguousarray(np.asarray(rgb_img, dtype=np.uint8))
        elif isinstance(image_source, np.ndarray):
            arr_raw = image_source
            if arr_raw.ndim == 2:
                arr_raw = np.stack([arr_raw, arr_raw, arr_raw], axis=-1)
            elif arr_raw.ndim != 3 or arr_raw.shape[2] not in (3, 4):
                raise InvalidInputError(
                    "INVALID_INPUT",
                    f"Arreglo ndarray debe tener forma (H, W) o (H, W, 3|4); recibido {arr_raw.shape}.",
                )
            if arr_raw.shape[2] == 4:
                arr_raw = arr_raw[:, :, :3]
            if arr_raw.dtype == np.uint8:
                arr = np.ascontiguousarray(arr_raw)
            elif np.issubdtype(arr_raw.dtype, np.floating):
                if not np.all(np.isfinite(arr_raw)):
                    raise InvalidInputError("INVALID_INPUT", "Arreglo de imagen contiene NaN o valores infinitos.")
                max_val = float(np.max(arr_raw)) if arr_raw.size else 0.0
                scale = 255.0 if max_val <= 1.0 else 1.0
                arr = np.ascontiguousarray(np.clip(np.rint(arr_raw * scale), 0, 255).astype(np.uint8))
            else:
                raise InvalidInputError("INVALID_INPUT", f"Dtype de imagen no soportado: {arr_raw.dtype}.")
        else:
            raise InvalidInputError(
                "INVALID_INPUT",
                f"Tipo de entrada no soportado: {type(image_source).__name__}.",
            )

        if arr.ndim != 3 or arr.shape[2] != 3:
            raise InvalidInputError("INVALID_INPUT", "Raster decodificado invalido.")
        height, width = int(arr.shape[0]), int(arr.shape[1])
        if (
            width < MIN_IMAGE_DIMENSION_PX
            or height < MIN_IMAGE_DIMENSION_PX
            or width > MAX_IMAGE_DIMENSION_PX
            or height > MAX_IMAGE_DIMENSION_PX
        ):
            raise InvalidInputError(
                "INVALID_INPUT",
                f"Dimensiones fuera de rango permitido [{MIN_IMAGE_DIMENSION_PX}, {MAX_IMAGE_DIMENSION_PX}]: {width}x{height}.",
            )
        return LoadedImageData(
            rgb_array=arr,
            width=width,
            height=height,
            exif_orientation_tag=exif_tag,
        )

    def _resolve_effective_parameters(
        self,
        confidence_threshold: Optional[float],
        iou_nms: Optional[float],
        imgsz: Optional[int],
        max_det: Optional[int],
        retina_masks: Optional[bool],
        agnostic_nms: Optional[bool],
        half: Optional[bool],
        device: Optional[str],
    ) -> dict[str, Any]:
        cfg = self._inference_defaults
        target_device = self.device if device is None else self._normalize_and_validate_device(device)
        if target_device != self.device:
            raise InvalidInputError(
                "DEVICE_MISMATCH",
                f"Esta instancia esta vinculada a {self.device!r}; se solicito {target_device!r}. "
                f"Poliza {DEVICE_LIFECYCLE_POLICY}: cree una instancia independiente por dispositivo.",
            )

        precedence: dict[str, str] = {}

        def pick(param_name: str, explicit_val: Any, cfg_key: str) -> Any:
            if explicit_val is None:
                precedence[param_name] = "config_file"
                return cfg[cfg_key]
            precedence[param_name] = "explicit_override"
            return explicit_val

        conf = float(pick("confidence_threshold", confidence_threshold, "confidence_threshold"))
        iou = float(pick("iou_nms", iou_nms, "iou_nms"))
        imgsz_val = int(pick("imgsz", imgsz, "imgsz"))
        max_det_val = int(pick("max_det", max_det, "max_det"))
        retina_val = bool(pick("retina_masks", retina_masks, "retina_masks"))
        agnostic_val = bool(pick("agnostic_nms", agnostic_nms, "agnostic_nms"))

        if half is None:
            precedence["half_precision"] = "config_file"
            requested_half = (
                bool(cfg["half_precision_cuda_allowed"])
                if target_device.startswith("cuda")
                else bool(cfg["half_precision_cpu"])
            )
        else:
            precedence["half_precision"] = "explicit_override"
            requested_half = bool(half)

        if target_device == "cpu" and requested_half:
            raise InvalidInputError(
                "PRECISION_NOT_SUPPORTED",
                "FP16 (half=True) no esta soportado para ejecucion fail-closed en CPU.",
            )

        if not math.isfinite(conf) or conf <= 0.0 or conf > 1.0:
            raise InvalidInputError("INVALID_INPUT", f"confidence_threshold invalido: {conf!r} (rango (0, 1]).")
        if not math.isfinite(iou) or iou <= 0.0 or iou > 1.0:
            raise InvalidInputError("INVALID_INPUT", f"iou_nms invalido: {iou!r} (rango (0, 1]).")
        if imgsz_val < 64 or imgsz_val > 2048 or imgsz_val % 32 != 0:
            raise InvalidInputError("INVALID_INPUT", f"imgsz invalido: {imgsz_val} (multiplo de 32 entre 64 y 2048).")
        if max_det_val < 1 or max_det_val > 1000:
            raise InvalidInputError("INVALID_INPUT", f"max_det invalido: {max_det_val} (rango 1..1000).")

        return {
            "conf": conf,
            "iou": iou,
            "imgsz": imgsz_val,
            "max_det": max_det_val,
            "retina_masks": retina_val,
            "agnostic_nms": agnostic_val,
            "half_applied": bool(requested_half and target_device.startswith("cuda")),
            "precision_mode": "fp16" if (requested_half and target_device.startswith("cuda")) else "fp32",
            "device": target_device,
            "precedence": precedence,
        }

    def _build_detection(
        self,
        class_id: int,
        confidence: float,
        xyxy: Sequence[float],
        poly_xy: Optional[np.ndarray],
        width: int,
        height: int,
        tolerance_px: float,
    ) -> tuple[Optional[dict[str, Any]], Optional[str]]:
        if class_id not in self._class_catalog:
            return None, "UNKNOWN_CLASS_ID"
        if not math.isfinite(confidence):
            return None, "NON_FINITE_SCORE"
        conf_clamped = round(max(0.0, min(1.0, float(confidence))), 6)

        vals = [float(v) for v in xyxy]
        if len(vals) != 4 or not all(math.isfinite(v) for v in vals):
            return None, "NON_FINITE_BBOX"
        x1 = max(0.0, min(float(width), vals[0]))
        y1 = max(0.0, min(float(height), vals[1]))
        x2 = max(0.0, min(float(width), vals[2]))
        y2 = max(0.0, min(float(height), vals[3]))
        if x2 <= x1 or y2 <= y1:
            return None, "INVALID_BBOX"

        if poly_xy is None or not isinstance(poly_xy, np.ndarray) or poly_xy.ndim != 2 or poly_xy.shape[1] != 2:
            return None, "INVALID_MASK_GEOMETRY"
        if poly_xy.shape[0] < 3:
            return None, "DEGENERATE_POLYGON"
        if not np.all(np.isfinite(poly_xy)):
            return None, "NON_FINITE_POLYGON"

        if (
            float(np.max(poly_xy[:, 0])) < -tolerance_px
            or float(np.max(poly_xy[:, 1])) < -tolerance_px
            or float(np.min(poly_xy[:, 0])) > float(width) + tolerance_px
            or float(np.min(poly_xy[:, 1])) > float(height) + tolerance_px
        ):
            return None, "OOB_POLYGON"

        clean_poly: list[list[float]] = []
        for pt in poly_xy:
            px = round(max(0.0, min(float(width), float(pt[0]))), 2)
            py = round(max(0.0, min(float(height), float(pt[1]))), 2)
            clean_poly.append([px, py])

        distinct_vertices = {(p[0], p[1]) for p in clean_poly}
        if len(distinct_vertices) < 3:
            return None, "DEGENERATE_POLYGON"

        poly_area = polygon_shoelace_area(clean_poly)
        if not math.isfinite(poly_area) or poly_area <= 0.0:
            return None, "ZERO_POLYGON_AREA"

        xs = [p[0] for p in clean_poly]
        ys = [p[1] for p in clean_poly]
        if (
            min(xs) < x1 - tolerance_px
            or min(ys) < y1 - tolerance_px
            or max(xs) > x2 + tolerance_px
            or max(ys) > y2 + tolerance_px
        ):
            return None, "BBOX_POLYGON_MISMATCH"

        cat_entry = self._class_catalog[class_id]
        return (
            {
                "detection_id": 0,
                "class_id": class_id,
                "class_name": cat_entry["class_name"],
                "semantic_group": cat_entry["semantic_group"],
                "confidence": conf_clamped,
                "bbox_xyxy": [round(x1, 2), round(y1, 2), round(x2, 2), round(y2, 2)],
                "mask_polygon": clean_poly,
                "polygon_area_px2": round(poly_area, 2),
                "validation_support": {
                    "has_val_gt_support": bool(cat_entry["has_val_gt_support"]),
                    "val_gt_boxes": int(cat_entry["val_gt_boxes"]),
                    "val_gt_masks_real": int(cat_entry["val_gt_masks_real"]),
                    "val_support_tier": str(cat_entry["val_support_tier"]),
                    "clinical_probability_calibrated": False,
                },
                "fdi_association_mode": str(cat_entry["fdi_association_mode"]),
            },
            None,
        )

    def _extract_aligned_raw_outputs(self, res: Any) -> tuple[list[Any], list[Any], list[Any], list[Any]]:
        """Verifica alineacion 1:1 de cajas, IDs, scores y mascaras antes de utilizar zip()."""
        has_boxes = res.boxes is not None and len(res.boxes) > 0
        has_masks = res.masks is not None and hasattr(res.masks, "xy") and len(res.masks.xy) > 0

        if not has_boxes:
            if has_masks:
                raise BoxMaskAlignmentError(
                    "Desalineacion cajas/mascaras: existen mascaras sin cajas asociadas."
                )
            return [], [], [], []

        cls_list = res.boxes.cls.detach().cpu().tolist()
        conf_list = res.boxes.conf.detach().cpu().tolist()
        xyxy_list = res.boxes.xyxy.detach().cpu().tolist()
        n_boxes = len(xyxy_list)
        if len(cls_list) != n_boxes or len(conf_list) != n_boxes:
            raise BoxMaskAlignmentError(
                f"Desalineacion interna en cajas: cls={len(cls_list)}, conf={len(conf_list)}, xyxy={n_boxes}."
            )

        if res.masks is None or not hasattr(res.masks, "xy"):
            raise BoxMaskAlignmentError(
                f"Desalineacion cajas/mascaras: se detectaron {n_boxes} cajas pero res.masks es None."
            )
        polys = list(res.masks.xy)
        if len(polys) != n_boxes:
            raise BoxMaskAlignmentError(
                f"Desalineacion de cardinalidad: {n_boxes} cajas != {len(polys)} mascaras.",
                details={"boxes_count": n_boxes, "masks_count": len(polys)},
            )
        return cls_list, conf_list, xyxy_list, polys

    def _verify_runtime_device_and_precision(self, params: dict[str, Any]) -> None:
        """Verifica sobre el AutoBackend real (predictor.model.backend) que dispositivo y FP16/FP32 coincidan."""
        predictor = getattr(self._model, "predictor", None)
        pred_autobackend = getattr(predictor, "model", None) if predictor is not None else None
        backend_impl = getattr(pred_autobackend, "backend", None) if pred_autobackend is not None else None

        inspect_mod = None
        first_param = None
        source_label = "model.model"
        for src_name, candidate in (
            ("predictor.model", getattr(backend_impl, "model", None) if backend_impl is not None else None),
            ("predictor.model", getattr(pred_autobackend, "model", None) if pred_autobackend is not None else None),
            ("predictor.model", pred_autobackend),
            ("model.model", getattr(self._model, "model", None)),
        ):
            if candidate is not None and hasattr(candidate, "parameters"):
                p = next(candidate.parameters(), None)
                if p is not None:
                    inspect_mod = candidate
                    first_param = p
                    source_label = src_name
                    break

        if inspect_mod is None or first_param is None:
            raise InferenceExecutionError(
                "No se pudieron inspeccionar los pesos efectivos del motor tras la inferencia."
            )

        actual_dev = str(first_param.device)
        expected_dev = params["device"]
        if expected_dev == "cpu" and actual_dev != "cpu":
            raise InferenceExecutionError(
                f"Discrepancia de dispositivo: esperado 'cpu', motor ejecuto en {actual_dev!r}."
            )
        if expected_dev.startswith("cuda") and not actual_dev.startswith("cuda"):
            raise InferenceExecutionError(
                f"Discrepancia de dispositivo: esperado {expected_dev!r}, motor ejecuto en {actual_dev!r}."
            )

        expected_fp16 = bool(params["half_applied"])
        actual_fp16_attr = (
            getattr(backend_impl, "fp16", None)
            if backend_impl is not None
            else getattr(pred_autobackend, "fp16", None)
        )
        actual_dtype = first_param.dtype
        actual_is_fp16 = actual_dtype == torch.float16

        if expected_dev == "cpu" and (actual_is_fp16 or actual_fp16_attr is True):
            raise InferenceExecutionError(
                f"Discrepancia de precision en CPU: fp16={actual_fp16_attr}, dtype={actual_dtype}."
            )
        if expected_dev.startswith("cuda"):
            if actual_fp16_attr is not None and bool(actual_fp16_attr) != expected_fp16:
                raise InferenceExecutionError(
                    f"Discrepancia AutoBackend fp16: esperado={expected_fp16}, real={actual_fp16_attr}."
                )
            if actual_is_fp16 != expected_fp16:
                raise InferenceExecutionError(
                    f"Discrepancia dtype en CUDA: half_applied={expected_fp16} vs real={actual_dtype}."
                )

        pred_args = getattr(predictor, "args", None)
        pred_quantize = getattr(pred_args, "quantize", None) if pred_args is not None else None
        self._last_runtime_verification = {
            "source": source_label,
            "device_executed": actual_dev,
            "predictor_fp16_flag": bool(actual_fp16_attr) if actual_fp16_attr is not None else False,
            "predictor_param_dtype": str(actual_dtype),
            "predictor_args_quantize": pred_quantize,
            "explicit_half_sent": bool(params["half_applied"]),
        }

    def _postprocess_results(
        self,
        res: Any,
        *,
        safe_image_id: str,
        img_data: LoadedImageData,
        params: dict[str, Any],
        elapsed_ms: float,
        geometric_tolerance_px: float,
    ) -> dict[str, Any]:
        if hasattr(res, "orig_shape") and tuple(res.orig_shape[:2]) != (img_data.height, img_data.width):
            raise InferenceExecutionError(
                f"Inconsistencia geometrica orig_shape={res.orig_shape} != raster=({img_data.height}, {img_data.width})."
            )

        cls_list, conf_list, xyxy_list, polys = self._extract_aligned_raw_outputs(res)
        raw_detections_count = len(xyxy_list)
        detections: list[dict[str, Any]] = []
        discarded_count = 0
        discard_reasons: dict[str, int] = {}

        for cid_raw, conf_raw, box_raw, poly_raw in zip(cls_list, conf_list, xyxy_list, polys):
            det, reason = self._build_detection(
                class_id=int(cid_raw),
                confidence=float(conf_raw),
                xyxy=box_raw,
                poly_xy=poly_raw,
                width=img_data.width,
                height=img_data.height,
                tolerance_px=float(geometric_tolerance_px),
            )
            if det is None:
                discarded_count += 1
                reason_key = reason or "UNKNOWN_GEOMETRY_REJECTION"
                discard_reasons[reason_key] = discard_reasons.get(reason_key, 0) + 1
            else:
                detections.append(det)

        if raw_detections_count > 0 and len(detections) == 0:
            raise AllDetectionsDiscardedError(
                f"Fallo fail-closed: las {raw_detections_count} detecciones originales fueron descartadas por geometria o datos invalidos.",
                details={
                    "raw_detections_count": raw_detections_count,
                    "discarded_invalid_geometry_count": discarded_count,
                    "discard_reasons": discard_reasons,
                },
            )

        detections.sort(key=lambda d: (-d["confidence"], d["class_id"], d["bbox_xyxy"][0], d["bbox_xyxy"][1]))
        for idx, det in enumerate(detections, start=1):
            det["detection_id"] = idx

        if raw_detections_count == 0:
            inference_status = "OK_NO_DETECTIONS"
            processing_status = "VALID_EMPTY_NO_DETECTIONS"
        elif discarded_count > 0:
            inference_status = "OK_PARTIAL_DETECTIONS"
            processing_status = "PARTIAL_DETECTIONS_GEOMETRY_FILTERED"
        else:
            inference_status = "OK_WITH_DETECTIONS"
            processing_status = "COMPLETE_VALID_DETECTIONS"

        import ultralytics

        payload: dict[str, Any] = {
            "schema_version": SCHEMA_VERSION,
            "model_id": MODEL_ID,
            "model_version": MODEL_VERSION,
            "selection_status": SELECTION_STATUS,
            "technical_status": self._read_technical_status(),
            "implementation_status": IMPLEMENTATION_STATUS,
            "weights_sha256": self._verified_weights_sha256 or self.expected_sha256,
            "inference_status": inference_status,
            "image_id": safe_image_id,
            "image_width": img_data.width,
            "image_height": img_data.height,
            "coordinate_system": "original_image_pixels",
            "inference_parameters": {
                "imgsz": params["imgsz"],
                "confidence_threshold": params["conf"],
                "iou_nms": params["iou"],
                "max_det": params["max_det"],
                "retina_masks": params["retina_masks"],
                "agnostic_nms": params["agnostic_nms"],
                "half_precision_applied": params["half_applied"],
                "precision_mode": params["precision_mode"],
                "device_requested": params["device"],
                "device_executed": params["device"],
                "per_class_thresholds_enabled": False,
                "raw_scores_preserved": True,
                "config_precedence_applied": params["precedence"],
                "inference_time_ms": round(elapsed_ms, 2),
            },
            "detections": detections,
            "threshold_policy": {
                "mode": "uniform_threshold",
                "confidence_threshold_applied": params["conf"],
                "iou_nms_applied": params["iou"],
                "per_class_thresholds_enabled": False,
                "calibration_scope": "EXPLORATORY_VALIDATION_ONLY",
                "clinical_probability_calibrated": False,
                "differs_from_scientific_eval_conf_0_001": True,
            },
            "provenance": {
                "research_model_id": RESEARCH_MODEL_ID,
                "candidate_id": CANDIDATE_ID,
                "best_epoch": BEST_EPOCH,
                "architecture": EXPECTED_ARCHITECTURE,
                "ultralytics_version": ultralytics.__version__,
                "torch_version": torch.__version__,
                "adapter_version": MODEL_VERSION,
                "device_lifecycle_policy": DEVICE_LIFECYCLE_POLICY,
                "processing_status": processing_status,
                "raw_detections_count": int(raw_detections_count),
                "total_detections_emitted": len(detections),
                "discarded_invalid_geometry_count": int(discarded_count),
                "discard_reasons": discard_reasons,
                "exif_orientation_tag": img_data.exif_orientation_tag,
            },
            "review_required": True,
            "clinical_certification": False,
            "independent_test_available": False,
            "limitations": list(OFFICIAL_LIMITATIONS),
        }

        self._last_schema_validator_backend = validate_against_schema(payload, self._output_schema)
        return payload

    def predict(
        self,
        image_source: Union[str, Path, bytes, bytearray, Image.Image, np.ndarray],
        *,
        image_id: Optional[str] = None,
        confidence_threshold: Optional[float] = None,
        iou_nms: Optional[float] = None,
        imgsz: Optional[int] = None,
        max_det: Optional[int] = None,
        retina_masks: Optional[bool] = None,
        agnostic_nms: Optional[bool] = None,
        half: Optional[bool] = None,
        device: Optional[str] = None,
        geometric_tolerance_px: float = DEFAULT_GEOMETRIC_TOLERANCE_PX,
    ) -> dict[str, Any]:
        """Ejecuta inferencia autonoma sin entrenamiento y retorna contrato JSON v1.1.0 validado."""
        if self._model is None:
            raise ModelNotLoadedError("El modelo no esta cargado; llame primero a load_model().")

        safe_image_id = sanitize_image_id(image_id)
        params = self._resolve_effective_parameters(
            confidence_threshold=confidence_threshold,
            iou_nms=iou_nms,
            imgsz=imgsz,
            max_det=max_det,
            retina_masks=retina_masks,
            agnostic_nms=agnostic_nms,
            half=half,
            device=device,
        )
        img_data = self._decode_image_source(image_source)

        # Garantizar que una solicitud FP32 nunca herede FP16 ni predictor previo
        if self._last_predict_half is not None and self._last_predict_half != params["half_applied"]:
            self._model.predictor = None
        if hasattr(self._model, "model") and self._model.model is not None:
            self._model.model.float()

        predict_kwargs: dict[str, Any] = {
            "imgsz": params["imgsz"],
            "conf": params["conf"],
            "iou": params["iou"],
            "max_det": params["max_det"],
            "retina_masks": params["retina_masks"],
            "agnostic_nms": params["agnostic_nms"],
            "half": bool(params["half_applied"]),
            "device": params["device"],
            "verbose": False,
        }
        self._last_effective_predict_kwargs = dict(predict_kwargs)

        t0 = time.perf_counter()
        try:
            with torch.inference_mode():
                pil_input = Image.fromarray(img_data.rgb_array, mode="RGB")
                results = self._model.predict(source=pil_input, **predict_kwargs)
        except Exception as exc:
            raise InferenceExecutionError(f"Fallo durante ejecucion de inferencia: {exc}") from exc
        elapsed_ms = (time.perf_counter() - t0) * 1000.0

        self._last_predict_half = bool(params["half_applied"])
        self._verify_runtime_device_and_precision(params)
        if not results:
            raise InferenceExecutionError("El motor Ultralytics no devolvio resultado.")

        return self._postprocess_results(
            results[0],
            safe_image_id=safe_image_id,
            img_data=img_data,
            params=params,
            elapsed_ms=elapsed_ms,
            geometric_tolerance_px=float(geometric_tolerance_px),
        )

    def predict_image(self, image_path: Union[str, Path], **kwargs: Any) -> dict[str, Any]:
        return self.predict(Path(image_path), **kwargs)

    def predict_array(self, image_array: np.ndarray, **kwargs: Any) -> dict[str, Any]:
        return self.predict(image_array, **kwargs)

    def predict_bytes(self, image_bytes: Union[bytes, bytearray], **kwargs: Any) -> dict[str, Any]:
        return self.predict(image_bytes, **kwargs)
