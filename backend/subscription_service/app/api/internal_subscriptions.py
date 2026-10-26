import uuid
import math
from datetime import datetime, timezone, timedelta
from typing import List, Optional
from dateutil.relativedelta import relativedelta
from fastapi import APIRouter, Depends, HTTPException, status
from fastapi.responses import HTMLResponse
from pydantic import BaseModel
from sqlalchemy.orm import Session
from app.core.database import SessionLocal
from app.core.dependencies import verify_internal_token
from app.models.subscription import Plan, Subscription, SubscriptionPayment, SubscriptionInvoice
from app.schemas.subscription import (
    TrialActivationRequestInternal,
    SubscriptionResponse,
    PlanResponse,
    SubscriptionCheckoutRequest,
    SubscriptionCheckoutResponse,
    SubscriptionPaymentResponse,
    SubscriptionInvoiceResponse,
)

router = APIRouter(prefix="/internal", tags=["Internal Subscription"], dependencies=[Depends(verify_internal_token)])


def get_db():
    db = SessionLocal()
    try:
        yield db
    finally:
        db.close()


def _format_subscription_response(sub: Subscription) -> SubscriptionResponse:
    now = datetime.now(timezone.utc)
    sub_end = sub.end_date if sub.end_date.tzinfo else sub.end_date.replace(tzinfo=timezone.utc)
    
    delta_seconds = (sub_end - now).total_seconds()
    delta_days = max(0, int(math.ceil(delta_seconds / 86400.0)))
    delta_months = max(0, math.ceil(delta_days / 30.4))
    
    # Active if status is TRIAL or ACTIVE and end_date has not passed
    is_active = (sub.status in ("TRIAL", "ACTIVE")) and (sub_end > now)
    is_trial = sub.status == "TRIAL"
    is_warning = is_active and (delta_days <= 3)
    is_read_only = not is_active

    return SubscriptionResponse(
        id=sub.id,
        user_id=sub.user_id,
        plan_id=sub.plan_id,
        status=sub.status if is_active else "EXPIRED",
        start_date=sub.start_date,
        end_date=sub.end_date,
        days_remaining=delta_days,
        months_remaining=delta_months,
        is_active=is_active,
        is_trial=is_trial,
        is_warning=is_warning,
        is_read_only=is_read_only,
        plan=PlanResponse.from_orm(sub.plan),
    )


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

    return _format_subscription_response(sub)


@router.get("/plans", response_model=List[PlanResponse])
def get_active_plans_internal(db: Session = Depends(get_db)):
    """HU0035: Catálogo de planes comerciales activos"""
    plans = db.query(Plan).filter(Plan.is_active == True).order_by(Plan.price_cents.asc()).all()
    return [PlanResponse.from_orm(p) for p in plans]


@router.post("/subscriptions/checkout", response_model=SubscriptionCheckoutResponse)
def checkout_subscription_internal(payload: SubscriptionCheckoutRequest, db: Session = Depends(get_db)):
    """HU0036: Procesamiento de pago seguro y activación/renovación de plan"""
    sub = db.query(Subscription).filter(Subscription.user_id == payload.user_id).first()
    if not sub:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Suscripción no encontrada para el odontólogo.")

    plan = db.query(Plan).filter(Plan.code == payload.plan_code, Plan.is_active == True).first()
    if not plan:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail=f"Plan '{payload.plan_code}' no disponible.")

    # 1. Simulación de fallo bancario (HU0036 CA2)
    card_number = (payload.card_number or "").replace(" ", "").replace("-", "")
    if card_number.endswith("0002") or "declined" in (payload.card_holder or "").lower():
        raise HTTPException(
            status_code=status.HTTP_402_PAYMENT_REQUIRED,
            detail="La tarjeta fue rechazada por la entidad bancaria. Por favor intente con otra tarjeta o medio de pago."
        )

    # 2. Tokenización y cálculo seguro
    card_last_four = card_number[-4:] if len(card_number) >= 4 else "4242"
    now = datetime.now(timezone.utc)
    txn_code = f"TXN-SUB-2026-{uuid.uuid4().hex[:8].upper()}"

    # 3. Registrar pago
    payment = SubscriptionPayment(
        subscription_id=sub.id,
        user_id=payload.user_id,
        plan_id=plan.id,
        amount_cents=plan.price_cents,
        currency=plan.currency,
        payment_method=payload.payment_method,
        card_last_four=card_last_four,
        status="PAID",
        transaction_code=txn_code,
        created_at=now,
    )
    db.add(payment)
    db.flush()

    # 4. Actualizar suscripción (HU0036 CA1, CA3)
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

    # 5. Generar comprobante electrónico con IGV (HU0037 CA1)
    total_cents = plan.price_cents
    subtotal_cents = int(round(total_cents / 1.18))
    igv_cents = total_cents - subtotal_cents

    inv_count = db.query(SubscriptionInvoice).count() + 1
    invoice_number = f"FAC-2026-{inv_count:05d}-{uuid.uuid4().hex[:4].upper()}"

    invoice = SubscriptionInvoice(
        payment_id=payment.id,
        user_id=payload.user_id,
        invoice_number=invoice_number,
        customer_name=payload.customer_name.strip() or "Odontólogo Titular",
        customer_ruc_dni=payload.customer_ruc_dni.strip() or "20100000001",
        subtotal_cents=subtotal_cents,
        igv_cents=igv_cents,
        total_cents=total_cents,
        currency=plan.currency,
        status="EMITTED",
        download_url=f"/api/v1/subscriptions/invoices/{payment.id}/download",
        created_at=now,
    )
    db.add(invoice)
    db.commit()

    db.refresh(sub)
    db.refresh(payment)
    db.refresh(invoice)

    return SubscriptionCheckoutResponse(
        subscription=_format_subscription_response(sub),
        payment=SubscriptionPaymentResponse.from_orm(payment),
        invoice=SubscriptionInvoiceResponse.from_orm(invoice),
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
    inv = db.query(SubscriptionInvoice).filter(SubscriptionInvoice.id == invoice_id).first()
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
  <div class="header">
    <div>
      <div class="logo">DENTISCAN PERÚ S.A.C.</div>
      <p style="margin: 4px 0; color: #64748b;">RUC: 20608976543<br>Av. Javier Prado Este 4200, Lima, Perú</p>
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
