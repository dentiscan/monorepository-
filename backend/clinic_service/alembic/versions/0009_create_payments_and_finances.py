"""create payment transactions and financial tracking

Revision ID: 0009_payments_and_finances
Revises: 0008_chat_orders_notifications
Create Date: 2026-10-24 20:00:00.000000

"""
from alembic import op
import sqlalchemy as sa
from sqlalchemy.dialects.postgresql import UUID

# revision identifiers, used by Alembic.
revision = '0009_payments_and_finances'
down_revision = '0008_chat_orders_notifications'
branch_labels = None
depends_on = None


def upgrade():
    # Tabla payment_transactions (HU0058, HU0059)
    op.create_table(
        'payment_transactions',
        sa.Column('id', UUID(as_uuid=True), primary_key=True),
        sa.Column('clinic_id', UUID(as_uuid=True), sa.ForeignKey('clinic_schema.clinics.id', ondelete='CASCADE'), nullable=False, index=True),
        sa.Column('patient_id', UUID(as_uuid=True), nullable=False, index=True),
        sa.Column('patient_name', sa.String(150), nullable=False),
        sa.Column('order_id', UUID(as_uuid=True), sa.ForeignKey('clinic_schema.clinical_orders.id', ondelete='SET NULL'), nullable=True, index=True),
        sa.Column('budget_id', UUID(as_uuid=True), sa.ForeignKey('clinic_schema.treatment_budgets.id', ondelete='SET NULL'), nullable=True, index=True),
        sa.Column('receipt_number', sa.String(50), nullable=False, unique=True, index=True),
        sa.Column('amount', sa.Float(), nullable=False),
        sa.Column('currency', sa.String(3), server_default='PEN', nullable=False),
        sa.Column('payment_method', sa.String(30), nullable=False, index=True),
        sa.Column('reference_code', sa.String(100), nullable=True),
        sa.Column('notes', sa.Text(), nullable=True),
        sa.Column('status', sa.String(20), server_default='COMPLETED', nullable=False),
        sa.Column('payment_date', sa.DateTime(timezone=True), nullable=False, index=True),
        sa.Column('registered_by', UUID(as_uuid=True), nullable=True),
        sa.Column('created_at', sa.DateTime(timezone=True), nullable=False, index=True),
        schema='clinic_schema'
    )


def downgrade():
    op.drop_table('payment_transactions', schema='clinic_schema')
