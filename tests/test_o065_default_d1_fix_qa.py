"""
tests/test_o065_default_d1_fix_qa.py
Pruebas de regresión contra el entorno QA vivo (Gateway 8005 + Postgres 5433)
para validar que:
1. Los hallazgos sin predicción IA válida (BLOCKED_PROVENANCE / NOT_RUN / None)
   NO reciben severidad sintética 'D1' al persistir revisión o actualizar tooth_states.
2. Cuando el odontólogo asigna manualmente D2/D3, la severidad se persiste y recupera sin
   sobrescribir el dictamen IA original (ai_severity / severity_assessment bloqueado).
3. El modelo 3D evolutivo (/api/v1/patient/evolutionary-3d-model) NO inventa 'D1' para
   ítems sin nota explícita de severidad (debe devolver 'NONE').
"""
from tests.qa_env import build_qa_db_url

from __future__ import annotations

import uuid
from pathlib import Path
from typing import Any, Dict

import openpyxl
import psycopg2
import pytest
import requests

GATEWAY_URL = "http://localhost:8005"
QA_DB_URL = build_qa_db_url()
QA_EXCEL = Path(r"C:\Project\DentiScan_Secure\CUENTAS_QA_DENTISCAN.xlsx")
REPO_ROOT = Path(__file__).resolve().parent.parent
QA_PANORAMIC_IMG = REPO_ROOT / "frontend" / "assets" / "images" / "panoramica_autorizada_anonimizada_control_qa.jpg"

DENTIST_EMAIL = "dr.controlled.qa@dentiscan.pe"
CLINIC_ID = "18ebc141-3dbc-4e37-8a55-13b2dc2f65f8"
TEST_PATIENT_ID = "23f47b23-af8b-493f-8c03-5009a078c060"


def _read_qa_password(target_email: str) -> str:
    if not QA_EXCEL.is_file():
        pytest.skip(f"Inventario QA no encontrado en {QA_EXCEL}")
    wb = openpyxl.load_workbook(QA_EXCEL, read_only=True, data_only=True)
    try:
        ws = wb.active
        for row in ws.iter_rows(values_only=True):
            if row and len(row) >= 5 and str(row[3]).strip().lower() == target_email.lower():
                pwd = str(row[4] or "")
                if not pwd or pwd.startswith("No disponible") or pwd == "Revocada":
                    pytest.skip(f"Credencial QA sin contraseña vigente para {target_email}")
                return pwd
    finally:
        wb.close()
    pytest.skip(f"Cuenta {target_email} no encontrada en {QA_EXCEL}")


@pytest.fixture(scope="module")
def qa_headers() -> Dict[str, str]:
    pwd = _read_qa_password(DENTIST_EMAIL)
    r = requests.post(
        f"{GATEWAY_URL}/api/v1/auth/login",
        json={"email": DENTIST_EMAIL, "password": pwd, "role": "DENTIST"},
        timeout=15.0,
    )
    assert r.status_code == 200, f"Login QA falló: {r.status_code} {r.text}"
    tok = r.json()["access_token"]
    return {"Authorization": f"Bearer {tok}"}


def test_01_review_without_severity_preserves_none_no_d1_fabrication(qa_headers):
    assert QA_PANORAMIC_IMG.is_file()
    up = requests.post(
        f"{GATEWAY_URL}/api/v1/radiographs/upload",
        headers=qa_headers,
        files={"file": (QA_PANORAMIC_IMG.name, QA_PANORAMIC_IMG.read_bytes(), "image/jpeg")},
        data={"patient_id": TEST_PATIENT_ID, "notes": "QA regression test sin default D1"},
        timeout=20.0,
    )
    assert up.status_code == 201, up.text
    rad_id = up.json()["id"]

    # Revisión sin severidad asignada (EfficientNet-B0 bloqueado) y otra con asignación manual D3
    payload = {
        "reviewed_findings": [
            {
                "caries_id": "qa_ungraded_1",
                "action": "CONFIRMED",
                "tooth_fdi": 36,
                "severity": None,
                "ai_severity": None,
                "severity_status": "BLOCKED_PROVENANCE",
                "notes": "Confirmación anatómica pendiente de clasificación clínica manual.",
            },
            {
                "caries_id": "qa_manual_d3",
                "action": "CONFIRMED",
                "tooth_fdi": 46,
                "severity": "D3",
                "ai_severity": None,
                "severity_status": "PROFESSIONAL_CONFIRMED",
                "notes": "Caries dentinaria profunda evaluada por odontólogo.",
            },
        ],
        "general_notes": "Auditoría QA sin adjudicación automática D1.",
    }
    rev_post = requests.post(
        f"{GATEWAY_URL}/api/v1/radiographs/{rad_id}/review",
        headers=qa_headers,
        json=payload,
        timeout=15.0,
    )
    assert rev_post.status_code == 200, rev_post.text
    post_data = rev_post.json()
    assert post_data["status"] == "REVIEW_SAVED"
    assert post_data.get("review_id"), "Debe retornar review_id persistido"
    assert post_data.get("id") == post_data.get("review_id")
    assert post_data.get("dentist_id"), "Debe retornar dentist_id"
    assert post_data.get("reviewed_at"), "Debe retornar reviewed_at"
    assert "analysis_run_id" in post_data
    post_by_id = {f["caries_id"]: f for f in post_data.get("reviewed_findings", [])}
    assert post_by_id["qa_ungraded_1"]["severity"] is None
    assert post_by_id["qa_ungraded_1"]["severity_source"] is None
    assert post_by_id["qa_manual_d3"]["severity"] == "D3"
    assert post_by_id["qa_manual_d3"]["ai_severity"] is None
    assert post_by_id["qa_manual_d3"]["severity_status"] == "PROFESSIONAL_CONFIRMED"
    assert post_by_id["qa_manual_d3"]["severity_source"] == "ODONTOLOGO"

    rev_get = requests.get(f"{GATEWAY_URL}/api/v1/radiographs/{rad_id}/review", headers=qa_headers, timeout=15.0)
    assert rev_get.status_code == 200, rev_get.text
    rev_data = rev_get.json()
    assert rev_data.get("review_id") == post_data["review_id"]
    assert rev_data.get("dentist_id") == post_data["dentist_id"]
    assert rev_data.get("reviewed_at")
    by_id = {f["caries_id"]: f for f in rev_data.get("reviewed_findings", [])}
    assert by_id["qa_ungraded_1"]["severity"] is None
    assert by_id["qa_ungraded_1"]["severity_status"] == "BLOCKED_PROVENANCE"
    assert by_id["qa_ungraded_1"].get("severity_source") is None
    assert by_id["qa_manual_d3"]["severity"] == "D3"
    assert by_id["qa_manual_d3"]["ai_severity"] is None
    assert by_id["qa_manual_d3"]["severity_source"] == "ODONTOLOGO"

    # Verificar que tooth_states para pieza 36 NO recibió string '[Severidad: D1]'
    conn = psycopg2.connect(QA_DB_URL)
    try:
        with conn.cursor() as cur:
            cur.execute(
                "SELECT condition_notes FROM clinic_schema.tooth_states WHERE patient_id = %s AND tooth_number = 36 ORDER BY updated_at DESC LIMIT 1",
                (TEST_PATIENT_ID,),
            )
            row = cur.fetchone()
            assert row is not None
            notes = row[0] or ""
            assert "[Severidad: D1]" not in notes
            assert "Severidad: D1" not in notes
    finally:
        conn.close()


def test_02_evolutionary_3d_model_does_not_default_none_to_d1(qa_headers):
    conn = psycopg2.connect(QA_DB_URL)
    budget_id = str(uuid.uuid4())
    try:
        with conn.cursor() as cur:
            cur.execute(
                """
                INSERT INTO clinic_schema.treatment_budgets (id, clinic_id, patient_id, title, version, total_amount, currency, status, treatment_duration_value, treatment_duration_unit)
                VALUES (%s, %s, %s, 'QA Sin Severidad D1', 1, 150.00, 'PEN', 'PAID', 3, 'meses');
                """,
                (budget_id, CLINIC_ID, TEST_PATIENT_ID),
            )
            cur.execute(
                """
                INSERT INTO clinic_schema.budget_items (id, budget_id, procedure_name, tooth_number, unit_price, subtotal, notes)
                VALUES (%s, %s, 'Control Preventivo', 15, 150.00, 150.00, 'Pieza 15 sin clasificacion de severidad');
                """,
                (str(uuid.uuid4()), budget_id),
            )
            conn.commit()

        r = requests.get(
            f"{GATEWAY_URL}/api/v1/patients/{TEST_PATIENT_ID}/evolutionary-3d-model",
            headers=qa_headers,
            timeout=15.0,
        )
        assert r.status_code == 200, r.text
        plans = r.json().get("unlocked_plans", [])
        target = next((p for p in plans if p["id"] == budget_id), None)
        assert target is not None
        tooth_15 = target["teeth_data"].get("15") or target["teeth_data"].get(15)
        assert tooth_15 is not None
        assert tooth_15["severity"] == "NONE", f"No debe inventar D1 cuando no existe nota: {tooth_15}"
    finally:
        with conn.cursor() as cur:
            cur.execute("DELETE FROM clinic_schema.budget_items WHERE budget_id = %s", (budget_id,))
            cur.execute("DELETE FROM clinic_schema.treatment_budgets WHERE id = %s", (budget_id,))
            conn.commit()
        conn.close()
