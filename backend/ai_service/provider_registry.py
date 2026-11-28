"""
backend/ai_service/provider_registry.py
Registro centralizado de versiones, checksums SHA-256 e interruptores de rollback
(feature flags) entre los 5 modelos oficiales v2 y los modelos legacy provisionales.
"""

from __future__ import annotations

import hashlib
import os
from dataclasses import dataclass
from pathlib import Path
from typing import Any, Dict, Optional


AI_SERVICE_DIR = Path(__file__).resolve().parent
PROJECT_ROOT = AI_SERVICE_DIR.parent.parent
OFFICIAL_PACKAGES_DIR = AI_SERVICE_DIR / "official_packages"
LEGACY_PANORAMIC_MODELS_DIR = (
    PROJECT_ROOT / "IA" / "DENTISCAN_AI_HANDOFF_LAPTOP_TO_PC_v1" / "models" / "panoramic"
)


@dataclass(frozen=True)
class ModelArtifactSpec:
    component_key: str
    display_name: str
    version_tag: str
    provider_origin: str  # official | legacy_provisional
    checkpoint_path: Path
    expected_size_bytes: Optional[int]
    expected_sha256: Optional[str]
    package_root: Path


def compute_file_sha256(file_path: Path) -> str:
    """Calcula SHA-256 en streaming por bloques de 1 MiB."""
    hasher = hashlib.sha256()
    with open(file_path, "rb") as f:
        for chunk in iter(lambda: f.read(1048576), b""):
            hasher.update(chunk)
    return hasher.hexdigest()


def verify_checkpoint_integrity(spec: ModelArtifactSpec) -> Dict[str, Any]:
    """Verifica existencia, tamaño exacto y SHA-256 de un checkpoint sin mutar disco."""
    path = spec.checkpoint_path
    if not path.is_file():
        return {
            "component": spec.component_key,
            "provider_origin": spec.provider_origin,
            "version_tag": spec.version_tag,
            "ok": False,
            "status": "BLOCKED_INTEGRITY",
            "reason": f"Archivo de checkpoint ausente: {path.name}",
            "path": str(path),
            "size_bytes": None,
            "sha256": None,
        }

    actual_size = path.stat().st_size
    actual_sha = compute_file_sha256(path)
    size_ok = spec.expected_size_bytes is None or actual_size == spec.expected_size_bytes
    sha_ok = spec.expected_sha256 is None or actual_sha.lower() == spec.expected_sha256.lower()

    if not size_ok or not sha_ok:
        return {
            "component": spec.component_key,
            "provider_origin": spec.provider_origin,
            "version_tag": spec.version_tag,
            "ok": False,
            "status": "BLOCKED_INTEGRITY",
            "reason": (
                f"Discrepancia criptográfica o de tamaño: esperado "
                f"({spec.expected_size_bytes}B / {spec.expected_sha256}), "
                f"real ({actual_size}B / {actual_sha})."
            ),
            "path": str(path),
            "size_bytes": actual_size,
            "sha256": actual_sha,
        }

    return {
        "component": spec.component_key,
        "provider_origin": spec.provider_origin,
        "version_tag": spec.version_tag,
        "ok": True,
        "status": "VERIFIED",
        "reason": None,
        "path": str(path),
        "size_bytes": actual_size,
        "sha256": actual_sha,
    }


OFFICIAL_SPECS: Dict[str, ModelArtifactSpec] = {
    "tooth": ModelArtifactSpec(
        component_key="tooth",
        display_name="YOLO11-Tooth V12",
        version_tag="V12_A0_20261119",
        provider_origin="official",
        package_root=OFFICIAL_PACKAGES_DIR / "YOLO11-Tooth" / "V12_A0_20261119",
        checkpoint_path=OFFICIAL_PACKAGES_DIR / "YOLO11-Tooth" / "V12_A0_20261119" / "modelo" / "best.pt",
        expected_size_bytes=20522404,
        expected_sha256="26c1b4b13c48539e4ee11cea5d7e0fb9b69ec175212590ab934195ae7aaad587",
    ),
    "findings": ModelArtifactSpec(
        component_key="findings",
        display_name="YOLO11-Findings V29 A2",
        version_tag="V29_A2_20261125",
        provider_origin="official",
        package_root=OFFICIAL_PACKAGES_DIR / "YOLO11-Findings" / "V29_A2_20261125",
        checkpoint_path=OFFICIAL_PACKAGES_DIR / "YOLO11-Findings" / "V29_A2_20261125" / "modelo" / "best.pt",
        expected_size_bytes=20530084,
        expected_sha256="68ffd63c0e157ae8dceedb375a674d58f30789ee552b30fbe1ae92b77a522de5",
    ),
    "caries": ModelArtifactSpec(
        component_key="caries",
        display_name="YOLO11-Caries V26.1 A0",
        version_tag="VERSION_FINAL_A0_20261121",
        provider_origin="official",
        package_root=OFFICIAL_PACKAGES_DIR / "YOLO11-Caries" / "VERSION_FINAL_A0_20261121",
        checkpoint_path=OFFICIAL_PACKAGES_DIR / "YOLO11-Caries" / "VERSION_FINAL_A0_20261121" / "modelo" / "best.pt",
        expected_size_bytes=19263194,
        expected_sha256="193e65bc076ccfd63f0cd4c5e990e57aabf0407f442ac4db472511ebae5d88af",
    ),
    "attention_unet": ModelArtifactSpec(
        component_key="attention_unet",
        display_name="Attention U-Net V31 EXP3.2 SEED42",
        version_tag="1.0.0-v31-exp3.2-seed42",
        provider_origin="official",
        package_root=OFFICIAL_PACKAGES_DIR / "Attention-UNet",
        checkpoint_path=OFFICIAL_PACKAGES_DIR / "Attention-UNet" / "models" / "exp3_2_best.pt",
        expected_size_bytes=22118451,
        expected_sha256="4b0eda99edd3193bb684ca3da3cebdef1a15866a6d5b25eff2637053e8bd8a3f",
    ),
    "efficientnet_b0": ModelArtifactSpec(
        component_key="efficientnet_b0",
        display_name="EfficientNet-B0 A3.2 Exp C",
        version_tag="VERSION_A3_2_INTEGRACION_20261122",
        provider_origin="official",
        package_root=OFFICIAL_PACKAGES_DIR / "EfficientNet-B0" / "VERSION_A3_2_INTEGRACION_20261122",
        checkpoint_path=OFFICIAL_PACKAGES_DIR / "EfficientNet-B0" / "VERSION_A3_2_INTEGRACION_20261122" / "modelo" / "best.pt",
        expected_size_bytes=48648331,
        expected_sha256="6554f71223d0438d4c4f908e66eca2e2a89fe7125fda38f7a46c83bb380c1adc",
    ),
}


LEGACY_SPECS: Dict[str, ModelArtifactSpec] = {
    "tooth": ModelArtifactSpec(
        component_key="tooth",
        display_name="YOLO11-Tooth FDI (Legacy Provisional)",
        version_tag="legacy_handoff_v1",
        provider_origin="legacy_provisional",
        package_root=LEGACY_PANORAMIC_MODELS_DIR.parent.parent,
        checkpoint_path=LEGACY_PANORAMIC_MODELS_DIR / "best_yolo11_tooth_fdi.pt",
        expected_size_bytes=5522970,
        expected_sha256="999fd60d840631e61a9847810571e49819ef15896ebc2efa8d705d2c40b10f8f",
    ),
    "findings": ModelArtifactSpec(
        component_key="findings",
        display_name="YOLO11-Findings (Legacy Provisional)",
        version_tag="legacy_handoff_v1",
        provider_origin="legacy_provisional",
        package_root=LEGACY_PANORAMIC_MODELS_DIR.parent.parent,
        checkpoint_path=LEGACY_PANORAMIC_MODELS_DIR / "best_yolo11_findings.pt",
        expected_size_bytes=5510490,
        expected_sha256="4fa66bd44823df34fe5df3047f51a312ce9730f49ea5e9cfc00e415d8578a6a3",
    ),
    "caries": ModelArtifactSpec(
        component_key="caries",
        display_name="YOLO11-Caries 768px (Legacy Provisional)",
        version_tag="legacy_handoff_v1",
        provider_origin="legacy_provisional",
        package_root=LEGACY_PANORAMIC_MODELS_DIR.parent.parent,
        checkpoint_path=LEGACY_PANORAMIC_MODELS_DIR / "best_yolo11_caries_768px.pt",
        expected_size_bytes=5540570,
        expected_sha256="6a2c57e2227da8e7b2ef80511b5177af2ceb974500a7c45d395a85e59f10a0a5",
    ),
    "attention_unet": ModelArtifactSpec(
        component_key="attention_unet",
        display_name="Attention U-Net 256px (Legacy Provisional)",
        version_tag="legacy_handoff_v1",
        provider_origin="legacy_provisional",
        package_root=LEGACY_PANORAMIC_MODELS_DIR.parent.parent,
        checkpoint_path=LEGACY_PANORAMIC_MODELS_DIR / "best_attention_unet_multires.pt",
        expected_size_bytes=31504427,
        expected_sha256="2d5efa80fe3749b25745de942ba743f3d6dc947ade490daaf15e978fd466de0a",
    ),
    "efficientnet_b0": ModelArtifactSpec(
        component_key="efficientnet_b0",
        display_name="EfficientNet-B0 Exploratory (Legacy Provisional)",
        version_tag="legacy_handoff_v1",
        provider_origin="legacy_provisional",
        package_root=LEGACY_PANORAMIC_MODELS_DIR.parent.parent,
        checkpoint_path=LEGACY_PANORAMIC_MODELS_DIR / "best_efficientnet_b0_severity_exploratory.pt",
        expected_size_bytes=52552989,
        expected_sha256="a0bf62184037d46206d830ee83e52a32a4977a0d218ff1fa33943101e84d07bc",
    ),
}


def resolve_provider_selection(overrides: Optional[Dict[str, str]] = None) -> Dict[str, str]:
    """
    Resuelve la política de proveedor por componente ('official' | 'legacy' | 'disabled')
    respetando variables de entorno y overrides explícitos para pruebas o rollback.
    """
    default_mode = os.getenv("DENTISCAN_AI_PROVIDER_DEFAULT", "official").strip().lower()
    if default_mode not in ("official", "legacy", "disabled"):
        default_mode = "official"

    env_map = {
        "tooth": "DENTISCAN_TOOTH_PROVIDER",
        "findings": "DENTISCAN_FINDINGS_PROVIDER",
        "caries": "DENTISCAN_CARIES_PROVIDER",
        "attention_unet": "DENTISCAN_ATTENTION_PROVIDER",
        "efficientnet_b0": "DENTISCAN_SEVERITY_PROVIDER",
    }

    selected: Dict[str, str] = {}
    for comp, env_var in env_map.items():
        val = (overrides or {}).get(comp) or os.getenv(env_var, default_mode)
        val_clean = str(val).strip().lower()
        if val_clean not in ("official", "legacy", "disabled"):
            val_clean = default_mode
        selected[comp] = val_clean
    return selected
