from typing import Optional, List, Tuple
import httpx
from fastapi import APIRouter, Depends, HTTPException, status, Response
from pydantic import BaseModel, Field
from app.core.config import settings
from app.core.security import verify_bearer_token, check_dentist_write_subscription
from app.services.push_service import dispatch_push_notification

router = APIRouter(prefix="/api/v1", tags=["Budgets & Reports"])


class BudgetItemPayload(BaseModel):
    treatment_id: Optional[str] = None
    procedure_name: str = Field(..., min_length=2, max_length=150)
    tooth_number: Optional[int] = Field(None, ge=11, le=48)
    tooth_surface: Optional[str] = Field(default="GENERAL", max_length=20)
    unit_price: float = Field(..., ge=0.0)
    quantity: int = Field(default=1, ge=1, le=100)
    notes: Optional[str] = None


class CreateBudgetRequest(BaseModel):
    title: str = Field(default="Presupuesto Integral", max_length=150)
    items: List[BudgetItemPayload] = Field(default=[])
    discount_type: str = Field(default="NONE", pattern="^(NONE|PERCENTAGE|FIXED)$")
    discount_value: float = Field(default=0.0, ge=0.0)
    tax_rate: float = Field(default=0.0, ge=0.0, le=1.0)
    notes: Optional[str] = None
    treatment_duration_value: Optional[int] = Field(None, ge=1)
    treatment_duration_unit: Optional[str] = Field(None, max_length=20)
    plan_id: Optional[str] = None
    parent_budget_id: Optional[str] = None
    radiograph_id: Optional[str] = None
    analysis_id: Optional[str] = None
    metadata_json: Optional[str] = None


class UpdateBudgetRequest(BaseModel):
    title: Optional[str] = Field(None, max_length=150)
    items: Optional[List[BudgetItemPayload]] = None
    discount_type: Optional[str] = Field(None, pattern="^(NONE|PERCENTAGE|FIXED)$")
    discount_value: Optional[float] = Field(None, ge=0.0)
    tax_rate: Optional[float] = Field(None, ge=0.0, le=1.0)
    notes: Optional[str] = None
    treatment_duration_value: Optional[int] = Field(None, ge=1)
    treatment_duration_unit: Optional[str] = Field(None, max_length=20)
    radiograph_id: Optional[str] = None
    analysis_id: Optional[str] = None
    metadata_json: Optional[str] = None


class UpdateBudgetStatusRequest(BaseModel):
    status: str = Field(..., pattern="^(DRAFT|SENT|APPROVED|REJECTED|SUPERSEDED)$")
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
    return clinic_data["id"], prof_id, prof_data


def _verify_patient_clinic_access(patient_id: str, clinic_id: str, client: httpx.Client, headers: dict):
    resp = client.get(
        f"{settings.IDENTITY_SERVICE_URL}/internal/patients/{patient_id}",
        headers=headers,
    )
    if resp.status_code != 200:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Paciente no encontrado en el sistema."
        )
    pat_data = resp.json()
    pat_clinic_id = pat_data.get("clinic_id")
    if str(pat_clinic_id) != str(clinic_id):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Acceso denegado: El paciente no pertenece a la clínica activa del odontólogo."
        )
    return pat_data


def _get_caller_clinic_and_patient(token_payload: dict, client: httpx.Client, headers: dict) -> Tuple[str, Optional[str], Optional[str]]:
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
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Paciente no tiene clínica vinculada.")
        real_patient_id = str(pat_data.get("id"))
        return str(clinic_id), None, real_patient_id
    else:
        clinic_id, prof_id, _ = _get_dentist_clinic_id(token_payload, client, headers)
        return str(clinic_id), str(prof_id), None


# ============================================================================
# HU0024: Consolidación de costos y generación de presupuesto formal
# ============================================================================

@router.post("/patients/{patient_id}/budgets", status_code=status.HTTP_201_CREATED)
def create_patient_budget(
    patient_id: str,
    payload: CreateBudgetRequest,
    token_payload: dict = Depends(verify_bearer_token),
):
    """HU0024 CA1, CA2, CA3, CA4: Consolidar tratamientos y generar presupuesto formal."""
    # O-082: Bloquear escritura si membresía vencida
    user_id = token_payload.get("sub")
    if (token_payload.get("role") or "").upper() != "PATIENT":
        check_dentist_write_subscription(user_id)
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=10.0) as client:
        clinic_id, prof_id, _ = _get_dentist_clinic_id(token_payload, client, headers)
        _verify_patient_clinic_access(patient_id, clinic_id, client, headers)

        data = payload.dict()
        data["patient_id"] = patient_id
        data["dentist_id"] = prof_id

        resp = client.post(
            f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/patients/{patient_id}/budgets",
            json=data,
            headers=headers,
        )
        if resp.status_code not in (200, 201):
            raise HTTPException(status_code=resp.status_code, detail=resp.text)
        return resp.json()


@router.get("/patients/{patient_id}/budgets")
def list_patient_budgets(
    patient_id: str,
    token_payload: dict = Depends(verify_bearer_token),
):
    """Listar todos los presupuestos de un paciente."""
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
            clinic_id, _, _ = _get_dentist_clinic_id(token_payload, client, headers)
            _verify_patient_clinic_access(patient_id, clinic_id, client, headers)
            real_patient_id = patient_id

        resp = client.get(
            f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/patients/{real_patient_id}/budgets",
            headers=headers,
        )
        if resp.status_code != 200:
            try:
                err_data = resp.json()
                detail = err_data.get("detail", resp.text)
            except Exception:
                detail = resp.text
            raise HTTPException(status_code=resp.status_code, detail=detail)
        data = resp.json()
        if caller_role == "PATIENT" and isinstance(data, list):
            data = [
                b for b in data
                if str(b.get("status", "")).upper() not in ("DRAFT", "SUPERSEDED")
            ]
        return data


@router.get("/budgets/{budget_id}")
def get_budget(
    budget_id: str,
    token_payload: dict = Depends(verify_bearer_token),
):
    """Obtener detalle de un presupuesto."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=10.0) as client:
        clinic_id, prof_id, patient_id = _get_caller_clinic_and_patient(token_payload, client, headers)

        resp = client.get(
            f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/budgets/{budget_id}",
            headers=headers,
        )
        if resp.status_code != 200:
            try:
                err_data = resp.json()
                detail = err_data.get("detail", resp.text)
            except Exception:
                detail = resp.text
            raise HTTPException(status_code=resp.status_code, detail=detail)
        bdata = resp.json()
        caller_allowed_ids = {str(patient_id or ""), str(token_payload.get("sub") or "")}
        if patient_id and str(bdata.get("patient_id")) not in caller_allowed_ids:
            raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="No autorizado para ver este presupuesto.")
        return bdata


@router.put("/budgets/{budget_id}")
def update_budget(
    budget_id: str,
    payload: UpdateBudgetRequest,
    token_payload: dict = Depends(verify_bearer_token),
):
    """HU0024 CA2, CA4: Modificar precios o agregar tratamientos y recalcular inmediatamente."""
    # O-082: Bloquear escritura si membresía vencida
    user_id = token_payload.get("sub")
    if (token_payload.get("role") or "").upper() != "PATIENT":
        check_dentist_write_subscription(user_id)
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=10.0) as client:
        clinic_id, _, _ = _get_dentist_clinic_id(token_payload, client, headers)

        resp = client.put(
            f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/budgets/{budget_id}",
            json=payload.dict(exclude_unset=True),
            headers=headers,
        )
        if resp.status_code != 200:
            try:
                err_data = resp.json()
                detail = err_data.get("detail", resp.text)
            except Exception:
                detail = resp.text
            raise HTTPException(status_code=resp.status_code, detail=detail)
        return resp.json()


# ============================================================================
# HU0048: Enviar plan de tratamiento y presupuesto al paciente
# ============================================================================

@router.post("/budgets/{budget_id}/send")
def send_budget(
    budget_id: str,
    token_payload: dict = Depends(verify_bearer_token),
):
    """HU0048 CA1, CA2, CA3, CA4: Enviar presupuesto formal al paciente mediante chat/notificación."""
    user_id = token_payload.get("sub")
    if (token_payload.get("role") or "").upper() != "PATIENT":
        check_dentist_write_subscription(user_id)
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=10.0) as client:
        clinic_id, _, _ = _get_dentist_clinic_id(token_payload, client, headers)

        resp = client.post(
            f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/budgets/{budget_id}/send",
            headers=headers,
        )
        if resp.status_code != 200:
            try:
                err_data = resp.json()
                detail = err_data.get("detail", resp.text)
            except Exception:
                detail = resp.text
            raise HTTPException(status_code=resp.status_code, detail=detail)
        budget_data = resp.json()

        # Despachar notificación push al paciente
        if budget_data.get("patient_id"):
            dispatch_push_notification(
                recipient_user_id=str(budget_data["patient_id"]),
                title="Nuevo Presupuesto Disponible",
                body=f"Su odontólogo ha emitido el presupuesto #{budget_id[:8]} para su revisión.",
                payload_data={
                    "route": "/budgets",
                    "type": "BUDGET_SENT",
                    "budget_id": str(budget_id),
                },
                client=client,
                headers=headers,
            )

        return budget_data


@router.patch("/budgets/{budget_id}/status")
def update_budget_status(
    budget_id: str,
    payload: UpdateBudgetStatusRequest,
    token_payload: dict = Depends(verify_bearer_token),
):
    """Actualizar estado del presupuesto (APPROVED, REJECTED, etc.)."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=10.0) as client:
        clinic_id, prof_id, patient_id = _get_caller_clinic_and_patient(token_payload, client, headers)
        if not patient_id:
            user_id = token_payload.get("sub")
            check_dentist_write_subscription(user_id)

        # Si el llamante es paciente, verificar que el presupuesto le pertenece
        if patient_id:
            check_resp = client.get(
                f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/budgets/{budget_id}",
                headers=headers,
            )
            if check_resp.status_code == 200:
                bdata = check_resp.json()
                caller_allowed_ids = {str(patient_id), str(token_payload.get("sub") or "")}
                if str(bdata.get("patient_id")) not in caller_allowed_ids:
                    raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="No autorizado.")

        resp = client.patch(
            f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/budgets/{budget_id}/status",
            json=payload.dict(),
            headers=headers,
        )
        if resp.status_code != 200:
            try:
                err_data = resp.json()
                detail = err_data.get("detail", resp.text)
            except Exception:
                detail = resp.text
            raise HTTPException(status_code=resp.status_code, detail=detail)
        updated_budget = resp.json()

        # Si el paciente acepta el presupuesto, notificar al odontólogo
        if payload.status == "APPROVED":
            recipient_id = updated_budget.get("dentist_id") or str(token_payload.get("sub"))
            dispatch_push_notification(
                recipient_user_id=str(recipient_id),
                title="Presupuesto Aceptado",
                body=f"El paciente ha aceptado la propuesta de presupuesto #{budget_id[:8]}.",
                payload_data={
                    "route": "/budgets",
                    "type": "BUDGET_APPROVED",
                    "budget_id": str(budget_id),
                },
                client=client,
                headers=headers,
            )

        return updated_budget


@router.get("/budgets/{budget_id}/current-version")
def get_current_budget_version_endpoint(
    budget_id: str,
    token_payload: dict = Depends(verify_bearer_token),
):
    """Obtener la versión actualmente vigente de la serie a la que pertenece este presupuesto."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=10.0) as client:
        clinic_id, _, patient_id = _get_caller_clinic_and_patient(token_payload, client, headers)

        if patient_id:
            check_resp = client.get(
                f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/budgets/{budget_id}",
                headers=headers,
            )
            if check_resp.status_code == 200:
                bdata = check_resp.json()
                caller_allowed_ids = {str(patient_id), str(token_payload.get("sub") or "")}
                if str(bdata.get("patient_id")) not in caller_allowed_ids:
                    raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="No autorizado.")

        resp = client.get(
            f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/budgets/{budget_id}/current-version",
            headers=headers,
        )
        if resp.status_code != 200:
            try:
                err_data = resp.json()
                detail = err_data.get("detail", resp.text)
            except Exception:
                detail = resp.text
            raise HTTPException(status_code=resp.status_code, detail=detail)
        return resp.json()


# ============================================================================
# HU0025: Exportar reporte del análisis y plan de tratamiento en formato formal
# ============================================================================

@router.get("/budgets/{budget_id}/report")
def get_budget_report(
    budget_id: str,
    token_payload: dict = Depends(verify_bearer_token),
):
    """HU0025 CA1, CA2, CA3, CA4: Obtener reporte clínico estructurado con membrete y firma."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=10.0) as client:
        clinic_id, _, prof_data = _get_dentist_clinic_id(token_payload, client, headers)

        resp = client.get(
            f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/budgets/{budget_id}/report",
            headers=headers,
        )
        if resp.status_code != 200:
            try:
                err_data = resp.json()
                detail = err_data.get("detail", resp.text)
            except Exception:
                detail = resp.text
            raise HTTPException(status_code=resp.status_code, detail=detail)
        data = resp.json()

        # Enriquecer datos reales del paciente desde identity_service
        pat_id = data.get("patient_id")
        if pat_id:
            try:
                p_resp = client.get(
                    f"{settings.IDENTITY_SERVICE_URL}/internal/patients/{pat_id}",
                    headers=headers,
                )
                if p_resp.status_code == 200:
                    p_data = p_resp.json()
                    fn = p_data.get("first_name", "")
                    ln = p_data.get("last_name", "")
                    full_n = f"{fn} {ln}".strip()
                    if full_n:
                        data["patient_name"] = full_n
                    if p_data.get("dni"):
                        data["patient_dni"] = p_data.get("dni")
            except Exception:
                pass

        # Enriquecer datos del odontólogo con su COP real
        cop = prof_data.get("cop_number") or "COP 12345"
        first_name = prof_data.get("first_name") or "Especialista"
        last_name = prof_data.get("last_name") or "Odontólogo"
        data["dentist_name"] = f"Dr. {first_name} {last_name}"
        data["dentist_cop"] = f"COP {cop}"
        return data


@router.get("/budgets/{budget_id}/export")
def export_budget_document(
    budget_id: str,
    format: str = "html",
    token_payload: dict = Depends(verify_bearer_token),
):
    """HU0025 CA2: Descargar/Exportar documento formal del plan y presupuesto."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=10.0) as client:
        clinic_id, _, prof_data = _get_dentist_clinic_id(token_payload, client, headers)

        resp = client.get(
            f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/budgets/{budget_id}/report",
            headers=headers,
        )
        if resp.status_code != 200:
            try:
                err_data = resp.json()
                detail = err_data.get("detail", resp.text)
            except Exception:
                detail = resp.text
            raise HTTPException(status_code=resp.status_code, detail=detail)
        report = resp.json()

        # Enriquecer datos reales del paciente desde identity_service
        pat_id = report.get("patient_id")
        if pat_id:
            try:
                p_resp = client.get(
                    f"{settings.IDENTITY_SERVICE_URL}/internal/patients/{pat_id}",
                    headers=headers,
                )
                if p_resp.status_code == 200:
                    p_data = p_resp.json()
                    fn = p_data.get("first_name", "")
                    ln = p_data.get("last_name", "")
                    full_n = f"{fn} {ln}".strip()
                    if full_n:
                        report["patient_name"] = full_n
                    if p_data.get("dni"):
                        report["patient_dni"] = p_data.get("dni")
            except Exception:
                pass

        cop = prof_data.get("cop_number") or "COP 12345"
        dentist_name = f"Dr. {prof_data.get('first_name', '')} {prof_data.get('last_name', '')}".strip() or "Dr. Odontólogo"

        # Construir plantilla HTML formal imprimible / exportable
        items_html = ""
        for item in report.get("findings", []):
            items_html += f"""
            <tr>
                <td style="padding: 8px; border-bottom: 1px solid #e2e8f0;">{item.get('procedure')}</td>
                <td style="padding: 8px; border-bottom: 1px solid #e2e8f0; text-align: center;">{item.get('tooth')}</td>
                <td style="padding: 8px; border-bottom: 1px solid #e2e8f0; text-align: center;">{item.get('surface')}</td>
                <td style="padding: 8px; border-bottom: 1px solid #e2e8f0; text-align: right;">S/. {item.get('price', 0):.2f}</td>
                <td style="padding: 8px; border-bottom: 1px solid #e2e8f0; text-align: center;">{item.get('quantity', 1)}</td>
                <td style="padding: 8px; border-bottom: 1px solid #e2e8f0; text-align: right; font-weight: bold;">S/. {item.get('subtotal', 0):.2f}</td>
            </tr>
            """

        bdata = report.get("budget_data") or {}
        html_content = f"""<!DOCTYPE html>
<html lang="es">
<head>
<meta charset="UTF-8">
<title>Reporte Plan de Tratamiento - {report.get('hash_signature')}</title>
<style>
  body {{ font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif; margin: 40px; color: #1e293b; background: #fff; }}
  .header {{ border-bottom: 2px solid #0284c7; padding-bottom: 16px; margin-bottom: 24px; }}
  .clinic-name {{ font-size: 24px; font-weight: bold; color: #0369a1; }}
  .meta-grid {{ display: grid; grid-template-columns: 1fr 1fr; gap: 16px; margin-bottom: 24px; font-size: 14px; }}
  table {{ width: 100%; border-collapse: collapse; margin-bottom: 24px; font-size: 13px; }}
  th {{ background: #f8fafc; padding: 10px 8px; text-align: left; border-bottom: 2px solid #cbd5e1; color: #475569; }}
  .totals {{ margin-left: auto; width: 300px; font-size: 14px; margin-bottom: 30px; }}
  .totals-row {{ display: flex; justify-content: space-between; padding: 6px 0; border-bottom: 1px solid #f1f5f9; }}
  .totals-row.grand {{ font-size: 16px; font-weight: bold; color: #0284c7; border-top: 2px solid #0284c7; border-bottom: none; }}
  .disclaimer {{ background: #f8fafc; border-left: 4px solid #0284c7; padding: 12px; font-size: 12px; color: #64748b; margin-top: 30px; }}
  .footer {{ margin-top: 40px; text-align: center; font-size: 11px; color: #94a3b8; border-top: 1px solid #e2e8f0; padding-top: 12px; }}
</style>
</head>
<body>
  <div class="header">
    <div class="clinic-name">{report.get('clinic_name')}</div>
    <div style="font-size: 13px; color: #64748b;">{report.get('clinic_address')}</div>
  </div>
  <div class="meta-grid">
    <div>
      <strong>Odontólogo Responsable:</strong> {dentist_name}<br>
      <strong>Colegiatura:</strong> COP {cop}<br>
      <strong>Documento:</strong> {report.get('hash_signature')}
    </div>
    <div>
      <strong>Fecha de Emisión:</strong> {report.get('generated_at', '')[:10]}<br>
      <strong>Versión del Presupuesto:</strong> v{report.get('version', 1)}<br>
      <strong>Estado:</strong> {bdata.get('status', 'DRAFT')}
    </div>
  </div>

  <table>
    <thead>
      <tr>
        <th>Procedimiento</th>
        <th style="text-align: center;">Pieza FDI</th>
        <th style="text-align: center;">Cara</th>
        <th style="text-align: right;">P. Unit</th>
        <th style="text-align: center;">Cant.</th>
        <th style="text-align: right;">Total</th>
      </tr>
    </thead>
    <tbody>
      {items_html}
    </tbody>
  </table>

  <div class="totals">
    <div class="totals-row"><span>Subtotal:</span><span>S/. {bdata.get('subtotal', 0):.2f}</span></div>
    <div class="totals-row"><span>Descuento ({bdata.get('discount_type')}):</span><span>- S/. {bdata.get('discount_amount', 0):.2f}</span></div>
    <div class="totals-row"><span>Impuestos (IGV):</span><span>S/. {bdata.get('tax_amount', 0):.2f}</span></div>
    <div class="totals-row grand"><span>Total Presupuestado:</span><span>S/. {bdata.get('total_amount', 0):.2f} PEN</span></div>
  </div>

  <div class="disclaimer">
    <strong>Aviso Legal & Trazabilidad Institucional:</strong><br>
    {report.get('disclaimer')}
  </div>

  <div class="footer">
    Emitido mediante el sistema DentiScan • Firma Digital Criptográfica: {report.get('hash_signature')}
  </div>
</body>
</html>"""

        return Response(
            content=html_content,
            media_type="text/html",
            headers={"Content-Disposition": f"attachment; filename=plan_presupuesto_{budget_id[:8]}.html"}
        )


# ============================================================================
# HU0047: Descargar reporte del análisis radiográfico validado
# ============================================================================

@router.get("/radiographs/{radiograph_id}/report")
def get_radiograph_report(
    radiograph_id: str,
    token_payload: dict = Depends(verify_bearer_token),
):
    """HU0047 CA1, CA2, CA3, CA4: Reporte formal del análisis radiográfico validado."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=10.0) as client:
        clinic_id, _, prof_data = _get_dentist_clinic_id(token_payload, client, headers)

        resp = client.get(
            f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/radiographs/{radiograph_id}/report",
            headers=headers,
        )
        if resp.status_code != 200:
            try:
                err_data = resp.json()
                detail = err_data.get("detail", resp.text)
            except Exception:
                detail = resp.text
            raise HTTPException(status_code=resp.status_code, detail=detail)
        data = resp.json()

        cop = prof_data.get("cop_number") or "COP 12345"
        data["dentist_name"] = f"Dr. {prof_data.get('first_name', '')} {prof_data.get('last_name', '')}".strip() or "Dr. Odontólogo"
        data["dentist_cop"] = f"COP {cop}"
        return data


@router.get("/radiographs/{radiograph_id}/report/download")
def download_radiograph_report(
    radiograph_id: str,
    token_payload: dict = Depends(verify_bearer_token),
):
    """HU0047 CA3: Descargar informe radiográfico formal en formato documento."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=10.0) as client:
        clinic_id, _, prof_data = _get_dentist_clinic_id(token_payload, client, headers)

        resp = client.get(
            f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/radiographs/{radiograph_id}/report",
            headers=headers,
        )
        if resp.status_code != 200:
            try:
                err_data = resp.json()
                detail = err_data.get("detail", resp.text)
            except Exception:
                detail = resp.text
            raise HTTPException(status_code=resp.status_code, detail=detail)
        report = resp.json()

        rad_data = report.get("radiograph_data") or {}
        cop = prof_data.get("cop_number") or "COP 12345"
        dentist_name = f"Dr. {prof_data.get('first_name', '')} {prof_data.get('last_name', '')}".strip() or "Dr. Odontólogo"

        html_content = f"""<!DOCTYPE html>
<html lang="es">
<head>
<meta charset="UTF-8">
<title>Reporte Radiográfico - {report.get('hash_signature')}</title>
<style>
  body {{ font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif; margin: 40px; color: #1e293b; background: #fff; }}
  .header {{ border-bottom: 2px solid #0284c7; padding-bottom: 16px; margin-bottom: 24px; }}
  .clinic-name {{ font-size: 24px; font-weight: bold; color: #0369a1; }}
  .meta-grid {{ display: grid; grid-template-columns: 1fr 1fr; gap: 16px; margin-bottom: 24px; font-size: 14px; }}
  .card {{ border: 1px solid #cbd5e1; border-radius: 8px; padding: 16px; margin-bottom: 20px; }}
  .badge {{ display: inline-block; background: #e0f2fe; color: #0369a1; padding: 4px 8px; border-radius: 4px; font-size: 12px; font-weight: bold; }}
  .disclaimer {{ background: #fef3c7; border-left: 4px solid #f59e0b; padding: 12px; font-size: 12px; color: #92400e; margin-top: 30px; }}
  .footer {{ margin-top: 40px; text-align: center; font-size: 11px; color: #94a3b8; border-top: 1px solid #e2e8f0; padding-top: 12px; }}
</style>
</head>
<body>
  <div class="header">
    <div class="clinic-name">{report.get('clinic_name')}</div>
    <div style="font-size: 13px; color: #64748b;">{report.get('clinic_address')}</div>
  </div>
  <div class="meta-grid">
    <div>
      <strong>Odontólogo Validador:</strong> {dentist_name}<br>
      <strong>Colegiatura:</strong> COP {cop}<br>
      <strong>Registro Oficial:</strong> {report.get('hash_signature')}
    </div>
    <div>
      <strong>Fecha de Validación:</strong> {report.get('generated_at', '')[:10]}<br>
      <strong>Tipo de Proyección:</strong> {rad_data.get('projection_type', 'PERIAPICAL')}<br>
      <strong>Anonimización:</strong> {'Certificada (Sin metadatos EXIF/DICOM)' if rad_data.get('is_anonymized') else 'No certificada'}
    </div>
  </div>

  <div class="card">
    <div style="margin-bottom: 12px;"><span class="badge">EVALUACIÓN ODONTOLÓGICA DIRECTA</span></div>
    <p><strong>Observaciones y Hallazgos Clínicos:</strong></p>
    <p>{rad_data.get('notes') or 'La pieza analizada ha sido evaluada sin hallazgos radiolúcidos anómalos ni compromiso periapical agudo identificado.'}</p>
    <p><strong>Archivo Anonimizado de Imagen:</strong> <code>{rad_data.get('anonymized_filename')}</code></p>
  </div>

  <div class="disclaimer">
    <strong>Certificación Ética y Normativa de No-IA Simulada:</strong><br>
    {report.get('disclaimer')}
  </div>

  <div class="footer">
    Emitido mediante el sistema DentiScan • Código de Verificación: {report.get('hash_signature')}
  </div>
</body>
</html>"""

        return Response(
            content=html_content,
            media_type="text/html",
            headers={"Content-Disposition": f"attachment; filename=reporte_radiografia_{radiograph_id[:8]}.html"}
        )
