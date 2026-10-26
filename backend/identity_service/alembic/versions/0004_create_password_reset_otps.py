"""create_password_reset_otps

Revision ID: 0004_password_reset_otps
Revises: 0003_patient_clinic_id
Create Date: 2026-10-24 15:35:00.000000

"""
from typing import Sequence, Union
from alembic import op
import sqlalchemy as sa
from sqlalchemy.dialects import postgresql

revision: str = "0004_password_reset_otps"
down_revision: Union[str, None] = "0003_patient_clinic_id"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None

SCHEMA_NAME = "identity_schema"


def upgrade() -> None:
    conn = op.get_bind()
    conn.execute(sa.text(f"""
        CREATE TABLE IF NOT EXISTS {SCHEMA_NAME}.password_reset_otps (
            id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
            user_id UUID NOT NULL REFERENCES {SCHEMA_NAME}.users(id) ON DELETE CASCADE,
            email VARCHAR(255) NOT NULL,
            otp_hash VARCHAR(255) NOT NULL,
            otp_code_dev VARCHAR(10) NULL,
            reset_token VARCHAR(255) NULL,
            failed_attempts INTEGER NOT NULL DEFAULT 0,
            locked_until TIMESTAMP WITH TIME ZONE NULL,
            expires_at TIMESTAMP WITH TIME ZONE NOT NULL,
            is_used BOOLEAN NOT NULL DEFAULT FALSE,
            created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW()
        );
    """))
    conn.execute(sa.text(f"CREATE INDEX IF NOT EXISTS idx_password_reset_otps_email ON {SCHEMA_NAME}.password_reset_otps(email);"))
    conn.execute(sa.text(f"CREATE INDEX IF NOT EXISTS idx_password_reset_otps_user_id ON {SCHEMA_NAME}.password_reset_otps(user_id);"))
    conn.execute(sa.text(f"CREATE INDEX IF NOT EXISTS idx_password_reset_otps_reset_token ON {SCHEMA_NAME}.password_reset_otps(reset_token);"))


def downgrade() -> None:
    conn = op.get_bind()
    conn.execute(sa.text(f"DROP TABLE IF EXISTS {SCHEMA_NAME}.password_reset_otps CASCADE;"))
