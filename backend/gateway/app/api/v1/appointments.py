from typing import Optional, List, Dict, Any
from datetime import date, time
import httpx
from fastapi import APIRouter, Depends, HTTPException, status, Query
from pydantic import BaseModel, Field
from app.core.config import settings
from app.core.security import verify_bearer_token

router = APIRouter(prefix="/api/v1", tags=["Appointments & Clinic Settings"])


class ScheduleItemPayload(BaseModel):
    day_of_week: int = Field(..., ge=1, le=7)
    interval_index: int = Field(default=1, ge=1, le=5)
    opening_time: Optional[time] = None
    closing_time: Optional[time] = None
    is_closed: bool = False


class SpecialScheduleItemPayload(BaseModel):
    specific_date: Optional[date] = None
    special_date: Optional[date] = None
    reason: Optional[str] = None
    is_closed: bool = True
    opening_time: Optional[time] = None
    closing_time: Optional[time] = None


class ClinicSettingsUpdateRequest(BaseModel):
    name: Optional[str] = Field(None, min_length=2, max_length=150)
    address: Optional[str] = Field(None, min_length=5, max_length=255)
    city: Optional[str] = Field(None, max_length=100)
    district: Optional[str] = Field(None, max_length=100)
    reference: Optional[str] = None
    latitude: Optional[float] = None
    longitude: Optional[float] = None


class ClinicSchedulesUpdateRequest(BaseModel):
    schedules: List[ScheduleItemPayload] = Field(default=[])
    special_schedules: List[SpecialScheduleItemPayload] = Field(default=[])


class AppointmentCreateRequest(BaseModel):
    patient_id: str
    patient_name: str = Field(..., min_length=2, max_length=150)
    appointment_date: date
    start_time: str = Field(..., description="HH:MM e.g. 09:00")
    end_time: str = Field(..., description="HH:MM e.g. 10:00")
    appointment_type: str = Field(default="EVALUACION", max_length=50)
    reason: Optional[str] = Field(None, max_length=255)
    notes: Optional[str] = None


class AppointmentRescheduleRequest(BaseModel):
    appointment_date: date
    start_time: str = Field(..., description="HH:MM e.g. 11:00")
    end_time: str = Field(..., description="HH:MM e.g. 12:00")
    notes: Optional[str] = None


class AppointmentCancelRequest(BaseModel):
    cancellation_reason: str = Field(..., min_length=3, max_length=255)


class AppointmentStatusUpdateRequest(BaseModel):
    status: str = Field(..., pattern="^(PROGRAMADA|CONFIRMADA|ATENDIDA|CANCELADA)$")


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
    return clinic_data["id"], prof_id, prof_data


def _parse_time_str(val: str) -> time:
    parts = val.strip().split(":")
    return time(int(parts[0]), int(parts[1]))


# ============================================================================
# HU0063: Ajustes de Clínica y Horarios
# ============================================================================

@router.get("/clinics/my-clinic")
def get_my_clinic_settings(
    token_payload: dict = Depends(verify_bearer_token),
):
    """HU0063 CA1, CA2: Obtener datos completos de la clínica del odontólogo logueado."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=10.0) as client:
        clinic_id, _, _ = _get_dentist_clinic_id(token_payload, client, headers)

        resp = client.get(
            f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/full-detail",
            headers=headers,
        )
        if resp.status_code != 200:
            raise HTTPException(status_code=resp.status_code, detail=resp.text)
        return resp.json()


@router.put("/clinics/my-clinic")
def update_my_clinic_settings(
    payload: ClinicSettingsUpdateRequest,
    token_payload: dict = Depends(verify_bearer_token),
):
    """HU0063 CA1, CA4: Actualizar nombre, dirección, referencia y coordenadas de mapa."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=10.0) as client:
        clinic_id, _, _ = _get_dentist_clinic_id(token_payload, client, headers)

        resp = client.put(
            f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/settings",
            headers=headers,
            json=payload.model_dump(exclude_unset=True),
        )
        if resp.status_code != 200:
            raise HTTPException(status_code=resp.status_code, detail=resp.text)
        return resp.json()


@router.put("/clinics/my-clinic/schedules")
def update_my_clinic_schedules(
    payload: ClinicSchedulesUpdateRequest,
    token_payload: dict = Depends(verify_bearer_token),
):
    """HU0063 CA2, CA4: Actualizar horarios semanales y excepciones o feriados."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=10.0) as client:
        clinic_id, _, _ = _get_dentist_clinic_id(token_payload, client, headers)

        # Formatear tiempos a HH:MM:SS para serialización limpia
        schedules_data = []
        for s in payload.schedules:
            schedules_data.append({
                "day_of_week": s.day_of_week,
                "interval_index": s.interval_index,
                "opening_time": s.opening_time.strftime("%H:%M:%S") if s.opening_time else None,
                "closing_time": s.closing_time.strftime("%H:%M:%S") if s.closing_time else None,
                "is_closed": s.is_closed,
            })

        special_data = []
        for sp in payload.special_schedules:
            s_date = sp.specific_date or sp.special_date
            if s_date:
                special_data.append({
                    "specific_date": s_date.isoformat(),
                    "reason": sp.reason,
                    "is_closed": sp.is_closed,
                    "opening_time": sp.opening_time.strftime("%H:%M:%S") if sp.opening_time else None,
                    "closing_time": sp.closing_time.strftime("%H:%M:%S") if sp.closing_time else None,
                })

        resp = client.put(
            f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/schedules",
            headers=headers,
            json={
                "schedules": schedules_data,
                "special_schedules": special_data,
            },
        )
        if resp.status_code != 200:
            raise HTTPException(status_code=resp.status_code, detail=resp.text)
        return resp.json()


# ============================================================================
# HU0030 & HU0056: Citas y Agenda Odontológica
# ============================================================================

@router.post("/appointments", status_code=status.HTTP_201_CREATED)
def create_appointment(
    payload: AppointmentCreateRequest,
    token_payload: dict = Depends(verify_bearer_token),
):
    """HU0030 CA1, CA2, CA3: Crear cita odontológica validando disponibilidad y previniendo cruces."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=10.0) as client:
        clinic_id, prof_id, _ = _get_dentist_clinic_id(token_payload, client, headers)

        # Convertir strings de hora a time
        start_t = _parse_time_str(payload.start_time)
        end_t = _parse_time_str(payload.end_time)

        internal_payload = {
            "patient_id": payload.patient_id,
            "patient_name": payload.patient_name,
            "dentist_id": prof_id,
            "appointment_date": payload.appointment_date.isoformat(),
            "start_time": start_t.strftime("%H:%M:%S"),
            "end_time": end_t.strftime("%H:%M:%S"),
            "appointment_type": payload.appointment_type,
            "reason": payload.reason,
            "notes": payload.notes,
        }

        resp = client.post(
            f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/appointments",
            headers=headers,
            json=internal_payload,
        )
        if resp.status_code != 201:
            try:
                error_detail = resp.json().get("detail", resp.text)
            except Exception:
                error_detail = resp.text
            raise HTTPException(status_code=resp.status_code, detail=error_detail)
        return resp.json()


@router.get("/appointments")
def list_appointments(
    appointment_date: Optional[date] = Query(None, description="Fecha exacta YYYY-MM-DD"),
    start_date: Optional[date] = Query(None, description="Rango inicial YYYY-MM-DD"),
    end_date: Optional[date] = Query(None, description="Rango final YYYY-MM-DD"),
    patient_id: Optional[str] = Query(None, description="Filtrar por paciente"),
    status_filter: Optional[str] = Query(None, alias="status", description="PROGRAMADA, CONFIRMADA, ATENDIDA, CANCELADA"),
    appointment_type: Optional[str] = Query(None, description="EVALUACION, TRATAMIENTO, URGENCIA, CONTROL"),
    time_block: Optional[str] = Query(None, description="MANANA, TARDE, NOCHE (HU0056 CA3)"),
    token_payload: dict = Depends(verify_bearer_token),
):
    """HU0030 CA2 & HU0056 CA1, CA2, CA3, CA4: Visualizar agenda con filtros avanzados."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=10.0) as client:
        clinic_id, _, _ = _get_dentist_clinic_id(token_payload, client, headers)

        params: Dict[str, Any] = {}
        if appointment_date:
            params["appointment_date"] = appointment_date.isoformat()
        if start_date:
            params["start_date"] = start_date.isoformat()
        if end_date:
            params["end_date"] = end_date.isoformat()
        if patient_id:
            params["patient_id"] = patient_id
        if status_filter:
            params["status_filter"] = status_filter
        if appointment_type:
            params["appointment_type"] = appointment_type
        if time_block:
            params["time_block"] = time_block

        resp = client.get(
            f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/appointments",
            headers=headers,
            params=params,
        )
        if resp.status_code != 200:
            raise HTTPException(status_code=resp.status_code, detail=resp.text)
        return resp.json()


@router.get("/appointments/{appointment_id}")
def get_appointment(
    appointment_id: str,
    token_payload: dict = Depends(verify_bearer_token),
):
    """Obtener detalle de una cita específica."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=10.0) as client:
        clinic_id, _, _ = _get_dentist_clinic_id(token_payload, client, headers)

        resp = client.get(
            f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/appointments/{appointment_id}",
            headers=headers,
        )
        if resp.status_code != 200:
            raise HTTPException(status_code=resp.status_code, detail=resp.text)
        return resp.json()


@router.put("/appointments/{appointment_id}")
def reschedule_appointment(
    appointment_id: str,
    payload: AppointmentRescheduleRequest,
    token_payload: dict = Depends(verify_bearer_token),
):
    """HU0030 CA4: Reprogramar cita validando disponibilidad y previniendo cruces."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=10.0) as client:
        clinic_id, _, _ = _get_dentist_clinic_id(token_payload, client, headers)

        start_t = _parse_time_str(payload.start_time)
        end_t = _parse_time_str(payload.end_time)

        internal_payload = {
            "appointment_date": payload.appointment_date.isoformat(),
            "start_time": start_t.strftime("%H:%M:%S"),
            "end_time": end_t.strftime("%H:%M:%S"),
            "notes": payload.notes,
        }

        resp = client.put(
            f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/appointments/{appointment_id}",
            headers=headers,
            json=internal_payload,
        )
        if resp.status_code != 200:
            try:
                error_detail = resp.json().get("detail", resp.text)
            except Exception:
                error_detail = resp.text
            raise HTTPException(status_code=resp.status_code, detail=error_detail)
        return resp.json()


@router.patch("/appointments/{appointment_id}/cancel")
def cancel_appointment(
    appointment_id: str,
    payload: AppointmentCancelRequest,
    token_payload: dict = Depends(verify_bearer_token),
):
    """HU0030 CA4: Cancelar cita liberando el horario de la agenda."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=10.0) as client:
        clinic_id, _, _ = _get_dentist_clinic_id(token_payload, client, headers)

        resp = client.patch(
            f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/appointments/{appointment_id}/cancel",
            headers=headers,
            json={"cancellation_reason": payload.cancellation_reason},
        )
        if resp.status_code != 200:
            raise HTTPException(status_code=resp.status_code, detail=resp.text)
        return resp.json()


@router.patch("/appointments/{appointment_id}/status")
def update_appointment_status(
    appointment_id: str,
    payload: AppointmentStatusUpdateRequest,
    token_payload: dict = Depends(verify_bearer_token),
):
    """Actualizar estado de la cita (PROGRAMADA, CONFIRMADA, ATENDIDA)."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=10.0) as client:
        clinic_id, _, _ = _get_dentist_clinic_id(token_payload, client, headers)

        resp = client.patch(
            f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/appointments/{appointment_id}/status",
            headers=headers,
            json={"status": payload.status},
        )
        if resp.status_code != 200:
            raise HTTPException(status_code=resp.status_code, detail=resp.text)
        return resp.json()
