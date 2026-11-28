"""
Isolated Verification Suite for PO Observación 2:
Idempotence, Retry Safety, and Code Rule Enforcement for New Patient Registration
"""
import os
import sys
import uuid
from datetime import datetime, timezone, timedelta
import os as _os, sys as _sys
_REPO_ROOT = _os.path.dirname(_os.path.dirname(_os.path.abspath(__file__)))
if _REPO_ROOT not in _sys.path:
    _sys.path.insert(0, _REPO_ROOT)
from tests.qa_env import build_qa_db_url

from sqlalchemy import create_engine
from sqlalchemy.orm import sessionmaker
from fastapi import HTTPException

# Ensure app is in path
sys.path.insert(0, "/app")

from app.models.clinic import (
    Clinic,
    ClinicInvitation,
    InvitationRedemption,
    PatientMedicalRecord,
)
from app.schemas.clinic import (
    RedeemInvitationRequest,
)
from app.api.internal_clinics import (
    redeem_invitation_internal,
    _has_redemptions_table,
)
from app.core.invitation_ledger import invitation_ledger

DATABASE_URL = os.environ.get(
    "DATABASE_URL",
    build_qa_db_url("test_isolated_idempotency_o090_db", driver="postgresql+psycopg2", default_host="postgres", default_port="5432", default_user="dentiscan_admin")
)

engine = create_engine(DATABASE_URL)
SessionLocal = sessionmaker(autocommit=False, autoflush=False, bind=engine)


def run_idempotency_audit():
    print("=" * 75)
    print("AUDITORÍA DE IDEMPOTENCIA Y SEGURIDAD ANTE REINTENTOS (OBSERVACIÓN 2 PO)")
    print(f"DATABASE AISLADA: {DATABASE_URL}")
    print("=" * 75)

    db = SessionLocal()

    # Setup Clínica
    clinic = Clinic(
        professional_id=uuid.uuid4(),
        name="Clínica Idempotencia Segura (Test)",
        address="Jr. Huallaga 456, Huánuco",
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

    # -------------------------------------------------------------------------
    # PRUEBA 1: Estabilidad matemática del Identificador de Operación
    # -------------------------------------------------------------------------
    print("\n--- PRUEBA 1: Estabilidad y Determinismo del operation_id ---")
    fixed_patient_id = uuid.uuid4()
    fixed_code = "CLINIC-DETERM-2026"

    # Generar 100 veces el operation_id derivado
    tokens = [
        uuid.uuid5(uuid.NAMESPACE_OID, f"dentiscan:redeem:{fixed_patient_id}:{fixed_code}")
        for _ in range(100)
    ]
    # Todos deben ser exactamente idénticos
    assert len(set(tokens)) == 1, "Fallo: el operation_id derivado no es determinista"
    stable_op_id = tokens[0]
    print(f"✓ operation_id 100% estable tras 100 derivaciones: {stable_op_id}")

    # Comprobar que un paciente distinto genera un operation_id distinto
    different_patient_id = uuid.uuid4()
    different_token = uuid.uuid5(uuid.NAMESPACE_OID, f"dentiscan:redeem:{different_patient_id}:{fixed_code}")
    assert different_token != stable_op_id, "Fallo: colisión de tokens entre pacientes distintos"
    print("✓ Colisión prevenida: Pacientes distintos producen identificadores distintos.")

    # -------------------------------------------------------------------------
    # PRUEBA 2: Reintentos en Código Permanente (Modalidad A - SHARED)
    # Sin operation_id provisto (simulando registration.py con retransmisión)
    # -------------------------------------------------------------------------
    print("\n--- PRUEBA 2: Reintentos de Registro en Código Permanente (Modalidad A) ---")
    shared_code = f"SHARED-{uuid.uuid4().hex[:6].upper()}"
    shared_inv = ClinicInvitation(
        clinic_id=clinic_id,
        type="SHARED",
        code=shared_code,
        qr_payload=f"dentiscan://invite/{shared_code}",
        max_uses=20,
        used_count=0,
        status="ACTIVE",
    )
    db.add(shared_inv)
    db.commit()

    patient_a = uuid.uuid4()

    # Intento 1: Registro inicial (sin operation_id)
    req_1a = RedeemInvitationRequest(code=shared_code, patient_id=patient_a)
    resp_1a = redeem_invitation_internal(req_1a, db)
    assert resp_1a["status"] == "success"
    assert resp_1a["used_count"] == 1
    db.refresh(shared_inv)
    assert shared_inv.used_count == 1, f"used_count esperado: 1, actual: {shared_inv.used_count}"
    print("✓ Intento 1 (Registro inicial): Cupo incrementado de 0 a 1.")

    # Intento 2: Reintento por timeout de red (mismo payload, sin operation_id)
    req_1b = RedeemInvitationRequest(code=shared_code, patient_id=patient_a)
    resp_1b = redeem_invitation_internal(req_1b, db)
    # Debe ser detectado por operation_id estable y devolver éxito sin re-incrementar
    assert resp_1b["status"] == "success"
    assert "previamente procesada" in resp_1b["message"]
    db.refresh(shared_inv)
    assert shared_inv.used_count == 1, f"¡ERROR! Reintento incrementó cupo indebidamente a {shared_inv.used_count}"
    print("✓ Intento 2 (Reintento tras timeout): Detectado como operación previa. Cupo se mantuvo en 1.")

    # Intento 3: Reintento con un operation_id distinto por cliente desincronizado
    # La capa 2 (uniqueness patient_id + invitation_id) debe proteger el cupo
    req_1c = RedeemInvitationRequest(code=shared_code, patient_id=patient_a, operation_id=uuid.uuid4())
    resp_1c = redeem_invitation_internal(req_1c, db)
    assert resp_1c["status"] == "already_linked"
    db.refresh(shared_inv)
    assert shared_inv.used_count == 1, f"¡ERROR! Capa 2 falló, cupo incrementó a {shared_inv.used_count}"
    print("✓ Intento 3 (Reintento con operation_id anómalo): Protegido por capa de unicidad paciente-invitación. Cupo = 1.")

    # -------------------------------------------------------------------------
    # PRUEBA 3: Múltiples Pacientes Legítimos sobre el Mismo Código Permanente
    # -------------------------------------------------------------------------
    print("\n--- PRUEBA 3: Múltiples Pacientes Legítimos en Código Permanente ---")
    patient_b = uuid.uuid4()
    req_b = RedeemInvitationRequest(code=shared_code, patient_id=patient_b)
    resp_b = redeem_invitation_internal(req_b, db)
    assert resp_b["status"] == "success"
    db.refresh(shared_inv)
    assert shared_inv.used_count == 2, f"used_count esperado: 2, actual: {shared_inv.used_count}"
    print("✓ Paciente B registrado legítimamente: Cupo incrementado a 2.")

    patient_c = uuid.uuid4()
    req_c = RedeemInvitationRequest(code=shared_code, patient_id=patient_c)
    resp_c = redeem_invitation_internal(req_c, db)
    assert resp_c["status"] == "success"
    db.refresh(shared_inv)
    assert shared_inv.used_count == 3, f"used_count esperado: 3, actual: {shared_inv.used_count}"
    print("✓ Paciente C registrado legítimamente: Cupo incrementado a 3.")

    # Reintento tardío de Paciente B
    resp_b_retry = redeem_invitation_internal(req_b, db)
    db.refresh(shared_inv)
    assert shared_inv.used_count == 3, f"¡ERROR! Reintento tardío incrementó cupo a {shared_inv.used_count}"
    print("✓ Reintento de Paciente B no incrementó el cupo compartido. Cupo permanece en 3.")

    # -------------------------------------------------------------------------
    # PRUEBA 4: Reintentos en Código Individual (Modalidad B - INDIVIDUAL)
    # -------------------------------------------------------------------------
    print("\n--- PRUEBA 4: Reintentos en Código Individual (Modalidad B) ---")
    ind_code = f"IND-{uuid.uuid4().hex[:6].upper()}"
    ind_inv = ClinicInvitation(
        clinic_id=clinic_id,
        type="INDIVIDUAL",
        code=ind_code,
        qr_payload=f"dentiscan://invite/{ind_code}",
        max_uses=1,
        used_count=0,
        status="ACTIVE",
    )
    db.add(ind_inv)
    db.commit()

    patient_x = uuid.uuid4()
    # Canje inicial por Paciente X
    req_x = RedeemInvitationRequest(code=ind_code, patient_id=patient_x)
    resp_x = redeem_invitation_internal(req_x, db)
    assert resp_x["status"] == "success"
    db.refresh(ind_inv)
    assert ind_inv.used_count == 1
    assert ind_inv.status == "USED"
    print("✓ Canje inicial de invitación individual: used_count=1, status=USED.")

    # Reintento por Paciente X
    resp_x_retry = redeem_invitation_internal(req_x, db)
    assert resp_x_retry["status"] in ("success", "already_linked")
    db.refresh(ind_inv)
    assert ind_inv.used_count == 1, f"¡ERROR! Reintento sobrepasó max_uses a {ind_inv.used_count}"
    print("✓ Reintento de Paciente X: Idempotente, used_count=1.")

    # Intento de Paciente Y de consumir la misma invitación individual ya consumida
    patient_y = uuid.uuid4()
    req_y = RedeemInvitationRequest(code=ind_code, patient_id=patient_y)
    try:
        redeem_invitation_internal(req_y, db)
        assert False, "Se esperaba HTTP 409 Conflict para código individual ya utilizado"
    except HTTPException as e:
        assert e.status_code == 409
        assert "ya ha sido utilizada previamente" in e.detail
        print("✓ Paciente Y rechazado correctamente con HTTP 409 Conflict.")

    db.refresh(ind_inv)
    assert ind_inv.used_count == 1
    assert ind_inv.status == "USED"

    # -------------------------------------------------------------------------
    # PRUEBA 5: Simulación de Fallback de Ledger en Memoria (Esquema 0009)
    # -------------------------------------------------------------------------
    print("\n--- PRUEBA 5: Idempotencia en Modo Fallback (Esquema 0009 sin tabla) ---")
    invitation_ledger.clear()
    
    # Crear invitación individual en memoria/db
    fb_code = f"FB-{uuid.uuid4().hex[:6].upper()}"
    fb_inv = ClinicInvitation(
        clinic_id=clinic_id,
        type="SHARED",
        code=fb_code,
        qr_payload=f"dentiscan://invite/{fb_code}",
        max_uses=20,
        used_count=0,
        status="ACTIVE",
    )
    db.add(fb_inv)
    db.commit()

    patient_z = uuid.uuid4()
    # Derivar op_id determinista
    op_id_z = uuid.uuid5(uuid.NAMESPACE_OID, f"dentiscan:redeem:{patient_z}:{fb_code}")

    # Forzar has_table = False temporalmente mediante monkeypatch
    import app.api.internal_clinics as api_module
    orig_has_table = api_module._has_redemptions_table
    api_module._has_redemptions_table = lambda d: False

    try:
        # Intento 1 sin tabla
        req_z = RedeemInvitationRequest(code=fb_code, patient_id=patient_z)
        resp_z1 = redeem_invitation_internal(req_z, db)
        assert resp_z1["status"] == "success"
        db.refresh(fb_inv)
        assert fb_inv.used_count == 1
        print("✓ Modo fallback (Esquema 0009): Canje inicial incrementó cupo a 1.")

        # Intento 2 reintento sin tabla
        resp_z2 = redeem_invitation_internal(req_z, db)
        assert resp_z2["status"] in ("success", "already_linked")
        db.refresh(fb_inv)
        assert fb_inv.used_count == 1, f"¡ERROR! Reintento en fallback incrementó a {fb_inv.used_count}"
        print("✓ Modo fallback (Esquema 0009): Reintento detectado por ledger en memoria. Cupo = 1.")

    finally:
        api_module._has_redemptions_table = orig_has_table

    db.close()
    print("\n" + "=" * 75)
    print("¡AUDITORÍA DE IDEMPOTENCIA EXITOSA (5/5 CASOS VERIFICADOS)!".center(75))
    print("=" * 75)


if __name__ == "__main__":
    run_idempotency_audit()

