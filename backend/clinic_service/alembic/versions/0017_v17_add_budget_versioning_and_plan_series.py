"""v17 add budget versioning, plan series, and clinical traceability

Revision ID: 0017_v17_budget_versioning
Revises: 0016_v16_budget_duration
Create Date: 2026-11-07 01:15:00.000000

"""
from alembic import op
import sqlalchemy as sa
from sqlalchemy.dialects.postgresql import UUID

revision = '0017_v17_budget_versioning'
down_revision = '0016_v16_budget_duration'
branch_labels = None
depends_on = None

SCHEMA_NAME = 'clinic_schema'


def upgrade():
    # 1. Agregar columnas para versionado de series de planes y trazabilidad clínica
    op.execute(sa.text(f"""
        ALTER TABLE {SCHEMA_NAME}.treatment_budgets
        ADD COLUMN IF NOT EXISTS plan_id UUID,
        ADD COLUMN IF NOT EXISTS parent_budget_id UUID,
        ADD COLUMN IF NOT EXISTS radiograph_id UUID,
        ADD COLUMN IF NOT EXISTS analysis_id VARCHAR(100),
        ADD COLUMN IF NOT EXISTS is_current BOOLEAN NOT NULL DEFAULT TRUE,
        ADD COLUMN IF NOT EXISTS superseded_at TIMESTAMP WITH TIME ZONE,
        ADD COLUMN IF NOT EXISTS superseded_by_id UUID,
        ADD COLUMN IF NOT EXISTS metadata_json TEXT;
    """))

    # 2. Backfill inicial para registros existentes: plan_id = id
    op.execute(sa.text(f"""
        UPDATE {SCHEMA_NAME}.treatment_budgets
        SET plan_id = id
        WHERE plan_id IS NULL;
    """))

    # 3. Índices para búsqueda eficiente por serie y versión
    op.execute(sa.text(f"""
        CREATE INDEX IF NOT EXISTS ix_treatment_budgets_plan_id
        ON {SCHEMA_NAME}.treatment_budgets (plan_id);

        CREATE INDEX IF NOT EXISTS ix_treatment_budgets_is_current
        ON {SCHEMA_NAME}.treatment_budgets (is_current);

        CREATE INDEX IF NOT EXISTS ix_treatment_budgets_radiograph_id
        ON {SCHEMA_NAME}.treatment_budgets (radiograph_id);
    """))


def downgrade():
    op.execute(sa.text(f"DROP INDEX IF EXISTS {SCHEMA_NAME}.ix_treatment_budgets_radiograph_id;"))
    op.execute(sa.text(f"DROP INDEX IF EXISTS {SCHEMA_NAME}.ix_treatment_budgets_is_current;"))
    op.execute(sa.text(f"DROP INDEX IF EXISTS {SCHEMA_NAME}.ix_treatment_budgets_plan_id;"))
    op.drop_column('treatment_budgets', 'metadata_json', schema=SCHEMA_NAME)
    op.drop_column('treatment_budgets', 'superseded_by_id', schema=SCHEMA_NAME)
    op.drop_column('treatment_budgets', 'superseded_at', schema=SCHEMA_NAME)
    op.drop_column('treatment_budgets', 'is_current', schema=SCHEMA_NAME)
    op.drop_column('treatment_budgets', 'analysis_id', schema=SCHEMA_NAME)
    op.drop_column('treatment_budgets', 'radiograph_id', schema=SCHEMA_NAME)
    op.drop_column('treatment_budgets', 'parent_budget_id', schema=SCHEMA_NAME)
    op.drop_column('treatment_budgets', 'plan_id', schema=SCHEMA_NAME)

