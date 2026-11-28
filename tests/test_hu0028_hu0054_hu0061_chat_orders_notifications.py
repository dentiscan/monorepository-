import json
import os
import secrets
import uuid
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
        headers = {"Idempotency-Key": f"idem-comm-{uuid.uuid4().hex[:16]}"}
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


def test_hu0028_chat_messaging_and_read_status():
    """HU0028: Chat seguro bidireccional, persistencia de mensajes y contador de no leídos (CA1, CA2, CA3, CA4)."""
    with httpx.Client(timeout=10.0) as client:
        token, clinic_id, dentist_email = _register_dentist(client, "chatdr")
        auth_header = {"Authorization": f"Bearer {token}"}
        patient_email = None
        try:
            patient_id, patient_email = _create_and_link_patient(client, token, "Valeria Morales")

            # 1. Odontólogo envía mensaje inicial (CA1)
            send_resp = client.post(
                f"{BASE_URL}/api/v1/patients/{patient_id}/chat/messages",
                headers=auth_header,
                json={"content": "Estimada Valeria, ¿cómo va la recuperación de la curación de ayer?"},
            )
            assert send_resp.status_code == 201, f"Failed to send message: {send_resp.text}"
            sent_msg = send_resp.json()
            assert sent_msg["sender_type"] == "DENTIST"
            assert sent_msg["content"] == "Estimada Valeria, ¿cómo va la recuperación de la curación de ayer?"

            # 2. Consultar historial persistente de chat (CA4)
            chat_resp = client.get(
                f"{BASE_URL}/api/v1/patients/{patient_id}/chat",
                headers=auth_header,
            )
            assert chat_resp.status_code == 200
            chat_data = chat_resp.json()
            thread_id = chat_data["thread"]["id"]
            assert len(chat_data["messages"]) >= 1
            assert chat_data["messages"][0]["content"] == "Estimada Valeria, ¿cómo va la recuperación de la curación de ayer?"

            # 3. Simular respuesta del paciente a través del endpoint de chat con sender_role="PATIENT"
            patient_msg_resp = client.post(
                f"{BASE_URL}/api/v1/patients/{patient_id}/chat/messages",
                headers=auth_header,
                json={
                    "content": "Doctor, ya no siento dolor, todo muy bien gracias.",
                    "sender_role": "PATIENT",
                },
            )
            assert patient_msg_resp.status_code == 201

            # 4. Odontólogo consulta hilos y verifica indicador de mensaje no leído (CA3)
            threads_resp = client.get(f"{BASE_URL}/api/v1/chat/threads", headers=auth_header)
            assert threads_resp.status_code == 200
            threads = threads_resp.json()
            assert len(threads) >= 1
            target_thread = next(t for t in threads if t["id"] == thread_id)
            assert target_thread["unread_dentist_count"] >= 1
            assert "Doctor, ya no siento dolor" in target_thread["last_message_text"]

            # 5. Marcar hilo como leído y verificar que el contador se resetea (CA3)
            read_resp = client.patch(f"{BASE_URL}/api/v1/chat/threads/{thread_id}/read", headers=auth_header)
            assert read_resp.status_code == 200

            threads_after_read = client.get(f"{BASE_URL}/api/v1/chat/threads", headers=auth_header).json()
            target_after = next(t for t in threads_after_read if t["id"] == thread_id)
            assert target_after["unread_dentist_count"] == 0
        finally:
            clean_qa_user(dentist_email)
            if patient_email:
                clean_qa_user(patient_email)


def test_hu0054_clinical_orders_emission_and_lifecycle():
    """HU0054: Emisión de orden clínica, inyección al chat, modificación previa y actualización de estado (CA1, CA2, CA3, CA4)."""
    with httpx.Client(timeout=10.0) as client:
        token, clinic_id, dentist_email = _register_dentist(client, "orderdr")
        auth_header = {"Authorization": f"Bearer {token}"}
        patient_email = None
        try:
            patient_id, patient_email = _create_and_link_patient(client, token, "Rodrigo Tapia")

            # 1. Crear y emitir orden clínica formal con concepto y monto (CA1, CA2)
            order_payload = {
                "patient_name": "Rodrigo Tapia",
                "concept": "Radiografía Panorámica Digital",
                "description": "Requerida para evaluación de terceras molares retenidas",
                "amount": 80.0,
                "currency": "PEN",
                "send_to_chat": True,
            }
            create_resp = client.post(
                f"{BASE_URL}/api/v1/patients/{patient_id}/orders",
                headers=auth_header,
                json=order_payload,
            )
            assert create_resp.status_code == 201, f"Failed to create order: {create_resp.text}"
            order = create_resp.json()
            order_id = order["id"]
            assert order["status"] == "PENDIENTE"
            assert order["amount"] == 80.0
            assert "ORD-2026-" in order["order_number"]

            # 2. Verificar que la orden clínica fue inyectada al chat del paciente (CA2)
            chat_resp = client.get(f"{BASE_URL}/api/v1/patients/{patient_id}/chat", headers=auth_header)
            assert chat_resp.status_code == 200
            messages = chat_resp.json()["messages"]
            order_msg = next(m for m in messages if m["message_type"] == "CLINICAL_ORDER")
            assert "Radiografía Panorámica Digital" in order_msg["content"]
            assert "80.00" in order_msg["content"]

            # 3. Modificación previa del monto y concepto antes del pago (CA4)
            update_payload = {
                "concept": "Radiografía Panorámica Digital + Informe Especializado",
                "amount": 95.0,
            }
            update_resp = client.put(
                f"{BASE_URL}/api/v1/orders/{order_id}",
                headers=auth_header,
                json=update_payload,
            )
            assert update_resp.status_code == 200
            updated_order = update_resp.json()
            assert updated_order["amount"] == 95.0
            assert "Informe Especializado" in updated_order["concept"]

            # 4. Actualización de estado a PAGADA cuando se completa (CA3)
            status_resp = client.patch(
                f"{BASE_URL}/api/v1/orders/{order_id}/status",
                headers=auth_header,
                json={"status": "PAGADA"},
            )
            assert status_resp.status_code == 200
            assert status_resp.json()["status"] == "PAGADA"

            # 5. Verificar que una orden PAGADA no permite modificaciones posteriores (CA4)
            blocked_resp = client.put(
                f"{BASE_URL}/api/v1/orders/{order_id}",
                headers=auth_header,
                json={"amount": 120.0},
            )
            assert blocked_resp.status_code == 400
        finally:
            clean_qa_user(dentist_email)
            if patient_email:
                clean_qa_user(patient_email)


def test_hu0061_notifications_center():
    """HU0061: Centro de notificaciones, conteo de no leídas, marcado individual y masivo (CA1, CA2, CA3, CA4)."""
    with httpx.Client(timeout=10.0) as client:
        token, clinic_id, dentist_email = _register_dentist(client, "notifdr")
        auth_header = {"Authorization": f"Bearer {token}"}
        patient_email = None
        try:
            patient_id, patient_email = _create_and_link_patient(client, token, "Gonzalo Vega")

            # 1. Crear una orden para disparar una notificación automática
            client.post(
                f"{BASE_URL}/api/v1/patients/{patient_id}/orders",
                headers=auth_header,
                json={
                    "patient_name": "Gonzalo Vega",
                    "concept": "Profilaxis Ultrasónica",
                    "amount": 75.0,
                    "send_to_chat": True,
                },
            )

            # 2. Odontólogo consulta sus notificaciones (CA1, CA4)
            notif_resp = client.get(f"{BASE_URL}/api/v1/notifications", headers=auth_header)
            assert notif_resp.status_code == 200
            summary = notif_resp.json()
            assert "unread_count" in summary
            assert "notifications" in summary

            # 3. Crear una notificación directa de cita para el odontólogo
            me_resp = client.get(f"{BASE_URL}/api/v1/auth/me", headers=auth_header)
            assert me_resp.status_code == 200
            dentist_user_id = me_resp.json()["user"]["id"]

            create_notif_resp = client.post(
                f"{BASE_URL}/api/v1/notifications",
                headers=auth_header,
                json={
                    "recipient_user_id": dentist_user_id,
                    "recipient_role": "DENTIST",
                    "title": "Cita Confirmada",
                    "message": "El paciente Gonzalo Vega confirmó su cita para mañana a las 10:00 AM.",
                    "notification_type": "APPOINTMENT_REMINDER",
                    "resource_type": "APPOINTMENT",
                    "resource_id": "app-test-123",
                },
            )
            assert create_notif_resp.status_code == 201

            # 4. Verificar conteo actualizado e inspeccionar notificación (CA1, CA3)
            updated_resp = client.get(f"{BASE_URL}/api/v1/notifications", headers=auth_header)
            assert updated_resp.status_code == 200
            updated_summary = updated_resp.json()
            assert updated_summary["unread_count"] >= 1
            notifs = updated_summary["notifications"]
            target_notif = next(n for n in notifs if n["title"] == "Cita Confirmada")
            assert target_notif["resource_type"] == "APPOINTMENT"
            assert target_notif["is_read"] is False

            # 5. Marcar notificación como leída (CA2)
            mark_resp = client.patch(
                f"{BASE_URL}/api/v1/notifications/{target_notif['id']}/read",
                headers=auth_header,
            )
            assert mark_resp.status_code == 200
            assert mark_resp.json()["is_read"] is True

            # 6. Marcar todas las notificaciones como leídas (CA2)
            read_all_resp = client.post(f"{BASE_URL}/api/v1/notifications/read-all", headers=auth_header)
            assert read_all_resp.status_code == 200

            final_summary = client.get(f"{BASE_URL}/api/v1/notifications", headers=auth_header).json()
            assert final_summary["unread_count"] == 0
        finally:
            clean_qa_user(dentist_email)
            if patient_email:
                clean_qa_user(patient_email)
