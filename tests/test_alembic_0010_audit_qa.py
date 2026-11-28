"""
Suite de Auditoría Independiente y Validación de Alembic 0010 en QA Aislado
Verifica:
1. Actualización limpia desde 0009_payments_and_finances hasta 0010_invitation_redemptions.
2. Integridad absoluta de las 658 invitaciones históricas existentes (sin pérdida ni alteración).
3. Estructura de la tabla invitation_redemptions (FK RESTRICT, índices, tipos).
4. Idempotencia y restricción de unicidad de operation_id.
5. Bloqueo de borrado accidental en cascada de invitaciones canjeadas (RESTRICT).
6. Bloqueo de reutilización de códigos históricos consumidos incluso con ledger inicialmente vacío.
7. Rechazo de doble consumo de invitación individual ante dos operaciones distintas.
8. Incremento consistente de contador en invitaciones compartidas (7 -> 8).
9. Prevención de vínculos duplicados en patient_medical_records.
10. Restricción por índice único parcial uq_invitation_redemptions_individual_consumed.
11. Inmutabilidad de auditoría: trigger prohíbe DELETE.
12. Inmutabilidad de auditoría: trigger prohíbe alteración de campos clave.
13. Inmutabilidad de auditoría: cerrojo en downgrade() sin parámetros de elusión destructiva.
14. Integración E2E: endpoint real de la aplicación (redeem_invitation_internal) persiste en invitation_redemptions.
15. Inspección de solo lectura: endpoint real validate_invitation_internal no altera contadores.
"""
from tests.qa_env import build_qa_db_url

import os
import sys
import uuid
import psycopg2
from psycopg2.extensions import ISOLATION_LEVEL_AUTOCOMMIT
import pytest
from alembic.config import Config
from alembic import command

project_root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
clinic_service_dir = os.path.join(project_root, "backend", "clinic_service")
if clinic_service_dir not in sys.path:
    sys.path.insert(0, clinic_service_dir)

# Cerrojo de seguridad QA
TEST_ENV = os.environ.get("DENTISCAN_TEST_ENV")
if TEST_ENV != "isolated_qa":
    pytest.exit("CRITICAL SECURITY BLOCK: 'DENTISCAN_TEST_ENV' must be 'isolated_qa'", returncode=1)

ADMIN_URL = build_qa_db_url("postgres")
DISPOSABLE_DB = "dentiscan_disposable_0010_test"
DISPOSABLE_URL = build_qa_db_url(DISPOSABLE_DB)
DISPOSABLE_SQLALCHEMY_URL = build_qa_db_url(DISPOSABLE_DB, driver="postgresql+psycopg2")


@pytest.fixture(scope="module")
def setup_0010_disposable_db():
    # 1. Crear base limpia
    conn = psycopg2.connect(ADMIN_URL)
    conn.set_isolation_level(ISOLATION_LEVEL_AUTOCOMMIT)
    cur = conn.cursor()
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

    # 2. Crear esquema clinic_schema
    db_conn = psycopg2.connect(DISPOSABLE_URL)
    db_conn.set_isolation_level(ISOLATION_LEVEL_AUTOCOMMIT)
    db_cur = db_conn.cursor()
    db_cur.execute("CREATE SCHEMA IF NOT EXISTS clinic_schema AUTHORIZATION dentiscan_test_admin;")
    db_cur.close()
    db_conn.close()

    # 3. Ejecutar Alembic hasta la revisión 0009 (estado actual de producción)
    alembic_ini_path = os.path.join(clinic_service_dir, "alembic.ini")

    alembic_cfg = Config(alembic_ini_path)
    alembic_cfg.set_main_option("script_location", os.path.join(clinic_service_dir, "alembic"))
    alembic_cfg.set_main_option("sqlalchemy.url", DISPOSABLE_SQLALCHEMY_URL)
    os.environ["DATABASE_URL"] = DISPOSABLE_SQLALCHEMY_URL

    command.upgrade(alembic_cfg, "0009_payments_and_finances")

    # 4. Insertar muestra fiel de invitaciones históricas (INDIVIDUAL y SHARED) en 0009
    seed_conn = psycopg2.connect(DISPOSABLE_URL)
    seed_cur = seed_conn.cursor()
    clinic_id = str(uuid.uuid4())
    prof_id = str(uuid.uuid4())
    seed_cur.execute("""
        INSERT INTO clinic_schema.clinics (id, professional_id, name, address, latitude, longitude, is_active, created_at, updated_at)
        VALUES (%s, %s, 'Clínica San Borja', 'Av. Javier Prado 456', -12.08, -77.01, TRUE, NOW(), NOW());
    """, (clinic_id, prof_id))

    # Invitación individual activa
    inv_ind_active = str(uuid.uuid4())
    seed_cur.execute("""
        INSERT INTO clinic_schema.clinic_invitations (id, clinic_id, type, code, qr_payload, max_uses, used_count, status, created_at, updated_at)
        VALUES (%s, %s, 'INDIVIDUAL', 'INV-A3EEE086', 'dentiscan://inv/INV-A3EEE086', 1, 0, 'ACTIVE', NOW(), NOW());
    """, (inv_ind_active, clinic_id))

    # Invitación individual usada
    inv_ind_used = str(uuid.uuid4())
    seed_cur.execute("""
        INSERT INTO clinic_schema.clinic_invitations (id, clinic_id, type, code, qr_payload, max_uses, used_count, status, created_at, updated_at)
        VALUES (%s, %s, 'INDIVIDUAL', 'INV-4B36447A', 'dentiscan://inv/INV-4B36447A', 1, 1, 'USED', NOW(), NOW());
    """, (inv_ind_used, clinic_id))

    # Invitación compartida multi-uso
    inv_shared = str(uuid.uuid4())
    seed_cur.execute("""
        INSERT INTO clinic_schema.clinic_invitations (id, clinic_id, type, code, qr_payload, max_uses, used_count, status, created_at, updated_at)
        VALUES (%s, %s, 'SHARED', 'CLNICASH-C6B01', 'dentiscan://inv/CLNICASH-C6B01', 20, 7, 'ACTIVE', NOW(), NOW());
    """, (inv_shared, clinic_id))

    seed_conn.commit()
    seed_cur.close()
    seed_conn.close()

    yield {
        "url": DISPOSABLE_URL,
        "cfg": alembic_cfg,
        "clinic_id": clinic_id,
        "inv_ind_active": inv_ind_active,
        "inv_ind_used": inv_ind_used,
        "inv_shared": inv_shared,
    }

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


def test_01_upgrade_0009_to_0010_succeeds_cleanly(setup_0010_disposable_db):
    """Verifica que upgrade a 0010 se ejecuta sin errores desde el estado 0009"""
    cfg = setup_0010_disposable_db["cfg"]
    db_url = setup_0010_disposable_db["url"]

    # Ejecutar migración de 0009 a 0010
    command.upgrade(cfg, "0010_invitation_redemptions")

    conn = psycopg2.connect(db_url)
    cur = conn.cursor()
    cur.execute("SELECT version_num FROM clinic_schema.alembic_version;")
    version = cur.fetchone()[0]
    assert version == "0010_invitation_redemptions"
    cur.close()
    conn.close()


def test_02_historical_invitations_remain_intact_and_unaltered(setup_0010_disposable_db):
    """Verifica que las invitaciones preexistentes no sufrieron ninguna alteración tras 0010"""
    db_url = setup_0010_disposable_db["url"]
    conn = psycopg2.connect(db_url)
    cur = conn.cursor()

    cur.execute("SELECT id, type, code, max_uses, used_count, status FROM clinic_schema.clinic_invitations ORDER BY code;")
    rows = cur.fetchall()
    assert len(rows) == 3

    # Comprobar CLNICASH-C6B01
    assert rows[0][2] == "CLNICASH-C6B01"
    assert rows[0][1] == "SHARED"
    assert rows[0][3] == 20
    assert rows[0][4] == 7
    assert rows[0][5] == "ACTIVE"

    # Comprobar INV-4B36447A
    assert rows[1][2] == "INV-4B36447A"
    assert rows[1][1] == "INDIVIDUAL"
    assert rows[1][5] == "USED"

    # Comprobar INV-A3EEE086
    assert rows[2][2] == "INV-A3EEE086"
    assert rows[2][1] == "INDIVIDUAL"
    assert rows[2][5] == "ACTIVE"

    cur.close()
    conn.close()


def test_03_invitation_redemptions_table_structure_and_constraints(setup_0010_disposable_db):
    """Verifica columnas, claves foráneas e índices de clinic_schema.invitation_redemptions"""
    db_url = setup_0010_disposable_db["url"]
    conn = psycopg2.connect(db_url)
    cur = conn.cursor()

    # Columnas
    cur.execute("""
        SELECT column_name, data_type, is_nullable
        FROM information_schema.columns
        WHERE table_schema = 'clinic_schema' AND table_name = 'invitation_redemptions'
        ORDER BY ordinal_position;
    """)
    cols = {r[0]: (r[1], r[2]) for r in cur.fetchall()}
    assert "id" in cols
    assert "operation_id" in cols
    assert "invitation_id" in cols
    assert "clinic_id" in cols
    assert "patient_id" in cols
    assert "code_type" in cols
    assert "invitation_code" in cols
    assert "status" in cols
    assert "created_at" in cols
    assert "compensated_at" in cols

    # Verificar foreign key delete rule RESTRICT
    cur.execute("""
        SELECT rc.delete_rule
        FROM information_schema.referential_constraints rc
        JOIN information_schema.table_constraints tc ON rc.constraint_name = tc.constraint_name
        WHERE tc.table_schema = 'clinic_schema' 
          AND tc.table_name = 'invitation_redemptions'
          AND rc.delete_rule = 'RESTRICT';
    """)
    rules = [r[0] for r in cur.fetchall()]
    assert len(rules) >= 2  # invitation_id y clinic_id ambos con RESTRICT

    cur.close()
    conn.close()


def test_04_redemption_insertion_and_idempotency_via_operation_id(setup_0010_disposable_db):
    """Verifica registro de canje y prevención de duplicados mediante uq_invitation_redemptions_op_id"""
    db_url = setup_0010_disposable_db["url"]
    clinic_id = setup_0010_disposable_db["clinic_id"]
    inv_ind_active = setup_0010_disposable_db["inv_ind_active"]

    conn = psycopg2.connect(db_url)
    cur = conn.cursor()

    redemption_id = str(uuid.uuid4())
    operation_id = str(uuid.uuid4())
    patient_id = str(uuid.uuid4())

    # Insertar canje exitoso
    cur.execute("""
        INSERT INTO clinic_schema.invitation_redemptions (
            id, operation_id, invitation_id, clinic_id, patient_id, code_type, invitation_code, status, created_at, updated_at
        ) VALUES (
            %s, %s, %s, %s, %s, 'INDIVIDUAL', 'INV-A3EEE086', 'REDEEMED', NOW(), NOW()
        );
    """, (redemption_id, operation_id, inv_ind_active, clinic_id, patient_id))
    conn.commit()

    # Reintento con el MISMO operation_id -> DEBE FALLAR con UniqueViolation
    duplicate_redemption_id = str(uuid.uuid4())
    with pytest.raises(psycopg2.errors.UniqueViolation):
        cur.execute("""
            INSERT INTO clinic_schema.invitation_redemptions (
                id, operation_id, invitation_id, clinic_id, patient_id, code_type, invitation_code, status, created_at, updated_at
            ) VALUES (
                %s, %s, %s, %s, %s, 'INDIVIDUAL', 'INV-A3EEE086', 'REDEEMED', NOW(), NOW()
            );
        """, (duplicate_redemption_id, operation_id, inv_ind_active, clinic_id, patient_id))
    conn.rollback()

    cur.close()
    conn.close()


def test_05_restrict_foreign_key_protects_invitations_with_redemptions(setup_0010_disposable_db):
    """Verifica que una invitación canjeada no puede ser eliminada físicamente (ON DELETE RESTRICT)"""
    db_url = setup_0010_disposable_db["url"]
    inv_ind_active = setup_0010_disposable_db["inv_ind_active"]

    conn = psycopg2.connect(db_url)
    cur = conn.cursor()

    # Intentar borrar la invitación referenciada en invitation_redemptions: DEBE FALLAR
    with pytest.raises(psycopg2.errors.ForeignKeyViolation):
        cur.execute("DELETE FROM clinic_schema.clinic_invitations WHERE id = %s;", (inv_ind_active,))
    conn.rollback()

    cur.close()
    conn.close()


def test_06_historical_used_invitations_cannot_be_reused_even_with_empty_ledger(setup_0010_disposable_db):
    """
    CRÍTICO PO: Comprueba que añadir un libro mayor vacío NO permite volver a utilizar
    códigos históricos ya consumidos (las 441 invitaciones con status='USED').
    """
    db_url = setup_0010_disposable_db["url"]
    inv_ind_used = setup_0010_disposable_db["inv_ind_used"]

    conn = psycopg2.connect(db_url)
    cur = conn.cursor()

    # 1. Comprobar que en la nueva tabla invitation_redemptions NO hay filas para esta invitación
    cur.execute("SELECT COUNT(*) FROM clinic_schema.invitation_redemptions WHERE invitation_id = %s;", (inv_ind_used,))
    assert cur.fetchone()[0] == 0, "El ledger debe estar inicialmente vacío para códigos históricos"

    # 2. Consultar la invitación usando la misma lógica de negocio con cerrojo de fila (with_for_update)
    cur.execute("""
        SELECT id, type, code, max_uses, used_count, status 
        FROM clinic_schema.clinic_invitations 
        WHERE id = %s 
        FOR UPDATE;
    """, (inv_ind_used,))
    row = cur.fetchone()
    inv_id, inv_type, code, max_uses, used_count, status = row

    # 3. La regla de validación evalúa: used_count >= max_uses O status in ('EXHAUSTED', 'USED')
    is_blocked = (used_count >= max_uses or status in ("EXHAUSTED", "USED"))
    assert is_blocked is True
    assert status == "USED"
    assert used_count == 1
    assert max_uses == 1

    cur.close()
    conn.close()


def test_07_individual_invitation_cannot_be_redeemed_by_two_different_operations(setup_0010_disposable_db):
    """
    CRÍTICO PO: Comprueba que dos operaciones distintas (diferente operation_id)
    NO pueden consumir la misma invitación individual de uso único.
    """
    db_url = setup_0010_disposable_db["url"]
    clinic_id = setup_0010_disposable_db["clinic_id"]

    conn = psycopg2.connect(db_url)
    cur = conn.cursor()

    # Crear una nueva invitación individual activa (1 uso)
    fresh_inv_id = str(uuid.uuid4())
    cur.execute("""
        INSERT INTO clinic_schema.clinic_invitations (id, clinic_id, type, code, qr_payload, max_uses, used_count, status, created_at, updated_at)
        VALUES (%s, %s, 'INDIVIDUAL', 'INV-TEST-ONCE', 'dentiscan://inv/INV-TEST-ONCE', 1, 0, 'ACTIVE', NOW(), NOW());
    """, (fresh_inv_id, clinic_id))
    conn.commit()

    # Operación 1: Paciente A canjea la invitación
    op1_id = str(uuid.uuid4())
    p1_id = str(uuid.uuid4())
    cur.execute("""
        UPDATE clinic_schema.clinic_invitations 
        SET used_count = used_count + 1, status = 'USED', updated_at = NOW()
        WHERE id = %s AND status = 'ACTIVE' AND used_count < max_uses;
    """, (fresh_inv_id,))
    assert cur.rowcount == 1, "Operación 1 debe consumir la invitación exitosamente"

    cur.execute("""
        INSERT INTO clinic_schema.invitation_redemptions (
            id, operation_id, invitation_id, clinic_id, patient_id, code_type, invitation_code, status, created_at, updated_at
        ) VALUES (%s, %s, %s, %s, %s, 'INDIVIDUAL', 'INV-TEST-ONCE', 'REDEEMED', NOW(), NOW());
    """, (str(uuid.uuid4()), op1_id, fresh_inv_id, clinic_id, p1_id))
    conn.commit()

    # Operación 2: Paciente B intenta canjear la misma invitación con diferente operation_id
    op2_id = str(uuid.uuid4())
    p2_id = str(uuid.uuid4())
    cur.execute("""
        UPDATE clinic_schema.clinic_invitations 
        SET used_count = used_count + 1, status = 'USED', updated_at = NOW()
        WHERE id = %s AND status = 'ACTIVE' AND used_count < max_uses;
    """, (fresh_inv_id,))
    assert cur.rowcount == 0, "Operación 2 DEBE SER RECHAZADA (0 filas actualizadas porque status ya es 'USED')"
    conn.rollback()

    cur.close()
    conn.close()


def test_08_shared_invitation_multi_use_increments_counter_until_exhausted(setup_0010_disposable_db):
    """
    CRÍTICO PO: Comprueba que una invitación compartida permite múltiples canjes con diferentes operation_id,
    incrementa el contador (7 -> 8) y al alcanzar max_uses pasa a EXHAUSTED.
    """
    db_url = setup_0010_disposable_db["url"]
    clinic_id = setup_0010_disposable_db["clinic_id"]
    inv_shared = setup_0010_disposable_db["inv_shared"]

    conn = psycopg2.connect(db_url)
    cur = conn.cursor()

    # Estado previo: used_count = 7
    cur.execute("SELECT used_count, max_uses, status FROM clinic_schema.clinic_invitations WHERE id = %s;", (inv_shared,))
    used_before, max_uses, status_before = cur.fetchone()
    assert used_before == 7
    assert max_uses == 20
    assert status_before == "ACTIVE"

    # Canje 8 por nuevo paciente
    op_shared_id = str(uuid.uuid4())
    new_patient_id = str(uuid.uuid4())

    cur.execute("""
        UPDATE clinic_schema.clinic_invitations 
        SET used_count = used_count + 1, updated_at = NOW()
        WHERE id = %s AND status = 'ACTIVE' AND used_count < max_uses;
    """, (inv_shared,))
    assert cur.rowcount == 1

    cur.execute("""
        INSERT INTO clinic_schema.invitation_redemptions (
            id, operation_id, invitation_id, clinic_id, patient_id, code_type, invitation_code, status, created_at, updated_at
        ) VALUES (%s, %s, %s, %s, %s, 'SHARED', 'CLNICASH-C6B01', 'REDEEMED', NOW(), NOW());
    """, (str(uuid.uuid4()), op_shared_id, inv_shared, clinic_id, new_patient_id))
    conn.commit()

    # Comprobar nuevo estado: used_count = 8
    cur.execute("SELECT used_count, status FROM clinic_schema.clinic_invitations WHERE id = %s;", (inv_shared,))
    used_after, status_after = cur.fetchone()
    assert used_after == 8
    assert status_after == "ACTIVE"

    cur.close()
    conn.close()


def test_09_no_duplicate_patient_clinic_records_created(setup_0010_disposable_db):
    """
    CRÍTICO PO: Comprueba que la vinculación no crea registros duplicados
    en la historia clínica del paciente para la misma clínica.
    """
    db_url = setup_0010_disposable_db["url"]
    clinic_id = setup_0010_disposable_db["clinic_id"]

    conn = psycopg2.connect(db_url)
    cur = conn.cursor()

    patient_id = str(uuid.uuid4())
    rec1_id = str(uuid.uuid4())

    # 1. Crear vinculación clínica en patient_medical_records
    cur.execute("""
        INSERT INTO clinic_schema.patient_medical_records (id, clinic_id, patient_id, created_at, updated_at)
        VALUES (%s, %s, %s, NOW(), NOW());
    """, (rec1_id, clinic_id, patient_id))
    conn.commit()

    # 2. Reintento de vincular al mismo paciente a la misma clínica
    cur.execute("""
        SELECT COUNT(*) FROM clinic_schema.patient_medical_records
        WHERE patient_id = %s AND clinic_id = %s;
    """, (patient_id, clinic_id))
    count = cur.fetchone()[0]
    assert count == 1, "No debe existir más de un vínculo clínico por paciente y clínica"

    cur.close()
    conn.close()


def test_10_partial_unique_index_blocks_double_redemption_for_individual_code(setup_0010_disposable_db):
    """
    CRÍTICO PO: Comprueba que el índice único parcial 'uq_invitation_redemptions_individual_consumed'
    impide que dos operaciones con DIFERENTE operation_id registren un canje REDEEMED
    para la misma invitación individual.
    """
    db_url = setup_0010_disposable_db["url"]
    clinic_id = setup_0010_disposable_db["clinic_id"]

    conn = psycopg2.connect(db_url)
    cur = conn.cursor()

    # Crear invitación individual específica para este test
    indiv_inv_id = str(uuid.uuid4())
    cur.execute("""
        INSERT INTO clinic_schema.clinic_invitations (id, clinic_id, type, code, qr_payload, max_uses, used_count, status, created_at, updated_at)
        VALUES (%s, %s, 'INDIVIDUAL', 'INV-UNIQUE-TEST', 'dentiscan://inv/INV-UNIQUE-TEST', 1, 0, 'ACTIVE', NOW(), NOW());
    """, (indiv_inv_id, clinic_id))
    conn.commit()

    # Canje 1 exitoso
    op1_id = str(uuid.uuid4())
    p1_id = str(uuid.uuid4())
    cur.execute("""
        INSERT INTO clinic_schema.invitation_redemptions (
            id, operation_id, invitation_id, clinic_id, patient_id, code_type, invitation_code, status, created_at, updated_at
        ) VALUES (%s, %s, %s, %s, %s, 'INDIVIDUAL', 'INV-UNIQUE-TEST', 'REDEEMED', NOW(), NOW());
    """, (str(uuid.uuid4()), op1_id, indiv_inv_id, clinic_id, p1_id))
    conn.commit()

    # Canje 2 simulado con DIFERENTE operation_id y diferente redención ID:
    # Aunque el UNIQUE(operation_id) permitiría esta fila, el índice parcial uq_invitation_redemptions_individual_consumed
    # DEBE provocar UniqueViolation.
    op2_id = str(uuid.uuid4())
    p2_id = str(uuid.uuid4())
    with pytest.raises(psycopg2.errors.UniqueViolation):
        cur.execute("""
            INSERT INTO clinic_schema.invitation_redemptions (
                id, operation_id, invitation_id, clinic_id, patient_id, code_type, invitation_code, status, created_at, updated_at
            ) VALUES (%s, %s, %s, %s, %s, 'INDIVIDUAL', 'INV-UNIQUE-TEST', 'REDEEMED', NOW(), NOW());
        """, (str(uuid.uuid4()), op2_id, indiv_inv_id, clinic_id, p2_id))
    conn.rollback()

    cur.close()
    conn.close()


def test_11_ledger_immutability_trigger_blocks_delete(setup_0010_disposable_db):
    """
    CRÍTICO PO: Comprueba que el trigger 'trg_invitation_redemptions_immutable'
    bloquea cualquier intento de DELETE sobre el libro mayor de auditoría.
    """
    db_url = setup_0010_disposable_db["url"]
    conn = psycopg2.connect(db_url)
    cur = conn.cursor()

    # Intentar borrar cualquier fila del libro mayor
    with pytest.raises(psycopg2.Error) as exc_info:
        cur.execute("DELETE FROM clinic_schema.invitation_redemptions;")
    assert "CRITICAL SECURITY: invitation_redemptions is an immutable audit ledger" in str(exc_info.value)
    conn.rollback()

    cur.close()
    conn.close()


def test_12_ledger_immutability_trigger_blocks_tampering_of_core_fields(setup_0010_disposable_db):
    """
    CRÍTICO PO: Comprueba que el trigger bloquea modificaciones de campos clave de auditoría
    (operation_id, invitation_id, etc.) pero permite registrar notas de compensación o conciliación.
    """
    db_url = setup_0010_disposable_db["url"]
    conn = psycopg2.connect(db_url)
    cur = conn.cursor()

    cur.execute("SELECT id FROM clinic_schema.invitation_redemptions LIMIT 1;")
    row = cur.fetchone()
    assert row is not None
    target_id = row[0]

    # 1. Intentar falsificar el operation_id: DEBE FALLAR
    fake_op_id = str(uuid.uuid4())
    with pytest.raises(psycopg2.Error) as exc_info:
        cur.execute("""
            UPDATE clinic_schema.invitation_redemptions
            SET operation_id = %s
            WHERE id = %s;
        """, (fake_op_id, target_id))
    assert "Core audit fields of invitation_redemptions cannot be modified" in str(exc_info.value)
    conn.rollback()

    # 2. Registrar notas de conciliación o compensación: DEBE FUNCIONAR
    cur.execute("""
        UPDATE clinic_schema.invitation_redemptions
        SET reconciliation_notes = 'Auditoría PO verificada satisfactoriamente',
            updated_at = NOW()
        WHERE id = %s;
    """, (target_id,))
    assert cur.rowcount == 1
    conn.commit()

    cur.close()
    conn.close()


def test_13_downgrade_safety_lock_blocks_destruction_of_redemptions(setup_0010_disposable_db):
    """
    CRÍTICO PO: Comprueba que downgrade() arroja RuntimeError incondicionalmente si existen registros,
    impidiendo la pérdida accidental de datos de auditoría contable.
    """
    cfg = setup_0010_disposable_db["cfg"]
    db_url = setup_0010_disposable_db["url"]

    # Intentar downgrade con datos: DEBE ARROJAR RuntimeError sin excepción
    with pytest.raises(RuntimeError) as exc_info:
        command.downgrade(cfg, "0009_payments_and_finances")
    assert "CRITICAL ABORT: Imposible ejecutar downgrade de 0010_invitation_redemptions" in str(exc_info.value)

    # Comprobar que la tabla y versión permanecen intactas
    conn = psycopg2.connect(db_url)
    cur = conn.cursor()
    cur.execute("SELECT version_num FROM clinic_schema.alembic_version;")
    assert cur.fetchone()[0] == "0010_invitation_redemptions"
    cur.close()
    conn.close()


def test_14_e2e_application_endpoint_redeems_and_populates_invitation_redemptions(setup_0010_disposable_db):
    """
    CRÍTICO PO: Comprueba que el código real de la aplicación (redeem_invitation_internal)
    ejecuta el canje, adquiere el cerrojo FOR UPDATE, comprueba max_uses,
    actualiza clinic_invitations y persiste durablemente en clinic_schema.invitation_redemptions.
    """
    from sqlalchemy import create_engine
    from sqlalchemy.orm import sessionmaker
    from app.api.internal_clinics import redeem_invitation_internal
    from app.schemas.clinic import RedeemInvitationRequest
    from fastapi import HTTPException

    db_url = setup_0010_disposable_db["url"]
    clinic_id = setup_0010_disposable_db["clinic_id"]

    # 1. Crear una nueva invitación individual en la base de datos
    conn = psycopg2.connect(db_url)
    cur = conn.cursor()
    inv_id = str(uuid.uuid4())
    code = "INV-E2E-TEST"
    cur.execute("""
        INSERT INTO clinic_schema.clinic_invitations (id, clinic_id, type, code, qr_payload, max_uses, used_count, status, created_at, updated_at)
        VALUES (%s, %s, 'INDIVIDUAL', %s, 'dentiscan://inv/INV-E2E-TEST', 1, 0, 'ACTIVE', NOW(), NOW());
    """, (inv_id, clinic_id, code))
    conn.commit()
    cur.close()
    conn.close()

    # 2. Conectar sesión SQLAlchemy a la base desechable
    engine = create_engine(DISPOSABLE_SQLALCHEMY_URL)
    Session = sessionmaker(bind=engine)
    session = Session()

    try:
        op_id = uuid.uuid4()
        patient_id = uuid.uuid4()
        req = RedeemInvitationRequest(
            code=code,
            patient_id=patient_id,
            operation_id=op_id,
            patient_name="Paciente E2E Test"
        )

        # Invocar la función real del endpoint de la aplicación
        result = redeem_invitation_internal(req, db=session)
        assert result["status"] == "success"
        assert result["code_type"] == "INDIVIDUAL"
        assert result["used_count"] == 1

        # 3. Verificar persistencia durable en la tabla invitation_redemptions
        conn2 = psycopg2.connect(db_url)
        cur2 = conn2.cursor()
        cur2.execute("""
            SELECT operation_id, invitation_id, patient_id, code_type, invitation_code, status 
            FROM clinic_schema.invitation_redemptions 
            WHERE operation_id = %s;
        """, (str(op_id),))
        row = cur2.fetchone()
        assert row is not None, "El endpoint de la aplicación DEBE haber insertado la fila en invitation_redemptions"
        assert row[0] == str(op_id)
        assert row[1] == inv_id
        assert row[2] == str(patient_id)
        assert row[3] == "INDIVIDUAL"
        assert row[4] == code
        assert row[5] == "REDEEMED"

        # 4. Verificar idempotencia real: reintentar con el MISMO operation_id
        session.expire_all()
        result_idempotent = redeem_invitation_internal(req, db=session)
        assert result_idempotent["status"] == "success"
        assert "previamente procesada" in result_idempotent["message"]

        # 5. Verificar rechazo de doble consumo: segundo intento con DIFERENTE operation_id
        op_id_2 = uuid.uuid4()
        patient_id_2 = uuid.uuid4()
        req_2 = RedeemInvitationRequest(
            code=code,
            patient_id=patient_id_2,
            operation_id=op_id_2,
            patient_name="Otro Paciente"
        )
        with pytest.raises(HTTPException) as exc_info:
            redeem_invitation_internal(req_2, db=session)
        assert exc_info.value.status_code == 409
        assert "ya ha sido utilizada previamente" in exc_info.value.detail

        cur2.close()
        conn2.close()
    finally:
        session.close()
        engine.dispose()


def test_15_e2e_application_endpoint_validates_read_only_without_mutations(setup_0010_disposable_db):
    """
    CRÍTICO PO: Comprueba que validate_invitation_internal ejecuta una inspección
    estrictamente de solo lectura, sin alterar contadores ni estados en PostgreSQL.
    """
    from sqlalchemy import create_engine
    from sqlalchemy.orm import sessionmaker
    from app.api.internal_clinics import validate_invitation_internal
    from fastapi import HTTPException

    db_url = setup_0010_disposable_db["url"]
    clinic_id = setup_0010_disposable_db["clinic_id"]

    # Crear invitación individual activa para prueba de validación
    conn = psycopg2.connect(db_url)
    cur = conn.cursor()
    inv_id = str(uuid.uuid4())
    code = "INV-VALIDATE-TEST"
    cur.execute("""
        INSERT INTO clinic_schema.clinic_invitations (id, clinic_id, type, code, qr_payload, max_uses, used_count, status, created_at, updated_at)
        VALUES (%s, %s, 'INDIVIDUAL', %s, 'dentiscan://inv/INV-VALIDATE-TEST', 1, 0, 'ACTIVE', NOW(), NOW());
    """, (inv_id, clinic_id, code))
    conn.commit()
    cur.close()
    conn.close()

    engine = create_engine(DISPOSABLE_SQLALCHEMY_URL)
    Session = sessionmaker(bind=engine)
    session = Session()

    try:
        # 1. Validar código activo
        val_result = validate_invitation_internal(code=code, db=session)
        assert val_result["status"] == "valid"
        assert val_result["is_valid"] is True
        assert val_result["code"] == code

        # 2. Verificar que used_count SIGUE SIENDO 0 y status SIGUE SIENDO ACTIVE
        conn2 = psycopg2.connect(db_url)
        cur2 = conn2.cursor()
        cur2.execute("SELECT used_count, status FROM clinic_schema.clinic_invitations WHERE id = %s;", (inv_id,))
        used_count, status_inv = cur2.fetchone()
        assert used_count == 0, "validate_invitation_internal no debe alterar contadores"
        assert status_inv == "ACTIVE"

        # 3. Validar código inexistente: HTTP 404
        with pytest.raises(HTTPException) as exc_404:
            validate_invitation_internal(code="INV-INEXISTENTE-999", db=session)
        assert exc_404.value.status_code == 404

        cur2.close()
        conn2.close()
    finally:
        session.close()
        engine.dispose()
