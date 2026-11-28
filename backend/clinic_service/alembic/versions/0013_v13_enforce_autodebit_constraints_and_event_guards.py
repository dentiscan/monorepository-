"""v13 enforce autodebit constraints and event guards

Revision ID: 0013_v13_autodebit_and_events
Revises: 0012_v12_mandates_and_plans
Create Date: 2026-10-31 23:55:00.000000

"""
from alembic import op
import sqlalchemy as sa

# revision identifiers, used by Alembic.
revision = '0013_v13_autodebit_and_events'
down_revision = '0012_v12_mandates_and_plans'
branch_labels = None
depends_on = None

SCHEMA_NAME = 'clinic_schema'


def upgrade():
    # 1. Restricción CHECK condicional en clinic_schema.installment_plans (V12-A03 / DB-01)
    # Impide que cualquier plan en modalidad AUTO_DEBIT se persista sin payment_method_id o authorization_id
    op.create_check_constraint(
        'ck_installment_plans_autodebit_fks_required',
        'installment_plans',
        "charge_mode <> 'AUTO_DEBIT' OR (payment_method_id IS NOT NULL AND authorization_id IS NOT NULL)",
        schema=SCHEMA_NAME
    )

    # 2. Trigger y función para garantizar bitácora append-only estricta (V12-M05 / CONS-03)
    # Bloquea UPDATE y DELETE a nivel de base de datos sobre patient_merchant_authorization_events
    op.execute(sa.text(f"""
    CREATE OR REPLACE FUNCTION {SCHEMA_NAME}.prevent_patient_authorization_events_mutation()
    RETURNS TRIGGER AS $$
    BEGIN
        RAISE EXCEPTION 'CRITICAL SECURITY: patient_merchant_authorization_events is strictly append-only. UPDATE and DELETE are prohibited.';
    END;
    $$ LANGUAGE plpgsql;
    """))

    op.execute(sa.text(f"""
    CREATE TRIGGER trg_pmae_prevent_mutation
    BEFORE UPDATE OR DELETE ON {SCHEMA_NAME}.patient_merchant_authorization_events
    FOR EACH ROW
    EXECUTE FUNCTION {SCHEMA_NAME}.prevent_patient_authorization_events_mutation();
    """))


def downgrade():
    # Revertir trigger y función
    op.execute(sa.text(f"""
    DROP TRIGGER IF EXISTS trg_pmae_prevent_mutation ON {SCHEMA_NAME}.patient_merchant_authorization_events;
    """))
    op.execute(sa.text(f"""
    DROP FUNCTION IF EXISTS {SCHEMA_NAME}.prevent_patient_authorization_events_mutation();
    """))

    # Revertir restricción CHECK
    op.drop_constraint(
        'ck_installment_plans_autodebit_fks_required',
        'installment_plans',
        schema=SCHEMA_NAME,
        type_='check'
    )

