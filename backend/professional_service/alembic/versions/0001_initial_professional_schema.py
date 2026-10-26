"""initial_professional_schema

Revision ID: 0001_initial_prof
Revises: 
Create Date: 2026-10-23 03:00:00.000000

"""
from typing import Sequence, Union
from alembic import op
import sqlalchemy as sa
from sqlalchemy.dialects import postgresql

revision: str = "0001_initial_prof"
down_revision: Union[str, None] = None
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None

SCHEMA_NAME = "professional_schema"


def upgrade() -> None:
    # Professionals table
    op.create_table(
        "professionals",
        sa.Column("id", postgresql.UUID(as_uuid=True), server_default=sa.text("gen_random_uuid()"), nullable=False),
        sa.Column("user_id", postgresql.UUID(as_uuid=True), nullable=False),
        sa.Column("first_name", sa.String(length=100), nullable=False),
        sa.Column("last_name", sa.String(length=100), nullable=False),
        sa.Column("cop_number", sa.String(length=30), nullable=False),
        sa.Column("phone", sa.String(length=25), nullable=True),
        sa.Column("status", sa.String(length=50), server_default="REGISTERED", nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), server_default=sa.text("CURRENT_TIMESTAMP"), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), server_default=sa.text("CURRENT_TIMESTAMP"), nullable=False),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("user_id"),
        sa.UniqueConstraint("cop_number"),
        schema=SCHEMA_NAME,
    )
    op.create_index("idx_professionals_cop", "professionals", ["cop_number"], schema=SCHEMA_NAME)

    # Credential documents table
    op.create_table(
        "credential_documents",
        sa.Column("id", postgresql.UUID(as_uuid=True), server_default=sa.text("gen_random_uuid()"), nullable=False),
        sa.Column("professional_id", postgresql.UUID(as_uuid=True), nullable=False),
        sa.Column("original_filename", sa.String(length=255), nullable=False),
        sa.Column("mime_type", sa.String(length=100), nullable=False),
        sa.Column("file_size_bytes", sa.BigInteger(), nullable=False),
        sa.Column("storage_key", sa.String(length=500), nullable=False),
        sa.Column("sha256_checksum", sa.String(length=64), nullable=False),
        sa.Column("uploaded_at", sa.DateTime(timezone=True), server_default=sa.text("CURRENT_TIMESTAMP"), nullable=False),
        sa.ForeignKeyConstraint(["professional_id"], [f"{SCHEMA_NAME}.professionals.id"], ondelete="CASCADE"),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("storage_key"),
        schema=SCHEMA_NAME,
    )
    op.create_index("idx_credential_docs_prof", "credential_documents", ["professional_id"], schema=SCHEMA_NAME)


def downgrade() -> None:
    op.drop_index("idx_credential_docs_prof", table_name="credential_documents", schema=SCHEMA_NAME)
    op.drop_table("credential_documents", schema=SCHEMA_NAME)
    op.drop_index("idx_professionals_cop", table_name="professionals", schema=SCHEMA_NAME)
    op.drop_table("professionals", schema=SCHEMA_NAME)
