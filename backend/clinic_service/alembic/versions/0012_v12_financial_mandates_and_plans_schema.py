"""v12 financial mandates and plans schema evolution

Revision ID: 0012_v12_mandates_and_plans
Revises: 0011_patient_financials
Create Date: 2026-10-31 22:30:00.000000

"""
from alembic import op
import sqlalchemy as sa
from sqlalchemy.dialects.postgresql import UUID

# revision identifiers, used by Alembic.
revision = '0012_v12_mandates_and_plans'
down_revision = '0011_patient_financials'
branch_labels = None
depends_on = None

SCHEMA_NAME = 'clinic_schema'


def upgrade():
    # 1. Ampliación de clinic_schema.installment_plans (V11-C02)
    # Persistencia de charge_mode, payment_method_id, authorization_id, currency y budget_version
    op.add_column(
        'installment_plans',
        sa.Column('charge_mode', sa.String(20), nullable=False, server_default='MANUAL'),
        schema=SCHEMA_NAME
    )
    op.add_column(
        'installment_plans',
        sa.Column(
            'payment_method_id',
            UUID(as_uuid=True),
            sa.ForeignKey(f'{SCHEMA_NAME}.patient_payment_methods.id', ondelete='RESTRICT'),
            nullable=True
        ),
        schema=SCHEMA_NAME
    )
    op.add_column(
        'installment_plans',
        sa.Column(
            'authorization_id',
            UUID(as_uuid=True),
            sa.ForeignKey(f'{SCHEMA_NAME}.patient_merchant_authorizations.id', ondelete='RESTRICT'),
            nullable=True
        ),
        schema=SCHEMA_NAME
    )
    op.add_column(
        'installment_plans',
        sa.Column('currency', sa.String(3), nullable=False, server_default='PEN'),
        schema=SCHEMA_NAME
    )
    op.add_column(
        'installment_plans',
        sa.Column('budget_version', sa.Integer(), nullable=False, server_default='1'),
        schema=SCHEMA_NAME
    )

    # Restricción CHECK en charge_mode
    op.create_check_constraint(
        'ck_installment_plans_charge_mode',
        'installment_plans',
        "charge_mode IN ('MANUAL', 'AUTO_DEBIT')",
        schema=SCHEMA_NAME
    )

    # Índices de soporte para recuperación rápida y auditoría
    op.create_index(
        'ix_installment_plans_payment_method_id',
        'installment_plans',
        ['payment_method_id'],
        schema=SCHEMA_NAME
    )
    op.create_index(
        'ix_installment_plans_authorization_id',
        'installment_plans',
        ['authorization_id'],
        schema=SCHEMA_NAME
    )

    # 2. Ampliación de clinic_schema.patient_merchant_authorizations (V11-M08)
    # Persistencia de terms_version, terms_hash, actor_id y channel
    op.add_column(
        'patient_merchant_authorizations',
        sa.Column('terms_version', sa.String(50), nullable=True),
        schema=SCHEMA_NAME
    )
    op.add_column(
        'patient_merchant_authorizations',
        sa.Column('terms_hash', sa.String(64), nullable=True),
        schema=SCHEMA_NAME
    )
    op.add_column(
        'patient_merchant_authorizations',
        sa.Column('actor_id', UUID(as_uuid=True), nullable=True),
        schema=SCHEMA_NAME
    )
    op.add_column(
        'patient_merchant_authorizations',
        sa.Column('channel', sa.String(50), nullable=False, server_default='MOBILE_APP'),
        schema=SCHEMA_NAME
    )

    # 3. Creación de tabla append-only para auditoría inmutable de mandatos (V11-M08)
    op.create_table(
        'patient_merchant_authorization_events',
        sa.Column('id', UUID(as_uuid=True), primary_key=True),
        sa.Column(
            'authorization_id',
            UUID(as_uuid=True),
            sa.ForeignKey(f'{SCHEMA_NAME}.patient_merchant_authorizations.id', ondelete='RESTRICT'),
            nullable=False,
            index=True
        ),
        sa.Column('event_type', sa.String(50), nullable=False),  # CONSENT_GRANTED, CONSENT_REVOKED, CONSENT_EXPIRED
        sa.Column('terms_version', sa.String(50), nullable=True),
        sa.Column('terms_hash', sa.String(64), nullable=True),
        sa.Column('actor_id', UUID(as_uuid=True), nullable=False),
        sa.Column('channel', sa.String(50), nullable=False, server_default='MOBILE_APP'),
        sa.Column('notes', sa.Text(), nullable=True),
        sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        schema=SCHEMA_NAME
    )
    op.create_index(
        'ix_pmae_auth_id_created',
        'patient_merchant_authorization_events',
        ['authorization_id', 'created_at'],
        schema=SCHEMA_NAME
    )

    # 4. Backfill conservador para registros legacy existentes en QA
    bind = op.get_bind()
    bind.execute(sa.text(
        f"UPDATE {SCHEMA_NAME}.installment_plans "
        f"SET charge_mode = 'MANUAL', currency = 'PEN', budget_version = 1 "
        f"WHERE charge_mode IS NULL OR currency IS NULL"
    ))


def downgrade():
    bind = op.get_bind()

    # Salvaguarda de auditoría financiera activa:
    # Aborta si existen eventos de consentimiento registrados o planes en AUTO_DEBIT
    has_events = bind.execute(sa.text(
        f"SELECT 1 FROM information_schema.tables WHERE table_schema = '{SCHEMA_NAME}' AND table_name = 'patient_merchant_authorization_events'"
    )).first() is not None

    if has_events:
        event_count = bind.execute(sa.text(
            f"SELECT COUNT(*) FROM {SCHEMA_NAME}.patient_merchant_authorization_events"
        )).scalar() or 0
        if event_count > 0:
            raise RuntimeError(
                f"CRITICAL ABORT: Imposible revertir {revision}. Existen {event_count} eventos inmutables de consentimiento en "
                f"{SCHEMA_NAME}.patient_merchant_authorization_events. Protegiendo la trazabilidad de auditoría."
            )

    has_plans = bind.execute(sa.text(
        f"SELECT 1 FROM information_schema.tables WHERE table_schema = '{SCHEMA_NAME}' AND table_name = 'installment_plans'"
    )).first() is not None

    if has_plans:
        auto_debit_count = bind.execute(sa.text(
            f"SELECT COUNT(*) FROM {SCHEMA_NAME}.installment_plans WHERE charge_mode = 'AUTO_DEBIT'"
        )).scalar() or 0
        if auto_debit_count > 0:
            raise RuntimeError(
                f"CRITICAL ABORT: Imposible revertir {revision}. Existen {auto_debit_count} planes en modalidad AUTO_DEBIT "
                f"en {SCHEMA_NAME}.installment_plans. Protegiendo los vínculos de débito recurrente."
            )

    # Reversión limpia en caso de no contener datos protegidos
    if has_events:
        op.drop_index('ix_pmae_auth_id_created', table_name='patient_merchant_authorization_events', schema=SCHEMA_NAME)
        op.drop_table('patient_merchant_authorization_events', schema=SCHEMA_NAME)

    op.drop_column('patient_merchant_authorizations', 'channel', schema=SCHEMA_NAME)
    op.drop_column('patient_merchant_authorizations', 'actor_id', schema=SCHEMA_NAME)
    op.drop_column('patient_merchant_authorizations', 'terms_hash', schema=SCHEMA_NAME)
    op.drop_column('patient_merchant_authorizations', 'terms_version', schema=SCHEMA_NAME)

    op.drop_index('ix_installment_plans_authorization_id', table_name='installment_plans', schema=SCHEMA_NAME)
    op.drop_index('ix_installment_plans_payment_method_id', table_name='installment_plans', schema=SCHEMA_NAME)
    op.drop_constraint('ck_installment_plans_charge_mode', 'installment_plans', schema=SCHEMA_NAME, type_='check')
    op.drop_column('installment_plans', 'budget_version', schema=SCHEMA_NAME)
    op.drop_column('installment_plans', 'currency', schema=SCHEMA_NAME)
    op.drop_column('installment_plans', 'authorization_id', schema=SCHEMA_NAME)
    op.drop_column('installment_plans', 'payment_method_id', schema=SCHEMA_NAME)
    op.drop_column('installment_plans', 'charge_mode', schema=SCHEMA_NAME)

