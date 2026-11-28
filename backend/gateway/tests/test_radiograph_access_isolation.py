"""
Pruebas de aislamiento multi-clínica y por propietario para endpoints de detalle radiográfico en Gateway.
Cubre:
1. GET /api/v1/radiographs/{radiograph_id}
2. GET /api/v1/radiographs/{radiograph_id}/analysis (con archivo en storage y estado PENDING/NO_AI_ANALYSIS)
3. GET /api/v1/radiographs/{radiograph_id}/job-status
4. GET /api/v1/radiographs/{radiograph_id}/review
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

from app.core.security import verify_bearer_token  # noqa: E402
from app.main import app  # noqa: E402


class _FakeResp:
    def __init__(self, status_code: int, payload):
        self.status_code = status_code
        self._payload = payload
        self.text = str(payload)

    def json(self):
        return self._payload


class _FakeStorage:
    def __init__(self, analysis_payload: dict | None):
        self._analysis_payload = analysis_payload

    def read_json(self, bucket_dir: str, filename: str):
        if self._analysis_payload is not None and filename.endswith("_analysis.json"):
            return dict(self._analysis_payload)
        raise FileNotFoundError(filename)

    def list_keys(self, bucket_dir: str, suffix: str = ""):
        return []


def test_radiograph_endpoints_enforce_clinic_and_patient_ownership() -> None:
    clinic_a = str(uuid.uuid4())
    clinic_b = str(uuid.uuid4())
    patient_a = str(uuid.uuid4())
    patient_b = str(uuid.uuid4())
    patient_user_a = str(uuid.uuid4())
    patient_user_b = str(uuid.uuid4())
    rad_a = str(uuid.uuid4())

    class _FakeHttp:
        def __init__(self, caller_clinic: str, ai_status: str = "COMPLETED"):
            self.caller_clinic = caller_clinic
            self.ai_status = ai_status

        def __enter__(self):
            return self

        def __exit__(self, *args):
            return False

        def get(self, url: str, headers=None, params=None):
            if "/internal/professionals/by-user/" in url:
                return _FakeResp(200, {"id": "prof-1", "first_name": "Demo", "last_name": "Clinic"})
            if "/internal/clinics/by-professional/" in url:
                return _FakeResp(200, {"id": self.caller_clinic, "name": "Clínica Demo"})
            if f"/internal/radiographs/{rad_a}/professional-reviews/latest" in url:
                return _FakeResp(200, {"status": "COMPLETED", "clinical_notes": "Validado"})
            if f"/internal/radiographs/{rad_a}/analysis-runs" in url:
                return _FakeResp(404, {"detail": "not found"})
            if f"/internal/radiographs/{rad_a}" in url:
                return _FakeResp(
                    200,
                    {
                        "id": rad_a,
                        "patient_id": patient_a,
                        "clinic_id": clinic_a,
                        "image_url": "/api/v1/media/radiographs/anon_test.png",
                        "ai_status": self.ai_status,
                    },
                )
            if f"/internal/clinics/{clinic_a}/patients/{patient_a}" in url:
                return _FakeResp(200, {"id": patient_a, "clinic_id": clinic_a})
            if f"/internal/clinics/{clinic_b}/patients/{patient_a}" in url:
                return _FakeResp(403, {"detail": "forbidden"})
            if f"/internal/patients/{patient_a}" in url:
                return _FakeResp(200, {"id": patient_a, "clinic_id": clinic_a})
            if f"/internal/patients/by-user/{patient_user_a}" in url:
                return _FakeResp(200, {"id": patient_a, "clinic_id": clinic_a})
            if f"/internal/patients/by-user/{patient_user_b}" in url:
                return _FakeResp(200, {"id": patient_b, "clinic_id": clinic_b})
            return _FakeResp(404, {"detail": "not found"})

    sample_analysis = {
        "radiograph_id": rad_a,
        "patient_id": patient_a,
        "findings": [],
        "teeth": [],
        "caries": [],
    }
    client = TestClient(app)
    app.dependency_overrides.clear()

    try:
        # 1. Cross-clinic DENTIST blocked (403) on detail, analysis (stored & pending), job-status, and review
        app.dependency_overrides[verify_bearer_token] = lambda: {"sub": str(uuid.uuid4()), "role": "DENTIST"}
        with (
            patch("app.api.v1.radiographs.httpx.Client", side_effect=lambda *a, **kw: _FakeHttp(clinic_b)),
            patch("app.api.v1.radiographs.get_storage_adapter", return_value=_FakeStorage(sample_analysis)),
        ):
            assert client.get(f"/api/v1/radiographs/{rad_a}").status_code == 403
            assert client.get(f"/api/v1/radiographs/{rad_a}/analysis").status_code == 403
            assert client.get(f"/api/v1/radiographs/{rad_a}/job-status").status_code == 403
            assert client.get(f"/api/v1/radiographs/{rad_a}/review").status_code == 403

        with (
            patch("app.api.v1.radiographs.httpx.Client", side_effect=lambda *a, **kw: _FakeHttp(clinic_b, ai_status="PENDING")),
            patch("app.api.v1.radiographs.get_storage_adapter", return_value=_FakeStorage(None)),
        ):
            assert client.get(f"/api/v1/radiographs/{rad_a}/analysis").status_code == 403

        # 2. Other PATIENT blocked (403) on detail, analysis, and review
        app.dependency_overrides[verify_bearer_token] = lambda: {"sub": patient_user_b, "role": "PATIENT"}
        with (
            patch("app.api.v1.radiographs.httpx.Client", side_effect=lambda *a, **kw: _FakeHttp(clinic_b)),
            patch("app.api.v1.radiographs.get_storage_adapter", return_value=_FakeStorage(sample_analysis)),
        ):
            assert client.get(f"/api/v1/radiographs/{rad_a}").status_code == 403
            assert client.get(f"/api/v1/radiographs/{rad_a}/analysis").status_code == 403
            assert client.get(f"/api/v1/radiographs/{rad_a}/review").status_code == 403

        # 3. Same-clinic DENTIST authorized (200) on all 4 endpoints
        app.dependency_overrides[verify_bearer_token] = lambda: {"sub": str(uuid.uuid4()), "role": "DENTIST"}
        with (
            patch("app.api.v1.radiographs.httpx.Client", side_effect=lambda *a, **kw: _FakeHttp(clinic_a)),
            patch("app.api.v1.radiographs.get_storage_adapter", return_value=_FakeStorage(sample_analysis)),
        ):
            assert client.get(f"/api/v1/radiographs/{rad_a}").status_code == 200
            assert client.get(f"/api/v1/radiographs/{rad_a}/analysis").status_code == 200
            assert client.get(f"/api/v1/radiographs/{rad_a}/job-status").status_code == 200
            assert client.get(f"/api/v1/radiographs/{rad_a}/review").status_code == 200

        # 4. Owner PATIENT authorized (200) on detail, analysis, and review
        app.dependency_overrides[verify_bearer_token] = lambda: {"sub": patient_user_a, "role": "PATIENT"}
        with (
            patch("app.api.v1.radiographs.httpx.Client", side_effect=lambda *a, **kw: _FakeHttp(clinic_a)),
            patch("app.api.v1.radiographs.get_storage_adapter", return_value=_FakeStorage(sample_analysis)),
        ):
            assert client.get(f"/api/v1/radiographs/{rad_a}").status_code == 200
            assert client.get(f"/api/v1/radiographs/{rad_a}/analysis").status_code == 200
            assert client.get(f"/api/v1/radiographs/{rad_a}/review").status_code == 200
    finally:
        app.dependency_overrides.clear()
