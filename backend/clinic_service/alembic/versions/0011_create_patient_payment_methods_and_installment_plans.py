"""create patient_payment_methods and installment_plans in clinic_schema

Revision ID: 0011_patient_financials
Revises: 0010_invitation_redemptions
Create Date: 2026-10-30 20:55:00.000000

"""
from alembic import op
import sqlalchemy as sa
from sqlalchemy.dialects.postgresql import UUID

# revision identifiers, used by Alembic.
revision = '0011_patient_financials'
down_revision = '0010_invitation_redemptions'
branch_labels = None
depends_on = None

SCHEMA_NAME = 'clinic_schema'


def upgrade():
    # 1. patient_payment_methods (Almacenamiento relacional de métodos autorizados/tokenizados)
    op.create_table(
        'patient_payment_methods',
        sa.Column('id', UUID(as_uuid=True), primary_key=True),
        sa.Column('user_id', UUID(as_uuid=True), nullable=False, index=True),
        sa.Column('patient_id', UUID(as_uuid=True), nullable=True, index=True),
        sa.Column('type', sa.String(20), nullable=False),  # CARD, YAPE
        sa.Column('provider', sa.String(30), nullable=False, server_default='CULQI'),
        sa.Column('provider_token', sa.String(150), nullable=True),
        sa.Column('brand', sa.String(30), nullable=True),  # Visa, Mastercard, etc.
        sa.Column('last_four', sa.String(4), nullable=True),
        sa.Column('holder_name', sa.String(150), nullable=True),
        sa.Column('exp_month', sa.String(2), nullable=True),
        sa.Column('exp_year', sa.String(4), nullable=True),
        sa.Column('phone_number', sa.String(20), nullable=True),
        sa.Column('yape_subtype', sa.String(30), nullable=True, server_default='DIRECT'),
        sa.Column('status', sa.String(30), nullable=False, server_default='ACTIVE'),  # ACTIVE, REVOKED, EXPIRED, LEGACY_UNVERIFIED, PHONE_REGISTERED_UNVERIFIED
        sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.Column('updated_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.Column('revoked_at', sa.DateTime(timezone=True), nullable=True),
        schema=SCHEMA_NAME
    )

    # Índice único parcial: Máximo 1 tarjeta activa y máximo 1 Yape activo por usuario
    op.create_index(
        'uq_patient_pm_active_type',
        'patient_payment_methods',
        ['user_id', 'type'],
        unique=True,
        postgresql_where=sa.text("status = 'ACTIVE'"),
        schema=SCHEMA_NAME
    )

    # 2. installment_plans (Planes estructurados de cuotas vinculados a presupuestos aprobados)
    # Conservación estricta: ondelete='RESTRICT' para impedir que eliminar clínicas o presupuestos destruya deuda
    op.create_table(
        'installment_plans',
        sa.Column('id', UUID(as_uuid=True), primary_key=True),
        sa.Column('clinic_id', UUID(as_uuid=True), sa.ForeignKey(f'{SCHEMA_NAME}.clinics.id', ondelete='RESTRICT'), nullable=False, index=True),
        sa.Column('patient_id', UUID(as_uuid=True), nullable=False, index=True),
        sa.Column('budget_id', UUID(as_uuid=True), sa.ForeignKey(f'{SCHEMA_NAME}.treatment_budgets.id', ondelete='RESTRICT'), nullable=False, unique=True, index=True),
        sa.Column('total_amount', sa.Numeric(12, 2), nullable=False),
        sa.Column('number_of_installments', sa.Integer(), nullable=False),
        sa.Column('status', sa.String(20), nullable=False, server_default='ACTIVE'),  # ACTIVE, COMPLETED, CANCELLED
        sa.Column('pending_balance', sa.Numeric(12, 2), nullable=False),
        sa.Column('notes', sa.Text(), nullable=True),
        sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.Column('updated_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        schema=SCHEMA_NAME
    )

    # 3. installments (Cuotas individuales con fecha de vencimiento y estado)
    op.create_table(
        'installments',
        sa.Column('id', UUID(as_uuid=True), primary_key=True),
        sa.Column('plan_id', UUID(as_uuid=True), sa.ForeignKey(f'{SCHEMA_NAME}.installment_plans.id', ondelete='RESTRICT'), nullable=False, index=True),
        sa.Column('installment_number', sa.Integer(), nullable=False),
        sa.Column('amount', sa.Numeric(12, 2), nullable=False),
        sa.Column('due_date', sa.DateTime(timezone=True), nullable=False, index=True),
        sa.Column('paid_amount', sa.Numeric(12, 2), nullable=False, server_default='0.00'),
        sa.Column('pending_balance', sa.Numeric(12, 2), nullable=False),
        sa.Column('status', sa.String(20), nullable=False, server_default='PENDING'),  # PENDING, IN_PROCESS, PAID, OVERDUE, CANCELLED
        sa.Column('paid_at', sa.DateTime(timezone=True), nullable=True),
        sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.Column('updated_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.UniqueConstraint('plan_id', 'installment_number', name='uq_plan_installment_number'),
        schema=SCHEMA_NAME
    )

    # 4. payment_transactions (Ampliación con trazabilidad de cuota e idempotencia)
    op.alter_column('payment_transactions', 'status', type_=sa.String(30), existing_type=sa.String(20), schema=SCHEMA_NAME)
    op.alter_column('payment_transactions', 'amount', type_=sa.Numeric(12, 2), existing_type=sa.Float(), postgresql_using='amount::numeric(12, 2)', schema=SCHEMA_NAME)
    op.add_column('payment_transactions', sa.Column('installment_id', UUID(as_uuid=True), sa.ForeignKey(f'{SCHEMA_NAME}.installments.id', ondelete='SET NULL'), nullable=True), schema=SCHEMA_NAME)
    op.add_column('payment_transactions', sa.Column('payment_method_id', UUID(as_uuid=True), sa.ForeignKey(f'{SCHEMA_NAME}.patient_payment_methods.id', ondelete='SET NULL'), nullable=True), schema=SCHEMA_NAME)
    op.add_column('payment_transactions', sa.Column('provider', sa.String(30), server_default='CULQI', nullable=True), schema=SCHEMA_NAME)
    op.add_column('payment_transactions', sa.Column('external_reference', sa.String(150), nullable=True), schema=SCHEMA_NAME)
    op.add_column('payment_transactions', sa.Column('idempotency_key', sa.String(100), nullable=True), schema=SCHEMA_NAME)
    op.create_index('uq_payment_transactions_idempotency', 'payment_transactions', ['idempotency_key'], unique=True, postgresql_where=sa.text("idempotency_key IS NOT NULL"), schema=SCHEMA_NAME)
    # V5: Bloqueo estricto de concurrencia: Solo un intento activo en PROCESSING simultáneo por cuota
    op.create_index('uq_payment_transactions_active_processing', 'payment_transactions', ['installment_id'], unique=True, postgresql_where=sa.text("status = 'PROCESSING' AND installment_id IS NOT NULL"), schema=SCHEMA_NAME)

    # 5. patient_merchant_authorizations (Relación normalizada paciente-método-clínica/comercio receptor)
    op.create_table(
        'patient_merchant_authorizations',
        sa.Column('id', UUID(as_uuid=True), primary_key=True),
        sa.Column('patient_id', UUID(as_uuid=True), nullable=False, index=True),
        sa.Column('payment_method_id', UUID(as_uuid=True), sa.ForeignKey(f'{SCHEMA_NAME}.patient_payment_methods.id', ondelete='RESTRICT'), nullable=False, index=True),
        sa.Column('clinic_id', UUID(as_uuid=True), sa.ForeignKey(f'{SCHEMA_NAME}.clinics.id', ondelete='RESTRICT'), nullable=False, index=True),
        sa.Column('merchant_id', sa.String(100), nullable=True),
        sa.Column('provider_subaccount_id', sa.String(100), nullable=True),
        sa.Column('provider_authorization_ref', sa.String(150), nullable=True),
        sa.Column('consent_given', sa.Boolean(), nullable=False, server_default=sa.text('false')),
        sa.Column('consent_timestamp', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.Column('status', sa.String(20), nullable=False, server_default='PENDING'),  # AUTHORIZED, REVOKED, EXPIRED
        sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.Column('updated_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.Column('revoked_at', sa.DateTime(timezone=True), nullable=True),
        schema=SCHEMA_NAME
    )
    op.create_index(
        'uq_patient_merchant_auth_active',
        'patient_merchant_authorizations',
        ['patient_id', 'clinic_id', 'payment_method_id'],
        unique=True,
        postgresql_where=sa.text("status = 'AUTHORIZED'"),
        schema=SCHEMA_NAME
    )

    # 6. consumed_card_tokens (V8: Rastreo seguro de consumo de tokens efímeros mediante hash sin exponer credenciales)
    op.create_table(
        'consumed_card_tokens',
        sa.Column('id', UUID(as_uuid=True), primary_key=True),
        sa.Column('token_hash', sa.String(64), nullable=False, unique=True, index=True),
        sa.Column('patient_id', UUID(as_uuid=True), nullable=True, index=True),
        sa.Column('attempt_id', sa.String(100), nullable=False),
        sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        schema=SCHEMA_NAME
    )
    op.create_index(
        'uq_consumed_card_tokens_hash',
        'consumed_card_tokens',
        ['token_hash'],
        unique=True,
        schema=SCHEMA_NAME
    )


def downgrade():
    bind = op.get_bind()

    # Comprobación de seguridad activa: si existen planes de financiamiento, métodos o autorizaciones, abortar el downgrade
    # para impedir que una reversión accidental destruya deudas o historiales contables.
    has_auths = bind.execute(sa.text(
        f"SELECT 1 FROM information_schema.tables WHERE table_schema = '{SCHEMA_NAME}' AND table_name = 'patient_merchant_authorizations'"
    )).first() is not None

    if has_auths:
        auth_count = bind.execute(sa.text(f"SELECT COUNT(*) FROM {SCHEMA_NAME}.patient_merchant_authorizations")).scalar() or 0
        if auth_count > 0:
            raise RuntimeError(
                f"CRITICAL ABORT: Imposible ejecutar downgrade de {revision}. Existen {auth_count} autorizaciones multi-clínica en "
                f"{SCHEMA_NAME}.patient_merchant_authorizations. Protegiendo la trazabilidad contable."
            )

    has_plans = bind.execute(sa.text(
        f"SELECT 1 FROM information_schema.tables WHERE table_schema = '{SCHEMA_NAME}' AND table_name = 'installment_plans'"
    )).first() is not None

    if has_plans:
        plan_count = bind.execute(sa.text(f"SELECT COUNT(*) FROM {SCHEMA_NAME}.installment_plans")).scalar() or 0
        if plan_count > 0:
            raise RuntimeError(
                f"CRITICAL ABORT: Imposible ejecutar downgrade de {revision}. Existen {plan_count} planes de cuotas en "
                f"{SCHEMA_NAME}.installment_plans. El borrado de tablas financieras destruiría el historial de deuda clínica. "
                f"Realice un archivado o migración controlada antes de revertir."
            )

    has_methods = bind.execute(sa.text(
        f"SELECT 1 FROM information_schema.tables WHERE table_schema = '{SCHEMA_NAME}' AND table_name = 'patient_payment_methods'"
    )).first() is not None

    if has_methods:
        method_count = bind.execute(sa.text(f"SELECT COUNT(*) FROM {SCHEMA_NAME}.patient_payment_methods")).scalar() or 0
        if method_count > 0:
            raise RuntimeError(
                f"CRITICAL ABORT: Imposible ejecutar downgrade de {revision}. Existen {method_count} métodos de pago en "
                f"{SCHEMA_NAME}.patient_payment_methods. Protegiendo la trazabilidad contable."
            )

    # V9 (V8-A07): Comprobación de seguridad activa para consumed_card_tokens
    has_tokens = bind.execute(sa.text(
        f"SELECT 1 FROM information_schema.tables WHERE table_schema = '{SCHEMA_NAME}' AND table_name = 'consumed_card_tokens'"
    )).first() is not None

    if has_tokens:
        token_count = bind.execute(sa.text(f"SELECT COUNT(*) FROM {SCHEMA_NAME}.consumed_card_tokens")).scalar() or 0
        if token_count > 0:
            raise RuntimeError(
                f"CRITICAL ABORT: Imposible ejecutar downgrade de {revision}. Existen {token_count} registros de tokens consumidos en "
                f"{SCHEMA_NAME}.consumed_card_tokens. Protegiendo la trazabilidad de seguridad."
            )

    # Solo si las tablas están completamente vacías (ej. rollback de despliegue inmediato sin datos), se permite remover:
    # V9 (V8-A07): Reversión simétrica y limpia de consumed_card_tokens
    if has_tokens:
        op.drop_index('uq_consumed_card_tokens_hash', table_name='consumed_card_tokens', schema=SCHEMA_NAME)
        op.drop_table('consumed_card_tokens', schema=SCHEMA_NAME)

    op.drop_index('uq_patient_merchant_auth_active', table_name='patient_merchant_authorizations', schema=SCHEMA_NAME)
    op.drop_table('patient_merchant_authorizations', schema=SCHEMA_NAME)
    op.drop_index('uq_payment_transactions_active_processing', table_name='payment_transactions', schema=SCHEMA_NAME)
    op.drop_index('uq_payment_transactions_idempotency', table_name='payment_transactions', schema=SCHEMA_NAME)
    op.drop_column('payment_transactions', 'idempotency_key', schema=SCHEMA_NAME)
    op.drop_column('payment_transactions', 'external_reference', schema=SCHEMA_NAME)
    op.drop_column('payment_transactions', 'provider', schema=SCHEMA_NAME)
    op.drop_column('payment_transactions', 'payment_method_id', schema=SCHEMA_NAME)
    op.drop_column('payment_transactions', 'installment_id', schema=SCHEMA_NAME)
    op.alter_column('payment_transactions', 'amount', type_=sa.Float(), existing_type=sa.Numeric(12, 2), postgresql_using='amount::double precision', schema=SCHEMA_NAME)
    op.alter_column('payment_transactions', 'status', type_=sa.String(20), existing_type=sa.String(30), schema=SCHEMA_NAME)
    op.drop_table('installments', schema=SCHEMA_NAME)
    op.drop_table('installment_plans', schema=SCHEMA_NAME)
    op.drop_index('uq_patient_pm_active_type', table_name='patient_payment_methods', schema=SCHEMA_NAME)
    op.drop_table('patient_payment_methods', schema=SCHEMA_NAME)
