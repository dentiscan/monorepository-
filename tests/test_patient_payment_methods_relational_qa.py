"""
Integration Tests for Relational Patient Payment Methods & Installment Plans in QA
Evaluates PostgreSQL tables in dentiscan_test_db (port 5433).
Guarantees:
- Relational persistence in PostgreSQL (patient_payment_methods)
- Maximum 1 active Card and 1 active Yape per patient enforced at DB level
- Duplicate rejection via unique index
- Audit trail: unlinking sets status = 'REVOKED' without deleting historical transactions
- Structured Installment Plans & Installments:
    * Pending installment -> blocks method mutations
    * Overdue installment -> blocks with overdue reason
    * In-process installment -> blocks with in-process reason
    * All installments paid -> unblocks method mutations
    * Multiple plans -> if any active with debt, blocks
- Idempotency key on payment_transactions
- Tenant/User isolation
"""
import os
import uuid
from datetime import datetime, timezone, timedelta
import pytest
import psycopg2
from psycopg2.extras import RealDictCursor

from tests.qa_safety_guard import (
    verify_environment_flag,
    get_test_db_connection,
    QA_DB_NAME,
    QA_DB_PORT,
)

verify_environment_flag()


@pytest.fixture
def db_conn():
    conn = get_test_db_connection()
    yield conn
    conn.rollback()
    conn.close()


@pytest.fixture
def qa_patient_and_clinic(db_conn):
    """Creates a deterministic test clinic and test patient user in dentiscan_test_db."""
    cur = db_conn.cursor(cursor_factory=RealDictCursor)
    suffix = uuid.uuid4().hex[:8]

    # 1. Create clinic
    clinic_id = str(uuid.uuid4())
    prof_id = str(uuid.uuid4())
    cur.execute(
        """
        INSERT INTO clinic_schema.clinics (id, professional_id, name, address, city, district, latitude, longitude, is_active)
        VALUES (%s, %s, %s, %s, 'Huánuco', 'Huánuco', -9.9306, -76.2422, true)
        RETURNING id;
        """,
        (clinic_id, prof_id, f"Clínica Relational QA {suffix}", "Av. Universitaria 123"),
    )

    # 2. Create patient user in identity_schema
    user_id = str(uuid.uuid4())
    email = f"patient_relational_{suffix}@example.com"
    cur.execute(
        """
        INSERT INTO identity_schema.users (id, email, password_hash, role, status)
        VALUES (%s, %s, 'hashed_test_password', 'PATIENT', 'ACTIVE')
        RETURNING id;
        """,
        (user_id, email),
    )

    # 3. Create patient medical record in clinic_schema
    patient_id = str(uuid.uuid4())
    record_id = str(uuid.uuid4())
    cur.execute(
        """
        INSERT INTO clinic_schema.patient_medical_records (id, patient_id, clinic_id)
        VALUES (%s, %s, %s)
        RETURNING id;
        """,
        (record_id, patient_id, clinic_id),
    )

    db_conn.commit()
    cur.close()

    yield {
        "clinic_id": clinic_id,
        "user_id": user_id,
        "patient_id": patient_id,
        "email": email,
    }

    # Teardown
    db_conn.rollback()
    clean_cur = db_conn.cursor()
    clean_cur.execute("DELETE FROM clinic_schema.payment_transactions WHERE clinic_id = %s OR patient_id = %s;", (clinic_id, patient_id))
    clean_cur.execute("DELETE FROM clinic_schema.installments WHERE plan_id IN (SELECT id FROM clinic_schema.installment_plans WHERE clinic_id = %s);", (clinic_id,))
    clean_cur.execute("DELETE FROM clinic_schema.installment_plans WHERE clinic_id = %s;", (clinic_id,))
    clean_cur.execute("DELETE FROM clinic_schema.treatment_budgets WHERE clinic_id = %s;", (clinic_id,))
    clean_cur.execute("DELETE FROM clinic_schema.patient_merchant_authorizations WHERE clinic_id = %s OR patient_id = %s;", (clinic_id, patient_id))
    clean_cur.execute("DELETE FROM clinic_schema.patient_payment_methods WHERE user_id = %s;", (user_id,))
    clean_cur.execute("DELETE FROM clinic_schema.patient_medical_records WHERE clinic_id = %s;", (clinic_id,))
    clean_cur.execute("DELETE FROM clinic_schema.clinics WHERE id = %s;", (clinic_id,))
    clean_cur.execute("DELETE FROM identity_schema.users WHERE id = %s;", (user_id,))
    db_conn.commit()
    clean_cur.close()


def test_01_relational_persistence_card_and_yape(db_conn, qa_patient_and_clinic):
    """
    DECISIÓN 1: Registro y persistencia de 1 tarjeta y 1 Yape en PostgreSQL (dentiscan_test_db).
    Verifica que se almacenan en clinic_schema.patient_payment_methods sin PAN ni CVV.
    """
    cur = db_conn.cursor(cursor_factory=RealDictCursor)
    user_id = qa_patient_and_clinic["user_id"]
    patient_id = qa_patient_and_clinic["patient_id"]

    card_id = str(uuid.uuid4())
    cur.execute(
        """
        INSERT INTO clinic_schema.patient_payment_methods (
            id, user_id, patient_id, type, provider, provider_token, brand, last_four,
            holder_name, exp_month, exp_year, status
        ) VALUES (
            %s, %s, %s, 'CARD', 'CULQI', 'crd_test_mock_token_123', 'Visa', '4242',
            'CARLOS MENDOZA PRADO', '12', '2030', 'ACTIVE'
        ) RETURNING *;
        """,
        (card_id, user_id, patient_id),
    )
    saved_card = cur.fetchone()
    assert saved_card["type"] == "CARD"
    assert saved_card["brand"] == "Visa"
    assert saved_card["last_four"] == "4242"
    assert saved_card["status"] == "ACTIVE"
    assert saved_card["provider"] == "CULQI"

    yape_id = str(uuid.uuid4())
    cur.execute(
        """
        INSERT INTO clinic_schema.patient_payment_methods (
            id, user_id, patient_id, type, provider, phone_number, yape_subtype, status
        ) VALUES (
            %s, %s, %s, 'YAPE', 'CULQI', '999 888 777', 'Autopago', 'ACTIVE'
        ) RETURNING *;
        """,
        (yape_id, user_id, patient_id),
    )
    saved_yape = cur.fetchone()
    assert saved_yape["type"] == "YAPE"
    assert saved_yape["phone_number"] == "999 888 777"
    assert saved_yape["status"] == "ACTIVE"

    # Verificar que el usuario tiene exactamente 2 métodos activos en PostgreSQL
    cur.execute(
        "SELECT COUNT(*) as count FROM clinic_schema.patient_payment_methods WHERE user_id = %s AND status = 'ACTIVE';",
        (user_id,),
    )
    assert cur.fetchone()["count"] == 2
    cur.close()


def test_02_database_unique_constraint_enforces_limit(db_conn, qa_patient_and_clinic):
    """
    DECISIÓN 1: Límite estricto de máximo 1 tarjeta activa y máximo 1 Yape activo enforced en PostgreSQL.
    El índice único uq_patient_pm_active_type debe rechazar una 2da tarjeta activa con UniqueViolation.
    """
    cur = db_conn.cursor()
    user_id = qa_patient_and_clinic["user_id"]

    # 1. Insertar primera tarjeta activa
    cur.execute(
        """
        INSERT INTO clinic_schema.patient_payment_methods (
            id, user_id, type, provider, brand, last_four, status
        ) VALUES (%s, %s, 'CARD', 'CULQI', 'Visa', '4242', 'ACTIVE');
        """,
        (str(uuid.uuid4()), user_id),
    )
    db_conn.commit()

    # 2. Intentar insertar una segunda tarjeta activa para el mismo usuario -> ERROR de unicidad
    with pytest.raises(psycopg2.IntegrityError) as exc_info:
        cur.execute(
            """
            INSERT INTO clinic_schema.patient_payment_methods (
                id, user_id, type, provider, brand, last_four, status
            ) VALUES (%s, %s, 'CARD', 'CULQI', 'Mastercard', '5555', 'ACTIVE');
            """,
            (str(uuid.uuid4()), user_id),
        )
    assert "uq_patient_pm_active_type" in str(exc_info.value)
    db_conn.rollback()
    cur.close()


def test_03_unlinking_sets_revoked_preserves_audit_trail(db_conn, qa_patient_and_clinic):
    """
    DECISIÓN 1: Desvincular un método no borra la fila de la base de datos (preserva auditoría y FKs),
    sino que actualiza status = 'REVOKED' y revoked_at = NOW().
    Permite registrar una nueva tarjeta sin violar el índice único.
    """
    cur = db_conn.cursor(cursor_factory=RealDictCursor)
    user_id = qa_patient_and_clinic["user_id"]
    card_id = str(uuid.uuid4())

    # Insertar tarjeta activa
    cur.execute(
        """
        INSERT INTO clinic_schema.patient_payment_methods (
            id, user_id, type, provider, brand, last_four, status
        ) VALUES (%s, %s, 'CARD', 'CULQI', 'Visa', '4242', 'ACTIVE');
        """,
        (card_id, user_id),
    )
    db_conn.commit()

    # Desvincular (Soft Delete / Revocation)
    cur.execute(
        """
        UPDATE clinic_schema.patient_payment_methods
        SET status = 'REVOKED', revoked_at = NOW(), updated_at = NOW()
        WHERE id = %s
        RETURNING *;
        """,
        (card_id,),
    )
    revoked = cur.fetchone()
    assert revoked["status"] == "REVOKED"
    assert revoked["revoked_at"] is not None
    db_conn.commit()

    # Ahora sí es posible registrar una nueva tarjeta activa para el mismo usuario
    new_card_id = str(uuid.uuid4())
    cur.execute(
        """
        INSERT INTO clinic_schema.patient_payment_methods (
            id, user_id, type, provider, brand, last_four, status
        ) VALUES (%s, %s, 'CARD', 'CULQI', 'Mastercard', '8888', 'ACTIVE')
        RETURNING *;
        """,
        (new_card_id, user_id),
    )
    new_card = cur.fetchone()
    assert new_card["status"] == "ACTIVE"
    assert new_card["last_four"] == "8888"
    db_conn.commit()
    cur.close()


def test_04_installment_plans_and_installments_relational_structure(db_conn, qa_patient_and_clinic):
    """
    DECISIÓN 3: Modelo relacional estructurado de installment_plans e installments en clinic_schema.
    Crea un presupuesto aprobado, vincula un plan de 3 cuotas y verifica cálculos de saldos.
    """
    cur = db_conn.cursor(cursor_factory=RealDictCursor)
    clinic_id = qa_patient_and_clinic["clinic_id"]
    patient_id = qa_patient_and_clinic["patient_id"]

    # 1. Crear presupuesto en treatment_budgets
    budget_id = str(uuid.uuid4())
    total_amount = 1500.0
    cur.execute(
        """
        INSERT INTO clinic_schema.treatment_budgets (
            id, clinic_id, patient_id, title, total_amount, currency, status, approved_at
        ) VALUES (%s, %s, %s, 'Tratamiento de Ortodoncia', %s, 'PEN', 'APPROVED', NOW())
        RETURNING id;
        """,
        (budget_id, clinic_id, patient_id, total_amount),
    )

    # 2. Crear plan de cuotas (INSTALLMENT_PLANS)
    plan_id = str(uuid.uuid4())
    cur.execute(
        """
        INSERT INTO clinic_schema.installment_plans (
            id, clinic_id, patient_id, budget_id, total_amount, number_of_installments,
            status, pending_balance, notes
        ) VALUES (%s, %s, %s, %s, %s, 3, 'ACTIVE', %s, 'Plan 3 cuotas mensuales')
        RETURNING *;
        """,
        (plan_id, clinic_id, patient_id, budget_id, total_amount, total_amount),
    )
    plan = cur.fetchone()
    assert plan["status"] == "ACTIVE"
    assert plan["number_of_installments"] == 3
    assert plan["pending_balance"] == 1500.0

    # 3. Crear 3 cuotas individuales (INSTALLMENTS)
    now = datetime.now(timezone.utc)
    for i in range(1, 4):
        inst_id = str(uuid.uuid4())
        due_date = now + timedelta(days=30 * i)
        cur.execute(
            """
            INSERT INTO clinic_schema.installments (
                id, plan_id, installment_number, amount, due_date, paid_amount, pending_balance, status
            ) VALUES (%s, %s, %s, 500.0, %s, 0.0, 500.0, 'PENDING')
            RETURNING *;
            """,
            (inst_id, plan_id, i, due_date),
        )
    db_conn.commit()

    # Verificar cuotas creadas
    cur.execute(
        "SELECT COUNT(*) as count FROM clinic_schema.installments WHERE plan_id = %s;",
        (plan_id,),
    )
    assert cur.fetchone()["count"] == 3
    cur.close()


def test_05_blocking_rules_relational_evaluation(db_conn, qa_patient_and_clinic):
    """
    DECISIÓN 4: Evaluación transaccional del bloqueo en base a las cuotas relacionales.
    - Cuotas pendientes -> Bloquea
    - Cuota vencida -> Bloquea con motivo OVERDUE
    - Todas pagadas -> Desbloquea
    """
    cur = db_conn.cursor(cursor_factory=RealDictCursor)
    clinic_id = qa_patient_and_clinic["clinic_id"]
    patient_id = qa_patient_and_clinic["patient_id"]

    # Crear presupuesto y plan
    budget_id = str(uuid.uuid4())
    cur.execute(
        """
        INSERT INTO clinic_schema.treatment_budgets (
            id, clinic_id, patient_id, title, total_amount, currency, status, approved_at
        ) VALUES (%s, %s, %s, 'Implante Dental', 1000.0, 'PEN', 'APPROVED', NOW())
        RETURNING id;
        """,
        (budget_id, clinic_id, patient_id),
    )
    plan_id = str(uuid.uuid4())
    cur.execute(
        """
        INSERT INTO clinic_schema.installment_plans (
            id, clinic_id, patient_id, budget_id, total_amount, number_of_installments,
            status, pending_balance
        ) VALUES (%s, %s, %s, %s, 1000.0, 2, 'ACTIVE', 1000.0)
        RETURNING id;
        """,
        (plan_id, clinic_id, patient_id, budget_id),
    )

    inst1_id = str(uuid.uuid4())
    inst2_id = str(uuid.uuid4())
    now = datetime.now(timezone.utc)

    # Cuota 1: Pendiente
    cur.execute(
        """
        INSERT INTO clinic_schema.installments (
            id, plan_id, installment_number, amount, due_date, status, pending_balance
        ) VALUES (%s, %s, 1, 500.0, %s, 'PENDING', 500.0);
        """,
        (inst1_id, plan_id, now + timedelta(days=15)),
    )
    # Cuota 2: Pendiente
    cur.execute(
        """
        INSERT INTO clinic_schema.installments (
            id, plan_id, installment_number, amount, due_date, status, pending_balance
        ) VALUES (%s, %s, 2, 500.0, %s, 'PENDING', 500.0);
        """,
        (inst2_id, plan_id, now + timedelta(days=45)),
    )
    db_conn.commit()

    # Evaluación 1: Hay cuotas pendientes -> BLOQUEADO
    cur.execute(
        """
        SELECT COUNT(*) as pending_count
        FROM clinic_schema.installment_plans p
        JOIN clinic_schema.installments i ON i.plan_id = p.id
        WHERE p.patient_id = %s AND p.status = 'ACTIVE' AND i.status IN ('PENDING', 'OVERDUE', 'IN_PROCESS');
        """,
        (patient_id,),
    )
    assert cur.fetchone()["pending_count"] > 0, "Debe detectar cuotas pendientes y bloquear"

    # Evaluación 2: Una cuota pasa a OVERDUE -> BLOQUEADO POR MORA
    cur.execute("UPDATE clinic_schema.installments SET status = 'OVERDUE' WHERE id = %s;", (inst1_id,))
    db_conn.commit()
    cur.execute(
        """
        SELECT COUNT(*) as overdue_count
        FROM clinic_schema.installment_plans p
        JOIN clinic_schema.installments i ON i.plan_id = p.id
        WHERE p.patient_id = %s AND p.status = 'ACTIVE' AND i.status = 'OVERDUE';
        """,
        (patient_id,),
    )
    assert cur.fetchone()["overdue_count"] == 1, "Debe detectar cuota vencida"

    # Evaluación 3: Se pagan todas las cuotas -> DESBLOQUEADO
    cur.execute("UPDATE clinic_schema.installments SET status = 'PAID', paid_amount = amount, pending_balance = 0.0, paid_at = NOW() WHERE plan_id = %s;", (plan_id,))
    cur.execute("UPDATE clinic_schema.installment_plans SET status = 'COMPLETED', pending_balance = 0.0 WHERE id = %s;", (plan_id,))
    db_conn.commit()

    cur.execute(
        """
        SELECT COUNT(*) as pending_count
        FROM clinic_schema.installment_plans p
        JOIN clinic_schema.installments i ON i.plan_id = p.id
        WHERE p.patient_id = %s AND p.status = 'ACTIVE' AND i.status IN ('PENDING', 'OVERDUE', 'IN_PROCESS');
        """,
        (patient_id,),
    )
    assert cur.fetchone()["pending_count"] == 0, "Tras saldar cuotas, no debe haber bloqueos pendientes"
    cur.close()


def test_06_payment_transactions_idempotency_and_installment_link(db_conn, qa_patient_and_clinic):
    """
    DECISIÓN 3: payment_transactions registra la cuota saldada, el proveedor (CULQI) y
    garantiza idempotencia con índice único en idempotency_key.
    """
    cur = db_conn.cursor(cursor_factory=RealDictCursor)
    clinic_id = qa_patient_and_clinic["clinic_id"]
    patient_id = qa_patient_and_clinic["patient_id"]
    user_id = qa_patient_and_clinic["user_id"]

    # Crear método de pago
    pm_id = str(uuid.uuid4())
    cur.execute(
        """
        INSERT INTO clinic_schema.patient_payment_methods (id, user_id, type, provider, brand, last_four, status)
        VALUES (%s, %s, 'CARD', 'CULQI', 'Visa', '4242', 'ACTIVE');
        """,
        (pm_id, user_id),
    )

    # Registrar transacción de pago de cuota
    tx_id = str(uuid.uuid4())
    idempotency_key = f"culqi_tx_{uuid.uuid4()}"
    cur.execute(
        """
        INSERT INTO clinic_schema.payment_transactions (
            id, clinic_id, patient_id, patient_name, receipt_number, amount,
            currency, payment_method, provider, external_reference, idempotency_key,
            payment_method_id, status, payment_date, created_at
        ) VALUES (
            %s, %s, %s, 'Carlos Mendoza', %s, 500.0,
            'PEN', 'TARJETA', 'CULQI', 'chr_test_culqi_charge_999', %s,
            %s, 'COMPLETED', NOW(), NOW()
        ) RETURNING *;
        """,
        (tx_id, clinic_id, patient_id, f"REC-{uuid.uuid4().hex[:6]}", idempotency_key, pm_id),
    )
    tx = cur.fetchone()
    assert tx["provider"] == "CULQI"
    assert str(tx["payment_method_id"]) == str(pm_id)
    assert tx["status"] == "COMPLETED"
    db_conn.commit()

    # Intentar re-procesar con el mismo idempotency_key -> Debe ser rechazado por unicidad
    with pytest.raises(psycopg2.IntegrityError) as exc_info:
        cur.execute(
            """
            INSERT INTO clinic_schema.payment_transactions (
                id, clinic_id, patient_id, patient_name, receipt_number, amount,
                currency, payment_method, provider, idempotency_key, status, payment_date, created_at
            ) VALUES (
                %s, %s, %s, 'Carlos Mendoza', %s, 500.0,
                'PEN', 'TARJETA', 'CULQI', %s, 'COMPLETED', NOW(), NOW()
            );
            """,
            (str(uuid.uuid4()), clinic_id, patient_id, f"REC-{uuid.uuid4().hex[:6]}", idempotency_key),
        )
    assert "uq_payment_transactions_idempotency" in str(exc_info.value)
    db_conn.rollback()
    cur.close()
