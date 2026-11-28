"""
Suite de pruebas automatizadas QA para el Dashboard de Pagos del Odontólogo (O-044, O-045, O-030).
Verifica:
1. Endpoint principal /api/v1/finances/operations:
   - Resumen con INGRESOS HOY y POR COBRAR.
   - Lista consolidada de operaciones (Planes de cuotas, Presupuestos independientes y Órdenes clínicas).
   - Badges dinámicos de estado (SOLICITADO, EN PROCESO x/y, PAGADO, CANCELADO).
2. Búsqueda dinámica en vivo:
   - Recálculo dinámico de INGRESOS HOY y POR COBRAR cuando se filtra por un paciente (Figma O-044 / Anthony Loarte).
   - Restauración a los totales de la clínica al limpiar la búsqueda.
3. Filtros avanzados O-045:
   - Filtro por rango de fechas (Hoy, 7 días, Este mes, Personalizado).
   - Filtro por estado de pago (PAGADO, EN_PROCESO, SOLICITADO, CANCELADO).
   - Filtro por método de pago (Cuotas, Tarjeta, Yape).
4. Operaciones de Cancelación y Restauración:
   - Cancelar operación pendiente o en proceso.
   - Restaurar operación cancelada.
5. Perfil Financiero del Paciente O-030:
   - Resumen de Total Pagado y Deuda Pendiente.
   - Cronograma de cuotas activas con estado (PAGADA, SOLICITADA, PENDIENTE, VENCIDA).
   - Órdenes clínicas independientes.
   - Historial de transacciones de pago.
6. Recordatorio de pago:
   - Envío de recordatorio vía chat clínico y notificación al paciente.
"""
import os
import openpyxl
import httpx
import pytest

GATEWAY_QA_URL = os.environ.get("GATEWAY_QA_URL", "http://localhost:8005")
EXCEL_PATH = r"C:\Project\DentiScan_Secure\CUENTAS_QA_DENTISCAN.xlsx"
CONTROLLED_DENTIST_EMAIL = "dr.controlled.qa@dentiscan.pe"


def get_controlled_dentist_password():
    wb = openpyxl.load_workbook(EXCEL_PATH, data_only=True)
    sheet = wb.active
    for row in sheet.iter_rows(values_only=True):
        if row and len(row) >= 5 and str(row[3]).strip() == CONTROLLED_DENTIST_EMAIL:
            return str(row[4]).strip()
    raise RuntimeError(f"Contraseña no encontrada para {CONTROLLED_DENTIST_EMAIL} en {EXCEL_PATH}")


@pytest.fixture(scope="module")
def dentist_auth():
    pwd = get_controlled_dentist_password()
    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=15.0) as client:
        resp = client.post("/api/v1/auth/login", json={"email": CONTROLLED_DENTIST_EMAIL, "password": pwd})
        assert resp.status_code == 200, f"Error al iniciar sesión: {resp.text}"
        data = resp.json()
        token = data.get("access_token") or data.get("token")
        assert token, "Token de autenticación no recibido"
        return {"Authorization": f"Bearer {token}"}


class TestDentistPaymentsDashboardO044O045O030:

    def test_01_get_financial_operations_summary_and_list(self, dentist_auth):
        """O-044: Verifica la carga de operaciones y resumen financiero de la clínica."""
        with httpx.Client(base_url=GATEWAY_QA_URL, timeout=15.0) as client:
            resp = client.get("/api/v1/finances/operations", headers=dentist_auth)
            assert resp.status_code == 200, f"Error en endpoint: {resp.text}"
            data = resp.json()

            assert "summary" in data
            assert "operations" in data

            summary = data["summary"]
            assert "ingresos_hoy" in summary
            assert "por_cobrar" in summary
            assert isinstance(summary["ingresos_hoy"], (int, float))
            assert isinstance(summary["por_cobrar"], (int, float))

            ops = data["operations"]
            assert isinstance(ops, list)
            assert len(ops) > 0, "Debe haber operaciones financieras para la clínica controlada"

            first_op = ops[0]
            assert "id" in first_op
            assert "patient_name" in first_op
            assert "concept" in first_op
            assert "total_amount" in first_op
            assert "status" in first_op
            assert first_op["status"] in ("SOLICITADO", "EN_PROCESO", "PAGADO", "CANCELADO")

    def test_02_dynamic_search_recalculates_patient_metrics(self, dentist_auth):
        """O-044 / Anthony Loarte: La búsqueda dinámica recalcula INGRESOS HOY y POR COBRAR por paciente."""
        with httpx.Client(base_url=GATEWAY_QA_URL, timeout=15.0) as client:
            # 1. Obtener totales globales
            resp_all = client.get("/api/v1/finances/operations", headers=dentist_auth)
            assert resp_all.status_code == 200
            data_all = resp_all.json()
            global_por_cobrar = data_all["summary"]["por_cobrar"]

            # 2. Buscar por un paciente específico que tiene cuotas (ej: prueba06)
            resp_patient = client.get("/api/v1/finances/operations?search=prueba06", headers=dentist_auth)
            assert resp_patient.status_code == 200
            data_patient = resp_patient.json()
            summary_patient = data_patient["summary"]

            # Debe identificar al paciente filtrado
            assert summary_patient["filtered_patient_name"] is not None
            assert "prueba06" in summary_patient["filtered_patient_name"].lower()

            # El monto por cobrar del paciente debe ser menor o igual al global de la clínica
            assert summary_patient["por_cobrar"] <= global_por_cobrar
            assert summary_patient["por_cobrar"] > 0.0

            # Todas las operaciones deben corresponder al paciente
            for op in data_patient["operations"]:
                assert "prueba06" in op["patient_name"].lower()

    def test_03_payment_status_filter_o045(self, dentist_auth):
        """O-045: Filtro por estado de pago (PAGADO, EN_PROCESO, SOLICITADO)."""
        with httpx.Client(base_url=GATEWAY_QA_URL, timeout=15.0) as client:
            # Filtro EN_PROCESO
            resp = client.get("/api/v1/finances/operations?status_filter=EN_PROCESO", headers=dentist_auth)
            assert resp.status_code == 200
            data = resp.json()
            for op in data["operations"]:
                assert op["status"] == "EN_PROCESO"

            # Filtro PAGADO
            resp_pagado = client.get("/api/v1/finances/operations?status_filter=PAGADO", headers=dentist_auth)
            assert resp_pagado.status_code == 200
            data_pagado = resp_pagado.json()
            for op in data_pagado["operations"]:
                assert op["status"] == "PAGADO"

    def test_04_payment_method_filter_o045(self, dentist_auth):
        """O-045: Filtro por método de pago (Cuotas, Tarjeta, Yape)."""
        with httpx.Client(base_url=GATEWAY_QA_URL, timeout=15.0) as client:
            resp = client.get("/api/v1/finances/operations?payment_method=CUOTAS", headers=dentist_auth)
            assert resp.status_code == 200
            data = resp.json()
            for op in data["operations"]:
                assert "CUOTAS" in op["payment_method"].upper()

    def test_05_date_range_filter_o045(self, dentist_auth):
        """O-045: Filtro por rango de fechas (7_dias, este_mes)."""
        with httpx.Client(base_url=GATEWAY_QA_URL, timeout=15.0) as client:
            resp = client.get("/api/v1/finances/operations?date_range=este_mes", headers=dentist_auth)
            assert resp.status_code == 200
            data = resp.json()
            assert isinstance(data["operations"], list)

    def test_06_patient_financial_profile_o030(self, dentist_auth):
        """O-030: Perfil financiero detallado del paciente (Anthony Loarte / prueba06)."""
        with httpx.Client(base_url=GATEWAY_QA_URL, timeout=15.0) as client:
            # Obtener ID de paciente desde una operación existente
            resp_ops = client.get("/api/v1/finances/operations?search=prueba06", headers=dentist_auth)
            assert resp_ops.status_code == 200
            ops = resp_ops.json()["operations"]
            assert len(ops) > 0
            patient_id = ops[0]["patient_id"]

            resp_prof = client.get(f"/api/v1/patients/{patient_id}/finances", headers=dentist_auth)
            assert resp_prof.status_code == 200, f"Error en perfil: {resp_prof.text}"
            prof = resp_prof.json()

            assert "patient_id" in prof
            assert "patient_name" in prof
            assert "case_number" in prof
            assert "total_paid" in prof
            assert "pending_debt" in prof
            assert "treatment_plans" in prof
            assert "installment_plans" in prof
            assert "clinical_orders" in prof
            assert "transactions" in prof

            # Verificar planes de cuotas
            assert len(prof["installment_plans"]) > 0
            plan = prof["installment_plans"][0]
            assert "schedule" in plan
            assert len(plan["schedule"]) > 0

            # Verificar badges y botones de recordar
            for ins in plan["schedule"]:
                assert ins["status"] in ("PAGADA", "SOLICITADA", "PENDIENTE", "VENCIDA")
                if ins["status"] in ("SOLICITADA", "PENDIENTE", "VENCIDA"):
                    assert ins["can_remind"] is True
                else:
                    assert ins["can_remind"] is False

    def test_07_remind_payment_notification(self, dentist_auth):
        """O-030: Enviar recordatorio de pago a paciente."""
        with httpx.Client(base_url=GATEWAY_QA_URL, timeout=15.0) as client:
            # Buscar una cuota pendiente
            resp_ops = client.get("/api/v1/finances/operations?search=prueba06", headers=dentist_auth)
            patient_id = resp_ops.json()["operations"][0]["patient_id"]

            resp_prof = client.get(f"/api/v1/patients/{patient_id}/finances", headers=dentist_auth)
            prof = resp_prof.json()
            plan = prof["installment_plans"][0]
            pending_ins = next((i for i in plan["schedule"] if i["can_remind"]), None)
            assert pending_ins is not None, "Debe haber una cuota con opción de recordar"

            payload = {
                "patient_id": patient_id,
                "item_type": "INSTALLMENT",
                "item_id": pending_ins["id"],
                "amount": pending_ins["amount"],
                "concept": f"Cuota {pending_ins['installment_number']} de {pending_ins['total_installments']} - {plan['plan_title']}",
            }

            resp_remind = client.post(
                f"/api/v1/patients/{patient_id}/remind-payment",
                headers=dentist_auth,
                json=payload,
            )
            assert resp_remind.status_code == 200, f"Error en recordatorio: {resp_remind.text}"
            res_data = resp_remind.json()
            assert res_data.get("status") == "SUCCESS"

    def test_08_cancel_and_restore_operation(self, dentist_auth):
        """O-044: Cancelación y restauración segura de una operación."""
        with httpx.Client(base_url=GATEWAY_QA_URL, timeout=15.0) as client:
            # Buscar una operación cancelable
            resp = client.get("/api/v1/finances/operations?search=prueba06", headers=dentist_auth)
            ops = resp.json()["operations"]
            cancelable_op = next((o for o in ops if o["can_cancel"]), None)
            assert cancelable_op is not None, "Debe haber al menos una operación cancelable"

            op_id = cancelable_op["id"]
            op_type = cancelable_op["operation_type"]

            # 1. Cancelar
            cancel_resp = client.post(
                f"/api/v1/finances/operations/{op_id}/cancel",
                headers=dentist_auth,
                json={"operation_type": op_type, "reason": "Prueba QA automatizada"},
            )
            assert cancel_resp.status_code == 200, f"Error al cancelar: {cancel_resp.text}"

            # Verificar que cambió a CANCELADO
            resp_after = client.get(f"/api/v1/finances/operations?search={op_id[:8]}", headers=dentist_auth)
            op_cancelled = next((o for o in resp_after.json()["operations"] if o["id"] == op_id), None)
            assert op_cancelled is not None
            assert op_cancelled["status"] == "CANCELADO"
            assert op_cancelled["can_restore"] is True

            # 2. Restaurar
            restore_resp = client.post(
                f"/api/v1/finances/operations/{op_id}/restore",
                headers=dentist_auth,
                json={"operation_type": op_type},
            )
            assert restore_resp.status_code == 200, f"Error al restaurar: {restore_resp.text}"

            # Verificar que restauró
            resp_restored = client.get(f"/api/v1/finances/operations?search={op_id[:8]}", headers=dentist_auth)
            op_res = next((o for o in resp_restored.json()["operations"] if o["id"] == op_id), None)
            assert op_res is not None
            assert op_res["status"] in ("SOLICITADO", "EN_PROCESO")
            assert op_res["can_cancel"] is True
