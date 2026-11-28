"""
Pruebas de regresion para GET /api/v1/appointments/clinic-busy-slots (V10).
Verifica:
1. Bloqueo estricto sin token (HTTP 401/403) y rol no autorizado (HTTP 403).
2. Validacion de rango de fechas (end_date < start_date -> HTTP 400).
3. Orden estatico antes de /api/v1/appointments/{appointment_id}.
4. Flujo exitoso para PATIENT vinculado y DENTIST propagando start_date y end_date
   sin exponer informacion privada de pacientes ni colisionar con {appointment_id}.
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
    def __init__(
        self,
        calls_log: list,
        clinic_id: str | None,
        patient_id: str,
        appt_id: str,
    ):
        self.calls_log = calls_log
        self.clinic_id = clinic_id
        self.patient_id = patient_id
        self.appt_id = appt_id

    def __enter__(self):
        return self

    def __exit__(self, exc_type, exc, tb):
        return False

    def get(self, url: str, headers=None, params=None):
        self.calls_log.append(("GET", url, params))
        if "/internal/professionals/by-user/" in url:
            return _FakeResponse(200, {"id": "prof-9001"})
        if "/internal/clinics/by-professional/" in url:
            return _FakeResponse(200, {"id": self.clinic_id})
        if "/internal/patients/by-user/" in url:
            return _FakeResponse(200, {"id": self.patient_id, "clinic_id": self.clinic_id})
        if self.clinic_id and url.endswith(f"/internal/clinics/{self.clinic_id}/busy-slots"):
            return _FakeResponse(
                200,
                [
                    {
                        "appointment_date": (params or {}).get("start_date"),
                        "start_time": "09:00:00",
                        "end_time": "09:30:00",
                    }
                ],
            )
        if self.clinic_id and url.endswith(f"/internal/clinics/{self.clinic_id}/appointments/{self.appt_id}"):
            return _FakeResponse(200, {"id": self.appt_id, "patient_id": self.patient_id})
        return _FakeResponse(404, {"detail": "not found"})


def test_clinic_busy_slots_requires_auth() -> None:
    app.dependency_overrides.clear()
    client = TestClient(app)
    resp = client.get(
        "/api/v1/appointments/clinic-busy-slots",
        params={"start_date": "2026-11-28", "end_date": "2026-11-30"},
    )
    assert resp.status_code in (401, 403), f"Expected 401/403 without token, got {resp.status_code}"


def test_clinic_busy_slots_rejects_unauthorized_role_and_invalid_dates() -> None:
    client = TestClient(app)
    try:
        app.dependency_overrides[verify_bearer_token] = lambda: {
            "sub": str(uuid.uuid4()),
            "role": "ADMIN",
        }
        r_role = client.get(
            "/api/v1/appointments/clinic-busy-slots",
            params={"start_date": "2026-11-28", "end_date": "2026-11-30"},
        )
        assert r_role.status_code == 403, f"Expected 403 for ADMIN, got {r_role.status_code}"

        app.dependency_overrides[verify_bearer_token] = lambda: {
            "sub": str(uuid.uuid4()),
            "role": "PATIENT",
        }
        r_dates = client.get(
            "/api/v1/appointments/clinic-busy-slots",
            params={"start_date": "2026-11-30", "end_date": "2026-11-28"},
        )
        assert r_dates.status_code == 400, f"Expected 400 for inverted date range, got {r_dates.status_code}"
    finally:
        app.dependency_overrides.clear()


def test_clinic_busy_slots_unlinked_patient_returns_404() -> None:
    client = TestClient(app)
    calls: list = []
    app.dependency_overrides[verify_bearer_token] = lambda: {
        "sub": str(uuid.uuid4()),
        "role": "PATIENT",
    }
    try:
        with patch(
            "app.api.v1.appointments.httpx.Client",
            side_effect=lambda *args, **kwargs: _FakeHttpxClient(calls, None, str(uuid.uuid4()), str(uuid.uuid4())),
        ):
            resp = client.get(
                "/api/v1/appointments/clinic-busy-slots",
                params={"start_date": "2026-11-28", "end_date": "2026-11-30"},
            )
            assert resp.status_code == 404, f"Expected 404 for unlinked patient, got {resp.status_code}"
    finally:
        app.dependency_overrides.clear()


def test_clinic_busy_slots_patient_and_dentist_success() -> None:
    client = TestClient(app)
    clinic_id = str(uuid.uuid4())
    patient_id = str(uuid.uuid4())
    appt_id = str(uuid.uuid4())
    calls: list = []

    try:
        for role in ("PATIENT", "DENTIST"):
            calls.clear()
            app.dependency_overrides[verify_bearer_token] = lambda r=role: {
                "sub": str(uuid.uuid4()),
                "role": r,
            }
            with patch(
                "app.api.v1.appointments.httpx.Client",
                side_effect=lambda *args, **kwargs: _FakeHttpxClient(calls, clinic_id, patient_id, appt_id),
            ):
                resp = client.get(
                    "/api/v1/appointments/clinic-busy-slots",
                    params={"start_date": "2026-11-28", "end_date": "2026-11-30"},
                )
                assert resp.status_code == 200, f"Expected 200 for {role}, got {resp.status_code}: {resp.text}"
                payload = resp.json()
                assert isinstance(payload, list) and len(payload) == 1
                assert set(payload[0].keys()) == {"appointment_date", "start_time", "end_time"}
                assert any(
                    url.endswith(f"/internal/clinics/{clinic_id}/busy-slots")
                    and params == {"start_date": "2026-11-28", "end_date": "2026-11-30"}
                    for _, url, params in calls
                )
    finally:
        app.dependency_overrides.clear()


def test_clinic_busy_slots_precedes_dynamic_appointment_id() -> None:
    from app.api.v1.appointments import router as appointments_router

    router_paths = [
        f"/api/v1{r.path}" if not r.path.startswith("/api/v1") else r.path
        for r in appointments_router.routes
        if "/appointments" in getattr(r, "path", "")
    ]
    assert router_paths.index("/api/v1/appointments/clinic-busy-slots") < router_paths.index(
        "/api/v1/appointments/{appointment_id}"
    )
    oas_paths = list(app.openapi()["paths"].keys())
    assert oas_paths.index("/api/v1/appointments/clinic-busy-slots") < oas_paths.index(
        "/api/v1/appointments/{appointment_id}"
    )


if __name__ == "__main__":
    test_clinic_busy_slots_precedes_dynamic_appointment_id()
    test_clinic_busy_slots_requires_auth()
    test_clinic_busy_slots_rejects_unauthorized_role_and_invalid_dates()
    test_clinic_busy_slots_unlinked_patient_returns_404()
    test_clinic_busy_slots_patient_and_dentist_success()
    print("GATEWAY_APPOINTMENTS_CLINIC_BUSY_SLOTS_TESTS_PASSED")
