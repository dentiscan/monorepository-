"""
Pruebas de contrato local + S3 emulado (AWS S3 privado) para DentiScan Gateway (V10).
Nota explicita: estas pruebas validan el cliente real boto3 contra un servidor HTTP S3
emulado local (http://127.0.0.1:<puerto>) y mocks de FastAPI; no contra un bucket AWS vivo.
"""

from __future__ import annotations

import hashlib
import http.server
import json
import os
import sys
import tempfile
import threading
import urllib.parse
import uuid
import xml.etree.ElementTree as ET
from pathlib import Path
from unittest.mock import patch

import boto3
from fastapi.testclient import TestClient

GATEWAY_ROOT = Path(__file__).resolve().parents[1]
if str(GATEWAY_ROOT) not in sys.path:
    sys.path.insert(0, str(GATEWAY_ROOT))

os.environ.setdefault("DATABASE_URL", f"postgresql+psycopg2://{'dummy_u'}:{'placeholder_p'}@localhost:5433/dentiscan_test_db")

from app.core.config import settings  # noqa: E402
from app.core.security import verify_bearer_token, verify_bearer_token_optional  # noqa: E402
from app.core.storage import (  # noqa: E402
    StorageAdapter,
    StorageIntegrityError,
    StorageSecurityError,
    reset_storage_adapter,
)
from app.main import app  # noqa: E402


class _InMemoryS3State:
    def __init__(self) -> None:
        self.objects: dict[tuple[str, str], dict] = {}
        self.puts_log: list[dict] = []


def _start_emulated_s3_server(state: _InMemoryS3State):
    class Handler(http.server.BaseHTTPRequestHandler):
        def log_message(self, format, *args):
            return

        def _parse_bucket_key(self):
            parsed = urllib.parse.urlparse(self.path)
            parts = [p for p in parsed.path.split("/") if p]
            bucket = parts[0] if parts else ""
            key = "/".join(parts[1:]) if len(parts) > 1 else ""
            return bucket, urllib.parse.unquote(key), urllib.parse.parse_qs(parsed.query, keep_blank_values=True)

        def do_PUT(self):
            bucket, key, _ = self._parse_bucket_key()
            length = int(self.headers.get("Content-Length", "0"))
            body = self.rfile.read(length)
            acl = self.headers.get("x-amz-acl")
            sse = self.headers.get("x-amz-server-side-encryption", "")
            sha_meta = self.headers.get("x-amz-meta-sha256", "")
            meta = {
                k[len("x-amz-meta-"):].lower(): v
                for k, v in self.headers.items()
                if k.lower().startswith("x-amz-meta-")
            }
            state.puts_log.append(
                {
                    "bucket": bucket,
                    "key": key,
                    "acl": acl,
                    "sse": sse,
                    "meta_sha256": sha_meta,
                }
            )
            etag = hashlib.md5(body).hexdigest()
            state.objects[(bucket, key)] = {
                "body": body,
                "content_type": self.headers.get("Content-Type", "application/octet-stream"),
                "meta": meta,
                "sse": sse,
                "etag": etag,
            }
            self.send_response(200)
            self.send_header("ETag", f'"{etag}"')
            if sse:
                self.send_header("x-amz-server-side-encryption", sse)
            self.end_headers()

        def do_HEAD(self):
            bucket, key, _ = self._parse_bucket_key()
            obj = state.objects.get((bucket, key))
            if not obj:
                self.send_response(404)
                self.end_headers()
                return
            self.send_response(200)
            self.send_header("Content-Length", str(len(obj["body"])))
            self.send_header("Content-Type", obj["content_type"])
            for mk, mv in obj["meta"].items():
                self.send_header(f"x-amz-meta-{mk}", mv)
            self.end_headers()

        def do_GET(self):
            bucket, key, qs = self._parse_bucket_key()
            if "publicAccessBlock" in qs:
                xml_body = (
                    '<PublicAccessBlockConfiguration xmlns="http://s3.amazonaws.com/doc/2006-03-01/">'
                    "<BlockPublicAcls>true</BlockPublicAcls>"
                    "<IgnorePublicAcls>true</IgnorePublicAcls>"
                    "<BlockPublicPolicy>true</BlockPublicPolicy>"
                    "<RestrictPublicBuckets>true</RestrictPublicBuckets>"
                    "</PublicAccessBlockConfiguration>"
                ).encode("utf-8")
                self.send_response(200)
                self.send_header("Content-Type", "application/xml")
                self.send_header("Content-Length", str(len(xml_body)))
                self.end_headers()
                self.wfile.write(xml_body)
                return

            if "encryption" in qs:
                xml_body = (
                    '<ServerSideEncryptionConfiguration xmlns="http://s3.amazonaws.com/doc/2006-03-01/">'
                    "<Rule><ApplyServerSideEncryptionByDefault><SSEAlgorithm>AES256</SSEAlgorithm>"
                    "</ApplyServerSideEncryptionByDefault></Rule></ServerSideEncryptionConfiguration>"
                ).encode("utf-8")
                self.send_response(200)
                self.send_header("Content-Type", "application/xml")
                self.send_header("Content-Length", str(len(xml_body)))
                self.end_headers()
                self.wfile.write(xml_body)
                return

            if not key and "list-type" in qs:
                prefix = qs.get("prefix", [""])[0]
                root = ET.Element("ListBucketResult", xmlns="http://s3.amazonaws.com/doc/2006-03-01/")
                ET.SubElement(root, "Name").text = bucket
                ET.SubElement(root, "IsTruncated").text = "false"
                for (b, k), obj in sorted(state.objects.items()):
                    if b == bucket and k.startswith(prefix):
                        c = ET.SubElement(root, "Contents")
                        ET.SubElement(c, "Key").text = k
                        ET.SubElement(c, "Size").text = str(len(obj["body"]))
                xml_body = ET.tostring(root, encoding="utf-8")
                self.send_response(200)
                self.send_header("Content-Type", "application/xml")
                self.send_header("Content-Length", str(len(xml_body)))
                self.end_headers()
                self.wfile.write(xml_body)
                return

            obj = state.objects.get((bucket, key))
            if not obj:
                err_xml = (
                    "<Error><Code>NoSuchKey</Code><Message>The specified key does not exist.</Message></Error>"
                ).encode("utf-8")
                self.send_response(404)
                self.send_header("Content-Type", "application/xml")
                self.send_header("Content-Length", str(len(err_xml)))
                self.end_headers()
                self.wfile.write(err_xml)
                return

            self.send_response(200)
            self.send_header("Content-Type", obj["content_type"])
            self.send_header("Content-Length", str(len(obj["body"])))
            for mk, mv in obj["meta"].items():
                self.send_header(f"x-amz-meta-{mk}", mv)
            self.end_headers()
            self.wfile.write(obj["body"])

        def do_DELETE(self):
            bucket, key, _ = self._parse_bucket_key()
            state.objects.pop((bucket, key), None)
            self.send_response(204)
            self.end_headers()

    srv = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Handler)
    t = threading.Thread(target=srv.serve_forever, daemon=True)
    t.start()
    return srv, t


def test_local_storage_roundtrip_and_path_traversal() -> None:
    with tempfile.TemporaryDirectory() as tmpdir:
        adapter = StorageAdapter(backend="local", local_root=tmpdir)
        sample = b"\x89PNG\r\n\x1a\n" + b"dentiscan-local-test"
        meta = adapter.save_bytes("radiographs", "anon_rad_test.png", sample, content_type="image/png")
        assert meta.backend == "local"
        assert meta.sha256 == hashlib.sha256(sample).hexdigest()
        assert adapter.exists("radiographs", "anon_rad_test.png")
        assert adapter.read_bytes("radiographs", "anon_rad_test.png", expected_sha256=meta.sha256) == sample
        assert "anon_rad_test.png" in adapter.list_keys("radiographs", suffix=".png")

        for bad_key in ("../secret.txt", "sub/file.png", "a\\b.png", "bad\x00.png", ""):
            try:
                adapter.read_bytes("radiographs", bad_key)
                raise AssertionError(f"Expected StorageSecurityError for {bad_key!r}")
            except StorageSecurityError:
                pass


def test_emulated_s3_roundtrip_sse_integrity_and_presigned() -> None:
    state = _InMemoryS3State()
    srv, _ = _start_emulated_s3_server(state)
    endpoint = f"http://127.0.0.1:{srv.server_address[1]}"
    try:
        from botocore.config import Config

        s3_client = boto3.client(
            "s3",
            endpoint_url=endpoint,
            region_name="us-east-1",
            aws_access_key_id="emulated-key",
            aws_secret_access_key="emulated-secret",
            config=Config(signature_version="s3v4", s3={"addressing_style": "path"}),
        )
        adapter = StorageAdapter(
            backend="s3",
            bucket="dentiscan-private-demo",
            prefix="prod-demo",
            region="us-east-1",
            sse_mode="AES256",
            presigned_ttl_seconds=120,
            s3_client=s3_client,
        )

        png_bytes = b"\x89PNG\r\n\x1a\n" + b"panoramic-s3-payload"
        meta = adapter.save_bytes("radiographs", "anon_s3_01.png", png_bytes, content_type="image/png")
        assert meta.full_location == "s3://dentiscan-private-demo/prod-demo/radiographs/anon_s3_01.png"
        assert state.puts_log[-1]["acl"] is None, "Must never set public ACL"
        assert state.puts_log[-1]["sse"] == "AES256", "Must enforce SSE encryption"
        assert state.puts_log[-1]["meta_sha256"] == hashlib.sha256(png_bytes).hexdigest()

        loaded = adapter.read_bytes("radiographs", "anon_s3_01.png")
        assert loaded == png_bytes
        assert adapter.exists("radiographs", "anon_s3_01.png") is True
        assert "anon_s3_01.png" in adapter.list_keys("radiographs", suffix=".png")

        sec = adapter.audit_s3_bucket_security()
        assert sec["public_access_blocked"] is True
        assert sec["encryption_enabled"] is True

        url = adapter.generate_presigned_get_url("radiographs", "anon_s3_01.png", expires_in=5000)
        parsed = urllib.parse.urlparse(url)
        qs = urllib.parse.parse_qs(parsed.query)
        assert "X-Amz-Signature" in qs
        assert int(qs["X-Amz-Expires"][0]) == 900, "TTL must clamp at <= 900s"

        # Tampering detection on S3 object body vs stored SHA-256 metadata
        state.objects[("dentiscan-private-demo", "prod-demo/radiographs/anon_s3_01.png")]["body"] = b"corrupted"
        try:
            adapter.read_bytes("radiographs", "anon_s3_01.png")
            raise AssertionError("Expected StorageIntegrityError after tampering")
        except StorageIntegrityError:
            pass

        assert adapter.delete_object("radiographs", "anon_s3_01.png") is True
        assert adapter.exists("radiographs", "anon_s3_01.png") is False
    finally:
        srv.shutdown()


def test_gateway_media_auth_and_presigned_clinic_ownership() -> None:
    state = _InMemoryS3State()
    srv, _ = _start_emulated_s3_server(state)
    endpoint = f"http://127.0.0.1:{srv.server_address[1]}"

    clinic_a = str(uuid.uuid4())
    clinic_b = str(uuid.uuid4())
    patient_a = str(uuid.uuid4())
    patient_user_a = str(uuid.uuid4())
    rad_a = str(uuid.uuid4())

    class _FakeResp:
        def __init__(self, code: int, body):
            self.status_code = code
            self._body = body
            self.text = json.dumps(body)

        def json(self):
            return self._body

    class _FakeHttp:
        def __init__(self, caller_clinic: str):
            self.caller_clinic = caller_clinic

        def __enter__(self):
            return self

        def __exit__(self, *args):
            return False

        def get(self, url: str, headers=None, params=None):
            if f"/internal/radiographs/by-filename/anon_owned_a.png" in url:
                return _FakeResp(
                    200,
                    {
                        "id": rad_a,
                        "patient_id": patient_a,
                        "clinic_id": clinic_a,
                        "linked_patient_ids": [patient_a, patient_user_a],
                    },
                )
            if f"/internal/radiographs/{rad_a}" in url:
                return _FakeResp(
                    200,
                    {
                        "id": rad_a,
                        "patient_id": patient_a,
                        "clinic_id": clinic_a,
                        "anonymized_filename": "anon_owned_a.png",
                    },
                )
            if "/internal/professionals/by-user/" in url:
                return _FakeResp(200, {"id": "prof-1"})
            if "/internal/clinics/by-professional/" in url:
                return _FakeResp(200, {"id": self.caller_clinic, "name": "Clínica Test"})
            if f"/internal/patients/{patient_a}" in url:
                return _FakeResp(200, {"id": patient_a, "user_id": patient_user_a, "clinic_id": clinic_a})
            if f"/internal/patients/by-user/{patient_user_a}" in url:
                return _FakeResp(200, {"id": patient_a, "user_id": patient_user_a, "clinic_id": clinic_a})
            return _FakeResp(404, {"detail": "not found"})

    orig = {
        "STORAGE_BACKEND": settings.STORAGE_BACKEND,
        "S3_BUCKET": settings.S3_BUCKET,
        "S3_PREFIX": settings.S3_PREFIX,
        "S3_ENDPOINT_URL": settings.S3_ENDPOINT_URL,
        "MEDIA_REQUIRE_AUTH": settings.MEDIA_REQUIRE_AUTH,
    }
    prev_key = os.environ.get("AWS_ACCESS_KEY_ID")
    prev_sec = os.environ.get("AWS_SECRET_ACCESS_KEY")
    os.environ["AWS_ACCESS_KEY_ID"] = "emulated-key"
    os.environ["AWS_SECRET_ACCESS_KEY"] = "emulated-secret"

    try:
        settings.STORAGE_BACKEND = "s3"
        settings.S3_BUCKET = "dentiscan-private-demo"
        settings.S3_PREFIX = "cloud"
        settings.S3_ENDPOINT_URL = endpoint
        settings.MEDIA_REQUIRE_AUTH = True
        reset_storage_adapter()

        # Upload sample object to S3
        from app.core.storage import get_storage_adapter

        payload = b"\x89PNG\r\n\x1a\n" + b"owned-radiograph"
        get_storage_adapter().save_bytes("radiographs", "anon_owned_a.png", payload, content_type="image/png")

        client = TestClient(app)
        app.dependency_overrides.clear()

        # 1. Unauthenticated /media download must fail when MEDIA_REQUIRE_AUTH=True
        r_unauth = client.get("/api/v1/media/radiographs/anon_owned_a.png")
        assert r_unauth.status_code == 401, f"Expected 401 unauthenticated, got {r_unauth.status_code}"

        # 2. Cross-clinic dentist cannot obtain presigned URL or download via media proxy
        dentist_b_payload = {"sub": str(uuid.uuid4()), "role": "DENTIST"}
        app.dependency_overrides[verify_bearer_token] = lambda: dentist_b_payload
        app.dependency_overrides[verify_bearer_token_optional] = lambda: dentist_b_payload
        with patch("app.api.v1.radiographs.httpx.Client", side_effect=lambda *a, **kw: _FakeHttp(clinic_b)):
            r_cross = client.get(f"/api/v1/radiographs/{rad_a}/presigned-url")
            assert r_cross.status_code == 403, f"Expected 403 cross-clinic, got {r_cross.status_code}"
            r_media_cross = client.get("/api/v1/media/radiographs/anon_owned_a.png", headers={"Authorization": "Bearer other"})
            assert r_media_cross.status_code == 403, f"Expected 403 cross-clinic media proxy, got {r_media_cross.status_code}"

        # 3. Same-clinic dentist obtains short-lived presigned URL & can download via gateway stream
        with patch("app.api.v1.radiographs.httpx.Client", side_effect=lambda *a, **kw: _FakeHttp(clinic_a)):
            r_ok = client.get(f"/api/v1/radiographs/{rad_a}/presigned-url")
            assert r_ok.status_code == 200
            body = r_ok.json()
            assert body["backend"] == "s3"
            assert body["public"] is False
            assert "X-Amz-Signature=" in body["url"]
            assert body["expires_in_seconds"] <= 900

        # 4. Owner patient obtains presigned URL and can download via gateway stream
        patient_payload = {"sub": patient_user_a, "role": "PATIENT"}
        app.dependency_overrides[verify_bearer_token] = lambda: patient_payload
        app.dependency_overrides[verify_bearer_token_optional] = lambda: patient_payload
        with patch("app.api.v1.radiographs.httpx.Client", side_effect=lambda *a, **kw: _FakeHttp(clinic_a)):
            r_pat = client.get(f"/api/v1/radiographs/{rad_a}/presigned-url")
            assert r_pat.status_code == 200
            assert "X-Amz-Signature=" in r_pat.json()["url"]

            r_stream = client.get("/api/v1/media/radiographs/anon_owned_a.png", headers={"Authorization": "Bearer ok"})
            assert r_stream.status_code == 200
            assert r_stream.content == payload

        # 5. MEDIA_REQUIRE_AUTH rejects request when no token provided even if optional override absent
        app.dependency_overrides.clear()
        r_unauth_again = client.get("/api/v1/media/radiographs/anon_owned_a.png")
        assert r_unauth_again.status_code == 401
    finally:
        app.dependency_overrides.clear()
        for k, v in orig.items():
            setattr(settings, k, v)
        if prev_key is None:
            os.environ.pop("AWS_ACCESS_KEY_ID", None)
        else:
            os.environ["AWS_ACCESS_KEY_ID"] = prev_key
        if prev_sec is None:
            os.environ.pop("AWS_SECRET_ACCESS_KEY", None)
        else:
            os.environ["AWS_SECRET_ACCESS_KEY"] = prev_sec
        reset_storage_adapter()
        srv.shutdown()


if __name__ == "__main__":
    test_local_storage_roundtrip_and_path_traversal()
    test_emulated_s3_roundtrip_sse_integrity_and_presigned()
    test_gateway_media_auth_and_presigned_clinic_ownership()
    print("GATEWAY_S3_STORAGE_CONTRACT_TESTS_PASSED")
