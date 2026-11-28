"""v16 add treatment budget duration value and unit

Revision ID: 0016_v16_treatment_budget_duration
Revises: 0015_v15_procedure_duration_unit
Create Date: 2026-11-05 02:00:00.000000

"""
from alembic import op
import sqlalchemy as sa

revision = '0016_v16_budget_duration'
down_revision = '0015_v15_procedure_duration_unit'
branch_labels = None
depends_on = None

SCHEMA_NAME = 'clinic_schema'


def upgrade():
    # 1. Agregar treatment_duration_value y treatment_duration_unit de manera idempotente en treatment_budgets
    op.execute(sa.text(f"""
        ALTER TABLE {SCHEMA_NAME}.treatment_budgets
        ADD COLUMN IF NOT EXISTS treatment_duration_value INTEGER;
    """))
    op.execute(sa.text(f"""
        ALTER TABLE {SCHEMA_NAME}.treatment_budgets
        ADD COLUMN IF NOT EXISTS treatment_duration_unit VARCHAR(20);
    """))


def downgrade():
    op.drop_column('treatment_budgets', 'treatment_duration_unit', schema=SCHEMA_NAME)
    op.drop_column('treatment_budgets', 'treatment_duration_value', schema=SCHEMA_NAME)
