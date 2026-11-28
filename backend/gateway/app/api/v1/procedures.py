from typing import Optional, List
import httpx
from fastapi import APIRouter, Depends, HTTPException, status
from pydantic import BaseModel, Field
from app.core.config import settings
from app.core.security import verify_bearer_token, check_dentist_write_subscription

router = APIRouter(prefix="/api/v1", tags=["Procedures & Treatments"])


class CreateProcedureRequest(BaseModel):
    name: str = Field(..., min_length=2, max_length=150)
    category: str = Field(default="GENERAL", max_length=50)
    price: float = Field(..., ge=0.0)
    currency: str = Field(default="PEN", max_length=3)
    estimated_duration_minutes: Optional[int] = Field(default=45, ge=5, le=480)
    duration_value: Optional[int] = Field(default=None, ge=1)
    duration_unit: Optional[str] = Field(default="minutos", max_length=20)
    description: Optional[str] = None


class UpdateProcedureRequest(BaseModel):
    name: Optional[str] = Field(None, min_length=2, max_length=150)
    category: Optional[str] = Field(None, max_length=50)
    price: Optional[float] = Field(None, ge=0.0)
    estimated_duration_minutes: Optional[int] = Field(None, ge=5, le=480)
    duration_value: Optional[int] = Field(None, ge=1)
    duration_unit: Optional[str] = Field(None, max_length=20)
    description: Optional[str] = None
    is_active: Optional[bool] = None


class CreateTreatmentBatchRequest(BaseModel):
    procedure_id: Optional[str] = None
    procedure_name: str = Field(..., min_length=2, max_length=150)
    procedure_category: str = Field(default="GENERAL", max_length=50)
    teeth: List[int] = Field(default=[], description="List of FDI tooth numbers e.g. [16, 26]")
    tooth_surface: Optional[str] = Field(default="GENERAL", max_length=20)
    unit_price: float = Field(..., ge=0.0)
    clinical_notes: Optional[str] = None


class UpdateTreatmentRequest(BaseModel):
    price: Optional[float] = Field(None, ge=0.0)
    status: Optional[str] = Field(None, max_length=30)
    clinical_notes: Optional[str] = None
    tooth_surface: Optional[str] = None


def _get_dentist_clinic_id(token_payload: dict, client: httpx.Client, headers: dict) -> tuple:
    user_id = token_payload.get("sub")
    if not user_id:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Token no contiene identificador de usuario."
        )

    # Resolve professional profile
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

    # Resolve clinic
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
    return clinic_data["id"], prof_id


def _verify_patient_clinic_access(patient_id: str, clinic_id: str, client: httpx.Client, headers: dict):
    resp = client.get(
        f"{settings.IDENTITY_SERVICE_URL}/internal/patients/{patient_id}",
        headers=headers,
    )
    if resp.status_code == 404:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Paciente no encontrado.")
    if resp.status_code == 200:
        data = resp.json()
        patient_clinic_id = data.get("clinic_id")
        if patient_clinic_id and str(patient_clinic_id) != str(clinic_id):
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Acceso restringido: El paciente pertenece a otra clínica."
            )


# ==============================================================================
# PROCEDURES CATALOG (HU0031)
# ==============================================================================

@router.get("/procedures")
def get_procedures_catalog(
    category: Optional[str] = None,
    search: Optional[str] = None,
    active_only: bool = True,
    token_payload: dict = Depends(verify_bearer_token),
):
    """HU0031: Listar procedimientos del catálogo de la clínica con precios en Soles."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=5.0) as client:
        clinic_id, _ = _get_dentist_clinic_id(token_payload, client, headers)
        params = {"active_only": active_only}
        if category:
            params["category"] = category
        if search:
            params["search"] = search

        resp = client.get(
            f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/procedures",
            headers=headers,
            params=params,
        )
        if resp.status_code != 200:
            raise HTTPException(status_code=resp.status_code, detail="Error al consultar catálogo de procedimientos.")
        return resp.json()


@router.post("/procedures", status_code=status.HTTP_201_CREATED)
def create_procedure(
    payload: CreateProcedureRequest,
    token_payload: dict = Depends(verify_bearer_token),
):
    """HU0031 CA3: Agregar nuevo procedimiento con costo al catálogo."""
    # O-082: Bloquear escritura si membresía vencida
    user_id = token_payload.get("sub")
    if (token_payload.get("role") or "").upper() != "PATIENT":
        check_dentist_write_subscription(user_id)
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=5.0) as client:
        clinic_id, _ = _get_dentist_clinic_id(token_payload, client, headers)

        resp = client.post(
            f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/procedures",
            headers=headers,
            json=payload.dict(),
        )
        if resp.status_code != 201:
            detail = resp.json().get("detail", "Error al crear procedimiento.")
            raise HTTPException(status_code=resp.status_code, detail=detail)
        return resp.json()


@router.put("/procedures/{procedure_id}")
def update_procedure(
    procedure_id: str,
    payload: UpdateProcedureRequest,
    token_payload: dict = Depends(verify_bearer_token),
):
    # O-082: Bloquear escritura si membresía vencida
    user_id = token_payload.get("sub")
    if (token_payload.get("role") or "").upper() != "PATIENT":
        check_dentist_write_subscription(user_id)
    """HU0031 CA1: Actualizar precio u otros datos del procedimiento para futuros presupuestos."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=5.0) as client:
        clinic_id, _ = _get_dentist_clinic_id(token_payload, client, headers)

        resp = client.put(
            f"{settings.CLINIC_SERVICE_URL}/internal/procedures/{procedure_id}",
            headers=headers,
            params={"clinic_id": clinic_id},
            json=payload.dict(exclude_unset=True),
        )
        if resp.status_code != 200:
            detail = resp.json().get("detail", "Error al actualizar procedimiento.")
            raise HTTPException(status_code=resp.status_code, detail=detail)
        return resp.json()


@router.delete("/procedures/{procedure_id}")
def delete_procedure(
    procedure_id: str,
    token_payload: dict = Depends(verify_bearer_token),
):
    # O-082: Bloquear escritura si membresía vencida
    user_id = token_payload.get("sub")
    if (token_payload.get("role") or "").upper() != "PATIENT":
        check_dentist_write_subscription(user_id)
    """HU0031 CA4: Eliminar/desactivar procedimiento para que desaparezca de las opciones desplegables."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=5.0) as client:
        clinic_id, _ = _get_dentist_clinic_id(token_payload, client, headers)

        resp = client.delete(
            f"{settings.CLINIC_SERVICE_URL}/internal/procedures/{procedure_id}",
            headers=headers,
            params={"clinic_id": clinic_id},
        )
        if resp.status_code != 200:
            detail = resp.json().get("detail", "Error al eliminar procedimiento.")
            raise HTTPException(status_code=resp.status_code, detail=detail)
        return resp.json()


# ==============================================================================
# PATIENT TREATMENTS & ODONTOGRAM (HU0046, HU0023)
# ==============================================================================

@router.get("/patients/{patient_id}/treatments")
def get_patient_treatments(
    patient_id: str,
    tooth_number: Optional[int] = None,
    status_filter: Optional[str] = None,
    token_payload: dict = Depends(verify_bearer_token),
):
    """HU0023: Consultar lista de tratamientos asociados al paciente."""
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
        if tooth_number is not None:
            params["tooth_number"] = tooth_number
        if status_filter:
            params["status_filter"] = status_filter

        resp = client.get(
            f"{settings.CLINIC_SERVICE_URL}/internal/patients/{real_patient_id}/treatments",
            headers=headers,
            params=params,
        )
        if resp.status_code != 200:
            raise HTTPException(status_code=resp.status_code, detail="Error al consultar tratamientos del paciente.")
        return resp.json()


@router.post("/patients/{patient_id}/treatments", status_code=status.HTTP_201_CREATED)
def create_patient_treatments(
    patient_id: str,
    payload: CreateTreatmentBatchRequest,
    token_payload: dict = Depends(verify_bearer_token),
):
    """HU0046 CA2/CA3 & HU0023 CA1/CA2/CA3: Asociar tratamiento a una o más piezas dentales con precio y nota."""
    # O-082: Bloquear escritura si membresía vencida
    user_id = token_payload.get("sub")
    if (token_payload.get("role") or "").upper() != "PATIENT":
        check_dentist_write_subscription(user_id)
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=5.0) as client:
        clinic_id, dentist_id = _get_dentist_clinic_id(token_payload, client, headers)
        _verify_patient_clinic_access(patient_id, clinic_id, client, headers)

        body = payload.dict()
        body["dentist_id"] = dentist_id

        resp = client.post(
            f"{settings.CLINIC_SERVICE_URL}/internal/patients/{patient_id}/treatments/batch",
            headers=headers,
            params={"clinic_id": clinic_id},
            json=body,
        )
        if resp.status_code != 201:
            detail = resp.json().get("detail", "Error al registrar tratamientos.")
            raise HTTPException(status_code=resp.status_code, detail=detail)
        return resp.json()


@router.put("/treatments/{treatment_id}")
def update_patient_treatment(
    treatment_id: str,
    payload: UpdateTreatmentRequest,
    token_payload: dict = Depends(verify_bearer_token),
):
    # O-082: Bloquear escritura si membresía vencida
    user_id = token_payload.get("sub")
    if (token_payload.get("role") or "").upper() != "PATIENT":
        check_dentist_write_subscription(user_id)
    """HU0023 CA4: Modificar tratamiento registrado."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=5.0) as client:
        clinic_id, _ = _get_dentist_clinic_id(token_payload, client, headers)

        resp = client.put(
            f"{settings.CLINIC_SERVICE_URL}/internal/treatments/{treatment_id}",
            headers=headers,
            params={"clinic_id": clinic_id},
            json=payload.dict(exclude_unset=True),
        )
        if resp.status_code != 200:
            detail = resp.json().get("detail", "Error al actualizar tratamiento.")
            raise HTTPException(status_code=resp.status_code, detail=detail)
        return resp.json()


@router.delete("/treatments/{treatment_id}")
def delete_patient_treatment(
    treatment_id: str,
    token_payload: dict = Depends(verify_bearer_token),
):
    # O-082: Bloquear escritura si membresía vencida
    user_id = token_payload.get("sub")
    if (token_payload.get("role") or "").upper() != "PATIENT":
        check_dentist_write_subscription(user_id)
    """HU0023 CA4 & HU0031 CA2: Eliminar tratamiento del plan sin alterar precios históricos de otros ítems."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=5.0) as client:
        clinic_id, _ = _get_dentist_clinic_id(token_payload, client, headers)

        resp = client.delete(
            f"{settings.CLINIC_SERVICE_URL}/internal/treatments/{treatment_id}",
            headers=headers,
            params={"clinic_id": clinic_id},
        )
        if resp.status_code != 200:
            detail = resp.json().get("detail", "Error al eliminar tratamiento.")
            raise HTTPException(status_code=resp.status_code, detail=detail)
        return resp.json()
