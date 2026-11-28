import sys
import os
from pathlib import Path
import os as _os, sys as _sys
_REPO_ROOT = _os.path.dirname(_os.path.dirname(_os.path.abspath(__file__)))
if _REPO_ROOT not in _sys.path:
    _sys.path.insert(0, _REPO_ROOT)
from tests.qa_env import build_mock_db_url, get_test_secret

os.environ.setdefault("DATABASE_URL", build_mock_db_url())
os.environ.setdefault("SECRET_KEY", get_test_secret("JWT_SECRET_KEY", "placeholder_dummy_jwt_secret_key"))
os.environ.setdefault("JWT_SECRET_KEY", get_test_secret("JWT_SECRET_KEY", "placeholder_dummy_jwt_secret_key"))

clinic_service_path = str(Path(__file__).resolve().parent.parent / "backend" / "clinic_service")
if clinic_service_path not in sys.path:
    sys.path.append(clinic_service_path)

import unittest
from datetime import datetime, timezone, timedelta
from unittest.mock import MagicMock
import uuid
from fastapi import HTTPException

from app.api.internal_clinics import (
    validate_invitation_internal,
    redeem_invitation_internal,
    rollback_invitation_internal,
)
from app.core.invitation_ledger import invitation_ledger
from app.models.clinic import Clinic, ClinicInvitation
from app.schemas.clinic import (
    RedeemInvitationRequest,
    RollbackInvitationRequest,
)


class TestClinicServiceIntegrityAndRollback(unittest.TestCase):
    def setUp(self):
        invitation_ledger.clear()

    def _create_db_mock(self):
        m = MagicMock()
        m.execute.return_value.scalar.return_value = False
        return m

    def test_expired_code_raises_400_without_commit_or_mutation(self):
        db_mock = self._create_db_mock()
        expired_time = datetime.now(timezone.utc) - timedelta(hours=2)
        invitation = ClinicInvitation(
            id=uuid.uuid4(),
            clinic_id=uuid.uuid4(),
            code="INV-EXPIRED1",
            type="INDIVIDUAL",
            status="ACTIVE",
            expires_at=expired_time,
            used_count=0,
            max_uses=1,
        )

        query_mock = MagicMock()
        query_mock.filter.return_value.first.return_value = invitation
        db_mock.query.return_value = query_mock

        with self.assertRaises(HTTPException) as ctx:
            validate_invitation_internal(code="INV-EXPIRED1", db=db_mock)

        self.assertEqual(ctx.exception.status_code, 400)
        self.assertIn("caducado", ctx.exception.detail.lower())
        db_mock.commit.assert_not_called()
        self.assertEqual(invitation.status, "ACTIVE")

    def test_redeem_and_operation_bound_rollback_success(self):
        db_mock = self._create_db_mock()
        patient_id = uuid.uuid4()
        operation_id = uuid.uuid4()
        clinic_id = uuid.uuid4()

        clinic = Clinic(id=clinic_id, name="Clínica San Juan")
        invitation = ClinicInvitation(
            id=uuid.uuid4(),
            clinic_id=clinic_id,
            code="INV-VALID1",
            type="INDIVIDUAL",
            status="ACTIVE",
            expires_at=datetime.now(timezone.utc) + timedelta(hours=24),
            used_count=0,
            max_uses=1,
        )

        def mock_query(model):
            q = MagicMock()
            if model == ClinicInvitation:
                q.filter.return_value.with_for_update.return_value.first.return_value = invitation
            elif model == Clinic:
                q.filter.return_value.first.return_value = clinic
            else:
                q.filter.return_value.first.return_value = None
            return q

        db_mock.query.side_effect = mock_query

        # 1. Redeem
        redeem_req = RedeemInvitationRequest(
            code="INV-VALID1",
            patient_id=patient_id,
            operation_id=operation_id,
        )
        redeem_res = redeem_invitation_internal(payload=redeem_req, db=db_mock)
        self.assertEqual(redeem_res["status"], "success")
        self.assertEqual(invitation.used_count, 1)
        self.assertEqual(invitation.status, "USED")

        # 2. Rollback bound to exact operation_id and patient_id
        rb_req = RollbackInvitationRequest(
            code="INV-VALID1",
            operation_id=operation_id,
            patient_id=patient_id,
        )
        rb_res = rollback_invitation_internal(payload=rb_req, db=db_mock)
        self.assertEqual(rb_res["status"], "rolled_back")
        self.assertEqual(invitation.used_count, 0)
        self.assertEqual(invitation.status, "ACTIVE")

    def test_concurrency_isolation_prevents_reversal_by_different_patient(self):
        """Concurrencia: Paciente B NO puede revertir el canje legítimo del Paciente A."""
        db_mock = self._create_db_mock()
        patient_a = uuid.uuid4()
        patient_b = uuid.uuid4()
        op_a = uuid.uuid4()
        clinic_id = uuid.uuid4()

        clinic = Clinic(id=clinic_id, name="Clínica San Juan")
        invitation = ClinicInvitation(
            id=uuid.uuid4(),
            clinic_id=clinic_id,
            code="INV-CONCURRENT1",
            type="SHARED",
            status="ACTIVE",
            used_count=5,
            max_uses=20,
        )

        def mock_query(model):
            q = MagicMock()
            if model == ClinicInvitation:
                q.filter.return_value.with_for_update.return_value.first.return_value = invitation
            elif model == Clinic:
                q.filter.return_value.first.return_value = clinic
            else:
                q.filter.return_value.first.return_value = None
            return q

        db_mock.query.side_effect = mock_query

        # Paciente A canjea
        redeem_req = RedeemInvitationRequest(
            code="INV-CONCURRENT1",
            patient_id=patient_a,
            operation_id=op_a,
        )
        redeem_invitation_internal(payload=redeem_req, db=db_mock)
        self.assertEqual(invitation.used_count, 6)

        # Paciente B intenta revertir usando el operation_id de A con su propio patient_id
        malicious_rb_req = RollbackInvitationRequest(
            code="INV-CONCURRENT1",
            operation_id=op_a,
            patient_id=patient_b,
        )
        with self.assertRaises(HTTPException) as ctx:
            rollback_invitation_internal(payload=malicious_rb_req, db=db_mock)

        self.assertEqual(ctx.exception.status_code, 403)
        self.assertIn("otro paciente", ctx.exception.detail.lower())

        # El contador de la invitación NO fue alterado
        self.assertEqual(invitation.used_count, 6)

    def test_double_compensation_and_retries_prevent_multiple_decrements(self):
        """Reintentos y doble compensación: Repetir rollback no descuenta varias veces."""
        db_mock = self._create_db_mock()
        patient_id = uuid.uuid4()
        op_id = uuid.uuid4()
        clinic_id = uuid.uuid4()

        clinic = Clinic(id=clinic_id, name="Clínica San Juan")
        invitation = ClinicInvitation(
            id=uuid.uuid4(),
            clinic_id=clinic_id,
            code="INV-RETRY1",
            type="INDIVIDUAL",
            status="ACTIVE",
            expires_at=datetime.now(timezone.utc) + timedelta(hours=24),
            used_count=0,
            max_uses=1,
        )

        def mock_query(model):
            q = MagicMock()
            if model == ClinicInvitation:
                q.filter.return_value.with_for_update.return_value.first.return_value = invitation
            elif model == Clinic:
                q.filter.return_value.first.return_value = clinic
            else:
                q.filter.return_value.first.return_value = None
            return q

        db_mock.query.side_effect = mock_query

        # Canje
        redeem_req = RedeemInvitationRequest(
            code="INV-RETRY1",
            patient_id=patient_id,
            operation_id=op_id,
        )
        redeem_invitation_internal(payload=redeem_req, db=db_mock)
        self.assertEqual(invitation.used_count, 1)

        # Primer Rollback
        rb_req = RollbackInvitationRequest(
            code="INV-RETRY1",
            operation_id=op_id,
            patient_id=patient_id,
        )
        rb_res1 = rollback_invitation_internal(payload=rb_req, db=db_mock)
        self.assertEqual(rb_res1["status"], "rolled_back")
        self.assertEqual(invitation.used_count, 0)

        # Segundo Rollback (Reintento de red)
        rb_res2 = rollback_invitation_internal(payload=rb_req, db=db_mock)
        self.assertEqual(rb_res2["status"], "already_compensated")
        # used_count se mantiene en 0, NO baja a -1
        self.assertEqual(invitation.used_count, 0)

    def test_expired_code_is_not_reactivated_to_active_on_rollback(self):
        """Vigencia: Una invitación vencida NO se reactiva a ACTIVE al compensar."""
        db_mock = self._create_db_mock()
        patient_id = uuid.uuid4()
        op_id = uuid.uuid4()
        clinic_id = uuid.uuid4()

        clinic = Clinic(id=clinic_id, name="Clínica San Juan")
        past_expiration = datetime.now(timezone.utc) - timedelta(minutes=10)
        invitation = ClinicInvitation(
            id=uuid.uuid4(),
            clinic_id=clinic_id,
            code="INV-EXPIRED-RB",
            type="INDIVIDUAL",
            status="USED",
            expires_at=past_expiration,
            used_count=1,
            max_uses=1,
        )

        # Registramos la operación en el libro mayor como si hubiese canjeado antes
        invitation_ledger.record_redemption(
            operation_id=op_id,
            invitation_id=invitation.id,
            patient_id=patient_id,
            code="INV-EXPIRED-RB",
        )

        def mock_query(model):
            q = MagicMock()
            if model == ClinicInvitation:
                q.filter.return_value.with_for_update.return_value.first.return_value = invitation
            elif model == Clinic:
                q.filter.return_value.first.return_value = clinic
            else:
                q.filter.return_value.first.return_value = None
            return q

        db_mock.query.side_effect = mock_query

        rb_req = RollbackInvitationRequest(
            code="INV-EXPIRED-RB",
            operation_id=op_id,
            patient_id=patient_id,
        )
        rb_res = rollback_invitation_internal(payload=rb_req, db=db_mock)

        self.assertEqual(rb_res["status"], "rolled_back")
        self.assertEqual(invitation.used_count, 0)
        # Debe mantenerse EXPIRED, no reactivarse a ACTIVE
        self.assertEqual(invitation.status, "EXPIRED")


if __name__ == "__main__":
    unittest.main()
