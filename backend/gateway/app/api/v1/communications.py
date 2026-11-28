import os
import uuid
import hashlib
import json
from typing import Optional, List, Dict, Any, Union
import httpx
from fastapi import APIRouter, Depends, HTTPException, status, Query, UploadFile, File
from fastapi.responses import Response
from pydantic import BaseModel, Field
from app.core.config import settings
from app.core.security import verify_bearer_token, verify_bearer_token_optional, require_media_access, check_dentist_write_subscription
from app.core.storage import StorageIntegrityError, StorageSecurityError, get_storage_adapter
from app.services.push_service import dispatch_push_notification

router = APIRouter(prefix="/api/v1", tags=["Communications, Orders & Notifications"])

MEDIA_DOCUMENTS_DIR = os.path.join(os.getcwd(), "media", "documents")
os.makedirs(MEDIA_DOCUMENTS_DIR, exist_ok=True)


class SendMessageRequest(BaseModel):
    content: str = Field(..., min_length=1, max_length=2000)
    message_type: str = Field(default="TEXT", max_length=30)
    sender_role: Optional[str] = None
    metadata_json: Optional[Union[Dict[str, Any], str]] = None


class CreateClinicalOrderRequest(BaseModel):
    patient_name: Optional[str] = Field(None, max_length=150)
    concept: str = Field(..., min_length=3, max_length=150)
    description: Optional[str] = None
    amount: float = Field(..., ge=0.0)
    currency: str = Field(default="PEN", max_length=3)
    send_to_chat: bool = True


class UpdateClinicalOrderRequest(BaseModel):
    amount: Optional[float] = Field(None, ge=0.0)
    concept: Optional[str] = Field(None, min_length=3, max_length=150)
    description: Optional[str] = None
    status: Optional[str] = Field(None, pattern="^(PENDIENTE|PAGADA|CANCELADA)$")


class UpdateOrderStatusRequest(BaseModel):
    status: str = Field(..., pattern="^(PENDIENTE|PAGADA|CANCELADA)$")


class GatewayPayAndScheduleRequest(BaseModel):
    appointment_date: str
    start_time: str
    end_time: Optional[str] = None
    payment_method: str = "YAPE"
    payment_method_id: Optional[str] = None
    yape_phone: Optional[str] = None
    yape_approval_code: Optional[str] = None
    card_last_four: Optional[str] = None
    card_brand: Optional[str] = None
    notes: Optional[str] = None



def _get_dentist_clinic_id(token_payload: dict, client: httpx.Client, headers: dict) -> tuple:
    user_id = token_payload.get("sub")
    if not user_id:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Token no contiene identificador de usuario."
        )

    prof_resp = client.get(
        f"{settings.PROFESSIONAL_SERVICE_URL}/internal/professionals/by-user/{user_id}",
        headers=headers,
    )
    if prof_resp.status_code != 200:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Perfil profesional del odontólogo no encontrado."
        )
    prof_data = prof_resp.json()
    prof_id = prof_data["id"]

    clinic_resp = client.get(
        f"{settings.CLINIC_SERVICE_URL}/internal/clinics/by-professional/{prof_id}",
        headers=headers,
    )
    if clinic_resp.status_code != 200:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Clínica asociada al odontólogo no encontrada."
        )
    clinic_data = clinic_resp.json()
    return clinic_data["id"], prof_id, prof_data, user_id


# ============================================================================
# HU0028: Chat Seguro entre Odontólogo y Paciente
# ============================================================================

@router.get("/chat/threads")
def list_chat_threads(
    token_payload: dict = Depends(verify_bearer_token),
):
    """HU0028 CA3: Listar hilos de conversación con badges de no leídos (DENTIST o PATIENT propio)."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    caller_role = (token_payload.get("role") or "DENTIST").upper()
    user_id = str(token_payload.get("sub") or "")
    with httpx.Client(timeout=10.0) as client:
        allowed_patient_ids = None
        if caller_role == "PATIENT":
            pat_resp = client.get(
                f"{settings.IDENTITY_SERVICE_URL}/internal/patients/by-user/{user_id}",
                headers=headers,
            )
            if pat_resp.status_code != 200:
                raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Perfil de paciente no encontrado.")
            pdata = pat_resp.json()
            clinic_id = pdata.get("clinic_id")
            if not clinic_id:
                return []
            allowed_patient_ids = {str(pdata.get("id") or ""), user_id}
        else:
            clinic_id, prof_id, prof_data, _ = _get_dentist_clinic_id(token_payload, client, headers)

        resp = client.get(
            f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/chat/threads",
            headers=headers,
        )
        if resp.status_code != 200:
            raise HTTPException(status_code=resp.status_code, detail=resp.text)
        threads = resp.json()
        if allowed_patient_ids is not None:
            threads = [th for th in threads if str(th.get("patient_id") or "") in allowed_patient_ids]

        # Asegurar que ningún hilo presente el nombre del odontólogo como patient_name
        for th in threads:
            p_id = th.get("patient_id")
            p_name = th.get("patient_name", "")
            try:
                if p_id:
                    p_resp = client.get(f"{settings.IDENTITY_SERVICE_URL}/internal/patients/{p_id}", headers=headers)
                    if p_resp.status_code == 200:
                        p_json = p_resp.json()
                        real_p_name = p_json.get("full_name")
                        if real_p_name and (p_name.startswith("Dr.") or p_name == "Paciente"):
                            th["patient_name"] = real_p_name
                        th["patient_photo_url"] = p_json.get("profile_photo_url")
                        th["recipient_photo_url"] = p_json.get("profile_photo_url")
            except Exception:
                pass
        return threads


from app.api.v1.patients import _verify_patient_clinic_access

@router.get("/patients/{patient_id}/chat")
def get_patient_chat(
    patient_id: str,
    token_payload: dict = Depends(verify_bearer_token),
):
    """HU0028 CA4: Obtener historial completo y persistente del chat con el paciente con autorización estricta e identidades bilaterales."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=10.0) as client:
        caller_role = token_payload.get("role", "DENTIST")
        caller_user_id = token_payload.get("sub")

        if caller_role == "PATIENT":
            pat_resp = client.get(
                f"{settings.IDENTITY_SERVICE_URL}/internal/patients/{patient_id}",
                headers=headers,
            )
            if pat_resp.status_code != 200:
                raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Paciente no encontrado.")
            pat_data = pat_resp.json()
            if str(pat_data.get("user_id")) != str(caller_user_id):
                raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="No autorizado para acceder a este chat.")
            clinic_id = pat_data.get("clinic_id")
            if not clinic_id:
                raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Paciente no vinculado a una clínica.")
            pat_name = pat_data.get("full_name", "Paciente")

            # Obtener datos de la clínica vinculada
            clinic_resp = client.get(
                f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}",
                headers=headers,
            )
            clinic_data = clinic_resp.json() if clinic_resp.status_code == 200 else {}
            clinic_name = clinic_data.get("name", "Clínica Dental DentiScan")
            clinic_prof_id = clinic_data.get("professional_id")

            # Obtener o crear hilo en clinic_service
            chat_params = {"patient_name": pat_name}
            resp = client.get(
                f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/patients/{patient_id}/chat",
                headers=headers,
                params=chat_params,
            )
            if resp.status_code != 200:
                raise HTTPException(status_code=resp.status_code, detail=resp.text)
            chat_result = resp.json()
            thread_data = chat_result.get("thread", {})

            # Resolver odontólogo responsable de la conversación
            assigned_dentist_id = thread_data.get("dentist_id")
            if not assigned_dentist_id:
                app_resp = client.get(
                    f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/appointments",
                    headers=headers,
                    params={"patient_id": patient_id},
                )
                if app_resp.status_code == 200 and isinstance(app_resp.json(), list):
                    for app in app_resp.json():
                        if app.get("dentist_id"):
                            assigned_dentist_id = app.get("dentist_id")
                            break
            if not assigned_dentist_id:
                assigned_dentist_id = clinic_prof_id

            dentist_name = "Odontólogo Responsable"
            dentist_photo_url = None
            if assigned_dentist_id:
                prof_resp = client.get(
                    f"{settings.PROFESSIONAL_SERVICE_URL}/internal/professionals/{assigned_dentist_id}",
                    headers=headers,
                )
                if prof_resp.status_code == 200:
                    prof_data = prof_resp.json()
                    f_name = prof_data.get("first_name", "").strip()
                    l_name = prof_data.get("last_name", "").strip()
                    dentist_name = f"{f_name} {l_name}".strip() or "Odontólogo Responsable"
                    dentist_photo_url = prof_data.get("profile_photo_url")

            patient_photo_url = pat_data.get("profile_photo_url")

            # Enriquecer hilo con datos bilaterales seguros
            thread_data["patient_name"] = pat_name
            thread_data["patient_photo_url"] = patient_photo_url
            thread_data["dentist_id"] = str(assigned_dentist_id) if assigned_dentist_id else None
            thread_data["dentist_name"] = dentist_name
            thread_data["dentist_photo_url"] = dentist_photo_url
            thread_data["clinic_id"] = str(clinic_id)
            thread_data["clinic_name"] = clinic_name
            thread_data["recipient_name"] = dentist_name
            thread_data["recipient_photo_url"] = dentist_photo_url

            chat_result["thread"] = thread_data
            chat_result["patient_name"] = pat_name
            chat_result["patient_photo_url"] = patient_photo_url
            chat_result["dentist_name"] = dentist_name
            chat_result["dentist_photo_url"] = dentist_photo_url
            chat_result["clinic_name"] = clinic_name
            chat_result["recipient_name"] = dentist_name
            chat_result["recipient_photo_url"] = dentist_photo_url
            return chat_result

        else:
            clinic_id, prof_id, prof_data, _ = _get_dentist_clinic_id(token_payload, client, headers)
            _verify_patient_clinic_access(patient_id, clinic_id, client, headers)
            pat_name = "Paciente"
            patient_photo_url = None
            pat_resp = client.get(
                f"{settings.IDENTITY_SERVICE_URL}/internal/patients/{patient_id}",
                headers=headers,
            )
            if pat_resp.status_code == 200:
                pat_json = pat_resp.json()
                pat_name = pat_json.get("full_name", "Paciente")
                patient_photo_url = pat_json.get("profile_photo_url")

            clinic_resp = client.get(
                f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}",
                headers=headers,
            )
            clinic_name = clinic_resp.json().get("name", "Clínica Dental DentiScan") if clinic_resp.status_code == 200 else "Clínica Dental DentiScan"

            f_name = prof_data.get("first_name", "").strip()
            l_name = prof_data.get("last_name", "").strip()
            dentist_name = f"{f_name} {l_name}".strip() or "Odontólogo"
            dentist_photo_url = prof_data.get("profile_photo_url")

            chat_params = {"patient_name": pat_name}
            if prof_id:
                chat_params["dentist_id"] = str(prof_id)

            resp = client.get(
                f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/patients/{patient_id}/chat",
                headers=headers,
                params=chat_params,
            )
            if resp.status_code != 200:
                raise HTTPException(status_code=resp.status_code, detail=resp.text)
            chat_result = resp.json()
            thread_data = chat_result.get("thread", {})

            # Forzar identidad inequívoca del paciente y del profesional
            thread_data["patient_name"] = pat_name
            thread_data["patient_photo_url"] = patient_photo_url
            thread_data["dentist_id"] = str(prof_id)
            thread_data["dentist_name"] = dentist_name
            thread_data["dentist_photo_url"] = dentist_photo_url
            thread_data["clinic_id"] = str(clinic_id)
            thread_data["clinic_name"] = clinic_name
            thread_data["recipient_name"] = pat_name
            thread_data["recipient_photo_url"] = patient_photo_url

            chat_result["thread"] = thread_data
            chat_result["patient_name"] = pat_name
            chat_result["patient_photo_url"] = patient_photo_url
            chat_result["dentist_name"] = dentist_name
            chat_result["dentist_photo_url"] = dentist_photo_url
            chat_result["clinic_name"] = clinic_name
            chat_result["recipient_name"] = pat_name
            chat_result["recipient_photo_url"] = patient_photo_url
            return chat_result


@router.post("/patients/{patient_id}/chat/messages", status_code=status.HTTP_201_CREATED)
def send_chat_message(
    patient_id: str,
    payload: SendMessageRequest,
    token_payload: dict = Depends(verify_bearer_token),
):
    """HU0028 CA1, CA2: Enviar mensaje directo de chat al paciente u odontólogo con despacho Push seguro."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=10.0) as client:
        caller_role = token_payload.get("role", "DENTIST")
        caller_user_id = token_payload.get("sub")

        if caller_role == "PATIENT":
            # 1. El remitente es un paciente autenticado
            pat_resp = client.get(f"{settings.IDENTITY_SERVICE_URL}/internal/patients/{patient_id}", headers=headers)
            if pat_resp.status_code != 200:
                raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Paciente no encontrado.")
            patient_data = pat_resp.json()
            if str(patient_data.get("user_id")) != str(caller_user_id):
                raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="No autorizado para enviar mensajes desde este perfil.")

            clinic_id = patient_data.get("clinic_id")
            if not clinic_id:
                raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Paciente no vinculado a una clínica.")

            sender_type = "PATIENT"
            sender_id = patient_id
            sender_name = patient_data.get("full_name", "Paciente")

            # Identificar al odontólogo titular de la clínica
            clinic_resp = client.get(f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}", headers=headers)
            if clinic_resp.status_code != 200:
                raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Clínica asociada no encontrada.")
            prof_id = clinic_resp.json().get("professional_id")

            prof_resp = client.get(f"{settings.PROFESSIONAL_SERVICE_URL}/internal/professionals/{prof_id}", headers=headers)
            if prof_resp.status_code != 200:
                raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Odontólogo titular no encontrado.")
            dentist_user_id = prof_resp.json().get("user_id")
            recipient_id = str(dentist_user_id)

        else:
            # 2. El remitente es un odontólogo autenticado
            clinic_id, prof_id, prof_data, dentist_user_id = _get_dentist_clinic_id(token_payload, client, headers)
            _verify_patient_clinic_access(patient_id, clinic_id, client, headers)

            pat_resp = client.get(f"{settings.IDENTITY_SERVICE_URL}/internal/patients/{patient_id}", headers=headers)
            patient_data = pat_resp.json() if pat_resp.status_code == 200 else {}

            if payload.sender_role == "PATIENT":
                sender_type = "PATIENT"
                sender_id = patient_id
                sender_name = patient_data.get("full_name", "Paciente")
                recipient_id = str(dentist_user_id)
            else:
                sender_type = "DENTIST"
                sender_id = prof_id
                sender_name = f"Dr. {prof_data.get('first_name', '')} {prof_data.get('last_name', '')}".strip()
                recipient_id = str(patient_data.get("user_id") or patient_id)

        meta_val = payload.metadata_json
        if isinstance(meta_val, (dict, list)):
            meta_val = json.dumps(meta_val)
        elif meta_val is not None and not isinstance(meta_val, str):
            meta_val = str(meta_val)

        internal_payload = {
            "content": payload.content,
            "sender_type": sender_type,
            "sender_id": sender_id,
            "sender_name": sender_name,
            "message_type": payload.message_type,
            "metadata_json": meta_val,
        }

        resp = client.post(
            f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/patients/{patient_id}/chat/messages",
            headers=headers,
            params={"patient_name": sender_name if sender_type == "PATIENT" else (patient_data.get("full_name") if patient_data else None)},
            json=internal_payload,
        )
        if resp.status_code != 201:
            raise HTTPException(status_code=resp.status_code, detail=resp.text)
        chat_data = resp.json()

        # Despacho automático de Notificación Push Real al destinatario
        dispatch_push_notification(
            recipient_user_id=recipient_id,
            title=f"Nuevo mensaje de {sender_name}",
            body=payload.content[:100],
            payload_data={
                "route": f"/chat/{patient_id}",
                "type": "CHAT_MESSAGE",
                "patient_id": patient_id,
                "sender_name": sender_name,
                "sender_type": sender_type,
                "message_id": chat_data.get("id"),
            },
            client=client,
            headers=headers,
        )

        return chat_data


@router.post("/patients/{patient_id}/chat/attachments", status_code=status.HTTP_201_CREATED)
async def upload_chat_attachment(
    patient_id: str,
    file: UploadFile = File(...),
    token_payload: dict = Depends(verify_bearer_token),
):
    """HU0028 CA4 / O-072 / O-132: Subir y persistir adjuntos de documentos clínicos (PDF) para el chat."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=10.0) as client:
        caller_role = token_payload.get("role", "DENTIST")
        if caller_role == "PATIENT":
            pat_resp = client.get(f"{settings.IDENTITY_SERVICE_URL}/internal/patients/{patient_id}", headers=headers)
            if pat_resp.status_code != 200:
                raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Paciente no encontrado.")
        else:
            clinic_id, _, _, _ = _get_dentist_clinic_id(token_payload, client, headers)
            _verify_patient_clinic_access(patient_id, clinic_id, client, headers)

    content = await file.read()
    if len(content) == 0:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="El archivo está vacío.")
    if len(content) > 20 * 1024 * 1024:
        raise HTTPException(status_code=status.HTTP_413_REQUEST_ENTITY_TOO_LARGE, detail="El archivo excede el límite de 20 MB.")
    if not content.startswith(b"%PDF-"):
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="El archivo no es un documento PDF válido.")

    sha256_hash = hashlib.sha256(content).hexdigest()
    orig_name = os.path.basename(file.filename or "Reporte_Clinico.pdf")
    if not orig_name.lower().endswith(".pdf"):
        orig_name += ".pdf"

    safe_name = f"doc_{uuid.uuid4().hex[:12]}_{orig_name}"
    meta = get_storage_adapter().save_bytes("documents", safe_name, content, content_type="application/pdf")

    return {
        "document_url": f"/api/v1/media/documents/{safe_name}",
        "filename": orig_name,
        "size_bytes": len(content),
        "mime": "application/pdf",
        "sha256": meta.sha256,
    }


@router.get("/media/documents/{filename}")
def serve_chat_document(
    filename: str,
    token_payload: Optional[dict] = Depends(verify_bearer_token_optional),
):
    """Descarga y visualización de documentos clínicos autorizados."""
    require_media_access(token_payload)
    try:
        data = get_storage_adapter().read_bytes("documents", filename)
    except StorageSecurityError:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Nombre de documento invalido.")
    except StorageIntegrityError:
        raise HTTPException(status_code=status.HTTP_500_INTERNAL_SERVER_ERROR, detail="Error de integridad SHA-256 del documento.")
    if data is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Documento no encontrado.")
    safe_name = os.path.basename(filename)
    return Response(
        content=data,
        media_type="application/pdf",
        headers={
            "Content-Disposition": f'inline; filename="{safe_name}"',
            "X-Content-Type-Options": "nosniff",
        },
    )


@router.patch("/chat/threads/{thread_id}/read")
def mark_thread_as_read(
    thread_id: str,
    token_payload: dict = Depends(verify_bearer_token),
):
    """HU0028 CA3: Marcar hilo como leído y limpiar globos de notificación (DENTIST y PATIENT)."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    caller_role = (token_payload.get("role") or "DENTIST").upper()
    user_id = str(token_payload.get("sub") or "")
    with httpx.Client(timeout=10.0) as client:
        if caller_role == "PATIENT":
            pat_resp = client.get(
                f"{settings.IDENTITY_SERVICE_URL}/internal/patients/by-user/{user_id}",
                headers=headers,
            )
            if pat_resp.status_code != 200:
                raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Perfil de paciente no encontrado.")
            pat_data = pat_resp.json()
            clinic_id = pat_data.get("clinic_id")
            if not clinic_id:
                raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Paciente sin clínica vinculada.")
            params = {
                "reader_type": "PATIENT",
                "actor_patient_id": str(pat_data.get("id") or user_id),
            }
        else:
            clinic_id, _, _, _ = _get_dentist_clinic_id(token_payload, client, headers)
            params = {"reader_type": "DENTIST"}

        resp = client.patch(
            f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/chat/threads/{thread_id}/read",
            headers=headers,
            params=params,
        )
        if resp.status_code != 200:
            raise HTTPException(status_code=resp.status_code, detail=resp.text)
        return resp.json()


# ============================================================================
# HU0054: Emisión de Órdenes Clínicas al Chat
# ============================================================================

@router.post("/patients/{patient_id}/orders", status_code=status.HTTP_201_CREATED)
def create_clinical_order(
    patient_id: str,
    payload: CreateClinicalOrderRequest,
    token_payload: dict = Depends(verify_bearer_token),
):
    """HU0054 CA1, CA2: Crear orden clínica formal con concepto, monto y envío al chat."""
    # O-082: Bloquear escritura si membresía vencida
    user_id = token_payload.get("sub")
    if (token_payload.get("role") or "").upper() != "PATIENT":
        check_dentist_write_subscription(user_id)
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=10.0) as client:
        clinic_id, prof_id, _, _ = _get_dentist_clinic_id(token_payload, client, headers)
        _verify_patient_clinic_access(patient_id, clinic_id, client, headers)

        p_name = payload.patient_name
        if not p_name:
            pat_resp = client.get(
                f"{settings.IDENTITY_SERVICE_URL}/internal/patients/{patient_id}",
                headers=headers,
            )
            if pat_resp.status_code == 200:
                p_name = pat_resp.json().get("full_name") or "Paciente"
            else:
                p_name = "Paciente"

        internal_payload = {
            "patient_id": patient_id,
            "patient_name": p_name,
            "dentist_id": prof_id,
            "concept": payload.concept,
            "description": payload.description,
            "amount": payload.amount,
            "currency": payload.currency,
            "send_to_chat": payload.send_to_chat,
        }

        resp = client.post(
            f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/patients/{patient_id}/orders",
            headers=headers,
            json=internal_payload,
        )
        if resp.status_code != 201:
            raise HTTPException(status_code=resp.status_code, detail=resp.text)
        order_data = resp.json()

        dispatch_push_notification(
            recipient_user_id=str(patient_id),
            title=f"Nueva Orden Clínica: {payload.concept}",
            body=f"Monto: {payload.currency} S/. {payload.amount:.2f}",
            payload_data={
                "route": "/orders",
                "type": "CLINICAL_ORDER",
                "order_id": order_data.get("id"),
            },
            client=client,
            headers=headers,
        )

        return order_data


@router.get("/patients/{patient_id}/orders")
def list_patient_orders(
    patient_id: str,
    token_payload: dict = Depends(verify_bearer_token),
):
    """HU0054 CA3: Listar órdenes clínicas emitidas para el paciente."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=10.0) as client:
        caller_role = token_payload.get("role", "DENTIST")
        caller_user_id = token_payload.get("sub")

        if caller_role == "PATIENT":
            pat_resp = client.get(
                f"{settings.IDENTITY_SERVICE_URL}/internal/patients/by-user/{caller_user_id}",
                headers=headers,
            )
            if pat_resp.status_code != 200:
                pat_resp = client.get(
                    f"{settings.IDENTITY_SERVICE_URL}/internal/patients/{patient_id}",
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
            resolved_patient_id = pat_data.get("id")
        else:
            clinic_id, _, _, _ = _get_dentist_clinic_id(token_payload, client, headers)
            _verify_patient_clinic_access(patient_id, clinic_id, client, headers)
            resolved_patient_id = patient_id

        resp = client.get(
            f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/patients/{resolved_patient_id}/orders",
            headers=headers,
        )
        if resp.status_code != 200:
            raise HTTPException(status_code=resp.status_code, detail=resp.text)
        return resp.json()


@router.get("/orders/{order_id}")
def get_order_detail(
    order_id: str,
    token_payload: dict = Depends(verify_bearer_token),
):
    """Obtener detalle de orden clínica."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=10.0) as client:
        caller_role = token_payload.get("role", "DENTIST")
        caller_user_id = token_payload.get("sub")

        if caller_role == "PATIENT":
            pat_resp = client.get(
                f"{settings.IDENTITY_SERVICE_URL}/internal/patients/by-user/{caller_user_id}",
                headers=headers,
            )
            if pat_resp.status_code != 200:
                raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Paciente no encontrado.")
            clinic_id = pat_resp.json().get("clinic_id")
            if not clinic_id:
                raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Paciente sin clínica vinculada.")
        else:
            clinic_id, _, _, _ = _get_dentist_clinic_id(token_payload, client, headers)

        resp = client.get(
            f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/orders/{order_id}",
            headers=headers,
        )
        if resp.status_code != 200:
            raise HTTPException(status_code=resp.status_code, detail=resp.text)
        return resp.json()


@router.put("/orders/{order_id}")
def update_clinical_order(
    order_id: str,
    payload: UpdateClinicalOrderRequest,
    token_payload: dict = Depends(verify_bearer_token),
):
    """HU0054 CA4 / Figma O-025: Odontólogo corrige monto antes de ser pagada."""
    caller_role = token_payload.get("role", "DENTIST")
    if caller_role == "PATIENT":
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Los pacientes no pueden modificar los términos ni el precio de una orden clínica."
        )

    user_id = token_payload.get("sub")
    check_dentist_write_subscription(user_id)

    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=10.0) as client:
        clinic_id, _, _, _ = _get_dentist_clinic_id(token_payload, client, headers)

        resp = client.put(
            f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/orders/{order_id}",
            headers=headers,
            json=payload.model_dump(exclude_unset=True),
        )
        if resp.status_code != 200:
            raise HTTPException(status_code=resp.status_code, detail=resp.text)
        return resp.json()


@router.patch("/orders/{order_id}/status")
def update_order_status(
    order_id: str,
    payload: UpdateOrderStatusRequest,
    token_payload: dict = Depends(verify_bearer_token),
):
    """HU0054 CA3: Actualizar estado de la orden (PAGADA, CANCELADA)."""
    caller_role = (token_payload.get("role") or "").upper()
    if caller_role != "PATIENT":
        user_id = token_payload.get("sub")
        check_dentist_write_subscription(user_id)

    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=10.0) as client:
        clinic_id, _, _, _ = _get_dentist_clinic_id(token_payload, client, headers)

        resp = client.patch(
            f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/orders/{order_id}/status",
            headers=headers,
            params={"status_val": payload.status},
        )
        if resp.status_code != 200:
            raise HTTPException(status_code=resp.status_code, detail=resp.text)
        return resp.json()


@router.post("/orders/{order_id}/pay-and-schedule", status_code=status.HTTP_201_CREATED)
def pay_and_schedule_order_endpoint(
    order_id: str,
    payload: GatewayPayAndScheduleRequest,
    token_payload: dict = Depends(verify_bearer_token),
):
    """HU0054 CA5 / Figma P-024, P-066, P-067: Coordinación atómica de pago y agendamiento para orden clínica."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=15.0) as client:
        caller_role = token_payload.get("role", "DENTIST")
        caller_user_id = token_payload.get("sub")

        if caller_role == "PATIENT":
            pat_resp = client.get(
                f"{settings.IDENTITY_SERVICE_URL}/internal/patients/by-user/{caller_user_id}",
                headers=headers,
            )
            if pat_resp.status_code != 200:
                raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Paciente no encontrado.")
            pat_data = pat_resp.json()
            clinic_id = pat_data.get("clinic_id")
            patient_id = pat_data.get("id")
            patient_name = pat_data.get("full_name", "Paciente")
        else:
            clinic_id, prof_id, _, _ = _get_dentist_clinic_id(token_payload, client, headers)
            ord_resp = client.get(
                f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/orders/{order_id}",
                headers=headers,
            )
            if ord_resp.status_code != 200:
                raise HTTPException(status_code=ord_resp.status_code, detail="Orden clínica no encontrada.")
            ord_data = ord_resp.json()
            patient_id = ord_data["patient_id"]
            patient_name = ord_data["patient_name"]

        # Calcular hora fin de 60 minutos si no viene explícita
        s_time_str = payload.start_time.strip()
        if len(s_time_str) >= 5:
            s_time_parts = s_time_str.split(":")
            s_h = int(s_time_parts[0])
            s_m = int(s_time_parts[1])
        else:
            s_h, s_m = 9, 0

        if payload.end_time:
            e_time_str = payload.end_time.strip()
        else:
            e_h = (s_h + 1) % 24
            e_time_str = f"{e_h:02d}:{s_m:02d}"

        internal_payload = {
            "patient_id": patient_id,
            "appointment_date": payload.appointment_date,
            "start_time": s_time_str if len(s_time_str) == 8 else f"{s_time_str}:00",
            "end_time": e_time_str if len(e_time_str) == 8 else f"{e_time_str}:00",
            "payment_method": payload.payment_method,
            "reference_code": f"TX-ORD-{uuid.uuid4().hex[:8].upper()}",
            "notes": payload.notes,
        }

        resp = client.post(
            f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/orders/{order_id}/pay-and-schedule",
            headers=headers,
            json=internal_payload,
        )

        if resp.status_code == 409:
            # Conflicto de horario P-066
            conflict_data = resp.json()
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail=conflict_data.get("detail", conflict_data),
            )

        if resp.status_code != 201:
            raise HTTPException(status_code=resp.status_code, detail=resp.text)

        result_data = resp.json()

        # Despachar notificaciones Push
        dispatch_push_notification(
            recipient_user_id=str(patient_id),
            title="Cita Confirmada y Pagada",
            body=f"Se confirmó tu cita de Radiografía Panorámica para el {payload.appointment_date} a las {s_time_str}.",
            payload_data={
                "route": "/patient/agenda",
                "type": "APPOINTMENT_CONFIRMED",
                "appointment_id": result_data.get("appointment_id"),
                "order_id": order_id,
            },
            client=client,
            headers=headers,
        )

        return result_data


# ============================================================================
# HU0061: Centro de Notificaciones del Usuario
# ============================================================================

@router.get("/notifications")
def list_user_notifications(
    unread_only: bool = Query(False, description="Filtrar solo no leídas"),
    token_payload: dict = Depends(verify_bearer_token),
):
    """HU0061 CA1, CA4: Consultar notificaciones del odontólogo o paciente e indicador de no leídas."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=10.0) as client:
        caller_role = token_payload.get("role", "DENTIST")
        caller_user_id = token_payload.get("sub")
        patient_id = None
        prof_id = None

        if caller_role == "PATIENT":
            pat_resp = client.get(
                f"{settings.IDENTITY_SERVICE_URL}/internal/patients/by-user/{caller_user_id}",
                headers=headers,
            )
            if pat_resp.status_code != 200:
                raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Paciente no encontrado.")
            pat_data = pat_resp.json()
            clinic_id = pat_data.get("clinic_id")
            if not clinic_id:
                return {"unread_count": 0, "notifications": []}
            patient_id = pat_data.get("id")
            user_id = caller_user_id
        else:
            clinic_id, prof_id, _, user_id = _get_dentist_clinic_id(token_payload, client, headers)

        params = {"unread_only": unread_only}
        if patient_id:
            params["patient_id"] = str(patient_id)
        elif prof_id:
            params["professional_id"] = str(prof_id)

        resp = client.get(
            f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/users/{user_id}/notifications",
            headers=headers,
            params=params,
        )
        if resp.status_code != 200:
            raise HTTPException(status_code=resp.status_code, detail=resp.text)
        return resp.json()


@router.patch("/notifications/{notification_id}/read")
def mark_notification_as_read(
    notification_id: str,
    token_payload: dict = Depends(verify_bearer_token),
):
    """HU0061 CA2: Marcar notificación específica como leída."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=10.0) as client:
        caller_role = token_payload.get("role", "DENTIST")
        caller_user_id = token_payload.get("sub")

        if caller_role == "PATIENT":
            pat_resp = client.get(
                f"{settings.IDENTITY_SERVICE_URL}/internal/patients/by-user/{caller_user_id}",
                headers=headers,
            )
            if pat_resp.status_code != 200:
                raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Paciente no encontrado.")
            pat_data = pat_resp.json()
            clinic_id = pat_data.get("clinic_id")
            if not clinic_id:
                raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Paciente sin clínica vinculada.")
        else:
            clinic_id, _, _, _ = _get_dentist_clinic_id(token_payload, client, headers)

        resp = client.patch(
            f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/notifications/{notification_id}/read",
            headers=headers,
        )
        if resp.status_code != 200:
            raise HTTPException(status_code=resp.status_code, detail=resp.text)
        return resp.json()


@router.post("/notifications/read-all")
def mark_all_notifications_as_read(
    token_payload: dict = Depends(verify_bearer_token),
):
    """HU0061 CA2: Marcar todas las notificaciones como leídas."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=10.0) as client:
        caller_role = token_payload.get("role", "DENTIST")
        caller_user_id = token_payload.get("sub")
        patient_id = None
        prof_id = None

        if caller_role == "PATIENT":
            pat_resp = client.get(
                f"{settings.IDENTITY_SERVICE_URL}/internal/patients/by-user/{caller_user_id}",
                headers=headers,
            )
            if pat_resp.status_code != 200:
                raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Paciente no encontrado.")
            pat_data = pat_resp.json()
            clinic_id = pat_data.get("clinic_id")
            if not clinic_id:
                return {"message": "0 notificaciones marcadas como leídas."}
            patient_id = pat_data.get("id")
            user_id = caller_user_id
        else:
            clinic_id, prof_id, _, user_id = _get_dentist_clinic_id(token_payload, client, headers)

        params = {}
        if patient_id:
            params["patient_id"] = str(patient_id)
        elif prof_id:
            params["professional_id"] = str(prof_id)

        resp = client.post(
            f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/users/{user_id}/notifications/read-all",
            headers=headers,
            params=params,
        )
        if resp.status_code != 200:
            raise HTTPException(status_code=resp.status_code, detail=resp.text)
        return resp.json()


class CreateNotificationRequest(BaseModel):
    recipient_user_id: str
    recipient_role: str = Field(default="DENTIST", pattern="^(DENTIST|PATIENT)$")
    title: str = Field(..., min_length=2, max_length=150)
    message: str = Field(..., min_length=2, max_length=1000)
    notification_type: str = Field(default="APPOINTMENT_REMINDER", max_length=50)
    resource_type: Optional[str] = None
    resource_id: Optional[str] = None


@router.post("/notifications", status_code=status.HTTP_201_CREATED)
def create_notification(
    payload: CreateNotificationRequest,
    token_payload: dict = Depends(verify_bearer_token),
):
    """HU0061: Enviar notificación interna a un usuario del sistema."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=10.0) as client:
        caller_role = token_payload.get("role", "DENTIST")
        caller_user_id = token_payload.get("sub")

        if caller_role == "PATIENT":
            pat_resp = client.get(
                f"{settings.IDENTITY_SERVICE_URL}/internal/patients/by-user/{caller_user_id}",
                headers=headers,
            )
            if pat_resp.status_code != 200:
                raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Paciente no encontrado.")
            clinic_id = pat_resp.json().get("clinic_id")
            if not clinic_id:
                raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Paciente sin clínica vinculada.")
        else:
            clinic_id, _, _, _ = _get_dentist_clinic_id(token_payload, client, headers)

        resp = client.post(
            f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/notifications",
            headers=headers,
            json=payload.model_dump(),
        )
        if resp.status_code != 201:
            raise HTTPException(status_code=resp.status_code, detail=resp.text)
        notif_data = resp.json()

        dispatch_push_notification(
            recipient_user_id=payload.recipient_user_id,
            title=payload.title,
            body=payload.message,
            payload_data={
                "route": "/notifications",
                "type": payload.notification_type,
                "resource_type": payload.resource_type,
                "resource_id": payload.resource_id,
            },
            client=client,
            headers=headers,
        )

        return notif_data
