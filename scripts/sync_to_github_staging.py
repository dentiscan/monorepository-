"""DentiScan v4.0 — Sincronizacion Segura hacia Staging GitHub (`DentiScan_Publicacion_Segura`).

Actualizacion V14:
- Conserva `README.md` y el historial `08726272` del monorepositorio remoto (sin push ni rewrite automatico).
- Refuerza bloqueo para repositorios PUBLICOS excluyendo:
  * Claves/tokens AWS (`AKIA`, `ASIA`, `AWS_SESSION_TOKEN`, `AWS_SECRET_ACCESS_KEY`)
  * Firebase configs locales (`google-services.json`, `firebase_options.dart`, service accounts)
  * Imagenes clinicas/DICOM (`*.dcm`, `*.dicom`, `*.nii`, `*.nii.gz`), datasets y checkpoints (`*.pt`, `*.pth`, `*.onnx`)
  * Secretos `.env` reales, certificados/llaves (`*.pem`, `*.key`, `*.kdbx`), backups, DBs, Excel QA, caches y volcados XML UI
- Amplia deteccion de credenciales a claves con comillas (`"password":`, `'password':`), `jwt_secret`, `secret_key`,
  URIs DB con credenciales literales y tokens JWT embebidos (`eyJ...`).
- Permite eximir explicitamente los 3 archivos Excel academicos revisados (`--include-academic-excels`), manteniendo
  siempre bloqueado `CUENTAS_QA_DENTISCAN.xlsx` y cualquier otro `.xlsx`.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import re
import shutil
import subprocess
import tempfile
import zipfile
from pathlib import Path


SOURCE_REPO = Path(r"C:\Project\Proyecto_de_tesis_TP1")
DEFAULT_STAGING_REPO = Path(r"C:\Project\DentiScan_Publicacion_Segura")

EXCLUDED_TOP_DIRS = {
    ".git",
    ".venv",
    ".pytest_cache",
    ".mypy_cache",
    ".ruff_cache",
    ".dart_tool",
    ".dentiscan_state",
    ".agents",
    ".gemini",
    ".idea",
    "build",
    "node_modules",
    "DentiScan_Secure",
    "entregables_auditoria",
    "evidence",
    "DIENTE 3D",
    "DOCUMENTACION",
    "COMPARACION AI",
    "Logo aplicativo",
    "scratch",
    "media",
    "backups",
    "logs",
}

EXCLUDED_PREFIXES = (
    "deploy/aws/state/",
    "deploy/aws/seed/sample_images/",
    "IA/DENTISCAN_AI_HANDOFF_LAPTOP_TO_PC_v1/models/",
    "docs/entrega/",
    "docs/evidencias",
    "docs/screenshots",
    "docs/checkpoints/",
    "docs/qa_evidence",
    "docs/qa/visual/",
    "docs/REPORTE pdf CLINICO/",
    "docs/Nueva carpeta/",
    "docs/Reporte_Radiografico_",
    "docs/DentiScan_Comprobante_",
    "docs/CURRENT_USER_PROMPT_",
    "docs/INSTRUCCION_UNICA_",
    "docs/DICTAMEN_AUDITORIA_",
    "frontend/build/",
    "frontend/.dart_tool/",
    "frontend/ios/Flutter/ephemeral/",
    "backend/ai_service/media/",
    "backend/ai_service/qa_experimental_crops/",
    "backend/gateway/app/data/",
    "backend/gateway/media/",
)

EXCLUDED_SUBDIRS_ANYWHERE = {
    ".git",
    ".venv",
    ".idea",
    "__pycache__",
    ".pytest_cache",
    ".dart_tool",
    "node_modules",
    "backups",
    "logs",
    "media",
    ".gradle",
    "ephemeral",
}

EXCLUDED_EXACT_NAMES = {
    ".env",
    ".env.cloud",
    ".env.local",
    ".env.prod",
    ".env.production",
    ".flutter-plugins-dependencies",
    "local.properties",
    "key.properties",
    "google-services.json",
    "firebase_options.dart",
    "docker-compose.override.yml",
    "current_dump.xml",
    "dump.xml",
    "btn.xml",
    "window_dump.xml",
    "devtools_options.yaml",
    "frontend.iml",
    "frontend_android.iml",
    "GeneratedPluginRegistrant.java",
    "GeneratedPluginRegistrant.h",
    "GeneratedPluginRegistrant.m",
    "Generated.xcconfig",
    "flutter_export_environment.sh",
    "gradle-wrapper.jar",
    "gradlew",
    "gradlew.bat",
    "last_prompt.txt",
    "render_tree_now.txt",
    "run_validation_flow.py",
    "test_credencial.pdf",
}

ACADEMIC_APPROVED_XLSX = {
    "docs/gestion_proyecto/TP202620055_Plan_de_Trabajo_v1.0.xlsx",
    "docs/historias_usuario/TP202620055_Historias_de_Usuario_y_Criterios_de_Aceptacion_v1.0.xlsx",
    "docs/historias_usuario/TP202620055_Product_Backlog_v1.0.xlsx",
}

EXCLUDED_SUFFIXES = (
    ".pt",
    ".pth",
    ".onnx",
    ".safetensors",
    ".dcm",
    ".dicom",
    ".nii",
    ".nii.gz",
    ".zip",
    ".rar",
    ".7z",
    ".tar",
    ".gz",
    ".apk",
    ".aab",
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
    ".xls",
    ".pyc",
    ".pyo",
    ".db",
    ".sqlite",
    ".sqlite3",
    ".dump",
    ".bak",
    ".log",
)

TEMP_FILE_PREFIXES = ("scratch_", "verified_", "debug_", "tmp_")

PRESERVE_IN_STAGING = {"README.md"}

CRITICAL_SECRET_PATTERNS = {
    "private_key": re.compile(r"-----BEGIN (?:RSA |EC |OPENSSH |DSA |PGP )?PRIVATE KEY-----"),
    "firebase_service_account": re.compile(r'"type"\s*:\s*"service_account"'),
    "aws_access_key_akia": re.compile(r"AKIA[0-9A-Z]{16}"),
    "aws_temp_sts_key_asia": re.compile(r"ASIA[0-9A-Z]{16}"),
    "aws_session_token": re.compile(r"(?:AWS_SESSION_TOKEN|aws_session_token)\s*[:=]\s*['\"]?(?!REPLACE_|CHANGE|\$)[A-Za-z0-9/+=]{24,}"),
    "aws_secret_access_key": re.compile(r"AWS_SECRET_ACCESS_KEY\s*[:=]\s*['\"]?(?!REPLACE_|CHANGE|\$)[A-Za-z0-9/+=]{30,}"),
    "github_token": re.compile(r"(?:ghp|gho|ghu|ghs)_[A-Za-z0-9]{30,}|github_pat_[A-Za-z0-9_]{20,}"),
    "google_firebase_api_key": re.compile(r"AIza[0-9A-Za-z_-]{35}"),
}

EXTENDED_CREDENTIAL_PATTERNS = {
    "jwt_token": re.compile(r"eyJ[A-Za-z0-9_-]{15,}\.[A-Za-z0-9_-]{15,}\.[A-Za-z0-9_-]{10,}"),
    "db_uri_with_creds": re.compile(r"postgres(?:ql)?(?:\+psycopg2)?://(?!\{)[^\s:@/${}`'\"]+:[^\s@${}`'\"]{3,}@[^\s/'\"]+"),
    "password_or_secret_literal": re.compile(
        r"""(?i)['"]?(?:old_|new_|test_|admin_|db_)?(?:password|passwd|secret_key|jwt_secret|internal_service_secret|webhook_secret|culqi_secret_key|mercadopago_access_token)['"]?\s*[:=]\s*['"](?!REPLACE_|CHANGE|dummy|placeholder|\$|{|<|\[REDACTED\]|mock_|invalid_probe)[^'"]{6,}['"]"""
    ),
}

FORBIDDEN_STAGING_EXTENSIONS = {
    ".pt", ".pth", ".onnx", ".safetensors", ".dcm", ".dicom", ".nii",
    ".zip", ".rar", ".apk", ".aab", ".pem", ".key", ".pfx", ".p12",
    ".jks", ".keystore", ".kdbx", ".dpapi", ".enc", ".xlsx",
}


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as fh:
        for chunk in iter(lambda: fh.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest()


def is_excluded(rel_posix: str, *, include_academic_excels: bool = False) -> tuple[bool, str]:
    parts = rel_posix.split("/")
    top = parts[0]
    base = parts[-1]
    lower = rel_posix.lower()

    if include_academic_excels and rel_posix in ACADEMIC_APPROVED_XLSX:
        return False, "approved_academic_xlsx"
    if top in EXCLUDED_TOP_DIRS:
        return True, f"top_dir:{top}"
    if any(p in EXCLUDED_SUBDIRS_ANYWHERE for p in parts[:-1]):
        return True, "nested_excluded_dir"
    for pref in EXCLUDED_PREFIXES:
        if rel_posix.startswith(pref):
            return True, f"prefix:{pref}"
    if base in EXCLUDED_EXACT_NAMES:
        return True, f"exact_name:{base}"
    if base.startswith(".env.") and not base.endswith(".example"):
        return True, f"env_non_example:{base}"
    if "/" not in rel_posix and base.startswith(TEMP_FILE_PREFIXES):
        return True, f"root_temp:{base}"
    if "/" not in rel_posix and lower.endswith((".png", ".jpg", ".jpeg", ".mp4", ".xml")):
        return True, f"root_capture:{base}"
    if lower.endswith(EXCLUDED_SUFFIXES):
        return True, f"suffix:{Path(base).suffix}"
    return False, "ok"


def iter_source_files(
    source_root: Path,
    *,
    include_academic_excels: bool = False,
) -> tuple[dict[str, Path], list[dict[str, str]]]:
    eligible: dict[str, Path] = {}
    excluded: list[dict[str, str]] = []
    for root, dirs, files in os.walk(source_root):
        rel_dir = Path(root).relative_to(source_root).as_posix()
        pruned_dirs = []
        for d in sorted(dirs):
            cand_rel = d if rel_dir == "." else f"{rel_dir}/{d}"
            bad, reason = is_excluded(f"{cand_rel}/dummy.txt", include_academic_excels=include_academic_excels)
            if bad:
                excluded.append({"path": f"{cand_rel}/", "reason": reason})
            else:
                pruned_dirs.append(d)
        dirs[:] = pruned_dirs
        for fname in sorted(files):
            rel = fname if rel_dir == "." else f"{rel_dir}/{fname}"
            bad, reason = is_excluded(rel, include_academic_excels=include_academic_excels)
            if bad:
                excluded.append({"path": rel, "reason": reason})
            else:
                eligible[rel] = Path(root) / fname
    return eligible, excluded


def iter_staging_files(staging_root: Path) -> dict[str, Path]:
    existing: dict[str, Path] = {}
    if not staging_root.exists():
        return existing
    for root, dirs, files in os.walk(staging_root):
        dirs[:] = [d for d in sorted(dirs) if d != ".git"]
        rel_dir = Path(root).relative_to(staging_root).as_posix()
        for fname in sorted(files):
            rel = fname if rel_dir == "." else f"{rel_dir}/{fname}"
            existing[rel] = Path(root) / fname
    return existing


def _is_test_path(rel: str) -> bool:
    return rel.startswith("tests/") or "/tests/" in f"/{rel}" or Path(rel).name.startswith(("test_", "verify_"))


def _load_local_env_secrets() -> list[tuple[str, str]]:
    secrets_list: list[tuple[str, str]] = []
    for ef in (SOURCE_REPO / ".env.local", SOURCE_REPO / ".env.test"):
        if not ef.is_file():
            continue
        for ln in ef.read_text(encoding="utf-8", errors="ignore").splitlines():
            if "=" in ln and not ln.strip().startswith("#"):
                k, v = ln.split("=", 1)
                ks = k.strip()
                vs = v.strip().strip('"').strip("'")
                if (
                    any(w in ks.upper() for w in ("PASS", "SECRET", "KEY", "TOKEN"))
                    and len(vs) >= 8
                    and not any(tok in vs.lower() for tok in ("placeholder", "sample", "replace_with", "dummy"))
                ):
                    secrets_list.append((f"{ef.name}:{ks}", vs))
    return secrets_list


def audit_file_map(
    file_map: dict[str, Path],
    *,
    include_academic_excels: bool = False,
) -> dict[str, object]:
    critical_hits: list[dict[str, str]] = []
    non_test_extended_hits: list[dict[str, str]] = []
    qa_test_review_files: dict[str, list[str]] = {}
    binary_violations: list[str] = []
    local_secrets = _load_local_env_secrets()

    for rel, path in sorted(file_map.items()):
        lower = rel.lower()
        is_approved_academic = include_academic_excels and rel in ACADEMIC_APPROVED_XLSX
        if (
            (path.suffix.lower() in FORBIDDEN_STAGING_EXTENSIONS and not is_approved_academic)
            or lower.endswith(".nii.gz")
            or (path.name.startswith(".env") and not path.name.endswith(".example"))
            or path.name in {"google-services.json", "firebase_options.dart", "local.properties", "key.properties"}
        ):
            binary_violations.append(rel)
        if lower.endswith(".md"):
            continue
        try:
            text = path.read_text(encoding="utf-8")
        except (UnicodeDecodeError, OSError):
            continue

        if not rel.endswith(".example"):
            for label, sec_val in local_secrets:
                if sec_val in text:
                    critical_hits.append({"path": rel, "kind": f"live_env_secret:{label}"})

        for kind, pat in CRITICAL_SECRET_PATTERNS.items():
            if pat.search(text):
                critical_hits.append({"path": rel, "kind": kind})

        is_test = _is_test_path(rel)
        for kind, pat in EXTENDED_CREDENTIAL_PATTERNS.items():
            if pat.search(text):
                if is_test:
                    qa_test_review_files.setdefault(rel, []).append(kind)
                else:
                    non_test_extended_hits.append({"path": rel, "kind": kind})

    clean = not critical_hits and not non_test_extended_hits and not binary_violations
    return {
        "audited_files": len(file_map),
        "critical_secret_hits": critical_hits,
        "non_test_credential_hits": non_test_extended_hits,
        "binary_or_clinical_violations": binary_violations,
        "qa_test_hardcoded_local_uris_or_passwords_count": len(qa_test_review_files),
        "qa_test_hardcoded_local_uris_or_passwords_files": qa_test_review_files,
        "clean": clean,
    }


def audit_directory(root_dir: Path, *, include_academic_excels: bool = False) -> dict[str, object]:
    return audit_file_map(iter_staging_files(root_dir), include_academic_excels=include_academic_excels)


def categorize_removals(to_remove: list[str]) -> dict[str, object]:
    categories = {
        "docs_screenshots_png": {
            "justification": "Capturas PNG de sesiones QA/UI (binarios pesados innecesarios en repositorio de codigo fuente publico).",
            "files": [],
        },
        "docs_checkpoints_and_agent_logs": {
            "justification": "Bitacoras intermedias de checkpoints/handoff historico de sesion.",
            "files": [],
        },
        "flutter_build_and_dart_tool_caches": {
            "justification": "Caches compilados locales (.dart_tool, build/, unit_test_assets) regenerables con flutter pub get / build.",
            "files": [],
        },
        "local_machine_paths_and_plugin_manifests": {
            "justification": "Contienen rutas locales del equipo (frontend/android/local.properties) o artefactos autogenerados de entorno.",
            "files": [],
        },
        "python_pytest_and_pycache": {
            "justification": "Caches efimeros .pytest_cache y bytecode Python __pycache__.",
            "files": [],
        },
        "academic_xlsx_spreadsheets_for_review": {
            "justification": "Bloqueados por regla general *.xlsx (protege CUENTAS_QA_DENTISCAN.xlsx). Estos 3 archivos academicos (Plan de Trabajo, Historias, Product Backlog) pueden mantenerse en repo publico solo si el responsable los exime explicitamente tras revisar que no contienen datos personales.",
            "files": [],
        },
    }
    for rel in to_remove:
        if rel.startswith("docs/screenshots"):
            categories["docs_screenshots_png"]["files"].append(rel)  # type: ignore[union-attr]
        elif rel.startswith(("docs/checkpoints/", "docs/agent/")):
            categories["docs_checkpoints_and_agent_logs"]["files"].append(rel)  # type: ignore[union-attr]
        elif rel.startswith(("frontend/.dart_tool/", "frontend/build/")):
            categories["flutter_build_and_dart_tool_caches"]["files"].append(rel)  # type: ignore[union-attr]
        elif rel in {"frontend/android/local.properties", "frontend/.flutter-plugins-dependencies"}:
            categories["local_machine_paths_and_plugin_manifests"]["files"].append(rel)  # type: ignore[union-attr]
        elif rel.startswith((".pytest_cache/", "tests/__pycache__/")):
            categories["python_pytest_and_pycache"]["files"].append(rel)  # type: ignore[union-attr]
        elif rel.endswith(".xlsx"):
            categories["academic_xlsx_spreadsheets_for_review"]["files"].append(rel)  # type: ignore[union-attr]
        else:
            categories.setdefault("other", {"justification": "Excluido por regla V13", "files": []})["files"].append(rel)  # type: ignore[union-attr]

    summary = {k: {"count": len(v["files"]), "justification": v["justification"], "sample": v["files"][:10]} for k, v in categories.items()}
    return {
        "total_to_remove": len(to_remove),
        "categories": summary,
        "all_files": to_remove,
    }


def sanitize_academic_xlsx(src_path: Path, dst_path: Path) -> dict[str, object]:
    """Crea copia publica de Excel academico eliminando solo metadatos personales en docProps.
    Preserva 100% de hojas, formulas, estilos, cadenas compartidas y estructura XML.
    """
    removed_tags: list[str] = []
    dst_path.parent.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(src_path, "r") as zin, zipfile.ZipFile(
        dst_path, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=6
    ) as zout:
        for info in zin.infolist():
            if info.filename == "docProps/custom.xml":
                removed_tags.append("docProps/custom.xml")
                continue
            data = zin.read(info.filename)
            if info.filename == "docProps/core.xml":
                txt = data.decode("utf-8", errors="replace")
                for tag in ("dc:creator", "cp:lastModifiedBy", "dc:lastPrinted", "dc:description", "cp:keywords"):
                    new_txt, n = re.subn(rf"<{tag}([^>]*)>.*?</{tag}>", rf"<{tag}\1></{tag}>", txt, flags=re.S)
                    if n and new_txt != txt:
                        removed_tags.append(f"core:{tag}")
                    txt = new_txt
                data = txt.encode("utf-8")
            elif info.filename == "docProps/app.xml":
                txt = data.decode("utf-8", errors="replace")
                for tag in ("Manager", "Company", "HyperlinkBase"):
                    new_txt, n = re.subn(rf"<{tag}([^>]*)>.*?</{tag}>", rf"<{tag}\1></{tag}>", txt, flags=re.S)
                    if n and new_txt != txt:
                        removed_tags.append(f"app:{tag}")
                    txt = new_txt
                data = txt.encode("utf-8")
            zout.writestr(info, data)
    return {
        "source_sha256": sha256_file(src_path),
        "sanitized_sha256": sha256_file(dst_path),
        "cleared_metadata_fields": sorted(set(removed_tags)),
    }


def plan_and_sync(
    source_root: Path = SOURCE_REPO,
    staging_root: Path = DEFAULT_STAGING_REPO,
    *,
    apply: bool = False,
    include_academic_excels: bool = False,
) -> dict[str, object]:
    eligible, excluded = iter_source_files(source_root, include_academic_excels=include_academic_excels)
    existing = iter_staging_files(staging_root)

    to_add: list[str] = []
    to_update: list[str] = []
    identical: list[str] = []
    to_remove: list[str] = []
    preserved: list[str] = []
    academic_sanitization: dict[str, object] = {}

    with tempfile.TemporaryDirectory(prefix="dsv15_xlsx_san_") as tmp_dir:
        tmp_path = Path(tmp_dir)
        effective_src: dict[str, Path] = {}
        for rel, src_path in eligible.items():
            if include_academic_excels and rel in ACADEMIC_APPROVED_XLSX:
                san_file = tmp_path / rel
                meta = sanitize_academic_xlsx(src_path, san_file)
                academic_sanitization[rel] = meta
                effective_src[rel] = san_file
            else:
                effective_src[rel] = src_path

        for rel, src_path in effective_src.items():
            if rel not in existing:
                to_add.append(rel)
            elif sha256_file(src_path) != sha256_file(existing[rel]):
                to_update.append(rel)
            else:
                identical.append(rel)

        for rel in sorted(existing):
            if rel not in effective_src:
                if rel in PRESERVE_IN_STAGING:
                    preserved.append(rel)
                else:
                    to_remove.append(rel)

        if apply:
            for rel in to_add + to_update:
                dst = staging_root / rel
                dst.parent.mkdir(parents=True, exist_ok=True)
                shutil.copy2(effective_src[rel], dst)
            for rel in to_remove:
                target = staging_root / rel
                if target.exists():
                    target.unlink()

    staging_audit = audit_directory(staging_root, include_academic_excels=include_academic_excels)
    projected_audit = audit_file_map(eligible, include_academic_excels=include_academic_excels)

    return {
        "script_version": "sync_to_github_staging_v5.0",
        "mode": "APPLY_LOCAL_STAGING_ONLY" if apply else "DRY_RUN",
        "git_push_executed": False,
        "include_academic_excels": include_academic_excels,
        "academic_xlsx_sanitization": academic_sanitization,
        "source_repo": str(source_root),
        "staging_repo": str(staging_root),
        "eligible_count": len(eligible),
        "excluded_count": len(excluded),
        "identical_count": len(identical),
        "to_add_count": len(to_add),
        "to_update_count": len(to_update),
        "to_remove_count": len(to_remove),
        "preserved_in_staging": preserved,
        "to_remove_analysis": categorize_removals(to_remove),
        "to_add_sample": to_add[:30],
        "to_update_sample": to_update[:30],
        "excluded_sample": excluded[:30],
        "projected_audit": projected_audit,
        "existing_staging_audit": staging_audit,
    }


def main() -> int:
    ap = argparse.ArgumentParser(description="DentiScan v4.0 GitHub staging sync")
    ap.add_argument("--source", default=str(SOURCE_REPO))
    ap.add_argument("--staging", default=str(DEFAULT_STAGING_REPO))
    ap.add_argument("--dry-run", action="store_true", help="Solo inspeccion (por defecto)")
    ap.add_argument("--apply", action="store_true", help="Escribir cambios en staging local (sin git push)")
    ap.add_argument("--include-academic-excels", action="store_true", help="Eximir los 3 Excel academicos aprobados")
    ap.add_argument("--json-out", default="")
    args = ap.parse_args()

    res = plan_and_sync(
        Path(args.source),
        Path(args.staging),
        apply=bool(args.apply and not args.dry_run),
        include_academic_excels=bool(args.include_academic_excels),
    )
    text = json.dumps(res, indent=2, ensure_ascii=False)
    if args.json_out:
        out = Path(args.json_out)
        out.parent.mkdir(parents=True, exist_ok=True)
        out.write_text(text + "\n", encoding="utf-8")
    printable = {k: v for k, v in res.items() if k != "to_remove_analysis"}
    printable["to_remove_summary"] = {
        k: {"count": v["count"], "justification": v["justification"]}
        for k, v in res["to_remove_analysis"]["categories"].items()  # type: ignore[index]
    }
    print(json.dumps(printable, indent=2, ensure_ascii=False))
    target_audit = res["existing_staging_audit"] if args.apply and not args.dry_run else res["projected_audit"]
    if not target_audit["clean"]:  # type: ignore[index]
        return 3
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
