"""
Suite de Validación Backend QA: Duración Total y Series Independientes de Versionado por Radiografía
Valida contra PostgreSQL QA y Gateway QA (puerto 8005):
1. Registro de radiografías distintas para un mismo paciente genera series (plan_id) independientes.
2. Cada serie independiente inicia en versión 1 (V1).
3. La duración longitudinal del plan (treatment_duration_value y treatment_duration_unit) persiste de forma íntegra.
4. La actualización / previsualización (PUT) NO incrementa el número de versión (mantiene V1).
5. La emisión de una nueva revisión en una serie incrementa únicamente dicha serie a V2, dejando las otras series en V1 activas.
6. Ninguna operación borra destructivamente registros históricos existentes en PostgreSQL QA.
"""

import os
import uuid
import pytest
import httpx
from tests.qa_safety_guard import verify_all_guards
from tests.test_hu0024_hu0048_hu0025_hu0047_budgets_reports import _register_dentist, _create_and_link_patient

BASE_URL = os.environ.get("GATEWAY_QA_URL", "http://localhost:8005")
verify_all_guards(BASE_URL)


def test_independent_radiograph_series_and_treatment_duration_backend_qa():
    """Valida la separación estricta de series por radiografía y persistencia de duración longitudinal."""
    with httpx.Client(timeout=15.0) as client:
        # 1. Registrar odontólogo y vincular paciente de prueba en QA
        dentist_token, clinic_id, dentist_email = _register_dentist(client, "seriesrad")
        headers = {"Authorization": f"Bearer {dentist_token}"}
        patient_id, patient_email = _create_and_link_patient(client, dentist_token, "Rodrigo Valdivia")

        rad_id_1 = str(uuid.uuid4())
        rad_id_2 = str(uuid.uuid4())
        rad_id_3 = str(uuid.uuid4())

        # ---------------------------------------------------------------------
        # 2. Radiografía 1: Crear presupuesto con duración de 13 meses -> V1
        # ---------------------------------------------------------------------
        b1_payload = {
            "title": "Plan Radiografía Panorámica Caso A",
            "radiograph_id": rad_id_1,
            "analysis_id": "ana-panoramica-01",
            "treatment_duration_value": 13,
            "treatment_duration_unit": "meses",
            "items": [
                {
                    "procedure_name": "Aparatos de Ortodoncia",
                    "tooth_number": 11,
                    "tooth_surface": "GENERAL",
                    "unit_price": 1200.0,
                    "quantity": 1,
                }
            ],
        }
        res_b1 = client.post(
            f"{BASE_URL}/api/v1/patients/{patient_id}/budgets",
            headers=headers,
            json=b1_payload,
        )
        assert res_b1.status_code == 201, f"Fallo al crear presupuesto 1: {res_b1.text}"
        data_b1 = res_b1.json()

        assert data_b1["version"] == 1, "La serie de la radiografía 1 debe iniciar en V1"
        assert data_b1["treatment_duration_value"] == 13, "Debe persistir 13 meses"
        assert data_b1["treatment_duration_unit"] == "meses"
        plan_id_1 = data_b1["plan_id"]
        budget_id_1 = data_b1["id"]

        # ---------------------------------------------------------------------
        # 3. Previsualizar / Guardar cambios en borrador de Radiografía 1: NO debe incrementar versión
        # ---------------------------------------------------------------------
        update_payload = {
            "title": "Plan Radiografía Panorámica Caso A (Previsualizado)",
            "treatment_duration_value": 13,
            "treatment_duration_unit": "meses",
            "notes": "Revisado por Dr. en O-012",
        }
        res_up1 = client.put(
            f"{BASE_URL}/api/v1/budgets/{budget_id_1}",
            headers=headers,
            json=update_payload,
        )
        assert res_up1.status_code == 200, f"Fallo al actualizar borrador: {res_up1.text}"
        data_up1 = res_up1.json()

        assert data_up1["version"] == 1, "La previsualización / actualización NO debe incrementar la versión"
        assert data_up1["plan_id"] == plan_id_1, "El plan_id debe mantenerse inmutable"
        assert data_up1["treatment_duration_value"] == 13

        # ---------------------------------------------------------------------
        # 4. Radiografía 2: Crear presupuesto independiente para el MISMO paciente -> debe iniciar en V1
        # ---------------------------------------------------------------------
        b2_payload = {
            "title": "Plan Radiografía Bitewing Caso B",
            "radiograph_id": rad_id_2,
            "analysis_id": "ana-bitewing-02",
            "treatment_duration_value": 6,
            "treatment_duration_unit": "meses",
            "items": [
                {
                    "procedure_name": "Curación Simple Pieza 36",
                    "tooth_number": 36,
                    "tooth_surface": "OCLUSAL",
                    "unit_price": 150.0,
                    "quantity": 1,
                }
            ],
        }
        res_b2 = client.post(
            f"{BASE_URL}/api/v1/patients/{patient_id}/budgets",
            headers=headers,
            json=b2_payload,
        )
        assert res_b2.status_code == 201, f"Fallo al crear presupuesto 2: {res_b2.text}"
        data_b2 = res_b2.json()

        assert data_b2["version"] == 1, "Radiografía 2 debe iniciar en V1 de forma independiente"
        assert data_b2["plan_id"] != plan_id_1, "Radiografía 2 debe tener una serie (plan_id) diferente a Radiografía 1"
        assert data_b2["treatment_duration_value"] == 6
        assert data_b2["treatment_duration_unit"] == "meses"
        plan_id_2 = data_b2["plan_id"]
        budget_id_2 = data_b2["id"]

        # ---------------------------------------------------------------------
        # 5. Radiografía 3: Crear presupuesto independiente -> debe iniciar en V1
        # ---------------------------------------------------------------------
        b3_payload = {
            "title": "Plan Radiografía Periapical Caso C",
            "radiograph_id": rad_id_3,
            "analysis_id": "ana-periapical-03",
            "treatment_duration_value": 3,
            "treatment_duration_unit": "meses",
            "items": [
                {
                    "procedure_name": "Endodoncia Incisivo 21",
                    "tooth_number": 21,
                    "tooth_surface": "GENERAL",
                    "unit_price": 380.0,
                    "quantity": 1,
                }
            ],
        }
        res_b3 = client.post(
            f"{BASE_URL}/api/v1/patients/{patient_id}/budgets",
            headers=headers,
            json=b3_payload,
        )
        assert res_b3.status_code == 201, f"Fallo al crear presupuesto 3: {res_b3.text}"
        data_b3 = res_b3.json()

        assert data_b3["version"] == 1, "Radiografía 3 debe iniciar en V1"
        assert data_b3["plan_id"] != plan_id_1
        assert data_b3["plan_id"] != plan_id_2
        assert data_b3["treatment_duration_value"] == 3

        # ---------------------------------------------------------------------
        # 6. Enviar formalmente Radiografía 1 (V1) y Radiografía 2 (V1)
        # ---------------------------------------------------------------------
        send_res_1 = client.post(f"{BASE_URL}/api/v1/budgets/{budget_id_1}/send", headers=headers)
        assert send_res_1.status_code == 200, f"Error al emitir presupuesto 1: {send_res_1.text}"

        send_res_2 = client.post(f"{BASE_URL}/api/v1/budgets/{budget_id_2}/send", headers=headers)
        assert send_res_2.status_code == 200, f"Error al emitir presupuesto 2: {send_res_2.text}"

        # ---------------------------------------------------------------------
        # 7. Crear nueva revisión para Radiografía 1 (Misma serie plan_id_1) -> debe generar V2
        # ---------------------------------------------------------------------
        b1_v2_payload = {
            "title": "Plan Radiografía Panorámica Caso A - Revisión 2",
            "plan_id": plan_id_1,
            "parent_budget_id": budget_id_1,
            "radiograph_id": rad_id_1,
            "analysis_id": "ana-panoramica-01",
            "treatment_duration_value": 13,
            "treatment_duration_unit": "meses",
            "items": [
                {
                    "procedure_name": "Aparatos de Ortodoncia",
                    "tooth_number": 11,
                    "tooth_surface": "GENERAL",
                    "unit_price": 1200.0,
                    "quantity": 1,
                },
                {
                    "procedure_name": "Limpieza y Ajuste Inicial",
                    "tooth_surface": "GENERAL",
                    "unit_price": 100.0,
                    "quantity": 1,
                },
            ],
        }
        res_b1_v2 = client.post(
            f"{BASE_URL}/api/v1/patients/{patient_id}/budgets",
            headers=headers,
            json=b1_v2_payload,
        )
        assert res_b1_v2.status_code == 201, f"Fallo al crear V2: {res_b1_v2.text}"
        data_b1_v2 = res_b1_v2.json()

        assert data_b1_v2["plan_id"] == plan_id_1, "Debe pertenecer a la misma serie Caso A"
        assert data_b1_v2["version"] == 2, "La revisión de la serie Caso A debe ser exactamente V2"
        assert data_b1_v2["treatment_duration_value"] == 13

        # ---------------------------------------------------------------------
        # 8. Verificar que Radiografía 2 (Caso B) permanece en V1 y vigente
        # ---------------------------------------------------------------------
        get_b2 = client.get(f"{BASE_URL}/api/v1/budgets/{budget_id_2}", headers=headers)
        assert get_b2.status_code == 200
        data_get_b2 = get_b2.json()
        assert data_get_b2["version"] == 1, "Caso B debe continuar en V1"
        assert data_get_b2["is_current"] is True, "Caso B V1 debe continuar vigente"
        assert data_get_b2["status"] == "SENT"

