"""
Pruebas de contrato y seguridad fail-closed para la modalidad Cloud Research 5-IA en Gateway (V11).
Verifica:
1. Orden estatico de /api/v1/radiographs/research-5ia-capability antes de /radiographs/{radiograph_id}.
2. Parametro del cliente por si solo NO habilita 5-IA si DENTISCAN_CLOUD_RESEARCH_5IA_ENABLED=false.
3. Bloqueo 403 a pacientes, usuarios no incluidos en lista blanca y clinicas no autorizadas.
4. Bloqueo 403 a datos reservados Test (holdout_test / reserved_test / test_split) en investigacion cloud.
5. Emision valida de contexto HMAC firmado y flujo autorizado DENTIST en produccion sin falsificar QA.
"""

from __future__ import annotations

import os
import sys
import uuid
from pathlib import Path
from unittest.mock import patch

from fastapi.testclient import TestClient

GATEWAY_ROOT = Path(__file__).resolve().parents[1]
if str(GATEWAY_ROOT) not in sys.path:
    sys.path.insert(0, str(GATEWAY_ROOT))

_test_db_pass = os.environ.get("TEST_DB_PASS", "placeholder_test_password")
os.environ.setdefault("DATABASE_URL", f"postgresql+psycopg2://dummy_user:{_test_db_pass}@localhost:5433/dentiscan_test_db")

from app.api.v1 import radiographs as rads_mod  # noqa: E402
from app.core.config import Settings  # noqa: E402
from app.core.security import verify_bearer_token  # noqa: E402
from app.main import app  # noqa: E402


class _FakeResp:
    def __init__(self, status_code: int, payload):
        self.status_code = status_code
        self._payload = payload
        self.text = str(payload)

    def json(self):
        return self._payload


class _FakeHttp:
    def __init__(self, clinic_id: str, patient_id: str, rad_id: str, orig_filename: str = "demo_pano_nontest_01.jpg"):
        self.clinic_id = clinic_id
        self.patient_id = patient_id
        self.rad_id = rad_id
        self.orig_filename = orig_filename

    def __enter__(self):
        return self

    def __exit__(self, exc_type, exc, tb):
        return False

    def get(self, url: str, headers=None, params=None):
        if "/internal/professionals/by-user/" in url:
            return _FakeResp(200, {"id": str(uuid.uuid4())})
        if "/internal/clinics/by-professional/" in url:
            return _FakeResp(200, {"id": self.clinic_id, "name": "Clinica Cloud Research Demo"})
        if f"/internal/radiographs/{self.rad_id}" in url and "/analysis-runs" not in url:
            return _FakeResp(
                200,
                {
                    "id": self.rad_id,
                    "patient_id": self.patient_id,
                    "anonymized_filename": "anon_demo.png",
                    "original_filename": self.orig_filename,
                    "notes": "CLOUD_SYNTHETIC_DEMO",
                    "ai_status": "PENDING",
                },
            )
        if f"/internal/patients/{self.patient_id}" in url or f"/internal/clinics/{self.clinic_id}/patients/{self.patient_id}" in url:
            return _FakeResp(200, {"id": self.patient_id, "clinic_id": self.clinic_id})
        return _FakeResp(404, {"detail": "not found"})

    def post(self, url: str, headers=None, json=None, **kwargs):
        return _FakeResp(201, {"id": str(uuid.uuid4()), "payload": json or {}, "idempotent_reused": False})

    def patch(self, url: str, headers=None, params=None, json=None):
        return _FakeResp(200, {"ok": True})


class _DummyStorage:
    def read_bytes(self, bucket_dir: str, filename: str):
        return b"\x89PNG\r\n\x1a\n" + b"\x00" * 64

    def write_json(self, bucket_dir: str, filename: str, data: dict):
        return filename


def test_capability_route_order_and_client_param_cannot_enable_5ia() -> None:
    oas_paths = list(app.openapi()["paths"].keys())
    assert oas_paths.index("/api/v1/radiographs/research-5ia-capability") < oas_paths.index(
        "/api/v1/radiographs/{radiograph_id}"
    )

    client = TestClient(app)
    orig = rads_mod.settings
    try:
        rads_mod.settings = Settings(
            DATABASE_URL=os.environ["DATABASE_URL"],
            ENVIRONMENT="production",
            DENTISCAN_ENV="production",
            DENTISCAN_EXPERIMENTAL_5IA_QA_ENABLED=False,
            DENTISCAN_CLOUD_RESEARCH_5IA_ENABLED=False,
            INTERNAL_SERVICE_SECRET=os.environ.get("TEST_INTERNAL_SECRET", "placeholder_unit_secret_key"),
            _env_file=None,
        )
        dentist_id = str(uuid.uuid4())
        clinic_id = str(uuid.uuid4())
        patient_id = str(uuid.uuid4())
        rad_id = str(uuid.uuid4())
        app.dependency_overrides[verify_bearer_token] = lambda: {
            "sub": dentist_id,
            "role": "DENTIST",
            "email": "investigador@dentiscan-demo.invalid",
        }

        with patch("app.api.v1.radiographs.httpx.Client", side_effect=lambda *a, **kw: _FakeHttp(clinic_id, patient_id, rad_id)):
            cap = client.get("/api/v1/radiographs/research-5ia-capability")
            assert cap.status_code == 200
            assert cap.json()["authorized"] is False
            assert cap.json()["mode"] == "CLINICAL_PROTECTED_4_5"

            with patch("app.api.v1.radiographs.check_dentist_write_subscription"):
                res = client.post(
                    f"/api/v1/radiographs/{rad_id}/analyze",
                    params={"experimental_5ia_mode": "true"},
                )
                assert res.status_code == 403
    finally:
        app.dependency_overrides.clear()
        rads_mod.settings = orig


def test_cloud_research_5ia_strict_allowlist_non_test_and_hmac_context() -> None:
    client = TestClient(app)
    orig = rads_mod.settings
    clinic_ok = str(uuid.uuid4())
    clinic_other = str(uuid.uuid4())
    patient_id = str(uuid.uuid4())
    rad_id = str(uuid.uuid4())
    dentist_id = str(uuid.uuid4())
    try:
        rads_mod.settings = Settings(
            DATABASE_URL=os.environ["DATABASE_URL"],
            ENVIRONMENT="production",
            DENTISCAN_ENV="production",
            DENTISCAN_EXPERIMENTAL_5IA_QA_ENABLED=False,
            DENTISCAN_CLOUD_RESEARCH_5IA_ENABLED=True,
            CLOUD_RESEARCH_ALLOWED_USER_EMAILS="investigador@dentiscan-demo.invalid",
            CLOUD_RESEARCH_ALLOWED_CLINIC_IDS=clinic_ok,
            CLOUD_RESEARCH_REQUIRE_NON_TEST_DATA=True,
            INTERNAL_SERVICE_SECRET=os.environ.get("TEST_CLOUD_INTERNAL_SECRET", "placeholder_cloud_internal_secret"),
            _env_file=None,
        )

        # 1. Paciente rechazado -> authorized=false & 403
        app.dependency_overrides[verify_bearer_token] = lambda: {
            "sub": patient_id,
            "role": "PATIENT",
            "email": "investigador@dentiscan-demo.invalid",
        }
        assert client.get("/api/v1/radiographs/research-5ia-capability").json()["authorized"] is False
        assert client.post(f"/api/v1/radiographs/{rad_id}/analyze", params={"experimental_5ia_mode": "true"}).status_code == 403

        # 2. Odontologo NO en lista blanca -> 403 aunque flag=true
        app.dependency_overrides[verify_bearer_token] = lambda: {
            "sub": dentist_id,
            "role": "DENTIST",
            "email": "otro_dentista@clinica.pe",
        }
        with patch("app.api.v1.radiographs.httpx.Client", side_effect=lambda *a, **kw: _FakeHttp(clinic_ok, patient_id, rad_id)):
            assert client.get("/api/v1/radiographs/research-5ia-capability").json()["authorized"] is False
            with patch("app.api.v1.radiographs.check_dentist_write_subscription"):
                assert client.post(f"/api/v1/radiographs/{rad_id}/analyze", params={"experimental_5ia_mode": "true"}).status_code == 403

        # 3. Odontologo en lista blanca pero clinica distinta -> 403
        app.dependency_overrides[verify_bearer_token] = lambda: {
            "sub": dentist_id,
            "role": "DENTIST",
            "email": "investigador@dentiscan-demo.invalid",
        }
        with patch("app.api.v1.radiographs.httpx.Client", side_effect=lambda *a, **kw: _FakeHttp(clinic_other, patient_id, rad_id)):
            assert client.get("/api/v1/radiographs/research-5ia-capability").json()["authorized"] is False
            with patch("app.api.v1.radiographs.check_dentist_write_subscription"):
                assert client.post(f"/api/v1/radiographs/{rad_id}/analyze", params={"experimental_5ia_mode": "true"}).status_code == 403

        # 4. Archivo etiquetado Test reservado bloqueado -> 403
        with patch("app.api.v1.radiographs.httpx.Client", side_effect=lambda *a, **kw: _FakeHttp(clinic_ok, patient_id, rad_id, orig_filename="holdout_test_001.jpg")):
            with patch("app.api.v1.radiographs.check_dentist_write_subscription"):
                assert client.post(f"/api/v1/radiographs/{rad_id}/analyze", params={"experimental_5ia_mode": "true"}).status_code == 403

        # 5. Investigador + clinica + dato no-Test en produccion -> ejecuta con contexto HMAC firmado y preserva BLOCKED_PROVENANCE
        captured = {}

        def _fake_ai_call(**kwargs):
            captured["cloud_research_context"] = kwargs.get("cloud_research_context")
            verified = rads_mod.settings.verify_cloud_research_context_token(captured["cloud_research_context"])
            assert verified is not None
            assert verified["email"] == "investigador@dentiscan-demo.invalid"
            assert verified["clinic_id"] == clinic_ok
            assert verified["radiograph_id"] == rad_id
            return {
                "analysis_id": "ana_v11",
                "status": "PARTIAL",
                "active_models_operational": 4,
                "clinical_governance": {"severity_status": "BLOCKED_PROVENANCE"},
                "image_metadata": {"width": 100, "height": 100},
                "teeth": [],
                "caries_suspicions": [],
                "other_findings": [],
                "experimental_dual_roi_5ia": {
                    "scope": "CLOUD_RESEARCH_5IA_AUTHORIZED_NOT_FOR_CLINICAL_DIAGNOSIS",
                    "qa_only": False,
                    "cloud_research_only": True,
                    "policy_id": "DUAL_ROI_MAX_CONFIDENCE_SEVERITY_TIE_V1",
                    "lesion_dual_roi_decisions": [],
                },
            }

        with (
            patch("app.api.v1.radiographs.httpx.Client", side_effect=lambda *a, **kw: _FakeHttp(clinic_ok, patient_id, rad_id)),
            patch("app.api.v1.radiographs.check_dentist_write_subscription"),
            patch("app.api.v1.radiographs.get_storage_adapter", return_value=_DummyStorage()),
            patch("app.api.v1.radiographs._call_ai_inference_service", side_effect=_fake_ai_call),
        ):
            cap = client.get("/api/v1/radiographs/research-5ia-capability")
            assert cap.status_code == 200
            assert cap.json()["authorized"] is True
            assert cap.json()["mode"] == "CLOUD_RESEARCH_5IA"
            assert cap.json()["cloud_research_5ia"] is True

            ok_resp = client.post(f"/api/v1/radiographs/{rad_id}/analyze", params={"experimental_5ia_mode": "true"})
            assert ok_resp.status_code == 200
            body = ok_resp.json()
            assert body["clinical_governance"]["severity_status"] == "BLOCKED_PROVENANCE"
            assert body["experimental_dual_roi_5ia"]["cloud_research_only"] is True
            assert captured.get("cloud_research_context")
    finally:
        app.dependency_overrides.clear()
        rads_mod.settings = orig


if __name__ == "__main__":
    test_capability_route_order_and_client_param_cannot_enable_5ia()
    test_cloud_research_5ia_strict_allowlist_non_test_and_hmac_context()
    print("GATEWAY_CLOUD_RESEARCH_5IA_AUTH_TESTS_PASSED")
