"""
Validador oficial de Migración Alembic 0011 en Base Limpia y Desechable (QA Aislado)
Comprueba:
1. Creación efectiva de la cadena 0001 -> 0011 mediante Alembic directamente.
2. Comprobación de tipos monetarios NUMERIC(12, 2).
3. Comprobación de Foreign Keys y comportamiento ON DELETE RESTRICT.
4. Comprobación de índice único parcial (máximo 1 tarjeta activa y 1 Yape activo).
5. Compatibilidad referencial con clinics y treatment_budgets.
"""
from tests.qa_env import build_qa_db_url

import os
import sys
import uuid
from decimal import Decimal
from datetime import datetime, timezone, timedelta
import psycopg2
from psycopg2.extensions import ISOLATION_LEVEL_AUTOCOMMIT
import pytest
from alembic.config import Config
from alembic import command

# Cerrojo de seguridad QA
TEST_ENV = os.environ.get("DENTISCAN_TEST_ENV")
if TEST_ENV != "isolated_qa":
    pytest.exit("CRITICAL SECURITY BLOCK: 'DENTISCAN_TEST_ENV' must be 'isolated_qa'", returncode=1)

ADMIN_URL = build_qa_db_url("postgres")
DISPOSABLE_DB = "dentiscan_disposable_clean_qa"
DISPOSABLE_URL = build_qa_db_url(DISPOSABLE_DB)
DISPOSABLE_SQLALCHEMY_URL = build_qa_db_url(DISPOSABLE_DB, driver="postgresql+psycopg2")


@pytest.fixture(scope="module")
def setup_disposable_db():
    # 1. Crear base desechable limpia en contenedor de test (puerto 5433)
    conn = psycopg2.connect(ADMIN_URL)
    conn.set_isolation_level(ISOLATION_LEVEL_AUTOCOMMIT)
    cur = conn.cursor()
    
    # Terminar conexiones previas si existieran
    cur.execute(f"""
        SELECT pg_terminate_backend(pg_stat_activity.pid)
        FROM pg_stat_activity
        WHERE pg_stat_activity.datname = '{DISPOSABLE_DB}'
          AND pid <> pg_backend_pid();
    """)
    cur.execute(f"DROP DATABASE IF EXISTS {DISPOSABLE_DB};")
    cur.execute(f"CREATE DATABASE {DISPOSABLE_DB} OWNER dentiscan_test_admin;")
    cur.close()
    conn.close()

    # 2. Conectar a la base limpia y crear esquema clinic_schema
    db_conn = psycopg2.connect(DISPOSABLE_URL)
    db_conn.set_isolation_level(ISOLATION_LEVEL_AUTOCOMMIT)
    db_cur = db_conn.cursor()
    db_cur.execute("CREATE SCHEMA IF NOT EXISTS clinic_schema AUTHORIZATION dentiscan_test_admin;")
    db_cur.close()
    db_conn.close()

    # 3. Ejecutar Alembic desde código oficial apuntando al directorio backend/clinic_service
    project_root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    clinic_service_dir = os.path.join(project_root, "backend", "clinic_service")
    alembic_ini_path = os.path.join(clinic_service_dir, "alembic.ini")

    alembic_cfg = Config(alembic_ini_path)
    alembic_cfg.set_main_option("script_location", os.path.join(clinic_service_dir, "alembic"))
    alembic_cfg.set_main_option("sqlalchemy.url", DISPOSABLE_SQLALCHEMY_URL)
    os.environ["DATABASE_URL"] = DISPOSABLE_SQLALCHEMY_URL

    # Ejecutar migración completa 0001 -> 0011
    command.upgrade(alembic_cfg, "head")

    yield DISPOSABLE_URL

    # Teardown de la base desechable
    cleanup_conn = psycopg2.connect(ADMIN_URL)
    cleanup_conn.set_isolation_level(ISOLATION_LEVEL_AUTOCOMMIT)
    cleanup_cur = cleanup_conn.cursor()
    cleanup_cur.execute(f"""
        SELECT pg_terminate_backend(pg_stat_activity.pid)
        FROM pg_stat_activity
        WHERE pg_stat_activity.datname = '{DISPOSABLE_DB}'
          AND pid <> pg_backend_pid();
    """)
    cleanup_cur.execute(f"DROP DATABASE IF EXISTS {DISPOSABLE_DB};")
    cleanup_cur.close()
    cleanup_conn.close()


def test_01_alembic_reaches_head_cleanly(setup_disposable_db):
    """Verifica que Alembic ejecutó todas las migraciones hasta 0011 en la base limpia"""
    conn = psycopg2.connect(setup_disposable_db)
    cur = conn.cursor()
    cur.execute("SELECT version_num FROM clinic_schema.alembic_version;")
    versions = [row[0] for row in cur.fetchall()]
    assert "0011_patient_financials" in versions
    cur.close()
    conn.close()


def test_02_numeric_monetary_types_and_schema_columns(setup_disposable_db):
    """Verifica que las tablas financieras usan NUMERIC(12, 2) y no FLOAT"""
    conn = psycopg2.connect(setup_disposable_db)
    cur = conn.cursor()

    # Verificar installment_plans
    cur.execute("""
        SELECT column_name, data_type, numeric_precision, numeric_scale
        FROM information_schema.columns
        WHERE table_schema = 'clinic_schema' 
          AND table_name = 'installment_plans'
          AND column_name IN ('total_amount', 'pending_balance');
    """)
    rows = cur.fetchall()
    assert len(rows) == 2
    for col_name, data_type, precision, scale in rows:
        assert data_type == 'numeric', f"{col_name} debe ser numeric, fue {data_type}"
        assert precision == 12
        assert scale == 2

    # Verificar installments
    cur.execute("""
        SELECT column_name, data_type, numeric_precision, numeric_scale
        FROM information_schema.columns
        WHERE table_schema = 'clinic_schema' 
          AND table_name = 'installments'
          AND column_name IN ('amount', 'paid_amount', 'pending_balance');
    """)
    rows = cur.fetchall()
    assert len(rows) == 3
    for col_name, data_type, precision, scale in rows:
        assert data_type == 'numeric', f"{col_name} debe ser numeric, fue {data_type}"
        assert precision == 12
        assert scale == 2

    cur.close()
    conn.close()


def test_03_foreign_keys_and_on_delete_restrict(setup_disposable_db):
    """Verifica que las claves foráneas tienen regla RESTRICT para impedir borrado accidental de deuda"""
    conn = psycopg2.connect(setup_disposable_db)
    cur = conn.cursor()

    # Comprobar confdeltype ('r' = RESTRICT, 'a' = NO ACTION, 'c' = CASCADE)
    cur.execute("""
        SELECT
            tc.table_name, kcu.column_name,
            ccu.table_name AS foreign_table_name,
            rc.delete_rule
        FROM information_schema.table_constraints AS tc
        JOIN information_schema.key_column_usage AS kcu
            ON tc.constraint_name = kcu.constraint_name
            AND tc.table_schema = kcu.table_schema
        JOIN information_schema.referential_constraints AS rc
            ON tc.constraint_name = rc.constraint_name
        JOIN information_schema.constraint_column_usage AS ccu
            ON rc.unique_constraint_name = ccu.constraint_name
            AND rc.constraint_schema = ccu.constraint_schema
        WHERE tc.table_schema = 'clinic_schema'
          AND tc.table_name IN ('installment_plans', 'installments')
          AND tc.constraint_type = 'FOREIGN KEY';
    """)
    fk_rows = cur.fetchall()
    # Mapeo de reglas
    fk_dict = {(r[0], r[1]): (r[2], r[3]) for r in fk_rows}

    # installment_plans.clinic_id -> clinics (RESTRICT o NO ACTION)
    assert ("installment_plans", "clinic_id") in fk_dict
    assert fk_dict[("installment_plans", "clinic_id")][1] == "RESTRICT"

    # installment_plans.budget_id -> treatment_budgets (RESTRICT o NO ACTION)
    assert ("installment_plans", "budget_id") in fk_dict
    assert fk_dict[("installment_plans", "budget_id")][1] == "RESTRICT"

    # installments.plan_id -> installment_plans (RESTRICT o NO ACTION)
    assert ("installments", "plan_id") in fk_dict
    assert fk_dict[("installments", "plan_id")][1] == "RESTRICT"

    cur.close()
    conn.close()


def test_04_referential_integrity_prevents_cascading_debt_destruction(setup_disposable_db):
    """Prueba activa: Intentar borrar una clínica o presupuesto con cuotas arroja error ForeignKeyViolation"""
    conn = psycopg2.connect(setup_disposable_db)
    cur = conn.cursor()

    clinic_id = str(uuid.uuid4())
    prof_id = str(uuid.uuid4())
    patient_id = str(uuid.uuid4())
    budget_id = str(uuid.uuid4())
    plan_id = str(uuid.uuid4())
    inst_id = str(uuid.uuid4())

    # 1. Crear clínica
    cur.execute("""
        INSERT INTO clinic_schema.clinics (id, professional_id, name, address, latitude, longitude, is_active, created_at, updated_at)
        VALUES (%s, %s, 'Clínica Dental San Isidro', 'Av. Arequipa 1234', -12.09, -77.03, TRUE, NOW(), NOW());
    """, (clinic_id, prof_id))

    # 2. Crear presupuesto en treatment_budgets
    cur.execute("""
        INSERT INTO clinic_schema.treatment_budgets (id, clinic_id, patient_id, title, subtotal, total_amount, currency, status, created_at, updated_at)
        VALUES (%s, %s, %s, 'Tratamiento Ortodoncia', 3000.00, 3000.00, 'PEN', 'APPROVED', NOW(), NOW());
    """, (budget_id, clinic_id, patient_id))

    # 3. Crear plan de cuotas y cuota
    cur.execute("""
        INSERT INTO clinic_schema.installment_plans (id, clinic_id, patient_id, budget_id, total_amount, number_of_installments, status, pending_balance, created_at, updated_at)
        VALUES (%s, %s, %s, %s, 3000.00, 3, 'ACTIVE', 3000.00, NOW(), NOW());
    """, (plan_id, clinic_id, patient_id, budget_id))

    cur.execute("""
        INSERT INTO clinic_schema.installments (id, plan_id, installment_number, amount, due_date, paid_amount, pending_balance, status, created_at, updated_at)
        VALUES (%s, %s, 1, 1000.00, NOW() + interval '30 days', 0.00, 1000.00, 'PENDING', NOW(), NOW());
    """, (inst_id, plan_id))

    conn.commit()

    # 4. Intentar eliminar la clínica: DEBE FALLAR por RESTRICT
    with pytest.raises(psycopg2.errors.ForeignKeyViolation):
        cur.execute("DELETE FROM clinic_schema.clinics WHERE id = %s;", (clinic_id,))
    conn.rollback()

    # 5. Intentar eliminar el presupuesto: DEBE FALLAR por RESTRICT
    with pytest.raises(psycopg2.errors.ForeignKeyViolation):
        cur.execute("DELETE FROM clinic_schema.treatment_budgets WHERE id = %s;", (budget_id,))
    conn.rollback()

    cur.close()
    conn.close()


def test_05_partial_unique_index_limits_active_methods(setup_disposable_db):
    """Verifica que el índice único parcial impide duplicados activos pero permite métodos revocados"""
    conn = psycopg2.connect(setup_disposable_db)
    cur = conn.cursor()

    user_id = str(uuid.uuid4())
    m1_id = str(uuid.uuid4())
    m2_id = str(uuid.uuid4())

    # Registrar primera tarjeta activa
    cur.execute("""
        INSERT INTO clinic_schema.patient_payment_methods (
            id, user_id, type, provider, provider_token, brand, last_four, status, created_at, updated_at
        ) VALUES (%s, %s, 'CARD', 'CULQI', 'crd_test_1', 'VISA', '4242', 'ACTIVE', NOW(), NOW());
    """, (m1_id, user_id))
    conn.commit()

    # Intentar registrar segunda tarjeta activa -> DEBE FALLAR con UniqueViolation
    with pytest.raises(psycopg2.errors.UniqueViolation):
        cur.execute("""
            INSERT INTO clinic_schema.patient_payment_methods (
                id, user_id, type, provider, provider_token, brand, last_four, status, created_at, updated_at
            ) VALUES (%s, %s, 'CARD', 'CULQI', 'crd_test_2', 'MASTERCARD', '5555', 'ACTIVE', NOW(), NOW());
        """, (m2_id, user_id))
    conn.rollback()

    # Revocar la primera tarjeta
    cur.execute("""
        UPDATE clinic_schema.patient_payment_methods
        SET status = 'REVOKED', revoked_at = NOW()
        WHERE id = %s;
    """, (m1_id,))
    conn.commit()

    # Ahora sí debe permitir registrar la nueva tarjeta activa
    cur.execute("""
        INSERT INTO clinic_schema.patient_payment_methods (
            id, user_id, type, provider, provider_token, brand, last_four, status, created_at, updated_at
        ) VALUES (%s, %s, 'CARD', 'CULQI', 'crd_test_2', 'MASTERCARD', '5555', 'ACTIVE', NOW(), NOW());
    """, (m2_id, user_id))
    conn.commit()

    cur.close()
    conn.close()


def test_06_non_destructive_downgrade_prevents_data_loss(setup_disposable_db):
    """Verifica que alembic downgrade aborta y lanza error si existen métodos o planes registrados"""
    project_root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    clinic_service_dir = os.path.join(project_root, "backend", "clinic_service")
    alembic_ini_path = os.path.join(clinic_service_dir, "alembic.ini")

    alembic_cfg = Config(alembic_ini_path)
    alembic_cfg.set_main_option("script_location", os.path.join(clinic_service_dir, "alembic"))
    alembic_cfg.set_main_option("sqlalchemy.url", setup_disposable_db)
    os.environ["DATABASE_URL"] = setup_disposable_db

    # Al existir datos (creados en tests previos), intentar downgrade DEBE ABORTAR
    with pytest.raises(Exception) as exc_info:
        command.downgrade(alembic_cfg, "-1")

    # Verificar que el mensaje contiene la protección de aborto crítico
    assert "CRITICAL ABORT" in str(exc_info.value) or "Existen" in str(exc_info.value)

    # Verificar que las tablas siguen existiendo y no fueron eliminadas
    conn = psycopg2.connect(setup_disposable_db)
    cur = conn.cursor()
    cur.execute("""
        SELECT table_name FROM information_schema.tables 
        WHERE table_schema = 'clinic_schema' 
          AND table_name IN ('installment_plans', 'installments', 'patient_payment_methods');
    """)
    tables = [r[0] for r in cur.fetchall()]
    assert "installment_plans" in tables
    assert "installments" in tables
    assert "patient_payment_methods" in tables
    cur.close()
    conn.close()
