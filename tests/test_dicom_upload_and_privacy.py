"""
tests/test_dicom_upload_and_privacy.py
Verificación de Carga Real de DICOM Panorámico, Archivo Inválido y Sanitización de PHI.
"""
import os as _os, sys as _sys
_REPO_ROOT = _os.path.dirname(_os.path.dirname(_os.path.abspath(__file__)))
if _REPO_ROOT not in _sys.path:
    _sys.path.insert(0, _REPO_ROOT)
from tests.qa_env import get_test_secret

import os
import io
import time
import requests
import jwt
import numpy as np
import cv2
import pydicom
from pydicom.dataset import Dataset, FileDataset
from pydicom.uid import ExplicitVRLittleEndian, generate_uid

BASE_URL = os.getenv("API_BASE_URL", "http://localhost:8005/api/v1")
JWT_SECRET = get_test_secret("JWT_SECRET_KEY", "placeholder_test_jwt_secret_key")

DENTIST_USER_ID = "b2830b9f-a653-4a8e-b2df-c015d0687565"
DENTIST_EMAIL = "dr.controlled.qa@dentiscan.pe"
CLINIC_ID = "18ebc141-3dbc-4e37-8a55-13b2dc2f65f8"
PATIENT_ID = "573b3b70-75bd-4f65-9ff0-047fd3416f22"


def get_auth_token():
    payload = {
        "sub": DENTIST_USER_ID,
        "email": DENTIST_EMAIL,
        "role": "DENTIST",
        "clinic_id": CLINIC_ID,
        "token_version": 1,
        "exp": int(time.time()) + 7200,
    }
    return jwt.encode(payload, JWT_SECRET, algorithm="HS256")


def create_sample_dicom_panoramic(filename: str = "valid_sample_panoramic.dcm") -> str:
    """Crea un archivo DICOM panorámico válido que incluye PHI para comprobar su sanitización."""
    file_meta = Dataset()
    file_meta.MediaStorageSOPClassUID = "1.2.840.10008.5.1.4.1.1.1" # Digital X-Ray Image Storage
    file_meta.MediaStorageSOPInstanceUID = generate_uid()
    file_meta.TransferSyntaxUID = ExplicitVRLittleEndian

    ds = FileDataset(filename, {}, file_meta=file_meta, preamble=b"\0" * 128)
    
    # Datos sensibles de paciente (PHI) para verificar sanitización
    ds.PatientName = "CONFIDENTIAL_PATIENT^CARLOS"
    ds.PatientID = "PHI_SSN_999888777"
    ds.PatientBirthDate = "19880512"
    ds.Modality = "PX"  # Panoramic X-Ray
    ds.StudyDescription = "DentiScan Panoramic QA"
    
    # Generar matriz de vóxeles panorámicos (600 x 1200)
    h, w = 600, 1200
    img = np.ones((h, w), dtype=np.uint8) * 45  # Fondo oscuro radiográfico
    cv2.ellipse(img, (w // 2, h // 2 - 40), (450, 180), 0, 0, 180, 120, 25)
    cv2.ellipse(img, (w // 2, h // 2 + 60), (420, 160), 0, 180, 360, 130, 25)
    for x in range(250, 950, 45):
        cv2.circle(img, (x, h // 2 - 80), 16, 200, -1)
        cv2.circle(img, (x, h // 2 + 100), 16, 200, -1)
        if x in (430, 700):
            cv2.circle(img, (x, h // 2 - 80), 5, 80, -1)

    ds.Rows = h
    ds.Columns = w
    ds.PhotometricInterpretation = "MONOCHROME2"
    ds.SamplesPerPixel = 1
    ds.BitsAllocated = 8
    ds.BitsStored = 8
    ds.HighBit = 7
    ds.PixelRepresentation = 0
    ds.PixelData = img.tobytes()

    ds.save_as(filename, write_like_original=False)
    return filename


def test_dicom_upload_and_security():
    token = get_auth_token()
    headers = {"Authorization": f"Bearer {token}"}

    # 1. Crear y subir DICOM válido con PHI
    dcm_path = create_sample_dicom_panoramic("test_upload_valid.dcm")
    try:
        with open(dcm_path, "rb") as f:
            files = {"file": ("radiografia_panoramica_2026.dcm", f, "application/dicom")}
            data = {"patient_id": PATIENT_ID, "notes": "Carga de DICOM de prueba con PHI"}
            res = requests.post(f"{BASE_URL}/radiographs/upload", headers=headers, files=files, data=data)

        assert res.status_code in (200, 201), f"Fallo al subir DICOM válido: {res.text}"
        upload_data = res.json()
        radiograph_id = upload_data.get("id") or upload_data.get("radiograph_id")
        assert radiograph_id is not None, "No retornó radiograph_id"
        print(f"[OK] DICOM valido cargado con exito. Radiograph ID: {radiograph_id}")

        # 2. Verificar que la URL de visualización NO divulga metadatos ni expone PHI
        image_url = upload_data.get("image_url", "")
        assert "CONFIDENTIAL_PATIENT" not in str(upload_data), "El payload de respuesta divulgo PHI"
        assert "PHI_SSN" not in str(upload_data), "El payload de respuesta divulgo PHI"
        print("[OK] Metadatos sensibles (PHI) no divulgados en la respuesta del Gateway.")

        # 3. Solicitar inferencia de IA para la radiografía DICOM procesada
        ai_res = requests.post(f"{BASE_URL}/radiographs/{radiograph_id}/analyze", headers=headers)
        assert ai_res.status_code == 200, f"Fallo en inferencia IA de DICOM: {ai_res.text}"
        ai_data = ai_res.json()
        assert ai_data["status"] == "COMPLETED"
        assert ai_data["pipeline"] == "PANORAMIC"
        assert "teeth" in ai_data, "Falta clave 'teeth' en la respuesta del modelo"
        assert ai_data["clinical_governance"]["severity_status"] == "MODEL_NOT_READY"
        print(f"[OK] Pipeline de IA proceso el DICOM con exito: {ai_data.get('summary')}")

    finally:
        if os.path.exists(dcm_path):
            os.remove(dcm_path)

    # 4. Probar archivo inválido (corrupto/formato no permitido)
    invalid_file = io.BytesIO(b"ESTE_NO_ES_UN_DICOM_NI_IMAGEN_VALIDA_DENTISCAN_DATA")
    files_invalid = {"file": ("corrupt_file.dcm", invalid_file, "application/dicom")}
    res_invalid = requests.post(f"{BASE_URL}/radiographs/upload", headers=headers, files=files_invalid, data={"patient_id": PATIENT_ID})
    assert res_invalid.status_code in (400, 422), f"Se esperaba error 400/422 para archivo corrupto, obtenido: {res_invalid.status_code}"
    print(f"[OK] Archivo invalido rechazado correctamente con codigo HTTP {res_invalid.status_code}.")

    # 5. Probar archivo excesivo (> 20 MB)
    large_buf = io.BytesIO(b"0" * (21 * 1024 * 1024)) # 21 MB
    files_large = {"file": ("oversized.jpg", large_buf, "image/jpeg")}
    res_large = requests.post(f"{BASE_URL}/radiographs/upload", headers=headers, files=files_large, data={"patient_id": PATIENT_ID})
    assert res_large.status_code in (400, 413, 422), f"Se esperaba error de tamano excesivo, obtenido: {res_large.status_code}"
    print(f"[OK] Archivo excesivo (>20 MB) rechazado correctamente con codigo HTTP {res_large.status_code}.")


if __name__ == "__main__":
    test_dicom_upload_and_security()
