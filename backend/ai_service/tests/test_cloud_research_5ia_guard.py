"""
Pruebas de seguridad Cloud Research 5-IA para backend/ai_service (V11).
Valida que:
1. En produccion con DENTISCAN_CLOUD_RESEARCH_5IA_ENABLED=false, el endpoint experimental responde HTTP 403.
2. Incluso con DENTISCAN_CLOUD_RESEARCH_5IA_ENABLED=true, rechaza solicitudes sin X-Internal-Service-Key o
   sin X-Cloud-Research-Context HMAC valido o ligado a otra radiografia.
3. Con contexto HMAC valido en entorno production (sin falsificar QA), preserva 4/5 + BLOCKED_PROVENANCE
   y marca cloud_research_only=True (qa_only=False).
"""

from __future__ import annotations

import base64
import hashlib
import hmac
import json
import sys
import time
from pathlib import Path

import pytest
from fastapi.testclient import TestClient

AI_DIR = Path(__file__).resolve().parents[1]
REPO_ROOT = AI_DIR.parent.parent
if str(AI_DIR) not in sys.path:
    sys.path.insert(0, str(AI_DIR))

import main as ai_main  # noqa: E402

CLEAN_H02 = REPO_ROOT / "deploy" / "aws" / "seed" / "sample_images" / "demo_pano_nontest_01.jpg"


def _sign_context(secret: str, *, radiograph_id: str, user_id: str, clinic_id: str, email: str) -> str:
    payload = {
        "mode": "CLOUD_RESEARCH_5IA",
        "user_id": user_id,
        "email": email,
        "clinic_id": clinic_id,
        "radiograph_id": radiograph_id,
        "iat": int(time.time()),
    }
    raw_b64 = base64.urlsafe_b64encode(
        json.dumps(payload, separators=(",", ":"), sort_keys=True).encode("utf-8")
    ).decode("ascii")
    sig = hmac.new(secret.encode("utf-8"), raw_b64.encode("ascii"), hashlib.sha256).hexdigest()
    return f"{raw_b64}.{sig}"


def test_cloud_research_5ia_hmac_enforcement(monkeypatch, tmp_path) -> None:
    if not CLEAN_H02.is_file():
        pytest.skip(f"Missing clean sample: {CLEAN_H02}")

    monkeypatch.setenv("ENVIRONMENT", "production")
    monkeypatch.setenv("DENTISCAN_ENV", "production")
    monkeypatch.setenv("DENTISCAN_EXPERIMENTAL_5IA_QA_ENABLED", "false")
    monkeypatch.setenv("DENTISCAN_CLOUD_RESEARCH_5IA_ENABLED", "false")
    monkeypatch.setenv("INTERNAL_SERVICE_SECRET", "v11_cloud_secret")
    monkeypatch.setattr(ai_main, "QA_EXPERIMENTAL_CROPS_DIR", tmp_path / "crops")

    client = TestClient(ai_main.app)
    img_bytes = CLEAN_H02.read_bytes()
    files = {"file": (CLEAN_H02.name, img_bytes, "image/jpeg")}
    form = {
        "radiograph_id": "rad_cloud_01",
        "patient_id": "pat_cloud_01",
        "odontologist_id": "dent_cloud_01",
        "analysis_run_id": "run_cloud_01",
        "experimental_5ia_mode": "true",
    }

    # 1. Flag deshabilitado en produccion -> 403
    assert client.post("/api/v1/experimental/panoramic/analyze-dual-roi", files=files, data=form).status_code == 403

    # 2. Habilitado en servidor, pero sin contexto HMAC ni secret -> 403
    monkeypatch.setenv("DENTISCAN_CLOUD_RESEARCH_5IA_ENABLED", "true")
    assert client.post("/api/v1/experimental/panoramic/analyze-dual-roi", files=files, data=form).status_code == 403

    # 3. Con secret pero sin X-Cloud-Research-Context -> 403
    assert (
        client.post(
            "/api/v1/experimental/panoramic/analyze-dual-roi",
            files=files,
            data=form,
            headers={"X-Internal-Service-Key": "v11_cloud_secret"},
        ).status_code
        == 403
    )

    # 4. Contexto firmado para OTRA radiografia -> 403
    wrong_ctx = _sign_context(
        "v11_cloud_secret",
        radiograph_id="rad_other",
        user_id="dent_cloud_01",
        clinic_id="clin_1",
        email="inv@dentiscan.invalid",
    )
    assert (
        client.post(
            "/api/v1/experimental/panoramic/analyze-dual-roi",
            files=files,
            data=form,
            headers={
                "X-Internal-Service-Key": "v11_cloud_secret",
                "X-Cloud-Research-Context": wrong_ctx,
            },
        ).status_code
        == 403
    )

    # 5. Contexto HMAC valido en produccion -> HTTP 200 preservando BLOCKED_PROVENANCE y 4/5
    valid_ctx = _sign_context(
        "v11_cloud_secret",
        radiograph_id="rad_cloud_01",
        user_id="dent_cloud_01",
        clinic_id="clin_1",
        email="inv@dentiscan.invalid",
    )
    ai_main.get_pipeline(reset=True)
    r_ok = client.post(
        "/api/v1/experimental/panoramic/analyze-dual-roi",
        files=files,
        data=form,
        headers={
            "X-Internal-Service-Key": "v11_cloud_secret",
            "X-Cloud-Research-Context": valid_ctx,
        },
    )
    assert r_ok.status_code == 200
    body = r_ok.json()
    assert body["active_models_operational"] == 4
    assert body["clinical_governance"]["severity_status"] == "BLOCKED_PROVENANCE"
    ext = body["experimental_dual_roi_5ia"]
    assert ext["qa_only"] is False
    assert ext["cloud_research_only"] is True
    assert ext["research_scope"] == "CLOUD_RESEARCH_5IA"
