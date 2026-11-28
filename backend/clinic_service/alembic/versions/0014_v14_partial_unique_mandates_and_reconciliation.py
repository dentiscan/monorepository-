"""v14 partial unique mandates and reconciliation

Revision ID: 0014_v14_partial_unique_mandates
Revises: 0013_v13_autodebit_and_events
Create Date: 2026-11-01 01:05:00.000000

"""
from alembic import op
import sqlalchemy as sa

# revision identifiers, used by Alembic.
revision = '0014_v14_partial_unique_mandates'
down_revision = '0013_v13_autodebit_and_events'
branch_labels = None
depends_on = None

SCHEMA_NAME = 'clinic_schema'


def upgrade():
    # 1. Eliminar restricción de unicidad estricta en patient_merchant_authorizations (V13-C01 / CONS-14-01)
    # La restricción previa impedía crear un nuevo mandato tras revocar el anterior para la misma terna.
    op.execute(sa.text(f"""
    ALTER TABLE {SCHEMA_NAME}.patient_merchant_authorizations
    DROP CONSTRAINT IF EXISTS uq_patient_merchant_auth_active;
    """))

    # 2. Crear índice de unicidad parcial únicamente para mandatos ACTIVOS o PENDIENTES
    # Permite conservar el historial de mandatos terminalmente revocados sin duplicados activos simultáneos.
    op.execute(sa.text(f"""
    CREATE UNIQUE INDEX IF NOT EXISTS uq_patient_merchant_auth_active
    ON {SCHEMA_NAME}.patient_merchant_authorizations (patient_id, clinic_id, payment_method_id)
    WHERE status IN ('PENDING', 'AUTHORIZED', 'ACTIVE') AND revoked_at IS NULL;
    """))


def downgrade():
    # 1. Eliminar índice de unicidad parcial
    op.execute(sa.text(f"""
    DROP INDEX IF EXISTS {SCHEMA_NAME}.uq_patient_merchant_auth_active;
    """))

    # 2. Restaurar restricción de unicidad global (si no hay colisiones en los datos)
    op.execute(sa.text(f"""
    ALTER TABLE {SCHEMA_NAME}.patient_merchant_authorizations
    ADD CONSTRAINT uq_patient_merchant_auth_active UNIQUE (patient_id, clinic_id, payment_method_id);
    """))

