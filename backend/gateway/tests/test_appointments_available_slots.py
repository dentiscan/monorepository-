"""
Pruebas de regresion para GET /api/v1/appointments/available-slots (V9).
Verifica:
1. Que /api/v1/appointments/available-slots no colisione con /api/v1/appointments/{appointment_id} (HTTP 422 resuelto).
2. Bloqueo estricto sin token (HTTP 401/403).
3. Propagacion de appointment_date, duration_minutes, exclude_appointment_id y limit hacia clinic_service
   para DENTIST y PATIENT vinculados.
4. Conservacion intacta de GET /api/v1/appointments/reasons y GET /api/v1/appointments/{appointment_id}.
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
    def __init__(self, calls_log: list, clinic_id: str, patient_id: str, appt_id: str):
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
        if url.endswith(f"/internal/clinics/{self.clinic_id}/available-slots"):
            return _FakeResponse(
                200,
                {
                    "appointment_date": (params or {}).get("appointment_date"),
                    "duration_minutes": int((params or {}).get("duration_minutes", 30)),
                    "is_closed": False,
                    "is_special": False,
                    "special_reason": None,
                    "available_slots": [
                        {
                            "start_time": "09:00",
                            "end_time": "09:15",
                            "duration_minutes": int((params or {}).get("duration_minutes", 30)),
                            "display": "09:00 - 09:15",
                        }
                    ],
                },
            )
        if url.endswith(f"/internal/clinics/{self.clinic_id}/appointment-reasons"):
            return _FakeResponse(200, ["Primera consulta"])
        if url.endswith(f"/internal/clinics/{self.clinic_id}/appointments/{self.appt_id}"):
            return _FakeResponse(200, {"id": self.appt_id, "patient_id": self.patient_id, "status": "PROGRAMADA"})
        return _FakeResponse(404, {"detail": "not found"})


def test_available_slots_requires_authentication() -> None:
    app.dependency_overrides.clear()
    client = TestClient(app)
    resp = client.get(
        "/api/v1/appointments/available-slots",
        params={"appointment_date": "2026-11-28", "duration_minutes": 15},
    )
    assert resp.status_code in (401, 403), f"Expected 401/403 without token, got {resp.status_code}: {resp.text}"


def test_available_slots_dentist_route_query_and_dynamic_sibling() -> None:
    client = TestClient(app)
    clinic_id = str(uuid.uuid4())
    patient_id = str(uuid.uuid4())
    appt_id = str(uuid.uuid4())
    excl_id = str(uuid.uuid4())
    calls: list = []

    app.dependency_overrides[verify_bearer_token] = lambda: {
        "sub": str(uuid.uuid4()),
        "role": "DENTIST",
    }
    try:
        with patch(
            "app.api.v1.appointments.httpx.Client",
            side_effect=lambda *args, **kwargs: _FakeHttpxClient(calls, clinic_id, patient_id, appt_id),
        ):
            r_slots = client.get(
                "/api/v1/appointments/available-slots",
                params={
                    "appointment_date": "2026-11-28",
                    "duration_minutes": 15,
                    "exclude_appointment_id": excl_id,
                    "limit": 8,
                },
            )
            assert r_slots.status_code == 200, f"Expected 200, got {r_slots.status_code}: {r_slots.text}"
            body = r_slots.json()
            assert body["appointment_date"] == "2026-11-28"
            assert body["duration_minutes"] == 15
            assert len(body["available_slots"]) == 1

            r_reasons = client.get("/api/v1/appointments/reasons")
            assert r_reasons.status_code == 200

            r_id = client.get(f"/api/v1/appointments/{appt_id}")
            assert r_id.status_code == 200
            assert r_id.json()["id"] == appt_id

        assert any(
            url.endswith(f"/internal/clinics/{clinic_id}/available-slots")
            and params == {
                "appointment_date": "2026-11-28",
                "duration_minutes": 15,
                "exclude_appointment_id": excl_id,
                "limit": 8,
            }
            for _, url, params in calls
        )
    finally:
        app.dependency_overrides.clear()


def test_available_slots_patient_route_success() -> None:
    client = TestClient(app)
    clinic_id = str(uuid.uuid4())
    patient_id = str(uuid.uuid4())
    appt_id = str(uuid.uuid4())
    calls: list = []

    app.dependency_overrides[verify_bearer_token] = lambda: {
        "sub": str(uuid.uuid4()),
        "role": "PATIENT",
    }
    try:
        with patch(
            "app.api.v1.appointments.httpx.Client",
            side_effect=lambda *args, **kwargs: _FakeHttpxClient(calls, clinic_id, patient_id, appt_id),
        ):
            r_slots = client.get(
                "/api/v1/appointments/available-slots",
                params={"appointment_date": "2026-11-29", "duration_minutes": 30},
            )
            assert r_slots.status_code == 200, f"Expected 200 for linked patient, got {r_slots.status_code}: {r_slots.text}"
            assert r_slots.json()["duration_minutes"] == 30
    finally:
        app.dependency_overrides.clear()


def test_appointments_static_routes_precede_dynamic() -> None:
    from app.api.v1.appointments import router as appointments_router

    router_paths = [f"/api/v1{r.path}" if not r.path.startswith("/api/v1") else r.path for r in appointments_router.routes if "/appointments" in getattr(r, "path", "")]
    dyn_idx = router_paths.index("/api/v1/appointments/{appointment_id}")
    reasons_idx = router_paths.index("/api/v1/appointments/reasons")
    slots_idx = router_paths.index("/api/v1/appointments/available-slots")
    busy_idx = router_paths.index("/api/v1/appointments/clinic-busy-slots")
    assert reasons_idx < dyn_idx, f"/appointments/reasons ({reasons_idx}) must precede dynamic route ({dyn_idx})"
    assert slots_idx < dyn_idx, f"/appointments/available-slots ({slots_idx}) must precede dynamic route ({dyn_idx})"
    assert busy_idx < dyn_idx, f"/appointments/clinic-busy-slots ({busy_idx}) must precede dynamic route ({dyn_idx})"

    oas_paths = [p for p in app.openapi()["paths"].keys() if "/appointments" in p]
    assert oas_paths.index("/api/v1/appointments/reasons") < oas_paths.index("/api/v1/appointments/{appointment_id}")
    assert oas_paths.index("/api/v1/appointments/available-slots") < oas_paths.index("/api/v1/appointments/{appointment_id}")
    assert oas_paths.index("/api/v1/appointments/clinic-busy-slots") < oas_paths.index("/api/v1/appointments/{appointment_id}")
    print("APPOINTMENTS_ROUTE_ORDER=" + "|".join(oas_paths))


if __name__ == "__main__":
    test_appointments_static_routes_precede_dynamic()
    test_available_slots_requires_authentication()
    test_available_slots_dentist_route_query_and_dynamic_sibling()
    test_available_slots_patient_route_success()
    print("GATEWAY_APPOINTMENTS_AVAILABLE_SLOTS_TESTS_PASSED")
