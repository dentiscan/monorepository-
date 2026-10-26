import os
import io
import uuid
import hashlib
from typing import Optional, List
from datetime import datetime, timezone
import httpx
from PIL import Image
from fastapi import APIRouter, Depends, HTTPException, status, UploadFile, File, Form
from fastapi.responses import FileResponse
from pydantic import BaseModel
from app.core.config import settings
from app.core.security import verify_bearer_token
from app.api.v1.patients import _get_dentist_clinic_id, _verify_patient_clinic_access

router = APIRouter(prefix="/api/v1", tags=["Radiographs"])

MEDIA_DIR = os.path.join(os.getcwd(), "media", "radiographs")
os.makedirs(MEDIA_DIR, exist_ok=True)

ALLOWED_EXTENSIONS = {".jpg", ".jpeg", ".png", ".dcm"}
MAX_FILE_SIZE = 20 * 1024 * 1024  # 20 MB (HU0014 CA3)


class ReassignRadiographPayload(BaseModel):
    new_patient_id: str


def _anonymize_image_bytes(raw_bytes: bytes, filename: str) -> tuple[bytes, str]:
    """HU0007 CA1, CA2, CA3, CA4: Limpieza estructural de metadatos sensibles DICOM/EXIF."""
    try:
        # Abre la imagen en memoria y extrae solo la matriz de píxeles
        img = Image.open(io.BytesIO(raw_bytes))
        img.verify()  # Verifica integridad (HU0007 CA2: fallo de anonimización si está corrupto)

        # Reabrir tras verify()
        img = Image.open(io.BytesIO(raw_bytes))
        clean_img = Image.new(img.mode, img.size)
        clean_img.putdata(list(img.getdata()))

        # Guardar en buffer limpio sin ningún tag EXIF o rastro de cabecera
        output_buffer = io.BytesIO()
        clean_img.save(output_buffer, format="PNG")
        clean_bytes = output_buffer.getvalue()

        # Generar nombre anónimo neutral (HU0007 CA4)
        file_hash = hashlib.sha256(clean_bytes).hexdigest()[:16]
        anonymized_filename = f"anon_rad_{file_hash}_{uuid.uuid4().hex[:8]}.png"

        return clean_bytes, anonymized_filename
    except Exception as e:
        # HU0007 CA2: Si está corrupto y no se puede limpiar, se bloquea por seguridad
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail=f"Archivo corrupto o no procesable para anonimización: {str(e)}. Se bloquea el procesamiento por seguridad."
        )


@router.post("/radiographs/upload", status_code=status.HTTP_201_CREATED)
async def upload_radiograph(
    file: UploadFile = File(...),
    patient_id: str = Form(...),
    notes: Optional[str] = Form(None),
    token_payload: dict = Depends(verify_bearer_token),
):
    """HU0014, HU0007, HU0044: Carga, validación, anonimización y asociación de radiografía panorámica."""
    if not patient_id or not patient_id.strip():
        # HU0044 CA3: Sin selección de paciente no se permite guardar
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Debe seleccionar un paciente asociado para la radiografía."
        )

    # 1. HU0014 CA2: Validación estricta de formato compatible
    ext = os.path.splitext(file.filename)[1].lower() if file.filename else ""
    if ext not in ALLOWED_EXTENSIONS:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Formato no compatible. Solo se admiten archivos de imagen radiográfica (DICOM, JPG, PNG)."
        )

    # 2. HU0014 CA3: Validación de tamaño (máximo 20 MB)
    raw_content = await file.read()
    if len(raw_content) > MAX_FILE_SIZE:
        raise HTTPException(
            status_code=status.HTTP_413_REQUEST_ENTITY_TOO_LARGE,
            detail="El archivo excede el tamaño máximo permitido de 20 MB. Seleccione un archivo más ligero o comprímalo."
        )

    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=10.0) as client:
        clinic_id, clinic_name = _get_dentist_clinic_id(token_payload, client, headers)
        dentist_id = token_payload.get("sub")
        # HU0052 CA4: Permiso entre clínicas
        patient = _verify_patient_clinic_access(patient_id, clinic_id, client, headers)

        # 3. HU0007 CA1, CA2, CA4: Limpieza de metadatos sensibles
        clean_bytes, anonymized_filename = _anonymize_image_bytes(raw_content, file.filename or "radiografia.png")

        # 4. Guardar archivo anónimo en almacenamiento seguro
        file_path = os.path.join(MEDIA_DIR, anonymized_filename)
        with open(file_path, "wb") as f:
            f.write(clean_bytes)

        image_url = f"/api/v1/media/radiographs/{anonymized_filename}"

        # 5. Persistir en base de datos PostgreSQL (clinic_schema.patient_radiographs)
        create_payload = {
            "patient_id": patient["id"],
            "clinic_id": clinic_id,
            "dentist_id": dentist_id,
            "original_filename": file.filename or "radiografia.png",
            "anonymized_filename": anonymized_filename,
            "file_format": ext.replace(".", "").upper() if ext else "PNG",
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

        return radiograph_data


@router.get("/patients/{patient_id}/radiographs")
def list_patient_radiographs(
    patient_id: str,
    year: Optional[int] = None,
    token_payload: dict = Depends(verify_bearer_token),
):
    """HU0027: Galería e historial de radiografías previas con filtro temporal por año (CA1, CA3, CA4)."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=5.0) as client:
        clinic_id, _ = _get_dentist_clinic_id(token_payload, client, headers)
        _verify_patient_clinic_access(patient_id, clinic_id, client, headers)

        params = {"clinic_id": clinic_id}
        if year is not None:
            params["year"] = year

        resp = client.get(
            f"{settings.CLINIC_SERVICE_URL}/internal/patients/{patient_id}/radiographs",
            headers=headers,
            params=params,
        )
        if resp.status_code != 200:
            raise HTTPException(status_code=resp.status_code, detail="Error al consultar galería radiográfica.")
        return resp.json()


@router.patch("/radiographs/{radiograph_id}/reassign")
def reassign_radiograph_patient(
    radiograph_id: str,
    payload: ReassignRadiographPayload,
    token_payload: dict = Depends(verify_bearer_token),
):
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
def serve_anonymized_radiograph(filename: str):
    """Servicio de imágenes anonimizadas seguras."""
    file_path = os.path.join(MEDIA_DIR, filename)
    if not os.path.isfile(file_path):
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Imagen no encontrada.")
    return FileResponse(file_path, media_type="image/png")
