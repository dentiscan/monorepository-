import os
import unittest
from fastapi.testclient import TestClient
from app.main import app

class TestIncomingCasesApi(unittest.TestCase):
    def setUp(self):
        self.client = TestClient(app)
        self.clinic_id = "18ebc141-3dbc-4e37-8a55-13b2dc2f65f8"
        self.internal_headers = {"X-Internal-Service": os.environ.get("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret")}

    def test_incoming_cases_endpoint_unauthorized(self):
        response = self.client.get(f"/internal/clinics/{self.clinic_id}/incoming-cases")
        self.assertEqual(response.status_code, 403)

    def test_incoming_cases_endpoint_authorized(self):
        response = self.client.get(
            f"/internal/clinics/{self.clinic_id}/incoming-cases",
            headers=self.internal_headers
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
        self.assertIn("patient_id", first)
        self.assertIn("name", first)
        self.assertIn("clinical_stage", first)
        self.assertIn("stage_label", first)
        self.assertIn("clinical_risk", first)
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
            self.assertIn(c["clinical_risk"], {"ALTO RIESGO", "MODERADO RIESGO", "BAJO RIESGO", "Riesgo no determinado"})

if __name__ == "__main__":
    unittest.main()
