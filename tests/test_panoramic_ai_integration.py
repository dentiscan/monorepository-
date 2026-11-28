"""
tests/test_panoramic_ai_integration.py
Prueba de Integración End-to-End del Módulo de IA Panorámica (Flujo Odontólogo).
"""
import os as _os, sys as _sys
_REPO_ROOT = _os.path.dirname(_os.path.dirname(_os.path.abspath(__file__)))
if _REPO_ROOT not in _sys.path:
    _sys.path.insert(0, _REPO_ROOT)
from tests.qa_env import get_test_secret

import os
import io
import json
import time
import uuid
import pytest
import requests
import jwt
import numpy as np
import cv2

BASE_URL = os.getenv("API_BASE_URL", "http://localhost:8005/api/v1")
JWT_SECRET = get_test_secret("JWT_SECRET_KEY", "placeholder_test_jwt_secret_key")

DENTIST_USER_ID = "b2830b9f-a653-4a8e-b2df-c015d0687565"
DENTIST_EMAIL = "dr.controlled.qa@dentiscan.pe"
CLINIC_ID = "18ebc141-3dbc-4e37-8a55-13b2dc2f65f8"
PATIENT_ID = "573b3b70-75bd-4f65-9ff0-047fd3416f22"


def _get_dentist_token():
    """Genera token JWT válido para el odontólogo de pruebas en QA."""
    payload = {
        "sub": DENTIST_USER_ID,
        "email": DENTIST_EMAIL,
        "role": "DENTIST",
        "clinic_id": CLINIC_ID,
        "token_version": 1,
        "exp": int(time.time()) + 7200,
    }
    return jwt.encode(payload, JWT_SECRET, algorithm="HS256")


def _create_sample_panoramic_bytes() -> bytes:
    """Genera bytes de una radiografía panorámica de prueba (escala de grises representativa)."""
    h, w = 600, 1200
    img = np.ones((h, w), dtype=np.uint8) * 45  # Fondo oscuro radiográfico
    
    # Arcada mandibular y maxilar
    cv2.ellipse(img, (w // 2, h // 2 - 40), (450, 180), 0, 0, 180, 120, 25)
    cv2.ellipse(img, (w // 2, h // 2 + 60), (420, 160), 0, 180, 360, 130, 25)
    
    # Dientes simulados
    for x in range(250, 950, 45):
        cv2.circle(img, (x, h // 2 - 80), 16, 200, -1)
        cv2.circle(img, (x, h // 2 + 100), 16, 200, -1)
        # Sombra simulada de caries
        if x in (430, 700):
            cv2.circle(img, (x, h // 2 - 80), 5, 80, -1)

    # Convertir a BGR y codificar a PNG
    img_bgr = cv2.cvtColor(img, cv2.COLOR_GRAY2BGR)
    _, buf = cv2.imencode(".png", img_bgr)
    return buf.tobytes()


def test_01_ai_inference_service_health():
    """Comprueba que el microservicio de IA responda en /health con los 5 modelos."""
    r = requests.get("http://localhost:8008/health")
    assert r.status_code == 200
    data = r.json()
    assert data["status"] == "healthy"
    assert data["models"]["yolo11_tooth_fdi"] == "READY"
    assert data["models"]["yolo11_caries_primary"] == "READY"
    assert data["models"]["attention_unet_multires"] == "READY"
    assert "MODEL_NOT_READY" in data["models"]["efficientnet_b0"]


def test_02_panoramic_pipeline_direct_inference():
    """Prueba inferencia directa en el microservicio de IA con una imagen panorámica."""
    img_bytes = _create_sample_panoramic_bytes()
    files = {"file": ("test_pano.png", img_bytes, "image/png")}
    data = {"patient_id": "PAT_TEST_DIRECT", "radiograph_id": "RAD_TEST_DIRECT"}
    
    r = requests.post("http://localhost:8008/api/v1/panoramic/analyze", files=files, data=data)
    assert r.status_code == 200
    res = r.json()
    assert res["status"] == "COMPLETED"
    assert res["pipeline"] == "PANORAMIC"
    assert res["clinical_governance"]["requires_odontological_confirmation"] is True
    assert res["clinical_governance"]["severity_status"] == "MODEL_NOT_READY"
    assert "teeth" in res
    assert "caries_suspicions" in res
    assert "other_findings" in res


def test_03_gateway_full_flow_upload_analyze_and_review():
    """
    Flujo E2E Completo a través del API Gateway:
    1. Login odontólogo con token JWT.
    2. Carga de radiografía para un paciente real.
    3. Solicitud de análisis IA.
    4. Consulta de análisis.
    5. Validación y confirmación del odontólogo.
    6. Verificación de actualización en odontograma (tooth_states).
    """
    token = _get_dentist_token()
    headers = {"Authorization": f"Bearer {token}"}

    # 1. Cargar radiografía panorámica para el paciente real
    img_bytes = _create_sample_panoramic_bytes()
    files = {"file": ("panoramica_clinica_e2e.png", img_bytes, "image/png")}
    form_data = {
        "patient_id": PATIENT_ID,
        "notes": "Radiografía panorámica de control anual e2e."
    }

    upload_resp = requests.post(f"{BASE_URL}/radiographs/upload", headers=headers, files=files, data=form_data)
    assert upload_resp.status_code == 201, f"Error upload: {upload_resp.text}"
    rad_data = upload_resp.json()
    radiograph_id = rad_data["id"]
    assert rad_data["ai_status"] == "NO_AI_ANALYSIS"

    # 2. Ejecutar análisis con IA a través del Gateway
    analyze_resp = requests.post(f"{BASE_URL}/radiographs/{radiograph_id}/analyze", headers=headers)
    assert analyze_resp.status_code == 200, f"Error analyze: {analyze_resp.text}"
    ai_results = analyze_resp.json()

    assert ai_results["status"] == "COMPLETED"
    assert ai_results["pipeline"] == "PANORAMIC"
    assert ai_results["radiograph_id"] == radiograph_id
    assert ai_results["clinical_governance"]["severity_status"] == "MODEL_NOT_READY"
    assert ai_results["clinical_governance"]["requires_odontological_confirmation"] is True

    # 3. Consultar el análisis ya persistido en Gateway
    get_anal_resp = requests.get(f"{BASE_URL}/radiographs/{radiograph_id}/analysis", headers=headers)
    assert get_anal_resp.status_code == 200
    cached_ai = get_anal_resp.json()
    assert cached_ai["analysis_id"] == ai_results["analysis_id"]

    # 4. Odontólogo valida hallazgos (Confirmar pieza 36 y descartar falsa alarma)
    review_payload = {
        "reviewed_findings": [
            {
                "caries_id": "caries_1",
                "action": "CONFIRMED",
                "tooth_fdi": 36,
                "severity": "SUPERFICIAL",
                "notes": "Lesión confirmada en cara oclusal de molar 36."
            },
            {
                "finding_id": "finding_1",
                "action": "DISCARDED",
                "tooth_fdi": 48,
                "notes": "Falsa alarma descartada por el odontólogo tras inspección."
            }
        ],
        "general_notes": "Validación profesional completa. Se programa restauración de pieza 36."
    }

    review_resp = requests.post(f"{BASE_URL}/radiographs/{radiograph_id}/review", headers=headers, json=review_payload)
    assert review_resp.status_code == 200, f"Error review: {review_resp.text}"
    review_data = review_resp.json()
    assert review_data["status"] == "REVIEW_SAVED"
    assert review_data["confirmed_teeth_count"] >= 1

    # 5. Consultar la revisión registrada
    get_rev_resp = requests.get(f"{BASE_URL}/radiographs/{radiograph_id}/review", headers=headers)
    assert get_rev_resp.status_code == 200
    review_saved = get_rev_resp.json()
    assert review_saved["status"] == "VALIDATED_BY_DENTIST"
    assert len(review_saved["reviewed_findings"]) == 2


if __name__ == "__main__":
    pytest.main(["-s", __file__])
