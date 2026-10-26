"""add_specialty_and_bio

Revision ID: 0003_specialty_and_bio
Revises: 0002_add_consent_audit
Create Date: 2026-10-24 18:45:00.000000

"""
from typing import Sequence, Union
from alembic import op
import sqlalchemy as sa

revision: str = "0003_specialty_and_bio"
down_revision: Union[str, None] = "0002_add_consent_audit"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None

SCHEMA_NAME = "professional_schema"


def upgrade() -> None:
    op.add_column(
        "professionals",
        sa.Column("specialty", sa.String(length=100), server_default="Odontología General", nullable=False),
        schema=SCHEMA_NAME,
    )
    op.add_column(
        "professionals",
        sa.Column("bio", sa.String(length=500), nullable=True),
        schema=SCHEMA_NAME,
    )
    op.add_column(
        "professionals",
        sa.Column("secondary_phone", sa.String(length=25), nullable=True),
        schema=SCHEMA_NAME,
    )
    op.add_column(
        "professionals",
        sa.Column("email_visible", sa.Boolean(), server_default=sa.text("true"), nullable=False),
        schema=SCHEMA_NAME,
    )
    op.add_column(
        "professionals",
        sa.Column("phone_visible", sa.Boolean(), server_default=sa.text("true"), nullable=False),
        schema=SCHEMA_NAME,
    )


def downgrade() -> None:
    op.drop_column("professionals", "phone_visible", schema=SCHEMA_NAME)
    op.drop_column("professionals", "email_visible", schema=SCHEMA_NAME)
    op.drop_column("professionals", "secondary_phone", schema=SCHEMA_NAME)
    op.drop_column("professionals", "bio", schema=SCHEMA_NAME)
    op.drop_column("professionals", "specialty", schema=SCHEMA_NAME)
