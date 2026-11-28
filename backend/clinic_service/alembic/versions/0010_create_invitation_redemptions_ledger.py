"""create invitation redemptions ledger for durable audit and idempotent rollback

Revision ID: 0010_invitation_redemptions
Revises: 0009_payments_and_finances
Create Date: 2026-10-28 12:00:00.000000

"""
import os
from alembic import op
import sqlalchemy as sa
from sqlalchemy.dialects.postgresql import UUID

# revision identifiers, used by Alembic.
revision = '0010_invitation_redemptions'
down_revision = '0009_payments_and_finances'
branch_labels = None
depends_on = None

SCHEMA_NAME = 'clinic_schema'


def upgrade():
    op.create_table(
        'invitation_redemptions',
        sa.Column('id', UUID(as_uuid=True), primary_key=True),
        sa.Column('operation_id', UUID(as_uuid=True), nullable=False, unique=True, index=True),
        sa.Column(
            'invitation_id',
            UUID(as_uuid=True),
            sa.ForeignKey(f'{SCHEMA_NAME}.clinic_invitations.id', ondelete='RESTRICT'),
            nullable=False,
            index=True,
        ),
        sa.Column(
            'clinic_id',
            UUID(as_uuid=True),
            sa.ForeignKey(f'{SCHEMA_NAME}.clinics.id', ondelete='RESTRICT'),
            nullable=False,
            index=True,
        ),
        sa.Column('patient_id', UUID(as_uuid=True), nullable=True, index=True),
        sa.Column('code_type', sa.String(20), nullable=False),
        sa.Column('invitation_code', sa.String(50), nullable=False, index=True),
        sa.Column('status', sa.String(30), server_default='REDEEMED', nullable=False, index=True),
        sa.Column('created_at', sa.DateTime(timezone=True), nullable=False),
        sa.Column('updated_at', sa.DateTime(timezone=True), nullable=False),
        sa.Column('compensated_at', sa.DateTime(timezone=True), nullable=True),
        sa.Column('compensation_reason', sa.Text(), nullable=True),
        sa.Column('reconciliation_notes', sa.Text(), nullable=True),
        sa.UniqueConstraint('operation_id', name='uq_invitation_redemptions_op_id'),
        schema=SCHEMA_NAME,
    )
    op.create_index(
        'idx_invitation_redemptions_patient_inv',
        'invitation_redemptions',
        ['patient_id', 'invitation_id'],
        schema=SCHEMA_NAME,
    )

    # Índice único parcial: Asegura que una invitación INDIVIDUAL solo pueda tener un canje exitoso (REDEEMED),
    # protegiendo contra doble consumo incluso ante peticiones concurrentes con diferente operation_id
    op.create_index(
        'uq_invitation_redemptions_individual_consumed',
        'invitation_redemptions',
        ['invitation_id'],
        unique=True,
        postgresql_where=sa.text("code_type = 'INDIVIDUAL' AND status = 'REDEEMED'"),
        schema=SCHEMA_NAME,
    )

    # Trigger de inmutabilidad del libro mayor de auditoría:
    # 1. Prohíbe terminantemente DELETE sobre registros de redención.
    # 2. Impide alteración de columnas de identidad y auditoría (id, operation_id, invitation_id, etc.).
    op.execute(sa.text(f"""
        CREATE OR REPLACE FUNCTION {SCHEMA_NAME}.fn_prevent_invitation_redemptions_tamper()
        RETURNS TRIGGER AS $$
        BEGIN
            IF TG_OP = 'DELETE' THEN
                RAISE EXCEPTION 'CRITICAL SECURITY: invitation_redemptions is an immutable audit ledger. DELETE operations are strictly forbidden.';
            END IF;
            IF TG_OP = 'UPDATE' THEN
                IF NEW.id <> OLD.id 
                   OR NEW.operation_id <> OLD.operation_id 
                   OR NEW.invitation_id <> OLD.invitation_id 
                   OR NEW.clinic_id <> OLD.clinic_id 
                   OR NEW.patient_id IS DISTINCT FROM OLD.patient_id 
                   OR NEW.code_type <> OLD.code_type 
                   OR NEW.invitation_code <> OLD.invitation_code 
                   OR NEW.created_at <> OLD.created_at THEN
                    RAISE EXCEPTION 'CRITICAL SECURITY: Core audit fields of invitation_redemptions cannot be modified once written.';
                END IF;
            END IF;
            RETURN NEW;
        END;
        $$ LANGUAGE plpgsql;
    """))

    op.execute(sa.text(f"""
        CREATE TRIGGER trg_invitation_redemptions_immutable
        BEFORE UPDATE OR DELETE ON {SCHEMA_NAME}.invitation_redemptions
        FOR EACH ROW
        EXECUTE FUNCTION {SCHEMA_NAME}.fn_prevent_invitation_redemptions_tamper();
    """))


def downgrade():
    bind = op.get_bind()

    # Comprobación de seguridad incondicional: abortar downgrade si existen registros de auditoría.
    # El libro mayor es permanente e inmutable. No se admite ningún parámetro de elusión destructiva.
    has_table = bind.execute(sa.text(
        f"SELECT 1 FROM information_schema.tables WHERE table_schema = '{SCHEMA_NAME}' AND table_name = 'invitation_redemptions'"
    )).first() is not None

    if has_table:
        redemption_count = bind.execute(sa.text(f"SELECT COUNT(*) FROM {SCHEMA_NAME}.invitation_redemptions")).scalar() or 0
        if redemption_count > 0:
            raise RuntimeError(
                f"CRITICAL ABORT: Imposible ejecutar downgrade de {revision}. Existen {redemption_count} registros en "
                f"{SCHEMA_NAME}.invitation_redemptions. El libro mayor de auditoría es estrictamente inmutable y no puede eliminarse si contiene datos."
            )

    op.execute(sa.text(f"DROP TRIGGER IF EXISTS trg_invitation_redemptions_immutable ON {SCHEMA_NAME}.invitation_redemptions;"))
    op.execute(sa.text(f"DROP FUNCTION IF EXISTS {SCHEMA_NAME}.fn_prevent_invitation_redemptions_tamper();"))
    op.drop_index('uq_invitation_redemptions_individual_consumed', table_name='invitation_redemptions', schema=SCHEMA_NAME)
    op.drop_index('idx_invitation_redemptions_patient_inv', table_name='invitation_redemptions', schema=SCHEMA_NAME)
    op.drop_table('invitation_redemptions', schema=SCHEMA_NAME)
