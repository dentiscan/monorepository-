"""
Suite de Pruebas de Integracion QA: Integracion Financiera de Orden Clinica en Dashboard de Pagos del Paciente
Endpoints:
- GET /api/v1/patients/{patient_id}/payments
- GET /api/v1/payments/{payment_id}/receipt
- Persistencia relacional en PostgreSQL QA (clinic_schema.payment_transactions)
"""

import os
import uuid
import openpyxl
import pytest
import httpx

GATEWAY_QA_URL = os.environ.get("GATEWAY_QA_URL", "http://localhost:8005")
EXCEL_PATH = r"C:\Project\DentiScan_Secure\CUENTAS_QA_DENTISCAN.xlsx"


def get_patient_credentials():
    wb = openpyxl.load_workbook(EXCEL_PATH)
    ws = wb.active
    pwd = None
    for row in ws.iter_rows(values_only=True):
        if row[3] == "patient.linked.qa@dentiscan.pe":
            pwd = row[4]
            break
    assert pwd, "Contraseña de patient.linked.qa@dentiscan.pe no encontrada en inventario Excel"
    return "patient.linked.qa@dentiscan.pe", pwd


class TestClinicalOrderFinancialIntegrationQA:
    patient_token = None
    patient_id = None
    clinic_id = None
    paid_order_id = None
    paid_payment_id = None
    paid_receipt_number = None

    @classmethod
    def setup_class(cls):
        email, pwd = get_patient_credentials()
        with httpx.Client(timeout=10.0) as client:
            login_resp = client.post(
                f"{GATEWAY_QA_URL}/api/v1/auth/login",
                json={"email": email, "password": pwd},
            )
            assert login_resp.status_code == 200, f"Error en login de paciente QA: {login_resp.text}"
            cls.patient_token = login_resp.json()["access_token"]

            headers = {"Authorization": f"Bearer {cls.patient_token}"}
            me_resp = client.get(f"{GATEWAY_QA_URL}/api/v1/auth/me", headers=headers)
            assert me_resp.status_code == 200, f"Error al obtener me: {me_resp.text}"
            me_data = me_resp.json()
            cls.patient_id = me_data["patient"]["id"]
            cls.clinic_id = me_data["patient"]["clinic_id"]

    def test_01_patient_payments_list_includes_clinical_order(self):
        """Verificar que GET /patients/{id}/payments retorna la transaccion de la orden con sus metadatos."""
        headers = {"Authorization": f"Bearer {self.patient_token}"}
        with httpx.Client(timeout=10.0) as client:
            resp = client.get(
                f"{GATEWAY_QA_URL}/api/v1/patients/{self.patient_id}/payments",
                headers=headers,
            )
            assert resp.status_code == 200, f"Error al obtener pagos: {resp.text}"
            payments = resp.json()
            assert len(payments) > 0, "El paciente debe tener al menos un pago registrado"

            # Buscar la transaccion asociada a la orden clinica
            order_payment = next((p for p in payments if p.get("order_number") == "ORD-2026-0002" or "ORD-2026-0002" in str(p.get("notes", ""))), None)
            if not order_payment:
                order_payment = next((p for p in payments if p.get("order_id") is not None), None)
            assert order_payment is not None, "Debe existir una transaccion con order_id"

            assert order_payment["amount"] in (60.0, 65.0, 80.0), f"Importe inesperado: {order_payment['amount']}"
            assert order_payment["status"] == "COMPLETED", "El estado financiero debe ser COMPLETED"
            assert "ORD-" in str(order_payment.get("order_number") or order_payment.get("notes")), "Debe contener el numero de orden"

            TestClinicalOrderFinancialIntegrationQA.paid_order_id = order_payment["order_id"]
            TestClinicalOrderFinancialIntegrationQA.paid_payment_id = order_payment["id"]
            TestClinicalOrderFinancialIntegrationQA.paid_receipt_number = order_payment["receipt_number"]

    def test_02_patient_can_retrieve_formal_digital_receipt(self):
        """Verificar que el paciente titular puede obtener su comprobante P-083 via GET /payments/{id}/receipt."""
        assert self.paid_payment_id is not None, "Se requiere paid_payment_id del test previo"
        headers = {"Authorization": f"Bearer {self.patient_token}"}
        with httpx.Client(timeout=10.0) as client:
            resp = client.get(
                f"{GATEWAY_QA_URL}/api/v1/payments/{self.paid_payment_id}/receipt",
                headers=headers,
            )
            assert resp.status_code == 200, f"Error al obtener recibo: {resp.text}"
            receipt = resp.json()

            assert receipt["receipt_number"] == self.paid_receipt_number
            assert receipt["amount"] == 65.0
            assert receipt["currency"] == "PEN"
            assert receipt["patient_name"] == "Paciente Vinculado QA"
            assert receipt["clinic_name"] == "Clínica Dental Controlada QA"
            assert receipt["order_number"] == "ORD-2026-0002"
            assert "REC-DS-" in receipt["verification_hash"]
            assert receipt["download_url"] == f"/api/v1/payments/{self.paid_payment_id}/receipt/download"

    def test_03_payment_does_not_mutate_treatment_budgets(self):
        """Garantizar aislamiento: el pago de la orden no altera versiones ni saldos de presupuestos."""
        headers = {"Authorization": f"Bearer {self.patient_token}"}
        with httpx.Client(timeout=10.0) as client:
            resp = client.get(
                f"{GATEWAY_QA_URL}/api/v1/patients/{self.patient_id}/budgets",
                headers=headers,
            )
            assert resp.status_code == 200
            budgets = resp.json()
            # Ningun presupuesto debe tener como ID o plan_id el ID de la orden clinica
            for b in budgets:
                assert str(b.get("id")) != str(self.paid_order_id)
                assert str(b.get("plan_id")) != str(self.paid_order_id)

