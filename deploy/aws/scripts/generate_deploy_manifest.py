"""DentiScan V12 — Generador de Manifiesto Reproducible de Despliegue y Versiones.

Vincula en un solo artefacto JSON (sin secretos):
- Commit y rama del monorepositorio local (`C:\\Project\\Proyecto_de_tesis_TP1`)
- Commit remoto oficial actual (`dentiscan/monorepository-`, `backend`, `frontend`)
- SHA-256 y tamanos exactos de los 5 modelos oficiales desde `provider_registry.py`
- SHA-256 de `uv.lock`, `pyproject.toml`, `docker-compose.cloud.yml`, `Caddyfile`
- Metadatos de la APK Android release de verificacion V11 (no final)
"""

from __future__ import annotations

import argparse
import hashlib
import json
import subprocess
import sys
from pathlib import Path


REPO_ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(REPO_ROOT / "backend" / "ai_service"))

from provider_registry import OFFICIAL_SPECS, compute_file_sha256, verify_checkpoint_integrity  # noqa: E402


def _sha256(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as fh:
        for chunk in iter(lambda: fh.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest()


def _git_out(repo: Path, *args: str) -> str:
    try:
        return subprocess.check_output(["git", "-C", str(repo), *args], text=True, stderr=subprocess.DEVNULL).strip()
    except Exception:
        return ""


def generate_manifest(repo_root: Path = REPO_ROOT) -> dict[str, object]:
    staging_repo = Path(r"C:\Project\DentiScan_Publicacion_Segura")

    monorepo_head = _git_out(repo_root, "rev-parse", "HEAD")
    monorepo_branch = _git_out(repo_root, "rev-parse", "--abbrev-ref", "HEAD")
    monorepo_dirty = bool(_git_out(repo_root, "status", "--porcelain"))
    staging_head = _git_out(staging_repo, "rev-parse", "HEAD") if staging_repo.exists() else ""

    models_meta: dict[str, dict[str, object]] = {}
    for key, spec in OFFICIAL_SPECS.items():
        mpath = Path(spec.checkpoint_path)
        exists = mpath.exists()
        integ = verify_checkpoint_integrity(spec) if exists else {"ok": False, "sha256": None}
        models_meta[key] = {
            "display_name": spec.display_name,
            "version_tag": spec.version_tag,
            "provider_origin": spec.provider_origin,
            "file_name": mpath.name,
            "relative_path": mpath.relative_to(repo_root).as_posix() if exists else str(mpath),
            "exists": exists,
            "integrity_ok": bool(integ.get("ok")),
            "size_bytes": mpath.stat().st_size if exists else 0,
            "expected_size_bytes": spec.expected_size_bytes,
            "sha256": integ.get("sha256"),
            "expected_sha256": spec.expected_sha256,
        }

    tracked_configs = {}
    for rel in (
        "deploy/aws/uv.lock",
        "deploy/aws/pyproject.toml",
        "deploy/aws/docker-compose.cloud.yml",
        "deploy/aws/Caddyfile",
        "deploy/aws/.env.cloud.example",
        "deploy/aws/Dockerfile.service",
        "deploy/aws/Dockerfile.ai-cpu",
        ".gitignore",
        ".gitattributes",
        ".dockerignore",
    ):
        fpath = repo_root / rel
        tracked_configs[rel] = {
            "exists": fpath.exists(),
            "size_bytes": fpath.stat().st_size if fpath.exists() else 0,
            "sha256": _sha256(fpath) if fpath.exists() else None,
        }

    apk_path = repo_root / "frontend" / "build" / "app" / "outputs" / "flutter-apk" / "app-release.apk"
    apk_meta = {
        "path": apk_path.relative_to(repo_root).as_posix(),
        "classification": "V11_CLOUD_VERIFICATION_APK_NOT_FINAL_PROD",
        "exists": apk_path.exists(),
        "size_bytes": apk_path.stat().st_size if apk_path.exists() else 0,
        "sha256": _sha256(apk_path) if apk_path.exists() else None,
        "final_cloud_apk_issued": False,
    }

    return {
        "schema_version": "dentiscan-deploy-repro-v12.1",
        "repositories": {
            "local_monorepo": {
                "path": "C:/Project/Proyecto_de_tesis_TP1",
                "branch": monorepo_branch,
                "head_commit": monorepo_head,
                "has_uncommitted_changes": monorepo_dirty,
            },
            "official_github_monorepo": {
                "url": "https://github.com/dentiscan/monorepository-.git",
                "remote_main_commit": staging_head or "08726272e1fa0e98ec0ae4491068b47a04c742c4",
                "visibility": "private",
                "sync_status": "PENDING_REVIEWABLE_PR_NOT_PUSHED",
            },
            "official_github_backend": {
                "url": "https://github.com/dentiscan/backend.git",
                "remote_branch_count": 0,
                "visibility": "private",
                "derived_from_monorepo_subtrees": [
                    "backend/",
                    "base_de_datos/",
                    "deploy/aws/",
                    "IA/DENTISCAN_AI_HANDOFF_LAPTOP_TO_PC_v1/inference/",
                ],
                "sync_status": "PENDING_STAGING_AND_HUMAN_APPROVAL",
            },
            "official_github_frontend": {
                "url": "https://github.com/dentiscan/frontend.git",
                "remote_branch_count": 0,
                "visibility": "PUBLIC_ALERT_RECOMMEND_PRIVATE_BEFORE_PUSH",
                "derived_from_monorepo_subtree": "frontend/",
                "sync_status": "PENDING_VISIBILITY_FIX_AND_HUMAN_APPROVAL",
            },
        },
        "official_ai_models": models_meta,
        "runtime_configs_and_locks": tracked_configs,
        "android_apk": apk_meta,
        "aws_deploy_gate": {
            "status": "BLOCKED_COST_GATE",
            "live_aws_resources_count": 0,
            "live_deployment_id": None,
        },
    }


def main() -> int:
    ap = argparse.ArgumentParser(description="Generar manifiesto reproducible V12")
    ap.add_argument("--out", default="", help="Ruta JSON de salida")
    args = ap.parse_args()

    manifest = generate_manifest(REPO_ROOT)
    text = json.dumps(manifest, indent=2, ensure_ascii=False)
    if args.out:
        out = Path(args.out)
        out.parent.mkdir(parents=True, exist_ok=True)
        out.write_text(text + "\n", encoding="utf-8")
    print(text)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
