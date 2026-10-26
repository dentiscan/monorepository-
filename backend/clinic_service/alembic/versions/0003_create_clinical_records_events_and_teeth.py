"""create clinical records events and teeth

Revision ID: 0003_clinical_records
Revises: 0002_create_clinic_invitations
Create Date: 2026-10-24 16:30:00.000000

"""
from alembic import op
import sqlalchemy as sa
from sqlalchemy.dialects.postgresql import UUID

# revision identifiers, used by Alembic.
revision = '0003_clinical_records'
down_revision = '0002_clinic_invitations'
branch_labels = None
depends_on = None


def upgrade():
    # 1. patient_medical_records
    op.create_table(
        'patient_medical_records',
        sa.Column('id', UUID(as_uuid=True), primary_key=True),
        sa.Column('patient_id', UUID(as_uuid=True), nullable=False, unique=True, index=True),
        sa.Column('clinic_id', UUID(as_uuid=True), sa.ForeignKey('clinic_schema.clinics.id', ondelete='CASCADE'), nullable=False, index=True),
        sa.Column('dentist_id', UUID(as_uuid=True), nullable=True),
        sa.Column('blood_type', sa.String(10), server_default='O+', nullable=False),
        sa.Column('allergies', sa.Text(), server_default='Ninguna reportada', nullable=False),
        sa.Column('systemic_conditions', sa.Text(), server_default='Ninguna condición sistémica', nullable=False),
        sa.Column('current_balance', sa.Float(), server_default='0.0', nullable=False),
        sa.Column('next_appointment_date', sa.DateTime(timezone=True), nullable=True),
        sa.Column('treatment_summary', sa.Text(), nullable=True),
        sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.Column('updated_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        schema='clinic_schema'
    )

    # 2. clinical_events
    op.create_table(
        'clinical_events',
        sa.Column('id', UUID(as_uuid=True), primary_key=True),
        sa.Column('patient_id', UUID(as_uuid=True), nullable=False, index=True),
        sa.Column('clinic_id', UUID(as_uuid=True), sa.ForeignKey('clinic_schema.clinics.id', ondelete='CASCADE'), nullable=False, index=True),
        sa.Column('dentist_id', UUID(as_uuid=True), nullable=True),
        sa.Column('event_type', sa.String(50), nullable=False),
        sa.Column('title', sa.String(150), nullable=False),
        sa.Column('description', sa.Text(), nullable=False),
        sa.Column('details_json', sa.Text(), nullable=True),
        sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        schema='clinic_schema'
    )

    # 3. tooth_states
    op.create_table(
        'tooth_states',
        sa.Column('id', UUID(as_uuid=True), primary_key=True),
        sa.Column('patient_id', UUID(as_uuid=True), nullable=False, index=True),
        sa.Column('clinic_id', UUID(as_uuid=True), sa.ForeignKey('clinic_schema.clinics.id', ondelete='CASCADE'), nullable=False, index=True),
        sa.Column('tooth_number', sa.Integer(), nullable=False),
        sa.Column('status', sa.String(30), server_default='HEALTHY', nullable=False),
        sa.Column('condition_notes', sa.String(255), server_default='Pieza en estado saludable', nullable=False),
        sa.Column('treatments_count', sa.Integer(), server_default='0', nullable=False),
        sa.Column('updated_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.UniqueConstraint('patient_id', 'tooth_number', name='uq_patient_tooth_number'),
        schema='clinic_schema'
    )


def downgrade():
    op.drop_table('tooth_states', schema='clinic_schema')
    op.drop_table('clinical_events', schema='clinic_schema')
    op.drop_table('patient_medical_records', schema='clinic_schema')
