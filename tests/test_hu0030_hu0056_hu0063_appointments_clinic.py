import json
import os
import secrets
import uuid
from datetime import date, timedelta
import os as _os, sys as _sys
_REPO_ROOT = _os.path.dirname(_os.path.dirname(_os.path.abspath(__file__)))
if _REPO_ROOT not in _sys.path:
    _sys.path.insert(0, _REPO_ROOT)
from tests.qa_env import get_qa_test_password
import pytest
import httpx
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
        headers = {"Idempotency-Key": f"idem-sch-{uuid.uuid4().hex[:16]}"}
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


def test_hu0030_appointment_creation_and_overlap_prevention():
    """HU0030: Agendamiento de citas y prevención estricta de solapamiento de horarios (CA1, CA2, CA3)."""
    with httpx.Client(timeout=10.0) as client:
        token, clinic_id, dentist_email = _register_dentist(client, "sched1")
        auth_header = {"Authorization": f"Bearer {token}"}
        patient_email = None
        try:
            patient_id, patient_email = _create_and_link_patient(client, token, "Carlos Benítez")
            target_date = (date.today() + timedelta(days=2)).isoformat()

            # 1. Crear primera cita (09:00 - 10:00)
            c1_payload = {
                "patient_id": patient_id,
                "patient_name": "Carlos Benítez",
                "appointment_date": target_date,
                "start_time": "09:00",
                "end_time": "10:00",
                "appointment_type": "EVALUACION",
                "reason": "Evaluación diagnóstica inicial",
                "notes": "Paciente refiere dolor leve",
            }
            resp1 = client.post(f"{BASE_URL}/api/v1/appointments", headers=auth_header, json=c1_payload)
            assert resp1.status_code == 201, f"Error creating appointment: {resp1.text}"
            c1 = resp1.json()
            assert c1["status"] == "PROGRAMADA"
            assert c1["patient_name"] == "Carlos Benítez"
            assert c1["appointment_type"] == "EVALUACION"

            # 2. Intentar crear cita que se solapa (09:30 - 10:30) -> Conflicto 409
            overlap_payload = {
                "patient_id": patient_id,
                "patient_name": "Carlos Benítez",
                "appointment_date": target_date,
                "start_time": "09:30",
                "end_time": "10:30",
                "appointment_type": "TRATAMIENTO",
                "reason": "Cita solapada",
            }
            resp_conflict = client.post(f"{BASE_URL}/api/v1/appointments", headers=auth_header, json=overlap_payload)
            assert resp_conflict.status_code == 409
            assert "Conflicto de horario" in resp_conflict.json()["detail"]

            # 3. Intentar crear cita que se solapa por el inicio (08:30 - 09:30) -> Conflicto 409
            overlap_payload2 = {
                "patient_id": patient_id,
                "patient_name": "Carlos Benítez",
                "appointment_date": target_date,
                "start_time": "08:30",
                "end_time": "09:30",
                "appointment_type": "CONTROL",
            }
            resp_conflict2 = client.post(f"{BASE_URL}/api/v1/appointments", headers=auth_header, json=overlap_payload2)
            assert resp_conflict2.status_code == 409

            # 4. Crear cita inmediatamente después (10:00 - 11:00) -> Exitosa
            c2_payload = {
                "patient_id": patient_id,
                "patient_name": "Carlos Benítez",
                "appointment_date": target_date,
                "start_time": "10:00",
                "end_time": "11:00",
                "appointment_type": "TRATAMIENTO",
                "reason": "Restauración pieza 16",
            }
            resp2 = client.post(f"{BASE_URL}/api/v1/appointments", headers=auth_header, json=c2_payload)
            assert resp2.status_code == 201
            c2 = resp2.json()
            assert c2["status"] == "PROGRAMADA"
        finally:
            clean_qa_user(dentist_email)
            if patient_email:
                clean_qa_user(patient_email)


def test_hu0030_appointment_reschedule_and_cancellation():
    """HU0030 CA4: Reprogramación con validación de no-cruce y cancelación liberando turno."""
    with httpx.Client(timeout=10.0) as client:
        token, clinic_id, dentist_email = _register_dentist(client, "sched2")
        auth_header = {"Authorization": f"Bearer {token}"}
        patient_email = None
        try:
            patient_id, patient_email = _create_and_link_patient(client, token, "Elena Rosales")
            target_date = (date.today() + timedelta(days=3)).isoformat()

            # Crear cita 1: 09:00 - 10:00
            resp1 = client.post(
                f"{BASE_URL}/api/v1/appointments",
                headers=auth_header,
                json={
                    "patient_id": patient_id,
                    "patient_name": "Elena Rosales",
                    "appointment_date": target_date,
                    "start_time": "09:00",
                    "end_time": "10:00",
                    "appointment_type": "EVALUACION",
                },
            )
            assert resp1.status_code == 201
            c1_id = resp1.json()["id"]

            # Crear cita 2: 11:00 - 12:00
            resp2 = client.post(
                f"{BASE_URL}/api/v1/appointments",
                headers=auth_header,
                json={
                    "patient_id": patient_id,
                    "patient_name": "Elena Rosales",
                    "appointment_date": target_date,
                    "start_time": "11:00",
                    "end_time": "12:00",
                    "appointment_type": "TRATAMIENTO",
                },
            )
            assert resp2.status_code == 201
            c2_id = resp2.json()["id"]

            # 1. Intentar reprogramar cita 1 al horario de cita 2 (11:30 - 12:30) -> Conflicto 409
            resched_conflict = client.put(
                f"{BASE_URL}/api/v1/appointments/{c1_id}",
                headers=auth_header,
                json={
                    "appointment_date": target_date,
                    "start_time": "11:30",
                    "end_time": "12:30",
                    "notes": "Intento con solapamiento",
                },
            )
            assert resched_conflict.status_code == 409
            assert "Conflicto al reprogramar" in resched_conflict.json()["detail"]

            # 2. Reprogramar cita 1 a un horario libre (14:00 - 15:00) -> 200 OK
            resched_ok = client.put(
                f"{BASE_URL}/api/v1/appointments/{c1_id}",
                headers=auth_header,
                json={
                    "appointment_date": target_date,
                    "start_time": "14:00",
                    "end_time": "15:00",
                    "notes": "Reprogramado a la tarde",
                },
            )
            assert resched_ok.status_code == 200
            updated_c1 = resched_ok.json()
            assert updated_c1["start_time"] == "14:00:00"

            # 3. Cancelar cita 2 -> 200 OK y status CANCELADA
            cancel_resp = client.patch(
                f"{BASE_URL}/api/v1/appointments/{c2_id}/cancel",
                headers=auth_header,
                json={"cancellation_reason": "Paciente solicitó postergación"},
            )
            assert cancel_resp.status_code == 200
            cancelled_c2 = cancel_resp.json()
            assert cancelled_c2["status"] == "CANCELADA"
            assert cancelled_c2["cancellation_reason"] == "Paciente solicitó postergación"

            # 4. Verificar que el horario de cita 2 (11:00 - 12:00) quedó liberado creando una nueva cita
            reoccupy_resp = client.post(
                f"{BASE_URL}/api/v1/appointments",
                headers=auth_header,
                json={
                    "patient_id": patient_id,
                    "patient_name": "Elena Rosales",
                    "appointment_date": target_date,
                    "start_time": "11:00",
                    "end_time": "12:00",
                    "appointment_type": "URGENCIA",
                },
            )
            assert reoccupy_resp.status_code == 201
        finally:
            clean_qa_user(dentist_email)
            if patient_email:
                clean_qa_user(patient_email)


def test_hu0056_agenda_filtering_and_time_blocks():
    """HU0056: Filtros avanzados de agenda por estado, tipo y bloques horarios (MANANA, TARDE, NOCHE)."""
    with httpx.Client(timeout=10.0) as client:
        token, clinic_id, dentist_email = _register_dentist(client, "sched3")
        auth_header = {"Authorization": f"Bearer {token}"}
        patient_email = None
        try:
            patient_id, patient_email = _create_and_link_patient(client, token, "Mauricio Solano")
            target_date = (date.today() + timedelta(days=4)).isoformat()

            # Mañana: 09:00 - 10:00 (EVALUACION)
            client.post(
                f"{BASE_URL}/api/v1/appointments",
                headers=auth_header,
                json={
                    "patient_id": patient_id,
                    "patient_name": "Mauricio Solano",
                    "appointment_date": target_date,
                    "start_time": "09:00",
                    "end_time": "10:00",
                    "appointment_type": "EVALUACION",
                },
            )

            # Tarde: 15:00 - 16:00 (TRATAMIENTO)
            client.post(
                f"{BASE_URL}/api/v1/appointments",
                headers=auth_header,
                json={
                    "patient_id": patient_id,
                    "patient_name": "Mauricio Solano",
                    "appointment_date": target_date,
                    "start_time": "15:00",
                    "end_time": "16:00",
                    "appointment_type": "TRATAMIENTO",
                },
            )

            # Noche: 19:30 - 20:30 (CONTROL)
            client.post(
                f"{BASE_URL}/api/v1/appointments",
                headers=auth_header,
                json={
                    "patient_id": patient_id,
                    "patient_name": "Mauricio Solano",
                    "appointment_date": target_date,
                    "start_time": "19:30",
                    "end_time": "20:30",
                    "appointment_type": "CONTROL",
                },
            )

            # 1. Filtrar por bloque MANANA
            resp_manana = client.get(
                f"{BASE_URL}/api/v1/appointments",
                headers=auth_header,
                params={"appointment_date": target_date, "time_block": "MANANA"},
            )
            assert resp_manana.status_code == 200
            items_manana = resp_manana.json()
            assert len(items_manana) == 1
            assert items_manana[0]["appointment_type"] == "EVALUACION"

            # 2. Filtrar por bloque TARDE
            resp_tarde = client.get(
                f"{BASE_URL}/api/v1/appointments",
                headers=auth_header,
                params={"appointment_date": target_date, "time_block": "TARDE"},
            )
            assert resp_tarde.status_code == 200
            items_tarde = resp_tarde.json()
            assert len(items_tarde) == 1
            assert items_tarde[0]["appointment_type"] == "TRATAMIENTO"

            # 3. Filtrar por bloque NOCHE
            resp_noche = client.get(
                f"{BASE_URL}/api/v1/appointments",
                headers=auth_header,
                params={"appointment_date": target_date, "time_block": "NOCHE"},
            )
            assert resp_noche.status_code == 200
            items_noche = resp_noche.json()
            assert len(items_noche) == 1
            assert items_noche[0]["appointment_type"] == "CONTROL"

            # 4. Filtrar por tipo y estado
            resp_filter = client.get(
                f"{BASE_URL}/api/v1/appointments",
                headers=auth_header,
                params={"appointment_date": target_date, "appointment_type": "TRATAMIENTO", "status": "PROGRAMADA"},
            )
            assert resp_filter.status_code == 200
            assert len(resp_filter.json()) == 1
        finally:
            clean_qa_user(dentist_email)
            if patient_email:
                clean_qa_user(patient_email)


def test_hu0063_clinic_settings_and_schedules():
    """HU0063: Ajustes de ubicación física, coordenadas del mapa y horarios regulares/excepciones."""
    with httpx.Client(timeout=10.0) as client:
        token, clinic_id, dentist_email = _register_dentist(client, "cliniccfg")
        auth_header = {"Authorization": f"Bearer {token}"}
        try:
            # 1. Obtener configuración completa de la clínica
            resp_detail = client.get(f"{BASE_URL}/api/v1/clinics/my-clinic", headers=auth_header)
            assert resp_detail.status_code == 200
            clinic_info = resp_detail.json()
            assert clinic_info["city"] == "Huánuco"
            assert "schedules" in clinic_info

            # 2. Actualizar datos de ubicación física y coordenadas
            update_loc = {
                "name": "Clínica Dental Especializada Huánuco",
                "address": "Av. Dos de Mayo 789",
                "city": "Huánuco",
                "district": "Huánuco",
                "reference": "Frente a la Plaza de Armas",
                "latitude": -9.9288,
                "longitude": -76.2415,
            }
            resp_update = client.put(f"{BASE_URL}/api/v1/clinics/my-clinic", headers=auth_header, json=update_loc)
            assert resp_update.status_code == 200
            updated = resp_update.json()
            assert updated["name"] == "Clínica Dental Especializada Huánuco"
            assert updated["reference"] == "Frente a la Plaza de Armas"
            assert updated["latitude"] == -9.9288

            # 3. Actualizar matriz de horarios y excepciones
            schedules_update = {
                "schedules": [
                    {
                        "day_of_week": 1,
                        "interval_index": 1,
                        "opening_time": "08:30:00",
                        "closing_time": "13:00:00",
                        "is_closed": False,
                    },
                    {
                        "day_of_week": 1,
                        "interval_index": 2,
                        "opening_time": "15:00:00",
                        "closing_time": "20:00:00",
                        "is_closed": False,
                    },
                    {
                        "day_of_week": 7,
                        "interval_index": 1,
                        "opening_time": "09:00:00",
                        "closing_time": "13:00:00",
                        "is_closed": True,
                    },
                ],
                "special_schedules": [
                    {
                        "specific_date": "2026-12-25",
                        "reason": "Navidad - Feriado",
                        "is_closed": True,
                    }
                ],
            }
            resp_sch = client.put(f"{BASE_URL}/api/v1/clinics/my-clinic/schedules", headers=auth_header, json=schedules_update)
            assert resp_sch.status_code == 200
            sch_data = resp_sch.json()
            assert len(sch_data["schedules"]) == 3
            assert len(sch_data["special_schedules"]) == 1
            assert sch_data["special_schedules"][0]["reason"] == "Navidad - Feriado"
        finally:
            clean_qa_user(dentist_email)
