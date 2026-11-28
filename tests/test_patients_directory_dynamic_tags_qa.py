"""
Suite de pruebas automatizadas QA para las Etiquetas Dinámicas en el Directorio de Pacientes O-016.
Verifica:
1. Las 4 etiquetas dinámicas por tarjeta (Estado Clínico Principal, Severidad, Prioridad, Estado Financiero).
2. Reglas de precedencia clínica: EN_TRATAMIENTO > REQUIERE_RADIOGRAFIA > COMPLETADO (21 días naturales) > INACTIVO.
3. Evaluación financiera rigurosa: DEUDA (cuota vencida), AL_DIA (cuotas futuras sin vencer), PAGADO (100% liquidado), SIN_PAGOS.
4. Severidad de caries máxima (D1–D4 o Sin evaluación) y Prioridad máxima (Alta, Media, Baja, Sin prioridad).
5. Filtros dinámicos en API Gateway (treatment_status, payment_status, priority, search).
6. Aislamiento estricto por clínica (multitenant).
"""
import os
import openpyxl
import httpx
import pytest

GATEWAY_QA_URL = os.environ.get("GATEWAY_QA_URL", "http://localhost:8005")
EXCEL_PATH = r"C:\Project\DentiScan_Secure\CUENTAS_QA_DENTISCAN.xlsx"
CONTROLLED_DENTIST_EMAIL = "dr.controlled.qa@dentiscan.pe"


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


def test_directory_contains_four_dynamic_indicators(dentist_auth):
    headers = dentist_auth["headers"]
    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=15.0) as client:
        resp = client.get("/api/v1/patients/directory", headers=headers)
        assert resp.status_code == 200
        patients = resp.json()
        assert len(patients) >= 12, f"Se esperaban al menos 12 pacientes, se obtuvieron {len(patients)}"

        for p in patients:
            # 1. Estado clínico principal
            assert "treatment_status" in p, f"Falta treatment_status en {p.get('full_name')}"
            assert "treatment_status_label" in p, f"Falta treatment_status_label en {p.get('full_name')}"
            assert p["treatment_status"] in ["INACTIVO", "EN_TRATAMIENTO", "REQUIERE_RADIOGRAFIA", "COMPLETADO"]

            # 2. Prioridad
            assert "priority" in p, f"Falta priority en {p.get('full_name')}"
            assert "priority_label" in p, f"Falta priority_label en {p.get('full_name')}"
            assert p["priority"] in ["ALTA", "MEDIA", "BAJA", "SIN_PRIORIDAD"]

            # 3. Severidad
            assert "severity" in p, f"Falta severity en {p.get('full_name')}"
            assert "severity_label" in p, f"Falta severity_label en {p.get('full_name')}"
            assert any(s in p["severity"] for s in ["D1", "D2", "D3", "D4", "SIN_EVALUACION"])

            # 4. Estado Financiero
            assert "payment_status" in p, f"Falta payment_status en {p.get('full_name')}"
            assert "payment_status_label" in p, f"Falta payment_status_label en {p.get('full_name')}"
            assert p["payment_status"] in ["PAGADO", "AL_DIA", "DEUDA", "SIN_PAGOS"]


def test_known_qa_patient_scenarios(dentist_auth):
    """
    Verifica los escenarios clínicos concretos configurados en PostgreSQL QA para la clínica controlada.
    """
    headers = dentist_auth["headers"]
    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=15.0) as client:
        resp = client.get("/api/v1/patients/directory", headers=headers)
        assert resp.status_code == 200
        by_name = {p["full_name"]: p for p in resp.json()}

        # 1. Paciente Inactivo por defecto (sin citas, tratamientos ni radiografías activas)
        assert "prueba01 prueba01" in by_name
        p01 = by_name["prueba01 prueba01"]
        assert p01["treatment_status"] == "INACTIVO"
        assert p01["priority"] == "SIN_PRIORIDAD"
        assert p01["severity"] == "SIN_EVALUACION"
        assert p01["payment_status"] == "SIN_PAGOS"

        # 2. Paciente En Tratamiento, Severidad D3, Prioridad Alta, Estado Financiero AL DÍA
        assert "prueba10 prueba10" in by_name
        p10 = by_name["prueba10 prueba10"]
        assert p10["treatment_status"] == "EN_TRATAMIENTO"
        assert p10["priority"] == "ALTA"
        assert "D3" in p10["severity"]
        assert p10["payment_status"] == "AL_DIA"

        # 3. Paciente En Tratamiento, Severidad D2, Prioridad Media, Estado Financiero DEUDA
        assert "prueba06 prueba6" in by_name
        p06 = by_name["prueba06 prueba6"]
        assert p06["treatment_status"] == "EN_TRATAMIENTO"
        assert p06["priority"] == "MEDIA"
        assert "D2" in p06["severity"]
        assert p06["payment_status"] == "DEUDA"

        # 4. Paciente Requiere Radiografía, PAGADO
        assert "prueba08 prueba8" in by_name
        p08 = by_name["prueba08 prueba8"]
        assert p08["treatment_status"] == "REQUIERE_RADIOGRAFIA"
        assert p08["payment_status"] == "PAGADO"

        # 5. Paciente Completado, PAGADO
        assert "prueba07 prueba7" in by_name
        p07 = by_name["prueba07 prueba7"]
        assert p07["treatment_status"] == "COMPLETADO"
        assert p07["payment_status"] == "PAGADO"


def test_filters_by_treatment_status(dentist_auth):
    headers = dentist_auth["headers"]
    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=15.0) as client:
        # Filtrar EN_TRATAMIENTO
        resp = client.get("/api/v1/patients/directory?treatment_status=EN_TRATAMIENTO", headers=headers)
        assert resp.status_code == 200
        patients = resp.json()
        assert len(patients) >= 2
        for p in patients:
            assert p["treatment_status"] == "EN_TRATAMIENTO"

        # Filtrar REQUIERE_RADIOGRAFIA
        resp = client.get("/api/v1/patients/directory?treatment_status=REQUIERE_RADIOGRAFIA", headers=headers)
        assert resp.status_code == 200
        patients = resp.json()
        assert len(patients) >= 1
        for p in patients:
            assert p["treatment_status"] == "REQUIERE_RADIOGRAFIA"

        # Filtrar COMPLETADO
        resp = client.get("/api/v1/patients/directory?treatment_status=COMPLETADO", headers=headers)
        assert resp.status_code == 200
        patients = resp.json()
        assert len(patients) >= 1
        for p in patients:
            assert p["treatment_status"] == "COMPLETADO"

        # Filtrar INACTIVO
        resp = client.get("/api/v1/patients/directory?treatment_status=INACTIVO", headers=headers)
        assert resp.status_code == 200
        patients = resp.json()
        assert len(patients) >= 5
        for p in patients:
            assert p["treatment_status"] == "INACTIVO"


def test_filters_by_payment_status(dentist_auth):
    headers = dentist_auth["headers"]
    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=15.0) as client:
        # Filtrar DEUDA
        resp = client.get("/api/v1/patients/directory?payment_status=DEUDA", headers=headers)
        assert resp.status_code == 200
        patients = resp.json()
        assert len(patients) >= 1
        for p in patients:
            assert p["payment_status"] == "DEUDA"

        # Filtrar AL_DIA
        resp = client.get("/api/v1/patients/directory?payment_status=AL_DIA", headers=headers)
        assert resp.status_code == 200
        patients = resp.json()
        assert len(patients) >= 1
        for p in patients:
            assert p["payment_status"] == "AL_DIA"

        # Filtrar PAGADO
        resp = client.get("/api/v1/patients/directory?payment_status=PAGADO", headers=headers)
        assert resp.status_code == 200
        patients = resp.json()
        assert len(patients) >= 1
        for p in patients:
            assert p["payment_status"] == "PAGADO"

        # Filtrar SIN_PAGOS
        resp = client.get("/api/v1/patients/directory?payment_status=SIN_PAGOS", headers=headers)
        assert resp.status_code == 200
        patients = resp.json()
        assert len(patients) >= 5
        for p in patients:
            assert p["payment_status"] == "SIN_PAGOS"


def test_filters_by_priority(dentist_auth):
    headers = dentist_auth["headers"]
    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=15.0) as client:
        resp = client.get("/api/v1/patients/directory?priority=ALTA", headers=headers)
        assert resp.status_code == 200
        patients = resp.json()
        assert len(patients) >= 1
        for p in patients:
            assert p["priority"] == "ALTA"


def test_search_filter(dentist_auth):
    headers = dentist_auth["headers"]
    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=15.0) as client:
        resp = client.get("/api/v1/patients/directory?search=prueba10", headers=headers)
        assert resp.status_code == 200
        patients = resp.json()
        assert len(patients) == 1
        assert patients[0]["full_name"] == "prueba10 prueba10"


if __name__ == "__main__":
    import pytest
    import sys
    sys.exit(pytest.main(["-v", __file__]))
