"""
Fase 2: Batería de 15 Pruebas Críticas de QA sobre el Contenedor dentiscan-clinic-test
utilizando la Imagen Candidata dentiscan-clinic:v1.1.0-alembic0010 conectada a dentiscan_test_db.
"""
import os as _os, sys as _sys
_REPO_ROOT = _os.path.dirname(_os.path.dirname(_os.path.abspath(__file__)))
if _REPO_ROOT not in _sys.path:
    _sys.path.insert(0, _REPO_ROOT)
from tests.qa_env import build_qa_db_url

import os
import uuid
import json
import subprocess
import urllib.request
import urllib.error
import psycopg2
import pytest

TEST_ENV = os.environ.get("DENTISCAN_TEST_ENV")
if TEST_ENV != "isolated_qa":
    pytest.exit("CRITICAL SECURITY BLOCK: 'DENTISCAN_TEST_ENV' must be 'isolated_qa'", returncode=1)

GATEWAY_QA_URL = "http://localhost:8005"
QA_DB_URL = build_qa_db_url()


def http_req(endpoint: str, method: str = "GET", data: dict = None):
    url = f"{GATEWAY_QA_URL}{endpoint}"
    encoded = json.dumps(data).encode("utf-8") if data is not None else None
    headers = {"Content-Type": "application/json"} if data is not None else {}
    req = urllib.request.Request(url, data=encoded, headers=headers, method=method)
    try:
        with urllib.request.urlopen(req) as resp:
            content = resp.read().decode("utf-8")
            return resp.status, json.loads(content) if content else {}
    except urllib.error.HTTPError as e:
        body = e.read().decode("utf-8")
        try:
            parsed = json.loads(body)
        except Exception:
            parsed = {"detail": body}
        return e.code, parsed


@pytest.fixture(scope="module")
def db_conn():
    conn = psycopg2.connect(QA_DB_URL)
    yield conn
    conn.close()


@pytest.fixture(scope="module")
def clinic_fixture(db_conn):
    cur = db_conn.cursor()
    clinic_id = str(uuid.uuid4())
    prof_id = str(uuid.uuid4())
    cur.execute("""
        INSERT INTO clinic_schema.clinics (id, professional_id, name, address, latitude, longitude, is_active, created_at, updated_at)
        VALUES (%s, %s, 'Clínica Auditoría QA PO', 'Av. Arequipa 555', -12.07, -77.03, TRUE, NOW(), NOW());
    """, (clinic_id, prof_id))
    db_conn.commit()
    cur.close()
    return {"clinic_id": clinic_id, "prof_id": prof_id}


def test_01_container_startup_no_errors():
    """1. Arranque del contenedor dentiscan-clinic-test sin errores."""
    res = subprocess.run(
        ["docker", "inspect", "dentiscan-clinic-test", "--format", "{{.State.Status}}"],
        capture_output=True, text=True, check=True
    )
    assert res.stdout.strip() == "running"
    
    logs = subprocess.run(
        ["docker", "logs", "--tail", "250", "dentiscan-clinic-test"],
        capture_output=True, text=True, check=True
    )
    combined = logs.stdout + logs.stderr
    assert "Traceback (most recent call last)" not in combined
    assert "Uvicorn running" in combined or "Application startup complete" in combined


def test_02_alembic_current_reports_0010():
    """2. alembic current reporta versión válida (0010 o 0011 en QA)."""
    res = subprocess.run(
        ["docker", "exec", "dentiscan-clinic-test", "alembic", "current"],
        capture_output=True, text=True, check=True
    )
    combined = res.stdout + res.stderr
    assert "0010_invitation_redemptions" in combined or "0011_patient_financials" in combined


def test_03_get_health_200():
    """3. GET /health responde 200 en Gateway QA y downstream clinic_service healthy."""
    code, body = http_req("/health")
    assert code == 200
    assert body.get("status") == "healthy"
    assert body.get("downstream_services", {}).get("clinic_service", {}).get("reachable") is True
    assert body.get("downstream_services", {}).get("clinic_service", {}).get("status") == "healthy"


def test_04_query_existing_invitations(db_conn, clinic_fixture):
    """4. Consulta de invitaciones existentes responde correctamente."""
    clinic_id = clinic_fixture["clinic_id"]
    code = f"INV-CHK-{uuid.uuid4().hex[:6].upper()}"
    inv_id = str(uuid.uuid4())
    
    cur = db_conn.cursor()
    cur.execute("""
        INSERT INTO clinic_schema.clinic_invitations (
            id, clinic_id, type, code, qr_payload, max_uses, used_count, status, expires_at, created_at, updated_at
        ) VALUES (
            %s, %s, 'INDIVIDUAL', %s, 'dentiscan://inv/test', 1, 0, 'ACTIVE', NOW() + INTERVAL '5 days', NOW(), NOW()
        );
    """, (inv_id, clinic_id, code))
    db_conn.commit()
    cur.close()

    status, body = http_req(f"/api/v1/invitations/validate/{code}")
    assert status == 200
    assert body.get("is_valid") is True or body.get("status") == "valid"
    assert body.get("clinic_id") == clinic_id
    assert body.get("code_type") == "INDIVIDUAL"


def test_05_redeem_unused_individual_invitation(db_conn, clinic_fixture):
    """
    5. Canje de invitación individual no utilizada:
       - Se crea el registro en clinic_schema.invitation_redemptions.
       - Estado de la invitación cambia a USED.
       - used_count se incrementa a 1.
    """
    clinic_id = clinic_fixture["clinic_id"]
    code = f"INV-RED-{uuid.uuid4().hex[:6].upper()}"
    inv_id = str(uuid.uuid4())
    
    cur = db_conn.cursor()
    cur.execute("""
        INSERT INTO clinic_schema.clinic_invitations (
            id, clinic_id, type, code, qr_payload, max_uses, used_count, status, expires_at, created_at, updated_at
        ) VALUES (
            %s, %s, 'INDIVIDUAL', %s, 'dentiscan://inv/test', 1, 0, 'ACTIVE', NOW() + INTERVAL '5 days', NOW(), NOW()
        );
    """, (inv_id, clinic_id, code))
    db_conn.commit()

    status, body = http_req("/api/v1/invitations/redeem", "POST", {"code": code})
    assert status == 200
    assert body.get("status") == "success"
    assert body.get("code_type") == "INDIVIDUAL"
    assert body.get("used_count") == 1
    op_id = body.get("operation_id")
    assert op_id is not None

    # Verificar tabla invitations
    cur.execute("SELECT status, used_count FROM clinic_schema.clinic_invitations WHERE id = %s;", (inv_id,))
    inv_row = cur.fetchone()
    assert inv_row[0] == "USED"
    assert inv_row[1] == 1

    # Verificar registro en invitation_redemptions
    cur.execute("""
        SELECT operation_id, invitation_id, clinic_id, code_type, invitation_code, status
        FROM clinic_schema.invitation_redemptions WHERE invitation_id = %s;
    """, (inv_id,))
    red_row = cur.fetchone()
    assert red_row is not None
    assert str(red_row[0]) == op_id
    assert str(red_row[1]) == inv_id
    assert str(red_row[2]) == clinic_id
    assert red_row[3] == "INDIVIDUAL"
    assert red_row[4] == code
    assert red_row[5] == "REDEEMED"
    cur.close()


def test_06_second_attempt_same_individual_invitation(db_conn, clinic_fixture):
    """
    6. Segundo intento con la misma invitación individual:
       - Responde HTTP 409 Conflict.
       - No modifica used_count.
       - No inserta duplicado en el libro mayor.
    """
    clinic_id = clinic_fixture["clinic_id"]
    code = f"INV-2ND-{uuid.uuid4().hex[:6].upper()}"
    inv_id = str(uuid.uuid4())
    
    cur = db_conn.cursor()
    cur.execute("""
        INSERT INTO clinic_schema.clinic_invitations (
            id, clinic_id, type, code, qr_payload, max_uses, used_count, status, expires_at, created_at, updated_at
        ) VALUES (
            %s, %s, 'INDIVIDUAL', %s, 'dentiscan://inv/test', 1, 0, 'ACTIVE', NOW() + INTERVAL '5 days', NOW(), NOW()
        );
    """, (inv_id, clinic_id, code))
    db_conn.commit()

    # Primer canje
    s1, _ = http_req("/api/v1/invitations/redeem", "POST", {"code": code})
    assert s1 == 200

    # Segundo intento
    s2, b2 = http_req("/api/v1/invitations/redeem", "POST", {"code": code})
    assert s2 == 409
    assert "ya ha sido utilizada previamente" in b2.get("detail", "")

    # Verificar que used_count se mantiene en 1
    cur.execute("SELECT status, used_count FROM clinic_schema.clinic_invitations WHERE id = %s;", (inv_id,))
    inv_row = cur.fetchone()
    assert inv_row[0] == "USED"
    assert inv_row[1] == 1

    # Verificar que no hay fila duplicada en invitation_redemptions
    cur.execute("SELECT count(*) FROM clinic_schema.invitation_redemptions WHERE invitation_id = %s;", (inv_id,))
    count = cur.fetchone()[0]
    assert count == 1
    cur.close()


def test_07_shared_invitation_redemption_up_to_limit_3(db_conn, clinic_fixture):
    """
    7. Canje de invitación compartida (límite 3):
       - Primer uso exitoso, used_count = 1, status = ACTIVE.
       - Segundo uso exitoso, used_count = 2, status = ACTIVE.
       - Tercer uso exitoso, used_count = 3, status = USED o EXHAUSTED.
       - Cada canje genera su fila correspondiente en invitation_redemptions.
    """
    clinic_id = clinic_fixture["clinic_id"]
    code = f"CLNICASH-3L-{uuid.uuid4().hex[:5].upper()}"
    inv_id = str(uuid.uuid4())
    
    cur = db_conn.cursor()
    cur.execute("""
        INSERT INTO clinic_schema.clinic_invitations (
            id, clinic_id, type, code, qr_payload, max_uses, used_count, status, expires_at, created_at, updated_at
        ) VALUES (
            %s, %s, 'SHARED', %s, 'dentiscan://inv/test', 3, 0, 'ACTIVE', NOW() + INTERVAL '10 days', NOW(), NOW()
        );
    """, (inv_id, clinic_id, code))
    db_conn.commit()

    # Uso 1
    s1, b1 = http_req("/api/v1/invitations/redeem", "POST", {"code": code})
    assert s1 == 200
    assert b1.get("used_count") == 1
    cur.execute("SELECT status, used_count FROM clinic_schema.clinic_invitations WHERE id = %s;", (inv_id,))
    r1 = cur.fetchone()
    assert r1[0] == "ACTIVE" and r1[1] == 1

    # Uso 2
    s2, b2 = http_req("/api/v1/invitations/redeem", "POST", {"code": code})
    assert s2 == 200
    assert b2.get("used_count") == 2
    cur.execute("SELECT status, used_count FROM clinic_schema.clinic_invitations WHERE id = %s;", (inv_id,))
    r2 = cur.fetchone()
    assert r2[0] == "ACTIVE" and r2[1] == 2

    # Uso 3
    s3, b3 = http_req("/api/v1/invitations/redeem", "POST", {"code": code})
    assert s3 == 200
    assert b3.get("used_count") == 3
    cur.execute("SELECT status, used_count FROM clinic_schema.clinic_invitations WHERE id = %s;", (inv_id,))
    r3 = cur.fetchone()
    assert r3[0] in ("USED", "EXHAUSTED") and r3[1] == 3

    # Comprobar que hay 3 filas en invitation_redemptions
    cur.execute("SELECT count(*) FROM clinic_schema.invitation_redemptions WHERE invitation_id = %s;", (inv_id,))
    assert cur.fetchone()[0] == 3
    cur.close()


def test_08_fourth_attempt_shared_invitation_exhausted(db_conn, clinic_fixture):
    """
    8. Cuarto intento sobre la invitación compartida agotada:
       - Responde HTTP 409 Conflict.
       - used_count se mantiene en 3.
       - No se genera nueva fila en el libro mayor.
    """
    clinic_id = clinic_fixture["clinic_id"]
    cur = db_conn.cursor()
    cur.execute("SELECT id, code FROM clinic_schema.clinic_invitations WHERE clinic_id = %s AND max_uses = 3 AND used_count = 3;", (clinic_id,))
    inv_row = cur.fetchone()
    inv_id, code = inv_row[0], inv_row[1]

    s4, b4 = http_req("/api/v1/invitations/redeem", "POST", {"code": code})
    assert s4 == 409
    assert "ya ha sido utilizada previamente" in b4.get("detail", "") or "límite" in b4.get("detail", "").lower()

    cur.execute("SELECT status, used_count FROM clinic_schema.clinic_invitations WHERE id = %s;", (inv_id,))
    r4 = cur.fetchone()
    assert r4[0] in ("USED", "EXHAUSTED")
    assert r4[1] == 3

    cur.execute("SELECT count(*) FROM clinic_schema.invitation_redemptions WHERE invitation_id = %s;", (inv_id,))
    assert cur.fetchone()[0] == 3
    cur.close()


def test_09_expired_invitation_returns_proper_error(db_conn, clinic_fixture):
    """9. Intento con invitación vencida: responde error adecuado (HTTP 400)."""
    clinic_id = clinic_fixture["clinic_id"]
    code = f"INV-EXPD-{uuid.uuid4().hex[:6].upper()}"
    inv_id = str(uuid.uuid4())
    
    cur = db_conn.cursor()
    cur.execute("""
        INSERT INTO clinic_schema.clinic_invitations (
            id, clinic_id, type, code, qr_payload, max_uses, used_count, status, expires_at, created_at, updated_at
        ) VALUES (
            %s, %s, 'INDIVIDUAL', %s, 'dentiscan://inv/test', 1, 0, 'ACTIVE', NOW() - INTERVAL '1 day', NOW() - INTERVAL '3 days', NOW() - INTERVAL '3 days'
        );
    """, (inv_id, clinic_id, code))
    db_conn.commit()

    status, body = http_req("/api/v1/invitations/redeem", "POST", {"code": code})
    assert status == 400
    assert "ha caducado" in body.get("detail", "")
    cur.close()


def test_10_nonexistent_code_returns_404():
    """10. Intento con código inexistente: responde HTTP 404 Not Found."""
    status, body = http_req("/api/v1/invitations/redeem", "POST", {"code": "INV-NOEXISTE-QA-XYZ"})
    assert status == 404
    assert "no encontrado o inválido" in body.get("detail", "")


def test_11_immutability_trigger_blocks_update_and_delete(db_conn, clinic_fixture):
    """11. Verificación del trigger de inmutabilidad: UPDATE o DELETE sobre invitation_redemptions es rechazado."""
    cur = db_conn.cursor()
    cur.execute("SELECT id FROM clinic_schema.invitation_redemptions LIMIT 1;")
    row = cur.fetchone()
    assert row is not None, "Debe existir al menos una redención creada por tests previos"
    redemption_id = row[0]

    # Test DELETE bloqueado
    with pytest.raises(psycopg2.Error) as excinfo_del:
        cur.execute("DELETE FROM clinic_schema.invitation_redemptions WHERE id = %s;", (redemption_id,))
    db_conn.rollback()
    assert "CRITICAL SECURITY: invitation_redemptions is an immutable audit ledger" in str(excinfo_del.value)

    # Test UPDATE de campo clave bloqueado (ej: cambiar invitation_code)
    cur = db_conn.cursor()
    with pytest.raises(psycopg2.Error) as excinfo_upd:
        cur.execute("UPDATE clinic_schema.invitation_redemptions SET invitation_code = 'HACKED' WHERE id = %s;", (redemption_id,))
    db_conn.rollback()
    assert "CRITICAL SECURITY" in str(excinfo_upd.value)
    cur.close()


def test_12_unique_constraint_rejects_duplicate_redemption(db_conn, clinic_fixture):
    """12. Verificación de constraint UNIQUE: inserción duplicada en el libro mayor falla."""
    cur = db_conn.cursor()
    cur.execute("SELECT operation_id, invitation_id, clinic_id, code_type, invitation_code FROM clinic_schema.invitation_redemptions WHERE code_type = 'INDIVIDUAL' LIMIT 1;")
    row = cur.fetchone()
    assert row is not None
    op_id, inv_id, clinic_id, ctype, code = row

    # 1. Probar duplicado de operation_id (PK / UNIQUE)
    new_id = str(uuid.uuid4())
    with pytest.raises(psycopg2.Error) as excinfo_op:
        cur.execute("""
            INSERT INTO clinic_schema.invitation_redemptions (
                id, operation_id, invitation_id, clinic_id, code_type, invitation_code, status, created_at, updated_at
            ) VALUES (
                %s, %s, %s, %s, %s, %s, 'REDEEMED', NOW(), NOW()
            );
        """, (new_id, op_id, inv_id, clinic_id, ctype, code))
    db_conn.rollback()
    assert "duplicate key value" in str(excinfo_op.value)

    # 2. Probar duplicado de invitation_id individual consumido (índice único parcial)
    cur = db_conn.cursor()
    another_op_id = str(uuid.uuid4())
    another_id = str(uuid.uuid4())
    with pytest.raises(psycopg2.Error) as excinfo_idx:
        cur.execute("""
            INSERT INTO clinic_schema.invitation_redemptions (
                id, operation_id, invitation_id, clinic_id, code_type, invitation_code, status, created_at, updated_at
            ) VALUES (
                %s, %s, %s, %s, 'INDIVIDUAL', %s, 'REDEEMED', NOW(), NOW()
            );
        """, (another_id, another_op_id, inv_id, clinic_id, code))
    db_conn.rollback()
    assert "uq_invitation_redemptions_individual_consumed" in str(excinfo_idx.value)
    cur.close()


def test_13_query_historical_redemptions_by_patient(db_conn, clinic_fixture):
    """13. Consulta de redenciones históricas por paciente."""
    clinic_id = clinic_fixture["clinic_id"]
    cur = db_conn.cursor()
    cur.execute("SELECT id FROM identity_schema.users WHERE role = 'PATIENT' LIMIT 1;")
    p_row = cur.fetchone()
    p_id = p_row[0] if p_row else str(uuid.uuid4())

    test_inv_id = str(uuid.uuid4())
    test_code = f"INV-PAT-{uuid.uuid4().hex[:6].upper()}"
    cur.execute("""
        INSERT INTO clinic_schema.clinic_invitations (
            id, clinic_id, type, code, qr_payload, max_uses, used_count, status, expires_at, created_at, updated_at
        ) VALUES (
            %s, %s, 'INDIVIDUAL', %s, 'dentiscan://inv/test', 1, 1, 'USED', NOW() + INTERVAL '1 day', NOW(), NOW()
        );
    """, (test_inv_id, clinic_id, test_code))

    cur.execute("""
        INSERT INTO clinic_schema.invitation_redemptions (
            id, operation_id, invitation_id, clinic_id, patient_id, code_type, invitation_code, status, created_at, updated_at
        ) VALUES (
            %s, %s, %s, %s, %s, 'INDIVIDUAL', %s, 'REDEEMED', NOW(), NOW()
        );
    """, (str(uuid.uuid4()), str(uuid.uuid4()), test_inv_id, clinic_id, p_id, test_code))
    db_conn.commit()

    cur.execute("""
        SELECT r.operation_id, r.invitation_code, r.code_type, r.status, c.name as clinic_name
        FROM clinic_schema.invitation_redemptions r
        JOIN clinic_schema.clinics c ON c.id = r.clinic_id
        WHERE r.patient_id = %s
        ORDER BY r.created_at DESC;
    """, (p_id,))
    patient_redemptions = cur.fetchall()
    assert len(patient_redemptions) >= 1
    assert patient_redemptions[0][3] in ("REDEEMED", "COMPENSATED")
    cur.close()


def test_14_query_historical_redemptions_by_clinic(db_conn, clinic_fixture):
    """14. Consulta de redenciones históricas por clínica."""
    clinic_id = clinic_fixture["clinic_id"]
    cur = db_conn.cursor()
    cur.execute("""
        SELECT r.operation_id, r.invitation_code, r.code_type, r.status, r.patient_id
        FROM clinic_schema.invitation_redemptions r
        WHERE r.clinic_id = %s
        ORDER BY r.created_at DESC;
    """, (clinic_id,))
    clinic_redemptions = cur.fetchall()
    # Debe tener los canjes generados en los tests anteriores para esta clínica
    assert len(clinic_redemptions) >= 3
    for r in clinic_redemptions:
        assert r[3] in ("REDEEMED", "COMPENSATED")
    cur.close()


def test_15_referential_integrity_nonexistent_clinic_fails(db_conn):
    """15. Integridad referencial: intento de redención con clinic_id inexistente falla por FK RESTRICT."""
    cur = db_conn.cursor()
    dummy_op_id = str(uuid.uuid4())
    dummy_id = str(uuid.uuid4())
    non_existent_clinic = str(uuid.uuid4())

    with pytest.raises(psycopg2.Error) as excinfo_fk:
        cur.execute("""
            INSERT INTO clinic_schema.invitation_redemptions (
                id, operation_id, invitation_id, clinic_id, code_type, invitation_code, status, created_at, updated_at
            ) VALUES (
                %s, %s, %s, %s, 'INDIVIDUAL', 'INV-DUMMY', 'REDEEMED', NOW(), NOW()
            );
        """, (dummy_id, dummy_op_id, str(uuid.uuid4()), non_existent_clinic))
    db_conn.rollback()
    assert "violates foreign key constraint" in str(excinfo_fk.value)
    cur.close()
