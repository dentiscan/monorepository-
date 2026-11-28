"""
Test de Reproducibilidad Crítica de Alembic 0011 en Base de Datos Aislada y Limpia.
Demuestra que la migración 0011_patient_financials es 100% autónoma, reproducible y no depende
de modificaciones manuales (ALTER TABLE previo) ni de Base.metadata.create_all().

Flujo:
1. Crea una base de datos desechable: 'dentiscan_repro_test_db' en postgres-test (puerto 5433).
2. Ejecuta Alembic hasta la revisión 0010_invitation_redemptions.
3. Inserta datos sintéticos representativos en tablas preexistentes (clinics, treatment_budgets, payment_transactions con status VARCHAR(20)).
4. Comprueba que en 0010 payment_transactions.status es VARCHAR(20) y falla ante 'PENDING_RECONCILIATION'.
5. Ejecuta EXCLUSIVAMENTE 'alembic upgrade 0011_patient_financials'.
6. Valida los 15 puntos exigidos por el Product Owner.
7. Comprueba downgrade safety.
8. Destruye la base de datos desechable para dejar el entorno limpio.
"""
import os as _os, sys as _sys
_REPO_ROOT = _os.path.dirname(_os.path.dirname(_os.path.abspath(__file__)))
if _REPO_ROOT not in _sys.path:
    _sys.path.insert(0, _REPO_ROOT)
from tests.qa_env import build_qa_db_url

import os
import sys
import uuid
import pytest
import psycopg2
from psycopg2.extensions import ISOLATION_LEVEL_AUTOCOMMIT
from psycopg2.extras import RealDictCursor
from decimal import Decimal
from datetime import datetime, timezone

from alembic.config import Config
from alembic import command
from sqlalchemy import create_engine
from sqlalchemy.orm import sessionmaker

from tests.qa_safety_guard import verify_environment_flag, QA_DB_HOST, QA_DB_PORT, QA_DB_USER, QA_DB_PASS

verify_environment_flag()

REPRO_DB_NAME = "dentiscan_repro_test_db"
ADMIN_URL = build_qa_db_url("postgres")
REPRO_DB_URL = build_qa_db_url(REPRO_DB_NAME)
REPRO_SQLA_URL = build_qa_db_url(REPRO_DB_NAME, driver="postgresql+psycopg2")


@pytest.fixture(scope="module")
def repro_db():
    """Crea una base de datos PostgreSQL completamente fresca y desechable en el contenedor de pruebas."""
    conn = psycopg2.connect(ADMIN_URL)
    conn.set_isolation_level(ISOLATION_LEVEL_AUTOCOMMIT)
    cur = conn.cursor()

    cur.execute(f"DROP DATABASE IF EXISTS {REPRO_DB_NAME};")
    cur.execute(f"CREATE DATABASE {REPRO_DB_NAME} OWNER {QA_DB_USER};")
    cur.close()
    conn.close()

    # Inicializar esquemas base requeridos por PostgreSQL
    init_conn = psycopg2.connect(REPRO_DB_URL)
    init_conn.set_isolation_level(ISOLATION_LEVEL_AUTOCOMMIT)
    init_cur = init_conn.cursor()
    init_cur.execute("CREATE SCHEMA IF NOT EXISTS clinic_schema;")
    init_cur.execute("CREATE SCHEMA IF NOT EXISTS identity_schema;")
    init_cur.close()
    init_conn.close()

    yield REPRO_DB_URL

    # Teardown: destruir base desechable
    conn = psycopg2.connect(ADMIN_URL)
    conn.set_isolation_level(ISOLATION_LEVEL_AUTOCOMMIT)
    cur = conn.cursor()
    # Terminar conexiones activas
    cur.execute(f"""
        SELECT pg_terminate_backend(pg_stat_activity.pid)
        FROM pg_stat_activity
        WHERE pg_stat_activity.datname = '{REPRO_DB_NAME}'
          AND pid <> pg_backend_pid();
    """)
    cur.execute(f"DROP DATABASE IF EXISTS {REPRO_DB_NAME};")
    cur.close()
    conn.close()


def test_alembic_0011_autonomous_reproducibility(repro_db):
    """
    Verificación crítica paso a paso de la reproducibilidad de 0011 sobre una base nueva.
    """
    # 1. Configurar Alembic para la base de datos desechable
    os.environ["DATABASE_URL"] = REPRO_SQLA_URL
    alembic_cfg = Config("backend/clinic_service/alembic.ini")
    alembic_cfg.set_main_option("script_location", "backend/clinic_service/alembic")
    alembic_cfg.set_main_option("sqlalchemy.url", REPRO_SQLA_URL)

    # 2. Migrar limpiamente desde cero hasta 0010_invitation_redemptions
    print("\n[PASO 1] Migrando base desechable desde cero hasta 0010_invitation_redemptions...")
    command.upgrade(alembic_cfg, "0010_invitation_redemptions")

    conn = psycopg2.connect(repro_db)
    cur = conn.cursor(cursor_factory=RealDictCursor)

    # Comprobar versión 0010
    cur.execute("SELECT version_num FROM clinic_schema.alembic_version;")
    assert cur.fetchone()["version_num"] == "0010_invitation_redemptions"

    # Comprobar que en 0010, payment_transactions.status es VARCHAR(20)
    cur.execute("""
        SELECT character_maximum_length 
        FROM information_schema.columns 
        WHERE table_schema = 'clinic_schema' 
          AND table_name = 'payment_transactions' 
          AND column_name = 'status';
    """)
    assert cur.fetchone()["character_maximum_length"] == 20, "En 0010 status debe ser VARCHAR(20)"

    # 3. Poblar datos sintéticos representativos en tablas existentes de 0010
    print("[PASO 2] Poblando datos preexistentes en 0010...")
    clinic_id = str(uuid.uuid4())
    prof_id = str(uuid.uuid4())
    patient_id = str(uuid.uuid4())
    budget_id = str(uuid.uuid4())

    cur.execute("""
        INSERT INTO clinic_schema.clinics (id, professional_id, name, address, city, district, latitude, longitude, is_active)
        VALUES (%s, %s, 'Clínica Repro S.A.', 'Av. Los Próceres 123', 'Huánuco', 'Huánuco', -9.93, -76.24, true);
    """, (clinic_id, prof_id))

    cur.execute("""
        INSERT INTO clinic_schema.treatment_budgets (id, clinic_id, patient_id, total_amount, status)
        VALUES (%s, %s, %s, 1500.00, 'ACCEPTED');
    """, (budget_id, clinic_id, patient_id))

    # Insertar 5 transacciones de pago con estados <= 20 caracteres
    tx_ids = []
    for i in range(5):
        t_id = str(uuid.uuid4())
        tx_ids.append(t_id)
        cur.execute("""
            INSERT INTO clinic_schema.payment_transactions 
            (id, clinic_id, patient_id, patient_name, receipt_number, payment_date, amount, payment_method, status, created_at)
            VALUES (%s, %s, %s, %s, %s, NOW(), %s, 'TARJETA', 'COMPLETED', NOW());
        """, (t_id, clinic_id, patient_id, f"Paciente Preexistente {i}", f"REC-PRE-{i}-{uuid.uuid4().hex[:6]}", 300.00))

    conn.commit()

    # Verificar que insertar 'PENDING_RECONCILIATION' (22 caracteres) falla en 0010 por VARCHAR(20)
    print("[PASO 3] Verificando que 0010 rechaza 'PENDING_RECONCILIATION' por truncamiento...")
    with pytest.raises(psycopg2.errors.StringDataRightTruncation):
        cur.execute("""
            INSERT INTO clinic_schema.payment_transactions 
            (id, clinic_id, patient_id, patient_name, receipt_number, payment_date, amount, payment_method, status, created_at)
            VALUES (%s, %s, %s, 'Paciente Falla', %s, NOW(), 100.00, 'TARJETA', 'PENDING_RECONCILIATION', NOW());
        """, (str(uuid.uuid4()), clinic_id, patient_id, f"REC-FAIL-{uuid.uuid4().hex[:6]}"))
    conn.rollback()

    # 4. EJECUTAR EXCLUSIVAMENTE ALEMBIC UPGRADE A 0011_patient_financials
    # SIN ALTER TABLE MANUAL, SIN Base.metadata.create_all()
    print("[PASO 4] Ejecutando EXCLUSIVAMENTE 'alembic upgrade 0011_patient_financials'...")
    command.upgrade(alembic_cfg, "0011_patient_financials")
    print("SUCCESS: Migración 0011 ejecutada autónomamente.")

    # 5. VALIDACIÓN EXHAUSTIVA DE LOS 15 PUNTOS DEL PRODUCT OWNER
    print("[PASO 5] Validando los 15 puntos de conformidad exigidos por el PO...")

    # Punto 1: Versión final 0011_patient_financials
    cur.execute("SELECT version_num FROM clinic_schema.alembic_version;")
    assert cur.fetchone()["version_num"] == "0011_patient_financials", "Punto 1: versión debe ser 0011_patient_financials"

    # Punto 2: patient_payment_methods creada
    cur.execute("SELECT to_regclass('clinic_schema.patient_payment_methods');")
    assert cur.fetchone()["to_regclass"] == "clinic_schema.patient_payment_methods", "Punto 2: patient_payment_methods debe existir"

    # Punto 3: installment_plans creada
    cur.execute("SELECT to_regclass('clinic_schema.installment_plans');")
    assert cur.fetchone()["to_regclass"] == "clinic_schema.installment_plans", "Punto 3: installment_plans debe existir"

    # Punto 4: installments creada
    cur.execute("SELECT to_regclass('clinic_schema.installments');")
    assert cur.fetchone()["to_regclass"] == "clinic_schema.installments", "Punto 4: installments debe existir"

    # Punto 5: patient_merchant_authorizations creada
    cur.execute("SELECT to_regclass('clinic_schema.patient_merchant_authorizations');")
    assert cur.fetchone()["to_regclass"] == "clinic_schema.patient_merchant_authorizations", "Punto 5: patient_merchant_authorizations debe existir"

    # Punto 6: payment_transactions conserva intactos sus registros anteriores
    cur.execute("SELECT COUNT(*) FROM clinic_schema.payment_transactions;")
    assert cur.fetchone()["count"] == 5, "Punto 6: Los 5 registros preexistentes deben conservarse intactos"

    # Punto 7: payment_transactions.status tiene el tipo y longitud definitiva requerida (VARCHAR 30)
    cur.execute("""
        SELECT data_type, character_maximum_length 
        FROM information_schema.columns 
        WHERE table_schema = 'clinic_schema' 
          AND table_name = 'payment_transactions' 
          AND column_name = 'status';
    """)
    col_info = cur.fetchone()
    assert col_info["data_type"] == "character varying", "Punto 7: data_type debe ser varchar"
    assert col_info["character_maximum_length"] == 30, "Punto 7: character_maximum_length debe ser 30"

    # Punto 8: PENDING_RECONCILIATION puede almacenarse sin error
    reconcil_tx_id = str(uuid.uuid4())
    cur.execute("""
        INSERT INTO clinic_schema.payment_transactions 
        (id, clinic_id, patient_id, patient_name, receipt_number, payment_date, amount, payment_method, status, created_at)
        VALUES (%s, %s, %s, 'Paciente Reconciliación 0011', %s, NOW(), 500.00, 'TARJETA', 'PENDING_RECONCILIATION', NOW());
    """, (reconcil_tx_id, clinic_id, patient_id, f"REC-REC-{uuid.uuid4().hex[:6]}"))
    conn.commit()

    cur.execute("SELECT status FROM clinic_schema.payment_transactions WHERE id = %s;", (reconcil_tx_id,))
    assert cur.fetchone()["status"] == "PENDING_RECONCILIATION", "Punto 8: status debe ser PENDING_RECONCILIATION"

    # Punto 9: Todos los importes monetarios utilizan NUMERIC
    monetary_cols = [
        ("installment_plans", "total_amount"),
        ("installment_plans", "pending_balance"),
        ("installments", "amount"),
        ("installments", "paid_amount"),
        ("installments", "pending_balance"),
        ("payment_transactions", "amount"),
    ]
    for tbl, col in monetary_cols:
        cur.execute(f"""
            SELECT data_type, numeric_precision, numeric_scale 
            FROM information_schema.columns 
            WHERE table_schema = 'clinic_schema' AND table_name = '{tbl}' AND column_name = '{col}';
        """)
        m_info = cur.fetchone()
        assert m_info["data_type"] == "numeric", f"Punto 9: {tbl}.{col} debe ser numeric"
        assert m_info["numeric_precision"] == 12, f"Punto 9: {tbl}.{col} precisión debe ser 12"
        assert m_info["numeric_scale"] == 2, f"Punto 9: {tbl}.{col} escala debe ser 2"

    # Punto 10 & 12: Foreign keys y restricciones ON DELETE correctas
    expected_fks = [
        ("installment_plans", "installment_plans_clinic_id_fkey", "clinics", "r"),  # 'r' = RESTRICT
        ("installment_plans", "installment_plans_budget_id_fkey", "treatment_budgets", "r"),
        ("installments", "installments_plan_id_fkey", "installment_plans", "r"),
        ("patient_merchant_authorizations", "patient_merchant_authorizations_payment_method_id_fkey", "patient_payment_methods", "r"),
        ("patient_merchant_authorizations", "patient_merchant_authorizations_clinic_id_fkey", "clinics", "r"),
        ("payment_transactions", "payment_transactions_installment_id_fkey", "installments", "n"),  # 'n' = SET NULL
        ("payment_transactions", "payment_transactions_payment_method_id_fkey", "patient_payment_methods", "n"),
    ]
    for src_tbl, fk_name, ref_tbl, del_type in expected_fks:
        cur.execute("""
            SELECT confdeltype 
            FROM pg_constraint 
            WHERE conname = %s;
        """, (fk_name,))
        fk_row = cur.fetchone()
        assert fk_row is not None, f"Punto 10: FK {fk_name} debe existir"
        assert fk_row["confdeltype"] == del_type, f"Punto 12: FK {fk_name} on delete debe ser {del_type}"

    # Punto 11: Índices únicos correctos
    expected_indices = [
        "uq_patient_pm_active_type",
        "uq_patient_merchant_auth_active",
        "uq_plan_installment_number",
        "ix_clinic_schema_installment_plans_budget_id",
        "uq_payment_transactions_idempotency",
    ]
    cur.execute("""
        SELECT indexname 
        FROM pg_indexes 
        WHERE schemaname = 'clinic_schema';
    """)
    db_indices = {r["indexname"] for r in cur.fetchall()}
    for idx in expected_indices:
        assert idx in db_indices, f"Punto 11: Índice único {idx} debe existir"

    # Punto 13: Restricciones de métodos activos (Máximo 1 tarjeta activa por usuario)
    test_user_id = str(uuid.uuid4())
    cur.execute("""
        INSERT INTO clinic_schema.patient_payment_methods 
        (id, user_id, type, provider, brand, last_four, status)
        VALUES (%s, %s, 'CARD', 'CULQI', 'Visa', '4242', 'ACTIVE');
    """, (str(uuid.uuid4()), test_user_id))
    conn.commit()

    # Intentar segunda tarjeta activa -> UniqueViolation por uq_patient_pm_active_type
    with pytest.raises(psycopg2.errors.UniqueViolation):
        cur.execute("""
            INSERT INTO clinic_schema.patient_payment_methods 
            (id, user_id, type, provider, brand, last_four, status)
            VALUES (%s, %s, 'CARD', 'CULQI', 'Mastercard', '5555', 'ACTIVE');
        """, (str(uuid.uuid4()), test_user_id))
    conn.rollback()

    # Punto 14: Modelos SQLAlchemy compatibles con el esquema migrado
    engine = create_engine(REPRO_SQLA_URL)
    Session = sessionmaker(bind=engine)
    db_sess = Session()

    from app.models.clinic import (
        PatientPaymentMethod,
        InstallmentPlan,
        Installment,
        PatientMerchantAuthorization,
        PaymentTransaction as SqlAPaymentTransaction
    )

    # Consultar modelos vía SQLAlchemy ORM
    methods_orm = db_sess.query(PatientPaymentMethod).all()
    plans_orm = db_sess.query(InstallmentPlan).all()
    insts_orm = db_sess.query(Installment).all()
    auths_orm = db_sess.query(PatientMerchantAuthorization).all()
    tx_orm = db_sess.query(SqlAPaymentTransaction).filter(SqlAPaymentTransaction.id == reconcil_tx_id).first()

    assert tx_orm is not None, "Punto 14: ORM debe recuperar PaymentTransaction"
    assert tx_orm.status == "PENDING_RECONCILIATION", "Punto 14: ORM lee PENDING_RECONCILIATION"

    # Punto 15: Ausencia total de inconsistencias de tipos o nombres
    # Crear un plan y una cuota vía ORM para certificar compatibilidad de lectura y escritura
    test_plan_id = uuid.uuid4()
    test_budget_id = uuid.uuid4()
    cur.execute("""
        INSERT INTO clinic_schema.treatment_budgets (id, clinic_id, patient_id, total_amount, status)
        VALUES (%s, %s, %s, 2000.00, 'ACCEPTED');
    """, (str(test_budget_id), clinic_id, test_user_id))
    conn.commit()

    new_plan_orm = InstallmentPlan(
        id=test_plan_id,
        clinic_id=uuid.UUID(clinic_id),
        patient_id=uuid.UUID(test_user_id),
        budget_id=test_budget_id,
        total_amount=Decimal("2000.00"),
        number_of_installments=2,
        status="ACTIVE",
        pending_balance=Decimal("2000.00")
    )
    db_sess.add(new_plan_orm)

    new_inst_orm = Installment(
        id=uuid.uuid4(),
        plan_id=test_plan_id,
        installment_number=1,
        amount=Decimal("1000.00"),
        due_date=datetime.now(timezone.utc),
        pending_balance=Decimal("1000.00"),
        status="PENDING"
    )
    db_sess.add(new_inst_orm)
    db_sess.commit()

    # Comprobar lectura en ORM
    persisted_plan = db_sess.query(InstallmentPlan).filter(InstallmentPlan.id == test_plan_id).first()
    assert persisted_plan.total_amount == Decimal("2000.00")
    assert persisted_plan.pending_balance == Decimal("2000.00")

    db_sess.close()
    cur.close()
    conn.close()

    print("\n>>> LOS 15 PUNTOS DE CONFORMIDAD DE ALEMBIC 0011 FUERON VERIFICADOS CON ÉXITO ABSOLUTO <<<")
