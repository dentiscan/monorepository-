from typing import Optional, List, Dict, Any
from datetime import datetime, date, time
import uuid
import httpx
from fastapi import APIRouter, Depends, HTTPException, status, Query
from pydantic import BaseModel, Field
from app.core.config import settings
from app.core.security import verify_bearer_token, check_dentist_write_subscription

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


def _resolve_caller_identity_and_clinic(token_payload: dict, client: httpx.Client, headers: dict) -> tuple:
    caller_role = token_payload.get("role", "DENTIST")
    caller_user_id = token_payload.get("sub")
    if not caller_user_id:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Token no contiene identificador de usuario."
        )

    if caller_role == "PATIENT":
        pat_resp = client.get(
            f"{settings.IDENTITY_SERVICE_URL}/internal/patients/by-user/{caller_user_id}",
            headers=headers,
        )
        if pat_resp.status_code != 200:
            pat_resp = client.get(
                f"{settings.IDENTITY_SERVICE_URL}/internal/patients/{caller_user_id}",
                headers=headers,
            )
        if pat_resp.status_code != 200:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail="Perfil del paciente no encontrado."
            )
        p_info = pat_resp.json()
        clinic_id = p_info.get("clinic_id")
        patient_id = p_info.get("id")
        if not clinic_id:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail="El paciente no tiene una clínica vinculada."
            )
        return caller_role, clinic_id, patient_id, p_info
    else:
        clinic_id, prof_id, prof_data = _get_dentist_clinic_id(token_payload, client, headers)
        return caller_role, clinic_id, prof_id, prof_data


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
    """HU0063 CA1, CA2: Obtener datos completos de la clínica del odontólogo logueado o clínica asociada del paciente."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    caller_role = token_payload.get("role")
    with httpx.Client(timeout=10.0) as client:
        if caller_role == "PATIENT":
            caller_user_id = token_payload.get("sub")
            pat_resp = client.get(
                f"{settings.IDENTITY_SERVICE_URL}/internal/patients/by-user/{caller_user_id}",
                headers=headers,
            )
            if pat_resp.status_code != 200:
                pat_resp = client.get(
                    f"{settings.IDENTITY_SERVICE_URL}/internal/patients/{caller_user_id}",
                    headers=headers,
                )
            if pat_resp.status_code != 200:
                raise HTTPException(status_code=404, detail="Paciente no encontrado.")
            clinic_id = pat_resp.json().get("clinic_id")
            if not clinic_id:
                raise HTTPException(status_code=404, detail="El paciente no tiene una clínica vinculada.")
        else:
            clinic_id, _, _ = _get_dentist_clinic_id(token_payload, client, headers)

        resp = client.get(
            f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/full-detail",
            headers=headers,
        )
        if resp.status_code != 200:
            raise HTTPException(status_code=resp.status_code, detail=resp.text)
        return resp.json()


@router.get("/clinics/{clinic_id}")
def get_clinic_by_id(
    clinic_id: str,
    token_payload: dict = Depends(verify_bearer_token),
):
    """Obtener detalle público completo de una clínica específica por su ID."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=10.0) as client:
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
    # O-082: Bloquear escritura si membresía vencida
    user_id = token_payload.get("sub")
    if (token_payload.get("role") or "").upper() != "PATIENT":
        check_dentist_write_subscription(user_id)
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
    caller_role = token_payload.get("role")
    with httpx.Client(timeout=10.0) as client:
        if caller_role == "PATIENT":
            caller_user_id = token_payload.get("sub")
            pat_resp = client.get(
                f"{settings.IDENTITY_SERVICE_URL}/internal/patients/by-user/{caller_user_id}",
                headers=headers,
            )
            if pat_resp.status_code != 200:
                pat_resp = client.get(
                    f"{settings.IDENTITY_SERVICE_URL}/internal/patients/{caller_user_id}",
                    headers=headers,
                )
            if pat_resp.status_code != 200:
                return []
            p_info = pat_resp.json()
            clinic_id = p_info.get("clinic_id")
            patient_id = p_info.get("id")
            if not clinic_id:
                return []
        else:
            clinic_id, _, _ = _get_dentist_clinic_id(token_payload, client, headers)
            # Prueba K: Validar que el paciente pertenece a la clínica del odontólogo
            if patient_id:
                try:
                    p_chk = client.get(
                        f"{settings.IDENTITY_SERVICE_URL}/internal/patients/{patient_id}",
                        headers=headers,
                    )
                    if p_chk.status_code == 200:
                        p_clin = p_chk.json().get("clinic_id")
                        if p_clin and str(p_clin) != str(clinic_id):
                            raise HTTPException(
                                status_code=status.HTTP_403_FORBIDDEN,
                                detail="Acceso denegado: El paciente no pertenece a su clínica."
                            )
                    elif p_chk.status_code == 404:
                        raise HTTPException(
                            status_code=status.HTTP_404_NOT_FOUND,
                            detail="Paciente no encontrado."
                        )
                except HTTPException:
                    raise
                except Exception:
                    pass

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

        appointments_list = resp.json()
        if caller_role == "PATIENT" and isinstance(appointments_list, list):
            c_resp = client.get(f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}", headers=headers)
            if c_resp.status_code == 200:
                c_data = c_resp.json()
                for app in appointments_list:
                    app["clinic_name"] = c_data.get("name")
                    app["clinic_address"] = c_data.get("address")
                    app["clinic_city"] = c_data.get("city")
                    app["clinic_district"] = c_data.get("district")
                    app["clinic_latitude"] = c_data.get("latitude")
                    app["clinic_longitude"] = c_data.get("longitude")

        return appointments_list


@router.get("/appointments/reasons", response_model=List[str])
def get_appointment_reasons_catalog(
    query: Optional[str] = Query(None, max_length=120, description="Filtro de búsqueda para motivos de cita"),
    token_payload: dict = Depends(verify_bearer_token),
):
    """
    O-020: Retorna catálogo de motivos odontológicos y motivos aprendidos de la clínica del odontólogo.
    Definido explícitamente antes de /appointments/{appointment_id} para evitar colisión de enrutamiento (HTTP 422).
    """
    caller_role = (token_payload.get("role") or "").upper()
    if caller_role != "DENTIST":
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Solo el profesional odontológico autorizado puede consultar el catálogo clínico de motivos.",
        )

    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=10.0) as client:
        clinic_id, _, _ = _get_dentist_clinic_id(token_payload, client, headers)
        params: Dict[str, Any] = {}
        if query and query.strip():
            params["query"] = query.strip()

        resp = client.get(
            f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/appointment-reasons",
            headers=headers,
            params=params,
        )
        if resp.status_code != 200:
            raise HTTPException(status_code=resp.status_code, detail=resp.text)
        return resp.json()


@router.get("/appointments/available-slots")
def get_appointment_available_slots(
    appointment_date: date = Query(..., description="Fecha exacta YYYY-MM-DD"),
    duration_minutes: int = Query(30, ge=5, le=480, description="Duración del bloque en minutos"),
    exclude_appointment_id: Optional[uuid.UUID] = Query(None, description="ID de cita a excluir en reprogramación"),
    limit: Optional[int] = Query(None, ge=0, le=200, description="Límite máximo de horarios retornados"),
    token_payload: dict = Depends(verify_bearer_token),
):
    """
    O-020 / O-021 / P-013: Retorna horarios disponibles de la clínica para la fecha y duración indicadas.
    Definido explícitamente antes de /appointments/{appointment_id} para evitar colisión de enrutamiento (HTTP 422).
    """
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=10.0) as client:
        _, clinic_id, _, _ = _resolve_caller_identity_and_clinic(token_payload, client, headers)
        params: Dict[str, Any] = {
            "appointment_date": appointment_date.isoformat(),
            "duration_minutes": duration_minutes,
        }
        if exclude_appointment_id is not None:
            params["exclude_appointment_id"] = str(exclude_appointment_id)
        if limit is not None:
            params["limit"] = limit

        resp = client.get(
            f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/available-slots",
            headers=headers,
            params=params,
        )
        if resp.status_code != 200:
            try:
                err_detail = resp.json().get("detail", resp.text)
            except Exception:
                err_detail = resp.text
            raise HTTPException(status_code=resp.status_code, detail=err_detail)
        return resp.json()


@router.get("/appointments/clinic-busy-slots")
def get_appointment_clinic_busy_slots(
    start_date: date = Query(..., description="Fecha inicial YYYY-MM-DD"),
    end_date: date = Query(..., description="Fecha final YYYY-MM-DD"),
    token_payload: dict = Depends(verify_bearer_token),
):
    """
    P-013 / O-020: Retorna intervalos ocupados (anonimizados) de la clínica asociada al usuario.
    Definido explícitamente antes de /appointments/{appointment_id} para evitar colisión de enrutamiento.
    """
    caller_role = token_payload.get("role", "DENTIST")
    if caller_role not in ("PATIENT", "DENTIST"):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Rol no autorizado para consultar disponibilidad de la clínica.",
        )
    if end_date < start_date:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="end_date debe ser mayor o igual a start_date.",
        )

    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=10.0) as client:
        _, clinic_id, _, _ = _resolve_caller_identity_and_clinic(token_payload, client, headers)
        resp = client.get(
            f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/busy-slots",
            headers=headers,
            params={
                "start_date": start_date.isoformat(),
                "end_date": end_date.isoformat(),
            },
        )
        if resp.status_code != 200:
            try:
                err_detail = resp.json().get("detail", resp.text)
            except Exception:
                err_detail = resp.text
            raise HTTPException(status_code=resp.status_code, detail=err_detail)
        return resp.json()


@router.get("/appointments/{appointment_id}")
def get_appointment(
    appointment_id: str,
    token_payload: dict = Depends(verify_bearer_token),
):
    """Obtener detalle de una cita específica."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=10.0) as client:
        caller_role, clinic_id, entity_id, _ = _resolve_caller_identity_and_clinic(token_payload, client, headers)

        resp = client.get(
            f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/appointments/{appointment_id}",
            headers=headers,
        )
        if resp.status_code != 200:
            raise HTTPException(status_code=resp.status_code, detail=resp.text)
        
        appt_data = resp.json()
        if caller_role == "PATIENT":
            if str(appt_data.get("patient_id")) != str(entity_id):
                raise HTTPException(
                    status_code=status.HTTP_403_FORBIDDEN,
                    detail="Acceso denegado: No tienes autorización para consultar citas de otro paciente."
                )
        return appt_data


@router.put("/appointments/{appointment_id}")
def reschedule_appointment(
    appointment_id: str,
    payload: AppointmentRescheduleRequest,
    token_payload: dict = Depends(verify_bearer_token),
):
    """HU0030 CA4: Reprogramar cita validando disponibilidad y previniendo cruces."""
    # O-082: Bloquear escritura si membresía vencida
    user_id = token_payload.get("sub")
    if (token_payload.get("role") or "").upper() != "PATIENT":
        check_dentist_write_subscription(user_id)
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
    """HU0030 CA4: Cancelar cita liberando el horario de la agenda (Odontólogo o Paciente)."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=10.0) as client:
        caller_role, clinic_id, entity_id, _ = _resolve_caller_identity_and_clinic(token_payload, client, headers)
        if caller_role != "PATIENT":
            user_id = token_payload.get("sub")
            check_dentist_write_subscription(user_id)

        # Si el solicitante es paciente: verificar propiedad estricta de la cita y estado
        if caller_role == "PATIENT":
            resp_get = client.get(
                f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/appointments/{appointment_id}",
                headers=headers,
            )
            if resp_get.status_code != 200:
                raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Cita no encontrada.")
            appt_data = resp_get.json()

            if str(appt_data.get("patient_id")) != str(entity_id):
                raise HTTPException(
                    status_code=status.HTTP_403_FORBIDDEN,
                    detail="No tienes autorización para cancelar citas de otro paciente."
                )

            current_st = str(appt_data.get("status", "")).upper()
            if current_st in ["CANCELADA", "CANCELLED"]:
                raise HTTPException(
                    status_code=status.HTTP_400_BAD_REQUEST,
                    detail="La cita ya se encuentra cancelada."
                )
            if current_st in ["ATENDIDA", "COMPLETADA"]:
                raise HTTPException(
                    status_code=status.HTTP_400_BAD_REQUEST,
                    detail="No se puede cancelar una cita que ya fue atendida."
                )

        resp = client.patch(
            f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/appointments/{appointment_id}/cancel",
            headers=headers,
            json={
                "cancellation_reason": payload.cancellation_reason.strip(),
                "cancelled_by_role": caller_role,
            },
        )
        if resp.status_code != 200:
            try:
                err_detail = resp.json().get("detail", resp.text)
            except Exception:
                err_detail = resp.text
            raise HTTPException(status_code=resp.status_code, detail=err_detail)
        return resp.json()


@router.post("/appointments/{appointment_id}/confirm")
def confirm_appointment_endpoint(
    appointment_id: str,
    token_payload: dict = Depends(verify_bearer_token),
):
    """Confirmación oficial de cita odontológica por el paciente."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=10.0) as client:
        caller_role, clinic_id, entity_id, _ = _resolve_caller_identity_and_clinic(token_payload, client, headers)

        if caller_role != "PATIENT":
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="La confirmación de asistencia debe ser realizada exclusivamente por el paciente."
            )

        resp = client.get(
            f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/appointments/{appointment_id}",
            headers=headers,
        )
        if resp.status_code != 200:
            raise HTTPException(status_code=resp.status_code, detail="Cita no encontrada.")

        appt = resp.json()

        # Validación 1: Pertenencia al paciente autenticado
        if str(appt.get("patient_id")) != str(entity_id):
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Acceso denegado: No puedes confirmar citas de otro paciente."
            )

        current_st = (appt.get("status") or "").upper()

        # Validación 2: Idempotencia si ya está confirmada
        if current_st == "CONFIRMADA":
            return appt

        # Validación 3: No se puede confirmar una cancelada
        if current_st == "CANCELADA":
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="No se puede confirmar una cita que ha sido cancelada."
            )

        # Validación 4: No se puede confirmar una atendida
        if current_st == "ATENDIDA":
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="No se puede modificar una cita que ya fue atendida por el profesional odontológico."
            )

        # Validación 5: No se puede confirmar una cita cuya hora de inicio ya pasó
        try:
            try:
                import zoneinfo
                lima_tz = zoneinfo.ZoneInfo("America/Lima")
            except Exception:
                lima_tz = None
            now_lima = datetime.now(lima_tz) if lima_tz else datetime.utcnow()

            raw_d = appt.get("appointment_date")
            raw_t = appt.get("start_time")
            if raw_d and raw_t:
                if isinstance(raw_d, str):
                    d_pts = [int(x) for x in raw_d.split("-")]
                    appt_d = date(d_pts[0], d_pts[1], d_pts[2])
                else:
                    appt_d = raw_d

                t_pts = [int(x) for x in str(raw_t).split(":")[:2]]
                appt_t = time(t_pts[0], t_pts[1])

                if appt_d < now_lima.date() or (appt_d == now_lima.date() and appt_t <= now_lima.time()):
                    raise HTTPException(
                        status_code=status.HTTP_400_BAD_REQUEST,
                        detail="No se puede confirmar una cita cuya hora de inicio ya ha pasado."
                    )
        except HTTPException:
            raise
        except Exception:
            pass

        # 3. Persistir cambio a CONFIRMADA en clinic_service
        patch_resp = client.patch(
            f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/appointments/{appointment_id}/status",
            headers=headers,
            json={"status": "CONFIRMADA"},
        )
        if patch_resp.status_code != 200:
            raise HTTPException(status_code=patch_resp.status_code, detail=patch_resp.text)
        return patch_resp.json()


@router.patch("/appointments/{appointment_id}/status")
def update_appointment_status(
    appointment_id: str,
    payload: AppointmentStatusUpdateRequest,
    token_payload: dict = Depends(verify_bearer_token),
):
    """Actualizar estado de la cita."""
    caller_role = token_payload.get("role", "DENTIST")
    if caller_role != "PATIENT":
        user_id = token_payload.get("sub")
        check_dentist_write_subscription(user_id)
    if caller_role == "PATIENT":
        if payload.status != "CONFIRMADA":
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="El paciente únicamente tiene autorización para confirmar citas (estado CONFIRMADA)."
            )
        return confirm_appointment_endpoint(appointment_id, token_payload)

    # Odontólogo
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
