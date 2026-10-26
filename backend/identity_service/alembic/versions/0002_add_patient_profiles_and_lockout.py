"""add_patient_profiles_and_lockout

Revision ID: 0002_patient_and_lockout
Revises: 0001_initial_identity
Create Date: 2026-10-24 02:00:00.000000

"""
from typing import Sequence, Union
from alembic import op
import sqlalchemy as sa
from sqlalchemy.dialects import postgresql

revision: str = "0002_patient_and_lockout"
down_revision: Union[str, None] = "0001_initial_identity"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None

SCHEMA_NAME = "identity_schema"


def upgrade() -> None:
    # 1. Add failed_login_attempts & locked_until to users
    conn = op.get_bind()
    conn.execute(sa.text(f"ALTER TABLE {SCHEMA_NAME}.users ADD COLUMN IF NOT EXISTS failed_login_attempts INTEGER DEFAULT 0;"))
    conn.execute(sa.text(f"ALTER TABLE {SCHEMA_NAME}.users ADD COLUMN IF NOT EXISTS locked_until TIMESTAMP WITH TIME ZONE;"))

    # 2. Create patient_profiles table
    conn.execute(sa.text(f"""
        CREATE TABLE IF NOT EXISTS {SCHEMA_NAME}.patient_profiles (
            id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
            user_id UUID NOT NULL UNIQUE REFERENCES {SCHEMA_NAME}.users(id) ON DELETE CASCADE,
            full_name VARCHAR(200) NOT NULL,
            phone VARCHAR(25),
            clinic_name VARCHAR(200) DEFAULT 'Clínica Toñodent · Huánuco',
            consent_accepted BOOLEAN NOT NULL DEFAULT TRUE,
            consent_version VARCHAR(20) DEFAULT '1.0',
            consent_accepted_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
            created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
            updated_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
        );
    """))


def downgrade() -> None:
    conn = op.get_bind()
    conn.execute(sa.text(f"DROP TABLE IF EXISTS {SCHEMA_NAME}.patient_profiles;"))
    conn.execute(sa.text(f"ALTER TABLE {SCHEMA_NAME}.users DROP COLUMN IF EXISTS locked_until;"))
    conn.execute(sa.text(f"ALTER TABLE {SCHEMA_NAME}.users DROP COLUMN IF EXISTS failed_login_attempts;"))
