"""create clinic_appointment_reasons table

Revision ID: 0018_create_clinic_appointment_reasons
Revises: 0017_v17_budget_versioning
Create Date: 2026-11-09 23:45:00.000000

"""
from alembic import op
import sqlalchemy as sa
from sqlalchemy.dialects.postgresql import UUID

revision = '0018_v18_appointment_reasons'
down_revision = '0017_v17_budget_versioning'
branch_labels = None
depends_on = None

SCHEMA_NAME = 'clinic_schema'


def upgrade():
    op.execute(sa.text(f"""
        CREATE TABLE IF NOT EXISTS {SCHEMA_NAME}.clinic_appointment_reasons (
            id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
            clinic_id UUID NOT NULL REFERENCES {SCHEMA_NAME}.clinics(id) ON DELETE CASCADE,
            reason VARCHAR(255) NOT NULL,
            normalized_reason VARCHAR(255) NOT NULL,
            use_count INTEGER NOT NULL DEFAULT 1,
            created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now(),
            updated_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now(),
            CONSTRAINT uq_clinic_appointment_reason UNIQUE (clinic_id, normalized_reason)
        );

        CREATE INDEX IF NOT EXISTS ix_clinic_appointment_reasons_clinic_id
        ON {SCHEMA_NAME}.clinic_appointment_reasons (clinic_id);

        CREATE INDEX IF NOT EXISTS ix_clinic_appointment_reasons_norm
        ON {SCHEMA_NAME}.clinic_appointment_reasons (normalized_reason);
    """))


def downgrade():
    op.execute(sa.text(f"""
        DROP TABLE IF EXISTS {SCHEMA_NAME}.clinic_appointment_reasons CASCADE;
    """))
