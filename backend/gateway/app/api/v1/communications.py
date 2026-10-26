from typing import Optional, List, Dict, Any
import httpx
from fastapi import APIRouter, Depends, HTTPException, status, Query
from pydantic import BaseModel, Field
from app.core.config import settings
from app.core.security import verify_bearer_token

router = APIRouter(prefix="/api/v1", tags=["Communications, Orders & Notifications"])


class SendMessageRequest(BaseModel):
    content: str = Field(..., min_length=1, max_length=2000)
    message_type: str = Field(default="TEXT", max_length=30)
    sender_role: Optional[str] = None
    metadata_json: Optional[str] = None


class CreateClinicalOrderRequest(BaseModel):
    patient_name: str = Field(..., min_length=2, max_length=150)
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
    """HU0028 CA3: Listar hilos de conversación de la clínica con badges de no leídos."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=10.0) as client:
        clinic_id, _, _, _ = _get_dentist_clinic_id(token_payload, client, headers)

        resp = client.get(
            f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/chat/threads",
            headers=headers,
        )
        if resp.status_code != 200:
            raise HTTPException(status_code=resp.status_code, detail=resp.text)
        return resp.json()


from app.api.v1.patients import _verify_patient_clinic_access

@router.get("/patients/{patient_id}/chat")
def get_patient_chat(
    patient_id: str,
    token_payload: dict = Depends(verify_bearer_token),
):
    """HU0028 CA4: Obtener historial completo y persistente del chat con el paciente."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=10.0) as client:
        clinic_id, prof_id, _, _ = _get_dentist_clinic_id(token_payload, client, headers)
        _verify_patient_clinic_access(patient_id, clinic_id, client, headers)

        # Consultar datos del paciente en identity_service para nombre
        pat_name = "Paciente"
        pat_resp = client.get(
            f"{settings.IDENTITY_SERVICE_URL}/internal/patients/{patient_id}",
            headers=headers,
        )
        if pat_resp.status_code == 200:
            pat_name = pat_resp.json().get("full_name", "Paciente")

        resp = client.get(
            f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/patients/{patient_id}/chat",
            headers=headers,
            params={"patient_name": pat_name, "dentist_id": prof_id},
        )
        if resp.status_code != 200:
            raise HTTPException(status_code=resp.status_code, detail=resp.text)
        return resp.json()


@router.post("/patients/{patient_id}/chat/messages", status_code=status.HTTP_201_CREATED)
def send_chat_message(
    patient_id: str,
    payload: SendMessageRequest,
    token_payload: dict = Depends(verify_bearer_token),
):
    """HU0028 CA1, CA2: Enviar mensaje directo de chat al paciente."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=10.0) as client:
        clinic_id, prof_id, prof_data, _ = _get_dentist_clinic_id(token_payload, client, headers)
        _verify_patient_clinic_access(patient_id, clinic_id, client, headers)

        sender_type = "PATIENT" if (payload.sender_role == "PATIENT" or token_payload.get("role") == "PATIENT") else "DENTIST"
        if sender_type == "PATIENT":
            sender_id = patient_id
            pat_resp = client.get(f"{settings.IDENTITY_SERVICE_URL}/internal/patients/{patient_id}", headers=headers)
            sender_name = pat_resp.json().get("full_name", "Paciente") if pat_resp.status_code == 200 else "Paciente"
        else:
            sender_id = prof_id
            sender_name = f"Dr. {prof_data.get('first_name', '')} {prof_data.get('last_name', '')}".strip()

        internal_payload = {
            "content": payload.content,
            "sender_type": sender_type,
            "sender_id": sender_id,
            "sender_name": sender_name,
            "message_type": payload.message_type,
            "metadata_json": payload.metadata_json,
        }

        resp = client.post(
            f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/patients/{patient_id}/chat/messages",
            headers=headers,
            json=internal_payload,
        )
        if resp.status_code != 201:
            raise HTTPException(status_code=resp.status_code, detail=resp.text)
        return resp.json()


@router.patch("/chat/threads/{thread_id}/read")
def mark_thread_as_read(
    thread_id: str,
    token_payload: dict = Depends(verify_bearer_token),
):
    """HU0028 CA3: Marcar hilo como leído y limpiar globos de notificación."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=10.0) as client:
        clinic_id, _, _, _ = _get_dentist_clinic_id(token_payload, client, headers)

        resp = client.patch(
            f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/chat/threads/{thread_id}/read",
            headers=headers,
            params={"reader_type": "DENTIST"},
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
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=10.0) as client:
        clinic_id, prof_id, _, _ = _get_dentist_clinic_id(token_payload, client, headers)
        _verify_patient_clinic_access(patient_id, clinic_id, client, headers)

        internal_payload = {
            "patient_id": patient_id,
            "patient_name": payload.patient_name,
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
        return resp.json()


@router.get("/patients/{patient_id}/orders")
def list_patient_orders(
    patient_id: str,
    token_payload: dict = Depends(verify_bearer_token),
):
    """HU0054 CA3: Listar órdenes clínicas emitidas para el paciente."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=10.0) as client:
        clinic_id, _, _, _ = _get_dentist_clinic_id(token_payload, client, headers)
        _verify_patient_clinic_access(patient_id, clinic_id, client, headers)

        resp = client.get(
            f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/patients/{patient_id}/orders",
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
    """HU0054 CA4: Corregir monto o concepto antes de ser pagada."""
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


# ============================================================================
# HU0061: Centro de Notificaciones del Usuario
# ============================================================================

@router.get("/notifications")
def list_user_notifications(
    unread_only: bool = Query(False, description="Filtrar solo no leídas"),
    token_payload: dict = Depends(verify_bearer_token),
):
    """HU0061 CA1, CA4: Consultar notificaciones del odontólogo e indicador de no leídas."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=10.0) as client:
        clinic_id, _, _, user_id = _get_dentist_clinic_id(token_payload, client, headers)

        resp = client.get(
            f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/users/{user_id}/notifications",
            headers=headers,
            params={"unread_only": unread_only},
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
        clinic_id, _, _, user_id = _get_dentist_clinic_id(token_payload, client, headers)

        resp = client.post(
            f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/users/{user_id}/notifications/read-all",
            headers=headers,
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
        clinic_id, _, _, _ = _get_dentist_clinic_id(token_payload, client, headers)

        resp = client.post(
            f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/notifications",
            headers=headers,
            json=payload.model_dump(),
        )
        if resp.status_code != 201:
            raise HTTPException(status_code=resp.status_code, detail=resp.text)
        return resp.json()
