"""create_clinic_invitations

Revision ID: 0002_clinic_invitations
Revises: 0001_initial_clinic_schema
Create Date: 2026-10-24 15:50:00.000000

"""
from typing import Sequence, Union
from alembic import op
import sqlalchemy as sa
from sqlalchemy.dialects import postgresql

revision: str = "0002_clinic_invitations"
down_revision: Union[str, None] = "0001_initial_clinic"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None

SCHEMA_NAME = "clinic_schema"


def upgrade() -> None:
    conn = op.get_bind()
    conn.execute(sa.text(f"""
        CREATE TABLE IF NOT EXISTS {SCHEMA_NAME}.clinic_invitations (
            id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
            clinic_id UUID NOT NULL REFERENCES {SCHEMA_NAME}.clinics(id) ON DELETE CASCADE,
            type VARCHAR(20) NOT NULL,
            code VARCHAR(50) UNIQUE NOT NULL,
            qr_payload TEXT NOT NULL,
            max_uses INTEGER NOT NULL DEFAULT 1,
            used_count INTEGER NOT NULL DEFAULT 0,
            patient_name VARCHAR(150) NULL,
            expires_at TIMESTAMP WITH TIME ZONE NULL,
            status VARCHAR(20) NOT NULL DEFAULT 'ACTIVE',
            created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW(),
            updated_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW()
        );
    """))
    conn.execute(sa.text(f"CREATE INDEX IF NOT EXISTS idx_clinic_invitations_code ON {SCHEMA_NAME}.clinic_invitations(code);"))
    conn.execute(sa.text(f"CREATE INDEX IF NOT EXISTS idx_clinic_invitations_clinic_id ON {SCHEMA_NAME}.clinic_invitations(clinic_id);"))
    conn.execute(sa.text(f"CREATE INDEX IF NOT EXISTS idx_clinic_invitations_status ON {SCHEMA_NAME}.clinic_invitations(status);"))


def downgrade() -> None:
    conn = op.get_bind()
    conn.execute(sa.text(f"DROP TABLE IF EXISTS {SCHEMA_NAME}.clinic_invitations CASCADE;"))
