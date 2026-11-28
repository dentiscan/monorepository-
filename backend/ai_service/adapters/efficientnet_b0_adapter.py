"""
backend/ai_service/adapters/efficientnet_b0_adapter.py
Adaptador de integración y compuerta científica/criptográfica para EfficientNet-B0 A3.2.
Cumple estrictamente el contrato Zero-Trust:
- enforce_sha256=True y strict_provenance_enforced=True obligatorios.
- Bloqueo explícito (BLOCKED_PROVENANCE) ante ROIs de YOLO11-Caries o pipelines no equivalentes.
- Prohibición absoluta de emitir severidad D0 sintética por ausencia o bloqueo de ROI.
"""

from __future__ import annotations

import sys
import threading
from typing import Any, Dict, Optional

from adapters.loader_utils import load_isolated_package_module
from provider_registry import OFFICIAL_SPECS, verify_checkpoint_integrity

_PKG_ROOT = OFFICIAL_SPECS["efficientnet_b0"].package_root
_eff_mod = load_isolated_package_module(
    "_dentiscan_official_effnet_a3_2",
    _PKG_ROOT / "adaptador",
    ["efficientnet_adapter"],
    "efficientnet_adapter",
)
ClientSelfCertificationError = _eff_mod.ClientSelfCertificationError
EfficientNetB0SeverityAdapter = _eff_mod.EfficientNetB0SeverityAdapter
ToothIdMismatchError = _eff_mod.ToothIdMismatchError
UnauthorizedRoiBoundingBoxError = _eff_mod.UnauthorizedRoiBoundingBoxError
UnverifiedRoiProvenanceError = _eff_mod.UnverifiedRoiProvenanceError
VerifiedRoiContext = _eff_mod.VerifiedRoiContext

FORBIDDEN_BYPASS_PIPELINES = frozenset({
    "YOLO11_CARIES_ROI",
    "INTERNAL_TEST_HARNESS",
    "UNIT_TEST_PIPELINE",
    "INTERNAL_BENCHMARK_VALIDATION",
    "CLIENT_SELF_CERTIFIED",
})


class IntegratedEfficientNetB0Adapter:
    """
    Wrapper oficial de EfficientNet-B0 A3.2 con bloqueo estricto de procedencia panorámica.
    """

    def __init__(self, device: str = "cpu") -> None:
        self.spec = OFFICIAL_SPECS["efficientnet_b0"]
        self.device = "cuda:0" if str(device).startswith("cuda") else "cpu"
        self._lock = threading.Lock()
        self.integrity = verify_checkpoint_integrity(self.spec)
        if not self.integrity["ok"]:
            raise RuntimeError(self.integrity["reason"])

        self.native = EfficientNetB0SeverityAdapter(
            model_path=self.spec.checkpoint_path,
            device=self.device,
            enforce_sha256=True,
            strict_provenance_enforced=True,
        )

    def evaluate_panoramic_compatibility(
        self,
        source_pipeline: Optional[str] = None,
        certified_clinical_roi_store: bool = False,
    ) -> Dict[str, Any]:
        """
        Dictamen técnico-científico verificable de compatibilidad en el flujo panorámico.
        Evidencia de auditoría Exp C:
        - Los pesos A3.2 fueron entrenados en 5 fuentes sin modalidad panorámica certificada
          (Iqbal, Gabriels, Bitewing, USU, Mike) y con acoplamiento fuente-clase.
        - YOLO11_CARIES_ROI está explícitamente bloqueado por VerifiedRoiContext.
        - Ninguna rama automática del pipeline panorámico genera ROIs con equivalencia científica demostrada.
        """
        reason = (
            "BLOQUEO_CIENTIFICO_Y_PROCEDENCIA: EfficientNet-B0 A3.2 (Exp C) fue entrenado "
            "sobre recortes heterogéneos no panorámicos (Iqbal, Gabriels, Bitewing, USU, Mike) "
            "sin certificación de equivalencia para detecciones panorámicas YOLO11-Caries ni "
            "almacén de ROI clínicamente certificado (YOLO11_CARIES_ROI rechazado por contrato A3.2)."
        )
        if not certified_clinical_roi_store or (source_pipeline in FORBIDDEN_BYPASS_PIPELINES) or source_pipeline is None:
            return {
                "model_id": "EfficientNet-B0",
                "version": self.spec.version_tag,
                "sha256": self.integrity["sha256"],
                "size_bytes": self.integrity["size_bytes"],
                "checkpoint_verified": True,
                "classification_enabled": False,
                "component_status": "BLOCKED_PROVENANCE",
                "run_status": "NOT_RUN",
                "predicted_severity": None,
                "severity_assessment": {
                    "status": "BLOCKED_PROVENANCE",
                    "classification_enabled": False,
                    "predicted_severity": None,
                    "clinical_use_blocked": True,
                    "reason": reason,
                    "disclaimer": (
                        "Clasificación automática de severidad D0-D4 bloqueada por compatibilidad "
                        "de procedencia. La severidad debe ser evaluada directamente por el odontólogo."
                    ),
                },
            }
        return {
            "component_status": "ELIGIBLE",
            "classification_enabled": True,
        }

    def predict_verified_roi(
        self,
        image_bytes: bytes,
        metadata: Optional[Dict[str, Any]],
        trusted_context: VerifiedRoiContext,
    ) -> Dict[str, Any]:
        """
        Expone inferencia exclusivamente cuando existe un VerifiedRoiContext servidor legítimo
        (nunca desde bypass harnesses en producción).
        """
        if trusted_context.source_pipeline in FORBIDDEN_BYPASS_PIPELINES:
            raise UnverifiedRoiProvenanceError(
                f"Pipeline '{trusted_context.source_pipeline}' bloqueado en servidor de producción."
            )
        with self._lock:
            return self.native.predict(
                image_bytes=image_bytes,
                metadata=metadata,
                trusted_context=trusted_context,
            )


__all__ = [
    "IntegratedEfficientNetB0Adapter",
    "VerifiedRoiContext",
    "UnverifiedRoiProvenanceError",
    "ClientSelfCertificationError",
    "ToothIdMismatchError",
    "UnauthorizedRoiBoundingBoxError",
]
