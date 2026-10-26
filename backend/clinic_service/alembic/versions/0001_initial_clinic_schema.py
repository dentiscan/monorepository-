"""initial_clinic_schema

Revision ID: 0001_initial_clinic
Revises: 
Create Date: 2026-10-23 03:00:00.000000

"""
from typing import Sequence, Union
from alembic import op
import sqlalchemy as sa
from sqlalchemy.dialects import postgresql

revision: str = "0001_initial_clinic"
down_revision: Union[str, None] = None
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None

SCHEMA_NAME = "clinic_schema"


def upgrade() -> None:
    # Clinics table
    op.create_table(
        "clinics",
        sa.Column("id", postgresql.UUID(as_uuid=True), server_default=sa.text("gen_random_uuid()"), nullable=False),
        sa.Column("professional_id", postgresql.UUID(as_uuid=True), nullable=False),
        sa.Column("name", sa.String(length=150), nullable=False),
        sa.Column("address", sa.String(length=255), nullable=False),
        sa.Column("city", sa.String(length=100), server_default="Huánuco", nullable=False),
        sa.Column("district", sa.String(length=100), server_default="Huánuco", nullable=False),
        sa.Column("reference", sa.String(length=255), nullable=True),
        sa.Column("latitude", sa.Float(), nullable=False),
        sa.Column("longitude", sa.Float(), nullable=False),
        sa.Column("is_active", sa.Boolean(), server_default=sa.text("true"), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), server_default=sa.text("CURRENT_TIMESTAMP"), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), server_default=sa.text("CURRENT_TIMESTAMP"), nullable=False),
        sa.PrimaryKeyConstraint("id"),
        schema=SCHEMA_NAME,
    )
    op.create_index("idx_clinics_professional", "clinics", ["professional_id"], schema=SCHEMA_NAME)

    # Schedules table supporting multiple intervals and closed days
    op.create_table(
        "schedules",
        sa.Column("id", postgresql.UUID(as_uuid=True), server_default=sa.text("gen_random_uuid()"), nullable=False),
        sa.Column("clinic_id", postgresql.UUID(as_uuid=True), nullable=False),
        sa.Column("day_of_week", sa.SmallInteger(), nullable=False),
        sa.Column("interval_index", sa.SmallInteger(), server_default="1", nullable=False),
        sa.Column("opening_time", sa.Time(), nullable=True),
        sa.Column("closing_time", sa.Time(), nullable=True),
        sa.Column("is_closed", sa.Boolean(), server_default=sa.text("false"), nullable=False),
        sa.ForeignKeyConstraint(["clinic_id"], [f"{SCHEMA_NAME}.clinics.id"], ondelete="CASCADE"),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("clinic_id", "day_of_week", "interval_index", name="uq_clinic_day_interval"),
        schema=SCHEMA_NAME,
    )

    # Special schedules / exceptions table
    op.create_table(
        "special_schedules",
        sa.Column("id", postgresql.UUID(as_uuid=True), server_default=sa.text("gen_random_uuid()"), nullable=False),
        sa.Column("clinic_id", postgresql.UUID(as_uuid=True), nullable=False),
        sa.Column("specific_date", sa.Date(), nullable=False),
        sa.Column("opening_time", sa.Time(), nullable=True),
        sa.Column("closing_time", sa.Time(), nullable=True),
        sa.Column("is_closed", sa.Boolean(), server_default=sa.text("true"), nullable=False),
        sa.Column("reason", sa.String(length=150), nullable=True),
        sa.ForeignKeyConstraint(["clinic_id"], [f"{SCHEMA_NAME}.clinics.id"], ondelete="CASCADE"),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("clinic_id", "specific_date", name="uq_clinic_special_date"),
        schema=SCHEMA_NAME,
    )


def downgrade() -> None:
    op.drop_table("special_schedules", schema=SCHEMA_NAME)
    op.drop_table("schedules", schema=SCHEMA_NAME)
    op.drop_index("idx_clinics_professional", table_name="clinics", schema=SCHEMA_NAME)
    op.drop_table("clinics", schema=SCHEMA_NAME)
