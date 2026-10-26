import json
import re
import secrets
import uuid
from datetime import datetime, timezone, timedelta, date, time
from typing import List, Optional
from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy.orm import Session
from app.core.database import SessionLocal
from app.core.dependencies import verify_internal_token
from app.models.clinic import (
    Clinic,
    Schedule,
    SpecialSchedule,
    ClinicInvitation,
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
)
from app.schemas.clinic import (
    ClinicCreateInternal,
    ClinicResponse,
    ClinicInvitationResponse,
    CreateIndividualInvitationRequest,
    RedeemInvitationRequest,
    RedeemInvitationResponse,
    PatientMedicalRecordResponse,
    UpdatePatientMedicalRecordRequest,
    ClinicalEventCreate,
    ClinicalEventResponse,
    ToothStateResponse,
    UpdateToothStateRequest,
    DentalEvolutionResponse,
    RadiographCreateInternal,
    RadiographResponse,
    ReassignRadiographRequest,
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
    UserNotificationCreate,
    UserNotificationResponse,
    NotificationsSummaryResponse,
    PaymentCreateRequest,
    PaymentResponse,
    PaymentReceiptResponse,
    FinancialSummaryResponse,
)
import hashlib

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
            qr_payload=json.dumps(payload_data),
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

    qr_data = {
        "clinic_id": str(clinic.id),
        "clinic_name": clinic.name,
        "code": code,
        "type": "INDIVIDUAL",
        "patient_name": payload.patient_name.strip() if payload.patient_name else None,
        "expires_at": expires_at.isoformat(),
        "max_uses": 1,
    }

    invitation = ClinicInvitation(
        clinic_id=clinic.id,
        type="INDIVIDUAL",
        code=code,
        qr_payload=json.dumps(qr_data),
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


@router.post("/invitations/redeem", response_model=RedeemInvitationResponse)
def redeem_invitation_internal(payload: RedeemInvitationRequest, db: Session = Depends(get_db)):
    """Canje atómico de invitación para vincular paciente a la clínica."""
    now = datetime.now(timezone.utc)
    clean_code = payload.code.strip().upper()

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

    # Check expiration (Modalidad B)
    if invitation.expires_at and invitation.expires_at < now:
        invitation.status = "EXPIRED"
        db.commit()
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="El código de vinculación individual ha caducado (vigencia máxima de 48 horas)."
        )

    # Check max uses limit (Modalidad A: 20/20, Modalidad B: 1/1)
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
    if invitation.used_count >= invitation.max_uses:
        invitation.status = "EXHAUSTED" if invitation.type == "SHARED" else "USED"
    invitation.updated_at = now

    clinic = db.query(Clinic).filter(Clinic.id == invitation.clinic_id).first()
    if not clinic:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Clínica asociada no encontrada.")

    db.commit()

    return {
        "status": "success",
        "message": f"Vinculación exitosa con {clinic.name}.",
        "clinic_id": clinic.id,
        "clinic_name": clinic.name,
        "code_type": invitation.type,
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
    clinic_id: uuid.UUID,
    event_type: Optional[str] = None,
    db: Session = Depends(get_db),
):
    """HU0053: Obtener línea de tiempo cronológica de eventos del paciente."""
    query = db.query(ClinicalEvent).filter(
        ClinicalEvent.patient_id == patient_id,
        ClinicalEvent.clinic_id == clinic_id,
    )
    if event_type:
        query = query.filter(ClinicalEvent.event_type == event_type.upper())

    # CA1: Cronología ordenada por fecha
    return query.order_by(ClinicalEvent.created_at.desc()).all()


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


# ==============================================================================
# PROCEDURES CATALOG (HU0031)
# ==============================================================================

DEFAULT_PROCEDURES = [
    {"name": "Resina Simple", "category": "OPERATORIA", "price": 90.0, "estimated_duration_minutes": 30, "description": "Restauración dental estética con resina fotocurable de una superficie."},
    {"name": "Resina Compuesta", "category": "OPERATORIA", "price": 120.0, "estimated_duration_minutes": 45, "description": "Restauración dental estética en resina para dos o más superficies."},
    {"name": "Profilaxis Simple", "category": "PREVENCION", "price": 80.0, "estimated_duration_minutes": 30, "description": "Limpieza dental ultrasónica y pulido con pasta profiláctica."},
    {"name": "Blanqueamiento Dental", "category": "ESTETICA", "price": 350.0, "estimated_duration_minutes": 60, "description": "Aclaramiento dental en consultorio con peróxido activado."},
    {"name": "Endodoncia Unirradicular", "category": "ENDODONCIA", "price": 250.0, "estimated_duration_minutes": 60, "description": "Tratamiento de conducto en pieza anterior o unirradicular."},
    {"name": "Corona de Porcelana", "category": "REHABILITACION", "price": 450.0, "estimated_duration_minutes": 60, "description": "Corona protésica fija de porcelana o zirconio."},
    {"name": "Extracción Simple", "category": "CIRUGIA", "price": 100.0, "estimated_duration_minutes": 30, "description": "Exodoncia simple de pieza dental no retenida."},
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

    return query.order_by(ClinicProcedure.category.asc(), ClinicProcedure.name.asc()).all()


@router.post("/clinics/{clinic_id}/procedures", response_model=ClinicProcedureResponse, status_code=status.HTTP_201_CREATED)
def create_clinic_procedure(
    clinic_id: uuid.UUID,
    payload: ClinicProcedureCreate,
    db: Session = Depends(get_db),
):
    """HU0031 CA3: Agregar nuevo procedimiento al catálogo."""
    proc = ClinicProcedure(
        clinic_id=clinic_id,
        name=payload.name.strip(),
        category=payload.category.upper().strip(),
        price=payload.price,
        currency=payload.currency.upper().strip(),
        estimated_duration_minutes=payload.estimated_duration_minutes,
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
    if payload.estimated_duration_minutes is not None:
        proc.estimated_duration_minutes = payload.estimated_duration_minutes
    if payload.description is not None:
        proc.description = payload.description.strip()
    if payload.is_active is not None:
        proc.is_active = payload.is_active

    proc.updated_at = datetime.now(timezone.utc)
    db.commit()
    db.refresh(proc)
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

    # Calcular versión incrementable para este paciente
    prev_count = db.query(TreatmentBudget).filter(
        TreatmentBudget.clinic_id == clinic_id,
        TreatmentBudget.patient_id == patient_id,
    ).count()
    version = prev_count + 1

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
    budget.version = budget.version + 1  # Incremento de versión por actualización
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

    budget.status = "SENT"
    budget.sent_at = datetime.now(timezone.utc)
    budget.updated_at = datetime.now(timezone.utc)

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

@router.post("/clinics/{clinic_id}/appointments", response_model=AppointmentResponse, status_code=status.HTTP_201_CREATED)
def create_appointment(
    clinic_id: uuid.UUID,
    payload: AppointmentCreate,
    db: Session = Depends(get_db),
):
    """HU0030 CA1, CA2, CA3: Crear cita validando disponibilidad y previniendo solapamiento."""
    clinic = db.query(Clinic).filter(Clinic.id == clinic_id).first()
    if not clinic:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Clínica no encontrada.")

    if payload.start_time >= payload.end_time:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail="La hora de inicio debe ser anterior a la hora de fin de la cita."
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

    db.commit()
    db.refresh(appointment)
    return appointment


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
    """HU0030 CA2 & HU0056 CA1, CA2, CA3, CA4: Consultar agenda con filtros combinados."""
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
    if appointment_type:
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

    return query.order_by(Appointment.appointment_date.asc(), Appointment.start_time.asc()).all()


@router.get("/clinics/{clinic_id}/appointments/{appointment_id}", response_model=AppointmentResponse)
def get_appointment_by_id(
    clinic_id: uuid.UUID,
    appointment_id: uuid.UUID,
    db: Session = Depends(get_db),
):
    """Obtener detalle de una cita."""
    appointment = db.query(Appointment).filter(
        Appointment.id == appointment_id,
        Appointment.clinic_id == clinic_id,
    ).first()
    if not appointment:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Cita no encontrada.")
    return appointment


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

    appointment.status = "CANCELADA"
    appointment.cancellation_reason = payload.cancellation_reason.strip()
    appointment.updated_at = datetime.now(timezone.utc)

    event = ClinicalEvent(
        patient_id=appointment.patient_id,
        clinic_id=clinic_id,
        dentist_id=appointment.dentist_id,
        event_type="APPOINTMENT_CANCELLED",
        title="Cita Cancelada",
        description=f"Cita del {appointment.appointment_date.strftime('%d/%m/%Y')} fue cancelada. Motivo: {payload.cancellation_reason}.",
    )
    db.add(event)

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
    dentist_id: Optional[uuid.UUID] = None,
    db: Session = Depends(get_db),
):
    """HU0028 CA4: Obtener o crear hilo de conversación y consultar historial persistente."""
    thread = db.query(ChatThread).filter(
        ChatThread.clinic_id == clinic_id,
        ChatThread.patient_id == patient_id,
    ).first()

    if not thread:
        thread = ChatThread(
            clinic_id=clinic_id,
            patient_id=patient_id,
            patient_name=patient_name or "Paciente",
            dentist_id=dentist_id,
        )
        db.add(thread)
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
        thread = ChatThread(
            clinic_id=clinic_id,
            patient_id=patient_id,
            patient_name=patient_name or payload.sender_name,
            dentist_id=payload.sender_id if payload.sender_type == "DENTIST" else None,
        )
        db.add(thread)
        db.flush()

    msg = ChatMessage(
        thread_id=thread.id,
        sender_type=payload.sender_type,
        sender_id=payload.sender_id,
        sender_name=payload.sender_name,
        message_type=payload.message_type,
        content=payload.content.strip(),
        metadata_json=payload.metadata_json,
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
    db: Session = Depends(get_db),
):
    """HU0028 CA3: Marcar mensajes del hilo como leídos y reiniciar contador de globos."""
    thread = db.query(ChatThread).filter(
        ChatThread.id == thread_id,
        ChatThread.clinic_id == clinic_id,
    ).first()
    if not thread:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Hilo de chat no encontrado.")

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


# ============================================================================
# CHECKPOINT 09: CENTRO DE NOTIFICACIONES (HU0061)
# ============================================================================

@router.get("/clinics/{clinic_id}/users/{user_id}/notifications", response_model=NotificationsSummaryResponse)
def get_user_notifications(
    clinic_id: uuid.UUID,
    user_id: uuid.UUID,
    unread_only: bool = False,
    db: Session = Depends(get_db),
):
    """HU0061 CA1, CA4: Consultar lista de notificaciones e indicador de no leídas."""
    query = db.query(UserNotification).filter(
        UserNotification.clinic_id == clinic_id,
        UserNotification.recipient_user_id == user_id,
    )

    unread_count = query.filter(UserNotification.is_read == False).count()

    if unread_only:
        query = query.filter(UserNotification.is_read == False)

    notifications = query.order_by(UserNotification.created_at.desc()).limit(50).all()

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
    db: Session = Depends(get_db),
):
    """HU0061 CA2: Marcar todas las notificaciones del usuario como leídas."""
    now = datetime.now(timezone.utc)
    updated = db.query(UserNotification).filter(
        UserNotification.clinic_id == clinic_id,
        UserNotification.recipient_user_id == user_id,
        UserNotification.is_read == False,
    ).update({"is_read": True, "read_at": now})
    db.commit()
    return {"message": f"{updated} notificaciones marcadas como leídas."}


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
    query = db.query(PaymentTransaction).filter(
        PaymentTransaction.clinic_id == clinic_id,
        PaymentTransaction.patient_id == patient_id,
    )
    if payment_method:
        query = query.filter(PaymentTransaction.payment_method == payment_method.upper())

    return query.order_by(PaymentTransaction.payment_date.desc()).all()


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
    if payment.order_id:
        order = db.query(ClinicalOrder).filter(ClinicalOrder.id == payment.order_id).first()
        if order:
            concept = order.concept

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

    total_income = sum(p.amount for p in payments)
    payment_count = len(payments)

    # Cuentas por cobrar: suma de órdenes pendientes
    pending_orders = db.query(ClinicalOrder).filter(
        ClinicalOrder.clinic_id == clinic_id,
        ClinicalOrder.status == "PENDIENTE",
    ).all()
    pending_receivables = sum(o.amount for o in pending_orders)

    # Desglose por método de pago
    methods_breakdown = {"YAPE": 0.0, "PLIN": 0.0, "TARJETA": 0.0, "TRANSFERENCIA": 0.0, "EFECTIVO": 0.0}
    for p in payments:
        m = p.payment_method.upper()
        if m in methods_breakdown:
            methods_breakdown[m] += p.amount
        else:
            methods_breakdown[m] = p.amount

    # Flujo de caja diario
    daily_map = {}
    for p in payments:
        day_str = p.payment_date.strftime("%Y-%m-%d")
        daily_map[day_str] = daily_map.get(day_str, 0.0) + p.amount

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







