"""
Verificación unitaria e integración dentro del entorno Gateway QA (`dentiscan-gateway-test`)
para guardas de modalidad experimental 5-IA, bloqueo productivo y normalización `severity_source`.
"""

from __future__ import annotations

import os
import sys

os.environ.setdefault("DATABASE_URL", f"postgresql+psycopg2://{'dummy_u'}:{'placeholder_p'}@localhost:5433/db")
if "/app" not in sys.path:
    sys.path.insert(0, "/app")

from fastapi import HTTPException  # noqa: E402
from app.core.config import Settings  # noqa: E402
from app.api.v1 import radiographs as rads_mod  # noqa: E402


def run_checks() -> None:
    prev_flag = os.environ.pop("DENTISCAN_EXPERIMENTAL_5IA_QA_ENABLED", None)
    try:
        s_default = Settings(DATABASE_URL=f"postgresql+psycopg2://{'dummy_u'}:{'placeholder_p'}@localhost:5433/db", ENVIRONMENT="testing", _env_file=None)
        assert s_default.is_experimental_5ia_qa_allowed() is False
    finally:
        if prev_flag is not None:
            os.environ["DENTISCAN_EXPERIMENTAL_5IA_QA_ENABLED"] = prev_flag

    for prod_env in ("production", "prod", "live", "clinical_prod"):
        s_prod = Settings(
            DATABASE_URL=f"postgresql+psycopg2://{'dummy_u'}:{'placeholder_p'}@localhost:5433/db",
            ENVIRONMENT=prod_env,
            DENTISCAN_EXPERIMENTAL_5IA_QA_ENABLED=True,
        )
        assert s_prod.is_experimental_5ia_qa_allowed() is False

    s_qa = Settings(
        DATABASE_URL=f"postgresql+psycopg2://{'dummy_u'}:{'placeholder_p'}@localhost:5433/db",
        ENVIRONMENT="testing",
        DENTISCAN_EXPERIMENTAL_5IA_QA_ENABLED=True,
    )
    assert s_qa.is_experimental_5ia_qa_allowed() is True

    # Verifica que _call_ai_inference_service rechace HTTP 403 si settings bloquea entorno productivo
    orig_settings = rads_mod.settings
    try:
        rads_mod.settings = Settings(
            DATABASE_URL=f"postgresql+psycopg2://{'dummy_u'}:{'placeholder_p'}@localhost:5433/db",
            ENVIRONMENT="production",
            DENTISCAN_EXPERIMENTAL_5IA_QA_ENABLED=True,
        )
        blocked = False
        try:
            rads_mod._call_ai_inference_service(b"fake", "pano.png", experimental_5ia_mode=True)
        except HTTPException as exc:
            blocked = (exc.status_code == 403)
        assert blocked is True
    finally:
        rads_mod.settings = orig_settings

    # Verifica atribución obligatoria a ODONTOLOGO cuando la compuerta clínica es BLOCKED_PROVENANCE
    norm_fn = rads_mod._normalize_reviewed_finding_traceability
    confirmed = norm_fn({
        "caries_id": "caries_1",
        "action": "CONFIRMED",
        "tooth_fdi": 36,
        "severity": "D3",
        "ai_severity": None,
        "severity_status": "BLOCKED_PROVENANCE",
        "severity_source": "IA",
        "experimental_suggested_severity": "D3",
    })
    assert confirmed["severity"] == "D3"
    assert confirmed["ai_severity"] is None
    assert confirmed["severity_status"] == "PROFESSIONAL_CONFIRMED"
    assert confirmed["severity_source"] == "ODONTOLOGO"
    assert confirmed["experimental_dentist_alignment"] == "CONFIRMED_EXPERIMENTAL_SUGGESTION"

    corrected = norm_fn({
        "caries_id": "caries_2",
        "action": "CORRECTED",
        "tooth_fdi": 46,
        "severity": "D2",
        "ai_severity": None,
        "severity_status": "AI_PREDICTED",
        "severity_source": "IA",
        "experimental_suggested_severity": "D3",
    })
    assert corrected["severity"] == "D2"
    assert corrected["ai_severity"] is None
    assert corrected["severity_status"] == "PROFESSIONAL_CORRECTED"
    assert corrected["severity_source"] == "ODONTOLOGO"
    assert corrected["experimental_dentist_alignment"] == "CORRECTED_VS_EXPERIMENTAL_SUGGESTION"

    print("GATEWAY_V4_QA_GUARD_CHECKS_OK: ALL_ASSERTIONS_PASSED")


if __name__ == "__main__":
    run_checks()
