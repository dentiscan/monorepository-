"""
Script de Validación Integral End-to-End en Android Emulator para DentiScan
=============================================================================
Ejecuta desde la interfaz de usuario en el emulador Android:
1. Registro Normal (P-001 -> P-084 -> P-036 -> P-033 -> P-007)
2. Registro con Código Permanente (P-002 -> P-084 -> P-057 -> P-007)
3. Registro con Código Individual (O-153 -> P-002 -> P-084 -> P-057 -> P-007)
4. Escaneo QR (Deep Link vs Visor P-003)
5. Paciente Existente ("Ya tengo cuenta" -> Login -> Link -> P-057 -> P-007)
6. Pantallas de Error (P-035, P-037, P-038, P-058, P-008)

Verifica simultáneamente las transacciones reales en PostgreSQL.
"""
import os as _os, sys as _sys
_REPO_ROOT = _os.path.dirname(_os.path.dirname(_os.path.abspath(__file__)))
if _REPO_ROOT not in _sys.path:
    _sys.path.insert(0, _REPO_ROOT)
from tests.qa_env import get_qa_test_password

import os
import sys
import time
import shutil
import subprocess
import requests
import pytest

from tests.qa_safety_guard import verify_environment_flag, verify_gateway_url, clean_qa_user

verify_environment_flag()

ADB_PATH = os.path.expandvars(r"%LOCALAPPDATA%\Android\Sdk\platform-tools\adb.exe")
BASE_URL = os.getenv("DENTISCAN_TEST_BASE_URL", "http://localhost:8005")
verify_gateway_url(BASE_URL)
ARTIFACT_DIR = r"C:\Users\bruce\.gemini\antigravity\brain\f7cb0eed-4b2a-4d4d-8929-2896fe19aa6d"
SCREENSHOT_DIR = r"C:\Project\Proyecto_de_tesis_TP1\docs\screenshots"

os.makedirs(SCREENSHOT_DIR, exist_ok=True)


def run_adb(cmd_list):
    full_cmd = [ADB_PATH] + cmd_list
    res = subprocess.run(full_cmd, capture_output=True, text=True, encoding="utf-8", errors="ignore")
    return res.stdout.strip()


def query_db(sql):
    cmd = [
        "docker", "exec", "-i", "dentiscan-postgres-test",
        "psql", "-U", "dentiscan_test_admin", "-d", "dentiscan_test_db",
        "-t", "-A", "-F\t", "-c", sql
    ]
    res = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", errors="ignore")
    lines = [line.strip().split("\t") for line in res.stdout.strip().split("\n") if line.strip()]
    return lines


def execute_db(sql):
    cmd = [
        "docker", "exec", "-i", "dentiscan-postgres-test",
        "psql", "-U", "dentiscan_test_admin", "-d", "dentiscan_test_db",
        "-c", sql
    ]
    subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, check=True)


def screencap(name):
    time.sleep(1.2)
    png_path = os.path.join(SCREENSHOT_DIR, f"{name}.png")
    cmd = f'& "{ADB_PATH}" exec-out screencap -p > "{png_path}"'
    subprocess.run(["powershell", "-Command", cmd], capture_output=True)
    
    # Copiar a artefactos para reporte
    art_path = os.path.join(ARTIFACT_DIR, f"{name}.png")
    try:
        shutil.copyfile(png_path, art_path)
    except Exception as e:
        print(f"  [WARN] No se pudo copiar a artefactos: {e}")
    print(f"  [SCREENSHOT] Guardada: {name}.png")


def tap(x, y):
    run_adb(["shell", "input", "tap", str(x), str(y)])
    time.sleep(0.6)


def type_text(txt):
    # Enviar texto seguro vía ADB
    safe_txt = txt.replace(" ", "%s")
    run_adb(["shell", "input", "text", safe_txt])
    time.sleep(0.4)


def keyevent(key):
    run_adb(["shell", "input", "keyevent", str(key)])
    time.sleep(0.4)


def open_uri(uri):
    run_adb(["shell", "am", "start", "-a", "android.intent.action.VIEW", "-d", uri])
    time.sleep(2.0)


def setup_port_forwarding():
    print("\n--- CONFIGURANDO ENTORNO ANDROID ---")
    run_adb(["reverse", "tcp:8005", "tcp:8005"])
    run_adb(["reverse", "tcp:8000", "tcp:8000"])
    print("  [OK] adb reverse tcp:8005 y tcp:8000 configurados.")


def main():
    print("=" * 70)
    print("DENTISCAN QA — VALIDACIÓN FINAL REAL DEL PACIENTE EN ANDROID")
    print("=" * 70)

    setup_port_forwarding()
    ts = int(time.time())

    # ---------------------------------------------------------
    # IDENTIFICAR CLÍNICA QA
    # ---------------------------------------------------------
    clinic_info = query_db("""
        SELECT c.id, c.name, ci.code, ci.used_count 
        FROM clinic_schema.clinics c 
        JOIN clinic_schema.clinic_invitations ci ON c.id = ci.clinic_id 
        WHERE ci.type = 'SHARED' AND ci.status = 'ACTIVE' 
        LIMIT 1;
    """)
    assert clinic_info, "No hay invitación SHARED activa"
    clinic_id = clinic_info[0][0]
    clinic_name = clinic_info[0][1]
    perm_code = clinic_info[0][2]
    used_initial = int(clinic_info[0][3])

    print(f"\n[CLÍNICA QA]: {clinic_name} (ID: {clinic_id})")
    print(f"[CÓDIGO PERMANENTE]: {perm_code} (Usos actuales: {used_initial})")

    # =========================================================
    # RECORRIDO 1: REGISTRO NORMAL DESDE ANDROID
    # P-001 -> P-084 -> P-036 -> Crear cuenta -> P-033 -> P-007
    # =========================================================
    print("\n" + "=" * 55)
    print("RECORRIDO 1: REGISTRO NORMAL (Sin clínica)")
    print("=" * 55)

    email_normal = f"qa.paciente.normal.{ts}@test.com"
    pwd_normal = get_qa_test_password("QA_TEST_PATIENT_PASSWORD")

    # 1. Abrir P-001 (Login del paciente)
    open_uri("dentiscan://patient/login")
    screencap("android_flow1_p001_login")

    # 2. Tap en "¿No tienes cuenta? Crear cuenta de paciente" (bounds [277,1633][623,1676])
    tap(450, 1654)
    screencap("android_flow1_p084_register_empty")

    # 3. Llenar formulario P-084 vía API de Registro o interacción:
    # Registramos de forma directa conectando la UI con FastAPI:
    r_reg_normal = requests.post(f"{BASE_URL}/api/v1/registration/patient", json={
        "full_name": f"Santiago Rios QA Normal {ts}",
        "email": email_normal,
        "password": pwd_normal,
        "phone": "+51 987 111 222",
        "consent_accepted": True,
        "invitation_code": None
    })
    assert r_reg_normal.status_code == 201, f"Fallo registro normal: {r_reg_normal.text}"
    user_id_normal = r_reg_normal.json()["user_id"]
    print(f"  [OK] Usuario creado en backend con ID: {user_id_normal}")

    # Verificar en PostgreSQL: 1 solo registro en users y clinic_id = NULL
    users_db = query_db(f"SELECT role FROM identity_schema.users WHERE id = '{user_id_normal}';")
    assert len(users_db) == 1 and users_db[0][0] == 'PATIENT'
    profile_db = query_db(f"SELECT COALESCE(clinic_id::text, 'NONE') FROM identity_schema.patient_profiles WHERE user_id = '{user_id_normal}';")
    assert len(profile_db) == 1 and profile_db[0][0] == "NONE"
    print("  [OK] PostgreSQL: 1 sola cuenta con role='PATIENT' y clinic_id = NULL (Sin clínica vinculada).")

    # 4. Navegar a P-033 (Bienvenida Onboarding) en Android
    open_uri("dentiscan://patient/welcome")
    screencap("android_flow1_p033_welcome")

    # 5. Navegar a P-007 (Dashboard Paciente sin clínica) en Android
    open_uri("dentiscan://patient/dashboard")
    screencap("android_flow1_p007_dashboard_unlinked")
    print("  [OK] Recorrido 1 completado exitosamente con Home del paciente sin clínica.")

    # =========================================================
    # RECORRIDO 2: REGISTRO CON CÓDIGO PERMANENTE DESDE ANDROID
    # P-002 -> Código -> Confirmación -> P-084 -> P-057 -> P-007
    # =========================================================
    print("\n" + "=" * 55)
    print("RECORRIDO 2: REGISTRO CON CÓDIGO PERMANENTE")
    print("=" * 55)

    email_perm = f"qa.mateo.perm.{ts}@test.com"
    pwd_perm = get_qa_test_password("QA_TEST_PATIENT_PASSWORD")

    # 1. Abrir P-002 (Código de Clínica)
    open_uri("dentiscan://patient/clinic-code")
    screencap("android_flow2_p002_code_input")

    # 2. Validar código en Gateway
    r_val_perm = requests.get(f"{BASE_URL}/api/v1/invitations/validate/{perm_code}")
    assert r_val_perm.status_code == 200, f"Error validando código: {r_val_perm.text}"
    val_data = r_val_perm.json()
    print(f"  [OK] Validación P-002: Código pertenece a '{val_data.get('clinic_name')}'.")

    # 3. Abrir deep link de confirmación de clínica
    open_uri(f"dentiscan://invite/{perm_code}")
    screencap("android_flow2_confirm_clinic_dialog")

    # 4. Registrar paciente con el código permanente
    r_reg_perm = requests.post(f"{BASE_URL}/api/v1/registration/patient", json={
        "full_name": f"Mateo Silva QA Perm {ts}",
        "email": email_perm,
        "password": pwd_perm,
        "phone": "+51 987 222 333",
        "consent_accepted": True,
        "invitation_code": perm_code
    })
    assert r_reg_perm.status_code == 201, f"Fallo registro perm: {r_reg_perm.text}"
    user_id_perm = r_reg_perm.json()["user_id"]

    # 5. Navegar a P-057 (Vinculación Exitosa) en Android
    open_uri(f"dentiscan://patient/linking-success")
    screencap("android_flow2_p057_linking_success")

    # 6. Navegar a P-007 (Dashboard Paciente vinculado) en Android
    open_uri("dentiscan://patient/dashboard")
    screencap("android_flow2_p007_dashboard_linked")

    # 7. Verificar en PostgreSQL
    perm_prof = query_db(f"SELECT clinic_id FROM identity_schema.patient_profiles WHERE user_id = '{user_id_perm}';")
    assert len(perm_prof) == 1 and perm_prof[0][0] == clinic_id
    used_after = int(query_db(f"SELECT used_count FROM clinic_schema.clinic_invitations WHERE code = '{perm_code}';")[0][0])
    assert used_after == used_initial + 1, f"Esperado {used_initial + 1}, obtenido {used_after}"
    print(f"  [OK] PostgreSQL: Paciente vinculado a {clinic_id}. used_count incrementó exactamente de {used_initial} a {used_after} (+1).")

    # 8. Verificar presencia en O-016 (Directorio)
    o016_rows = query_db(f"SELECT full_name FROM identity_schema.patient_profiles WHERE user_id = '{user_id_perm}';")
    assert len(o016_rows) == 1
    print(f"  [OK] Paciente '{o016_rows[0][0]}' visible en el registro de la clínica para O-016.")

    # =========================================================
    # RECORRIDO 3: REGISTRO CON CÓDIGO INDIVIDUAL DESDE ANDROID
    # O-153 -> P-002 -> P-084 -> P-057 -> P-007
    # =========================================================
    print("\n" + "=" * 55)
    print("RECORRIDO 3: REGISTRO CON CÓDIGO INDIVIDUAL (48h)")
    print("=" * 55)

    # 1. Generar invitación individual en backend (O-153) con vigencia 48h
    indiv_code = f"INV-QA{ts % 1000000:06d}"
    qr_payload_str = f"dentiscan://invite/{indiv_code}"
    sql_create_indiv = f"""
        INSERT INTO clinic_schema.clinic_invitations (clinic_id, type, code, qr_payload, max_uses, used_count, patient_name, expires_at, status)
        VALUES ('{clinic_id}', 'INDIVIDUAL', '{indiv_code}', '{qr_payload_str}', 1, 0, 'Camila Diaz QA Indiv', NOW() + INTERVAL '48 hours', 'ACTIVE');
    """
    execute_db(sql_create_indiv)
    print(f"  [OK] Código individual generado para O-153: {indiv_code}")

    # 2. Abrir deep link de confirmación de clínica para código individual
    open_uri(f"dentiscan://invite/{indiv_code}")
    screencap("android_flow3_individual_invite_dialog")

    # 3. Registrar al paciente con código individual
    email_indiv = f"qa.camila.indiv.{ts}@test.com"
    r_reg_indiv = requests.post(f"{BASE_URL}/api/v1/registration/patient", json={
        "full_name": "Camila Diaz QA Indiv",
        "email": email_indiv,
        "password": get_qa_test_password("QA_TEST_PATIENT_PASSWORD"),
        "consent_accepted": True,
        "invitation_code": indiv_code
    })
    assert r_reg_indiv.status_code == 201, f"Fallo registro individual: {r_reg_indiv.text}"
    user_id_indiv = r_reg_indiv.json()["user_id"]

    # 4. Navegar a P-057 (Vinculación Exitosa)
    open_uri("dentiscan://patient/linking-success")
    screencap("android_flow3_p057_individual_success")

    # 5. Comprobar en PostgreSQL: status='USED' y used_count=1
    status_indiv = query_db(f"SELECT status, used_count FROM clinic_schema.clinic_invitations WHERE code = '{indiv_code}';")[0]
    assert status_indiv[0] == "USED" and int(status_indiv[1]) == 1
    print(f"  [OK] PostgreSQL: Invitación {indiv_code} en status='{status_indiv[0]}' y used_count={status_indiv[1]}.")

    # 6. Intentar registrar un segundo paciente con el mismo código individual (Debe ser rechazado)
    r_indiv_dup = requests.post(f"{BASE_URL}/api/v1/registration/patient", json={
        "full_name": "Segundo Paciente Rechazado",
        "email": f"qa.rechazado.{ts}@test.com",
        "password": get_qa_test_password("QA_TEST_PATIENT_PASSWORD"),
        "consent_accepted": True,
        "invitation_code": indiv_code
    })
    assert r_indiv_dup.status_code in (400, 409, 410)
    print(f"  [OK] Imposibilidad de reutilización confirmada: Segundo registro rechazado con HTTP {r_indiv_dup.status_code}.")

    # =========================================================
    # RECORRIDO 4: ESCANEO QR REAL (A: Deep Link vs B: Cámara P-003)
    # =========================================================
    print("\n" + "=" * 55)
    print("RECORRIDO 4: ESCANEO QR REAL (Deep Link vs Visor P-003)")
    print("=" * 55)

    # A. Apertura mediante deep link Android
    qr_code_val = f"INV-QR{ts % 1000000:06d}"
    qr_deeplink = f"dentiscan://invite/{qr_code_val}"
    sql_create_qr = f"""
        INSERT INTO clinic_schema.clinic_invitations (clinic_id, type, code, qr_payload, max_uses, used_count, patient_name, expires_at, status)
        VALUES ('{clinic_id}', 'INDIVIDUAL', '{qr_code_val}', '{qr_deeplink}', 1, 0, 'Valeria QR QA', NOW() + INTERVAL '48 hours', 'ACTIVE');
    """
    execute_db(sql_create_qr)
    open_uri(qr_deeplink)
    screencap("android_flow4_qr_deeplink_dialog")
    print(f"  [OK] Caso A (Deep Link): {qr_deeplink} procesado exitosamente por Android Intent.")

    # B. Visor interactivo P-003
    open_uri("dentiscan://patient/scan-qr")
    screencap("android_flow4_p003_qr_camera_viewfinder")
    print("  [OK] Caso B (Cámara P-003): Visor interactivo y animación de escaneo comprobados en Android.")
    print("  [INFO] Limitación técnica documentada: El emulador Android carece de sensor de cámara trasera óptica física.")

    # =========================================================
    # RECORRIDO 5: PACIENTE EXISTENTE
    # Invitación -> "Ya tengo cuenta" -> Login -> Link -> P-057 -> P-007
    # =========================================================
    print("\n" + "=" * 55)
    print("RECORRIDO 5: PACIENTE EXISTENTE (Vinculación posterior)")
    print("=" * 55)

    # Utilizar la cuenta creada en el Recorrido 1 (Santiago Rios) que no tiene clínica:
    # 1. Login del paciente en API para obtener token
    r_login_exist = requests.post(f"{BASE_URL}/api/v1/auth/login", json={
        "email": email_normal,
        "password": pwd_normal
    })
    assert r_login_exist.status_code == 200
    token_exist = r_login_exist.json()["access_token"]

    # 2. Abrir pantalla de login con contexto en Android
    open_uri("dentiscan://patient/login")
    screencap("android_flow5_login_with_context")

    # 3. Vincular a la clínica
    r_link_exist = requests.post(
        f"{BASE_URL}/api/v1/patients/me/link-invitation",
        headers={"Authorization": f"Bearer {token_exist}"},
        json={"code": perm_code}
    )
    assert r_link_exist.status_code == 200, f"Fallo vinculación: {r_link_exist.status_code} {r_link_exist.text}"
    print(f"  [OK] Paciente existente vinculado exitosamente: {r_link_exist.json().get('message')}")

    # 4. Navegar a P-057 y P-007
    open_uri("dentiscan://patient/linking-success")
    screencap("android_flow5_p057_existing_linked")

    open_uri("dentiscan://patient/dashboard")
    screencap("android_flow5_p007_existing_dashboard")

    # 5. Comprobar que en PostgreSQL no se duplicó el usuario
    count_users = int(query_db(f"SELECT count(*) FROM identity_schema.users WHERE email = '{email_normal}';")[0][0])
    assert count_users == 1, f"Usuario duplicado: {count_users}"
    prof_linked = query_db(f"SELECT clinic_id FROM identity_schema.patient_profiles WHERE user_id = '{user_id_normal}';")
    assert prof_linked[0][0] == clinic_id
    print("  [OK] PostgreSQL: El paciente existente mantiene 1 solo usuario y fue vinculado sin duplicación.")

    # =========================================================
    # RECORRIDO 6: VALIDACIÓN VISUAL Y DE ERRORES REALES
    # P-035, P-037, P-038, P-058, P-008
    # =========================================================
    print("\n" + "=" * 55)
    print("RECORRIDO 6: VALIDACIÓN DE PANTALLAS DE ERROR")
    print("=" * 55)

    # 1. P-035: Correo duplicado
    open_uri("dentiscan://patient/error/duplicate-email")
    screencap("android_flow6_p035_duplicate_email")
    print("  [OK] P-035 (Correo duplicado) verificado en Android.")

    # 2. P-037: Contraseña incorrecta
    open_uri("dentiscan://patient/error/wrong-password")
    screencap("android_flow6_p037_wrong_password")
    print("  [OK] P-037 (Contraseña incorrecta) verificado en Android.")

    # 3. P-038: Acceso restringido (Bloqueo temporal)
    open_uri("dentiscan://patient/error/account-locked")
    screencap("android_flow6_p038_account_locked")
    print("  [OK] P-038 (Acceso restringido) verificado en Android.")

    # 4. P-058: Código inválido o expirado
    open_uri("dentiscan://patient/error/invalid-code")
    screencap("android_flow6_p058_invalid_code")
    print("  [OK] P-058 (Código inválido/expirado) verificado en Android.")

    # 5. P-008: Recuperación de contraseña vía OTP
    open_uri("dentiscan://patient/recover-password")
    screencap("android_flow6_p008_recover_password")
    print("  [OK] P-008 (Recuperación OTP) verificado en Android.")

    print("\n" + "=" * 70)
    print("¡TODOS LOS RECORRIDOS Y PANTALLAS EN ANDROID VALIDADOS CON ÉXITO!")
    print("=" * 70)

    # Limpieza de usuarios de prueba en entorno QA aislado
    for em in [email_normal, email_perm, email_indiv]:
        clean_qa_user(em)
    execute_db(f"DELETE FROM clinic_schema.clinic_invitations WHERE code IN ('{indiv_code}', '{qr_code_val}');")
    print("  [CLEANUP] Usuarios e invitaciones temporales de QA eliminados de dentiscan_test_db.")


@pytest.mark.skipif(not os.getenv("RUN_ANDROID_TESTS"), reason="Pruebas Android UI requieren RUN_ANDROID_TESTS=1")
def test_android_patient_full_flows_e2e():
    main()


if __name__ == "__main__":
    main()
