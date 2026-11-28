"""
inference/shared/__init__.py
Módulos compartidos para los pipelines de inferencia DentiScan AI.
"""

from .geometry import (
    compute_iou,
    clamp_box,
    normalize_box,
    denormalize_box,
    mask_to_polygons,
    polygons_to_normalized
)
from .exceptions import (
    DentiScanAIException,
    ModelLoadingError,
    ChecksumMismatchError,
    ImageValidationError,
    IncompatibleModalityError,
    SecurityGovernanceError
)

__all__ = [
    "compute_iou",
    "clamp_box",
    "normalize_box",
    "denormalize_box",
    "mask_to_polygons",
    "polygons_to_normalized",
    "DentiScanAIException",
    "ModelLoadingError",
    "ChecksumMismatchError",
    "ImageValidationError",
    "IncompatibleModalityError",
    "SecurityGovernanceError"
]
