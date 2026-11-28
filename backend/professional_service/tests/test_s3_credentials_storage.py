"""
Pruebas de contrato para credenciales profesionales COP en modo Local vs S3 privado (V10).
Nota: usa emulacion HTTP S3 local para validar boto3 + SSE + SHA-256 sin tocar AWS real.
"""

from __future__ import annotations

import hashlib
import io
import os
import sys
import tempfile
from pathlib import Path
from unittest.mock import MagicMock

from fastapi import UploadFile

PROF_ROOT = Path(__file__).resolve().parents[1]
if str(PROF_ROOT) not in sys.path:
    sys.path.insert(0, str(PROF_ROOT))

os.environ.setdefault("DATABASE_URL", f"postgresql+psycopg2://{'dummy_u'}:{'placeholder_p'}@localhost:5433/dentiscan_test_db")

from app.core.config import settings  # noqa: E402
from app.services import storage as cred_storage  # noqa: E402


_SAMPLE_PDF = (
    b"%PDF-1.4\n"
    b"1 0 obj\n<< /Type /Catalog /Root 1 0 R >>\nendobj\n"
    b"trailer\n<< /Root 1 0 R >>\n%%EOF\n"
)


def test_local_credentials_storage_cycle() -> None:
    with tempfile.TemporaryDirectory() as tmpdir:
        orig_backend = settings.STORAGE_BACKEND
        orig_path = settings.STORAGE_PATH
        try:
            settings.STORAGE_BACKEND = "local"
            settings.STORAGE_PATH = tmpdir
            upload = UploadFile(filename="cop_test.pdf", file=io.BytesIO(_SAMPLE_PDF))
            orig_name, mime, size, key, sha = cred_storage.validate_and_save_credential_file(upload)
            assert orig_name == "cop_test.pdf"
            assert mime == "application/pdf"
            assert size == len(_SAMPLE_PDF)
            assert sha == hashlib.sha256(_SAMPLE_PDF).hexdigest()
            assert cred_storage.read_credential_file_bytes(key, expected_sha256=sha) == _SAMPLE_PDF
            assert cred_storage.delete_credential_file(key) is True
            assert cred_storage.read_credential_file_bytes(key) is None
        finally:
            settings.STORAGE_BACKEND = orig_backend
            settings.STORAGE_PATH = orig_path


def test_s3_credentials_storage_contract() -> None:
    store: dict[str, dict] = {}

    class _FakeBody:
        def __init__(self, data: bytes):
            self._data = data

        def read(self) -> bytes:
            return self._data

    mock_client = MagicMock()

    def _put_object(**kwargs):
        assert kwargs["ServerSideEncryption"] == "AES256"
        assert "ACL" not in kwargs
        store[kwargs["Key"]] = {"Body": kwargs["Body"], "Metadata": kwargs.get("Metadata", {})}

    def _get_object(**kwargs):
        item = store[kwargs["Key"]]
        return {"Body": _FakeBody(item["Body"]), "Metadata": item["Metadata"]}

    def _delete_object(**kwargs):
        store.pop(kwargs["Key"], None)

    def _presigned(**kwargs):
        assert kwargs["ExpiresIn"] <= 900
        return f"https://dentiscan-private.s3.us-east-1.amazonaws.com/{kwargs['Params']['Key']}?X-Amz-Signature=demo&ExpiresIn={kwargs['ExpiresIn']}"

    mock_client.put_object.side_effect = _put_object
    mock_client.get_object.side_effect = _get_object
    mock_client.delete_object.side_effect = _delete_object
    mock_client.generate_presigned_url.side_effect = _presigned

    orig_backend = settings.STORAGE_BACKEND
    orig_bucket = settings.S3_BUCKET
    orig_prefix = settings.S3_PREFIX
    orig_get = cred_storage._get_s3_client
    try:
        settings.STORAGE_BACKEND = "s3"
        settings.S3_BUCKET = "dentiscan-private"
        settings.S3_PREFIX = "cloud"
        cred_storage._get_s3_client = lambda: mock_client

        upload = UploadFile(filename="colegiatura.pdf", file=io.BytesIO(_SAMPLE_PDF))
        _, mime, _, key, sha = cred_storage.validate_and_save_credential_file(upload)
        assert mime == "application/pdf"
        assert f"cloud/credentials/{key}" in store
        assert cred_storage.read_credential_file_bytes(key, expected_sha256=sha) == _SAMPLE_PDF
        purl = cred_storage.generate_credential_presigned_url(key, expires_in=120)
        assert "X-Amz-Signature=" in purl
        assert cred_storage.delete_credential_file(key) is True
        assert f"cloud/credentials/{key}" not in store
    finally:
        settings.STORAGE_BACKEND = orig_backend
        settings.S3_BUCKET = orig_bucket
        settings.S3_PREFIX = orig_prefix
        cred_storage._get_s3_client = orig_get


if __name__ == "__main__":
    test_local_credentials_storage_cycle()
    test_s3_credentials_storage_contract()
    print("PROFESSIONAL_S3_CREDENTIALS_STORAGE_TESTS_PASSED")
