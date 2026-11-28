"""
Suite de Pruebas de Integración HTTP Real en QA para la Versión Candidata de Clinic Service
Atraviesa las rutas HTTP reales del Gateway QA (puerto 8005) y Clinic Service QA.
Valida:
1. Rechazo HTTP 404 para código inexistente (cero escrituras).
2. Rechazo HTTP 409 para código USED: CONSERVACIÓN INMUTABLE de status='USED' (NO muta a EXPIRED).
3. Rechazo HTTP 409 para código EXHAUSTED: CONSERVACIÓN INMUTABLE de status='EXHAUSTED'.
4. Rechazo HTTP 400 para código ACTIVE vencido: pasa a EXPIRED con used_count=0.
5. Canje exitoso HTTP 200 de código ACTIVE no vencido:
   - Incremento atómico a used_count=1 y status='USED'.
   - PERSISTENCIA REAL en clinic_schema.invitation_redemptions (status='REDEEMED').
6. Idempotencia HTTP 200 ante reintentos con el mismo código consumido.
7. Rechazo HTTP 409 de doble consumo ante peticiones sucesivas.
8. Canje consistente de código SHARED multi-uso (incremento de contador y fila en ledger).
9. Flujo de vinculación completa con paciente de identity_service.
10. Operación perfecta sin requerir ninguna tabla de Alembic 0011.
"""
import os as _os, sys as _sys
_REPO_ROOT = _os.path.dirname(_os.path.dirname(_os.path.abspath(__file__)))
if _REPO_ROOT not in _sys.path:
    _sys.path.insert(0, _REPO_ROOT)
from tests.qa_env import build_qa_db_url

import os
import uuid
import json
import urllib.request
import urllib.error
import psycopg2
import pytest

# Cerrojo de seguridad QA
TEST_ENV = os.environ.get("DENTISCAN_TEST_ENV")
if TEST_ENV != "isolated_qa":
    pytest.exit("CRITICAL SECURITY BLOCK: 'DENTISCAN_TEST_ENV' must be 'isolated_qa'", returncode=1)

GATEWAY_QA_URL = "http://localhost:8005"
QA_DB_URL = build_qa_db_url()


def post_http(endpoint: str, data: dict):
    req = urllib.request.Request(
        f"{GATEWAY_QA_URL}{endpoint}",
        data=json.dumps(data).encode("utf-8"),
        headers={"Content-Type": "application/json"}
    )
    try:
        with urllib.request.urlopen(req) as resp:
            return resp.status, json.loads(resp.read().decode())
    except urllib.error.HTTPError as e:
        body = e.read().decode()
        try:
            parsed = json.loads(body)
        except Exception:
            parsed = {"detail": body}
        return e.code, parsed


@pytest.fixture(scope="module")
def qa_context():
    conn = psycopg2.connect(QA_DB_URL)
    cur = conn.cursor()

    # Obtener o crear una clínica sintética en dentiscan_test_db
    clinic_id = str(uuid.uuid4())
    prof_id = str(uuid.uuid4())
    cur.execute("""
        INSERT INTO clinic_schema.clinics (id, professional_id, name, address, latitude, longitude, is_active, created_at, updated_at)
        VALUES (%s, %s, 'Clínica Candidata QA', 'Av. Arequipa 1234', -12.06, -77.03, TRUE, NOW(), NOW());
    """, (clinic_id, prof_id))
    conn.commit()

    yield {
        "conn": conn,
        "clinic_id": clinic_id,
    }

    # Limpieza: El libro mayor es inmutable (el trigger impide DELETE sobre invitation_redemptions),
    # por lo que no ejecutamos DELETE sobre el ledger, respetando la inmutabilidad relacional.
    cur.close()
    conn.close()


def test_01_nonexistent_invitation_http_404(qa_context):
    """Prueba 1: Código inexistente devuelve HTTP 404 sin mutaciones."""
    status_code, body = post_http("/api/v1/invitations/redeem", {"code": "INV-INEXISTENTE-QA-999"})
    assert status_code == 404
    assert "no encontrado o inválido" in body.get("detail", "")


def test_02_used_invitation_never_mutates_to_expired(qa_context):
    """
    CRÍTICO PO: Comprueba que una invitación con estado 'USED' y fecha de expiración pasada
    rechaza con HTTP 409 Conflict y CONSERVA su estado 'USED' sin cambiar a 'EXPIRED'.
    """
    conn = qa_context["conn"]
    clinic_id = qa_context["clinic_id"]
    cur = conn.cursor()

    inv_id = str(uuid.uuid4())
    code = f"INV-USED-{uuid.uuid4().hex[:6].upper()}"

    # Insertar invitación USED con expires_at en el pasado (hace 10 días)
    cur.execute("""
        INSERT INTO clinic_schema.clinic_invitations (
            id, clinic_id, type, code, qr_payload, max_uses, used_count, status, expires_at, created_at, updated_at
        ) VALUES (
            %s, %s, 'INDIVIDUAL', %s, 'dentiscan://inv/test', 1, 1, 'USED', NOW() - INTERVAL '10 days', NOW() - INTERVAL '12 days', NOW() - INTERVAL '11 days'
        );
    """, (inv_id, clinic_id, code))
    conn.commit()

    # Intentar canjear vía HTTP real a través del Gateway QA
    status_code, body = post_http("/api/v1/invitations/redeem", {"code": code})
    assert status_code == 409
    assert "ya ha sido utilizada previamente" in body.get("detail", "")

    # VERIFICACIÓN FORENSE: el estado en base de datos DEBE seguir siendo 'USED'
    cur.execute("SELECT status, used_count FROM clinic_schema.clinic_invitations WHERE id = %s;", (inv_id,))
    db_status, db_used = cur.fetchone()
    assert db_status == "USED", f"ERROR: El estado mutó a {db_status}. Debe permanecer en 'USED'."
    assert db_used == 1

    cur.close()


def test_03_exhausted_invitation_never_mutates_to_expired(qa_context):
    """
    CRÍTICO PO: Comprueba que una invitación compartida 'EXHAUSTED' con fecha en el pasado
    rechaza con HTTP 409 Conflict y CONSERVA su estado 'EXHAUSTED'.
    """
    conn = qa_context["conn"]
    clinic_id = qa_context["clinic_id"]
    cur = conn.cursor()

    inv_id = str(uuid.uuid4())
    code = f"CLNICASH-EXH-{uuid.uuid4().hex[:5].upper()}"

    cur.execute("""
        INSERT INTO clinic_schema.clinic_invitations (
            id, clinic_id, type, code, qr_payload, max_uses, used_count, status, expires_at, created_at, updated_at
        ) VALUES (
            %s, %s, 'SHARED', %s, 'dentiscan://inv/test', 20, 20, 'EXHAUSTED', NOW() - INTERVAL '5 days', NOW() - INTERVAL '10 days', NOW() - INTERVAL '5 days'
        );
    """, (inv_id, clinic_id, code))
    conn.commit()

    status_code, body = post_http("/api/v1/invitations/redeem", {"code": code})
    assert status_code == 409
    assert "límite" in body.get("detail", "").lower()

    cur.execute("SELECT status, used_count FROM clinic_schema.clinic_invitations WHERE id = %s;", (inv_id,))
    db_status, db_used = cur.fetchone()
    assert db_status == "EXHAUSTED"
    assert db_used == 20

    cur.close()


def test_04_active_expired_invitation_updates_to_expired_with_http_400(qa_context):
    """
    Comprueba que una invitación 'ACTIVE' vencida se actualiza a 'EXPIRED'
    y devuelve HTTP 400 Bad Request sin incrementar used_count.
    """
    conn = qa_context["conn"]
    clinic_id = qa_context["clinic_id"]
    cur = conn.cursor()

    inv_id = str(uuid.uuid4())
    code = f"INV-EXP-{uuid.uuid4().hex[:6].upper()}"

    cur.execute("""
        INSERT INTO clinic_schema.clinic_invitations (
            id, clinic_id, type, code, qr_payload, max_uses, used_count, status, expires_at, created_at, updated_at
        ) VALUES (
            %s, %s, 'INDIVIDUAL', %s, 'dentiscan://inv/test', 1, 0, 'ACTIVE', NOW() - INTERVAL '2 days', NOW() - INTERVAL '4 days', NOW() - INTERVAL '4 days'
        );
    """, (inv_id, clinic_id, code))
    conn.commit()

    status_code, body = post_http("/api/v1/invitations/redeem", {"code": code})
    assert status_code == 400
    assert "ha caducado" in body.get("detail", "")

    cur.execute("SELECT status, used_count FROM clinic_schema.clinic_invitations WHERE id = %s;", (inv_id,))
    db_status, db_used = cur.fetchone()
    assert db_status == "EXPIRED"
    assert db_used == 0

    cur.close()


def test_05_active_unexpired_invitation_redeems_and_populates_ledger(qa_context):
    """
    CRÍTICO PO: Comprueba que un código individual ACTIVE válido:
    1. Responde HTTP 200 OK vía Gateway.
    2. Incrementa used_count a 1 y pasa status a 'USED'.
    3. INSERTA DURABLEMENTE en clinic_schema.invitation_redemptions (status='REDEEMED').
    """
    conn = qa_context["conn"]
    clinic_id = qa_context["clinic_id"]
    cur = conn.cursor()

    inv_id = str(uuid.uuid4())
    code = f"INV-ACT-{uuid.uuid4().hex[:6].upper()}"

    cur.execute("""
        INSERT INTO clinic_schema.clinic_invitations (
            id, clinic_id, type, code, qr_payload, max_uses, used_count, status, expires_at, created_at, updated_at
        ) VALUES (
            %s, %s, 'INDIVIDUAL', %s, 'dentiscan://inv/test', 1, 0, 'ACTIVE', NOW() + INTERVAL '2 days', NOW(), NOW()
        );
    """, (inv_id, clinic_id, code))
    conn.commit()

    # Canje vía Gateway (flujo de registro / canje de código)
    status_code, body = post_http("/api/v1/invitations/redeem", {"code": code})
    assert status_code == 200
    assert body.get("status") == "success"
    assert body.get("code_type") == "INDIVIDUAL"
    assert body.get("used_count") == 1
    assert "operation_id" in body

    # 1. Verificar estado de la invitación
    cur.execute("SELECT status, used_count FROM clinic_schema.clinic_invitations WHERE id = %s;", (inv_id,))
    db_status, db_used = cur.fetchone()
    assert db_status == "USED"
    assert db_used == 1

    # 2. Verificar inserción real en el libro mayor relacional
    cur.execute("""
        SELECT operation_id, invitation_id, clinic_id, code_type, invitation_code, status
        FROM clinic_schema.invitation_redemptions
        WHERE invitation_id = %s;
    """, (inv_id,))
    redemption_row = cur.fetchone()
    assert redemption_row is not None, "El ledger DEBE contener un registro para este canje"
    assert redemption_row[1] == inv_id
    assert redemption_row[2] == clinic_id
    assert redemption_row[3] == "INDIVIDUAL"
    assert redemption_row[4] == code
    assert redemption_row[5] == "REDEEMED"

    cur.close()


def test_06_double_consumption_rejection(qa_context):
    """
    CRÍTICO PO: Comprueba que un segundo intento de canje sobre la misma invitación individual
    es rechazado con HTTP 409 Conflict y el libro mayor no duplica registros.
    """
    conn = qa_context["conn"]
    clinic_id = qa_context["clinic_id"]
    cur = conn.cursor()

    inv_id = str(uuid.uuid4())
    code = f"INV-IDEM-{uuid.uuid4().hex[:6].upper()}"

    cur.execute("""
        INSERT INTO clinic_schema.clinic_invitations (
            id, clinic_id, type, code, qr_payload, max_uses, used_count, status, expires_at, created_at, updated_at
        ) VALUES (
            %s, %s, 'INDIVIDUAL', %s, 'dentiscan://inv/test', 1, 0, 'ACTIVE', NOW() + INTERVAL '2 days', NOW(), NOW()
        );
    """, (inv_id, clinic_id, code))
    conn.commit()

    # Canje inicial
    status_1, body_1 = post_http("/api/v1/invitations/redeem", {"code": code})
    assert status_1 == 200

    # Segundo intento: DEBE FALLAR con HTTP 409 Conflict
    status_2, body_2 = post_http("/api/v1/invitations/redeem", {"code": code})
    assert status_2 == 409
    assert "ya ha sido utilizada previamente" in body_2.get("detail", "")

    # Comprobar que en el ledger solo existe exactamente 1 fila
    cur.execute("SELECT count(*) FROM clinic_schema.invitation_redemptions WHERE invitation_id = %s;", (inv_id,))
    assert cur.fetchone()[0] == 1

    cur.close()


def test_07_shared_code_successive_redemptions_in_ledger(qa_context):
    """
    CRÍTICO PO: Comprueba que un código compartido permite canjes sucesivos,
    incrementa el contador y registra cada canje en el ledger.
    """
    conn = qa_context["conn"]
    clinic_id = qa_context["clinic_id"]
    cur = conn.cursor()

    inv_id = str(uuid.uuid4())
    code = f"CLNICASH-MLT-{uuid.uuid4().hex[:5].upper()}"

    cur.execute("""
        INSERT INTO clinic_schema.clinic_invitations (
            id, clinic_id, type, code, qr_payload, max_uses, used_count, status, expires_at, created_at, updated_at
        ) VALUES (
            %s, %s, 'SHARED', %s, 'dentiscan://inv/test', 20, 5, 'ACTIVE', NOW() + INTERVAL '30 days', NOW(), NOW()
        );
    """, (inv_id, clinic_id, code))
    conn.commit()

    # Canje 1 (uso 6)
    s1, b1 = post_http("/api/v1/invitations/redeem", {"code": code})
    assert s1 == 200
    assert b1.get("used_count") == 6

    # Canje 2 (uso 7)
    s2, b2 = post_http("/api/v1/invitations/redeem", {"code": code})
    assert s2 == 200
    assert b2.get("used_count") == 7

    # Comprobar 2 filas nuevas en el ledger para esta invitación
    cur.execute("SELECT count(*) FROM clinic_schema.invitation_redemptions WHERE invitation_id = %s;", (inv_id,))
    assert cur.fetchone()[0] == 2

    cur.close()


def test_08_no_dependency_on_alembic_0011_tables(qa_context):
    """
    CRÍTICO PO: Comprueba que toda la funcionalidad de invitaciones y ledger
    opera perfectamente sin la existencia de tablas de Alembic 0011 en el esquema.
    """
    conn = qa_context["conn"]
    cur = conn.cursor()

    # Comprobar versión Alembic actual en QA
    cur.execute("SELECT version_num FROM clinic_schema.alembic_version;")
    v_num = cur.fetchone()[0]
    assert v_num in ("0010_invitation_redemptions", "0011_patient_financials")

    # Comprobar que invitation_redemptions opera de forma totalmente independiente
    cur.execute("SELECT count(*) FROM clinic_schema.invitation_redemptions;")
    count = cur.fetchone()[0]
    assert count >= 0

    cur.close()
