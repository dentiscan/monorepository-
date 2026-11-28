from typing import Optional, List, Dict, Any
import httpx
from fastapi import APIRouter, Depends, HTTPException, status, Query
from pydantic import BaseModel, Field
from app.core.config import settings
from app.core.security import verify_bearer_token, check_dentist_write_subscription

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
    # O-082: Bloquear escritura si membresía vencida
    user_id = token_payload.get("sub")
    if (token_payload.get("role") or "").upper() != "PATIENT":
        check_dentist_write_subscription(user_id)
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
    """HU0058 CA4: Historial de transacciones financieras del paciente (soporta DENTIST y PATIENT)."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    params = {}
    if payment_method:
        params["payment_method"] = payment_method

    with httpx.Client(timeout=8.0) as client:
        caller_role = (token_payload.get("role") or "DENTIST").upper()
        caller_user_id = str(token_payload.get("sub") or "")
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
            allowed_ids = {str(pat_data.get("user_id") or ""), str(pat_data.get("id") or "")}
            if caller_user_id not in allowed_ids or str(patient_id) not in allowed_ids:
                raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="No autorizado para consultar los pagos de otro paciente.")
            clinic_id = pat_data.get("clinic_id")
            if not clinic_id:
                return []
            target_patient_id = pat_data.get("id") or patient_id
        else:
            clinic_id, _ = _get_dentist_clinic_id(token_payload, client, headers)
            _verify_patient_clinic_access(patient_id, clinic_id, client, headers)
            target_patient_id = patient_id

        resp = client.get(
            f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/patients/{target_patient_id}/payments",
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


class GatewayCancelOperationRequest(BaseModel):
    operation_type: str
    reason: Optional[str] = None


class GatewayRemindPaymentRequest(BaseModel):
    patient_id: str
    item_type: str
    item_id: str
    amount: float
    concept: str


@router.get("/finances/operations")
def get_financial_operations(
    search: Optional[str] = Query(None),
    date_range: Optional[str] = Query(None),
    from_date: Optional[str] = Query(None),
    to_date: Optional[str] = Query(None),
    status_filter: Optional[str] = Query(None),
    payment_method: Optional[str] = Query(None),
    token_payload: dict = Depends(verify_bearer_token),
):
    """Figma O-044 / O-045: Operaciones financieras de la clínica con filtros y búsqueda."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client() as client:
        clinic_id, _ = _get_dentist_clinic_id(token_payload, client, headers)

        params = {}
        if search:
            params["search"] = search
        if date_range:
            params["date_range"] = date_range
        if from_date:
            params["from_date"] = from_date
        if to_date:
            params["to_date"] = to_date
        if status_filter:
            params["status_filter"] = status_filter
        if payment_method:
            params["payment_method"] = payment_method

        resp = client.get(
            f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/finances/operations",
            headers=headers,
            params=params,
        )
        if resp.status_code == 200:
            return resp.json()
        raise HTTPException(status_code=resp.status_code, detail=resp.text)


@router.get("/patients/{patient_id}/finances")
def get_patient_financial_profile(
    patient_id: str,
    token_payload: dict = Depends(verify_bearer_token),
):
    """Figma O-030: Perfil financiero detallado del paciente."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client() as client:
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
                raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Clínica no asociada al paciente.")
            target_patient_id = pat_data.get("id")
        else:
            clinic_id, _ = _get_dentist_clinic_id(token_payload, client, headers)
            _verify_patient_clinic_access(patient_id, clinic_id, client, headers)
            target_patient_id = patient_id

        resp = client.get(
            f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/patients/{target_patient_id}/financial-profile",
            headers=headers,
        )
        if resp.status_code == 200:
            return resp.json()
        raise HTTPException(status_code=resp.status_code, detail=resp.text)


@router.post("/finances/operations/{operation_id}/cancel")
def cancel_financial_operation(
    operation_id: str,
    payload: GatewayCancelOperationRequest,
    token_payload: dict = Depends(verify_bearer_token),
):
    # O-082: Bloquear escritura si membresía vencida
    user_id = token_payload.get("sub")
    if (token_payload.get("role") or "").upper() != "PATIENT":
        check_dentist_write_subscription(user_id)
    """Figma O-044: Cancelar operación financiera (orden, plan o presupuesto)."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client() as client:
        clinic_id, _ = _get_dentist_clinic_id(token_payload, client, headers)

        resp = client.post(
            f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/finances/operations/{operation_id}/cancel",
            headers=headers,
            json=payload.model_dump(),
        )
        if resp.status_code == 200:
            return resp.json()
        raise HTTPException(status_code=resp.status_code, detail=resp.text)


@router.post("/finances/operations/{operation_id}/restore")
def restore_financial_operation(
    operation_id: str,
    payload: GatewayCancelOperationRequest,
    token_payload: dict = Depends(verify_bearer_token),
):
    # O-082: Bloquear escritura si membresía vencida
    user_id = token_payload.get("sub")
    if (token_payload.get("role") or "").upper() != "PATIENT":
        check_dentist_write_subscription(user_id)
    """Figma O-044: Restaurar operación financiera cancelada."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client() as client:
        clinic_id, _ = _get_dentist_clinic_id(token_payload, client, headers)

        resp = client.post(
            f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/finances/operations/{operation_id}/restore",
            headers=headers,
            json=payload.model_dump(),
        )
        if resp.status_code == 200:
            return resp.json()
        raise HTTPException(status_code=resp.status_code, detail=resp.text)


@router.post("/patients/{patient_id}/remind-payment")
def remind_payment(
    patient_id: str,
    payload: GatewayRemindPaymentRequest,
    token_payload: dict = Depends(verify_bearer_token),
):
    # O-082: Bloquear escritura si membresía vencida
    user_id = token_payload.get("sub")
    if (token_payload.get("role") or "").upper() != "PATIENT":
        check_dentist_write_subscription(user_id)
    """Figma O-030: Enviar recordatorio de pago a paciente vía chat y push notification."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client() as client:
        clinic_id, user_id = _get_dentist_clinic_id(token_payload, client, headers)
        _verify_patient_clinic_access(patient_id, clinic_id, client, headers)

        resp = client.post(
            f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/patients/{patient_id}/remind-payment",
            headers=headers,
            json=payload.model_dump(),
        )
        if resp.status_code == 200:
            try:
                dispatch_push_notification(
                    recipient_user_id=str(patient_id),
                    event_type="PAYMENT_REMINDER",
                    title="Recordatorio de Pago - DentiScan",
                    body=f"Tienes un pago pendiente de S/ {payload.amount:.2f}: {payload.concept}",
                    payload_data={
                        "route": f"/patients/{patient_id}/finances",
                        "type": "PAYMENT_REMINDER",
                        "item_id": payload.item_id,
                    },
                    client=client,
                    headers=headers,
                )
            except Exception:
                pass
            return resp.json()
        raise HTTPException(status_code=resp.status_code, detail=resp.text)

