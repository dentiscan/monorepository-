"""v15 add procedure duration value and unit

Revision ID: 0015_v15_procedure_duration_unit
Revises: 0014_v14_partial_unique_mandates
Create Date: 2026-11-03 13:00:00.000000

"""
from alembic import op
import sqlalchemy as sa

revision = '0015_v15_procedure_duration_unit'
down_revision = '0014_v14_partial_unique_mandates'
branch_labels = None
depends_on = None

SCHEMA_NAME = 'clinic_schema'


def upgrade():
    # 1. Agregar duration_value y duration_unit de manera idempotente en clinic_procedures
    op.execute(sa.text(f"""
        ALTER TABLE {SCHEMA_NAME}.clinic_procedures
        ADD COLUMN IF NOT EXISTS duration_value INTEGER;
    """))
    op.execute(sa.text(f"""
        ALTER TABLE {SCHEMA_NAME}.clinic_procedures
        ADD COLUMN IF NOT EXISTS duration_unit VARCHAR(20) DEFAULT 'minutos';
    """))

    # 2. Backfill retrocompatible para registros históricos
    op.execute(sa.text(f"""
        UPDATE {SCHEMA_NAME}.clinic_procedures
        SET duration_value = estimated_duration_minutes,
            duration_unit = 'minutos'
        WHERE duration_value IS NULL;
    """))


def downgrade():
    op.drop_column('clinic_procedures', 'duration_unit', schema=SCHEMA_NAME)
    op.drop_column('clinic_procedures', 'duration_value', schema=SCHEMA_NAME)
