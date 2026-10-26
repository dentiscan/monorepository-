"""create_user_preferences

Revision ID: 0006_user_preferences
Revises: 0005_patient_clinical_status
Create Date: 2026-10-24 18:50:00.000000

"""
from typing import Sequence, Union
from alembic import op
import sqlalchemy as sa
from sqlalchemy.dialects import postgresql

revision: str = "0006_user_preferences"
down_revision: Union[str, None] = "0005_patient_clinical_status"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None

SCHEMA_NAME = "identity_schema"


def upgrade() -> None:
    op.create_table(
        "user_preferences",
        sa.Column("id", postgresql.UUID(as_uuid=True), server_default=sa.text("gen_random_uuid()"), nullable=False),
        sa.Column("user_id", postgresql.UUID(as_uuid=True), nullable=False),
        sa.Column("theme_mode", sa.String(length=20), server_default="SYSTEM", nullable=False),
        sa.Column("push_notifications_enabled", sa.Boolean(), server_default=sa.text("true"), nullable=False),
        sa.Column("email_notifications_enabled", sa.Boolean(), server_default=sa.text("true"), nullable=False),
        sa.Column("appointment_reminders_enabled", sa.Boolean(), server_default=sa.text("true"), nullable=False),
        sa.Column("share_anonymous_telemetry", sa.Boolean(), server_default=sa.text("false"), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), server_default=sa.text("CURRENT_TIMESTAMP"), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), server_default=sa.text("CURRENT_TIMESTAMP"), nullable=False),
        sa.ForeignKeyConstraint(["user_id"], [f"{SCHEMA_NAME}.users.id"], ondelete="CASCADE"),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("user_id"),
        schema=SCHEMA_NAME,
    )
    op.create_index("idx_user_preferences_user", "user_preferences", ["user_id"], schema=SCHEMA_NAME)


def downgrade() -> None:
    op.drop_index("idx_user_preferences_user", table_name="user_preferences", schema=SCHEMA_NAME)
    op.drop_table("user_preferences", schema=SCHEMA_NAME)
