"""add_patient_name_parts_and_avatar

Revision ID: 0008_patient_name_parts_avatar
Revises: 0007_token_version
Create Date: 2026-10-30 15:00:00.000000

"""
from typing import Sequence, Union
from alembic import op
import sqlalchemy as sa

revision: str = "0008_patient_name_parts_avatar"
down_revision: Union[str, None] = "0007_token_version"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None

SCHEMA_NAME = "identity_schema"


def upgrade() -> None:
    conn = op.get_bind()
    # 1. Add first_name (VARCHAR 100, NULL) - Non-destructive, preserves historical records
    conn.execute(
        sa.text(f"ALTER TABLE {SCHEMA_NAME}.patient_profiles ADD COLUMN IF NOT EXISTS first_name VARCHAR(100);")
    )
    # 2. Add last_name (VARCHAR 100, NULL) - Non-destructive, preserves historical records
    conn.execute(
        sa.text(f"ALTER TABLE {SCHEMA_NAME}.patient_profiles ADD COLUMN IF NOT EXISTS last_name VARCHAR(100);")
    )
    # 3. Add profile_photo_url (VARCHAR 255, NULL) - Non-destructive
    conn.execute(
        sa.text(f"ALTER TABLE {SCHEMA_NAME}.patient_profiles ADD COLUMN IF NOT EXISTS profile_photo_url VARCHAR(255);")
    )


def downgrade() -> None:
    conn = op.get_bind()
    conn.execute(
        sa.text(f"ALTER TABLE {SCHEMA_NAME}.patient_profiles DROP COLUMN IF EXISTS profile_photo_url;")
    )
    conn.execute(
        sa.text(f"ALTER TABLE {SCHEMA_NAME}.patient_profiles DROP COLUMN IF EXISTS last_name;")
    )
    conn.execute(
        sa.text(f"ALTER TABLE {SCHEMA_NAME}.patient_profiles DROP COLUMN IF EXISTS first_name;")
    )

