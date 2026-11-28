"""Paquete del adaptador autonomo YOLO11-Findings (DentiScan V29_A2_20261125)."""

from .adaptador_yolo11_findings import (
    AllDetectionsDiscardedError,
    BoxMaskAlignmentError,
    EXPECTED_ARCHITECTURE,
    EXPECTED_NUM_CLASSES,
    EXPECTED_WEIGHTS_SHA256,
    EXPECTED_WEIGHTS_SIZE_BYTES,
    FindingsAdapterError,
    InferenceExecutionError,
    IntegrityCheckError,
    InvalidInputError,
    ModelNotLoadedError,
    SCHEMA_VERSION,
    YOLO11FindingsAdapter,
)
from .schema_validator import ContractValidationError, validate_against_schema

__all__ = [
    "YOLO11FindingsAdapter",
    "FindingsAdapterError",
    "IntegrityCheckError",
    "ModelNotLoadedError",
    "InvalidInputError",
    "InferenceExecutionError",
    "BoxMaskAlignmentError",
    "AllDetectionsDiscardedError",
    "ContractValidationError",
    "validate_against_schema",
    "SCHEMA_VERSION",
    "EXPECTED_ARCHITECTURE",
    "EXPECTED_NUM_CLASSES",
    "EXPECTED_WEIGHTS_SHA256",
    "EXPECTED_WEIGHTS_SIZE_BYTES",
]
