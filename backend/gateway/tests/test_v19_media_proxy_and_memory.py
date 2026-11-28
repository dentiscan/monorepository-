import asyncio
import io
import os
import sys
import tracemalloc
import uuid
from pathlib import Path
from types import SimpleNamespace

import pytest
from fastapi import HTTPException
from fastapi.testclient import TestClient
from PIL import Image

GATEWAY_ROOT = Path(__file__).resolve().parents[1]
if str(GATEWAY_ROOT) not in sys.path:
    sys.path.insert(0, str(GATEWAY_ROOT))

os.environ.setdefault("DATABASE_URL", "sqlite:///:memory:")
os.environ.setdefault("INTERNAL_SERVICE_SECRET", "v19-unit-test-internal-secret-key")
os.environ.setdefault("JWT_SECRET_KEY", "v19-unit-test-jwt-signing-key-32b")

from app.api.v1 import intraoral as intraoral_api  # noqa: E402
from app.api.v1 import radiographs as radiographs_api  # noqa: E402
from app.core.config import settings  # noqa: E402
from app.core.security import verify_bearer_token_optional  # noqa: E402
from app.main import app  # noqa: E402


CLINIC_A_ID = str(uuid.uuid4())
CLINIC_B_ID = str(uuid.uuid4())
PROF_A_ID = str(uuid.uuid4())
PROF_B_ID = str(uuid.uuid4())
DENTIST_A_USER = str(uuid.uuid4())
DENTIST_B_USER = str(uuid.uuid4())

PATIENT_1_PROFILE = str(uuid.uuid4())
PATIENT_1_USER = str(uuid.uuid4())
PATIENT_2_PROFILE = str(uuid.uuid4())
PATIENT_2_USER = str(uuid.uuid4())

RAD_A_ID = str(uuid.uuid4())
RAD_A_FILENAME = "anon_rad_v19_clinic_a.png"
INTRA_A_ID = str(uuid.uuid4())
INTRA_A_FILENAME = "anon_intra_v19_clinic_a.png"


class _FakeResp:
    def __init__(self, status_code: int, payload):
        self.status_code = status_code
        self._payload = payload
        self.text = str(payload)

    def json(self):
        return self._payload


class _FakeHttpClient:
    def __init__(self, *args, **kwargs):
        pass

    def __enter__(self):
        return self

    def __exit__(self, exc_type, exc, tb):
        return False

    def get(self, url: str, headers=None, params=None):
        if f"/internal/professionals/by-user/{DENTIST_A_USER}" in url:
            return _FakeResp(200, {"id": PROF_A_ID})
        if f"/internal/professionals/by-user/{DENTIST_B_USER}" in url:
            return _FakeResp(200, {"id": PROF_B_ID})
        if f"/internal/clinics/by-professional/{PROF_A_ID}" in url:
            return _FakeResp(200, {"id": CLINIC_A_ID, "name": "Clinic A"})
        if f"/internal/clinics/by-professional/{PROF_B_ID}" in url:
            return _FakeResp(200, {"id": CLINIC_B_ID, "name": "Clinic B"})

        if f"/internal/patients/by-user/{PATIENT_1_USER}" in url or f"/internal/patients/{PATIENT_1_PROFILE}" in url:
            return _FakeResp(200, {"id": PATIENT_1_PROFILE, "user_id": PATIENT_1_USER, "clinic_id": CLINIC_A_ID})
        if f"/internal/patients/by-user/{PATIENT_2_USER}" in url or f"/internal/patients/{PATIENT_2_PROFILE}" in url:
            return _FakeResp(200, {"id": PATIENT_2_PROFILE, "user_id": PATIENT_2_USER, "clinic_id": CLINIC_A_ID})

        if f"/internal/radiographs/by-filename/{RAD_A_FILENAME}" in url:
            return _FakeResp(
                200,
                {
                    "id": RAD_A_ID,
                    "clinic_id": CLINIC_A_ID,
                    "patient_id": PATIENT_1_PROFILE,
                    "linked_patient_ids": [PATIENT_1_PROFILE, PATIENT_1_USER],
                    "status": "UPLOADED",
                },
            )
        if f"/internal/radiographs/{RAD_A_ID}" in url:
            return _FakeResp(
                200,
                {
                    "id": RAD_A_ID,
                    "clinic_id": CLINIC_A_ID,
                    "patient_id": PATIENT_1_PROFILE,
                },
            )
        if f"/internal/clinical-events/by-media-filename/{INTRA_A_FILENAME}" in url:
            return _FakeResp(
                200,
                {
                    "id": INTRA_A_ID,
                    "clinic_id": CLINIC_A_ID,
                    "patient_id": PATIENT_1_PROFILE,
                    "linked_patient_ids": [PATIENT_1_PROFILE, PATIENT_1_USER],
                },
            )
        return _FakeResp(404, {"detail": "Not found"})


class _FakeStorage:
    def read_bytes(self, category: str, filename: str):
        if (category == "radiographs" and filename == RAD_A_FILENAME) or (
            category == "intraoral" and filename == INTRA_A_FILENAME
        ):
            return b"\x89PNG\r\n\x1a\nfakepngbytes"
        return None


def _make_sample_jpeg_with_exif(width: int = 2129, height: int = 2838) -> bytes:
    img = Image.new("RGB", (width, height), color=(112, 134, 156))
    exif = Image.Exif()
    exif[0x010F] = "Apple Test Camera"
    exif[0x013B] = "Juan Perez Sensitive Patient"
    buf = io.BytesIO()
    img.save(buf, format="JPEG", quality=85, exif=exif)
    img.close()
    return buf.getvalue()


def test_media_proxy_enforces_auth_and_strict_clinic_patient_ownership(monkeypatch):
    monkeypatch.setattr(settings, "MEDIA_REQUIRE_AUTH", True)
    monkeypatch.setattr(radiographs_api.httpx, "Client", _FakeHttpClient)
    monkeypatch.setattr(intraoral_api.httpx, "Client", _FakeHttpClient)
    monkeypatch.setattr(radiographs_api, "get_storage_adapter", lambda: _FakeStorage())
    monkeypatch.setattr(intraoral_api, "get_storage_adapter", lambda: _FakeStorage())

    caller_holder = {"payload": None}
    app.dependency_overrides[verify_bearer_token_optional] = lambda: caller_holder["payload"]
    client = TestClient(app)

    try:
        # 1. Unauthenticated caller -> 401
        caller_holder["payload"] = None
        assert client.get(f"/api/v1/media/radiographs/{RAD_A_FILENAME}").status_code == 401
        assert client.get(f"/api/v1/media/intraoral/{INTRA_A_FILENAME}").status_code == 401

        # 2. Dentist A (owner clinic) -> 200 OK
        caller_holder["payload"] = {"sub": DENTIST_A_USER, "role": "DENTIST"}
        r_ok = client.get(f"/api/v1/media/radiographs/{RAD_A_FILENAME}")
        assert r_ok.status_code == 200
        assert r_ok.content.startswith(b"\x89PNG")
        i_ok = client.get(f"/api/v1/media/intraoral/{INTRA_A_FILENAME}")
        assert i_ok.status_code == 200
        assert i_ok.content.startswith(b"\x89PNG")

        # 3. Dentist B (other clinic) -> 403 Forbidden
        caller_holder["payload"] = {"sub": DENTIST_B_USER, "role": "DENTIST"}
        assert client.get(f"/api/v1/media/radiographs/{RAD_A_FILENAME}").status_code == 403
        assert client.get(f"/api/v1/media/intraoral/{INTRA_A_FILENAME}").status_code == 403

        # 4. Patient 2 (wrong patient, even in same clinic!) -> 403 Forbidden
        caller_holder["payload"] = {"sub": PATIENT_2_USER, "role": "PATIENT"}
        assert client.get(f"/api/v1/media/radiographs/{RAD_A_FILENAME}").status_code == 403
        assert client.get(f"/api/v1/media/intraoral/{INTRA_A_FILENAME}").status_code == 403

        # 5. Patient 1 (owner via users.id != patient_profiles.id) -> 200 OK
        caller_holder["payload"] = {"sub": PATIENT_1_USER, "role": "PATIENT"}
        assert client.get(f"/api/v1/media/radiographs/{RAD_A_FILENAME}").status_code == 200
        assert client.get(f"/api/v1/media/intraoral/{INTRA_A_FILENAME}").status_code == 200

        # 6. Unknown filename -> 404 Not Found (does not leak existence or bypass)
        assert client.get("/api/v1/media/radiographs/nonexistent_v19.png").status_code == 404
        assert client.get("/api/v1/media/intraoral/nonexistent_v19.png").status_code == 404
    finally:
        app.dependency_overrides.clear()


def test_large_image_anonymization_avoids_tuple_memory_spike_and_strips_exif():
    raw_jpg = _make_sample_jpeg_with_exif(2129, 2838)

    tracemalloc.start()
    tracemalloc.reset_peak()
    clean_rad, rad_name, meta = radiographs_api._anonymize_image_bytes(raw_jpg, "large_pano.jpg")
    _, rad_peak_bytes = tracemalloc.get_traced_memory()
    tracemalloc.stop()

    assert rad_name.startswith("anon_rad_") and rad_name.endswith(".png")
    assert meta["dimensions"] == [2129, 2838]
    assert clean_rad.startswith(b"\x89PNG")
    # Previously list(img.getdata()) consumed ~435+ MB Python heap on 2129x2838; must stay < 64 MB
    assert rad_peak_bytes < 64 * 1024 * 1024, f"Unexpected radiograph heap peak: {rad_peak_bytes / (1024 * 1024):.1f} MB"

    with Image.open(io.BytesIO(clean_rad)) as out_im:
        assert out_im.size == (2129, 2838)
        assert len(out_im.getexif()) == 0
        assert b"Sensitive Patient" not in clean_rad
        assert b"Apple Test Camera" not in clean_rad

    tracemalloc.start()
    tracemalloc.reset_peak()
    clean_intra, intra_name = intraoral_api._anonymize_intraoral_bytes(raw_jpg, "large_intra.jpg")
    _, intra_peak_bytes = tracemalloc.get_traced_memory()
    tracemalloc.stop()

    assert intra_name.startswith("anon_intra_") and intra_name.endswith(".png")
    assert clean_intra.startswith(b"\x89PNG")
    assert intra_peak_bytes < 64 * 1024 * 1024, f"Unexpected intraoral heap peak: {intra_peak_bytes / (1024 * 1024):.1f} MB"

    with Image.open(io.BytesIO(clean_intra)) as out_im2:
        assert out_im2.size == (2129, 2838)
        assert len(out_im2.getexif()) == 0


def test_bounded_upload_reader_rejects_oversized_payload_early():
    class _ChunkedUpload:
        def __init__(self, chunk: bytes, count: int):
            self._chunk = chunk
            self._count = count
            self.reads = 0

        async def read(self, n: int = -1):
            if self.reads >= self._count:
                return b""
            self.reads += 1
            return self._chunk

    oversized = _ChunkedUpload(b"x" * (1024 * 1024), 25)  # 25 MB > 20 MB MAX_FILE_SIZE
    with pytest.raises(HTTPException) as exc:
        asyncio.run(radiographs_api._read_upload_bounded(oversized, radiographs_api.MAX_FILE_SIZE))
    assert exc.value.status_code == 413
    # Stopped as soon as threshold crossed instead of buffering all 25 chunks
    assert oversized.reads == 21
