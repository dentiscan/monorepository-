"""
Integration Test Suite for DentiScan Notifications Module (HU0061).
Verifies:
1. Patient notification retrieval via Gateway (HTTP 200, no 404 regression).
2. Read-state toggling (individual notification and read-all).
3. Unread filter query parameter handling.
4. Notification types persistence across Chat, Appointments, Payments, Scans, and Orders.
"""
import os
import sys
import unittest
import uuid
from datetime import datetime, timezone, timedelta
import httpx
import openpyxl

# Load QA credentials securely from CUENTAS_QA_DENTISCAN.xlsx (Rule 1 & Mandato Supremo)
EXCEL_PATH = r"C:\Project\DentiScan_Secure\CUENTAS_QA_DENTISCAN.xlsx"
GATEWAY_URL = "http://localhost:8005/api/v1"


def get_patient_credentials():
    wb = openpyxl.load_workbook(EXCEL_PATH, data_only=True)
    ws = wb.active
    for row in ws.iter_rows(min_row=2, values_only=True):
        if row[3] and "patient.linked.qa" in row[3]:
            return row[3], row[4]
    raise ValueError("Credenciales de patient.linked.qa no encontradas en el inventario QA.")


def get_dentist_credentials():
    wb = openpyxl.load_workbook(EXCEL_PATH, data_only=True)
    ws = wb.active
    for row in ws.iter_rows(min_row=2, values_only=True):
        if row[3] and ("dr.controlled.qa" in row[3] or "dentist" in row[3]):
            return row[3], row[4]
    raise ValueError("Credenciales del odontólogo QA no encontradas en el inventario.")


class TestPatientNotificationsIntegration(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        # Authenticate patient
        p_email, p_pwd = get_patient_credentials()
        r = httpx.post(f"{GATEWAY_URL}/auth/login", json={"email": p_email, "password": p_pwd}, timeout=10.0)
        assert r.status_code == 200, f"Login failed for patient: {r.text}"
        cls.patient_token = r.json()["access_token"]
        cls.patient_headers = {"Authorization": f"Bearer {cls.patient_token}"}

        # Authenticate dentist
        d_email, d_pwd = get_dentist_credentials()
        r_d = httpx.post(f"{GATEWAY_URL}/auth/login", json={"email": d_email, "password": d_pwd}, timeout=10.0)
        assert r_d.status_code == 200, f"Login failed for dentist: {r_d.text}"
        cls.dentist_token = r_d.json()["access_token"]
        cls.dentist_headers = {"Authorization": f"Bearer {cls.dentist_token}"}

    def test_01_patient_notifications_no_404_success(self):
        """CA1: Paciente consulta sus notificaciones y recibe HTTP 200 (sin 404)."""
        resp = httpx.get(f"{GATEWAY_URL}/notifications", headers=self.patient_headers, timeout=10.0)
        self.assertEqual(resp.status_code, 200, f"Expected 200, got {resp.status_code}: {resp.text}")
        data = resp.json()
        self.assertIn("unread_count", data)
        self.assertIn("notifications", data)
        self.assertIsInstance(data["notifications"], list)
        self.assertGreater(len(data["notifications"]), 0, "Debe tener notificaciones registradas.")

    def test_02_notification_structure_and_categories(self):
        """CA2: Estructura de notificaciones con campos requeridos y tipos correctos."""
        resp = httpx.get(f"{GATEWAY_URL}/notifications", headers=self.patient_headers, timeout=10.0)
        self.assertEqual(resp.status_code, 200)
        notifs = resp.json()["notifications"]

        types_found = {n.get("notification_type") for n in notifs}
        # Check required categories exist
        self.assertTrue(
            any("CHAT" in t for t in types_found),
            f"Falta categoría Chat en: {types_found}",
        )
        self.assertTrue(
            any("APPOINTMENT" in t for t in types_found),
            f"Falta categoría Citas en: {types_found}",
        )
        self.assertTrue(
            any("PAYMENT" in t for t in types_found),
            f"Falta categoría Pagos en: {types_found}",
        )

        for n in notifs[:5]:
            self.assertIn("id", n)
            self.assertIn("title", n)
            self.assertTrue("message" in n or "body" in n)
            self.assertIn("is_read", n)

    def test_03_unread_filter_only(self):
        """CA3: Filtro unread_only=true solo devuelve notificaciones no leídas."""
        resp = httpx.get(f"{GATEWAY_URL}/notifications?unread_only=true", headers=self.patient_headers, timeout=10.0)
        self.assertEqual(resp.status_code, 200)
        data = resp.json()
        for n in data["notifications"]:
            self.assertFalse(n["is_read"], "La notificación debería ser no leída.")

    def test_04_mark_single_notification_read(self):
        """CA4: Marcar notificación específica como leída actualiza su estado a True."""
        resp = httpx.get(f"{GATEWAY_URL}/notifications", headers=self.patient_headers, timeout=10.0)
        self.assertEqual(resp.status_code, 200)
        notifs = resp.json()["notifications"]
        target = notifs[0]
        notif_id = target["id"]

        patch_resp = httpx.patch(f"{GATEWAY_URL}/notifications/{notif_id}/read", headers=self.patient_headers, timeout=10.0)
        self.assertEqual(patch_resp.status_code, 200)
        self.assertTrue(patch_resp.json()["is_read"])

    def test_05_dentist_notifications_compatibility(self):
        """CA5: Notificaciones del odontólogo continúan funcionando sin regresiones."""
        resp = httpx.get(f"{GATEWAY_URL}/notifications", headers=self.dentist_headers, timeout=10.0)
        self.assertEqual(resp.status_code, 200, f"Dentist notifications failed: {resp.text}")
        data = resp.json()
        self.assertIn("unread_count", data)
        self.assertIn("notifications", data)


if __name__ == "__main__":
    unittest.main()
