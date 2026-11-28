"""
Test Suite: Verificación de Ubicación de la Clínica (P-014) y Perfil Público del Odontólogo (P-070)
Valida:
1. Endpoint GET /api/v1/clinics/{clinic_id} para consulta de coordenadas y detalles de clínica.
2. Endpoint GET /api/v1/dentist/public-profile para odontólogo (vista previa) y paciente (asociado).
3. Endpoint GET /api/v1/professionals/{professional_id}/public.
4. Ausencia estricta de contraseñas, secretos y campos sensibles.
"""

import unittest
import openpyxl
import httpx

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


class TestClinicLocationAndPublicProfileIntegration(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        # 1. Login Paciente QA
        p_email, p_pwd = get_patient_credentials()
        r_p = httpx.post(f"{GATEWAY_URL}/auth/login", json={"email": p_email, "password": p_pwd}, timeout=10.0)
        assert r_p.status_code == 200, f"Login falló para paciente: {r_p.text}"
        cls.patient_token = r_p.json()["access_token"]
        cls.patient_headers = {"Authorization": f"Bearer {cls.patient_token}"}

        # 2. Login Odontólogo QA
        d_email, d_pwd = get_dentist_credentials()
        r_d = httpx.post(f"{GATEWAY_URL}/auth/login", json={"email": d_email, "password": d_pwd}, timeout=10.0)
        assert r_d.status_code == 200, f"Login falló para odontólogo: {r_d.text}"
        cls.dentist_token = r_d.json()["access_token"]
        cls.dentist_headers = {"Authorization": f"Bearer {cls.dentist_token}"}

    def test_01_dentist_my_clinic_and_clinic_by_id(self):
        """CA1: Odontólogo consulta su clínica y obtiene coordenadas reales válidas."""
        res_my = httpx.get(f"{GATEWAY_URL}/clinics/my-clinic", headers=self.dentist_headers, timeout=10.0)
        self.assertEqual(res_my.status_code, 200, f"Error obteniendo my-clinic: {res_my.text}")
        clinic = res_my.json()
        clinic_id = clinic.get("id")
        self.assertIsNotNone(clinic_id)
        self.assertIsNotNone(clinic.get("latitude"))
        self.assertIsNotNone(clinic.get("longitude"))

        # Consultar GET /clinics/{clinic_id}
        res_by_id = httpx.get(f"{GATEWAY_URL}/clinics/{clinic_id}", headers=self.dentist_headers, timeout=10.0)
        self.assertEqual(res_by_id.status_code, 200)
        detail = res_by_id.json()
        self.assertEqual(detail["id"], clinic_id)
        self.assertEqual(detail["name"], clinic["name"])
        self.assertIn("schedules", detail)

    def test_02_patient_can_get_associated_clinic(self):
        """CA2: Paciente vinculado puede consultar su clínica mediante /clinics/my-clinic."""
        res_pat = httpx.get(f"{GATEWAY_URL}/clinics/my-clinic", headers=self.patient_headers, timeout=10.0)
        self.assertEqual(res_pat.status_code, 200, f"Error para paciente en my-clinic: {res_pat.text}")
        data = res_pat.json()
        self.assertIsNotNone(data.get("id"))
        self.assertIsNotNone(data.get("name"))
        self.assertIsNotNone(data.get("latitude"))
        self.assertIsNotNone(data.get("longitude"))

    def test_03_dentist_public_profile(self):
        """CA3: Odontólogo consulta su perfil público (vista previa) sin filtración de credenciales."""
        res = httpx.get(f"{GATEWAY_URL}/dentist/public-profile", headers=self.dentist_headers, timeout=10.0)
        self.assertEqual(res.status_code, 200)
        data = res.json()
        self.assertIn("first_name", data)
        self.assertIn("last_name", data)
        self.assertIn("cop_number", data)
        self.assertIn("specialty", data)
        self.assertIn("clinic_name", data)

        # Regla de Oro: Ausencia total de credenciales sensibles
        self.assertNotIn("password", data)
        self.assertNotIn("password_hash", data)
        self.assertNotIn("master_key", data)

    def test_04_patient_can_view_dentist_public_profile(self):
        """CA4: Paciente consulta el perfil público de su odontólogo asociado."""
        res = httpx.get(f"{GATEWAY_URL}/dentist/public-profile", headers=self.patient_headers, timeout=10.0)
        self.assertEqual(res.status_code, 200, f"Error para paciente en public profile: {res.text}")
        data = res.json()
        self.assertIsNotNone(data.get("first_name"))
        self.assertIsNotNone(data.get("cop_number"))
        self.assertIsNotNone(data.get("clinic_name"))
        self.assertNotIn("password", data)

    def test_05_public_profile_by_professional_id(self):
        """CA5: Consulta de perfil público mediante GET /professionals/{id}/public."""
        res_me = httpx.get(f"{GATEWAY_URL}/dentist/public-profile", headers=self.dentist_headers, timeout=10.0)
        prof_id = res_me.json().get("id")
        self.assertIsNotNone(prof_id)

        res_pub = httpx.get(f"{GATEWAY_URL}/professionals/{prof_id}/public", headers=self.patient_headers, timeout=10.0)
        self.assertEqual(res_pub.status_code, 200)
        data = res_pub.json()
        self.assertEqual(data["id"], prof_id)
        self.assertIsNotNone(data["first_name"])
