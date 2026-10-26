"""add_token_version_to_users

Revision ID: 0007_token_version
Revises: 0006_user_preferences
Create Date: 2026-10-25 04:50:00.000000

"""
from typing import Sequence, Union
from alembic import op
import sqlalchemy as sa

revision: str = "0007_token_version"
down_revision: Union[str, None] = "0006_user_preferences"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None

SCHEMA_NAME = "identity_schema"


def upgrade() -> None:
    conn = op.get_bind()
    conn.execute(
        sa.text(f"ALTER TABLE {SCHEMA_NAME}.users ADD COLUMN IF NOT EXISTS token_version INTEGER NOT NULL DEFAULT 1;")
    )


def downgrade() -> None:
    conn = op.get_bind()
    conn.execute(
        sa.text(f"ALTER TABLE {SCHEMA_NAME}.users DROP COLUMN IF EXISTS token_version;")
    )
