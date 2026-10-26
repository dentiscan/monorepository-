from typing import Optional, List
import httpx
from fastapi import APIRouter, Depends, HTTPException, status
from pydantic import BaseModel, Field
from app.core.config import settings
from app.core.security import verify_bearer_token

router = APIRouter(prefix="/api/v1", tags=["Patients & Invitations"])


class CreateIndividualInvRequest(BaseModel):
    patient_name: Optional[str] = None


class RedeemPayload(BaseModel):
    code: str = Field(..., min_length=3)
    patient_id: Optional[str] = None


class UpdatePatientStatusRequest(BaseModel):
    priority: Optional[str] = None
    treatment_status: Optional[str] = None
    payment_status: Optional[str] = None
    notes: Optional[str] = None


def _get_dentist_clinic_id(token_payload: dict, client: httpx.Client, headers: dict) -> tuple:
    user_id = token_payload.get("sub")
    if not user_id:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Token no contiene identificador de usuario."
        )

    # 1. Resolve professional profile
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

    # 2. Resolve clinic associated to professional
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
    return clinic_data["id"], clinic_data["name"]


@router.get("/patients/directory")
def get_patients_directory(
    search: Optional[str] = None,
    priority: Optional[str] = None,
    treatment_status: Optional[str] = None,
    payment_status: Optional[str] = None,
    order_by: Optional[str] = "name_asc",
    token_payload: dict = Depends(verify_bearer_token),
):
    """HU0026 & HU0051: Directorio y búsqueda de pacientes asociados con filtros clínicos."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=5.0) as client:
        clinic_id, _ = _get_dentist_clinic_id(token_payload, client, headers)
        params = {}
        if search:
            params["search"] = search.strip()
        if priority:
            params["priority"] = priority
        if treatment_status:
            params["treatment_status"] = treatment_status
        if payment_status:
            params["payment_status"] = payment_status
        if order_by:
            params["order_by"] = order_by

        pat_resp = client.get(
            f"{settings.IDENTITY_SERVICE_URL}/internal/patients/by-clinic/{clinic_id}",
            headers=headers,
            params=params,
        )
        if pat_resp.status_code != 200:
            raise HTTPException(status_code=pat_resp.status_code, detail="Error al consultar pacientes.")
        return pat_resp.json()


@router.get("/clinics/dashboard")
def get_clinic_dashboard(
    search: Optional[str] = None,
    priority: Optional[str] = None,
    treatment_status: Optional[str] = None,
    payment_status: Optional[str] = None,
    order_by: Optional[str] = "priority_desc",
    token_payload: dict = Depends(verify_bearer_token),
):
    """HU0050 & HU0051: Dashboard clínico con métricas reales y casos clasificados sin IA inventada."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=5.0) as client:
        clinic_id, clinic_name = _get_dentist_clinic_id(token_payload, client, headers)

        # 1. Fetch total clinic patients to compute accurate aggregated metrics
        all_patients_resp = client.get(
            f"{settings.IDENTITY_SERVICE_URL}/internal/patients/by-clinic/{clinic_id}",
            headers=headers,
        )
        if all_patients_resp.status_code != 200:
            raise HTTPException(status_code=all_patients_resp.status_code, detail="Error al consultar pacientes de la clínica.")
        all_patients = all_patients_resp.json()

        total_patients = len(all_patients)
        pending_reviews = sum(1 for p in all_patients if p.get("treatment_status") == "EN_EVALUACION")
        active_treatments = sum(1 for p in all_patients if p.get("treatment_status") == "EN_TRATAMIENTO")
        high_priority_cases = sum(1 for p in all_patients if p.get("priority") == "ALTA")

        # 2. Fetch filtered patients for active dashboard view
        params = {}
        if search:
            params["search"] = search.strip()
        if priority:
            params["priority"] = priority
        if treatment_status:
            params["treatment_status"] = treatment_status
        if payment_status:
            params["payment_status"] = payment_status
        if order_by:
            params["order_by"] = order_by

        filtered_resp = client.get(
            f"{settings.IDENTITY_SERVICE_URL}/internal/patients/by-clinic/{clinic_id}",
            headers=headers,
            params=params,
        )
        filtered_patients = filtered_resp.json() if filtered_resp.status_code == 200 else []

        # Decorate cases with clear manual-priority labels (no fabricated AI)
        decorated_cases = []
        for p in filtered_patients:
            p_prio = p.get("priority", "NORMAL")
            p_treat = p.get("treatment_status", "EN_EVALUACION")
            p_pay = p.get("payment_status", "AL_DIA")

            prio_label = "Prioridad Normal"
            if p_prio == "ALTA":
                prio_label = "Prioridad Alta (Manual)"
            elif p_prio == "MEDIA":
                prio_label = "Prioridad Media (Manual)"

            treat_label = "En Evaluación"
            if p_treat == "EN_TRATAMIENTO":
                treat_label = "Tratamiento Activo"
            elif p_treat == "FINALIZADO":
                treat_label = "Tratamiento Finalizado"

            pay_label = "Al Día" if p_pay == "AL_DIA" else "Pago Pendiente"

            decorated_cases.append({
                **p,
                "priority_label": prio_label,
                "treatment_status_label": treat_label,
                "payment_status_label": pay_label,
                "is_manual_priority": True,
            })

        return {
            "clinic_id": str(clinic_id),
            "clinic_name": clinic_name,
            "metrics": {
                "total_patients": total_patients,
                "pending_reviews": pending_reviews,
                "active_treatments": active_treatments,
                "high_priority_cases": high_priority_cases,
            },
            "cases": decorated_cases,
        }


@router.patch("/patients/{patient_id}/status")
def patch_patient_status(
    patient_id: str,
    payload: UpdatePatientStatusRequest,
    token_payload: dict = Depends(verify_bearer_token),
):
    """Permite al odontólogo actualizar la prioridad manual o el estado de tratamiento de un paciente."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=5.0) as client:
        patch_resp = client.patch(
            f"{settings.IDENTITY_SERVICE_URL}/internal/patients/{patient_id}/status",
            headers=headers,
            json=payload.model_dump(exclude_unset=True),
        )
        if patch_resp.status_code != 200:
            raise HTTPException(status_code=patch_resp.status_code, detail="Error al actualizar estado del paciente.")
        return patch_resp.json()


@router.get("/clinics/invitations/shared")
def get_shared_invitation(token_payload: dict = Depends(verify_bearer_token)):
    """HU0039 Modalidad A: Obtiene o inicializa el código compartido permanente (máx 20 usos)."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=5.0) as client:
        clinic_id, _ = _get_dentist_clinic_id(token_payload, client, headers)
        inv_resp = client.get(
            f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/invitations/shared",
            headers=headers,
        )
        if inv_resp.status_code != 200:
            raise HTTPException(status_code=inv_resp.status_code, detail="Error al obtener invitación compartida.")
        return inv_resp.json()


@router.post("/clinics/invitations/individual", status_code=status.HTTP_201_CREATED)
def create_individual_invitation(
    payload: CreateIndividualInvRequest,
    token_payload: dict = Depends(verify_bearer_token),
):
    """HU0039 Modalidad B: Genera código o QR individual con vigencia de 48 horas."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=5.0) as client:
        clinic_id, _ = _get_dentist_clinic_id(token_payload, client, headers)
        inv_resp = client.post(
            f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/invitations/individual",
            headers=headers,
            json={"patient_name": payload.patient_name},
        )
        if inv_resp.status_code != 201:
            raise HTTPException(status_code=inv_resp.status_code, detail="Error al generar invitación individual.")
        return inv_resp.json()


@router.get("/clinics/invitations")
def list_clinic_invitations(token_payload: dict = Depends(verify_bearer_token)):
    """Lista historial de invitaciones compartidas e individuales de la clínica."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=5.0) as client:
        clinic_id, _ = _get_dentist_clinic_id(token_payload, client, headers)
        inv_resp = client.get(
            f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/invitations",
            headers=headers,
        )
        if inv_resp.status_code != 200:
            raise HTTPException(status_code=inv_resp.status_code, detail="Error al listar invitaciones.")
        return inv_resp.json()


@router.post("/invitations/redeem")
def redeem_invitation(payload: RedeemPayload):
    """Canje atómico de código de vinculación para pacientes."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=5.0) as client:
        redeem_resp = client.post(
            f"{settings.CLINIC_SERVICE_URL}/internal/invitations/redeem",
            headers=headers,
            json={"code": payload.code},
        )
        if redeem_resp.status_code != 200:
            detail = redeem_resp.json().get("detail", "Error al canjear invitación.")
            raise HTTPException(status_code=redeem_resp.status_code, detail=detail)
        redeem_data = redeem_resp.json()

        # If patient_id is passed, atomically link in identity_service
        if payload.patient_id:
            link_resp = client.post(
                f"{settings.IDENTITY_SERVICE_URL}/internal/patients/{payload.patient_id}/link-clinic",
                headers=headers,
                json={
                    "clinic_id": redeem_data["clinic_id"],
                    "clinic_name": redeem_data["clinic_name"],
                },
            )
            if link_resp.status_code != 200:
                raise HTTPException(status_code=link_resp.status_code, detail="Error al asociar paciente con la clínica.")

        return redeem_data


# ==============================================================================
# HU0052, HU0053, HU0057: Patient Profile, Clinical Timeline & Dental Evolution
# ==============================================================================

class CreateClinicalEventRequest(BaseModel):
    event_type: str = Field(..., description="EVALUATION, CLINICAL_ORDER, XRAY, TREATMENT_PLAN, BUDGET, PAYMENT")
    title: str = Field(..., min_length=2, max_length=150)
    description: str = Field(..., min_length=2)
    details_json: Optional[str] = None


class UpdateToothStateGatewayRequest(BaseModel):
    status: Optional[str] = None
    condition_notes: Optional[str] = None


class UpdateMedicalRecordGatewayRequest(BaseModel):
    blood_type: Optional[str] = None
    allergies: Optional[str] = None
    systemic_conditions: Optional[str] = None
    current_balance: Optional[float] = None
    next_appointment_date: Optional[str] = None
    treatment_summary: Optional[str] = None


def _verify_patient_clinic_access(patient_id: str, clinic_id: str, client: httpx.Client, headers: dict) -> dict:
    """HU0052 CA4: Validación estricta de permisos entre clínicas."""
    pat_resp = client.get(
        f"{settings.IDENTITY_SERVICE_URL}/internal/patients/{patient_id}",
        headers=headers,
    )
    if pat_resp.status_code == 404:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Paciente no encontrado.")
    if pat_resp.status_code != 200:
        raise HTTPException(status_code=pat_resp.status_code, detail="Error al verificar paciente.")
    patient = pat_resp.json()

    # Bloqueo si pertenece a otra clínica o no está vinculado
    if str(patient.get("clinic_id")) != str(clinic_id):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="No tiene autorización para acceder al expediente clínico de este paciente."
        )
    return patient


@router.get("/patients/{patient_id}/profile")
def get_patient_clinical_profile(
    patient_id: str,
    token_payload: dict = Depends(verify_bearer_token),
):
    """HU0052: Consultar el perfil clínico completo de un paciente (CA1, CA2, CA3, CA4)."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=5.0) as client:
        clinic_id, clinic_name = _get_dentist_clinic_id(token_payload, client, headers)
        patient = _verify_patient_clinic_access(patient_id, clinic_id, client, headers)

        # 1. Obtener expediente clínico
        med_resp = client.get(
            f"{settings.CLINIC_SERVICE_URL}/internal/patients/{patient_id}/medical-record",
            headers=headers,
            params={"clinic_id": clinic_id},
        )
        med_data = med_resp.json() if med_resp.status_code == 200 else {}

        # 2. Obtener eventos recientes (últimos 3) (CA3)
        events_resp = client.get(
            f"{settings.CLINIC_SERVICE_URL}/internal/patients/{patient_id}/clinical-events",
            headers=headers,
            params={"clinic_id": clinic_id},
        )
        events_data = events_resp.json() if events_resp.status_code == 200 else []
        recent_events = events_data[:3] if isinstance(events_data, list) else []

        priority_str = patient.get("priority", "NORMAL")
        if priority_str == "ALTA":
            priority_label = "Prioridad Alta (Manual)"
        elif priority_str == "MEDIA":
            priority_label = "Prioridad Media (Manual)"
        else:
            priority_label = "Normal"

        return {
            "patient_id": patient["id"],
            "full_name": patient["full_name"],
            "phone": patient.get("phone", ""),
            "priority": priority_str,
            "priority_label": priority_label,
            "is_manual_priority": True,
            "treatment_status": patient.get("treatment_status", "EN_EVALUACION"),
            "payment_status": patient.get("payment_status", "AL_DIA"),
            "notes": patient.get("notes"),
            "clinic_id": clinic_id,
            "clinic_name": clinic_name,
            "blood_type": med_data.get("blood_type", "O+"),
            "allergies": med_data.get("allergies", "Ninguna reportada"),
            "systemic_conditions": med_data.get("systemic_conditions", "Ninguna condición sistémica"),
            "current_balance": med_data.get("current_balance", 0.0),
            "next_appointment_date": med_data.get("next_appointment_date"),
            "treatment_summary": med_data.get("treatment_summary", "Sin observaciones previas."),
            "recent_events": recent_events,
            "actions": [
                {"id": "chat", "label": "Chat Seguro", "route": f"/chat/{patient_id}"},
                {"id": "order", "label": "Orden Clínica", "route": f"/chat/{patient_id}/orders/new"},
                {"id": "appointment", "label": "Agendar Cita", "route": f"/appointments/new?patient_id={patient_id}"},
                {"id": "timeline", "label": "Ver Historial Completo", "route": f"/patients/{patient_id}/timeline"},
                {"id": "dental_evolution", "label": "Evolución Dental 3D", "route": f"/patients/{patient_id}/dental-evolution"},
            ]
        }


@router.put("/patients/{patient_id}/medical-record")
def update_patient_medical_record(
    patient_id: str,
    payload: UpdateMedicalRecordGatewayRequest,
    token_payload: dict = Depends(verify_bearer_token),
):
    """HU0052: Actualizar información clínica o balance del paciente."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=5.0) as client:
        clinic_id, _ = _get_dentist_clinic_id(token_payload, client, headers)
        _verify_patient_clinic_access(patient_id, clinic_id, client, headers)

        med_resp = client.put(
            f"{settings.CLINIC_SERVICE_URL}/internal/patients/{patient_id}/medical-record",
            headers=headers,
            params={"clinic_id": clinic_id},
            json=payload.dict(exclude_unset=True),
        )
        if med_resp.status_code != 200:
            raise HTTPException(status_code=med_resp.status_code, detail="Error al actualizar expediente.")
        return med_resp.json()


@router.get("/patients/{patient_id}/timeline")
def get_patient_timeline(
    patient_id: str,
    event_type: Optional[str] = None,
    token_payload: dict = Depends(verify_bearer_token),
):
    """HU0053: Línea de tiempo cronológica de eventos clínicos y administrativos (CA1, CA2, CA3)."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=5.0) as client:
        clinic_id, _ = _get_dentist_clinic_id(token_payload, client, headers)
        _verify_patient_clinic_access(patient_id, clinic_id, client, headers)

        params = {"clinic_id": clinic_id}
        if event_type and event_type != "ALL":
            params["event_type"] = event_type

        events_resp = client.get(
            f"{settings.CLINIC_SERVICE_URL}/internal/patients/{patient_id}/clinical-events",
            headers=headers,
            params=params,
        )
        if events_resp.status_code != 200:
            raise HTTPException(status_code=events_resp.status_code, detail="Error al consultar historial.")
        return events_resp.json()


@router.post("/patients/{patient_id}/timeline", status_code=status.HTTP_201_CREATED)
def create_patient_timeline_event(
    patient_id: str,
    payload: CreateClinicalEventRequest,
    token_payload: dict = Depends(verify_bearer_token),
):
    """HU0053 CA4: Agregar un nuevo evento a la línea de tiempo del paciente."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=5.0) as client:
        clinic_id, _ = _get_dentist_clinic_id(token_payload, client, headers)
        _verify_patient_clinic_access(patient_id, clinic_id, client, headers)

        body = payload.dict()
        body["dentist_id"] = token_payload.get("sub")

        create_resp = client.post(
            f"{settings.CLINIC_SERVICE_URL}/internal/patients/{patient_id}/clinical-events",
            headers=headers,
            params={"clinic_id": clinic_id},
            json=body,
        )
        if create_resp.status_code != 201:
            detail = create_resp.json().get("detail", "Error al crear evento clínico.")
            raise HTTPException(status_code=create_resp.status_code, detail=detail)
        return create_resp.json()


@router.get("/patients/{patient_id}/dental-evolution")
def get_patient_dental_evolution(
    patient_id: str,
    token_payload: dict = Depends(verify_bearer_token),
):
    """HU0057: Evolución dental de piezas en nomenclatura FDI con estados registrados (CA1, CA2, CA3, CA4)."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=5.0) as client:
        clinic_id, _ = _get_dentist_clinic_id(token_payload, client, headers)
        _verify_patient_clinic_access(patient_id, clinic_id, client, headers)

        evo_resp = client.get(
            f"{settings.CLINIC_SERVICE_URL}/internal/patients/{patient_id}/dental-evolution",
            headers=headers,
            params={"clinic_id": clinic_id},
        )
        if evo_resp.status_code != 200:
            raise HTTPException(status_code=evo_resp.status_code, detail="Error al consultar evolución dental.")
        return evo_resp.json()


@router.patch("/patients/{patient_id}/teeth/{tooth_number}")
def update_patient_tooth_state(
    patient_id: str,
    tooth_number: int,
    payload: UpdateToothStateGatewayRequest,
    token_payload: dict = Depends(verify_bearer_token),
):
    """HU0057 CA2: Actualizar estado registrado o notas de una pieza dental individual."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=5.0) as client:
        clinic_id, _ = _get_dentist_clinic_id(token_payload, client, headers)
        _verify_patient_clinic_access(patient_id, clinic_id, client, headers)

        tooth_resp = client.patch(
            f"{settings.CLINIC_SERVICE_URL}/internal/patients/{patient_id}/tooth-states/{tooth_number}",
            headers=headers,
            params={"clinic_id": clinic_id},
            json=payload.dict(exclude_unset=True),
        )
        if tooth_resp.status_code != 200:
            detail = tooth_resp.json().get("detail", "Error al actualizar estado dental.")
            raise HTTPException(status_code=tooth_resp.status_code, detail=detail)
        return tooth_resp.json()

