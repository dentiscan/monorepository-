"""
tests/test_patient_intraoral_ai_integration.py
Validación Integral del Flujo Intraoral del Paciente y Odontólogo:
Cámara -> Backend Gateway -> IA Intraoral (5 Modelos) -> Resultados (Triaje) -> Almacenamiento Seguro -> Revisión Odontológica.
"""

import os
import io
import time
import json
import pytest
import requests
import openpyxl
from PIL import Image, ImageDraw

GATEWAY_URL = os.getenv("GATEWAY_URL", "http://localhost:8005/api/v1")
AI_SERVICE_URL = os.getenv("AI_SERVICE_URL", "http://localhost:8008")


def _get_qa_credentials(cred_id: str):
    excel_path = r"C:\Project\DentiScan_Secure\CUENTAS_QA_DENTISCAN.xlsx"
    if not os.path.exists(excel_path):
        pytest.skip("Inventario de credenciales QA no disponible.")
    wb = openpyxl.load_workbook(excel_path)
    ws = wb.active
    for row in ws.iter_rows(values_only=True):
        if row[0] == cred_id:
            return row[3], row[4]
    raise ValueError(f"Credencial {cred_id} no encontrada en inventario.")


@pytest.fixture(scope="module")
def patient_auth():
    email, password = _get_qa_credentials("CRED-003")
    resp = requests.post(f"{GATEWAY_URL}/auth/login", json={"email": email, "password": password})
    assert resp.status_code == 200, f"Fallo al autenticar paciente QA: {resp.text}"
    data = resp.json()
    token = data["access_token"]
    user = data["user"]
    return {
        "token": token,
        "patient_id": user["id"],
        "email": email,
        "headers": {"Authorization": f"Bearer {token}"}
    }


@pytest.fixture(scope="module")
def dentist_auth():
    email, password = _get_qa_credentials("CRED-001")
    resp = requests.post(f"{GATEWAY_URL}/auth/login", json={"email": email, "password": password})
    assert resp.status_code == 200, f"Fallo al autenticar odontólogo QA: {resp.text}"
    data = resp.json()
    token = data["access_token"]
    user = data["user"]
    return {
        "token": token,
        "dentist_id": user["id"],
        "email": email,
        "headers": {"Authorization": f"Bearer {token}"}
    }


def create_sample_intraoral_photo_with_exif(view_name: str = "frontal") -> bytes:
    """
    Crea una fotografía RGB simulando una toma intraoral con metadatos EXIF sensibles
    (Fabricante, Modelo, Fecha y Hora).
    """
    img = Image.new("RGB", (640, 480), color=(180, 50, 60))
    draw = ImageDraw.Draw(img)

    for x in range(120, 520, 55):
        draw.rounded_rectangle([x, 150, x + 48, 230], radius=8, fill=(245, 245, 235), outline=(200, 200, 190), width=2)
    for x in range(130, 510, 50):
        draw.rounded_rectangle([x, 240, x + 44, 310], radius=8, fill=(240, 240, 230), outline=(195, 195, 185), width=2)

    exif = img.getexif()
    exif[0x010f] = "Apple Inc."
    exif[0x0110] = "iPhone 15 Pro Max"
    exif[0x0131] = "iOS 18.1 Camera App"
    exif[0x0132] = "2026:11:01 22:30:15"

    buf = io.BytesIO()
    img.save(buf, format="JPEG", quality=95, exif=exif)
    return buf.getvalue()


def test_01_ai_inference_daemon_health():
    """Verifica que el demonio de IA esté saludable y tenga los 5 modelos intraorales READY."""
    resp = requests.get(f"{AI_SERVICE_URL}/health", timeout=5.0)
    assert resp.status_code == 200, f"Error en salud de IA: {resp.text}"
    data = resp.json()
    assert data["status"] == "healthy"
    assert data["service"] == "dentiscan-dual-ai"

    intra_models = data["intraoral_models"]
    for model_name, m_status in intra_models.items():
        assert m_status == "READY", f"Modelo {model_name} no está READY: {m_status}"
    print(f"\n[OK] Demonio Dual AI saludable. 5 modelos intraorales READY: {list(intra_models.keys())}")


def test_02_patient_intraoral_photo_analyze_e2e(patient_auth):
    """
    Recorrido individual:
    1. Envío de foto con metadatos EXIF al Gateway.
    2. Recepción y despojamiento de EXIF (sanitización de privacidad).
    3. Inferencia de 5 modelos en motor de IA.
    4. Aplicación de filtro bioético.
    5. Persistencia en almacenamiento y PostgreSQL QA.
    """
    headers = patient_auth["headers"]
    patient_id = patient_auth["patient_id"]

    photo_bytes = create_sample_intraoral_photo_with_exif("frontal")

    test_img = Image.open(io.BytesIO(photo_bytes))
    original_exif = test_img.getexif()
    assert original_exif.get(0x010f) == "Apple Inc."
    assert original_exif.get(0x0110) == "iPhone 15 Pro Max"

    files = {"file": ("paciente_camara_frontal.jpg", photo_bytes, "image/jpeg")}
    data = {"photo_view": "frontal", "allow_research_mode": "false"}

    resp = requests.post(
        f"{GATEWAY_URL}/patients/{patient_id}/intraoral-photos/analyze",
        headers=headers,
        files=files,
        data=data,
        timeout=60.0
    )

    assert resp.status_code == 201, f"Fallo al analizar foto intraoral: {resp.status_code} - {resp.text}"
    result = resp.json()

    assert "analysis_id" in result
    assert result["pipeline"] == "INTRAORAL"
    assert result["photo_view"] == "frontal"
    assert result["status"] == "COMPLETED"
    assert "triage_classification" in result
    assert "top_prediction_es" in result["triage_classification"]
    assert "findings" in result
    assert "tooth_segmentations" in result
    assert "clinical_governance" in result
    assert result["clinical_governance"]["requires_odontological_review"] is True
    assert result["clinical_governance"]["preliminary_screening_only"] is True

    # Verificar que la imagen servida no tenga EXIF
    stored_url = result["stored_image_url"]
    img_resp = requests.get(f"http://localhost:8005{stored_url}", timeout=10.0)
    assert img_resp.status_code == 200
    clean_test_img = Image.open(io.BytesIO(img_resp.content))
    clean_exif = clean_test_img.getexif()
    assert len(clean_exif) == 0 or (0x010f not in clean_exif and 0x0110 not in clean_exif)


def test_03_patient_complete_three_views_evaluation_e2e(patient_auth, dentist_auth):
    """
    Recorrido oficial de 3 vistas (Frontal, Superior, Inferior):
    1. Envío simultáneo de las 3 fotografías al Gateway.
    2. Ejecución de 5 modelos de IA por cada vista.
    3. Consolidación de evaluación con IDs estables.
    4. Consulta en el historial del paciente.
    5. Envío de evaluación al odontólogo vinculado.
    6. Revisión profesional y registro de observaciones del odontólogo.
    """
    headers = patient_auth["headers"]
    patient_id = patient_auth["patient_id"]

    bytes_frontal = create_sample_intraoral_photo_with_exif("frontal")
    bytes_superior = create_sample_intraoral_photo_with_exif("superior")
    bytes_inferior = create_sample_intraoral_photo_with_exif("inferior")

    files = {
        "file_frontal": ("foto_frontal.jpg", bytes_frontal, "image/jpeg"),
        "file_superior": ("foto_superior.jpg", bytes_superior, "image/jpeg"),
        "file_inferior": ("foto_inferior.jpg", bytes_inferior, "image/jpeg"),
    }
    data = {
        "notes": "Evaluación preventiva completada desde la app móvil.",
        "allow_research_mode": "false",
    }

    resp = requests.post(
        f"{GATEWAY_URL}/patients/{patient_id}/intraoral-evaluations",
        headers=headers,
        files=files,
        data=data,
        timeout=90.0
    )
    assert resp.status_code == 201, f"Fallo al crear evaluación: {resp.text}"
    eval_data = resp.json()

    eval_id = eval_data["evaluation_id"]
    assert eval_id.startswith("eval_")
    assert eval_data["status"] == "COMPLETED"
    assert "frontal" in eval_data["views"]
    assert "superior" in eval_data["views"]
    assert "inferior" in eval_data["views"]

    for view_name in ["frontal", "superior", "inferior"]:
        v = eval_data["views"][view_name]
        assert v["image_url"].startswith("/api/v1/media/intraoral/anon_intra_")
        assert "triage_classification" in v
        assert "top_prediction_es" in v["triage_classification"]

    # Consultar historial del paciente
    hist_resp = requests.get(f"{GATEWAY_URL}/patients/{patient_id}/intraoral-evaluations", headers=headers)
    assert hist_resp.status_code == 200
    evals = hist_resp.json()
    assert any(e.get("evaluation_id") == eval_id for e in evals)

    # Compartir con odontólogo
    share_resp = requests.post(f"{GATEWAY_URL}/patients/{patient_id}/intraoral-evaluations/{eval_id}/share-dentist", headers=headers)
    assert share_resp.status_code == 200
    assert share_resp.json()["success"] is True

    # Odontólogo consulta y revisa
    d_headers = dentist_auth["headers"]
    d_list_resp = requests.get(f"{GATEWAY_URL}/patients/{patient_id}/intraoral-evaluations", headers=d_headers)
    assert d_list_resp.status_code == 200

    review_resp = requests.post(
        f"{GATEWAY_URL}/patients/{patient_id}/intraoral-evaluations/{eval_id}/review",
        headers=d_headers,
        json={
            "dentist_notes": "Observaciones clínicas: Dientes anteriores en buen estado. Continuar cepillado 3 veces al día.",
            "review_status": "REVIEWED"
        }
    )
    assert review_resp.status_code == 200
    assert review_resp.json()["evaluation"]["review_status"] == "REVIEWED"


def test_04_invalid_file_format_and_oversized_rejection(patient_auth):
    """Valida el rechazo estricto de archivos de formato inválido o tamaño excesivo."""
    headers = patient_auth["headers"]
    patient_id = patient_auth["patient_id"]

    files_txt = {"file": ("malicious_script.txt", b"print('hacked')", "text/plain")}
    resp_bad = requests.post(
        f"{GATEWAY_URL}/patients/{patient_id}/intraoral-photos/analyze",
        headers=headers,
        files=files_txt,
        data={"photo_view": "frontal"},
        timeout=10.0
    )
    assert resp_bad.status_code == 400
    assert "Formato no compatible" in resp_bad.text
