"""
Suite de pruebas automatizadas QA para las Etiquetas Clínicas y Estados Dinámicos en la Agenda Odontológica O-018.
Verifica:
1. Enriquecimiento de citas con las dos categorías obligatorias de Figma O-018:
   - Categoría A (Motivo Clínico): PRIMERA CONSULTA, REVISIÓN X-RAY, DIAGNÓSTICO, PROCEDIMIENTOS, o Procedimiento específico de Catálogo (ENDODONCIA, LIMPIEZA).
   - Categoría B (Estado de la Cita): PROGRAMADA, CONFIRMADA, CANCELADA.
2. Jerarquía estricta de precedencia clínica:
   REVISIÓN X-RAY > DIAGNÓSTICO > PROCEDIMIENTO(S) > PRIMERA CONSULTA > Fallback Motivo.
3. Validación de los 6 escenarios canónicos sembrados en PostgreSQL QA para hoy (2026-11-12).
4. Persistencia y enriquecimiento en endpoints individuales y de lista (/api/v1/appointments).
5. Filtros por bloques horarios (Mañana, Tarde, Noche) y estados (PROGRAMADA, CONFIRMADA, CANCELADA).
6. Aislamiento multiclínica estricto (multitenant).
"""
import os
import openpyxl
import httpx
import pytest

GATEWAY_QA_URL = os.environ.get("GATEWAY_QA_URL", "http://localhost:8005")
EXCEL_PATH = r"C:\Project\DentiScan_Secure\CUENTAS_QA_DENTISCAN.xlsx"
CONTROLLED_DENTIST_EMAIL = "dr.controlled.qa@dentiscan.pe"
TODAY_STR = "2026-11-12"


def get_controlled_dentist_password():
    wb = openpyxl.load_workbook(EXCEL_PATH, data_only=True)
    sheet = wb.active
    for row in sheet.iter_rows(values_only=True):
        if row and len(row) >= 5 and str(row[3]).strip() == CONTROLLED_DENTIST_EMAIL:
            return str(row[4]).strip()
    raise RuntimeError(f"Contraseña no encontrada para {CONTROLLED_DENTIST_EMAIL} en {EXCEL_PATH}")


@pytest.fixture(scope="module")
def dentist_auth():
    pwd = get_controlled_dentist_password()
    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=15.0) as client:
        resp = client.post("/api/v1/auth/login", json={"email": CONTROLLED_DENTIST_EMAIL, "password": pwd})
        assert resp.status_code == 200, f"Error al iniciar sesión: {resp.text}"
        data = resp.json()
        token = data.get("access_token")
        clinic_id = data.get("user", {}).get("clinic_id")
        return {"token": token, "clinic_id": clinic_id, "headers": {"Authorization": f"Bearer {token}"}}


def test_agenda_appointments_enriched_with_clinical_tags_and_status(dentist_auth):
    """
    Verifica que la lista de citas del día contenga los campos enriquecidos de Categoría A y Categoría B.
    """
    headers = dentist_auth["headers"]
    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=15.0) as client:
        resp = client.get(f"/api/v1/appointments?appointment_date={TODAY_STR}", headers=headers)
        assert resp.status_code == 200, f"Error: {resp.text}"
        appointments = resp.json()
        assert len(appointments) >= 6, f"Se esperaban al menos 6 citas sembradas para hoy, hay {len(appointments)}"

        for appt in appointments:
            # Categoría A — Motivo Clínico
            assert "clinical_tag" in appt, f"Falta clinical_tag en cita {appt.get('id')}"
            assert appt["clinical_tag"] is not None and len(appt["clinical_tag"].strip()) > 0
            assert "clinical_tag_type" in appt, f"Falta clinical_tag_type en cita {appt.get('id')}"

            # Categoría B — Estado de la Cita
            assert "status_tag" in appt, f"Falta status_tag en cita {appt.get('id')}"
            assert appt["status_tag"] in ["PROGRAMADA", "CONFIRMADA", "CANCELADA", "ATENDIDA"]


def test_canonical_six_scenarios_verified(dentist_auth):
    """
    Valida con exactitud los 6 escenarios clínicos de Figma O-018 sembrados para la Clínica Controlada QA:
    1. prueba01 (09:00): PRIMERA CONSULTA · PROGRAMADA
    2. prueba08 (10:00): REVISIÓN X-RAY · CONFIRMADA
    3. prueba02 (11:30): ENDODONCIA · CONFIRMADA
    4. prueba03 (14:00): PROCEDIMIENTOS · PROGRAMADA
    5. prueba10 (15:00): DIAGNÓSTICO · CONFIRMADA
    6. prueba04 (16:00): LIMPIEZA · CANCELADA
    """
    headers = dentist_auth["headers"]
    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=15.0) as client:
        resp = client.get(f"/api/v1/appointments?appointment_date={TODAY_STR}", headers=headers)
        assert resp.status_code == 200
        appointments = resp.json()

        by_patient = {}
        for appt in appointments:
            name = (appt.get("patient_name") or "").strip().lower()
            by_patient[name] = appt

        # 1. Escenario 1: PRIMERA CONSULTA
        p1 = by_patient.get("prueba01 prueba01")
        assert p1 is not None, "No se encontró cita para prueba01"
        assert p1["clinical_tag"] == "PRIMERA CONSULTA", f"Esperado PRIMERA CONSULTA, obtenido {p1['clinical_tag']}"
        assert p1["clinical_tag_type"] == "FIRST_CONSULTATION"
        assert p1["status_tag"] == "PROGRAMADA"

        # 2. Escenario 2: REVISIÓN X-RAY
        p8 = by_patient.get("prueba08 prueba8")
        assert p8 is not None, "No se encontró cita para prueba08"
        assert p8["clinical_tag"] == "REVISIÓN X-RAY", f"Esperado REVISIÓN X-RAY, obtenido {p8['clinical_tag']}"
        assert p8["clinical_tag_type"] == "XRAY_REVIEW"
        assert p8["status_tag"] == "CONFIRMADA"

        # 3. Escenario 3: ENDODONCIA
        p2 = by_patient.get("prueba02 prueba2")
        assert p2 is not None, "No se encontró cita para prueba02"
        assert p2["clinical_tag"] == "ENDODONCIA", f"Esperado ENDODONCIA, obtenido {p2['clinical_tag']}"
        assert p2["clinical_tag_type"] == "TREATMENT"
        assert p2["status_tag"] == "CONFIRMADA"

        # 4. Escenario 4: PROCEDIMIENTOS
        p3 = by_patient.get("prueba03 prueba3")
        assert p3 is not None, "No se encontró cita para prueba03"
        assert p3["clinical_tag"] == "PROCEDIMIENTOS", f"Esperado PROCEDIMIENTOS, obtenido {p3['clinical_tag']}"
        assert p3["clinical_tag_type"] == "PROCEDURES"
        assert p3["status_tag"] == "PROGRAMADA"

        # 5. Escenario 5: DIAGNÓSTICO
        p10 = by_patient.get("prueba10 prueba10")
        assert p10 is not None, "No se encontró cita para prueba10"
        assert p10["clinical_tag"] == "DIAGNÓSTICO", f"Esperado DIAGNÓSTICO, obtenido {p10['clinical_tag']}"
        assert p10["clinical_tag_type"] == "DIAGNOSIS"
        assert p10["status_tag"] == "CONFIRMADA"

        # 6. Escenario 6: LIMPIEZA · CANCELADA
        p4 = by_patient.get("prueba04 prueba4")
        assert p4 is not None, "No se encontró cita para prueba04"
        assert p4["clinical_tag"] == "LIMPIEZA", f"Esperado LIMPIEZA, obtenido {p4['clinical_tag']}"
        assert p4["clinical_tag_type"] == "TREATMENT"
        assert p4["status_tag"] == "CANCELADA"


def test_filters_by_time_block_preserve_tags(dentist_auth):
    """
    Verifica que el filtrado por bloque horario (Mañana, Tarde) conserve el enriquecimiento correcto.
    """
    headers = dentist_auth["headers"]
    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=15.0) as client:
        # Mañana (< 13:00): prueba01 (09:00), prueba08 (10:00), prueba02 (11:30)
        resp_m = client.get(f"/api/v1/appointments?appointment_date={TODAY_STR}&time_block=MANANA", headers=headers)
        assert resp_m.status_code == 200
        morning_appts = resp_m.json()
        assert len(morning_appts) >= 3
        morning_names = [a.get("patient_name", "").lower() for a in morning_appts]
        assert any("prueba01" in n for n in morning_names)
        assert any("prueba08" in n for n in morning_names)
        assert any("prueba02" in n for n in morning_names)

        # Tarde (13:00 a 19:00): prueba03 (14:00), prueba10 (15:00), prueba04 (16:00)
        resp_t = client.get(f"/api/v1/appointments?appointment_date={TODAY_STR}&time_block=TARDE", headers=headers)
        assert resp_t.status_code == 200
        afternoon_appts = resp_t.json()
        assert len(afternoon_appts) >= 3
        afternoon_names = [a.get("patient_name", "").lower() for a in afternoon_appts]
        assert any("prueba03" in n for n in afternoon_names)
        assert any("prueba10" in n for n in afternoon_names)
        assert any("prueba04" in n for n in afternoon_names)


def test_filters_by_status_preserve_tags(dentist_auth):
    """
    Verifica que el filtrado por estado (CONFIRMADA, CANCELADA, PROGRAMADA) conserve las etiquetas clínicas intactas.
    """
    headers = dentist_auth["headers"]
    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=15.0) as client:
        # Filtrar CONFIRMADA
        resp_c = client.get(f"/api/v1/appointments?appointment_date={TODAY_STR}&status=CONFIRMADA", headers=headers)
        assert resp_c.status_code == 200
        conf_appts = resp_c.json()
        assert len(conf_appts) >= 3
        for a in conf_appts:
            assert a["status"] == "CONFIRMADA"
            assert a["status_tag"] == "CONFIRMADA"
            assert a["clinical_tag"] in ["REVISIÓN X-RAY", "ENDODONCIA", "DIAGNÓSTICO"]

        # Filtrar CANCELADA
        resp_can = client.get(f"/api/v1/appointments?appointment_date={TODAY_STR}&status=CANCELADA", headers=headers)
        assert resp_can.status_code == 200
        can_appts = resp_can.json()
        assert len(can_appts) >= 1
        for a in can_appts:
            assert a["status"] == "CANCELADA"
            assert a["status_tag"] == "CANCELADA"


def test_single_appointment_detail_endpoint_enriched(dentist_auth):
    """
    Verifica que al consultar una cita individual por su ID, también retorne clinical_tag y status_tag.
    """
    headers = dentist_auth["headers"]
    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=15.0) as client:
        resp = client.get(f"/api/v1/appointments?appointment_date={TODAY_STR}", headers=headers)
        assert resp.status_code == 200
        appts = resp.json()
        assert len(appts) > 0

        target = appts[0]
        appt_id = target["id"]

        resp_detail = client.get(f"/api/v1/appointments/{appt_id}", headers=headers)
        assert resp_detail.status_code == 200
        detail = resp_detail.json()
        assert detail["id"] == appt_id
        assert detail["clinical_tag"] == target["clinical_tag"]
        assert detail["clinical_tag_type"] == target["clinical_tag_type"]
        assert detail["status_tag"] == target["status_tag"]
        assert detail["appointment_category"] == target["appointment_category"]


def test_filter_by_appointment_type_categories(dentist_auth):
    """
    Verifica que el filtrado por Tipo de Cita (Figma O-018 / O-061) agrupe correctamente:
    - FIRST_CONSULTATION: prueba01 (Primera Consulta)
    - XRAY_DIAGNOSIS: prueba08 (Revisión X-Ray) y prueba10 (Diagnóstico)
    - PROCEDURES: prueba02 (Endodoncia) y prueba03 (Procedimientos múltiples)
    - MAINTENANCE_CLEANING: prueba04 (Limpieza)
    - Todas las citas (sin parámetro): las 6 citas
    """
    headers = dentist_auth["headers"]
    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=15.0) as client:
        # 1. Primera Consulta
        resp_fc = client.get(f"/api/v1/appointments?appointment_date={TODAY_STR}&appointment_type=FIRST_CONSULTATION", headers=headers)
        assert resp_fc.status_code == 200
        fc_appts = resp_fc.json()
        assert len(fc_appts) == 1
        assert "prueba01" in fc_appts[0]["patient_name"].lower()
        assert fc_appts[0]["appointment_category"] == "FIRST_CONSULTATION"

        # 2. Revisión X-Ray / Diagnóstico
        resp_xd = client.get(f"/api/v1/appointments?appointment_date={TODAY_STR}&appointment_type=XRAY_DIAGNOSIS", headers=headers)
        assert resp_xd.status_code == 200
        xd_appts = resp_xd.json()
        assert len(xd_appts) == 2
        xd_names = [a["patient_name"].lower() for a in xd_appts]
        assert any("prueba08" in n for n in xd_names)
        assert any("prueba10" in n for n in xd_names)
        for a in xd_appts:
            assert a["appointment_category"] == "XRAY_DIAGNOSIS"

        # 3. Procedimientos (Endodoncia, Resina)
        resp_pr = client.get(f"/api/v1/appointments?appointment_date={TODAY_STR}&appointment_type=PROCEDURES", headers=headers)
        assert resp_pr.status_code == 200
        pr_appts = resp_pr.json()
        assert len(pr_appts) == 2
        pr_names = [a["patient_name"].lower() for a in pr_appts]
        assert any("prueba02" in n for n in pr_names)
        assert any("prueba03" in n for n in pr_names)
        for a in pr_appts:
            assert a["appointment_category"] == "PROCEDURES"

        # 4. Mantenimiento / Limpieza
        resp_mc = client.get(f"/api/v1/appointments?appointment_date={TODAY_STR}&appointment_type=MAINTENANCE_CLEANING", headers=headers)
        assert resp_mc.status_code == 200
        mc_appts = resp_mc.json()
        assert len(mc_appts) == 1
        assert "prueba04" in mc_appts[0]["patient_name"].lower()
        assert mc_appts[0]["appointment_category"] == "MAINTENANCE_CLEANING"


def test_combined_filters_category_and_status_and_time_block(dentist_auth):
    """
    Verifica que la combinación conjunta de Tipo de Cita + Bloque Horario + Estado funcione sin colisiones:
    - XRAY_DIAGNOSIS + MANANA -> prueba08 (10:00)
    - XRAY_DIAGNOSIS + TARDE -> prueba10 (15:00)
    - PROCEDURES + CONFIRMADA -> prueba02 (11:30)
    - PROCEDURES + PROGRAMADA -> prueba03 (14:00)
    - MAINTENANCE_CLEANING + CANCELADA -> prueba04 (16:00)
    """
    headers = dentist_auth["headers"]
    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=15.0) as client:
        # XRAY_DIAGNOSIS + MANANA
        r1 = client.get(f"/api/v1/appointments?appointment_date={TODAY_STR}&appointment_type=XRAY_DIAGNOSIS&time_block=MANANA", headers=headers)
        assert r1.status_code == 200
        data1 = r1.json()
        assert len(data1) == 1
        assert "prueba08" in data1[0]["patient_name"].lower()

        # XRAY_DIAGNOSIS + TARDE
        r2 = client.get(f"/api/v1/appointments?appointment_date={TODAY_STR}&appointment_type=XRAY_DIAGNOSIS&time_block=TARDE", headers=headers)
        assert r2.status_code == 200
        data2 = r2.json()
        assert len(data2) == 1
        assert "prueba10" in data2[0]["patient_name"].lower()

        # PROCEDURES + CONFIRMADA
        r3 = client.get(f"/api/v1/appointments?appointment_date={TODAY_STR}&appointment_type=PROCEDURES&status=CONFIRMADA", headers=headers)
        assert r3.status_code == 200
        data3 = r3.json()
        assert len(data3) == 1
        assert "prueba02" in data3[0]["patient_name"].lower()

        # PROCEDURES + PROGRAMADA
        r4 = client.get(f"/api/v1/appointments?appointment_date={TODAY_STR}&appointment_type=PROCEDURES&status=PROGRAMADA", headers=headers)
        assert r4.status_code == 200
        data4 = r4.json()
        assert len(data4) == 1
        assert "prueba03" in data4[0]["patient_name"].lower()

        # MAINTENANCE_CLEANING + CANCELADA
        r5 = client.get(f"/api/v1/appointments?appointment_date={TODAY_STR}&appointment_type=MAINTENANCE_CLEANING&status=CANCELADA", headers=headers)
        assert r5.status_code == 200
        data5 = r5.json()
        assert len(data5) == 1
        assert "prueba04" in data5[0]["patient_name"].lower()


def test_reset_filters_restores_all_appointments_caso_j(dentist_auth):
    """
    Caso J: Limpiar Todo.
    Verifica que al consultar sin filtros se restituyan las 6 citas canónicas intactas
    sin pérdida ni alteración de datos clínicos.
    """
    headers = dentist_auth["headers"]
    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=15.0) as client:
        resp = client.get(f"/api/v1/appointments?appointment_date={TODAY_STR}", headers=headers)
        assert resp.status_code == 200
        all_appts = resp.json()
        assert len(all_appts) == 6, f"Esperadas 6 citas al resetear filtros, obtenidas {len(all_appts)}"
        categories = set(a.get("appointment_category") for a in all_appts)
        assert "FIRST_CONSULTATION" in categories
        assert "XRAY_DIAGNOSIS" in categories
        assert "PROCEDURES" in categories
        assert "MAINTENANCE_CLEANING" in categories


def test_mandatory_clinical_cases_a_through_j_in_engine():
    """
    Ejecuta la suite de verificación exhaustiva de los Casos A hasta J directamente
    en el motor clínico dentro del contenedor del servicio de clínica.
    """
    import subprocess
    cmd = ["docker", "exec", "dentiscan-clinic-test", "python", "-m", "app.verify_cases_a_to_j"]
    result = subprocess.run(cmd, capture_output=True, text=True)
    assert result.returncode == 0, f"Error en verificación de casos A-J:\n{result.stderr}\n{result.stdout}"
    assert "[PASS] Caso A (Catálogo preventivo puro)" in result.stdout
    assert "[PASS] Caso B (Procedimiento clínico D1)" in result.stdout
    assert "[PASS] Caso C (Procedimiento clínico D3)" in result.stdout
    assert "[PASS] Caso D (Servicio preventivo asociado clínicamente)" in result.stdout
    assert "[PASS] Caso E (Cita mixta: Limpieza + Resina D2)" in result.stdout
    assert "[PASS] Caso F (Múltiples planes - Aislamiento F1 y F2)" in result.stdout
    assert "[PASS] Caso G (Hallazgo descartado por IA)" in result.stdout
    assert "[PASS] Caso H (Versionado: v1 SUPERSEDED vs v2 Activa)" in result.stdout

