"""initial_subscription_schema

Revision ID: 0001_initial_subs
Revises: 
Create Date: 2026-10-23 03:00:00.000000

"""
from typing import Sequence, Union
from alembic import op
import sqlalchemy as sa
from sqlalchemy.dialects import postgresql

revision: str = "0001_initial_subs"
down_revision: Union[str, None] = None
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None

SCHEMA_NAME = "subscription_schema"


def upgrade() -> None:
    # Plans table
    plans_table = op.create_table(
        "plans",
        sa.Column("id", postgresql.UUID(as_uuid=True), server_default=sa.text("gen_random_uuid()"), nullable=False),
        sa.Column("code", sa.String(length=50), nullable=False),
        sa.Column("name", sa.String(length=100), nullable=False),
        sa.Column("trial_duration_value", sa.Integer(), server_default="6", nullable=False),
        sa.Column("trial_duration_unit", sa.String(length=10), server_default="MONTHS", nullable=False),
        sa.Column("price_cents", sa.Integer(), server_default="0", nullable=False),
        sa.Column("currency", sa.String(length=10), server_default="PEN", nullable=False),
        sa.Column("features", postgresql.JSONB(astext_type=sa.Text()), server_default=sa.text("'{}'::jsonb"), nullable=False),
        sa.Column("is_active", sa.Boolean(), server_default=sa.text("true"), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), server_default=sa.text("CURRENT_TIMESTAMP"), nullable=False),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("code"),
        schema=SCHEMA_NAME,
    )

    # Subscriptions table
    op.create_table(
        "subscriptions",
        sa.Column("id", postgresql.UUID(as_uuid=True), server_default=sa.text("gen_random_uuid()"), nullable=False),
        sa.Column("user_id", postgresql.UUID(as_uuid=True), nullable=False),
        sa.Column("plan_id", postgresql.UUID(as_uuid=True), nullable=False),
        sa.Column("status", sa.String(length=50), server_default="TRIAL", nullable=False),
        sa.Column("start_date", sa.DateTime(timezone=True), nullable=False),
        sa.Column("end_date", sa.DateTime(timezone=True), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), server_default=sa.text("CURRENT_TIMESTAMP"), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), server_default=sa.text("CURRENT_TIMESTAMP"), nullable=False),
        sa.ForeignKeyConstraint(["plan_id"], [f"{SCHEMA_NAME}.plans.id"]),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("user_id"),
        schema=SCHEMA_NAME,
    )
    op.create_index("idx_subscriptions_user", "subscriptions", ["user_id"], schema=SCHEMA_NAME)

    # Seed default TRIAL plan
    op.execute(
        f"""
        INSERT INTO {SCHEMA_NAME}.plans (code, name, trial_duration_value, trial_duration_unit, price_cents, currency, features)
        VALUES ('TRIAL', 'Periodo de Prueba Profesional', 6, 'MONTHS', 0, 'PEN', '{{"max_patients": 50, "ai_radiograph_analysis": true}}'::jsonb)
        ON CONFLICT (code) DO NOTHING;
        """
    )


def downgrade() -> None:
    op.drop_index("idx_subscriptions_user", table_name="subscriptions", schema=SCHEMA_NAME)
    op.drop_table("subscriptions", schema=SCHEMA_NAME)
    op.drop_table("plans", schema=SCHEMA_NAME)
