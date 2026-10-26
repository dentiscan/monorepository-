"""create appointments table

Revision ID: 0007_create_appointments
Revises: 0006_budgets_and_items
Create Date: 2026-10-24 18:00:00.000000

"""
from alembic import op
import sqlalchemy as sa
from sqlalchemy.dialects.postgresql import UUID

# revision identifiers, used by Alembic.
revision = '0007_create_appointments'
down_revision = '0006_budgets_and_items'
branch_labels = None
depends_on = None


def upgrade():
    op.create_table(
        'appointments',
        sa.Column('id', UUID(as_uuid=True), primary_key=True),
        sa.Column('clinic_id', UUID(as_uuid=True), sa.ForeignKey('clinic_schema.clinics.id', ondelete='CASCADE'), nullable=False, index=True),
        sa.Column('patient_id', UUID(as_uuid=True), nullable=False, index=True),
        sa.Column('patient_name', sa.String(150), nullable=False),
        sa.Column('dentist_id', UUID(as_uuid=True), nullable=True, index=True),
        sa.Column('appointment_date', sa.Date(), nullable=False, index=True),
        sa.Column('start_time', sa.Time(), nullable=False),
        sa.Column('end_time', sa.Time(), nullable=False),
        sa.Column('appointment_type', sa.String(50), nullable=False, server_default='EVALUACION'),
        sa.Column('status', sa.String(30), nullable=False, server_default='PROGRAMADA'),
        sa.Column('reason', sa.String(255), nullable=True),
        sa.Column('notes', sa.Text(), nullable=True),
        sa.Column('cancellation_reason', sa.Text(), nullable=True),
        sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.Column('updated_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        schema='clinic_schema'
    )


def downgrade():
    op.drop_table('appointments', schema='clinic_schema')
