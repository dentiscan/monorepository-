"""initial_identity_schema

Revision ID: 0001_initial_identity
Revises: 
Create Date: 2026-10-23 03:00:00.000000

"""
from typing import Sequence, Union
from alembic import op
import sqlalchemy as sa
from sqlalchemy.dialects import postgresql

revision: str = "0001_initial_identity"
down_revision: Union[str, None] = None
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None

SCHEMA_NAME = "identity_schema"


def upgrade() -> None:
    # Users table
    op.create_table(
        "users",
        sa.Column("id", postgresql.UUID(as_uuid=True), server_default=sa.text("gen_random_uuid()"), nullable=False),
        sa.Column("email", sa.String(length=255), nullable=False),
        sa.Column("password_hash", sa.String(length=255), nullable=False),
        sa.Column("role", sa.String(length=50), server_default="DENTIST", nullable=False),
        sa.Column("status", sa.String(length=50), server_default="PENDING_SETUP", nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), server_default=sa.text("CURRENT_TIMESTAMP"), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), server_default=sa.text("CURRENT_TIMESTAMP"), nullable=False),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("email"),
        schema=SCHEMA_NAME,
    )
    op.create_index("idx_users_email", "users", ["email"], unique=True, schema=SCHEMA_NAME)

    # Refresh tokens table
    op.create_table(
        "refresh_tokens",
        sa.Column("id", postgresql.UUID(as_uuid=True), server_default=sa.text("gen_random_uuid()"), nullable=False),
        sa.Column("user_id", postgresql.UUID(as_uuid=True), nullable=False),
        sa.Column("token_hash", sa.String(length=255), nullable=False),
        sa.Column("expires_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("revoked", sa.Boolean(), server_default=sa.text("false"), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), server_default=sa.text("CURRENT_TIMESTAMP"), nullable=False),
        sa.ForeignKeyConstraint(["user_id"], [f"{SCHEMA_NAME}.users.id"], ondelete="CASCADE"),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("token_hash"),
        schema=SCHEMA_NAME,
    )
    op.create_index("idx_refresh_tokens_user", "refresh_tokens", ["user_id"], schema=SCHEMA_NAME)


def downgrade() -> None:
    op.drop_index("idx_refresh_tokens_user", table_name="refresh_tokens", schema=SCHEMA_NAME)
    op.drop_table("refresh_tokens", schema=SCHEMA_NAME)
    op.drop_index("idx_users_email", table_name="users", schema=SCHEMA_NAME)
    op.drop_table("users", schema=SCHEMA_NAME)
