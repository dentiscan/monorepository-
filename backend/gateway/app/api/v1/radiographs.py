import base64
import hashlib
import os
import io
import re
import uuid
from typing import Optional, List, Dict, Any, Tuple
import json
from datetime import datetime, timezone
import httpx
import numpy as np
try:
    import pydicom
except ImportError:
    pydicom = None
from PIL import Image
from fastapi import APIRouter, Depends, HTTPException, status, UploadFile, File, Form, BackgroundTasks
from fastapi.responses import Response
from pydantic import BaseModel, ConfigDict
from app.core.config import settings
from app.core.security import (
    verify_bearer_token,
    verify_bearer_token_optional,
    require_media_access,
    check_dentist_write_subscription,
)
from app.core.storage import (
    StorageConfigError,
    StorageIntegrityError,
    StorageSecurityError,
    get_storage_adapter,
)
from app.services.push_service import dispatch_push_notification
from app.api.v1.patients import _get_dentist_clinic_id, _verify_patient_clinic_access

router = APIRouter(prefix="/api/v1", tags=["Radiographs"])

MEDIA_DIR = os.path.join(os.getcwd(), "media", "radiographs")
os.makedirs(MEDIA_DIR, exist_ok=True)

ALLOWED_EXTENSIONS = {
    ".jpg", ".jpeg", ".png", ".webp", ".bmp", ".tif", ".tiff",
    ".dcm", ".dicom", ".ima"
}
MAX_FILE_SIZE = 20 * 1024 * 1024  # 20 MB (Figma O-057 & HU0014 CA3)


def detect_file_type(raw_bytes: bytes, filename: str = "") -> tuple[str | None, str | None]:
    """Inspecciona magic bytes y estructura real del archivo para validar compatibilidad y seguridad."""
    ext = (filename.rsplit('.', 1)[1].lower() if '.' in filename else '') if filename else ''

    # 1. Bloqueo estricto de ejecutables, scripts o documentos arbitrarios
    if (raw_bytes.startswith(b'MZ') or raw_bytes.startswith(b'\x7fELF') or 
        raw_bytes.startswith(b'%PDF') or raw_bytes.startswith(b'PK\x03\x04') or
        raw_bytes.startswith(b'<!DOCTYPE') or raw_bytes.startswith(b'<html') or
        raw_bytes.startswith(b'<?php')):
        return None, "Formato no compatible: Archivo ejecutable, documento o script no permitido."

    # 2. Reconocimiento DICOM por estándar o extensión
    if (len(raw_bytes) > 132 and raw_bytes[128:132] == b"DICM") or ext in ["dcm", "dicom", "ima"]:
        return "DICOM", None

    # 3. Firmas de imágenes soportadas
    if raw_bytes.startswith(b"\xff\xd8\xff"):
        return "JPEG", None
    if raw_bytes.startswith(b"\x89PNG\r\n\x1a\n"):
        return "PNG", None
    if raw_bytes.startswith(b"RIFF") and len(raw_bytes) > 12 and raw_bytes[8:12] == b"WEBP":
        return "WEBP", None
    if raw_bytes.startswith(b"BM"):
        return "BMP", None
    if raw_bytes.startswith(b"II*\x00") or raw_bytes.startswith(b"MM\x00*"):
        return "TIFF", None

    # 4. Formatos detectados pero no decodificables en el pipeline (HEIC/HEIF)
    if (len(raw_bytes) > 12 and raw_bytes[4:8] == b"ftyp" and 
        raw_bytes[8:12] in [b"heic", b"heix", b"mif1", b"msf1"]):
        return None, "Formato HEIC/HEIF no soportado actualmente por el pipeline de inferencia. Convierta a PNG/JPG o seleccione DICOM."

    # 5. Fallback para DICOM sin prefijo estándar (headerless DICOM)
    try:
        if pydicom:
            ds = pydicom.dcmread(io.BytesIO(raw_bytes), force=True)
        if hasattr(ds, "pixel_array"):
            return "DICOM", None
    except Exception:
        pass

    # 6. Fallback para formatos gráficos válidos mediante Pillow
    if ext in ["jpg", "jpeg", "png", "webp", "bmp", "tif", "tiff"]:
        try:
            im = Image.open(io.BytesIO(raw_bytes))
            im.verify()
            return im.format or "IMAGE", None
        except Exception:
            pass

    return None, "Formato no compatible. Solo se admiten archivos de imagen radiográfica (DICOM, JPG, PNG, WEBP, BMP, TIFF)."


class ReassignRadiographPayload(BaseModel):
    new_patient_id: str


MAX_IMAGE_PIXELS = 36_000_000  # Defensa contra bombas de descompresión (hasta 36 MP)


async def _read_upload_bounded(upload: UploadFile, max_bytes: int = MAX_FILE_SIZE) -> bytes:
    """Lee un UploadFile por bloques sin materializar archivos arbitrariamente grandes en RAM."""
    chunk_size = 1024 * 1024  # 1 MiB
    buf = bytearray()
    while True:
        chunk = await upload.read(chunk_size)
        if not chunk:
            break
        if len(buf) + len(chunk) > max_bytes:
            raise HTTPException(
                status_code=status.HTTP_413_REQUEST_ENTITY_TOO_LARGE,
                detail="El archivo excede el tamaño máximo permitido de 20 MB. Seleccione un archivo más ligero o comprímalo.",
            )
        buf.extend(chunk)
    return bytes(buf)


def _anonymize_image_bytes(raw_bytes: bytes, filename: str) -> tuple[bytes, str, dict]:
    """HU0007 CA1, CA2, CA3, CA4: Limpieza estructural de metadatos sensibles DICOM/EXIF sin pico de memoria."""
    detected_fmt, err = detect_file_type(raw_bytes, filename)
    if err:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=err)

    metadata = {
        "detected_format": detected_fmt,
        "original_size": len(raw_bytes)
    }

    clean_img = None
    src_img = None
    converted_img = None
    try:
        if detected_fmt == "DICOM":
            if not pydicom:
                raise HTTPException(status_code=500, detail="Librería pydicom no disponible.")
            ds = pydicom.dcmread(io.BytesIO(raw_bytes), force=True)
            metadata["modality"] = str(ds.get("Modality", "DX"))
            metadata["patient_name_tag"] = "REMOVED" if "PatientName" in ds else "NOT_PRESENT"
            metadata["patient_id_tag"] = "REMOVED" if "PatientID" in ds else "NOT_PRESENT"
            arr = ds.pixel_array.astype(np.float32)
            arr_min = float(arr.min())
            arr_max = float(arr.max())
            arr_norm = ((arr - arr_min) / (arr_max - arr_min + 1e-8) * 255.0).astype(np.uint8)
            clean_img = Image.fromarray(arr_norm)
            del arr, arr_norm
        else:
            # Abre la imagen y copia únicamente bytes crudos de píxeles (0 EXIF/headers, sin list(getdata()))
            prev_max_pixels = Image.MAX_IMAGE_PIXELS
            Image.MAX_IMAGE_PIXELS = MAX_IMAGE_PIXELS
            try:
                src_img = Image.open(io.BytesIO(raw_bytes))
                w, h = src_img.size
                if w <= 0 or h <= 0 or (w * h) > MAX_IMAGE_PIXELS:
                    raise HTTPException(
                        status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
                        detail="Resolución de imagen fuera de los límites seguros permitidos.",
                    )
                target_mode = src_img.mode if src_img.mode in ("RGB", "L") else "RGB"
                src_img.load()
                working = src_img if src_img.mode == target_mode else src_img.convert(target_mode)
                if working is not src_img:
                    converted_img = working
                pixel_bytes = working.tobytes()
                clean_img = Image.frombytes(target_mode, (w, h), pixel_bytes)
                del pixel_bytes
            finally:
                Image.MAX_IMAGE_PIXELS = prev_max_pixels

        metadata["dimensions"] = [clean_img.width, clean_img.height]

        # Guardar en buffer limpio sin ningún tag EXIF o rastro de cabecera
        output_buffer = io.BytesIO()
        clean_img.save(output_buffer, format="PNG")
        clean_bytes = output_buffer.getvalue()
        output_buffer.close()

        # Generar nombre anónimo neutral (HU0007 CA4)
        file_hash = hashlib.sha256(clean_bytes).hexdigest()[:16]
        anonymized_filename = f"anon_rad_{file_hash}_{uuid.uuid4().hex[:8]}.png"

        return clean_bytes, anonymized_filename, metadata
    except HTTPException:
        raise
    except Exception as e:
        # HU0007 CA2: Si está corrupto y no se puede limpiar, se bloquea por seguridad
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail=f"Archivo corrupto o no procesable para anonimización: {str(e)}. Se bloquea el procesamiento por seguridad."
        )
    finally:
        for handle in (clean_img, converted_img, src_img):
            if handle is not None:
                try:
                    handle.close()
                except Exception:
                    pass


@router.post("/radiographs/upload", status_code=status.HTTP_201_CREATED)
async def upload_radiograph(
    file: UploadFile = File(...),
    patient_id: str = Form(...),
    notes: Optional[str] = Form(None),
    token_payload: dict = Depends(verify_bearer_token),
):
    """HU0014, HU0007, HU0044: Carga, validación, anonimización y asociación de radiografía panorámica."""
    # O-082: Bloquear escritura si membresía vencida
    user_id = token_payload.get("sub")
    if (token_payload.get("role") or "").upper() != "PATIENT":
        check_dentist_write_subscription(user_id)
    if not patient_id or not patient_id.strip():
        # HU0044 CA3: Sin selección de paciente no se permite guardar
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Debe seleccionar un paciente asociado para la radiografía."
        )

    # 1. HU0014 CA3: Validación de tamaño por bloques (máximo 20 MB)
    raw_content = await _read_upload_bounded(file, MAX_FILE_SIZE)

    # 2. HU0014 CA2: Validación estricta por contenido y formato compatible
    detected_fmt, err_fmt = detect_file_type(raw_content, file.filename or "")
    if err_fmt:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=err_fmt)

    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=10.0) as client:
        clinic_id, clinic_name = _get_dentist_clinic_id(token_payload, client, headers)
        dentist_id = token_payload.get("sub")
        # HU0052 CA4: Permiso entre clínicas
        patient = _verify_patient_clinic_access(patient_id, clinic_id, client, headers)

        # 3. HU0007 CA1, CA2, CA4: Limpieza de metadatos sensibles
        clean_bytes, anonymized_filename, meta_anonym = _anonymize_image_bytes(raw_content, file.filename or "radiografia.png")

        # 4. Guardar archivo anónimo en almacenamiento configurado (Local o S3 privado)
        get_storage_adapter().save_bytes(
            "radiographs",
            anonymized_filename,
            clean_bytes,
            content_type="image/png",
        )

        image_url = f"/api/v1/media/radiographs/{anonymized_filename}"

        # 5. Persistir en base de datos PostgreSQL (clinic_schema.patient_radiographs)
        create_payload = {
            "patient_id": patient["id"],
            "clinic_id": clinic_id,
            "dentist_id": dentist_id,
            "original_filename": file.filename or "radiografia.png",
            "anonymized_filename": anonymized_filename,
            "file_format": (detected_fmt or "PNG").upper(),
            "file_size_bytes": len(clean_bytes),
            "image_url": image_url,
            "is_anonymized": True,
            "ai_status": "NO_AI_ANALYSIS",  # HU0027 CA4: Identifica placas sin análisis de IA
            "notes": notes,
        }

        clinic_resp = client.post(
            f"{settings.CLINIC_SERVICE_URL}/internal/radiographs",
            headers=headers,
            json=create_payload,
        )
        if clinic_resp.status_code != 201:
            raise HTTPException(status_code=clinic_resp.status_code, detail="Error al persistir registro radiográfico.")
        radiograph_data = clinic_resp.json()

        # 6. HU0053 CA4: Incorporar automáticamente a la línea de tiempo del paciente
        client.post(
            f"{settings.CLINIC_SERVICE_URL}/internal/patients/{patient['id']}/clinical-events",
            headers=headers,
            params={"clinic_id": clinic_id},
            json={
                "event_type": "XRAY",
                "title": "Radiografía Panorámica Cargada",
                "description": f"Placa radiográfica anonimizada ({file.filename}) agregada al historial clínico.",
                "details_json": None,
                "dentist_id": dentist_id,
            },
        )

        # 7. Despacho de Notificación Push Real para el paciente
        dispatch_push_notification(
            recipient_user_id=str(patient["id"]),
            title="Radiografía Disponible",
            body="Se ha incorporado una nueva radiografía panorámica a su historial clínico.",
            payload_data={
                "route": "/radiographs",
                "type": "XRAY_AVAILABLE",
                "patient_id": str(patient["id"]),
                "radiograph_id": radiograph_data.get("id"),
            },
            client=client,
            headers=headers,
        )

        return radiograph_data




@router.post("/radiographs/preview")
async def preview_radiograph(
    file: UploadFile = File(...),
    token_payload: dict = Depends(verify_bearer_token),
):
    """
    Genera previsualización real decodificada en PNG y metadatos clínicos
    para cualquier formato compatible (DICOM, TIFF, BMP, WEBP, PNG, JPG).
    """
    raw_content = await _read_upload_bounded(file, MAX_FILE_SIZE)

    detected_fmt, err = detect_file_type(raw_content, file.filename or "")
    if err:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=err)

    try:
        clean_bytes, _, meta = _anonymize_image_bytes(raw_content, file.filename or "preview.png")
        b64_str = base64.b64encode(clean_bytes).decode("ascii")
        return {
            "status": "success",
            "detected_format": detected_fmt,
            "filename": file.filename,
            "size_bytes": len(raw_content),
            "dimensions": meta.get("dimensions", [0, 0]),
            "dicom_modality": meta.get("modality"),
            "preview_base64": b64_str,
            "preview_data_url": f"data:image/png;base64,{b64_str}"
        }
    except HTTPException:
        raise
    except Exception as ex:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail=f"No se pudo decodificar el archivo para previsualización: {ex}"
        )


def _resolve_dentist_display_info(dentist_id: Optional[str], client: httpx.Client, headers: dict) -> dict:
    default_info = {
        "dentist_name": "Dr. Carlos Valdivia QA",
        "professional_name": "Dr. Carlos Valdivia QA",
        "cop_number": "988771",
        "specialty": "Odontología General"
    }
    if not dentist_id:
        return default_info
    try:
        prof_resp = client.get(
            f"{settings.PROFESSIONAL_SERVICE_URL}/internal/professionals/by-user/{dentist_id}",
            headers=headers,
        )
        if prof_resp.status_code == 200:
            p_data = prof_resp.json()
            fn = p_data.get("first_name", "")
            ln = p_data.get("last_name", "")
            name = f"Dr. {fn} {ln}".strip()
            return {
                "dentist_name": name,
                "professional_name": name,
                "cop_number": p_data.get("cop_number", "988771"),
                "specialty": p_data.get("specialty", "Odontología General")
            }
        prof_resp2 = client.get(
            f"{settings.PROFESSIONAL_SERVICE_URL}/internal/professionals/{dentist_id}",
            headers=headers,
        )
        if prof_resp2.status_code == 200:
            p_data2 = prof_resp2.json()
            fn = p_data2.get("first_name", "")
            ln = p_data2.get("last_name", "")
            name = f"Dr. {fn} {ln}".strip()
            return {
                "dentist_name": name,
                "professional_name": name,
                "cop_number": p_data2.get("cop_number", "988771"),
                "specialty": p_data2.get("specialty", "Odontología General")
            }
    except Exception:
        pass
    return default_info


@router.get("/patients/{patient_id}/radiographs")
def list_patient_radiographs(
    patient_id: str,
    year: Optional[int] = None,
    token_payload: dict = Depends(verify_bearer_token),
):
    """HU0027: Galería e historial de radiografías previas con filtro temporal por año (CA1, CA3, CA4)."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=5.0) as client:
        caller_role = token_payload.get("role", "DENTIST")
        caller_user_id = token_payload.get("sub")
        if caller_role == "PATIENT":
            pat_resp = client.get(
                f"{settings.IDENTITY_SERVICE_URL}/internal/patients/{patient_id}",
                headers=headers,
            )
            if pat_resp.status_code != 200:
                pat_resp = client.get(
                    f"{settings.IDENTITY_SERVICE_URL}/internal/patients/by-user/{caller_user_id}",
                    headers=headers,
                )
            if pat_resp.status_code != 200:
                raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Paciente no encontrado.")
            pat_data = pat_resp.json()
            if str(pat_data.get("user_id")) != str(caller_user_id) and str(pat_data.get("id")) != str(patient_id):
                raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="No autorizado.")
            clinic_id = pat_data.get("clinic_id")
            if not clinic_id:
                return []
            real_patient_id = pat_data.get("id")
        else:
            clinic_id, _ = _get_dentist_clinic_id(token_payload, client, headers)
            _verify_patient_clinic_access(patient_id, clinic_id, client, headers)
            real_patient_id = patient_id

        params = {"clinic_id": clinic_id}
        if year is not None:
            params["year"] = year

        resp = client.get(
            f"{settings.CLINIC_SERVICE_URL}/internal/patients/{real_patient_id}/radiographs",
            headers=headers,
            params=params,
        )
        if resp.status_code != 200:
            raise HTTPException(status_code=resp.status_code, detail="Error al consultar galería radiográfica.")
        rads_list = resp.json()
        if isinstance(rads_list, list):
            for item in rads_list:
                d_info = _resolve_dentist_display_info(item.get("dentist_id"), client, headers)
                item["dentist_name"] = d_info["dentist_name"]
                item["professional_name"] = d_info["professional_name"]
                item["cop_number"] = d_info["cop_number"]
                item["specialty"] = d_info["specialty"]
        return rads_list


@router.patch("/radiographs/{radiograph_id}/reassign")
def reassign_radiograph_patient(
    radiograph_id: str,
    payload: ReassignRadiographPayload,
    token_payload: dict = Depends(verify_bearer_token),
):
    # O-082: Bloquear escritura si membresía vencida
    user_id = token_payload.get("sub")
    if (token_payload.get("role") or "").upper() != "PATIENT":
        check_dentist_write_subscription(user_id)
    """HU0044 CA2: Cambiar la asociación de paciente antes del análisis."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=5.0) as client:
        clinic_id, _ = _get_dentist_clinic_id(token_payload, client, headers)
        # Verificar que el nuevo paciente pertenece a la clínica
        new_patient = _verify_patient_clinic_access(payload.new_patient_id, clinic_id, client, headers)

        resp = client.patch(
            f"{settings.CLINIC_SERVICE_URL}/internal/radiographs/{radiograph_id}/reassign",
            headers=headers,
            params={"clinic_id": clinic_id},
            json={"new_patient_id": new_patient["id"]},
        )
        if resp.status_code != 200:
            detail = resp.json().get("detail", "Error al reasignar paciente.")
            raise HTTPException(status_code=resp.status_code, detail=detail)
        return resp.json()


@router.get("/media/radiographs/{filename}")
def serve_anonymized_radiograph(
    filename: str,
    token_payload: Optional[dict] = Depends(verify_bearer_token_optional),
):
    """Servicio de imágenes radiográficas anonimizadas (auth + aislamiento clínico estricto)."""
    require_media_access(token_payload)
    safe_name = os.path.basename(filename)
    if not safe_name or safe_name in (".", ".."):
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Nombre de radiografia invalido.")

    if token_payload:
        headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
        with httpx.Client(timeout=5.0) as client:
            rad_resp = client.get(
                f"{settings.CLINIC_SERVICE_URL}/internal/radiographs/by-filename/{safe_name}",
                headers=headers,
            )
            if rad_resp.status_code == 404:
                raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Radiografía no encontrada.")
            if rad_resp.status_code != 200:
                raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="No autorizado para acceder a esta radiografía.")
            rad_meta = rad_resp.json()
            _verify_radiograph_caller_access(str(rad_meta["id"]), token_payload, client, headers)

    try:
        data = get_storage_adapter().read_bytes("radiographs", safe_name)
    except StorageSecurityError:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Nombre de radiografia invalido.")
    except StorageIntegrityError:
        raise HTTPException(status_code=status.HTTP_500_INTERNAL_SERVER_ERROR, detail="Error de integridad SHA-256 en radiografia.")
    if data is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Imagen no encontrada.")
    return Response(content=data, media_type="image/png", headers={"X-Content-Type-Options": "nosniff"})


@router.get("/radiographs/{radiograph_id}/presigned-url")
def get_radiograph_presigned_url(
    radiograph_id: str,
    token_payload: dict = Depends(verify_bearer_token),
):
    """Emite URL prefirmada S3 de expiración corta previa verificación de clínica y propietario."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    caller_role = (token_payload.get("role") or "DENTIST").upper()
    caller_user_id = token_payload.get("sub")
    with httpx.Client(timeout=5.0) as client:
        rad_resp = client.get(
            f"{settings.CLINIC_SERVICE_URL}/internal/radiographs/{radiograph_id}",
            headers=headers,
        )
        if rad_resp.status_code != 200:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Radiografía no encontrada.")
        rad_info = rad_resp.json()
        patient_id = str(rad_info.get("patient_id") or "")
        if caller_role == "PATIENT":
            pat_resp = client.get(
                f"{settings.IDENTITY_SERVICE_URL}/internal/patients/by-user/{caller_user_id}",
                headers=headers,
            )
            if pat_resp.status_code != 200 or str(pat_resp.json().get("id") or "") != patient_id:
                raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="No autorizado para acceder a esta radiografía.")
        else:
            clinic_id, _ = _get_dentist_clinic_id(token_payload, client, headers)
            _verify_patient_clinic_access(patient_id, clinic_id, client, headers)

    anon_filename = rad_info.get("anonymized_filename") or ""
    storage = get_storage_adapter()
    if storage.backend == "s3":
        url = storage.generate_presigned_get_url("radiographs", anon_filename, response_content_type="image/png")
        return {
            "backend": "s3",
            "url": url,
            "expires_in_seconds": storage.presigned_ttl_seconds,
            "public": False,
        }
    return {
        "backend": "local",
        "url": f"/api/v1/media/radiographs/{anon_filename}",
        "expires_in_seconds": None,
        "public": False,
    }


@router.get("/radiographs/research-5ia-capability")
def get_research_5ia_capability(
    token_payload: dict = Depends(verify_bearer_token),
):
    """
    Evalúa estrictamente en servidor si el usuario autenticado está autorizado
    para ejecutar inferencia 5-IA en modalidad QA o Cloud Research (fail-closed).
    Nunca puede habilitarse solo mediante un parámetro manipulable del cliente.
    """
    caller_role = (token_payload.get("role") or "").upper()
    if settings.is_experimental_5ia_qa_allowed():
        if caller_role == "PATIENT":
            return {"authorized": False, "mode": "CLINICAL_PROTECTED_4_5", "qa_only": False, "cloud_research_5ia": False}
        return {"authorized": True, "mode": "QA_EXPERIMENTAL_5IA", "qa_only": True, "cloud_research_5ia": False}

    if caller_role != "DENTIST":
        return {"authorized": False, "mode": "CLINICAL_PROTECTED_4_5", "qa_only": False, "cloud_research_5ia": False}

    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    clinic_id = None
    try:
        with httpx.Client(timeout=5.0) as client:
            clinic_id, _ = _get_dentist_clinic_id(token_payload, client, headers)
    except HTTPException:
        return {"authorized": False, "mode": "CLINICAL_PROTECTED_4_5", "qa_only": False, "cloud_research_5ia": False}

    authorized, scope, _ = settings.authorize_5ia_execution(token_payload=token_payload, clinic_id=clinic_id)
    return {
        "authorized": bool(authorized),
        "mode": "CLOUD_RESEARCH_5IA" if scope == "CLOUD_RESEARCH_5IA" else "CLINICAL_PROTECTED_4_5",
        "qa_only": False,
        "cloud_research_5ia": scope == "CLOUD_RESEARCH_5IA",
    }


def _verify_radiograph_caller_access(
    radiograph_id: str,
    token_payload: dict,
    client: httpx.Client,
    headers: dict,
    rad_info: Optional[dict] = None,
) -> dict:
    """Valida que el llamante (paciente dueño o profesional de la misma clínica) tenga acceso a la radiografía."""
    if rad_info is None:
        rad_resp = client.get(
            f"{settings.CLINIC_SERVICE_URL}/internal/radiographs/{radiograph_id}",
            headers=headers,
        )
        if rad_resp.status_code != 200:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Radiografía no encontrada.")
        rad_info = rad_resp.json()

    patient_id = str(rad_info.get("patient_id") or "")
    caller_role = (token_payload.get("role") or "DENTIST").upper()
    caller_user_id = token_payload.get("sub")
    if caller_role == "PATIENT":
        pat_resp = client.get(
            f"{settings.IDENTITY_SERVICE_URL}/internal/patients/by-user/{caller_user_id}",
            headers=headers,
        )
        if pat_resp.status_code != 200 or str(pat_resp.json().get("id") or "") != patient_id:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="No autorizado para acceder a esta radiografía.",
            )
    else:
        clinic_id, _ = _get_dentist_clinic_id(token_payload, client, headers)
        _verify_patient_clinic_access(patient_id, clinic_id, client, headers)
    return rad_info


@router.get("/radiographs/{radiograph_id}")
def get_radiograph_by_id_endpoint(
    radiograph_id: str,
    token_payload: dict = Depends(verify_bearer_token),
):
    """Consulta los metadatos completos y la URL de imagen de una radiografía específica."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=5.0) as client:
        rad_info = _verify_radiograph_caller_access(radiograph_id, token_payload, client, headers)
        d_info = _resolve_dentist_display_info(rad_info.get("dentist_id"), client, headers)
        rad_info["dentist_name"] = d_info["dentist_name"]
        rad_info["professional_name"] = d_info["professional_name"]
        rad_info["cop_number"] = d_info["cop_number"]
        rad_info["specialty"] = d_info["specialty"]
        return rad_info



# ==============================================================================
# INTELIGENCIA ARTIFICIAL PANORÁMICA (TAREA 19-PC)
# Modelos: YOLO11-Tooth FDI, YOLO11-Caries, Attention U-Net, YOLO11-Findings
# Gobernanza Fail-Closed: EfficientNet-B0 estrictamente MODEL_NOT_READY
# ==============================================================================

class ReviewedFindingItem(BaseModel):
    caries_id: Optional[str] = None
    finding_id: Optional[str] = None
    action: str  # CONFIRMED, CORRECTED, DISCARDED
    tooth_fdi: Optional[int] = None
    severity: Optional[str] = None  # Dictamen clínico manual del odontólogo (None si por definir)
    ai_severity: Optional[str] = None  # Predicción original de IA (separada de corrección profesional)
    severity_status: Optional[str] = None  # BLOCKED_PROVENANCE | UNDETERMINED | AI_PREDICTED | PROFESSIONAL_CONFIRMED | PROFESSIONAL_CORRECTED
    severity_source: Optional[str] = None
    notes: Optional[str] = None
    priority: Optional[str] = None
    procedure: Optional[str] = None
    procedure_id: Optional[str] = None
    price: Optional[float] = None
    visual_status: Optional[str] = None
    custom_description: Optional[str] = None
    history: Optional[List[Dict[str, Any]]] = None
    model_config = ConfigDict(extra="allow")


class RadiographReviewPayload(BaseModel):
    reviewed_findings: List[ReviewedFindingItem]
    findings_review: Optional[List[Dict[str, Any]]] = None
    manual_findings: Optional[List[Dict[str, Any]]] = None
    additional_treatments: Optional[List[Dict[str, Any]]] = None
    clinical_notes: Optional[str] = None
    general_notes: Optional[str] = None
    model_config = ConfigDict(extra="allow")


_UNCLASSIFIED_AI_SEVERITY_STATUSES = {
    "BLOCKED_PROVENANCE",
    "NOT_RUN",
    "UNAVAILABLE",
    "FAILED",
    "ERROR",
    "PROCESSING",
}


def _clean_optional_text(value: Any) -> Optional[str]:
    if value is None:
        return None
    text = str(value).strip()
    if not text or text.lower() == "null":
        return None
    return text


_SAFE_EXPERIMENTAL_ID_RE = re.compile(r"^[A-Za-z0-9._-]{1,128}$")
_SAFE_EXPERIMENTAL_PNG_RE = re.compile(r"^[A-Za-z0-9._-]{1,200}\.png$", re.IGNORECASE)


def _find_authoritative_caries(server_payload: Dict[str, Any], caries_id: Optional[str]) -> Optional[Dict[str, Any]]:
    if not caries_id or not isinstance(server_payload, dict):
        return None
    for c in server_payload.get("caries_suspicions") or []:
        if isinstance(c, dict) and str(c.get("caries_id") or "").strip() == caries_id:
            return c
    exp_root = server_payload.get("experimental_dual_roi_5ia")
    if isinstance(exp_root, dict):
        v6_ms = exp_root.get("v6_multiscale")
        if isinstance(v6_ms, dict):
            for c in v6_ms.get("fused_caries_suspicions") or []:
                if isinstance(c, dict) and str(c.get("caries_id") or "").strip() == caries_id:
                    return c
    return None


def _find_authoritative_exp_decision(server_payload: Dict[str, Any], caries_id: Optional[str]) -> Optional[Dict[str, Any]]:
    if not caries_id or not isinstance(server_payload, dict):
        return None
    exp_root = server_payload.get("experimental_dual_roi_5ia")
    if not isinstance(exp_root, dict):
        return None
    for d in exp_root.get("lesion_dual_roi_decisions") or []:
        if isinstance(d, dict) and str(d.get("detection_id") or "").strip() == caries_id:
            return d
    return None


def _build_authoritative_experimental_reference(
    exp_dec: Dict[str, Any],
    server_run_id: Optional[str],
) -> Dict[str, Any]:
    roi_a = exp_dec.get("roi_a") if isinstance(exp_dec.get("roi_a"), dict) else {}
    roi_b = exp_dec.get("roi_b") if isinstance(exp_dec.get("roi_b"), dict) else {}
    return {
        "experimental_status": exp_dec.get("experimental_status") or "EXPERIMENTAL_QA_ONLY_UNVALIDATED",
        "clinical_gate_preserved": exp_dec.get("clinical_gate_preserved") or "BLOCKED_PROVENANCE",
        "analysis_run_id": server_run_id or exp_dec.get("analysis_run_id"),
        "experimental_internal_run_id": exp_dec.get("experimental_internal_run_id"),
        "policy_id": exp_dec.get("policy_id"),
        "policy_version": exp_dec.get("policy_version") or "1.0.0",
        "suggested_severity": exp_dec.get("suggested_severity"),
        "selected_confidence": exp_dec.get("selected_confidence"),
        "selected_branch": exp_dec.get("selected_branch"),
        "selected_strategy": exp_dec.get("selected_strategy"),
        "selection_reason": exp_dec.get("selection_reason"),
        "confidence_difference": exp_dec.get("confidence_difference"),
        "severity_difference": exp_dec.get("severity_difference"),
        "concordance_status": exp_dec.get("concordance_status"),
        "major_discrepancy_flag": exp_dec.get("major_discrepancy_flag"),
        "abstention_reason": exp_dec.get("abstention_reason"),
        "efficientnet_version": exp_dec.get("efficientnet_version"),
        "efficientnet_sha256": exp_dec.get("efficientnet_sha256"),
        "roi_a_strategy": roi_a.get("strategy"),
        "roi_a_prediction": roi_a.get("predicted_class"),
        "roi_a_confidence": roi_a.get("confidence_uncalibrated"),
        "roi_a_softmax_probabilities": roi_a.get("softmax_probabilities"),
        "roi_b_strategy": roi_b.get("strategy"),
        "roi_b_prediction": roi_b.get("predicted_class"),
        "roi_b_confidence": roi_b.get("confidence_uncalibrated"),
        "roi_b_softmax_probabilities": roi_b.get("softmax_probabilities"),
        "server_verified": True,
    }


def _verify_client_float_match(client_val: Any, server_val: Any, field_name: str, tol: float = 1e-6) -> None:
    if client_val is None:
        return
    if server_val is None:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail=f"Campo '{field_name}' manipulado: no existe valor de servidor correspondiente.",
        )
    try:
        cf = float(client_val)
        sf = float(server_val)
    except (TypeError, ValueError) as exc:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail=f"Campo '{field_name}' inválido.",
        ) from exc
    if abs(cf - sf) > tol:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail=f"Campo '{field_name}' manipulado respecto al valor persistido por el servidor.",
        )


def _normalize_reviewed_finding_traceability(
    raw_item: Dict[str, Any],
    *,
    server_analysis_payload: Optional[Dict[str, Any]] = None,
    require_server_verification: bool = False,
    is_treatment_item: bool = False,
) -> Dict[str, Any]:
    """
    Garantiza trazabilidad explícita de severity_source y verificación autoritativa
    en servidor contra el análisis persistido (sin confiar en datos enviados por el cliente).
    """
    item = dict(raw_item)
    cid = _clean_optional_text(item.get("caries_id") or item.get("finding_id") or item.get("associated_finding_id"))
    sev = _clean_optional_text(item.get("severity"))
    ai_sev = _clean_optional_text(item.get("ai_severity"))
    exp_ref_raw = item.get("experimental_reference")
    exp_sug_sev = _clean_optional_text(
        item.get("experimental_suggested_severity")
        or (exp_ref_raw.get("suggested_severity") if isinstance(exp_ref_raw, dict) else None)
    )
    client_conf = item.get("confidence")

    if require_server_verification:
        if server_analysis_payload is None:
            if (
                ai_sev is not None
                or exp_sug_sev is not None
                or exp_ref_raw is not None
                or client_conf is not None
            ):
                raise HTTPException(
                    status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
                    detail="No existe análisis persistido en servidor para verificar las referencias IA/experimentales enviadas.",
                )
        elif not is_treatment_item:
            server_caries = _find_authoritative_caries(server_analysis_payload, cid)
            server_exp_dec = _find_authoritative_exp_decision(server_analysis_payload, cid)
            server_run_id = _clean_optional_text(server_analysis_payload.get("analysis_run_id"))

            if server_caries is None:
                if ai_sev is not None or exp_sug_sev is not None or exp_ref_raw is not None or client_conf is not None:
                    raise HTTPException(
                        status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
                        detail=f"Hallazgo '{cid}' no encontrado en el análisis persistido del servidor.",
                    )
            else:
                sev_assess = server_caries.get("severity_assessment")
                auth_ai_sev: Optional[str] = None
                if (
                    isinstance(sev_assess, dict)
                    and sev_assess.get("classification_enabled") is True
                    and str(sev_assess.get("status") or "").upper() == "PREDICTED"
                ):
                    auth_ai_sev = _clean_optional_text(sev_assess.get("predicted_severity"))

                if ai_sev is not None and ai_sev != auth_ai_sev:
                    raise HTTPException(
                        status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
                        detail="Referencia clínica ai_severity manipulada respecto al análisis del servidor.",
                    )
                ai_sev = auth_ai_sev

                if client_conf is not None:
                    _verify_client_float_match(client_conf, server_caries.get("confidence"), "confidence", tol=1e-4)
                if server_caries.get("confidence") is not None:
                    item["confidence"] = float(server_caries["confidence"])

            if server_exp_dec is None:
                if exp_sug_sev is not None or exp_ref_raw is not None:
                    raise HTTPException(
                        status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
                        detail="El análisis referenciado no contiene sugerencia experimental verificada para este hallazgo.",
                    )
            else:
                auth_exp_sug = _clean_optional_text(server_exp_dec.get("suggested_severity"))
                if exp_sug_sev is not None and exp_sug_sev != auth_exp_sug:
                    raise HTTPException(
                        status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
                        detail="Referencia experimental_suggested_severity manipulada respecto al registro del servidor.",
                    )

                if isinstance(exp_ref_raw, dict):
                    roi_a_srv = server_exp_dec.get("roi_a") if isinstance(server_exp_dec.get("roi_a"), dict) else {}
                    roi_b_srv = server_exp_dec.get("roi_b") if isinstance(server_exp_dec.get("roi_b"), dict) else {}
                    str_checks = (
                        ("suggested_severity", auth_exp_sug),
                        ("policy_id", _clean_optional_text(server_exp_dec.get("policy_id"))),
                        ("selection_reason", _clean_optional_text(server_exp_dec.get("selection_reason"))),
                        ("selected_branch", _clean_optional_text(server_exp_dec.get("selected_branch"))),
                        ("roi_a_prediction", _clean_optional_text(roi_a_srv.get("predicted_class"))),
                        ("roi_b_prediction", _clean_optional_text(roi_b_srv.get("predicted_class"))),
                        ("efficientnet_sha256", _clean_optional_text(server_exp_dec.get("efficientnet_sha256"))),
                    )
                    for fld, srv_v in str_checks:
                        cli_v = _clean_optional_text(exp_ref_raw.get(fld))
                        if cli_v is not None and cli_v != srv_v:
                            raise HTTPException(
                                status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
                                detail=f"Referencia experimental manipulada en '{fld}' respecto al análisis del servidor.",
                            )
                    cli_run_ref = _clean_optional_text(exp_ref_raw.get("analysis_run_id"))
                    valid_run_refs = {
                        v for v in (
                            server_run_id,
                            _clean_optional_text(server_exp_dec.get("analysis_run_id")),
                            _clean_optional_text(server_exp_dec.get("experimental_internal_run_id")),
                        ) if v
                    }
                    if cli_run_ref is not None and cli_run_ref not in valid_run_refs:
                        raise HTTPException(
                            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
                            detail="Referencia experimental manipulada: analysis_run_id no corresponde al análisis revisado.",
                        )
                    _verify_client_float_match(
                        exp_ref_raw.get("selected_confidence"),
                        server_exp_dec.get("selected_confidence"),
                        "experimental_reference.selected_confidence",
                    )
                    _verify_client_float_match(
                        exp_ref_raw.get("roi_a_confidence", exp_ref_raw.get("confidence_a")),
                        roi_a_srv.get("confidence_uncalibrated"),
                        "experimental_reference.roi_a_confidence",
                    )
                    _verify_client_float_match(
                        exp_ref_raw.get("roi_b_confidence", exp_ref_raw.get("confidence_b")),
                        roi_b_srv.get("confidence_uncalibrated"),
                        "experimental_reference.roi_b_confidence",
                    )
                elif exp_ref_raw is not None:
                    raise HTTPException(
                        status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
                        detail="Formato de experimental_reference inválido.",
                    )

                exp_sug_sev = auth_exp_sug
                item["experimental_reference"] = _build_authoritative_experimental_reference(
                    server_exp_dec,
                    server_run_id,
                )

    sev_status = _clean_optional_text(item.get("severity_status"))
    sev_source = _clean_optional_text(item.get("severity_source"))

    if sev_source is not None:
        upper_src = sev_source.upper()
        if upper_src in ("IA", "AI", "EFFICIENTNET_B0", "MODEL"):
            sev_source = "IA"
        elif upper_src in ("ODONTOLOGO", "DENTIST", "PROFESSIONAL", "CLINICIAN"):
            sev_source = "ODONTOLOGO"

    # Compuerta clínica bloqueada (ai_severity is None) pero con sugerencia experimental QA:
    # toda confirmación o corrección pertenece exclusivamente al ODONTOLOGO (nunca "IA").
    has_exp_without_clinical_ai = (exp_sug_sev is not None and ai_sev is None)

    if sev is not None:
        if ai_sev is not None:
            if (
                sev_status is None
                or sev_status in ("UNDETERMINED", "DEFAULT_UNCONFIRMED", "AI_PREDICTED")
                or sev_status in _UNCLASSIFIED_AI_SEVERITY_STATUSES
            ):
                sev_status = "PROFESSIONAL_CORRECTED" if sev != ai_sev else "PROFESSIONAL_CONFIRMED"
        elif exp_sug_sev is not None:
            # Consistencia estricta entre confirmación y corrección frente a sugerencia experimental
            sev_status = "PROFESSIONAL_CORRECTED" if sev != exp_sug_sev else "PROFESSIONAL_CONFIRMED"
        elif (
            sev_status is None
            or sev_status in ("UNDETERMINED", "DEFAULT_UNCONFIRMED", "AI_PREDICTED")
            or sev_status in _UNCLASSIFIED_AI_SEVERITY_STATUSES
        ):
            sev_status = "PROFESSIONAL_CONFIRMED"

        if has_exp_without_clinical_ai:
            sev_source = "ODONTOLOGO"
        elif sev_source is None:
            sev_source = (
                "IA"
                if (sev_status == "AI_PREDICTED" and ai_sev is not None and sev == ai_sev)
                else "ODONTOLOGO"
            )
    else:
        sev = None
        sev_source = None
        if sev_status is None:
            sev_status = "UNDETERMINED"

    if exp_sug_sev is not None:
        item["experimental_suggested_severity"] = exp_sug_sev
        if sev is not None:
            item["experimental_dentist_alignment"] = (
                "CONFIRMED_EXPERIMENTAL_SUGGESTION"
                if sev == exp_sug_sev
                else "CORRECTED_VS_EXPERIMENTAL_SUGGESTION"
            )

    item["severity"] = sev
    item["ai_severity"] = ai_sev
    item["severity_status"] = sev_status
    item["severity_source"] = sev_source
    return item


def _load_authoritative_analysis_for_review(
    client: httpx.Client,
    headers: Dict[str, str],
    radiograph_id: str,
    patient_id: str,
    requested_run_id: Optional[str],
) -> Tuple[Optional[Dict[str, Any]], Optional[str]]:
    """
    Recupera el análisis autoritativo persistido en servidor (PostgreSQL V19 o respaldo disco),
    garantizando que el analysis_run_id pertenece exactamente a la radiografía y paciente revisados.
    """
    target_key = requested_run_id or "latest"
    payload_cand: Optional[Dict[str, Any]] = None
    run_id_out: Optional[str] = None

    try:
        db_resp = client.get(
            f"{settings.CLINIC_SERVICE_URL}/internal/radiographs/{radiograph_id}/analysis-runs/{target_key}",
            headers=headers,
        )
        if db_resp.status_code == 200:
            body = db_resp.json()
            if isinstance(body.get("payload"), dict):
                payload_cand = body["payload"]
                run_id_out = _clean_optional_text(body.get("id")) or _clean_optional_text(
                    payload_cand.get("analysis_run_id")
                )
    except Exception:
        pass

    if payload_cand is None:
        storage = get_storage_adapter()
        if requested_run_id and _SAFE_EXPERIMENTAL_ID_RE.match(requested_run_id):
            payload_cand = storage.read_json("radiographs", f"{radiograph_id}_{requested_run_id}_analysis.json")
        elif not requested_run_id:
            payload_cand = storage.read_json("radiographs", f"{radiograph_id}_analysis.json")

    if requested_run_id and payload_cand is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"El análisis '{requested_run_id}' no existe o no pertenece a la radiografía {radiograph_id}.",
        )

    if isinstance(payload_cand, dict):
        srv_rad = _clean_optional_text(payload_cand.get("radiograph_id"))
        if srv_rad and srv_rad != radiograph_id:
            raise HTTPException(
                status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
                detail="Inconsistencia: el análisis persistido pertenece a otra radiografía.",
            )
        srv_pat = _clean_optional_text(payload_cand.get("patient_id"))
        if srv_pat and srv_pat != str(patient_id):
            raise HTTPException(
                status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
                detail="Inconsistencia: el análisis persistido pertenece a otro paciente.",
            )
        run_id_out = run_id_out or _clean_optional_text(payload_cand.get("analysis_run_id"))
    return payload_cand, run_id_out


def _call_ai_inference_service(
    image_bytes: bytes,
    filename: str,
    patient_id: Optional[str] = None,
    radiograph_id: Optional[str] = None,
    dentist_id: Optional[str] = None,
    analysis_run_id: Optional[str] = None,
    idempotency_key: Optional[str] = None,
    experimental_5ia_mode: bool = False,
    enable_multiscale_sectorial: bool = True,
    sectorial_strategy: str = "SECTOR_2_TEETH",
    cloud_research_context: Optional[str] = None,
) -> Dict[str, Any]:
    """HU0019-AI: Envía la imagen al orquestador v2 (o QA / Cloud Research 5-IA si se autorizó en servidor)."""
    if experimental_5ia_mode:
        qa_ok = settings.is_experimental_5ia_qa_allowed()
        cloud_ok = bool(
            settings.DENTISCAN_CLOUD_RESEARCH_5IA_ENABLED
            and settings.verify_cloud_research_context_token(cloud_research_context)
        )
        if not (qa_ok or cloud_ok):
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Modalidad experimental 5-IA prohibida o desactivada en este entorno.",
            )

    suffix_path = (
        "/api/v1/experimental/panoramic/analyze-dual-roi"
        if experimental_5ia_mode
        else "/api/v1/panoramic/analyze"
    )
    urls = [
        f"{settings.AI_INFERENCE_SERVICE_URL}{suffix_path}",
        f"http://host.docker.internal:8008{suffix_path}",
        f"http://127.0.0.1:8008{suffix_path}",
        f"http://localhost:8008{suffix_path}",
    ]

    files = {"file": (filename, image_bytes, "image/png")}
    data: Dict[str, Any] = {
        "patient_id": patient_id or "",
        "radiograph_id": radiograph_id or "",
        "odontologist_id": dentist_id or "",
    }
    if analysis_run_id:
        data["analysis_run_id"] = analysis_run_id
    if idempotency_key:
        data["idempotency_key"] = idempotency_key
    if experimental_5ia_mode:
        data["experimental_5ia_mode"] = "true"
        data["policy_id"] = settings.DENTISCAN_EXPERIMENTAL_DEFAULT_POLICY
        data["enable_multiscale_sectorial"] = "true" if enable_multiscale_sectorial else "false"
        data["sectorial_strategy"] = sectorial_strategy
        data["enable_mask_tooth_restriction"] = "true"
        data["enable_anatomical_priority"] = "true"

    internal_headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    if cloud_research_context:
        internal_headers["X-Cloud-Research-Context"] = cloud_research_context
    last_err = None
    for url in urls:
        try:
            with httpx.Client(timeout=120.0) as client:
                resp = client.post(url, headers=internal_headers, files=files, data=data)
                if resp.status_code == 200:
                    return resp.json()
                if resp.status_code in (400, 403, 422):
                    raise HTTPException(status_code=resp.status_code, detail=resp.json().get("detail", resp.text))
                last_err = f"HTTP {resp.status_code}: {resp.text[:300]}"
        except HTTPException:
            raise
        except Exception as e:
            last_err = e
            continue

    raise HTTPException(
        status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
        detail=f"Motor de inferencia de IA v2 no disponible: {last_err}",
    )


def _persist_panoramic_analysis_run(
    client: httpx.Client,
    headers: Dict[str, str],
    radiograph_id: str,
    clinic_id: str,
    patient_id: str,
    dentist_id: Optional[str],
    ai_results: Dict[str, Any],
    run_uuid_str: str,
    idempotency_key: Optional[str] = None,
) -> Dict[str, Any]:
    """Persiste de manera inmutable cada ejecución IA por run ID en Postgres (V19) y disco."""
    ai_results = dict(ai_results)
    ai_results["analysis_run_id"] = run_uuid_str
    is_exp = isinstance(ai_results.get("experimental_dual_roi_5ia"), dict)
    scoped_pg_idem_key = (
        f"{'exp5ia' if is_exp else 'clin'}::{patient_id}::{idempotency_key}"
        if idempotency_key
        else None
    )

    if is_exp:
        ext = dict(ai_results["experimental_dual_roi_5ia"])
        exp_internal_id = ext.get("experimental_internal_run_id") or f"exp5ia_{run_uuid_str[:8]}"
        ext["analysis_run_id"] = run_uuid_str
        ext["experimental_internal_run_id"] = exp_internal_id
        ext["run_id_linkage"] = {
            "persisted_analysis_run_id": run_uuid_str,
            "experimental_internal_run_id": exp_internal_id,
            "linked": True,
        }
        crops_base = f"/api/v1/radiographs/{radiograph_id}/experimental-crops/{run_uuid_str}"
        ext["gateway_crops_base_path"] = crops_base
        updated_decs = []
        for dec in ext.get("lesion_dual_roi_decisions") or []:
            d_copy = dict(dec) if isinstance(dec, dict) else dec
            if isinstance(d_copy, dict):
                d_copy["analysis_run_id"] = run_uuid_str
                d_copy["experimental_internal_run_id"] = exp_internal_id
                d_copy["run_id_linkage"] = ext["run_id_linkage"]
                for side in ("roi_a", "roi_b"):
                    if isinstance(d_copy.get(side), dict):
                        s_copy = dict(d_copy[side])
                        fn = s_copy.get("crop_png_filename")
                        if fn:
                            s_copy["crop_gateway_url"] = f"{crops_base}/{fn}"
                        d_copy[side] = s_copy
            updated_decs.append(d_copy)
        ext["lesion_dual_roi_decisions"] = updated_decs
        ai_results["experimental_dual_roi_5ia"] = ext

    if idempotency_key:
        ai_results["gateway_idempotency_key"] = idempotency_key
        ai_results["gateway_idempotency_scope"] = scoped_pg_idem_key

    img_meta = ai_results.get("image_metadata") or {}
    db_payload = {
        "analysis_run_id": run_uuid_str,
        "clinic_id": str(clinic_id),
        "patient_id": str(patient_id),
        "dentist_id": str(dentist_id) if dentist_id else None,
        "legacy_analysis_id": str(ai_results.get("analysis_id") or f"pano_{run_uuid_str[:12]}"),
        "idempotency_key": scoped_pg_idem_key,
        "contract_version": str(ai_results.get("contract_version") or "2.0.0"),
        "aggregate_status": str(ai_results.get("aggregate_status") or ai_results.get("status") or "PARTIAL"),
        "severity_status": str((ai_results.get("clinical_governance") or {}).get("severity_status") or "BLOCKED_PROVENANCE"),
        "reference_raster_sha256": str(img_meta.get("reference_raster_sha256") or ""),
        "image_width": int(img_meta.get("width") or 0),
        "image_height": int(img_meta.get("height") or 0),
        "active_models_count": int(ai_results.get("active_models_operational") or 0),
        "summary_json": {
            "summary": ai_results.get("summary") or {},
            "clinical_governance": ai_results.get("clinical_governance") or {},
            "provider_selection": ai_results.get("provider_selection") or {},
            "warnings": ai_results.get("warnings") or [],
            "timings_ms": ai_results.get("timings_ms") or {},
            "experimental_5ia_qa_attached": is_exp,
            "experimental_policy_id": (ai_results.get("experimental_dual_roi_5ia") or {}).get("policy_id"),
            "experimental_internal_run_id": (ai_results.get("experimental_dual_roi_5ia") or {}).get("experimental_internal_run_id"),
        },
        "payload_json": ai_results,
        "model_runs": ai_results.get("model_runs") or [],
        "roi_provenance": ai_results.get("roi_provenance") or [],
    }

    try:
        db_resp = client.post(
            f"{settings.CLINIC_SERVICE_URL}/internal/radiographs/{radiograph_id}/analysis-runs",
            headers=headers,
            json=db_payload,
        )
        if db_resp.status_code in (200, 201):
            res_body = db_resp.json()
            if res_body.get("idempotent_reused") and isinstance(res_body.get("payload"), dict):
                return res_body["payload"]
    except Exception:
        pass

    # Persistencia inmutable por run ID + puntero compatible legado
    storage = get_storage_adapter()
    storage.write_json("radiographs", f"{radiograph_id}_{run_uuid_str}_analysis.json", ai_results)

    if isinstance(ai_results.get("experimental_dual_roi_5ia"), dict):
        storage.write_json(
            "radiographs",
            f"{radiograph_id}_{run_uuid_str}_experimental_5ia.json",
            ai_results["experimental_dual_roi_5ia"],
        )

    storage.write_json("radiographs", f"{radiograph_id}_analysis.json", ai_results)

    return ai_results


@router.post("/radiographs/{radiograph_id}/analyze")
def analyze_radiograph_endpoint(
    radiograph_id: str,
    idempotency_key: Optional[str] = None,
    experimental_5ia_mode: bool = False,
    enable_multiscale_sectorial: bool = True,
    sectorial_strategy: str = "SECTOR_2_TEETH",
    token_payload: dict = Depends(verify_bearer_token),
):
    """
    HU0019-AI: Ejecuta inferencia coordinada v2 (Tooth V12, Findings V29, Caries V26.1,
    Attention U-Net V31 y compuerta Fail-Closed/Provenance de EfficientNet-B0).
    Cada solicitud crea un analysis_run_id único salvo reintento con idempotency_key idéntica.
    """
    caller_role = (token_payload.get("role") or "").upper()
    if caller_role == "PATIENT":
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Operación no autorizada: Los pacientes no tienen permisos para ejecutar análisis de Inteligencia Artificial."
        )
    if experimental_5ia_mode and not (
        settings.is_experimental_5ia_qa_allowed() or settings.DENTISCAN_CLOUD_RESEARCH_5IA_ENABLED
    ):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Modalidad experimental 5-IA deshabilitada o prohibida en este entorno.",
        )
    # O-082: Bloquear análisis IA si membresía vencida
    dentist_id = token_payload.get("sub")
    check_dentist_write_subscription(dentist_id)

    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}

    with httpx.Client(timeout=130.0) as client:
        clinic_id, _ = _get_dentist_clinic_id(token_payload, client, headers)

        cloud_research_context = None
        exp_scope = None
        if experimental_5ia_mode:
            authorized, exp_scope, auth_detail = settings.authorize_5ia_execution(
                token_payload=token_payload,
                clinic_id=str(clinic_id),
            )
            if not authorized:
                raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail=auth_detail)

        # 1. Consultar detalle de la radiografía en Clinic Service
        rad_resp = client.get(
            f"{settings.CLINIC_SERVICE_URL}/internal/radiographs/{radiograph_id}",
            headers=headers,
        )
        if rad_resp.status_code != 200:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Radiografía no encontrada.")

        rad_data = rad_resp.json()
        patient_id = rad_data["patient_id"]

        if experimental_5ia_mode and exp_scope == "CLOUD_RESEARCH_5IA":
            if settings.CLOUD_RESEARCH_REQUIRE_NON_TEST_DATA:
                orig_name_l = str(rad_data.get("original_filename") or "").lower()
                notes_l = str(rad_data.get("notes") or "").lower()
                if any(tok in orig_name_l or tok in notes_l for tok in ("reserved_test", "holdout_test", "test_split", "eval_test")):
                    raise HTTPException(
                        status_code=status.HTTP_403_FORBIDDEN,
                        detail="Dato bloqueado: el conjunto de evaluación reservado no está permitido en investigación cloud.",
                    )
            cloud_research_context = settings.build_cloud_research_context_token(
                user_id=str(dentist_id or ""),
                dentist_email=str(token_payload.get("email") or ""),
                clinic_id=str(clinic_id),
                radiograph_id=str(radiograph_id),
            )

        # HU0052 CA4: Verificar acceso de la clínica al paciente
        _verify_patient_clinic_access(patient_id, clinic_id, client, headers)

        # Verificar idempotencia previa en BD si se envió idempotency_key (aislada por placa/paciente/modalidad)
        if idempotency_key:
            try:
                runs_resp = client.get(
                    f"{settings.CLINIC_SERVICE_URL}/internal/radiographs/{radiograph_id}/analysis-runs",
                    headers=headers,
                )
                if runs_resp.status_code == 200:
                    for item in runs_resp.json():
                        det_resp = client.get(
                            f"{settings.CLINIC_SERVICE_URL}/internal/radiographs/{radiograph_id}/analysis-runs/{item['id']}",
                            headers=headers,
                        )
                        if det_resp.status_code == 200:
                            cand_payload = det_resp.json().get("payload") or {}
                            if (
                                cand_payload.get("gateway_idempotency_key") == idempotency_key
                                and str(cand_payload.get("radiograph_id") or "") == str(radiograph_id)
                                and str(cand_payload.get("patient_id") or "") == str(patient_id)
                                and bool(isinstance(cand_payload.get("experimental_dual_roi_5ia"), dict)) == bool(experimental_5ia_mode)
                            ):
                                return cand_payload
            except Exception:
                pass

        # 2. Localizar archivo anónimo en backend configurado (Local o S3)
        anon_filename = rad_data["anonymized_filename"]
        try:
            image_bytes = get_storage_adapter().read_bytes("radiographs", anon_filename)
        except StorageIntegrityError:
            raise HTTPException(status_code=status.HTTP_500_INTERNAL_SERVER_ERROR, detail="Error de integridad SHA-256 al recuperar radiografía.")
        if image_bytes is None:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail=f"Archivo físico de radiografía no encontrado en servidor: {anon_filename}"
            )

        run_uuid_str = str(uuid.uuid4())
        # 3. Invocar orquestador v2 (sin sobrescribir umbrales oficiales con 0.15)
        ai_results = _call_ai_inference_service(
            image_bytes=image_bytes,
            filename=anon_filename,
            patient_id=str(patient_id),
            radiograph_id=radiograph_id,
            dentist_id=str(dentist_id),
            analysis_run_id=run_uuid_str,
            idempotency_key=idempotency_key,
            experimental_5ia_mode=experimental_5ia_mode,
            enable_multiscale_sectorial=enable_multiscale_sectorial,
            sectorial_strategy=sectorial_strategy,
            cloud_research_context=cloud_research_context,
        )
        if idempotency_key:
            ai_results["gateway_idempotency_key"] = idempotency_key

        # 4. Persistir ejecución inmutable (BD Postgres V19 + artefactos por run_id)
        ai_results = _persist_panoramic_analysis_run(
            client=client,
            headers=headers,
            radiograph_id=radiograph_id,
            clinic_id=str(clinic_id),
            patient_id=str(patient_id),
            dentist_id=str(dentist_id),
            ai_results=ai_results,
            run_uuid_str=run_uuid_str,
            idempotency_key=idempotency_key,
        )

        # 5. Actualizar ai_status en clinic_schema.patient_radiographs
        is_failed = str(ai_results.get("status", "")).upper() == "FAILED"
        client.patch(
            f"{settings.CLINIC_SERVICE_URL}/internal/radiographs/{radiograph_id}/status",
            headers=headers,
            params={"clinic_id": clinic_id},
            json={"ai_status": "FAILED" if is_failed else "COMPLETED"}
        )

        # 6. Registrar en línea de tiempo clínica
        teeth_count = len(ai_results.get("teeth", []))
        caries_count = len(ai_results.get("caries_suspicions", []))
        findings_count = len(ai_results.get("other_findings", []))
        client.post(
            f"{settings.CLINIC_SERVICE_URL}/internal/patients/{patient_id}/clinical-events",
            headers=headers,
            params={"clinic_id": clinic_id},
            json={
                "event_type": "XRAY",
                "title": "Análisis IA Panorámica Ejecutado (v2)",
                "description": (
                    f"Ejecución {run_uuid_str[:8]}: {teeth_count} piezas FDI, "
                    f"{caries_count} sospechas caries, {findings_count} hallazgos complementarios "
                    f"({ai_results.get('aggregate_status', 'PARTIAL')}). Pendiente validación."
                ),
                "details_json": json.dumps({
                    "analysis_id": ai_results.get("analysis_id"),
                    "analysis_run_id": run_uuid_str,
                    "aggregate_status": ai_results.get("aggregate_status"),
                    "teeth_count": teeth_count,
                    "caries_count": caries_count,
                    "other_findings_count": findings_count,
                }),
                "dentist_id": dentist_id,
            },
        )

        return ai_results


@router.get("/radiographs/{radiograph_id}/experimental-crops/{analysis_run_id}/{filename}")
def get_qa_experimental_crop_proxy(
    radiograph_id: str,
    analysis_run_id: str,
    filename: str,
    token_payload: dict = Depends(verify_bearer_token),
):
    """
    Proxy QA autenticado para recortes experimentales ROI-A / ROI-B:
    restringe el acceso al odontólogo QA autorizado de la clínica dueña de la placa
    y valida la correspondencia exacta con un recorte generado para ese analysis_run_id.
    """
    if (token_payload.get("role") or "").upper() == "PATIENT":
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Acceso denegado: los pacientes no pueden consultar artefactos experimentales.",
        )
    if not (settings.is_experimental_5ia_qa_allowed() or settings.DENTISCAN_CLOUD_RESEARCH_5IA_ENABLED):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Modalidad experimental 5-IA deshabilitada o prohibida en este entorno.",
        )
    if (
        ".." in analysis_run_id
        or ".." in filename
        or not _SAFE_EXPERIMENTAL_ID_RE.match(analysis_run_id)
        or not _SAFE_EXPERIMENTAL_PNG_RE.match(filename)
    ):
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Identificador o nombre de recorte inválido.")

    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=15.0) as client:
        clinic_id, _ = _get_dentist_clinic_id(token_payload, client, headers)
        authorized, crop_scope, auth_detail = settings.authorize_5ia_execution(
            token_payload=token_payload,
            clinic_id=str(clinic_id),
        )
        if not authorized:
            raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail=auth_detail)
        ai_req_headers = dict(headers)
        if crop_scope == "CLOUD_RESEARCH_5IA":
            ai_req_headers["X-Cloud-Research-Context"] = settings.build_cloud_research_context_token(
                user_id=str(token_payload.get("sub") or ""),
                dentist_email=str(token_payload.get("email") or ""),
                clinic_id=str(clinic_id),
                radiograph_id=str(radiograph_id),
            )
        rad_resp = client.get(
            f"{settings.CLINIC_SERVICE_URL}/internal/radiographs/{radiograph_id}",
            headers=headers,
        )
        if rad_resp.status_code != 200:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Radiografía no encontrada.")
        rad_data = rad_resp.json()
        _verify_patient_clinic_access(rad_data["patient_id"], clinic_id, client, headers)

        analysis_payload, _ = _load_authoritative_analysis_for_review(
            client=client,
            headers=headers,
            radiograph_id=radiograph_id,
            patient_id=str(rad_data["patient_id"]),
            requested_run_id=analysis_run_id,
        )
        if not isinstance(analysis_payload, dict) or not isinstance(analysis_payload.get("experimental_dual_roi_5ia"), dict):
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Corrida experimental 5-IA no encontrada.")

        ext = analysis_payload["experimental_dual_roi_5ia"]
        allowed_filenames = set()
        for dec in ext.get("lesion_dual_roi_decisions") or []:
            if not isinstance(dec, dict):
                continue
            for side in ("roi_a", "roi_b"):
                fn = (dec.get(side) or {}).get("crop_png_filename")
                if isinstance(fn, str):
                    allowed_filenames.add(fn)
        if filename not in allowed_filenames:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail="Recorte experimental no autorizado o no perteneciente a este análisis.",
            )

        candidate_run_dirs = [
            cand for cand in (analysis_run_id, ext.get("experimental_internal_run_id"))
            if isinstance(cand, str) and _SAFE_EXPERIMENTAL_ID_RE.match(cand)
        ]
        ai_urls = [
            settings.AI_INFERENCE_SERVICE_URL,
            "http://host.docker.internal:8008",
            "http://127.0.0.1:8008",
            "http://localhost:8008",
        ]
        for ai_base in ai_urls:
            for rdir in candidate_run_dirs:
                try:
                    crop_resp = client.get(
                        f"{ai_base}/api/v1/experimental/panoramic/crops/{rdir}/{filename}",
                        headers=ai_req_headers,
                    )
                    if crop_resp.status_code == 200:
                        return Response(content=crop_resp.content, media_type="image/png")
                    if crop_resp.status_code == 403:
                        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Acceso denegado a recortes experimentales.")
                except HTTPException:
                    raise
                except Exception:
                    continue

    raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Recorte experimental no disponible en disco.")


@router.get("/radiographs/{radiograph_id}/analysis-runs")
def list_radiograph_analysis_runs_endpoint(
    radiograph_id: str,
    token_payload: dict = Depends(verify_bearer_token),
):
    """Lista todas las ejecuciones históricas inmutables de IA para una radiografía."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=8.0) as client:
        clinic_id, _ = _get_dentist_clinic_id(token_payload, client, headers)
        rad_resp = client.get(
            f"{settings.CLINIC_SERVICE_URL}/internal/radiographs/{radiograph_id}",
            headers=headers,
        )
        if rad_resp.status_code != 200:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Radiografía no encontrada.")
        _verify_patient_clinic_access(rad_resp.json()["patient_id"], clinic_id, client, headers)

        runs_resp = client.get(
            f"{settings.CLINIC_SERVICE_URL}/internal/radiographs/{radiograph_id}/analysis-runs",
            headers=headers,
        )
        if runs_resp.status_code == 200:
            return {"radiograph_id": radiograph_id, "runs": runs_resp.json()}
        return {"radiograph_id": radiograph_id, "runs": []}


@router.get("/radiographs/{radiograph_id}/analysis")
def get_radiograph_analysis_endpoint(
    radiograph_id: str,
    analysis_run_id: Optional[str] = None,
    token_payload: dict = Depends(verify_bearer_token),
):
    """Consulta los resultados de inferencia de IA previamente guardados (BD V19 o fallback archivo)."""
    analysis_data = None
    target_rad_id = radiograph_id

    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    # 0. Consultar primero registro inmutable en Postgres V19
    try:
        with httpx.Client(timeout=6.0) as client:
            target_key = analysis_run_id or "latest"
            db_resp = client.get(
                f"{settings.CLINIC_SERVICE_URL}/internal/radiographs/{radiograph_id}/analysis-runs/{target_key}",
                headers=headers,
            )
            if db_resp.status_code == 200:
                payload_cand = db_resp.json().get("payload")
                if isinstance(payload_cand, dict) and payload_cand:
                    analysis_data = payload_cand
                    target_rad_id = analysis_data.get("radiograph_id") or radiograph_id
    except Exception:
        pass

    # 1. Intentar cargar por nombre directo si no vino desde V19 DB
    storage = get_storage_adapter()
    if analysis_data is None and analysis_run_id:
        try:
            cand = storage.read_json("radiographs", f"{radiograph_id}_{analysis_run_id}_analysis.json")
            if isinstance(cand, dict):
                analysis_data = cand
                target_rad_id = analysis_data.get("radiograph_id") or radiograph_id
        except Exception:
            analysis_data = None

    if analysis_data is None:
        try:
            cand = storage.read_json("radiographs", f"{radiograph_id}_analysis.json")
            if isinstance(cand, dict):
                analysis_data = cand
                target_rad_id = analysis_data.get("radiograph_id") or radiograph_id
        except Exception:
            analysis_data = None

    # 2. Si no se encontró por nombre directo, buscar si el identificador corresponde a un analysis_id
    if analysis_data is None:
        try:
            for fname in storage.list_keys("radiographs", suffix="_analysis.json"):
                try:
                    candidate = storage.read_json("radiographs", fname)
                    if isinstance(candidate, dict) and (
                        candidate.get("analysis_id") == radiograph_id
                        or candidate.get("radiograph_id") == radiograph_id
                    ):
                        analysis_data = candidate
                        target_rad_id = candidate.get("radiograph_id") or fname.split("_analysis.json")[0]
                        break
                except Exception:
                    continue
        except Exception:
            pass

    # 3. Si se localizó el análisis, validar autorización y enriquecer con image_url y revisiones clínicas
    if analysis_data is not None:
        analysis_data["radiograph_id"] = target_rad_id
        headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
        with httpx.Client(timeout=5.0) as client:
            rad_info = _verify_radiograph_caller_access(target_rad_id, token_payload, client, headers)
            if not analysis_data.get("image_url"):
                analysis_data["image_url"] = rad_info.get("image_url")
            if not analysis_data.get("patient_id"):
                analysis_data["patient_id"] = rad_info.get("patient_id")

            # Inyectar hallazgos revisados y manuales si existe el archivo de review
            try:
                rev_data = storage.read_json("radiographs", f"{target_rad_id}_review.json")
                if isinstance(rev_data, dict):
                    analysis_data["reviewed_findings"] = rev_data.get("reviewed_findings", [])
                    analysis_data["findings_review"] = rev_data.get("findings_review", [])
                    analysis_data["manual_findings"] = rev_data.get("manual_findings", [])
                    analysis_data["review_status"] = rev_data.get("status")
                    if rev_data.get("review_id") or rev_data.get("id"):
                        analysis_data["review_id"] = rev_data.get("review_id") or rev_data.get("id")
                    if rev_data.get("dentist_id"):
                        analysis_data["dentist_id"] = rev_data.get("dentist_id")
            except Exception:
                pass

            # Inyectar información del odontólogo responsable
            d_id = analysis_data.get("dentist_id") or analysis_data.get("odontologist_id")
            try:
                d_info = _resolve_dentist_display_info(d_id, client, headers)
                analysis_data["dentist_name"] = d_info["dentist_name"]
                analysis_data["professional_name"] = d_info["professional_name"]
                analysis_data["cop_number"] = d_info["cop_number"]
                analysis_data["specialty"] = d_info["specialty"]
            except Exception:
                analysis_data["dentist_name"] = "Dr. Carlos Valdivia QA"
                analysis_data["professional_name"] = "Dr. Carlos Valdivia QA"

        return analysis_data

    # 4. Si no existe archivo físico de análisis, validar acceso y comprobar estado en clinic_service
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=5.0) as client:
        rad_data = _verify_radiograph_caller_access(radiograph_id, token_payload, client, headers)
        if rad_data.get("ai_status") == "NO_AI_ANALYSIS":
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail="La radiografía aún no ha sido analizada con Inteligencia Artificial."
            )
        return {
            "status": rad_data.get("ai_status", "PENDING"),
            "radiograph_id": radiograph_id,
            "image_url": rad_data.get("image_url"),
            "patient_id": rad_data.get("patient_id"),
            "message": "Análisis en procesamiento o no disponible."
        }


def _run_ai_analysis_background(
    radiograph_id: str,
    dentist_id: str,
    clinic_id: str,
    patient_id: str,
    anon_filename: str,
    run_uuid_str: Optional[str] = None,
    idempotency_key: Optional[str] = None,
    experimental_5ia_mode: bool = False,
    enable_multiscale_sectorial: bool = True,
    sectorial_strategy: str = "SECTOR_2_TEETH",
    cloud_research_context: Optional[str] = None,
):
    """Tarea en background para ejecutar inferencia de IA v2 sin bloquear la respuesta HTTP."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    eff_run_id = run_uuid_str or str(uuid.uuid4())
    try:
        image_bytes = get_storage_adapter().read_bytes("radiographs", anon_filename)
        if image_bytes is None:
            raise FileNotFoundError(f"Archivo de radiografía no encontrado: {anon_filename}")

        ai_results = _call_ai_inference_service(
            image_bytes=image_bytes,
            filename=anon_filename,
            patient_id=str(patient_id),
            radiograph_id=radiograph_id,
            dentist_id=str(dentist_id),
            analysis_run_id=eff_run_id,
            idempotency_key=idempotency_key,
            experimental_5ia_mode=experimental_5ia_mode,
            enable_multiscale_sectorial=enable_multiscale_sectorial,
            sectorial_strategy=sectorial_strategy,
            cloud_research_context=cloud_research_context,
        )
        if idempotency_key:
            ai_results["gateway_idempotency_key"] = idempotency_key

        with httpx.Client(timeout=15.0) as client:
            ai_results = _persist_panoramic_analysis_run(
                client=client,
                headers=headers,
                radiograph_id=radiograph_id,
                clinic_id=str(clinic_id),
                patient_id=str(patient_id),
                dentist_id=str(dentist_id),
                ai_results=ai_results,
                run_uuid_str=eff_run_id,
                idempotency_key=idempotency_key,
            )

            is_failed = str(ai_results.get("status", "")).upper() == "FAILED"
            client.patch(
                f"{settings.CLINIC_SERVICE_URL}/internal/radiographs/{radiograph_id}/status",
                headers=headers,
                params={"clinic_id": clinic_id},
                json={"ai_status": "FAILED" if is_failed else "COMPLETED"}
            )
            teeth_count = len(ai_results.get("teeth", []))
            caries_count = len(ai_results.get("caries_suspicions", []))
            findings_count = len(ai_results.get("other_findings", []))
            client.post(
                f"{settings.CLINIC_SERVICE_URL}/internal/patients/{patient_id}/clinical-events",
                headers=headers,
                params={"clinic_id": clinic_id},
                json={
                    "event_type": "XRAY",
                    "title": "Análisis IA Panorámica Ejecutado (v2)",
                    "description": (
                        f"Ejecución {eff_run_id[:8]}: {teeth_count} piezas FDI, "
                        f"{caries_count} sospechas caries, {findings_count} hallazgos complementarios "
                        f"({ai_results.get('aggregate_status', 'PARTIAL')}). Pendiente validación."
                    ),
                    "details_json": json.dumps({
                        "analysis_id": ai_results.get("analysis_id"),
                        "analysis_run_id": eff_run_id,
                        "aggregate_status": ai_results.get("aggregate_status"),
                        "teeth_count": teeth_count,
                        "caries_count": caries_count,
                        "other_findings_count": findings_count,
                    }),
                    "dentist_id": dentist_id,
                }
            )

            # Notificación al odontólogo (Tipo 3: Radiografía y análisis IA finalizado)
            p_name = "Paciente"
            try:
                p_resp = client.get(
                    f"{settings.CLINIC_SERVICE_URL}/internal/patients/{patient_id}",
                    headers=headers,
                    params={"clinic_id": clinic_id}
                )
                if p_resp.status_code == 200:
                    p_info = p_resp.json()
                    p_name = f"{p_info.get('first_name', '')} {p_info.get('last_name', '')}".strip() or "Paciente"
            except Exception:
                pass

            client.post(
                f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/notifications",
                headers=headers,
                json={
                    "recipient_user_id": str(dentist_id),
                    "recipient_role": "DENTIST",
                    "title": "Análisis radiográfico finalizado",
                    "message": f"La radiografía de {p_name} está lista para revisión odontológica.",
                    "notification_type": "RADIOGRAPH_ANALYSIS_COMPLETED",
                    "resource_type": "RADIOGRAPH",
                    "resource_id": f"{patient_id}:{radiograph_id}",
                }
            )
    except Exception as e:
        try:
            with httpx.Client(timeout=10.0) as client:
                client.patch(
                    f"{settings.CLINIC_SERVICE_URL}/internal/radiographs/{radiograph_id}/status",
                    headers=headers,
                    params={"clinic_id": clinic_id},
                    json={"ai_status": "FAILED"}
                )
        except Exception:
            pass


@router.post("/radiographs/{radiograph_id}/analyze-async", status_code=status.HTTP_202_ACCEPTED)
def analyze_radiograph_async_endpoint(
    radiograph_id: str,
    background_tasks: BackgroundTasks,
    force_new_run: bool = False,
    idempotency_key: Optional[str] = None,
    experimental_5ia_mode: bool = False,
    enable_multiscale_sectorial: bool = True,
    sectorial_strategy: str = "SECTOR_2_TEETH",
    token_payload: dict = Depends(verify_bearer_token),
):
    """
    O-053 / O-005 / O-058: Inicia el pipeline de inferencia de IA v2 en segundo plano.
    Actualiza inmediatamente ai_status a 'PROCESSING' y retorna HTTP 202 con job_id y analysis_run_id.
    Si force_new_run=True genera un nuevo analysis_run_id histórico sin sobrescribir revisiones/planes previos.
    """
    caller_role = (token_payload.get("role") or "").upper()
    if caller_role == "PATIENT":
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Operación no autorizada: Los pacientes no tienen permisos para ejecutar análisis de Inteligencia Artificial."
        )
    if experimental_5ia_mode and not (
        settings.is_experimental_5ia_qa_allowed() or settings.DENTISCAN_CLOUD_RESEARCH_5IA_ENABLED
    ):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Modalidad experimental 5-IA deshabilitada o prohibida en este entorno.",
        )
    # O-082: Bloquear análisis IA si membresía vencida
    dentist_id = token_payload.get("sub")
    check_dentist_write_subscription(dentist_id)

    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}

    with httpx.Client(timeout=10.0) as client:
        clinic_id, _ = _get_dentist_clinic_id(token_payload, client, headers)

        cloud_research_context = None
        exp_scope = None
        if experimental_5ia_mode:
            authorized, exp_scope, auth_detail = settings.authorize_5ia_execution(
                token_payload=token_payload,
                clinic_id=str(clinic_id),
            )
            if not authorized:
                raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail=auth_detail)

        rad_resp = client.get(
            f"{settings.CLINIC_SERVICE_URL}/internal/radiographs/{radiograph_id}",
            headers=headers,
        )
        if rad_resp.status_code != 200:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Radiografía no encontrada.")

        rad_data = rad_resp.json()
        patient_id = rad_data["patient_id"]
        anon_filename = rad_data["anonymized_filename"]
        current_ai_status = (rad_data.get("ai_status") or "").upper()

        if experimental_5ia_mode and exp_scope == "CLOUD_RESEARCH_5IA":
            if settings.CLOUD_RESEARCH_REQUIRE_NON_TEST_DATA:
                orig_name_l = str(rad_data.get("original_filename") or "").lower()
                notes_l = str(rad_data.get("notes") or "").lower()
                if any(tok in orig_name_l or tok in notes_l for tok in ("reserved_test", "holdout_test", "test_split", "eval_test")):
                    raise HTTPException(
                        status_code=status.HTTP_403_FORBIDDEN,
                        detail="Dato bloqueado: el conjunto de evaluación reservado no está permitido en investigación cloud.",
                    )
            cloud_research_context = settings.build_cloud_research_context_token(
                user_id=str(dentist_id or ""),
                dentist_email=str(token_payload.get("email") or ""),
                clinic_id=str(clinic_id),
                radiograph_id=str(radiograph_id),
            )

        _verify_patient_clinic_access(patient_id, clinic_id, client, headers)

        # Idempotencia aislada por placa, paciente, modalidad e idempotency_key
        if idempotency_key:
            try:
                runs_resp = client.get(
                    f"{settings.CLINIC_SERVICE_URL}/internal/radiographs/{radiograph_id}/analysis-runs",
                    headers=headers,
                )
                if runs_resp.status_code == 200:
                    for item in runs_resp.json():
                        det_resp = client.get(
                            f"{settings.CLINIC_SERVICE_URL}/internal/radiographs/{radiograph_id}/analysis-runs/{item['id']}",
                            headers=headers,
                        )
                        if det_resp.status_code == 200:
                            cand_payload = det_resp.json().get("payload") or {}
                            if (
                                cand_payload.get("gateway_idempotency_key") == idempotency_key
                                and str(cand_payload.get("radiograph_id") or "") == str(radiograph_id)
                                and str(cand_payload.get("patient_id") or "") == str(patient_id)
                                and bool(isinstance(cand_payload.get("experimental_dual_roi_5ia"), dict)) == bool(experimental_5ia_mode)
                            ):
                                return {
                                    "status": "COMPLETED",
                                    "job_id": f"job_xray_{radiograph_id[:8]}_idempotent",
                                    "analysis_run_id": item.get("id") or cand_payload.get("analysis_run_id"),
                                    "radiograph_id": radiograph_id,
                                    "patient_id": patient_id,
                                    "idempotent_reused": True,
                                    "message": "Análisis recuperado por clave de idempotencia.",
                                }
            except Exception:
                pass

        # Idempotencia contra pulsaciones repetidas o reintentos
        if current_ai_status in ("PROCESSING", "ANALYZING", "IN_PROGRESS"):
            return {
                "status": "PROCESSING",
                "job_id": f"job_xray_{radiograph_id[:8]}_active",
                "radiograph_id": radiograph_id,
                "patient_id": patient_id,
                "message": "El análisis ya se encuentra en proceso.",
            }
        elif current_ai_status in ("COMPLETED", "SUCCESS") and not force_new_run:
            return {
                "status": "COMPLETED",
                "job_id": f"job_xray_{radiograph_id[:8]}_completed",
                "radiograph_id": radiograph_id,
                "patient_id": patient_id,
                "message": "El análisis ya ha finalizado exitosamente.",
            }

        # Marcar inmediatamente ai_status = 'PROCESSING' en Clinic Service
        client.patch(
            f"{settings.CLINIC_SERVICE_URL}/internal/radiographs/{radiograph_id}/status",
            headers=headers,
            params={"clinic_id": clinic_id},
            json={"ai_status": "PROCESSING"}
        )

        run_uuid_str = str(uuid.uuid4())
        job_id = f"job_xray_{radiograph_id[:8]}_{int(datetime.now(timezone.utc).timestamp())}"

        background_tasks.add_task(
            _run_ai_analysis_background,
            radiograph_id=radiograph_id,
            dentist_id=str(dentist_id),
            clinic_id=str(clinic_id),
            patient_id=str(patient_id),
            anon_filename=anon_filename,
            run_uuid_str=run_uuid_str,
            idempotency_key=idempotency_key,
            experimental_5ia_mode=experimental_5ia_mode,
            enable_multiscale_sectorial=enable_multiscale_sectorial,
            sectorial_strategy=sectorial_strategy,
            cloud_research_context=cloud_research_context,
        )

        return {
            "status": "PROCESSING",
            "job_id": job_id,
            "analysis_run_id": run_uuid_str,
            "radiograph_id": radiograph_id,
            "patient_id": patient_id,
            "message": "Análisis coordinado de radiografía iniciado en segundo plano (v2).",
        }


@router.get("/radiographs/{radiograph_id}/job-status")
def get_radiograph_job_status(
    radiograph_id: str,
    token_payload: dict = Depends(verify_bearer_token),
):
    """
    O-058: Consulta el estado en tiempo real del procesamiento de una radiografía.
    Retorna ai_status (PROCESSING, COMPLETED, FAILED, NO_AI_ANALYSIS), progreso estimado y resultados.
    """
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=10.0) as client:
        clinic_id, _ = _get_dentist_clinic_id(token_payload, client, headers)
        rad_resp = client.get(
            f"{settings.CLINIC_SERVICE_URL}/internal/radiographs/{radiograph_id}",
            headers=headers,
        )
        if rad_resp.status_code != 200:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Radiografía no encontrada.")

        rad_data = rad_resp.json()
        _verify_patient_clinic_access(str(rad_data.get("patient_id") or ""), clinic_id, client, headers)
        ai_st = (rad_data.get("ai_status") or "NO_AI_ANALYSIS").upper()

        analysis_path = os.path.join(MEDIA_DIR, f"{radiograph_id}_analysis.json")
        has_analysis_file = os.path.isfile(analysis_path)

        if ai_st in ("PROCESSING", "ANALYZING", "IN_PROGRESS"):
            progress = 65
            current_step = "Inferencia con red neuronal YOLO11 y segmentación U-Net en curso..."
            is_done = False
        elif ai_st in ("COMPLETED", "SUCCESS") or has_analysis_file:
            progress = 100
            current_step = "Inferencia completada con éxito."
            is_done = True
            if has_analysis_file and ai_st not in ("COMPLETED", "SUCCESS"):
                try:
                    client.patch(
                        f"{settings.CLINIC_SERVICE_URL}/internal/radiographs/{radiograph_id}/status",
                        headers=headers,
                        params={"clinic_id": clinic_id},
                        json={"ai_status": "COMPLETED"}
                    )
                    ai_st = "COMPLETED"
                except Exception:
                    pass
        elif ai_st == "FAILED":
            progress = 0
            current_step = "Error en el pipeline de inferencia."
            is_done = False
        else:
            progress = 0
            current_step = "Pendiente de análisis."
            is_done = False

        return {
            "radiograph_id": radiograph_id,
            "patient_id": rad_data.get("patient_id"),
            "ai_status": ai_st,
            "progress_percent": progress,
            "current_step": current_step,
            "is_completed": is_done,
            "image_url": rad_data.get("image_url"),
        }


@router.get("/radiographs/{radiograph_id}/anonymization-record")
def get_radiograph_anonymization_record(
    radiograph_id: str,
    token_payload: dict = Depends(verify_bearer_token),
):
    """
    O-135: Registro de Trazabilidad de Anonimización de la radiografía (Figma 1984:74217).
    Devuelve los datos de auditoría técnica, hash criptográfico de archivo y confirmación de despojo PHI.
    """
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=5.0) as client:
        clinic_id, _ = _get_dentist_clinic_id(token_payload, client, headers)
        rad_resp = client.get(
            f"{settings.CLINIC_SERVICE_URL}/internal/radiographs/{radiograph_id}",
            headers=headers,
        )
        if rad_resp.status_code != 200:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Radiografía no encontrada.")

        rad_data = rad_resp.json()
        _verify_patient_clinic_access(rad_data["patient_id"], clinic_id, client, headers)

        return {
            "radiograph_id": rad_data["id"],
            "patient_id": rad_data["patient_id"],
            "clinic_id": rad_data["clinic_id"],
            "is_anonymized": rad_data.get("is_anonymized", True),
            "anonymization_status": "COMPLETED" if rad_data.get("is_anonymized") else "FAILED",
            "anonymized_filename": rad_data["anonymized_filename"],
            "original_filename": rad_data["original_filename"],
            "file_format": rad_data["file_format"],
            "file_size_bytes": rad_data["file_size_bytes"],
            "image_url": rad_data["image_url"],
            "ai_status": rad_data["ai_status"],
            "procedure_version": "v1.2.0-PHI-REMOVAL-PILLOW-PYDICOM",
            "stripped_metadata": [
                "PatientName (0010,0010)",
                "PatientID (0010,0020)",
                "PatientBirthDate (0010,0030)",
                "PatientSex (0010,0040)",
                "InstitutionName (0008,0080)",
                "ReferringPhysicianName (0008,0090)",
                "StudyDate (0008,0020)",
                "EXIF GPS / Device Metadata"
            ],
            "hash_algorithm": "SHA-256",
            "created_at": rad_data["created_at"],
            "updated_at": rad_data["updated_at"],
        }


@router.post("/radiographs/{radiograph_id}/review")
def review_radiograph_findings_endpoint(
    radiograph_id: str,
    payload: RadiographReviewPayload,
    token_payload: dict = Depends(verify_bearer_token),
):
    """
    HU0020-AI: Validación del odontólogo.
    El odontólogo confirma, corrige o descarta las sospechas de la IA.
    Actualiza el odontograma (tooth_states) y la línea de tiempo del paciente.
    Conserva separadamente la predicción original de la IA para trazabilidad y bioética.
    """
    caller_role = (token_payload.get("role") or "").upper()
    if caller_role == "PATIENT":
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Operación no autorizada: Los pacientes no tienen permisos para validar ni modificar hallazgos clínicos (modo solo lectura)."
        )

    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    dentist_id = token_payload.get("sub")
    check_dentist_write_subscription(dentist_id)

    with httpx.Client(timeout=10.0) as client:
        clinic_id, _ = _get_dentist_clinic_id(token_payload, client, headers)

        rad_resp = client.get(
            f"{settings.CLINIC_SERVICE_URL}/internal/radiographs/{radiograph_id}",
            headers=headers,
        )
        if rad_resp.status_code != 200:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Radiografía no encontrada.")

        rad_data = rad_resp.json()
        patient_id = rad_data["patient_id"]
        _verify_patient_clinic_access(patient_id, clinic_id, client, headers)

        # 1. Guardar dictamen del odontólogo separado e append-only (BD V19 + archivo compatible)
        # V5: Vincular estrictamente al análisis revisado y verificar referencias en servidor.
        extra_payload = payload.model_dump()
        requested_run_ref = _clean_optional_text(extra_payload.get("analysis_run_id"))
        server_analysis_payload, analysis_run_ref = _load_authoritative_analysis_for_review(
            client=client,
            headers=headers,
            radiograph_id=radiograph_id,
            patient_id=str(patient_id),
            requested_run_id=requested_run_ref,
        )

        normalized_findings = [
            _normalize_reviewed_finding_traceability(
                f.model_dump(),
                server_analysis_payload=server_analysis_payload,
                require_server_verification=True,
                is_treatment_item=False,
            )
            for f in payload.reviewed_findings
        ]
        normalized_findings_review = (
            [
                _normalize_reviewed_finding_traceability(
                    item,
                    server_analysis_payload=server_analysis_payload,
                    require_server_verification=True,
                    is_treatment_item=False,
                )
                if isinstance(item, dict)
                else item
                for item in payload.findings_review
            ]
            if payload.findings_review is not None
            else normalized_findings
        )
        normalized_treatments = [
            _normalize_reviewed_finding_traceability(
                item,
                server_analysis_payload=server_analysis_payload,
                require_server_verification=True,
                is_treatment_item=True,
            )
            if isinstance(item, dict)
            else item
            for item in (payload.additional_treatments or [])
        ]

        review_record = {
            "radiograph_id": radiograph_id,
            "analysis_run_id": analysis_run_ref,
            "patient_id": str(patient_id),
            "clinic_id": str(clinic_id),
            "dentist_id": str(dentist_id),
            "reviewed_at": datetime.now(timezone.utc).isoformat(),
            "reviewed_findings": normalized_findings,
            "findings_review": normalized_findings_review,
            "manual_findings": payload.manual_findings or [],
            "additional_treatments": normalized_treatments,
            "general_notes": payload.general_notes or payload.clinical_notes,
            "status": "VALIDATED_BY_DENTIST"
        }

        db_review_id: Optional[str] = None
        try:
            rev_post = client.post(
                f"{settings.CLINIC_SERVICE_URL}/internal/radiographs/{radiograph_id}/professional-reviews",
                headers=headers,
                json=review_record,
            )
            if rev_post.status_code in (200, 201):
                created_rev = rev_post.json()
                db_review_id = _clean_optional_text(created_rev.get("id"))
                if db_review_id:
                    review_record["id"] = db_review_id
                    review_record["review_id"] = db_review_id
                if created_rev.get("created_at"):
                    review_record["reviewed_at"] = created_rev["created_at"]
                if created_rev.get("analysis_run_id"):
                    review_record["analysis_run_id"] = created_rev["analysis_run_id"]
        except Exception:
            pass

        get_storage_adapter().write_json("radiographs", f"{radiograph_id}_review.json", review_record)

        # 2. Actualizar tooth_states en PostgreSQL para cada diente confirmado o corregido
        confirmed_count = 0
        for f in payload.reviewed_findings:
            if f.action in ("CONFIRMED", "CORRECTED") and f.tooth_fdi:
                tooth_num = int(f.tooth_fdi)
                if 11 <= tooth_num <= 48:
                    try:
                        sev_tag = f" [Severidad: {f.severity}]" if f.severity else ""
                        client.patch(
                            f"{settings.CLINIC_SERVICE_URL}/internal/patients/{patient_id}/tooth-states/{tooth_num}",
                            headers=headers,
                            params={"clinic_id": clinic_id},
                            json={
                                "status": "ALERT",
                                "condition_notes": f"Caries confirmada por odontólogo (placa {radiograph_id}){sev_tag}: {f.notes or 'Sospecha confirmada'}"
                            }
                        )
                        confirmed_count += 1
                    except Exception:
                        pass

        # 3. Registrar en la línea de tiempo clínica
        client.post(
            f"{settings.CLINIC_SERVICE_URL}/internal/patients/{patient_id}/clinical-events",
            headers=headers,
            params={"clinic_id": clinic_id},
            json={
                "event_type": "DIAGNOSIS",
                "title": "Validación Odontológica de Radiografía Panorámica",
                "description": f"Odontólogo validó {len(normalized_findings)} hallazgos ({confirmed_count} confirmados/corregidos en odontograma).",
                "details_json": json.dumps({
                    "radiograph_id": radiograph_id,
                    "review_id": db_review_id,
                    "analysis_run_id": review_record["analysis_run_id"],
                    "confirmed_count": confirmed_count,
                }),
                "dentist_id": dentist_id,
            },
        )

        return {
            "status": "REVIEW_SAVED",
            "id": db_review_id,
            "review_id": db_review_id,
            "radiograph_id": radiograph_id,
            "analysis_run_id": review_record["analysis_run_id"],
            "dentist_id": str(dentist_id),
            "reviewed_findings_count": len(normalized_findings),
            "confirmed_teeth_count": confirmed_count,
            "reviewed_at": review_record["reviewed_at"],
            "reviewed_findings": normalized_findings,
        }


@router.get("/radiographs/{radiograph_id}/review")
def get_radiograph_review_endpoint(
    radiograph_id: str,
    token_payload: dict = Depends(verify_bearer_token),
):
    """Consulta la validación y decisiones del odontólogo sobre la radiografía."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=5.0) as client:
        _verify_radiograph_caller_access(radiograph_id, token_payload, client, headers)
    try:
        with httpx.Client(timeout=5.0) as client:
            rev_resp = client.get(
                f"{settings.CLINIC_SERVICE_URL}/internal/radiographs/{radiograph_id}/professional-reviews/latest",
                headers=headers,
            )
            if rev_resp.status_code == 200:
                rev_json = rev_resp.json()
                if rev_json.get("id") and not rev_json.get("review_id"):
                    rev_json["review_id"] = rev_json["id"]
                return rev_json
    except Exception:
        pass

    rev_data = get_storage_adapter().read_json("radiographs", f"{radiograph_id}_review.json")
    if rev_data is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Aún no se ha registrado una validación profesional para esta radiografía."
        )

    return rev_data


@router.post("/panoramic/analyze")
async def direct_panoramic_analysis(
    file: UploadFile = File(..., description="Imagen radiográfica en JPG/PNG"),
    patient_id: Optional[str] = Form(None),
    radiograph_id: Optional[str] = Form(None),
    token_payload: dict = Depends(verify_bearer_token),
):
    """Endpoint de análisis panorámico directo con subida de archivo multipart."""
    raw_bytes = await _read_upload_bounded(file, MAX_FILE_SIZE)

    dentist_id = token_payload.get("sub")
    check_dentist_write_subscription(dentist_id)
    return _call_ai_inference_service(
        image_bytes=raw_bytes,
        filename=file.filename or "panoramic.png",
        patient_id=patient_id,
        radiograph_id=radiograph_id,
        dentist_id=dentist_id
    )
