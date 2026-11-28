from typing import Optional, List
import uuid
import os
import httpx
from fastapi import APIRouter, Depends, HTTPException, status
from pydantic import BaseModel, Field
from app.core.config import settings
from app.core.security import verify_bearer_token, check_dentist_write_subscription
from app.services.push_service import dispatch_push_notification

router = APIRouter(prefix="/api/v1", tags=["Patients & Invitations"])


class CreateIndividualInvRequest(BaseModel):
    patient_name: Optional[str] = None


class LinkPatientInvitationRequest(BaseModel):
    code: str = Field(..., min_length=3, max_length=50)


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
    """HU0026 & HU0051: Directorio y búsqueda de pacientes asociados con filtros clínicos, resumen y origen de vinculación."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=5.0) as client:
        clinic_id, _ = _get_dentist_clinic_id(token_payload, client, headers)
        params = {}
        if search:
            params["search"] = search.strip()
        if order_by:
            params["order_by"] = order_by

        pat_resp = client.get(
            f"{settings.IDENTITY_SERVICE_URL}/internal/patients/by-clinic/{clinic_id}",
            headers=headers,
            params=params,
        )
        if pat_resp.status_code != 200:
            raise HTTPException(status_code=pat_resp.status_code, detail="Error al consultar pacientes.")
        patients = pat_resp.json()

        # Query invitations history to discern linking origin from persisted records
        individual_names = set()
        try:
            inv_resp = client.get(
                f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/invitations",
                headers=headers,
            )
            if inv_resp.status_code == 200:
                for inv in inv_resp.json():
                    if inv.get("type") == "INDIVIDUAL" and inv.get("patient_name"):
                        individual_names.add(inv["patient_name"].strip().lower())
        except Exception:
            pass

        # Query clinic patients summary for real clinical and financial intelligence
        clinic_summary_map = {}
        try:
            summary_resp = client.get(
                f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/patients-summary",
                headers=headers,
            )
            if summary_resp.status_code == 200:
                clinic_summary_map = summary_resp.json().get("patients", {})
        except Exception:
            pass

        # Annotate linking origin and clinical summary without destructive DB changes
        enriched_patients = []
        for pat in patients:
            if not pat.get("link_method"):
                notes = (pat.get("notes") or "").strip().upper()
                if "LINK_METHOD:SHARED" in notes or "LINK_METHOD:PERMANENT" in notes:
                    pat["link_method"] = "PERMANENT"
                elif "LINK_METHOD:INDIVIDUAL" in notes:
                    pat["link_method"] = "INDIVIDUAL"
                elif (pat.get("full_name") or "").strip().lower() in individual_names:
                    pat["link_method"] = "INDIVIDUAL"
                else:
                    # Regla PO: El color naranja es exclusivo para código permanente (SHARED / PERMANENT).
                    # Por defecto ante registros históricos o insuficientes, clasificar como INDIVIDUAL (estándar).
                    pat["link_method"] = "INDIVIDUAL"

            pid_str = str(pat.get("id"))
            uid_str = str(pat.get("user_id")) if pat.get("user_id") else None
            p_sum = clinic_summary_map.get(pid_str) or (clinic_summary_map.get(uid_str) if uid_str else None) or {}

            # 1. Última visita verificable (citas atendidas o procedimientos clínicos)
            pat["last_visit"] = p_sum.get("last_visit")
            pat["next_appointment"] = p_sum.get("next_appointment")
            pat["has_radiographs"] = p_sum.get("has_radiographs", False)
            pat["radiographs_count"] = p_sum.get("radiographs_count", 0)

            # 2. Los cuatro indicadores oficiales O-016 calculados en backend
            pat["treatment_status"] = p_sum.get("treatment_status", "INACTIVO")
            pat["treatment_status_label"] = p_sum.get("treatment_status_label", "INACTIVO")

            pat["priority"] = p_sum.get("priority", "SIN_PRIORIDAD")
            pat["priority_label"] = p_sum.get("priority_label", "Sin prioridad")

            pat["severity"] = p_sum.get("severity", "SIN_EVALUACION")
            pat["severity_label"] = p_sum.get("severity_label", "Sin evaluación")
            pat["representative_severity"] = pat["severity"]

            pat["payment_status"] = p_sum.get("payment_status", "SIN_PAGOS")
            pat["payment_status_label"] = p_sum.get("payment_status_label", "SIN PAGOS")
            pat["financial_status"] = pat["payment_status"]
            pat["current_balance"] = p_sum.get("current_balance", 0.0)

            # 4. Filtros dinámicos en Gateway sobre datos enriquecidos
            if priority and priority != "ALL":
                p_filter = priority.upper()
                p_val = (pat.get("priority") or "").upper()
                p_lbl = (pat.get("priority_label") or "").upper()
                if p_val != p_filter and p_lbl != p_filter:
                    continue

            if treatment_status and treatment_status != "ALL":
                t_val = (pat.get("treatment_status") or "").upper()
                req_t = treatment_status.upper()
                if req_t in ("EN_TRATAMIENTO", "EN_CURSO") and t_val not in ("EN_TRATAMIENTO", "EN_CURSO"):
                    continue
                elif req_t in ("REQUIERE_RADIOGRAFIA", "REQUIRES_RADIOGRAFIA", "REQUIRES_RAYOS_X") and t_val not in ("REQUIERE_RADIOGRAFIA", "REQUIRES_RADIOGRAFIA", "REQUIRES_RAYOS_X"):
                    continue
                elif req_t in ("COMPLETADO", "FINALIZADO") and t_val not in ("COMPLETADO", "FINALIZADO"):
                    continue
                elif req_t == "INACTIVO" and t_val != "INACTIVO":
                    continue

            if payment_status and payment_status != "ALL":
                p_val = (pat.get("payment_status") or "").upper()
                req_p = payment_status.upper()
                if req_p == "DEUDA" and p_val not in ("DEUDA", "PENDIENTE", "PENDIENTE_PAGO"):
                    continue
                elif req_p in ("AL_DIA", "AL DÍA") and p_val not in ("AL_DIA", "AL DÍA"):
                    continue
                elif req_p == "PAGADO" and p_val != "PAGADO":
                    continue
                elif req_p in ("SIN_PAGOS", "SIN PAGOS") and p_val not in ("SIN_PAGOS", "SIN PAGOS"):
                    continue

            enriched_patients.append(pat)

        return enriched_patients



@router.get("/clinics/dashboard")
def get_clinic_dashboard(
    search: Optional[str] = None,
    priority: Optional[str] = None,
    treatment_status: Optional[str] = None,
    payment_status: Optional[str] = None,
    order_by: Optional[str] = "priority_desc",
    plan_states: Optional[str] = None,
    time_range: Optional[str] = None,
    token_payload: dict = Depends(verify_bearer_token),
):
    """HU0050 & HU0051 / O-005: Panel Clínico con Casos Entrantes en 7 etapas reales, riesgo clínico y prioridad operativa."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    with httpx.Client(timeout=8.0) as client:
        clinic_id, clinic_name = _get_dentist_clinic_id(token_payload, client, headers)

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
        if plan_states:
            params["plan_states"] = plan_states
        if time_range:
            params["time_range"] = time_range

        cases_resp = client.get(
            f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/incoming-cases",
            headers=headers,
            params=params,
        )
        if cases_resp.status_code == 200:
            dash_data = cases_resp.json()
            if not dash_data.get("clinic_name") or dash_data.get("clinic_name") == "Consultorio Dental":
                dash_data["clinic_name"] = clinic_name

            # Sincronización automática de inferencia IA en segundo plano:
            # Si un caso figura en "ANALYZING_XRAY_AI" pero su archivo de análisis ya fue generado,
            # sincronizar inmediatamente ai_status = 'COMPLETED' en Clinic Service y promover la etapa a 'DIAGNOSIS_CONFIRMATION' (O-006).
            from app.core.storage import get_storage_adapter
            storage = get_storage_adapter()
            cases_list = dash_data.get("cases", [])
            state_healed = False
            for c in cases_list:
                rad_id = c.get("radiograph_id")
                if c.get("clinical_stage") == "ANALYZING_XRAY_AI" and rad_id:
                    if storage.exists("radiographs", f"{rad_id}_analysis.json"):
                        try:
                            client.patch(
                                f"{settings.CLINIC_SERVICE_URL}/internal/radiographs/{rad_id}/status",
                                headers=headers,
                                params={"clinic_id": clinic_id},
                                json={"ai_status": "COMPLETED"}
                            )
                        except Exception:
                            pass
                        c["clinical_stage"] = "DIAGNOSIS_CONFIRMATION"
                        c["clinical_stage_label"] = "Confirmación de Diagnóstico"
                        c["treatment_status_label"] = "Confirmación de Diagnóstico"
                        c["nav_target"] = "o006"
                        c["nav_payload"] = {"radiograph_id": rad_id, "image_url": c.get("image_url")}
                        c["operational_priority"] = "HIGH"
                        c["operational_priority_label"] = "PRIORIDAD ALTA"
                        state_healed = True

            if state_healed and dash_data.get("metrics"):
                dash_data["metrics"]["pending_reviews"] = sum(
                    1 for c in cases_list
                    if c.get("clinical_stage") in ("PRE_EVALUATED_AI", "DIAGNOSIS_CONFIRMATION", "ANALYZING_XRAY_AI")
                )

            return dash_data

        raise HTTPException(
            status_code=cases_resp.status_code,
            detail="Error al consultar casos entrantes del panel clínico."
        )


@router.patch("/patients/{patient_id}/status")
def patch_patient_status(
    patient_id: str,
    payload: UpdatePatientStatusRequest,
    token_payload: dict = Depends(verify_bearer_token),
):
    """Permite al odontólogo actualizar la prioridad manual o el estado de tratamiento de un paciente."""
    user_id = token_payload.get("sub")
    if (token_payload.get("role") or "").upper() != "PATIENT":
        check_dentist_write_subscription(user_id)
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
    """HU0039 Modalidad A: Obtiene o inicializa el código compartido permanente (máx 20 usos en TRIAL, ilimitado en ACTIVE)."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    user_id = token_payload.get("sub")
    with httpx.Client(timeout=5.0) as client:
        clinic_id, _ = _get_dentist_clinic_id(token_payload, client, headers)
        inv_resp = client.get(
            f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{clinic_id}/invitations/shared",
            headers=headers,
        )
        if inv_resp.status_code != 200:
            raise HTTPException(status_code=inv_resp.status_code, detail="Error al obtener invitación compartida.")
        inv_data = inv_resp.json()

        # Check real backend subscription status for this dentist (no local DEMO flag reliance)
        is_paid_active = False
        subscription_verified = False
        is_simulated = False
        if user_id:
            try:
                sub_resp = client.get(
                    f"{settings.SUBSCRIPTION_SERVICE_URL}/internal/subscriptions/by-user/{user_id}",
                    headers=headers,
                )
                if sub_resp.status_code == 200:
                    sub_data = sub_resp.json()
                    subscription_verified = True
                    plan_data = sub_data.get("plan") or {}
                    has_real_payment = sub_data.get("has_real_payment", False)
                    is_simulated = sub_data.get("is_simulated", False)
                    # Regla B8 PO:
                    # 1. Estado ACTIVE y vigente (is_active == True)
                    # 2. No debe ser TRIAL (is_trial == False)
                    # 3. Plan de pago confirmado (price_cents > 0 y plan_code en PRO_MONTHLY o CLINIC_ANNUAL)
                    # 4. Pago real confirmado de pasarela (has_real_payment == True y is_simulated == False)
                    if (
                        sub_data.get("status") == "ACTIVE"
                        and sub_data.get("is_active") is True
                        and not sub_data.get("is_trial")
                        and plan_data.get("price_cents", 0) > 0
                        and plan_data.get("code") in ("PRO_MONTHLY", "CLINIC_ANNUAL")
                        and has_real_payment is True
                        and not is_simulated
                    ):
                        is_paid_active = True
            except Exception:
                # Fail-safe por defecto: en caso de error o timeout, NUNCA conceder ilimitado y reportar no verificado
                subscription_verified = False
                is_paid_active = False

        inv_data["is_unlimited"] = is_paid_active
        inv_data["subscription_verified"] = subscription_verified
        inv_data["is_simulated"] = is_simulated
        if is_paid_active:
            inv_data["max_uses"] = None
        else:
            inv_data["max_uses"] = 20

        return inv_data


@router.post("/clinics/invitations/individual", status_code=status.HTTP_201_CREATED)
def create_individual_invitation(
    payload: CreateIndividualInvRequest,
    token_payload: dict = Depends(verify_bearer_token),
):
    """HU0039 Modalidad B: Genera código o QR individual con vigencia de 48 horas."""
    # O-082: Bloquear escritura si membresía vencida
    user_id = token_payload.get("sub")
    if (token_payload.get("role") or "").upper() != "PATIENT":
        check_dentist_write_subscription(user_id)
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
    """Canje atómico de código de vinculación para pacientes con prevención de duplicados."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    clean_code = payload.code.strip().upper()
    with httpx.Client(timeout=5.0) as client:
        # Prevenir re-vinculación e incremento duplicado si el paciente ya pertenece a la clínica del código
        pat_name = None
        if payload.patient_id:
            try:
                pat_check = client.get(
                    f"{settings.IDENTITY_SERVICE_URL}/internal/patients/{payload.patient_id}",
                    headers=headers,
                )
                if pat_check.status_code == 200:
                    pat_data = pat_check.json()
                    pat_name = pat_data.get("full_name")
                    current_clinic_id = pat_data.get("clinic_id")
                    if current_clinic_id:
                        # Verificar si el código corresponde al código compartido de su clínica actual
                        shared_check = client.get(
                            f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{current_clinic_id}/invitations/shared",
                            headers=headers,
                        )
                        if shared_check.status_code == 200:
                            shared_inv = shared_check.json()
                            if shared_inv.get("code") == clean_code:
                                return {
                                    "status": "already_linked",
                                    "message": "El paciente ya se encuentra vinculado a esta clínica.",
                                    "clinic_id": current_clinic_id,
                                    "clinic_name": pat_data.get("clinic_name", "Clínica"),
                                    "code_type": "SHARED",
                                    "used_count": shared_inv.get("used_count", 0),
                                    "max_uses": shared_inv.get("max_uses", 20),
                                }
            except Exception:
                pass

        redeem_payload = {"code": clean_code, "patient_id": payload.patient_id}
        if pat_name:
            redeem_payload["patient_name"] = pat_name
        redeem_resp = client.post(
            f"{settings.CLINIC_SERVICE_URL}/internal/invitations/redeem",
            headers=headers,
            json=redeem_payload,
        )
        if redeem_resp.status_code != 200:
            detail = redeem_resp.json().get("detail", "Error al canjear invitación.")
            raise HTTPException(status_code=redeem_resp.status_code, detail=detail)
        redeem_data = redeem_resp.json()

        # If patient was already linked to this clinic, return early without re-linking
        if redeem_data.get("status") == "already_linked":
            return redeem_data

        # If patient_id is passed, atomically link in identity_service
        if payload.patient_id:
            code_type = redeem_data.get("code_type", "INDIVIDUAL")
            link_resp = client.post(
                f"{settings.IDENTITY_SERVICE_URL}/internal/patients/{payload.patient_id}/link-clinic",
                headers=headers,
                json={
                    "clinic_id": redeem_data["clinic_id"],
                    "clinic_name": redeem_data["clinic_name"],
                    "notes": f"LINK_METHOD:{code_type}",
                },
            )
            if link_resp.status_code != 200:
                raise HTTPException(status_code=link_resp.status_code, detail="Error al asociar paciente con la clínica.")

        return redeem_data


@router.post("/patients/me/link-invitation")
def link_authenticated_patient(
    payload: LinkPatientInvitationRequest,
    token_payload: dict = Depends(verify_bearer_token),
):
    """HU0039 / O-090: Vinculación atómica de un paciente autenticado mediante código de invitación."""
    role = token_payload.get("role")
    if role != "PATIENT":
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Solo los pacientes autenticados pueden vincularse a una clínica mediante este canal.",
        )

    user_id = token_payload.get("sub")
    if not user_id:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Token no válido: falta identificador de usuario.",
        )

    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    clean_code = payload.code.strip().upper()

    with httpx.Client(timeout=5.0) as client:
        # 1. Obtener perfil del paciente autenticado
        pat_resp = client.get(
            f"{settings.IDENTITY_SERVICE_URL}/internal/patients/by-user/{user_id}",
            headers=headers,
        )
        if pat_resp.status_code != 200:
            pat_resp = client.get(
                f"{settings.IDENTITY_SERVICE_URL}/internal/patients/{user_id}",
                headers=headers,
            )
        if pat_resp.status_code != 200:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail="No se encontró el perfil de paciente asociado a este usuario.",
            )
        patient_data = pat_resp.json()
        patient_id = patient_data["id"]
        current_clinic_id = patient_data.get("clinic_id")
        current_clinic_name = patient_data.get("clinic_name")

        # 2. Validar el código de invitación (estrictamente lectura en clinic_service)
        val_resp = client.get(
            f"{settings.CLINIC_SERVICE_URL}/internal/invitations/validate/{clean_code}",
            headers=headers,
        )
        if val_resp.status_code != 200:
            val_detail = val_resp.json().get("detail", "Error al verificar la invitación.")
            raise HTTPException(status_code=val_resp.status_code, detail=val_detail)

        inv_data = val_resp.json()
        target_clinic_id = str(inv_data["clinic_id"])
        target_clinic_name = inv_data.get("clinic_name", "Clínica Odontológica")
        code_type = inv_data.get("code_type", "INDIVIDUAL")

        # 3. Regla: Idempotencia si ya está vinculado a la misma clínica
        if current_clinic_id and str(current_clinic_id) == target_clinic_id:
            return {
                "status": "already_linked",
                "message": f"Ya te encuentras vinculado a {target_clinic_name}.",
                "clinic_id": target_clinic_id,
                "clinic_name": target_clinic_name,
                "code_type": code_type,
            }

        # 4. Regla: Conflicto si ya pertenece a otra clínica
        if current_clinic_id and str(current_clinic_id) != target_clinic_id:
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail=f"Ya perteneces a la clínica '{current_clinic_name}'. No es posible sustituir silenciosamente tu vinculación a otra clínica.",
            )

        # 5. Generar identificador único de operación para trazabilidad e idempotencia en la compensación
        operation_id = str(uuid.uuid4())

        # Determinar si la clínica destino tiene beneficio ilimitado por suscripción pagada confirmada
        is_clinic_unlimited = False
        if code_type == "SHARED":
            try:
                c_resp = client.get(
                    f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{target_clinic_id}",
                    headers=headers,
                )
                if c_resp.status_code == 200:
                    prof_id = c_resp.json().get("professional_id")
                    if prof_id:
                        p_resp = client.get(
                            f"{settings.IDENTITY_SERVICE_URL}/internal/professionals/{prof_id}",
                            headers=headers,
                        )
                        if p_resp.status_code == 200:
                            p_uid = p_resp.json().get("user_id")
                            if p_uid:
                                s_resp = client.get(
                                    f"{settings.SUBSCRIPTION_SERVICE_URL}/internal/subscriptions/by-user/{p_uid}",
                                    headers=headers,
                                )
                                if s_resp.status_code == 200:
                                    s_data = s_resp.json()
                                    plan_d = s_data.get("plan") or {}
                                    has_real_payment = s_data.get("has_real_payment", False)
                                    is_simulated = s_data.get("is_simulated", False)
                                    if (
                                        s_data.get("status") == "ACTIVE"
                                        and s_data.get("is_active") is True
                                        and not s_data.get("is_trial")
                                        and plan_d.get("price_cents", 0) > 0
                                        and plan_d.get("code") in ("PRO_MONTHLY", "CLINIC_ANNUAL")
                                        and has_real_payment is True
                                        and not is_simulated
                                    ):
                                        is_clinic_unlimited = True
            except Exception:
                is_clinic_unlimited = False

        # 6. Canje atómico e identificable en clinic_service
        redeem_json = {
            "code": clean_code,
            "patient_id": str(patient_id),
            "operation_id": operation_id,
            "is_unlimited": is_clinic_unlimited,
        }
        if patient_data.get("full_name"):
            redeem_json["patient_name"] = patient_data["full_name"].strip()
        redeem_resp = client.post(
            f"{settings.CLINIC_SERVICE_URL}/internal/invitations/redeem",
            headers=headers,
            json=redeem_json,
        )
        if redeem_resp.status_code != 200:
            r_detail = redeem_resp.json().get("detail", "Error al canjear la invitación.")
            raise HTTPException(status_code=redeem_resp.status_code, detail=r_detail)

        # 7. Vinculación en identity_service con detección de errores y timeouts
        link_error = None
        try:
            link_resp = client.post(
                f"{settings.IDENTITY_SERVICE_URL}/internal/patients/{patient_id}/link-clinic",
                headers=headers,
                json={
                    "clinic_id": target_clinic_id,
                    "clinic_name": target_clinic_name,
                    "notes": f"LINK_METHOD:{code_type}",
                },
            )
            if link_resp.status_code != 200:
                link_error = link_resp.json().get("detail", f"HTTP {link_resp.status_code}")
        except Exception as ex:
            link_error = f"Excepción de transporte/red: {str(ex)}"

        if link_error:
            # 8. Reconciliación: Verificar si identity_service persistió la vinculación a pesar del timeout/error
            is_actually_linked = False
            try:
                rec_resp = client.get(
                    f"{settings.IDENTITY_SERVICE_URL}/internal/patients/{patient_id}",
                    headers=headers,
                )
                if rec_resp.status_code == 200:
                    rec_data = rec_resp.json()
                    if str(rec_data.get("clinic_id")) == target_clinic_id:
                        is_actually_linked = True
            except Exception:
                pass

            if is_actually_linked:
                # Si el paciente realmente quedó vinculado, NO se ejecuta rollback para evitar ghost rollback
                return {
                    "status": "success",
                    "message": f"¡Te has vinculado exitosamente con {target_clinic_name}! (Reconciliado tras timeout)",
                    "clinic_id": target_clinic_id,
                    "clinic_name": target_clinic_name,
                    "code_type": code_type,
                }

            # 9. Ejecución de compensación segura ligada a operation_id y patient_id
            rollback_resp = client.post(
                f"{settings.CLINIC_SERVICE_URL}/internal/invitations/rollback-redeem",
                headers=headers,
                json={
                    "code": clean_code,
                    "operation_id": operation_id,
                    "patient_id": str(patient_id),
                    "clinic_id": target_clinic_id,
                },
            )
            if rollback_resp.status_code != 200:
                rb_detail = rollback_resp.json().get("detail", f"HTTP {rollback_resp.status_code}")
                raise HTTPException(
                    status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
                    detail=f"Fallo en la vinculación ({link_error}) y la compensación automática reportó error: {rb_detail}. Se requiere intervención técnica inmediata.",
                )

            raise HTTPException(
                status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
                detail=f"Fallo al asociar el paciente a la clínica ({link_error}). La invitación fue revertida de forma segura sin consumir su uso.",
            )

        # Despacho de Notificación Push para el Odontólogo
        try:
            c_resp = client.get(
                f"{settings.CLINIC_SERVICE_URL}/internal/clinics/{target_clinic_id}",
                headers=headers,
            )
            if c_resp.status_code == 200:
                prof_id = c_resp.json().get("professional_id")
                if prof_id:
                    p_resp = client.get(
                        f"{settings.IDENTITY_SERVICE_URL}/internal/professionals/{prof_id}",
                        headers=headers,
                    )
                    if p_resp.status_code == 200:
                        dentist_uid = p_resp.json().get("user_id")
                        if dentist_uid:
                            dispatch_push_notification(
                                recipient_user_id=str(dentist_uid),
                                event_type="PATIENT_LINKED",
                                title="DentiScan Pacientes",
                                body="Tienes un nuevo paciente vinculado.",
                                payload_data={
                                    "route": "/patients",
                                    "type": "PATIENT_LINKED",
                                    "patient_id": str(patient_id),
                                },
                                client=client,
                                headers=headers,
                            )
        except Exception:
            pass

        return {
            "status": "success",
            "message": f"¡Te has vinculado exitosamente con {target_clinic_name}!",
            "clinic_id": target_clinic_id,
            "clinic_name": target_clinic_name,
            "code_type": code_type,
        }


@router.get("/invitations/validate/{code}")
def validate_invitation(code: str):
    """Inspecciona y valida un código de invitación o QR sin consumirlo ni incrementar contadores."""
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    clean_code = code.strip().upper()
    with httpx.Client(timeout=5.0) as client:
        val_resp = client.get(
            f"{settings.CLINIC_SERVICE_URL}/internal/invitations/validate/{clean_code}",
            headers=headers,
        )
        if val_resp.status_code != 200:
            detail = val_resp.json().get("detail", "Error al validar la invitación.")
            raise HTTPException(status_code=val_resp.status_code, detail=detail)
        return val_resp.json()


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
            "profile_photo_url": patient.get("profile_photo_url"),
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
    # O-082: Bloquear escritura si membresía vencida
    user_id = token_payload.get("sub")
    if (token_payload.get("role") or "").upper() != "PATIENT":
        check_dentist_write_subscription(user_id)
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
    # O-082: Bloquear escritura si membresía vencida
    user_id = token_payload.get("sub")
    if (token_payload.get("role") or "").upper() != "PATIENT":
        check_dentist_write_subscription(user_id)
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
    # O-082: Bloquear escritura si membresía vencida
    user_id = token_payload.get("sub")
    if (token_payload.get("role") or "").upper() != "PATIENT":
        check_dentist_write_subscription(user_id)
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

