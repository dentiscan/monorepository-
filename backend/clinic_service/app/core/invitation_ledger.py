import threading
import uuid
from datetime import datetime, timezone
from typing import Optional, Dict


class RedemptionRecord:
    def __init__(
        self,
        operation_id: uuid.UUID,
        invitation_id: uuid.UUID,
        patient_id: Optional[uuid.UUID],
        code: str,
    ):
        self.operation_id = operation_id
        self.invitation_id = invitation_id
        self.patient_id = patient_id
        self.code = code.strip().upper()
        self.status = "REDEEMED"  # 'REDEEMED' | 'COMPENSATED'
        self.created_at = datetime.now(timezone.utc)
        self.compensated_at: Optional[datetime] = None


class InvitationOperationLedger:
    """
    Libro mayor en memoria (Thread-safe) de canjes y compensaciones de invitaciones.
    Garantiza:
    1. Que cada reversión corresponda exactamente a un canje identificable por operation_id.
    2. Que dos operaciones concurrentes no reviertan el canje de otro paciente.
    3. Que las solicitudes de compensación repetidas (reintentos) no descuenten múltiples veces.
    """
    _instance = None
    _lock = threading.Lock()

    def __new__(cls):
        if not cls._instance:
            with cls._lock:
                if not cls._instance:
                    cls._instance = super().__new__(cls)
                    cls._instance._records = {}
        return cls._instance

    def record_redemption(
        self,
        operation_id: uuid.UUID,
        invitation_id: uuid.UUID,
        patient_id: Optional[uuid.UUID],
        code: str,
    ) -> RedemptionRecord:
        with self._lock:
            op_key = str(operation_id)
            if op_key in self._records:
                return self._records[op_key]
            record = RedemptionRecord(operation_id, invitation_id, patient_id, code)
            self._records[op_key] = record
            return record

    def get_redemption(self, operation_id: uuid.UUID) -> Optional[RedemptionRecord]:
        with self._lock:
            return self._records.get(str(operation_id))

    def find_active_by_patient_and_invitation(
        self,
        patient_id: uuid.UUID,
        invitation_id: uuid.UUID,
    ) -> Optional[RedemptionRecord]:
        with self._lock:
            p_str = str(patient_id)
            inv_str = str(invitation_id)
            for record in self._records.values():
                if (
                    record.patient_id
                    and str(record.patient_id) == p_str
                    and str(record.invitation_id) == inv_str
                    and record.status == "REDEEMED"
                ):
                    return record
            return None

    def mark_compensated(self, operation_id: uuid.UUID) -> Optional[RedemptionRecord]:
        with self._lock:
            op_key = str(operation_id)
            record = self._records.get(op_key)
            if record and record.status == "REDEEMED":
                record.status = "COMPENSATED"
                record.compensated_at = datetime.now(timezone.utc)
            return record

    def clear(self):
        """Método para reinicio limpio en entornos de pruebas unitarias aisladas."""
        with self._lock:
            self._records.clear()


invitation_ledger = InvitationOperationLedger()

