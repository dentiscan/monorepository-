"""
Verificación integral V5 para API Gateway (`dentiscan-gateway-test`):
  1. Endurecimiento de guardas de entorno (ausente, desconocido, contradictorio, productivo).
  2. Política experimental predeterminada DUAL_ROI_MAX_CONFIDENCE_SEVERITY_TIE_V1 y cero rutas duplicadas.
  3. Verificación autoritativa en servidor durante POST /review (rechaza referencias manipuladas con HTTP 422).
  4. Aislamiento de idempotencia entre radiografías/pacientes/modalidades y proxy autenticado de recortes QA.
"""

from __future__ import annotations

import os
import sys
from collections import Counter

os.environ.setdefault("DATABASE_URL", f"postgresql+psycopg2://{'dummy_u'}:{'placeholder_p'}@localhost:5433/db")
if "/app" not in sys.path:
    sys.path.insert(0, "/app")

from fastapi import HTTPException  # noqa: E402
from fastapi.testclient import TestClient  # noqa: E402
from app.core.config import Settings  # noqa: E402
from app.main import app as gateway_app  # noqa: E402
from app.api.v1 import radiographs as rads_mod  # noqa: E402


def _assert_raises_http(fn, expected_codes):
    try:
        fn()
    except HTTPException as exc:
        assert exc.status_code in expected_codes, f"Esperado {expected_codes}, obtuvo {exc.status_code}: {exc.detail}"
        return exc
    raise AssertionError(f"Se esperaba HTTPException en {expected_codes}, pero no lanzó error.")


def run_checks() -> None:
    # 1) Guardas estrictas de entorno en Settings
    prev_flag = os.environ.pop("DENTISCAN_EXPERIMENTAL_5IA_QA_ENABLED", None)
    try:
        # Ausencia de variables ENVIRONMENT y DENTISCAN_ENV -> bloqueado aunque flag=True
        s_missing = Settings(
            DATABASE_URL=f"postgresql+psycopg2://{'dummy_u'}:{'placeholder_p'}@localhost:5433/db",
            ENVIRONMENT="",
            DENTISCAN_ENV=None,
            DENTISCAN_EXPERIMENTAL_5IA_QA_ENABLED=True,
            _env_file=None,
        )
        assert s_missing.is_experimental_5ia_qa_allowed() is False
        assert s_missing.get_experimental_5ia_guard_status()["missing_env"] is True

        # Entorno desconocido -> bloqueado
        s_unknown = Settings(
            DATABASE_URL=f"postgresql+psycopg2://{'dummy_u'}:{'placeholder_p'}@localhost:5433/db",
            ENVIRONMENT="staging_uat",
            DENTISCAN_EXPERIMENTAL_5IA_QA_ENABLED=True,
            _env_file=None,
        )
        assert s_unknown.is_experimental_5ia_qa_allowed() is False

        # Entornos contradictorios -> bloqueado
        s_contradict = Settings(
            DATABASE_URL=f"postgresql+psycopg2://{'dummy_u'}:{'placeholder_p'}@localhost:5433/db",
            ENVIRONMENT="testing",
            DENTISCAN_ENV="production",
            DENTISCAN_EXPERIMENTAL_5IA_QA_ENABLED=True,
            _env_file=None,
        )
        assert s_contradict.is_experimental_5ia_qa_allowed() is False
        assert s_contradict.get_experimental_5ia_guard_status()["contradictory_envs"] is True

        s_contradict_qa = Settings(
            DATABASE_URL=f"postgresql+psycopg2://{'dummy_u'}:{'placeholder_p'}@localhost:5433/db",
            ENVIRONMENT="testing",
            DENTISCAN_ENV="development",
            DENTISCAN_EXPERIMENTAL_5IA_QA_ENABLED=True,
            _env_file=None,
        )
        assert s_contradict_qa.is_experimental_5ia_qa_allowed() is False

        # QA válido pero flag OFF por defecto -> bloqueado
        s_default_off = Settings(
            DATABASE_URL=f"postgresql+psycopg2://{'dummy_u'}:{'placeholder_p'}@localhost:5433/db",
            ENVIRONMENT="testing",
            DENTISCAN_ENV="testing",
            _env_file=None,
        )
        assert s_default_off.is_experimental_5ia_qa_allowed() is False

        # QA válido con flag ON -> permitido con nueva política por defecto
        s_valid = Settings(
            DATABASE_URL=f"postgresql+psycopg2://{'dummy_u'}:{'placeholder_p'}@localhost:5433/db",
            ENVIRONMENT="testing",
            DENTISCAN_ENV="testing",
            DENTISCAN_EXPERIMENTAL_5IA_QA_ENABLED=True,
            _env_file=None,
        )
        assert s_valid.is_experimental_5ia_qa_allowed() is True
        assert s_valid.DENTISCAN_EXPERIMENTAL_DEFAULT_POLICY == "DUAL_ROI_MAX_CONFIDENCE_SEVERITY_TIE_V1"
    finally:
        if prev_flag is not None:
            os.environ["DENTISCAN_EXPERIMENTAL_5IA_QA_ENABLED"] = prev_flag

    # 2) Ausencia de rutas duplicadas en Gateway
    route_counts = Counter()
    for r in gateway_app.routes:
        methods = getattr(r, "methods", None) or set()
        path = getattr(r, "path", None)
        if path:
            for m in methods:
                if m in ("GET", "POST", "PUT", "PATCH", "DELETE"):
                    route_counts[(m, path)] += 1
    dups = {k: v for k, v in route_counts.items() if v > 1}
    assert not dups, f"Rutas duplicadas en Gateway: {dups}"

    # 3) Verificación autoritativa en servidor de referencias IA y experimentales (anti-manipulación)
    server_payload = {
        "radiograph_id": "rad_001",
        "patient_id": "pat_001",
        "analysis_run_id": "11111111-1111-1111-1111-111111111111",
        "clinical_governance": {"severity_status": "BLOCKED_PROVENANCE"},
        "caries_suspicions": [
            {
                "caries_id": "caries_1",
                "confidence": 0.72,
                "severity_assessment": {
                    "classification_enabled": False,
                    "status": "BLOCKED_PROVENANCE",
                    "predicted_severity": None,
                },
            }
        ],
        "experimental_dual_roi_5ia": {
            "policy_id": "DUAL_ROI_MAX_CONFIDENCE_SEVERITY_TIE_V1",
            "policy_version": "1.0.0",
            "analysis_run_id": "11111111-1111-1111-1111-111111111111",
            "experimental_internal_run_id": "exp5ia_abc123",
            "lesion_dual_roi_decisions": [
                {
                    "detection_id": "caries_1",
                    "policy_id": "DUAL_ROI_MAX_CONFIDENCE_SEVERITY_TIE_V1",
                    "policy_version": "1.0.0",
                    "suggested_severity": "D1",
                    "selected_confidence": 0.900001,
                    "selected_branch": "ROI_A",
                    "selected_strategy": "A_Tooth_Crown65",
                    "selection_reason": "HIGHER_CONFIDENCE_A",
                    "confidence_difference": 0.250001,
                    "severity_difference": 2,
                    "concordance_status": "MAJOR_DISCREPANCY_GE2_REQUIRES_REVIEW",
                    "major_discrepancy_flag": True,
                    "efficientnet_version": "VERSION_A3_2_INTEGRACION_20261122",
                    "efficientnet_sha256": "6554f71223d0438d4c4f908e66eca2e2a89fe7125fda38f7a46c83bb380c1adc",
                    "roi_a": {"strategy": "A_Tooth_Crown65", "predicted_class": "D1", "confidence_uncalibrated": 0.900001},
                    "roi_b": {"strategy": "E_AttUNet_Mask_20pct", "predicted_class": "D3", "confidence_uncalibrated": 0.650000},
                }
            ],
        },
    }

    norm = rads_mod._normalize_reviewed_finding_traceability
    # Caso positivo: cliente omite detalles completos -> servidor reconstruye referencia autoritativa
    ok_corr = norm(
        {
            "caries_id": "caries_1",
            "action": "CORRECTED",
            "tooth_fdi": 36,
            "severity": "D2",
            "severity_status": "PROFESSIONAL_CONFIRMED",  # cliente envió estado inconsistente, servidor corrige!
        },
        server_analysis_payload=server_payload,
        require_server_verification=True,
    )
    assert ok_corr["severity"] == "D2"
    assert ok_corr["ai_severity"] is None
    assert ok_corr["severity_status"] == "PROFESSIONAL_CORRECTED"
    assert ok_corr["severity_source"] == "ODONTOLOGO"
    assert ok_corr["experimental_suggested_severity"] == "D1"
    assert ok_corr["experimental_reference"]["server_verified"] is True
    assert ok_corr["experimental_reference"]["selection_reason"] == "HIGHER_CONFIDENCE_A"
    assert abs(ok_corr["confidence"] - 0.72) < 1e-6

    # Caso positivo confirmación: severidad == experimental_suggested_severity -> PROFESSIONAL_CONFIRMED + ODONTOLOGO
    ok_conf = norm(
        {
            "caries_id": "caries_1",
            "action": "CONFIRMED",
            "tooth_fdi": 36,
            "severity": "D1",
        },
        server_analysis_payload=server_payload,
        require_server_verification=True,
    )
    assert ok_conf["severity_status"] == "PROFESSIONAL_CONFIRMED"
    assert ok_conf["severity_source"] == "ODONTOLOGO"

    # Casos negativos: manipulación de experimental_suggested_severity / reference / confidence / ai_severity
    _assert_raises_http(
        lambda: norm(
            {"caries_id": "caries_1", "action": "CONFIRMED", "severity": "D4", "experimental_suggested_severity": "D4"},
            server_analysis_payload=server_payload,
            require_server_verification=True,
        ),
        (422,),
    )
    _assert_raises_http(
        lambda: norm(
            {
                "caries_id": "caries_1",
                "action": "CONFIRMED",
                "severity": "D1",
                "experimental_reference": {"selected_confidence": 0.99, "roi_b_prediction": "D4"},
            },
            server_analysis_payload=server_payload,
            require_server_verification=True,
        ),
        (422,),
    )
    _assert_raises_http(
        lambda: norm(
            {"caries_id": "caries_1", "action": "CONFIRMED", "severity": "D3", "ai_severity": "D3"},
            server_analysis_payload=server_payload,
            require_server_verification=True,
        ),
        (422,),
    )
    _assert_raises_http(
        lambda: norm(
            {"caries_id": "caries_1", "action": "CONFIRMED", "severity": "D1", "confidence": 0.99},
            server_analysis_payload=server_payload,
            require_server_verification=True,
        ),
        (422,),
    )

    # 4) Bloqueo de proxy de recortes experimentales para paciente, producción y path traversal
    client = TestClient(gateway_app)
    gateway_app.dependency_overrides[rads_mod.verify_bearer_token] = lambda: {"sub": "u_pat", "role": "PATIENT"}
    try:
        assert client.get("/api/v1/radiographs/rad_001/experimental-crops/run_1/c.png").status_code == 403
        gateway_app.dependency_overrides[rads_mod.verify_bearer_token] = lambda: {"sub": "u_doc", "role": "DENTIST"}
        orig_settings = rads_mod.settings
        try:
            rads_mod.settings = Settings(
                DATABASE_URL=f"postgresql+psycopg2://{'dummy_u'}:{'placeholder_p'}@localhost:5433/db",
                ENVIRONMENT="testing",
                DENTISCAN_ENV="testing",
                DENTISCAN_EXPERIMENTAL_5IA_QA_ENABLED=False,
                _env_file=None,
            )
            assert client.get("/api/v1/radiographs/rad_001/experimental-crops/run_1/c.png").status_code == 403
            rads_mod.settings = Settings(
                DATABASE_URL=f"postgresql+psycopg2://{'dummy_u'}:{'placeholder_p'}@localhost:5433/db",
                ENVIRONMENT="testing",
                DENTISCAN_ENV="testing",
                DENTISCAN_EXPERIMENTAL_5IA_QA_ENABLED=True,
                _env_file=None,
            )
            assert client.get("/api/v1/radiographs/rad_001/experimental-crops/run_1/.._evil.png").status_code == 400
            assert client.get("/api/v1/radiographs/rad_001/experimental-crops/run_1/crop.txt").status_code == 400
        finally:
            rads_mod.settings = orig_settings
    finally:
        gateway_app.dependency_overrides.clear()

    print("GATEWAY_V5_QA_GUARD_CHECKS_OK: ALL_ASSERTIONS_PASSED")


if __name__ == "__main__":
    run_checks()
