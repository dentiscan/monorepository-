"""create_plans_payments_and_invoices

Revision ID: 0003_create_plans_payments_and_invoices
Revises: 0002_clean_trial_plan_features
Create Date: 2026-10-24 18:40:00.000000

"""
from typing import Sequence, Union
from alembic import op
import sqlalchemy as sa
from sqlalchemy.dialects import postgresql

revision: str = "0003_plans_payments_invoices"
down_revision: Union[str, None] = "0002_clean_trial_plan_features"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None

SCHEMA_NAME = "subscription_schema"


def upgrade() -> None:
    # 1. Create subscription_payments table
    op.create_table(
        "subscription_payments",
        sa.Column("id", postgresql.UUID(as_uuid=True), server_default=sa.text("gen_random_uuid()"), nullable=False),
        sa.Column("subscription_id", postgresql.UUID(as_uuid=True), nullable=False),
        sa.Column("user_id", postgresql.UUID(as_uuid=True), nullable=False),
        sa.Column("plan_id", postgresql.UUID(as_uuid=True), nullable=False),
        sa.Column("amount_cents", sa.Integer(), nullable=False),
        sa.Column("currency", sa.String(length=10), server_default="PEN", nullable=False),
        sa.Column("payment_method", sa.String(length=50), server_default="TARJETA", nullable=False),
        sa.Column("card_last_four", sa.String(length=4), nullable=True),
        sa.Column("status", sa.String(length=30), server_default="PAID", nullable=False),
        sa.Column("transaction_code", sa.String(length=100), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), server_default=sa.text("CURRENT_TIMESTAMP"), nullable=False),
        sa.ForeignKeyConstraint(["subscription_id"], [f"{SCHEMA_NAME}.subscriptions.id"], ondelete="CASCADE"),
        sa.ForeignKeyConstraint(["plan_id"], [f"{SCHEMA_NAME}.plans.id"]),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("transaction_code"),
        schema=SCHEMA_NAME,
    )
    op.create_index("idx_subscription_payments_user", "subscription_payments", ["user_id"], schema=SCHEMA_NAME)

    # 2. Create subscription_invoices table
    op.create_table(
        "subscription_invoices",
        sa.Column("id", postgresql.UUID(as_uuid=True), server_default=sa.text("gen_random_uuid()"), nullable=False),
        sa.Column("payment_id", postgresql.UUID(as_uuid=True), nullable=False),
        sa.Column("user_id", postgresql.UUID(as_uuid=True), nullable=False),
        sa.Column("invoice_number", sa.String(length=50), nullable=False),
        sa.Column("customer_name", sa.String(length=200), nullable=False),
        sa.Column("customer_ruc_dni", sa.String(length=20), nullable=False),
        sa.Column("subtotal_cents", sa.Integer(), nullable=False),
        sa.Column("igv_cents", sa.Integer(), nullable=False),
        sa.Column("total_cents", sa.Integer(), nullable=False),
        sa.Column("currency", sa.String(length=10), server_default="PEN", nullable=False),
        sa.Column("status", sa.String(length=30), server_default="EMITTED", nullable=False),
        sa.Column("download_url", sa.String(length=500), nullable=True),
        sa.Column("created_at", sa.DateTime(timezone=True), server_default=sa.text("CURRENT_TIMESTAMP"), nullable=False),
        sa.ForeignKeyConstraint(["payment_id"], [f"{SCHEMA_NAME}.subscription_payments.id"], ondelete="CASCADE"),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("invoice_number"),
        schema=SCHEMA_NAME,
    )
    op.create_index("idx_subscription_invoices_user", "subscription_invoices", ["user_id"], schema=SCHEMA_NAME)

    # 3. Seed commercial plans (PRO_MONTHLY and CLINIC_ANNUAL)
    op.execute(
        f"""
        INSERT INTO {SCHEMA_NAME}.plans (code, name, trial_duration_value, trial_duration_unit, price_cents, currency, features, is_active)
        VALUES 
        ('PRO_MONTHLY', 'Plan Profesional Mensual', 1, 'MONTHS', 7900, 'PEN', 
         '{{"description": "Ideal para odontólogos independientes y consultorios privados.", "patients_limit": 500, "cloud_storage_gb": 50, "priority_support": true, "radiographs_per_month": 100, "export_reports": true, "chat_enabled": true}}'::jsonb, true),
        ('CLINIC_ANNUAL', 'Plan Clínica Anual', 12, 'MONTHS', 79000, 'PEN', 
         '{{"description": "Para clínicas multidisciplinarias con múltiples sillones dentales y ahorro de 2 meses.", "patients_limit": 5000, "cloud_storage_gb": 500, "multi_chair": true, "priority_support": true, "radiographs_per_month": 1000, "export_reports": true, "chat_enabled": true, "custom_branding": true}}'::jsonb, true)
        ON CONFLICT (code) DO NOTHING;
        """
    )


def downgrade() -> None:
    op.drop_index("idx_subscription_invoices_user", table_name="subscription_invoices", schema=SCHEMA_NAME)
    op.drop_table("subscription_invoices", schema=SCHEMA_NAME)
    op.drop_index("idx_subscription_payments_user", table_name="subscription_payments", schema=SCHEMA_NAME)
    op.drop_table("subscription_payments", schema=SCHEMA_NAME)
    op.execute(f"DELETE FROM {SCHEMA_NAME}.plans WHERE code IN ('PRO_MONTHLY', 'CLINIC_ANNUAL');")
