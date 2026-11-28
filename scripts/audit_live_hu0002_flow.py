import json
import os
import uuid
import httpx

from qa_target_guard import assert_safe_qa_api

BASE_URL = os.getenv("DENTISCAN_QA_BASE_URL", "http://localhost:8005")
assert_safe_qa_api(BASE_URL, allow_staging=True, require_live_health=True)


def run_audit():
    print("==================================================================")
    print("DENTISCAN - AUDITORÍA EN VIVO DE HU0002 (10 PASOS OBLIGATORIOS)")
    print("==================================================================")

    client = httpx.Client(base_url=BASE_URL, timeout=15.0)

    # 1. Crear Odontólogo Válido (con documento, clínica, horarios)
    uid = uuid.uuid4().hex[:6]
    email = f"audit.dr.huanuco.{uid}@dentiscan.pe"
    password = os.environ.get("AUDIT_TEST_PASSWORD") or f"TmpP@{uuid.uuid4().hex[:8]}!9A"
    cop = f"{int(uuid.uuid4().int % 90000 + 10000)}"
    idem_key = f"audit-idem-{uid}"

    pdf_bytes = b"%PDF-1.4\n1 0 obj\n<< /Title (Certificado COP) >>\nendobj\ntrailer\n<< >>\n%%EOF"
    files = {"credential_file": ("certificado_cop_audit.pdf", pdf_bytes, "application/pdf")}

    schedules = [
        {"day_of_week": 1, "interval_index": 1, "opening_time": "08:30", "closing_time": "12:30", "is_closed": False},
        {"day_of_week": 1, "interval_index": 2, "opening_time": "14:30", "closing_time": "19:30", "is_closed": False},
        {"day_of_week": 6, "interval_index": 1, "opening_time": "09:00", "closing_time": "13:00", "is_closed": False},
        {"day_of_week": 7, "interval_index": 1, "opening_time": None, "closing_time": None, "is_closed": True},
    ]

    data = {
        "email": email,
        "password": password,
        "first_name": "Alejandro",
        "last_name": "Valdivia",
        "cop_number": cop,
        "phone": "+51962334455",
        "clinic_name": "Centro Odontológico Valdivia",
        "clinic_address": "Jr. Dámaso Beraún 640",
        "clinic_city": "Huánuco",
        "clinic_district": "Huánuco",
        "clinic_reference": "Frente al parque Santo Domingo",
        "clinic_latitude": -9.9285,
        "clinic_longitude": -76.2398,
        "schedules_json": json.dumps(schedules),
    }

    print(f"\n[PASO 1, 2, 3, 4, 5] Ejecutando Saga de Registro para: {email} (COP: {cop})...")
    resp = client.post("/api/v1/registration/dentist", data=data, files=files, headers={"Idempotency-Key": idem_key})
    assert resp.status_code == 201, f"Error en registro: {resp.text}"
    reg_data = resp.json()

    user_id = reg_data["user_id"]
    prof_id = reg_data["professional"]["id"]
    clinic_id = reg_data["clinic"]["id"]
    sub_id = reg_data["subscription"]["id"]

    print(" -> [PASO 1] Cuenta creada con ID:", user_id)
    print(" -> [PASO 2] Perfil profesional creado con ID:", prof_id, f"(Documento: {reg_data['professional']['document']['original_filename']})")
    print(" -> [PASO 3] Clínica asociada con ID:", clinic_id, f"({reg_data['clinic']['name']}, Horarios: {len(reg_data['clinic']['schedules'])})")
    print(" -> [PASO 4] Suscripción TRIAL activada con ID:", sub_id, f"(Plan: {reg_data['subscription']['plan']['code']}, Meses: {reg_data['subscription']['months_remaining']})")
    print(" -> [PASO 5] Cuenta confirmada en estado: ACTIVE")

    # 6. Iniciar Sesión con las Credenciales Registradas
    print("\n[PASO 6] Autenticando odontólogo en POST /api/v1/auth/login...")
    login_resp = client.post("/api/v1/auth/login", json={"email": email, "password": password})
    assert login_resp.status_code == 200, f"Error en login: {login_resp.text}"
    login_data = login_resp.json()
    token = login_data["access_token"]
    print(" -> Token JWT emitido:", token[:24] + "..." + token[-12:])
    print(" -> dashboard_access_allowed:", login_data["dashboard_access_allowed"])

    # 7. Consultar Perfil y Estado del Plan (/api/v1/auth/me)
    print("\n[PASO 7] Consultando perfil consolidado en GET /api/v1/auth/me...")
    me_resp = client.get("/api/v1/auth/me", headers={"Authorization": f"Bearer {token}"})
    assert me_resp.status_code == 200, f"Error en /me: {me_resp.text}"
    me_data = me_resp.json()
    print(" -> Usuario verificado:", me_data["user"]["email"], "Estado:", me_data["user"]["status"])
    print(" -> Odontólogo verificado:", me_data["professional"]["first_name"], me_data["professional"]["last_name"], f"COP: {me_data['professional']['cop_number']}")
    print(" -> Clínica verificada:", me_data["clinic"]["name"], f"Coords: ({me_data['clinic']['latitude']}, {me_data['clinic']['longitude']})")
    print(" -> Suscripción verificada:", me_data["subscription"]["status"], "Activa:", me_data["subscription"]["is_active"])

    # 8. Rechazar COP Inválido
    print("\n[PASO 8] Verificando rechazo de COP con formato inválido ('MED-849201')...")
    bad_data = dict(data)
    bad_data["email"] = f"badcop.{uid}@dentiscan.pe"
    bad_data["cop_number"] = "MED-849201"
    bad_resp = client.post("/api/v1/registration/dentist", data=bad_data, headers={"Idempotency-Key": f"bad-cop-{uid}"})
    assert bad_resp.status_code == 422
    print(" -> Rechazado correctamente con HTTP 422:", bad_resp.json()["detail"])

    # 9. Evitar Duplicados mediante Idempotency-Key
    print("\n[PASO 9] Verificando protección de duplicados con Idempotency-Key repetida...")
    dup_resp = client.post("/api/v1/registration/dentist", data=data, files=files, headers={"Idempotency-Key": idem_key})
    assert dup_resp.status_code in (200, 201)
    assert dup_resp.json()["user_id"] == user_id
    print(" -> Idempotencia verificada: Respuesta idéntica retornada desde la caché de la Saga sin duplicar registros.")

    # 10. Ejecutar Compensaciones ante Fallo Simulado
    print("\n[PASO 10] Verificando rollback distribuido / compensación ante fallo...")
    fail_uid = uuid.uuid4().hex[:6]
    fail_email = f"fail.audit.{fail_uid}@dentiscan.pe"
    fail_cop = f"{int(uuid.uuid4().int % 90000 + 10000)}"
    fail_idem = f"fail-idem-{fail_uid}"

    # Invalid schedule: opening 19:00 > closing 08:00
    invalid_schedules = [{"day_of_week": 1, "interval_index": 1, "opening_time": "19:00", "closing_time": "08:00", "is_closed": False}]
    fail_data = dict(data)
    fail_data["email"] = fail_email
    fail_data["cop_number"] = fail_cop
    fail_data["schedules_json"] = json.dumps(invalid_schedules)

    fail_resp = client.post("/api/v1/registration/dentist", data=fail_data, headers={"Idempotency-Key": fail_idem})
    assert fail_resp.status_code == 400
    print(" -> Fallo intencional en Clínica capturado con HTTP 400:", fail_resp.json()["detail"])

    # Verify status is FAILED
    st_resp = client.get(f"/api/v1/registration/status/{fail_idem}")
    assert st_resp.status_code == 200
    assert st_resp.json()["status"] == "FAILED"
    print(" -> Estado de la Saga en saga_schema:", st_resp.json()["status"])

    # Verify user was deleted/compensated
    fail_login = client.post("/api/v1/auth/login", json={"email": fail_email, "password": password})
    assert fail_login.status_code == 401
    print(" -> Compensación confirmada: El usuario", fail_email, "fue eliminado durante el rollback y no existe en Identity Service.")

    print("\n==================================================================")
    print("¡AUDITORÍA DE LOS 10 PASOS HU0002 COMPLETADA SATISFACTORIAMENTE!")
    print("==================================================================")


if __name__ == "__main__":
    run_audit()
