"""add_clinic_id_and_nullable_clinic_name

Revision ID: 0003_patient_clinic_id
Revises: 0002_patient_and_lockout
Create Date: 2026-10-24 09:50:00.000000

"""
from typing import Sequence, Union
from alembic import op
import sqlalchemy as sa
from sqlalchemy.dialects import postgresql

revision: str = "0003_patient_clinic_id"
down_revision: Union[str, None] = "0002_patient_and_lockout"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None

SCHEMA_NAME = "identity_schema"


def upgrade() -> None:
    conn = op.get_bind()
    # 1. Add clinic_id UUID column for real clinic relations
    conn.execute(sa.text(f"ALTER TABLE {SCHEMA_NAME}.patient_profiles ADD COLUMN IF NOT EXISTS clinic_id UUID;"))
    
    # 2. Drop the hardcoded default on clinic_name so conventional registration doesn't auto-assign a clinic
    conn.execute(sa.text(f"ALTER TABLE {SCHEMA_NAME}.patient_profiles ALTER COLUMN clinic_name DROP DEFAULT;"))
    
    # 3. Clear default clinic string for conventional patients who do not have a real clinic link
    conn.execute(sa.text(f"""
        UPDATE {SCHEMA_NAME}.patient_profiles 
        SET clinic_name = NULL 
        WHERE clinic_name = 'Clínica Toñodent · Huánuco' AND clinic_id IS NULL;
    """))


def downgrade() -> None:
    conn = op.get_bind()
    conn.execute(sa.text(f"ALTER TABLE {SCHEMA_NAME}.patient_profiles DROP COLUMN IF EXISTS clinic_id;"))
    conn.execute(sa.text(f"ALTER TABLE {SCHEMA_NAME}.patient_profiles ALTER COLUMN clinic_name SET DEFAULT 'Clínica Toñodent · Huánuco';"))
