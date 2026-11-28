import logging
logger = logging.getLogger(__name__)
from decimal import Decimal

import re

import os

import uuid

import math

from datetime import datetime, timezone, timedelta

from typing import List, Optional

from dateutil.relativedelta import relativedelta

from fastapi import APIRouter, Depends, HTTPException, status, Header

from fastapi.responses import HTMLResponse

from pydantic import BaseModel

from sqlalchemy import or_, and_

from sqlalchemy.orm import Session

from app.core.database import SessionLocal

from app.core.dependencies import verify_internal_token

from app.models.subscription import Plan, Subscription, SubscriptionPayment, SubscriptionInvoice

from app.core.config import settings

from app.services.mercadopago_client import (

    MercadoPagoSubscriptionClient,

    MercadoPagoError,

    MercadoPagoPaymentDeclinedError,

)

from app.schemas.subscription import (

    TrialActivationRequestInternal,

    SubscriptionResponse,

    PlanResponse,

    SubscriptionCheckoutRequest,

    SubscriptionCheckoutResponse,

    SubscriptionPaymentResponse,

    SubscriptionInvoiceResponse,

    SubscriptionCancelRequest,

    SubscriptionPauseRequest,

    MercadoPagoWebhookPayload,

)



router = APIRouter(prefix="/internal", tags=["Internal Subscription"], dependencies=[Depends(verify_internal_token)])





def get_db():

    db = SessionLocal()

    try:

        yield db

    finally:

        db.close()





def _resolve_clinic_id_for_user(db: Optional[Session], user_id: uuid.UUID) -> Optional[uuid.UUID]:
    """clinic_id se resuelve vía Gateway/clinic-service para respetar aislamiento estricto de esquemas."""
    return None


def _reconcile_subscription_from_paid_payments(sub: Subscription, db: Session, force: bool = False) -> bool:
    """Concilia idempotentemente un pago PAID ya persistido si la suscripción no reflejó la vigencia."""
    if not sub:
        return False
    now = datetime.now(timezone.utc)
    latest_paid = (
        db.query(SubscriptionPayment)
        .filter(
            SubscriptionPayment.subscription_id == sub.id,
            SubscriptionPayment.status == "PAID",
        )
        .order_by(SubscriptionPayment.created_at.desc())
        .first()
    )
    if not latest_paid:
        return False

    plan_obj = db.query(Plan).filter(Plan.id == latest_paid.plan_id).first()
    if not plan_obj or plan_obj.code == "TRIAL":
        return False

    paid_at = latest_paid.created_at if latest_paid.created_at.tzinfo else latest_paid.created_at.replace(tzinfo=timezone.utc)
    expected_end = paid_at + (relativedelta(years=1) if plan_obj.code == "CLINIC_ANNUAL" else relativedelta(months=1))
    if expected_end <= now:
        return False

    sub_updated = sub.updated_at if (sub.updated_at and sub.updated_at.tzinfo) else (sub.updated_at.replace(tzinfo=timezone.utc) if sub.updated_at else paid_at)
    # Solo auto-reconciliar si explícitamente se invoca (/reconcile) o si no hubo expiración manual posterior al pago
    if not force and sub.status not in ("AUTHORIZED_PENDING_PAYMENT", "PENDING_RECONCILIATION"):
        if not (sub.status == "EXPIRED" and sub_updated <= paid_at + timedelta(seconds=5)):
            return False

    sub.plan_id = plan_obj.id
    sub.status = "ACTIVE"
    sub.start_date = paid_at
    sub.end_date = expected_end
    sub.updated_at = now
    db.commit()
    db.refresh(sub)
    return True


def _format_subscription_response(
    sub: Subscription,
    db: Optional[Session] = None,
    clinic_id: Optional[uuid.UUID] = None,
) -> SubscriptionResponse:

    now = datetime.now(timezone.utc)

    sub_end = sub.end_date if sub.end_date.tzinfo else sub.end_date.replace(tzinfo=timezone.utc)

    

    delta_seconds = (sub_end - now).total_seconds()

    delta_days = max(0, int(math.ceil(delta_seconds / 86400.0)))

    delta_months = max(0, math.ceil(delta_days / 30.4))

    

    has_time_remaining = (sub_end > now)
    is_cancelled = sub.status in ("CANCELLED", "CANCELLATION_PENDING")
    is_paid_plan = getattr(sub.plan, "code", "") != "TRIAL" if getattr(sub, "plan", None) else False

    # HU0038 / O-082 Reglas de acceso:
    # Caso D: Si la suscripción fue cancelada pero el período pagado sigue vigente (sub_end > now)
    # y es un plan pagado, conserva acceso completo durante los días restantes.
    # Caso C: Si fue cancelada y el período terminó, entra a modo solo lectura.
    # Casos A y B: TRIAL o ACTIVE vencidos sin renovación pasan a solo lectura.
    if is_cancelled:
        if is_paid_plan and has_time_remaining:
            is_active = True
            is_read_only = False
            effective_status = "CANCELLED"
        else:
            is_active = False
            is_read_only = True
            effective_status = "CANCELLED"
    elif sub.status in ("TRIAL", "ACTIVE"):
        is_active = has_time_remaining
        is_read_only = not is_active
        effective_status = sub.status if has_time_remaining else "EXPIRED"
    else:
        is_active = False
        is_read_only = True
        effective_status = sub.status

    is_trial = sub.status == "TRIAL"
    is_warning = is_active and (delta_days <= 3)

    # Regla PO B8: Auditoría y clasificación de pagos reales vs simulaciones/sandbox QA
    has_real_payment = False
    is_simulated = False
    is_qa_sandbox_payment = False
    if getattr(sub, "payments", None):
        for p in sub.payments:
            if getattr(p, "status", None) == "PAID":
                card_last_four = getattr(p, "card_last_four", "") or ""
                txn_code = getattr(p, "transaction_code", "") or ""
                if txn_code.startswith("QA-SBX-"):
                    is_qa_sandbox_payment = True
                    is_simulated = True
                elif card_last_four in ("4242", "0002") or txn_code.startswith(("TXN-SUB-", "SIM-")):
                    is_simulated = True
                else:
                    has_real_payment = True

    if has_real_payment:
        payment_origin = "REAL_CONFIRMED"
    elif is_qa_sandbox_payment:
        payment_origin = "QA_SANDBOX"
    elif is_simulated:
        payment_origin = "SIMULATED"
    elif sub.status == "TRIAL":
        payment_origin = "TRIAL"
    else:
        payment_origin = "NONE"

    resolved_clinic_id = clinic_id or _resolve_clinic_id_for_user(db, sub.user_id)

    return SubscriptionResponse(
        id=sub.id,
        user_id=sub.user_id,
        plan_id=sub.plan_id,
        clinic_id=resolved_clinic_id,
        status=effective_status,
        start_date=sub.start_date,
        end_date=sub.end_date,
        days_remaining=delta_days,
        months_remaining=delta_months,
        is_active=is_active,
        is_trial=is_trial,
        is_warning=is_warning,
        is_read_only=is_read_only,
        is_cancelled=is_cancelled,
        plan=PlanResponse.from_orm(sub.plan),
        has_real_payment=has_real_payment,
        is_simulated=is_simulated,
        is_qa_sandbox_payment=is_qa_sandbox_payment,
        payment_origin=payment_origin,
    )


class ReconcileSubscriptionInternalRequest(BaseModel):
    user_id: uuid.UUID


@router.get("/subscriptions/config")
def get_subscription_payment_config_internal():
    """Configuración no secreta de pasarela y compuerta de seguridad del Product Owner."""
    env_val = (getattr(settings, "ENVIRONMENT", "development") or "development").strip().lower()
    is_qa_env = env_val in ("testing", "test", "qa", "staging", "local")
    real_enabled = bool(getattr(settings, "ALLOW_REAL_SUBSCRIPTION_PAYMENTS", False))
    qa_sbx_enabled = bool(is_qa_env and getattr(settings, "ALLOW_QA_SUBSCRIPTION_SANDBOX", False))
    mp_pub = (getattr(settings, "MERCADOPAGO_PUBLIC_KEY", "") or "").strip()
    mp_token = (getattr(settings, "MERCADOPAGO_ACCESS_TOKEN", "") or "").strip()
    mp_direct_ready = bool(
        real_enabled
        and mp_token
        and not any(k in mp_token.lower() for k in ("sample", "placeholder", "your_"))
    )
    if real_enabled:
        card_mode = "REAL_GATEWAY"
        yape_mode = "REAL_GATEWAY"
        policy_msg = "Pasarela de pagos reales autorizada."
    elif qa_sbx_enabled:
        card_mode = "QA_SANDBOX_TOKENIZED"
        yape_mode = "QA_SANDBOX_VERIFIED"
        policy_msg = (
            "Pagos reales deshabilitados por política de seguridad del Product Owner. "
            "Modo QA Sandbox activo sin cobros con dinero real."
        )
    else:
        card_mode = "POLICY_BLOCKED"
        yape_mode = "POLICY_BLOCKED"
        policy_msg = "Pagos reales deshabilitados por política de seguridad del Product Owner."

    return {
        "environment": env_val,
        "is_qa_env": is_qa_env,
        "real_payments_enabled": real_enabled,
        "qa_sandbox_enabled": qa_sbx_enabled,
        "mercadopago_public_key": mp_pub,
        "mercadopago_direct_settlement_ready": mp_direct_ready,
        "mercadopago_yape_status": "AVAILABLE" if mp_direct_ready else "BLOCKED_EXTERNAL",
        "card_flow_mode": card_mode,
        "yape_flow_mode": yape_mode,
        "supported_qa_methods": ["TARJETA", "YAPE"] if qa_sbx_enabled else [],
        "policy_message": policy_msg,
    }


@router.post("/subscriptions/reconcile")
def reconcile_subscription_internal(payload: ReconcileSubscriptionInternalRequest, db: Session = Depends(get_db)):
    """Conciliación idempotente de pagos PAID confirmados con vigencia de suscripción."""
    sub = db.query(Subscription).filter(Subscription.user_id == payload.user_id).first()
    if not sub:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Suscripción no encontrada.")

    reconciled = _reconcile_subscription_from_paid_payments(sub, db, force=True)
    if reconciled:
        db.commit()
        db.refresh(sub)

    return {
        "reconciled": reconciled,
        "subscription": _format_subscription_response(sub, db=db).model_dump(),
    }


@router.post("/subscriptions/trial", response_model=SubscriptionResponse, status_code=status.HTTP_201_CREATED)

def activate_trial_internal(payload: TrialActivationRequestInternal, db: Session = Depends(get_db)):

    plan = db.query(Plan).filter(Plan.code == payload.plan_code).first()

    if not plan:

        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail=f"Plan '{payload.plan_code}' not found.")



    existing_sub = db.query(Subscription).filter(Subscription.user_id == payload.user_id).first()

    if existing_sub:

        return _format_subscription_response(existing_sub)



    now = datetime.now(timezone.utc)

    if plan.trial_duration_unit.upper() == "MONTHS":

        end_date = now + relativedelta(months=plan.trial_duration_value)

    else:

        end_date = now + relativedelta(days=plan.trial_duration_value)



    sub = Subscription(

        user_id=payload.user_id,

        plan_id=plan.id,

        status="TRIAL",

        start_date=now,

        end_date=end_date,

    )

    db.add(sub)

    db.commit()

    db.refresh(sub)

    return _format_subscription_response(sub)





@router.get("/subscriptions/by-user/{user_id}", response_model=SubscriptionResponse)

def get_user_subscription_internal(user_id: uuid.UUID, db: Session = Depends(get_db)):

    sub = db.query(Subscription).filter(Subscription.user_id == user_id).first()

    if not sub:

        # If no subscription exists, auto-provision default TRIAL

        trial_plan = db.query(Plan).filter(Plan.code == "TRIAL").first()

        if not trial_plan:

            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Subscription plan not configured.")

        now = datetime.now(timezone.utc)

        sub = Subscription(

            user_id=user_id,

            plan_id=trial_plan.id,

            status="TRIAL",

            start_date=now,

            end_date=now + relativedelta(months=6),

        )

        db.add(sub)

        db.commit()

        db.refresh(sub)

    else:

        _reconcile_subscription_from_paid_payments(sub, db, force=False)

    return _format_subscription_response(sub, db=db)





@router.get("/plans", response_model=List[PlanResponse])

def get_active_plans_internal(db: Session = Depends(get_db)):

    """HU0035: Catálogo de planes comerciales activos"""

    plans = db.query(Plan).filter(Plan.is_active == True).order_by(Plan.price_cents.asc()).all()

    return [PlanResponse.from_orm(p) for p in plans]





@router.post("/subscriptions/checkout", response_model=SubscriptionCheckoutResponse)

def checkout_subscription_internal(payload: SubscriptionCheckoutRequest, db: Session = Depends(get_db)):

    """

    HU0036: Procesamiento de pago seguro y activación/renovación del plan SaaS.

    Integra Mercado Pago Preapproval / Pagos con idempotencia por attempt_id.

    """

    # Paso 0: Determinar y cargar el plan solicitado

    target_code = payload.plan_code

    if target_code in ("BASIC_MONTHLY", "PROFESSIONAL_MONTHLY", "PRO"):

        target_code = "PRO_MONTHLY"

    plan = db.query(Plan).filter(Plan.code == target_code, Plan.is_active == True).first()

    if not plan:

        plan = db.query(Plan).filter(Plan.code == payload.plan_code, Plan.is_active == True).first()

    if not plan:

        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail=f"Plan '{payload.plan_code}' no disponible.")



    # Cargar o inicializar la suscripción del usuario titular

    sub = db.query(Subscription).filter(Subscription.user_id == payload.user_id).first()

    if not sub:

        trial_plan = db.query(Plan).filter(Plan.code == "TRIAL").first()

        now_dt = datetime.now(timezone.utc)

        sub = Subscription(

            user_id=payload.user_id,

            plan_id=trial_plan.id if trial_plan else None,

            status="TRIAL",

            start_date=now_dt,

            end_date=now_dt + relativedelta(months=6),

        )

        db.add(sub)

        db.commit()

        db.refresh(sub)



    # Paso 1: Idempotencia temprana segura sin comodines LIKE (V5-01)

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



        # Búsqueda exacta sin LIKE con comodines

        existing_payment = db.query(SubscriptionPayment).filter(

            or_(

                SubscriptionPayment.transaction_code == raw_attempt,

                SubscriptionPayment.transaction_code.endswith(f"-{raw_attempt}")

            )

        ).first()



        if existing_payment:

            # Validar pertenencia obligatoria al usuario autenticado (V5-01)

            if str(existing_payment.user_id) != str(payload.user_id):

                raise HTTPException(

                    status_code=status.HTTP_409_CONFLICT,

                    detail="Conflicto de idempotencia: el attempt_id ya fue utilizado por otra cuenta de odontólogo.",

                )

            if str(existing_payment.plan_id) != str(plan.id):

                raise HTTPException(

                    status_code=status.HTTP_409_CONFLICT,

                    detail="Conflicto de idempotencia: el attempt_id corresponde a un plan diferente.",

                )

            if existing_payment.status not in ("FAILED", "DECLINED", "ERROR"):

                if existing_payment.status == "PAID":

                    _reconcile_subscription_from_paid_payments(sub, db, force=True)

                inv = db.query(SubscriptionInvoice).filter(SubscriptionInvoice.payment_id == existing_payment.id).first()

                resolved_clinic = payload.clinic_id or _resolve_clinic_id_for_user(db, payload.user_id)

                is_qa_sbx = (existing_payment.transaction_code or "").startswith("QA-SBX-")

                origin = "QA_SANDBOX" if is_qa_sbx else ("SIMULATED" if existing_payment.status == "SIMULATED" else "MERCADOPAGO")

                return SubscriptionCheckoutResponse(

                    subscription=_format_subscription_response(sub, db=db, clinic_id=resolved_clinic),

                    payment=SubscriptionPaymentResponse.from_orm(existing_payment),

                    invoice=SubscriptionInvoiceResponse.from_orm(inv) if inv else None,

                    payment_origin=origin,

                    requires_confirmation=(sub.status not in ("ACTIVE", "TRIAL") or existing_payment.status != "PAID"),

                    status_message="Transacción idempotente recuperada sin generar cobros duplicados.",

                    clinic_id=resolved_clinic,

                )



    attempt_id = payload.attempt_id or f"att_sub_{uuid.uuid4().hex[:12]}"

    resolved_clinic_id = payload.clinic_id or _resolve_clinic_id_for_user(db, payload.user_id)

    now = datetime.now(timezone.utc)

    payment_method_upper = (payload.payment_method or "TARJETA").strip().upper()

    is_qa_env = (settings.ENVIRONMENT in ("testing", "test", "development")) or (os.getenv("DENTISCAN_TEST_ENV") in ("isolated_qa", "test"))

    qa_sandbox_enabled = bool(is_qa_env and getattr(settings, "ALLOW_QA_SUBSCRIPTION_SANDBOX", False))



    # Paso 2: Validación de rechazo bancario / Yape antes de cualquier activación

    card_last_four = (getattr(payload, "last_four", None) or "4242").strip()

    if "declined" in (payload.card_holder or "").lower() or "declined" in (payload.card_token or "").lower():

        failed_pay = SubscriptionPayment(

            subscription_id=sub.id,

            user_id=payload.user_id,

            plan_id=plan.id,

            amount_cents=plan.price_cents,

            currency=plan.currency,

            payment_method=payment_method_upper,

            card_last_four=card_last_four[-4:] if card_last_four else None,

            status="FAILED",

            transaction_code=f"DECLINED-{attempt_id}",

            created_at=now,

        )

        db.add(failed_pay)

        db.commit()

        raise HTTPException(

            status_code=status.HTTP_400_BAD_REQUEST,

            detail="La tarjeta fue rechazada por la entidad bancaria. Por favor intente con otra tarjeta o medio de pago."

        )



    if payment_method_upper == "TARJETA" and card_last_four == "0002":

        failed_pay = SubscriptionPayment(

            subscription_id=sub.id,

            user_id=payload.user_id,

            plan_id=plan.id,

            amount_cents=plan.price_cents,

            currency=plan.currency,

            payment_method="TARJETA",

            card_last_four="0002",

            status="FAILED",

            transaction_code=f"DECLINED-{attempt_id}",

            created_at=now,

        )

        db.add(failed_pay)

        db.commit()

        raise HTTPException(

            status_code=status.HTTP_402_PAYMENT_REQUIRED,

            detail="La tarjeta terminada en 0002 fue rechazada por el emisor bancario (DECLINED). No se realizó ningún cargo.",

        )



    clean_yape_phone = re.sub(r"\D", "", payload.yape_phone or "")

    if clean_yape_phone.startswith("51") and len(clean_yape_phone) == 11:

        clean_yape_phone = clean_yape_phone[2:]

    clean_yape_otp = (payload.yape_approval_code or "").strip()

    if payment_method_upper == "YAPE":

        if len(clean_yape_phone) != 9 or not clean_yape_phone.startswith("9"):

            raise HTTPException(

                status_code=status.HTTP_400_BAD_REQUEST,

                detail="El número celular afiliado a Yape debe tener 9 dígitos e iniciar con 9.",

            )

        if len(clean_yape_otp) != 6 or not clean_yape_otp.isdigit():

            raise HTTPException(

                status_code=status.HTTP_400_BAD_REQUEST,

                detail="El código de aprobación de Yape debe contener exactamente 6 dígitos numéricos.",

            )

        if clean_yape_otp == "000000":

            # Nunca almacenar OTP en DB o logs

            failed_yape = SubscriptionPayment(

                subscription_id=sub.id,

                user_id=payload.user_id,

                plan_id=plan.id,

                amount_cents=plan.price_cents,

                currency=plan.currency,

                payment_method="YAPE_QA_SANDBOX",

                card_last_four=clean_yape_phone[-4:],

                status="FAILED",

                transaction_code=f"DECLINED-YAPE-{attempt_id}",

                created_at=now,

            )

            db.add(failed_yape)

            db.commit()

            raise HTTPException(

                status_code=status.HTTP_402_PAYMENT_REQUIRED,

                detail="El código de aprobación de Yape ha expirado o es incorrecto (DECLINED). No se realizó ningún cobro.",

            )



    # Paso 3: Llamada a Mercado Pago o Flujo Sandbox QA Autorizado (Fail-Closed)

    provider_name = (payload.provider or "MERCADOPAGO").upper()

    preapproval_id = None

    payment_status = "PENDING_ACCREDITATION"

    sub_status = "ACTIVE"

    stored_payment_method = payment_method_upper or "MERCADOPAGO"

    txn_code = ""

    payment_origin = "QA_SANDBOX"

    is_qa_sandbox_tx = False

    status_message = None

    has_live_credentials = bool(

        settings.MERCADOPAGO_ACCESS_TOKEN

        and not settings.MERCADOPAGO_ACCESS_TOKEN.startswith("APP_USR-sample")

        and not settings.MERCADOPAGO_ACCESS_TOKEN.startswith("your_")

        and "<" not in settings.MERCADOPAGO_ACCESS_TOKEN

    )



    if provider_name == "MOCK":

        if not (getattr(settings, "ALLOW_PAYMENT_SIMULATION", False) and is_qa_env):

            raise HTTPException(

                status_code=status.HTTP_400_BAD_REQUEST,

                detail="El modo MOCK no está permitido en este entorno o ha sido deshabilitado por política de seguridad financiera.",

            )

        preapproval_id = f"sim_pre_{uuid.uuid4().hex[:12]}"

        payment_status = "SIMULATED"

        sub_status = "SIMULATED_TEST"

        txn_code = f"MP-SUB-{preapproval_id}-{attempt_id}"

        payment_origin = "SIMULATED"

        status_message = "Operación simulada internamente; no activa acceso comercial."



    elif payment_method_upper == "YAPE":

        if not qa_sandbox_enabled:

            raise HTTPException(

                status_code=status.HTTP_503_SERVICE_UNAVAILABLE,

                detail="La integración directa de Yape con Mercado Pago está bloqueada comercialmente (BLOCKED_EXTERNAL) y no existe flujo QA habilitado en este entorno.",

            )

        card_last_four = clean_yape_phone[-4:]

        stored_payment_method = "YAPE_QA_SANDBOX"

        payment_status = "PAID"

        sub_status = "ACTIVE"

        txn_code = f"QA-SBX-YAPE-{uuid.uuid4().hex[:8].upper()}-{attempt_id}"

        payment_origin = "QA_SANDBOX"

        is_qa_sandbox_tx = True

        status_message = "Renovación confirmada mediante flujo autorizado de pruebas QA Sandbox (sin cobro real)."



    elif provider_name == "MERCADOPAGO":

        token_val = (payload.card_token or "").strip()

        is_synthetic_placeholder = (not token_val) or token_val.startswith(("mp_tok_", "tok_mock"))

        is_mp_card_token = bool(re.match(r"^[0-9a-fA-F]{24,64}$", token_val))



        if is_synthetic_placeholder:

            raise HTTPException(

                status_code=status.HTTP_503_SERVICE_UNAVAILABLE,

                detail="Pasarela de pagos Mercado Pago no disponible para cobro directo sin tokenización oficial válida.",

            )

        elif qa_sandbox_enabled and not (settings.MERCADOPAGO_ACCESS_TOKEN or "").startswith("TEST-") and is_mp_card_token:

            stored_payment_method = "TARJETA_QA_SANDBOX"

            payment_status = "PAID"

            sub_status = "ACTIVE"

            txn_code = f"QA-SBX-CARD-{uuid.uuid4().hex[:8].upper()}-{attempt_id}"

            payment_origin = "QA_SANDBOX"

            is_qa_sandbox_tx = True

            status_message = (

                "Tarjeta tokenizada en Mercado Pago (/v1/card_tokens) y activada en entorno QA Sandbox autorizado "

                "(sin cargo bancario real; /v1/payments requiere credenciales TEST-)."

            )

        elif not getattr(settings, "ALLOW_REAL_SUBSCRIPTION_PAYMENTS", False):

            raise HTTPException(

                status_code=status.HTTP_403_FORBIDDEN,

                detail="El procesamiento de pagos reales no está autorizado en este entorno por política de seguridad del Product Owner.",

            )

        elif not has_live_credentials:

            raise HTTPException(

                status_code=status.HTTP_503_SERVICE_UNAVAILABLE,

                detail="Pasarela de pagos Mercado Pago no disponible: credenciales no configuradas.",

            )

        else:

            mp_client = MercadoPagoSubscriptionClient(

                access_token=settings.MERCADOPAGO_ACCESS_TOKEN,

                public_key=settings.MERCADOPAGO_PUBLIC_KEY,

                webhook_secret=settings.MERCADOPAGO_WEBHOOK_SECRET,

            )

            try:

                mp_res = mp_client.create_preapproval_subscription(

                    reason=f"DentiScan Plan {plan.name}",

                    payer_email=(payload.payer_email or os.environ.get("MERCADOPAGO_TEST_PAYER_EMAIL", "test_user_dentist@dentiscan.pe")),

                    transaction_amount=float(plan.price_cents) / 100.0,

                    back_url="https://app.dentiscan.pe/subscriptions/callback",

                    external_reference=f"sub_{sub.id}_{attempt_id}",

                    frequency=1,

                    frequency_type="months" if "MONTH" in plan.code else "years",

                    currency_id=plan.currency,

                    card_token_id=payload.card_token,

                    idempotency_key=attempt_id,

                )

                preapproval_id = mp_res.get("id")

                mp_status = (mp_res.get("status") or "").lower()

                if mp_status in ("authorized", "active"):

                    sub_status = "AUTHORIZED_PENDING_PAYMENT"

                    payment_status = "PENDING_ACCREDITATION"

                    payment_origin = "MERCADOPAGO_PENDING"

                    status_message = "Pago pendiente de confirmación por webhook oficial de Mercado Pago."

                elif mp_status in ("pending", "in_process"):

                    payment_status = "PENDING"

                    sub_status = "PENDING_RECONCILIATION"

                    payment_origin = "MERCADOPAGO_PENDING"

                    status_message = "Pago pendiente de confirmación por Mercado Pago."

                else:

                    raise HTTPException(

                        status_code=status.HTTP_400_BAD_REQUEST,

                        detail=f"Estado de suscripción no autorizado por Mercado Pago: {mp_status}",

                    )

            except MercadoPagoPaymentDeclinedError as exc:

                raise HTTPException(status_code=status.HTTP_402_PAYMENT_REQUIRED, detail=exc.message)

            except MercadoPagoError as exc:

                if exc.error_type == "timeout_error":

                    raise HTTPException(status_code=status.HTTP_504_GATEWAY_TIMEOUT, detail="Tiempo de espera agotado con Mercado Pago.")

                raise HTTPException(

                    status_code=status.HTTP_400_BAD_REQUEST,

                    detail=f"Error en pasarela Mercado Pago ({exc.error_type}): {exc.message}",

                )

            txn_code = f"MP-SUB-{preapproval_id}-{attempt_id}"

    else:

        raise HTTPException(

            status_code=status.HTTP_400_BAD_REQUEST,

            detail=f"Proveedor de pago '{provider_name}' no soportado para suscripciones.",

        )

    if not txn_code:

        txn_code = f"MP-SUB-{preapproval_id}-{attempt_id}"



    # Paso 4: Registrar pago

    payment = SubscriptionPayment(

        subscription_id=sub.id,

        user_id=payload.user_id,

        plan_id=plan.id,

        amount_cents=plan.price_cents,

        currency=plan.currency,

        payment_method=stored_payment_method,

        card_last_four=card_last_four[-4:] if card_last_four else None,

        status=payment_status,

        transaction_code=txn_code,

        created_at=now,

    )

    db.add(payment)

    db.flush()



    # Paso 5: Actualizar suscripción si el cobro fue confirmado

    if sub_status == "ACTIVE":

        sub_end = sub.end_date if sub.end_date.tzinfo else sub.end_date.replace(tzinfo=timezone.utc)

        base_date = max(now, sub_end) if sub.status == "ACTIVE" else now



        if plan.code == "PRO_MONTHLY":

            new_end_date = base_date + relativedelta(months=1)

        elif plan.code == "CLINIC_ANNUAL":

            new_end_date = base_date + relativedelta(years=1)

        else:

            new_end_date = base_date + relativedelta(months=1)



        sub.plan_id = plan.id

        sub.status = "ACTIVE"

        sub.start_date = now

        sub.end_date = new_end_date

        sub.updated_at = now

    else:

        # V10 (V9-A05): Si la suscripción ya está ACTIVE con período pagado vigente,

        # NO DEGRADAR a AUTHORIZED_PENDING_PAYMENT ni PENDING_RECONCILIATION.

        # Conservar el estado ACTIVE, el plan actual y la fecha de vencimiento vigente.

        # La transición formal al nuevo plan ocurrirá exclusivamente tras la acreditación.

        sub_end_dt = sub.end_date if (sub.end_date and sub.end_date.tzinfo) else (sub.end_date.replace(tzinfo=timezone.utc) if sub.end_date else None)

        is_currently_active = (sub.status == "ACTIVE" and sub_end_dt is not None and sub_end_dt > now)



        if not is_currently_active:

            sub.status = sub_status

        sub.updated_at = now



    # Paso 6: Generar comprobante electrónico con IGV (18%)

    total_cents = plan.price_cents

    subtotal_cents = int(round(total_cents / 1.18))

    igv_cents = total_cents - subtotal_cents



    inv_count = db.query(SubscriptionInvoice).count() + 1

    inv_prefix = "QA-MEM-2026" if is_qa_sandbox_tx else "FAC-2026"

    invoice_number = f"{inv_prefix}-{inv_count:05d}-{uuid.uuid4().hex[:4].upper()}"



    invoice = SubscriptionInvoice(

        payment_id=payment.id,

        user_id=payload.user_id,

        invoice_number=invoice_number,

        customer_name=payload.customer_name.strip() or "Odontólogo Titular",

        customer_ruc_dni=payload.customer_ruc_dni.strip() or "00000000",

        subtotal_cents=subtotal_cents,

        igv_cents=igv_cents,

        total_cents=total_cents,

        currency=plan.currency,

        status="QA_SANDBOX" if is_qa_sandbox_tx else ("EMITTED" if sub_status == "ACTIVE" else "PENDING"),

        download_url="",

        created_at=now,

    )

    db.add(invoice)

    db.flush()

    invoice.download_url = f"/api/v1/subscriptions/invoices/{invoice.id}/download"

    db.commit()



    db.refresh(sub)

    db.refresh(payment)

    db.refresh(invoice)



    return SubscriptionCheckoutResponse(

        subscription=_format_subscription_response(sub, db=db, clinic_id=resolved_clinic_id),

        payment=SubscriptionPaymentResponse.from_orm(payment),

        invoice=SubscriptionInvoiceResponse.from_orm(invoice),

        payment_origin=payment_origin,

        requires_confirmation=(sub_status != "ACTIVE"),

        status_message=status_message,

        clinic_id=resolved_clinic_id,

    )





@router.get("/subscriptions/invoices/by-user/{user_id}", response_model=List[SubscriptionInvoiceResponse])

def get_user_invoices_internal(user_id: uuid.UUID, db: Session = Depends(get_db)):

    """HU0037 CA3: Historial de facturas y comprobantes electrónicos"""

    invoices = (

        db.query(SubscriptionInvoice)

        .filter(SubscriptionInvoice.user_id == user_id)

        .order_by(SubscriptionInvoice.created_at.desc())

        .all()

    )

    return [SubscriptionInvoiceResponse.from_orm(inv) for inv in invoices]





@router.get("/subscriptions/invoices/{invoice_id}", response_model=SubscriptionInvoiceResponse)

def get_invoice_detail_internal(invoice_id: uuid.UUID, db: Session = Depends(get_db)):

    """HU0037: Detalle formal del comprobante electrónico"""

    inv = db.query(SubscriptionInvoice).filter(SubscriptionInvoice.id == invoice_id).first()

    if not inv:

        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Comprobante no encontrado.")

    return SubscriptionInvoiceResponse.from_orm(inv)





@router.get("/subscriptions/invoices/{invoice_id}/download")

def download_invoice_html_internal(invoice_id: uuid.UUID, db: Session = Depends(get_db)):

    """HU0037 CA1, CA4: Comprobante electrónico descargable e imprimible"""

    inv = db.query(SubscriptionInvoice).filter(
        or_(
            SubscriptionInvoice.id == invoice_id,
            SubscriptionInvoice.payment_id == invoice_id,
        )
    ).first()

    if not inv:

        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Comprobante no encontrado.")



    subtotal_soles = inv.subtotal_cents / 100.0

    igv_soles = inv.igv_cents / 100.0

    total_soles = inv.total_cents / 100.0



    html_content = f"""<!DOCTYPE html>

<html lang="es">

<head>

  <meta charset="UTF-8">

  <title>Factura Electrónica {inv.invoice_number} - DentiScan</title>

  <style>

    body {{ font-family: 'Helvetica Neue', Helvetica, Arial, sans-serif; margin: 40px; color: #1e293b; }}

    .header {{ display: flex; justify-content: space-between; border-bottom: 2px solid #0d9488; padding-bottom: 20px; }}

    .logo {{ font-size: 24px; font-weight: bold; color: #0f766e; }}

    .invoice-title {{ font-size: 20px; color: #334155; text-align: right; }}

    .box {{ border: 1px solid #cbd5e1; border-radius: 8px; padding: 16px; margin: 20px 0; background: #f8fafc; }}

    table {{ width: 100%; border-collapse: collapse; margin-top: 20px; }}

    th, td {{ border: 1px solid #e2e8f0; padding: 10px; text-align: left; }}

    th {{ background: #f1f5f9; color: #475569; }}

    .totals {{ width: 300px; margin-left: auto; margin-top: 20px; }}

    .totals td {{ font-weight: 500; }}

    .stamp {{ margin-top: 30px; text-align: center; color: #0d9488; font-weight: bold; border: 2px dashed #0d9488; padding: 12px; border-radius: 8px; }}

  </style>

</head>

<body>

  <div style="background:#fee2e2; border:2px dashed #dc2626; color:#991b1b; padding:12px; text-align:center; font-weight:bold; font-size:14px; margin-bottom:20px; border-radius:8px;">

    COMPROBANTE INTERNO DE DEMOSTRACIÓN — SIN VALIDEZ TRIBUTARIA SUNAT

  </div>

  <div class="header">

    <div>

      <div class="logo">DENTISCAN PERÚ S.A.C.</div>

      <p style="margin: 4px 0; color: #64748b;">Proyecto Académico DentiScan<br>Comprobante sin valor tributario ni fiscal (SUNAT)</p>

    </div>

    <div class="invoice-title">

      <strong>FACTURA ELECTRÓNICA</strong><br>

      <span style="color: #0d9488;">{inv.invoice_number}</span><br>

      <small style="color: #64748b;">Fecha: {inv.created_at.strftime('%d/%m/%Y %H:%M UTC')}</small>

    </div>

  </div>



  <div class="box">

    <strong>DATOS DEL ADQUIRIENTE / ODONTÓLOGO:</strong><br>

    <strong>Razón Social / Nombre:</strong> {inv.customer_name}<br>

    <strong>RUC / DNI:</strong> {inv.customer_ruc_dni}<br>

    <strong>Moneda:</strong> Nuevos Soles (PEN)

  </div>



  <table>

    <thead>

      <tr>

        <th>Ítem</th>

        <th>Descripción</th>

        <th>Cant.</th>

        <th>Precio Unitario</th>

        <th>Total</th>

      </tr>

    </thead>

    <tbody>

      <tr>

        <td>1</td>

        <td>Suscripción a Plataforma DentiScan Dental Cloud</td>

        <td>1</td>

        <td>S/ {subtotal_soles:.2f}</td>

        <td>S/ {subtotal_soles:.2f}</td>

      </tr>

    </tbody>

  </table>



  <table class="totals">

    <tr>

      <td>Operación Gravada:</td>

      <td>S/ {subtotal_soles:.2f}</td>

    </tr>

    <tr>

      <td>I.G.V. (18%):</td>

      <td>S/ {igv_soles:.2f}</td>

    </tr>

    <tr style="font-size: 16px; color: #0f766e;">

      <td><strong>TOTAL A PAGAR:</strong></td>

      <td><strong>S/ {total_soles:.2f}</strong></td>

    </tr>

  </table>



  <div class="stamp" style="border: 2px dashed #dc2626; color: #dc2626; padding: 12px; margin-top: 30px; text-align: center; border-radius: 6px;">

    <strong>COMPROBANTE DE PAGO SIMULADO (ENTORNO DE PRUEBAS / QA)</strong><br>

    <span>NO VÁLIDO PARA EFECTOS TRIBUTARIOS ANTE SUNAT — USO EXCLUSIVO ACADÉMICO / TESIS</span><br>

    <small>Hash de Auditoría Criptográfica Interna: {inv.id.hex.upper()}</small>

  </div>

</body>

</html>"""

    return HTMLResponse(content=html_content)





class SimulateExpiryRequest(BaseModel):

    user_id: uuid.UUID

    days_remaining: int





@router.post("/subscriptions/simulate-expiry", response_model=SubscriptionResponse)

def simulate_subscription_expiry_internal(payload: SimulateExpiryRequest, db: Session = Depends(get_db)):

    """HU0034 CA4 / HU0038: Helper de prueba para simular días restantes o expiración"""

    sub = db.query(Subscription).filter(Subscription.user_id == payload.user_id).first()

    if not sub:

        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Suscripción no encontrada.")



    now = datetime.now(timezone.utc)

    if payload.days_remaining <= 0:

        sub.end_date = now - timedelta(days=1)

        sub.status = "EXPIRED"

    else:

        sub.end_date = now + timedelta(days=payload.days_remaining)

        if sub.status == "EXPIRED":

            sub.status = "TRIAL"



    sub.updated_at = now

    db.commit()

    db.refresh(sub)

    return _format_subscription_response(sub)





@router.delete("/subscriptions/{subscription_id}", status_code=status.HTTP_200_OK)

def delete_subscription_internal(subscription_id: uuid.UUID, db: Session = Depends(get_db)):

    """Compensating action: Idempotently delete subscription"""

    sub = db.query(Subscription).filter(Subscription.id == subscription_id).first()

    if sub:

        db.delete(sub)

        db.commit()

    return {"status": "success", "message": "Subscription deleted or already absent"}





def _cancel_sub_with_provider_internal(sub: Subscription, db: Session, reason: Optional[str] = None) -> Subscription:

    """HU0038 / V5-03: Sincroniza cancelación oficial con Mercado Pago ('canceled') o registra CANCELLATION_PENDING"""

    last_payment = (

        db.query(SubscriptionPayment)

        .filter(SubscriptionPayment.subscription_id == sub.id)

        .order_by(SubscriptionPayment.created_at.desc())

        .first()

    )

    preapproval_id = None

    if last_payment and last_payment.transaction_code:

        parts = last_payment.transaction_code.split("-")

        if len(parts) >= 3 and parts[0] == "MP" and parts[1] == "SUB":

            preapproval_id = parts[2]



    now = datetime.now(timezone.utc)

    has_active_mp = (

        settings.MERCADOPAGO_ACCESS_TOKEN

        and not any(k in settings.MERCADOPAGO_ACCESS_TOKEN for k in ("sample", "placeholder", "<", "your_"))

    )



    if preapproval_id and has_active_mp:

        mp_client = MercadoPagoSubscriptionClient(access_token=settings.MERCADOPAGO_ACCESS_TOKEN)

        try:

            mp_res = mp_client.update_preapproval_status(preapproval_id, "canceled")

            if mp_res and (mp_res.get("status") in ("canceled", "cancelled") or mp_res.get("id")):

                sub.status = "CANCELLED"

            else:

                sub.status = "CANCELLATION_PENDING"

        except Exception as exc:

            logger.warning(f"Fallo contactando API MP para cancelar preapproval {preapproval_id}: {exc}")

            sub.status = "CANCELLATION_PENDING"

    else:

        # Si es suscripción TRIAL sin contrato bancario externo, se cancela localmente de forma segura

        if sub.status == "TRIAL":

            sub.status = "CANCELLED"

        elif preapproval_id:

            # Hay contrato externo pero no se pudo contactar a MP: no mentir sobre estado efectivo

            sub.status = "CANCELLATION_PENDING"

        else:

            sub.status = "CANCELLED"



    sub.updated_at = now

    db.commit()

    db.refresh(sub)

    return sub





def _pause_sub_with_provider_internal(sub: Subscription, db: Session, reason: Optional[str] = None) -> Subscription:

    """HU0038 / V5-03: Sincroniza pausa oficial con Mercado Pago ('paused') o registra PAUSE_PENDING"""

    last_payment = (

        db.query(SubscriptionPayment)

        .filter(SubscriptionPayment.subscription_id == sub.id)

        .order_by(SubscriptionPayment.created_at.desc())

        .first()

    )

    preapproval_id = None

    if last_payment and last_payment.transaction_code:

        parts = last_payment.transaction_code.split("-")

        if len(parts) >= 3 and parts[0] == "MP" and parts[1] == "SUB":

            preapproval_id = parts[2]



    now = datetime.now(timezone.utc)

    has_active_mp = (

        settings.MERCADOPAGO_ACCESS_TOKEN

        and not any(k in settings.MERCADOPAGO_ACCESS_TOKEN for k in ("sample", "placeholder", "<", "your_"))

    )



    if preapproval_id and has_active_mp:

        mp_client = MercadoPagoSubscriptionClient(access_token=settings.MERCADOPAGO_ACCESS_TOKEN)

        try:

            mp_res = mp_client.update_preapproval_status(preapproval_id, "paused")

            if mp_res and (mp_res.get("status") == "paused" or mp_res.get("id")):

                sub.status = "PAUSED"

            else:

                sub.status = "PAUSE_PENDING"

        except Exception as exc:

            logger.warning(f"Fallo contactando API MP para pausar preapproval {preapproval_id}: {exc}")

            sub.status = "PAUSE_PENDING"

    else:

        if sub.status == "TRIAL":

            sub.status = "PAUSED"

        elif preapproval_id:

            sub.status = "PAUSE_PENDING"

        else:

            sub.status = "PAUSED"



    sub.updated_at = now

    db.commit()

    db.refresh(sub)

    return sub





@router.post("/subscriptions/cancel", response_model=SubscriptionResponse)

def cancel_user_subscription_internal(

    payload: SubscriptionCancelRequest,

    db: Session = Depends(get_db),

):

    sub = db.query(Subscription).filter(Subscription.user_id == payload.user_id).first()

    if not sub:

        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Suscripción no encontrada.")

    updated_sub = _cancel_sub_with_provider_internal(sub, db, payload.reason)

    return _format_subscription_response(updated_sub)





@router.post("/subscriptions/pause", response_model=SubscriptionResponse)

def pause_user_subscription_internal(

    payload: SubscriptionPauseRequest,

    db: Session = Depends(get_db),

):

    sub = db.query(Subscription).filter(Subscription.user_id == payload.user_id).first()

    if not sub:

        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Suscripción no encontrada.")

    updated_sub = _pause_sub_with_provider_internal(sub, db, payload.reason)

    return _format_subscription_response(updated_sub)





@router.post("/subscriptions/{subscription_id}/cancel", response_model=SubscriptionResponse)

def cancel_subscription_internal(

    subscription_id: uuid.UUID,

    payload: SubscriptionCancelRequest,

    db: Session = Depends(get_db),

):

    sub = db.query(Subscription).filter(

        Subscription.id == subscription_id,

        Subscription.user_id == payload.user_id,

    ).first()

    if not sub:

        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Suscripción no encontrada.")

    updated_sub = _cancel_sub_with_provider_internal(sub, db, payload.reason)

    return _format_subscription_response(updated_sub)





@router.post("/subscriptions/{subscription_id}/pause", response_model=SubscriptionResponse)

def pause_subscription_internal(

    subscription_id: uuid.UUID,

    payload: SubscriptionPauseRequest,

    db: Session = Depends(get_db),

):

    sub = db.query(Subscription).filter(

        Subscription.id == subscription_id,

        Subscription.user_id == payload.user_id,

    ).first()

    if not sub:

        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Suscripción no encontrada.")

    updated_sub = _pause_sub_with_provider_internal(sub, db, payload.reason)

    return _format_subscription_response(updated_sub)





@router.post("/subscriptions/webhooks/mercadopago")

def mercadopago_subscription_webhook_internal(

    payload: MercadoPagoWebhookPayload,

    x_signature: Optional[str] = Header(None, alias="x-signature"),

    x_request_id: Optional[str] = Header(None, alias="x-request-id"),

    data_id: Optional[str] = None,

    db: Session = Depends(get_db),

):

    """

    Webhook Oficial Mercado Pago Suscripciones SaaS (TEST / Sandbox / Producción):

    V7 (V6-C02, V6-C03, V6-A06):

    1. Discriminación estricta por tipo de evento:

       - 'subscription_authorized_payment': data.id es un authorized payment ID -> GET /authorized_payments/{id}

       - 'subscription_preapproval': data.id es un preapproval ID -> GET /preapproval/{id}

    2. Validación criptográfica HMAC-SHA256 con secret_key.

    3. Verificación bidireccional contra el recurso oficial correspondiente.

    4. Anti-downgrade / Monotonicidad (V6-C03): un evento preapproval no degrada un estado ACTIVE/PAID.

    5. Correlación exacta por external_reference (V6-A06) sin uso de subcadenas permisivas.

    """

    res_data = payload.data or {}

    event_id = str(data_id or res_data.get("id") or payload.id or "")



    # 1. Validación de firma obligatoria (Fail-Closed)

    if not x_signature:

        raise HTTPException(

            status_code=status.HTTP_401_UNAUTHORIZED,

            detail="Cabecera x-signature requerida para verificar el webhook de suscripciones de Mercado Pago.",

        )



    # 2. Secreto de webhook obligatorio

    secret_key = settings.MERCADOPAGO_WEBHOOK_SECRET

    if not secret_key or any(k in secret_key for k in ("sample", "placeholder", "<", "your_")):

        raise HTTPException(

            status_code=status.HTTP_401_UNAUTHORIZED,

            detail="Secreto de webhook de suscripciones no configurado en el servidor. Rechazo Fail-Closed.",

        )



    if not MercadoPagoSubscriptionClient.validate_webhook_signature(

        x_signature=x_signature,

        x_request_id=x_request_id or "",

        data_id=event_id,

        secret_key=secret_key,

    ):

        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Firma de webhook Mercado Pago inválida.")



    # 3. Access Token obligatorio para consultar y acreditar con el proveedor

    if not settings.MERCADOPAGO_ACCESS_TOKEN or any(k in settings.MERCADOPAGO_ACCESS_TOKEN for k in ("sample", "placeholder", "<", "your_")):

        raise HTTPException(

            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,

            detail="Access Token de Mercado Pago no configurado para verificar suscripción. Rechazo Fail-Closed.",

        )



    mp_client = MercadoPagoSubscriptionClient(access_token=settings.MERCADOPAGO_ACCESS_TOKEN)

    event_type = str(payload.type or payload.action or "").lower()

    now = datetime.now(timezone.utc)



    # =========================================================================

    # RAMA A: 'subscription_authorized_payment' (Cobro Recurrente Acreditado)

    # =========================================================================

    is_auth_payment = "authorized_payment" in event_type or event_type in ("payment.created", "payment.approved")



    if is_auth_payment:

        # V6-C02: Consultar recurso oficial GET /authorized_payments/{id}

        try:

            auth_pay = mp_client.verify_webhook_authorized_payment_authenticity(authorized_payment_id=event_id)

        except MercadoPagoError as exc:

            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=f"Fallo de verificación de cobro autorizado: {exc.message}")



        preapproval_id = str(auth_pay.get("preapproval_id") or "").strip()

        auth_status = str(auth_pay.get("status") or "").lower()

        auth_amount = Decimal(str(auth_pay.get("transaction_amount") or "0.00")).quantize(Decimal("0.01"))

        auth_curr = str(auth_pay.get("currency_id") or "").upper()

        ext_ref = str(auth_pay.get("external_reference") or "").strip()

        auth_payment_id = str(auth_pay.get("id") or event_id)



        # V10 (V9-A04): preapproval_id es obligatorio para conciliar cobros recurrentes

        if not preapproval_id:

            raise HTTPException(

                status_code=status.HTTP_400_BAD_REQUEST,

                detail="Cobro autorizado carece de identificador de contrato preapproval_id. Cobro huérfano rechazado.",

            )



        # V9 (V8-A04): Correlación exacta mediante external_reference (formato: sub_{sub_id}_{attempt_id})

        target_sub = None

        target_attempt_id = None

        if ext_ref.startswith("sub_"):

            parts = ext_ref.split("_", 2)

            if len(parts) >= 3:

                try:

                    sub_uuid = uuid.UUID(parts[1])

                    target_sub = db.query(Subscription).filter(Subscription.id == sub_uuid).first()

                    target_attempt_id = parts[2]

                except ValueError:

                    target_sub = None



        if not target_sub:

            raise HTTPException(

                status_code=status.HTTP_404_NOT_FOUND,

                detail=f"No se encontró suscripción asociada a external_reference '{ext_ref}'.",

            )



        # Buscar el pago local inicial si coincide con target_attempt_id

        initial_payment = None

        if target_attempt_id:

            expected_ext_ref = f"sub_{target_sub.id}_{target_attempt_id}"

            if ext_ref != expected_ext_ref:

                raise HTTPException(

                    status_code=status.HTTP_400_BAD_REQUEST,

                    detail=f"Discrepancia en external_reference: esperado '{expected_ext_ref}', recibido '{ext_ref}'.",

                )

            initial_payment = db.query(SubscriptionPayment).filter(

                SubscriptionPayment.subscription_id == target_sub.id,

                or_(

                    SubscriptionPayment.transaction_code == f"MP-SUB-{preapproval_id}-{target_attempt_id}",

                    SubscriptionPayment.transaction_code == f"MP-AUTH-{auth_payment_id}",

                )

            ).first()



        # V11 (V10-A04): Correlación estricta del contrato preapproval local

        # Se verifica exactitud en payment_method == 'MP:{preapproval_id}' o transaction_code con delimitador exacto 'MP-SUB-{preapproval_id}-'

        # Se prohíben totalmente las consultas con comodines abiertos ('%preapproval_id%') para evitar colisiones

        contract_binding = db.query(SubscriptionPayment).filter(

            SubscriptionPayment.subscription_id == target_sub.id,

            or_(

                SubscriptionPayment.payment_method == f"MP:{preapproval_id}",

                SubscriptionPayment.transaction_code.startswith(f"MP-SUB-{preapproval_id}-"),

            )

        ).first()



        if not contract_binding:

            raise HTTPException(

                status_code=status.HTTP_400_BAD_REQUEST,

                detail=f"El contrato recurrente preapproval '{preapproval_id}' no está vinculado a la suscripción local '{target_sub.id}'. Cobro huérfano rechazado.",

            )



        # Si initial_payment existe, verificar correspondencia estricta con el contrato

        if initial_payment:

            init_matches = (

                initial_payment.payment_method == f"MP:{preapproval_id}"

                or (initial_payment.transaction_code and initial_payment.transaction_code.startswith(f"MP-SUB-{preapproval_id}-"))

            )

            if not init_matches:

                raise HTTPException(

                    status_code=status.HTTP_400_BAD_REQUEST,

                    detail=f"Discrepancia de contrato preapproval en initial_payment: esperado '{initial_payment.payment_method}', recibido 'MP:{preapproval_id}'.",

                )



        # V9 (V8-C03) & V11: Unicidad global de cargo por igualdad exacta: no permitir reutilizar auth_payment_id

        foreign_tx = db.query(SubscriptionPayment).filter(

            SubscriptionPayment.subscription_id != target_sub.id,

            SubscriptionPayment.transaction_code == f"MP-AUTH-{auth_payment_id}",

        ).first()

        if foreign_tx:

            raise HTTPException(

                status_code=status.HTTP_409_CONFLICT,

                detail=f"El ID de pago autorizado {auth_payment_id} ya se encuentra acreditado en otra suscripcion ajena.",

            )



        # V9 (V8-C03) & V11: Idempotencia evolutiva por igualdad exacta

        existing_auth_payment = db.query(SubscriptionPayment).filter(

            SubscriptionPayment.subscription_id == target_sub.id,

            SubscriptionPayment.transaction_code == f"MP-AUTH-{auth_payment_id}",

        ).first()



        if existing_auth_payment and existing_auth_payment.status == "PAID":

            return {

                "status": "already_processed",

                "subscription_id": str(target_sub.id),

                "payment_id": str(existing_auth_payment.id),

                "payment_status": "PAID",

                "message": f"Cobro autorizado {auth_payment_id} ya conciliado previamente (idempotente).",

            }



# initial_payment already resolved above



        # V10 (V9-A04): Obtener plan asociado y verificar catálogo. NUNCA igualar al monto recibido.

        plan_id_for_check = initial_payment.plan_id if initial_payment else (contract_binding.plan_id if contract_binding else target_sub.plan_id)

        plan_obj = db.query(Plan).filter(Plan.id == plan_id_for_check).first()

        if not plan_obj:

            raise HTTPException(

                status_code=status.HTTP_400_BAD_REQUEST,

                detail=f"Plan de suscripción '{plan_id_for_check}' no encontrado en el catálogo de DentiScan. Cobro huérfano rechazado.",

            )



        expected_amount = (Decimal(str(plan_obj.price_cents)) / Decimal("100.00")).quantize(Decimal("0.01"))



        if auth_amount != expected_amount:

            raise HTTPException(

                status_code=status.HTTP_400_BAD_REQUEST,

                detail=f"Discrepancia de monto en suscripcion: esperado S/. {expected_amount}, recibido en MP S/. {auth_amount}.",

            )

        if auth_curr != "PEN":

            raise HTTPException(

                status_code=status.HTTP_400_BAD_REQUEST,

                detail=f"Discrepancia de moneda en suscripcion: esperada PEN, recibida {auth_curr}.",

            )



        settled_payment = None



        if auth_status in ("approved", "accredited"):

            if initial_payment and initial_payment.status != "PAID":

                # Conciliar pago inicial pendiente

                initial_payment.status = "PAID"

                initial_payment.transaction_code = f"MP-AUTH-{auth_payment_id}"

                initial_payment.payment_method = f"MP:{preapproval_id}"

                target_sub.status = "ACTIVE"

                target_sub.plan_id = initial_payment.plan_id  # V9 (V8-C02): Actualizar atómicamente plan TRIAL -> PRO/ANUAL

                target_sub.start_date = now

                if plan_obj and plan_obj.code == "CLINIC_ANNUAL":

                    target_sub.end_date = now + relativedelta(years=1)

                else:

                    target_sub.end_date = now + relativedelta(months=1)

                inv = db.query(SubscriptionInvoice).filter(SubscriptionInvoice.payment_id == initial_payment.id).first()

                if inv:

                    inv.status = "PAID"

                settled_payment = initial_payment

            elif existing_auth_payment and existing_auth_payment.status in ("FAILED", "PENDING"):

                # V9 (V8-C03): Evolución de estado FAILED/PENDING -> PAID tras acreditación formal tardía

                existing_auth_payment.status = "PAID"

                target_sub.status = "ACTIVE"

                target_sub.plan_id = existing_auth_payment.plan_id

                sub_end = target_sub.end_date if (target_sub.end_date and target_sub.end_date.tzinfo) else (target_sub.end_date.replace(tzinfo=timezone.utc) if target_sub.end_date else now)

                base_date = max(now, sub_end)

                new_end_date = base_date + (relativedelta(years=1) if (plan_obj and plan_obj.code == "CLINIC_ANNUAL") else relativedelta(months=1))

                target_sub.end_date = new_end_date

                settled_payment = existing_auth_payment

            else:

                # V9 (V8-C03 / V7-C03): Renovación recurrente subsecuente: crear nuevo pago sin tocar start_date

                sub_end = target_sub.end_date if (target_sub.end_date and target_sub.end_date.tzinfo) else (target_sub.end_date.replace(tzinfo=timezone.utc) if target_sub.end_date else now)

                base_date = max(now, sub_end)

                new_end_date = base_date + (relativedelta(years=1) if (plan_obj and plan_obj.code == "CLINIC_ANNUAL") else relativedelta(months=1))

                renewal_payment = SubscriptionPayment(

                    id=uuid.uuid4(),

                    subscription_id=target_sub.id,

                    user_id=target_sub.user_id,

                    plan_id=plan_id_for_check,

                    amount_cents=int(auth_amount * 100),

                    currency="PEN",

                    payment_method="MERCADOPAGO_RECURRING",

                    card_last_four=None,

                    status="PAID",

                    transaction_code=f"MP-AUTH-{auth_payment_id}",

                    created_at=now,

                )

                db.add(renewal_payment)

                target_sub.status = "ACTIVE"

                target_sub.plan_id = plan_id_for_check

                target_sub.end_date = new_end_date

                settled_payment = renewal_payment

        else:

            # Cobro no aprobado / fallido

            # V9 (V7-C03 / V8-C03): Monotonicidad: no degradar estados terminales ya acreditados (PAID / ACTIVE)

            if initial_payment and initial_payment.status != "PAID":

                initial_payment.status = "FAILED"

                initial_payment.transaction_code = f"MP-AUTH-{auth_payment_id}"

                initial_payment.payment_method = f"MP:{preapproval_id}"

                settled_payment = initial_payment

            elif existing_auth_payment:

                # Redelivery de estado no aprobado para un registro existente

                settled_payment = existing_auth_payment

            elif target_sub.status in ("ACTIVE", "PAID"):

                # Registrar el intento de renovacion fallido en nuevo registro sin tocar el periodo activo vigente

                failed_renewal = SubscriptionPayment(

                    id=uuid.uuid4(),

                    subscription_id=target_sub.id,

                    user_id=target_sub.user_id,

                    plan_id=plan_id_for_check,

                    amount_cents=int(auth_amount * 100),

                    currency="PEN",

                    payment_method="MERCADOPAGO_RECURRING",

                    card_last_four=None,

                    status="FAILED",

                    transaction_code=f"MP-AUTH-{auth_payment_id}",

                    created_at=now,

                )

                db.add(failed_renewal)

                settled_payment = failed_renewal

            else:

                settled_payment = None



        target_sub.updated_at = now

        db.commit()

        return {

            "status": "processed",

            "subscription_id": str(target_sub.id),

            "new_status": target_sub.status,

            "provider_status": auth_status,

            "payment_status": settled_payment.status if settled_payment else "FAILED",

        }



    # =========================================================================

    # RAMA B: 'subscription_preapproval' (Ciclo de Vida de Contrato Recurrente)

    # =========================================================================

    else:

        # V6-C02: Consultar recurso oficial GET /preapproval/{id}

        try:

            provider_data = mp_client.verify_webhook_subscription_authenticity(preapproval_id=event_id)

        except MercadoPagoError as exc:

            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=f"Fallo de verificación con MP: {exc.message}")



        provider_status = str(provider_data.get("status") or "").lower()

        ext_ref = str(provider_data.get("external_reference") or "").strip()



        # V6-A06: Correlación exacta mediante external_reference o preapproval

        sub = None

        if ext_ref.startswith("sub_"):

            parts = ext_ref.split("_")

            if len(parts) >= 3:

                try:

                    sub_uuid = uuid.UUID(parts[1])

                    sub = db.query(Subscription).filter(Subscription.id == sub_uuid).first()

                except ValueError:

                    sub = None



        if not sub:

            # V11 (V10-A04): Buscar por igualdad exacta en payment_method == MP:{event_id}

            payment_match = db.query(SubscriptionPayment).filter(

                SubscriptionPayment.payment_method == f"MP:{event_id}"

            ).first()

            if payment_match:

                sub = db.query(Subscription).filter(Subscription.id == payment_match.subscription_id).first()



        if not sub:

            raise HTTPException(

                status_code=status.HTTP_404_NOT_FOUND,

                detail=f"No se encontró suscripción asociada a preapproval '{event_id}'.",

            )



        # V12 (V11-A04 / MP-01, MP-02): Verificación obligatoria de vínculo contractual local

        # Impide que un preapproval remoto ajeno altere una suscripción de otro odontólogo referenciada en external_reference

        contract_bound = db.query(SubscriptionPayment).filter(

            SubscriptionPayment.subscription_id == sub.id,

            or_(

                SubscriptionPayment.payment_method == f"MP:{event_id}",

                SubscriptionPayment.transaction_code.startswith(f"MP-SUB-{event_id}-"),

            )

        ).first()



        if not contract_bound:

            logger.warning(

                f"[SEGURIDAD ALTO V11-A04] Preapproval '{event_id}' no está contractualmente vinculado a la "

                f"suscripción '{sub.id}' (external_reference='{ext_ref}'). Se rechaza la solicitud sin mutar el estado."

            )

            raise HTTPException(

                status_code=status.HTTP_400_BAD_REQUEST,

                detail=f"El contrato recurrente '{event_id}' no está vinculado a la suscripción local '{sub.id}'. Posible referencia cruzada o metadata inconsistente.",

            )



        payment = (

            db.query(SubscriptionPayment)

            .filter(SubscriptionPayment.subscription_id == sub.id)

            .order_by(SubscriptionPayment.created_at.desc())

            .first()

        )



        if provider_status in ("canceled", "cancelled"):

            sub.status = "CANCELLED"

        elif provider_status in ("paused",):

            sub.status = "PAUSED"

        elif provider_status in ("authorized", "active"):

            # V12 (MP-04): Anti-downgrade Monotónico y protección contra reactivación tardía:

            # Si la suscripción ya está en ACTIVE, PAID o CANCELLED, un evento preapproval tardío no debe mutarla

            if sub.status in ("ACTIVE", "PAID", "CANCELLED"):

                logger.info(f"Suscripción {sub.id} ya se encuentra '{sub.status}'. Se ignora degradación o reactivación por evento tardío de preapproval.")

            else:

                sub.status = "AUTHORIZED_PENDING_PAYMENT"

                if payment and payment.status != "PAID":

                    payment.status = "PENDING_ACCREDITATION"



        sub.updated_at = now

        db.commit()

        return {

            "status": "processed",

            "subscription_id": str(sub.id),

            "new_status": sub.status,

            "provider_status": provider_status,

            "payment_status": payment.status if payment else None,

        }

