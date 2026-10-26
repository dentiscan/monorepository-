"""add_consent_audit

Revision ID: 0002_add_consent_audit
Revises: 0001_initial_prof
Create Date: 2026-10-23 05:20:00.000000

"""
from typing import Sequence, Union
from alembic import op
import sqlalchemy as sa

revision: str = "0002_add_consent_audit"
down_revision: Union[str, None] = "0001_initial_prof"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None

SCHEMA_NAME = "professional_schema"


def upgrade() -> None:
    op.add_column(
        "professionals",
        sa.Column("consent_version", sa.String(length=20), server_default="1.0", nullable=True),
        schema=SCHEMA_NAME,
    )
    op.add_column(
        "professionals",
        sa.Column("consent_accepted_at", sa.DateTime(timezone=True), nullable=True),
        schema=SCHEMA_NAME,
    )


def downgrade() -> None:
    op.drop_column("professionals", "consent_accepted_at", schema=SCHEMA_NAME)
    op.drop_column("professionals", "consent_version", schema=SCHEMA_NAME)
