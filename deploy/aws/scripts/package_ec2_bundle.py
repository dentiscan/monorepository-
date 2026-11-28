"""DentiScan V12 — Empaquetador Allowlist Estricto para Transferencia Segura a EC2.

Correcciones V12 (Seccion 4.5):
- Selecciona EXCLUSIVAMENTE runtime cloud requerido para EC2 mediante recorrido con poda
  anticipada (`os.walk` sin entrar a `.venv/`, `tests/`, `media/`, `state/` ni pesos).
- Rechaza de raiz secretos (.env reales, .pem, .kdbx, DentiScan_Secure), caches QA,
  evidencias, zips historicos, muestras clinicas o imagenes de prueba.
- Permite modo `--dry-run` (sin crear tar.gz) o generar `.tar.gz` verificable + SHA-256.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import re
import tarfile
from pathlib import Path


REPO_ROOT = Path(__file__).resolve().parents[3]

PRUNE_DIR_NAMES = {
    ".git",
    ".venv",
    "__pycache__",
    ".pytest_cache",
    ".mypy_cache",
    ".ruff_cache",
    ".dart_tool",
    ".idea",
    "node_modules",
    "tests",
    "media",
    "state",
    "sample_images",
    "backups",
    "logs",
    "DentiScan_Secure",
    "entregables_auditoria",
    "evidence",
}

FORBIDDEN_SUBSTRINGS = (
    ".git/",
    "/.git",
    "DentiScan_Secure",
    "entregables_auditoria",
    "evidence/",
    "DIENTE 3D/",
    "deploy/aws/state/",
    "deploy/aws/seed/sample_images/",
    "backups/",
    "logs/",
    "node_modules/",
    ".venv/",
    "__pycache__/",
    ".pytest_cache/",
    "tests/",
)

FORBIDDEN_SUFFIXES = (
    ".pem",
    ".key",
    ".pfx",
    ".p12",
    ".jks",
    ".keystore",
    ".kdbx",
    ".dpapi",
    ".enc",
    ".xlsx",
    ".zip",
    ".rar",
    ".7z",
    ".tar",
    ".gz",
    ".apk",
    ".aab",
    ".pyc",
    ".pyo",
    ".db",
    ".sqlite",
    ".sqlite3",
    ".dump",
    ".bak",
)

FORBIDDEN_BASENAME_REGEX = re.compile(
    r"^(\.env($|\.(?!.*example$))|scratch_|verified_|debug_|test_.*_probe)",
    re.IGNORECASE,
)

OFFICIAL_MODEL_REL_PATHS = (
    "backend/ai_service/official_packages/YOLO11-Tooth/V12_A0_20261119/modelo/best.pt",
    "backend/ai_service/official_packages/YOLO11-Findings/V29_A2_20261125/modelo/best.pt",
    "backend/ai_service/official_packages/YOLO11-Caries/VERSION_FINAL_A0_20261121/modelo/best.pt",
    "backend/ai_service/official_packages/Attention-UNet/models/exp3_2_best.pt",
    "backend/ai_service/official_packages/EfficientNet-B0/VERSION_A3_2_INTEGRACION_20261122/modelo/best.pt",
)


def verify_bundle_path(rel_posix: str, *, include_models: bool = False) -> tuple[bool, str]:
    norm = rel_posix.replace("\\", "/")
    while norm.startswith("./"):
        norm = norm[2:]
    lower = norm.lower()
    base = Path(norm).name
    base_lower = base.lower()

    for bad in FORBIDDEN_SUBSTRINGS:
        if bad.lower() in lower:
            return False, f"forbidden_dir:{bad}"
    if base_lower == ".env" or (base_lower.startswith(".env.") and not base_lower.endswith(".example")):
        return False, f"forbidden_env_file:{base}"
    if FORBIDDEN_BASENAME_REGEX.search(base):
        return False, f"forbidden_basename:{base}"
    if base.endswith(FORBIDDEN_SUFFIXES):
        return False, f"forbidden_suffix:{Path(base).suffix}"
    if base in {"local.properties", "key.properties"}:
        return False, f"forbidden_android_props:{base}"
    if norm.endswith((".pt", ".pth", ".onnx", ".safetensors")):
        if include_models and norm in OFFICIAL_MODEL_REL_PATHS:
            return True, "official_checkpoint_allowlisted"
        return False, "model_weights_excluded_by_default"
    return True, "allowed"


def collect_bundle_entries(
    repo_root: Path = REPO_ROOT,
    *,
    include_models: bool = False,
) -> dict[str, object]:
    allow_roots = [
        repo_root / "deploy" / "aws",
        repo_root / "backend" / "gateway",
        repo_root / "backend" / "identity_service",
        repo_root / "backend" / "professional_service",
        repo_root / "backend" / "clinic_service",
        repo_root / "backend" / "subscription_service",
        repo_root / "backend" / "ai_service",
        repo_root / "IA" / "DENTISCAN_AI_HANDOFF_LAPTOP_TO_PC_v1" / "inference",
    ]
    allow_single_files = [
        repo_root / "base_de_datos" / "01_init.sh",
        repo_root / ".dockerignore",
    ]

    included: list[dict[str, object]] = []
    excluded_samples: list[dict[str, str]] = []
    seen: set[str] = set()

    def _consider(path: Path) -> None:
        if not path.is_file():
            return
        rel = path.relative_to(repo_root).as_posix()
        if rel in seen:
            return
        if "/media/" in f"/{rel}":
            excluded_samples.append({"path": rel, "reason": "runtime_media"})
            return
        ok, reason = verify_bundle_path(rel, include_models=include_models)
        if not ok:
            excluded_samples.append({"path": rel, "reason": reason})
            return
        seen.add(rel)
        included.append({"path": rel, "size_bytes": path.stat().st_size})

    for fpath in allow_single_files:
        _consider(fpath)

    for root_dir in allow_roots:
        if not root_dir.exists():
            continue
        for cur, dirs, files in os.walk(root_dir):
            kept_dirs = []
            for d in sorted(dirs):
                if d in PRUNE_DIR_NAMES:
                    rel_d = (Path(cur) / d).relative_to(repo_root).as_posix()
                    excluded_samples.append({"path": f"{rel_d}/", "reason": f"pruned_dir:{d}"})
                else:
                    kept_dirs.append(d)
            dirs[:] = kept_dirs
            for fname in sorted(files):
                _consider(Path(cur) / fname)

    if include_models:
        for mrel in OFFICIAL_MODEL_REL_PATHS:
            _consider(repo_root / mrel)

    included.sort(key=lambda item: str(item["path"]))
    total_bytes = sum(int(item["size_bytes"]) for item in included)
    return {
        "repo_root": str(repo_root),
        "include_models": include_models,
        "included_count": len(included),
        "total_bytes": total_bytes,
        "total_mib": round(total_bytes / (1024 * 1024), 4),
        "included_files": included,
        "excluded_count": len(excluded_samples),
        "excluded_samples": excluded_samples[:40],
    }


def build_tar_bundle(
    out_path: Path,
    repo_root: Path = REPO_ROOT,
    *,
    include_models: bool = False,
) -> dict[str, object]:
    plan = collect_bundle_entries(repo_root=repo_root, include_models=include_models)
    out_path.parent.mkdir(parents=True, exist_ok=True)
    with tarfile.open(out_path, "w:gz") as tf:
        for entry in plan["included_files"]:  # type: ignore[index]
            rel = str(entry["path"])
            tf.add(repo_root / rel, arcname=rel, recursive=False)
    digest = hashlib.sha256(out_path.read_bytes()).hexdigest()
    plan["output_archive"] = str(out_path)
    plan["archive_size_bytes"] = out_path.stat().st_size
    plan["archive_sha256"] = digest
    return plan


def main() -> int:
    ap = argparse.ArgumentParser(description="Empaquetador allowlist DentiScan V12 para EC2")
    ap.add_argument("--dry-run", action="store_true", help="Auditar allowlist sin escribir tar.gz")
    ap.add_argument("--include-models", action="store_true", help="Incluir 5 pesos oficiales verificados")
    ap.add_argument("--out", default="", help="Ruta de salida .tar.gz cuando no es dry-run")
    ap.add_argument("--json-out", default="", help="Opcional: guardar resumen JSON")
    args = ap.parse_args()

    if args.dry_run or not args.out:
        res = collect_bundle_entries(REPO_ROOT, include_models=args.include_models)
        res["mode"] = "DRY_RUN"
    else:
        res = build_tar_bundle(Path(args.out), REPO_ROOT, include_models=args.include_models)
        res["mode"] = "BUNDLE_WRITTEN"

    if args.json_out:
        out_j = Path(args.json_out)
        out_j.parent.mkdir(parents=True, exist_ok=True)
        out_j.write_text(json.dumps(res, indent=2, ensure_ascii=False), encoding="utf-8")

    printable = {k: v for k, v in res.items() if k != "included_files"}
    print(json.dumps(printable, indent=2, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
