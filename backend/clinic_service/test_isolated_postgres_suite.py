"""
Isolated PostgreSQL Test Suite for O-090 Durable Persistence & Atomic Compensation
Target: test_isolated_o090_db (COMPLETELY ISOLATED from production/development dentiscan_db)
"""
import os
import sys
import uuid
import threading
from datetime import datetime, timezone, timedelta
from concurrent.futures import ThreadPoolExecutor

from sqlalchemy import create_engine
from sqlalchemy.orm import sessionmaker
from fastapi import HTTPException

# Ensure app is in path
sys.path.insert(0, "/app")

from app.models.clinic import (
    Base,
    Clinic,
    ClinicInvitation,
    InvitationRedemption,
    PatientMedicalRecord,
)
from app.schemas.clinic import (
    RedeemInvitationRequest,
    RollbackInvitationRequest,
)
from app.api.internal_clinics import (
    redeem_invitation_internal,
    rollback_invitation_internal,
    _has_redemptions_table,
)

_db_user = os.environ.get("QA_DB_USER", "dentiscan_admin")
_db_pass = os.environ.get("QA_DB_PASS") or os.environ.get("POSTGRES_PASSWORD") or "placeholder_qa_db_password"
_db_host = os.environ.get("QA_DB_HOST", "postgres")
_db_port = os.environ.get("QA_DB_PORT", "5432")
DATABASE_URL = os.environ.get(
    "DATABASE_URL",
    f"postgresql+psycopg2://{_db_user}:{_db_pass}@{_db_host}:{_db_port}/test_isolated_o090_db",
)

engine = create_engine(DATABASE_URL, pool_size=10, max_overflow=20)
SessionLocal = sessionmaker(autocommit=False, autoflush=False, bind=engine)


def test_suite():
    print("=" * 70)
    print("INICIANDO PRUEBAS EN ENTORNO AISLADO POSTGRESQL (test_isolated_o090_db)")
    print(f"DATABASE: {DATABASE_URL}")
    print("=" * 70)

    db = SessionLocal()

    # 0. Verificar existencia de la tabla
    assert _has_redemptions_table(db) is True, "Error: tabla invitation_redemptions no existe en test_isolated_o090_db"
    print("✓ [0] Tabla clinic_schema.invitation_redemptions verificada en PostgreSQL.")

    # Crear clínica de prueba
    clinic = Clinic(
        professional_id=uuid.uuid4(),
        name="Clínica Odontológica Dental Sur (Test Aislado)",
        address="Av. Universitaria 1234, Huánuco",
        city="Huánuco",
        district="Huánuco",
        latitude=-9.9306,
        longitude=-76.2422,
        is_active=True,
    )
    db.add(clinic)
    db.commit()
    db.refresh(clinic)
    clinic_id = clinic.id
    print(f"✓ [Setup] Clínica de prueba creada: {clinic.name} ({clinic_id})")

    # TEST 1: Concurrencia Real sobre Invitación Individual (max_uses=1)
    print("\n--- TEST 1: Concurrencia Real con Row-Level Locking (with_for_update) ---")
    inv_code_1 = f"TEST-CONC-{uuid.uuid4().hex[:6].upper()}"
    inv_1 = ClinicInvitation(
        clinic_id=clinic_id,
        type="INDIVIDUAL",
        code=inv_code_1,
        qr_payload=f"dentiscan://invite/{inv_code_1}",
        max_uses=1,
        used_count=0,
        status="ACTIVE",
    )
    db.add(inv_1)
    db.commit()

    success_count = 0
    conflict_count = 0
    results_lock = threading.Lock()

    def attempt_concurrent_redeem(patient_num):
        nonlocal success_count, conflict_count
        thread_db = SessionLocal()
        try:
            p_id = uuid.uuid4()
            req = RedeemInvitationRequest(
                code=inv_code_1,
                patient_id=p_id,
                operation_id=uuid.uuid4(),
            )
            resp = redeem_invitation_internal(req, thread_db)
            if resp.get("status") == "success":
                with results_lock:
                    success_count += 1
        except HTTPException as e:
            if e.status_code == 409:
                with results_lock:
                    conflict_count += 1
            else:
                print(f"Error inesperado en concurrencia: {e}")
        finally:
            thread_db.close()

    # Lanzar 6 hilos concurrentes simultáneamente
    with ThreadPoolExecutor(max_workers=6) as executor:
        futures = [executor.submit(attempt_concurrent_redeem, i) for i in range(6)]
        for f in futures:
            f.result()

    db.refresh(inv_1)
    print(f"Resultados de concurrencia: Exitosos={success_count}, Rechazados (409 Conflict)={conflict_count}")
    assert success_count == 1, f"Fallo de concurrencia: se esperaban 1 éxito, hubo {success_count}"
    assert conflict_count == 5, f"Fallo de concurrencia: se esperaban 5 rechazos, hubo {conflict_count}"
    assert inv_1.used_count == 1, f"used_count inválido: {inv_1.used_count}"
    assert inv_1.status == "USED", f"Estado inválido: {inv_1.status}"

    # Verificar registro en tabla durable
    redemptions_1 = db.query(InvitationRedemption).filter(InvitationRedemption.invitation_id == inv_1.id).all()
    assert len(redemptions_1) == 1, f"Se esperaba 1 registro en invitation_redemptions, se encontraron {len(redemptions_1)}"
    assert redemptions_1[0].status == "REDEEMED"
    print("✓ TEST 1 EXITOSO: Exactamente 1 hilo logró el canje bajo bloqueo de fila; no hubo sobreconsumo.")

    # TEST 2: Reintento Idempotente de la Misma Operación
    print("\n--- TEST 2: Reintento Idempotente (Mismo operation_id) ---")
    inv_code_2 = f"TEST-IDEM-{uuid.uuid4().hex[:6].upper()}"
    inv_2 = ClinicInvitation(
        clinic_id=clinic_id,
        type="SHARED",
        code=inv_code_2,
        qr_payload=f"dentiscan://invite/{inv_code_2}",
        max_uses=20,
        used_count=0,
        status="ACTIVE",
    )
    db.add(inv_2)
    db.commit()

    op_id_2 = uuid.uuid4()
    patient_id_2 = uuid.uuid4()
    req_2 = RedeemInvitationRequest(
        code=inv_code_2,
        patient_id=patient_id_2,
        operation_id=op_id_2,
    )

    # Primer canje
    resp_2a = redeem_invitation_internal(req_2, db)
    assert resp_2a["status"] == "success"
    assert resp_2a["used_count"] == 1

    # Reintento idéntico con el mismo operation_id
    resp_2b = redeem_invitation_internal(req_2, db)
    assert resp_2b["status"] == "success"
    assert "previamente procesada" in resp_2b["message"]

    db.refresh(inv_2)
    assert inv_2.used_count == 1, f"Reintento incrementó used_count indebidamente a {inv_2.used_count}"

    # Verificar que solo hay 1 registro en la tabla durable para ese operation_id
    records_2 = db.query(InvitationRedemption).filter(InvitationRedemption.operation_id == op_id_2).all()
    assert len(records_2) == 1
    print("✓ TEST 2 EXITOSO: Reintento con mismo operation_id devolvió respuesta previa sin duplicar cupo.")

    # TEST 3: Compensación Segura y Protección contra Doble Compensación
    print("\n--- TEST 3: Compensación Segura y Doble Compensación ---")
    rollback_req = RollbackInvitationRequest(
        code=inv_code_2,
        operation_id=op_id_2,
        patient_id=patient_id_2,
        reason="Fallo simulado en vinculación de identidad",
    )

    # Primer rollback
    rb_resp_1 = rollback_invitation_internal(rollback_req, db)
    assert rb_resp_1["status"] == "rolled_back"
    db.refresh(inv_2)
    assert inv_2.used_count == 0, f"used_count no decreció a 0: {inv_2.used_count}"

    # Verificar estado en PostgreSQL
    rec_after_rb = db.query(InvitationRedemption).filter(InvitationRedemption.operation_id == op_id_2).first()
    assert rec_after_rb.status == "COMPENSATED"
    assert rec_after_rb.compensated_at is not None
    assert rec_after_rb.compensation_reason == "Fallo simulado en vinculación de identidad"

    # Segundo rollback (intento de doble compensación)
    rb_resp_2 = rollback_invitation_internal(rollback_req, db)
    assert rb_resp_2["status"] == "already_compensated"
    db.refresh(inv_2)
    assert inv_2.used_count == 0, f"Doble compensación decreció used_count a {inv_2.used_count}"
    print("✓ TEST 3 EXITOSO: Rollback decrementó cupo y marcó COMPENSATED; repetición fue idempotente sin decrementar.")

    # TEST 4: Aislamiento entre Pacientes y Validación de Código
    print("\n--- TEST 4: Aislamiento entre Pacientes y Detección de Operaciones Cruzadas ---")
    op_id_4 = uuid.uuid4()
    patient_id_4 = uuid.uuid4()
    req_4 = RedeemInvitationRequest(
        code=inv_code_2,
        patient_id=patient_id_4,
        operation_id=op_id_4,
    )
    redeem_invitation_internal(req_4, db)
    db.refresh(inv_2)
    assert inv_2.used_count == 1

    # Intento de Paciente Malicioso (otro paciente intenta revertir el canje de patient_id_4)
    attacker_patient_id = uuid.uuid4()
    malicious_req = RollbackInvitationRequest(
        code=inv_code_2,
        operation_id=op_id_4,
        patient_id=attacker_patient_id,
        reason="Intento malicioso",
    )
    try:
        rollback_invitation_internal(malicious_req, db)
        assert False, "Se esperaba HTTP 403 Forbidden para paciente cruzado"
    except HTTPException as e:
        assert e.status_code == 403
        assert "otro paciente" in e.detail
        print("✓ Aislamiento de paciente validado: Intento de reversión por otro paciente rechazado con 403.")

    # Intento de código incorrecto para operation_id existente
    wrong_code_req = RollbackInvitationRequest(
        code="WRONG-CODE-999",
        operation_id=op_id_4,
        patient_id=patient_id_4,
    )
    try:
        rollback_invitation_internal(wrong_code_req, db)
        assert False, "Se esperaba HTTP 400 Bad Request para código incorrecto"
    except HTTPException as e:
        assert e.status_code == 400
        print("✓ Coherencia de código validada: Código divergente rechazado con 400.")

    # TEST 5: Integridad ante Expiración Temporal
    print("\n--- TEST 5: Integridad ante Expiración Temporal ---")
    expired_code = f"TEST-EXP-{uuid.uuid4().hex[:6].upper()}"
    expired_inv = ClinicInvitation(
        clinic_id=clinic_id,
        type="INDIVIDUAL",
        code=expired_code,
        qr_payload=f"dentiscan://invite/{expired_code}",
        max_uses=1,
        used_count=0,
        expires_at=datetime.now(timezone.utc) - timedelta(minutes=10),
        status="ACTIVE",
    )
    db.add(expired_inv)
    db.commit()

    try:
        redeem_invitation_internal(
            RedeemInvitationRequest(code=expired_code, patient_id=uuid.uuid4()),
            db
        )
        assert False, "Se esperaba 400 para código expirado"
    except HTTPException as e:
        assert e.status_code == 400
        assert "caducado" in e.detail
        db.refresh(expired_inv)
        assert expired_inv.status == "EXPIRED"
        print("✓ Código expirado rechazado correctamente y marcado EXPIRED.")

    # TEST 6: Integridad Referencial ON DELETE RESTRICT (Protección Histórica)
    print("\n--- TEST 6: Integridad Referencial ON DELETE RESTRICT ---")
    # Intentar borrar la invitación inv_2 que tiene registros de canje asociados
    try:
        db.delete(inv_2)
        db.commit()
        assert False, "Se esperaba fallo de integridad referencial al intentar borrar invitación con canjes"
    except Exception as e:
        db.rollback()
        err_msg = str(e).lower()
        assert (
            "foreign key" in err_msg
            or "restrict" in err_msg
            or "is still referenced" in err_msg
            or "not-null constraint" in err_msg
        ), f"Mensaje inesperado: {err_msg}"
        print(f"✓ Integridad referencial verificada: Intento de eliminar bloqueado por restricción ({e.__class__.__name__}).")

    # TEST 7: Durabilidad y Recuperación tras Reinicio (Read-Your-Writes)
    print("\n--- TEST 7: Durabilidad y Recuperación (Read-Your-Writes) ---")
    # Cerrar sesión, crear motor completamente nuevo y leer directamente de PostgreSQL
    db.close()
    new_engine = create_engine(DATABASE_URL)
    NewSession = sessionmaker(bind=new_engine)
    fresh_db = NewSession()

    persisted_redemption = fresh_db.query(InvitationRedemption).filter(InvitationRedemption.operation_id == op_id_4).first()
    assert persisted_redemption is not None
    assert persisted_redemption.status == "REDEEMED"
    assert persisted_redemption.invitation_code == inv_code_2
    assert persisted_redemption.clinic_id == clinic_id
    assert persisted_redemption.patient_id == patient_id_4
    assert persisted_redemption.created_at is not None
    fresh_db.close()
    print("✓ Durabilidad verificada: Todos los registros persistieron intactos tras reiniciar la conexión.")

    # TEST 8: Compatibilidad con Flujo de Registro de Paciente Nuevo (sin operation_id explícito)
    print("\n--- TEST 8: Compatibilidad con Registro Nuevo (Sin operation_id) ---")
    inv_code_8 = f"TEST-REG-{uuid.uuid4().hex[:6].upper()}"
    inv_8 = ClinicInvitation(
        clinic_id=clinic_id,
        type="INDIVIDUAL",
        code=inv_code_8,
        qr_payload=f"dentiscan://invite/{inv_code_8}",
        max_uses=1,
        used_count=0,
        status="ACTIVE",
    )
    db.add(inv_8)
    db.commit()

    patient_id_8 = uuid.uuid4()
    req_8 = RedeemInvitationRequest(
        code=inv_code_8,
        patient_id=patient_id_8,
        # operation_id omitido deliberadamente como hace registration.py
    )
    resp_8 = redeem_invitation_internal(req_8, db)
    assert resp_8["status"] == "success"
    assert resp_8["operation_id"] is not None
    db.refresh(inv_8)
    assert inv_8.used_count == 1
    assert inv_8.status == "USED"

    # Verificar que el registro en PostgreSQL se creó con el operation_id autogenerado
    persisted_8 = db.query(InvitationRedemption).filter(InvitationRedemption.operation_id == resp_8["operation_id"]).first()
    assert persisted_8 is not None
    assert persisted_8.patient_id == patient_id_8
    assert persisted_8.invitation_code == inv_code_8
    assert persisted_8.status == "REDEEMED"
    print("✓ TEST 8 EXITOSO: Registro de paciente nuevo sin operation_id generó UUID y persistió atómicamente.")

    print("\n" + "=" * 70)
    print("¡TODAS LAS PRUEBAS EN ENTORNO AISLADO POSTGRESQL PASARON EXITOSAMENTE (8/8)!")
    print("=" * 70)


if __name__ == "__main__":
    test_suite()
