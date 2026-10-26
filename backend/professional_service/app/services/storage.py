import os
import uuid
import hashlib
from typing import Tuple
from fastapi import UploadFile, HTTPException, status
from app.core.config import settings

MAX_FILE_SIZE = 5 * 1024 * 1024  # 5 MB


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
    storage_path = os.path.join(settings.STORAGE_PATH, storage_filename)

    with open(storage_path, "wb") as f:
        f.write(content)

    return file.filename or "credential_document", mime_type, file_size, storage_filename, sha256


def delete_credential_file(storage_key: str) -> bool:
    if not storage_key:
        return False
    file_path = os.path.join(settings.STORAGE_PATH, storage_key)
    if os.path.exists(file_path):
        try:
            os.remove(file_path)
            return True
        except Exception:
            return False
    return False
