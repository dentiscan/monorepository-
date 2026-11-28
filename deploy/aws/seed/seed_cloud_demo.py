"""
deploy/aws/seed/seed_cloud_demo.py
Inicializa un conjunto de demostracion 100% sintetico (cero datos clinicos reales de dentiscan_db)
en una instancia Cloud/AWS limpia a traves del API Gateway HTTP, validando:
1. Registro saga de odontologo sintetico demo + clinica + suscripcion trial.
2. Creacion de codigo compartido y registro de paciente sintetico vinculado (Ley N 29733).
3. Carga y anonimizacion de muestras radiograficas limpias no-Test en almacenamiento configurado (Local o S3).
Nota de seguridad: lee contraseñas unicamente desde variables de entorno (DEMO_DENTIST_PASSWORD /
DEMO_PATIENT_PASSWORD) o genera contraseñas efimeras en memoria sin imprimir secretos ni guardarlos.
"""

from __future__ import annotations

import json
import os
import secrets
import sys
import uuid
from pathlib import Path

import httpx


def _require_or_generate_ephemeral_pw(env_name: str) -> str:
    val = (os.environ.get(env_name) or "").strip()
    if val:
        return val
    return "Demo_" + secrets.token_urlsafe(12) + "9!"


def main() -> int:
    base_url = (os.environ.get("CLOUD_GATEWAY_URL") or "http://127.0.0.1:8080").rstrip("/")
    dentist_email = os.environ.get("DEMO_DENTIST_EMAIL", "dr.demo.cloud@example.com")
    patient_email = os.environ.get("DEMO_PATIENT_EMAIL", "paciente.demo.cloud@example.com")
    dentist_pw = _require_or_generate_ephemeral_pw("DEMO_DENTIST_PASSWORD")
    patient_pw = _require_or_generate_ephemeral_pw("DEMO_PATIENT_PASSWORD")

    sample_dir = Path(__file__).resolve().parent / "sample_images"
    sample_panos = sorted(sample_dir.glob("demo_pano_*.jpg"))
    if not sample_panos:
        raise FileNotFoundError(f"No hay imagenes panoramias demo limpias en {sample_dir}")

    report: dict = {
        "gateway_url": base_url,
        "dentist_registered_or_reused": False,
        "patient_registered_or_reused": False,
        "uploaded_radiographs": [],
        "mode": "SYNTHETIC_DEMO_ZERO_PII",
    }

    with httpx.Client(base_url=base_url, timeout=60.0) as client:
        # 1. Login o registro de odontologo sintetico
        login_res = client.post(
            "/api/v1/auth/login",
            json={"email": dentist_email, "password": dentist_pw},
        )
        if login_res.status_code != 200:
            reg_dent = client.post(
                "/api/v1/registration/dentist",
                headers={"Idempotency-Key": f"seed_dent_{uuid.uuid4().hex[:12]}"},
                data={
                    "email": dentist_email,
                    "password": dentist_pw,
                    "first_name": "Elena",
                    "last_name": "Demo Cloud",
                    "cop_number": os.environ.get("DEMO_COP_NUMBER", "91042"),
                    "phone": "900000101",
                    "clinic_name": "Clinica Demo DentiScan Cloud",
                    "clinic_address": "Av. Universitaria 100 Demo",
                    "clinic_city": "Huanuco",
                    "clinic_district": "Huanuco",
                    "clinic_latitude": "-9.9306",
                    "clinic_longitude": "-76.2422",
                    "consent_accepted": "true",
                    "consent_version": "1.0",
                },
            )
            if reg_dent.status_code not in (200, 201):
                raise RuntimeError(f"Error registrando odontologo demo: {reg_dent.status_code} {reg_dent.text}")
            login_res = client.post(
                "/api/v1/auth/login",
                json={"email": dentist_email, "password": dentist_pw},
            )
            if login_res.status_code != 200:
                raise RuntimeError(f"Login odontologo fallo tras registro: {login_res.status_code}")

        dent_token = login_res.json()["access_token"]
        dent_headers = {"Authorization": f"Bearer {dent_token}"}
        report["dentist_registered_or_reused"] = True

        # 2. Obtener codigo compartido de clinica y vincular paciente sintetico
        inv_res = client.get("/api/v1/clinics/invitations/shared", headers=dent_headers)
        if inv_res.status_code not in (200, 201):
            raise RuntimeError(f"Error generando invitacion compartida: {inv_res.status_code} {inv_res.text}")
        inv_code = inv_res.json()["code"]

        pat_login = client.post(
            "/api/v1/auth/login",
            json={"email": patient_email, "password": patient_pw},
        )
        if pat_login.status_code != 200:
            reg_pat = client.post(
                "/api/v1/registration/patient",
                headers={"Idempotency-Key": f"seed_pat_{uuid.uuid4().hex[:12]}"},
                json={
                    "full_name": "Paciente Demo Sintetico",
                    "first_name": "Paciente",
                    "last_name": "Demo Sintetico",
                    "email": patient_email,
                    "password": patient_pw,
                    "phone": "900000202",
                    "invitation_code": inv_code,
                    "consent_accepted": True,
                    "consent_version": "1.0",
                },
            )
            if reg_pat.status_code not in (200, 201):
                raise RuntimeError(f"Error registrando paciente demo: {reg_pat.status_code} {reg_pat.text}")
            pat_login = client.post(
                "/api/v1/auth/login",
                json={"email": patient_email, "password": patient_pw},
            )
        report["patient_registered_or_reused"] = True

        # Resolver ID del paciente en directorio clinico
        dir_res = client.get("/api/v1/patients/directory", headers=dent_headers)
        if dir_res.status_code != 200:
            raise RuntimeError(f"Error listando directorio demo: {dir_res.status_code}")
        patients_list = dir_res.json()
        if isinstance(patients_list, dict):
            patients_list = patients_list.get("patients") or []
        if not patients_list:
            raise RuntimeError("No se encontro paciente demo en directorio.")
        patient_id = str(patients_list[0]["id"])

        # 3. Subir radiografias panoramicas no-Test autorizadas si aun no existen
        existing_rads = client.get(f"/api/v1/patients/{patient_id}/radiographs", headers=dent_headers)
        existing_count = len(existing_rads.json()) if existing_rads.status_code == 200 and isinstance(existing_rads.json(), list) else 0
        if existing_count == 0:
            for idx, pano_path in enumerate(sample_panos, 1):
                with open(pano_path, "rb") as img_f:
                    up = client.post(
                        "/api/v1/radiographs/upload",
                        headers=dent_headers,
                        data={
                            "patient_id": patient_id,
                            "notes": f"Muestra panoramica no-Test demo #{idx} (V10 cloud seed).",
                        },
                        files={"file": (pano_path.name, img_f, "image/jpeg")},
                    )
                if up.status_code not in (200, 201):
                    raise RuntimeError(f"Error subiendo {pano_path.name}: {up.status_code} {up.text}")
                rad_obj = up.json()
                report["uploaded_radiographs"].append(
                    {
                        "radiograph_id": rad_obj.get("id"),
                        "anonymized_filename": rad_obj.get("anonymized_filename"),
                        "source_sample": pano_path.name,
                    }
                )
        else:
            report["existing_radiographs_reused"] = existing_count

    print(json.dumps(report, indent=2, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    sys.exit(main())
