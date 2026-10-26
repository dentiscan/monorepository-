"""create treatment budgets and budget items

Revision ID: 0006_budgets_and_items
Revises: 0005_procedures_treatments
Create Date: 2026-10-24 17:30:00.000000

"""
from alembic import op
import sqlalchemy as sa
from sqlalchemy.dialects.postgresql import UUID

# revision identifiers, used by Alembic.
revision = '0006_budgets_and_items'
down_revision = '0005_procedures_treatments'
branch_labels = None
depends_on = None


def upgrade():
    # 1. treatment_budgets table
    op.create_table(
        'treatment_budgets',
        sa.Column('id', UUID(as_uuid=True), primary_key=True),
        sa.Column('clinic_id', UUID(as_uuid=True), sa.ForeignKey('clinic_schema.clinics.id', ondelete='CASCADE'), nullable=False, index=True),
        sa.Column('patient_id', UUID(as_uuid=True), nullable=False, index=True),
        sa.Column('dentist_id', UUID(as_uuid=True), nullable=True),
        sa.Column('title', sa.String(150), nullable=False, server_default='Presupuesto Integral'),
        sa.Column('version', sa.Integer(), nullable=False, server_default='1'),
        sa.Column('subtotal', sa.Float(), nullable=False, server_default='0.0'),
        sa.Column('discount_type', sa.String(20), nullable=False, server_default='NONE'),
        sa.Column('discount_value', sa.Float(), nullable=False, server_default='0.0'),
        sa.Column('discount_amount', sa.Float(), nullable=False, server_default='0.0'),
        sa.Column('tax_rate', sa.Float(), nullable=False, server_default='0.0'),
        sa.Column('tax_amount', sa.Float(), nullable=False, server_default='0.0'),
        sa.Column('total_amount', sa.Float(), nullable=False, server_default='0.0'),
        sa.Column('currency', sa.String(3), nullable=False, server_default='PEN'),
        sa.Column('status', sa.String(30), nullable=False, server_default='DRAFT'),
        sa.Column('sent_at', sa.DateTime(timezone=True), nullable=True),
        sa.Column('approved_at', sa.DateTime(timezone=True), nullable=True),
        sa.Column('notes', sa.Text(), nullable=True),
        sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.Column('updated_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        schema='clinic_schema'
    )

    # 2. budget_items table
    op.create_table(
        'budget_items',
        sa.Column('id', UUID(as_uuid=True), primary_key=True),
        sa.Column('budget_id', UUID(as_uuid=True), sa.ForeignKey('clinic_schema.treatment_budgets.id', ondelete='CASCADE'), nullable=False, index=True),
        sa.Column('treatment_id', UUID(as_uuid=True), sa.ForeignKey('clinic_schema.patient_treatments.id', ondelete='SET NULL'), nullable=True),
        sa.Column('procedure_name', sa.String(150), nullable=False),
        sa.Column('tooth_number', sa.Integer(), nullable=True),
        sa.Column('tooth_surface', sa.String(20), nullable=True, server_default='GENERAL'),
        sa.Column('unit_price', sa.Float(), nullable=False),
        sa.Column('quantity', sa.Integer(), nullable=False, server_default='1'),
        sa.Column('subtotal', sa.Float(), nullable=False),
        sa.Column('notes', sa.Text(), nullable=True),
        sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        schema='clinic_schema'
    )


def downgrade():
    op.drop_table('budget_items', schema='clinic_schema')
    op.drop_table('treatment_budgets', schema='clinic_schema')
