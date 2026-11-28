"""
Setup relational tables for Patient Payment Methods and Installments in dentiscan_test_db (QA only).
Strictly isolated to QA database (port 5433).
"""
import os
import sys

from tests.qa_safety_guard import (
    verify_environment_flag,
    get_test_db_connection,
    QA_DB_NAME,
    QA_DB_PORT
)

def setup_qa_financial_schema():
    verify_environment_flag()
    print(f"Applying QA financial relational schema to {QA_DB_NAME} on port {QA_DB_PORT}...")
    conn = get_test_db_connection()
    cur = conn.cursor()

    # 1. clinic_schema.patient_payment_methods
    cur.execute("""
    CREATE TABLE IF NOT EXISTS clinic_schema.patient_payment_methods (
        id UUID PRIMARY KEY,
        user_id UUID NOT NULL,
        patient_id UUID,
        type VARCHAR(20) NOT NULL,
        provider VARCHAR(30) NOT NULL DEFAULT 'CULQI',
        provider_token VARCHAR(150),
        brand VARCHAR(30),
        last_four VARCHAR(4),
        holder_name VARCHAR(150),
        exp_month VARCHAR(2),
        exp_year VARCHAR(4),
        phone_number VARCHAR(20),
        yape_subtype VARCHAR(30) DEFAULT 'Autopago',
        status VARCHAR(20) NOT NULL DEFAULT 'ACTIVE',
        created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW(),
        updated_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW(),
        revoked_at TIMESTAMP WITH TIME ZONE
    );
    CREATE INDEX IF NOT EXISTS idx_patient_pm_user_id ON clinic_schema.patient_payment_methods (user_id);
    CREATE UNIQUE INDEX IF NOT EXISTS uq_patient_pm_active_type ON clinic_schema.patient_payment_methods (user_id, type) WHERE status = 'ACTIVE';
    """)

    # 2. clinic_schema.installment_plans
    cur.execute("""
    CREATE TABLE IF NOT EXISTS clinic_schema.installment_plans (
        id UUID PRIMARY KEY,
        clinic_id UUID NOT NULL REFERENCES clinic_schema.clinics(id) ON DELETE CASCADE,
        patient_id UUID NOT NULL,
        budget_id UUID NOT NULL UNIQUE REFERENCES clinic_schema.treatment_budgets(id) ON DELETE CASCADE,
        total_amount FLOAT NOT NULL,
        number_of_installments INTEGER NOT NULL,
        status VARCHAR(20) NOT NULL DEFAULT 'ACTIVE',
        pending_balance FLOAT NOT NULL,
        notes TEXT,
        created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW(),
        updated_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW()
    );
    CREATE INDEX IF NOT EXISTS idx_installment_plans_patient ON clinic_schema.installment_plans (patient_id);
    CREATE INDEX IF NOT EXISTS idx_installment_plans_clinic ON clinic_schema.installment_plans (clinic_id);
    """)

    # 3. clinic_schema.installments
    cur.execute("""
    CREATE TABLE IF NOT EXISTS clinic_schema.installments (
        id UUID PRIMARY KEY,
        plan_id UUID NOT NULL REFERENCES clinic_schema.installment_plans(id) ON DELETE CASCADE,
        installment_number INTEGER NOT NULL,
        amount FLOAT NOT NULL,
        due_date TIMESTAMP WITH TIME ZONE NOT NULL,
        paid_amount FLOAT NOT NULL DEFAULT 0.0,
        pending_balance FLOAT NOT NULL,
        status VARCHAR(20) NOT NULL DEFAULT 'PENDING',
        paid_at TIMESTAMP WITH TIME ZONE,
        created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW(),
        updated_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW(),
        CONSTRAINT uq_plan_installment_number UNIQUE (plan_id, installment_number)
    );
    CREATE INDEX IF NOT EXISTS idx_installments_plan ON clinic_schema.installments (plan_id);
    CREATE INDEX IF NOT EXISTS idx_installments_due_date ON clinic_schema.installments (due_date);
    CREATE INDEX IF NOT EXISTS idx_installments_status ON clinic_schema.installments (status);
    """)

    # 4. clinic_schema.payment_transactions integration columns
    cur.execute("""
    ALTER TABLE clinic_schema.payment_transactions 
    ADD COLUMN IF NOT EXISTS installment_id UUID REFERENCES clinic_schema.installments(id) ON DELETE SET NULL,
    ADD COLUMN IF NOT EXISTS payment_method_id UUID REFERENCES clinic_schema.patient_payment_methods(id) ON DELETE SET NULL,
    ADD COLUMN IF NOT EXISTS provider VARCHAR(30) DEFAULT 'CULQI',
    ADD COLUMN IF NOT EXISTS external_reference VARCHAR(150),
    ADD COLUMN IF NOT EXISTS idempotency_key VARCHAR(100);

    CREATE UNIQUE INDEX IF NOT EXISTS uq_payment_transactions_idempotency 
    ON clinic_schema.payment_transactions (idempotency_key) 
    WHERE idempotency_key IS NOT NULL;
    """)

    conn.commit()
    print("SUCCESS: Relational financial tables created in dentiscan_test_db.")
    cur.close()
    conn.close()

if __name__ == "__main__":
    setup_qa_financial_schema()

