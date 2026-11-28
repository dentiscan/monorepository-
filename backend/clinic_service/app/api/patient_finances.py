from app.core.terms_catalog import validate_terms_consent, get_official_terms_text, TERMS_CATALOG, DEFAULT_TERMS_VERSION
import json
import re
import os
import uuid
import hashlib
from decimal import Decimal
from datetime import datetime, timezone, timedelta
from typing import Optional, List, Tuple, Any
from fastapi import APIRouter, Depends, HTTPException, status, Header, Query
from fastapi.responses import JSONResponse
from sqlalchemy.orm import Session
from sqlalchemy import or_, and_
from sqlalchemy.exc import IntegrityError
from app.core.config import settings
from app.services.culqi_client import (
    CulqiClient,
    CulqiError,
    CulqiCardDeclinedError,
    CulqiInvalidOtpError,
    CulqiInsufficientFundsError,
)
from app.services.mercadopago_client import (
    MercadoPagoClinicClient,
    MercadoPagoError,
    MercadoPagoPaymentDeclinedError,
    MercadoPagoInvalidOtpError,
    MercadoPagoInsufficientFundsError,
)
from app.services.payment_provider import (
    get_payment_provider,
    BasePaymentProvider,
    MercadoPagoProvider,
    CulqiProvider,
    MockPaymentProvider,
    PaymentResult,
)

from app.core.database import SessionLocal
from app.core.dependencies import verify_internal_token
from app.models.clinic import (
    ConsumedCardToken,
    PatientPaymentMethod,
    InstallmentPlan,
    Installment,
    PatientMerchantAuthorization,
    PatientMerchantAuthorizationEvent,
    PaymentTransaction,
    Clinic,
    TreatmentBudget,
    PatientTreatment,
    ClinicProcedure,
)
from app.schemas.patient_payments import (
    PatientPaymentMethodCreate,
    PatientPaymentMethodUpdate,
    PatientPaymentMethodResponse,
    PatientPaymentMethodsListResponse,
    InstallmentPlanCreate,
    InstallmentPlanResponse,
    InstallmentResponse,
    PayInstallmentRequest,
    MerchantAuthorizationCreate,
    CulqiWebhookPayload,
    MercadoPagoWebhookPayload,
)

router = APIRouter(
    prefix="/internal/patients",
    tags=["Patient Finances & Installments"],
    dependencies=[Depends(verify_internal_token)],
)


def get_db():
    db = SessionLocal()
    try:
        yield db
    finally:
        db.close()


def _is_synthetic_email(email: Optional[str]) -> bool:
    if not email or '@' not in email:
        return True
    norm = email.strip().lower()
    local_part, domain = norm.split('@', 1)
    if domain in ('example.com', 'dentiscan.pe'):
        return True
    return False


def _normalize_type(t: str) -> str:
    cleaned = t.strip().upper()
    if cleaned in ("CARD", "TARJETA"):
        return "TARJETA"
    if cleaned == "YAPE":
        return "YAPE"
    return cleaned


from app.core.identity_resolver import (
    check_patient_identity_ownership,
    resolve_linked_patient_ids as get_linked_patient_ids,
    resolve_patient_email as _resolve_patient_email_via_identity,
    resolve_user_account_status as _resolve_user_account_status,
)


def evaluate_installment_blocking(
    db: Session,
    user_id: uuid.UUID,
    patient_id: Optional[uuid.UUID] = None,
) -> Tuple[bool, Optional[str]]:
    """
    Evalúa si el paciente tiene operaciones financieras en proceso (Situación A),
    cuotas pendientes asociadas a un tratamiento (Situación B),
    o un tratamiento odontológico clínico actualmente en ejecución (Situación C).
    Desbloquea automáticamente cuando las restricciones expiren y no existan obligaciones pendientes.
    Mensaje oficial amigable: «Método de pago temporalmente protegido. [Motivo técnico]».
    """
    linked_ids = set(get_linked_patient_ids(db, user_id))
    if patient_id:
        linked_ids.update(get_linked_patient_ids(db, patient_id))
    id_list = list(linked_ids)
    if not id_list:
        id_list = [user_id]

    # 1. Situación A: Comprobar si hay transacciones pendientes de confirmación o conciliación
    pending_tx = (
        db.query(PaymentTransaction)
        .filter(
            PaymentTransaction.patient_id.in_(id_list),
            PaymentTransaction.status.in_(["PENDING", "PENDING_RECONCILIATION", "IN_PROCESS", "PROCESSING"])
        )
        .first()
    )
    if pending_tx:
        return True, "Método de pago temporalmente protegido. Tienes una operación financiera en proceso de confirmación."

    # 2. Situación C: Tratamiento odontológico clínico actualmente en ejecución
    # Solo protege si la duración estimada no ha vencido Y el paciente tiene obligaciones financieras con cuotas activas
    active_treatments = (
        db.query(PatientTreatment)
        .filter(
            PatientTreatment.patient_id.in_(id_list),
            PatientTreatment.status.in_(["IN_PROGRESS", "EN_CURSO", "EN_TRATAMIENTO"])
        )
        .all()
    )
    now_utc = datetime.now(timezone.utc)
    for tr in active_treatments:
        start_dt = tr.updated_at or tr.created_at
        if start_dt:
            if start_dt.tzinfo is None:
                start_dt = start_dt.replace(tzinfo=timezone.utc)
            duration_mins = 30
            if tr.procedure_id:
                proc = db.query(ClinicProcedure).filter(ClinicProcedure.id == tr.procedure_id).first()
                if proc:
                    if proc.estimated_duration_minutes and proc.estimated_duration_minutes > 0:
                        duration_mins = proc.estimated_duration_minutes
                    elif proc.duration_value and proc.duration_value > 0:
                        duration_mins = proc.duration_value
            end_estimated = start_dt + timedelta(minutes=duration_mins)
            # Solo protege durante la ventana real estimada de atención si además existen cuotas activas impagas
            if now_utc < end_estimated:
                has_active_unpaid_plan = db.query(InstallmentPlan).filter(
                    InstallmentPlan.patient_id.in_(id_list),
                    InstallmentPlan.status == "ACTIVE",
                    InstallmentPlan.pending_balance > Decimal("0.00")
                ).first()
                if has_active_unpaid_plan:
                    p_name = tr.procedure_name or "Tratamiento odontológico"
                    return True, f"Método de pago temporalmente protegido. Tienes un procedimiento odontológico en curso con cuotas activas: {p_name}."

    # 3. Situación B: Comprobar planes de cuotas activos y cuotas pendientes
    active_plans = (
        db.query(InstallmentPlan)
        .filter(InstallmentPlan.patient_id.in_(id_list), InstallmentPlan.status == "ACTIVE")
        .all()
    )

    if active_plans:
        has_overdue = False
        has_in_process = False
        unpaid_count = 0

        for plan in active_plans:
            installments = (
                db.query(Installment)
                .filter(Installment.plan_id == plan.id)
                .all()
            )
            for inst in installments:
                if inst.status == "OVERDUE":
                    has_overdue = True
                    unpaid_count += 1
                elif inst.status in ("IN_PROCESS", "PENDING_RECONCILIATION", "PROCESSING"):
                    has_in_process = True
                elif inst.status in ("PENDING", "PARTIAL"):
                    unpaid_count += 1

        if has_overdue:
            return True, "Método de pago temporalmente protegido. Tienes cuotas vencidas asociadas a tu plan de tratamiento."
        if has_in_process:
            return True, "Método de pago temporalmente protegido. Tienes una operación financiera en proceso de confirmación."
        if unpaid_count > 0:
            plural_str = "cuotas pendientes" if unpaid_count > 1 else "cuota pendiente"
            return True, f"Método de pago temporalmente protegido. Tienes {unpaid_count} {plural_str} con saldo pendiente por cancelar en tu plan de tratamiento."

    return False, None


# ============================================================================
# PATIENT PAYMENT METHODS CRUD (Relational in PostgreSQL)
# ============================================================================

@router.get("/{user_id}/payment-methods", response_model=PatientPaymentMethodsListResponse)
def get_patient_payment_methods(
    user_id: uuid.UUID,
    patient_id: Optional[uuid.UUID] = None,
        db: Session = Depends(get_db),
):
    """Consulta relacional de métodos de pago visibles (ACTIVE, LEGACY_UNVERIFIED) y estado de bloqueo."""
    is_blocked, block_reason = evaluate_installment_blocking(db, user_id, patient_id)

    records = (
        db.query(PatientPaymentMethod)
        .filter(
            PatientPaymentMethod.user_id.in_(get_linked_patient_ids(db, user_id)),
            PatientPaymentMethod.status.in_(["ACTIVE", "LEGACY_UNVERIFIED", "PHONE_REGISTERED_UNVERIFIED", "PENDING_VERIFICATION", "DEMO"]),
        )
        .order_by(PatientPaymentMethod.created_at.asc())
        .all()
    )

    methods: List[PatientPaymentMethodResponse] = []
    has_card = False
    has_yape = False

    for r in records:
        norm_type = _normalize_type(r.type)
        if norm_type == "TARJETA":
            has_card = True
        elif norm_type == "YAPE":
            has_yape = True

        methods.append(
            PatientPaymentMethodResponse(
                id=str(r.id),
                type=norm_type,
                brand=r.brand,
                last_four=r.last_four,
                holder=r.holder_name,
                exp_month=r.exp_month,
                exp_year=r.exp_year,
                phone_number=r.phone_number,
                subtype=r.yape_subtype or ("Autopago" if norm_type == "YAPE" else None),
                status=r.status,
                created_at=r.created_at.isoformat() if r.created_at else None,
            )
        )

    can_add_more = len(methods) < 2 and not is_blocked

    return PatientPaymentMethodsListResponse(
        methods=methods,
        is_blocked=is_blocked,
        block_reason=block_reason,
        has_card=has_card,
        has_yape=has_yape,
        can_add_more=can_add_more,
    )


@router.post("/{user_id}/payment-methods", status_code=status.HTTP_201_CREATED, response_model=PatientPaymentMethodResponse)
def create_patient_payment_method(
    user_id: uuid.UUID,
    payload: PatientPaymentMethodCreate,
    x_user_email: Optional[str] = Header(None, alias="X-User-Email"),
    db: Session = Depends(get_db),
):
    """Registro atómico y relacional de método de pago (Tarjeta o Yape)."""
    norm_type = _normalize_type(payload.type)

    # 1. Validación de bloqueo por cuotas (se permite si es verificación activa con código de aprobación)
    is_verifying = bool(payload.approval_code)
    if not is_verifying:
        is_blocked, block_reason = evaluate_installment_blocking(db, user_id, payload.patient_id)
        if is_blocked:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail=f"No puedes agregar métodos de pago mientras tengas pagos por cuotas activos. {block_reason or ''}".strip(),
            )

    # 2. Validación de límite de métodos (máx 1 tarjeta y 1 Yape activos)
    existing = (
        db.query(PatientPaymentMethod)
        .filter(
            PatientPaymentMethod.user_id == user_id,
            PatientPaymentMethod.status.in_(["ACTIVE", "LEGACY_UNVERIFIED", "PHONE_REGISTERED_UNVERIFIED", "PENDING_VERIFICATION", "DEMO"]),
        )
        .all()
    )

    unverified_to_replace = None
    for m in existing:
        if _normalize_type(m.type) == norm_type:
            if m.status in ("ACTIVE", "DEMO"):
                tipo_desc = "una tarjeta" if norm_type == "TARJETA" else "un Yape"
                verb_adj = "registrada" if norm_type == "TARJETA" else "registrado"
                raise HTTPException(
                    status_code=status.HTTP_409_CONFLICT,
                    detail=f"Ya tienes {tipo_desc} {verb_adj}. Debes eliminarlo antes de registrar uno nuevo.",
                )
            else:
                unverified_to_replace = m

    active_count = sum(1 for m in existing if m.status in ("ACTIVE", "DEMO") and m != unverified_to_replace)
    if active_count >= 2:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="Límite alcanzado: Máximo de métodos de pago permitidos alcanzado (1 Tarjeta y 1 Yape).",
        )

    # 3. Creación relacional y conversión Card on File en Culqi si viene un token de cliente (tkn_...)
    now = datetime.now(timezone.utc)
    final_token = payload.provider_token
    brand_detected = payload.brand or ("Visa" if norm_type == "TARJETA" else None)
    last_four_detected = payload.last_four

    # V14 (ID-14-01, ID-14-02): Identidad autenticada verificada del paciente desde JWT / BD
    auth_email = (x_user_email or "").strip().lower()
    if not auth_email or "@" not in auth_email or auth_email.endswith("@dentiscan.pe"):
        db_email = _resolve_patient_email_via_identity(db, user_id)
        if db_email and "@" in db_email and not db_email.endswith("@dentiscan.pe"):
            auth_email = db_email.strip().lower()

    # Si se va a registrar con Culqi (token de tarjeta), el email real autenticado es MANDATORIO
    if norm_type == "TARJETA" and final_token and final_token.startswith(("tkn_", "tok_")):
        if not auth_email or "@" not in auth_email or auth_email.endswith("@dentiscan.pe"):
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Email real autenticado del paciente requerido para registrar el medio de pago en la pasarela Culqi. Operación denegada.",
            )

    payer_email = auth_email or payload.payer_email

    # V8 (V7-A06): Rechazar identificadores cliente:tarjeta preformateados en el registro
    if final_token and ":" in final_token:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Formato de token no permitido. No se permiten identificadores cliente:tarjeta preformateados en el registro.",
        )

    is_demo = bool(
        final_token and (
            final_token.startswith("demo_")
            or final_token.startswith("tok_test_")
            or final_token.startswith("mock_")
            or "placeholder" in getattr(settings, "CULQI_SECRET_KEY", "")
            or "sample" in getattr(settings, "CULQI_SECRET_KEY", "")
        )
    )

    if is_demo and norm_type == "TARJETA":
        method_status = "ACTIVE"
        if not final_token or final_token.startswith(("tok_test_", "demo_", "mock_")):
            final_token = f"crd_qa_{last_four_detected or '4242'}"

    # V9 (V8-A05): Flujo unificado Card-on-File Culqi: una sola llamada y ACTIVE únicamente con respuesta oficial exitosa
    elif not is_demo and norm_type == "TARJETA" and final_token and final_token.startswith(("tkn_", "tok_")):
        has_culqi_keys = bool(
            settings.CULQI_SECRET_KEY
            and not any(k in settings.CULQI_SECRET_KEY for k in ("sample", "placeholder", "<", "your_"))
        )
        if not has_culqi_keys:
            # Sin credenciales Culqi: permanece en PENDING_VERIFICATION (Fail-Closed)
            method_status = "PENDING_VERIFICATION"
        else:
            try:
                culqi_client = CulqiClient(secret_key=settings.CULQI_SECRET_KEY)
                customer = culqi_client.create_customer(
                    first_name=(payload.holder_name or "Paciente").split()[0],
                    last_name=(payload.holder_name or "DentiScan").split()[-1],
                    email=payer_email,
                    metadata={"patient_id": str(user_id)}
                )
                if not customer or not isinstance(customer, dict) or not customer.get("id"):
                    raise HTTPException(
                        status_code=status.HTTP_502_BAD_GATEWAY,
                        detail="Respuesta inválida de Culqi: customer_id ausente.",
                    )
                customer_id = str(customer.get("id")).strip()
                if not customer_id or not customer_id.startswith(("cus_", "cst_")):
                    raise HTTPException(
                        status_code=status.HTTP_502_BAD_GATEWAY,
                        detail=f"Identificador de cliente Culqi inválido ('{customer_id}').",
                    )

                card_obj = culqi_client.create_card_on_file(customer_id=customer_id, token_id=final_token)
                if not card_obj or not isinstance(card_obj, dict):
                    raise HTTPException(
                        status_code=status.HTTP_502_BAD_GATEWAY,
                        detail="Respuesta inválida de Culqi al asociar tarjeta Card-on-File.",
                    )
                card_id = str(card_obj.get("id") or "").strip()
                if not card_id or not card_id.startswith(("crd_", "card_")):
                    raise HTTPException(
                        status_code=status.HTTP_502_BAD_GATEWAY,
                        detail=f"Culqi no retornó un identificador de tarjeta bancaria válido ('{card_id}'). No se puede activar el método.",
                    )

                final_token = card_id  # crd_test_...
                brand_detected = card_obj.get("source", {}).get("iin", {}).get("card_brand") or brand_detected
                last_four_detected = card_obj.get("source", {}).get("last_four") or last_four_detected
                method_status = "ACTIVE"
            except CulqiError as exc:
                raise HTTPException(
                    status_code=status.HTTP_400_BAD_REQUEST,
                    detail=f"Error al registrar tarjeta en Culqi: {exc.message}",
                )

    # V9 (V8-A06): Card-on-File real en Mercado Pago: asociación inmutable (patient_id, provider, customer_id)
    elif not is_demo and norm_type == "TARJETA" and final_token and (payload.provider == "MERCADOPAGO" or getattr(settings, "ACTIVE_PAYMENT_GATEWAY", "") == "MERCADOPAGO"):
        has_mp_keys = bool(
            settings.MERCADOPAGO_ACCESS_TOKEN
            and not any(k in settings.MERCADOPAGO_ACCESS_TOKEN for k in ("sample", "placeholder", "<", "your_"))
        )
        if not has_mp_keys:
            method_status = "PENDING_VERIFICATION"
        else:
            try:
                mp_client = MercadoPagoClinicClient(
                    access_token=settings.MERCADOPAGO_ACCESS_TOKEN,
                    public_key=settings.MERCADOPAGO_PUBLIC_KEY,
                    webhook_secret=settings.MERCADOPAGO_WEBHOOK_SECRET,
                )
                names = (payload.holder_name or "Paciente DentiScan").strip().split()
                first_n = names[0]
                last_n = names[-1] if len(names) > 1 else "DentiScan"

                # Comprobar si el paciente ya tiene un customer_id previamente asignado de manera duradera
                existing_pm = db.query(PatientPaymentMethod).filter(
                    PatientPaymentMethod.user_id == user_id,
                    PatientPaymentMethod.provider == "MERCADOPAGO",
                    PatientPaymentMethod.provider_token.isnot(None),
                    PatientPaymentMethod.provider_token.like("%:%")
                ).first()

                if existing_pm and ":" in existing_pm.provider_token:
                    cust_id = existing_pm.provider_token.split(":", 1)[0]
                else:
                    cust = mp_client.get_or_create_customer(
                        email=payer_email,
                        patient_id=str(user_id),
                        first_name=first_n,
                        last_name=last_n,
                    )
                    cust_id = cust.get("id")

                card_obj = mp_client.create_customer_card(customer_id=cust_id, card_token=final_token)
                card_id = card_obj.get("id")
                if not card_id:
                    raise HTTPException(
                        status_code=status.HTTP_400_BAD_REQUEST,
                        detail="Mercado Pago no retornó un identificador de tarjeta válido.",
                    )
                final_token = f"{cust_id}:{card_id}"
                brand_detected = card_obj.get("payment_method", {}).get("name") or brand_detected
                last_four_detected = card_obj.get("last_four_digits") or last_four_detected
                method_status = "ACTIVE"
            except MercadoPagoError as exc:
                raise HTTPException(
                    status_code=status.HTTP_400_BAD_REQUEST,
                    detail=f"Error al registrar tarjeta en Mercado Pago: {exc.message}",
                )
    elif norm_type == "YAPE":
        approval_code = getattr(payload, "approval_code", None)
        if approval_code:
            code_str = str(approval_code).strip()
            if code_str == "000000":
                raise HTTPException(
                    status_code=status.HTTP_400_BAD_REQUEST,
                    detail="El código de aprobación de Yape ha expirado o es incorrecto (DECLINED).",
                )
            elif len(code_str) == 6 and code_str.isdigit():
                method_status = "ACTIVE"
                clean_phone = (payload.phone_number or "987654321").replace(" ", "").replace("+51", "")
                final_token = f"ype_qa_{clean_phone[-9:]}"
            else:
                raise HTTPException(
                    status_code=status.HTTP_400_BAD_REQUEST,
                    detail="El código de aprobación de Yape debe contener exactamente 6 dígitos numéricos.",
                )
        elif payload.provider_token and payload.provider_token.startswith("ype_"):
            method_status = "ACTIVE"
            final_token = payload.provider_token
        elif is_qa_env:
            method_status = "ACTIVE"
            clean_phone = (payload.phone_number or "987654321").replace(" ", "").replace("+51", "")
            final_token = f"ype_qa_{clean_phone[-9:]}"
        else:
            method_status = "PHONE_REGISTERED_UNVERIFIED"

    if unverified_to_replace:
        unverified_to_replace.status = "REVOKED"
        unverified_to_replace.revoked_at = now
        unverified_to_replace.updated_at = now

    new_method = PatientPaymentMethod(
        id=uuid.uuid4(),
        user_id=user_id,
        patient_id=payload.patient_id or user_id,
        type=norm_type,
        provider=payload.provider,
        provider_token=final_token,
        brand=brand_detected,
        last_four=last_four_detected,
        holder_name=payload.holder_name,
        exp_month=payload.exp_month,
        exp_year=payload.exp_year,
        phone_number=payload.phone_number,
        yape_subtype=payload.yape_subtype or ("Autopago" if norm_type == "YAPE" else None),
        status=method_status,
        created_at=now,
        updated_at=now,
    )

    try:
        db.add(new_method)
        db.commit()
        db.refresh(new_method)
    except IntegrityError:
        db.rollback()
        tipo_desc = "una tarjeta" if norm_type == "TARJETA" else "un Yape"
        verb_adj = "registrada" if norm_type == "TARJETA" else "registrado"
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail=f"Ya tienes {tipo_desc} {verb_adj}. Solo se permite 1 tarjeta y 1 Yape por paciente.",
        )

    return PatientPaymentMethodResponse(
        id=str(new_method.id),
        type=norm_type,
        brand=new_method.brand,
        last_four=new_method.last_four,
        holder=new_method.holder_name,
        exp_month=new_method.exp_month,
        exp_year=new_method.exp_year,
        phone_number=new_method.phone_number,
        subtype=new_method.yape_subtype,
        status=new_method.status,
        created_at=new_method.created_at.isoformat(),
    )


@router.put("/{user_id}/payment-methods/{method_id}", response_model=PatientPaymentMethodResponse)
def update_patient_payment_method(
    user_id: uuid.UUID,
    method_id: uuid.UUID,
    payload: PatientPaymentMethodUpdate,
        db: Session = Depends(get_db),
):
    """Actualización relacional de método de pago previa validación de bloqueo."""
    # 1. Validación de bloqueo (se permite si es verificación activa con código de aprobación)
    is_verifying = bool(payload.approval_code)
    if not is_verifying:
        is_blocked, block_reason = evaluate_installment_blocking(db, user_id)
        if is_blocked:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail=block_reason or "Método de pago temporalmente protegido. Tienes obligaciones pendientes.",
            )

    # 2. Localización y verificación de propiedad con lock pesimista
    linked_ids = get_linked_patient_ids(db, user_id)
    method = (
        db.query(PatientPaymentMethod)
        .filter(
            PatientPaymentMethod.id == method_id,
            PatientPaymentMethod.user_id.in_(linked_ids),
            PatientPaymentMethod.status.in_(["ACTIVE", "LEGACY_UNVERIFIED", "PHONE_REGISTERED_UNVERIFIED", "PENDING_VERIFICATION", "DEMO"]),
        )
        .with_for_update()
        .first()
    )
    if not method:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Método de pago no encontrado o no pertenece a tu cuenta.",
        )

    # Revalidar bloqueo bajo lock transaccional
    if not is_verifying:
        is_blocked_recheck, block_reason_recheck = evaluate_installment_blocking(db, user_id)
        if is_blocked_recheck:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail=block_reason_recheck or "Método de pago temporalmente protegido. Tienes obligaciones pendientes.",
            )

    # 3. Actualización de campos permitidos
    now = datetime.now(timezone.utc)
    if payload.holder_name is not None:
        method.holder_name = payload.holder_name
    if payload.exp_month is not None:
        method.exp_month = payload.exp_month
    if payload.exp_year is not None:
        method.exp_year = payload.exp_year
    if payload.phone_number is not None:
        method.phone_number = payload.phone_number
    if getattr(payload, "approval_code", None):
        code_str = str(payload.approval_code).strip()
        if code_str == "000000":
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="El código de aprobación de Yape ha expirado o es incorrecto (DECLINED).",
            )
        elif len(code_str) == 6 and code_str.isdigit():
            method.status = "ACTIVE"
            clean_p = (payload.phone_number or method.phone_number or "987654321").replace(" ", "").replace("+51", "")
            method.provider_token = f"ype_qa_{clean_p[-9:]}"
            method.yape_subtype = "Autopago"
        else:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="El código de aprobación de Yape debe contener exactamente 6 dígitos numéricos.",
            )
    method.updated_at = now

    db.commit()
    db.refresh(method)

    norm_type = _normalize_type(method.type)
    return PatientPaymentMethodResponse(
        id=str(method.id),
        type=norm_type,
        brand=method.brand,
        last_four=method.last_four,
        holder=method.holder_name,
        exp_month=method.exp_month,
        exp_year=method.exp_year,
        phone_number=method.phone_number,
        subtype=method.yape_subtype,
        status=method.status,
        created_at=method.created_at.isoformat(),
    )


@router.delete("/{user_id}/payment-methods/{method_id}")
def delete_patient_payment_method(
    user_id: uuid.UUID,
    method_id: uuid.UUID,
    db: Session = Depends(get_db),
):
    """Revocación suave (soft-delete) de método de pago conservando auditoría."""
    linked_ids = get_linked_patient_ids(db, user_id)
    method = (
        db.query(PatientPaymentMethod)
        .filter(
            PatientPaymentMethod.id == method_id,
            PatientPaymentMethod.user_id.in_(linked_ids),
            PatientPaymentMethod.status.in_(["ACTIVE", "LEGACY_UNVERIFIED", "PHONE_REGISTERED_UNVERIFIED", "PENDING_VERIFICATION", "DEMO"]),
        )
        .with_for_update()
        .first()
    )
    if not method:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Método de pago no encontrado o ya revocado.",
        )

    norm_mtype = _normalize_type(method.type)
    if norm_mtype == "TARJETA":
        has_card_debt = (
            db.query(InstallmentPlan)
            .filter(
                InstallmentPlan.patient_id.in_(linked_ids),
                InstallmentPlan.status == "ACTIVE",
                InstallmentPlan.pending_balance > Decimal("0.00"),
            )
            .first()
        )
        if has_card_debt:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Método de pago temporalmente protegido. Tienes un tratamiento con cuotas pendientes asociadas.",
            )
    elif norm_mtype == "YAPE":
        pending_yape_tx = (
            db.query(PaymentTransaction)
            .filter(
                PaymentTransaction.patient_id.in_(linked_ids),
                PaymentTransaction.payment_method_id == method.id,
                PaymentTransaction.status.in_(["PENDING", "PROCESSING", "IN_PROCESS"]),
            )
            .first()
        )
        if pending_yape_tx:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Método de pago temporalmente protegido. Tienes una operación en proceso de confirmación.",
            )

    # Soft-delete seguro
    now = datetime.now(timezone.utc)
    method.status = "REVOKED"
    method.revoked_at = now
    method.updated_at = now

    # Revocar autorizaciones comerciales asociadas a este método
    db.query(PatientMerchantAuthorization).filter(
        PatientMerchantAuthorization.payment_method_id == method.id,
        PatientMerchantAuthorization.status == "AUTHORIZED",
    ).update({"status": "REVOKED", "revoked_at": now, "updated_at": now}, synchronize_session=False)

    db.commit()
    return {"status": "success", "message": "Método de pago revocado exitosamente."}


# ============================================================================
# INSTALLMENT PLANS & PAYMENTS API
# ============================================================================

@router.get("/installment-plans/{plan_id}", response_model=InstallmentPlanResponse)
def get_installment_plan_by_id(
    plan_id: uuid.UUID,
    x_patient_id: Optional[str] = Header(None, alias="X-Patient-Id"),
    x_staff_user_id: Optional[str] = Header(None, alias="X-Staff-User-Id"),
    x_staff_role: Optional[str] = Header(None, alias="X-Staff-Role"),
    x_staff_clinic_id: Optional[str] = Header(None, alias="X-Staff-Clinic-Id"),
    x_internal_service_key: Optional[str] = Header(None, alias="X-Internal-Service-Key"),
    db: Session = Depends(get_db),
):
    """Consulta un plan de financiamiento por su identificador unico con verificacion estricta multi-inquilino (V13 / V12-C01 / SEC-01..03)."""
    # SEC-03: Sin identidad valida, fail-closed
    if not x_patient_id and not x_staff_user_id:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Identidad autenticada requerida para acceder al plan de financiamiento.",
        )

    plan = db.query(InstallmentPlan).filter(InstallmentPlan.id == plan_id).first()
    if not plan:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Plan de cuotas no encontrado.")

    # SEC-01: Paciente titular debe coincidir obligatoriamente
    if x_patient_id:
        try:
            pid = uuid.UUID(str(x_patient_id).strip())
        except (ValueError, TypeError):
            raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Cabecera X-Patient-Id invalida.")
        if not check_patient_identity_ownership(db, plan.patient_id, pid):
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Acceso denegado: el plan de cuotas no pertenece al paciente autenticado.",
            )

    # SEC-02: Odontologo/staff debe pertenecer a la clinica acreedora del plan
    if x_staff_user_id:
        clinic = db.query(Clinic).filter(Clinic.id == plan.clinic_id).first()
        if not clinic:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Clinica acreedora no encontrada.")
        belongs_to_clinic = (
            str(clinic.professional_id) == str(x_staff_user_id).strip()
            or (x_staff_clinic_id and str(plan.clinic_id) == str(x_staff_clinic_id).strip())
        )
        if not belongs_to_clinic:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Acceso denegado: el personal autenticado no pertenece a la clinica acreedora del plan de cuotas.",
            )
    insts = (
        db.query(Installment)
        .filter(Installment.plan_id == plan.id)
        .order_by(Installment.installment_number.asc())
        .all()
    )
    return InstallmentPlanResponse(
        id=plan.id,
        clinic_id=plan.clinic_id,
        patient_id=plan.patient_id,
        budget_id=plan.budget_id,
        total_amount=Decimal(str(plan.total_amount)),
        number_of_installments=plan.number_of_installments,
        status=plan.status,
        pending_balance=Decimal(str(plan.pending_balance)),
        notes=plan.notes,
        charge_mode=getattr(plan, "charge_mode", "MANUAL") or "MANUAL",
        payment_method_id=getattr(plan, "payment_method_id", None),
        authorization_id=getattr(plan, "authorization_id", None),
        currency=getattr(plan, "currency", "PEN") or "PEN",
        budget_version=getattr(plan, "budget_version", 1) or 1,
        installments=[
            InstallmentResponse(
                id=i.id,
                installment_number=i.installment_number,
                amount=Decimal(str(i.amount)),
                due_date=i.due_date,
                paid_amount=Decimal(str(i.paid_amount)),
                pending_balance=Decimal(str(i.pending_balance)),
                status=i.status,
                paid_at=i.paid_at,
            )
            for i in insts
        ],
    )


@router.get("/{user_id}/installment-plans", response_model=List[InstallmentPlanResponse])
def get_patient_installment_plans(
    user_id: uuid.UUID,
    db: Session = Depends(get_db),
):
    """Consulta los planes de financiamiento y sus cuotas asociadas al paciente."""
    linked_ids = get_linked_patient_ids(db, user_id)
    plans = (
        db.query(InstallmentPlan)
        .filter(InstallmentPlan.patient_id.in_(linked_ids))
        .order_by(InstallmentPlan.created_at.desc())
        .all()
    )

    res = []
    for p in plans:
        insts = (
            db.query(Installment)
            .filter(Installment.plan_id == p.id)
            .order_by(Installment.installment_number.asc())
            .all()
        )
        res.append(
            InstallmentPlanResponse(
                id=p.id,
                clinic_id=p.clinic_id,
                patient_id=p.patient_id,
                budget_id=p.budget_id,
                total_amount=Decimal(str(p.total_amount)),
                number_of_installments=p.number_of_installments,
                status=p.status,
                pending_balance=Decimal(str(p.pending_balance)),
                notes=p.notes,
                charge_mode=getattr(p, "charge_mode", "MANUAL") or "MANUAL",
                payment_method_id=getattr(p, "payment_method_id", None),
                authorization_id=getattr(p, "authorization_id", None),
                currency=getattr(p, "currency", "PEN") or "PEN",
                budget_version=getattr(p, "budget_version", 1) or 1,
                installments=[
                    InstallmentResponse(
                        id=i.id,
                        installment_number=i.installment_number,
                        amount=Decimal(str(i.amount)),
                        due_date=i.due_date,
                        paid_amount=Decimal(str(i.paid_amount)),
                        pending_balance=Decimal(str(i.pending_balance)),
                        status=i.status,
                        paid_at=i.paid_at,
                    )
                    for i in insts
                ],
            )
        )
    return res


@router.post("/{user_id}/installment-plans", status_code=status.HTTP_201_CREATED, response_model=InstallmentPlanResponse)
def create_patient_installment_plan(
    user_id: uuid.UUID,
    payload: InstallmentPlanCreate,
    db: Session = Depends(get_db),
):
    """Crea un plan estructurado de cuotas para un presupuesto aprobado."""
    # 0. Bloqueo pesimista sobre el presupuesto padre y validación estricta de pertenencia (V11 / V10-C01/C02)
    budget = (
        db.query(TreatmentBudget)
        .filter(TreatmentBudget.id == payload.budget_id)
        .with_for_update()
        .first()
    )
    if not budget:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Presupuesto de tratamiento no encontrado.",
        )
    if not check_patient_identity_ownership(db, budget.patient_id, user_id):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="El presupuesto especificado no pertenece al paciente autenticado.",
        )
    if payload.clinic_id and budget.clinic_id != payload.clinic_id:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="El presupuesto no pertenece a la clínica receptora del plan.",
        )

    # V12 (V11-C01 / BUD-01, BUD-02, BUD-03): Presupuestos DRAFT, SENT o REJECTED no pueden generar deuda financiera
    budget_status = getattr(budget, "status", None)
    if budget_status not in ("APPROVED", "ACCEPTED"):
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail=f"No se puede crear un plan de cuotas sobre un presupuesto en estado '{budget_status}'. Solo se admiten presupuestos en estado 'APPROVED'.",
        )

    # V13 (V12-M06 / BUD-01, BUD-02): budget_version obligatorio y validado estrictamente bajo bloqueo
    curr_version = getattr(budget, "version", 1)
    if payload.budget_version != curr_version:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail=f"Conflicto de version de presupuesto: la version esperada ({payload.budget_version}) no coincide con la version actual ({curr_version}). El presupuesto fue modificado.",
        )

    # V12 (V11-A06 / BUD-06): Moneda de presupuesto debe ser estrictamente PEN
    budget_currency = getattr(budget, "currency", "PEN") or "PEN"
    if budget_currency.upper() != "PEN":
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail=f"Divisa de presupuesto '{budget_currency}' no soportada para financiamiento. Solo se admiten presupuestos en 'PEN'.",
        )

    # V12 (V11-A05 / MON-04, MON-05): Comparación exacta en Decimal (admite monto base o monto con TEA en 9 cuotas)
    budget_total_dec = Decimal(str(budget.total_amount))
    tea_total_dec = (budget_total_dec * Decimal("1.074068")).quantize(Decimal("0.01"))
    if budget_total_dec != payload.total_amount and tea_total_dec != payload.total_amount:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"El monto total del plan (S/. {payload.total_amount:.2f}) no coincide con el presupuesto aprobado (S/. {budget_total_dec:.2f}).",
        )

    # 1. Protección estricta contra duplicados e idempotencia por budget_id (Caso C)
    existing_plan = (
        db.query(InstallmentPlan)
        .filter(InstallmentPlan.budget_id == payload.budget_id)
        .with_for_update()
        .first()
    )
    if existing_plan:
        if existing_plan.status in ("ACTIVE", "COMPLETED"):
            existing_insts = (
                db.query(Installment)
                .filter(Installment.plan_id == existing_plan.id)
                .order_by(Installment.installment_number.asc())
                .all()
            )
            has_any_payment = any(
                (getattr(i, "paid_amount", 0) or 0) > 0
                or getattr(i, "status", None) in ("PAID", "PARTIAL", "IN_PROCESS", "PENDING_RECONCILIATION", "PROCESSING")
                for i in existing_insts
            )
            has_tx = bool(
                db.query(PaymentTransaction)
                .filter(
                    PaymentTransaction.budget_id == payload.budget_id,
                    PaymentTransaction.status.in_(["COMPLETED", "IN_PROCESS", "PENDING_RECONCILIATION"]),
                )
                .first()
            )
            # If ZERO money was moved yet and the patient explicitly switched payment method,
            # installment count (e.g. Yape cash <-> Card installments), or charge mode, update cleanly.
            plan_differs = (
                existing_plan.status == "ACTIVE"
                and not has_any_payment
                and not has_tx
                and (
                    existing_plan.number_of_installments != payload.number_of_installments
                    or Decimal(str(existing_plan.total_amount)) != Decimal(str(payload.total_amount))
                    or getattr(existing_plan, "payment_method_id", None) != payload.payment_method_id
                    or (getattr(existing_plan, "charge_mode", "MANUAL") or "MANUAL") != payload.charge_mode
                )
            )
            if not plan_differs:
                if has_any_payment and existing_plan.status == "ACTIVE" and (
                    existing_plan.number_of_installments != payload.number_of_installments
                    or Decimal(str(existing_plan.total_amount)) != Decimal(str(payload.total_amount))
                ):
                    raise HTTPException(
                        status_code=status.HTTP_409_CONFLICT,
                        detail="Ya existen pagos registrados sobre el plan vigente de este presupuesto. No se puede cambiar la estructura de cuotas.",
                    )
                return InstallmentPlanResponse(
                    id=existing_plan.id,
                    clinic_id=existing_plan.clinic_id,
                    patient_id=existing_plan.patient_id,
                    budget_id=existing_plan.budget_id,
                    total_amount=Decimal(str(existing_plan.total_amount)),
                    number_of_installments=existing_plan.number_of_installments,
                    status=existing_plan.status,
                    pending_balance=Decimal(str(existing_plan.pending_balance)),
                    notes=existing_plan.notes,
                    charge_mode=getattr(existing_plan, "charge_mode", "MANUAL") or "MANUAL",
                    payment_method_id=getattr(existing_plan, "payment_method_id", None),
                    authorization_id=getattr(existing_plan, "authorization_id", None),
                    currency=getattr(existing_plan, "currency", "PEN") or "PEN",
                    budget_version=getattr(existing_plan, "budget_version", 1) or 1,
                    installments=[
                        InstallmentResponse(
                            id=i.id,
                            installment_number=i.installment_number,
                            amount=Decimal(str(i.amount)),
                            due_date=i.due_date,
                            paid_amount=Decimal(str(i.paid_amount)),
                            pending_balance=Decimal(str(i.pending_balance)),
                            status=i.status,
                            paid_at=i.paid_at,
                        )
                        for i in existing_insts
                    ],
                )
            # Safe replacement of unpaid ACTIVE plan parameters: delete existing unpaid plan & installments before recreating
            db.query(Installment).filter(Installment.plan_id == existing_plan.id).delete(synchronize_session=False)
            db.delete(existing_plan)
            db.flush()
        else:
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail=f"Ya existe un plan de cuotas para este presupuesto en estado '{existing_plan.status}'.",
            )

    linked_patient_ids = get_linked_patient_ids(db, user_id)

    # 2. Lock pesimista sobre los métodos de pago del paciente para sincronización estricta (Casos A y B)
    _ = (
        db.query(PatientPaymentMethod)
        .filter(PatientPaymentMethod.user_id.in_(linked_patient_ids))
        .with_for_update()
        .all()
    )

    now = datetime.now(timezone.utc)

    # 3. Validación incondicional de modo de cobro y método de pago (V11 / V10-C01)
    if payload.charge_mode == "AUTO_DEBIT":
        if not payload.payment_method_id:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="La modalidad AUTO_DEBIT requiere obligatoriamente 'payment_method_id'.",
            )
        pm = (
            db.query(PatientPaymentMethod)
            .filter(
                PatientPaymentMethod.id == payload.payment_method_id,
                PatientPaymentMethod.user_id.in_(linked_patient_ids),
            )
            .with_for_update()
            .first()
        )
        if not pm:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail="El método de pago especificado no existe o no pertenece a tu cuenta.",
            )
        if pm.status != "ACTIVE":
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail=f"No se puede confirmar un plan de cuotas con débito automático sobre un método en estado '{pm.status}'. Requiere un método activo.",
            )
        norm_type = _normalize_type(pm.type)
        if norm_type != "TARJETA":
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="El débito recurrente automático solo está permitido sobre tarjetas bancarias activas.",
            )
        # Mandato previo expreso, vigente y específico obligatorio
        auth_query = db.query(PatientMerchantAuthorization).filter(
            PatientMerchantAuthorization.patient_id.in_(linked_patient_ids),
            PatientMerchantAuthorization.payment_method_id == pm.id,
            PatientMerchantAuthorization.clinic_id == payload.clinic_id,
            PatientMerchantAuthorization.status.in_(["AUTHORIZED", "ACTIVE"]),
            PatientMerchantAuthorization.consent_given == True,
        )
        if payload.authorization_id:
            auth_query = auth_query.filter(PatientMerchantAuthorization.id == payload.authorization_id)
        auth = auth_query.first()
        if not auth:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="La modalidad AUTO_DEBIT requiere un mandato de autorización previa con consentimiento informado y expreso otorgado por el paciente para esta clínica.",
            )
    elif payload.payment_method_id:
        pm = (
            db.query(PatientPaymentMethod)
            .filter(
                PatientPaymentMethod.id == payload.payment_method_id,
                PatientPaymentMethod.user_id.in_(linked_patient_ids),
            )
            .with_for_update()
            .first()
        )
        if not pm:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail="El método de pago especificado no existe o no pertenece a tu cuenta.",
            )
        if pm.status in ("REVOKED", "DELETED"):
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail=f"No se puede confirmar un plan de cuotas sobre un método en estado '{pm.status}'. Requiere un método activo.",
            )

    plan_id = uuid.uuid4()

    new_plan = InstallmentPlan(
        id=plan_id,
        clinic_id=budget.clinic_id,
        patient_id=user_id,
        budget_id=payload.budget_id,
        total_amount=payload.total_amount,
        number_of_installments=payload.number_of_installments,
        status="ACTIVE",
        pending_balance=payload.total_amount,
        notes=payload.notes,
        charge_mode=payload.charge_mode,
        payment_method_id=payload.payment_method_id if (payload.charge_mode == "AUTO_DEBIT" or payload.payment_method_id) else None,
        authorization_id=auth.id if (payload.charge_mode == "AUTO_DEBIT" and auth) else None,
        currency="PEN",
        budget_version=getattr(budget, "version", 1) or 1,
        created_at=now,
        updated_at=now,
    )
    db.add(new_plan)

    installments_resp = []
    for inst in payload.installments:
        inst_id = uuid.uuid4()
        new_inst = Installment(
            id=inst_id,
            plan_id=plan_id,
            installment_number=inst.installment_number,
            amount=inst.amount,
            due_date=inst.due_date,
            paid_amount=Decimal("0.00"),
            pending_balance=inst.amount,
            status="PENDING",  # V11 (V10-C02): Servidor asigna siempre PENDING incondicionalmente
            created_at=now,
            updated_at=now,
        )
        db.add(new_inst)
        installments_resp.append(
            InstallmentResponse(
                id=inst_id,
                installment_number=inst.installment_number,
                amount=inst.amount,
                due_date=inst.due_date,
                paid_amount=Decimal("0.00"),
                pending_balance=inst.amount,
                status="PENDING",
                paid_at=None,
            )
        )

    try:
        db.commit()
        db.refresh(new_plan)
    except IntegrityError:
        db.rollback()
        existing_plan = (
            db.query(InstallmentPlan)
            .filter(InstallmentPlan.budget_id == payload.budget_id)
            .first()
        )
        if existing_plan:
            existing_insts = (
                db.query(Installment)
                .filter(Installment.plan_id == existing_plan.id)
                .order_by(Installment.installment_number.asc())
                .all()
            )
            return InstallmentPlanResponse(
                id=existing_plan.id,
                clinic_id=existing_plan.clinic_id,
                patient_id=existing_plan.patient_id,
                budget_id=existing_plan.budget_id,
                total_amount=Decimal(str(existing_plan.total_amount)),
                number_of_installments=existing_plan.number_of_installments,
                status=existing_plan.status,
                pending_balance=Decimal(str(existing_plan.pending_balance)),
                notes=existing_plan.notes,
                charge_mode=getattr(existing_plan, "charge_mode", "MANUAL") or "MANUAL",
                payment_method_id=getattr(existing_plan, "payment_method_id", None),
                authorization_id=getattr(existing_plan, "authorization_id", None),
                currency=getattr(existing_plan, "currency", "PEN") or "PEN",
                budget_version=getattr(existing_plan, "budget_version", 1) or 1,
                installments=[
                    InstallmentResponse(
                        id=i.id,
                        installment_number=i.installment_number,
                        amount=Decimal(str(i.amount)),
                        due_date=i.due_date,
                        paid_amount=Decimal(str(i.paid_amount)),
                        pending_balance=Decimal(str(i.pending_balance)),
                        status=i.status,
                        paid_at=i.paid_at,
                    )
                    for i in existing_insts
                ],
            )
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="Conflicto de concurrencia al registrar el plan de cuotas.",
        )

    return InstallmentPlanResponse(
        id=new_plan.id,
        clinic_id=new_plan.clinic_id,
        patient_id=new_plan.patient_id,
        budget_id=new_plan.budget_id,
        total_amount=new_plan.total_amount,
        number_of_installments=new_plan.number_of_installments,
        status=new_plan.status,
        pending_balance=new_plan.pending_balance,
        notes=new_plan.notes,
        charge_mode=new_plan.charge_mode,
        payment_method_id=new_plan.payment_method_id,
        authorization_id=new_plan.authorization_id,
        currency=new_plan.currency,
        budget_version=new_plan.budget_version,
        installments=installments_resp,
    )


@router.post("/installments/{installment_id}/pay")
def pay_installment(
    installment_id: uuid.UUID,
    payload: PayInstallmentRequest,
    x_patient_id: Optional[str] = Header(None, alias="X-Patient-Id"),
    x_internal_service_key: Optional[str] = Header(None, alias="X-Internal-Service-Key"),
    x_staff_role: Optional[str] = Header(None, alias="X-Staff-Role"),
    x_staff_user_id: Optional[str] = Header(None, alias="X-Staff-User-Id"),
    x_staff_clinic_id: Optional[str] = Header(None, alias="X-Staff-Clinic-Id"),
    x_user_email: Optional[str] = Header(None, alias="X-User-Email"),
    db: Session = Depends(get_db),
):
    """
    Flujo Oficial de Cobro de Cuotas V4 (Alembic 0011 + Culqi / Mercado Pago):
    Arquitectura en 3 Fases Seguras (ALTO-08 + CRÍTICO-02):
      Fase 1: Pre-vuelo bajo bloqueo corto. Valida estados, verifica permisos e identidad de clínica,
              comprueba idempotencia, y registra la transacción en estado 'PROCESSING'. Se libera el bloqueo de BD (commit).
      Fase 2: Llamada HTTPS externa hacia la pasarela bancaria SIN retener bloqueos de base de datos.
      Fase 3: Liquidación atómica bajo bloqueo corto. Re-adquiere bloqueo, amortiza saldos relacionales
              y asienta la transacción como 'COMPLETED', 'PENDING_RECONCILIATION' o 'FAILED'.
    """
    now = datetime.now(timezone.utc)

    # =========================================================================
    # FASE 1: PRE-VUELO BAJO BLOQUEO CORTO
    # =========================================================================

    # 1.1 Bloqueo pesimista corto para validación de cuota y plan (V5-06: ANTES DE CUALQUIER REPLAY)
    inst = db.query(Installment).filter(Installment.id == installment_id).with_for_update().first()
    if not inst:
        raise HTTPException(status_code=404, detail="Cuota no encontrada.")

    plan = db.query(InstallmentPlan).filter(InstallmentPlan.id == inst.plan_id).with_for_update().first()
    if not plan:
        raise HTTPException(status_code=404, detail="Plan de cuotas no encontrado.")

    # 1.2 Validación estricta de identidad, rol y pertenencia a clínica (V5-06: AUTORIZACIÓN PRIMERO)
    is_staff = False
    if x_staff_user_id:
        clinic = db.query(Clinic).filter(Clinic.id == plan.clinic_id).first()
        if not clinic:
            raise HTTPException(status_code=404, detail="Clínica acreedora no encontrada.")

        belongs_to_clinic = (
            str(clinic.professional_id) == str(x_staff_user_id)
            or (x_staff_clinic_id and str(plan.clinic_id) == str(x_staff_clinic_id))
        )
        if not belongs_to_clinic:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="El personal autenticado no pertenece a la clínica acreedora del plan de cuotas.",
            )
        # V16-AV15-M03: Verificación de membresía y estado activo via identity_resolver (SQL + HTTP fallback).
        # Si el usuario existe en identidad pero está inactivo/revocado, se deniega acceso.
        staff_status = _resolve_user_account_status(db, x_staff_user_id)
        if staff_status and staff_status != "ACTIVE":
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="El usuario de personal se encuentra inactivo o revocado.",
            )
        is_staff = True
    elif x_staff_role:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Identidad de personal no verificada. Se requiere X-Staff-User-Id autenticado.",
        )
    else:
        if not x_patient_id:
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="Cabecera X-Patient-Id requerida para operaciones financieras de pacientes.",
            )
        if not check_patient_identity_ownership(db, plan.patient_id, x_patient_id):
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="No tiene autorización para pagar cuotas correspondientes a otro paciente.",
            )

    # 1.3 Validación segura de idempotencia (V5-06: Verificación de titularidad de la cuota)
    if payload.attempt_id:
        raw_attempt = str(payload.attempt_id).strip()
        # Rechazar comodines SQL (%) (*) caracteres peligrosos de inyección y vacíos
        if any(c in raw_attempt for c in ("%", "*", " ", "'", '"', ";")):
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="attempt_id inválido: contiene caracteres no permitidos (wildcards % o comillas prohibidas).",
            )
        if raw_attempt.strip("_-") == "":
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="attempt_id inválido: no puede consistir exclusivamente de comodines o guiones.",
            )
        if not re.match(r"^[a-zA-Z0-9_\-]{6,64}$", raw_attempt):
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="attempt_id debe ser alfanumérico entre 6 y 64 caracteres.",
            )

        existing_tx = db.query(PaymentTransaction).filter(
            PaymentTransaction.idempotency_key == raw_attempt
        ).first()

        if existing_tx:
            # Validar pertenencia obligatoria al paciente titular del plan (V5-06)
            if str(existing_tx.patient_id) != str(plan.patient_id):
                raise HTTPException(
                    status_code=status.HTTP_409_CONFLICT,
                    detail="Conflicto de idempotencia: el attempt_id ya fue utilizado por otro paciente.",
                )
            if str(existing_tx.installment_id) != str(installment_id):
                raise HTTPException(
                    status_code=status.HTTP_409_CONFLICT,
                    detail="Conflicto de idempotencia: el attempt_id corresponde a una cuota diferente.",
                )
            if existing_tx.status == "COMPLETED":
                return {
                    "status": "success",
                    "idempotent_replay": True,
                    "attempt_id": raw_attempt,
                    "transaction_id": str(existing_tx.id),
                    "receipt_number": existing_tx.receipt_number,
                    "installment_id": str(installment_id),
                    "installment_status": inst.status,
                    "plan_status": plan.status,
                    "pending_balance": float(inst.pending_balance),
                    "plan_pending_balance": float(plan.pending_balance),
                }
            elif existing_tx.status == "PENDING_RECONCILIATION":
                return JSONResponse(
                    status_code=status.HTTP_202_ACCEPTED,
                    content={
                        "status": "pending_reconciliation",
                        "idempotent_replay": True,
                        "attempt_id": raw_attempt,
                        "transaction_id": str(existing_tx.id),
                        "message": "La transacción se encuentra pendiente de conciliación con la pasarela.",
                    }
                )

    attempt_id = payload.attempt_id or f"att_{uuid.uuid4().hex[:16]}" 

    # 1.4 Validación estricta de modalidad de cobro y confirmación de efectivo (V15 / V14-A02)
    plan_charge_mode = getattr(plan, "charge_mode", "MANUAL")
    is_auto_debit_plan = (plan_charge_mode == "AUTO_DEBIT")
    has_electronic_method = bool(payload.payment_method_id or payload.yape_phone or payload.card_token)
    is_manual = False and (not has_electronic_method)

    # 1.4.1 Canal contradictorio: prohíbe efectivo simultáneo con instrumento electrónico (V15-06)
    if payload.manual_cash_payment and has_electronic_method:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Solicitud contradictoria: No se puede registrar pago manual en efectivo indicando simultáneamente un medio electrónico o token de tarjeta.",
        )

    # 1.4.2 Exige confirmación explícita (manual_cash_payment=True) ante presencia de motivo (V15-04)
    if payload.cash_receipt_reason and not payload.manual_cash_payment:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Para registrar un cobro en efectivo se requiere confirmación explícita (manual_cash_payment=True).",
        )

    # 1.4.3 Confirmación de cobro en efectivo (V15-03, V15-05)
    is_explicit_cash = bool(payload.manual_cash_payment and payload.cash_receipt_reason)
    if payload.manual_cash_payment:
        if not is_staff:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Los cobros manuales en efectivo en ventanilla requieren autorización exclusiva por personal de la clínica.",
            )
        if not payload.cash_receipt_reason or not payload.cash_receipt_reason.strip():
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Se requiere motivo o justificación explícita ('cash_receipt_reason') para registrar un pago manual en efectivo.",
            )
        is_manual = True
    else:
        is_manual = False and not has_electronic_method
        if not has_electronic_method:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Se requiere especificar un medio de pago electrónico válido o confirmar cobro en efectivo por personal autorizado (manual_cash_payment=True y cash_receipt_reason).",
            )

    # 1.5 Validación de estados de cuota y saldo
    if inst.status == "PAID":
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="La cuota ya se encuentra totalmente pagada.")
    if inst.status == "CANCELLED":
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="La cuota se encuentra cancelada.")
    if inst.status == "IN_PROCESS":
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="Ya existe un cobro en procesamiento activo para esta cuota. Por favor espere a que finalice.",
        )

    # V5 (CRÍTICO V4-03): Comprobación estricta de intento activo previo en PROCESSING
    active_proc = db.query(PaymentTransaction).filter(
        PaymentTransaction.installment_id == inst.id,
        PaymentTransaction.status == "PROCESSING"
    ).first()
    if active_proc and active_proc.idempotency_key != attempt_id:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="Conflicto de concurrencia: Ya existe un intento de cobro activo en procesamiento para esta cuota.",
        )

    if payload.amount is not None:
        pay_amount = Decimal(str(payload.amount))
    else:
        pay_amount = inst.pending_balance

    if pay_amount <= Decimal("0.00"):
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="El monto a pagar debe ser mayor a 0.")
    if pay_amount > inst.pending_balance:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"El monto a pagar (S/. {pay_amount:.2f}) excede el saldo pendiente de la cuota (S/. {inst.pending_balance:.2f}).",
        )

    pm = None
    # V13 (V12-A02 / PAY-01, PAY-02): AUTO_DEBIT debe procesarse EXCLUSIVAMENTE con el metodo y mandato contratados
    if getattr(plan, "charge_mode", "MANUAL") == "AUTO_DEBIT":
        # PAY-01: Prohibir sobrescritura de tarjeta con metodo de pago distinto
        if payload.payment_method_id and str(payload.payment_method_id) != str(plan.payment_method_id):
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="El cobro en modalidad AUTO_DEBIT debe procesarse exclusivamente con el metodo de pago contratado en el plan.",
            )
        if not plan.payment_method_id or not plan.authorization_id:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="El plan esta configurado como AUTO_DEBIT pero carece de metodo de pago o mandato valido en su contrato.",
            )
        # PAY-02 / CONS-14-04: Verificar mandato especifico vinculado al plan bajo bloqueo de fila pesimista
        # Tolerando dualidad de patient_id (users.id vs patient_profiles.id).
        plan_owner_ids = get_linked_patient_ids(db, plan.patient_id)
        mandate = db.query(PatientMerchantAuthorization).filter(
            PatientMerchantAuthorization.id == plan.authorization_id,
            PatientMerchantAuthorization.patient_id.in_(plan_owner_ids),
            PatientMerchantAuthorization.payment_method_id == plan.payment_method_id,
            PatientMerchantAuthorization.clinic_id == plan.clinic_id,
        ).with_for_update().first()
        if not mandate or mandate.status not in ("AUTHORIZED", "ACTIVE") or mandate.revoked_at is not None or not mandate.consent_given:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="El mandato de debito automatico vinculado al plan ha sido revocado o no se encuentra activo. Operacion rechazada.",
            )
        # Asignar estrictamente el metodo contratado
        if not pm or pm.id != plan.payment_method_id:
            pm = db.query(PatientPaymentMethod).filter(PatientPaymentMethod.id == plan.payment_method_id).first()
            if not pm or pm.status != "ACTIVE":
                raise HTTPException(
                    status_code=status.HTTP_400_BAD_REQUEST,
                    detail="El metodo de pago contratado en el plan AUTO_DEBIT no esta activo.",
                )

    # 1.6 Validación de método de pago si aplica

    if payload.payment_method_id:
        pm = db.query(PatientPaymentMethod).filter(
            PatientPaymentMethod.id == payload.payment_method_id,
        ).first()
        if not pm:
            raise HTTPException(status_code=404, detail="Método de pago no encontrado.")
        pm_owner = str(pm.patient_id or pm.user_id or "")
        if not check_patient_identity_ownership(db, pm_owner, plan.patient_id):
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="El método de pago no pertenece al paciente titular del plan de cuotas.",
            )
        if pm.status == "LEGACY_UNVERIFIED" or not pm.provider_token:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="El método de pago es un registro antiguo no verificado (LEGACY_UNVERIFIED). Requiere re-vinculación bancaria activa para procesar cobros.",
            )
        if pm.status != "ACTIVE":
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail=f"El método de pago no está activo para cobros (estado: {pm.status}).",
            )

        # V15 (V14-A01 / V15-01): La verificación de revocación se limita al mandato plan.authorization_id contratado
        if getattr(plan, "charge_mode", "MANUAL") == "AUTO_DEBIT" and plan.authorization_id:
            revoked_auth = db.query(PatientMerchantAuthorization).filter(
                PatientMerchantAuthorization.id == plan.authorization_id,
                PatientMerchantAuthorization.status == "REVOKED",
            ).first()
            if revoked_auth:
                raise HTTPException(
                    status_code=status.HTTP_400_BAD_REQUEST,
                    detail="La autorización de cobro vinculada a este plan ha sido revocada por el paciente.",
                )



    receipt_number = f"REC-{now.strftime('%Y%m%d')}-{uuid.uuid4().hex[:6].upper()}"
    p_name = f"Paciente {str(plan.patient_id)[:8]}"
    amount_in_cents = int(round(pay_amount * Decimal("100")))
    pm_token = pm.provider_token if pm else None
    pm_id = pm.id if pm else None

    # V11 (V10-A05): Selección rigurosa del proveedor derivada exclusivamente del método persistido
    # El cliente NO puede enviar ni sobrescribir el proveedor financiero
    if is_manual:
        active_provider = "MANUAL_CASH"
        payment_method_desc = "EFECTIVO_CAJA"
    elif pm and pm.provider:
        active_provider = pm.provider.upper()
        payment_method_desc = "TARJETA" if pm and pm.type == "TARJETA" else ("YAPE" if pm and pm.type == "YAPE" else "EFECTIVO")
    elif payload.card_token and payload.card_token.startswith("tok_"):
        active_provider = "CULQI"
        payment_method_desc = "TARJETA"
    elif payload.card_token and (payload.card_token.startswith("mp_") or len(payload.card_token) > 30):
        active_provider = "MERCADOPAGO"
        payment_method_desc = "TARJETA"
    else:
        active_provider = "MERCADOPAGO"
        payment_method_desc = "YAPE" if payload.yape_phone else "EFECTIVO"

    is_qa_env = (settings.ENVIRONMENT in ("testing", "test", "development")) or (os.getenv("DENTISCAN_TEST_ENV") in ("isolated_qa", "test"))
    has_live_mp = bool(
        settings.MERCADOPAGO_ACCESS_TOKEN
        and not settings.MERCADOPAGO_ACCESS_TOKEN.startswith("APP_USR-sample")
        and not settings.MERCADOPAGO_ACCESS_TOKEN.startswith("your_")
        and "<" not in settings.MERCADOPAGO_ACCESS_TOKEN
    )
    has_live_culqi = bool(
        settings.CULQI_SECRET_KEY
        and settings.CULQI_SECRET_KEY.startswith("sk_live_")
    )
    real_payments_active = bool(getattr(settings, "REAL_PAYMENTS_ENABLED", False))
    allow_sandbox_simulation = bool(
        is_qa_env or (not real_payments_active)
    )

    if active_provider == "MOCK" and not is_qa_env:
        raise HTTPException(status_code=400, detail="El modo MOCK no está permitido en entornos productivos.")

    # V8 (V7-C02): Toda tarjeta guardada (Card-on-File) exige un token de seguridad fresco generado por el SDK cliente (salvo pago en caja manual)
    if not is_manual and pm and pm.type == "TARJETA":
        if not payload.card_token:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Token fresco requerido: Para procesar el cobro de la cuota con tarjeta guardada (Card-on-File), debe suministrar un card_token fresco generado por el SDK cliente con el código de seguridad.",
            )

    # V8 (V7-C01): Prohibido reuso de token de uso único (seguimiento seguro mediante hash sin exponer el token)
    card_token_consumed = payload.card_token
    token_hash = None
    if card_token_consumed:
        token_hash = hashlib.sha256(f"dentiscan_token_salt_{card_token_consumed}".encode("utf-8")).hexdigest()
        used_token = db.query(ConsumedCardToken).filter(ConsumedCardToken.token_hash == token_hash).first()
        if not used_token:
            # Compatibilidad con transacciones historicas previas a V8
            legacy_used = db.query(PaymentTransaction).filter(PaymentTransaction.reference_code.like(f"%{card_token_consumed}%")).first()
            if legacy_used:
                used_token = legacy_used
        if used_token:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Reuso de token prohibido: El token de tarjeta es de uso único y ya fue consumido en una transacción previa.",
            )

    # V16-AV15-A01: Resolver el email del pagador SIEMPRE desde la identidad canonica
    # del paciente titular del plan (plan.patient_id), NUNCA desde el JWT del actor.
    # Nota: non-demo tokens (tok_mp_*, tkn_*) conservan validación estricta de email real
    # para preservar las garantías anti-suplantación V15-08 / AV15-A01.
    is_demo_charge = bool(
        allow_sandbox_simulation and (
            (payload.card_token and payload.card_token.startswith(("demo_", "crd_qa_", "crd_demo_", "ype_qa_", "ype_demo_")))
            or (pm_token and pm_token.startswith(("demo_", "crd_qa_", "crd_demo_", "crd_sbx_", "ype_qa_", "ype_demo_", "ype_sbx_")))
            or bool(payload.yape_phone)
            or bool(pm and pm.type == "YAPE")
            or active_provider in ("MOCK", "DEMO")
        )
    )

    is_culqi_charge = (not is_manual and not is_demo_charge and active_provider == "CULQI")
    is_mp_charge = (not is_manual and not is_demo_charge and active_provider == "MERCADOPAGO")
    auth_patient_email = None
    culqi_email = None

    if not is_demo_charge and (is_culqi_charge or is_mp_charge):
        # Paso 1: Obtener el correo canonico del paciente titular desde identity_schema o Identity HTTP
        _patient_canonical_email = _resolve_patient_email_via_identity(db, plan.patient_id)

        if _patient_canonical_email and "@" in _patient_canonical_email and not _is_synthetic_email(_patient_canonical_email):
            auth_patient_email = _patient_canonical_email.strip().lower()
        elif not is_staff:
            # El actor es el propio paciente: su JWT email es aceptable como fallback
            # solo si su sub (x_patient_id) pertenece al titular de plan.patient_id
            _jwt_email = (x_user_email or "").strip().lower()
            if (
                _jwt_email
                and "@" in _jwt_email
                and not _is_synthetic_email(_jwt_email)
                and check_patient_identity_ownership(db, plan.patient_id, x_patient_id)
            ):
                auth_patient_email = _jwt_email
        # Si es staff y no se pudo resolver el email del paciente desde identity_schema,
        # auth_patient_email queda None y la validacion posterior rechazara la operacion.

        if is_culqi_charge:
            if not auth_patient_email or "@" not in auth_patient_email or _is_synthetic_email(auth_patient_email):
                raise HTTPException(
                    status_code=status.HTTP_400_BAD_REQUEST,
                    detail="Email real autenticado del paciente requerido para procesar el cobro con la pasarela Culqi.",
                )
            culqi_email = auth_patient_email
        elif is_mp_charge:
            if not auth_patient_email or "@" not in auth_patient_email or _is_synthetic_email(auth_patient_email):
                raise HTTPException(
                    status_code=status.HTTP_400_BAD_REQUEST,
                    detail="Email real autenticado del paciente requerido para procesar el cobro con la pasarela Mercado Pago. Operación denegada.",
                )

    # 1.7 Registro durable del intento en estado PROCESSING y persistencia de auditoría (V15-M04)
    inst.status = "IN_PROCESS"
    inst.updated_at = now

    if is_manual:
        proc_provider = "MANUAL_CASH"
        proc_method = "EFECTIVO"
        cash_reason_text = (payload.cash_receipt_reason or "").strip()
        proc_notes = f"Pago manual en caja: {cash_reason_text}" if cash_reason_text else "Pago manual en efectivo"
        proc_staff_id = uuid.UUID(str(x_staff_user_id)) if (is_staff and x_staff_user_id) else None
    else:
        proc_provider = active_provider
        proc_method = payment_method_desc
        proc_notes = f"Intento de pago registrado ({active_provider})"
        proc_staff_id = uuid.UUID(str(x_staff_user_id)) if (is_staff and x_staff_user_id) else None

    proc_tx = PaymentTransaction(
        id=uuid.uuid4(),
        clinic_id=plan.clinic_id,
        patient_id=plan.patient_id,
        patient_name=p_name,
        budget_id=plan.budget_id,
        receipt_number=receipt_number,
        amount=pay_amount,
        currency="PEN",
        payment_method=proc_method,
        reference_code=f"PROC-{attempt_id}",
        notes=proc_notes,
        status="PROCESSING",
        payment_date=now,
        installment_id=inst.id,
        payment_method_id=pm.id if pm else None,
        provider=proc_provider,
        registered_by=proc_staff_id,
        idempotency_key=attempt_id,
        created_at=now,
    )
    try:
        db.add(proc_tx)
        if card_token_consumed and token_hash:
            consumed_entry = ConsumedCardToken(
                id=uuid.uuid4(),
                token_hash=token_hash,
                patient_id=plan.patient_id,
                attempt_id=attempt_id,
                created_at=now,
            )
            db.add(consumed_entry)
        db.commit()  # <-- LIBERA TODOS LOS BLOQUEOS DE BASE DE DATOS ANTES DE LA RED
    except IntegrityError:
        db.rollback()
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="Conflicto de concurrencia: Ya existe un cobro activo en procesamiento para esta cuota.",
        )

    # Guardar variables necesarias para Fases 2 y 3
    plan_clinic_id = plan.clinic_id
    plan_patient_id = plan.patient_id
    plan_id = plan.id
    inst_number = inst.installment_number
    pm_brand = pm.brand if pm else "visa"
    pm_token = pm.provider_token if pm else None
    pm_id = pm.id if pm else None

    # =========================================================================
    # FASE 2: LLAMADA HTTPS A LA PASARELA SIN BLOQUEO DE BASE DE DATOS
    # =========================================================================
    call_result = "SUCCESS"
    charge_id = None
    err_detail = None

    # Simulación de estados bancarios en modo Sandbox/QA (sin cargos reales)
    if allow_sandbox_simulation and (
        (payload.card_token and "timeout" in payload.card_token.lower())
        or (pm_token and "timeout" in pm_token.lower())
    ):
        call_result = "TIMEOUT"
        err_detail = "Tiempo de espera simulado en pasarela bancaria"

    elif allow_sandbox_simulation and (
        (payload.card_token and "declined" in payload.card_token.lower())
        or (pm_token and "declined" in pm_token.lower())
    ):
        call_result = "DECLINED"
        err_detail = "Tarjeta declinada o fondos insuficientes en entidad emisora"

    elif allow_sandbox_simulation and (
        getattr(payload, "yape_otp", None) == "000000"
        or getattr(payload, "yape_approval_code", None) == "000000"
    ):
        call_result = "DECLINED"
        err_detail = "Código de aprobación Yape rechazado en entorno sandbox (código de prueba inválido)."

    elif is_manual:
        charge_id = f"MANUAL-{uuid.uuid4().hex[:8].upper()}"
        call_result = "SUCCESS"

    elif allow_sandbox_simulation and is_demo_charge:
        charge_id = f"SIM-{payment_method_desc}-{uuid.uuid4().hex[:10].upper()}"
        call_result = "SUCCESS"

    elif active_provider == "MOCK" and is_qa_env:
        if not getattr(settings, "ALLOW_PAYMENT_SIMULATION", False):
            call_result = "SERVICE_UNAVAILABLE"
            err_detail = "El modo MOCK no está permitido en este entorno o ha sido deshabilitado."
        else:
            charge_id = f"sim_{uuid.uuid4().hex[:12]}"
            call_result = "SIMULATED"

    elif active_provider == "MERCADOPAGO":
        is_yape = (pm and pm.type == "YAPE") or bool(payload.yape_phone)

        if is_yape and not has_live_mp:
            call_result = "ERROR"
            err_detail = "La integración directa de Yape con Mercado Pago requiere real_payments_enabled=true y acreditación productiva."
        elif not has_live_mp:
            # V5 (CRÍTICO V4-02): Prohibido simular cobro por subcadenas en attempt_id
            call_result = "SERVICE_UNAVAILABLE"
            err_detail = "Pasarela de pagos Mercado Pago no configurada: credenciales no disponibles."
        else:
            mp_client = MercadoPagoClinicClient(
                access_token=settings.MERCADOPAGO_ACCESS_TOKEN,
                public_key=settings.MERCADOPAGO_PUBLIC_KEY,
                webhook_secret=settings.MERCADOPAGO_WEBHOOK_SECRET,
            )


            # V15 (V14-A03): Payer email autenticado exclusivamente desde la identidad del paciente
            payer_email = auth_patient_email

            try:
                cust_id = None
                crd_id = None
                card_tok = payload.card_token
                if pm_token and ":" in pm_token:
                    cust_id, crd_id = pm_token.split(":", 1)

                res = mp_client.create_card_payment(
                    amount=float(pay_amount),
                    token=card_tok,
                    payment_method_id=(pm_brand or "visa").lower(),
                    payer_email=payer_email,
                    description=f"Pago Cuota {inst_number} - Tratamiento DentiScan",
                    external_reference=attempt_id,
                    customer_id=cust_id,
                    card_id=crd_id,
                    idempotency_key=attempt_id,
                    metadata={
                        "attempt_id": attempt_id,
                        "installment_id": str(installment_id),
                        "plan_id": str(plan_id),
                        "clinic_id": str(plan_clinic_id),
                        "patient_id": str(plan_patient_id),
                    },
                )
                mp_status = res.get("status")
                if mp_status in ("approved", "accredited"):
                    charge_id = str(res.get("id"))
                    call_result = "SUCCESS"
                elif mp_status in ("in_process", "pending"):
                    charge_id = str(res.get("id"))
                    call_result = "PENDING"
                else:
                    call_result = "DECLINED"
                    err_detail = res.get("status_detail") or "Pago rechazado por Mercado Pago"
            except MercadoPagoPaymentDeclinedError as exc:
                call_result = "DECLINED"
                err_detail = exc.message
            except MercadoPagoError as exc:
                if exc.error_type == "timeout_error":
                    call_result = "TIMEOUT"
                    err_detail = exc.message
                else:
                    call_result = "ERROR"
                    err_detail = exc.message
            except Exception as exc:
                call_result = "ERROR"
                err_detail = str(exc)

    else:
        # Culqi Sandbox
        has_culqi_credentials = bool(
            settings.CULQI_SECRET_KEY
            and not settings.CULQI_SECRET_KEY.startswith("sk_test_sample")
            and not settings.CULQI_SECRET_KEY.startswith("your_")
        )
        if not has_culqi_credentials:
            call_result = "SERVICE_UNAVAILABLE"
            err_detail = "Pasarela de pagos Culqi no configurada: credenciales no disponibles." 
        else:
            culqi_client = CulqiClient(
                public_key=settings.CULQI_PUBLIC_KEY,
                secret_key=settings.CULQI_SECRET_KEY,
            )
            source_id = pm_token or payload.card_token
            # V14 (CUL-14-01, CUL-14-02, CUL-14-03): Email ya validado pre-commit; captura de timeout de red
            try:
                charge_res = culqi_client.create_charge(
                    amount_cents=amount_in_cents,
                    currency_code="PEN",
                    email=culqi_email,
                    source_id=source_id,
                    description=f"Pago Cuota {inst_number} - Tratamiento DentiScan",
                    metadata={
                        "attempt_id": attempt_id,
                        "installment_id": str(installment_id),
                        "plan_id": str(plan_id),
                        "clinic_id": str(plan_clinic_id),
                        "patient_id": str(plan_patient_id),
                    },
                    antifraud_details={
                        "first_name": "Paciente",
                        "last_name": str(plan_patient_id)[:8],
                        "phone_number": "999888777",
                    },
                )
                charge_id = charge_res.get("id")
                call_result = "SUCCESS"
            except CulqiPaymentDeclinedError as exc:
                call_result = "DECLINED"
                err_detail = exc.message
            except CulqiError as exc:
                if exc.error_type == "timeout_error":
                    call_result = "TIMEOUT"
                    err_detail = exc.message
                else:
                    call_result = "ERROR"
                    err_detail = exc.message
            except (httpx.TimeoutException, Exception) as exc:
                if "timeout" in str(exc).lower():
                    call_result = "TIMEOUT"
                    err_detail = "Timeout de red en llamada al proveedor Culqi"
                else:
                    call_result = "ERROR"
                    err_detail = str(exc)

    # =========================================================================
    # FASE 3: LIQUIDACIÓN ATÓMICA BAJO BLOQUEO CORTO
    # =========================================================================
    inst_re = db.query(Installment).filter(Installment.id == installment_id).with_for_update().first()
    plan_re = db.query(InstallmentPlan).filter(InstallmentPlan.id == plan_id).with_for_update().first()
    tx_re = db.query(PaymentTransaction).filter(PaymentTransaction.id == proc_tx.id).with_for_update().first()
    now_settle = datetime.now(timezone.utc)

    if call_result == "SUCCESS":
        # V5 (CRÍTICO V4-03): Verificación estricta de saldo residual en liquidación
        if inst_re.status == "PAID" or pay_amount > inst_re.pending_balance:
            tx_re.status = "OVERPAYMENT_RECONCILIATION_REQUIRED"
            tx_re.notes = (tx_re.notes or "") + f" [ALERTA: Sobrepago detectado. Saldo: {inst_re.pending_balance}, Pago: {pay_amount}]"
            db.commit()
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail=f"Inconsistencia contable: La cuota ya fue cancelada o el monto excede el saldo pendiente (S/. {inst_re.pending_balance:.2f}). Se requiere reconciliación/reembolso.",
            )

        inst_re.paid_amount += pay_amount
        inst_re.pending_balance = inst_re.amount - inst_re.paid_amount
        if inst_re.pending_balance <= Decimal("0.00"):
            inst_re.status = "PAID"
            inst_re.paid_at = now_settle
        else:
            inst_re.status = "PARTIAL"
        inst_re.updated_at = now_settle

        plan_re.pending_balance = max(Decimal("0.00"), plan_re.pending_balance - pay_amount)
        all_insts = db.query(Installment).filter(Installment.plan_id == plan_re.id).all()
        if all(i.status == "PAID" for i in all_insts) or plan_re.pending_balance <= Decimal("0.00"):
            plan_re.status = "COMPLETED"
            if plan_re.budget_id:
                tb = db.query(TreatmentBudget).filter(TreatmentBudget.id == plan_re.budget_id).first()
                if tb:
                    tb.status = "PAID"
                    tb.updated_at = now_settle
                try:
                    from app.models.clinic import ChatMessage
                    chat_msgs = db.query(ChatMessage).filter(
                        ChatMessage.metadata_json.like(f"%{str(plan_re.budget_id)}%")
                    ).all()
                    for cm in chat_msgs:
                        if cm and cm.metadata_json:
                            c_meta = json.loads(cm.metadata_json)
                            c_meta["status"] = "PAID"
                            cm.metadata_json = json.dumps(c_meta)
                            if hasattr(cm, "updated_at"):
                                cm.updated_at = now_settle
                except Exception:
                    pass
        plan_re.updated_at = now_settle

        tx_re.status = "COMPLETED"
        tx_re.reference_code = charge_id or f"TX-{attempt_id}"
        tx_re.external_reference = charge_id
        if is_manual or payload.manual_cash_payment:
            cash_receipt_reason = (payload.cash_receipt_reason or "").strip()
            tx_re.notes = f"Pago manual en caja: {cash_receipt_reason}" if cash_receipt_reason else "Pago manual en efectivo"
            tx_re.provider = "MANUAL_CASH"
            tx_re.payment_method = "EFECTIVO"
            if is_staff and x_staff_user_id:
                try:
                    tx_re.registered_by = uuid.UUID(str(x_staff_user_id))
                except Exception:
                    pass
        elif is_demo_charge:
            base_note = payload.notes or f"Pago de cuota {inst_re.installment_number} confirmado"
            tx_re.notes = f"{base_note} [SANDBOX SIMULADO - SIN CARGO REAL]"
        else:
            tx_re.notes = payload.notes or f"Pago de cuota {inst_re.installment_number} confirmado"
        tx_re.payment_date = now_settle

        # Notificación financiera persistente para el odontólogo / clínica (O-005 / O-044)
        try:
            with db.begin_nested():
                from app.models.clinic import Clinic as ClinicModel, UserNotification as UserNotifModel
                clinic_obj = db.query(ClinicModel).filter(ClinicModel.id == plan_re.clinic_id).first()
                if clinic_obj and clinic_obj.professional_id:
                    sandbox_tag = " (Sandbox simulado)" if is_demo_charge else ""
                    db.add(
                        UserNotifModel(
                            clinic_id=plan_re.clinic_id,
                            recipient_user_id=clinic_obj.professional_id,
                            recipient_role="DENTIST",
                            notification_type="PAYMENT_RECEIVED",
                            resource_type="PAYMENT",
                            resource_id=str(tx_re.id),
                            title="Pago de tratamiento recibido",
                            message=f"Se registró el pago {tx_re.payment_method} de S/ {float(pay_amount):.2f} (Cuota {inst_re.installment_number}/{plan_re.number_of_installments}){sandbox_tag}. Recibo {receipt_number}.",
                            is_read=False,
                            created_at=now_settle,
                        )
                    )
        except Exception:
            pass

        db.commit()

        return {
            "status": "success",
            "attempt_id": attempt_id,
            "transaction_id": str(tx_re.id),
            "charge_id": charge_id,
            "receipt_number": receipt_number,
            "installment_id": str(inst_re.id),
            "installment_status": inst_re.status,
            "plan_status": plan_re.status,
            "pending_balance": float(inst_re.pending_balance),
            "plan_pending_balance": float(plan_re.pending_balance),
            "provider": active_provider,
            "payment_method": tx_re.payment_method,
            "is_simulated": is_demo_charge,
            "is_sandbox_simulated": is_demo_charge,
            "real_payments_enabled": real_payments_active,
            "payment_mode": "SANDBOX_SIMULATED" if is_demo_charge else ("MANUAL_CASH" if (is_manual or payload.manual_cash_payment) else "LIVE"),
        }

    elif call_result == "SIMULATED":
        tx_re.status = "SIMULATED"
        tx_re.reference_code = charge_id
        tx_re.external_reference = charge_id
        tx_re.notes = "Operación de prueba simulada (No amortiza ledger bancario comercial)"
        inst_re.status = "PENDING"
        db.commit()
        return {
            "status": "simulated",
            "attempt_id": attempt_id,
            "transaction_id": str(tx_re.id),
            "charge_id": charge_id,
            "receipt_number": receipt_number,
            "installment_id": str(inst_re.id),
            "installment_status": "PENDING",
            "plan_status": plan_re.status,
            "pending_balance": float(inst_re.pending_balance),
            "plan_pending_balance": float(plan_re.pending_balance),
            "provider": active_provider,
            "message": "Operación simulada en QA; no se afecta saldo contable.",
        }

    elif call_result in ("PENDING", "TIMEOUT"):
        inst_re.status = "IN_PROCESS"
        inst_re.updated_at = now_settle

        tx_re.status = "PENDING_RECONCILIATION"
        tx_re.reference_code = charge_id or f"TIMEOUT-{attempt_id}"
        tx_re.external_reference = charge_id
        tx_re.notes = f"Pendiente de reconciliación: {err_detail or 'En proceso en pasarela'}"

        db.commit()

        return JSONResponse(
            status_code=status.HTTP_202_ACCEPTED,
            content={
                "status": "pending_reconciliation",
                "attempt_id": attempt_id,
                "transaction_id": str(tx_re.id),
                "installment_status": inst_re.status,
                "message": "Transacción en proceso de reconciliación asíncrona.",
            }
        )

    elif call_result == "DECLINED":
        inst_re.status = "PENDING"
        tx_re.status = "FAILED"
        tx_re.reference_code = f"DECLINED-{attempt_id}"
        tx_re.notes = f"Rechazo bancario: {err_detail}"

        db.commit()

        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"Pago rechazado por la pasarela: {err_detail}",
        )

    elif call_result == "SERVICE_UNAVAILABLE":
        inst_re.status = "PENDING"
        tx_re.status = "FAILED"
        tx_re.notes = f"Servicio no disponible: {err_detail}"
        db.commit()
        raise HTTPException(status_code=status.HTTP_503_SERVICE_UNAVAILABLE, detail=err_detail)

    else:
        inst_re.status = "PENDING"
        tx_re.status = "FAILED"
        tx_re.notes = f"Error en procesamiento: {err_detail}"
        db.commit()
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=f"Error en pasarela: {err_detail}")

# ============================================================================
# MULTI-CLINIC MERCHANT AUTHORIZATIONS API
# ============================================================================

@router.post("/{user_id}/merchant-authorizations", status_code=status.HTTP_201_CREATED)
def create_merchant_authorization(
    user_id: uuid.UUID,
    payload: MerchantAuthorizationCreate,
    x_patient_id: Optional[str] = Header(None, alias="X-Patient-Id"),
    x_staff_role: Optional[str] = Header(None, alias="X-Staff-Role"),
    x_staff_user_id: Optional[str] = Header(None, alias="X-Staff-User-Id"),
    db: Session = Depends(get_db),
):
    """Registra autorización formal de cobro con consentimiento verificado e historial inmutable (V12 / V11-A03, V11-M08)."""
    # V12 (V11-A03 / AUTH-03): Personal de clínica/odontólogo no puede otorgar consentimiento por el paciente
    if (x_staff_role and x_staff_role.lower() in ("dentist", "clinic_admin", "receptionist", "staff")) or x_staff_user_id:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Los profesionales u odontólogos no pueden otorgar consentimiento en nombre del paciente. El consentimiento debe provenir del paciente titular autenticado.",
        )
    # V12 (V11-A03 / AUTH-01): X-Patient-Id es estrictamente obligatoria en llamadas internas
    if not x_patient_id or not str(x_patient_id).strip():
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Cabecera 'X-Patient-Id' requerida para otorgar mandatos de débito en servicios internos.",
        )
    # V12 (V11-A03 / AUTH-02): Identidad del paciente debe coincidir con user_id de ruta
    if str(user_id) != str(x_patient_id).strip():
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="No coincide la identidad del paciente titular autenticado.",
        )

    # V10 (V9-C01): Denegar explícitamente si consent_given no es True
    if payload.consent_given is not True:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Consentimiento informado y expreso requerido para autorizar débitos comerciales.",
        )

    method = db.query(PatientPaymentMethod).filter(
        PatientPaymentMethod.id == payload.payment_method_id,
        PatientPaymentMethod.user_id == user_id,
        PatientPaymentMethod.status == "ACTIVE",
    ).first()
    if not method:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Método de pago no encontrado o no activo para el paciente titular.",
        )

    clinic = db.query(Clinic).filter(Clinic.id == payload.clinic_id).first()
    if not clinic:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Clínica receptora no encontrada.")
    if not clinic.is_active:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="La clínica especificada no está activa.")

    now = datetime.now(timezone.utc)
    # V13 (V12-A04 / CONS-01, CONS-02): Validacion contra catalogo inmutable de terminos
    terms_ver = payload.terms_version or DEFAULT_TERMS_VERSION
    try:
        computed_hash = validate_terms_consent(terms_ver, payload.terms_hash)
    except ValueError as err:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"Terminos y condiciones invalidos: {str(err)}",
        )
    channel_used = payload.channel or "MOBILE_APP"

    # V14 (V13-C01 / CONS-14-01, CONS-14-02): Comprobar si ya existe un mandato ACTIVO o PENDIENTE
    existing_active = db.query(PatientMerchantAuthorization).filter(
        PatientMerchantAuthorization.patient_id == user_id,
        PatientMerchantAuthorization.clinic_id == clinic.id,
        PatientMerchantAuthorization.payment_method_id == method.id,
        PatientMerchantAuthorization.status.in_(["PENDING", "AUTHORIZED", "ACTIVE"]),
        PatientMerchantAuthorization.revoked_at.is_(None),
    ).first()

    if existing_active:
        if existing_active.status == "PENDING":
            existing_active.status = "AUTHORIZED"
            existing_active.consent_given = True
            existing_active.consent_timestamp = now
            existing_active.terms_version = terms_ver
            existing_active.terms_hash = computed_hash
            existing_active.actor_id = user_id
            existing_active.channel = channel_used
            existing_active.updated_at = now
        auth = existing_active
    else:
        # Generar un mandato completamente NUEVO con nuevo ID.
        # Mandatos revocados permanecen terminalmente revocados; planes antiguos vinculados
        # a mandatos revocados NO resucitan automáticamente sus permisos de débito.
        auth = PatientMerchantAuthorization(
            id=uuid.uuid4(),
            patient_id=user_id,
            payment_method_id=method.id,
            clinic_id=clinic.id,
            merchant_id=payload.merchant_id or f"MERCHANT-{clinic.id.hex[:8].upper()}",
            provider_subaccount_id=payload.provider_subaccount_id,
            provider_authorization_ref=payload.provider_authorization_ref or f"AUTH-{uuid.uuid4().hex[:8].upper()}",
            consent_given=True,
            consent_timestamp=now,
            status="AUTHORIZED",
            terms_version=terms_ver,
            terms_hash=computed_hash,
            actor_id=user_id,
            channel=channel_used,
            created_at=now,
            updated_at=now,
        )
        db.add(auth)

    # V12 (V11-M08 / AUTH-06, AUTH-07): Registro append-only en bitácora inmutable de eventos
    event = PatientMerchantAuthorizationEvent(
        id=uuid.uuid4(),
        authorization_id=auth.id,
        event_type="CONSENT_GRANTED",
        terms_version=terms_ver,
        terms_hash=computed_hash,
        actor_id=user_id,
        channel=channel_used,
        notes="Consentimiento expreso informado otorgado por el paciente titular.",
        created_at=now,
    )
    db.add(event)

    db.commit()
    db.refresh(auth)

    return {
        "id": str(auth.id),
        "status": auth.status,
        "authorization_id": str(auth.id),
        "patient_id": str(auth.patient_id),
        "clinic_id": str(auth.clinic_id),
        "merchant_id": auth.merchant_id,
        "consent_given": auth.consent_given,
        "status_mandate": auth.status,
        "terms_version": auth.terms_version,
        "terms_hash": auth.terms_hash,
    }


@router.delete("/{user_id}/merchant-authorizations/{authorization_id}")
def revoke_merchant_authorization(
    user_id: uuid.UUID,
    authorization_id: uuid.UUID,
    x_patient_id: Optional[str] = Header(None, alias="X-Patient-Id"),
    x_staff_role: Optional[str] = Header(None, alias="X-Staff-Role"),
    x_staff_user_id: Optional[str] = Header(None, alias="X-Staff-User-Id"),
    db: Session = Depends(get_db),
):
    """Revoca formalmente el consentimiento y mandato de débito automático con auditoría (V12 / V11-A03, V11-M08)."""
    # V12 (V11-A03 / AUTH-03): Personal de clínica no puede revocar mandatos de pacientes
    if (x_staff_role and x_staff_role.lower() in ("dentist", "clinic_admin", "receptionist", "staff")) or x_staff_user_id:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Personal clínico no autorizado para revocar mandatos del paciente titular.",
        )
    # V12 (V11-A03 / AUTH-01): X-Patient-Id obligatoria en revocación
    if not x_patient_id or not str(x_patient_id).strip():
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Cabecera 'X-Patient-Id' requerida para revocar mandatos de débito.",
        )
    # V12 (V11-A03 / AUTH-02): Paciente titular debe coincidir con user_id
    if str(user_id) != str(x_patient_id).strip():
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="No coincide la identidad del paciente titular autenticado.",
        )

    # V14 (CONS-14-04): Bloqueo pesimista para evitar carreras con cobros simultáneos
    auth = db.query(PatientMerchantAuthorization).filter(
        PatientMerchantAuthorization.id == authorization_id,
        PatientMerchantAuthorization.patient_id == user_id,
    ).with_for_update().first()
    if not auth:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Mandato de autorización no encontrado.")

    # V15 (V14-M06 / V15-11): Idempotencia terminal. Si ya está revocado, no alterar fecha ni duplicar eventos
    if auth.status == "REVOKED":
        return {
            "status": "revoked",
            "authorization_id": str(auth.id),
            "message": "El mandato ya se encuentra revocado previamente.",
            "revoked_at": auth.revoked_at.isoformat() if auth.revoked_at else None,
        }

    now = datetime.now(timezone.utc)
    auth.status = "REVOKED"
    auth.consent_given = False
    auth.revoked_at = now
    auth.updated_at = now

    # V12 (V11-M08 / AUTH-07): Evento append-only de revocación
    event = PatientMerchantAuthorizationEvent(
        id=uuid.uuid4(),
        authorization_id=auth.id,
        event_type="CONSENT_REVOKED",
        terms_version=auth.terms_version,
        terms_hash=auth.terms_hash,
        actor_id=user_id,
        channel="MOBILE_APP",
        notes="Mandato de débito automático revocado formalmente por el paciente titular.",
        created_at=now,
    )
    db.add(event)

    db.commit()
    return {"status": "revoked", "authorization_id": str(auth.id)}


# ============================================================================
# CULQI WEBHOOKS & BIDIRECTIONAL VERIFICATION CALLBACK
# ============================================================================

@router.post("/webhooks/culqi")
def culqi_webhook_receiver(
    payload: CulqiWebhookPayload,
    token: Optional[str] = Query(None),
    x_culqi_webhook_token: Optional[str] = Header(None),
    db: Session = Depends(get_db),
):
    """
    Receptor Seguro de Webhooks de Culqi con Verificación Bidireccional Obligatoria.
    1. Valida el token secreto configurado en CulqiPanel (hmac compare_digest).
    2. Comprueba idempotencia por event ID / external_reference en PostgreSQL.
    3. Para eventos charge.creation.succeeded:
       - Realiza una llamada directa con la llave secreta (GET /v2/charges/{id}) a Culqi.
       - Valida coincidencia exacta de monto, moneda y cuota.
       - Aplica la amortización relacional en PostgreSQL únicamente si la verificación es exitosa.
    """
    # 1. Validación de Token Secreto (V5-07: Fail-Closed estricto si falta secreto)
    expected_token = settings.CULQI_WEBHOOK_SECRET
    if not expected_token or expected_token.startswith("wh_sec_sample") or "placeholder" in expected_token or expected_token.startswith("your_"):
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="Servicio Culqi no configurado: falta CULQI_WEBHOOK_SECRET. Rechazo Fail-Closed.",
        )

    token_received = token or x_culqi_webhook_token
    if not token_received or not CulqiClient.validate_webhook_secret_token(token_received, expected_token):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Token de autenticación de webhook Culqi inválido o ausente.",
        )

    # 2. Clave secreta obligatoria para verificación bidireccional (V5-07)
    if not settings.CULQI_SECRET_KEY or settings.CULQI_SECRET_KEY.startswith("sk_test_sample") or "placeholder" in settings.CULQI_SECRET_KEY or settings.CULQI_SECRET_KEY.startswith("your_"):
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="Servicio Culqi no configurado: falta CULQI_SECRET_KEY para verificación. Rechazo Fail-Closed.",
        )

    event_id = payload.id
    event_type = payload.type
    charge_data = payload.data or {}
    charge_id = charge_data.get("id")

    # 3. Idempotencia de Evento
    if charge_id:
        existing_tx = db.query(PaymentTransaction).filter(
            or_(
                PaymentTransaction.external_reference == charge_id,
                PaymentTransaction.idempotency_key == f"evt_{event_id}",
            ),
            PaymentTransaction.status == "COMPLETED",
        ).first()
        if existing_tx:
            return {
                "status": "ignored_duplicate",
                "event_id": event_id,
                "charge_id": charge_id,
                "message": "Evento ya procesado previamente de forma idempotente.",
            }

    # 4. Procesar cargos exitosos
    if event_type == "charge.creation.succeeded" and charge_id:
        meta = charge_data.get("metadata") or {}
        installment_id_str = meta.get("installment_id")
        patient_id_str = meta.get("patient_id")
        clinic_id_str = meta.get("clinic_id")
        attempt_id = meta.get("attempt_id")

        # V5-07: Metadatos obligatorios para correlación contable estricta
        if not installment_id_str or not attempt_id or not patient_id_str or not clinic_id_str:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Metadatos incompletos en el webhook de Culqi: se requieren installment_id, patient_id, clinic_id y attempt_id.",
            )

        try:
            inst_uuid = uuid.UUID(str(installment_id_str))
        except ValueError:
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Formato de installment_id inválido en metadata.")

        # Verificación bidireccional obligatoria contra Culqi (V5-07)
        culqi_client = CulqiClient(secret_key=settings.CULQI_SECRET_KEY)
        try:
            verified_charge = culqi_client.verify_webhook_charge_authenticity(
                charge_id=charge_id,
                expected_amount=charge_data.get("amount", 0),
                expected_currency=charge_data.get("currency_code", "PEN"),
                expected_installment_id=str(inst_uuid),
            )
        except CulqiError as exc:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail=f"Fallo de verificación de autenticidad contra Culqi: {exc.message}",
            )

        # Monto y moneda extraídos de la respuesta verificada por la API de Culqi (V5-07)
        amount_cents = verified_charge.get("amount", 0)
        curr = (verified_charge.get("currency_code") or "PEN").upper()
        if curr != "PEN":
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=f"Moneda no admitida: {curr}. Se requiere PEN.")
        amount_pen = (Decimal(str(amount_cents)) / Decimal("100")).quantize(Decimal("0.01"))

        # Actualizar base de datos de manera atómica con bloqueo pesimista
        inst = db.query(Installment).filter(Installment.id == inst_uuid).with_for_update().first()
        if not inst:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Cuota no encontrada en la base de datos.")

        plan = db.query(InstallmentPlan).filter(InstallmentPlan.id == inst.plan_id).with_for_update().first()
        if not plan:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Plan de cuotas no encontrado.")

        # Validar correspondencia de paciente y clínica (Tenant Isolation)
        if str(plan.patient_id) != str(patient_id_str) or str(plan.clinic_id) != str(clinic_id_str):
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Inconsistencia de tenencia: los metadatos de paciente o clínica no corresponden al plan registrado.",
            )

        # V5-07: Prohibición estricta de pagos huérfanos. Se exige transacción local previa en PROCESSING o PENDING_RECONCILIATION
        tx = db.query(PaymentTransaction).filter(
            PaymentTransaction.idempotency_key == attempt_id,
            PaymentTransaction.installment_id == inst.id,
        ).with_for_update().first()

        if not tx or tx.status not in ("PROCESSING", "PENDING_RECONCILIATION"):
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Rechazo de pago huérfano: no existe una transacción local previa iniciada por el paciente en estado PROCESSING o PENDING_RECONCILIATION.",
            )

        # V5-07: Bloqueo de sobrepagos en el webhook sin amortizar
        if amount_pen > inst.pending_balance:
            tx.status = "OVERPAYMENT_RECONCILIATION_REQUIRED"
            tx.notes = (tx.notes or "") + f" [Sobrepago detectado en webhook Culqi: monto {amount_pen} > saldo {inst.pending_balance}]"
            db.commit()
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail=f"Sobrepago rechazado: el monto del cargo ({amount_pen}) supera el saldo pendiente de la cuota ({inst.pending_balance}).",
            )

        now = datetime.now(timezone.utc)
        inst.paid_amount += amount_pen
        inst.pending_balance = max(Decimal("0.00"), inst.amount - inst.paid_amount)
        if inst.pending_balance <= Decimal("0.00"):
            inst.status = "PAID"
            inst.paid_at = now
        else:
            inst.status = "PARTIAL"
        inst.updated_at = now

        plan.pending_balance = max(Decimal("0.00"), plan.pending_balance - amount_pen)
        all_insts = db.query(Installment).filter(Installment.plan_id == plan.id).all()
        if all(i.status == "PAID" for i in all_insts):
            plan.status = "COMPLETED"
        plan.updated_at = now

        tx.status = "COMPLETED"
        tx.external_reference = charge_id
        tx.notes = (tx.notes or "") + f" [Reconciliado por Webhook Culqi {event_id}]"
        tx.payment_date = now

        db.commit()

        return {
            "status": "processed",
            "event_id": event_id,
            "charge_id": charge_id,
            "installment_id": str(inst.id),
            "installment_status": inst.status,
            "plan_status": plan.status,
            "pending_balance": float(inst.pending_balance),
            "plan_pending_balance": float(plan.pending_balance),
        }

    return {"status": "unhandled_event", "event_id": event_id, "type": event_type}


# ============================================================================
# MERCADO PAGO WEBHOOKS & BIDIRECTIONAL VERIFICATION CALLBACK (DOMINIO B)
# ============================================================================

@router.post("/webhooks/mercadopago")
def mercadopago_clinic_webhook_receiver(
    payload: MercadoPagoWebhookPayload,
    x_signature: Optional[str] = Header(None, alias="x-signature"),
    x_request_id: Optional[str] = Header(None, alias="x-request-id"),
    data_id: Optional[str] = Query(None, alias="data.id"),
    event_type: Optional[str] = Query(None, alias="type"),
    db: Session = Depends(get_db),
):
    """
    Receptor Seguro de Webhooks de Mercado Pago (Dominio B - Pagos de Pacientes).
    1. Valida criptográficamente la cabecera x-signature (ts=...,v1=...) y x-request-id.
    2. Comprueba idempotencia por payment_id / external_reference en PostgreSQL.
    3. Para eventos de pago aprobados:
       - Realiza Secondary Verification Callback (GET /v1/payments/{id}) con Access Token privado.
       - Valida monto exacto en PEN y pertenencia de la cuota en metadata.
       - Aplica amortización relacional atómica en PostgreSQL.
    """
    # 1. Determinación de IDs del evento
    raw_id = None
    if payload.data and isinstance(payload.data, dict):
        raw_id = payload.data.get("id")
    if not raw_id:
        raw_id = data_id or payload.id

    payment_id = str(raw_id) if raw_id else None
    action_type = payload.action or payload.type or event_type or "payment"

    # 2. Validación de firma criptográfica obligatoria (CRÍTICO-03 Fail-Closed)
    if not x_signature:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Cabecera x-signature requerida para verificar el webhook de Mercado Pago.",
        )

    # 2. Secreto de webhook obligatorio Fail-Closed (Defecto 4)
    secret_key = settings.MERCADOPAGO_WEBHOOK_SECRET
    if not secret_key or secret_key.startswith("wh_sec_sample") or secret_key.startswith("mp_wh_secret_sample") or "placeholder" in secret_key or secret_key.startswith("your_"):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Secreto de webhook de Mercado Pago no configurado en el servidor. Rechazo Fail-Closed.",
        )

    is_valid = MercadoPagoClinicClient.validate_webhook_signature(
        x_signature=x_signature,
        x_request_id=x_request_id or "",
        data_id=payment_id or "",
        secret_key=secret_key,
    )
    if not is_valid:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Firma criptográfica de webhook Mercado Pago inválida o expirada.",
        )

    if not payment_id:
        return {"status": "ignored", "detail": "Evento sin identificador de pago."}

    # 3. Idempotencia: Verificar si el pago ya fue aplicado
    existing_tx = db.query(PaymentTransaction).filter(
        or_(
            PaymentTransaction.external_reference == payment_id,
            PaymentTransaction.idempotency_key == f"mp_evt_{payment_id}",
        ),
        PaymentTransaction.status == "COMPLETED",
    ).first()
    if existing_tx:
        return {
            "status": "ignored_duplicate",
            "payment_id": payment_id,
            "message": "Pago de Mercado Pago ya procesado previamente de forma idempotente.",
        }

    # 4. Verificación y Amortización Fail-Closed
    if action_type in ("payment.created", "payment.updated", "payment"):
        # Verificación obligatoria contra API oficial de Mercado Pago
        if not settings.MERCADOPAGO_ACCESS_TOKEN or settings.MERCADOPAGO_ACCESS_TOKEN.startswith("APP_USR-sample") or "placeholder" in settings.MERCADOPAGO_ACCESS_TOKEN or settings.MERCADOPAGO_ACCESS_TOKEN.startswith("your_") or "<" in settings.MERCADOPAGO_ACCESS_TOKEN:
            raise HTTPException(
                status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
                detail="Access Token de Mercado Pago no configurado para verificar autenticidad del pago. Rechazo Fail-Closed.",
            )

        mp_client = MercadoPagoClinicClient(
            access_token=settings.MERCADOPAGO_ACCESS_TOKEN,
            public_key=settings.MERCADOPAGO_PUBLIC_KEY,
            webhook_secret=settings.MERCADOPAGO_WEBHOOK_SECRET,
        )
        try:
            payment_details = mp_client.get_payment(payment_id)
        except Exception as exc:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail=f"Fallo al verificar el pago {payment_id} contra Mercado Pago: {str(exc)}",
            )

        # Si el pago no fue aprobado por el banco, no amortizar
        if not payment_details or payment_details.get("status") not in ("approved", "accredited"):
            return {
                "status": "pending_or_declined",
                "payment_id": payment_id,
                "mp_status": payment_details.get("status") if payment_details else None,
                "message": "Pago no aprobado por la pasarela; saldo no modificado.",
            }

        pay_amount = Decimal(str(payment_details.get("transaction_amount", 0.0)))
        currency = str(payment_details.get("currency_id", "")).upper()
        if currency != "PEN":
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail=f"Moneda inválida ({currency}). Solo se aceptan cobros en PEN.",
            )
        if pay_amount <= Decimal("0.00"):
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="El monto reportado por la pasarela debe ser estrictamente mayor a 0.",
            )

        metadata = payment_details.get("metadata", {}) or {}
        installment_id_str = metadata.get("installment_id")
        attempt_id = metadata.get("attempt_id") or payment_details.get("external_reference")

        if not installment_id_str:
            return {
                "status": "acknowledged",
                "payment_id": payment_id,
                "message": "Pago sin metadata de cuota. Evento registrado sin amortización.",
            }

        try:
            inst_uuid = uuid.UUID(str(installment_id_str))
        except ValueError:
            return {"status": "error", "detail": "Formato de installment_id inválido en metadata."}

        inst = db.query(Installment).filter(Installment.id == inst_uuid).with_for_update().first()
        if not inst:
            return {"status": "error", "detail": "Cuota no encontrada en la base de datos."}

        plan = db.query(InstallmentPlan).filter(InstallmentPlan.id == inst.plan_id).with_for_update().first()
        now = datetime.now(timezone.utc)

        if pay_amount <= Decimal("0.00"):
            return {
                "status": "rejected",
                "payment_id": payment_id,
                "detail": "El monto del pago confirmado debe ser estrictamente mayor a 0. No se amortiza saldo.",
            }

        # V5 (ALTO V4-05): Correlación comercial obligatoria y eliminación de pagos huérfanos
        meta_clinic_id = metadata.get("clinic_id")
        meta_patient_id = metadata.get("patient_id")

        if not meta_clinic_id or not meta_patient_id or not attempt_id:
            return {
                "status": "rejected",
                "payment_id": payment_id,
                "detail": "Correlación incompleta: metadata obligatoria (clinic_id, patient_id, attempt_id) ausente. Amortización denegada.",
            }

        if str(plan.clinic_id) != str(meta_clinic_id):
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail=f"Inconsistencia contable: La clínica reportada en metadata ({meta_clinic_id}) no coincide con la clínica acreedora ({plan.clinic_id}).",
            )

        if str(plan.patient_id) != str(meta_patient_id):
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail=f"Inconsistencia contable: El paciente reportado en metadata ({meta_patient_id}) no coincide con el paciente titular ({plan.patient_id}).",
            )

        # 3. Estado previo de la cuota (prevenir doble consumo)
        if inst.status == "PAID":
            return {
                "status": "already_paid",
                "payment_id": payment_id,
                "installment_id": str(inst.id),
                "message": "La cuota ya se encuentra totalmente saldada. No se amortiza saldo adicional para evitar duplicación.",
            }

        # 4. Exigir localización de transacción local pendiente previa (Prohibido liquidar pagos huérfanos)
        tx = db.query(PaymentTransaction).filter(
            or_(
                PaymentTransaction.idempotency_key == attempt_id,
                PaymentTransaction.external_reference == payment_id,
            ),
            PaymentTransaction.installment_id == inst.id,
        ).first()

        if not tx:
            return {
                "status": "rejected",
                "payment_id": payment_id,
                "installment_id": str(inst.id),
                "detail": "Pago huérfano rechazado: no existe transacción local previa registrada para este intento. No se amortiza saldo.",
            }

        if tx.status == "COMPLETED":
            return {
                "status": "already_completed",
                "payment_id": payment_id,
                "installment_id": str(inst.id),
                "message": "Transacción ya reconciliada previamente.",
            }

        # V7 (V6-A05): Verificación EXACTA de monto, moneda, titularidad y estado permitido
        tx_expected_amount = Decimal(str(tx.amount)).quantize(Decimal("0.01"))
        if pay_amount != tx_expected_amount:
            tx.status = "AMOUNT_MISMATCH"
            tx.notes = (tx.notes or "") + f" [DISCREPANCIA: Esperado S/. {tx_expected_amount}, Recibido S/. {pay_amount}]"
            db.commit()
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail=f"Discrepancia exacta de importe: la transacción original requería S/. {tx_expected_amount:.2f}, pero Mercado Pago acreditó S/. {pay_amount:.2f}. Conciliación rechazada sin amortización.",
            )

        pay_currency = str(payment_details.get("currency_id", "")).upper()
        expected_currency = str(tx.currency or "PEN").upper()
        if pay_currency != expected_currency:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail=f"Discrepancia en moneda: esperada {expected_currency}, recibida {pay_currency}.",
            )

        if str(tx.clinic_id) != str(plan.clinic_id) or str(tx.patient_id) != str(plan.patient_id):
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Discrepancia de titularidad clínica/paciente entre la transacción y el plan.",
            )

        if tx.status in ("FAILED", "CANCELLED"):
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail=f"Estado local no reconciliable ({tx.status}). Conciliación rechazada.",
            )

        # 5. Protección contra sobrepago (Fail-Closed)
        if pay_amount > inst.pending_balance:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail=f"Sobrepago detectado: El monto del pago (S/. {pay_amount:.2f}) excede el saldo pendiente de la cuota (S/. {inst.pending_balance:.2f}). Transacción bloqueada.",
            )

        inst.paid_amount += pay_amount
        inst.pending_balance = inst.amount - inst.paid_amount
        if inst.pending_balance <= Decimal("0.00"):
            inst.status = "PAID"
            inst.paid_at = now
        else:
            inst.status = "PARTIAL"
        inst.updated_at = now

        plan.pending_balance = max(Decimal("0.00"), plan.pending_balance - pay_amount)
        all_insts = db.query(Installment).filter(Installment.plan_id == plan.id).all()
        if all(i.status == "PAID" for i in all_insts):
            plan.status = "COMPLETED"
        plan.updated_at = now

        tx.status = "COMPLETED"
        tx.external_reference = payment_id
        tx.notes = (tx.notes or "") + f" [Reconciliado por Webhook Mercado Pago {payment_id}]"
        tx.payment_date = now

        db.commit()

        return {
            "status": "processed",
            "payment_id": payment_id,
            "installment_id": str(inst.id),
            "installment_status": inst.status,
            "plan_status": plan.status,
            "pending_balance": float(inst.pending_balance),
            "plan_pending_balance": float(plan.pending_balance),
        }

    return {"status": "unhandled_event", "action": action_type}
