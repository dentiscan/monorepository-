"""create chat threads, messages, clinical orders and user notifications

Revision ID: 0008_chat_orders_notifications
Revises: 0007_create_appointments
Create Date: 2026-10-24 19:00:00.000000

"""
from alembic import op
import sqlalchemy as sa
from sqlalchemy.dialects.postgresql import UUID

# revision identifiers, used by Alembic.
revision = '0008_chat_orders_notifications'
down_revision = '0007_create_appointments'
branch_labels = None
depends_on = None


def upgrade():
    # 1. Chat Threads (HU0028)
    op.create_table(
        'chat_threads',
        sa.Column('id', UUID(as_uuid=True), primary_key=True),
        sa.Column('clinic_id', UUID(as_uuid=True), sa.ForeignKey('clinic_schema.clinics.id', ondelete='CASCADE'), nullable=False, index=True),
        sa.Column('patient_id', UUID(as_uuid=True), nullable=False, index=True),
        sa.Column('patient_name', sa.String(150), nullable=False),
        sa.Column('dentist_id', UUID(as_uuid=True), nullable=True, index=True),
        sa.Column('last_message_text', sa.Text(), nullable=True),
        sa.Column('last_message_at', sa.DateTime(timezone=True), nullable=True),
        sa.Column('unread_dentist_count', sa.Integer(), nullable=False, server_default='0'),
        sa.Column('unread_patient_count', sa.Integer(), nullable=False, server_default='0'),
        sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.Column('updated_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.UniqueConstraint('clinic_id', 'patient_id', name='uq_clinic_patient_chat_thread'),
        schema='clinic_schema'
    )

    # 2. Chat Messages (HU0028 & HU0054)
    op.create_table(
        'chat_messages',
        sa.Column('id', UUID(as_uuid=True), primary_key=True),
        sa.Column('thread_id', UUID(as_uuid=True), sa.ForeignKey('clinic_schema.chat_threads.id', ondelete='CASCADE'), nullable=False, index=True),
        sa.Column('sender_type', sa.String(20), nullable=False),  # DENTIST, PATIENT, SYSTEM
        sa.Column('sender_id', UUID(as_uuid=True), nullable=False),
        sa.Column('sender_name', sa.String(150), nullable=False),
        sa.Column('message_type', sa.String(30), nullable=False, server_default='TEXT'),  # TEXT, CLINICAL_ORDER, ATTACHMENT
        sa.Column('content', sa.Text(), nullable=False),
        sa.Column('metadata_json', sa.Text(), nullable=True),
        sa.Column('is_read', sa.Boolean(), nullable=False, server_default='false'),
        sa.Column('read_at', sa.DateTime(timezone=True), nullable=True),
        sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False, index=True),
        schema='clinic_schema'
    )

    # 3. Clinical Orders (HU0054)
    op.create_table(
        'clinical_orders',
        sa.Column('id', UUID(as_uuid=True), primary_key=True),
        sa.Column('clinic_id', UUID(as_uuid=True), sa.ForeignKey('clinic_schema.clinics.id', ondelete='CASCADE'), nullable=False, index=True),
        sa.Column('patient_id', UUID(as_uuid=True), nullable=False, index=True),
        sa.Column('patient_name', sa.String(150), nullable=False),
        sa.Column('dentist_id', UUID(as_uuid=True), nullable=True, index=True),
        sa.Column('thread_id', UUID(as_uuid=True), sa.ForeignKey('clinic_schema.chat_threads.id', ondelete='SET NULL'), nullable=True),
        sa.Column('concept', sa.String(150), nullable=False),
        sa.Column('description', sa.Text(), nullable=True),
        sa.Column('amount', sa.Float(), nullable=False),
        sa.Column('currency', sa.String(3), nullable=False, server_default='PEN'),
        sa.Column('status', sa.String(30), nullable=False, server_default='PENDIENTE'),  # PENDIENTE, PAGADA, CANCELADA
        sa.Column('order_number', sa.String(50), nullable=False),
        sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.Column('updated_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        schema='clinic_schema'
    )

    # 4. User Notifications (HU0061)
    op.create_table(
        'user_notifications',
        sa.Column('id', UUID(as_uuid=True), primary_key=True),
        sa.Column('clinic_id', UUID(as_uuid=True), sa.ForeignKey('clinic_schema.clinics.id', ondelete='CASCADE'), nullable=False, index=True),
        sa.Column('recipient_user_id', UUID(as_uuid=True), nullable=False, index=True),
        sa.Column('recipient_role', sa.String(20), nullable=False),  # DENTIST, PATIENT
        sa.Column('title', sa.String(150), nullable=False),
        sa.Column('message', sa.Text(), nullable=False),
        sa.Column('notification_type', sa.String(50), nullable=False),  # CHAT_MESSAGE, APPOINTMENT_REMINDER, BUDGET_SENT, CLINICAL_ORDER
        sa.Column('resource_type', sa.String(50), nullable=True),  # CHAT, APPOINTMENT, BUDGET, ORDER
        sa.Column('resource_id', sa.String(100), nullable=True),
        sa.Column('is_read', sa.Boolean(), nullable=False, server_default='false', index=True),
        sa.Column('read_at', sa.DateTime(timezone=True), nullable=True),
        sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False, index=True),
        schema='clinic_schema'
    )


def downgrade():
    op.drop_table('user_notifications', schema='clinic_schema')
    op.drop_table('clinical_orders', schema='clinic_schema')
    op.drop_table('chat_messages', schema='clinic_schema')
    op.drop_table('chat_threads', schema='clinic_schema')
