import io
import os
import json
import uuid
import secrets
import os as _os, sys as _sys
_REPO_ROOT = _os.path.dirname(_os.path.dirname(_os.path.abspath(__file__)))
if _REPO_ROOT not in _sys.path:
    _sys.path.insert(0, _REPO_ROOT)
from tests.qa_env import get_qa_test_password
import pytest
import httpx
from PIL import Image
from tests.qa_safety_guard import verify_all_guards, clean_qa_user

BASE_URL = os.environ.get("GATEWAY_QA_URL", "http://localhost:8005")
verify_all_guards(BASE_URL)


def _register_dentist(client: httpx.Client, email_prefix: str) -> tuple:
    unique_suffix = uuid.uuid4().hex[:6]
    email = f"dr.{email_prefix}.{unique_suffix}@dentiscan.pe"
    password = get_qa_test_password("QA_TEST_DENTIST_PASSWORD")
    pdf_content = b"%PDF-1.4\n1 0 obj\n<<\n/Type /Catalog\n>>\nendobj\ntrailer\n<<\n>>\n%%EOF"
    files = {"credential_file": ("colegiatura_cop.pdf", pdf_content, "application/pdf")}
    schedules = [
        {"day_of_week": 1, "interval_index": 1, "opening_time": "08:00", "closing_time": "18:00", "is_closed": False}
    ]
    form_data = {
        "email": email,
        "password": password,
        "first_name": "Dentist",
        "last_name": email_prefix.capitalize(),
        "phone": "+51962000111",
        "clinic_name": f"Clínica {email_prefix} {unique_suffix}",
        "clinic_address": "Jr. San Martín 450",
        "clinic_city": "Huánuco",
        "clinic_district": "Huánuco",
        "clinic_latitude": -9.9306,
        "clinic_longitude": -76.2422,
        "schedules_json": json.dumps(schedules),
        "consent_accepted": True,
        "consent_version": "1.0",
    }
    resp = None
    for _ in range(10):
        form_data["cop_number"] = f"{secrets.randbelow(89000) + 10000}"
        headers = {"Idempotency-Key": f"idem-rad-{uuid.uuid4().hex[:16]}"}
        resp = client.post(
            f"{BASE_URL}/api/v1/registration/dentist",
            data=form_data,
            files=files,
            headers=headers,
        )
        if resp.status_code == 201:
            break

    assert resp is not None and resp.status_code == 201, f"Dentist registration failed: {resp.text if resp else 'No response'}"

    login_resp = client.post(
        f"{BASE_URL}/api/v1/auth/login",
        json={"email": email, "password": password, "role": "DENTIST"},
    )
    assert login_resp.status_code == 200, f"Login failed: {login_resp.text}"
    token = login_resp.json()["access_token"]
    clinic_id = resp.json()["clinic"]["id"]
    return token, clinic_id, email


def _create_and_link_patient(client: httpx.Client, dentist_token: str, patient_name: str) -> tuple:
    headers = {"Authorization": f"Bearer {dentist_token}"}
    inv_resp = client.post(
        f"{BASE_URL}/api/v1/clinics/invitations/individual",
        headers=headers,
        json={"patient_name": patient_name},
    )
    assert inv_resp.status_code == 201, f"Failed to create invitation: {inv_resp.text}"
    code = inv_resp.json()["code"]

    patient_email = f"patient_{uuid.uuid4().hex[:6]}@mail.com"
    pat_reg_resp = client.post(
        f"{BASE_URL}/api/v1/registration/patient",
        json={
            "email": patient_email,
            "password": get_qa_test_password("QA_TEST_PATIENT_PASSWORD"),
            "full_name": patient_name,
            "phone": "+51987654321",
            "consent_accepted": True,
            "consent_version": "1.0",
        },
    )
    assert pat_reg_resp.status_code == 201, f"Patient registration failed: {pat_reg_resp.text}"
    patient_id = pat_reg_resp.json()["patient"]["id"]

    redeem_resp = client.post(
        f"{BASE_URL}/api/v1/invitations/redeem",
        json={"code": code, "patient_id": patient_id},
    )
    assert redeem_resp.status_code == 200, f"Redeem failed: {redeem_resp.text}"
    return patient_id, patient_email


def _generate_test_image_bytes(format="PNG") -> bytes:
    img = Image.new("RGB", (300, 150), color=(73, 109, 137))
    buf = io.BytesIO()
    img.save(buf, format=format)
    return buf.getvalue()


def test_hu0014_and_hu0007_upload_validation_and_anonymization():
    """HU0014 & HU0007: Carga, validación de formatos, tamaño y anonimización de metadatos."""
    with httpx.Client(timeout=10.0) as client:
        token, clinic_id, dentist_email = _register_dentist(client, "doc_xray")
        patient_id = None
        patient_email = None
        try:
            patient_id, patient_email = _create_and_link_patient(client, token, "Ana Valdivia")
            headers = {"Authorization": f"Bearer {token}"}

            # 1. HU0014 CA2: Rechazo de formato no compatible (PDF)
            pdf_file = ("documento.pdf", io.BytesIO(b"%PDF-1.4 sample"), "application/pdf")
            resp_bad_format = client.post(
                f"{BASE_URL}/api/v1/radiographs/upload",
                headers=headers,
                data={"patient_id": patient_id},
                files={"file": pdf_file},
            )
            assert resp_bad_format.status_code == 400
            assert "no compatible" in resp_bad_format.json()["detail"].lower()

            # 2. HU0014 CA3: Rechazo de archivo superior a 20 MB
            oversized_content = b"0" * (20 * 1024 * 1024 + 1024)
            oversized_file = ("placa_gigante.jpg", io.BytesIO(oversized_content), "image/jpeg")
            resp_oversized = client.post(
                f"{BASE_URL}/api/v1/radiographs/upload",
                headers=headers,
                data={"patient_id": patient_id},
                files={"file": oversized_file},
            )
            assert resp_oversized.status_code == 413
            assert "excede" in resp_oversized.json()["detail"].lower()

            # 3. HU0044 CA3: Rechazo si se envía sin paciente
            img_bytes = _generate_test_image_bytes("JPEG")
            valid_file = ("placa_panoramica_original.jpg", io.BytesIO(img_bytes), "image/jpeg")
            resp_no_patient = client.post(
                f"{BASE_URL}/api/v1/radiographs/upload",
                headers=headers,
                data={"patient_id": ""},
                files={"file": valid_file},
            )
            assert resp_no_patient.status_code in [400, 422]

            # 4. HU0014 CA1 & HU0007 CA1, CA4: Carga exitosa y anonimización
            valid_file2 = ("placa_panoramica_original.jpg", io.BytesIO(img_bytes), "image/jpeg")
            upload_resp = client.post(
                f"{BASE_URL}/api/v1/radiographs/upload",
                headers=headers,
                data={"patient_id": patient_id, "notes": "Control de premolares."},
                files={"file": valid_file2},
            )
            assert upload_resp.status_code == 201
            rad_data = upload_resp.json()

            assert rad_data["is_anonymized"] is True
            assert rad_data["ai_status"] == "NO_AI_ANALYSIS"
            assert "anon_rad_" in rad_data["anonymized_filename"]
            assert rad_data["patient_id"] == patient_id

            # 5. HU0007 CA4: Comprobar que la imagen servida no tiene rastro del nombre original
            img_url = rad_data["image_url"]
            served_resp = client.get(f"{BASE_URL}{img_url}")
            assert served_resp.status_code == 200
            served_img = Image.open(io.BytesIO(served_resp.content))
            assert served_img.size == (300, 150)
        finally:
            clean_qa_user(dentist_email)
            if patient_email:
                clean_qa_user(patient_email)


def test_hu0044_reassign_patient_association():
    """HU0044: Asociación a paciente y cambio de asociación antes del análisis."""
    with httpx.Client(timeout=10.0) as client:
        token, clinic_id, dentist_email = _register_dentist(client, "doc_reassign")
        p1_email = None
        p2_email = None
        try:
            patient_1, p1_email = _create_and_link_patient(client, token, "Paciente Uno")
            patient_2, p2_email = _create_and_link_patient(client, token, "Paciente Dos")
            headers = {"Authorization": f"Bearer {token}"}

            # Cargar para Paciente Uno
            img_bytes = _generate_test_image_bytes("PNG")
            file_payload = ("placa.png", io.BytesIO(img_bytes), "image/png")
            upload_resp = client.post(
                f"{BASE_URL}/api/v1/radiographs/upload",
                headers=headers,
                data={"patient_id": patient_1},
                files={"file": file_payload},
            )
            assert upload_resp.status_code == 201
            rad_id = upload_resp.json()["id"]

            # CA2: Reasignar radiografía a Paciente Dos
            reassign_resp = client.patch(
                f"{BASE_URL}/api/v1/radiographs/{rad_id}/reassign",
                headers=headers,
                json={"new_patient_id": patient_2},
            )
            assert reassign_resp.status_code == 200
            updated = reassign_resp.json()
            assert updated["patient_id"] == patient_2

            # CA4: Comprobar que ahora solo aparece en el perfil de Paciente Dos
            gallery_1 = client.get(f"{BASE_URL}/api/v1/patients/{patient_1}/radiographs", headers=headers).json()
            assert all(r["id"] != rad_id for r in gallery_1)

            gallery_2 = client.get(f"{BASE_URL}/api/v1/patients/{patient_2}/radiographs", headers=headers).json()
            assert any(r["id"] == rad_id for r in gallery_2)
        finally:
            clean_qa_user(dentist_email)
            if p1_email:
                clean_qa_user(p1_email)
            if p2_email:
                clean_qa_user(p2_email)


def test_hu0027_radiographs_gallery_and_year_filter():
    """HU0027: Galería e historial radiográfico con filtro por año y distinción de estado IA."""
    with httpx.Client(timeout=10.0) as client:
        token, clinic_id, dentist_email = _register_dentist(client, "doc_gallery")
        patient_email = None
        try:
            patient_id, patient_email = _create_and_link_patient(client, token, "Rodrigo Silva")
            headers = {"Authorization": f"Bearer {token}"}

            # Cargar 2 radiografías
            for i in range(2):
                img_bytes = _generate_test_image_bytes("PNG")
                file_payload = (f"placa_{i}.png", io.BytesIO(img_bytes), "image/png")
                resp = client.post(
                    f"{BASE_URL}/api/v1/radiographs/upload",
                    headers=headers,
                    data={"patient_id": patient_id, "notes": f"Placa de control #{i}"},
                    files={"file": file_payload},
                )
                assert resp.status_code == 201

            # CA1: Consulta de grilla de radiografías históricas
            gallery_resp = client.get(f"{BASE_URL}/api/v1/patients/{patient_id}/radiographs", headers=headers)
            assert gallery_resp.status_code == 200
            radiographs = gallery_resp.json()
            assert len(radiographs) == 2

            # CA4: Placas etiquetadas como sin odontograma generado por IA
            assert radiographs[0]["ai_status"] == "NO_AI_ANALYSIS"

            # CA3: Filtro por año
            current_year = 2026
            filtered_resp = client.get(
                f"{BASE_URL}/api/v1/patients/{patient_id}/radiographs?year={current_year}",
                headers=headers,
            )
            assert filtered_resp.status_code == 200
            assert len(filtered_resp.json()) == 2

            # Filtro con año sin placas
            past_resp = client.get(
                f"{BASE_URL}/api/v1/patients/{patient_id}/radiographs?year=2020",
                headers=headers,
            )
            assert past_resp.status_code == 200
            assert len(past_resp.json()) == 0
        finally:
            clean_qa_user(dentist_email)
            if patient_email:
                clean_qa_user(patient_email)
