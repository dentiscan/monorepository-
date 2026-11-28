"""
backend/ai_service/main.py
Microservicio de Inferencia de Deep Learning para Radiografías Panorámicas DentiScan (v2)
y Fotografías Intraorales. Ejecuta los adaptadores oficiales con verificación SHA-256,
aceleración CUDA en RTX 4070 (o fallback CPU) y rollback configurable a legacy.
"""

from __future__ import annotations

import base64
import gc
import hashlib
import hmac
import json
import os
import re
import sys
import tempfile
import threading
import time
import uuid
from pathlib import Path
from typing import Any, Dict, Optional

import psutil
import torch
from fastapi import BackgroundTasks, FastAPI, File, Form, Header, HTTPException, UploadFile, status
from fastapi.concurrency import run_in_threadpool
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import FileResponse

AI_SERVICE_DIR = Path(__file__).resolve().parent
PROJECT_ROOT = AI_SERVICE_DIR.parent.parent
AI_PKG_ROOT = PROJECT_ROOT / "IA" / "DENTISCAN_AI_HANDOFF_LAPTOP_TO_PC_v1"

for p in (
    AI_SERVICE_DIR,
    AI_PKG_ROOT / "inference" / "panoramic",
    AI_PKG_ROOT / "inference" / "intraoral",
    AI_PKG_ROOT / "inference" / "shared",
):
    sp = str(p)
    if sp not in sys.path:
        sys.path.insert(0, sp)

from intraoral_pipeline import IntraoralPhotoPipeline  # type: ignore
from orchestrator_v2 import PanoramicOrchestratorV2
from provider_registry import OFFICIAL_SPECS, verify_checkpoint_integrity
from experimental import (
    DEFAULT_QA_EXPERIMENTAL_POLICY,
    POLICY_DUAL_ROI_MAX_CONFIDENCE_SEVERITY_TIE_V1,
    POLICY_DUAL_ROI_MAX_SEVERITY_V1,
)
from experimental.interoperability_5ia_runner import Panoramic5AIExperimentalRunner

app = FastAPI(
    title="DentiScan Dual AI Inference Engine v2",
    version="2.0.0",
    description="Orquestador coordinado v2 para los modelos oficiales panorámicos e intraorales.",
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

_orchestrator: Optional[PanoramicOrchestratorV2] = None
_experimental_5ia_runner: Optional[Panoramic5AIExperimentalRunner] = None
_intraoral_pipeline: Optional[IntraoralPhotoPipeline] = None
_latest_analyses: Dict[str, Any] = {}
_idempotent_runs: Dict[str, Any] = {}
_runtime_stats: Dict[str, Any] = {
    "models_loaded_at_unix": None,
    "panoramic_load_seconds": None,
    "intraoral_load_seconds": None,
    "cpu_threads_configured": None,
    "max_concurrent_inferences": None,
    "device_policy": None,
}
_inference_semaphore: Optional[threading.BoundedSemaphore] = None


def _resolve_execution_device(for_yolo_prefix: bool = True) -> str:
    override = (os.getenv("DENTISCAN_AI_DEVICE") or "auto").strip().lower()
    if override == "cpu":
        return "cpu"
    if override.startswith("cuda"):
        if torch.cuda.is_available():
            return "cuda:0" if for_yolo_prefix else "cuda"
        return "cpu"
    if torch.cuda.is_available():
        return "cuda:0" if for_yolo_prefix else "cuda"
    return "cpu"


def _configure_runtime_limits(target_device: str) -> None:
    global _inference_semaphore
    raw_threads = (os.getenv("AI_CPU_THREADS") or "").strip()
    if raw_threads:
        cpu_threads = max(1, int(raw_threads))
    elif target_device == "cpu":
        cpu_threads = max(1, min(os.cpu_count() or 2, 2))
    else:
        cpu_threads = 0

    if cpu_threads > 0:
        torch.set_num_threads(cpu_threads)
        try:
            torch.set_num_interop_threads(1)
        except RuntimeError:
            pass
        try:
            import cv2  # type: ignore
            cv2.setNumThreads(cpu_threads)
        except Exception:
            pass

    default_conc = "1" if target_device == "cpu" else "2"
    max_conc = max(1, int((os.getenv("AI_MAX_CONCURRENT_INFERENCES") or default_conc).strip()))
    if _inference_semaphore is None:
        _inference_semaphore = threading.BoundedSemaphore(max_conc)

    _runtime_stats["cpu_threads_configured"] = torch.get_num_threads()
    _runtime_stats["max_concurrent_inferences"] = max_conc
    _runtime_stats["device_policy"] = (os.getenv("DENTISCAN_AI_DEVICE") or "auto").strip().lower()


def _get_inference_semaphore() -> threading.BoundedSemaphore:
    global _inference_semaphore
    if _inference_semaphore is None:
        _configure_runtime_limits(_resolve_execution_device())
    return _inference_semaphore


def _is_qa_export_enabled() -> bool:
    raw = (os.getenv("AI_EXPORT_QA_COMPARISONS") or "true").strip().lower()
    return raw in ("1", "true", "yes", "on")

_ALLOWED_QA_ENVS = frozenset({"test", "testing", "qa", "development", "dev"})
_FORBIDDEN_PROD_ENVS = frozenset(
    {"prod", "production", "live", "clinical", "clinical_prod", "staging", "release"}
)
_SAFE_RUN_ID_RE = re.compile(r"^[A-Za-z0-9._-]{1,128}$")
_SAFE_CROP_NAME_RE = re.compile(r"^[A-Za-z0-9._-]{1,200}\.png$", re.IGNORECASE)
QA_EXPERIMENTAL_CROPS_DIR = AI_SERVICE_DIR / "qa_experimental_crops"


def _get_experimental_5ia_guard_status() -> Dict[str, Any]:
    raw_dentiscan = (os.getenv("DENTISCAN_ENV") or "").strip().lower() or None
    raw_environment = (os.getenv("ENVIRONMENT") or "").strip().lower() or None
    missing_env = raw_dentiscan is None and raw_environment is None
    contradictory = bool(raw_dentiscan and raw_environment and raw_dentiscan != raw_environment)
    envs_present = [v for v in (raw_dentiscan, raw_environment) if v is not None]
    is_prod = any(v in _FORBIDDEN_PROD_ENVS for v in envs_present)
    all_allowlisted = bool(envs_present) and all(v in _ALLOWED_QA_ENVS for v in envs_present)

    flag_raw = (os.getenv("DENTISCAN_EXPERIMENTAL_5IA_QA_ENABLED") or "false").strip().lower()
    qa_flag_enabled = flag_raw in ("1", "true", "yes", "on")
    allowed = (not missing_env) and (not contradictory) and (not is_prod) and all_allowlisted and qa_flag_enabled
    return {
        "environment": raw_dentiscan or raw_environment or "MISSING",
        "dentiscan_env": raw_dentiscan,
        "runtime_environment": raw_environment,
        "missing_env": missing_env,
        "contradictory_envs": contradictory,
        "env_allowlisted": all_allowlisted and not missing_env and not contradictory,
        "qa_flag_enabled": qa_flag_enabled,
        "is_production": is_prod,
        "allowed_in_env": allowed,
        "active_default_policy": DEFAULT_QA_EXPERIMENTAL_POLICY,
    }


def _require_experimental_5ia_qa_allowed(experimental_5ia_mode: bool) -> Dict[str, Any]:
    guard = _get_experimental_5ia_guard_status()
    if guard["is_production"]:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Modalidad experimental 5-IA prohibida permanentemente en entorno productivo.",
        )
    if guard["missing_env"]:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Modalidad experimental 5-IA bloqueada: variable de entorno QA ausente.",
        )
    if guard["contradictory_envs"]:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Modalidad experimental 5-IA bloqueada: entornos contradictorios entre DENTISCAN_ENV y ENVIRONMENT.",
        )
    if not guard["env_allowlisted"]:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail=f"Modalidad experimental 5-IA bloqueada: entorno no autorizado ({guard['environment']}).",
        )
    if not guard["qa_flag_enabled"]:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Modalidad experimental 5-IA desactivada por defecto (DENTISCAN_EXPERIMENTAL_5IA_QA_ENABLED != true).",
        )
    if not experimental_5ia_mode:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Se requiere opt-in explícito experimental_5ia_mode=true.",
        )
    return guard


def _is_cloud_research_5ia_enabled() -> bool:
    raw = (os.getenv("DENTISCAN_CLOUD_RESEARCH_5IA_ENABLED") or "false").strip().lower()
    return raw in ("1", "true", "yes", "on")


def _verify_cloud_research_context(
    context_token: Optional[str],
    expected_radiograph_id: Optional[str] = None,
    expected_dentist_id: Optional[str] = None,
    max_age_seconds: int = 300,
) -> Optional[Dict[str, Any]]:
    secret = (os.getenv("INTERNAL_SERVICE_SECRET") or "").strip()
    if not secret or not context_token or "." not in context_token:
        return None
    raw_b64, sig = context_token.split(".", 1)
    expected_sig = hmac.new(secret.encode("utf-8"), raw_b64.encode("ascii"), hashlib.sha256).hexdigest()
    if not hmac.compare_digest(sig, expected_sig):
        return None
    try:
        payload = json.loads(base64.urlsafe_b64decode(raw_b64.encode("ascii")).decode("utf-8"))
    except Exception:
        return None
    if payload.get("mode") != "CLOUD_RESEARCH_5IA":
        return None
    iat = int(payload.get("iat") or 0)
    if abs(int(time.time()) - iat) > max_age_seconds:
        return None
    if expected_radiograph_id and str(payload.get("radiograph_id") or "") != str(expected_radiograph_id):
        return None
    if expected_dentist_id and str(payload.get("user_id") or "") != str(expected_dentist_id):
        return None
    return payload


def _require_experimental_5ia_authorized(
    experimental_5ia_mode: bool,
    *,
    x_internal_service_key: Optional[str] = None,
    x_cloud_research_context: Optional[str] = None,
    radiograph_id: Optional[str] = None,
    odontologist_id: Optional[str] = None,
) -> Dict[str, Any]:
    """
    Autoriza la modalidad experimental 5-IA únicamente si:
      1) Está activo el modo QA estricto (sin producción), O
      2) Está activo DENTISCAN_CLOUD_RESEARCH_5IA_ENABLED=true en servidor con
         entorno coherente, X-Internal-Service-Key válido y X-Cloud-Research-Context HMAC
         firmado por Gateway para el usuario/clínica/radiografía autorizados.
    """
    guard = _get_experimental_5ia_guard_status()
    if guard["allowed_in_env"]:
        if not experimental_5ia_mode:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Se requiere opt-in explícito experimental_5ia_mode=true.",
            )
        return {**guard, "scope": "QA"}

    if _is_cloud_research_5ia_enabled():
        if not experimental_5ia_mode:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Se requiere opt-in explícito experimental_5ia_mode=true.",
            )
        if guard["missing_env"] or guard["contradictory_envs"]:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Modalidad cloud de investigación 5-IA bloqueada por configuración de entorno inválida.",
            )
        expected_secret = (os.getenv("INTERNAL_SERVICE_SECRET") or "").strip()
        if not expected_secret or not x_internal_service_key or not hmac.compare_digest(x_internal_service_key.strip(), expected_secret):
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Modalidad cloud 5-IA bloqueada: se requiere credencial interna autorizada de Gateway.",
            )
        ctx = _verify_cloud_research_context(
            x_cloud_research_context,
            expected_radiograph_id=radiograph_id,
            expected_dentist_id=odontologist_id,
        )
        if ctx is None:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Modalidad cloud 5-IA bloqueada: contexto de investigador/clínica no autorizado.",
            )
        return {
            **guard,
            "scope": "CLOUD_RESEARCH_5IA",
            "cloud_research_user": ctx.get("email"),
            "cloud_research_clinic_id": ctx.get("clinic_id"),
        }

    return _require_experimental_5ia_qa_allowed(experimental_5ia_mode)


def _require_internal_service_key_if_configured(x_internal_service_key: Optional[str]) -> None:
    expected = (os.getenv("INTERNAL_SERVICE_SECRET") or "").strip()
    if not expected:
        return
    if not x_internal_service_key or not hmac.compare_digest(x_internal_service_key.strip(), expected):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Acceso denegado: credencial interna QA requerida para recortes experimentales.",
        )


def _safe_resolve_crop_path(run_id: str, filename: str) -> Path:
    if (
        not run_id
        or not filename
        or ".." in run_id
        or ".." in filename
        or "/" in run_id
        or "\\" in run_id
        or "/" in filename
        or "\\" in filename
        or "\x00" in run_id
        or "\x00" in filename
        or not _SAFE_RUN_ID_RE.match(run_id)
        or not _SAFE_CROP_NAME_RE.match(filename)
    ):
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Ruta de recorte experimental inválida.")
    root = QA_EXPERIMENTAL_CROPS_DIR.resolve()
    run_dir = (root / run_id).resolve()
    if not run_dir.is_relative_to(root):
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Ruta fuera del directorio autorizado.")
    target = (run_dir / filename).resolve()
    if not target.is_relative_to(run_dir):
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Path traversal bloqueado.")
    if target.is_symlink() or not target.is_file():
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Recorte experimental no encontrado.")
    return target


def get_pipeline(reset: bool = False) -> PanoramicOrchestratorV2:
    global _orchestrator, _experimental_5ia_runner
    if reset and _orchestrator is not None:
        try:
            _orchestrator.unload_all()
        except Exception:
            pass
        _orchestrator = None
        _experimental_5ia_runner = None
        gc.collect()
    if _orchestrator is None:
        t0 = time.perf_counter()
        device = _resolve_execution_device(for_yolo_prefix=True)
        _configure_runtime_limits(device)
        _orchestrator = PanoramicOrchestratorV2(device=device)
        _runtime_stats["panoramic_load_seconds"] = round(time.perf_counter() - t0, 3)
        _runtime_stats["models_loaded_at_unix"] = round(time.time(), 3)
    return _orchestrator


def get_experimental_5ia_runner() -> Panoramic5AIExperimentalRunner:
    global _experimental_5ia_runner
    orch = get_pipeline()
    if _experimental_5ia_runner is None or _experimental_5ia_runner.orchestrator is not orch:
        _experimental_5ia_runner = Panoramic5AIExperimentalRunner(orchestrator=orch)
    return _experimental_5ia_runner


def get_intraoral_pipeline() -> IntraoralPhotoPipeline:
    global _intraoral_pipeline
    if _intraoral_pipeline is None:
        t0 = time.perf_counter()
        device = _resolve_execution_device(for_yolo_prefix=False)
        _configure_runtime_limits(device)
        models_dir = AI_PKG_ROOT / "models" / "intraoral"
        _intraoral_pipeline = IntraoralPhotoPipeline(models_dir=models_dir, device=device)
        _runtime_stats["intraoral_load_seconds"] = round(time.perf_counter() - t0, 3)
    return _intraoral_pipeline


@app.on_event("startup")
async def startup_event():
    try:
        orch = get_pipeline()
        print(f"[AI Service v2] Orquestador panorámico listo en {orch.device} ({orch.providers})")
    except Exception as e:
        print(f"[AI Service v2] Error inicializando orquestador panorámico: {e}")
    try:
        intra_pipe = get_intraoral_pipeline()
        print(f"[AI Service v2] Pipeline intraoral listo en {intra_pipe.device}")
    except Exception as e:
        print(f"[AI Service v2] Error inicializando pipeline intraoral: {e}")


@app.get("/health")
def health_check():
    orch = get_pipeline()
    intra_status = "READY"
    try:
        get_intraoral_pipeline()
    except Exception as exc:
        intra_status = f"NOT_DEPLOYED ({exc.__class__.__name__})"
    summary = orch.get_health_summary()
    comp = summary["component_statuses"]
    guard = _get_experimental_5ia_guard_status()
    cloud_res_enabled = _is_cloud_research_5ia_enabled() and not (guard["missing_env"] or guard["contradictory_envs"])
    proc_rss_mb = round(psutil.Process(os.getpid()).memory_info().rss / (1024 * 1024), 2)
    op_mode = (
        "EXPERIMENTAL_5IA_ISOLATED"
        if guard.get("allowed_in_env")
        else ("CLOUD_RESEARCH_5IA_ENABLED" if cloud_res_enabled else "CLINICAL_PROTECTED_4_5")
    )
    return {
        "status": "healthy",
        "service": "dentiscan-dual-ai",
        "version": "2.0.0",
        "device": summary["device"],
        "hardware_accelerated": summary["hardware_accelerated"],
        "device_name": summary["device_name"],
        "operational_mode": op_mode,
        "cloud_research_5ia_enabled": cloud_res_enabled,
        "runtime_profile": {
            **_runtime_stats,
            "torch_num_threads": torch.get_num_threads(),
            "worker_model": "single_process_singleton",
            "process_rss_mb": proc_rss_mb,
            "qa_export_enabled": _is_qa_export_enabled(),
        },
        "experimental_5ia_qa_guard": guard,
        "orchestrator": summary,
        "models": {
            "yolo11_tooth_fdi": comp["tooth"],
            "yolo11_findings": comp["findings"],
            "yolo11_caries_primary": comp["caries"],
            "attention_unet_multires": comp["attention_unet"],
            "efficientnet_b0": comp["efficientnet_b0"],
        },
        "panoramic_models": {
            "yolo11_tooth_fdi": comp["tooth"],
            "yolo11_findings": comp["findings"],
            "yolo11_caries_primary": comp["caries"],
            "attention_unet_multires": comp["attention_unet"],
            "efficientnet_b0": comp["efficientnet_b0"],
        },
        "intraoral_models": {
            "yolo11n_seg_caries_tooth": intra_status,
            "yolo11n_intraoral_cam": intra_status,
            "yolo11n_caries2_dedicated": intra_status,
            "yolo11n_oral_disease": intra_status,
            "yolo11n_oral_image_classification": intra_status,
        },
    }


@app.get("/api/v1/panoramic/integrity")
def get_panoramic_integrity():
    """Retorna la verificación criptográfica en disco de los 5 modelos oficiales."""
    return {
        key: verify_checkpoint_integrity(spec)
        for key, spec in OFFICIAL_SPECS.items()
    }


def _safe_export_task(content_bytes: bytes, filename: str, results_dict: dict):
    try:
        from visual_comparator import export_qa_comparison
        export_qa_comparison(
            image_bytes=content_bytes,
            original_filename=filename,
            tmp_image_path="",
            results=results_dict,
            pipeline_instance=None,
        )
    except Exception as ve:
        print(f"[Visual Comparator Warning] Error en exportación background: {ve}")


@app.post("/api/v1/panoramic/analyze")
async def analyze_panoramic(
    background_tasks: BackgroundTasks,
    file: UploadFile = File(..., description="Imagen de radiografía panorámica en JPG/PNG/DICOM/TIFF"),
    patient_id: Optional[str] = Form(None),
    radiograph_id: Optional[str] = Form(None),
    odontologist_id: Optional[str] = Form(None),
    analysis_run_id: Optional[str] = Form(None),
    idempotency_key: Optional[str] = Form(None),
    conf_tooth: Optional[float] = Form(None),
    conf_caries: Optional[float] = Form(None),
    conf_findings: Optional[float] = Form(None),
    iou_threshold: Optional[float] = Form(None),
    attention_threshold: Optional[float] = Form(None),
):
    """
    Ejecuta el orquestador v2 sobre la radiografía panorámica respetando defaults
    oficiales de cada modelo (o overrides explícitos para pruebas) sin alterar Test.
    """
    if attention_threshold is not None and abs(float(attention_threshold) - 0.50) > 1e-9:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="No se permite modificar el umbral congelado (0.50) de Attention U-Net.",
        )

    orch = get_pipeline()
    suffix = Path(file.filename or "panoramic.png").suffix.lower()
    if suffix not in (".jpg", ".jpeg", ".png", ".dcm", ".tif", ".tiff", ".bmp"):
        suffix = ".png"

    content = await file.read()
    content_sha = hashlib.sha256(content).hexdigest()
    scoped_idem_key = (
        f"clin::{patient_id or ''}::{radiograph_id or ''}::{content_sha}::{idempotency_key}"
        if idempotency_key
        else None
    )
    if scoped_idem_key and scoped_idem_key in _idempotent_runs:
        return _idempotent_runs[scoped_idem_key]

    with tempfile.NamedTemporaryFile(delete=False, suffix=suffix) as tmp:
        tmp.write(content)
        tmp_path = tmp.name

    try:
        def _run_clinical():
            with _get_inference_semaphore():
                with torch.inference_mode():
                    return orch.analyze(
                        image_input=tmp_path,
                        request_id=f"req_{uuid.uuid4().hex[:12]}",
                        analysis_run_id=analysis_run_id,
                        patient_id=patient_id,
                        radiograph_id=radiograph_id,
                        odontologist_id=odontologist_id,
                        conf_tooth=conf_tooth,
                        conf_caries=conf_caries,
                        conf_findings=conf_findings,
                        iou_threshold=iou_threshold,
                        attention_threshold=attention_threshold,
                    )

        results = await run_in_threadpool(_run_clinical)
        gc.collect()

        _latest_analyses[results["analysis_id"]] = results
        _latest_analyses[results["analysis_run_id"]] = results
        _latest_analyses["latest"] = results
        if scoped_idem_key:
            _idempotent_runs[scoped_idem_key] = results

        if _is_qa_export_enabled():
            background_tasks.add_task(
                _safe_export_task,
                content,
                file.filename or "panoramic.png",
                results,
            )
        return results
    except ValueError as ve:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(ve))
    except Exception as e:
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"Error al procesar radiografía con IA v2: {str(e)}",
        )
    finally:
        Path(tmp_path).unlink(missing_ok=True)


@app.post("/api/v1/experimental/panoramic/analyze-dual-roi")
async def analyze_panoramic_experimental_dual_roi(
    background_tasks: BackgroundTasks,
    file: UploadFile = File(..., description="Imagen de radiografía panorámica en JPG/PNG/DICOM/TIFF"),
    patient_id: Optional[str] = Form(None),
    radiograph_id: Optional[str] = Form(None),
    odontologist_id: Optional[str] = Form(None),
    analysis_run_id: Optional[str] = Form(None),
    idempotency_key: Optional[str] = Form(None),
    experimental_5ia_mode: bool = Form(False),
    policy_id: str = Form(DEFAULT_QA_EXPERIMENTAL_POLICY),
    roi_a_strategy: str = Form("A_Tooth_Crown65"),
    roi_b_strategy: str = Form("E_AttUNet_Mask_20pct"),
    evaluate_unflagged_controls: bool = Form(False),
    save_crops: bool = Form(True),
    conf_tooth: Optional[float] = Form(None),
    conf_caries: Optional[float] = Form(None),
    conf_findings: Optional[float] = Form(None),
    attention_threshold: Optional[float] = Form(None),
    enable_multiscale_sectorial: bool = Form(True),
    sectorial_strategy: str = Form("SECTOR_2_TEETH"),
    enable_mask_tooth_restriction: bool = Form(True),
    enable_anatomical_priority: bool = Form(True),
    x_internal_service_key: Optional[str] = Header(default=None, alias="X-Internal-Service-Key"),
    x_cloud_research_context: Optional[str] = Header(default=None, alias="X-Cloud-Research-Context"),
):
    """
    Endpoint EXPERIMENTAL AISLADO (QA o Cloud Research autorizado en servidor; desactivado por defecto).
    Mantiene la salida clínica oficial en PARTIAL 4/5 + BLOCKED_PROVENANCE/NOT_RUN y adjunta
    la extensión experimental Dual-ROI (predeterminada V5: DUAL_ROI_MAX_CONFIDENCE_SEVERITY_TIE_V1)
    y mejoras V6 reversibles (multiescala sectorial, restricción dental y prioridad anatómica).
    """
    from experimental.multiscale_caries_v6 import SUPPORTED_SECTORIAL_STRATEGIES

    guard = _require_experimental_5ia_authorized(
        experimental_5ia_mode,
        x_internal_service_key=x_internal_service_key,
        x_cloud_research_context=x_cloud_research_context,
        radiograph_id=radiograph_id,
        odontologist_id=odontologist_id,
    )
    _require_internal_service_key_if_configured(x_internal_service_key)

    if policy_id not in (
        POLICY_DUAL_ROI_MAX_CONFIDENCE_SEVERITY_TIE_V1,
        POLICY_DUAL_ROI_MAX_SEVERITY_V1,
    ):
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"Política experimental Dual-ROI inválida: {policy_id!r}.",
        )

    if enable_multiscale_sectorial and sectorial_strategy not in SUPPORTED_SECTORIAL_STRATEGIES:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"Estrategia multiescala sectorial inválida: {sectorial_strategy!r}.",
        )

    if attention_threshold is not None and abs(float(attention_threshold) - 0.50) > 1e-9:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="No se permite modificar el umbral congelado (0.50) de Attention U-Net.",
        )

    runner = get_experimental_5ia_runner()
    suffix = Path(file.filename or "panoramic.png").suffix.lower()
    if suffix not in (".jpg", ".jpeg", ".png", ".dcm", ".tif", ".tiff", ".bmp"):
        suffix = ".png"

    content = await file.read()
    content_sha = hashlib.sha256(content).hexdigest()
    exp_idem_key = (
        f"exp5ia::{patient_id or ''}::{radiograph_id or ''}::{content_sha}::{policy_id}::{roi_a_strategy}::{roi_b_strategy}::{enable_multiscale_sectorial}::{sectorial_strategy}::{enable_mask_tooth_restriction}::{enable_anatomical_priority}::{idempotency_key}"
        if idempotency_key
        else None
    )
    if exp_idem_key and exp_idem_key in _idempotent_runs:
        return _idempotent_runs[exp_idem_key]

    with tempfile.NamedTemporaryFile(delete=False, suffix=suffix) as tmp:
        tmp.write(content)
        tmp_path = tmp.name

    try:
        raw_run_ref = analysis_run_id or radiograph_id or f"run_{uuid.uuid4().hex[:12]}"
        run_folder = Path(raw_run_ref).name
        if not _SAFE_RUN_ID_RE.match(run_folder) or ".." in run_folder:
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="analysis_run_id inválido para carpeta QA.")
        crops_dir = (QA_EXPERIMENTAL_CROPS_DIR / run_folder) if save_crops else None

        def _run_exp5ia():
            with _get_inference_semaphore():
                with torch.inference_mode():
                    return runner.run_isolated_research_case(
                        image_input=tmp_path,
                        experimental_mode_authorized=True,
                        radiograph_id=radiograph_id,
                        analysis_run_id=analysis_run_id,
                        policy_id=policy_id,
                        roi_a_strategy=roi_a_strategy,
                        roi_b_strategy=roi_b_strategy,
                        allow_focal_fallback_to_b20=True,
                        require_confirmed_association=True,
                        evaluate_unflagged_controls=evaluate_unflagged_controls,
                        save_crops_dir=crops_dir,
                        conf_tooth=conf_tooth,
                        conf_caries=conf_caries,
                        conf_findings=conf_findings,
                        enable_multiscale_sectorial=enable_multiscale_sectorial,
                        sectorial_strategy=sectorial_strategy,
                        enable_mask_tooth_restriction=enable_mask_tooth_restriction,
                        enable_anatomical_priority=enable_anatomical_priority,
                    )

        out = await run_in_threadpool(_run_exp5ia)
        gc.collect()
        clinical_res = dict(out["clinical_orchestrator_output"])
        if clinical_res.get("clinical_governance", {}).get("severity_status") != "BLOCKED_PROVENANCE":
            raise HTTPException(
                status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
                detail="Violación fail-closed: la salida clínica perdió BLOCKED_PROVENANCE.",
            )

        ext = dict(out["experimental_isolated_5ia_extension"])
        ext["environment"] = guard["environment"]
        ext["research_scope"] = guard.get("scope") or "QA"
        if guard.get("scope") == "CLOUD_RESEARCH_5IA":
            ext["scope"] = "CLOUD_RESEARCH_5IA_AUTHORIZED_NOT_FOR_CLINICAL_DIAGNOSIS"
            ext["qa_only"] = False
            ext["cloud_research_only"] = True
        if patient_id:
            clinical_res["patient_id"] = patient_id
        if odontologist_id:
            clinical_res["odontologist_id"] = odontologist_id
        if analysis_run_id:
            clinical_res["analysis_run_id"] = analysis_run_id
            ext["analysis_run_id"] = analysis_run_id
        clinical_res["experimental_dual_roi_5ia"] = ext

        _latest_analyses[clinical_res["analysis_id"]] = clinical_res
        _latest_analyses[clinical_res["analysis_run_id"]] = clinical_res
        _latest_analyses["latest"] = clinical_res
        if exp_idem_key:
            _idempotent_runs[exp_idem_key] = clinical_res

        if _is_qa_export_enabled():
            background_tasks.add_task(
                _safe_export_task,
                content,
                file.filename or "panoramic.png",
                clinical_res,
            )
        return clinical_res
    except PermissionError as pe:
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail=str(pe))
    except ValueError as ve:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(ve))
    except HTTPException:
        raise
    except Exception as e:
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"Error al procesar modo experimental 5-IA en QA: {str(e)}",
        )
    finally:
        Path(tmp_path).unlink(missing_ok=True)


@app.get("/api/v1/experimental/panoramic/crops/{run_id}/{filename}")
def get_experimental_panoramic_crop(
    run_id: str,
    filename: str,
    x_internal_service_key: Optional[str] = Header(default=None, alias="X-Internal-Service-Key"),
    x_cloud_research_context: Optional[str] = Header(default=None, alias="X-Cloud-Research-Context"),
):
    _require_experimental_5ia_authorized(
        True,
        x_internal_service_key=x_internal_service_key,
        x_cloud_research_context=x_cloud_research_context,
    )
    _require_internal_service_key_if_configured(x_internal_service_key)
    target = _safe_resolve_crop_path(run_id, filename)
    return FileResponse(str(target), media_type="image/png")


@app.get("/api/v1/panoramic/analysis/latest")
def get_latest_panoramic_analysis():
    res = _latest_analyses.get("latest")
    if not res:
        from visual_comparator import COMPARISON_BASE_DIR
        folders = sorted(COMPARISON_BASE_DIR.glob("*_*"), key=lambda p: p.stat().st_mtime, reverse=True)
        if folders:
            json_file = folders[0] / "06_detecciones.json"
            if json_file.exists():
                with open(json_file, "r", encoding="utf-8") as f:
                    data = json.load(f)
                    return {
                        "analysis_id": data["metadata"]["analysis_id"],
                        "image_metadata": data.get("image_properties", {}),
                        "teeth": data.get("teeth_detections", []),
                        "caries_suspicions": data.get("caries_suspicions", []),
                        "other_findings": data.get("other_findings", []),
                        "clinical_governance": data.get("clinical_governance", {}),
                    }
        raise HTTPException(status_code=404, detail="No hay análisis recientes disponibles.")
    return res


@app.get("/api/v1/panoramic/analysis/{analysis_id}")
def get_panoramic_analysis_by_id(analysis_id: str):
    res = _latest_analyses.get(analysis_id)
    if res:
        return res
    from visual_comparator import COMPARISON_BASE_DIR
    matching = list(COMPARISON_BASE_DIR.glob(f"*_{analysis_id}"))
    if matching:
        json_file = matching[0] / "06_detecciones.json"
        if json_file.exists():
            with open(json_file, "r", encoding="utf-8") as f:
                data = json.load(f)
                return {
                    "analysis_id": analysis_id,
                    "image_metadata": data.get("image_properties", {}),
                    "teeth": data.get("teeth_detections", []),
                    "caries_suspicions": data.get("caries_suspicions", []),
                    "other_findings": data.get("other_findings", []),
                    "clinical_governance": data.get("clinical_governance", {}),
                }
    raise HTTPException(status_code=404, detail=f"Análisis {analysis_id} no encontrado.")


@app.post("/api/v1/panoramic/sync_flutter_evidence/{analysis_id}")
def sync_flutter_evidence(analysis_id: str):
    from visual_comparator import update_flutter_evidence_for_analysis
    res = update_flutter_evidence_for_analysis(analysis_id)
    if not res.get("success"):
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=res.get("message"))
    return res


@app.post("/api/v1/panoramic/capture_device_step/{analysis_id}/{step_name}")
def capture_device_step(analysis_id: str, step_name: str):
    from visual_comparator import capture_step_screenshot
    res = capture_step_screenshot(analysis_id, step_name)
    if not res.get("success"):
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=res.get("message"))
    return res


@app.post("/api/v1/intraoral/analyze")
async def analyze_intraoral(
    file: UploadFile = File(..., description="Fotografía intraoral capturada en JPG/PNG"),
    photo_view: str = Form("frontal"),
    patient_id: Optional[str] = Form(None),
    image_id: Optional[str] = Form(None),
    conf_threshold: float = Form(0.25),
    iou_threshold: float = Form(0.45),
    allow_research_mode: bool = Form(False),
    custom_roi: Optional[str] = Form(None),
    roi_applied: Optional[str] = Form(None),
    image_coordinate_space: Optional[str] = Form(None),
):
    intra_pipe = get_intraoral_pipeline()

    parsed_custom_roi = None
    if custom_roi:
        try:
            parsed_custom_roi = json.loads(custom_roi) if isinstance(custom_roi, str) else custom_roi
        except Exception:
            parsed_custom_roi = None

    suffix = Path(file.filename or "intraoral.png").suffix.lower()
    if suffix not in [".jpg", ".jpeg", ".png"]:
        suffix = ".png"

    with tempfile.NamedTemporaryFile(delete=False, suffix=suffix) as tmp:
        content = await file.read()
        tmp.write(content)
        tmp_path = tmp.name

    try:
        def _run_intraoral():
            with _get_inference_semaphore():
                with torch.inference_mode():
                    return intra_pipe.analyze(
                        image_input=tmp_path,
                        photo_view=photo_view,
                        conf_threshold=conf_threshold,
                        iou_threshold=iou_threshold,
                        allow_research_mode=allow_research_mode,
                        request_id=f"req_{uuid.uuid4().hex[:12]}",
                        patient_id=patient_id,
                        image_id=image_id or f"intra_{uuid.uuid4().hex[:8]}",
                        custom_roi=parsed_custom_roi,
                        roi_applied=(roi_applied in ["true", "True", True] or image_coordinate_space == "CLINICAL_CROP"),
                    )

        res = await run_in_threadpool(_run_intraoral)
        gc.collect()
        return res
    except Exception as e:
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"Error al procesar fotografía intraoral con IA: {str(e)}",
        )
    finally:
        Path(tmp_path).unlink(missing_ok=True)


if __name__ == "__main__":
    import uvicorn
    uvicorn.run(app, host="0.0.0.0", port=8008)
