"""create patient radiographs

Revision ID: 0004_patient_radiographs
Revises: 0003_clinical_records
Create Date: 2026-10-24 16:45:00.000000

"""
from alembic import op
import sqlalchemy as sa
from sqlalchemy.dialects.postgresql import UUID

# revision identifiers, used by Alembic.
revision = '0004_patient_radiographs'
down_revision = '0003_clinical_records'
branch_labels = None
depends_on = None


def upgrade():
    op.create_table(
        'patient_radiographs',
        sa.Column('id', UUID(as_uuid=True), primary_key=True),
        sa.Column('patient_id', UUID(as_uuid=True), nullable=False, index=True),
        sa.Column('clinic_id', UUID(as_uuid=True), sa.ForeignKey('clinic_schema.clinics.id', ondelete='CASCADE'), nullable=False, index=True),
        sa.Column('dentist_id', UUID(as_uuid=True), nullable=True),
        sa.Column('original_filename', sa.String(255), nullable=False),
        sa.Column('anonymized_filename', sa.String(255), nullable=False, unique=True, index=True),
        sa.Column('file_format', sa.String(20), nullable=False),
        sa.Column('file_size_bytes', sa.Integer(), nullable=False),
        sa.Column('image_url', sa.String(500), nullable=False),
        sa.Column('is_anonymized', sa.Boolean(), server_default='true', nullable=False),
        sa.Column('ai_status', sa.String(30), server_default='NO_AI_ANALYSIS', nullable=False),
        sa.Column('notes', sa.Text(), nullable=True),
        sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.Column('updated_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        schema='clinic_schema'
    )


def downgrade():
    op.drop_table('patient_radiographs', schema='clinic_schema')
