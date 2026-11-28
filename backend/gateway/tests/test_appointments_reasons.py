"""
Pruebas de regresion para GET /api/v1/appointments/reasons (V8).
Verifica:
1. Que /api/v1/appointments/reasons no colisione con /api/v1/appointments/{appointment_id} (HTTP 422 resuelto).
2. Autorizacion estricta (rechaza sin token y rechaza rol PATIENT con HTTP 403).
3. Propagacion correcta de clinic_id y parametro query hacia clinic_service para DENTIST autenticado.
4. Conservacion intacta de /api/v1/appointments/{appointment_id}.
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

os.environ.setdefault("DATABASE_URL", f"postgresql+psycopg2://{'dummy_u'}:{'placeholder_p'}@localhost:5433/dentiscan_test_db")

from app.core.security import verify_bearer_token  # noqa: E402
from app.main import app  # noqa: E402


class _FakeResponse:
    def __init__(self, status_code: int, payload):
        self.status_code = status_code
        self._payload = payload
        self.text = str(payload)

    def json(self):
        return self._payload


class _FakeHttpxClient:
    def __init__(self, calls_log: list, clinic_id: str, appt_id: str):
        self.calls_log = calls_log
        self.clinic_id = clinic_id
        self.appt_id = appt_id

    def __enter__(self):
        return self

    def __exit__(self, exc_type, exc, tb):
        return False

    def get(self, url: str, headers=None, params=None):
        self.calls_log.append(("GET", url, params))
        if "/internal/professionals/by-user/" in url:
            return _FakeResponse(200, {"id": "prof-1111"})
        if "/internal/clinics/by-professional/" in url:
            return _FakeResponse(200, {"id": self.clinic_id})
        if url.endswith(f"/internal/clinics/{self.clinic_id}/appointment-reasons"):
            reasons = ["Evaluacion preventiva staging", "Primera consulta", "Limpieza dental"]
            q = (params or {}).get("query")
            if q:
                reasons = [r for r in reasons if q.lower() in r.lower()]
            return _FakeResponse(200, reasons)
        if url.endswith(f"/internal/clinics/{self.clinic_id}/appointments/{self.appt_id}"):
            return _FakeResponse(200, {"id": self.appt_id, "status": "PROGRAMADA"})
        return _FakeResponse(404, {"detail": "not found"})


def test_appointments_reasons_requires_authentication() -> None:
    app.dependency_overrides.clear()
    client = TestClient(app)
    resp = client.get("/api/v1/appointments/reasons")
    assert resp.status_code in (401, 403), f"Expected 401/403 without token, got {resp.status_code}: {resp.text}"


def test_appointments_reasons_rejects_patient_role() -> None:
    client = TestClient(app)
    app.dependency_overrides[verify_bearer_token] = lambda: {
        "sub": str(uuid.uuid4()),
        "role": "PATIENT",
    }
    try:
        resp = client.get("/api/v1/appointments/reasons")
        assert resp.status_code == 403, f"Expected 403 for PATIENT, got {resp.status_code}: {resp.text}"
    finally:
        app.dependency_overrides.clear()


def test_appointments_reasons_dentist_route_and_query_success() -> None:
    client = TestClient(app)
    clinic_id = str(uuid.uuid4())
    appt_id = str(uuid.uuid4())
    calls: list = []

    app.dependency_overrides[verify_bearer_token] = lambda: {
        "sub": str(uuid.uuid4()),
        "role": "DENTIST",
    }
    try:
        with patch(
            "app.api.v1.appointments.httpx.Client",
            side_effect=lambda *args, **kwargs: _FakeHttpxClient(calls, clinic_id, appt_id),
        ):
            r_all = client.get("/api/v1/appointments/reasons")
            assert r_all.status_code == 200, f"Expected 200, got {r_all.status_code}: {r_all.text}"
            assert "Evaluacion preventiva staging" in r_all.json()

            r_q = client.get("/api/v1/appointments/reasons", params={"query": "limpieza"})
            assert r_q.status_code == 200, f"Expected 200 with query, got {r_q.status_code}: {r_q.text}"
            assert r_q.json() == ["Limpieza dental"]

            r_id = client.get(f"/api/v1/appointments/{appt_id}")
            assert r_id.status_code == 200
            assert r_id.json()["id"] == appt_id

        assert any(
            url.endswith(f"/internal/clinics/{clinic_id}/appointment-reasons") and params == {"query": "limpieza"}
            for _, url, params in calls
        )
    finally:
        app.dependency_overrides.clear()


if __name__ == "__main__":
    test_appointments_reasons_requires_authentication()
    test_appointments_reasons_rejects_patient_role()
    test_appointments_reasons_dentist_route_and_query_success()
    print("GATEWAY_APPOINTMENTS_REASONS_TESTS_PASSED")

