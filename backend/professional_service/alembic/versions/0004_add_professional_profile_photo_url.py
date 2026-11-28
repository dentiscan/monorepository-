"""add_professional_profile_photo_url

Revision ID: 0004_prof_profile_photo_url
Revises: 0003_specialty_and_bio
Create Date: 2026-11-27 16:45:00.000000

"""
from typing import Sequence, Union
from alembic import op
import sqlalchemy as sa

revision: str = "0004_prof_profile_photo_url"
down_revision: Union[str, None] = "0003_specialty_and_bio"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None

SCHEMA_NAME = "professional_schema"


def upgrade() -> None:
    bind = op.get_bind()
    inspector = sa.inspect(bind)
    existing_cols = {
        col["name"]
        for col in inspector.get_columns("professionals", schema=SCHEMA_NAME)
    }
    if "profile_photo_url" not in existing_cols:
        op.add_column(
            "professionals",
            sa.Column("profile_photo_url", sa.String(length=500), nullable=True),
            schema=SCHEMA_NAME,
        )


def downgrade() -> None:
    bind = op.get_bind()
    inspector = sa.inspect(bind)
    existing_cols = {
        col["name"]
        for col in inspector.get_columns("professionals", schema=SCHEMA_NAME)
    }
    if "profile_photo_url" in existing_cols:
        op.drop_column("professionals", "profile_photo_url", schema=SCHEMA_NAME)
