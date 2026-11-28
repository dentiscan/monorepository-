import os
import re
import uuid
import hashlib
from pathlib import Path
from typing import Optional, Tuple
from fastapi import UploadFile, HTTPException, status
from app.core.config import settings

MAX_FILE_SIZE = 5 * 1024 * 1024  # 5 MB
_SAFE_KEY_RE = re.compile(r"^[A-Za-z0-9._-]+$")
_MAX_PRESIGNED_TTL = 900


def _sanitize_key(storage_key: str) -> str:
    clean = (storage_key or "").strip()
    if not clean or ".." in clean or "/" in clean or "\\" in clean or "\x00" in clean or not _SAFE_KEY_RE.match(clean):
        raise ValueError(f"Clave de credencial invalida o insegura: {storage_key!r}")
    return clean


def _get_s3_client():
    try:
        import boto3  # type: ignore
        from botocore.config import Config  # type: ignore
    except ImportError as exc:
        raise RuntimeError("boto3 no instalado para STORAGE_BACKEND=s3.") from exc
    kwargs = {
        "region_name": (settings.AWS_REGION or "us-east-1").strip(),
        "config": Config(
            signature_version="s3v4",
            s3={"addressing_style": "path"} if (settings.S3_ENDPOINT_URL or "").strip() else {},
        ),
    }
    if (settings.S3_ENDPOINT_URL or "").strip():
        kwargs["endpoint_url"] = settings.S3_ENDPOINT_URL.strip()
    return boto3.client("s3", **kwargs)


def _s3_object_key(storage_filename: str) -> str:
    safe_name = _sanitize_key(storage_filename)
    prefix = (settings.S3_PREFIX or "").strip().strip("/")
    return f"{prefix}/credentials/{safe_name}" if prefix else f"credentials/{safe_name}"


def _build_sse_kwargs() -> dict:
    mode = (settings.S3_SSE_MODE or "AES256").strip()
    if mode == "aws:kms":
        out = {"ServerSideEncryption": "aws:kms"}
        if (settings.S3_KMS_KEY_ID or "").strip():
            out["SSEKMSKeyId"] = settings.S3_KMS_KEY_ID.strip()
        return out
    return {"ServerSideEncryption": "AES256"}


def _is_valid_pdf(content: bytes) -> bool:
    """
    Validates that bytes constitute a syntactically valid PDF document (ISO 32000-1):
    1. Header must start with %PDF-1.x or %PDF-2.x in the first 1024 bytes.
    2. Must be of sufficient size (>= 60 bytes).
    3. Must contain EOF marker (%%EOF) in the last 1024 bytes.
    4. Must contain essential PDF structure: indirect objects (obj ... endobj) and
       cross-reference / trailer indicators (xref, trailer, /Root, or /XRef).
    """
    if len(content) < 60:
        return False

    header_window = content[:1024]
    if not (header_window.startswith(b"%PDF-1.") or header_window.startswith(b"%PDF-2.") or b"%PDF-" in header_window):
        return False

    # Check %%EOF marker within the last 1024 bytes
    footer_window = content[-1024:] if len(content) > 1024 else content
    if b"%%EOF" not in footer_window:
        return False

    # Check essential structural markers
    has_obj = b"obj" in content and b"endobj" in content
    has_xref_or_trailer = (
        b"xref" in content or
        b"trailer" in content or
        b"/XRef" in content or
        b"/Root" in content
    )

    return has_obj and has_xref_or_trailer


def _is_valid_jpeg(content: bytes) -> bool:
    return len(content) >= 4 and content.startswith(b"\xff\xd8") and content.rstrip().endswith(b"\xff\xd9")


def _is_valid_png(content: bytes) -> bool:
    return len(content) >= 8 and content.startswith(b"\x89PNG\r\n\x1a\n") and b"IEND" in content[-32:]


def validate_and_save_credential_file(file: UploadFile) -> Tuple[str, str, int, str]:
    """
    Validates file size, checks document integrity (PDF, JPEG, PNG), and stores in volume.
    Returns: (original_filename, mime_type, file_size, storage_key, sha256)
    """
    os.makedirs(settings.STORAGE_PATH, exist_ok=True)

    content = file.file.read()
    file_size = len(content)

    if file_size == 0:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="El archivo de colegiatura subido está vacío."
        )

    if file_size > MAX_FILE_SIZE:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"El archivo subido excede el límite máximo de 5 MB (tamaño: {file_size} bytes)."
        )

    # Check format and structural validity
    mime_type = "application/octet-stream"
    ext = ".bin"

    if content.startswith(b"%PDF-"):
        if not _is_valid_pdf(content):
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="El archivo tiene cabecera PDF pero no constituye un documento PDF válido o se encuentra dañado/incompleto."
            )
        mime_type = "application/pdf"
        ext = ".pdf"
    elif content.startswith(b"\xff\xd8\xff"):
        if not _is_valid_jpeg(content):
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="La imagen JPG proporcionada se encuentra corrupta o incompleta."
            )
        mime_type = "image/jpeg"
        ext = ".jpg"
    elif content.startswith(b"\x89PNG\r\n\x1a\n"):
        if not _is_valid_png(content):
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="La imagen PNG proporcionada se encuentra corrupta o incompleta."
            )
        mime_type = "image/png"
        ext = ".png"
    else:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Formato de archivo inválido. Solo se admiten documentos en formato PDF, JPG o PNG."
        )

    sha256 = hashlib.sha256(content).hexdigest()
    storage_filename = f"{uuid.uuid4()}{ext}"
    backend = (settings.STORAGE_BACKEND or "local").strip().lower()

    if backend == "s3":
        if not (settings.S3_BUCKET or "").strip():
            raise RuntimeError("STORAGE_BACKEND='s3' requiere S3_BUCKET.")
        client = _get_s3_client()
        client.put_object(
            Bucket=settings.S3_BUCKET.strip(),
            Key=_s3_object_key(storage_filename),
            Body=content,
            ContentType=mime_type,
            Metadata={"sha256": sha256, "category": "credentials"},
            **_build_sse_kwargs(),
        )
    else:
        root = Path(settings.STORAGE_PATH).resolve()
        root.mkdir(parents=True, exist_ok=True)
        storage_path = (root / storage_filename).resolve()
        with open(storage_path, "wb") as f:
            f.write(content)

    return file.filename or "credential_document", mime_type, file_size, storage_filename, sha256


def read_credential_file_bytes(
    storage_key: str,
    *,
    expected_sha256: Optional[str] = None,
) -> Optional[bytes]:
    safe_key = _sanitize_key(storage_key)
    backend = (settings.STORAGE_BACKEND or "local").strip().lower()
    if backend == "s3":
        client = _get_s3_client()
        try:
            resp = client.get_object(Bucket=settings.S3_BUCKET.strip(), Key=_s3_object_key(safe_key))
        except Exception as exc:
            err_code = str(getattr(exc, "response", {}).get("Error", {}).get("Code", ""))
            if err_code in ("NoSuchKey", "404", "NotFound"):
                return None
            raise
        data = resp["Body"].read()
        meta_sha = (resp.get("Metadata") or {}).get("sha256")
        ref_sha = (expected_sha256 or meta_sha or "").strip().lower()
        if ref_sha and hashlib.sha256(data).hexdigest().lower() != ref_sha:
            raise ValueError(f"Discrepancia SHA-256 en credencial S3 '{safe_key}'.")
        return data

    root = Path(settings.STORAGE_PATH).resolve()
    target = (root / safe_key).resolve()
    if not target.is_relative_to(root) or not target.is_file():
        return None
    data = target.read_bytes()
    if expected_sha256 and hashlib.sha256(data).hexdigest().lower() != expected_sha256.lower():
        raise ValueError(f"Discrepancia SHA-256 en credencial local '{safe_key}'.")
    return data


def generate_credential_presigned_url(storage_key: str, expires_in: Optional[int] = None) -> str:
    if (settings.STORAGE_BACKEND or "local").strip().lower() != "s3":
        raise RuntimeError("Presigned URLs de credenciales solo aplican cuando STORAGE_BACKEND=s3.")
    safe_key = _sanitize_key(storage_key)
    ttl = max(1, min(int(expires_in or settings.S3_PRESIGNED_TTL_SECONDS), _MAX_PRESIGNED_TTL))
    client = _get_s3_client()
    return client.generate_presigned_url(
        ClientMethod="get_object",
        Params={"Bucket": settings.S3_BUCKET.strip(), "Key": _s3_object_key(safe_key)},
        ExpiresIn=ttl,
    )


def delete_credential_file(storage_key: str) -> bool:
    if not storage_key:
        return False
    try:
        safe_key = _sanitize_key(storage_key)
    except ValueError:
        return False

    backend = (settings.STORAGE_BACKEND or "local").strip().lower()
    if backend == "s3":
        try:
            _get_s3_client().delete_object(Bucket=settings.S3_BUCKET.strip(), Key=_s3_object_key(safe_key))
            return True
        except Exception:
            return False

    file_path = os.path.join(settings.STORAGE_PATH, safe_key)
    if os.path.exists(file_path):
        try:
            os.remove(file_path)
            return True
        except Exception:
            return False
    return False
