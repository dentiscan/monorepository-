"""add_clinical_status_to_patient_profiles

Revision ID: 0005_patient_clinical_status
Revises: 0004_password_reset_otps
Create Date: 2026-10-24 16:10:00.000000

"""
from typing import Sequence, Union
from alembic import op
import sqlalchemy as sa

revision: str = "0005_patient_clinical_status"
down_revision: Union[str, None] = "0004_password_reset_otps"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None

SCHEMA_NAME = "identity_schema"


def upgrade() -> None:
    conn = op.get_bind()
    conn.execute(sa.text(f"""
        ALTER TABLE {SCHEMA_NAME}.patient_profiles
        ADD COLUMN IF NOT EXISTS priority VARCHAR(20) DEFAULT 'NORMAL' NOT NULL,
        ADD COLUMN IF NOT EXISTS treatment_status VARCHAR(30) DEFAULT 'EN_EVALUACION' NOT NULL,
        ADD COLUMN IF NOT EXISTS payment_status VARCHAR(30) DEFAULT 'AL_DIA' NOT NULL,
        ADD COLUMN IF NOT EXISTS notes VARCHAR(255) NULL;
    """))


def downgrade() -> None:
    conn = op.get_bind()
    conn.execute(sa.text(f"""
        ALTER TABLE {SCHEMA_NAME}.patient_profiles
        DROP COLUMN IF EXISTS priority,
        DROP COLUMN IF EXISTS treatment_status,
        DROP COLUMN IF EXISTS payment_status,
        DROP COLUMN IF EXISTS notes;
    """))
