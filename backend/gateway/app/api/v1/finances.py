from typing import Optional, List, Dict, Any
import httpx
from fastapi import APIRouter, Depends, HTTPException, status, Query
from pydantic import BaseModel, Field
from app.core.config import settings
from app.core.security import verify_bearer_token

router = APIRouter(prefix="/api/v1", tags=["Finances & Payments"])


class GatewayPaymentCreateRequest(BaseModel):
    patient_id: str
    patient_name: Optional[str] = None
    order_id: Optional[str] = None
    budget_id: Optional[str] = None
    amount: float = Field(..., gt=0.0)
    currency: str = Field(default="PEN", max_length=3)
    payment_method: str = Field(..., pattern="^(YAPE|PLIN|TARJETA|TRANSFERENCIA|EFECTIVO)$")
    reference_code: Optional[str] = Field(None, max_length=100)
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
    return clinic_data["id"], user_id


from app.api.v1.patients import _verify_patient_clinic_access

@router.post("/payments", status_code=status.HTTP_201_CREATED)
def record_payment(
    payload: GatewayPaymentCreateRequest,
    token_payload: dict = Depends(verify_bearer_token),
):
    """HU0058 CA1, CA2: Registrar pago de paciente y emitir recibo correlativo."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client() as client:
        clinic_id, user_id = _get_dentist_clinic_id(token_payload, client, headers)
        _verify_patient_clinic_access(payload.patient_id, clinic_id, client, headers)

        resp = client.post(
            f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/payments",
            headers=headers,
            json=payload.model_dump(),
        )
        if resp.status_code == 201:
            return resp.json()
        raise HTTPException(status_code=resp.status_code, detail=resp.text)


@router.get("/patients/{patient_id}/payments")
def get_patient_payments(
    patient_id: str,
    payment_method: Optional[str] = None,
    token_payload: dict = Depends(verify_bearer_token),
):
    """HU0058 CA4: Historial de transacciones financieras del paciente."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client() as client:
        clinic_id, _ = _get_dentist_clinic_id(token_payload, client, headers)
        _verify_patient_clinic_access(patient_id, clinic_id, client, headers)

        params = {}
        if payment_method:
            params["payment_method"] = payment_method

        resp = client.get(
            f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/patients/{patient_id}/payments",
            headers=headers,
            params=params,
        )
        if resp.status_code == 200:
            return resp.json()
        raise HTTPException(status_code=resp.status_code, detail=resp.text)


@router.get("/payments/{payment_id}/receipt")
def get_payment_receipt(
    payment_id: str,
    token_payload: dict = Depends(verify_bearer_token),
):
    """HU0058 CA3: Obtener recibo formal descargable con código hash verificado."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client() as client:
        clinic_id, _ = _get_dentist_clinic_id(token_payload, client, headers)

        resp = client.get(
            f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/payments/{payment_id}/receipt",
            headers=headers,
        )
        if resp.status_code == 200:
            return resp.json()
        raise HTTPException(status_code=resp.status_code, detail=resp.text)


@router.get("/finances/summary")
def get_financial_summary(
    period: str = Query("this_month", pattern="^(today|this_week|this_month|this_year|all)$"),
    token_payload: dict = Depends(verify_bearer_token),
):
    """HU0059 CA1, CA2: Resumen financiero y flujo de caja de la clínica."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client() as client:
        clinic_id, _ = _get_dentist_clinic_id(token_payload, client, headers)

        resp = client.get(
            f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/finances/summary",
            headers=headers,
            params={"period": period},
        )
        if resp.status_code == 200:
            return resp.json()
        raise HTTPException(status_code=resp.status_code, detail=resp.text)


@router.get("/finances/export")
def export_financial_report(
    period: str = Query("this_month", pattern="^(today|this_week|this_month|this_year|all)$"),
    token_payload: dict = Depends(verify_bearer_token),
):
    """HU0059 CA3: Exportación de reporte formal contable para la clínica."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client() as client:
        clinic_id, _ = _get_dentist_clinic_id(token_payload, client, headers)

        resp = client.get(
            f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/finances/export",
            headers=headers,
            params={"period": period},
        )
        if resp.status_code == 200:
            return resp.json()
        raise HTTPException(status_code=resp.status_code, detail=resp.text)
