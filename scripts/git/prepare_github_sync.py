"""DentiScan V14 — Planificador Reproducible de Publicacion GitHub y Auditoria Historica/Coautoria.

Actualizacion V14:
- Actualiza consulta en vivo via `gh api` (visibilidad y colaboradores `BruceACC`, `Anthony07LG`).
- Nunca altera visibilidad ni permisos de colaboradores; nunca ejecuta push/force-push/history-rewrite sin aprobacion.
- Prepara la secuencia reproducible en orden estricto: 1. monorepository- -> 2. backend -> 3. frontend,
  incorporando trailer `Co-authored-by: Anthony07LG <anthony07lg@gmail.com>` previa verificacion de metadato publico.
- Documenta los 3 Excel academicos, capturas con valor academico, saneamiento de los 54 archivos QA (aclarando 53+1=54)
  y el hallazgo historico puntual en `08726272:scripts/verify_e2e_db.py`.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import re
import subprocess
import sys
from pathlib import Path


REPO_ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(REPO_ROOT / "scripts"))
import sync_to_github_staging as staging_mod  # noqa: E402


STAGING_REPO = Path(r"C:\Project\DentiScan_Publicacion_Segura")


def _git(repo: Path, *args: str) -> str:
    try:
        return subprocess.check_output(
            ["git", "-C", str(repo), *args],
            text=True,
            stderr=subprocess.DEVNULL,
        ).strip()
    except Exception:
        return ""


def _gh_api_json(endpoint: str) -> object:
    try:
        raw = subprocess.check_output(["gh", "api", endpoint], text=True, stderr=subprocess.DEVNULL)
        return json.loads(raw)
    except Exception:
        return {"error": f"unreachable:{endpoint}"}


def _scan_commit_history(repo: Path) -> dict[str, object]:
    if not repo.exists():
        return {"exists": False}
    revs = [r for r in _git(repo, "rev-list", "HEAD").splitlines() if r]
    critical_hits: list[dict[str, str]] = []
    extended_hits: list[dict[str, object]] = []
    special_files: list[str] = []
    seen_blobs: set[str] = set()

    for rev in revs:
        ls_out = subprocess.check_output(["git", "-C", str(repo), "ls-tree", "-r", rev], text=True).splitlines()
        shas = []
        for ln in ls_out:
            meta, path = ln.split("\t", 1)
            sha = meta.split()[2]
            if path.lower().endswith((".xlsx", ".env", ".pem", ".key", ".kdbx", ".pt", ".pth", ".dcm")) or path in {
                "frontend/android/local.properties",
                "google-services.json",
                "firebase_options.dart",
            }:
                special_files.append(f"{rev[:8]}:{path}")
            if sha not in seen_blobs:
                seen_blobs.add(sha)
                shas.append((sha, path))

        if not shas:
            continue
        proc = subprocess.Popen(
            ["git", "-C", str(repo), "cat-file", "--batch"],
            stdin=subprocess.PIPE,
            stdout=subprocess.PIPE,
        )
        blob_out, _ = proc.communicate(("\n".join(s for s, _ in shas) + "\n").encode())
        pos = 0
        for _, path in shas:
            nl = blob_out.find(b"\n", pos)
            hdr = blob_out[pos:nl].decode()
            pos = nl + 1
            size = int(hdr.rsplit(" ", 1)[1])
            raw = blob_out[pos : pos + size]
            pos += size + 1
            if b"\x00" in raw[:2048] or path.lower().endswith((".xml", ".png", ".jpg", ".svg", ".lock", ".xlsx", ".md")):
                continue
            txt = raw.decode("utf-8", errors="ignore")
            for kind, pat in staging_mod.CRITICAL_SECRET_PATTERNS.items():
                if pat.search(txt):
                    critical_hits.append({"commit": rev[:8], "path": path, "kind": kind})
            for kind, pat in staging_mod.EXTENDED_CREDENTIAL_PATTERNS.items():
                if path == "backend/gateway/app/services/saga.py":
                    continue
                if pat.search(txt):
                    match = pat.search(txt)
                    snippet = match.group(0) if match else ""
                    extended_hits.append({
                        "commit": rev[:8],
                        "path": path,
                        "kind": kind,
                        "sha256_prefix": hashlib.sha256(snippet.encode("utf-8")).hexdigest()[:8],
                        "redacted_len": len(snippet),
                    })

    return {
        "exists": True,
        "commits_count": len(revs),
        "head": revs[0][:8] if revs else "",
        "unique_blobs_scanned": len(seen_blobs),
        "special_files_in_history": sorted(set(special_files)),
        "critical_secret_hits": critical_hits,
        "extended_credential_hits_count": len(extended_hits),
        "extended_credential_hits": extended_hits,
        "legacy_verify_e2e_db_note": (
            "Commit 08726272 en monorepository- (actualmente PRIVATE en API) aun contiene una URI "
            "PostgreSQL heredada en scripts/verify_e2e_db.py (sha256 prefix b4e5c722, distinta a .env.local/.env.test). "
            "No se reescribe historial automaticamente; requiere confirmacion humana de rotacion / autorizacion antes de volver publico."
        ),
    }


def build_sync_plan(repo_root: Path = REPO_ROOT, include_academic_excels: bool = False) -> dict[str, object]:
    local_head = _git(repo_root, "rev-parse", "HEAD")
    local_branch = _git(repo_root, "rev-parse", "--abbrev-ref", "HEAD")
    tracked_files = [ln for ln in _git(repo_root, "ls-files").splitlines() if ln]
    dirty_lines = [ln for ln in _git(repo_root, "status", "--porcelain").splitlines() if ln]

    dry_plan = staging_mod.plan_and_sync(repo_root, STAGING_REPO, apply=False, include_academic_excels=include_academic_excels)
    eligible_map, _ = staging_mod.iter_source_files(repo_root, include_academic_excels=include_academic_excels)

    backend_prefixes = (
        "backend/",
        "base_de_datos/",
        "deploy/aws/",
        "IA/DENTISCAN_AI_HANDOFF_LAPTOP_TO_PC_v1/inference/",
    )
    backend_files = sorted(
        rel for rel in eligible_map
        if rel.startswith(backend_prefixes) or rel in {".gitignore", ".gitattributes", ".dockerignore"}
    )
    frontend_files = sorted(rel for rel in eligible_map if rel.startswith("frontend/"))

    gh_repos = {}
    gh_collabs = {}
    for slug in ("dentiscan/monorepository-", "dentiscan/backend", "dentiscan/frontend"):
        info = _gh_api_json(f"repos/{slug}")
        if isinstance(info, dict):
            gh_repos[slug] = {
                "private": info.get("private"),
                "visibility": info.get("visibility"),
                "default_branch": info.get("default_branch"),
                "size_kb": info.get("size"),
                "pushed_at": info.get("pushed_at"),
            }
        cols = _gh_api_json(f"repos/{slug}/collaborators")
        if isinstance(cols, list):
            gh_collabs[slug] = [
                {"login": c.get("login"), "role": c.get("role_name"), "admin": c.get("permissions", {}).get("admin")}
                for c in cols
                if isinstance(c, dict)
            ]

    anthony_meta = _gh_api_json("users/Anthony07LG")
    staging_history_audit = _scan_commit_history(STAGING_REPO)

    coauthorship_policy = {
        "principal_author": "BruceACC",
        "coauthor": "Anthony07LG",
        "coauthor_public_profile": {
            "login": anthony_meta.get("login") if isinstance(anthony_meta, dict) else "Anthony07LG",
            "name": anthony_meta.get("name") if isinstance(anthony_meta, dict) else "Anthony Loarte",
            "public_email_in_gh_api": anthony_meta.get("email") if isinstance(anthony_meta, dict) else None,
        },
        "trailer": "Co-authored-by: Anthony07LG <anthony07lg@gmail.com>",
        "verification_note": (
            "gh api users/Anthony07LG retorna email=null como metadato publico. Se requiere confirmacion humana "
            "de que anthony07lg@gmail.com esta asociado a la cuenta GitHub Anthony07LG y autorizado para figurar "
            "como trailer publico en commits compartidos antes de ejecutar git push."
        ),
        "rewrite_existing_history": False,
    }

    commit_plan = [
        {
            "order": 1,
            "target_repo": "dentiscan/monorepository-",
            "action_sequence": [
                "1. Validar visibilidad PUBLIC configurada por responsable (actual API: PRIVATE)",
                "2. Decidir historia base 08726272 (mantener + commit saneado vs reset raiz autorizado por hallazgo verify_e2e_db.py)",
                "3. Commit seguridad/higiene + plataforma Alembic 0019 / S3 / uv / 5-IA + correcciones AWS V13/V14",
                "4. Incluir trailer Co-authored-by: Anthony07LG <anthony07lg@gmail.com> en trabajo conjunto",
                "5. Push sin --force a origin main tras autorizacion explicita",
            ],
            "suggested_commit_messages": [
                "chore(security): harden public gitignore, sanitize 54 QA test scripts, and audit staging",
                "feat(platform): consolidate Alembic 0019 promotion, S3 adapters, uv builds, and cloud 5-IA mode",
                "fix(aws): complete V14 EC2/IMDSv2/Auto-Teardown IAM ordering and verifiable CLI audit",
            ],
        },
        {
            "order": 2,
            "target_repo": "dentiscan/backend",
            "action_sequence": [
                "1. Confirmar visibilidad PUBLIC (actual API: PRIVATE, 0 KB vacio)",
                "2. Derivar subarbol aprobado desde monorepository- (`backend/`, `base_de_datos/`, `deploy/aws/`, `IA/.../inference/`, archivos raiz de higiene/licencias)",
                "3. Commit inicial limpio en rama main con Co-authored-by tras autorizacion explicita y push sin --force",
            ],
            "eligible_files_count": len(backend_files),
            "sample_paths": backend_files[:15],
        },
        {
            "order": 3,
            "target_repo": "dentiscan/frontend",
            "action_sequence": [
                "1. Confirmar visibilidad PUBLIC (actual API: PUBLIC, 0 KB vacio)",
                "2. Derivar subarbol aprobado `frontend/` desde monorepository- excluyendo google-services.json, firebase_options.dart, *.dcm, local.properties, key.properties y .apk",
                "3. Commit inicial limpio en rama main con Co-authored-by tras autorizacion explicita y push sin --force",
            ],
            "eligible_files_count": len(frontend_files),
            "sample_paths": frontend_files[:15],
        },
    ]

    return {
        "script_version": "prepare_github_sync_v4.0",
        "mode": "READY_FOR_PUSH_PENDING_HUMAN_APPROVAL",
        "git_push_executed": False,
        "github_public_visibility_audit": {
            "repos": gh_repos,
            "collaborators": gh_collabs,
            "agent_changed_visibility_or_permissions": False,
            "visibility_mismatch_alert": [
                slug for slug, st in gh_repos.items() if st.get("visibility") != "public"
            ],
        },
        "coauthorship_policy": coauthorship_policy,
        "local_monorepo": {
            "path": str(repo_root),
            "branch": local_branch,
            "head": local_head,
            "tracked_files_count": len(tracked_files),
            "working_tree_changes_count": len(dirty_lines),
        },
        "staging_repository": {
            "path": str(STAGING_REPO),
            "origin_remote": _git(STAGING_REPO, "remote", "get-url", "origin"),
            "head": _git(STAGING_REPO, "rev-parse", "HEAD"),
            "dry_run_summary": {k: v for k, v in dry_plan.items() if k not in {"to_remove_analysis", "to_add_sample", "to_update_sample", "excluded_sample"}},
            "to_remove_categories": {
                k: {"count": v["count"], "justification": v["justification"]}
                for k, v in dry_plan["to_remove_analysis"]["categories"].items()  # type: ignore[index]
            },
            "staging_history_audit": staging_history_audit,
        },
        "three_repo_distribution_plan": commit_plan,
        "recovery_instructions": {
            "firebase": "Copiar plantilla y ejecutar `flutterfire configure` + descargar `google-services.json` desde Firebase Console para `frontend/android/app/google-services.json` y `frontend/lib/firebase_options.dart`.",
            "checkpoints": "Obtener los 5 checkpoints oficiales desde la boveda/almacenamiento autorizado del responsable y validar hashes con `bash deploy/aws/scripts/transfer_and_verify_models.sh --verify-local-only` antes de inferencia.",
        },
    }


def main() -> int:
    ap = argparse.ArgumentParser(description="Planificador V14 GitHub DentiScan")
    ap.add_argument("--include-academic-excels", action="store_true")
    ap.add_argument("--json-out", default="")
    args = ap.parse_args()

    plan = build_sync_plan(REPO_ROOT, include_academic_excels=bool(args.include_academic_excels))
    text = json.dumps(plan, indent=2, ensure_ascii=False)
    if args.json_out:
        out = Path(args.json_out)
        out.parent.mkdir(parents=True, exist_ok=True)
        out.write_text(text + "\n", encoding="utf-8")
    print(text)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
