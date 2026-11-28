"""
tests/test_v2_5ia_panoramic_e2e_qa.py
Verificación E2E QA del Pipeline Panorámico V2 (5 IAs DentiScan) sobre:
- API Gateway QA (http://localhost:8005)
- Servicio IA Dual CUDA V2 (http://localhost:8008)
- PostgreSQL QA (clinic_schema Alembic V19: radiograph_analysis_runs, radiograph_model_runs, radiograph_professional_reviews)
- Rollback drill controlado official <-> legacy en puerto efímero 8009.

REGLAS DE SEGURIDAD Y DETERMINISMO:
- Nunca imprime ni hardcodea contraseñas en texto plano (lee C:\\Project\\DentiScan_Secure\\CUENTAS_QA_DENTISCAN.xlsx en memoria).
- Nunca crea usuarios huérfanos en PostgreSQL QA ni toca datos de partición Test ni BD de desarrollo.
"""
from tests.qa_env import build_qa_db_url

from __future__ import annotations

import json
import os
import subprocess
import sys
import time
import urllib.parse
import uuid
from pathlib import Path
from typing import Any, Dict, Tuple

import openpyxl
import psycopg2
import pytest
import requests

REPO_ROOT = Path(__file__).resolve().parent.parent
QA_EXCEL = Path(r"C:\Project\DentiScan_Secure\CUENTAS_QA_DENTISCAN.xlsx")
QA_PANORAMIC_IMG = REPO_ROOT / "frontend" / "assets" / "images" / "panoramica_autorizada_anonimizada_control_qa.jpg"

GATEWAY_URL = os.getenv("GATEWAY_QA_URL", "http://localhost:8005")
AI_SERVICE_URL = os.getenv("AI_SERVICE_URL", "http://localhost:8008")
QA_DB_URL = os.getenv(
    "DATABASE_URL",
    build_qa_db_url(),
)

DENTIST_EMAIL = "dr.controlled.qa@dentiscan.pe"
CLINIC_ID = "18ebc141-3dbc-4e37-8a55-13b2dc2f65f8"
TEST_PATIENT_ID = "23f47b23-af8b-493f-8c03-5009a078c060"  # prueba01 prueba01 (vinculado QA)
HISTORICAL_PATIENT_ID = "573b3b70-75bd-4f65-9ff0-047fd3416f22"  # Paciente Vinculado QA (79 rads históricas)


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
def dentist_session() -> Dict[str, Any]:
    pwd = _read_qa_password(DENTIST_EMAIL)
    resp = requests.post(
        f"{GATEWAY_URL}/api/v1/auth/login",
        json={"email": DENTIST_EMAIL, "password": pwd, "role": "DENTIST"},
        timeout=15.0,
    )
    assert resp.status_code == 200, f"Login QA falló ({resp.status_code}): {resp.text}"
    data = resp.json()
    tok = data["access_token"]
    return {
        "token": tok,
        "dentist_id": data["user"]["id"],
        "headers": {"Authorization": f"Bearer {tok}"},
    }


def _db_query_one(sql: str, params: Tuple[Any, ...] = ()) -> Tuple[Any, ...]:
    conn = psycopg2.connect(QA_DB_URL)
    try:
        with conn.cursor() as cur:
            cur.execute(sql, params)
            row = cur.fetchone()
            assert row is not None
            return row
    finally:
        conn.close()


def _db_query_all(sql: str, params: Tuple[Any, ...] = ()) -> list[Tuple[Any, ...]]:
    conn = psycopg2.connect(QA_DB_URL)
    try:
        with conn.cursor() as cur:
            cur.execute(sql, params)
            return cur.fetchall()
    finally:
        conn.close()


def test_01_ai_service_v2_health_and_integrity_5_official_models():
    r_health = requests.get(f"{AI_SERVICE_URL}/health", timeout=10.0)
    assert r_health.status_code == 200
    h = r_health.json()
    assert h["version"] == "2.0.0"
    assert h["hardware_accelerated"] is True
    assert "RTX 4070" in h["device_name"]

    pm = h["panoramic_models"]
    assert pm["yolo11_tooth_fdi"] == "READY (official)"
    assert pm["yolo11_findings"] == "READY (official)"
    assert pm["yolo11_caries_primary"] == "READY (official)"
    assert pm["attention_unet_multires"] == "READY (official)"
    assert pm["efficientnet_b0"].startswith("BLOCKED_PROVENANCE")

    r_int = requests.get(f"{AI_SERVICE_URL}/api/v1/panoramic/integrity", timeout=10.0)
    assert r_int.status_code == 200
    integ = r_int.json()
    assert len(integ) == 5
    for comp, info in integ.items():
        assert info["ok"] is True, f"Integrity failed for {comp}: {info}"
        assert info["status"] == "VERIFIED"


def test_02_ai_service_rejects_server_locked_attention_threshold():
    assert QA_PANORAMIC_IMG.is_file()
    raw = QA_PANORAMIC_IMG.read_bytes()
    r = requests.post(
        f"{AI_SERVICE_URL}/api/v1/panoramic/analyze",
        files={"file": (QA_PANORAMIC_IMG.name, raw, "image/jpeg")},
        data={"attention_threshold": "0.35"},
        timeout=30.0,
    )
    assert r.status_code == 400


def test_03_gateway_panoramic_v2_async_multirun_idempotency_review_and_history_preservation(dentist_session):
    assert QA_PANORAMIC_IMG.is_file()
    headers = dentist_session["headers"]

    # Snapshot baseline de datos históricos antes de operar
    hist_rads_before = _db_query_one(
        "SELECT count(*) FROM clinic_schema.patient_radiographs WHERE patient_id = %s",
        (HISTORICAL_PATIENT_ID,),
    )[0]
    hist_budgets_before = _db_query_one(
        "SELECT count(*) FROM clinic_schema.treatment_budgets WHERE patient_id = %s",
        (HISTORICAL_PATIENT_ID,),
    )[0]
    hist_tooth_states_before = _db_query_one(
        "SELECT count(*) FROM clinic_schema.tooth_states WHERE patient_id = %s",
        (HISTORICAL_PATIENT_ID,),
    )[0]

    # 1. Upload de radiografía panorámica anonimizada autorizada
    raw = QA_PANORAMIC_IMG.read_bytes()
    up = requests.post(
        f"{GATEWAY_URL}/api/v1/radiographs/upload",
        headers=headers,
        files={"file": (QA_PANORAMIC_IMG.name, raw, "image/jpeg")},
        data={
            "patient_id": TEST_PATIENT_ID,
            "notes": f"QA V2 E2E 5-IA verificacion {uuid.uuid4().hex[:8]}",
        },
        timeout=20.0,
    )
    assert up.status_code == 201, f"Upload falló: {up.status_code} {up.text}"
    rad = up.json()
    rad_id = rad["id"]
    assert rad["ai_status"] == "NO_AI_ANALYSIS"

    # 2. Análisis asíncrono Run #1 con idempotency_key
    idem_1 = f"qa-v2-run1-{uuid.uuid4().hex[:10]}"
    st1 = requests.post(
        f"{GATEWAY_URL}/api/v1/radiographs/{rad_id}/analyze-async",
        headers=headers,
        params={"idempotency_key": idem_1},
        timeout=15.0,
    )
    assert st1.status_code in (200, 202), f"Start async run 1 falló: {st1.status_code} {st1.text}"

    job_final: Dict[str, Any] = {}
    deadline = time.time() + 45.0
    while time.time() < deadline:
        jr = requests.get(
            f"{GATEWAY_URL}/api/v1/radiographs/{rad_id}/job-status",
            headers=headers,
            timeout=10.0,
        )
        assert jr.status_code == 200
        job_final = jr.json()
        job_state = job_final.get("ai_status") or job_final.get("status")
        if job_state in ("COMPLETED", "PARTIAL", "FAILED"):
            break
        time.sleep(0.5)
    assert (job_final.get("ai_status") or job_final.get("status")) in ("COMPLETED", "PARTIAL"), f"Job timeout/failed: {job_final}"

    # 3. Dashboard debe reflejar DIAGNOSIS_CONFIRMATION sin abrir visor aún
    dash_r = requests.get(
        f"{GATEWAY_URL}/api/v1/clinics/dashboard",
        headers=headers,
        params={"search": "prueba01"},
        timeout=15.0,
    )
    assert dash_r.status_code == 200
    dash_data = dash_r.json()
    dash_items = dash_data.get("cases", []) if isinstance(dash_data, dict) else dash_data
    matched_dash = [p for p in dash_items if str(p.get("patient_id") or p.get("id")) == TEST_PATIENT_ID]
    assert matched_dash, f"Paciente QA no visible en dashboard: {dash_data}"
    assert matched_dash[0].get("clinical_stage") == "DIAGNOSIS_CONFIRMATION"
    assert matched_dash[0].get("nav_target") == "o006"

    # 4. Consultar análisis Run #1 y validar contrato científico V2 completo
    an1_r = requests.get(f"{GATEWAY_URL}/api/v1/radiographs/{rad_id}/analysis", headers=headers, timeout=15.0)
    assert an1_r.status_code == 200, f"GET /analysis falló: {an1_r.status_code} {an1_r.text}"
    an1 = an1_r.json()

    run1_id = an1.get("analysis_run_id")
    assert run1_id, f"Falta analysis_run_id en respuesta V2: {list(an1.keys())}"
    assert an1.get("contract_version") == "2.0.0"
    assert an1.get("status") == "PARTIAL" or an1.get("aggregate_status") == "PARTIAL"

    gov = an1.get("clinical_governance", {})
    assert gov.get("severity_status") == "BLOCKED_PROVENANCE"
    assert gov.get("clinical_certification") is False
    assert gov.get("requires_odontological_confirmation") is True

    summary = an1.get("summary", {})
    assert summary.get("teeth_count", 0) > 0
    assert summary.get("caries_count", 0) >= 1
    assert summary.get("other_findings_count", 0) > 0
    assert summary.get("segmented_caries_count", 0) >= 1
    assert summary.get("empty_segmentations_count", -1) == 0

    # Ninguna caries puede fabricar D0 ni ocultar bloqueo de procedencia
    for c in an1.get("caries_suspicions", []):
        sev = c.get("severity_assessment", {})
        assert sev.get("classification_enabled") is False
        assert sev.get("predicted_severity") is None
        assert sev.get("status") == "BLOCKED_PROVENANCE"

    # Hitos anatómicos no fuerzan asociación FDI
    for f in an1.get("other_findings", []):
        if f.get("semantic_group") == "anatomical_structure":
            assert f.get("associated_fdi") is None

    # Contratos por modelo en model_runs
    mruns1 = {m["model_id"]: m for m in an1.get("model_runs", [])}
    assert set(mruns1.keys()) == {"yolo11_tooth", "yolo11_findings", "yolo11_caries", "attention_unet", "efficientnet_b0"}
    assert mruns1["yolo11_tooth"]["status"] == "SUCCESS"
    assert mruns1["yolo11_findings"]["status"] == "SUCCESS"
    assert mruns1["yolo11_caries"]["status"] == "SUCCESS"
    assert mruns1["attention_unet"]["status"] == "SUCCESS"
    assert mruns1["efficientnet_b0"]["status"] == "BLOCKED_PROVENANCE"
    for mid, mr in mruns1.items():
        assert mr["provider_origin"] == "official", f"Modelo {mid} no oficial: {mr}"

    # 5. Idempotencia: reintentar exactamente el mismo analyze con mismo idempotency_key NO duplica corrida en DB
    st_retry = requests.post(
        f"{GATEWAY_URL}/api/v1/radiographs/{rad_id}/analyze-async",
        headers=headers,
        params={"idempotency_key": idem_1},
        timeout=15.0,
    )
    assert st_retry.status_code in (200, 202)
    time.sleep(1.5)
    runs_after_idem = requests.get(
        f"{GATEWAY_URL}/api/v1/radiographs/{rad_id}/analysis-runs",
        headers=headers,
        timeout=15.0,
    )
    assert runs_after_idem.status_code == 200
    runs_list_1 = runs_after_idem.json().get("runs", [])
    assert len(runs_list_1) == 1
    assert (runs_list_1[0].get("id") or runs_list_1[0].get("analysis_run_id")) == run1_id

    # 6. Segunda ejecución forzada (force_new_run=true) crea nuevo UUID inmutable sin sobrescribir Run #1
    idem_2 = f"qa-v2-run2-{uuid.uuid4().hex[:10]}"
    st2 = requests.post(
        f"{GATEWAY_URL}/api/v1/radiographs/{rad_id}/analyze-async",
        headers=headers,
        params={"force_new_run": "true", "idempotency_key": idem_2},
        timeout=15.0,
    )
    assert st2.status_code in (200, 202), f"Start async run 2 falló: {st2.text}"

    deadline2 = time.time() + 45.0
    while time.time() < deadline2:
        runs_r2 = requests.get(
            f"{GATEWAY_URL}/api/v1/radiographs/{rad_id}/analysis-runs",
            headers=headers,
            timeout=15.0,
        )
        assert runs_r2.status_code == 200
        runs_items = runs_r2.json().get("runs", [])
        if len(runs_items) >= 2:
            break
        time.sleep(0.6)

    runs_final = requests.get(
        f"{GATEWAY_URL}/api/v1/radiographs/{rad_id}/analysis-runs",
        headers=headers,
        timeout=15.0,
    ).json().get("runs", [])
    assert len(runs_final) == 2
    run_ids = {(r.get("id") or r.get("analysis_run_id")) for r in runs_final}
    assert run1_id in run_ids
    run2_id = next(rid for rid in run_ids if rid != run1_id)

    # Verificar recuperación histórica de Run #1 específico
    an1_historic = requests.get(
        f"{GATEWAY_URL}/api/v1/radiographs/{rad_id}/analysis",
        headers=headers,
        params={"analysis_run_id": run1_id},
        timeout=15.0,
    )
    assert an1_historic.status_code == 200
    assert an1_historic.json()["analysis_run_id"] == run1_id

    # Verificación directa en PostgreSQL clinic_schema
    db_runs_cnt = _db_query_one(
        "SELECT count(*) FROM clinic_schema.radiograph_analysis_runs WHERE radiograph_id = %s",
        (rad_id,),
    )[0]
    db_models_cnt = _db_query_one(
        """
        SELECT count(*) FROM clinic_schema.radiograph_model_runs mr
        JOIN clinic_schema.radiograph_analysis_runs ar ON ar.id = mr.analysis_run_id
        WHERE ar.radiograph_id = %s
        """,
        (rad_id,),
    )[0]
    assert db_runs_cnt == 2
    assert db_models_cnt == 10

    # 7. Validación clínica del odontólogo separada en radiograph_professional_reviews
    first_caries = an1["caries_suspicions"][0]
    first_tooth_fdi = int(an1["teeth"][0]["fdi"])
    review_payload = {
        "analysis_run_id": run2_id,
        "reviewed_findings": [
            {
                "caries_id": first_caries["caries_id"],
                "action": "CONFIRMED",
                "tooth_fdi": int(first_caries["associated_fdi"]) if first_caries.get("associated_fdi") else first_tooth_fdi,
                "severity": "D2",
                "notes": "Confirmado en prueba QA E2E V2 (severidad asignada por criterio clínico del odontólogo).",
            }
        ],
        "general_notes": "Validación odontológica E2E manteniendo intacta la salida IA original.",
    }
    rev_post = requests.post(
        f"{GATEWAY_URL}/api/v1/radiographs/{rad_id}/review",
        headers=headers,
        json=review_payload,
        timeout=15.0,
    )
    assert rev_post.status_code == 200, f"Review POST falló: {rev_post.text}"
    assert rev_post.json()["status"] == "REVIEW_SAVED"

    db_rev_rows = _db_query_all(
        "SELECT analysis_run_id::text, status FROM clinic_schema.radiograph_professional_reviews WHERE radiograph_id = %s",
        (rad_id,),
    )
    assert len(db_rev_rows) == 1
    assert db_rev_rows[0][0] == run2_id
    assert db_rev_rows[0][1] == "VALIDATED_BY_DENTIST"

    # Comprobar que la corrida IA original sigue inmutable en PostgreSQL
    an1_after = requests.get(
        f"{GATEWAY_URL}/api/v1/radiographs/{rad_id}/analysis",
        headers=headers,
        params={"analysis_run_id": run1_id},
        timeout=15.0,
    ).json()
    assert an1_after["clinical_governance"]["severity_status"] == "BLOCKED_PROVENANCE"

    # Comprobar cero pérdida o sobrescritura de historial previo del paciente histórico
    assert (
        _db_query_one(
            "SELECT count(*) FROM clinic_schema.patient_radiographs WHERE patient_id = %s",
            (HISTORICAL_PATIENT_ID,),
        )[0]
        == hist_rads_before
    )
    assert (
        _db_query_one(
            "SELECT count(*) FROM clinic_schema.treatment_budgets WHERE patient_id = %s",
            (HISTORICAL_PATIENT_ID,),
        )[0]
        == hist_budgets_before
    )
    assert (
        _db_query_one(
            "SELECT count(*) FROM clinic_schema.tooth_states WHERE patient_id = %s",
            (HISTORICAL_PATIENT_ID,),
        )[0]
        == hist_tooth_states_before
    )


def test_04_live_rollback_drill_legacy_provider_switch_and_restore():
    """
    Demostración controlada de rollback: levanta una instancia temporal en puerto 8009 con
    DENTISCAN_AI_PROVIDER_DEFAULT=legacy sobre CPU, valida que reporte legacy_provisional sin afectar
    al demonio oficial CUDA en 8008, y finaliza limpiamente.
    """
    venv_python = REPO_ROOT / "backend" / "ai_service" / ".venv" / "Scripts" / "python.exe"
    assert venv_python.is_file(), f"Venv Python no encontrado en {venv_python}"

    env = os.environ.copy()
    env["DENTISCAN_AI_PROVIDER_DEFAULT"] = "legacy"
    env["DENTISCAN_AI_DEVICE"] = "cpu"

    proc = subprocess.Popen(
        [str(venv_python), "-m", "uvicorn", "backend.ai_service.main:app", "--host", "127.0.0.1", "--port", "8009"],
        cwd=str(REPO_ROOT),
        env=env,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
    )
    try:
        health_data = None
        deadline = time.time() + 30.0
        while time.time() < deadline:
            try:
                r = requests.get("http://127.0.0.1:8009/health", timeout=2.0)
                if r.status_code == 200:
                    health_data = r.json()
                    break
            except Exception:
                pass
            time.sleep(0.5)

        assert health_data is not None, "Instancia legacy rollback en puerto 8009 no respondió /health"
        assert health_data["orchestrator"]["providers"]["tooth"] == "legacy"
        assert health_data["orchestrator"]["providers"]["findings"] == "legacy"

        raw = QA_PANORAMIC_IMG.read_bytes()
        r_leg = requests.post(
            "http://127.0.0.1:8009/api/v1/panoramic/analyze",
            files={"file": (QA_PANORAMIC_IMG.name, raw, "image/jpeg")},
            timeout=30.0,
        )
        assert r_leg.status_code == 200, f"Analyze legacy falló: {r_leg.text}"
        leg_json = r_leg.json()
        assert leg_json["provider_selection"]["tooth"] == "legacy"
        for mr in leg_json["model_runs"]:
            assert mr["provider_origin"] == "legacy_provisional"
    finally:
        proc.terminate()
        try:
            proc.wait(timeout=8)
        except subprocess.TimeoutExpired:
            proc.kill()

    # Verificar que el demonio oficial CUDA principal en 8008 sigue íntegro tras el simulacro
    r_main = requests.get(f"{AI_SERVICE_URL}/health", timeout=5.0)
    assert r_main.status_code == 200
    assert r_main.json()["panoramic_models"]["yolo11_tooth_fdi"] == "READY (official)"
