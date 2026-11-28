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


def _register_test_dentist(client: httpx.Client, prefix: str) -> tuple[str, str, str]:
    """Helper to register a temporary dentist and clinic for test isolation."""
    unique_suffix = uuid.uuid4().hex[:6]
    email = f"dr.test_{prefix}_{unique_suffix}@dentiscan.pe"
    password = get_qa_test_password("QA_TEST_DENTIST_PASSWORD")
    pdf_content = b"%PDF-1.4\n1 0 obj\n<<\n/Type /Catalog\n>>\nendobj\ntrailer\n<<\n>>\n%%EOF"
    files = {"credential_file": ("colegiatura_cop.pdf", pdf_content, "application/pdf")}
    schedules = [
        {"day_of_week": 1, "interval_index": 1, "opening_time": "08:00", "closing_time": "18:00", "is_closed": False}
    ]
    form_data = {
        "email": email,
        "password": password,
        "first_name": "DrTest",
        "last_name": prefix.capitalize(),
        "phone": "+51962000222",
        "clinic_name": f"Clínica Test {prefix} {unique_suffix}",
        "clinic_address": "Av. Test 123",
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
        headers = {"Idempotency-Key": f"idem-test-{uuid.uuid4().hex[:16]}"}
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


def test_persistence_create_edit_delete_reopen():
    """Validación automatizada de persistencia de catálogo: Crear, Editar, Eliminar y Reabrir."""
    with httpx.Client(timeout=10.0) as client:
        dentist_token, clinic_id, dentist_email = _register_test_dentist(client, "persist")
        auth_header = {"Authorization": f"Bearer {dentist_token}"}
        try:
            test_proc_name = f"TEST_PERSIST_Corona_Zirconio_{uuid.uuid4().hex[:4]}"
            
            # 1. CREAR PROCEDIMIENTO Y VOLVER A CONSULTAR
            create_resp = client.post(
                f"{BASE_URL}/api/v1/procedures",
                headers=auth_header,
                json={
                    "name": test_proc_name,
                    "category": "REHABILITACION",
                    "price": 550.0,
                    "estimated_duration_minutes": 75,
                    "description": "Corona de zirconio multicapa de alta resistencia",
                },
            )
            assert create_resp.status_code == 201, f"Creación fallida: {create_resp.text}"
            created_data = create_resp.json()
            proc_id = created_data["id"]
            assert created_data["name"] == test_proc_name
            assert created_data["price"] == 550.0

            # Volver a consultar inmediatamente (verificación de persistencia)
            list_resp = client.get(f"{BASE_URL}/api/v1/procedures?active_only=true", headers=auth_header)
            assert list_resp.status_code == 200
            found = next((p for p in list_resp.json() if p["id"] == proc_id), None)
            assert found is not None, "El procedimiento recién creado debe persistir en la consulta al catálogo"
            assert found["name"] == test_proc_name
            assert found["price"] == 550.0

            # 2. EDITAR PROCEDIMIENTO Y VOLVER A CONSULTAR
            edit_resp = client.put(
                f"{BASE_URL}/api/v1/procedures/{proc_id}",
                headers=auth_header,
                json={
                    "price": 620.0,
                    "description": "Corona de zirconio multicapa modificada",
                },
            )
            assert edit_resp.status_code == 200, f"Edición fallida: {edit_resp.text}"
            assert edit_resp.json()["price"] == 620.0

            # Volver a consultar para comprobar persistencia de edición
            list_resp2 = client.get(f"{BASE_URL}/api/v1/procedures?active_only=true", headers=auth_header)
            assert list_resp2.status_code == 200
            found2 = next((p for p in list_resp2.json() if p["id"] == proc_id), None)
            assert found2 is not None
            assert found2["price"] == 620.0, "El precio editado debe persistir en la base de datos"
            assert found2["description"] == "Corona de zirconio multicapa modificada"

            # 3. ELIMINAR LÓGICAMENTE Y COMPROBAR AUSENCIA EN CATÁLOGO ACTIVO
            del_resp = client.delete(
                f"{BASE_URL}/api/v1/procedures/{proc_id}",
                headers=auth_header,
            )
            assert del_resp.status_code == 200, f"Eliminación lógica fallida: {del_resp.text}"

            # Comprobar ausencia en catálogo activo
            list_active = client.get(f"{BASE_URL}/api/v1/procedures?active_only=true", headers=auth_header)
            assert list_active.status_code == 200
            found_active = next((p for p in list_active.json() if p["id"] == proc_id), None)
            assert found_active is None, "El procedimiento eliminado lógicamente NO debe aparecer en el catálogo activo"

            # Comprobar existencia en catálogo inactivo (soft-delete preservation)
            list_all = client.get(f"{BASE_URL}/api/v1/procedures?active_only=false", headers=auth_header)
            assert list_all.status_code == 200
            found_all = next((p for p in list_all.json() if p["id"] == proc_id), None)
            assert found_all is not None, "El procedimiento debe existir como soft-deleted para preservar trazabilidad"
            assert found_all["is_active"] is False

            # 4. REABRIR EL CATÁLOGO DESDE AJUSTES (Simulación de nueva navegación)
            reopen_resp = client.get(f"{BASE_URL}/api/v1/procedures", headers=auth_header)
            assert reopen_resp.status_code == 200
            reopen_catalog = reopen_resp.json()
            assert not any(p["id"] == proc_id for p in reopen_catalog), "Al reabrir el catálogo, el procedimiento eliminado no debe mostrarse"
        finally:
            clean_qa_user(dentist_email)


def test_unauthorized_access_rejection():
    """Validación de rechazo de acceso sin autorización (401)."""
    with httpx.Client(timeout=10.0) as client:
        # Petición GET sin token
        resp_no_token = client.get(f"{BASE_URL}/api/v1/procedures")
        assert resp_no_token.status_code == 401, "Acceso a procedimientos sin token debe ser rechazado con 401"

        # Petición POST con token falso/inválido
        resp_invalid_token = client.post(
            f"{BASE_URL}/api/v1/procedures",
            headers={"Authorization": "Bearer token_falso_invalido_123"},
            json={"name": "TEST_INVALID", "category": "OPERATORIA", "price": 100.0},
        )
        assert resp_invalid_token.status_code == 401, "Token inválido debe ser rechazado con 401"

        # Petición PUT sin token
        resp_put = client.put(
            f"{BASE_URL}/api/v1/procedures/{uuid.uuid4()}",
            json={"price": 150.0},
        )
        assert resp_put.status_code == 401, "Edición sin token debe ser rechazada con 401"

        # Petición DELETE sin token
        resp_del = client.delete(f"{BASE_URL}/api/v1/procedures/{uuid.uuid4()}")
        assert resp_del.status_code == 401, "Eliminación sin token debe ser rechazada con 401"


def test_multi_tenant_clinic_isolation():
    """Validación de aislamiento estricto entre clínicas (Multi-tenancy)."""
    with httpx.Client(timeout=10.0) as client:
        token_clinic_a, clinic_id_a, dentist_email_a = _register_test_dentist(client, "clina")
        token_clinic_b, clinic_id_b, dentist_email_b = _register_test_dentist(client, "clinb")

        header_a = {"Authorization": f"Bearer {token_clinic_a}"}
        header_b = {"Authorization": f"Bearer {token_clinic_b}"}

        try:
            # Clínica A crea un procedimiento exclusivo
            test_proc_a = f"TEST_PERSIST_Exclusivo_ClinA_{uuid.uuid4().hex[:4]}"
            create_resp_a = client.post(
                f"{BASE_URL}/api/v1/procedures",
                headers=header_a,
                json={
                    "name": test_proc_a,
                    "category": "ORTODONCIA",
                    "price": 1500.0,
                    "estimated_duration_minutes": 90,
                },
            )
            assert create_resp_a.status_code == 201
            proc_a_id = create_resp_a.json()["id"]

            # Clínica B consulta su catálogo y NO debe ver el procedimiento de Clínica A
            catalog_b = client.get(f"{BASE_URL}/api/v1/procedures", headers=header_b).json()
            assert not any(p["id"] == proc_a_id for p in catalog_b), "Clínica B no debe ver procedimientos creados por Clínica A"
            assert not any(p["name"] == test_proc_a for p in catalog_b)

            # Clínica B intenta modificar el procedimiento de Clínica A -> Rechazado (404 Not Found en su clínica)
            edit_attempt_b = client.put(
                f"{BASE_URL}/api/v1/procedures/{proc_a_id}",
                headers=header_b,
                json={"price": 10.0},
            )
            assert edit_attempt_b.status_code in [404, 403], f"Clínica B no debe poder modificar procedimiento de Clínica A: {edit_attempt_b.status_code}"

            # Comprobar que el precio en Clínica A sigue intacto
            check_a = client.get(f"{BASE_URL}/api/v1/procedures", headers=header_a).json()
            proc_in_a = next(p for p in check_a if p["id"] == proc_a_id)
            assert proc_in_a["price"] == 1500.0, "El precio en Clínica A no debió ser alterado"

            # Clínica B intenta eliminar el procedimiento de Clínica A -> Rechazado
            del_attempt_b = client.delete(
                f"{BASE_URL}/api/v1/procedures/{proc_a_id}",
                headers=header_b,
            )
            assert del_attempt_b.status_code in [404, 403], f"Clínica B no debe poder eliminar procedimiento de Clínica A: {del_attempt_b.status_code}"

            # Comprobar que en Clínica A sigue activo
            check_a2 = client.get(f"{BASE_URL}/api/v1/procedures", headers=header_a).json()
            assert any(p["id"] == proc_a_id for p in check_a2), "El procedimiento de Clínica A debe seguir activo"
        finally:
            clean_qa_user(dentist_email_a)
            clean_qa_user(dentist_email_b)
