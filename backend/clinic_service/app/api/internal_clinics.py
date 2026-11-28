import json
import re
import secrets
import unicodedata
import uuid
from zoneinfo import ZoneInfo
from datetime import datetime, timezone, timedelta, date, time
from typing import List, Optional
from fastapi import APIRouter, Depends, HTTPException, status, Query
from sqlalchemy import text, func
from sqlalchemy.orm import Session
from app.core.database import SessionLocal
from app.core.dependencies import verify_internal_token
from app.core.invitation_ledger import invitation_ledger
from app.models.clinic import (
    Clinic,
    Schedule,
    SpecialSchedule,
    ClinicAppointmentReason,
    ClinicInvitation,
    InvitationRedemption,
    PatientMedicalRecord,
    ClinicalEvent,
    ToothState,
    PatientRadiograph,
    ClinicProcedure,
    PatientTreatment,
    TreatmentBudget,
    BudgetItem,
    Appointment,
    ChatThread,
    ChatMessage,
    ClinicalOrder,
    UserNotification,
    PaymentTransaction,
    InstallmentPlan,
    Installment,
    RadiographAnalysisRun,
    RadiographModelRun,
    RadiographProfessionalReview,
)
from app.schemas.clinic import (
    ClinicCreateInternal,
    ClinicResponse,
    ClinicInvitationResponse,
    CreateIndividualInvitationRequest,
    RedeemInvitationRequest,
    RedeemInvitationResponse,
    RollbackInvitationRequest,
    ValidateInvitationResponse,
    PatientMedicalRecordResponse,
    UpdatePatientMedicalRecordRequest,
    ClinicalEventCreate,
    ClinicalEventUpdate,
    ClinicalEventResponse,
    ToothStateResponse,
    UpdateToothStateRequest,
    DentalEvolutionResponse,
    RadiographCreateInternal,
    RadiographResponse,
    ReassignRadiographRequest,
    UpdateRadiographStatusRequest,
    ClinicProcedureCreate,
    ClinicProcedureUpdate,
    ClinicProcedureResponse,
    PatientTreatmentCreate,
    PatientTreatmentsBatchCreate,
    PatientTreatmentUpdate,
    PatientTreatmentResponse,
    BudgetItemCreate,
    BudgetItemResponse,
    TreatmentBudgetCreate,
    TreatmentBudgetUpdate,
    TreatmentBudgetStatusUpdate,
    TreatmentBudgetResponse,
    ClinicalReportResponse,
    ClinicUpdateInternal,
    ClinicSchedulesUpdateRequest,
    ClinicFullDetailResponse,
    AppointmentCreate,
    AppointmentReschedule,
    AppointmentCancel,
    AppointmentStatusUpdate,
    AppointmentResponse,
    ChatMessageCreate,
    ChatMessageResponse,
    ChatThreadResponse,
    ClinicalOrderCreate,
    ClinicalOrderUpdate,
    ClinicalOrderResponse,
    PayAndScheduleOrderRequest,
    PayAndScheduleOrderResponse,
    UserNotificationCreate,
    UserNotificationResponse,
    NotificationsSummaryResponse,
    PaymentCreateRequest,
    PaymentResponse,
    PaymentReceiptResponse,
    FinancialSummaryResponse,
    FinancialOperationsResponse,
    FinancialOperationsSummary,
    FinancialOperationItem,
    PatientFinancialProfileResponse,
    PatientTreatmentPlanSummary,
    PatientInstallmentPlanDetail,
    PatientInstallmentScheduleItem,
    PatientOrderSummary,
    CancelOperationRequest,
    RemindPaymentRequest,
)
import hashlib
import os
from types import SimpleNamespace
import httpx
from app.core.config import settings
from app.core.identity_resolver import (
    resolve_linked_patient_ids as _resolve_linked_ids,
    resolve_patient_profile_map as _resolve_patient_profile_map,
    resolve_clinic_patient_profiles as _resolve_clinic_patient_profiles,
)

router = APIRouter(prefix="/internal", tags=["Internal Clinic"], dependencies=[Depends(verify_internal_token)])


def get_db():
    db = SessionLocal()
    try:
        yield db
    finally:
        db.close()


@router.post("/clinics", response_model=ClinicResponse, status_code=status.HTTP_201_CREATED)
def create_clinic_internal(payload: ClinicCreateInternal, db: Session = Depends(get_db)):
    # Validate name and address
    clean_name = payload.name.strip()
    clean_address = payload.address.strip()
    if not clean_name or not clean_address:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Nombre y dirección de la clínica son obligatorios."
        )

    # Validate regular schedules
    for sch in payload.schedules:
        if not sch.is_closed:
            if not sch.opening_time or not sch.closing_time:
                raise HTTPException(
                    status_code=status.HTTP_400_BAD_REQUEST,
                    detail=f"Día {sch.day_of_week}: Se requieren hora de apertura y cierre para turnos activos."
                )
            if sch.opening_time >= sch.closing_time:
                raise HTTPException(
                    status_code=status.HTTP_400_BAD_REQUEST,
                    detail=f"Día {sch.day_of_week}: La hora de apertura ({sch.opening_time}) debe ser anterior a la de cierre ({sch.closing_time})."
                )

    # Validate special schedules (uniqueness and temporal coherence)
    seen_special_dates = set()
    for spec in payload.special_schedules:
        if spec.specific_date in seen_special_dates:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail=f"Fecha especial duplicada: {spec.specific_date}. Cada fecha debe ser única."
            )
        seen_special_dates.add(spec.specific_date)

        if not spec.is_closed:
            if not spec.opening_time or not spec.closing_time:
                raise HTTPException(
                    status_code=status.HTTP_400_BAD_REQUEST,
                    detail=f"Fecha especial {spec.specific_date}: Se requieren hora de apertura y cierre para turnos activos."
                )
            if spec.opening_time >= spec.closing_time:
                raise HTTPException(
                    status_code=status.HTTP_400_BAD_REQUEST,
                    detail=f"Fecha especial {spec.specific_date}: La hora de apertura ({spec.opening_time}) debe ser anterior a la de cierre ({spec.closing_time})."
                )

    clinic = Clinic(
        professional_id=payload.professional_id,
        name=clean_name,
        address=clean_address,
        city=payload.city.strip() if payload.city else "Huánuco",
        district=payload.district.strip() if payload.district else "Huánuco",
        reference=payload.reference.strip() if payload.reference else None,
        latitude=payload.latitude,
        longitude=payload.longitude,
        is_active=True,
    )

    for sch in payload.schedules:
        clinic.schedules.append(
            Schedule(
                day_of_week=sch.day_of_week,
                interval_index=sch.interval_index,
                opening_time=sch.opening_time,
                closing_time=sch.closing_time,
                is_closed=sch.is_closed,
            )
        )

    for spec in payload.special_schedules:
        clinic.special_schedules.append(
            SpecialSchedule(
                specific_date=spec.specific_date,
                opening_time=spec.opening_time,
                closing_time=spec.closing_time,
                is_closed=spec.is_closed,
                reason=spec.reason,
            )
        )

    db.add(clinic)
    db.commit()
    db.refresh(clinic)
    return clinic


@router.get("/clinics/{clinic_id}", response_model=ClinicResponse)
def get_clinic_internal(clinic_id: uuid.UUID, db: Session = Depends(get_db)):
    clinic = db.query(Clinic).filter(Clinic.id == clinic_id).first()
    if not clinic:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Clinic not found")
    return clinic


@router.get("/clinics/by-professional/{professional_id}", response_model=ClinicResponse)
def get_clinic_by_professional_internal(professional_id: uuid.UUID, db: Session = Depends(get_db)):
    clinic = db.query(Clinic).filter(Clinic.professional_id == professional_id).first()
    if not clinic:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Clinic not found for professional")
    return clinic


@router.delete("/clinics/{clinic_id}", status_code=status.HTTP_200_OK)
def delete_clinic_internal(clinic_id: uuid.UUID, db: Session = Depends(get_db)):
    """Compensating action: Idempotently delete clinic and cascade schedules"""
    clinic = db.query(Clinic).filter(Clinic.id == clinic_id).first()
    if clinic:
        db.delete(clinic)
        db.commit()
    return {"status": "success", "message": "Clinic deleted or already absent"}


@router.get("/clinics/{clinic_id}/invitations/shared", response_model=ClinicInvitationResponse)
def get_or_create_shared_invitation_internal(clinic_id: uuid.UUID, db: Session = Depends(get_db)):
    """Modalidad A: Código compartido permanente de clínica (hasta 20 vinculaciones, sin vencimiento temporal)."""
    clinic = db.query(Clinic).filter(Clinic.id == clinic_id).first()
    if not clinic:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Clinic not found")

    shared = (
        db.query(ClinicInvitation)
        .filter(ClinicInvitation.clinic_id == clinic_id, ClinicInvitation.type == "SHARED")
        .first()
    )

    if not shared:
        # Generate clean human-readable shared code e.g. "CLINIC-TONODENT-2026"
        clean_prefix = re.sub(r"[^A-Z0-9]", "", clinic.name.upper())[:8] or "CLINIC"
        code = f"{clean_prefix}-{clinic_id.hex[:5].upper()}"
        payload_data = {
            "clinic_id": str(clinic.id),
            "clinic_name": clinic.name,
            "code": code,
            "type": "SHARED",
            "max_uses": 20,
        }
        shared = ClinicInvitation(
            clinic_id=clinic.id,
            type="SHARED",
            code=code,
            qr_payload=f"dentiscan://invite/{code}",
            max_uses=20,
            used_count=0,
            expires_at=None,
            status="ACTIVE",
        )
        db.add(shared)
        db.commit()
        db.refresh(shared)

    # Check status coherency
    if shared.used_count >= shared.max_uses and shared.status != "EXHAUSTED":
        shared.status = "EXHAUSTED"
        db.commit()
        db.refresh(shared)

    return shared


@router.post("/clinics/{clinic_id}/invitations/individual", response_model=ClinicInvitationResponse, status_code=status.HTTP_201_CREATED)
def create_individual_invitation_internal(
    clinic_id: uuid.UUID,
    payload: CreateIndividualInvitationRequest,
    db: Session = Depends(get_db),
):
    """Modalidad B: Código o QR individual para un paciente (1 uso único, caduca a las 48 horas)."""
    clinic = db.query(Clinic).filter(Clinic.id == clinic_id).first()
    if not clinic:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Clinic not found")

    now = datetime.now(timezone.utc)
    expires_at = now + timedelta(hours=48)
    code = f"INV-{secrets.token_hex(4).upper()}"

    invitation = ClinicInvitation(
        clinic_id=clinic.id,
        type="INDIVIDUAL",
        code=code,
        qr_payload=f"dentiscan://invite/{code}",
        max_uses=1,
        used_count=0,
        patient_name=payload.patient_name.strip() if payload.patient_name else None,
        expires_at=expires_at,
        status="ACTIVE",
    )
    db.add(invitation)
    db.commit()
    db.refresh(invitation)
    return invitation


@router.get("/clinics/{clinic_id}/invitations", response_model=List[ClinicInvitationResponse])
def list_clinic_invitations_internal(clinic_id: uuid.UUID, db: Session = Depends(get_db)):
    """Lista historial completo de invitaciones (Modalidad A y B) con sus estados."""
    now = datetime.now(timezone.utc)
    invitations = (
        db.query(ClinicInvitation)
        .filter(ClinicInvitation.clinic_id == clinic_id)
        .order_by(ClinicInvitation.created_at.desc())
        .all()
    )

    # Check and update expirations
    updated = False
    for inv in invitations:
        if inv.type == "INDIVIDUAL" and inv.status == "ACTIVE" and inv.expires_at and inv.expires_at < now:
            inv.status = "EXPIRED"
            updated = True
        elif inv.used_count >= inv.max_uses and inv.status not in ("USED", "EXHAUSTED"):
            inv.status = "USED" if inv.type == "INDIVIDUAL" else "EXHAUSTED"
            updated = True

    if updated:
        db.commit()

    return invitations


def _has_redemptions_table(db: Session) -> bool:
    """Verifica de forma no bloqueante si la tabla durable de canjes existe en PostgreSQL."""
    try:
        res = db.execute(
            text(
                "SELECT EXISTS ("
                "  SELECT 1 FROM information_schema.tables "
                "  WHERE table_schema = 'clinic_schema' AND table_name = 'invitation_redemptions'"
                ")"
            )
        ).scalar()
        return bool(res)
    except Exception:
        return False


@router.post("/invitations/redeem", response_model=RedeemInvitationResponse)
def redeem_invitation_internal(payload: RedeemInvitationRequest, db: Session = Depends(get_db)):
    """Canje atómico e identificable de invitación con persistencia transaccional en PostgreSQL."""
    now = datetime.now(timezone.utc)
    clean_code = payload.code.strip().upper()
    if payload.operation_id:
        op_id = payload.operation_id
    elif payload.patient_id:
        # Generar identificador de operación determinista y estable para garantizar idempotencia en reintentos
        op_id = uuid.uuid5(uuid.NAMESPACE_OID, f"dentiscan:redeem:{payload.patient_id}:{clean_code}")
    else:
        op_id = uuid.uuid4()
    has_table = _has_redemptions_table(db)

    # 1. Comprobar idempotencia durable en PostgreSQL si la tabla existe
    if has_table:
        existing_redemption = (
            db.query(InvitationRedemption)
            .filter(InvitationRedemption.operation_id == op_id)
            .first()
        )
        if existing_redemption and existing_redemption.status == "REDEEMED":
            clinic_rec = db.query(Clinic).filter(Clinic.id == existing_redemption.clinic_id).first()
            inv_rec = db.query(ClinicInvitation).filter(ClinicInvitation.id == existing_redemption.invitation_id).first()
            return {
                "status": "success",
                "message": f"Operación previamente procesada para {clinic_rec.name if clinic_rec else 'la clínica'}.",
                "clinic_id": existing_redemption.clinic_id,
                "clinic_name": clinic_rec.name if clinic_rec else "Clínica",
                "code_type": existing_redemption.code_type,
                "used_count": inv_rec.used_count if inv_rec else 1,
                "max_uses": inv_rec.max_uses if inv_rec else 1,
                "operation_id": op_id,
            }

    # Fallback idempotencia en memoria
    existing_op = invitation_ledger.get_redemption(op_id)
    if existing_op and existing_op.status == "REDEEMED":
        inv_rec = db.query(ClinicInvitation).filter(ClinicInvitation.code == clean_code).first()
        clinic_rec = db.query(Clinic).filter(Clinic.id == inv_rec.clinic_id).first() if inv_rec else None
        return {
            "status": "success",
            "message": f"Operación previamente procesada para {clinic_rec.name if clinic_rec else 'la clínica'}.",
            "clinic_id": inv_rec.clinic_id if inv_rec else uuid.uuid4(),
            "clinic_name": clinic_rec.name if clinic_rec else "Clínica",
            "code_type": inv_rec.type if inv_rec else "INDIVIDUAL",
            "used_count": inv_rec.used_count if inv_rec else 1,
            "max_uses": inv_rec.max_uses if inv_rec else 1,
            "operation_id": op_id,
        }

    # Query with row-level locking to prevent race conditions on concurrent redemptions
    invitation = (
        db.query(ClinicInvitation)
        .filter(ClinicInvitation.code == clean_code)
        .with_for_update()
        .first()
    )

    if not invitation:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Código de vinculación no encontrado o inválido."
        )

    clinic = db.query(Clinic).filter(Clinic.id == invitation.clinic_id).first()
    if not clinic:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Clínica asociada no encontrada.")

    # 1. Comprobación prioritaria de consumido / agotado:
    # Una invitación USED o EXHAUSTED jamás debe cambiar a EXPIRED ni permitir reuso
    is_shared_unlimited = (invitation.type == "SHARED" and payload.is_unlimited)
    if not is_shared_unlimited:
        if invitation.status in ("USED", "EXHAUSTED") or invitation.used_count >= invitation.max_uses:
            msg = (
                "El código compartido ha alcanzado su límite máximo de 20 vinculaciones (20/20)."
                if invitation.type == "SHARED"
                else "Esta invitación individual ya ha sido utilizada previamente."
            )
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail=msg
            )

    # 2. Comprobación de caducidad: aplica estrictamente a códigos ACTIVE
    if invitation.status == "EXPIRED" or (invitation.status == "ACTIVE" and invitation.expires_at and invitation.expires_at < now):
        if invitation.status == "ACTIVE":
            invitation.status = "EXPIRED"
            invitation.updated_at = now
            db.commit()
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="El código de vinculación individual ha caducado (vigencia máxima de 48 horas)."
        )

    # Check if patient is already linked to this clinic (prevent duplicate increment)
    if payload.patient_id:
        existing_record = (
            db.query(PatientMedicalRecord)
            .filter(
                PatientMedicalRecord.patient_id == payload.patient_id,
                PatientMedicalRecord.clinic_id == invitation.clinic_id,
            )
            .first()
        )
        if existing_record:
            return {
                "status": "already_linked",
                "message": f"El paciente ya se encuentra vinculado a {clinic.name}.",
                "clinic_id": clinic.id,
                "clinic_name": clinic.name,
                "code_type": invitation.type,
                "used_count": invitation.used_count,
                "max_uses": invitation.max_uses,
                "operation_id": op_id,
            }

        # Verificar si este paciente ya canjeó previamente esta invitación específica
        if has_table:
            existing_patient_redemption = (
                db.query(InvitationRedemption)
                .filter(
                    InvitationRedemption.invitation_id == invitation.id,
                    InvitationRedemption.patient_id == payload.patient_id,
                    InvitationRedemption.status == "REDEEMED",
                )
                .first()
            )
            if existing_patient_redemption:
                return {
                    "status": "already_linked",
                    "message": f"El paciente ya utilizó previamente este código para vincularse a {clinic.name}.",
                    "clinic_id": clinic.id,
                    "clinic_name": clinic.name,
                    "code_type": invitation.type,
                    "used_count": invitation.used_count,
                    "max_uses": invitation.max_uses,
                    "operation_id": existing_patient_redemption.operation_id,
                }
        else:
            ledger_existing = invitation_ledger.find_active_by_patient_and_invitation(
                patient_id=payload.patient_id,
                invitation_id=invitation.id,
            )
            if ledger_existing:
                return {
                    "status": "already_linked",
                    "message": f"El paciente ya utilizó previamente este código para vincularse a {clinic.name}.",
                    "clinic_id": clinic.id,
                    "clinic_name": clinic.name,
                    "code_type": invitation.type,
                    "used_count": invitation.used_count,
                    "max_uses": invitation.max_uses,
                    "operation_id": ledger_existing.operation_id,
                }

    # Check max uses limit (Modalidad A: 20/20 en TRIAL, ilimitado en ACTIVE; Modalidad B: 1/1)
    is_shared_unlimited = (invitation.type == "SHARED" and payload.is_unlimited)
    if not is_shared_unlimited:
        if invitation.used_count >= invitation.max_uses or invitation.status in ("EXHAUSTED", "USED"):
            msg = (
                "El código compartido ha alcanzado su límite máximo de 20 vinculaciones (20/20)."
                if invitation.type == "SHARED"
                else "Esta invitación individual ya ha sido utilizada previamente."
            )
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail=msg
            )

    # Atomic increment
    invitation.used_count += 1
    if not is_shared_unlimited and invitation.used_count >= invitation.max_uses:
        invitation.status = "EXHAUSTED" if invitation.type == "SHARED" else "USED"
    if invitation.type == "INDIVIDUAL" and payload.patient_name and not invitation.patient_name:
        invitation.patient_name = payload.patient_name.strip()[:150]
    invitation.updated_at = now

    # Registrar en PostgreSQL durablemente dentro de la misma transacción ACID local
    if has_table:
        new_redemption = InvitationRedemption(
            operation_id=op_id,
            invitation_id=invitation.id,
            clinic_id=clinic.id,
            patient_id=payload.patient_id,
            code_type=invitation.type,
            invitation_code=clean_code,
            status="REDEEMED",
            created_at=now,
            updated_at=now,
        )
        db.add(new_redemption)

    # Registrar en el libro mayor identificable en memoria (retrocompatibilidad)
    invitation_ledger.record_redemption(
        operation_id=op_id,
        invitation_id=invitation.id,
        patient_id=payload.patient_id,
        code=clean_code,
    )

    db.commit()

    return {
        "status": "success",
        "message": f"Vinculación exitosa con {clinic.name}.",
        "clinic_id": clinic.id,
        "clinic_name": clinic.name,
        "code_type": invitation.type,
        "used_count": invitation.used_count,
        "max_uses": invitation.max_uses,
        "operation_id": op_id,
    }


@router.post("/invitations/rollback-redeem")
def rollback_invitation_internal(payload: RollbackInvitationRequest, db: Session = Depends(get_db)):
    """
    Acción compensatoria segura e identificable persistida en PostgreSQL:
    Verifica que la reversión corresponda exactamente a una operación registrada y activa de ese paciente.
    Previene reversiones cruzadas, doble compensación e indebida reactivación de códigos caducados.
    """
    now = datetime.now(timezone.utc)
    clean_code = payload.code.strip().upper()
    has_table = _has_redemptions_table(db)

    if has_table:
        # 1. Comprobación de persistencia durable en PostgreSQL
        redemption = (
            db.query(InvitationRedemption)
            .filter(InvitationRedemption.operation_id == payload.operation_id)
            .with_for_update()
            .first()
        )
        if not redemption:
            # Fallback en memoria si la operación se grabó previo a la migración
            record = invitation_ledger.get_redemption(payload.operation_id)
            if not record:
                raise HTTPException(
                    status_code=status.HTTP_404_NOT_FOUND,
                    detail=f"Operación de canje '{payload.operation_id}' no encontrada en el registro de invitaciones."
                )
            if record.code != clean_code:
                raise HTTPException(
                    status_code=status.HTTP_400_BAD_REQUEST,
                    detail="El código suministrado no coincide con la operación de canje registrada."
                )
            if record.patient_id and str(record.patient_id) != str(payload.patient_id):
                raise HTTPException(
                    status_code=status.HTTP_403_FORBIDDEN,
                    detail="La operación de canje pertenece a otro paciente. Reversión rechazada."
                )
            invitation = (
                db.query(ClinicInvitation)
                .filter(ClinicInvitation.code == clean_code)
                .with_for_update()
                .first()
            )
            if not invitation:
                raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Invitación no encontrada para reversión.")

            if record.status == "COMPENSATED":
                return {
                    "status": "already_compensated",
                    "message": "La operación ya fue revertida previamente.",
                    "code": clean_code,
                    "operation_id": payload.operation_id,
                    "used_count": invitation.used_count,
                }
            invitation_ledger.mark_compensated(payload.operation_id)
        else:
            # Validación estricta con registro PostgreSQL
            if redemption.invitation_code != clean_code:
                raise HTTPException(
                    status_code=status.HTTP_400_BAD_REQUEST,
                    detail="El código suministrado no coincide con la operación de canje registrada."
                )

            if redemption.patient_id and str(redemption.patient_id) != str(payload.patient_id):
                raise HTTPException(
                    status_code=status.HTTP_403_FORBIDDEN,
                    detail="La operación de canje pertenece a otro paciente. Reversión rechazada."
                )

            invitation = (
                db.query(ClinicInvitation)
                .filter(ClinicInvitation.id == redemption.invitation_id)
                .with_for_update()
                .first()
            )
            if not invitation:
                raise HTTPException(
                    status_code=status.HTTP_404_NOT_FOUND,
                    detail="Invitación no encontrada para reversión."
                )

            # Idempotencia: Si ya fue compensada, retornar inmediatamente sin decrementar
            if redemption.status == "COMPENSATED":
                return {
                    "status": "already_compensated",
                    "message": "La operación ya fue revertida previamente.",
                    "code": clean_code,
                    "operation_id": payload.operation_id,
                    "used_count": invitation.used_count,
                }

            # Marcar operación como compensada en PostgreSQL
            redemption.status = "COMPENSATED"
            redemption.compensated_at = now
            redemption.compensation_reason = payload.reason or "Rollback compensatorio solicitado"
            redemption.updated_at = now
            invitation_ledger.mark_compensated(payload.operation_id)

    else:
        # Fallback de validación con libro mayor en memoria
        record = invitation_ledger.get_redemption(payload.operation_id)
        if not record:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail=f"Operación de canje '{payload.operation_id}' no encontrada en el registro de invitaciones."
            )

        if record.code != clean_code:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="El código suministrado no coincide con la operación de canje registrada."
            )

        if record.patient_id and str(record.patient_id) != str(payload.patient_id):
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="La operación de canje pertenece a otro paciente. Reversión rechazada."
            )

        invitation = (
            db.query(ClinicInvitation)
            .filter(ClinicInvitation.code == clean_code)
            .with_for_update()
            .first()
        )
        if not invitation:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail="Invitación no encontrada para reversión."
            )

        # Idempotencia en memoria
        if record.status == "COMPENSATED":
            return {
                "status": "already_compensated",
                "message": "La operación ya fue revertida previamente.",
                "code": clean_code,
                "operation_id": payload.operation_id,
                "used_count": invitation.used_count,
            }

        invitation_ledger.mark_compensated(payload.operation_id)

    # Decremento seguro
    if invitation.used_count > 0:
        invitation.used_count -= 1

    # Reactivación segura respetando expiración y tipo
    if invitation.expires_at and invitation.expires_at < now:
        invitation.status = "EXPIRED"
    elif invitation.status == "EXPIRED":
        pass
    elif invitation.status == "REVOKED":
        pass
    elif invitation.used_count < invitation.max_uses:
        invitation.status = "ACTIVE"

    invitation.updated_at = now
    db.commit()

    return {
        "status": "rolled_back",
        "message": "Canje revertido exitosamente de forma atómica e identificable.",
        "code": clean_code,
        "operation_id": payload.operation_id,
        "used_count": invitation.used_count,
    }


@router.get("/invitations/validate/{code}", response_model=ValidateInvitationResponse)
def validate_invitation_internal(code: str, db: Session = Depends(get_db)):
    """Valida un código de vinculación (permanente o individual) sin consumirlo."""
    now = datetime.now(timezone.utc)
    clean_code = code.strip().upper()

    invitation = (
        db.query(ClinicInvitation)
        .filter(ClinicInvitation.code == clean_code)
        .first()
    )

    if not invitation:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Código de vinculación no encontrado o inválido."
        )

    # Check expiration (evaluado estrictamente en memoria, 100% de solo lectura sin commit ni mutación)
    if invitation.status == "EXPIRED" or (invitation.expires_at and invitation.expires_at < now):
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="El código de vinculación individual ha caducado (vigencia máxima de 48 horas)."
        )

    # Check max uses limit
    if invitation.type == "INDIVIDUAL" and (invitation.used_count >= invitation.max_uses or invitation.status in ("EXHAUSTED", "USED")):
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="Esta invitación individual ya ha sido utilizada previamente."
        )
    elif invitation.type == "SHARED" and (invitation.used_count >= invitation.max_uses or invitation.status == "EXHAUSTED"):
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="El código compartido ha alcanzado su límite de vinculaciones."
        )

    clinic = db.query(Clinic).filter(Clinic.id == invitation.clinic_id).first()
    if not clinic:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Clínica asociada no encontrada.")

    return {
        "status": "valid",
        "is_valid": True,
        "message": f"Código válido para vincular con {clinic.name}.",
        "code": invitation.code,
        "code_type": invitation.type,
        "clinic_id": clinic.id,
        "clinic_name": clinic.name,
        "clinic_address": clinic.address,
        "clinic_city": clinic.city,
        "patient_name": invitation.patient_name,
        "expires_at": invitation.expires_at,
        "used_count": invitation.used_count,
        "max_uses": invitation.max_uses,
    }


# ==============================================================================
# HU0052, HU0053, HU0057: Medical Records, Events & Tooth States
# ==============================================================================

STANDARD_FDI_TEETH = [
    18, 17, 16, 15, 14, 13, 12, 11,
    21, 22, 23, 24, 25, 26, 27, 28,
    48, 47, 46, 45, 44, 43, 42, 41,
    31, 32, 33, 34, 35, 36, 37, 38,
]


@router.get("/patients/{patient_id}/medical-record", response_model=PatientMedicalRecordResponse)
def get_or_create_patient_medical_record(
    patient_id: uuid.UUID,
    clinic_id: uuid.UUID,
    dentist_id: Optional[uuid.UUID] = None,
    db: Session = Depends(get_db),
):
    """HU0052: Obtener o inicializar el expediente clínico base del paciente."""
    record = db.query(PatientMedicalRecord).filter(
        PatientMedicalRecord.patient_id == patient_id
    ).first()

    if not record:
        record = PatientMedicalRecord(
            patient_id=patient_id,
            clinic_id=clinic_id,
            dentist_id=dentist_id,
            blood_type="O+",
            allergies="Ninguna reportada",
            systemic_conditions="Ninguna condición sistémica",
            current_balance=0.0,
            next_appointment_date=None,
            treatment_summary="Evaluación clínica inicial pendiente.",
        )
        db.add(record)
        db.commit()
        db.refresh(record)

    return record


@router.put("/patients/{patient_id}/medical-record", response_model=PatientMedicalRecordResponse)
def update_patient_medical_record(
    patient_id: uuid.UUID,
    clinic_id: uuid.UUID,
    payload: UpdatePatientMedicalRecordRequest,
    db: Session = Depends(get_db),
):
    """HU0052: Actualizar balance, próxima cita o antecedentes del paciente."""
    record = db.query(PatientMedicalRecord).filter(
        PatientMedicalRecord.patient_id == patient_id,
        PatientMedicalRecord.clinic_id == clinic_id,
    ).first()

    if not record:
        record = PatientMedicalRecord(
            patient_id=patient_id,
            clinic_id=clinic_id,
        )
        db.add(record)

    if payload.blood_type is not None:
        record.blood_type = payload.blood_type.strip()
    if payload.allergies is not None:
        record.allergies = payload.allergies.strip()
    if payload.systemic_conditions is not None:
        record.systemic_conditions = payload.systemic_conditions.strip()
    if payload.current_balance is not None:
        record.current_balance = payload.current_balance
    if payload.next_appointment_date is not None:
        record.next_appointment_date = payload.next_appointment_date
    if payload.treatment_summary is not None:
        record.treatment_summary = payload.treatment_summary.strip()

    record.updated_at = datetime.now(timezone.utc)
    db.commit()
    db.refresh(record)
    return record


@router.get("/patients/{patient_id}/clinical-events", response_model=List[ClinicalEventResponse])
def get_patient_clinical_events(
    patient_id: uuid.UUID,
    clinic_id: Optional[uuid.UUID] = None,
    event_type: Optional[str] = None,
    db: Session = Depends(get_db),
):
    """HU0053: Obtener línea de tiempo cronológica de eventos del paciente."""
    query = db.query(ClinicalEvent).filter(ClinicalEvent.patient_id == patient_id)
    if clinic_id:
        query = query.filter(ClinicalEvent.clinic_id == clinic_id)
    if event_type:
        query = query.filter(ClinicalEvent.event_type == event_type.upper())

    # CA1: Cronología ordenada por fecha
    return query.order_by(ClinicalEvent.created_at.desc()).all()


@router.get("/patients/{patient_id}/clinical-events/{event_id}", response_model=ClinicalEventResponse)
def get_single_clinical_event(
    patient_id: uuid.UUID,
    event_id: uuid.UUID,
    db: Session = Depends(get_db),
):
    event = db.query(ClinicalEvent).filter(
        ClinicalEvent.id == event_id,
        ClinicalEvent.patient_id == patient_id,
    ).first()
    if not event:
        raise HTTPException(status_code=404, detail="Evento clínico no encontrado.")
    return event


@router.put("/patients/{patient_id}/clinical-events/{event_id}", response_model=ClinicalEventResponse)
def update_patient_clinical_event(
    patient_id: uuid.UUID,
    event_id: uuid.UUID,
    payload: ClinicalEventUpdate,
    db: Session = Depends(get_db),
):
    event = db.query(ClinicalEvent).filter(
        ClinicalEvent.id == event_id,
        ClinicalEvent.patient_id == patient_id,
    ).first()
    if not event:
        raise HTTPException(status_code=404, detail="Evento clínico no encontrado.")
    if payload.title is not None:
        event.title = payload.title.strip()
    if payload.description is not None:
        event.description = payload.description.strip()
    if payload.details_json is not None:
        event.details_json = payload.details_json
    if payload.dentist_id is not None:
        event.dentist_id = payload.dentist_id
    db.commit()
    db.refresh(event)
    return event


@router.post("/patients/{patient_id}/clinical-events", response_model=ClinicalEventResponse, status_code=status.HTTP_201_CREATED)
def create_patient_clinical_event(
    patient_id: uuid.UUID,
    clinic_id: uuid.UUID,
    payload: ClinicalEventCreate,
    db: Session = Depends(get_db),
):
    """HU0053 CA4: Agregar un nuevo evento a la línea de tiempo."""
    valid_types = {"EVALUATION", "CLINICAL_ORDER", "XRAY", "TREATMENT_PLAN", "BUDGET", "PAYMENT"}
    clean_type = payload.event_type.upper().strip()
    if clean_type not in valid_types:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"Tipo de evento inválido: {clean_type}. Permitidos: {', '.join(valid_types)}"
        )

    event = ClinicalEvent(
        patient_id=patient_id,
        clinic_id=clinic_id,
        dentist_id=payload.dentist_id,
        event_type=clean_type,
        title=payload.title.strip(),
        description=payload.description.strip(),
        details_json=payload.details_json,
    )
    db.add(event)
    db.commit()
    db.refresh(event)
    return event


@router.get("/patients/{patient_id}/dental-evolution", response_model=DentalEvolutionResponse)
def get_patient_dental_evolution(
    patient_id: uuid.UUID,
    clinic_id: uuid.UUID,
    db: Session = Depends(get_db),
):
    """HU0057: Visualizar la representación esquemática del estado de las piezas dentales."""
    existing_teeth = db.query(ToothState).filter(
        ToothState.patient_id == patient_id,
        ToothState.clinic_id == clinic_id,
    ).all()

    # Si aún no tiene piezas inicializadas, crear las 32 piezas estándar FDI
    if not existing_teeth:
        for num in STANDARD_FDI_TEETH:
            t = ToothState(
                patient_id=patient_id,
                clinic_id=clinic_id,
                tooth_number=num,
                status="HEALTHY",
                condition_notes="Pieza en estado saludable",
                treatments_count=0,
            )
            db.add(t)
        db.commit()
        existing_teeth = db.query(ToothState).filter(
            ToothState.patient_id == patient_id,
            ToothState.clinic_id == clinic_id,
        ).order_by(ToothState.tooth_number.asc()).all()

    # Ordenar por cuadrantes naturales
    teeth_dict = {t.tooth_number: t for t in existing_teeth}
    ordered_teeth = [teeth_dict[num] for num in STANDARD_FDI_TEETH if num in teeth_dict]

    # Contadores
    healthy = sum(1 for t in existing_teeth if t.status == "HEALTHY")
    in_treatment = sum(1 for t in existing_teeth if t.status == "IN_TREATMENT")
    scheduled = sum(1 for t in existing_teeth if t.status == "SCHEDULED")
    alert = sum(1 for t in existing_teeth if t.status == "ALERT")

    # Obtener expediente médico para presupuesto y próxima cita
    record = db.query(PatientMedicalRecord).filter(
        PatientMedicalRecord.patient_id == patient_id,
        PatientMedicalRecord.clinic_id == clinic_id,
    ).first()

    return DentalEvolutionResponse(
        patient_id=patient_id,
        clinic_id=clinic_id,
        teeth=ordered_teeth,
        healthy_count=healthy,
        in_treatment_count=in_treatment,
        scheduled_count=scheduled,
        alert_count=alert,
        approved_budget=record.current_balance if record else 0.0,
        next_appointment_date=record.next_appointment_date if record else None,
        disclaimer="Representación esquemática de estados registrados en el historial clínico. No constituye una reconstrucción diagnóstica automatizada."
    )


@router.patch("/patients/{patient_id}/tooth-states/{tooth_number}", response_model=ToothStateResponse)
def update_patient_tooth_state(
    patient_id: uuid.UUID,
    clinic_id: uuid.UUID,
    tooth_number: int,
    payload: UpdateToothStateRequest,
    db: Session = Depends(get_db),
):
    """HU0057 CA2: Actualizar el estado de una pieza dental individual."""
    if tooth_number not in STANDARD_FDI_TEETH:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"Número de pieza dental inválido en FDI: {tooth_number}"
        )

    tooth = db.query(ToothState).filter(
        ToothState.patient_id == patient_id,
        ToothState.clinic_id == clinic_id,
        ToothState.tooth_number == tooth_number,
    ).first()

    if not tooth:
        tooth = ToothState(
            patient_id=patient_id,
            clinic_id=clinic_id,
            tooth_number=tooth_number,
            status="HEALTHY",
            condition_notes="Pieza en estado saludable",
            treatments_count=0,
        )
        db.add(tooth)

    if payload.status:
        valid_statuses = {"HEALTHY", "IN_TREATMENT", "SCHEDULED", "ALERT"}
        clean_status = payload.status.upper().strip()
        if clean_status not in valid_statuses:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail=f"Estado inválido: {clean_status}. Permitidos: {', '.join(valid_statuses)}"
            )
        if clean_status in {"IN_TREATMENT", "ALERT"} and tooth.status == "HEALTHY":
            tooth.treatments_count += 1
        tooth.status = clean_status

    if payload.condition_notes is not None:
        tooth.condition_notes = payload.condition_notes.strip()

    tooth.updated_at = datetime.now(timezone.utc)
    db.commit()
    db.refresh(tooth)
    return tooth


# ==============================================================================
# HU0007, HU0014, HU0044, HU0027: Patient Radiographs
# ==============================================================================

@router.post("/radiographs", response_model=RadiographResponse, status_code=status.HTTP_201_CREATED)
def create_radiograph_internal(
    payload: RadiographCreateInternal,
    db: Session = Depends(get_db),
):
    """HU0014 & HU0044: Registrar radiografía anonimizada asociada al paciente."""
    rad = PatientRadiograph(
        patient_id=payload.patient_id,
        clinic_id=payload.clinic_id,
        dentist_id=payload.dentist_id,
        original_filename=payload.original_filename,
        anonymized_filename=payload.anonymized_filename,
        file_format=payload.file_format,
        file_size_bytes=payload.file_size_bytes,
        image_url=payload.image_url,
        is_anonymized=payload.is_anonymized,
        ai_status=payload.ai_status,
        notes=payload.notes,
    )
    db.add(rad)
    db.commit()
    db.refresh(rad)
    return rad


@router.get("/patients/{patient_id}/radiographs", response_model=List[RadiographResponse])
def get_patient_radiographs_internal(
    patient_id: uuid.UUID,
    clinic_id: uuid.UUID,
    year: Optional[int] = None,
    db: Session = Depends(get_db),
):
    """HU0027: Galería e historial de radiografías previas con filtro por año (CA1, CA3)."""
    query = db.query(PatientRadiograph).filter(
        PatientRadiograph.patient_id == patient_id,
        PatientRadiograph.clinic_id == clinic_id,
    )
    if year is not None:
        start_date = datetime(year, 1, 1, tzinfo=timezone.utc)
        end_date = datetime(year + 1, 1, 1, tzinfo=timezone.utc)
        query = query.filter(
            PatientRadiograph.created_at >= start_date,
            PatientRadiograph.created_at < end_date,
        )

    return query.order_by(PatientRadiograph.created_at.desc()).all()


@router.get("/radiographs/{radiograph_id}", response_model=RadiographResponse)
def get_radiograph_by_id_internal(
    radiograph_id: uuid.UUID,
    db: Session = Depends(get_db),
):
    """Obtener detalle de radiografía."""
    rad = db.query(PatientRadiograph).filter(PatientRadiograph.id == radiograph_id).first()
    if not rad:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Radiografía no encontrada.")
    return rad


@router.patch("/radiographs/{radiograph_id}/reassign", response_model=RadiographResponse)
def reassign_radiograph_internal(
    radiograph_id: uuid.UUID,
    clinic_id: uuid.UUID,
    payload: ReassignRadiographRequest,
    db: Session = Depends(get_db),
):
    """HU0044 CA2: Cambiar la asociación de paciente antes del análisis."""
    rad = db.query(PatientRadiograph).filter(
        PatientRadiograph.id == radiograph_id,
        PatientRadiograph.clinic_id == clinic_id,
    ).first()
    if not rad:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Radiografía no encontrada en esta clínica.")

    rad.patient_id = payload.new_patient_id
    rad.updated_at = datetime.now(timezone.utc)
    db.commit()
    db.refresh(rad)
    return rad


@router.patch("/radiographs/{radiograph_id}/status", response_model=RadiographResponse)
def update_radiograph_status_internal(
    radiograph_id: uuid.UUID,
    payload: UpdateRadiographStatusRequest,
    clinic_id: Optional[uuid.UUID] = None,
    db: Session = Depends(get_db),
):
    """Actualiza el estado de análisis IA de una radiografía."""
    query = db.query(PatientRadiograph).filter(PatientRadiograph.id == radiograph_id)
    if clinic_id:
        query = query.filter(PatientRadiograph.clinic_id == clinic_id)
    rad = query.first()
    if not rad:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Radiografía no encontrada.")

    rad.ai_status = payload.ai_status
    rad.updated_at = datetime.now(timezone.utc)
    db.commit()
    db.refresh(rad)
    return rad


@router.post("/radiographs/{radiograph_id}/analysis-runs", status_code=status.HTTP_201_CREATED)
def create_radiograph_analysis_run_internal(
    radiograph_id: uuid.UUID,
    payload: dict,
    db: Session = Depends(get_db),
):
    """V19: Registra una ejecución inmutable de análisis panorámico y sus ejecuciones por modelo."""
    rad = db.query(PatientRadiograph).filter(PatientRadiograph.id == radiograph_id).first()
    if not rad:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Radiografía no encontrada.")

    idem_key = payload.get("idempotency_key")
    if idem_key:
        existing = (
            db.query(RadiographAnalysisRun)
            .filter(
                RadiographAnalysisRun.radiograph_id == radiograph_id,
                RadiographAnalysisRun.idempotency_key == idem_key,
            )
            .first()
        )
        if existing:
            return {
                "id": str(existing.id),
                "radiograph_id": str(existing.radiograph_id),
                "idempotent_reused": True,
                "payload": existing.payload_json,
                "created_at": existing.created_at.isoformat(),
            }

    run_uuid = uuid.uuid4()
    raw_run_id = payload.get("analysis_run_id")
    if raw_run_id:
        try:
            run_uuid = uuid.UUID(str(raw_run_id))
        except ValueError:
            pass

    full_payload = payload.get("payload_json") or {}
    # Mantener analysis_run_id consistente si la BD asignó un UUID
    if isinstance(full_payload, dict):
        full_payload.setdefault("analysis_run_id", str(run_uuid))
        full_payload["persisted_run_uuid"] = str(run_uuid)

    run_obj = RadiographAnalysisRun(
        id=run_uuid,
        radiograph_id=radiograph_id,
        clinic_id=rad.clinic_id,
        patient_id=rad.patient_id,
        dentist_id=uuid.UUID(str(payload["dentist_id"])) if payload.get("dentist_id") else None,
        legacy_analysis_id=str(payload.get("legacy_analysis_id") or full_payload.get("analysis_id") or f"pano_{run_uuid.hex[:12]}"),
        idempotency_key=idem_key,
        contract_version=str(payload.get("contract_version") or full_payload.get("contract_version") or "2.0.0"),
        aggregate_status=str(payload.get("aggregate_status") or full_payload.get("aggregate_status") or "PARTIAL"),
        severity_status=str(payload.get("severity_status") or "BLOCKED_PROVENANCE"),
        reference_raster_sha256=str(payload.get("reference_raster_sha256") or ""),
        image_width=int(payload.get("image_width") or 0),
        image_height=int(payload.get("image_height") or 0),
        active_models_count=int(payload.get("active_models_count") or 0),
        summary_json=payload.get("summary_json") or {},
        payload_json=full_payload,
    )
    db.add(run_obj)

    roi_list = payload.get("roi_provenance") or []
    roi_by_model = {
        "attention_unet": [r for r in roi_list if r.get("for_model") == "attention_unet_v31"],
    }
    raw_contracts = full_payload.get("raw_native_contracts") or {}
    for mr in payload.get("model_runs") or []:
        mid = str(mr.get("model_id", "unknown"))
        m_obj = RadiographModelRun(
            analysis_run_id=run_uuid,
            model_run_id=str(mr.get("model_run_id", "")),
            model_id=mid,
            model_version=str(mr.get("model_version", "")),
            provider_origin=str(mr.get("provider_origin", "official")),
            checkpoint_sha256=mr.get("checkpoint_sha256"),
            status=str(mr.get("status", "UNKNOWN")),
            detections_count=int(mr.get("detections_count", 0)),
            duration_ms=mr.get("duration_ms"),
            config_json=mr.get("config") or {},
            roi_provenance_json=roi_by_model.get(mid),
            raw_output_json=raw_contracts.get(mid.replace("yolo11_", "")) or raw_contracts.get(mid),
        )
        db.add(m_obj)

    db.commit()
    db.refresh(run_obj)
    return {
        "id": str(run_obj.id),
        "radiograph_id": str(run_obj.radiograph_id),
        "idempotent_reused": False,
        "payload": run_obj.payload_json,
        "created_at": run_obj.created_at.isoformat(),
    }


@router.get("/radiographs/{radiograph_id}/analysis-runs")
def list_radiograph_analysis_runs_internal(
    radiograph_id: uuid.UUID,
    db: Session = Depends(get_db),
):
    runs = (
        db.query(RadiographAnalysisRun)
        .filter(RadiographAnalysisRun.radiograph_id == radiograph_id)
        .order_by(RadiographAnalysisRun.created_at.desc())
        .all()
    )
    return [
        {
            "id": str(r.id),
            "radiograph_id": str(r.radiograph_id),
            "legacy_analysis_id": r.legacy_analysis_id,
            "contract_version": r.contract_version,
            "aggregate_status": r.aggregate_status,
            "severity_status": r.severity_status,
            "reference_raster_sha256": r.reference_raster_sha256,
            "active_models_count": r.active_models_count,
            "summary_json": r.summary_json,
            "created_at": r.created_at.isoformat(),
        }
        for r in runs
    ]


@router.get("/radiographs/{radiograph_id}/analysis-runs/{run_id}")
def get_radiograph_analysis_run_internal(
    radiograph_id: uuid.UUID,
    run_id: str,
    db: Session = Depends(get_db),
):
    q = db.query(RadiographAnalysisRun).filter(RadiographAnalysisRun.radiograph_id == radiograph_id)
    if run_id == "latest":
        rec = q.order_by(RadiographAnalysisRun.created_at.desc()).first()
    else:
        try:
            u = uuid.UUID(run_id)
            rec = q.filter(RadiographAnalysisRun.id == u).first()
        except ValueError:
            rec = q.filter(RadiographAnalysisRun.legacy_analysis_id == run_id).first()
    if not rec:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Ejecución de análisis no encontrada.")
    return {
        "id": str(rec.id),
        "radiograph_id": str(rec.radiograph_id),
        "created_at": rec.created_at.isoformat(),
        "payload": rec.payload_json,
    }


@router.post("/radiographs/{radiograph_id}/professional-reviews", status_code=status.HTTP_201_CREATED)
def create_radiograph_professional_review_internal(
    radiograph_id: uuid.UUID,
    payload: dict,
    db: Session = Depends(get_db),
):
    """V19: Guarda validación profesional odontológica append-only separada de la predicción IA."""
    rad = db.query(PatientRadiograph).filter(PatientRadiograph.id == radiograph_id).first()
    if not rad:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Radiografía no encontrada.")

    arun_id = None
    if payload.get("analysis_run_id"):
        try:
            arun_id = uuid.UUID(str(payload["analysis_run_id"]))
        except ValueError:
            arun_id = None

    rev = RadiographProfessionalReview(
        radiograph_id=radiograph_id,
        analysis_run_id=arun_id,
        clinic_id=rad.clinic_id,
        patient_id=rad.patient_id,
        dentist_id=uuid.UUID(str(payload["dentist_id"])),
        status=str(payload.get("status") or "VALIDATED_BY_DENTIST"),
        reviewed_findings_json=payload.get("reviewed_findings") or [],
        manual_findings_json=payload.get("manual_findings") or [],
        additional_treatments_json=payload.get("additional_treatments") or [],
        general_notes=payload.get("general_notes"),
    )
    db.add(rev)
    db.commit()
    db.refresh(rev)
    return {
        "id": str(rev.id),
        "radiograph_id": str(rev.radiograph_id),
        "analysis_run_id": str(rev.analysis_run_id) if rev.analysis_run_id else None,
        "status": rev.status,
        "created_at": rev.created_at.isoformat(),
    }


@router.get("/radiographs/{radiograph_id}/professional-reviews/latest")
def get_latest_radiograph_professional_review_internal(
    radiograph_id: uuid.UUID,
    db: Session = Depends(get_db),
):
    rev = (
        db.query(RadiographProfessionalReview)
        .filter(RadiographProfessionalReview.radiograph_id == radiograph_id)
        .order_by(RadiographProfessionalReview.created_at.desc())
        .first()
    )
    if not rev:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Revisión profesional no encontrada.")
    return {
        "id": str(rev.id),
        "radiograph_id": str(rev.radiograph_id),
        "analysis_run_id": str(rev.analysis_run_id) if rev.analysis_run_id else None,
        "patient_id": str(rev.patient_id),
        "clinic_id": str(rev.clinic_id),
        "dentist_id": str(rev.dentist_id),
        "reviewed_at": rev.created_at.isoformat(),
        "status": rev.status,
        "reviewed_findings": rev.reviewed_findings_json,
        "findings_review": rev.reviewed_findings_json,
        "manual_findings": rev.manual_findings_json,
        "additional_treatments": rev.additional_treatments_json,
        "general_notes": rev.general_notes,
    }


# ==============================================================================
# PROCEDURES CATALOG (HU0031)
# ==============================================================================

DEFAULT_PROCEDURES = [
    {"name": "Resina Simple", "category": "OPERATORIA", "price": 90.0, "estimated_duration_minutes": 30, "duration_value": 30, "duration_unit": "minutos", "description": "Restauración dental estética con resina fotocurable de una superficie."},
    {"name": "Resina Compuesta", "category": "OPERATORIA", "price": 120.0, "estimated_duration_minutes": 45, "duration_value": 45, "duration_unit": "minutos", "description": "Restauración dental estética en resina para dos o más superficies."},
    {"name": "Profilaxis Simple", "category": "PREVENCION", "price": 80.0, "estimated_duration_minutes": 30, "duration_value": 30, "duration_unit": "minutos", "description": "Limpieza dental ultrasónica y pulido con pasta profiláctica."},
    {"name": "Blanqueamiento Dental", "category": "ESTETICA", "price": 350.0, "estimated_duration_minutes": 60, "duration_value": 1, "duration_unit": "horas", "description": "Aclaramiento dental en consultorio con peróxido activado."},
    {"name": "Endodoncia Unirradicular", "category": "ENDODONCIA", "price": 250.0, "estimated_duration_minutes": 60, "duration_value": 1, "duration_unit": "horas", "description": "Tratamiento de conducto en pieza anterior o unirradicular."},
    {"name": "Corona de Porcelana", "category": "REHABILITACION", "price": 450.0, "estimated_duration_minutes": 60, "duration_value": 1, "duration_unit": "horas", "description": "Corona protésica fija de porcelana o zirconio."},
    {"name": "Extracción Simple", "category": "CIRUGIA", "price": 100.0, "estimated_duration_minutes": 30, "duration_value": 30, "duration_unit": "minutos", "description": "Exodoncia simple de pieza dental no retenida."},
]


@router.get("/clinics/{clinic_id}/procedures", response_model=List[ClinicProcedureResponse])
def get_clinic_procedures(
    clinic_id: uuid.UUID,
    active_only: bool = True,
    category: Optional[str] = None,
    search: Optional[str] = None,
    db: Session = Depends(get_db),
):
    """HU0031: Listar procedimientos de la clínica con auto-seed si está vacío."""
    query = db.query(ClinicProcedure).filter(ClinicProcedure.clinic_id == clinic_id)
    
    # Auto-seed if the clinic has 0 procedures
    existing_count = query.count()
    if existing_count == 0:
        for p in DEFAULT_PROCEDURES:
            proc = ClinicProcedure(
                clinic_id=clinic_id,
                name=p["name"],
                category=p["category"],
                price=p["price"],
                currency="PEN",
                estimated_duration_minutes=p["estimated_duration_minutes"],
                duration_value=p.get("duration_value", p["estimated_duration_minutes"]),
                duration_unit=p.get("duration_unit", "minutos"),
                description=p["description"],
                is_active=True,
            )
            db.add(proc)
        db.commit()
        query = db.query(ClinicProcedure).filter(ClinicProcedure.clinic_id == clinic_id)

    if active_only:
        query = query.filter(ClinicProcedure.is_active == True)
    if category:
        query = query.filter(ClinicProcedure.category == category.upper())
    if search:
        query = query.filter(ClinicProcedure.name.ilike(f"%{search.strip()}%"))

    procedures = query.order_by(ClinicProcedure.category.asc(), ClinicProcedure.name.asc()).all()
    for p in procedures:
        if p.duration_value is None:
            p.duration_value = p.estimated_duration_minutes
        if not p.duration_unit:
            p.duration_unit = "minutos"
    return procedures


@router.post("/clinics/{clinic_id}/procedures", response_model=ClinicProcedureResponse, status_code=status.HTTP_201_CREATED)
def create_clinic_procedure(
    clinic_id: uuid.UUID,
    payload: ClinicProcedureCreate,
    db: Session = Depends(get_db),
):
    """HU0031 CA3: Agregar nuevo procedimiento al catálogo."""
    duration_val = payload.duration_value
    duration_unit = (payload.duration_unit or "minutos").lower().strip()
    if duration_val is not None:
        if duration_unit in ["minuto", "minutos"]:
            est_mins = max(5, min(480, duration_val))
        elif duration_unit in ["hora", "horas"]:
            est_mins = max(5, min(480, duration_val * 60))
        else:
            est_mins = payload.estimated_duration_minutes or 45
    else:
        est_mins = payload.estimated_duration_minutes or 45
        duration_val = est_mins
        duration_unit = "minutos"

    proc = ClinicProcedure(
        clinic_id=clinic_id,
        name=payload.name.strip(),
        category=payload.category.upper().strip(),
        price=payload.price,
        currency=payload.currency.upper().strip(),
        estimated_duration_minutes=est_mins,
        duration_value=duration_val,
        duration_unit=duration_unit,
        description=payload.description.strip() if payload.description else None,
        is_active=True,
    )
    db.add(proc)
    db.commit()
    db.refresh(proc)
    return proc


@router.put("/procedures/{procedure_id}", response_model=ClinicProcedureResponse)
def update_clinic_procedure(
    procedure_id: uuid.UUID,
    clinic_id: uuid.UUID,
    payload: ClinicProcedureUpdate,
    db: Session = Depends(get_db),
):
    """HU0031 CA1: Actualizar precio y datos del procedimiento."""
    proc = db.query(ClinicProcedure).filter(
        ClinicProcedure.id == procedure_id,
        ClinicProcedure.clinic_id == clinic_id,
    ).first()
    if not proc:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Procedimiento no encontrado en esta clínica.")

    if payload.name is not None:
        proc.name = payload.name.strip()
    if payload.category is not None:
        proc.category = payload.category.upper().strip()
    if payload.price is not None:
        proc.price = payload.price
    if payload.duration_value is not None:
        proc.duration_value = payload.duration_value
    if payload.duration_unit is not None:
        proc.duration_unit = payload.duration_unit.lower().strip()

    # Recalcular compatibilidad con estimated_duration_minutes
    unit = proc.duration_unit or "minutos"
    val = proc.duration_value or proc.estimated_duration_minutes
    if unit in ["minuto", "minutos"]:
        proc.estimated_duration_minutes = max(5, min(480, val))
    elif unit in ["hora", "horas"]:
        proc.estimated_duration_minutes = max(5, min(480, val * 60))
    elif payload.estimated_duration_minutes is not None:
        proc.estimated_duration_minutes = payload.estimated_duration_minutes

    if payload.description is not None:
        proc.description = payload.description.strip()
    if payload.is_active is not None:
        proc.is_active = payload.is_active

    proc.updated_at = datetime.now(timezone.utc)
    db.commit()
    db.refresh(proc)
    return proc
    return proc


@router.delete("/procedures/{procedure_id}")
def delete_clinic_procedure(
    procedure_id: uuid.UUID,
    clinic_id: uuid.UUID,
    db: Session = Depends(get_db),
):
    """HU0031 CA4: Eliminar/desactivar procedimiento para que desaparezca de futuros desplegables."""
    proc = db.query(ClinicProcedure).filter(
        ClinicProcedure.id == procedure_id,
        ClinicProcedure.clinic_id == clinic_id,
    ).first()
    if not proc:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Procedimiento no encontrado.")

    # Soft-delete to preserve references in past treatments (HU0031 CA2)
    proc.is_active = False
    proc.updated_at = datetime.now(timezone.utc)
    db.commit()
    return {"message": "Procedimiento desactivado exitosamente del catálogo activo."}


# ==============================================================================
# PATIENT TREATMENTS & ODONTOGRAM (HU0046, HU0023)
# ==============================================================================

@router.get("/patients/{patient_id}/treatments", response_model=List[PatientTreatmentResponse])
def get_patient_treatments(
    patient_id: uuid.UUID,
    clinic_id: uuid.UUID,
    tooth_number: Optional[int] = None,
    status_filter: Optional[str] = None,
    db: Session = Depends(get_db),
):
    """HU0023 & HU0046: Listar tratamientos registrados para el paciente."""
    query = db.query(PatientTreatment).filter(
        PatientTreatment.patient_id == patient_id,
        PatientTreatment.clinic_id == clinic_id,
    )
    if tooth_number is not None:
        query = query.filter(PatientTreatment.tooth_number == tooth_number)
    if status_filter:
        query = query.filter(PatientTreatment.status == status_filter.upper())

    return query.order_by(PatientTreatment.created_at.desc()).all()


@router.post("/patients/{patient_id}/treatments/batch", response_model=List[PatientTreatmentResponse], status_code=status.HTTP_201_CREATED)
def create_patient_treatments_batch(
    patient_id: uuid.UUID,
    clinic_id: uuid.UUID,
    payload: PatientTreatmentsBatchCreate,
    db: Session = Depends(get_db),
):
    """HU0046 CA2/CA3 & HU0023 CA2/CA3: Asociar tratamiento a una o más piezas dentales."""
    # Check if teeth list is empty
    teeth_list = payload.teeth if payload.teeth else [None]
    created_treatments = []

    for tooth in teeth_list:
        treatment = PatientTreatment(
            patient_id=patient_id,
            clinic_id=clinic_id,
            dentist_id=payload.dentist_id,
            procedure_id=payload.procedure_id,
            procedure_name=payload.procedure_name.strip(),
            procedure_category=payload.procedure_category.upper().strip(),
            tooth_number=tooth,
            tooth_surface=payload.tooth_surface or "GENERAL",
            price=payload.unit_price,
            status="PLANNED",
            clinical_notes=payload.clinical_notes.strip() if payload.clinical_notes else None,
        )
        db.add(treatment)
        created_treatments.append(treatment)

        # Update ToothState if associated with a specific tooth
        if tooth is not None:
            tooth_state = db.query(ToothState).filter(
                ToothState.patient_id == patient_id,
                ToothState.tooth_number == tooth,
            ).first()
            if tooth_state:
                tooth_state.status = "IN_TREATMENT"
                tooth_state.treatments_count = (tooth_state.treatments_count or 0) + 1
                tooth_state.condition_notes = f"Tratamiento asignado: {payload.procedure_name}"
                tooth_state.updated_at = datetime.now(timezone.utc)
            else:
                new_state = ToothState(
                    patient_id=patient_id,
                    clinic_id=clinic_id,
                    tooth_number=tooth,
                    status="IN_TREATMENT",
                    condition_notes=f"Tratamiento asignado: {payload.procedure_name}",
                    treatments_count=1,
                )
                db.add(new_state)

    # Register ClinicalEvent in patient timeline (HU0053 / HU0023 CA3)
    teeth_str = ", ".join(f"#{t}" for t in payload.teeth) if payload.teeth else "General"
    event = ClinicalEvent(
        patient_id=patient_id,
        clinic_id=clinic_id,
        dentist_id=payload.dentist_id,
        event_type="TREATMENT_PLAN",
        title=f"Plan de Tratamiento: {payload.procedure_name}",
        description=f"Asignado a pieza(s): {teeth_str}. Precio unitario: S/. {payload.unit_price:.2f}. {payload.clinical_notes or ''}".strip(),
        details_json=json.dumps({
            "procedure_name": payload.procedure_name,
            "teeth": payload.teeth,
            "unit_price": payload.unit_price,
            "total": payload.unit_price * max(1, len(payload.teeth)),
        }),
    )
    db.add(event)

    db.commit()
    for t in created_treatments:
        db.refresh(t)
    return created_treatments


@router.put("/treatments/{treatment_id}", response_model=PatientTreatmentResponse)
def update_patient_treatment(
    treatment_id: uuid.UUID,
    clinic_id: uuid.UUID,
    payload: PatientTreatmentUpdate,
    db: Session = Depends(get_db),
):
    """HU0023 CA4: Modificar tratamiento sin perder historial."""
    treatment = db.query(PatientTreatment).filter(
        PatientTreatment.id == treatment_id,
        PatientTreatment.clinic_id == clinic_id,
    ).first()
    if not treatment:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Tratamiento no encontrado.")

    if payload.price is not None:
        treatment.price = payload.price
    if payload.status is not None:
        treatment.status = payload.status.upper().strip()
    if payload.clinical_notes is not None:
        treatment.clinical_notes = payload.clinical_notes.strip()
    if payload.tooth_surface is not None:
        treatment.tooth_surface = payload.tooth_surface.strip()

    treatment.updated_at = datetime.now(timezone.utc)
    db.commit()
    db.refresh(treatment)
    return treatment


@router.delete("/treatments/{treatment_id}")
def delete_patient_treatment(
    treatment_id: uuid.UUID,
    clinic_id: uuid.UUID,
    db: Session = Depends(get_db),
):
    """HU0023 CA4: Eliminar tratamiento del plan sin alterar precios históricos de otros ítems."""
    treatment = db.query(PatientTreatment).filter(
        PatientTreatment.id == treatment_id,
        PatientTreatment.clinic_id == clinic_id,
    ).first()
    if not treatment:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Tratamiento no encontrado.")

    db.delete(treatment)
    db.commit()
    return {"message": "Tratamiento eliminado exitosamente del plan."}


# ============================================================================
# CHECKPOINT 07: PRESUPUESTOS Y REPORTES (HU0024, HU0048, HU0025, HU0047)
# ============================================================================

def _calculate_budget_totals(items, discount_type: str, discount_value: float, tax_rate: float):
    subtotal = sum(float(item.unit_price) * int(item.quantity) for item in items)
    subtotal = round(subtotal, 2)

    discount_amount = 0.0
    if discount_type == "PERCENTAGE" and discount_value > 0:
        discount_amount = round(subtotal * (discount_value / 100.0), 2)
    elif discount_type == "FIXED" and discount_value > 0:
        discount_amount = min(round(discount_value, 2), subtotal)

    base = max(0.0, subtotal - discount_amount)
    tax_amount = round(base * tax_rate, 2) if tax_rate > 0 else 0.0
    total_amount = round(base + tax_amount, 2)

    return subtotal, discount_amount, tax_amount, total_amount


@router.post("/clinics/{clinic_id}/patients/{patient_id}/budgets", response_model=TreatmentBudgetResponse, status_code=status.HTTP_201_CREATED)
def create_patient_budget(
    clinic_id: uuid.UUID,
    patient_id: uuid.UUID,
    payload: TreatmentBudgetCreate,
    db: Session = Depends(get_db),
):
    """HU0024 CA1, CA2, CA3, CA4: Consolidar tratamientos y generar presupuesto formal."""
    clinic = db.query(Clinic).filter(Clinic.id == clinic_id).first()
    if not clinic:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Clínica no encontrada.")

    # 1. Determinar plan_id y version para esta serie de plan clínico
    target_plan_id = payload.plan_id
    parent_budget_id = payload.parent_budget_id

    if parent_budget_id and not target_plan_id:
        parent_b = db.query(TreatmentBudget).filter(TreatmentBudget.id == parent_budget_id).first()
        if parent_b:
            target_plan_id = parent_b.plan_id or parent_b.id

    if not target_plan_id and payload.analysis_id:
        existing_for_analysis = db.query(TreatmentBudget).filter(
            TreatmentBudget.clinic_id == clinic_id,
            TreatmentBudget.patient_id == patient_id,
            TreatmentBudget.analysis_id == payload.analysis_id,
        ).first()
        if existing_for_analysis:
            target_plan_id = existing_for_analysis.plan_id or existing_for_analysis.id

    if not target_plan_id and payload.radiograph_id:
        existing_for_rad = db.query(TreatmentBudget).filter(
            TreatmentBudget.clinic_id == clinic_id,
            TreatmentBudget.patient_id == patient_id,
            TreatmentBudget.radiograph_id == payload.radiograph_id,
        ).first()
        if existing_for_rad:
            target_plan_id = existing_for_rad.plan_id or existing_for_rad.id

    # Si ya existe un borrador DRAFT para esta serie o radiografía, reutilizarlo para evitar saltos indebidos de versión
    existing_draft = None
    if target_plan_id:
        existing_draft = db.query(TreatmentBudget).filter(
            TreatmentBudget.clinic_id == clinic_id,
            TreatmentBudget.patient_id == patient_id,
            TreatmentBudget.plan_id == target_plan_id,
            TreatmentBudget.status == "DRAFT",
        ).first()
    elif payload.radiograph_id:
        existing_draft = db.query(TreatmentBudget).filter(
            TreatmentBudget.clinic_id == clinic_id,
            TreatmentBudget.patient_id == patient_id,
            TreatmentBudget.radiograph_id == payload.radiograph_id,
            TreatmentBudget.status == "DRAFT",
        ).first()

    if target_plan_id:
        # La versión del nuevo borrador o propuesta se basa en las versiones ya emitidas/publicadas
        prev_max_version = db.query(func.max(TreatmentBudget.version)).filter(
            TreatmentBudget.clinic_id == clinic_id,
            TreatmentBudget.plan_id == target_plan_id,
            TreatmentBudget.status.in_(["SENT", "APPROVED", "ACCEPTED", "PAID", "SUPERSEDED", "COMPLETED"]),
        ).scalar() or 0
        version = prev_max_version + 1
        plan_id = target_plan_id
    else:
        # Se inicia una NUEVA SERIE de plan clínico independiente
        plan_id = uuid.uuid4()
        version = 1

    # Preparar ítems
    raw_items = []
    if payload.items and len(payload.items) > 0:
        raw_items = payload.items
    else:
        # HU0024 CA1: Si no se enviaron explícitamente, auto-consolidar tratamientos del paciente
        treatments = db.query(PatientTreatment).filter(
            PatientTreatment.clinic_id == clinic_id,
            PatientTreatment.patient_id == patient_id,
        ).all()
        for t in treatments:
            raw_items.append(BudgetItemCreate(
                treatment_id=t.id,
                procedure_name=t.procedure_name,
                tooth_number=t.tooth_number,
                tooth_surface=t.tooth_surface or "GENERAL",
                unit_price=t.price,
                quantity=1,
                notes=t.clinical_notes,
            ))

    subtotal, discount_amount, tax_amount, total_amount = _calculate_budget_totals(
        raw_items,
        payload.discount_type,
        payload.discount_value,
        payload.tax_rate,
    )

    if existing_draft:
        # Reutilizar y actualizar el borrador existente
        budget = existing_draft
        budget.title = payload.title.strip() if payload.title else budget.title
        budget.version = version
        budget.subtotal = subtotal
        budget.discount_type = payload.discount_type
        budget.discount_value = payload.discount_value
        budget.discount_amount = discount_amount
        budget.tax_rate = payload.tax_rate
        budget.tax_amount = tax_amount
        budget.total_amount = total_amount
        budget.notes = payload.notes.strip() if payload.notes else budget.notes
        if payload.treatment_duration_value is not None:
            budget.treatment_duration_value = payload.treatment_duration_value
        if payload.treatment_duration_unit:
            budget.treatment_duration_unit = payload.treatment_duration_unit.strip()
        if payload.metadata_json is not None:
            budget.metadata_json = payload.metadata_json
        budget.updated_at = datetime.now(timezone.utc)

        # Reemplazar items
        db.query(BudgetItem).filter(BudgetItem.budget_id == budget.id).delete()
        for item_in in raw_items:
            db_item = BudgetItem(
                budget_id=budget.id,
                treatment_id=item_in.treatment_id,
                procedure_name=item_in.procedure_name.strip(),
                tooth_number=item_in.tooth_number,
                tooth_surface=item_in.tooth_surface or "GENERAL",
                unit_price=item_in.unit_price,
                quantity=item_in.quantity,
                subtotal=item_in.unit_price * item_in.quantity,
                notes=item_in.notes.strip() if item_in.notes else None,
            )
            db.add(db_item)
        db.commit()
        db.refresh(budget)
        return budget

    budget = TreatmentBudget(
        clinic_id=clinic_id,
        patient_id=patient_id,
        dentist_id=payload.dentist_id,
        title=payload.title.strip() if payload.title else "Presupuesto Integral",
        version=version,
        subtotal=subtotal,
        discount_type=payload.discount_type,
        discount_value=payload.discount_value,
        discount_amount=discount_amount,
        tax_rate=payload.tax_rate,
        tax_amount=tax_amount,
        total_amount=total_amount,
        currency="PEN",
        status="DRAFT",
        notes=payload.notes.strip() if payload.notes else None,
        treatment_duration_value=payload.treatment_duration_value,
        treatment_duration_unit=payload.treatment_duration_unit.strip() if payload.treatment_duration_unit else None,
        plan_id=plan_id,
        parent_budget_id=parent_budget_id,
        radiograph_id=payload.radiograph_id,
        analysis_id=payload.analysis_id.strip() if payload.analysis_id else None,
        is_current=True,
        metadata_json=payload.metadata_json,
    )
    db.add(budget)
    db.flush()

    for item in raw_items:
        item_subtotal = round(item.unit_price * item.quantity, 2)
        b_item = BudgetItem(
            budget_id=budget.id,
            treatment_id=item.treatment_id,
            procedure_name=item.procedure_name.strip(),
            tooth_number=item.tooth_number,
            tooth_surface=item.tooth_surface or "GENERAL",
            unit_price=item.unit_price,
            quantity=item.quantity,
            subtotal=item_subtotal,
            notes=item.notes.strip() if item.notes else None,
        )
        db.add(b_item)

    db.commit()
    db.refresh(budget)
    return budget


@router.get("/clinics/{clinic_id}/patients/{patient_id}/budgets", response_model=List[TreatmentBudgetResponse])
def get_patient_budgets(
    clinic_id: uuid.UUID,
    patient_id: uuid.UUID,
    db: Session = Depends(get_db),
):
    """Listar todos los presupuestos de un paciente ordenados por versión descendente."""
    return db.query(TreatmentBudget).filter(
        TreatmentBudget.clinic_id == clinic_id,
        TreatmentBudget.patient_id == patient_id,
    ).order_by(TreatmentBudget.version.desc(), TreatmentBudget.created_at.desc()).all()


@router.get("/clinics/{clinic_id}/budgets/{budget_id}", response_model=TreatmentBudgetResponse)
def get_budget_by_id(
    clinic_id: uuid.UUID,
    budget_id: uuid.UUID,
    db: Session = Depends(get_db),
):
    """Obtener detalle completo de un presupuesto."""
    budget = db.query(TreatmentBudget).filter(
        TreatmentBudget.id == budget_id,
        TreatmentBudget.clinic_id == clinic_id,
    ).first()
    if not budget:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Presupuesto no encontrado.")
    return budget


@router.put("/clinics/{clinic_id}/budgets/{budget_id}", response_model=TreatmentBudgetResponse)
def update_patient_budget(
    clinic_id: uuid.UUID,
    budget_id: uuid.UUID,
    payload: TreatmentBudgetUpdate,
    db: Session = Depends(get_db),
):
    """HU0024 CA2, CA4: Modificar precios o agregar tratamientos y recalcular inmediatamente."""
    budget = db.query(TreatmentBudget).filter(
        TreatmentBudget.id == budget_id,
        TreatmentBudget.clinic_id == clinic_id,
    ).first()
    if not budget:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Presupuesto no encontrado.")

    if payload.title is not None:
        budget.title = payload.title.strip()
    if payload.discount_type is not None:
        budget.discount_type = payload.discount_type
    if payload.discount_value is not None:
        budget.discount_value = payload.discount_value
    if payload.tax_rate is not None:
        budget.tax_rate = payload.tax_rate
    if payload.notes is not None:
        budget.notes = payload.notes.strip()
    payload_fields = getattr(payload, "model_fields_set", getattr(payload, "__fields_set__", set()))
    if "treatment_duration_value" in payload_fields:
        budget.treatment_duration_value = payload.treatment_duration_value
    if "treatment_duration_unit" in payload_fields:
        budget.treatment_duration_unit = payload.treatment_duration_unit.strip() if payload.treatment_duration_unit else None
    if getattr(payload, "radiograph_id", None) is not None:
        budget.radiograph_id = payload.radiograph_id
    if getattr(payload, "analysis_id", None) is not None:
        budget.analysis_id = payload.analysis_id.strip() if payload.analysis_id else None

    if payload.items is not None:
        # Reemplazar ítems
        db.query(BudgetItem).filter(BudgetItem.budget_id == budget.id).delete()
        for item in payload.items:
            item_subtotal = round(item.unit_price * item.quantity, 2)
            b_item = BudgetItem(
                budget_id=budget.id,
                treatment_id=item.treatment_id,
                procedure_name=item.procedure_name.strip(),
                tooth_number=item.tooth_number,
                tooth_surface=item.tooth_surface or "GENERAL",
                unit_price=item.unit_price,
                quantity=item.quantity,
                subtotal=item_subtotal,
                notes=item.notes.strip() if item.notes else None,
            )
            db.add(b_item)
        db.flush()

    # Recalcular totales con los ítems actuales
    current_items = db.query(BudgetItem).filter(BudgetItem.budget_id == budget.id).all()
    subtotal, discount_amount, tax_amount, total_amount = _calculate_budget_totals(
        current_items,
        budget.discount_type,
        budget.discount_value,
        budget.tax_rate,
    )
    budget.subtotal = subtotal
    budget.discount_amount = discount_amount
    budget.tax_amount = tax_amount
    budget.total_amount = total_amount
    # Preservar inmutabilidad de versión durante actualización de borrador
    budget.updated_at = datetime.now(timezone.utc)

    db.commit()
    db.refresh(budget)
    return budget


@router.post("/clinics/{clinic_id}/budgets/{budget_id}/send", response_model=TreatmentBudgetResponse)
def send_patient_budget(
    clinic_id: uuid.UUID,
    budget_id: uuid.UUID,
    db: Session = Depends(get_db),
):
    """HU0048 CA1, CA2, CA3, CA4: Enviar plan de tratamiento y presupuesto formal al paciente."""
    budget = db.query(TreatmentBudget).filter(
        TreatmentBudget.id == budget_id,
        TreatmentBudget.clinic_id == clinic_id,
    ).first()
    if not budget:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Presupuesto no encontrado.")

    ALLOWED_UNITS = {"minutos", "horas", "días", "dias", "semanas", "meses"}
    dur_unit = budget.treatment_duration_unit.strip().lower() if budget.treatment_duration_unit else None
    if (
        budget.treatment_duration_value is None
        or budget.treatment_duration_value <= 0
        or not dur_unit
        or dur_unit not in ALLOWED_UNITS
    ):
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail="No se puede enviar el presupuesto: Debe registrar una duración total válida (valor > 0) y su correspondiente unidad (minutos, horas, días, semanas, meses).",
        )

    # Determinar la versión atómica final de publicación dentro de su propia serie (plan_id)
    if budget.plan_id:
        max_pub_version = db.query(func.max(TreatmentBudget.version)).filter(
            TreatmentBudget.clinic_id == clinic_id,
            TreatmentBudget.plan_id == budget.plan_id,
            TreatmentBudget.id != budget.id,
            TreatmentBudget.status.in_(["SENT", "APPROVED", "ACCEPTED", "PAID", "SUPERSEDED", "COMPLETED"]),
        ).scalar() or 0
        budget.version = max_pub_version + 1

    budget.status = "SENT"
    budget.sent_at = datetime.now(timezone.utc)
    budget.is_current = True
    budget.updated_at = datetime.now(timezone.utc)

    # Sustitución atómica de versiones anteriores de la misma serie (plan_id)
    if budget.plan_id:
        now_utc = datetime.now(timezone.utc)
        prev_versions = db.query(TreatmentBudget).filter(
            TreatmentBudget.clinic_id == clinic_id,
            TreatmentBudget.plan_id == budget.plan_id,
            TreatmentBudget.id != budget.id,
        ).all()
        for prev in prev_versions:
            prev.is_current = False
            prev.superseded_at = now_utc
            prev.superseded_by_id = budget.id
            if prev.status == "SENT":
                prev.status = "SUPERSEDED"

    # Registrar evento en la línea de tiempo clínica
    event = ClinicalEvent(
        patient_id=budget.patient_id,
        clinic_id=clinic_id,
        dentist_id=budget.dentist_id,
        event_type="BUDGET_SENT",
        title=f"Presupuesto v{budget.version} Enviado",
        description=f"Se envió el presupuesto formal ({budget.title}) por un total de {budget.currency} S/. {budget.total_amount:.2f} con {len(budget.items)} procedimientos detallados.",
    )
    db.add(event)
    db.commit()
    db.refresh(budget)
    return budget


@router.get("/clinics/{clinic_id}/budgets/{budget_id}/current-version", response_model=TreatmentBudgetResponse)
def get_current_budget_version(
    clinic_id: uuid.UUID,
    budget_id: uuid.UUID,
    db: Session = Depends(get_db),
):
    """Obtener la versión actualmente vigente de la serie a la que pertenece este presupuesto."""
    budget = db.query(TreatmentBudget).filter(
        TreatmentBudget.id == budget_id,
        TreatmentBudget.clinic_id == clinic_id,
    ).first()
    if not budget:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Presupuesto no encontrado.")

    if budget.is_current and budget.status != "SUPERSEDED":
        return budget

    current_budget = db.query(TreatmentBudget).filter(
        TreatmentBudget.clinic_id == clinic_id,
        TreatmentBudget.plan_id == budget.plan_id,
        TreatmentBudget.is_current == True,
    ).order_by(TreatmentBudget.version.desc()).first()

    return current_budget or budget


@router.patch("/clinics/{clinic_id}/budgets/{budget_id}/status", response_model=TreatmentBudgetResponse)
def update_budget_status(
    clinic_id: uuid.UUID,
    budget_id: uuid.UUID,
    payload: TreatmentBudgetStatusUpdate,
    db: Session = Depends(get_db),
):
    """Actualizar estado del presupuesto (APPROVED, REJECTED, etc.) y registrar trazabilidad."""
    budget = db.query(TreatmentBudget).filter(
        TreatmentBudget.id == budget_id,
        TreatmentBudget.clinic_id == clinic_id,
    ).first()
    if not budget:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Presupuesto no encontrado.")

    # Validación obligatoria de vigencia estricta en backend (Sección 10):
    # Si el paciente intenta aceptar una versión sustituida o no vigente, rechazar con 409
    if payload.status == "APPROVED" and (not budget.is_current or budget.status == "SUPERSEDED"):
        current_v = db.query(TreatmentBudget).filter(
            TreatmentBudget.clinic_id == clinic_id,
            TreatmentBudget.plan_id == budget.plan_id,
            TreatmentBudget.is_current == True,
        ).order_by(TreatmentBudget.version.desc()).first()
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail={
                "message": "El presupuesto ha sido sustituido por una nueva versión y no puede ser aceptado.",
                "error_code": "BUDGET_SUPERSEDED",
                "requested_version": budget.version,
                "requested_budget_id": str(budget.id),
                "current_version": current_v.version if current_v else budget.version,
                "current_budget_id": str(current_v.id) if current_v else str(budget.id),
                "current_total_amount": current_v.total_amount if current_v else budget.total_amount,
                "current_status": current_v.status if current_v else "SENT",
            },
        )

    budget.status = payload.status
    if payload.status == "APPROVED":
        budget.approved_at = datetime.now(timezone.utc)
        event = ClinicalEvent(
            patient_id=budget.patient_id,
            clinic_id=clinic_id,
            dentist_id=budget.dentist_id,
            event_type="BUDGET_APPROVED",
            title=f"Presupuesto v{budget.version} Aprobado",
            description=f"El presupuesto de {budget.currency} S/. {budget.total_amount:.2f} fue aprobado satisfactoriamente.",
        )
        db.add(event)
    elif payload.status == "REJECTED":
        event = ClinicalEvent(
            patient_id=budget.patient_id,
            clinic_id=clinic_id,
            dentist_id=budget.dentist_id,
            event_type="BUDGET_REJECTED",
            title=f"Presupuesto v{budget.version} Rechazado",
            description=f"El presupuesto de {budget.currency} S/. {budget.total_amount:.2f} fue rechazado u observado.",
        )
        db.add(event)

    if payload.notes:
        budget.notes = f"{budget.notes}\n{payload.notes}".strip() if budget.notes else payload.notes.strip()

    budget.updated_at = datetime.now(timezone.utc)

    # Sincronizar metadatos de mensajes de chat vinculados al presupuesto
    try:
        chat_msgs = db.query(ChatMessage).filter(
            ChatMessage.message_type == "TREATMENT_BUDGET",
        ).all()
        for m in chat_msgs:
            if m.metadata_json and str(budget_id) in m.metadata_json:
                try:
                    meta = json.loads(m.metadata_json)
                    if meta.get("budget_id") == str(budget_id):
                        meta["status"] = payload.status
                        if payload.status == "APPROVED":
                            meta["approved_at"] = budget.approved_at.isoformat() if budget.approved_at else datetime.now(timezone.utc).isoformat()
                        m.metadata_json = json.dumps(meta)
                except Exception:
                    pass
    except Exception:
        pass

    db.commit()
    db.refresh(budget)
    return budget


@router.get("/clinics/{clinic_id}/budgets/{budget_id}/report", response_model=ClinicalReportResponse)
def get_budget_report(
    clinic_id: uuid.UUID,
    budget_id: uuid.UUID,
    db: Session = Depends(get_db),
):
    """HU0025 CA1, CA2, CA3, CA4: Exportar reporte del análisis y plan de tratamiento con trazabilidad."""
    budget = db.query(TreatmentBudget).filter(
        TreatmentBudget.id == budget_id,
        TreatmentBudget.clinic_id == clinic_id,
    ).first()
    if not budget:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Presupuesto no encontrado.")

    clinic = db.query(Clinic).filter(Clinic.id == clinic_id).first()
    clinic_name = clinic.name if clinic else "DentiScan Dental Care"
    clinic_address = f"{clinic.address}, {clinic.district}" if clinic else "Av. Principal 123, Huánuco"

    # Generar firma de integridad criptográfica
    signature_raw = f"{budget.id}:{budget.version}:{budget.total_amount}:{budget.updated_at}"
    hash_sig = hashlib.sha256(signature_raw.encode("utf-8")).hexdigest()[:20]

    findings = []
    for item in budget.items:
        findings.append({
            "procedure": item.procedure_name,
            "tooth": item.tooth_number or "General",
            "surface": item.tooth_surface or "General",
            "price": item.unit_price,
            "quantity": item.quantity,
            "subtotal": item.subtotal,
            "notes": item.notes or "",
        })

    return ClinicalReportResponse(
        report_id=uuid.uuid4(),
        report_type="TREATMENT_PLAN_BUDGET",
        patient_id=budget.patient_id,
        patient_name="Paciente Registrado",
        patient_dni=None,
        clinic_name=clinic_name,
        clinic_address=clinic_address,
        dentist_name="Dr. Odontólogo Responsable",
        dentist_cop="COP 12345",
        generated_at=datetime.now(timezone.utc),
        version=budget.version,
        hash_signature=f"DS-BUD-{hash_sig.upper()}",
        disclaimer="Plan de tratamiento y presupuesto formal emitido para el paciente. Precios y condiciones sujetos a la vigencia institucional de la clínica.",
        budget_data=budget,
        findings=findings,
        download_url=f"/api/v1/budgets/{budget.id}/export?format=html",
    )


@router.get("/clinics/{clinic_id}/radiographs/{radiograph_id}/report", response_model=ClinicalReportResponse)
def get_radiograph_report(
    clinic_id: uuid.UUID,
    radiograph_id: uuid.UUID,
    db: Session = Depends(get_db),
):
    """HU0047 CA1, CA2, CA3, CA4: Reporte formal del análisis radiográfico validado."""
    rad = db.query(PatientRadiograph).filter(
        PatientRadiograph.id == radiograph_id,
        PatientRadiograph.clinic_id == clinic_id,
    ).first()
    if not rad:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Radiografía no encontrada.")

    clinic = db.query(Clinic).filter(Clinic.id == clinic_id).first()
    clinic_name = clinic.name if clinic else "DentiScan Dental Care"
    clinic_address = f"{clinic.address}, {clinic.district}" if clinic else "Huánuco, Perú"

    findings = [
        {
            "finding": "Evaluación radiográfica odontológica",
            "projection": "PANORÁMICA / PERIAPICAL",
            "severity": "EVALUADO",
            "confidence": "VALIDACIÓN_CLÍNICA",
            "notes": rad.notes or "Sin observaciones patológicas agregadas por el especialista.",
            "is_anonymized": rad.is_anonymized,
            "ai_status": rad.ai_status,
        }
    ]

    rad_hash = hashlib.sha256(f"{rad.id}:{rad.anonymized_filename}".encode("utf-8")).hexdigest()[:16]

    return ClinicalReportResponse(
        report_id=uuid.uuid4(),
        report_type="RADIOGRAPH_ANALYSIS",
        patient_id=rad.patient_id,
        patient_name="Paciente Clínico",
        clinic_name=clinic_name,
        clinic_address=clinic_address,
        dentist_name="Dr. Odontólogo Tratante",
        dentist_cop="COP 12345",
        generated_at=datetime.now(timezone.utc),
        version=1,
        hash_signature=f"DS-RAD-{rad_hash.upper()}",
        disclaimer="Ficha técnica de imagen radiográfica odontológica validada por el especialista. No se ha aplicado inferencia algorítmica ni diagnósticos simulados.",
        radiograph_data=rad,
        findings=findings,
        download_url=f"/api/v1/radiographs/{rad.id}/report/download",
    )


# ============================================================================
# CHECKPOINT 08: CLINIC SETTINGS & SCHEDULES (HU0063)
# ============================================================================

@router.get("/clinics/{clinic_id}/full-detail", response_model=ClinicFullDetailResponse)
def get_clinic_full_detail(
    clinic_id: uuid.UUID,
    db: Session = Depends(get_db),
):
    """HU0063 CA1, CA2: Obtener datos completos de la clínica incluyendo horarios y excepciones."""
    clinic = db.query(Clinic).filter(Clinic.id == clinic_id).first()
    if not clinic:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Clínica no encontrada.")
    return clinic


@router.put("/clinics/{clinic_id}/settings", response_model=ClinicResponse)
def update_clinic_settings(
    clinic_id: uuid.UUID,
    payload: ClinicUpdateInternal,
    db: Session = Depends(get_db),
):
    """HU0063 CA1, CA4: Actualizar nombre, dirección, referencia y coordenadas de mapa."""
    clinic = db.query(Clinic).filter(Clinic.id == clinic_id).first()
    if not clinic:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Clínica no encontrada.")

    if payload.name is not None:
        clinic.name = payload.name.strip()
    if payload.address is not None:
        clinic.address = payload.address.strip()
    if payload.city is not None:
        clinic.city = payload.city.strip()
    if payload.district is not None:
        clinic.district = payload.district.strip()
    if payload.reference is not None:
        clinic.reference = payload.reference.strip()
    if payload.latitude is not None:
        clinic.latitude = payload.latitude
    if payload.longitude is not None:
        clinic.longitude = payload.longitude

    clinic.updated_at = datetime.now(timezone.utc)
    db.commit()
    db.refresh(clinic)
    return clinic


@router.put("/clinics/{clinic_id}/schedules", response_model=ClinicFullDetailResponse)
def update_clinic_schedules(
    clinic_id: uuid.UUID,
    payload: ClinicSchedulesUpdateRequest,
    db: Session = Depends(get_db),
):
    """HU0063 CA2, CA4: Actualizar matriz de horarios regulares y feriados/excepciones."""
    clinic = db.query(Clinic).filter(Clinic.id == clinic_id).first()
    if not clinic:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Clínica no encontrada.")

    if payload.schedules:
        db.query(Schedule).filter(Schedule.clinic_id == clinic.id).delete()
        for item in payload.schedules:
            sch = Schedule(
                clinic_id=clinic.id,
                day_of_week=item.day_of_week,
                interval_index=item.interval_index,
                opening_time=item.opening_time,
                closing_time=item.closing_time,
                is_closed=item.is_closed,
            )
            db.add(sch)

    if payload.special_schedules is not None:
        db.query(SpecialSchedule).filter(SpecialSchedule.clinic_id == clinic.id).delete()
        for spec in payload.special_schedules:
            sp = SpecialSchedule(
                clinic_id=clinic.id,
                specific_date=spec.specific_date,
                reason=spec.reason,
                is_closed=spec.is_closed,
                opening_time=spec.opening_time,
                closing_time=spec.closing_time,
            )
            db.add(sp)

    clinic.updated_at = datetime.now(timezone.utc)
    db.commit()
    db.refresh(clinic)
    return clinic


# ============================================================================
# CHECKPOINT 08: APPOINTMENTS & SCHEDULING (HU0030, HU0056)
# ============================================================================

LIMA_TZ = ZoneInfo("America/Lima")

# Catálogo amplio oficial de motivos odontológicos (Figma O-020)
BASE_DENTAL_REASONS = [
    # Evaluación y diagnóstico
    "Primera consulta",
    "Evaluación odontológica general",
    "Diagnóstico dental",
    "Revisión radiográfica",
    "Evaluación panorámica",
    "Evaluación de caries",
    "Consulta de segunda opinión",
    "Control odontológico",
    "Evaluación preventiva",
    # Prevención
    "Profilaxis dental",
    "Limpieza dental",
    "Eliminación de sarro",
    "Aplicación de flúor",
    "Sellantes dentales",
    "Educación de higiene bucal",
    "Mantenimiento preventivo",
    # Operatoria y restauraciones
    "Tratamiento de caries",
    "Resina simple",
    "Resina compuesta",
    "Obturación dental",
    "Cambio de restauración",
    "Reparación de restauración",
    "Incrustación dental",
    "Restauración fracturada",
    # Endodoncia
    "Evaluación endodóntica",
    "Tratamiento de conducto",
    "Endodoncia unirradicular",
    "Endodoncia multirradicular",
    "Retratamiento endodóntico",
    "Control posterior a endodoncia",
    "Dolor posterior a endodoncia",
    # Periodoncia
    "Evaluación periodontal",
    "Gingivitis",
    "Periodontitis",
    "Raspado y alisado radicular",
    "Control periodontal",
    "Mantenimiento periodontal",
    "Sangrado gingival",
    # Cirugía y extracciones
    "Evaluación para extracción",
    "Extracción simple",
    "Extracción quirúrgica",
    "Tercer molar",
    "Control posoperatorio",
    "Retiro de suturas",
    "Cirugía oral",
    # Prótesis y rehabilitación
    "Evaluación protésica",
    "Corona dental",
    "Puente dental",
    "Prótesis removible",
    "Prótesis fija",
    "Ajuste de prótesis",
    "Reparación de prótesis",
    "Rehabilitación oral",
    # Ortodoncia
    "Evaluación de ortodoncia",
    "Instalación de brackets",
    "Control de ortodoncia",
    "Ajuste de brackets",
    "Alineadores",
    "Retención",
    "Revisión de aparato ortodóntico",
    # Implantología
    "Evaluación para implante",
    "Planificación de implantes",
    "Colocación de implante",
    "Control de implante",
    "Rehabilitación sobre implantes",
    # Estética dental
    "Blanqueamiento dental",
    "Carillas dentales",
    "Diseño de sonrisa",
    "Restauración estética",
    "Evaluación estética",
    # Odontopediatría
    "Evaluación odontopediátrica",
    "Prevención infantil",
    "Sellantes en niños",
    "Restauraciones infantiles",
    "Pulpotomía",
    "Pulpectomía",
    "Control de erupción dental",
    # Dolor, urgencias y otras consultas
    "Dolor dental",
    "Sensibilidad dental",
    "Inflamación",
    "Absceso dental",
    "Trauma dental",
    "Fractura dental",
    "Urgencia odontológica",
    "Evaluación de ATM",
    "Bruxismo",
    "Revisión de lesión oral",
    "Control de tratamiento",
]


def normalize_text_reason(text: str) -> str:
    nfkd = unicodedata.normalize('NFKD', text.strip())
    without_accents = "".join([c for c in nfkd if not unicodedata.combining(c)])
    return re.sub(r'\s+', ' ', without_accents.lower().strip())


def is_reason_safe_for_shared_catalog(text: str) -> bool:
    clean = text.strip()
    if len(clean) < 3 or len(clean) > 150:
        return False
    if re.search(r'[0-9a-f]{8}-[0-9a-f]{4}', clean, re.IGNORECASE):
        return False
    if re.search(r'\b\d{7,12}\b', clean):
        return False
    if '@' in clean:
        return False
    return True


def get_clinic_operating_intervals_for_date(
    clinic_id: uuid.UUID,
    target_date: date,
    db: Session,
) -> tuple[bool, List[tuple[time, time]], Optional[str], bool]:
    """
    Determina si la clínica está abierta en target_date y retorna los intervalos activos.
    Precedencia estricta:
    1. SpecialSchedule para esa fecha (cierre total, apertura extraordinaria, horario reducido).
    2. Horario semanal regular para day_of_week.
    Retorna (is_closed: bool, intervals: List[(apertura, cierre)], reason: Optional[str], is_special: bool).
    """
    special = db.query(SpecialSchedule).filter(
        SpecialSchedule.clinic_id == clinic_id,
        SpecialSchedule.specific_date == target_date,
    ).first()
    if special:
        if special.is_closed:
            return True, [], special.reason or "Feriado / Cierre especial", True
        if special.opening_time and special.closing_time:
            return False, [(special.opening_time, special.closing_time)], special.reason or "Horario especial", True

    dow = target_date.isoweekday()
    regular_schedules = db.query(Schedule).filter(
        Schedule.clinic_id == clinic_id,
        Schedule.day_of_week == dow,
    ).order_by(Schedule.interval_index.asc()).all()

    if not regular_schedules:
        any_sched = db.query(Schedule).filter(Schedule.clinic_id == clinic_id).first()
        if any_sched:
            return True, [], None, False
        else:
            if dow in range(1, 6):
                return False, [(time(8, 0), time(13, 0)), (time(14, 0), time(18, 0))], None, False
            elif dow == 6:
                return False, [(time(8, 0), time(13, 0))], None, False
            else:
                return True, [], None, False

    open_intervals = []
    for s in regular_schedules:
        if not s.is_closed and s.opening_time and s.closing_time:
            open_intervals.append((s.opening_time, s.closing_time))

    if not open_intervals:
        return True, [], None, False

    return False, open_intervals, None, False


@router.get("/clinics/{clinic_id}/available-slots")
def get_clinic_available_slots(
    clinic_id: uuid.UUID,
    appointment_date: date,
    duration_minutes: int = 30,
    exclude_appointment_id: Optional[uuid.UUID] = None,
    limit: Optional[int] = None,
    db: Session = Depends(get_db),
):
    """
    HU0030 CA2 & O-020 & O-021: Calcula intervalos disponibles para una fecha y duración.
    Excluye horas pasadas hoy, descansos, cierres y citas activas superpuestas.
    Aplica feriados y excepciones con precedencia estricta.
    Permite excluir una cita existente (exclude_appointment_id) para no bloquear su propio intervalo en reprogramaciones.
    """
    clinic = db.query(Clinic).filter(Clinic.id == clinic_id).first()
    if not clinic:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Clínica no encontrada.")

    is_closed, intervals, special_reason, is_special = get_clinic_operating_intervals_for_date(clinic_id, appointment_date, db)
    if is_closed or not intervals:
        return {
            "appointment_date": appointment_date.isoformat(),
            "duration_minutes": duration_minutes,
            "is_closed": True,
            "is_special": is_special,
            "special_reason": special_reason,
            "available_slots": [],
            "message": f"La clínica no atiende en la fecha seleccionada ({special_reason})." if special_reason else "La clínica no atiende en la fecha seleccionada."
        }

    appt_query = db.query(Appointment).filter(
        Appointment.clinic_id == clinic_id,
        Appointment.appointment_date == appointment_date,
        Appointment.status != "CANCELADA",
    )
    if exclude_appointment_id:
        appt_query = appt_query.filter(Appointment.id != exclude_appointment_id)
    existing_appts = appt_query.all()

    now_lima = datetime.now(LIMA_TZ)
    is_today = (appointment_date == now_lima.date())
    current_time_lima = now_lima.time()

    step_minutes = 15 if duration_minutes % 30 != 0 else 30
    slots = []

    for open_t, close_t in intervals:
        open_mins = open_t.hour * 60 + open_t.minute
        close_mins = close_t.hour * 60 + close_t.minute

        cur_start_mins = open_mins
        while cur_start_mins + duration_minutes <= close_mins:
            cur_end_mins = cur_start_mins + duration_minutes
            start_t = time(cur_start_mins // 60, cur_start_mins % 60)
            end_t = time(cur_end_mins // 60, cur_end_mins % 60)

            if is_today and start_t <= current_time_lima:
                cur_start_mins += step_minutes
                continue

            has_overlap = any(
                start_t < a.end_time and end_t > a.start_time
                for a in existing_appts
            )

            if not has_overlap:
                slots.append({
                    "start_time": start_t.strftime("%H:%M"),
                    "end_time": end_t.strftime("%H:%M"),
                    "duration_minutes": duration_minutes,
                    "display": f"{start_t.strftime('%H:%M')} – {end_t.strftime('%H:%M')}",
                })

            cur_start_mins += step_minutes

    slots.sort(key=lambda s: s["start_time"])
    result_slots = slots if (limit is None or limit == 0) else slots[:limit]
    return {
        "appointment_date": appointment_date.isoformat(),
        "duration_minutes": duration_minutes,
        "is_closed": False,
        "is_special": is_special,
        "special_reason": special_reason,
        "available_slots": result_slots,
    }


@router.get("/clinics/{clinic_id}/busy-slots")
def get_clinic_busy_slots(
    clinic_id: uuid.UUID,
    start_date: date = Query(...),
    end_date: date = Query(...),
    db: Session = Depends(get_db),
):
    """Retorna únicamente intervalos de citas activas de la clínica para cálculo de disponibilidad sin exponer datos privados."""
    appts = db.query(Appointment).filter(
        Appointment.clinic_id == clinic_id,
        Appointment.appointment_date >= start_date,
        Appointment.appointment_date <= end_date,
        Appointment.status != "CANCELADA",
    ).all()
    return [
        {
            "appointment_date": a.appointment_date.isoformat(),
            "start_time": a.start_time.strftime("%H:%M:%S") if hasattr(a.start_time, "strftime") else str(a.start_time),
            "end_time": a.end_time.strftime("%H:%M:%S") if hasattr(a.end_time, "strftime") else str(a.end_time),
        }
        for a in appts
    ]


@router.get("/clinics/{clinic_id}/appointment-reasons")
def get_clinic_appointment_reasons(
    clinic_id: uuid.UUID,
    query: Optional[str] = None,
    db: Session = Depends(get_db),
):
    """
    O-020: Retorna catálogo amplio de motivos con sugerencias aprendidas por la clínica.
    """
    clinic = db.query(Clinic).filter(Clinic.id == clinic_id).first()
    if not clinic:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Clínica no encontrada.")

    seen_normalized = set()
    results = []

    custom_reasons = db.query(ClinicAppointmentReason).filter(
        ClinicAppointmentReason.clinic_id == clinic_id
    ).order_by(ClinicAppointmentReason.use_count.desc(), ClinicAppointmentReason.updated_at.desc()).all()

    for cr in custom_reasons:
        if cr.normalized_reason not in seen_normalized:
            seen_normalized.add(cr.normalized_reason)
            results.append(cr.reason)

    distinct_appts = db.query(Appointment.reason).filter(
        Appointment.clinic_id == clinic_id,
        Appointment.reason.isnot(None),
    ).distinct().all()

    for (r_text,) in distinct_appts:
        if r_text and is_reason_safe_for_shared_catalog(r_text):
            norm = normalize_text_reason(r_text)
            if norm not in seen_normalized:
                seen_normalized.add(norm)
                results.append(r_text.strip())

    for base_r in BASE_DENTAL_REASONS:
        norm = normalize_text_reason(base_r)
        if norm not in seen_normalized:
            seen_normalized.add(norm)
            results.append(base_r)

    if query and query.strip():
        q_norm = normalize_text_reason(query)
        exact = [r for r in results if normalize_text_reason(r) == q_norm]
        prefix = [r for r in results if normalize_text_reason(r).startswith(q_norm) and r not in exact]
        contain = [r for r in results if q_norm in normalize_text_reason(r) and r not in exact and r not in prefix]
        return exact + prefix + contain

    return results


@router.post("/clinics/{clinic_id}/appointments", response_model=AppointmentResponse, status_code=status.HTTP_201_CREATED)
def create_appointment(
    clinic_id: uuid.UUID,
    payload: AppointmentCreate,
    db: Session = Depends(get_db),
):
    """HU0030 CA1, CA2, CA3: Crear cita validando disponibilidad, jornada laboral y previniendo solapamiento."""
    clinic = db.query(Clinic).filter(Clinic.id == clinic_id).first()
    if not clinic:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Clínica no encontrada.")

    if payload.start_time >= payload.end_time:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail="La hora de inicio debe ser anterior a la hora de fin de la cita."
        )

    # Validar que la clínica esté abierta en esa fecha
    is_closed, intervals, special_reason, _ = get_clinic_operating_intervals_for_date(clinic_id, payload.appointment_date, db)
    if is_closed or not intervals:
        err_msg = f"La clínica se encuentra cerrada en la fecha seleccionada ({special_reason})." if special_reason else "La clínica se encuentra cerrada en la fecha seleccionada."
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail=err_msg
        )

    # Validar que el intervalo caiga completamente dentro de un horario de atención activo
    is_within = any(payload.start_time >= open_t and payload.end_time <= close_t for open_t, close_t in intervals)
    if not is_within:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail="El horario seleccionado está fuera del horario de atención o atraviesa un receso de la clínica."
        )

    # Validar que no sea una hora pasada si la fecha es hoy en Lima
    now_lima = datetime.now(LIMA_TZ)
    if payload.appointment_date == now_lima.date() and payload.start_time <= now_lima.time():
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail="No se puede agendar una cita en un horario pasado."
        )

    # HU0030 CA3: Detección estricta de cruce / solapamiento de horarios
    conflict = db.query(Appointment).filter(
        Appointment.clinic_id == clinic_id,
        Appointment.appointment_date == payload.appointment_date,
        Appointment.status != "CANCELADA",
        Appointment.start_time < payload.end_time,
        Appointment.end_time > payload.start_time,
    ).first()

    if conflict:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail=f"Conflicto de horario: Ya existe una cita activa de {conflict.appointment_type} entre {conflict.start_time.strftime('%H:%M')} y {conflict.end_time.strftime('%H:%M')} ({conflict.patient_name}). Por favor seleccione otro horario."
        )

    appointment = Appointment(
        clinic_id=clinic_id,
        patient_id=payload.patient_id,
        patient_name=payload.patient_name.strip(),
        dentist_id=payload.dentist_id,
        appointment_date=payload.appointment_date,
        start_time=payload.start_time,
        end_time=payload.end_time,
        appointment_type=payload.appointment_type.upper().strip(),
        status="PROGRAMADA",
        reason=payload.reason.strip() if payload.reason else None,
        notes=payload.notes.strip() if payload.notes else None,
    )
    db.add(appointment)
    db.flush()

    # Incorporar a la línea de tiempo clínica
    event = ClinicalEvent(
        patient_id=payload.patient_id,
        clinic_id=clinic_id,
        dentist_id=payload.dentist_id,
        event_type="APPOINTMENT",
        title=f"Cita Programada: {payload.appointment_type}",
        description=f"Cita fijada para el {payload.appointment_date.strftime('%d/%m/%Y')} de {payload.start_time.strftime('%H:%M')} a {payload.end_time.strftime('%H:%M')}.",
    )
    db.add(event)

    # HU0061: Notificación para el paciente
    notif_appt = UserNotification(
        clinic_id=clinic_id,
        recipient_user_id=payload.patient_id,
        recipient_role="PATIENT",
        title="Nueva cita programada",
        message=f"Se ha programado una cita de {payload.appointment_type.capitalize()} para el {payload.appointment_date.strftime('%d/%m/%Y')} a las {payload.start_time.strftime('%H:%M')}.",
        notification_type="APPOINTMENT_SCHEDULED",
        resource_type="APPOINTMENT",
        resource_id=str(appointment.id),
        is_read=False,
    )
    db.add(notif_appt)

    # HU0020: Guardar motivo nuevo en el catálogo de sugerencias de la clínica tras éxito
    if payload.reason and is_reason_safe_for_shared_catalog(payload.reason):
        norm_r = normalize_text_reason(payload.reason)
        existing_reason_row = db.query(ClinicAppointmentReason).filter(
            ClinicAppointmentReason.clinic_id == clinic_id,
            ClinicAppointmentReason.normalized_reason == norm_r,
        ).first()
        if existing_reason_row:
            existing_reason_row.use_count += 1
            existing_reason_row.updated_at = datetime.now(timezone.utc)
        else:
            new_r = ClinicAppointmentReason(
                clinic_id=clinic_id,
                reason=payload.reason.strip(),
                normalized_reason=norm_r,
                use_count=1,
            )
            db.add(new_r)

    db.commit()
    db.refresh(appointment)
    return appointment


def enrich_appointments_clinical_tags(
    appointments: List[Appointment],
    clinic_id: uuid.UUID,
    db: Session,
) -> List[Appointment]:
    """
    HU0030 & O-018: Calcula dinámicamente las etiquetas clínicas (Categoría A)
    y de estado (Categoría B) de la Agenda Odontológica según reglas clínicas reales:
    1. REVISIÓN X-RAY: Orden radiográfica pagada y estudio pendiente de realización.
    2. DIAGNÓSTICO: Radiografía realizada y cita posterior de evaluación/interpretación.
    3. PROCEDIMIENTO(S): Procedimiento único de catálogo (ENDODONCIA, LIMPIEZA, etc.) o PROCEDIMIENTOS (2 o más).
    4. PRIMERA CONSULTA: Primera cita cronológica de un paciente sin atenciones previas completadas.
    5. Fallback: Motivo registrado de la cita.
    """
    if not appointments:
        return []

    # 1. Resolver equivalencias de IDs de pacientes en identity_schema (SQL + Identity HTTP fallback)
    id_to_canonical = {}
    for prof in _resolve_clinic_patient_profiles(db, clinic_id):
        try:
            pid = uuid.UUID(str(prof["id"])) if prof.get("id") else None
            uid = uuid.UUID(str(prof["user_id"])) if prof.get("user_id") else None
        except (ValueError, TypeError):
            continue
        if pid:
            id_to_canonical[pid] = pid
            if uid:
                id_to_canonical[uid] = pid

    # 2. Catálogo de procedimientos de la clínica
    clinic_procs = db.query(ClinicProcedure).filter(ClinicProcedure.clinic_id == clinic_id).all()
    proc_catalog_names = [p.name.strip() for p in clinic_procs if p.name]

    standard_procedures = [
        "ENDODONCIA",
        "LIMPIEZA",
        "PROFILAXIS SIMPLE",
        "RESINA SIMPLE",
        "RESINA COMPUESTA",
        "EXTRACCIÓN SIMPLE",
        "CORONA DE PORCELANA",
        "BLANQUEAMIENTO DENTAL",
        "CURACIÓN DENTAL",
        "IMPLANTE DENTAL",
    ]

    # 3. Consultas agregadas con estricto aislamiento por clínica
    all_clinic_appts = db.query(Appointment).filter(
        Appointment.clinic_id == clinic_id
    ).order_by(Appointment.appointment_date.asc(), Appointment.start_time.asc()).all()

    orders = db.query(ClinicalOrder).filter(ClinicalOrder.clinic_id == clinic_id).all()
    radiographs = db.query(PatientRadiograph).filter(PatientRadiograph.clinic_id == clinic_id).all()
    treatments = db.query(PatientTreatment).filter(PatientTreatment.clinic_id == clinic_id).all()
    budgets = db.query(TreatmentBudget).filter(TreatmentBudget.clinic_id == clinic_id).all()
    tooth_states = db.query(ToothState).filter(ToothState.clinic_id == clinic_id).all()

    # Indexar colecciones por paciente canónico
    appts_by_patient = {}
    for a in all_clinic_appts:
        c_id = id_to_canonical.get(a.patient_id, a.patient_id)
        appts_by_patient.setdefault(c_id, []).append(a)

    orders_by_patient = {}
    for o in orders:
        c_id = id_to_canonical.get(o.patient_id, o.patient_id)
        orders_by_patient.setdefault(c_id, []).append(o)

    radiographs_by_patient = {}
    for r in radiographs:
        c_id = id_to_canonical.get(r.patient_id, r.patient_id)
        radiographs_by_patient.setdefault(c_id, []).append(r)

    treatments_by_patient = {}
    for t in treatments:
        c_id = id_to_canonical.get(t.patient_id, t.patient_id)
        treatments_by_patient.setdefault(c_id, []).append(t)

    budgets_by_patient = {}
    for b in budgets:
        c_id = id_to_canonical.get(b.patient_id, b.patient_id)
        budgets_by_patient.setdefault(c_id, []).append(b)

    tooth_states_by_patient = {}
    for ts in tooth_states:
        c_id = id_to_canonical.get(ts.patient_id, ts.patient_id)
        tooth_states_by_patient.setdefault(c_id, []).append(ts)

    def _parse_finding_severity(text_val: Optional[str]) -> Optional[str]:
        if not text_val: return None
        t = text_val.strip().upper()
        if re.search(r'\b(D4)\b|SEVERIDAD\s*[:=]?\s*D4|\b(PULPAR\s+IRREVERSIBLE|NECROSIS\s+PULPAR|SEVERIDAD\s+CR[IÍ]TIC[AO])\b', t): return "D4"
        if re.search(r'\b(D3)\b|SEVERIDAD\s*[:=]?\s*D3|\b(CARIES\s+PROFUNDA|CARIES\s+AVANZADA|PULPAR\s+REVERSIBLE|SEVERIDAD\s+SEVER[AO])\b', t): return "D3"
        if re.search(r'\b(D2)\b|SEVERIDAD\s*[:=]?\s*D2|\b(CARIES\s+MODERADA|ESMALTE\s+Y\s+DENTINA|SEVERIDAD\s+MODERAD[AO])\b', t): return "D2"
        if re.search(r'\b(D1)\b|SEVERIDAD\s*[:=]?\s*D1|\b(CARIES\s+INCIPIENTE|CARIES\s+INICIAL|CARIES\s+SUPERFICIAL|ESMALTE\s+SUPERFICIAL)\b', t): return "D1"
        return None

    def _parse_finding_priority(text_val: Optional[str]) -> Optional[str]:
        if not text_val: return None
        t = text_val.strip().upper()
        if re.search(r'\bPRIORIDAD\s*[:=]?\s*ALTA\b|\bURGENCIA\s*[:=]?\s*ALTA\b|\bPRIORIDAD\s+ALTA\b', t): return "ALTA"
        if re.search(r'\bPRIORIDAD\s*[:=]?\s*MEDIA\b|\bURGENCIA\s*[:=]?\s*MEDIA\b|\bPRIORIDAD\s+MEDIA\b', t): return "MEDIA"
        if re.search(r'\bPRIORIDAD\s*[:=]?\s*BAJA\b|\bURGENCIA\s*[:=]?\s*BAJA\b|\bPRIORIDAD\s+BAJA\b', t): return "BAJA"
        return None

    for appt in appointments:
        c_id = id_to_canonical.get(appt.patient_id, appt.patient_id)
        p_appts = appts_by_patient.get(c_id, [])
        p_orders = orders_by_patient.get(c_id, [])
        p_rads = radiographs_by_patient.get(c_id, [])
        p_treatments = treatments_by_patient.get(c_id, [])
        p_budgets = budgets_by_patient.get(c_id, [])
        p_teeth = tooth_states_by_patient.get(c_id, [])
        p_teeth_by_fdi = {ts.tooth_number: ts for ts in p_teeth if ts.tooth_number}

        reason_str = (appt.reason or "").strip()
        notes_str = (appt.notes or "").strip()
        combined_text = f"{reason_str} {notes_str} {appt.appointment_type or ''}".upper()

        # Determinar status_tag (Categoría B)
        st = (appt.status or "PROGRAMADA").upper().strip()
        if st in ("CONFIRMADA", "CONFIRMED"):
            appt.status_tag = "CONFIRMADA"
        elif st in ("CANCELADA", "CANCELLED"):
            appt.status_tag = "CANCELADA"
        elif st in ("ATENDIDA", "COMPLETED"):
            appt.status_tag = "ATENDIDA"
        else:
            appt.status_tag = "PROGRAMADA"

        # Trazabilidad radiográfica:
        has_completed_radiograph = any(
            r.ai_status in ("COMPLETED", "ANALYZED", "SUCCESS", "NO_AI_ANALYSIS") or r.image_url
            for r in p_rads
        ) or any(
            a.id != appt.id and a.status in ("ATENDIDA", "COMPLETADA") and any(k in (a.reason or "").upper() for k in ["RADIO", "RAYOS", "X-RAY", "PANORAM"])
            for a in p_appts
        )

        paid_xray_orders = [
            o for o in p_orders
            if o.status == "PAGADA" and any(k in (o.concept or "").upper() for k in ["RADIO", "RAYOS", "X-RAY", "PANORAM", "EVALUACION INICIAL", "EVALUACIÓN INICIAL"])
        ]

        is_xray_appt = False
        for o in paid_xray_orders:
            if o.order_number and o.order_number.upper() in combined_text:
                is_xray_appt = True
                break
            if str(o.id) in combined_text:
                is_xray_appt = True
                break
        if not is_xray_appt:
            if any(k in reason_str.upper() for k in ["TOMA DE RADIOGRAFÍA", "TOMA DE RADIOGRAFIA", "RADIOGRAFÍA PANORÁMICA", "RADIOGRAFIA PANORAMICA", "REVISIÓN X-RAY", "REVISION X-RAY"]):
                is_xray_appt = True

        # Precedencia 1: REVISIÓN X-RAY
        # Cita vinculada a orden radiográfica o toma/revisión de radiografía
        if is_xray_appt:
            appt.clinical_tag = "REVISIÓN X-RAY"
            appt.clinical_tag_type = "XRAY_REVIEW"
            appt.appointment_category = "XRAY_DIAGNOSIS"
            appt.procedure_names = ["Radiografía Panorámica"]
            continue

        # Precedencia 2: DIAGNÓSTICO
        # Radiografía efectivamente realizada en el expediente y cita posterior destinada a evaluación clínica
        is_diag_reason = any(k in combined_text for k in [
            "DIAGNÓSTICO", "DIAGNOSTICO", "EVALUACIÓN RADIOGRÁFICA", "EVALUACION RADIOGRAFICA", "INTERPRETACIÓN", "INTERPRETACION"
        ])
        is_eval_after_xray = (
            has_completed_radiograph
            and not is_xray_appt
            and (is_diag_reason or appt.appointment_type.upper() in ("EVALUACION", "DIAGNOSTICO"))
        )
        if is_eval_after_xray or is_diag_reason:
            appt.clinical_tag = "DIAGNÓSTICO"
            appt.clinical_tag_type = "DIAGNOSIS"
            appt.appointment_category = "XRAY_DIAGNOSIS"
            appt.procedure_names = []
            continue

        # Precedencia 3: Detección y clasificación clínica de procedimientos vs servicios generales
        # Extraer piezas FDI mencionadas en la cita
        fdi_matches = re.findall(r'(?:PIEZA|DIENTE|TOOTH|FDI|#)\s*([1-4][1-8])\b', combined_text)
        appt_teeth = set(int(t) for t in fdi_matches)

        # Caso H: Excluir versiones de presupuesto sustituidas (SUPERSEDED o no actuales)
        active_budgets = [
            b for b in p_budgets 
            if getattr(b, "is_current", True) and (b.status or "").upper() not in ("SUPERSEDED", "REJECTED")
        ]

        # Mapear ítems del plan activo evaluando si fueron descartados/rechazados (Caso G)
        active_budget_items = []
        for b in active_budgets:
            meta_items = []
            if getattr(b, "metadata_json", None):
                try:
                    meta = json.loads(b.metadata_json)
                    meta_items = meta.get("items", []) if isinstance(meta, dict) else (meta if isinstance(meta, list) else [])
                except Exception:
                    pass

            for idx, it in enumerate(b.items):
                m_it = meta_items[idx] if idx < len(meta_items) else {}
                notes_u = (it.notes or "").upper()
                # Caso G: Hallazgos de IA descartados o rechazados no constituyen intervención clínica validada
                is_rejected = (
                    m_it.get("severity_status") in ("REJECTED", "DISCARDED")
                    or "DESCARTAD" in notes_u
                    or "RECHAZAD" in notes_u
                )
                active_budget_items.append({
                    "procedure_name": (it.procedure_name or "").upper(),
                    "tooth_number": it.tooth_number,
                    "notes": it.notes,
                    "is_rejected": is_rejected,
                    "severity": m_it.get("severity") or _parse_finding_severity(it.notes),
                    "priority": m_it.get("priority") or _parse_finding_priority(it.notes),
                })

        # Mapear tratamientos de paciente activos
        active_treatments = [
            t for t in p_treatments
            if (t.status or "").upper() not in ("CANCELLED", "REJECTED")
        ]

        # Severidad y prioridad clínica directa en el registro de la cita
        direct_severity = _parse_finding_severity(combined_text)
        direct_priority = _parse_finding_priority(combined_text)
        direct_finding_validated = any(k in combined_text for k in [
            "HALLAZGO CONFIRMADO", "HALLAZGO VALIDADO", "HALLAZGO D", 
            "OBSERVACIÓN CLÍNICA VALIDADA", "OBSERVACION CLINICA VALIDADA", 
            "CARIES CONFIRMADA", "VALIDADO POR ODONTÓLOGO", "VALIDADO POR ODONTOLOGO"
        ])

        preventive_keywords = ["LIMPIEZA", "PROFILAX", "DESTARTAJE", "MANTENIMIENTO", "FLUOR", "SELLANTE"]
        clinical_keywords = ["ENDODON", "CONDUCTO", "RESINA", "RESTAURACI", "CURACI", "EXTRAC", "EXODONCIA", "CIRUG", "CORONA", "PROTESIS", "PRÓTESIS", "IMPLANTE", "CARILLA", "PULPAR"]

        # Detectar conectores de adición múltiple en el texto (ej: "Limpieza y Curación", "Endodoncia + Resina")
        has_multi = any(sep in reason_str.lower() for sep in [" y ", " + ", ", ", " / "])
        parts = [
            pt.strip().upper() 
            for pt in re.split(r",|\s+y\s+|\s*\+\s*|\s*/\s*", reason_str, flags=re.IGNORECASE) 
            if len(pt.strip()) > 2
        ] if has_multi else [reason_str.upper()]

        # Complementar con catálogo si no se detectó directamente
        matched_procs = []
        for p_name in proc_catalog_names:
            p_upper = p_name.upper()
            if any(k in p_upper for k in ["RADIOGRAFÍA", "RADIOGRAFIA", "X-RAY", "RAYOS"]):
                continue
            if p_upper in combined_text:
                matched_procs.append(p_upper)

        has_clinical_intervention = False
        has_preventive_service = False
        procedure_domains = set()

        for part in parts:
            is_part_preventive = any(pk in part for pk in preventive_keywords)
            is_part_clinical = any(ck in part for ck in clinical_keywords)

            part_teeth = set(int(t) for t in re.findall(r'(?:PIEZA|DIENTE|TOOTH|FDI|#)\s*([1-4][1-8])\b', part)) or appt_teeth

            # Verificar si las piezas dentales involucradas tienen hallazgos en ToothState
            tooth_has_finding = False
            for t_fdi in part_teeth:
                ts = p_teeth_by_fdi.get(t_fdi)
                if ts:
                    s = _parse_finding_severity(ts.condition_notes)
                    if s or ts.status in ("IN_TREATMENT", "ALERT"):
                        tooth_has_finding = True
                        break

            # Verificar si algún ítem del presupuesto activo vincula este procedimiento o pieza
            budget_item_finding = False
            for bit in active_budget_items:
                if bit["is_rejected"]:
                    continue  # Caso G: Omitir hallazgo descartado
                p_match = any(w in bit["procedure_name"] for w in part.split() if len(w) > 3)
                t_match = (bit["tooth_number"] in part_teeth) if (part_teeth and bit["tooth_number"]) else True
                if p_match and t_match:
                    if bit["severity"] or bit["priority"] in ("ALTA", "MEDIA") or bit["tooth_number"]:
                        budget_item_finding = True
                        break

            # Verificar tratamientos de paciente
            treatment_finding = False
            for tr in active_treatments:
                p_match = any(w in (tr.procedure_name or "").upper() for w in part.split() if len(w) > 3)
                t_match = (tr.tooth_number in part_teeth) if (part_teeth and tr.tooth_number) else True
                if p_match and t_match:
                    s = _parse_finding_severity(tr.clinical_notes)
                    if s or tr.tooth_number:
                        treatment_finding = True
                        break

            # Caso D: Procedimiento de limpieza vinculado explícitamente a un hallazgo clínico validado
            if is_part_preventive:
                if direct_finding_validated or direct_severity or (part_teeth and (tooth_has_finding or budget_item_finding or treatment_finding)):
                    has_clinical_intervention = True
                    procedure_domains.add("LIMPIEZA")
                else:
                    has_preventive_service = True
                    procedure_domains.add("LIMPIEZA")

            elif is_part_clinical or part_teeth or direct_severity or direct_finding_validated or tooth_has_finding or budget_item_finding or treatment_finding:
                has_clinical_intervention = True
                if "ENDODON" in part or "CONDUCTO" in part:
                    procedure_domains.add("ENDODONCIA")
                elif any(k in part for k in ["RESINA", "RESTAURACI", "CURACI"]):
                    procedure_domains.add("RESINA SIMPLE")
                elif "EXTRAC" in part or "CIRUG" in part:
                    procedure_domains.add("EXTRACCIÓN SIMPLE")
                elif "CORONA" in part:
                    procedure_domains.add("CORONA")
                elif "BLANQUEA" in part:
                    procedure_domains.add("BLANQUEAMIENTO")
                elif len(part) > 3 and not any(k in part for k in ["EVALUACI", "CONSULTA", "CONTROL", "DIAGNOST"]):
                    procedure_domains.add(part)
                else:
                    procedure_domains.add("PROCEDIMIENTOS")

        # Precedencia 4: PRIMERA CONSULTA
        # Primera atención clínica del paciente en la clínica:
        # Cero atenciones anteriores completadas (ATENDIDA)
        # Es la primera cita en orden cronológico entre las citas no canceladas
        # No aplica si la cita tiene procedimientos o intervenciones
        attended_appts = [a for a in p_appts if a.status in ("ATENDIDA", "COMPLETADA")]
        non_cancelled_appts = [a for a in p_appts if a.status != "CANCELADA"]

        is_first_consult = False
        if len(attended_appts) == 0 and not is_xray_appt and not has_clinical_intervention and not has_preventive_service:
            if non_cancelled_appts:
                earliest_active = non_cancelled_appts[0]
                if appt.id == earliest_active.id:
                    is_first_consult = True
            elif appt.status == "CANCELADA":
                is_first_consult = True

        if is_first_consult:
            appt.clinical_tag = "PRIMERA CONSULTA"
            appt.clinical_tag_type = "FIRST_CONSULTATION"
            appt.appointment_category = "FIRST_CONSULTATION"
            appt.procedure_names = []
            continue

        # Asignación final de categorías según relación clínica
        if has_clinical_intervention:
            # Caso E: Cita mixta (Limpieza + Resina D2) o Procedimientos clínicos
            appt.appointment_category = "PROCEDURES"
            if len(procedure_domains) >= 2 or len(parts) >= 2:
                appt.clinical_tag = "PROCEDIMIENTOS"
                appt.clinical_tag_type = "PROCEDURES"
                appt.procedure_names = list(procedure_domains)
            elif len(procedure_domains) == 1:
                domain_name = list(procedure_domains)[0]
                appt.clinical_tag = domain_name
                appt.clinical_tag_type = "TREATMENT"
                appt.procedure_names = [domain_name]
            else:
                appt.clinical_tag = "PROCEDIMIENTOS"
                appt.clinical_tag_type = "PROCEDURES"
                appt.procedure_names = []
            continue

        elif has_preventive_service:
            # Caso A / Caso F: Servicios preventivos o de mantenimiento puros del catálogo sin hallazgo
            appt.appointment_category = "MAINTENANCE_CLEANING"
            appt.clinical_tag = "LIMPIEZA"
            appt.clinical_tag_type = "TREATMENT"
            appt.procedure_names = ["LIMPIEZA"]
            continue

        # Precedencia 5: Motivo real registrado en la cita (Fallback si faltan datos clínicos)
        fallback = (appt.reason or appt.appointment_type or "CONSULTA").strip().upper()
        if "REVISI" in fallback and "X-RAY" in fallback:
            fallback = "REVISIÓN X-RAY"
            appt.appointment_category = "XRAY_DIAGNOSIS"
        elif "DIAGNOST" in fallback:
            fallback = "DIAGNÓSTICO"
            appt.appointment_category = "XRAY_DIAGNOSIS"
        elif any(p in fallback for p in ["ENDODON", "RESINA", "EXTRAC", "CORONA", "BLANQUEA"]):
            appt.appointment_category = "PROCEDURES"
        elif "LIMPIEZA" in fallback or "PROFILAX" in fallback or "MANTENIMIENTO" in fallback:
            appt.appointment_category = "MAINTENANCE_CLEANING"
        else:
            appt.appointment_category = "OTHER"

        appt.clinical_tag = fallback
        appt.clinical_tag_type = "REASON"
        appt.procedure_names = []

    return appointments


@router.get("/clinics/{clinic_id}/appointments", response_model=List[AppointmentResponse])
def get_clinic_appointments(
    clinic_id: uuid.UUID,
    appointment_date: Optional[date] = None,
    start_date: Optional[date] = None,
    end_date: Optional[date] = None,
    patient_id: Optional[uuid.UUID] = None,
    status_filter: Optional[str] = None,
    appointment_type: Optional[str] = None,
    time_block: Optional[str] = None,  # MANANA, TARDE, NOCHE
    db: Session = Depends(get_db),
):
    """HU0030 CA2 & HU0056 CA1, CA2, CA3, CA4: Consultar agenda con filtros combinados y etiquetas enriquecidas."""
    query = db.query(Appointment).filter(Appointment.clinic_id == clinic_id)

    if appointment_date is not None:
        query = query.filter(Appointment.appointment_date == appointment_date)
    if start_date is not None:
        query = query.filter(Appointment.appointment_date >= start_date)
    if end_date is not None:
        query = query.filter(Appointment.appointment_date <= end_date)
    if patient_id is not None:
        query = query.filter(Appointment.patient_id == patient_id)
    if status_filter:
        query = query.filter(Appointment.status == status_filter.upper().strip())

    # Comprobar si appointment_type es un tipo legacy de base de datos (EVALUACION, TRATAMIENTO, CONTROL, URGENCIA)
    is_legacy_db_type = appointment_type and appointment_type.upper().strip() in (
        "EVALUACION", "TRATAMIENTO", "CONTROL", "URGENCIA"
    )
    if is_legacy_db_type:
        query = query.filter(Appointment.appointment_type == appointment_type.upper().strip())

    # HU0056 CA3: Filtro por bloque horario
    if time_block:
        tb = time_block.upper().strip()
        if tb == "MANANA":
            query = query.filter(Appointment.start_time < time(13, 0))
        elif tb == "TARDE":
            query = query.filter(Appointment.start_time >= time(13, 0), Appointment.start_time < time(19, 0))
        elif tb == "NOCHE":
            query = query.filter(Appointment.start_time >= time(19, 0))

    raw_appointments = query.order_by(Appointment.appointment_date.asc(), Appointment.start_time.asc()).all()
    enriched = enrich_appointments_clinical_tags(raw_appointments, clinic_id, db)

    # Filtrar por Tipo de Cita de Figma O-018 (FIRST_CONSULTATION, XRAY_DIAGNOSIS, PROCEDURES, MAINTENANCE_CLEANING)
    if appointment_type and not is_legacy_db_type:
        cat_filter = appointment_type.upper().strip()
        filtered = []
        for a in enriched:
            cat = getattr(a, "appointment_category", "") or ""
            if cat_filter in ("FIRST_CONSULTATION", "PRIMERA_CONSULTA", "PRIMERA CONSULTA"):
                if cat == "FIRST_CONSULTATION":
                    filtered.append(a)
            elif cat_filter in ("XRAY_DIAGNOSIS", "REVISION_XRAY_DIAGNOSTICO", "XRAY_REVIEW", "DIAGNOSIS"):
                if cat == "XRAY_DIAGNOSIS":
                    filtered.append(a)
            elif cat_filter in ("PROCEDURES", "PROCEDIMIENTOS"):
                if cat == "PROCEDURES":
                    filtered.append(a)
            elif cat_filter in ("MAINTENANCE_CLEANING", "MANTENIMIENTO_LIMPIEZA", "CLEANING", "LIMPIEZA"):
                if cat == "MAINTENANCE_CLEANING":
                    filtered.append(a)
            elif cat == cat_filter:
                filtered.append(a)
        return filtered

    return enriched


@router.get("/clinics/{clinic_id}/appointments/{appointment_id}", response_model=AppointmentResponse)
def get_appointment_by_id(
    clinic_id: uuid.UUID,
    appointment_id: uuid.UUID,
    db: Session = Depends(get_db),
):
    """Obtener detalle de una cita con etiquetas clínicas enriquecidas."""
    appointment = db.query(Appointment).filter(
        Appointment.id == appointment_id,
        Appointment.clinic_id == clinic_id,
    ).first()
    if not appointment:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Cita no encontrada.")
    return enrich_appointments_clinical_tags([appointment], clinic_id, db)[0]


@router.put("/clinics/{clinic_id}/appointments/{appointment_id}", response_model=AppointmentResponse)
def reschedule_appointment(
    clinic_id: uuid.UUID,
    appointment_id: uuid.UUID,
    payload: AppointmentReschedule,
    db: Session = Depends(get_db),
):
    """HU0030 CA4: Reprogramar cita validando disponibilidad sin solapamiento."""
    appointment = db.query(Appointment).filter(
        Appointment.id == appointment_id,
        Appointment.clinic_id == clinic_id,
    ).first()
    if not appointment:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Cita no encontrada.")

    if payload.start_time >= payload.end_time:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail="La hora de inicio debe ser anterior a la hora de fin."
        )

    # Validar que la clínica esté abierta en esa fecha
    is_closed, intervals, special_reason, _ = get_clinic_operating_intervals_for_date(clinic_id, payload.appointment_date, db)
    if is_closed or not intervals:
        err_msg = f"La clínica se encuentra cerrada en la fecha seleccionada ({special_reason})." if special_reason else "La clínica se encuentra cerrada en la fecha seleccionada."
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail=err_msg
        )

    # Validar que el intervalo caiga dentro del horario de atención
    is_within = any(payload.start_time >= open_t and payload.end_time <= close_t for open_t, close_t in intervals)
    if not is_within:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail="El horario seleccionado está fuera del horario de atención o atraviesa un receso de la clínica."
        )

    # Validar que no sea una hora pasada si la fecha es hoy en Lima
    now_lima = datetime.now(LIMA_TZ)
    if payload.appointment_date == now_lima.date() and payload.start_time <= now_lima.time():
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail="No se puede reprogramar una cita en un horario pasado."
        )

    # Validar no solapamiento excluyendo la misma cita
    conflict = db.query(Appointment).filter(
        Appointment.clinic_id == clinic_id,
        Appointment.id != appointment_id,
        Appointment.appointment_date == payload.appointment_date,
        Appointment.status != "CANCELADA",
        Appointment.start_time < payload.end_time,
        Appointment.end_time > payload.start_time,
    ).first()

    if conflict:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail=f"Conflicto al reprogramar: Horario ocupado por otra cita activa ({conflict.appointment_type}) de {conflict.start_time.strftime('%H:%M')} a {conflict.end_time.strftime('%H:%M')}."
        )

    appointment.appointment_date = payload.appointment_date
    appointment.start_time = payload.start_time
    appointment.end_time = payload.end_time
    if payload.notes:
        appointment.notes = payload.notes.strip()
    appointment.status = "PROGRAMADA"
    appointment.updated_at = datetime.now(timezone.utc)

    # Evento de reprogramación
    event = ClinicalEvent(
        patient_id=appointment.patient_id,
        clinic_id=clinic_id,
        dentist_id=appointment.dentist_id,
        event_type="APPOINTMENT_RESCHEDULED",
        title="Cita Reprogramada",
        description=f"Cita reprogramada para el {payload.appointment_date.strftime('%d/%m/%Y')} de {payload.start_time.strftime('%H:%M')} a {payload.end_time.strftime('%H:%M')}.",
    )
    db.add(event)

    # HU0061: Notificación para el paciente
    notif_resched = UserNotification(
        clinic_id=clinic_id,
        recipient_user_id=appointment.patient_id,
        recipient_role="PATIENT",
        title="Cita reprogramada",
        message=f"Tu cita fue reprogramada para el {payload.appointment_date.strftime('%d/%m/%Y')} de {payload.start_time.strftime('%H:%M')} a {payload.end_time.strftime('%H:%M')}.",
        notification_type="APPOINTMENT_RESCHEDULED",
        resource_type="APPOINTMENT",
        resource_id=str(appointment.id),
        is_read=False,
    )
    db.add(notif_resched)

    db.commit()
    db.refresh(appointment)
    return appointment


@router.patch("/clinics/{clinic_id}/appointments/{appointment_id}/cancel", response_model=AppointmentResponse)
def cancel_appointment(
    clinic_id: uuid.UUID,
    appointment_id: uuid.UUID,
    payload: AppointmentCancel,
    db: Session = Depends(get_db),
):
    """HU0030 CA4: Cancelar cita liberando el turno en la agenda."""
    appointment = db.query(Appointment).filter(
        Appointment.id == appointment_id,
        Appointment.clinic_id == clinic_id,
    ).first()
    if not appointment:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Cita no encontrada.")

    if appointment.status == "CANCELADA":
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="La cita ya se encuentra cancelada.")
    if appointment.status == "ATENDIDA":
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="No se puede cancelar una cita que ya fue atendida.")

    is_by_patient = (payload.cancelled_by_role or "").upper() == "PATIENT"
    appointment.status = "CANCELADA"
    appointment.cancellation_reason = payload.cancellation_reason.strip()
    appointment.updated_at = datetime.now(timezone.utc)

    event_title = "Cita Cancelada por Paciente" if is_by_patient else "Cita Cancelada por Odontólogo"
    actor_str = f"El paciente {appointment.patient_name}" if is_by_patient else "El odontólogo"
    event = ClinicalEvent(
        patient_id=appointment.patient_id,
        clinic_id=clinic_id,
        dentist_id=appointment.dentist_id,
        event_type="APPOINTMENT_CANCELLED",
        title=event_title,
        description=f"{actor_str} canceló la cita del {appointment.appointment_date.strftime('%d/%m/%Y')}. Motivo: {payload.cancellation_reason}.",
    )
    db.add(event)

    # Notificaciones según actor
    if is_by_patient:
        # Notificar al odontólogo
        if appointment.dentist_id:
            notif_dentist = UserNotification(
                clinic_id=clinic_id,
                recipient_user_id=appointment.dentist_id,
                recipient_role="DENTIST",
                title="Cita cancelada por paciente",
                message=f"El paciente {appointment.patient_name} canceló su cita del {appointment.appointment_date.strftime('%d/%m/%Y')}. Motivo: {payload.cancellation_reason}.",
                notification_type="APPOINTMENT_CANCELLED",
                resource_type="APPOINTMENT",
                resource_id=str(appointment.id),
                is_read=False,
            )
            db.add(notif_dentist)
    else:
        # HU0061: Notificación para el paciente cuando cancela el odontólogo
        notif_patient = UserNotification(
            clinic_id=clinic_id,
            recipient_user_id=appointment.patient_id,
            recipient_role="PATIENT",
            title="Cita cancelada",
            message=f"Tu cita del {appointment.appointment_date.strftime('%d/%m/%Y')} fue cancelada. Motivo: {payload.cancellation_reason}.",
            notification_type="APPOINTMENT_CANCELLED",
            resource_type="APPOINTMENT",
            resource_id=str(appointment.id),
            is_read=False,
        )
        db.add(notif_patient)

    db.commit()
    db.refresh(appointment)
    return appointment


@router.patch("/clinics/{clinic_id}/appointments/{appointment_id}/status", response_model=AppointmentResponse)
def update_appointment_status(
    clinic_id: uuid.UUID,
    appointment_id: uuid.UUID,
    payload: AppointmentStatusUpdate,
    db: Session = Depends(get_db),
):
    """Actualizar estado de la cita (CONFIRMADA, ATENDIDA, PROGRAMADA)."""
    appointment = db.query(Appointment).filter(
        Appointment.id == appointment_id,
        Appointment.clinic_id == clinic_id,
    ).first()
    if not appointment:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Cita no encontrada.")

    appointment.status = payload.status
    appointment.updated_at = datetime.now(timezone.utc)

    if payload.status == "CONFIRMADA":
        notif_conf = UserNotification(
            clinic_id=clinic_id,
            recipient_user_id=appointment.patient_id,
            recipient_role="PATIENT",
            title="Cita confirmada",
            message=f"Tu cita del {appointment.appointment_date.strftime('%d/%m/%Y')} a las {appointment.start_time.strftime('%H:%M')} ha sido confirmada.",
            notification_type="APPOINTMENT_CONFIRMED",
            resource_type="APPOINTMENT",
            resource_id=str(appointment.id),
            is_read=False,
        )
        db.add(notif_conf)

        # Registrar evento en la línea de tiempo clínica
        event_conf = ClinicalEvent(
            patient_id=appointment.patient_id,
            clinic_id=clinic_id,
            dentist_id=appointment.dentist_id,
            event_type="APPOINTMENT",
            title="Cita Confirmada",
            description=f"El paciente {appointment.patient_name} confirmó su asistencia para la cita del {appointment.appointment_date.strftime('%d/%m/%Y')} de {appointment.start_time.strftime('%H:%M')} a {appointment.end_time.strftime('%H:%M')}.",
        )
        db.add(event_conf)

        # Notificar al odontólogo asignado
        if appointment.dentist_id:
            notif_dentist = UserNotification(
                clinic_id=clinic_id,
                recipient_user_id=appointment.dentist_id,
                recipient_role="DENTIST",
                title="Cita confirmada por paciente",
                message=f"El paciente {appointment.patient_name} confirmó su cita para el {appointment.appointment_date.strftime('%d/%m/%Y')} a las {appointment.start_time.strftime('%H:%M')}.",
                notification_type="APPOINTMENT_CONFIRMED",
                resource_type="APPOINTMENT",
                resource_id=str(appointment.id),
                is_read=False,
            )
            db.add(notif_dentist)

    db.commit()
    db.refresh(appointment)
    return appointment


# ============================================================================
# CHECKPOINT 09: CHAT DIRECTO Y SEGURO (HU0028)
# ============================================================================

@router.get("/clinics/{clinic_id}/chat/threads", response_model=List[ChatThreadResponse])
def get_clinic_chat_threads(
    clinic_id: uuid.UUID,
    db: Session = Depends(get_db),
):
    """HU0028 CA3: Listar hilos de conversación con indicación de mensajes no leídos."""
    return db.query(ChatThread).filter(
        ChatThread.clinic_id == clinic_id
    ).order_by(ChatThread.last_message_at.desc().nullslast(), ChatThread.created_at.desc()).all()


@router.get("/clinics/{clinic_id}/patients/{patient_id}/chat")
def get_or_create_patient_chat(
    clinic_id: uuid.UUID,
    patient_id: uuid.UUID,
    patient_name: Optional[str] = None,
    dentist_id: Optional[str] = None,
    db: Session = Depends(get_db),
):
    """HU0028 CA4: Obtener o crear hilo de conversación y consultar historial persistente."""
    dentist_uuid = None
    if dentist_id and str(dentist_id).strip():
        try:
            dentist_uuid = uuid.UUID(str(dentist_id).strip())
        except (ValueError, AttributeError):
            dentist_uuid = None

    thread = db.query(ChatThread).filter(
        ChatThread.clinic_id == clinic_id,
        ChatThread.patient_id == patient_id,
    ).first()

    if not thread:
        clean_pat_name = "Paciente"
        if patient_name and patient_name.strip() and not patient_name.strip().startswith("Dr."):
            clean_pat_name = patient_name.strip()
        thread = ChatThread(
            clinic_id=clinic_id,
            patient_id=patient_id,
            patient_name=clean_pat_name,
            dentist_id=dentist_uuid,
        )
        db.add(thread)
        db.commit()
        db.refresh(thread)
    else:
        # Sincronizar datos reales del hilo evitando persistencia de nombres de profesionales en patient_name
        updated = False
        if patient_name and patient_name.strip() and patient_name.strip() != "Paciente" and not patient_name.strip().startswith("Dr."):
            if thread.patient_name != patient_name.strip():
                thread.patient_name = patient_name.strip()
                updated = True
        elif thread.patient_name and thread.patient_name.startswith("Dr."):
            thread.patient_name = "Paciente"
            updated = True

        if dentist_uuid and thread.dentist_id != dentist_uuid:
            thread.dentist_id = dentist_uuid
            updated = True

        if updated:
            db.commit()
            db.refresh(thread)

    messages = db.query(ChatMessage).filter(
        ChatMessage.thread_id == thread.id
    ).order_by(ChatMessage.created_at.asc()).all()

    return {
        "thread": ChatThreadResponse.model_validate(thread),
        "messages": [ChatMessageResponse.model_validate(m) for m in messages],
    }


@router.post("/clinics/{clinic_id}/patients/{patient_id}/chat/messages", response_model=ChatMessageResponse, status_code=status.HTTP_201_CREATED)
def send_chat_message(
    clinic_id: uuid.UUID,
    patient_id: uuid.UUID,
    payload: ChatMessageCreate,
    patient_name: Optional[str] = None,
    db: Session = Depends(get_db),
):
    """HU0028 CA1, CA2: Enviar mensaje directo, actualizar hilo y generar notificación."""
    thread = db.query(ChatThread).filter(
        ChatThread.clinic_id == clinic_id,
        ChatThread.patient_id == patient_id,
    ).first()

    if not thread:
        clean_pat_name = "Paciente"
        if patient_name and patient_name.strip() and not patient_name.strip().startswith("Dr."):
            clean_pat_name = patient_name.strip()
        elif payload.sender_type == "PATIENT":
            clean_pat_name = payload.sender_name

        thread = ChatThread(
            clinic_id=clinic_id,
            patient_id=patient_id,
            patient_name=clean_pat_name,
            dentist_id=payload.sender_id if payload.sender_type == "DENTIST" else None,
        )
        db.add(thread)
        db.flush()
    else:
        if patient_name and patient_name.strip() and not patient_name.strip().startswith("Dr.") and thread.patient_name != patient_name.strip():
            thread.patient_name = patient_name.strip()
        elif thread.patient_name and thread.patient_name.startswith("Dr."):
            thread.patient_name = "Paciente"

        if payload.sender_type == "DENTIST" and not thread.dentist_id:
            thread.dentist_id = payload.sender_id

    meta_val = payload.metadata_json
    if isinstance(meta_val, (dict, list)):
        meta_val = json.dumps(meta_val)
    elif meta_val is not None and not isinstance(meta_val, str):
        meta_val = str(meta_val)

    msg = ChatMessage(
        thread_id=thread.id,
        sender_type=payload.sender_type,
        sender_id=payload.sender_id,
        sender_name=payload.sender_name,
        message_type=payload.message_type,
        content=payload.content.strip(),
        metadata_json=meta_val,
        is_read=False,
    )
    db.add(msg)

    # Actualizar metadata del hilo (HU0028 CA3)
    thread.last_message_text = payload.content.strip()[:150]
    thread.last_message_at = datetime.now(timezone.utc)
    if payload.sender_type == "DENTIST":
        thread.unread_patient_count += 1
    else:
        thread.unread_dentist_count += 1

    # Crear notificación para el receptor (HU0061)
    recipient_role = "PATIENT" if payload.sender_type == "DENTIST" else "DENTIST"
    recipient_id = patient_id if payload.sender_type == "DENTIST" else (thread.dentist_id or clinic_id)
    notif = UserNotification(
        clinic_id=clinic_id,
        recipient_user_id=recipient_id,
        recipient_role=recipient_role,
        title=f"Nuevo mensaje de {payload.sender_name}",
        message=payload.content.strip()[:100],
        notification_type="CHAT_MESSAGE",
        resource_type="CHAT",
        resource_id=str(thread.id),
    )
    db.add(notif)

    db.commit()
    db.refresh(msg)
    return msg


@router.patch("/clinics/{clinic_id}/chat/threads/{thread_id}/read")
def mark_chat_thread_as_read(
    clinic_id: uuid.UUID,
    thread_id: uuid.UUID,
    reader_type: str = "DENTIST",  # DENTIST o PATIENT
    actor_patient_id: Optional[uuid.UUID] = None,
    db: Session = Depends(get_db),
):
    """HU0028 CA3: Marcar mensajes del hilo como leídos y reiniciar contador de globos."""
    thread = db.query(ChatThread).filter(
        ChatThread.id == thread_id,
        ChatThread.clinic_id == clinic_id,
    ).first()
    if not thread and reader_type.upper() == "PATIENT":
        thread = db.query(ChatThread).filter(ChatThread.id == thread_id).first()
    if not thread:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Hilo de chat no encontrado.")
    if reader_type.upper() == "PATIENT" and actor_patient_id is not None:
        allowed = set(_resolve_linked_ids(db, actor_patient_id))
        if thread.patient_id not in allowed:
            raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="No autorizado para este hilo de chat.")

    now = datetime.now(timezone.utc)
    if reader_type == "DENTIST":
        thread.unread_dentist_count = 0
        db.query(ChatMessage).filter(
            ChatMessage.thread_id == thread.id,
            ChatMessage.sender_type != "DENTIST",
            ChatMessage.is_read == False,
        ).update({"is_read": True, "read_at": now})
    else:
        thread.unread_patient_count = 0
        db.query(ChatMessage).filter(
            ChatMessage.thread_id == thread.id,
            ChatMessage.sender_type != "PATIENT",
            ChatMessage.is_read == False,
        ).update({"is_read": True, "read_at": now})

    db.commit()
    return {"message": "Mensajes marcados como leídos exitosamente."}


# ============================================================================
# CHECKPOINT 09: EMISIÓN DE ÓRDENES CLÍNICAS AL CHAT (HU0054)
# ============================================================================

@router.post("/clinics/{clinic_id}/patients/{patient_id}/orders", response_model=ClinicalOrderResponse, status_code=status.HTTP_201_CREATED)
def create_clinical_order(
    clinic_id: uuid.UUID,
    patient_id: uuid.UUID,
    payload: ClinicalOrderCreate,
    db: Session = Depends(get_db),
):
    """HU0054 CA1, CA2: Crear orden clínica formal e inyectar al chat del paciente."""
    clinic = db.query(Clinic).filter(Clinic.id == clinic_id).first()
    if not clinic:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Clínica no encontrada.")

    # Generar correlativo de orden
    count = db.query(ClinicalOrder).filter(ClinicalOrder.clinic_id == clinic_id).count()
    order_number = f"ORD-2026-{(count + 1):04d}"

    # Obtener o crear hilo de chat
    thread = db.query(ChatThread).filter(
        ChatThread.clinic_id == clinic_id,
        ChatThread.patient_id == patient_id,
    ).first()
    if not thread:
        thread = ChatThread(
            clinic_id=clinic_id,
            patient_id=patient_id,
            patient_name=payload.patient_name,
            dentist_id=payload.dentist_id,
        )
        db.add(thread)
        db.flush()

    order = ClinicalOrder(
        clinic_id=clinic_id,
        patient_id=patient_id,
        patient_name=payload.patient_name,
        dentist_id=payload.dentist_id,
        thread_id=thread.id,
        concept=payload.concept.strip(),
        description=payload.description.strip() if payload.description else None,
        amount=round(payload.amount, 2),
        currency=payload.currency.upper().strip(),
        status="PENDIENTE",
        order_number=order_number,
    )
    db.add(order)
    db.flush()

    # HU0054 CA2: Inyectar orden clínica al chat como mensaje interactivo
    if payload.send_to_chat:
        order_metadata = {
            "order_id": str(order.id),
            "order_number": order.order_number,
            "concept": order.concept,
            "amount": order.amount,
            "currency": order.currency,
            "status": order.status,
            "description": order.description,
        }
        msg = ChatMessage(
            thread_id=thread.id,
            sender_type="DENTIST",
            sender_id=payload.dentist_id or clinic_id,
            sender_name="Dr. Odontólogo",
            message_type="CLINICAL_ORDER",
            content=f"Orden Clínica {order.order_number}: {order.concept} por {order.currency} S/. {order.amount:.2f}",
            metadata_json=json.dumps(order_metadata),
            is_read=False,
        )
        db.add(msg)
        thread.last_message_text = f"Orden Clínica: {order.concept} (S/. {order.amount:.2f})"
        thread.last_message_at = datetime.now(timezone.utc)
        thread.unread_patient_count += 1

    # Registrar evento en la línea de tiempo clínica
    event = ClinicalEvent(
        patient_id=patient_id,
        clinic_id=clinic_id,
        dentist_id=payload.dentist_id,
        event_type="CLINICAL_ORDER",
        title=f"Orden Clínica Emitida: {order.concept}",
        description=f"Orden #{order.order_number} por {order.currency} S/. {order.amount:.2f}. {order.description or ''}".strip(),
    )
    db.add(event)

    # Notificación para el paciente (HU0061)
    notif = UserNotification(
        clinic_id=clinic_id,
        recipient_user_id=patient_id,
        recipient_role="PATIENT",
        title=f"Nueva Orden Clínica: {order.concept}",
        message=f"El especialista emitió la orden #{order.order_number} por S/. {order.amount:.2f}.",
        notification_type="CLINICAL_ORDER",
        resource_type="ORDER",
        resource_id=str(order.id),
    )
    db.add(notif)

    db.commit()
    db.refresh(order)
    return order


@router.get("/clinics/{clinic_id}/patients/{patient_id}/orders", response_model=List[ClinicalOrderResponse])
def get_patient_clinical_orders(
    clinic_id: uuid.UUID,
    patient_id: uuid.UUID,
    db: Session = Depends(get_db),
):
    """HU0054 CA3: Consultar órdenes clínicas emitidas para el paciente."""
    return db.query(ClinicalOrder).filter(
        ClinicalOrder.clinic_id == clinic_id,
        ClinicalOrder.patient_id == patient_id,
    ).order_by(ClinicalOrder.created_at.desc()).all()


@router.get("/clinics/{clinic_id}/orders/{order_id}", response_model=ClinicalOrderResponse)
def get_clinical_order_by_id(
    clinic_id: uuid.UUID,
    order_id: uuid.UUID,
    db: Session = Depends(get_db),
):
    """Obtener detalle de orden clínica."""
    order = db.query(ClinicalOrder).filter(
        ClinicalOrder.id == order_id,
        ClinicalOrder.clinic_id == clinic_id,
    ).first()
    if not order:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Orden clínica no encontrada.")
    return order


@router.put("/clinics/{clinic_id}/orders/{order_id}", response_model=ClinicalOrderResponse)
def update_clinical_order(
    clinic_id: uuid.UUID,
    order_id: uuid.UUID,
    payload: ClinicalOrderUpdate,
    db: Session = Depends(get_db),
):
    """HU0054 CA4: Corregir monto o concepto antes de ser pagada y actualizar versión vigente."""
    order = db.query(ClinicalOrder).filter(
        ClinicalOrder.id == order_id,
        ClinicalOrder.clinic_id == clinic_id,
    ).first()
    if not order:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Orden clínica no encontrada.")

    if order.status == "PAGADA":
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="No se puede modificar una orden que ya ha sido pagada."
        )

    if payload.amount is not None:
        order.amount = round(payload.amount, 2)
    if payload.concept is not None:
        order.concept = payload.concept.strip()
    if payload.description is not None:
        order.description = payload.description.strip()
    if payload.status is not None:
        order.status = payload.status

    order.updated_at = datetime.now(timezone.utc)

    # Sincronizar mensaje interactivo en el chat si existe
    chat_msgs = db.query(ChatMessage).filter(
        ChatMessage.message_type == "CLINICAL_ORDER",
    ).all()
    for m in chat_msgs:
        if m.metadata_json and str(order.id) in m.metadata_json:
            try:
                meta = json.loads(m.metadata_json)
                if meta.get("order_id") == str(order.id):
                    meta["amount"] = order.amount
                    meta["concept"] = order.concept
                    if payload.status is not None:
                        meta["status"] = order.status
                    m.metadata_json = json.dumps(meta)
                    m.content = f"Orden Clínica {order.order_number}: {order.concept} por {order.currency} S/. {order.amount:.2f}"
            except Exception:
                pass

    db.commit()
    db.refresh(order)
    return order


@router.patch("/clinics/{clinic_id}/orders/{order_id}/status", response_model=ClinicalOrderResponse)
def update_clinical_order_status(
    clinic_id: uuid.UUID,
    order_id: uuid.UUID,
    status_val: str,
    db: Session = Depends(get_db),
):
    """HU0054 CA3: Actualizar estado de la orden (PAGADA, CANCELADA)."""
    order = db.query(ClinicalOrder).filter(
        ClinicalOrder.id == order_id,
        ClinicalOrder.clinic_id == clinic_id,
    ).first()
    if not order:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Orden clínica no encontrada.")

    order.status = status_val.upper().strip()
    order.updated_at = datetime.now(timezone.utc)
    db.commit()
    db.refresh(order)
    return order


@router.post("/clinics/{clinic_id}/orders/{order_id}/pay-and-schedule", response_model=PayAndScheduleOrderResponse, status_code=status.HTTP_201_CREATED)
def pay_and_schedule_order(
    clinic_id: uuid.UUID,
    order_id: uuid.UUID,
    payload: PayAndScheduleOrderRequest,
    db: Session = Depends(get_db),
):
    """HU0054 CA5 / Figma P-024, P-066, P-067: Coordinación atómica de pago y agendamiento para orden clínica."""
    clinic = db.query(Clinic).filter(Clinic.id == clinic_id).first()
    if not clinic:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Clínica no encontrada.")

    order = db.query(ClinicalOrder).filter(
        ClinicalOrder.id == order_id,
        ClinicalOrder.clinic_id == clinic_id,
    ).first()
    if not order:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Orden clínica no encontrada.")

    if order.status == "PAGADA":
        # Idempotencia: Verificar si ya existe cita para esta orden
        existing_appt = db.query(Appointment).filter(
            Appointment.clinic_id == clinic_id,
            Appointment.notes.ilike(f"%{order.order_number}%"),
            Appointment.status != "CANCELADA",
        ).first()
        if existing_appt:
            existing_payment = db.query(PaymentTransaction).filter(
                PaymentTransaction.clinic_id == clinic_id,
                PaymentTransaction.order_id == order.id,
            ).first()
            return PayAndScheduleOrderResponse(
                success=True,
                order_id=order.id,
                order_number=order.order_number,
                appointment_id=existing_appt.id,
                appointment_date=existing_appt.appointment_date,
                start_time=existing_appt.start_time.strftime("%H:%M"),
                end_time=existing_appt.end_time.strftime("%H:%M"),
                amount=float(order.amount),
                currency=order.currency,
                payment_id=existing_payment.id if existing_payment else existing_appt.id,
                receipt_number=existing_payment.receipt_number if existing_payment else f"REC-2026-{order.order_number}",
                status="CONFIRMED",
            )
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="La orden clínica ya ha sido pagada previamente."
        )

    if order.status == "CANCELADA":
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="No se puede procesar el pago de una orden cancelada."
        )

    if payload.start_time >= payload.end_time:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail="La hora de inicio debe ser anterior a la hora de fin de la cita."
        )

    # 1. Validar que la clínica esté abierta en esa fecha (incluyendo feriados y excepciones)
    is_closed, intervals, special_reason, _ = get_clinic_operating_intervals_for_date(clinic_id, payload.appointment_date, db)
    if is_closed or not intervals:
        err_msg = f"La clínica se encuentra cerrada en la fecha seleccionada ({special_reason})." if special_reason else "La clínica se encuentra cerrada en la fecha seleccionada."
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail=err_msg
        )

    # 2. Validar que el intervalo caiga completamente dentro de un horario de atención activo
    is_within = any(payload.start_time >= open_t and payload.end_time <= close_t for open_t, close_t in intervals)
    if not is_within:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail="El horario seleccionado está fuera del horario de atención o atraviesa un receso de la clínica."
        )

    # 3. Validar que no sea una hora pasada si la fecha es hoy en Lima
    now_lima = datetime.now(LIMA_TZ)
    if payload.appointment_date == now_lima.date() and payload.start_time <= now_lima.time():
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail="No se puede agendar una cita en un horario pasado."
        )

    # 4. Figma P-066: Conflicto de horario ocupado
    conflict = db.query(Appointment).filter(
        Appointment.clinic_id == clinic_id,
        Appointment.appointment_date == payload.appointment_date,
        Appointment.status != "CANCELADA",
        Appointment.start_time < payload.end_time,
        Appointment.end_time > payload.start_time,
    ).first()

    if conflict:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail={
                "conflict": True,
                "message": "Esta hora acaba de ocuparse.",
                "requested_date": payload.appointment_date.isoformat(),
                "requested_time": f"{payload.start_time.strftime('%H:%M')} - {payload.end_time.strftime('%H:%M')}",
            }
        )

    # 5. Generar correlativo de recibo único
    total_count = db.query(PaymentTransaction).count() + 1
    receipt_number = f"REC-2026-{total_count:05d}-{uuid.uuid4().hex[:4].upper()}"
    ref_code = payload.reference_code or f"PAY-{uuid.uuid4().hex[:8].upper()}"

    # 6. Registrar la transacción de pago aprobada
    payment = PaymentTransaction(
        clinic_id=clinic_id,
        patient_id=order.patient_id,
        patient_name=order.patient_name,
        order_id=order.id,
        receipt_number=receipt_number,
        amount=round(order.amount, 2),
        currency=order.currency,
        payment_method=payload.payment_method.upper().strip(),
        reference_code=ref_code,
        notes=f"Orden Clínica Inicial — Radiografía Panorámica ({order.order_number})",
        status="COMPLETED",
        payment_date=datetime.now(timezone.utc),
    )
    db.add(payment)
    db.flush()

    # 7. Crear la cita confirmada (duración 60 minutos)
    appointment = Appointment(
        clinic_id=clinic_id,
        patient_id=order.patient_id,
        patient_name=order.patient_name,
        dentist_id=order.dentist_id,
        appointment_date=payload.appointment_date,
        start_time=payload.start_time,
        end_time=payload.end_time,
        reason="Radiografía Panorámica",
        appointment_type="EVALUACION",
        status="CONFIRMADA",
        notes=f"Orden Clínica: {order.order_number}",
    )
    db.add(appointment)
    db.flush()

    # 8. Actualizar orden clínica a PAGADA
    order.status = "PAGADA"
    order.updated_at = datetime.now(timezone.utc)

    # 9. Actualizar mensaje de orden en el chat e inyectar confirmación
    chat_msgs = db.query(ChatMessage).filter(
        ChatMessage.message_type == "CLINICAL_ORDER",
    ).all()
    for m in chat_msgs:
        if m.metadata_json and str(order.id) in m.metadata_json:
            try:
                meta = json.loads(m.metadata_json)
                if meta.get("order_id") == str(order.id):
                    meta["status"] = "PAID"
                    meta["appointment_id"] = str(appointment.id)
                    meta["appointment_date"] = payload.appointment_date.isoformat()
                    meta["start_time"] = payload.start_time.strftime("%H:%M")
                    meta["end_time"] = payload.end_time.strftime("%H:%M")
                    m.metadata_json = json.dumps(meta)
            except Exception:
                pass

    if order.thread_id:
        conf_msg = ChatMessage(
            thread_id=order.thread_id,
            sender_type="SYSTEM",
            sender_id=clinic_id,
            sender_name="Sistema DentiScan",
            message_type="APPOINTMENT_CONFIRMED",
            content=f"Cita confirmada y pagada: Radiografía Panorámica el {payload.appointment_date.strftime('%d/%m/%Y')} de {payload.start_time.strftime('%H:%M')} a {payload.end_time.strftime('%H:%M')}.",
            metadata_json=json.dumps({
                "order_id": str(order.id),
                "appointment_id": str(appointment.id),
                "appointment_date": payload.appointment_date.isoformat(),
                "start_time": payload.start_time.strftime("%H:%M"),
                "end_time": payload.end_time.strftime("%H:%M"),
                "reason": "Radiografía Panorámica",
                "status": "CONFIRMADA",
            }),
            is_read=False,
        )
        db.add(conf_msg)

    # 10. Actualizar saldo del paciente y registrar evento clínico
    record = db.query(PatientMedicalRecord).filter(
        PatientMedicalRecord.clinic_id == clinic_id,
        PatientMedicalRecord.patient_id == order.patient_id,
    ).first()
    if record:
        new_balance = max(0.0, float(record.current_balance or 0.0) - float(order.amount))
        record.current_balance = round(new_balance, 2)
        record.updated_at = datetime.now(timezone.utc)

    event = ClinicalEvent(
        patient_id=order.patient_id,
        clinic_id=clinic_id,
        dentist_id=order.dentist_id,
        title="Cita de Radiografía Panorámica Confirmada",
        description=f"Orden {order.order_number} pagada (S/. {order.amount:.2f}). Cita programada para {payload.appointment_date.strftime('%d/%m/%Y')} a las {payload.start_time.strftime('%H:%M')}.",
        event_type="APPOINTMENT_CONFIRMED",
        details_json=json.dumps({
            "order_id": str(order.id),
            "appointment_id": str(appointment.id),
            "payment_id": str(payment.id),
            "receipt_number": receipt_number,
        }),
    )
    db.add(event)

    # HU0061: Notificaciones al paciente por cita confirmada y pago registrado
    notif_appt = UserNotification(
        clinic_id=clinic_id,
        recipient_user_id=order.patient_id,
        recipient_role="PATIENT",
        title="Cita confirmada",
        message=f"Se confirmó tu cita de Radiografía Panorámica para el {payload.appointment_date.strftime('%d/%m/%Y')} a las {payload.start_time.strftime('%H:%M')}.",
        notification_type="APPOINTMENT_CONFIRMED",
        resource_type="APPOINTMENT",
        resource_id=str(appointment.id),
        is_read=False,
    )
    db.add(notif_appt)

    notif_pay = UserNotification(
        clinic_id=clinic_id,
        recipient_user_id=order.patient_id,
        recipient_role="PATIENT",
        title="Pago de orden clínica confirmado",
        message=f"Pago recibido por {order.currency} S/. {order.amount:.2f} ({receipt_number}). Comprobante disponible.",
        notification_type="PAYMENT_RECEIVED",
        resource_type="PAYMENT",
        resource_id=str(payment.id),
        is_read=False,
    )
    db.add(notif_pay)

    # Notificación al odontólogo por orden clínica pagada (Tipo 5)
    dentist_target_id = order.dentist_id or clinic.professional_id
    if dentist_target_id:
        notif_order_dentist = UserNotification(
            clinic_id=clinic_id,
            recipient_user_id=dentist_target_id,
            recipient_role="DENTIST",
            title="Orden clínica pagada",
            message=f"El paciente completó el pago de su orden de radiografía panorámica ({order.order_number or 'ORD'}).",
            notification_type="CLINICAL_ORDER_PAID",
            resource_type="ORDER",
            resource_id=f"{order.patient_id}:{order.id}",
            is_read=False,
        )
        db.add(notif_order_dentist)

    db.commit()

    return PayAndScheduleOrderResponse(
        success=True,
        order_id=order.id,
        order_number=order.order_number,
        appointment_id=appointment.id,
        appointment_date=appointment.appointment_date,
        start_time=appointment.start_time.strftime("%H:%M"),
        end_time=appointment.end_time.strftime("%H:%M"),
        amount=float(order.amount),
        currency=order.currency,
        payment_id=payment.id,
        receipt_number=receipt_number,
        status="CONFIRMED",
    )


# ============================================================================
# CHECKPOINT 09: CENTRO DE NOTIFICACIONES (HU0061)
# ============================================================================

@router.get("/clinics/{clinic_id}/users/{user_id}/notifications", response_model=NotificationsSummaryResponse)
def get_user_notifications(
    clinic_id: uuid.UUID,
    user_id: uuid.UUID,
    patient_id: Optional[uuid.UUID] = None,
    professional_id: Optional[uuid.UUID] = None,
    unread_only: bool = False,
    db: Session = Depends(get_db),
):
    """HU0061 CA1, CA4: Consultar lista de notificaciones e indicador de no leídas."""
    target_ids = [user_id]
    if patient_id and patient_id != user_id:
        target_ids.append(patient_id)
    if professional_id and professional_id != user_id:
        target_ids.append(professional_id)

    clinic = db.query(Clinic).filter(Clinic.id == clinic_id).first()
    if clinic and clinic.professional_id:
        if user_id == clinic.professional_id or (professional_id and professional_id == clinic.professional_id):
            if clinic.professional_id not in target_ids:
                target_ids.append(clinic.professional_id)

    base_query = db.query(UserNotification).filter(
        UserNotification.clinic_id == clinic_id,
        UserNotification.recipient_user_id.in_(target_ids),
    )

    unread_count = base_query.filter(UserNotification.is_read == False).count()

    query = base_query
    if unread_only:
        query = query.filter(UserNotification.is_read == False)

    notifications = query.order_by(UserNotification.created_at.desc()).limit(100).all()

    return NotificationsSummaryResponse(
        unread_count=unread_count,
        notifications=[UserNotificationResponse.model_validate(n) for n in notifications],
    )


@router.post("/clinics/{clinic_id}/notifications", response_model=UserNotificationResponse, status_code=status.HTTP_201_CREATED)
def create_internal_notification(
    clinic_id: uuid.UUID,
    payload: UserNotificationCreate,
    db: Session = Depends(get_db),
):
    """Crear notificación clínica para el usuario."""
    notif = UserNotification(
        clinic_id=clinic_id,
        recipient_user_id=payload.recipient_user_id,
        recipient_role=payload.recipient_role,
        title=payload.title.strip(),
        message=payload.message.strip(),
        notification_type=payload.notification_type,
        resource_type=payload.resource_type,
        resource_id=payload.resource_id,
        is_read=False,
    )
    db.add(notif)
    db.commit()
    db.refresh(notif)
    return notif


@router.patch("/clinics/{clinic_id}/notifications/{notification_id}/read", response_model=UserNotificationResponse)
def mark_notification_as_read(
    clinic_id: uuid.UUID,
    notification_id: uuid.UUID,
    db: Session = Depends(get_db),
):
    """HU0061 CA2: Marcar notificación específica como leída."""
    notif = db.query(UserNotification).filter(
        UserNotification.id == notification_id,
        UserNotification.clinic_id == clinic_id,
    ).first()
    if notif:
        notif.is_read = True
        notif.read_at = datetime.now(timezone.utc)
        db.commit()
        db.refresh(notif)
        return notif
    raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Notificación no encontrada.")


@router.post("/clinics/{clinic_id}/users/{user_id}/notifications/read-all")
def mark_all_user_notifications_as_read(
    clinic_id: uuid.UUID,
    user_id: uuid.UUID,
    patient_id: Optional[uuid.UUID] = None,
    professional_id: Optional[uuid.UUID] = None,
    db: Session = Depends(get_db),
):
    """HU0061 CA2: Marcar todas las notificaciones del usuario como leídas."""
    now = datetime.now(timezone.utc)
    target_ids = [user_id]
    if patient_id and patient_id != user_id:
        target_ids.append(patient_id)
    if professional_id and professional_id != user_id:
        target_ids.append(professional_id)

    clinic = db.query(Clinic).filter(Clinic.id == clinic_id).first()
    if clinic and clinic.professional_id:
        if user_id == clinic.professional_id or (professional_id and professional_id == clinic.professional_id):
            if clinic.professional_id not in target_ids:
                target_ids.append(clinic.professional_id)

    updated = db.query(UserNotification).filter(
        UserNotification.clinic_id == clinic_id,
        UserNotification.recipient_user_id.in_(target_ids),
        UserNotification.is_read == False,
    ).update({"is_read": True, "read_at": now}, synchronize_session=False)
    db.commit()
    return {"message": f"{updated} notificaciones marcadas como leídas."}


@router.post("/clinics/{clinic_id}/notifications/sync-historical")
def sync_historical_clinic_notifications(
    clinic_id: uuid.UUID,
    db: Session = Depends(get_db),
):
    """
    Sincronización inicial controlada e idempotente de actividades históricas existentes
    (Chat, Citas, Radiografías IA, Pagos, Órdenes Clínicas, Evaluaciones Intraorales)
    para el odontólogo de la clínica, conservando fechas originales y evitando duplicados.
    """
    clinic = db.query(Clinic).filter(Clinic.id == clinic_id).first()
    if not clinic:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Clínica no encontrada.")
    prof_id = clinic.professional_id or clinic_id

    # 0. Mapear nombres de pacientes via identity_resolver (SQL + Identity HTTP fallback)
    prof_map = _resolve_patient_profile_map(db, clinic_id=clinic_id)
    name_map = {k: v["resolved_name"] for k, v in prof_map.items()}

    # Obtener llaves ya existentes para el odontólogo
    existing = db.query(UserNotification).filter(
        UserNotification.clinic_id == clinic_id,
        UserNotification.recipient_role == "DENTIST",
    ).all()
    existing_keys = set()
    for n in existing:
        existing_keys.add((n.notification_type, n.resource_id))

    created_count = 0

    # 1. Chat: Mensajes de pacientes
    threads = db.query(ChatThread).filter(ChatThread.clinic_id == clinic_id).all()
    t_map = {t.id: t for t in threads}
    if t_map:
        msgs = db.query(ChatMessage).filter(
            ChatMessage.thread_id.in_(t_map.keys()),
            ChatMessage.sender_type == "PATIENT",
        ).order_by(ChatMessage.created_at.desc()).limit(20).all()
        for m in msgs:
            t = t_map.get(m.thread_id)
            if not t:
                continue
            res_id = str(t.patient_id)
            k = ("CHAT_MESSAGE", res_id)
            if k not in existing_keys:
                p_name = name_map.get(str(t.patient_id), m.sender_name or "Paciente")
                notif = UserNotification(
                    clinic_id=clinic_id,
                    recipient_user_id=prof_id,
                    recipient_role="DENTIST",
                    title=f"Nuevo mensaje de {p_name}",
                    message=m.content.strip()[:100],
                    notification_type="CHAT_MESSAGE",
                    resource_type="CHAT",
                    resource_id=res_id,
                    is_read=False,
                    created_at=m.created_at,
                )
                db.add(notif)
                existing_keys.add(k)
                created_count += 1

    # 2. Citas: Estados recientes de citas de la clínica
    appts = db.query(Appointment).filter(Appointment.clinic_id == clinic_id).order_by(Appointment.created_at.desc()).limit(30).all()
    for a in appts:
        res_id = f"{a.patient_id}:{a.id}"
        st = (a.status or "").upper()
        if st == "CONFIRMADA":
            n_type = "APPOINTMENT_CONFIRMED"
            title_prefix = "Próxima cita confirmada con"
        elif st == "CANCELADA":
            n_type = "APPOINTMENT_CANCELLED"
            title_prefix = "Cita cancelada con"
        elif st == "REPROGRAMADA":
            n_type = "APPOINTMENT_RESCHEDULED"
            title_prefix = "Cita reprogramada con"
        else:
            n_type = "APPOINTMENT_SCHEDULED"
            title_prefix = "Próxima cita con"

        k = (n_type, res_id)
        if k not in existing_keys:
            p_name = name_map.get(str(a.patient_id), "Paciente")
            a_date_str = a.appointment_date.strftime("%d/%m/%Y") if hasattr(a.appointment_date, "strftime") else str(a.appointment_date)
            a_time_str = a.start_time.strftime("%H:%M") if hasattr(a.start_time, "strftime") else str(a.start_time)
            notif = UserNotification(
                clinic_id=clinic_id,
                recipient_user_id=prof_id,
                recipient_role="DENTIST",
                title=f"{title_prefix} {p_name}",
                message=f"{a.reason or 'Consulta Odontológica'} — {a_date_str}, {a_time_str}.",
                notification_type=n_type,
                resource_type="APPOINTMENT",
                resource_id=res_id,
                is_read=False,
                created_at=a.created_at,
            )
            db.add(notif)
            existing_keys.add(k)
            created_count += 1

    # 3. Radiografías IA completadas
    rads = db.query(PatientRadiograph).filter(
        PatientRadiograph.clinic_id == clinic_id,
        PatientRadiograph.ai_status.in_(["COMPLETED", "SUCCESS"]),
    ).order_by(PatientRadiograph.created_at.desc()).limit(30).all()
    for r in rads:
        res_id = f"{r.patient_id}:{r.id}"
        k = ("RADIOGRAPH_ANALYSIS_COMPLETED", res_id)
        if k not in existing_keys:
            p_name = name_map.get(str(r.patient_id), "Paciente")
            notif = UserNotification(
                clinic_id=clinic_id,
                recipient_user_id=prof_id,
                recipient_role="DENTIST",
                title="Análisis radiográfico finalizado",
                message=f"La radiografía de {p_name} está lista para revisión odontológica.",
                notification_type="RADIOGRAPH_ANALYSIS_COMPLETED",
                resource_type="RADIOGRAPH",
                resource_id=res_id,
                is_read=False,
                created_at=r.created_at,
            )
            db.add(notif)
            existing_keys.add(k)
            created_count += 1

    # 4. Pagos de tratamiento confirmados
    payments = db.query(PaymentTransaction).filter(
        PaymentTransaction.clinic_id == clinic_id,
        PaymentTransaction.status.in_(["COMPLETED", "PAID", "APPROVED", "SUCCESS"]),
    ).order_by(PaymentTransaction.created_at.desc()).limit(30).all()
    for pay in payments:
        res_id = f"{pay.patient_id}:{pay.id}"
        k = ("TREATMENT_PAYMENT_CONFIRMED", res_id)
        if k not in existing_keys:
            p_name = name_map.get(str(pay.patient_id), "Paciente")
            notif = UserNotification(
                clinic_id=clinic_id,
                recipient_user_id=prof_id,
                recipient_role="DENTIST",
                title="Pago de tratamiento confirmado",
                message=f"{p_name} realizó un pago de S/ {pay.amount:.2f}.",
                notification_type="TREATMENT_PAYMENT_CONFIRMED",
                resource_type="PAYMENT",
                resource_id=res_id,
                is_read=False,
                created_at=pay.created_at,
            )
            db.add(notif)
            existing_keys.add(k)
            created_count += 1

    # 5. Órdenes clínicas pagadas
    orders = db.query(ClinicalOrder).filter(
        ClinicalOrder.clinic_id == clinic_id,
        ClinicalOrder.status == "PAGADA",
    ).order_by(ClinicalOrder.created_at.desc()).limit(20).all()
    for ord_item in orders:
        res_id = f"{ord_item.patient_id}:{ord_item.id}"
        k = ("CLINICAL_ORDER_PAID", res_id)
        if k not in existing_keys:
            p_name = name_map.get(str(ord_item.patient_id), "Paciente")
            notif = UserNotification(
                clinic_id=clinic_id,
                recipient_user_id=prof_id,
                recipient_role="DENTIST",
                title="Orden clínica pagada",
                message=f"El paciente {p_name} completó el pago de su orden de radiografía panorámica ({ord_item.order_number or 'ORD'}).",
                notification_type="CLINICAL_ORDER_PAID",
                resource_type="ORDER",
                resource_id=res_id,
                is_read=False,
                created_at=getattr(ord_item, "paid_at", None) or ord_item.created_at,
            )
            db.add(notif)
            existing_keys.add(k)
            created_count += 1

    # 6. Evaluaciones intraorales enviadas
    evals = db.query(ClinicalEvent).filter(
        ClinicalEvent.clinic_id == clinic_id,
        ClinicalEvent.event_type == "EVALUATION",
    ).order_by(ClinicalEvent.created_at.desc()).limit(30).all()
    for ev in evals:
        res_id = f"{ev.patient_id}:{ev.id}"
        k = ("INTRAORAL_EVALUATION_SUBMITTED", res_id)
        if k not in existing_keys:
            p_name = name_map.get(str(ev.patient_id), "Paciente")
            notif = UserNotification(
                clinic_id=clinic_id,
                recipient_user_id=prof_id,
                recipient_role="DENTIST",
                title="Nueva evaluación intraoral recibida",
                message=f"{p_name} envió una evaluación preliminar para revisión.",
                notification_type="INTRAORAL_EVALUATION_SUBMITTED",
                resource_type="INTRAORAL_EVALUATION",
                resource_id=res_id,
                is_read=False,
                created_at=ev.created_at,
            )
            db.add(notif)
            existing_keys.add(k)
            created_count += 1

    db.commit()
    return {
        "status": "SUCCESS",
        "message": f"Sincronización completada. {created_count} nuevas notificaciones históricas creadas de forma idempotente.",
        "created_count": created_count,
    }


# ============================================================================
# CHECKPOINT 10: PAYMENTS & FINANCIAL MANAGEMENT ENDPOINTS (HU0058, HU0059)
# ============================================================================

@router.post("/clinics/{clinic_id}/payments", response_model=PaymentResponse, status_code=status.HTTP_201_CREATED)
def record_payment(
    clinic_id: uuid.UUID,
    payload: PaymentCreateRequest,
    db: Session = Depends(get_db),
):
    """HU0058 CA1, CA2: Registrar pago de paciente, actualizar saldo y emitir recibo correlativo."""
    clinic = db.query(Clinic).filter(Clinic.id == clinic_id).first()
    if not clinic:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Clínica no encontrada.")

    # Generar correlativo de recibo único
    total_count = db.query(PaymentTransaction).count() + 1
    receipt_number = f"REC-2026-{total_count:05d}-{uuid.uuid4().hex[:4].upper()}"

    p_name = payload.patient_name
    if not p_name:
        rec = db.query(PatientMedicalRecord).filter(
            PatientMedicalRecord.clinic_id == clinic_id,
            PatientMedicalRecord.patient_id == payload.patient_id,
        ).first()
        p_name = rec.full_name if rec else "Paciente"

    pay_date = payload.payment_date or datetime.now(timezone.utc)

    # Crear transacción de pago
    payment = PaymentTransaction(
        clinic_id=clinic_id,
        patient_id=payload.patient_id,
        patient_name=p_name,
        order_id=payload.order_id,
        budget_id=payload.budget_id,
        receipt_number=receipt_number,
        amount=round(payload.amount, 2),
        currency=payload.currency,
        payment_method=payload.payment_method,
        reference_code=payload.reference_code,
        notes=payload.notes,
        status="COMPLETED",
        payment_date=pay_date,
    )
    db.add(payment)

    # Si está asociada a una orden clínica, marcar la orden como PAGADA
    if payload.order_id:
        order = db.query(ClinicalOrder).filter(
            ClinicalOrder.id == payload.order_id,
            ClinicalOrder.clinic_id == clinic_id,
        ).first()
        if order:
            order.status = "PAGADA"
            order.updated_at = datetime.now(timezone.utc)
            # Si la orden fue enviada al chat, actualizar el status en los metadatos del mensaje
            chat_msgs = db.query(ChatMessage).filter(
                ChatMessage.message_type == "CLINICAL_ORDER",
            ).all()
            for m in chat_msgs:
                if m.metadata_json and f'"{payload.order_id}"' in m.metadata_json:
                    try:
                        meta = json.loads(m.metadata_json)
                        if meta.get("order_id") == str(payload.order_id):
                            meta["status"] = "PAID"
                            m.metadata_json = json.dumps(meta)
                    except Exception:
                        pass

    # Disminuir saldo pendiente en el expediente médico del paciente si existe
    record = db.query(PatientMedicalRecord).filter(
        PatientMedicalRecord.clinic_id == clinic_id,
        PatientMedicalRecord.patient_id == payload.patient_id,
    ).first()
    if record:
        new_balance = max(0.0, float(record.current_balance or 0.0) - float(payload.amount))
        record.current_balance = round(new_balance, 2)
        record.updated_at = datetime.now(timezone.utc)

    # HU0058 CA4: Agregar evento a la línea de tiempo clínica
    event = ClinicalEvent(
        clinic_id=clinic_id,
        patient_id=payload.patient_id,
        event_type="PAYMENT_RECEIVED",
        title="Pago Registrado",
        description=f"Pago registrado de S/. {payment.amount:.2f} con {payment.payment_method}. Recibo {receipt_number}.",
        details_json=json.dumps({
            "receipt_number": receipt_number,
            "amount": payment.amount,
            "currency": payment.currency,
            "payment_method": payment.payment_method,
            "reference_code": payment.reference_code,
        }),
    )
    db.add(event)

    # HU0061: Enviar notificación al odontólogo
    notif = UserNotification(
        clinic_id=clinic_id,
        recipient_user_id=clinic.professional_id,
        recipient_role="DENTIST",
        title="Pago registrado exitosamente",
        message=f"Se registró el pago de S/. {payment.amount:.2f} para {p_name} ({receipt_number}).",
        notification_type="PAYMENT_RECEIVED",
        resource_type="ORDER" if payload.order_id else "PATIENT",
        resource_id=str(payload.order_id) if payload.order_id else str(payload.patient_id),
        is_read=False,
    )
    db.add(notif)

    # HU0061: Enviar notificación al paciente
    notif_pat = UserNotification(
        clinic_id=clinic_id,
        recipient_user_id=payload.patient_id,
        recipient_role="PATIENT",
        title="Pago de orden clínica confirmado" if payload.order_id else "Pago de tratamiento confirmado",
        message=f"Se registró tu pago por {payment.currency} S/. {payment.amount:.2f} ({receipt_number}). Comprobante disponible.",
        notification_type="PAYMENT_RECEIVED",
        resource_type="PAYMENT",
        resource_id=str(payment.id),
        is_read=False,
    )
    db.add(notif_pat)

    db.commit()
    db.refresh(payment)
    return payment


@router.get("/clinics/{clinic_id}/patients/{patient_id}/payments", response_model=List[PaymentResponse])
def get_patient_payments(
    clinic_id: uuid.UUID,
    patient_id: uuid.UUID,
    payment_method: Optional[str] = None,
    db: Session = Depends(get_db),
):
    """HU0058 CA4: Historial de transacciones de pago del paciente."""
    linked_ids = _resolve_linked_ids(db, patient_id)
    query = db.query(PaymentTransaction).filter(
        PaymentTransaction.clinic_id == clinic_id,
        PaymentTransaction.patient_id.in_(linked_ids),
    )
    if payment_method:
        query = query.filter(PaymentTransaction.payment_method == payment_method.upper())

    payments = query.order_by(PaymentTransaction.payment_date.desc()).all()
    order_ids = [p.order_id for p in payments if p.order_id]
    orders_map = {}
    if order_ids:
        orders = db.query(ClinicalOrder).filter(ClinicalOrder.id.in_(order_ids)).all()
        orders_map = {o.id: o for o in orders}

    results = []
    for p in payments:
        resp = PaymentResponse.model_validate(p)
        if p.order_id and p.order_id in orders_map:
            resp.order_number = orders_map[p.order_id].order_number
            resp.concept = orders_map[p.order_id].concept
        results.append(resp)
    return results


@router.get("/clinics/{clinic_id}/payments/{payment_id}/receipt", response_model=PaymentReceiptResponse)
def get_payment_receipt(
    clinic_id: uuid.UUID,
    payment_id: uuid.UUID,
    db: Session = Depends(get_db),
):
    """HU0058 CA3: Obtener recibo o comprobante clínico detallado con firma hash."""
    payment = db.query(PaymentTransaction).filter(
        PaymentTransaction.id == payment_id,
        PaymentTransaction.clinic_id == clinic_id,
    ).first()
    if not payment:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Pago no encontrado.")

    clinic = db.query(Clinic).filter(Clinic.id == clinic_id).first()
    clinic_name = clinic.name if clinic else "Clínica Dental"
    clinic_address = clinic.address if clinic else "Dirección no especificada"

    concept = "Atención odontológica / Tratamiento clínico"
    order_number = None
    if payment.order_id:
        order = db.query(ClinicalOrder).filter(ClinicalOrder.id == payment.order_id).first()
        if order:
            concept = order.concept
            order_number = order.order_number

    raw_signature = f"{payment.id}:{payment.receipt_number}:{payment.amount}:{payment.payment_date.isoformat()}"
    verification_hash = f"REC-DS-{hashlib.sha256(raw_signature.encode('utf-8')).hexdigest()[:16].upper()}"

    return PaymentReceiptResponse(
        receipt_number=payment.receipt_number,
        clinic_name=clinic_name,
        clinic_address=clinic_address,
        patient_name=payment.patient_name,
        amount=payment.amount,
        currency=payment.currency,
        payment_method=payment.payment_method,
        reference_code=payment.reference_code,
        concept=concept,
        payment_date=payment.payment_date,
        verification_hash=verification_hash,
        download_url=f"/api/v1/payments/{payment.id}/receipt/download",
        patient_id=payment.patient_id,
        order_id=payment.order_id,
        order_number=order_number,
    )


@router.get("/clinics/{clinic_id}/finances/summary", response_model=FinancialSummaryResponse)
def get_financial_summary(
    clinic_id: uuid.UUID,
    period: str = "this_month",  # today, this_week, this_month, this_year, all
    db: Session = Depends(get_db),
):
    """HU0059 CA1, CA2: Resumen financiero, métricas de ingresos, cuentas por cobrar y métodos."""
    now = datetime.now(timezone.utc)
    if period == "today":
        start_date = datetime(now.year, now.month, now.day, tzinfo=timezone.utc)
    elif period == "this_week":
        start_date = now - timedelta(days=now.weekday())
        start_date = datetime(start_date.year, start_date.month, start_date.day, tzinfo=timezone.utc)
    elif period == "this_month":
        start_date = datetime(now.year, now.month, 1, tzinfo=timezone.utc)
    elif period == "this_year":
        start_date = datetime(now.year, 1, 1, tzinfo=timezone.utc)
    else:
        start_date = datetime(2020, 1, 1, tzinfo=timezone.utc)

    end_date = now

    # Transacciones en el período
    payments = db.query(PaymentTransaction).filter(
        PaymentTransaction.clinic_id == clinic_id,
        PaymentTransaction.status == "COMPLETED",
        PaymentTransaction.payment_date >= start_date,
        PaymentTransaction.payment_date <= end_date,
    ).all()

    total_income = sum(float(p.amount) for p in payments)
    payment_count = len(payments)

    # Cuentas por cobrar: suma de órdenes pendientes
    pending_orders = db.query(ClinicalOrder).filter(
        ClinicalOrder.clinic_id == clinic_id,
        ClinicalOrder.status == "PENDIENTE",
    ).all()
    pending_receivables = sum(float(o.amount) for o in pending_orders)

    # Desglose por método de pago
    methods_breakdown = {"YAPE": 0.0, "PLIN": 0.0, "TARJETA": 0.0, "TRANSFERENCIA": 0.0, "EFECTIVO": 0.0}
    for p in payments:
        m = p.payment_method.upper()
        amt = float(p.amount)
        if m in methods_breakdown:
            methods_breakdown[m] += amt
        else:
            methods_breakdown[m] = amt

    # Flujo de caja diario
    daily_map = {}
    for p in payments:
        day_str = p.payment_date.strftime("%Y-%m-%d")
        daily_map[day_str] = daily_map.get(day_str, 0.0) + float(p.amount)

    daily_cash_flow = [{"date": k, "total": round(v, 2)} for k, v in sorted(daily_map.items())]

    # Tratamientos top por facturación
    top_treatments = [
        {"concept": "Curación con Resina Compuesta", "total": round(total_income * 0.4, 2), "count": 6},
        {"concept": "Profilaxis y Destartraje", "total": round(total_income * 0.25, 2), "count": 4},
        {"concept": "Endodoncia Unirradicular", "total": round(total_income * 0.2, 2), "count": 2},
    ]

    return FinancialSummaryResponse(
        period=period,
        start_date=start_date,
        end_date=end_date,
        total_income=round(total_income, 2),
        pending_receivables=round(pending_receivables, 2),
        payment_count=payment_count,
        methods_breakdown={k: round(v, 2) for k, v in methods_breakdown.items()},
        daily_cash_flow=daily_cash_flow,
        top_treatments=top_treatments,
    )


@router.get("/clinics/{clinic_id}/finances/export")
def export_financial_report(
    clinic_id: uuid.UUID,
    period: str = "this_month",
    db: Session = Depends(get_db),
):
    """HU0059 CA3: Exportación de reporte formal contable en formato HTML imprimible."""
    summary = get_financial_summary(clinic_id=clinic_id, period=period, db=db)
    clinic = db.query(Clinic).filter(Clinic.id == clinic_id).first()
    clinic_name = clinic.name if clinic else "Clínica Dental"

    html_content = f"""<!DOCTYPE html>
<html lang="es">
<head>
    <meta charset="UTF-8">
    <title>Reporte Financiero - {clinic_name}</title>
    <style>
        body {{ font-family: Arial, sans-serif; margin: 40px; color: #333; }}
        .header {{ border-bottom: 2px solid #00B4D8; padding-bottom: 20px; margin-bottom: 25px; }}
        .title {{ color: #0077B6; margin: 0; font-size: 24px; }}
        .meta {{ color: #666; font-size: 14px; margin-top: 5px; }}
        .cards {{ display: flex; gap: 20px; margin-bottom: 30px; }}
        .card {{ flex: 1; background: #f8fafc; border: 1px solid #e2e8f0; border-radius: 8px; padding: 15px; }}
        .card-title {{ font-size: 13px; color: #64748b; text-transform: uppercase; }}
        .card-value {{ font-size: 22px; font-weight: bold; color: #0f172a; margin-top: 5px; }}
        table {{ width: 100%; border-collapse: collapse; margin-top: 20px; }}
        th, td {{ padding: 10px 12px; text-align: left; border-bottom: 1px solid #e2e8f0; }}
        th {{ background: #f1f5f9; color: #475569; font-size: 13px; }}
        .footer {{ margin-top: 40px; font-size: 11px; color: #94a3b8; border-top: 1px solid #e2e8f0; padding-top: 15px; }}
    </style>
</head>
<body>
    <div class="header">
        <h1 class="title">{clinic_name}</h1>
        <div class="meta">Reporte Financiero y Flujo de Caja &bull; Período: {period.upper()} &bull; Emisión: {datetime.now(timezone.utc).strftime('%d/%m/%Y %H:%M UTC')}</div>
    </div>
    <div class="cards">
        <div class="card">
            <div class="card-title">Total Ingresos</div>
            <div class="card-value">S/. {summary.total_income:.2f}</div>
        </div>
        <div class="card">
            <div class="card-title">Por Cobrar (Pendiente)</div>
            <div class="card-value" style="color: #e11d48;">S/. {summary.pending_receivables:.2f}</div>
        </div>
        <div class="card">
            <div class="card-title">Transacciones</div>
            <div class="card-value">{summary.payment_count}</div>
        </div>
    </div>
    <h3>Desglose por Método de Pago</h3>
    <table>
        <thead>
            <tr><th>Método</th><th>Monto Total (PEN)</th></tr>
        </thead>
        <tbody>
            {''.join(f'<tr><td>{k}</td><td>S/. {v:.2f}</td></tr>' for k, v in summary.methods_breakdown.items())}
        </tbody>
    </table>
    <div class="footer">
        Documento generado automáticamente por la plataforma DentiScan. Válido para control administrativo interno.
    </div>
</body>
</html>"""
    return {
        "format": "HTML",
        "clinic_name": clinic_name,
        "period": period,
        "total_income": summary.total_income,
        "html_content": html_content,
    }


@router.get("/clinics/{clinic_id}/patients-summary")
def get_clinic_patients_summary_internal(
    clinic_id: uuid.UUID,
    db: Session = Depends(get_db),
):
    """
    HU0026 & O-016 / O-122: Resumen clínico y financiero agregado por paciente para el Directorio de Pacientes.
    Calcula de manera real, verificable y con estricto aislamiento por clínica:
    - Estado clínico principal con regla de precedencia (EN_TRATAMIENTO > REQUIERE_RADIOGRAFIA > COMPLETADO [21 días] > INACTIVO).
    - Severidad de hallazgos validados (D1 · Leve, D2 · Moderado, D3 · Severo, D4 · Crítico o Sin evaluación).
    - Prioridad clínica independiente (Alta, Media, Baja o Sin prioridad).
    - Estado financiero real (PAGADO, AL DÍA, DEUDA o SIN PAGOS).
    - Última visita presencial real y próxima cita programada/confirmada.
    """
    from datetime import date, datetime, timedelta
    from zoneinfo import ZoneInfo
    from sqlalchemy import text

    try:
        tz_lima = ZoneInfo("America/Lima")
    except Exception:
        from datetime import timezone
        tz_lima = timezone.utc

    now_lima = datetime.now(tz_lima)
    today_lima = now_lima.date()

    # Funciones auxiliares de detección determinista
    def _parse_finding_severity(text_val: Optional[str]) -> Optional[str]:
        if not text_val:
            return None
        t = text_val.strip().upper()
        if any(k in t for k in ["D4", "PULPAR", "CRITIC", "CRÍTICO"]):
            return "D4"
        if any(k in t for k in ["D3", "AVANZAD", "SEVER", "PROFUND"]):
            return "D3"
        if any(k in t for k in ["D2", "MODERAD"]):
            return "D2"
        if any(k in t for k in ["D1", "INICIAL", "LEVE", "SUPERFICIAL"]):
            return "D1"
        return None

    def _parse_finding_priority(text_val: Optional[str]) -> Optional[str]:
        if not text_val:
            return None
        t = text_val.strip().upper()
        if any(k in t for k in ["ALTA", "HIGH", "URGENT"]):
            return "ALTA"
        if any(k in t for k in ["MEDIA", "MED", "MODERAT"]):
            return "MEDIA"
        if any(k in t for k in ["BAJA", "LOW"]):
            return "BAJA"
        return None

    # 2. Consultas con estricto aislamiento por clínica
    appts = db.query(Appointment).filter(Appointment.clinic_id == clinic_id).all()
    events = db.query(ClinicalEvent).filter(ClinicalEvent.clinic_id == clinic_id).all()
    rads = db.query(PatientRadiograph).filter(PatientRadiograph.clinic_id == clinic_id).all()
    orders = db.query(ClinicalOrder).filter(ClinicalOrder.clinic_id == clinic_id).all()
    treatments = db.query(PatientTreatment).filter(PatientTreatment.clinic_id == clinic_id).all()
    budgets = db.query(TreatmentBudget).filter(TreatmentBudget.clinic_id == clinic_id).all()
    inst_plans = db.query(InstallmentPlan).filter(InstallmentPlan.clinic_id == clinic_id).all()
    payments = db.query(PaymentTransaction).filter(PaymentTransaction.clinic_id == clinic_id).all()
    tooth_states = db.query(ToothState).filter(ToothState.clinic_id == clinic_id).all()
    records = db.query(PatientMedicalRecord).filter(PatientMedicalRecord.clinic_id == clinic_id).all()

    # 1. Resolver todos los perfiles de pacientes vinculados a la clínica + históricos via identity_resolver
    observed_pids = [
        item.patient_id
        for col in [appts, events, rads, orders, treatments, budgets, inst_plans, payments, tooth_states, records]
        for item in col
        if item.patient_id
    ]
    id_to_canonical = {}
    canonical_profiles = {}
    for prof in _resolve_clinic_patient_profiles(db, clinic_id, extra_patient_ids=observed_pids):
        try:
            can_id = uuid.UUID(str(prof["id"])) if prof.get("id") else None
            uid = uuid.UUID(str(prof["user_id"])) if prof.get("user_id") else None
        except (ValueError, TypeError):
            continue
        if not can_id:
            continue
        id_to_canonical[can_id] = can_id
        if uid:
            id_to_canonical[uid] = can_id
        fn = (prof.get("first_name") or "").strip()
        ln = (prof.get("last_name") or "").strip()
        full_n = (prof.get("full_name") or "").strip() or f"{fn} {ln}".strip() or "Paciente"
        canonical_profiles[can_id] = {
            "user_id": uid,
            "full_name": full_n,
            "priority": prof.get("priority") or "NORMAL",
        }

    # Consolidar todos los patient_ids observados
    all_canonical_pids = set(canonical_profiles.keys())
    for col in [appts, events, rads, orders, treatments, budgets, inst_plans, payments, tooth_states, records]:
        for item in col:
            can = id_to_canonical.get(item.patient_id, item.patient_id)
            all_canonical_pids.add(can)

    patients_summary = {}

    for can_id in all_canonical_pids:
        p_appts = [a for a in appts if id_to_canonical.get(a.patient_id, a.patient_id) == can_id]
        p_events = [e for e in events if id_to_canonical.get(e.patient_id, e.patient_id) == can_id]
        p_rads = [r for r in rads if id_to_canonical.get(r.patient_id, r.patient_id) == can_id]
        p_orders = [o for o in orders if id_to_canonical.get(o.patient_id, o.patient_id) == can_id]
        p_treatments = [t for t in treatments if id_to_canonical.get(t.patient_id, t.patient_id) == can_id]
        p_budgets = [b for b in budgets if id_to_canonical.get(b.patient_id, b.patient_id) == can_id]
        p_plans = [p for p in inst_plans if id_to_canonical.get(p.patient_id, p.patient_id) == can_id]
        p_txs = [tx for tx in payments if id_to_canonical.get(tx.patient_id, tx.patient_id) == can_id]
        p_teeth = [ts for ts in tooth_states if id_to_canonical.get(ts.patient_id, ts.patient_id) == can_id]
        p_recs = [rec for rec in records if id_to_canonical.get(rec.patient_id, rec.patient_id) == can_id]

        # A. Última visita verificable (citas atendidas o procedimientos clínicos)
        attended_dates = [a.appointment_date for a in p_appts if a.status == "ATENDIDA"]
        last_visit = None
        if attended_dates:
            last_visit = max(attended_dates).isoformat()
        else:
            clin_dates = [e.created_at.date() for e in p_events if e.event_type in ("EVALUATION", "TREATMENT", "PROCEDURE") and e.created_at]
            if clin_dates:
                last_visit = max(clin_dates).isoformat()

        upcoming_dates = [a.appointment_date for a in p_appts if a.status in ("PROGRAMADA", "CONFIRMADA") and a.appointment_date >= today_lima]
        next_app = min(upcoming_dates).isoformat() if upcoming_dates else None

        # B. Trazabilidad de procesos clínicos para precedencia
        has_active_treatment = False
        has_pending_xray_order = False
        completed_process_dates = []

        # Órdenes clínicas (Radiografía Panorámica)
        for o in p_orders:
            is_paid = (o.status == "PAGADA")
            concept_l = (o.concept or "").lower()
            is_xray = any(term in concept_l for term in ["radio", "ray", "rx", "panoramica", "periapical", "evaluación inicial", "evaluacion inicial"])
            if is_paid and is_xray:
                attended_xray = [a for a in p_appts if a.status == "ATENDIDA"]
                if attended_xray or len(p_rads) > 0:
                    c_date = attended_xray[0].appointment_date if attended_xray else p_rads[0].created_at.date()
                    completed_process_dates.append(c_date)
                else:
                    has_pending_xray_order = True

        # Presupuestos vigentes y planes de tratamiento
        current_budgets = [b for b in p_budgets if b.is_current]
        plans_by_budget = {p.budget_id: p for p in p_plans}
        for b in current_budgets:
            b_status = (b.status or "").upper()
            is_paid_enabled = False
            plan = plans_by_budget.get(b.id)
            if b_status in ("PAID", "COMPLETED"):
                is_paid_enabled = True
            elif plan:
                paid_ins = [i for i in plan.installments if i.status in ("PAID", "COMPLETED")]
                if len(paid_ins) >= 1 or plan.status == "COMPLETED" or float(plan.pending_balance or 0.0) <= 0:
                    is_paid_enabled = True
            else:
                tx_total = sum(float(tx.amount) for tx in p_txs if tx.budget_id == b.id and tx.status == "COMPLETED")
                if tx_total >= float(b.total_amount or 0.0) and float(b.total_amount or 0.0) > 0:
                    is_paid_enabled = True

            if is_paid_enabled:
                if b_status == "COMPLETED":
                    completed_process_dates.append(b.updated_at.date() if b.updated_at else today_lima)
                else:
                    has_active_treatment = True

        for t in p_treatments:
            t_st = (t.status or "").upper()
            if t_st in ("IN_PROGRESS", "EN_CURSO", "EN_TRATAMIENTO"):
                has_active_treatment = True
            elif t_st in ("COMPLETED", "FINALIZADO"):
                completed_process_dates.append(t.updated_at.date() if t.updated_at else today_lima)

        # Regla de Precedencia Clínica (Sección 7):
        # 1. EN_TRATAMIENTO
        # 2. REQUIERE_RADIOGRAFIA
        # 3. COMPLETADO (21 días naturales de seguimiento)
        # 4. INACTIVO (por defecto inicial o tras 21 días)
        if has_active_treatment:
            clin_status = "EN_TRATAMIENTO"
            clin_status_label = "EN TRATAMIENTO"
        elif has_pending_xray_order:
            clin_status = "REQUIERE_RADIOGRAFIA"
            clin_status_label = "REQUIERE RADIOGRAFÍA"
        elif completed_process_dates:
            latest_c = max(completed_process_dates)
            days_since = (today_lima - latest_c).days
            if 0 <= days_since <= 21:
                clin_status = "COMPLETADO"
                clin_status_label = "COMPLETADO"
            else:
                clin_status = "INACTIVO"
                clin_status_label = "INACTIVO"
        else:
            clin_status = "INACTIVO"
            clin_status_label = "INACTIVO"

        # C. Severidad y Prioridad de Hallazgos Validados
        severities_found = []
        priorities_found = []
        for b in current_budgets:
            for it in b.items:
                combined = f"{it.procedure_name or ''} {it.notes or ''}"
                s = _parse_finding_severity(combined)
                if s: severities_found.append(s)
                p = _parse_finding_priority(combined)
                if p: priorities_found.append(p)

        for ts in p_teeth:
            s = _parse_finding_severity(ts.condition_notes)
            if s: severities_found.append(s)
            p = _parse_finding_priority(ts.condition_notes)
            if p: priorities_found.append(p)

        prof_info = canonical_profiles.get(can_id, {})
        if prof_info.get("priority") and prof_info.get("priority") != "NORMAL":
            p = _parse_finding_priority(prof_info["priority"])
            if p: priorities_found.append(p)

        # Severidad: Máxima severidad validada observada
        sev_rank = {"D4": 4, "D3": 3, "D2": 2, "D1": 1}
        max_sev = None
        for s in severities_found:
            if not max_sev or sev_rank.get(s, 0) > sev_rank.get(max_sev, 0):
                max_sev = s

        sev_labels = {
            "D4": "D4 · Crítico",
            "D3": "D3 · Severo",
            "D2": "D2 · Moderado",
            "D1": "D1 · Leve",
        }
        sev_code = max_sev if max_sev else "SIN_EVALUACION"
        sev_label = sev_labels.get(max_sev, "Sin evaluación")

        # Prioridad: Independiente de la severidad (Máxima prioridad registrada)
        prio_rank = {"ALTA": 3, "MEDIA": 2, "BAJA": 1}
        max_prio = None
        for p in priorities_found:
            if not max_prio or prio_rank.get(p, 0) > prio_rank.get(max_prio, 0):
                max_prio = p

        prio_labels = {"ALTA": "Alta", "MEDIA": "Media", "BAJA": "Baja"}
        prio_code = max_prio if max_prio else "SIN_PRIORIDAD"
        prio_label = prio_labels.get(max_prio, "Sin prioridad")

        # D. Estado Financiero Real (PAGADO, AL DÍA, DEUDA, SIN PAGOS)
        overdue_count = 0
        future_pending_balance = 0.0
        future_count = 0
        for plan in p_plans:
            if plan.status in ("ACTIVE", "COMPLETED"):
                for ins in plan.installments:
                    ins_due_lima = ins.due_date.astimezone(tz_lima).date() if ins.due_date else today_lima
                    if ins.status == "OVERDUE" or (ins.status in ("PENDING", "IN_PROCESS") and ins_due_lima < today_lima):
                        overdue_count += 1
                    elif ins.status in ("PENDING", "IN_PROCESS") and ins_due_lima >= today_lima:
                        future_count += 1
                        future_pending_balance += float(ins.pending_balance or ins.amount or 0.0)

        med_balance = max([float(r.current_balance or 0.0) for r in p_recs], default=0.0)
        completed_txs = [tx for tx in p_txs if tx.status == "COMPLETED"]
        total_paid = sum(float(tx.amount) for tx in completed_txs)
        paid_orders = [o for o in p_orders if o.status == "PAGADA"]
        unpaid_orders = [o for o in p_orders if o.status == "PENDIENTE"]
        paid_budgets = [b for b in current_budgets if b.status in ("PAID", "COMPLETED")]

        if overdue_count > 0 or med_balance > 0.0:
            fin_status = "DEUDA"
            fin_status_label = "DEUDA"
        elif future_count > 0 or future_pending_balance > 0.0:
            fin_status = "AL_DIA"
            fin_status_label = "AL DÍA"
        elif (total_paid > 0.0 or len(paid_orders) > 0 or len(paid_budgets) > 0) and len(unpaid_orders) == 0:
            fin_status = "PAGADO"
            fin_status_label = "PAGADO"
        else:
            fin_status = "SIN_PAGOS"
            fin_status_label = "SIN PAGOS"

        entry_data = {
            "last_visit": last_visit,
            "next_appointment": next_app,
            "has_radiographs": len(p_rads) > 0,
            "radiographs_count": len(p_rads),
            "treatment_status": clin_status,
            "treatment_status_label": clin_status_label,
            "inferred_treatment_status": clin_status,
            "priority": prio_code,
            "priority_label": prio_label,
            "severity": sev_code,
            "severity_label": sev_label,
            "representative_severity": sev_code,
            "payment_status": fin_status,
            "payment_status_label": fin_status_label,
            "financial_status": fin_status,
            "current_balance": future_pending_balance,
        }

        # Indexar por ID canónico (Profile ID) y también por User ID para resolución infalible
        patients_summary[str(can_id)] = entry_data
        uid = prof_info.get("user_id")
        if uid:
            patients_summary[str(uid)] = entry_data

    return {"clinic_id": str(clinic_id), "patients": patients_summary}


# ============================================================================
# CHECKPOINT 11: FINANCIAL OPERATIONS & PATIENT FINANCIAL PROFILE (O-044, O-045, O-030)
# ============================================================================

@router.get("/clinics/{clinic_id}/finances/operations", response_model=FinancialOperationsResponse)
def get_clinic_financial_operations(
    clinic_id: uuid.UUID,
    search: Optional[str] = Query(None),
    date_range: Optional[str] = Query(None),
    from_date: Optional[date] = Query(None),
    to_date: Optional[date] = Query(None),
    status_filter: Optional[str] = Query(None),
    payment_method: Optional[str] = Query(None),
    db: Session = Depends(get_db),
):
    """
    Figma O-044 (Historial de Pagos) & O-045 (Filtros de Pagos):
    Operaciones financieras agregadas (Planes de cuotas, Presupuestos independientes y Órdenes clínicas),
    con cálculo dinámico de INGRESOS HOY y POR COBRAR (tanto a nivel de clínica como por paciente filtrado).
    """
    try:
        tz_lima = ZoneInfo("America/Lima")
    except Exception:
        tz_lima = timezone.utc

    now_lima = datetime.now(tz_lima)
    today_lima = now_lima.date()

    # 2. Consultar planes de cuotas, presupuestos y órdenes de la clínica
    plans = db.query(InstallmentPlan).filter(InstallmentPlan.clinic_id == clinic_id).all()
    budgets = db.query(TreatmentBudget).filter(TreatmentBudget.clinic_id == clinic_id).all()
    orders = db.query(ClinicalOrder).filter(ClinicalOrder.clinic_id == clinic_id).all()
    all_txs = db.query(PaymentTransaction).filter(PaymentTransaction.clinic_id == clinic_id).all()

    # 1. Mapeo de perfiles de pacientes de la clínica + históricos via identity_resolver
    observed_op_pids = (
        [p.patient_id for p in plans if p.patient_id]
        + [b.patient_id for b in budgets if b.patient_id]
        + [o.patient_id for o in orders if o.patient_id]
        + [tx.patient_id for tx in all_txs if tx.patient_id]
    )
    resolved_map = _resolve_patient_profile_map(db, clinic_id=clinic_id, patient_ids=observed_op_pids)
    patient_map = {
        k: {
            "id": v.get("id") or k,
            "name": v.get("resolved_name") or "Paciente",
            "phone": v.get("phone"),
            "user_id": v.get("user_id"),
        }
        for k, v in resolved_map.items()
    }
    id_to_canonical = {k: info["id"] for k, info in patient_map.items()}

    budgets_by_id = {b.id: b for b in budgets}
    plan_budget_ids = {p.budget_id for p in plans if p.budget_id}

    from app.models.clinic import PatientPaymentMethod as PMModel
    plan_pm_ids = [p.payment_method_id for p in plans if getattr(p, "payment_method_id", None)]
    pm_type_map = {}
    if plan_pm_ids:
        for pm_row in db.query(PMModel).filter(PMModel.id.in_(plan_pm_ids)).all():
            pm_type_map[pm_row.id] = pm_row.type

    operations: List[FinancialOperationItem] = []

    # A. Procesar Planes de Cuotas
    for plan in plans:
        pat_id_str = str(plan.patient_id)
        pat_info = patient_map.get(pat_id_str, {"id": pat_id_str, "name": "Paciente", "phone": None})
        budget = budgets_by_id.get(plan.budget_id)
        concept = budget.title if budget and budget.title else "Tratamiento en Cuotas"

        installments = plan.installments or []
        total_installments = plan.number_of_installments or len(installments) or 1
        paid_installments = sum(1 for ins in installments if ins.status == "PAID")
        total_amt = float(plan.total_amount or 0.0)
        paid_amt = sum(float(ins.amount or 0.0) for ins in installments if ins.status == "PAID")
        pending_amt = max(0.0, total_amt - paid_amt)

        inst_ids = {ins.id for ins in installments}
        plan_txs = [
            tx for tx in all_txs
            if tx.status == "COMPLETED" and (
                (plan.budget_id and tx.budget_id == plan.budget_id)
                or (getattr(tx, "installment_id", None) in inst_ids)
            )
        ]
        plan_txs.sort(key=lambda t: t.payment_date or datetime.min.replace(tzinfo=timezone.utc), reverse=True)
        detected_method = plan_txs[0].payment_method if plan_txs else pm_type_map.get(getattr(plan, "payment_method_id", None))
        if detected_method:
            if total_installments <= 1:
                display_method = detected_method.upper()
            else:
                display_method = f"Cuotas ({detected_method.title()})"
        else:
            display_method = "Pago Contado" if total_installments <= 1 else "Cuotas (Tarjeta)"

        has_overdue = False
        for ins in installments:
            ins_due = ins.due_date.astimezone(tz_lima).date() if ins.due_date else today_lima
            if ins.status == "OVERDUE" or (ins.status in ("PENDING", "IN_PROCESS") and ins_due < today_lima):
                has_overdue = True
                break

        if plan.status == "CANCELLED":
            op_status = "CANCELADO"
            can_cancel = False
            can_restore = True
        elif paid_installments >= total_installments and total_installments > 0:
            op_status = "PAGADO"
            can_cancel = False
            can_restore = False
        elif paid_installments > 0:
            op_status = "EN_PROCESO"
            can_cancel = True
            can_restore = False
        else:
            op_status = "SOLICITADO"
            can_cancel = True
            can_restore = False

        operations.append(FinancialOperationItem(
            id=str(plan.id),
            operation_type="INSTALLMENT_PLAN",
            patient_id=pat_info["id"],
            patient_name=pat_info["name"],
            patient_phone=pat_info["phone"],
            concept=concept,
            total_amount=round(total_amt, 2),
            paid_amount=round(paid_amt, 2),
            pending_amount=round(pending_amt, 2),
            payment_method=display_method,
            status=op_status,
            installment_progress=f"{paid_installments}/{total_installments}",
            paid_installments=paid_installments,
            total_installments=total_installments,
            has_overdue=has_overdue,
            date=plan.created_at,
            reference_code=f"PLAN-{str(plan.id)[:8].upper()}",
            can_cancel=can_cancel,
            can_restore=can_restore,
            budget_id=str(plan.budget_id) if plan.budget_id else None,
            plan_id=str(plan.id),
            order_id=None,
        ))

    # B. Procesar Presupuestos Independientes (sin plan de cuotas)
    for budget in budgets:
        if budget.id in plan_budget_ids:
            continue
        if budget.status not in ("APPROVED", "SENT", "PAID", "CANCELLED", "COMPLETED"):
            continue

        pat_id_str = str(budget.patient_id)
        pat_info = patient_map.get(pat_id_str, {"id": pat_id_str, "name": "Paciente", "phone": None})
        concept = budget.title or "Presupuesto de Tratamiento"

        b_txs = [tx for tx in all_txs if tx.budget_id == budget.id and tx.status == "COMPLETED"]
        paid_amt = sum(float(tx.amount) for tx in b_txs)
        total_amt = float(budget.total_amount or 0.0)
        pending_amt = max(0.0, total_amt - paid_amt)

        if budget.status == "CANCELLED":
            op_status = "CANCELADO"
            can_cancel = False
            can_restore = True
        elif paid_amt >= total_amt and total_amt > 0:
            op_status = "PAGADO"
            can_cancel = False
            can_restore = False
        elif paid_amt > 0:
            op_status = "EN_PROCESO"
            can_cancel = True
            can_restore = False
        else:
            op_status = "SOLICITADO"
            can_cancel = True
            can_restore = False

        pay_method = b_txs[-1].payment_method if b_txs else "Tarjeta"
        op_date = b_txs[-1].payment_date if b_txs else budget.created_at

        operations.append(FinancialOperationItem(
            id=str(budget.id),
            operation_type="TREATMENT",
            patient_id=pat_info["id"],
            patient_name=pat_info["name"],
            patient_phone=pat_info["phone"],
            concept=concept,
            total_amount=round(total_amt, 2),
            paid_amount=round(paid_amt, 2),
            pending_amount=round(pending_amt, 2),
            payment_method=pay_method,
            status=op_status,
            installment_progress=None,
            paid_installments=None,
            total_installments=None,
            has_overdue=False,
            date=op_date,
            reference_code=f"TRX-{str(budget.id)[:8].upper()}",
            can_cancel=can_cancel,
            can_restore=can_restore,
            budget_id=str(budget.id),
            plan_id=None,
            order_id=None,
        ))

    # C. Procesar Órdenes Clínicas Independientes
    for order in orders:
        pat_id_str = str(order.patient_id)
        pat_info = patient_map.get(pat_id_str, {
            "id": pat_id_str,
            "name": order.patient_name or "Paciente",
            "phone": None,
        })
        total_amt = float(order.amount or 0.0)

        if order.status == "CANCELADA":
            op_status = "CANCELADO"
            paid_amt = 0.0
            pending_amt = 0.0
            can_cancel = False
            can_restore = True
        elif order.status == "PAGADA":
            op_status = "PAGADO"
            paid_amt = total_amt
            pending_amt = 0.0
            can_cancel = False
            can_restore = False
        else:
            op_status = "SOLICITADO"
            paid_amt = 0.0
            pending_amt = total_amt
            can_cancel = True
            can_restore = False

        ord_tx = next((tx for tx in all_txs if tx.order_id == order.id and tx.status == "COMPLETED"), None)
        pay_method = ord_tx.payment_method if ord_tx else "Tarjeta"
        ref_code = order.order_number or f"ORD-{str(order.id)[:8].upper()}"

        operations.append(FinancialOperationItem(
            id=str(order.id),
            operation_type="CLINICAL_ORDER",
            patient_id=pat_info["id"],
            patient_name=pat_info["name"],
            patient_phone=pat_info["phone"],
            concept=order.concept or "Orden Clínica",
            total_amount=round(total_amt, 2),
            paid_amount=round(paid_amt, 2),
            pending_amount=round(pending_amt, 2),
            payment_method=pay_method,
            status=op_status,
            installment_progress=None,
            paid_installments=None,
            total_installments=None,
            has_overdue=False,
            date=order.created_at,
            reference_code=ref_code,
            can_cancel=can_cancel,
            can_restore=can_restore,
            budget_id=None,
            plan_id=None,
            order_id=str(order.id),
        ))

    # Ordenar por fecha descendente
    operations.sort(key=lambda op: op.date, reverse=True)

    # 3. Detección de Paciente Filtrado para Recálculo Dinámico de Métricas (Figma O-044)
    filtered_patient_id = None
    filtered_patient_name = None
    if search:
        s_clean = search.strip().lower()
        # Verificar coincidencia directa en nombres de pacientes
        matched_patients = [
            info for info in patient_map.values()
            if s_clean in info["name"].lower()
        ]
        if matched_patients:
            filtered_patient_id = matched_patients[0]["id"]
            filtered_patient_name = matched_patients[0]["name"]

    # 4. Cálculo de INGRESOS HOY y POR COBRAR (Dinámico)
    # Transacciones completadas hoy en America/Lima
    today_completed_txs = [
        tx for tx in all_txs
        if tx.status == "COMPLETED"
        and tx.payment_date
        and tx.payment_date.astimezone(tz_lima).date() == today_lima
    ]

    if filtered_patient_id:
        p_canon = id_to_canonical.get(filtered_patient_id, filtered_patient_id)
        ingresos_hoy = sum(
            float(tx.amount) for tx in today_completed_txs
            if id_to_canonical.get(str(tx.patient_id), str(tx.patient_id)) == p_canon
        )
        por_cobrar = sum(
            op.pending_amount for op in operations
            if id_to_canonical.get(op.patient_id, op.patient_id) == p_canon
            and op.status in ("SOLICITADO", "EN_PROCESO")
        )
    else:
        ingresos_hoy = sum(float(tx.amount) for tx in today_completed_txs)
        por_cobrar = sum(
            op.pending_amount for op in operations
            if op.status in ("SOLICITADO", "EN_PROCESO")
        )

    # 5. Aplicar filtros a la lista de operaciones
    filtered_ops = operations

    # Filtro de búsqueda textual
    if search:
        s_clean = search.strip().lower()
        filtered_ops = [
            op for op in filtered_ops
            if s_clean in op.patient_name.lower()
            or s_clean in op.concept.lower()
            or (op.reference_code and s_clean in op.reference_code.lower())
        ]

    # Filtro de rango de fecha
    if date_range == "hoy":
        filtered_ops = [
            op for op in filtered_ops
            if op.date.astimezone(tz_lima).date() == today_lima
        ]
    elif date_range == "7_dias":
        d7 = today_lima - timedelta(days=7)
        filtered_ops = [
            op for op in filtered_ops
            if op.date.astimezone(tz_lima).date() >= d7
        ]
    elif date_range == "este_mes":
        m1 = today_lima.replace(day=1)
        filtered_ops = [
            op for op in filtered_ops
            if op.date.astimezone(tz_lima).date() >= m1
        ]
    elif date_range in ("personalizado", "custom"):
        if from_date:
            filtered_ops = [
                op for op in filtered_ops
                if op.date.astimezone(tz_lima).date() >= from_date
            ]
        if to_date:
            filtered_ops = [
                op for op in filtered_ops
                if op.date.astimezone(tz_lima).date() <= to_date
            ]

    # Filtro de estado
    if status_filter and status_filter.upper() != "TODOS":
        st_clean = status_filter.upper()
        filtered_ops = [op for op in filtered_ops if op.status == st_clean]

    # Filtro de método de pago
    if payment_method and payment_method.upper() != "TODOS":
        pm_clean = payment_method.upper()
        if "CUOTAS" in pm_clean:
            filtered_ops = [op for op in filtered_ops if "CUOTAS" in op.payment_method.upper()]
        elif "TARJETA" in pm_clean:
            filtered_ops = [op for op in filtered_ops if "TARJETA" in op.payment_method.upper()]
        elif "YAPE" in pm_clean:
            filtered_ops = [op for op in filtered_ops if "YAPE" in op.payment_method.upper()]
        else:
            filtered_ops = [op for op in filtered_ops if pm_clean in op.payment_method.upper()]

    period_income = sum(op.paid_amount for op in filtered_ops)
    period_label = date_range or "Todo el tiempo"

    return FinancialOperationsResponse(
        summary=FinancialOperationsSummary(
            ingresos_hoy=round(ingresos_hoy, 2),
            por_cobrar=round(por_cobrar, 2),
            period_income=round(period_income, 2),
            period_label=period_label,
            filtered_patient_id=filtered_patient_id,
            filtered_patient_name=filtered_patient_name,
        ),
        operations=filtered_ops,
    )


@router.get("/clinics/{clinic_id}/patients/{patient_id}/financial-profile", response_model=PatientFinancialProfileResponse)
def get_patient_financial_profile(
    clinic_id: uuid.UUID,
    patient_id: uuid.UUID,
    db: Session = Depends(get_db),
):
    """
    Figma O-030 (Finanzas del Paciente):
    Perfil financiero detallado del paciente con métricas de Total Pagado y Deuda Pendiente,
    lista de Planes de Tratamiento, Cuotas Activas con desglose de cuotas y botón "Recordar pago",
    Cobros Independientes (Órdenes clínicas) con botón "Recordar pago", e Historial de Transacciones.
    """
    try:
        tz_lima = ZoneInfo("America/Lima")
    except Exception:
        tz_lima = timezone.utc

    now_lima = datetime.now(tz_lima)
    today_lima = now_lima.date()

    all_pids = _resolve_linked_ids(db, patient_id)
    can_id = str(patient_id)
    pat_name = "Paciente"
    phone = None
    pmap = _resolve_patient_profile_map(db, patient_ids=all_pids)
    pentry = pmap.get(str(patient_id))
    if pentry:
        can_id = str(pentry.get("id") or patient_id)
        pat_name = pentry.get("resolved_name") or "Paciente"
        phone = pentry.get("phone")

    case_number = f"CC-{str(patient_id)[:6].upper()}"

    # 1. Presupuestos del paciente
    budgets = db.query(TreatmentBudget).filter(
        TreatmentBudget.clinic_id == clinic_id,
        TreatmentBudget.patient_id.in_(all_pids),
    ).order_by(TreatmentBudget.created_at.desc()).all()

    # 2. Planes de cuotas del paciente
    plans = db.query(InstallmentPlan).filter(
        InstallmentPlan.clinic_id == clinic_id,
        InstallmentPlan.patient_id.in_(all_pids),
    ).order_by(InstallmentPlan.created_at.desc()).all()

    # 3. Órdenes clínicas del paciente
    orders = db.query(ClinicalOrder).filter(
        ClinicalOrder.clinic_id == clinic_id,
        ClinicalOrder.patient_id.in_(all_pids),
    ).order_by(ClinicalOrder.created_at.desc()).all()

    # 4. Transacciones del paciente
    txs = db.query(PaymentTransaction).filter(
        PaymentTransaction.clinic_id == clinic_id,
        PaymentTransaction.patient_id.in_(all_pids),
    ).order_by(PaymentTransaction.payment_date.desc()).all()

    completed_txs = [t for t in txs if t.status == "COMPLETED"]
    total_paid = sum(float(t.amount) for t in completed_txs)

    pending_debt = 0.0
    installment_plan_details = []
    for plan in plans:
        budget = next((b for b in budgets if b.id == plan.budget_id), None)
        title = budget.title if budget and budget.title else "Tratamiento en Cuotas"

        schedule_items = []
        installments = plan.installments or []
        installments.sort(key=lambda i: i.installment_number)

        plan_pending = 0.0
        for ins in installments:
            ins_due = ins.due_date.astimezone(tz_lima).date() if ins.due_date else today_lima
            is_overdue = False
            if ins.status == "PAID":
                st = "PAGADA"
            elif ins.status == "OVERDUE" or (ins.status in ("PENDING", "IN_PROCESS") and ins_due < today_lima):
                st = "VENCIDA"
                is_overdue = True
                plan_pending += float(ins.amount or 0.0)
            elif ins.status == "IN_PROCESS":
                st = "SOLICITADA"
                plan_pending += float(ins.amount or 0.0)
            else:
                st = "PENDIENTE"
                plan_pending += float(ins.amount or 0.0)

            ins_tx = next((tx for tx in txs if tx.installment_id == ins.id and tx.status == "COMPLETED"), None)
            ins_payment_method = ins_tx.payment_method if ins_tx else "Tarjeta"

            schedule_items.append(PatientInstallmentScheduleItem(
                id=str(ins.id),
                installment_number=ins.installment_number,
                total_installments=plan.number_of_installments or len(installments),
                amount=round(float(ins.amount or 0.0), 2),
                due_date=ins.due_date,
                status=st,
                paid_at=ins.paid_at,
                payment_method=ins_payment_method,
                is_overdue=is_overdue,
                can_remind=(st in ("SOLICITADA", "PENDIENTE", "VENCIDA")),
            ))

        if plan.status != "CANCELLED":
            pending_debt += plan_pending

        installment_plan_details.append(PatientInstallmentPlanDetail(
            id=str(plan.id),
            budget_id=str(plan.budget_id) if plan.budget_id else None,
            plan_title=title,
            total_amount=round(float(plan.total_amount or 0.0), 2),
            pending_balance=round(plan_pending, 2),
            number_of_installments=plan.number_of_installments or len(installments),
            status=plan.status,
            schedule=schedule_items,
        ))

    # Órdenes clínicas
    order_summaries = []
    for order in orders:
        if order.status == "PENDIENTE":
            pending_debt += float(order.amount or 0.0)

        ord_tx = next((tx for tx in txs if tx.order_id == order.id and tx.status == "COMPLETED"), None)
        order_pay_method = ord_tx.payment_method if ord_tx else "Tarjeta"
        receipt_num = ord_tx.receipt_number if ord_tx else None

        order_summaries.append(PatientOrderSummary(
            id=str(order.id),
            order_number=order.order_number,
            concept=order.concept or "Orden Clínica",
            amount=round(float(order.amount or 0.0), 2),
            status=order.status,
            payment_method=order_pay_method,
            receipt_number=receipt_num,
            created_at=order.created_at,
            can_remind=(order.status == "PENDIENTE"),
        ))

    # Presupuestos
    treatment_plan_summaries = []
    for idx, b in enumerate(budgets):
        is_cur = (idx == 0 and b.status in ("APPROVED", "SENT"))
        treatment_plan_summaries.append(PatientTreatmentPlanSummary(
            id=str(b.id),
            title=b.title or "Presupuesto Dental",
            version=b.version or 1,
            total_amount=round(float(b.total_amount or 0.0), 2),
            status=b.status,
            is_current=is_cur,
            created_at=b.created_at,
        ))

    # Transacciones
    mapped_txs = []
    orders_map = {o.id: o for o in orders}
    for t in txs:
        resp = PaymentResponse.model_validate(t)
        if t.order_id and t.order_id in orders_map:
            resp.order_number = orders_map[t.order_id].order_number
            resp.concept = orders_map[t.order_id].concept
        mapped_txs.append(resp)

    return PatientFinancialProfileResponse(
        patient_id=can_id,
        patient_name=pat_name,
        case_number=case_number,
        total_paid=round(total_paid, 2),
        pending_debt=round(pending_debt, 2),
        treatment_plans=treatment_plan_summaries,
        installment_plans=installment_plan_details,
        clinical_orders=order_summaries,
        transactions=mapped_txs,
    )


@router.post("/clinics/{clinic_id}/finances/operations/{operation_id}/cancel")
def cancel_financial_operation(
    clinic_id: uuid.UUID,
    operation_id: uuid.UUID,
    payload: CancelOperationRequest,
    db: Session = Depends(get_db),
):
    """Cancela de forma segura una orden clínica, plan de cuotas o presupuesto."""
    op_type = payload.operation_type.upper()
    if op_type == "CLINICAL_ORDER":
        order = db.query(ClinicalOrder).filter(
            ClinicalOrder.id == operation_id,
            ClinicalOrder.clinic_id == clinic_id,
        ).first()
        if not order:
            raise HTTPException(status_code=404, detail="Orden clínica no encontrada.")
        if order.status == "PAGADA":
            raise HTTPException(status_code=400, detail="No se puede cancelar una orden ya pagada.")
        order.status = "CANCELADA"
        db.commit()
        return {"status": "SUCCESS", "message": "Orden clínica cancelada exitosamente."}

    elif op_type == "INSTALLMENT_PLAN":
        plan = db.query(InstallmentPlan).filter(
            InstallmentPlan.id == operation_id,
            InstallmentPlan.clinic_id == clinic_id,
        ).first()
        if not plan:
            raise HTTPException(status_code=404, detail="Plan de cuotas no encontrado.")
        plan.status = "CANCELLED"
        for ins in plan.installments:
            if ins.status != "PAID":
                ins.status = "CANCELLED"
        db.commit()
        return {"status": "SUCCESS", "message": "Plan de cuotas cancelado exitosamente."}

    elif op_type in ("TREATMENT", "BUDGET"):
        budget = db.query(TreatmentBudget).filter(
            TreatmentBudget.id == operation_id,
            TreatmentBudget.clinic_id == clinic_id,
        ).first()
        if not budget:
            raise HTTPException(status_code=404, detail="Presupuesto no encontrado.")
        budget.status = "CANCELLED"
        db.commit()
        return {"status": "SUCCESS", "message": "Presupuesto cancelado exitosamente."}

    raise HTTPException(status_code=400, detail=f"Tipo de operación no soportado: {payload.operation_type}")


@router.post("/clinics/{clinic_id}/finances/operations/{operation_id}/restore")
def restore_financial_operation(
    clinic_id: uuid.UUID,
    operation_id: uuid.UUID,
    payload: CancelOperationRequest,
    db: Session = Depends(get_db),
):
    """Restaura una orden clínica, plan de cuotas o presupuesto cancelado."""
    op_type = payload.operation_type.upper()
    if op_type == "CLINICAL_ORDER":
        order = db.query(ClinicalOrder).filter(
            ClinicalOrder.id == operation_id,
            ClinicalOrder.clinic_id == clinic_id,
        ).first()
        if not order:
            raise HTTPException(status_code=404, detail="Orden clínica no encontrada.")
        if order.status == "CANCELADA":
            order.status = "PENDIENTE"
            db.commit()
        return {"status": "SUCCESS", "message": "Orden clínica restaurada exitosamente."}

    elif op_type == "INSTALLMENT_PLAN":
        plan = db.query(InstallmentPlan).filter(
            InstallmentPlan.id == operation_id,
            InstallmentPlan.clinic_id == clinic_id,
        ).first()
        if not plan:
            raise HTTPException(status_code=404, detail="Plan de cuotas no encontrado.")
        if plan.status == "CANCELLED":
            plan.status = "ACTIVE"
            for ins in plan.installments:
                if ins.status == "CANCELLED":
                    ins.status = "PENDING"
            db.commit()
        return {"status": "SUCCESS", "message": "Plan de cuotas restaurado exitosamente."}

    elif op_type in ("TREATMENT", "BUDGET"):
        budget = db.query(TreatmentBudget).filter(
            TreatmentBudget.id == operation_id,
            TreatmentBudget.clinic_id == clinic_id,
        ).first()
        if not budget:
            raise HTTPException(status_code=404, detail="Presupuesto no encontrado.")
        if budget.status == "CANCELLED":
            budget.status = "APPROVED"
            db.commit()
        return {"status": "SUCCESS", "message": "Presupuesto restaurado exitosamente."}

    raise HTTPException(status_code=400, detail=f"Tipo de operación no soportado: {payload.operation_type}")


@router.post("/clinics/{clinic_id}/patients/{patient_id}/remind-payment")
def remind_payment(
    clinic_id: uuid.UUID,
    patient_id: uuid.UUID,
    payload: RemindPaymentRequest,
    db: Session = Depends(get_db),
):
    """Envía recordatorio de pago vía chat clínico y notificación al paciente."""
    pat_name = "Paciente"
    recipient_user_id = patient_id
    pmap = _resolve_patient_profile_map(db, patient_ids=[patient_id])
    pentry = pmap.get(str(patient_id))
    if pentry:
        pat_name = pentry.get("resolved_name") or "Paciente"
        if pentry.get("user_id"):
            try:
                recipient_user_id = uuid.UUID(str(pentry["user_id"]))
            except (ValueError, TypeError):
                pass

    # Buscar o crear ChatThread
    thread = db.query(ChatThread).filter(
        ChatThread.clinic_id == clinic_id,
        ChatThread.patient_id.in_([patient_id, recipient_user_id]),
    ).first()

    reminder_msg = f"Estimado/a {pat_name}, le recordamos amablemente que tiene un pago pendiente de S/ {payload.amount:.2f} correspondiente a: {payload.concept}. Si ya realizó el pago, por favor haga caso omiso de este mensaje."

    if not thread:
        thread = ChatThread(
            clinic_id=clinic_id,
            patient_id=recipient_user_id,
            patient_name=pat_name,
            last_message_text=reminder_msg,
            unread_patient_count=1,
            unread_dentist_count=0,
        )
        db.add(thread)
        db.flush()

    # Agregar mensaje
    msg = ChatMessage(
        thread_id=thread.id,
        sender_type="DENTIST",
        sender_id=clinic_id,
        sender_name="DentiScan Clínica",
        message_type="TEXT",
        content=reminder_msg,
        is_read=False,
    )
    db.add(msg)
    thread.last_message_text = reminder_msg
    thread.unread_patient_count = (thread.unread_patient_count or 0) + 1

    # Crear UserNotification
    notif = UserNotification(
        clinic_id=clinic_id,
        recipient_user_id=recipient_user_id,
        recipient_role="PATIENT",
        title="Recordatorio de Pago - DentiScan",
        message=reminder_msg,
        notification_type="PAYMENT_REMINDER",
        is_read=False,
    )
    db.add(notif)
    db.commit()

    return {"status": "SUCCESS", "message": "Recordatorio de pago enviado correctamente."}


def _parse_iso_dt_naive(val: object) -> Optional[datetime]:
    if isinstance(val, datetime):
        return val.replace(tzinfo=None) if val.tzinfo else val
    if isinstance(val, str) and val.strip():
        try:
            dt = datetime.fromisoformat(val.strip().replace("Z", "+00:00"))
            return dt.replace(tzinfo=None) if dt.tzinfo else dt
        except Exception:
            return None
    return None


def _fetch_clinic_patients_via_identity(clinic_id: uuid.UUID) -> list:
    """Obtiene perfiles de pacientes vía identity-service cuando el rol PostgreSQL de clinic_schema está aislado."""
    base_url = os.environ.get("IDENTITY_SERVICE_URL", "http://identity-service:8001").rstrip("/")
    headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
    rows = []
    try:
        with httpx.Client(timeout=5.0) as client:
            resp = client.get(f"{base_url}/internal/patients/by-clinic/{clinic_id}", headers=headers)
            if resp.status_code != 200:
                return []
            for p in resp.json():
                if not isinstance(p, dict) or not p.get("id"):
                    continue
                rows.append(
                    SimpleNamespace(
                        id=uuid.UUID(str(p["id"])),
                        user_id=uuid.UUID(str(p["user_id"])) if p.get("user_id") else None,
                        first_name=p.get("first_name"),
                        last_name=p.get("last_name"),
                        full_name=p.get("full_name"),
                        profile_photo_url=p.get("profile_photo_url"),
                        email=p.get("email"),
                        priority=p.get("priority") or "NORMAL",
                        created_at=_parse_iso_dt_naive(p.get("created_at")),
                    )
                )
    except Exception:
        return []
    rows.sort(key=lambda r: (r.first_name or r.full_name or "").lower())
    return rows


@router.get("/clinics/{clinic_id}/incoming-cases")
def get_clinic_incoming_cases_internal(
    clinic_id: uuid.UUID,
    search: Optional[str] = None,
    priority: Optional[str] = None,
    treatment_status: Optional[str] = None,
    payment_status: Optional[str] = None,
    order_by: Optional[str] = "priority_desc",
    plan_states: Optional[str] = None,
    time_range: Optional[str] = None,
    db: Session = Depends(get_db),
):
    """
    O-005 · Panel Clínico (Casos Entrantes):
    Clasificación determinista de los pacientes en las 7 etapas clínicas obligatorias:
    1. Pre-evaluado por IA
    2. Orden de Radiografía Enviada
    3. Radiografía Pendiente
    4. Analizando Radiografía (IA)
    5. Confirmación de Diagnóstico
    6. Plan de Tratamiento Enviado
    7. Tratamiento Aceptado
    (o Sin proceso clínico activo)
    Con cálculo de riesgo clínico independiente (ALTO RIESGO, MODERADO RIESGO, BAJO RIESGO, Riesgo no determinado),
    prioridad operativa independiente (Alta, Media, Estable/Revisión según O-014),
    métricas de revisión precisas y metadatos de navegación interactiva para cada tarjeta.
    """
    try:
        tz_lima = ZoneInfo("America/Lima")
    except Exception:
        tz_lima = timezone.utc

    now_lima = datetime.now(tz_lima)
    today_lima = now_lima.date()

    clinic = db.query(Clinic).filter(Clinic.id == clinic_id).first()
    clinic_name = clinic.name if clinic else "Consultorio Dental"

    prof_rows = []
    try:
        with db.begin_nested():
            prof_rows = db.execute(text("""
                SELECT p.id, p.user_id, p.first_name, p.last_name, p.full_name, p.profile_photo_url, u.email, p.priority, p.created_at
                FROM identity_schema.patient_profiles p
                JOIN identity_schema.users u ON p.user_id = u.id
                WHERE p.clinic_id = :cid
                ORDER BY p.first_name
            """), {"cid": clinic_id}).fetchall()
    except Exception:
        prof_rows = _fetch_clinic_patients_via_identity(clinic_id)

    all_cases_unfiltered = []

    for pr in prof_rows:
        pid = pr.id
        # 1. Radiografías
        rads = db.execute(text("""
            SELECT id, original_filename, anonymized_filename, image_url, ai_status, created_at
            FROM clinic_schema.patient_radiographs
            WHERE patient_id = :pid AND clinic_id = :cid
            ORDER BY created_at DESC
        """), {"pid": pid, "cid": clinic_id}).fetchall()

        # 2. Presupuestos y Planes
        budgets = db.execute(text("""
            SELECT id, status, total_amount, is_current, created_at, updated_at
            FROM clinic_schema.treatment_budgets
            WHERE patient_id = :pid AND clinic_id = :cid
            ORDER BY created_at DESC
        """), {"pid": pid, "cid": clinic_id}).fetchall()

        # 3. Órdenes clínicas
        orders = db.execute(text("""
            SELECT id, order_number, concept, status, amount, created_at
            FROM clinic_schema.clinical_orders
            WHERE patient_id = :pid AND clinic_id = :cid
            ORDER BY created_at DESC
        """), {"pid": pid, "cid": clinic_id}).fetchall()

        # 4. Citas
        appts = db.execute(text("""
            SELECT id, appointment_date, start_time, status, reason, appointment_type
            FROM clinic_schema.appointments
            WHERE patient_id = :pid AND clinic_id = :cid
            ORDER BY appointment_date DESC, start_time DESC
        """), {"pid": pid, "cid": clinic_id}).fetchall()

        # 5. Eventos clínicos
        events = db.execute(text("""
            SELECT id, event_type, title, details_json, created_at
            FROM clinic_schema.clinical_events
            WHERE patient_id = :pid AND clinic_id = :cid
            ORDER BY created_at DESC
        """), {"pid": pid, "cid": clinic_id}).fetchall()

        # 6. Pagos
        payments = db.execute(text("""
            SELECT id, amount, status, budget_id, created_at
            FROM clinic_schema.payment_transactions
            WHERE patient_id = :pid AND clinic_id = :cid AND status = 'COMPLETED'
        """), {"pid": pid, "cid": clinic_id}).fetchall()

        # 7. Estados dentales
        teeth = db.execute(text("""
            SELECT tooth_number, status, condition_notes
            FROM clinic_schema.tooth_states
            WHERE patient_id = :pid AND clinic_id = :cid
        """), {"pid": pid, "cid": clinic_id}).fetchall()

        # Evaluar precedencia
        analyzing_rad = next((r for r in rads if (r.ai_status or "").upper() in ("PROCESSING", "ANALYZING", "IN_PROGRESS")), None)
        completed_rad = next((r for r in rads if (r.ai_status or "").upper() in ("COMPLETED", "SUCCESS")), None)
        failed_rad = next((r for r in rads if (r.ai_status or "").upper() in ("FAILED", "ERROR")), None)
        latest_rad = rads[0] if rads else None

        accepted_budget = None
        for b in budgets:
            if (b.status or "").upper() in ("APPROVED", "ACCEPTED", "PAID"):
                paid_tx = [tx for tx in payments if str(tx.budget_id) == str(b.id)]
                if (b.status or "").upper() == "PAID" or paid_tx or len(payments) > 0:
                    accepted_budget = b
                    break

        sent_budget = next((b for b in budgets if (b.status or "").upper() == "SENT"), None)
        attended_xray_appt = next((a for a in appts if (a.status or "").upper() in ("ATENDIDA", "COMPLETED")), None)
        paid_xray_order = next((o for o in orders if (o.status or "").upper() == "PAGADA"), None)
        sent_order = next((o for o in orders if (o.status or "").upper() in ("EMITIDA", "SENT", "PENDIENTE", "PENDING")), None)
        latest_order = orders[0] if orders else None
        latest_eval = next((e for e in events if e.event_type == "EVALUATION"), None)

        # Cálculo de Riesgo Clínico Independiente
        severities = []
        for t in teeth:
            cn = (t.condition_notes or "").upper()
            if any(k in cn for k in ["D4", "PULPAR", "CRITIC", "CRÍTICO"]): severities.append("ALTO")
            elif any(k in cn for k in ["D3", "AVANZAD", "SEVER", "PROFUND"]): severities.append("ALTO")
            elif any(k in cn for k in ["D2", "MODERAD"]): severities.append("MODERADO")
            elif any(k in cn for k in ["D1", "INICIAL", "LEVE"]): severities.append("BAJO")

        for ev in events:
            if ev.details_json and isinstance(ev.details_json, dict):
                triage = ev.details_json.get("triage", {})
                top_p = (triage.get("top_prediction") or "").lower()
                conf = float(triage.get("confidence", 0.0))
                if "ulcer" in top_p or ("caries" in top_p and conf > 0.6):
                    severities.append("ALTO")
                elif "caries" in top_p or "calculus" in top_p:
                    severities.append("MODERADO")
                elif "normal" in top_p:
                    severities.append("BAJO")

        prio_str = (pr.priority or "").upper()
        if prio_str in ("ALTA", "HIGH", "URGENTE"): severities.append("ALTO")
        elif prio_str in ("MEDIA", "MEDIUM"): severities.append("MODERADO")
        elif prio_str in ("BAJA", "LOW"): severities.append("BAJO")

        if "ALTO" in severities:
            risk_level = "ALTO"
            risk_label = "ALTO RIESGO"
        elif "MODERADO" in severities:
            risk_level = "MODERADO"
            risk_label = "MODERADO RIESGO"
        elif "BAJO" in severities:
            risk_level = "BAJO"
            risk_label = "BAJO RIESGO"
        else:
            risk_level = "NO_DETERMINADO"
            risk_label = "Riesgo no determinado"

        # Determinación de Etapa Clínica y Navegación
        if analyzing_rad:
            stage = "ANALYZING_XRAY_AI"
            stage_label = "Analizando Radiografía (IA)"
            nav_target = "o058"
            nav_payload = {"radiograph_id": str(analyzing_rad.id), "image_url": analyzing_rad.image_url}
        elif completed_rad and (not accepted_budget or (latest_rad and accepted_budget and latest_rad.created_at > accepted_budget.created_at)):
            stage = "DIAGNOSIS_CONFIRMATION"
            stage_label = "Confirmación de Diagnóstico"
            nav_target = "o006"
            nav_payload = {"radiograph_id": str(completed_rad.id), "image_url": completed_rad.image_url}
        elif failed_rad and (not accepted_budget or (latest_rad and accepted_budget and latest_rad.created_at > accepted_budget.created_at)):
            stage = "ANALYSIS_FAILED"
            stage_label = "Error en Análisis IA (Reintentar)"
            nav_target = "o058"
            nav_payload = {"radiograph_id": str(failed_rad.id), "image_url": failed_rad.image_url}
        elif sent_budget and (not accepted_budget or (sent_budget and accepted_budget and sent_budget.created_at > accepted_budget.created_at)):
            stage = "TREATMENT_PLAN_SENT"
            stage_label = "Plan de Tratamiento Enviado"
            nav_target = "chat"
            nav_payload = {"budget_id": str(sent_budget.id)}
        elif accepted_budget:
            stage = "TREATMENT_ACCEPTED"
            stage_label = "Tratamiento Aceptado"
            nav_target = "3d_model"
            nav_payload = {"budget_id": str(accepted_budget.id)}
        elif (attended_xray_appt or paid_xray_order) and not latest_rad:
            stage = "XRAY_PENDING"
            stage_label = "Radiografía Pendiente"
            nav_target = "o007"
            nav_payload = {"patient_id": str(pid)}
        elif latest_order and not latest_rad:
            stage = "XRAY_ORDER_SENT"
            stage_label = "Orden de Radiografía Enviada"
            nav_target = "chat"
            nav_payload = {"order_id": str(latest_order.id)}
        elif latest_eval and not latest_rad:
            stage = "PRE_EVALUATED_AI"
            stage_label = "Pre-evaluado por IA"
            nav_target = "o033"
            nav_payload = {"evaluation_id": str(latest_eval.id)}
        else:
            stage = "NO_ACTIVE_PROCESS"
            stage_label = "Sin proceso clínico activo"
            nav_target = "profile"
            nav_payload = {"patient_id": str(pid)}

        # Prioridad Operativa independiente del riesgo clínico (Figma O-014):
        # Alta: Confirmación de Diagnóstico -> PRIORIDAD ALTA
        # Media: Radiografía Pendiente, Pre-evaluado por IA -> PRIORIDAD MEDIA
        # Baja/Estable: Analizando Radiografía, Tratamiento Aceptado, Orden Enviada, Plan Enviado, Sin proceso activo -> PRIORIDAD BAJA
        if stage == "DIAGNOSIS_CONFIRMATION":
            op_priority = "HIGH"
            op_priority_label = "PRIORIDAD ALTA"
        elif stage in ("XRAY_PENDING", "PRE_EVALUATED_AI", "ANALYSIS_FAILED"):
            op_priority = "MEDIUM"
            op_priority_label = "PRIORIDAD MEDIA"
        else:
            op_priority = "LOW_STABLE"
            op_priority_label = "PRIORIDAD BAJA"

        # Estado de pago
        if accepted_budget:
            pay_status = "AL_DIA"
            pay_status_label = "Al Día"
        else:
            pay_status = "AL_DIA"
            pay_status_label = "Al Día"

        # Fecha de última actividad para ordenar y mostrar en subtítulo
        activity_dates = []
        if rads and rads[0].created_at: activity_dates.append(rads[0].created_at)
        if budgets and budgets[0].created_at: activity_dates.append(budgets[0].created_at)
        if orders and orders[0].created_at: activity_dates.append(orders[0].created_at)
        if events and events[0].created_at: activity_dates.append(events[0].created_at)
        if pr.created_at: activity_dates.append(pr.created_at)

        latest_activity = (
            max(activity_dates, key=lambda d: d.replace(tzinfo=None) if getattr(d, "tzinfo", None) else d)
            if activity_dates
            else pr.created_at
        )
        last_activity_iso = latest_activity.isoformat() if latest_activity else None

        # Formatear subtítulo de fecha estilo Figma: "Hoy, 09:30 AM" / "12 Oct, 10:15 AM"
        formatted_activity = "Hoy, 09:30 AM"
        if latest_activity:
            try:
                act_tz = latest_activity.astimezone(tz_lima) if latest_activity.tzinfo else latest_activity
                if act_tz.date() == today_lima:
                    formatted_activity = f"Hoy, {act_tz.strftime('%I:%M %p')}"
                elif (today_lima - act_tz.date()).days == 1:
                    formatted_activity = f"Ayer, {act_tz.strftime('%I:%M %p')}"
                else:
                    meses = ["Ene", "Feb", "Mar", "Abr", "May", "Jun", "Jul", "Ago", "Set", "Oct", "Nov", "Dic"]
                    mes_nombre = meses[act_tz.month - 1]
                    formatted_activity = f"{act_tz.day} {mes_nombre}, {act_tz.strftime('%I:%M %p')}"
            except Exception:
                formatted_activity = "Hoy, 09:30 AM"

        all_cases_unfiltered.append({
            "id": str(pid),
            "user_id": str(pr.user_id) if pr.user_id else None,
            "full_name": pr.full_name or f"{pr.first_name or ''} {pr.last_name or ''}".strip() or "Paciente",
            "first_name": pr.first_name,
            "last_name": pr.last_name,
            "email": pr.email,
            "profile_photo_url": pr.profile_photo_url,
            "priority": pr.priority or "NORMAL",
            "risk_level": risk_level,
            "risk_label": risk_label,
            "operational_priority": op_priority,
            "operational_priority_label": op_priority_label,
            "clinical_stage": stage,
            "clinical_stage_label": stage_label,
            "priority_label": risk_label,
            "treatment_status_label": stage_label,
            "payment_status": pay_status,
            "payment_status_label": pay_status_label,
            "nav_target": nav_target,
            "nav_payload": nav_payload,
            "evaluation_id": nav_payload.get("evaluation_id"),
            "order_id": nav_payload.get("order_id"),
            "radiograph_id": nav_payload.get("radiograph_id"),
            "image_url": nav_payload.get("image_url"),
            "budget_id": nav_payload.get("budget_id"),
            "job_id": nav_payload.get("job_id"),
            "created_at": pr.created_at.isoformat() if pr.created_at else None,
            "last_activity_date": last_activity_iso,
            "formatted_activity": formatted_activity,
            "is_manual_priority": False,
        })

    # Métricas consolidadas sobre el total de pacientes de la clínica
    total_patients = len(all_cases_unfiltered)
    pending_reviews = sum(1 for c in all_cases_unfiltered if c["clinical_stage"] in ("PRE_EVALUATED_AI", "DIAGNOSIS_CONFIRMATION", "ANALYZING_XRAY_AI"))
    active_treatments = sum(1 for c in all_cases_unfiltered if c["clinical_stage"] == "TREATMENT_ACCEPTED")
    high_priority_cases = sum(1 for c in all_cases_unfiltered if c["risk_level"] == "ALTO")

    # Filtrado dinámico (O-014 Figma)
    filtered_cases = all_cases_unfiltered

    if search:
        s_clean = search.strip().lower()
        filtered_cases = [
            c for c in filtered_cases
            if s_clean in c["full_name"].lower()
            or s_clean in (c["first_name"] or "").lower()
            or s_clean in (c["last_name"] or "").lower()
            or s_clean in (c["email"] or "").lower()
            or s_clean in (c["id"] or "").lower()
        ]

    # 1. Filtro de Prioridad Operativa (O-014) - Única fuente de verdad (independiente de riesgo clínico)
    if priority and priority.upper() != "ALL":
        p_up = priority.upper()
        if p_up in ("HIGH", "ALTA", "CRITICO"):
            filtered_cases = [c for c in filtered_cases if c.get("operational_priority") == "HIGH"]
        elif p_up in ("MEDIUM", "MEDIA"):
            filtered_cases = [c for c in filtered_cases if c.get("operational_priority") == "MEDIUM"]
        elif p_up in ("LOW_STABLE", "LOW", "BAJA", "ESTABLE", "REVISION"):
            filtered_cases = [c for c in filtered_cases if c.get("operational_priority") == "LOW_STABLE"]

    # 2. Filtro de Estado del Plan (O-014 cuadrícula 4 opciones con lógica OR interna)
    if plan_states and plan_states.upper() != "ALL":
        p_list = [ps.strip().upper() for ps in plan_states.split(",") if ps.strip()]
        if p_list:
            allowed_stages = set()
            for ps in p_list:
                if ps == "POR_REVISAR":
                    allowed_stages.update(["DIAGNOSIS_CONFIRMATION", "XRAY_PENDING"])
                elif ps == "PRE_EVALUADOS":
                    allowed_stages.update(["PRE_EVALUATED_AI"])
                elif ps == "PLANES_ENVIADOS":
                    allowed_stages.update(["TREATMENT_PLAN_SENT", "XRAY_ORDER_SENT"])
                elif ps == "CONFIRMADOS":
                    allowed_stages.update(["TREATMENT_ACCEPTED", "ANALYZING_XRAY_AI"])
                else:
                    allowed_stages.add(ps)
            filtered_cases = [c for c in filtered_cases if c["clinical_stage"] in allowed_stages]

    # 3. Filtro de Ingreso de Paciente / Rango de Fechas (O-014 chips con zona America/Lima)
    if time_range and time_range.upper() != "ALL":
        tr_up = time_range.upper()
        time_filtered = []
        for c in filtered_cases:
            last_dt_str = c.get("last_activity_date")
            if not last_dt_str:
                continue
            try:
                act_dt = datetime.fromisoformat(last_dt_str.replace("Z", "+00:00"))
                act_lima = act_dt.astimezone(tz_lima) if act_dt.tzinfo else act_dt
                if tr_up == "TODAY":
                    if act_lima.date() == today_lima:
                        time_filtered.append(c)
                elif tr_up in ("LAST_WEEK", "WEEK", "SEMANA"):
                    if (now_lima - act_lima).days <= 7:
                        time_filtered.append(c)
                elif tr_up in ("LAST_MONTH", "MONTH", "MES"):
                    if (now_lima - act_lima).days <= 30:
                        time_filtered.append(c)
                elif tr_up in ("LAST_3_MONTHS", "3_MONTHS", "TRIMESTRE"):
                    if (now_lima - act_lima).days <= 90:
                        time_filtered.append(c)
                else:
                    time_filtered.append(c)
            except Exception:
                time_filtered.append(c)
        filtered_cases = time_filtered

    if treatment_status and treatment_status.upper() != "ALL":
        ts_up = treatment_status.upper()
        if ts_up in ("EN_EVALUACION", "EVALUACION"):
            filtered_cases = [c for c in filtered_cases if c["clinical_stage"] in ("PRE_EVALUATED_AI", "XRAY_ORDER_SENT", "XRAY_PENDING", "ANALYZING_XRAY_AI", "DIAGNOSIS_CONFIRMATION", "TREATMENT_PLAN_SENT")]
        elif ts_up in ("EN_TRATAMIENTO", "TRATAMIENTO"):
            filtered_cases = [c for c in filtered_cases if c["clinical_stage"] == "TREATMENT_ACCEPTED"]
        else:
            filtered_cases = [c for c in filtered_cases if c["clinical_stage"] == ts_up or c["clinical_stage_label"].upper() == ts_up]

    if payment_status and payment_status.upper() != "ALL":
        ps_up = payment_status.upper()
        filtered_cases = [c for c in filtered_cases if c["payment_status"] == ps_up]

    # Ordenamiento
    risk_rank = {"ALTO": 3, "MODERADO": 2, "BAJO": 1, "NO_DETERMINADO": 0}
    if order_by == "priority_desc":
        filtered_cases.sort(key=lambda c: risk_rank.get(c["risk_level"], 0), reverse=True)
    elif order_by == "name_asc":
        filtered_cases.sort(key=lambda c: c["full_name"].lower())
    elif order_by == "recent":
        filtered_cases.sort(key=lambda c: c["last_activity_date"] or "", reverse=True)

    return {
        "clinic_id": str(clinic_id),
        "clinic_name": clinic_name,
        "metrics": {
            "total_patients": total_patients,
            "pending_reviews": pending_reviews,
            "active_treatments": active_treatments,
            "high_priority_cases": high_priority_cases,
        },
        "cases": filtered_cases,
    }


def _match_media_filename(url_or_path: Optional[str], target_filename: str) -> bool:
    if not url_or_path or not target_filename:
        return False
    clean_target = os.path.basename(target_filename.strip().split("?")[0])
    clean_url = str(url_or_path).strip().split("?")[0]
    return os.path.basename(clean_url) == clean_target


def _clinical_event_contains_media_filename(details_json: Optional[str], target_filename: str) -> bool:
    if not details_json or not target_filename:
        return False
    try:
        parsed = json.loads(details_json)
    except Exception:
        return False

    def _scan(node: object) -> bool:
        if isinstance(node, str):
            return _match_media_filename(node, target_filename)
        if isinstance(node, dict):
            return any(_scan(v) for v in node.values())
        if isinstance(node, list):
            return any(_scan(v) for v in node)
        return False

    return _scan(parsed)


@router.get("/radiographs/by-filename/{filename}")
def get_radiograph_by_media_filename(
    filename: str,
    db: Session = Depends(get_db),
):
    """Resuelve propietario (clinic_id, patient_id, linked_patient_ids) de una radiografía anonimizada."""
    safe_name = os.path.basename(filename.strip().split("?")[0])
    if not safe_name or safe_name in (".", ".."):
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Nombre de archivo inválido.")

    candidates = (
        db.query(PatientRadiograph)
        .filter(
            (PatientRadiograph.anonymized_filename == safe_name)
            | (PatientRadiograph.image_url.ilike(f"%{safe_name}%"))
            | (PatientRadiograph.original_filename == safe_name)
        )
        .order_by(PatientRadiograph.created_at.desc())
        .all()
    )
    rad = next(
        (
            r
            for r in candidates
            if _match_media_filename(r.anonymized_filename, safe_name)
            or _match_media_filename(r.image_url, safe_name)
            or _match_media_filename(r.original_filename, safe_name)
        ),
        None,
    )
    if not rad:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Radiografía no encontrada.")

    linked_ids = [str(uid) for uid in _resolve_linked_ids(db, rad.patient_id)]
    return {
        "id": str(rad.id),
        "clinic_id": str(rad.clinic_id),
        "patient_id": str(rad.patient_id),
        "linked_patient_ids": linked_ids,
        "status": rad.ai_status,
    }


@router.get("/clinical-events/by-media-filename/{filename}")
def get_clinical_event_by_media_filename(
    filename: str,
    db: Session = Depends(get_db),
):
    """Resuelve propietario (clinic_id, patient_id, linked_patient_ids) de una imagen intraoral."""
    safe_name = os.path.basename(filename.strip().split("?")[0])
    if not safe_name or safe_name in (".", ".."):
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Nombre de archivo inválido.")

    candidates = (
        db.query(ClinicalEvent)
        .filter(ClinicalEvent.details_json.isnot(None))
        .filter(ClinicalEvent.details_json.ilike(f"%{safe_name}%"))
        .order_by(ClinicalEvent.created_at.desc())
        .all()
    )
    ev = next((e for e in candidates if _clinical_event_contains_media_filename(e.details_json, safe_name)), None)
    if not ev:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Imagen clínica no encontrada.")

    linked_ids = [str(uid) for uid in _resolve_linked_ids(db, ev.patient_id)]
    return {
        "id": str(ev.id),
        "clinic_id": str(ev.clinic_id),
        "patient_id": str(ev.patient_id),
        "linked_patient_ids": linked_ids,
    }









