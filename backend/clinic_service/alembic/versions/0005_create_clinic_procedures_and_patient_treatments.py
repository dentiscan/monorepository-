"""create clinic procedures and patient treatments

Revision ID: 0005_procedures_treatments
Revises: 0004_patient_radiographs
Create Date: 2026-10-24 17:00:00.000000

"""
from alembic import op
import sqlalchemy as sa
from sqlalchemy.dialects.postgresql import UUID

# revision identifiers, used by Alembic.
revision = '0005_procedures_treatments'
down_revision = '0004_patient_radiographs'
branch_labels = None
depends_on = None


def upgrade():
    # 1. clinic_procedures table
    op.create_table(
        'clinic_procedures',
        sa.Column('id', UUID(as_uuid=True), primary_key=True),
        sa.Column('clinic_id', UUID(as_uuid=True), sa.ForeignKey('clinic_schema.clinics.id', ondelete='CASCADE'), nullable=False, index=True),
        sa.Column('name', sa.String(150), nullable=False),
        sa.Column('category', sa.String(50), nullable=False, server_default='GENERAL'),
        sa.Column('price', sa.Float(), nullable=False),
        sa.Column('currency', sa.String(3), nullable=False, server_default='PEN'),
        sa.Column('estimated_duration_minutes', sa.Integer(), nullable=False, server_default='45'),
        sa.Column('description', sa.Text(), nullable=True),
        sa.Column('is_active', sa.Boolean(), nullable=False, server_default=sa.text('true')),
        sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.Column('updated_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        schema='clinic_schema'
    )

    # 2. patient_treatments table
    op.create_table(
        'patient_treatments',
        sa.Column('id', UUID(as_uuid=True), primary_key=True),
        sa.Column('patient_id', UUID(as_uuid=True), nullable=False, index=True),
        sa.Column('clinic_id', UUID(as_uuid=True), sa.ForeignKey('clinic_schema.clinics.id', ondelete='CASCADE'), nullable=False, index=True),
        sa.Column('dentist_id', UUID(as_uuid=True), nullable=True),
        sa.Column('procedure_id', UUID(as_uuid=True), sa.ForeignKey('clinic_schema.clinic_procedures.id', ondelete='SET NULL'), nullable=True),
        sa.Column('procedure_name', sa.String(150), nullable=False),
        sa.Column('procedure_category', sa.String(50), nullable=False, server_default='GENERAL'),
        sa.Column('tooth_number', sa.Integer(), nullable=True),
        sa.Column('tooth_surface', sa.String(20), nullable=True, server_default='GENERAL'),
        sa.Column('price', sa.Float(), nullable=False),
        sa.Column('status', sa.String(30), nullable=False, server_default='PLANNED'),
        sa.Column('clinical_notes', sa.Text(), nullable=True),
        sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.Column('updated_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        schema='clinic_schema'
    )


def downgrade():
    op.drop_table('patient_treatments', schema='clinic_schema')
    op.drop_table('clinic_procedures', schema='clinic_schema')
