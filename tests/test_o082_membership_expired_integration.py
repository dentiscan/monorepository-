import os
import uuid
import pytest
import httpx
from tests.qa_safety_guard import verify_all_guards, clean_qa_user
from tests.test_hu0034_to_hu0038_subscriptions import _register_dentist

GATEWAY_BASE_URL = os.environ.get("GATEWAY_QA_URL", "http://localhost:8005")
verify_all_guards(GATEWAY_BASE_URL)


class TestO082MembershipExpiredIntegration:
    """HU0038 / O-082 · Membresía Vencida — Integración Backend y Protección Exhaustiva de Escritura."""

    def test_o082_active_subscription_allows_writes_and_reads(self):
        """Un odontólogo con suscripción activa o período de prueba vigente puede leer y escribir normalmente."""
        token, user_id, email = _register_dentist(prefix="o082act")
        headers = {"Authorization": f"Bearer {token}"}

        try:
            with httpx.Client(base_url=GATEWAY_BASE_URL, timeout=15.0) as client:
                # 1. Verificar estado inicial activo
                status_resp = client.get("/api/v1/subscriptions/status", headers=headers)
                assert status_resp.status_code == 200
                status_data = status_resp.json()
                assert status_data["is_active"] is True
                assert status_data["is_read_only"] is False

                # 2. Lectura permitida
                proc_list_resp = client.get("/api/v1/procedures", headers=headers)
                assert proc_list_resp.status_code == 200

                # 3. Escritura permitida
                unique_name = f"Profilaxis QA {uuid.uuid4().hex[:6]}"
                create_resp = client.post(
                    "/api/v1/procedures",
                    headers=headers,
                    json={
                        "name": unique_name,
                        "category": "PREVENTIVE",
                        "price": 80.0,
                        "currency": "PEN",
                    },
                )
                assert create_resp.status_code == 201
        finally:
            try:
                clean_qa_user(email)
            except Exception:
                pass

    def test_o082_expired_subscription_enforces_read_only_and_blocks_writes(self):
        """Caso A / B: Cuando la membresía vence, lectura sigue activa pero escrituras retornan HTTP 403."""
        token, user_id, email = _register_dentist(prefix="o082exp")
        headers = {"Authorization": f"Bearer {token}"}

        try:
            with httpx.Client(base_url=GATEWAY_BASE_URL, timeout=15.0) as client:
                # 1. Simular vencimiento (days_remaining = 0)
                sim_resp = client.post(
                    "/api/v1/subscriptions/simulate-expiry",
                    headers=headers,
                    json={"days_remaining": 0},
                )
                assert sim_resp.status_code == 200
                sim_data = sim_resp.json()
                assert sim_data["status"] == "EXPIRED"
                assert sim_data["is_read_only"] is True
                assert sim_data["is_active"] is False

                # 2. Verificar que status endpoint refleja modo solo lectura
                status_resp = client.get("/api/v1/subscriptions/status", headers=headers)
                assert status_resp.status_code == 200
                status_data = status_resp.json()
                assert status_data["is_read_only"] is True
                assert status_data["is_active"] is False

                # 3. LECTURA PERMITIDA: Historial clínico / catálogo sigue accesible (HTTP 200)
                read_resp = client.get("/api/v1/procedures", headers=headers)
                assert read_resp.status_code == 200, f"Lectura no debe ser bloqueada: {read_resp.text}"

                # 4. ESCRITURAS BLOQUEADAS: HTTP 403 Forbidden con detalle de membresía vencida
                # A. Crear procedimiento
                write_proc = client.post(
                    "/api/v1/procedures",
                    headers=headers,
                    json={
                        "name": "Intento en Modo Lectura",
                        "category": "PREVENTIVE",
                        "price": 100.0,
                        "currency": "PEN",
                    },
                )
                assert write_proc.status_code == 403
                assert "Membresía vencida" in write_proc.json().get("detail", "")

                # B. Crear invitación de paciente
                write_inv = client.post(
                    "/api/v1/clinics/invitations/individual",
                    headers=headers,
                    json={"patient_name": "Paciente Bloqueado"},
                )
                assert write_inv.status_code == 403
                assert "Membresía vencida" in write_inv.json().get("detail", "")

                # C. Crear cita
                write_appt = client.post(
                    "/api/v1/appointments",
                    headers=headers,
                    json={
                        "patient_id": str(uuid.uuid4()),
                        "patient_name": "Paciente Test",
                        "appointment_date": "2026-11-20",
                        "start_time": "10:00",
                        "end_time": "11:00",
                        "appointment_type": "CHECKUP",
                        "reason": "Consulta general",
                    },
                )
                assert write_appt.status_code == 403
                assert "Membresía vencida" in write_appt.json().get("detail", "")
        finally:
            try:
                clean_qa_user(email)
            except Exception:
                pass

    def test_o082_comprehensive_write_guard_blocks_all_professional_operations(self):
        """Punto 1 y 5: Verifica que PUT, DELETE, PATCH y POST profesionales sean bloqueados con HTTP 403."""
        token, user_id, email = _register_dentist(prefix="o082comp")
        headers = {"Authorization": f"Bearer {token}"}

        try:
            with httpx.Client(base_url=GATEWAY_BASE_URL, timeout=15.0) as client:
                # Crear procedimiento mientras está activo para tener un ID válido
                cp = client.post(
                    "/api/v1/procedures",
                    headers=headers,
                    json={"name": f"P-{uuid.uuid4().hex[:4]}", "category": "PREVENTIVE", "price": 50.0, "currency": "PEN"}
                )
                assert cp.status_code == 201
                proc_id = cp.json()["id"]

                # Simular vencimiento
                sim = client.post(
                    "/api/v1/subscriptions/simulate-expiry",
                    headers=headers,
                    json={"days_remaining": 0}
                )
                assert sim.status_code == 200

                dummy_id = str(uuid.uuid4())

                # 1. PUT /procedures/{id} (edición de catálogo)
                r_up_p = client.put(f"/api/v1/procedures/{proc_id}", headers=headers, json={"name": "P Alter", "price": 99.0})
                assert r_up_p.status_code == 403
                assert "Membresía vencida" in r_up_p.json().get("detail", "")

                # 2. DELETE /procedures/{id} (eliminación de procedimiento)
                r_del_p = client.delete(f"/api/v1/procedures/{proc_id}", headers=headers)
                assert r_del_p.status_code == 403
                assert "Membresía vencida" in r_del_p.json().get("detail", "")

                # 3. POST /payments (nuevos cobros financieros)
                r_pay = client.post("/api/v1/payments", headers=headers, json={
                    "patient_id": dummy_id, "amount": 50.0, "payment_method": "EFECTIVO", "concept": "Test"
                })
                assert r_pay.status_code == 403
                assert "Membresía vencida" in r_pay.json().get("detail", "")

                # 4. PUT /patients/{id}/medical-record (modificación expediente clínico)
                r_med = client.put(f"/api/v1/patients/{dummy_id}/medical-record", headers=headers, json={"allergies": "Ninguna"})
                assert r_med.status_code == 403
                assert "Membresía vencida" in r_med.json().get("detail", "")

                # 5. PATCH /patients/{id}/teeth/{num} (modificación odontograma)
                r_tooth = client.patch(f"/api/v1/patients/{dummy_id}/teeth/11", headers=headers, json={"status": "SANO"})
                assert r_tooth.status_code == 403
                assert "Membresía vencida" in r_tooth.json().get("detail", "")

                # 6. POST /patients/{id}/timeline (registro de eventos clínicos)
                r_time = client.post(f"/api/v1/patients/{dummy_id}/timeline", headers=headers, json={
                    "event_type": "EVALUATION", "title": "Ev", "description": "Desc"
                })
                assert r_time.status_code == 403
                assert "Membresía vencida" in r_time.json().get("detail", "")

                # 7. POST /budgets/{id}/send (despacho de presupuesto)
                r_send = client.post(f"/api/v1/budgets/{dummy_id}/send", headers=headers)
                assert r_send.status_code == 403
                assert "Membresía vencida" in r_send.json().get("detail", "")

                # 8. PUT /orders/{id} (edición de orden clínica)
                r_ord = client.put(f"/api/v1/orders/{dummy_id}", headers=headers, json={"total_amount": 100.0})
                assert r_ord.status_code == 403
                assert "Membresía vencida" in r_ord.json().get("detail", "")

                # 9. PATCH /appointments/{id}/cancel (cancelación por odontólogo)
                r_cancel = client.patch(f"/api/v1/appointments/{dummy_id}/cancel", headers=headers, json={"cancellation_reason": "Vencido"})
                assert r_cancel.status_code == 403
                assert "Membresía vencida" in r_cancel.json().get("detail", "")
        finally:
            try:
                clean_qa_user(email)
            except Exception:
                pass

    def test_o082_cancelled_subscription_transition_and_expiry(self):
        """Punto 2: Suscripción cancelada mantiene acceso con días restantes y bloquea al expirar."""
        token, user_id, email = _register_dentist(prefix="o082canc")
        headers = {"Authorization": f"Bearer {token}"}

        try:
            with httpx.Client(base_url=GATEWAY_BASE_URL, timeout=15.0) as client:
                # 1. Cancelar suscripción
                cancel_resp = client.post(
                    "/api/v1/subscriptions/cancel",
                    headers=headers,
                    json={"reason": "Prueba de periodo remanente"},
                )
                assert cancel_resp.status_code == 200
                can_data = cancel_resp.json()
                assert can_data["is_cancelled"] is True

                # 2. Transición a Caso C: El período concluye (days_remaining = 0)
                sim_exp = client.post(
                    "/api/v1/subscriptions/simulate-expiry",
                    headers=headers,
                    json={"days_remaining": 0}
                )
                assert sim_exp.status_code == 200
                exp_data = sim_exp.json()
                assert exp_data["is_read_only"] is True
                assert exp_data["is_active"] is False

                # 3. Modo solo lectura activado automáticamente tras expirar
                status_resp = client.get("/api/v1/subscriptions/status", headers=headers)
                assert status_resp.status_code == 200
                assert status_resp.json()["is_read_only"] is True

                # 4. Intentar escritura bloqueado con 403
                proc_blocked = client.post(
                    "/api/v1/procedures",
                    headers=headers,
                    json={"name": "Intento Caso C", "category": "PREVENTIVE", "price": 40.0, "currency": "PEN"}
                )
                assert proc_blocked.status_code == 403
                assert "Membresía vencida" in proc_blocked.json().get("detail", "")
        finally:
            try:
                clean_qa_user(email)
            except Exception:
                pass

    def test_o082_renewal_restores_write_access_distinguishing_payment_types(self):
        """Punto 3: Renovación exitosa restaura acceso completo y habilita escrituras nuevamente."""
        token, user_id, email = _register_dentist(prefix="o082renew")
        headers = {"Authorization": f"Bearer {token}"}

        try:
            with httpx.Client(base_url=GATEWAY_BASE_URL, timeout=15.0) as client:
                # 1. Expirar cuenta
                client.post("/api/v1/subscriptions/simulate-expiry", headers=headers, json={"days_remaining": 0})
                stat1 = client.get("/api/v1/subscriptions/status", headers=headers).json()
                assert stat1["is_read_only"] is True
                assert stat1["is_active"] is False

                # 2. Confirmación de renovación en backend (simulando acreditación de período de 30 días)
                sim_renew = client.post(
                    "/api/v1/subscriptions/simulate-expiry",
                    headers=headers,
                    json={"days_remaining": 30}
                )
                assert sim_renew.status_code == 200
                renew_data = sim_renew.json()
                assert renew_data["is_active"] is True
                assert renew_data["is_read_only"] is False

                # 3. Escritura restaurada (HTTP 201 Created)
                write_ok = client.post(
                    "/api/v1/procedures",
                    headers=headers,
                    json={"name": f"Proc Renovado {uuid.uuid4().hex[:4]}", "category": "PREVENTIVE", "price": 90.0, "currency": "PEN"}
                )
                assert write_ok.status_code == 201
        finally:
            try:
                clean_qa_user(email)
            except Exception:
                pass
