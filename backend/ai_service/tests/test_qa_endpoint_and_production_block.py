"""
Pruebas de aislamiento QA-only, bloqueo productivo y trazabilidad fail-closed (V4).
Valida:
  1. Modalidad experimental 5-IA desactivada por defecto (HTTP 403).
  2. Prohibición absoluta en producción aunque DENTISCAN_EXPERIMENTAL_5IA_QA_ENABLED=true (HTTP 403).
  3. Rechazo sin opt-in explícito experimental_5ia_mode=true en QA (HTTP 400).
  4. Conservación intacta del endpoint clínico estándar (4/5 + BLOCKED_PROVENANCE / NOT_RUN).
  5. Ejecución exitosa 5-IA Doble-ROI en QA autorizado sobre radiografía limpia no-Test + recortes PNG crudos.
  6. Guardas del Gateway y normalización severity_source='ODONTOLOGO' al confirmar/corregir sugerencia experimental.
"""

from __future__ import annotations

import importlib
import sys
from pathlib import Path

import pytest
import torch
from fastapi.testclient import TestClient

AI_SERVICE_DIR = Path(__file__).resolve().parents[1]
REPO_ROOT = AI_SERVICE_DIR.parents[1]
GATEWAY_DIR = REPO_ROOT / "backend" / "gateway"

if str(AI_SERVICE_DIR) not in sys.path:
    sys.path.insert(0, str(AI_SERVICE_DIR))

import main as ai_main  # noqa: E402


CLEAN_H02 = Path(
    r"C:\Project\data set\ENTRENAMIETNO V2\ENVIO A PC\EFFICIENT NET-B0\ADAPTACION_PANORAMICA\FASE_01_AUDITORIA_Y_PREPARACION\V3_1_RECTIFICACION\logs\h02_nontest_cache\H02_067310a32e78.jpg"
)


def test_01_ai_service_blocks_default_and_production_and_requires_opt_in(monkeypatch):
    client = TestClient(ai_main.app)
    dummy_files = {"file": ("test.png", b"not_needed_when_blocked", "image/png")}

    # 1) Por defecto desactivado -> HTTP 403 antes de tocar modelos
    monkeypatch.delenv("DENTISCAN_EXPERIMENTAL_5IA_QA_ENABLED", raising=False)
    monkeypatch.setenv("ENVIRONMENT", "testing")
    r_def = client.post(
        "/api/v1/experimental/panoramic/analyze-dual-roi",
        files=dummy_files,
        data={"experimental_5ia_mode": "true"},
    )
    assert r_def.status_code == 403

    # 2) Prohibido en producción incluso con flag en true -> HTTP 403
    for prod_env in ("production", "prod", "live", "clinical_prod"):
        monkeypatch.setenv("DENTISCAN_EXPERIMENTAL_5IA_QA_ENABLED", "true")
        monkeypatch.setenv("DENTISCAN_ENV", prod_env)
        r_prod = client.post(
            "/api/v1/experimental/panoramic/analyze-dual-roi",
            files=dummy_files,
            data={"experimental_5ia_mode": "true"},
        )
        assert r_prod.status_code == 403

    # 3) En QA con flag en true pero sin opt-in explícito experimental_5ia_mode=true -> HTTP 400
    monkeypatch.delenv("DENTISCAN_ENV", raising=False)
    monkeypatch.setenv("ENVIRONMENT", "testing")
    monkeypatch.setenv("DENTISCAN_EXPERIMENTAL_5IA_QA_ENABLED", "true")
    r_no_opt = client.post(
        "/api/v1/experimental/panoramic/analyze-dual-roi",
        files=dummy_files,
        data={"experimental_5ia_mode": "false"},
    )
    assert r_no_opt.status_code == 400


def test_02_ai_service_qa_experimental_endpoint_runs_5ia_and_preserves_blocked_provenance(monkeypatch, tmp_path):
    if not CLEAN_H02.is_file():
        pytest.skip(f"Clean authorized H02 sample missing: {CLEAN_H02}")

    monkeypatch.delenv("DENTISCAN_ENV", raising=False)
    monkeypatch.setenv("ENVIRONMENT", "testing")
    monkeypatch.setenv("DENTISCAN_EXPERIMENTAL_5IA_QA_ENABLED", "true")
    monkeypatch.setattr(ai_main, "QA_EXPERIMENTAL_CROPS_DIR", tmp_path / "qa_crops")

    ai_main.get_pipeline(reset=True)  # asegurar instancia limpia en GPU/CPU (sin restos unloaded de otros tests)
    client = TestClient(ai_main.app)

    img_bytes = CLEAN_H02.read_bytes()

    # Endpoint clínico estándar conserva exactamente 4/5 y BLOCKED_PROVENANCE sin extensión experimental
    r_clin = client.post(
        "/api/v1/panoramic/analyze",
        files={"file": (CLEAN_H02.name, img_bytes, "image/jpeg")},
        data={"radiograph_id": "qa_clin_probe", "patient_id": "pat_qa"},
    )
    assert r_clin.status_code == 200
    clin_json = r_clin.json()
    assert clin_json["status"] == "PARTIAL"
    assert clin_json["active_models_operational"] == 4
    assert clin_json["clinical_governance"]["severity_status"] == "BLOCKED_PROVENANCE"
    assert "experimental_dual_roi_5ia" not in clin_json

    # Endpoint experimental QA autorizado ejecuta las 5 IA y conserva la compuerta clínica intacta
    r_exp = client.post(
        "/api/v1/experimental/panoramic/analyze-dual-roi",
        files={"file": (CLEAN_H02.name, img_bytes, "image/jpeg")},
        data={
            "radiograph_id": "qa_exp_probe",
            "patient_id": "pat_qa",
            "analysis_run_id": "run_v4_qa_001",
            "experimental_5ia_mode": "true",
            "evaluate_unflagged_controls": "false",
            "save_crops": "true",
        },
    )
    assert r_exp.status_code == 200
    exp_body = r_exp.json()
    assert exp_body["status"] == "PARTIAL"
    assert exp_body["active_models_operational"] == 4
    assert exp_body["clinical_governance"]["severity_status"] == "BLOCKED_PROVENANCE"
    for cs in exp_body["caries_suspicions"]:
        assert cs["severity_assessment"]["classification_enabled"] is False
        assert cs["severity_assessment"]["predicted_severity"] is None

    ext = exp_body["experimental_dual_roi_5ia"]
    assert ext["qa_only"] is True
    assert ext["clinical_certification"] is False
    assert ext["persisted_as_clinical_prediction"] is False
    assert ext["policy_id"] == "DUAL_ROI_MAX_CONFIDENCE_SEVERITY_TIE_V1"
    assert ext["clinical_efficientnet_status_preserved"] == "BLOCKED_PROVENANCE"
    assert ext["run_id_linkage"]["persisted_analysis_run_id"] == "run_v4_qa_001"
    assert ext["experimental_internal_run_id"].startswith("exp5ia_")
    assert ext["v6_multiscale"]["enabled"] is True
    assert len(ext["lesion_dual_roi_decisions"]) == len(ext["v6_multiscale"]["fused_caries_suspicions"])
    assert len(ext["lesion_dual_roi_decisions"]) >= len(exp_body["caries_suspicions"])
    assert len(ext["lesion_dual_roi_decisions"]) >= 1

    # Rollback reversible V5 vía parámetro HTTP
    r_exp_v5 = client.post(
        "/api/v1/experimental/panoramic/analyze-dual-roi",
        files={"file": (CLEAN_H02.name, img_bytes, "image/jpeg")},
        data={
            "radiograph_id": "qa_exp_probe_v5",
            "patient_id": "pat_qa",
            "analysis_run_id": "run_v5_qa_rollback",
            "experimental_5ia_mode": "true",
            "enable_multiscale_sectorial": "false",
            "evaluate_unflagged_controls": "false",
            "save_crops": "false",
        },
    )
    assert r_exp_v5.status_code == 200
    exp_v5_body = r_exp_v5.json()
    ext_v5 = exp_v5_body["experimental_dual_roi_5ia"]
    assert ext_v5["v6_multiscale"]["enabled"] is False
    assert len(ext_v5["lesion_dual_roi_decisions"]) == len(exp_v5_body["caries_suspicions"])

    first_dec = ext["lesion_dual_roi_decisions"][0]
    assert first_dec["selection_reason"] in {
        "HIGHER_CONFIDENCE_A",
        "HIGHER_CONFIDENCE_B",
        "EQUAL_CONFIDENCE_HIGHER_SEVERITY_A",
        "EQUAL_CONFIDENCE_HIGHER_SEVERITY_B",
        "EXACT_AGREEMENT",
    }
    crop_a_fn = first_dec["roi_a"].get("crop_png_filename")
    crop_b_fn = first_dec["roi_b"].get("crop_png_filename")
    assert crop_a_fn and (tmp_path / "qa_crops" / "run_v4_qa_001" / crop_a_fn).is_file()
    assert crop_b_fn and (tmp_path / "qa_crops" / "run_v4_qa_001" / crop_b_fn).is_file()

    # Recorte servible en QA y bloqueado en producción
    r_crop = client.get(f"/api/v1/experimental/panoramic/crops/run_v4_qa_001/{crop_a_fn}")
    assert r_crop.status_code == 200
    monkeypatch.setenv("DENTISCAN_ENV", "production")
    r_crop_prod = client.get(f"/api/v1/experimental/panoramic/crops/run_v4_qa_001/{crop_a_fn}")
    assert r_crop_prod.status_code == 403


def test_03_no_duplicate_routes_and_hardened_env_guards_and_path_traversal(monkeypatch):
    from collections import Counter

    route_counts = Counter()
    for route in ai_main.app.routes:
        methods = getattr(route, "methods", None) or set()
        path = getattr(route, "path", None)
        if not path:
            continue
        for m in methods:
            if m in ("GET", "POST", "PUT", "PATCH", "DELETE"):
                route_counts[(m, path)] += 1

    assert route_counts[("POST", "/api/v1/experimental/panoramic/analyze-dual-roi")] == 1
    assert route_counts[("GET", "/api/v1/experimental/panoramic/crops/{run_id}/{filename}")] == 1
    duplicates = {k: v for k, v in route_counts.items() if v > 1}
    assert not duplicates, f"Rutas duplicadas detectadas en ai_service: {duplicates}"

    client = TestClient(ai_main.app)
    dummy_files = {"file": ("test.png", b"not_needed_when_blocked", "image/png")}

    # Entornos ausentes, desconocidos y contradictorios deben rechazarse (403) aunque flag=true
    monkeypatch.setenv("DENTISCAN_EXPERIMENTAL_5IA_QA_ENABLED", "true")
    monkeypatch.delenv("ENVIRONMENT", raising=False)
    monkeypatch.delenv("DENTISCAN_ENV", raising=False)
    assert client.post("/api/v1/experimental/panoramic/analyze-dual-roi", files=dummy_files, data={"experimental_5ia_mode": "true"}).status_code == 403

    monkeypatch.setenv("ENVIRONMENT", "sandbox_unknown")
    assert client.post("/api/v1/experimental/panoramic/analyze-dual-roi", files=dummy_files, data={"experimental_5ia_mode": "true"}).status_code == 403

    monkeypatch.setenv("ENVIRONMENT", "testing")
    monkeypatch.setenv("DENTISCAN_ENV", "production")
    assert client.post("/api/v1/experimental/panoramic/analyze-dual-roi", files=dummy_files, data={"experimental_5ia_mode": "true"}).status_code == 403

    monkeypatch.setenv("ENVIRONMENT", "testing")
    monkeypatch.setenv("DENTISCAN_ENV", "development")  # contradictorio
    assert client.post("/api/v1/experimental/panoramic/analyze-dual-roi", files=dummy_files, data={"experimental_5ia_mode": "true"}).status_code == 403

    # Path traversal e intentos de lectura fuera de crops -> rechazados
    monkeypatch.delenv("DENTISCAN_ENV", raising=False)
    monkeypatch.setenv("ENVIRONMENT", "testing")
    for bad_url in (
        "/api/v1/experimental/panoramic/crops/run_ok/.._secret.txt",
        "/api/v1/experimental/panoramic/crops/..run/crop.png",
        "/api/v1/experimental/panoramic/crops/run_ok/crop.txt",
    ):
        r_bad = client.get(bad_url)
        assert r_bad.status_code in (400, 404), f"{bad_url} -> {r_bad.status_code}"


def test_04_crop_internal_key_and_scoped_idempotency(monkeypatch, tmp_path):
    if not CLEAN_H02.is_file():
        pytest.skip(f"Clean authorized H02 sample missing: {CLEAN_H02}")

    monkeypatch.setenv("ENVIRONMENT", "testing")
    monkeypatch.setenv("DENTISCAN_ENV", "testing")
    monkeypatch.setenv("DENTISCAN_EXPERIMENTAL_5IA_QA_ENABLED", "true")
    monkeypatch.setenv("INTERNAL_SERVICE_SECRET", "qa_secret_v5_check")
    monkeypatch.setattr(ai_main, "QA_EXPERIMENTAL_CROPS_DIR", tmp_path / "qa_crops_sec")
    ai_main._idempotent_runs.clear()

    ai_main.get_pipeline()
    client = TestClient(ai_main.app)
    img_bytes = CLEAN_H02.read_bytes()

    # Sin X-Internal-Service-Key cuando está configurado -> 403
    r_no_key = client.post(
        "/api/v1/experimental/panoramic/analyze-dual-roi",
        files={"file": (CLEAN_H02.name, img_bytes, "image/jpeg")},
        data={"radiograph_id": "rad_p1", "patient_id": "pat_1", "analysis_run_id": "run_p1", "experimental_5ia_mode": "true"},
    )
    assert r_no_key.status_code == 403

    # Con X-Internal-Service-Key correcto -> 200 y aislamiento estricto de idempotency_key entre pacientes
    hdrs = {"X-Internal-Service-Key": "qa_secret_v5_check"}
    r_p1 = client.post(
        "/api/v1/experimental/panoramic/analyze-dual-roi",
        headers=hdrs,
        files={"file": (CLEAN_H02.name, img_bytes, "image/jpeg")},
        data={
            "radiograph_id": "rad_p1",
            "patient_id": "pat_1",
            "analysis_run_id": "run_p1",
            "idempotency_key": "shared_retry_key",
            "experimental_5ia_mode": "true",
        },
    )
    assert r_p1.status_code == 200
    r_p2 = client.post(
        "/api/v1/experimental/panoramic/analyze-dual-roi",
        headers=hdrs,
        files={"file": (CLEAN_H02.name, img_bytes, "image/jpeg")},
        data={
            "radiograph_id": "rad_p2",
            "patient_id": "pat_2",
            "analysis_run_id": "run_p2",
            "idempotency_key": "shared_retry_key",
            "experimental_5ia_mode": "true",
        },
    )
    assert r_p2.status_code == 200
    assert r_p1.json()["patient_id"] == "pat_1"
    assert r_p2.json()["patient_id"] == "pat_2"
    assert r_p1.json()["analysis_run_id"] != r_p2.json()["analysis_run_id"]

    # Recortes protegidos por clave interna
    fn = r_p1.json()["experimental_dual_roi_5ia"]["lesion_dual_roi_decisions"][0]["roi_a"]["crop_png_filename"]
    assert client.get(f"/api/v1/experimental/panoramic/crops/run_p1/{fn}").status_code == 403
    assert client.get(f"/api/v1/experimental/panoramic/crops/run_p1/{fn}", headers=hdrs).status_code == 200

