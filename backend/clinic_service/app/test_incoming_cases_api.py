import os
import unittest
from fastapi.testclient import TestClient
from app.main import app

class TestIncomingCasesApi(unittest.TestCase):
    def setUp(self):
        self.client = TestClient(app)
        self.clinic_id = "18ebc141-3dbc-4e37-8a55-13b2dc2f65f8"
        self.valid_headers = {"X-Internal-Service-Key": os.environ.get("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret")}
        self.invalid_headers = {"X-Internal-Service-Key": "wrong_key"}

    def test_incoming_cases_endpoint_unauthorized(self):
        response = self.client.get(
            f"/internal/clinics/{self.clinic_id}/incoming-cases",
            headers=self.invalid_headers
        )
        self.assertEqual(response.status_code, 403)

    def test_incoming_cases_endpoint_authorized(self):
        response = self.client.get(
            f"/internal/clinics/{self.clinic_id}/incoming-cases",
            headers=self.valid_headers
        )
        self.assertEqual(response.status_code, 200)
        data = response.json()
        
        self.assertIn("metrics", data)
        self.assertIn("cases", data)
        
        metrics = data["metrics"]
        self.assertIn("total_patients", metrics)
        self.assertIn("pending_reviews", metrics)
        self.assertIn("active_treatments", metrics)
        self.assertIn("high_priority_cases", metrics)
        
        cases = data["cases"]
        self.assertIsInstance(cases, list)
        self.assertGreater(len(cases), 0)
        
        first = cases[0]
        self.assertIn("id", first)
        self.assertIn("full_name", first)
        self.assertIn("clinical_stage", first)
        self.assertIn("clinical_stage_label", first)
        self.assertIn("risk_label", first)
        self.assertIn("nav_target", first)
        
        valid_stages = {
            "PRE_EVALUATED_AI",
            "XRAY_ORDER_SENT",
            "XRAY_PENDING",
            "ANALYZING_XRAY_AI",
            "DIAGNOSIS_CONFIRMATION",
            "TREATMENT_PLAN_SENT",
            "TREATMENT_ACCEPTED",
            "NO_ACTIVE_PROCESS"
        }
        for c in cases:
            self.assertIn(c["clinical_stage"], valid_stages)
            self.assertIn(c["risk_label"], {"ALTO RIESGO", "MODERADO RIESGO", "BAJO RIESGO", "Riesgo no determinado"})
            self.assertIn("operational_priority", c)
            self.assertIn(c["operational_priority"], {"HIGH", "MEDIUM", "LOW_STABLE"})

    def test_incoming_cases_filters_priority_high(self):
        response = self.client.get(
            f"/internal/clinics/{self.clinic_id}/incoming-cases",
            headers=self.valid_headers,
            params={"priority": "HIGH"}
        )
        self.assertEqual(response.status_code, 200)
        cases = response.json()["cases"]
        for c in cases:
            self.assertEqual(c["operational_priority"], "HIGH")
            self.assertEqual(c["operational_priority_label"], "PRIORIDAD ALTA")

    def test_incoming_cases_filters_priority_medium(self):
        response = self.client.get(
            f"/internal/clinics/{self.clinic_id}/incoming-cases",
            headers=self.valid_headers,
            params={"priority": "MEDIUM"}
        )
        self.assertEqual(response.status_code, 200)
        cases = response.json()["cases"]
        for c in cases:
            self.assertEqual(c["operational_priority"], "MEDIUM")
            self.assertEqual(c["operational_priority_label"], "PRIORIDAD MEDIA")

    def test_incoming_cases_filters_priority_low(self):
        response = self.client.get(
            f"/internal/clinics/{self.clinic_id}/incoming-cases",
            headers=self.valid_headers,
            params={"priority": "LOW_STABLE"}
        )
        self.assertEqual(response.status_code, 200)
        cases = response.json()["cases"]
        for c in cases:
            self.assertEqual(c["operational_priority"], "LOW_STABLE")
            self.assertEqual(c["operational_priority_label"], "PRIORIDAD BAJA")

    def test_incoming_cases_filters_plan_states(self):
        response = self.client.get(
            f"/internal/clinics/{self.clinic_id}/incoming-cases",
            headers=self.valid_headers,
            params={"plan_states": "POR_REVISAR"}
        )
        self.assertEqual(response.status_code, 200)
        cases = response.json()["cases"]
        for c in cases:
            self.assertIn(c["clinical_stage"], {"DIAGNOSIS_CONFIRMATION", "XRAY_PENDING"})

    def test_incoming_cases_filters_time_range(self):
        response = self.client.get(
            f"/internal/clinics/{self.clinic_id}/incoming-cases",
            headers=self.valid_headers,
            params={"time_range": "LAST_3_MONTHS"}
        )
        self.assertEqual(response.status_code, 200)
        cases = response.json()["cases"]
        self.assertIsInstance(cases, list)

if __name__ == "__main__":
    unittest.main()
