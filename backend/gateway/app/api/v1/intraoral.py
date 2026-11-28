"""
backend/gateway/app/api/v1/intraoral.py
Módulo de Fotografías Intraorales y Triaje IA para Pacientes (DentiScan Mobile - Flujo P-005).
Orquesta los 5 modelos de IA intraoral:
1. YOLO11-Seg (Caries, Dientes, Cavidad, Fisura)
2. YOLO11-Cam (Caries, Cavidad, Empaste, Normal, Placa, Tinción)
3. YOLO11-Caries2 (Caries visual)
4. YOLO11-OralDisease (Cálculo, Cáncer [suprimido bioéticamente], Úlcera, Gingivitis)
5. YOLO11-Cls (Triaje Global y Nivel de Sospecha)
"""

import os
import io
import uuid
import hashlib
import json
from datetime import datetime
from typing import Optional, List, Dict, Any
import httpx
from PIL import Image, ImageOps
from pydantic import BaseModel, Field
from fastapi import APIRouter, Depends, HTTPException, status, UploadFile, File, Form, Body
from fastapi.responses import Response
from app.core.config import settings
from app.core.security import verify_bearer_token, verify_bearer_token_optional, require_media_access, check_dentist_write_subscription
from app.core.storage import StorageIntegrityError, StorageSecurityError, get_storage_adapter
from app.api.v1.patients import _get_dentist_clinic_id, _verify_patient_clinic_access

router = APIRouter(prefix="/api/v1", tags=["Intraoral Photos & Patient AI Triage"])

INTRAORAL_MEDIA_DIR = os.path.join(os.getcwd(), "media", "intraoral")
os.makedirs(INTRAORAL_MEDIA_DIR, exist_ok=True)

ALLOWED_EXTENSIONS = {".jpg", ".jpeg", ".png"}
MAX_FILE_SIZE = 20 * 1024 * 1024  # 20 MB

LABEL_ES_MAPPING = {
    # YOLO11-Cam & YOLO11-Seg & Caries2
    "caries": "Posible caries",
    "cavity": "Cavidad visible",
    "crack": "Fisura / Grieta",
    "tooth": "Pieza dental",
    "filling": "Restauración / Empaste",
    "normal": "Estructura normal",
    "plaque": "Placa bacteriana",
    "stain": "Tinción / Mancha",
    # Oral Disease
    "calculus": "Cálculo / Sarro dental",
    "cancer": "Hallazgo tisular (suprimido)",
    "gingivitis": "Gingivitis / Inflamación",
    "ulcer": "Úlcera oral",
    # Classification Triage
    "hypodontia": "Posible ausencia dental",
    "mouth ulcer": "Úlcera bucal",
    "tooth discoloration": "Alteración de color / Mancha dental",
}


def translate_label_es(label: str) -> str:
    if not label:
        return ""
    cleaned = label.strip().lower()
    return LABEL_ES_MAPPING.get(cleaned, label)


def _enrich_ai_response_with_spanish(ai_response: Dict[str, Any]) -> Dict[str, Any]:
    """Agrega traducciones y descripciones en español a los hallazgos y triaje."""
    # 1. Triaje
    triage = ai_response.get("triage_classification")
    if isinstance(triage, dict):
        top_pred = triage.get("top_prediction", "")
        triage["top_prediction_es"] = translate_label_es(top_pred)

    # 2. Findings
    findings = ai_response.get("findings", [])
    if isinstance(findings, list):
        for f in findings:
            if isinstance(f, dict):
                f["label_es"] = translate_label_es(f.get("label", ""))

    # 3. Tooth segmentations
    teeth = ai_response.get("tooth_segmentations", [])
    if isinstance(teeth, list):
        for t in teeth:
            if isinstance(t, dict):
                t["label_es"] = translate_label_es(t.get("label", ""))

    # 4. Grouped findings
    grouped = ai_response.get("grouped_findings", {})
    if isinstance(grouped, dict):
        for flist in grouped.values():
            if isinstance(flist, list):
                for f in flist:
                    if isinstance(f, dict):
                        f["label_es"] = translate_label_es(f.get("label", ""))

    return ai_response


MAX_INTRAORAL_PIXELS = 36_000_000


async def _read_intraoral_bounded(upload: UploadFile, max_bytes: int = MAX_FILE_SIZE) -> bytes:
    chunk_size = 1024 * 1024  # 1 MiB
    buf = bytearray()
    while True:
        chunk = await upload.read(chunk_size)
        if not chunk:
            break
        if len(buf) + len(chunk) > max_bytes:
            raise HTTPException(
                status_code=status.HTTP_413_REQUEST_ENTITY_TOO_LARGE,
                detail="Imagen excede el tamaño máximo permitido de 20 MB.",
            )
        buf.extend(chunk)
    return bytes(buf)


def _anonymize_intraoral_bytes(raw_bytes: bytes, filename: str) -> tuple[bytes, str]:
    """Eliminación estricta de metadatos EXIF / GPS / Fabricante del smartphone sin pico de memoria."""
    raw_img = None
    transposed_img = None
    converted_img = None
    clean_img = None
    prev_max_pixels = Image.MAX_IMAGE_PIXELS
    Image.MAX_IMAGE_PIXELS = MAX_INTRAORAL_PIXELS
    try:
        raw_img = Image.open(io.BytesIO(raw_bytes))
        w, h = raw_img.size
        if w <= 0 or h <= 0 or (w * h) > MAX_INTRAORAL_PIXELS:
            raise ValueError("Resolución de fotografía intraoral fuera de límites seguros.")
        raw_img.load()
        transposed_img = ImageOps.exif_transpose(raw_img)
        converted_img = transposed_img.convert("RGB") if transposed_img.mode != "RGB" else transposed_img
        tw, th = converted_img.size
        pixel_bytes = converted_img.tobytes()
        clean_img = Image.frombytes("RGB", (tw, th), pixel_bytes)
        del pixel_bytes

        output_buffer = io.BytesIO()
        clean_img.save(output_buffer, format="PNG")
        clean_bytes = output_buffer.getvalue()
        output_buffer.close()

        file_hash = hashlib.sha256(clean_bytes).hexdigest()[:16]
        anonymized_filename = f"anon_intra_{file_hash}_{uuid.uuid4().hex[:8]}.png"

        return clean_bytes, anonymized_filename
    except Exception as e:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail=f"Fotografía intraoral inválida o no procesable: {str(e)}. Se bloquea por seguridad."
        )
    finally:
        Image.MAX_IMAGE_PIXELS = prev_max_pixels
        for handle in (clean_img, converted_img, transposed_img, raw_img):
            if handle is not None:
                try:
                    handle.close()
                except Exception:
                    pass


def _call_intraoral_ai_service(
    image_bytes: bytes,
    filename: str,
    photo_view: str = "frontal",
    patient_id: Optional[str] = None,
    allow_research_mode: bool = False,
    custom_roi: Optional[Any] = None,
    roi_applied: Optional[str] = "true",
    image_coordinate_space: Optional[str] = "CLINICAL_CROP",
) -> Dict[str, Any]:
    """Llama al microservicio de inferencia de IA intraoral (5 modelos)."""
    urls = [
        f"{settings.AI_INFERENCE_SERVICE_URL}/api/v1/intraoral/analyze",
        "http://host.docker.internal:8008/api/v1/intraoral/analyze",
        "http://127.0.0.1:8008/api/v1/intraoral/analyze",
        "http://localhost:8008/api/v1/intraoral/analyze",
    ]

    files = {"file": (filename, image_bytes, "image/png")}
    data = {
        "photo_view": photo_view,
        "patient_id": patient_id or "",
        "allow_research_mode": "true" if allow_research_mode else "false",
        "conf_threshold": "0.25",
        "iou_threshold": "0.45",
    }
    if custom_roi:
        data["custom_roi"] = json.dumps(custom_roi) if isinstance(custom_roi, dict) else str(custom_roi)
    if roi_applied:
        data["roi_applied"] = str(roi_applied)
    if image_coordinate_space:
        data["image_coordinate_space"] = str(image_coordinate_space)

    last_err = None
    for url in urls:
        try:
            with httpx.Client(timeout=60.0) as client:
                resp = client.post(url, files=files, data=data)
                if resp.status_code == 200:
                    result = resp.json()
                    return _enrich_ai_response_with_spanish(result)
        except Exception as e:
            last_err = e
            continue

    raise HTTPException(
        status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
        detail=f"Servicio de IA Intraoral no disponible: {last_err}"
    )


class ReviewIntraoralEvaluationRequest(BaseModel):
    dentist_notes: str = Field(..., min_length=2, max_length=1000)
    review_status: str = Field("REVIEWED", description="REVIEWED, PENDING_REVIEW")


# ==============================================================================
# 1. EVALUACIÓN INTRAORAL COMPLETA DE 3 FOTOGRAFÍAS (FRONTAL, SUPERIOR, INFERIOR)
# ==============================================================================

@router.post("/patients/{patient_id}/intraoral-evaluations", status_code=status.HTTP_201_CREATED)
async def create_patient_intraoral_evaluation(
    patient_id: str,
    file_frontal: Optional[UploadFile] = File(None, description="Fotografía intraoral frontal"),
    file_superior: Optional[UploadFile] = File(None, description="Fotografía intraoral arcada superior"),
    file_inferior: Optional[UploadFile] = File(None, description="Fotografía intraoral arcada inferior"),
    frontal_photo: Optional[UploadFile] = File(None, description="Fotografía intraoral frontal (alias)"),
    superior_photo: Optional[UploadFile] = File(None, description="Fotografía intraoral arcada superior (alias)"),
    inferior_photo: Optional[UploadFile] = File(None, description="Fotografía intraoral arcada inferior (alias)"),
    notes: Optional[str] = Form(None, description="Observaciones preliminares del paciente"),
    allow_research_mode: bool = Form(False),
    photo_origins: Optional[str] = Form(None, description="Orígenes de captura por vista (CAMERA o GALLERY)"),
    custom_rois: Optional[str] = Form(None, description="Coordenadas ROI por vista"),
    photo_transformations: Optional[str] = Form(None, description="Transformaciones geométricas por vista"),
    roi_applied: Optional[str] = Form("true", description="Indica si la imagen ya fue recortada a la ROI clínica en cliente"),
    image_coordinate_space: Optional[str] = Form("CLINICAL_CROP", description="Espacio de coordenadas de la imagen enviada"),
    token_payload: dict = Depends(verify_bearer_token),
):
    """
    HU0009 / HU0010: Evaluación fotográfica intraoral completa (3 Vistas).
    Recibe Frontal, Superior e Inferior -> Despoja EXIF -> Ejecuta 5 modelos IA por vista
    -> Consolida resultados -> Persiste en PostgreSQL QA.
    """
    parsed_origins: Dict[str, str] = {}
    if photo_origins:
        try:
            parsed_origins = json.loads(photo_origins) if isinstance(photo_origins, str) else photo_origins
        except Exception:
            parsed_origins = {}

    parsed_rois: Dict[str, Any] = {}
    if custom_rois:
        try:
            parsed_rois = json.loads(custom_rois) if isinstance(custom_rois, str) else custom_rois
        except Exception:
            parsed_rois = {}

    parsed_transforms: Dict[str, Any] = {}
    if photo_transformations:
        try:
            parsed_transforms = json.loads(photo_transformations) if isinstance(photo_transformations, str) else photo_transformations
        except Exception:
            parsed_transforms = {}

    f_frontal = file_frontal or frontal_photo
    f_superior = file_superior or superior_photo
    f_inferior = file_inferior or inferior_photo
    if not f_frontal or not f_superior or not f_inferior:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Se requieren las tres fotografías intraorales: frontal, superior e inferior."
        )
    incoming_files = [
        ("frontal", f_frontal),
        ("superior", f_superior),
        ("inferior", f_inferior),
    ]

    # Validar formatos y tamaños
    for view_name, upload in incoming_files:
        ext = os.path.splitext(upload.filename)[1].lower() if upload.filename else ""
        if ext not in ALLOWED_EXTENSIONS:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail=f"Formato no compatible en fotografía {view_name}. Solo se admiten JPG o PNG."
            )

    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}

    with httpx.Client(timeout=90.0) as client:
        caller_role = token_payload.get("role", "PATIENT")
        caller_user_id = token_payload.get("sub")

        # 1. Resolver y validar paciente y clínica vinculada
        clinic_id = None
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
            real_patient_id = pat_data.get("id")
            clinic_id = pat_data.get("clinic_id")
        else:
            clinic_id, user_id = _get_dentist_clinic_id(token_payload, client, headers)
            check_dentist_write_subscription(user_id)
            pat_data = _verify_patient_clinic_access(patient_id, clinic_id, client, headers)
            real_patient_id = pat_data.get("id")

        evaluation_id = f"eval_{uuid.uuid4().hex[:12]}"
        views_results: Dict[str, Any] = {}
        total_findings = 0
        total_teeth_segmented = 0

        # 2. Procesar cada una de las 3 fotografías (lectura por bloques para proteger RAM)
        for view_name, upload in incoming_files:
            raw_content = await _read_intraoral_bounded(upload, MAX_FILE_SIZE)

            clean_bytes, anon_filename = _anonymize_intraoral_bytes(raw_content, upload.filename or f"{view_name}.png")
            get_storage_adapter().save_bytes("intraoral", anon_filename, clean_bytes, content_type="image/png")

            image_url = f"/api/v1/media/intraoral/{anon_filename}"

            view_custom_roi = parsed_rois.get(view_name)
            ai_resp = _call_intraoral_ai_service(
                image_bytes=clean_bytes,
                filename=anon_filename,
                photo_view=view_name,
                patient_id=str(real_patient_id),
                allow_research_mode=allow_research_mode,
                custom_roi=view_custom_roi,
                roi_applied=roi_applied,
                image_coordinate_space=image_coordinate_space,
            )

            photo_source = parsed_origins.get(view_name, "CAMERA").upper()
            views_results[view_name] = {
                "photo_view": view_name,
                "photo_source": photo_source,
                "image_url": image_url,
                "analysis_id": ai_resp.get("analysis_id"),
                "roi": ai_resp.get("roi"),
                "custom_roi": view_custom_roi,
                "transformations": parsed_transforms.get(view_name),
                "image_quality": ai_resp.get("image_quality"),
                "triage_classification": ai_resp.get("triage_classification"),
                "findings": ai_resp.get("findings", []),
                "tooth_segmentations": ai_resp.get("tooth_segmentations", []),
                "caries_extension": ai_resp.get("caries_extension"),
                "grouped_findings": ai_resp.get("grouped_findings", {}),
                "summary": ai_resp.get("summary"),
            }

            total_findings += len(ai_resp.get("findings", []))
            total_teeth_segmented += len(ai_resp.get("tooth_segmentations", []))

        # 2.1 Calcular métrica consolidada de extensión de caries y agrupación inter-vistas
        consolidated_evaluable_teeth = sum(
            v.get("caries_extension", {}).get("teeth_evaluated_count", 0) for v in views_results.values()
        )
        consolidated_teeth_with_caries = sum(
            v.get("caries_extension", {}).get("teeth_with_caries_count", 0) for v in views_results.values()
        )
        if consolidated_evaluable_teeth > 0:
            c_pct = round((consolidated_teeth_with_caries / float(consolidated_evaluable_teeth)) * 100.0, 1)
            c_is_calc = True
            if c_pct == 0.0:
                c_code, c_label = "SIN_SOSPECHAS", "Sin sospechas detectadas"
            elif c_pct <= 15.0:
                c_code, c_label = "ATENCION_BAJA", "Atención baja"
            elif c_pct <= 30.0:
                c_code, c_label = "ATENCION_MODERADA", "Atención moderada"
            elif c_pct <= 50.0:
                c_code, c_label = "ATENCION_ALTA", "Atención alta"
            else:
                c_code, c_label = "ATENCION_MUY_ALTA", "Atención muy alta"
            c_explanation = f"{consolidated_teeth_with_caries} de {consolidated_evaluable_teeth} piezas evaluables observadas con sospecha ({c_pct}%)."
        else:
            c_pct = None
            c_is_calc = False
            c_code, c_label = "EVALUACION_INSUFICIENTE", "Extensión no calculable"
            c_explanation = "No fue posible establecer de manera fiable el número de piezas evaluables en las 3 vistas."

        consolidated_caries_extension = {
            "is_calculable": c_is_calc,
            "percentage": c_pct,
            "teeth_evaluated_count": consolidated_evaluable_teeth,
            "teeth_with_caries_count": consolidated_teeth_with_caries,
            "attention_level": c_code,
            "attention_label": c_label,
            "explanation": c_explanation,
            "clinical_advisory": "Métrica orientativa de extensión de hallazgos preliminares (NO VALIDADA CLÍNICAMENTE). No constituye prevalencia epidemiológica ni diagnóstico formal."
        }

        consolidated_grouped_findings = {
            "posibles_caries": [],
            "placa_sarro": [],
            "inflamacion_gingival": [],
            "otras_observaciones": []
        }
        for v in views_results.values():
            grp = v.get("grouped_findings", {})
            for grp_key in consolidated_grouped_findings:
                consolidated_grouped_findings[grp_key].extend(grp.get(grp_key, []))

        # 3. Construir contrato formal consolidado de evaluación
        eval_payload = {
            "evaluation_id": evaluation_id,
            "patient_id": str(real_patient_id),
            "clinic_id": str(clinic_id) if clinic_id else None,
            "created_at": datetime.utcnow().isoformat(),
            "status": "COMPLETED",
            "review_status": "DRAFT",
            "dentist_notes": None,
            "reviewed_at": None,
            "patient_notes": notes,
            "views": views_results,
            "summary": {
                "total_findings_count": total_findings,
                "total_teeth_segmented": total_teeth_segmented,
                "views_analyzed": ["frontal", "superior", "inferior"],
                "caries_extension": consolidated_caries_extension,
                "grouped_findings": consolidated_grouped_findings,
                "grouped_findings_counts": {
                    "posibles_caries": len(consolidated_grouped_findings["posibles_caries"]),
                    "placa_sarro": len(consolidated_grouped_findings["placa_sarro"]),
                    "inflamacion_gingival": len(consolidated_grouped_findings["inflamacion_gingival"]),
                    "otras_observaciones": len(consolidated_grouped_findings["otras_observaciones"])
                }
            },
            "clinical_governance": {
                "requires_odontological_review": True,
                "preliminary_screening_only": True,
                "disclaimer": (
                    "Inferencia preliminar de visión artificial sobre fotografías intraorales (3 vistas) para "
                    "cribado preventivo. Bajo ninguna circunstancia constituye diagnóstico odontológico formal. "
                    "No sustituye la evaluación clínica presencial ni el examen radiográfico de profundidad."
                ),
                "limitations": [
                    "No detecta caries interproximales ocultas.",
                    "No asigna numeración FDI en fotografías RGB.",
                    "No determina severidad radiográfica D1-D4.",
                    "Requiere confirmación presencial por cirujano dentista."
                ]
            }
        }

        # 4. Persistir en PostgreSQL QA (clinic_schema.clinical_events)
        event_id = None
        if clinic_id:
            event_body = {
                "dentist_id": None if caller_role == "PATIENT" else caller_user_id,
                "event_type": "EVALUATION",
                "title": "Evaluación Fotográfica Intraoral (3 Vistas)",
                "description": f"Evaluación fotográfica completada. Vistas: Frontal, Superior, Inferior. Hallazgos totales: {total_findings}.",
                "details_json": json.dumps(eval_payload),
            }
            try:
                ev_resp = client.post(
                    f"{settings.CLINIC_SERVICE_URL}/internal/patients/{real_patient_id}/clinical-events",
                    headers=headers,
                    params={"clinic_id": clinic_id},
                    json=event_body,
                )
                if ev_resp.status_code == 201:
                    event_id = ev_resp.json().get("id")
            except Exception as ev_err:
                print(f"[Intraoral Gateway] Advertencia al persistir clinical-event: {ev_err}")

        eval_payload["persisted_event_id"] = event_id
        return eval_payload


# ==============================================================================
# 2. HISTORIAL DE EVALUACIONES INTRAORALES DEL PACIENTE
# ==============================================================================

@router.get("/patients/{patient_id}/intraoral-evaluations", status_code=status.HTTP_200_OK)
def list_patient_intraoral_evaluations(
    patient_id: str,
    token_payload: dict = Depends(verify_bearer_token),
):
    """Retorna la lista histórica de evaluaciones fotográficas intraorales del paciente."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}

    with httpx.Client(timeout=30.0) as client:
        caller_role = token_payload.get("role", "PATIENT")
        caller_user_id = token_payload.get("sub")

        clinic_id = None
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
                return []
            real_patient_id = pat_resp.json().get("id")
            clinic_id = pat_resp.json().get("clinic_id")
        else:
            clinic_id, _ = _get_dentist_clinic_id(token_payload, client, headers)
            pat_data = _verify_patient_clinic_access(patient_id, clinic_id, client, headers)
            real_patient_id = pat_data.get("id")

        params = {"event_type": "EVALUATION"}
        if clinic_id:
            params["clinic_id"] = clinic_id

        ev_resp = client.get(
            f"{settings.CLINIC_SERVICE_URL}/internal/patients/{real_patient_id}/clinical-events",
            headers=headers,
            params=params,
        )

        if ev_resp.status_code != 200:
            return []

        events = ev_resp.json()
        evaluations = []
        for ev in events:
            details_str = ev.get("details_json")
            if not details_str:
                continue
            try:
                data = json.loads(details_str)
                # Verificar si es una evaluación intraoral (posee evaluation_id y views)
                if isinstance(data, dict) and ("evaluation_id" in data or "views" in data):
                    # Si quien consulta es ODONTÓLOGO, solo mostrar las compartidas (PENDING_REVIEW o REVIEWED)
                    if caller_role != "PATIENT" and data.get("review_status") == "DRAFT":
                        continue
                    data["persisted_event_id"] = ev.get("id")
                    evaluations.append(data)
            except Exception:
                continue

        return evaluations


@router.get("/patients/{patient_id}/intraoral-evaluations/{evaluation_id}", status_code=status.HTTP_200_OK)
def get_single_intraoral_evaluation(
    patient_id: str,
    evaluation_id: str,
    token_payload: dict = Depends(verify_bearer_token),
):
    """Obtiene el detalle completo de una evaluación fotográfica intraoral específica."""
    evaluations = list_patient_intraoral_evaluations(patient_id, token_payload)
    for ev in evaluations:
        if ev.get("evaluation_id") == evaluation_id or str(ev.get("persisted_event_id")) == evaluation_id:
            return ev
    raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Evaluación intraoral no encontrada.")


@router.post("/patients/{patient_id}/intraoral-evaluations/{evaluation_id}/share-dentist", status_code=status.HTTP_200_OK)
def share_intraoral_evaluation_with_dentist(
    patient_id: str,
    evaluation_id: str,
    token_payload: dict = Depends(verify_bearer_token),
):
    """
    Acción del Paciente: 'Enviar evaluación a mi odontólogo'.
    Asocia y notifica al expediente clínico vinculado.
    """
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}

    with httpx.Client(timeout=30.0) as client:
        caller_user_id = token_payload.get("sub")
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
            raise HTTPException(status_code=404, detail="Paciente no encontrado.")

        pat_data = pat_resp.json()
        real_patient_id = pat_data.get("id")
        clinic_id = pat_data.get("clinic_id")

        if not clinic_id:
            raise HTTPException(
                status_code=400,
                detail="El paciente no cuenta con una clínica u odontólogo vinculado para enviar la evaluación."
            )

        # Buscar el evento clínico
        ev_resp = client.get(
            f"{settings.CLINIC_SERVICE_URL}/internal/patients/{real_patient_id}/clinical-events",
            headers=headers,
            params={"clinic_id": clinic_id, "event_type": "EVALUATION"},
        )
        if ev_resp.status_code != 200:
            raise HTTPException(status_code=404, detail="No se encontraron eventos clínicos.")

        matching_event = None
        for ev in ev_resp.json():
            try:
                data = json.loads(ev.get("details_json", "{}"))
                if data.get("evaluation_id") == evaluation_id or str(ev.get("id")) == evaluation_id:
                    matching_event = ev
                    break
            except Exception:
                continue

        if not matching_event:
            raise HTTPException(status_code=404, detail="Evaluación no encontrada en el expediente.")

        # Actualizar estado de revisión
        data = json.loads(matching_event["details_json"])
        data["review_status"] = "PENDING_REVIEW"
        data["shared_at"] = datetime.utcnow().isoformat()

        update_body = {
            "title": "Evaluación Fotográfica Intraoral (Enviada a Odontólogo)",
            "description": f"Evaluación compartida por el paciente para revisión clínica. Estado: Pendiente de revisión odontológica.",
            "details_json": json.dumps(data),
        }

        put_resp = client.put(
            f"{settings.CLINIC_SERVICE_URL}/internal/patients/{real_patient_id}/clinical-events/{matching_event['id']}",
            headers=headers,
            json=update_body,
        )

        if put_resp.status_code != 200:
            raise HTTPException(status_code=500, detail="Error al actualizar estado en clínica.")

        # Notificación al odontólogo (Tipo 6: Evaluación intraoral enviada por el paciente)
        try:
            dentist_target = matching_event.get("dentist_id")
            if not dentist_target:
                c_resp = client.get(f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}", headers=headers)
                if c_resp.status_code == 200:
                    dentist_target = c_resp.json().get("professional_id") or clinic_id
                else:
                    dentist_target = clinic_id

            p_name = f"{pat_data.get('first_name', '')} {pat_data.get('last_name', '')}".strip() or "Paciente"
            client.post(
                f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/notifications",
                headers=headers,
                json={
                    "recipient_user_id": str(dentist_target),
                    "recipient_role": "DENTIST",
                    "title": "Nueva evaluación intraoral recibida",
                    "message": f"{p_name} envió una evaluación preliminar para revisión.",
                    "notification_type": "INTRAORAL_EVALUATION_SUBMITTED",
                    "resource_type": "INTRAORAL_EVALUATION",
                    "resource_id": f"{real_patient_id}:{matching_event['id']}",
                }
            )
        except Exception as notif_err:
            print(f"[Intraoral Gateway] Advertencia al emitir notificación al odontólogo: {notif_err}")

        return {
            "success": True,
            "message": "Evaluación fotográfica enviada exitosamente a su odontólogo.",
            "evaluation": data
        }


@router.post("/patients/{patient_id}/intraoral-evaluations/{evaluation_id}/review", status_code=status.HTTP_200_OK)
def review_intraoral_evaluation_by_dentist(
    patient_id: str,
    evaluation_id: str,
    payload: ReviewIntraoralEvaluationRequest,
    token_payload: dict = Depends(verify_bearer_token),
):
    """
    Acción del Odontólogo: Registra sus observaciones clínicas y marca como REVISADA.
    """
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}

    with httpx.Client(timeout=30.0) as client:
        clinic_id, user_id = _get_dentist_clinic_id(token_payload, client, headers)
        check_dentist_write_subscription(user_id)
        pat_data = _verify_patient_clinic_access(patient_id, clinic_id, client, headers)
        real_patient_id = pat_data.get("id")
        dentist_id = token_payload.get("sub")

        ev_resp = client.get(
            f"{settings.CLINIC_SERVICE_URL}/internal/patients/{real_patient_id}/clinical-events",
            headers=headers,
            params={"clinic_id": clinic_id, "event_type": "EVALUATION"},
        )
        if ev_resp.status_code != 200:
            raise HTTPException(status_code=404, detail="No se encontraron eventos clínicos.")

        matching_event = None
        for ev in ev_resp.json():
            try:
                data = json.loads(ev.get("details_json", "{}"))
                if data.get("evaluation_id") == evaluation_id or str(ev.get("id")) == evaluation_id:
                    matching_event = ev
                    break
            except Exception:
                continue

        if not matching_event:
            raise HTTPException(status_code=404, detail="Evaluación no encontrada en el expediente.")

        data = json.loads(matching_event["details_json"])
        data["review_status"] = payload.review_status
        data["dentist_notes"] = payload.dentist_notes
        data["reviewed_at"] = datetime.utcnow().isoformat()
        data["reviewed_by_dentist_id"] = dentist_id

        update_body = {
            "title": "Evaluación Fotográfica Intraoral (Revisada por Odontólogo)",
            "description": f"Revisada clínicamente por el odontólogo. Observaciones: {payload.dentist_notes[:100]}...",
            "details_json": json.dumps(data),
            "dentist_id": dentist_id,
        }

        put_resp = client.put(
            f"{settings.CLINIC_SERVICE_URL}/internal/patients/{real_patient_id}/clinical-events/{matching_event['id']}",
            headers=headers,
            json=update_body,
        )

        if put_resp.status_code != 200:
            raise HTTPException(status_code=500, detail="Error al actualizar revisión en clínica.")

        return {
            "success": True,
            "message": "Revisión clínica registrada exitosamente.",
            "evaluation": data
        }


# ==============================================================================
# 3. ENDPOINTS AUXILIARES Y DE COMPATIBILIDAD
# ==============================================================================

@router.post("/patients/{patient_id}/intraoral-photos/analyze", status_code=status.HTTP_201_CREATED)
async def analyze_patient_intraoral_photo(
    patient_id: str,
    file: UploadFile = File(..., description="Fotografía intraoral (JPG/PNG) tomada con smartphone"),
    photo_view: str = Form("frontal", description="Vista anatómica: frontal, superior, inferior"),
    allow_research_mode: bool = Form(False),
    token_payload: dict = Depends(verify_bearer_token),
):
    """
    HU0009 / HU0010: Análisis individual de fotografía intraoral con 5 modelos.
    """
    caller_role = (token_payload.get("role") or "").upper()
    if caller_role != "PATIENT":
        check_dentist_write_subscription(token_payload.get("sub"))

    ext = os.path.splitext(file.filename)[1].lower() if file.filename else ""
    if ext not in ALLOWED_EXTENSIONS:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Formato no compatible. Solo se admiten archivos de imagen fotográfica (JPG, PNG)."
        )

    raw_content = await _read_intraoral_bounded(file, MAX_FILE_SIZE)

    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}

    with httpx.Client(timeout=65.0) as client:
        caller_role = token_payload.get("role", "PATIENT")
        caller_user_id = token_payload.get("sub")

        # 1. Resolver y validar paciente y clínica
        clinic_id = None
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
            real_patient_id = pat_data.get("id")
            clinic_id = pat_data.get("clinic_id")
        else:
            clinic_id, _ = _get_dentist_clinic_id(token_payload, client, headers)
            pat_data = _verify_patient_clinic_access(patient_id, clinic_id, client, headers)
            real_patient_id = pat_data.get("id")

        # 2. Despojamiento de metadatos EXIF / GPS para privacidad del paciente
        clean_bytes, anonymized_filename = _anonymize_intraoral_bytes(raw_content, file.filename or "intraoral.png")

        # 3. Almacenamiento de imagen anonimizada en backend configurado (Local o S3 privado)
        get_storage_adapter().save_bytes("intraoral", anonymized_filename, clean_bytes, content_type="image/png")

        image_url = f"/api/v1/media/intraoral/{anonymized_filename}"

        # 4. Inferencia con los 5 modelos de IA intraoral + filtro bioético
        ai_response = _call_intraoral_ai_service(
            image_bytes=clean_bytes,
            filename=anonymized_filename,
            photo_view=photo_view,
            patient_id=str(real_patient_id),
            allow_research_mode=allow_research_mode,
        )

        # 5. Persistencia del evento clínico en PostgreSQL QA
        event_id = None
        if clinic_id:
            top_pred = ai_response.get("triage_classification", {}).get("top_prediction", "Normal")
            conf_val = ai_response.get("triage_classification", {}).get("confidence", 0.0)
            f_count = ai_response.get("summary", {}).get("findings_count", 0)

            event_payload = {
                "dentist_id": None if caller_role == "PATIENT" else caller_user_id,
                "event_type": "EVALUATION",
                "title": f"Triaje IA Intraoral ({photo_view.capitalize()})",
                "description": f"Evaluación preliminar: {top_pred} ({conf_val * 100:.1f}%). Hallazgos detectados: {f_count}.",
                "details_json": json.dumps({
                    "analysis_id": ai_response.get("analysis_id"),
                    "image_url": image_url,
                    "photo_view": photo_view,
                    "triage": ai_response.get("triage_classification"),
                    "findings_summary": ai_response.get("summary"),
                    "clinical_governance": ai_response.get("clinical_governance"),
                }),
            }

            try:
                ev_resp = client.post(
                    f"{settings.CLINIC_SERVICE_URL}/internal/patients/{real_patient_id}/clinical-events",
                    headers=headers,
                    params={"clinic_id": clinic_id},
                    json=event_payload,
                )
                if ev_resp.status_code == 201:
                    event_id = ev_resp.json().get("id")
            except Exception as ev_err:
                print(f"[Intraoral Gateway] Advertencia al persistir clinical-event: {ev_err}")

        ai_response["stored_image_url"] = image_url
        ai_response["persisted_event_id"] = event_id
        ai_response["clinic_id"] = str(clinic_id) if clinic_id else None

        return ai_response


@router.get("/media/intraoral/{filename}")
def serve_anonymized_intraoral_photo(
    filename: str,
    token_payload: Optional[dict] = Depends(verify_bearer_token_optional),
):
    """Servicio de imágenes fotográficas intraorales anonimizadas (auth + propiedad clínica/paciente)."""
    require_media_access(token_payload)
    safe_name = os.path.basename(filename)
    if not safe_name or safe_name in (".", ".."):
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Nombre de archivo intraoral invalido.")

    if token_payload:
        headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
        with httpx.Client(timeout=5.0) as client:
            ev_resp = client.get(
                f"{settings.CLINIC_SERVICE_URL}/internal/clinical-events/by-media-filename/{safe_name}",
                headers=headers,
            )
            if ev_resp.status_code == 404:
                raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Fotografía no encontrada.")
            if ev_resp.status_code != 200:
                raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="No autorizado para acceder a esta imagen intraoral.")
            ev_data = ev_resp.json()
            caller_role = (token_payload.get("role") or "DENTIST").upper()
            caller_uid = str(token_payload.get("sub") or "")
            if caller_role == "PATIENT":
                pat_resp = client.get(
                    f"{settings.IDENTITY_SERVICE_URL}/internal/patients/by-user/{caller_uid}",
                    headers=headers,
                )
                caller_ids = {caller_uid}
                if pat_resp.status_code == 200:
                    pdata = pat_resp.json()
                    if pdata.get("id"):
                        caller_ids.add(str(pdata["id"]))
                    if pdata.get("user_id"):
                        caller_ids.add(str(pdata["user_id"]))
                linked = {str(x) for x in (ev_data.get("linked_patient_ids") or [])}
                linked.add(str(ev_data.get("patient_id") or ""))
                if not (caller_ids & linked):
                    raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="No autorizado para ver esta imagen.")
            else:
                clinic_id, _ = _get_dentist_clinic_id(token_payload, client, headers)
                if str(ev_data.get("clinic_id")) != str(clinic_id):
                    raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="No autorizado: imagen pertenece a otra clínica.")

    try:
        data = get_storage_adapter().read_bytes("intraoral", safe_name)
    except StorageSecurityError:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Nombre de archivo intraoral invalido.")
    except StorageIntegrityError:
        raise HTTPException(status_code=status.HTTP_500_INTERNAL_SERVER_ERROR, detail="Discrepancia SHA-256 en fotografia intraoral.")
    if data is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Fotografía no encontrada.")
    return Response(content=data, media_type="image/png", headers={"X-Content-Type-Options": "nosniff"})
