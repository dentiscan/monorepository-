"""
Verificación integral V6 para API Gateway (`dentiscan-gateway-test`):
1. Hereda y ejecuta todas las guardas V5 (verify_v5_qa_guards.run_checks).
2. Verifica resolución autoritativa en `_find_authoritative_caries` sobre detecciones
   fusionadas V6 (`experimental_dual_roi_5ia.v6_multiscale.fused_caries_suspicions`)
   y rechazo ante `caries_id` falsificado (HTTP 422 al manipular severidad/confianza).
3. Verifica propagación de parámetros V6 (`enable_multiscale_sectorial`, `sectorial_strategy`).
"""

from __future__ import annotations

import inspect
import os
import sys

os.environ.setdefault("DATABASE_URL", f"postgresql+psycopg2://{'dummy_u'}:{'placeholder_p'}@localhost:5433/db")
if "/app" not in sys.path:
    sys.path.insert(0, "/app")

from fastapi import HTTPException  # noqa: E402
from app.api.v1 import radiographs as rads_mod  # noqa: E402
from app.verify_v5_qa_guards import run_checks as run_v5_checks  # noqa: E402


def run_v6_checks() -> None:
    run_v5_checks()

    server_payload_v6 = {
        "analysis_run_id": "run_v6_001",
        "caries_suspicions": [
            {
                "caries_id": "caries_global_1",
                "confidence": 0.72,
                "severity_assessment": {"status": "BLOCKED_PROVENANCE", "predicted_severity": None},
            }
        ],
        "experimental_dual_roi_5ia": {
            "analysis_run_id": "run_v6_001",
            "experimental_internal_run_id": "exp5ia_v6abc",
            "policy_id": "DUAL_ROI_MAX_CONFIDENCE_SEVERITY_TIE_V1",
            "v6_multiscale": {
                "enabled": True,
                "strategy": "SECTOR_2_TEETH",
                "fused_caries_suspicions": [
                    {
                        "caries_id": "caries_global_1",
                        "detection_origin": "GLOBAL_ONLY",
                        "confidence": 0.72,
                        "severity_assessment": {"status": "BLOCKED_PROVENANCE", "predicted_severity": None},
                    },
                    {
                        "caries_id": "det_caries_sec_002",
                        "detection_origin": "SECTORIAL_ONLY",
                        "confidence": 0.68,
                        "severity_assessment": {"status": "BLOCKED_PROVENANCE", "predicted_severity": None},
                    },
                ],
            },
            "lesion_dual_roi_decisions": [
                {
                    "detection_id": "det_caries_sec_002",
                    "analysis_run_id": "run_v6_001",
                    "experimental_internal_run_id": "exp5ia_v6abc",
                    "policy_id": "DUAL_ROI_MAX_CONFIDENCE_SEVERITY_TIE_V1",
                    "policy_version": "1.0.0",
                    "suggested_severity": "D3",
                    "selected_confidence": 0.91,
                    "selected_branch": "ROI_B",
                    "selected_strategy": "E_AttUNet_Mask_20pct",
                    "selection_reason": "HIGHER_CONFIDENCE_B",
                    "concordance_status": "MINOR_DISCREPANCY_1_GRADE",
                    "major_discrepancy_flag": False,
                    "experimental_status": "EXPERIMENTAL_QA_ONLY_UNVALIDATED",
                    "clinical_gate_preserved": "BLOCKED_PROVENANCE",
                    "roi_a": {"strategy": "A_Tooth_Crown65", "predicted_class": "D2", "confidence_uncalibrated": 0.60},
                    "roi_b": {"strategy": "E_AttUNet_Mask_20pct", "predicted_class": "D3", "confidence_uncalibrated": 0.91},
                }
            ],
        },
    }

    # 1. Resolución autoritativa de caries global y sectorial fusionada V6
    found_g = rads_mod._find_authoritative_caries(server_payload_v6, "caries_global_1")
    found_s = rads_mod._find_authoritative_caries(server_payload_v6, "det_caries_sec_002")
    found_fake = rads_mod._find_authoritative_caries(server_payload_v6, "caries_forged_999")
    assert found_g is not None and found_g["confidence"] == 0.72
    assert found_s is not None and found_s["detection_origin"] == "SECTORIAL_ONLY"
    assert found_fake is None

    # 2. Normalización autoritativa sobre lesión sectorial V6 (CONFIRMED sin manipular vs manipulada)
    ok_sec = rads_mod._normalize_reviewed_finding_traceability(
        {
            "caries_id": "det_caries_sec_002",
            "action": "CONFIRMED",
            "tooth_fdi": 25,
            "severity": "D3",
        },
        server_analysis_payload=server_payload_v6,
        require_server_verification=True,
    )
    assert ok_sec["severity_status"] == "PROFESSIONAL_CONFIRMED"
    assert ok_sec["severity_source"] == "ODONTOLOGO"
    assert ok_sec["experimental_suggested_severity"] == "D3"
    assert ok_sec["confidence"] == 0.68

    tampered = False
    try:
        rads_mod._normalize_reviewed_finding_traceability(
            {
                "caries_id": "det_caries_sec_002",
                "action": "CONFIRMED",
                "tooth_fdi": 25,
                "severity": "D3",
                "confidence": 0.99,
            },
            server_analysis_payload=server_payload_v6,
            require_server_verification=True,
        )
    except HTTPException as exc:
        assert exc.status_code == 422
        tampered = True
    assert tampered is True

    # 3. Parámetros V6 presentes en endpoints Gateway
    sig_sync = inspect.signature(rads_mod.analyze_radiograph_endpoint)
    sig_async = inspect.signature(rads_mod.analyze_radiograph_async_endpoint)
    assert "enable_multiscale_sectorial" in sig_sync.parameters
    assert "sectorial_strategy" in sig_sync.parameters
    assert "enable_multiscale_sectorial" in sig_async.parameters
    assert "sectorial_strategy" in sig_async.parameters

    print("GATEWAY_V6_QA_GUARD_CHECKS_OK: ALL_ASSERTIONS_PASSED")


if __name__ == "__main__":
    run_v6_checks()
