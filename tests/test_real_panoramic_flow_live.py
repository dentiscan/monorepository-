"""
tests/test_real_panoramic_flow_live.py
Prueba del flujo real con radiografía panorámica autorizada y anonimizada:
Gateway -> AI Service -> 4 Modelos Panorámicos -> PostgreSQL QA -> Odontograma
"""

import os
import time
import requests
import jwt
import pytest
from tests.qa_env import get_test_secret

BASE_URL = os.getenv("API_BASE_URL", "http://localhost:8005/api/v1")
JWT_SECRET = get_test_secret("JWT_SECRET_KEY", "placeholder_test_jwt_secret_key")

DENTIST_USER_ID = "b2830b9f-a653-4a8e-b2df-c015d0687565"
DENTIST_EMAIL = "dr.controlled.qa@dentiscan.pe"
CLINIC_ID = "18ebc141-3dbc-4e37-8a55-13b2dc2f65f8"
PATIENT_ID = "573b3b70-75bd-4f65-9ff0-047fd3416f22"


def get_dentist_jwt():
    pwd = os.environ.get("QA_CONTROLLED_DENTIST_PASSWORD", "").strip()
    if pwd:
        r = requests.post(
            f"{BASE_URL}/auth/login",
            json={"email": DENTIST_EMAIL, "password": pwd},
            timeout=10.0,
        )
        if r.status_code == 200:
            return r.json().get("access_token")
    payload = {
        "sub": DENTIST_USER_ID,
        "email": DENTIST_EMAIL,
        "role": "DENTIST",
        "clinic_id": CLINIC_ID,
        "token_version": 1,
        "exp": int(time.time()) + 7200,
    }
    return jwt.encode(payload, JWT_SECRET, algorithm="HS256")


def test_real_panoramic_radiograph_full_flow():
    token = get_dentist_jwt()
    headers = {"Authorization": f"Bearer {token}"}

    # 1. Cargar radiografía panorámica real autorizada
    img_path = "frontend/assets/images/panoramica_autorizada_anonimizada_control_qa.jpg"
    assert os.path.exists(img_path), f"Archivo no existe: {img_path}"

    with open(img_path, "rb") as f:
        files = {"file": ("panoramica_real_control_qa.jpg", f, "image/jpeg")}
        form = {
            "patient_id": PATIENT_ID,
            "notes": "Ortopantomografía de control odontológico QA"
        }
        r_up = requests.post(f"{BASE_URL}/radiographs/upload", headers=headers, files=files, data=form, timeout=30.0)

    assert r_up.status_code == 201, f"Fallo al subir: {r_up.text}"
    rad_data = r_up.json()
    rad_id = rad_data["id"]
    assert rad_id is not None
    assert rad_data["is_anonymized"] is True
    print(f"\n[OK] Radiografía panorámica subida. ID: {rad_id}")

    # 2. Inferencia real con los 4 modelos panorámicos
    r_an = requests.post(f"{BASE_URL}/radiographs/{rad_id}/analyze", headers=headers, timeout=60.0)
    assert r_an.status_code == 200, f"Fallo en inferencia: {r_an.text}"
    ai_data = r_an.json()

    assert ai_data["status"] == "COMPLETED"
    assert ai_data["pipeline"] == "PANORAMIC"
    assert ai_data["clinical_governance"]["severity_status"] == "MODEL_NOT_READY"
    assert ai_data["clinical_governance"]["requires_odontological_confirmation"] is True

    teeth = ai_data.get("teeth", [])
    caries = ai_data.get("caries_suspicions", [])
    findings = ai_data.get("other_findings", [])

    print(f"[OK] Inferencia con Modelos Reales Completada:")
    print(f" - Dientes detectados por YOLO11-FDI: {len(teeth)}")
    print(f" - Sospechas de caries por YOLO11-Caries: {len(caries)}")
    print(f" - Hallazgos por YOLO11-Findings: {len(findings)}")

    assert len(teeth) > 0, "YOLO11-Tooth FDI debe detectar piezas dentales en la radiografía real"

    # Verificar que cada diente tenga coordenadas normalizadas válidas
    for t in teeth[:5]:
        assert "fdi" in t
        assert "confidence" in t
        assert "box_normalized" in t
        b = t["box_normalized"]
        assert 0.0 <= b["x1_norm"] <= 1.0
        assert 0.0 <= b["y1_norm"] <= 1.0

    # 3. Validación y revisión del odontólogo
    # Confirmar la primera pieza o pieza 14
    confirmed_fdi = int(teeth[0]["fdi"])
    review_payload = {
        "reviewed_findings": [
            {
                "caries_id": caries[0]["caries_id"] if caries else "caries_real_1",
                "action": "CONFIRMED",
                "tooth_fdi": confirmed_fdi,
                "severity": "D2",
                "notes": f"Lesión confirmada en pieza {confirmed_fdi} por odontólogo tratante."
            }
        ],
        "general_notes": "Radiografía validada clínicamente con éxito."
    }

    r_rev = requests.post(f"{BASE_URL}/radiographs/{rad_id}/review", headers=headers, json=review_payload, timeout=15.0)
    assert r_rev.status_code == 200, f"Fallo al guardar revisión: {r_rev.text}"
    rev_data = r_rev.json()
    assert rev_data["status"] == "REVIEW_SAVED"
    print(f"[OK] Revisión guardada. Pieza {confirmed_fdi} confirmada con severidad D2.")

    # 4. Recuperación desde el historial y odontograma
    r_get_rev = requests.get(f"{BASE_URL}/radiographs/{rad_id}/review", headers=headers, timeout=15.0)
    assert r_get_rev.status_code == 200
    assert r_get_rev.json()["status"] == "VALIDATED_BY_DENTIST"

    # 5. Comprobar que en la evolución dental (odontograma) la pieza está en estado ALERT
    r_evo = requests.get(f"{BASE_URL}/patients/{PATIENT_ID}/dental-evolution", headers=headers, timeout=15.0)
    assert r_evo.status_code == 200
    evo_data = r_evo.json()
    teeth_list = evo_data.get("teeth", [])
    tooth_entries = {t["tooth_number"]: t for t in teeth_list}
    assert confirmed_fdi in tooth_entries, f"Pieza {confirmed_fdi} debe aparecer en el odontograma"
    assert tooth_entries[confirmed_fdi]["status"] == "ALERT"
    print(f"[OK] Odontograma verificado: Pieza {confirmed_fdi} figura en estado ALERT con notas de la radiografía.")


if __name__ == "__main__":
    pytest.main(["-v", "-s", __file__])
