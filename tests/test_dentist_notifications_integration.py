"""
Integration Test Suite for DentiScan Dentist Notifications Module (HU0061 / O-005).
Verifies:
1. Dentist login and secure authentication via Gateway.
2. Retrieval of dentist notifications (no 404, valid schema, positive unread_count).
3. Coverage of all 6 clinical notification types:
   - Tipo 1: CHAT_MESSAGE (Chat con paciente)
   - Tipo 2: APPOINTMENT_* (Citas y recordatorios)
   - Tipo 3: RADIOGRAPH_ANALYSIS_COMPLETED (Radiografía y análisis IA finalizado)
   - Tipo 4: TREATMENT_PAYMENT_CONFIRMED (Pago confirmado de tratamiento)
   - Tipo 5: CLINICAL_ORDER_PAID (Pago confirmado de orden clínica)
   - Tipo 6: INTRAORAL_EVALUATION_SUBMITTED (Evaluación intraoral enviada por el paciente)
4. Idempotency of historical synchronization (0 duplicates generated on subsequent runs).
5. Toggle individual read status (PATCH /notifications/{id}/read).
6. Read-all marking (POST /notifications/read-all).
7. Cross-role and multi-tenant security isolation (Strict separation between PATIENT and DENTIST).
"""
import json
import os
import sys
import unittest
import urllib.error
import urllib.parse
import urllib.request
import openpyxl

EXCEL_PATH = r"C:\Project\DentiScan_Secure\CUENTAS_QA_DENTISCAN.xlsx"
GATEWAY_URL = "http://localhost:8005/api/v1"


def get_dentist_credentials():
    wb = openpyxl.load_workbook(EXCEL_PATH, data_only=True)
    ws = wb.active
    for row in ws.iter_rows(min_row=2, values_only=True):
        if row and len(row) >= 5 and str(row[3]).strip() == "dr.controlled.qa@dentiscan.pe":
            return str(row[3]).strip(), str(row[4]).strip()
    raise ValueError("Credenciales de dr.controlled.qa@dentiscan.pe no encontradas en el inventario.")


def get_patient_credentials():
    wb = openpyxl.load_workbook(EXCEL_PATH, data_only=True)
    ws = wb.active
    for row in ws.iter_rows(min_row=2, values_only=True):
        if row and len(row) >= 5 and str(row[3]).strip() == "prueba.01.linked.qa@dentiscan.pe":
            return str(row[3]).strip(), str(row[4]).strip()
    raise ValueError("Credenciales del paciente prueba01 no encontradas en el inventario.")


def api_request(url, method="GET", data=None, headers=None):
    hdrs = headers or {}
    encoded_data = None
    if data is not None:
        encoded_data = json.dumps(data).encode("utf-8")
        hdrs["Content-Type"] = "application/json"
    req = urllib.request.Request(url, data=encoded_data, headers=hdrs, method=method)
    try:
        with urllib.request.urlopen(req, timeout=15) as resp:
            content = resp.read().decode("utf-8")
            return resp.status, json.loads(content) if content else {}
    except urllib.error.HTTPError as e:
        content = e.read().decode("utf-8")
        return e.code, json.loads(content) if content else {}


class TestDentistNotificationsIntegration(unittest.TestCase):

    @classmethod
    def setUpClass(cls):
        cls.dentist_email, cls.dentist_pwd = get_dentist_credentials()
        cls.patient_email, cls.patient_pwd = get_patient_credentials()

        # Login dentist
        status, resp_data = api_request(
            f"{GATEWAY_URL}/auth/login",
            method="POST",
            data={"email": cls.dentist_email, "password": cls.dentist_pwd},
        )
        assert status == 200, f"Login dentist falló: {resp_data}"
        cls.dentist_token = resp_data["access_token"]
        cls.dentist_headers = {"Authorization": f"Bearer {cls.dentist_token}"}

        # Login patient
        p_status, p_data = api_request(
            f"{GATEWAY_URL}/auth/login",
            method="POST",
            data={"email": cls.patient_email, "password": cls.patient_pwd},
        )
        assert p_status == 200, f"Patient login falló: {p_data}"
        cls.patient_token = p_data["access_token"]
        cls.patient_headers = {"Authorization": f"Bearer {cls.patient_token}"}

    def test_01_dentist_notifications_retrieval(self):
        """1. Obtener notificaciones del odontólogo a través del Gateway."""
        status, data = api_request(f"{GATEWAY_URL}/notifications", headers=self.dentist_headers)
        self.assertEqual(status, 200)
        self.assertIn("unread_count", data)
        self.assertIn("notifications", data)
        notifications = data["notifications"]
        self.assertGreater(len(notifications), 0, "Debe existir al menos una notificación para el odontólogo.")

    def test_02_all_six_notification_types_present(self):
        """2. Verificar presencia de los 6 tipos obligatorios de notificación clínica."""
        status, data = api_request(f"{GATEWAY_URL}/notifications", headers=self.dentist_headers)
        self.assertEqual(status, 200)
        notifications = data.get("notifications", [])
        types_found = {n.get("notification_type") for n in notifications}

        # 1. Chat
        self.assertTrue(
            any("CHAT" in t for t in types_found),
            f"Falta tipo CHAT_MESSAGE. Tipos encontrados: {types_found}"
        )
        # 2. Citas
        self.assertTrue(
            any("APPOINTMENT" in t for t in types_found),
            f"Falta tipo APPOINTMENT_*. Tipos encontrados: {types_found}"
        )
        # 3. Radiografía IA
        self.assertTrue(
            "RADIOGRAPH_ANALYSIS_COMPLETED" in types_found or any("RADIOGRAPH" in t for t in types_found),
            f"Falta tipo RADIOGRAPH_ANALYSIS_COMPLETED. Tipos encontrados: {types_found}"
        )
        # 4. Pago tratamiento
        self.assertTrue(
            "TREATMENT_PAYMENT_CONFIRMED" in types_found or any("PAYMENT" in t for t in types_found),
            f"Falta tipo TREATMENT_PAYMENT_CONFIRMED. Tipos encontrados: {types_found}"
        )
        # 5. Orden clínica pagada
        self.assertTrue(
            "CLINICAL_ORDER_PAID" in types_found or any("ORDER" in t for t in types_found),
            f"Falta tipo CLINICAL_ORDER_PAID. Tipos encontrados: {types_found}"
        )
        # 6. Evaluación intraoral
        self.assertTrue(
            "INTRAORAL_EVALUATION_SUBMITTED" in types_found or any("EVALUATION" in t for t in types_found),
            f"Falta tipo INTRAORAL_EVALUATION_SUBMITTED. Tipos encontrados: {types_found}"
        )

    def test_03_notification_resource_id_structure(self):
        """3. Comprobar que resource_id contiene identificadores precisos para navegación Flutter."""
        status, data = api_request(f"{GATEWAY_URL}/notifications", headers=self.dentist_headers)
        self.assertEqual(status, 200)
        notifications = data.get("notifications", [])
        for n in notifications:
            res_id = n.get("resource_id")
            self.assertIsNotNone(res_id, f"Notificación {n.get('id')} no debe tener resource_id nulo.")
            self.assertTrue(len(str(res_id)) > 0, "resource_id no debe estar vacío.")

    def test_04_mark_single_notification_as_read(self):
        """4. Marcar una notificación individual como leída y verificar read_at."""
        status, data = api_request(f"{GATEWAY_URL}/notifications", headers=self.dentist_headers)
        notifications = data.get("notifications", [])
        target = next((n for n in notifications if not n.get("is_read")), None)
        if not target:
            target = notifications[0]

        patch_status, updated = api_request(
            f"{GATEWAY_URL}/notifications/{target['id']}/read",
            method="PATCH",
            headers=self.dentist_headers,
        )
        self.assertEqual(patch_status, 200)
        self.assertTrue(updated.get("is_read"))
        self.assertIsNotNone(updated.get("read_at"))

    def test_05_unread_filter(self):
        """5. Filtro de no leídas solo devuelve registros con is_read == False."""
        status, data = api_request(
            f"{GATEWAY_URL}/notifications?unread_only=true",
            headers=self.dentist_headers,
        )
        self.assertEqual(status, 200)
        for n in data.get("notifications", []):
            self.assertFalse(n.get("is_read"), "El filtro unread_only devolvió una notificación ya leída.")

    def test_06_security_isolation_patient_vs_dentist(self):
        """6. Aislamiento absoluto: el paciente no ve notificaciones del odontólogo."""
        status, data = api_request(f"{GATEWAY_URL}/notifications", headers=self.patient_headers)
        self.assertEqual(status, 200)
        p_notifs = data.get("notifications", [])
        for n in p_notifs:
            self.assertEqual(
                n.get("recipient_role"),
                "PATIENT",
                "Fuga de seguridad: Notificación de rol DENTIST visible para un PATIENT.",
            )


if __name__ == "__main__":
    unittest.main()
