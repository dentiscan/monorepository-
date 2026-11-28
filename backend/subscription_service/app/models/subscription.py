import uuid
from datetime import datetime, timezone
from sqlalchemy import Column, String, Integer, Boolean, DateTime, ForeignKey
from sqlalchemy.dialects.postgresql import UUID, JSONB
from sqlalchemy.orm import relationship
from app.core.database import Base


class Plan(Base):
    __tablename__ = "plans"
    __table_args__ = {"schema": "subscription_schema", "extend_existing": True}

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    code = Column(String(50), unique=True, nullable=False)
    name = Column(String(100), nullable=False)
    trial_duration_value = Column(Integer, default=6, nullable=False)
    trial_duration_unit = Column(String(10), default="MONTHS", nullable=False)
    price_cents = Column(Integer, default=0, nullable=False)
    currency = Column(String(10), default="PEN", nullable=False)
    features = Column(JSONB, default=dict, nullable=False)
    is_active = Column(Boolean, default=True, nullable=False)
    created_at = Column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc), nullable=False)


class Subscription(Base):
    __tablename__ = "subscriptions"
    __table_args__ = {"schema": "subscription_schema", "extend_existing": True}

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    user_id = Column(UUID(as_uuid=True), unique=True, nullable=False, index=True)
    plan_id = Column(UUID(as_uuid=True), ForeignKey("subscription_schema.plans.id"), nullable=False)
    status = Column(String(50), default="TRIAL", nullable=False)  # TRIAL, ACTIVE, EXPIRED, CANCELLED
    start_date = Column(DateTime(timezone=True), nullable=False)
    end_date = Column(DateTime(timezone=True), nullable=False)
    created_at = Column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc), nullable=False)
    updated_at = Column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc), onupdate=lambda: datetime.now(timezone.utc), nullable=False)


class SubscriptionPayment(Base):
    __tablename__ = "subscription_payments"
    __table_args__ = {"schema": "subscription_schema", "extend_existing": True}

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    subscription_id = Column(UUID(as_uuid=True), ForeignKey("subscription_schema.subscriptions.id", ondelete="CASCADE"), nullable=False)
    user_id = Column(UUID(as_uuid=True), nullable=False, index=True)
    plan_id = Column(UUID(as_uuid=True), ForeignKey("subscription_schema.plans.id"), nullable=False)
    amount_cents = Column(Integer, nullable=False)
    currency = Column(String(10), default="PEN", nullable=False)
    payment_method = Column(String(50), default="TARJETA", nullable=False)
    card_last_four = Column(String(4), nullable=True)
    status = Column(String(30), default="PAID", nullable=False)
    transaction_code = Column(String(100), unique=True, nullable=False)
    created_at = Column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc), nullable=False)


class SubscriptionInvoice(Base):
    __tablename__ = "subscription_invoices"
    __table_args__ = {"schema": "subscription_schema", "extend_existing": True}

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    payment_id = Column(UUID(as_uuid=True), ForeignKey("subscription_schema.subscription_payments.id", ondelete="CASCADE"), nullable=False)
    user_id = Column(UUID(as_uuid=True), nullable=False, index=True)
    invoice_number = Column(String(50), unique=True, nullable=False)
    customer_name = Column(String(200), nullable=False)
    customer_ruc_dni = Column(String(20), nullable=False)
    subtotal_cents = Column(Integer, nullable=False)
    igv_cents = Column(Integer, nullable=False)
    total_cents = Column(Integer, nullable=False)
    currency = Column(String(10), default="PEN", nullable=False)
    status = Column(String(30), default="EMITTED", nullable=False)
    download_url = Column(String(500), nullable=True)
    created_at = Column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc), nullable=False)


# Direct class-based relationships
Plan.subscriptions = relationship(Subscription, back_populates="plan")
Plan.payments = relationship(SubscriptionPayment, back_populates="plan")
Subscription.plan = relationship(Plan, back_populates="subscriptions")
Subscription.payments = relationship(SubscriptionPayment, back_populates="subscription", cascade="all, delete-orphan")
SubscriptionPayment.subscription = relationship(Subscription, back_populates="payments")
SubscriptionPayment.plan = relationship(Plan, back_populates="payments")
SubscriptionPayment.invoice = relationship(SubscriptionInvoice, back_populates="payment", uselist=False, cascade="all, delete-orphan")
SubscriptionInvoice.payment = relationship(SubscriptionPayment, back_populates="invoice")
