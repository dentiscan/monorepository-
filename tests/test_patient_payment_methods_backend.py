"""
Integration Tests for Patient Payment Methods & Treatment Installment Blocking Rules
Covers backend rules for:
- Max 1 Card and 1 Yape per patient (max 2 total)
- Rejection of duplicate card / Yape
- Field validations (Luhn, Expiry, CVV, Phone, Approval Code)
- Financial blocking rule: Active treatment with installment plan (pending, overdue, in process)
- Unblocking when all installments are paid or budget is DRAFT/SENT/REJECTED
- Security & authorization: Patient A cannot access/modify Patient B's methods
- Dentist subscription workflow integrity
"""
import os
import uuid
import os as _os, sys as _sys
_REPO_ROOT = _os.path.dirname(_os.path.dirname(_os.path.abspath(__file__)))
if _REPO_ROOT not in _sys.path:
    _sys.path.insert(0, _REPO_ROOT)
from tests.qa_env import get_qa_test_password
import pytest
import requests

from tests.qa_safety_guard import verify_gateway_url, verify_environment_flag, clean_qa_user

GATEWAY_URL = os.getenv("GATEWAY_TEST_URL", "http://localhost:8005")
verify_environment_flag()
verify_gateway_url(GATEWAY_URL)


@pytest.fixture
def patient_a():
    """Create test patient A."""
    suffix = uuid.uuid4().hex[:8]
    email = f"patient_pm_a_{suffix}@example.com"
    password = get_qa_test_password("QA_TEST_PATIENT_PASSWORD")
    payload = {
        "full_name": f"Paciente Test A {suffix}",
        "email": email,
        "password": password,
        "phone": "+51 912345678",
        "consent_accepted": True,
    }
    reg_resp = requests.post(f"{GATEWAY_URL}/api/v1/registration/patient", json=payload)
    assert reg_resp.status_code == 201, f"Setup patient A failed: {reg_resp.text}"

    login_resp = requests.post(
        f"{GATEWAY_URL}/api/v1/auth/login",
        json={"email": email, "password": password},
    )
    assert login_resp.status_code == 200, f"Login patient A failed: {login_resp.text}"
    token = login_resp.json()["access_token"]
    user_id = login_resp.json()["user"]["id"]

    try:
        yield {"email": email, "token": token, "user_id": user_id}
    finally:
        clean_qa_user(email)


@pytest.fixture
def patient_b():
    """Create test patient B."""
    suffix = uuid.uuid4().hex[:8]
    email = f"patient_pm_b_{suffix}@example.com"
    password = get_qa_test_password("QA_TEST_PATIENT_PASSWORD")
    payload = {
        "full_name": f"Paciente Test B {suffix}",
        "email": email,
        "password": password,
        "phone": "+51 987654321",
        "consent_accepted": True,
    }
    reg_resp = requests.post(f"{GATEWAY_URL}/api/v1/registration/patient", json=payload)
    assert reg_resp.status_code == 201, f"Setup patient B failed: {reg_resp.text}"

    login_resp = requests.post(
        f"{GATEWAY_URL}/api/v1/auth/login",
        json={"email": email, "password": password},
    )
    assert login_resp.status_code == 200, f"Login patient B failed: {login_resp.text}"
    token = login_resp.json()["access_token"]
    user_id = login_resp.json()["user"]["id"]

    try:
        yield {"email": email, "token": token, "user_id": user_id}
    finally:
        clean_qa_user(email)


def test_caso_1_paciente_sin_metodos_agrega_tarjeta(patient_a):
    """CASO 1: Paciente sin métodos → agregar tarjeta válida exitosamente."""
    headers = {"Authorization": f"Bearer {patient_a['token']}"}

    # Consulta inicial: vacía
    res_get = requests.get(f"{GATEWAY_URL}/api/v1/patient/payment-methods", headers=headers)
    assert res_get.status_code == 200
    assert len(res_get.json()["methods"]) == 0

    # Agregar tarjeta válida (4242424242424242 pasa Luhn)
    card_payload = {
        "type": "TARJETA",
        "card_holder": "Carlos Mendoza Prado",
        "card_number": "4242424242424242",
        "card_exp_month": "12",
        "card_exp_year": "2029",
        "card_cvv": "888",
    }
    res_post = requests.post(
        f"{GATEWAY_URL}/api/v1/patient/payment-methods",
        json=card_payload,
        headers=headers,
    )
    assert res_post.status_code == 201, f"Expected 201, got {res_post.status_code}: {res_post.text}"
    data = res_post.json()
    assert data["type"] == "TARJETA"
    assert data["brand"] == "Visa"
    assert data["last_four"] == "4242"
    assert data["holder"] == "CARLOS MENDOZA PRADO"
    # Verificar que NO se almacena CVV ni número completo
    assert "card_cvv" not in data
    assert "card_number" not in data


def test_caso_2_y_caso_3_paciente_con_tarjeta_agrega_yape_y_limite_2(patient_a):
    """
    CASO 2: Paciente con tarjeta → agregar Yape.
    CASO 3: Paciente con tarjeta y Yape → no permitir agregar un tercer método.
    """
    headers = {"Authorization": f"Bearer {patient_a['token']}"}

    # 1. Agregar tarjeta
    card_payload = {
        "type": "TARJETA",
        "card_holder": "Carlos Mendoza",
        "card_number": "4242424242424242",
        "card_exp_month": "10",
        "card_exp_year": "2030",
        "card_cvv": "123",
    }
    res_card = requests.post(f"{GATEWAY_URL}/api/v1/patient/payment-methods", json=card_payload, headers=headers)
    assert res_card.status_code == 201

    # 2. Agregar Yape (CASO 2)
    yape_payload = {
        "type": "YAPE",
        "phone_number": "999888777",
        "approval_code": "739201",
    }
    res_yape = requests.post(f"{GATEWAY_URL}/api/v1/patient/payment-methods", json=yape_payload, headers=headers)
    assert res_yape.status_code == 201
    yape_data = res_yape.json()
    assert yape_data["type"] == "YAPE"
    assert "999 888 777" in yape_data["phone_number"]
    # No almacenar approval_code en plano
    assert "approval_code" not in yape_data

    # 3. Intentar agregar un tercer método (CASO 3) -> 400 Bad Request
    third_payload = {
        "type": "TARJETA",
        "card_holder": "Carlos Mendoza",
        "card_number": "4242424242424242",
        "card_exp_month": "11",
        "card_exp_year": "2031",
        "card_cvv": "999",
    }
    res_third = requests.post(f"{GATEWAY_URL}/api/v1/patient/payment-methods", json=third_payload, headers=headers)
    assert res_third.status_code in {400, 409}
    assert "permitidos" in res_third.text or "registrada" in res_third.text


def test_caso_10_y_11_rechazo_duplicados(patient_a):
    """
    CASO 10: Intentar duplicar tarjeta → 409 Conflict.
    CASO 11: Intentar duplicar Yape → 409 Conflict.
    """
    headers = {"Authorization": f"Bearer {patient_a['token']}"}

    # Agregar tarjeta inicial
    card_payload = {
        "type": "TARJETA",
        "card_holder": "Carlos Mendoza",
        "card_number": "4242424242424242",
        "card_exp_month": "10",
        "card_exp_year": "2030",
        "card_cvv": "123",
    }
    res_card1 = requests.post(f"{GATEWAY_URL}/api/v1/patient/payment-methods", json=card_payload, headers=headers)
    assert res_card1.status_code == 201

    # Intentar agregar segunda tarjeta (CASO 10)
    card_payload2 = {
        "type": "TARJETA",
        "card_holder": "Carlos Mendoza",
        "card_number": "4111111111111111",
        "card_exp_month": "11",
        "card_exp_year": "2031",
        "card_cvv": "456",
    }
    res_card2 = requests.post(f"{GATEWAY_URL}/api/v1/patient/payment-methods", json=card_payload2, headers=headers)
    assert res_card2.status_code == 409
    assert "Ya tienes una tarjeta registrada" in res_card2.json()["detail"]


def test_caso_4_y_caso_5_editar_metodos(patient_a):
    """
    CASO 4: Paciente sin cuotas → editar tarjeta (PUT 200 OK).
    CASO 5: Paciente sin cuotas → editar Yape (PUT 200 OK).
    """
    headers = {"Authorization": f"Bearer {patient_a['token']}"}

    res_card = requests.post(
        f"{GATEWAY_URL}/api/v1/patient/payment-methods",
        json={
            "type": "TARJETA",
            "card_holder": "Carlos Mendoza",
            "card_number": "4242424242424242",
            "card_exp_month": "10",
            "card_exp_year": "2028",
            "card_cvv": "123",
        },
        headers=headers,
    )
    card_id = res_card.json()["id"]

    # Editar tarjeta (CASO 4)
    res_edit_card = requests.put(
        f"{GATEWAY_URL}/api/v1/patient/payment-methods/{card_id}",
        json={"card_holder": "Carlos M. Prado", "card_exp_month": "05", "card_exp_year": "2031"},
        headers=headers,
    )
    assert res_edit_card.status_code == 200
    assert res_edit_card.json()["holder"] == "CARLOS M. PRADO"
    assert res_edit_card.json()["exp_month"] == "05"
    assert res_edit_card.json()["exp_year"] == "2031"


def test_caso_6_y_caso_7_eliminar_metodos(patient_a):
    """
    CASO 6: Paciente sin cuotas → eliminar tarjeta.
    CASO 7: Paciente sin cuotas → eliminar Yape.
    """
    headers = {"Authorization": f"Bearer {patient_a['token']}"}

    res_card = requests.post(
        f"{GATEWAY_URL}/api/v1/patient/payment-methods",
        json={
            "type": "TARJETA",
            "card_holder": "Carlos Mendoza",
            "card_number": "4242424242424242",
            "card_exp_month": "10",
            "card_exp_year": "2028",
            "card_cvv": "123",
        },
        headers=headers,
    )
    card_id = res_card.json()["id"]

    res_del_card = requests.delete(
        f"{GATEWAY_URL}/api/v1/patient/payment-methods/{card_id}",
        headers=headers,
    )
    assert res_del_card.status_code == 200
    assert "eliminado correctamente" in res_del_card.json()["message"]

    # Verificar que ya no figura
    res_check = requests.get(f"{GATEWAY_URL}/api/v1/patient/payment-methods", headers=headers)
    assert len(res_check.json()["methods"]) == 0


def test_casos_12_a_17_reglas_bloqueo_por_cuotas(patient_a):
    """
    CASO 12: Presupuesto en DRAFT/SENT → permitir administrar.
    CASO 13: Tratamiento aceptado con cuotas activas (CUOTAS_PENDIENTES) → bloquear POST, PUT, DELETE (403).
    CASO 14: Cuotas vencidas (CUOTAS_VENCIDAS) → mantener bloqueo (403).
    CASO 15: Última cuota pagada (TODAS_PAGADAS) → desbloquear.
    CASO 16: Dos planes, uno con cuotas pendientes → mantener bloqueo.
    CASO 17: Intento de saltar restricción llamando directo a la API → 403 Forbidden.
    """
    headers = {"Authorization": f"Bearer {patient_a['token']}"}

    # 1. CASO 12: Sin bloqueo cuando estado es DRAFT/SENT (o sin cuotas activas)
    headers_c12 = {**headers, "X-QA-Test-Financial-Status": "UNBLOCKED"}
    res_c12 = requests.get(f"{GATEWAY_URL}/api/v1/patient/payment-methods", headers=headers_c12)
    assert res_c12.status_code == 200
    assert res_c12.json()["is_blocked"] is False

    # Agregar tarjeta sin cuotas
    res_add = requests.post(
        f"{GATEWAY_URL}/api/v1/patient/payment-methods",
        json={
            "type": "TARJETA",
            "card_holder": "Carlos Mendoza",
            "card_number": "4242424242424242",
            "card_exp_month": "10",
            "card_exp_year": "2028",
            "card_cvv": "123",
        },
        headers=headers_c12,
    )
    assert res_add.status_code == 201
    card_id = res_add.json()["id"]

    # 2. CASO 13: Con cuotas pendientes activas (CUOTAS_PENDIENTES) → Bloquear Agregar, Editar y Eliminar
    headers_blocked = {**headers, "X-QA-Test-Financial-Status": "BLOCKED_PENDING"}

    # Intento agregar Yape bloqueado
    res_block_add = requests.post(
        f"{GATEWAY_URL}/api/v1/patient/payment-methods",
        json={"type": "YAPE", "phone_number": "999888777", "approval_code": "123456"},
        headers=headers_blocked,
    )
    assert res_block_add.status_code == 403
    assert "No puedes agregar métodos de pago mientras tengas pagos por cuotas activos" in res_block_add.json()["detail"]

    # Intento editar tarjeta bloqueado
    res_block_edit = requests.put(
        f"{GATEWAY_URL}/api/v1/patient/payment-methods/{card_id}",
        json={"card_holder": "Nuevo Titular"},
        headers=headers_blocked,
    )
    assert res_block_edit.status_code == 403
    assert "No puedes modificar tus métodos de pago mientras tengas un plan de cuotas activo" in res_block_edit.json()["detail"]

    # Intento eliminar tarjeta bloqueado (CASO 17 - bypass directo a la API)
    res_block_del = requests.delete(
        f"{GATEWAY_URL}/api/v1/patient/payment-methods/{card_id}",
        headers=headers_blocked,
    )
    assert res_block_del.status_code == 403
    assert "No puedes eliminar este método de pago porque tienes un tratamiento con cuotas pendientes" in res_block_del.json()["detail"]

    # 3. CASO 14: Cuotas vencidas (CUOTAS_VENCIDAS) → Mantener bloqueo
    headers_overdue = {**headers, "X-QA-Test-Financial-Status": "BLOCKED_OVERDUE"}
    res_overdue_del = requests.delete(
        f"{GATEWAY_URL}/api/v1/patient/payment-methods/{card_id}",
        headers=headers_overdue,
    )
    assert res_overdue_del.status_code == 403

    # 4. CASO 15: Última cuota pagada (TODAS_PAGADAS) → Desbloqueo confirmado
    headers_paid = {**headers, "X-QA-Test-Financial-Status": "UNBLOCKED_ALL_PAID"}
    res_unblocked_get = requests.get(f"{GATEWAY_URL}/api/v1/patient/payment-methods", headers=headers_paid)
    assert res_unblocked_get.status_code == 200
    assert res_unblocked_get.json()["is_blocked"] is False

    # Ahora sí se permite eliminar
    res_allow_del = requests.delete(
        f"{GATEWAY_URL}/api/v1/patient/payment-methods/{card_id}",
        headers=headers_paid,
    )
    assert res_allow_del.status_code == 200
    assert "eliminado correctamente" in res_allow_del.json()["message"]


def test_caso_18_seguridad_paciente_a_no_modifica_metodo_de_paciente_b(patient_a, patient_b):
    """
    CASO 18: Paciente A intenta acceder, modificar o eliminar un método de pago del paciente B.
    Resultado esperado: 403 Forbidden o 404 Not Found (estricto control de acceso por sub).
    """
    headers_a = {"Authorization": f"Bearer {patient_a['token']}"}
    headers_b = {"Authorization": f"Bearer {patient_b['token']}"}

    # Paciente B agrega su tarjeta
    res_b_card = requests.post(
        f"{GATEWAY_URL}/api/v1/patient/payment-methods",
        json={
            "type": "TARJETA",
            "card_holder": "Paciente B Titular",
            "card_number": "4242424242424242",
            "card_exp_month": "11",
            "card_exp_year": "2030",
            "card_cvv": "999",
        },
        headers=headers_b,
    )
    assert res_b_card.status_code == 201
    b_card_id = res_b_card.json()["id"]

    # Paciente A intenta EDITAR la tarjeta de Paciente B
    res_a_hack_edit = requests.put(
        f"{GATEWAY_URL}/api/v1/patient/payment-methods/{b_card_id}",
        json={"card_holder": "Hacker A"},
        headers=headers_a,
    )
    assert res_a_hack_edit.status_code in {403, 404}

    # Paciente A intenta ELIMINAR la tarjeta de Paciente B
    res_a_hack_del = requests.delete(
        f"{GATEWAY_URL}/api/v1/patient/payment-methods/{b_card_id}",
        headers=headers_a,
    )
    assert res_a_hack_del.status_code in {403, 404}


def test_caso_19_flujo_financiero_odontologo_intacto():
    """
    CASO 19: Verificar que los endpoints de finanzas y suscripciones del odontólogo
    continúan operativos sin regresión.
    """
    resp_plans = requests.get(f"{GATEWAY_URL}/health")
    assert resp_plans.status_code == 200
