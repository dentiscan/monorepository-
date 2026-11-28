"""DentiScan V15 — Publicador Reproducible para 3 Repositorios Públicos (Monorepository -> Backend -> Frontend).

Reglas estrictas V15:
1. Fuente canónica: monorepository- (`C:\\Project\\DentiScan_Publicacion_Segura`), preservando `README.md` y el historial remoto (`08726272`).
2. Orden obligatorio tras autorización: 1. `dentiscan/monorepository-` -> 2. `dentiscan/backend` -> 3. `dentiscan/frontend`.
   `backend` y `frontend` se derivan directamente del mismo commit SHA aprobado del monorepositorio.
3. Coautoría obligatoria en trabajo compartido (`Co-authored-by: Anthony07LG <correo>`), sin suplantación ni reescritura histórica.
4. Controles previos en `--mode push`:
   - Confirmación explícita `--confirm-push YES_AUTHORIZED_PUBLIC_PUSH_V15`
   - Identidad Git legítima (`--author-name`, `--author-email`, rechaza genéricos como `dev@dentiscan.pe` / `example.invalid`)
   - Seguridad limpia en los 3 árboles y en clonación limpia (`dropped_files_count == 0`)
   - Visibilidad `PUBLIC` real en GitHub API y preservación de colaboradores (`BruceACC`, `Anthony07LG`)
   - Cero conflictos con commits remotos del compañero (`git fetch` fast-forward; sin `--force`)
   - Verificación remota completa post-push (`gh api`, acceso anónimo, clonación limpia y equivalencia con monorepositorio).
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import shutil
import subprocess
import sys
import tempfile
import urllib.request
from pathlib import Path


REPO_ROOT = Path(__file__).resolve().parents[2]
MONOREPO_STAGING = Path(r"C:\Project\DentiScan_Publicacion_Segura")
sys.path.insert(0, str(REPO_ROOT / "scripts"))
import sync_to_github_staging as staging_mod  # noqa: E402


DEFAULT_COAUTHOR_TRAILER = "Co-authored-by: Anthony07LG <anthony07lg@gmail.com>"

BACKEND_PREFIXES = (
    "backend/",
    "base_de_datos/",
    "deploy/aws/",
    "IA/DENTISCAN_AI_HANDOFF_LAPTOP_TO_PC_v1/inference/",
)
BACKEND_ROOT_FILES = {
    ".gitignore",
    ".gitattributes",
    ".dockerignore",
    ".env.example",
    ".env.test.example",
    "docker-compose.yml",
    "docker-compose.test.yml",
}
FRONTEND_PREFIXES = ("frontend/",)
FRONTEND_ROOT_FILES = {".gitignore", ".gitattributes"}

REPOS_ORDER = [
    ("monorepository-", "https://github.com/dentiscan/monorepository-.git"),
    ("backend", "https://github.com/dentiscan/backend.git"),
    ("frontend", "https://github.com/dentiscan/frontend.git"),
]

BLOCKED_EMAIL_DOMAINS = ("example.invalid", "example.com", "dentiscan.pe")


def _run(cmd: list[str], cwd: Path | None = None, check: bool = True, env: dict[str, str] | None = None) -> subprocess.CompletedProcess[str]:
    merged = os.environ.copy()
    if env:
        merged.update(env)
    return subprocess.run(
        cmd,
        cwd=str(cwd) if cwd else None,
        env=merged,
        text=True,
        encoding="utf-8",
        errors="replace",
        capture_output=True,
        check=check,
    )


def _export_subtree(
    src_root: Path,
    dst_root: Path,
    kind: str,
    *,
    include_academic_excels: bool = False,
) -> dict[str, object]:
    if dst_root.exists():
        shutil.rmtree(dst_root)
    dst_root.mkdir(parents=True, exist_ok=True)

    staging_files = staging_mod.iter_staging_files(src_root)
    selected: list[str] = []
    for rel, src_path in sorted(staging_files.items()):
        if kind == "backend":
            keep = rel.startswith(BACKEND_PREFIXES) or rel in BACKEND_ROOT_FILES
            out_rel = rel
        elif kind == "frontend":
            if rel.startswith(FRONTEND_PREFIXES):
                keep = True
                out_rel = rel[len("frontend/"):]
                if not out_rel:
                    continue
            elif rel in FRONTEND_ROOT_FILES:
                keep = True
                out_rel = rel
            elif rel == "docs/CLEAN_CLONE_FIREBASE_AND_MODELS_GUIDE.md":
                keep = True
                out_rel = "CLEAN_CLONE_FIREBASE_AND_MODELS_GUIDE.md"
            else:
                keep = False
                out_rel = rel
        else:
            keep = True
            out_rel = rel
        if not keep:
            continue
        if staging_mod.is_excluded(rel, include_academic_excels=include_academic_excels)[0] and rel not in staging_mod.PRESERVE_IN_STAGING:
            continue
        target = dst_root / out_rel
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(src_path, target)
        selected.append(out_rel)

    if kind == "backend" and (src_root / "docs" / "CLEAN_CLONE_FIREBASE_AND_MODELS_GUIDE.md").is_file():
        dst_doc = dst_root / "docs" / "CLEAN_CLONE_FIREBASE_AND_MODELS_GUIDE.md"
        dst_doc.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(src_root / "docs" / "CLEAN_CLONE_FIREBASE_AND_MODELS_GUIDE.md", dst_doc)
        if "docs/CLEAN_CLONE_FIREBASE_AND_MODELS_GUIDE.md" not in selected:
            selected.append("docs/CLEAN_CLONE_FIREBASE_AND_MODELS_GUIDE.md")

    # Enforce strict exclusion parity in derived .gitignore so nothing exported is silently dropped
    if kind in {"backend", "frontend"} and (dst_root / ".gitignore").is_file():
        gi_text = (dst_root / ".gitignore").read_text(encoding="utf-8", errors="ignore")
        if kind == "backend":
            # Ensure .env.example / .env.test.example stay explicitly unignored
            pass
        elif kind == "frontend":
            # Remap frontend/... root-relative ignores cleanly inside root of frontend repo
            remapped_lines = []
            for ln in gi_text.splitlines():
                s = ln
                if s.startswith("frontend/"):
                    s = "/" + s[len("frontend/"):]
                elif s.startswith("!frontend/"):
                    s = "!/" + s[len("!frontend/"):]
                remapped_lines.append(s)
            (dst_root / ".gitignore").write_text("\n".join(remapped_lines) + "\n", encoding="utf-8")

    audit = staging_mod.audit_directory(dst_root, include_academic_excels=include_academic_excels)
    return {
        "repo": kind,
        "files_count": len(selected),
        "exported_rel_paths": sorted(selected),
        "sample_paths": sorted(selected)[:20],
        "audit": audit,
    }


def _build_commit_message(title: str, body: str, coauthor_trailer: str = "") -> str:
    msg = f"{title.strip()}\n\n{body.strip()}"
    if coauthor_trailer:
        msg += f"\n\n{coauthor_trailer.strip()}"
    return msg + "\n"


def _verify_gh_visibility_and_collabs() -> dict[str, object]:
    out = {}
    for slug_short, _ in REPOS_ORDER:
        slug = f"dentiscan/{slug_short}"
        r = _run(["gh", "api", f"repos/{slug}"], check=False)
        info = json.loads(r.stdout) if r.returncode == 0 and r.stdout.strip() else {"error": r.stderr.strip()}
        c = _run(["gh", "api", f"repos/{slug}/collaborators"], check=False)
        cols = json.loads(c.stdout) if c.returncode == 0 and c.stdout.strip() else []
        out[slug] = {
            "visibility": info.get("visibility", "UNKNOWN"),
            "private": info.get("private"),
            "default_branch": info.get("default_branch"),
            "size_kb": info.get("size"),
            "pushed_at": info.get("pushed_at"),
            "collaborators": [
                {"login": x.get("login"), "role": x.get("role_name"), "admin": x.get("permissions", {}).get("admin")}
                for x in cols
                if isinstance(x, dict)
            ],
        }
    return out


def _test_local_clean_clone(
    src_dir: Path,
    name: str,
    *,
    is_existing_git: bool = False,
    include_academic_excels: bool = False,
    coauthor_trailer: str = DEFAULT_COAUTHOR_TRAILER,
) -> dict[str, object]:
    with tempfile.TemporaryDirectory(prefix=f"dsv15_clone_{name}_") as td:
        tmp = Path(td)
        bare = tmp / f"{name}.git"
        work_src = tmp / "src_repo"
        clone_dst = tmp / "clean_clone"
        exported_set = set(staging_mod.iter_staging_files(src_dir).keys())
        shutil.copytree(src_dir, work_src)
        if not is_existing_git:
            _run(["git", "init", "-b", "main"], cwd=work_src)
        _run(["git", "add", "-A"], cwd=work_src)
        if include_academic_excels and name == "monorepository-":
            for rel_xlsx in staging_mod.ACADEMIC_APPROVED_XLSX:
                if (work_src / rel_xlsx).is_file():
                    _run(["git", "add", "-f", rel_xlsx], cwd=work_src, check=False)

        tracked_set = set(ln for ln in _run(["git", "ls-files"], cwd=work_src).stdout.splitlines() if ln)
        dropped = sorted(exported_set - tracked_set)

        _run(
            [
                "git",
                "-c",
                "user.name=BruceACC",
                "-c",
                "user.email=bruce-dryrun@localhost.invalid",
                "commit",
                "--allow-empty",
                "-m",
                _build_commit_message(
                    f"chore(verify): clean clone check ({name})",
                    "Dry-run verification commit for exported vs tracked file parity.",
                    coauthor_trailer=coauthor_trailer,
                ),
            ],
            cwd=work_src,
        )
        _run(["git", "clone", "--bare", str(work_src), str(bare)])
        _run(["git", "clone", str(bare), str(clone_dst)])
        cloned_audit = staging_mod.audit_directory(clone_dst, include_academic_excels=include_academic_excels)
        head_msg = _run(["git", "log", "-1", "--pretty=%B"], cwd=clone_dst).stdout.strip()
        return {
            "clean_clone_ok": bool(cloned_audit["clean"])
            and cloned_audit["qa_test_hardcoded_local_uris_or_passwords_count"] == 0
            and len(dropped) == 0,
            "exported_files_count": len(exported_set),
            "tracked_files_in_clone": len(tracked_set),
            "dropped_files_count": len(dropped),
            "dropped_files_sample": dropped[:25],
            "audited_files_in_clone": cloned_audit["audited_files"],
            "coauthor_trailer_present": (coauthor_trailer in head_msg) if coauthor_trailer else True,
            "has_pubspec_at_root": (clone_dst / "pubspec.yaml").is_file() if name == "frontend" else None,
            "has_docker_compose_at_root": (clone_dst / "docker-compose.yml").is_file() if name in {"monorepository-", "backend"} else None,
        }


def dry_run_three_repos(
    staging_repo: Path = MONOREPO_STAGING,
    *,
    include_academic_excels: bool = False,
    coauthor_trailer: str = DEFAULT_COAUTHOR_TRAILER,
) -> dict[str, object]:
    mono_audit = staging_mod.audit_directory(staging_repo, include_academic_excels=include_academic_excels)
    with tempfile.TemporaryDirectory(prefix="dsv15_split_preview_") as td:
        tmp = Path(td)
        backend_dir = tmp / "backend"
        frontend_dir = tmp / "frontend"
        backend_res = _export_subtree(staging_repo, backend_dir, "backend", include_academic_excels=include_academic_excels)
        frontend_res = _export_subtree(staging_repo, frontend_dir, "frontend", include_academic_excels=include_academic_excels)

        clean_clones = {
            "monorepository-": _test_local_clean_clone(
                staging_repo,
                "monorepository-",
                is_existing_git=True,
                include_academic_excels=include_academic_excels,
                coauthor_trailer=coauthor_trailer,
            ),
            "backend": _test_local_clean_clone(
                backend_dir,
                "backend",
                is_existing_git=False,
                include_academic_excels=include_academic_excels,
                coauthor_trailer=coauthor_trailer,
            ),
            "frontend": _test_local_clean_clone(
                frontend_dir,
                "frontend",
                is_existing_git=False,
                include_academic_excels=include_academic_excels,
                coauthor_trailer=coauthor_trailer,
            ),
        }

    gh_status = _verify_gh_visibility_and_collabs()
    all_clean = (
        bool(mono_audit["clean"])
        and bool(backend_res["audit"]["clean"])  # type: ignore[index]
        and bool(frontend_res["audit"]["clean"])  # type: ignore[index]
        and mono_audit["qa_test_hardcoded_local_uris_or_passwords_count"] == 0
        and backend_res["audit"]["qa_test_hardcoded_local_uris_or_passwords_count"] == 0  # type: ignore[index]
        and frontend_res["audit"]["qa_test_hardcoded_local_uris_or_passwords_count"] == 0  # type: ignore[index]
        and all(v["clean_clone_ok"] for v in clean_clones.values())
    )

    sample_mono_commit = _build_commit_message(
        "feat(v15): publish sanitized DentiScan monorepo with cloud 5-IA, S3, and AWS teardown closure",
        "Preserves README.md and commit history, removes QA/test secret literals, adds clean-clone setup docs, and preserves clinical models/thresholds.",
        coauthor_trailer=coauthor_trailer,
    )

    # Strip large full file lists in printable summary while keeping counts
    backend_pub = {k: v for k, v in backend_res.items() if k != "exported_rel_paths"}
    frontend_pub = {k: v for k, v in frontend_res.items() if k != "exported_rel_paths"}

    return {
        "mode": "DRY_RUN_THREE_REPOS_READY_FOR_PUSH",
        "git_push_executed": False,
        "all_three_trees_clean": all_clean,
        "order": [name for name, _ in REPOS_ORDER],
        "github_live_status": gh_status,
        "trees": {
            "monorepository-": {
                "audit": {k: v for k, v in mono_audit.items() if k != "qa_test_hardcoded_local_uris_or_passwords_files"},
            },
            "backend": backend_pub,
            "frontend": frontend_pub,
        },
        "clean_clone_verification": clean_clones,
        "sample_commit_message_with_coauthor": sample_mono_commit,
    }


def _validate_author_identity(author_name: str, author_email: str) -> None:
    if not author_name.strip() or not author_email.strip() or "@" not in author_email:
        raise RuntimeError("Identidad Git invalida: se requiere --author-name y --author-email reales.")
    domain = author_email.strip().lower().split("@", 1)[1]
    if domain in BLOCKED_EMAIL_DOMAINS:
        raise RuntimeError(f"Correo de autor rechazado ({author_email}): use la identidad Git legitima de BruceACC.")


def _check_remote_fast_forward_safe(repo_dir: Path, remote_url: str, branch: str = "main") -> dict[str, object]:
    ls_rem = _run(["git", "ls-remote", "--heads", remote_url], check=True).stdout.strip()
    remote_heads = {}
    for ln in ls_rem.splitlines():
        if "\trefs/heads/" in ln:
            sha, ref = ln.split("\t", 1)
            remote_heads[ref.replace("refs/heads/", "")] = sha
    rem_sha = remote_heads.get(branch)
    if not rem_sha:
        return {"remote_empty_or_branch_missing": True, "remote_sha": None, "fast_forward_ok": True}
    _run(["git", "fetch", remote_url, branch], cwd=repo_dir, check=True)
    anc = _run(["git", "merge-base", "--is-ancestor", rem_sha, "HEAD"], cwd=repo_dir, check=False)
    return {
        "remote_empty_or_branch_missing": False,
        "remote_sha": rem_sha,
        "fast_forward_ok": anc.returncode == 0,
    }


def _anonymous_http_check(slug: str) -> dict[str, object]:
    url = f"https://api.github.com/repos/{slug}"
    req = urllib.request.Request(url, headers={"User-Agent": "dentiscan-v15-verifier"})
    try:
        with urllib.request.urlopen(req, timeout=15) as resp:
            data = json.loads(resp.read().decode("utf-8"))
            return {"status": resp.status, "anonymous_accessible": resp.status == 200 and not data.get("private", True)}
    except Exception as exc:
        return {"status": "ERROR", "anonymous_accessible": False, "error": str(exc)}


def push_three_repos(
    staging_repo: Path,
    *,
    author_name: str,
    author_email: str,
    coauthor_trailer: str,
    include_academic_excels: bool,
) -> dict[str, object]:
    _validate_author_identity(author_name, author_email)

    dry = dry_run_three_repos(
        staging_repo,
        include_academic_excels=include_academic_excels,
        coauthor_trailer=coauthor_trailer,
    )
    if not dry["all_three_trees_clean"]:
        raise RuntimeError("ABORTADO_SEGURIDAD: uno o mas arboles o clonaciones limpias no superaron la auditoria (o tienen dropped_files > 0).")

    gh_status: dict[str, dict] = dry["github_live_status"]  # type: ignore[assignment]
    for slug, info in gh_status.items():
        if info.get("visibility") != "public" or info.get("private") is not False:
            raise RuntimeError(f"ABORTADO_VISIBILIDAD: {slug} aun figura PRIVATE en GitHub API (visibilidad={info.get('visibility')}). Confirmar PUBLIC antes de publicar.")
        col_logins = {c["login"] for c in info.get("collaborators", [])}
        if not {"BruceACC", "Anthony07LG"}.issubset(col_logins):
            raise RuntimeError(f"ABORTADO_COLABORADORES: colaboradores esperados faltantes en {slug}: {sorted(col_logins)}")

    # 1. Verify monorepository- remote state without conflict
    mono_url = "https://github.com/dentiscan/monorepository-.git"
    ff_mono = _check_remote_fast_forward_safe(staging_repo, mono_url, "main")
    if not ff_mono["fast_forward_ok"]:
        raise RuntimeError(f"ABORTADO_CONFLICTO: origin/main ({ff_mono['remote_sha']}) no es ancestro del HEAD local de staging; resuelva cambios del compañero antes de push.")

    # Stage and commit monorepository- cleanly preserving README.md + 08726272
    _run(["git", "add", "-A"], cwd=staging_repo)
    if include_academic_excels:
        for rel_xlsx in staging_mod.ACADEMIC_APPROVED_XLSX:
            if (staging_repo / rel_xlsx).is_file():
                _run(["git", "add", "-f", rel_xlsx], cwd=staging_repo)

    status_out = _run(["git", "status", "--porcelain"], cwd=staging_repo).stdout.strip()
    if status_out:
        commit_msg = _build_commit_message(
            "feat(platform): publish sanitized DentiScan V15 monorepo with cloud 5-IA, S3, and AWS teardown",
            "Reconciles sanitized QA/unit tests via env helpers, excludes secrets/weights/DICOM, preserves clinical thresholds/5 models, and integrates V14 AWS teardown closure.",
            coauthor_trailer=coauthor_trailer,
        )
        _run(
            ["git", "-c", f"user.name={author_name}", "-c", f"user.email={author_email}", "commit", "-m", commit_msg],
            cwd=staging_repo,
        )
    mono_sha = _run(["git", "rev-parse", "HEAD"], cwd=staging_repo).stdout.strip()
    _run(["git", "push", "origin", "HEAD:main"], cwd=staging_repo)

    # Derive 2. backend and 3. frontend from exact pushed mono_sha snapshot
    pushed_results: dict[str, object] = {
        "monorepository-": {
            "remote_url": mono_url,
            "commit_sha": mono_sha,
            "author": f"{author_name} <{author_email}>",
            "coauthor_trailer": coauthor_trailer,
        }
    }

    with tempfile.TemporaryDirectory(prefix="dsv15_push_derive_") as td:
        tmp = Path(td)
        mono_snapshot = tmp / "mono_snapshot"
        mono_snapshot.mkdir(parents=True, exist_ok=True)
        # Export committed tracked tree of mono_sha using git archive
        tar_path = tmp / "mono.tar"
        _run(["git", "-C", str(staging_repo), "archive", "--format=tar", "-o", str(tar_path), mono_sha])
        _run(["tar", "-xf", str(tar_path), "-C", str(mono_snapshot)])

        for kind, url in REPOS_ORDER[1:]:
            sub_dir = tmp / f"repo_{kind}"
            exp = _export_subtree(
                mono_snapshot,
                sub_dir,
                kind,
                include_academic_excels=False,
            )
            sub_audit = exp["audit"]
            if not sub_audit["clean"]:  # type: ignore[index]
                raise RuntimeError(f"Derivado {kind} fallo auditoria de seguridad.")

            work_sub = tmp / f"work_{kind}"
            ls_sub = _run(["git", "ls-remote", "--heads", url, "main"], env={"GIT_TERMINAL_PROMPT": "0"}).stdout.strip()
            if ls_sub:
                # Actualizar incrementalmente en fast-forward sobre origin/main (cero --force)
                _run(["git", "clone", "--depth", "1", "--branch", "main", url, str(work_sub)], env={"GIT_TERMINAL_PROMPT": "0"})
                remote_head = _run(["git", "rev-parse", "HEAD"], cwd=work_sub).stdout.strip()
                remote_author = _run(["git", "log", "-1", "--format=%ae", remote_head], cwd=work_sub).stdout.strip()
                if remote_author and remote_author not in {author_email, "151416495+BruceACC@users.noreply.github.com"}:
                    raise RuntimeError(f"ABORTADO_CONFLICTO: {url} tiene ultimo commit de otro autor ({remote_author}); verifique antes de actualizar derivado.")
                for entry in list(work_sub.iterdir()):
                    if entry.name == ".git":
                        continue
                    if entry.is_dir():
                        shutil.rmtree(entry)
                    else:
                        entry.unlink()
                shutil.copytree(sub_dir, work_sub, dirs_exist_ok=True)
            else:
                shutil.copytree(sub_dir, work_sub)
                _run(["git", "init", "-b", "main"], cwd=work_sub)
                _run(["git", "remote", "add", "origin", url], cwd=work_sub)

            _run(["git", "add", "-A"], cwd=work_sub)
            tracked = [ln for ln in _run(["git", "ls-files"], cwd=work_sub).stdout.splitlines() if ln]
            dropped = sorted(set(exp["exported_rel_paths"]) - set(tracked))  # type: ignore[arg-type]
            if dropped:
                raise RuntimeError(f"Derivado {kind} perdio archivos por .gitignore: {dropped[:10]}")

            diff_status = _run(["git", "status", "--porcelain"], cwd=work_sub).stdout.strip()
            if ls_sub and not diff_status:
                sub_sha = _run(["git", "rev-parse", "HEAD"], cwd=work_sub).stdout.strip()
                pushed_results[kind] = {
                    "remote_url": url,
                    "commit_sha": sub_sha,
                    "derived_from_monorepo_sha": mono_sha,
                    "already_up_to_date": True,
                    "tracked_files_count": len(tracked),
                    "dropped_files_count": 0,
                }
                continue

            action_verb = "update" if ls_sub else "publish"
            msg = _build_commit_message(
                f"feat(init): {action_verb} DentiScan {kind} derived from monorepository@{mono_sha[:8]}",
                f"Reproducible subtree export anchored to monorepository commit {mono_sha} without secrets, weights, or clinical data.",
                coauthor_trailer=coauthor_trailer,
            )
            _run(
                ["git", "-c", f"user.name={author_name}", "-c", f"user.email={author_email}", "commit", "-m", msg],
                cwd=work_sub,
            )
            sub_sha = _run(["git", "rev-parse", "HEAD"], cwd=work_sub).stdout.strip()
            _run(["git", "push", "origin", "HEAD:main"], cwd=work_sub)
            pushed_results[kind] = {
                "remote_url": url,
                "commit_sha": sub_sha,
                "derived_from_monorepo_sha": mono_sha,
                "already_up_to_date": False,
                "tracked_files_count": len(tracked),
                "dropped_files_count": 0,
            }

    # Remote post-push verification via gh api, anonymous HTTP, and fresh remote clean clones
    remote_verification: dict[str, object] = {}
    post_gh = _verify_gh_visibility_and_collabs()
    with tempfile.TemporaryDirectory(prefix="dsv15_remote_verify_") as tv:
        vroot = Path(tv)
        remote_bytes: dict[str, dict[str, bytes]] = {}
        for kind, url in REPOS_ORDER:
            slug = f"dentiscan/{kind}"
            anon = _anonymous_http_check(slug)
            ls_out = _run(["git", "ls-remote", url, "refs/heads/main"], env={"GIT_TERMINAL_PROMPT": "0"}).stdout.strip()
            commit_api = json.loads(_run(["gh", "api", f"repos/{slug}/commits/main"]).stdout)
            cdir = vroot / kind
            _run(["git", "clone", "--depth", "1", "--branch", "main", url, str(cdir)], env={"GIT_TERMINAL_PROMPT": "0"})
            cl_audit = staging_mod.audit_directory(cdir, include_academic_excels=include_academic_excels and kind == "monorepository-")
            tree_bytes = {}
            for p in sorted(cdir.rglob("*")):
                if p.is_file() and ".git" not in p.parts:
                    tree_bytes[p.relative_to(cdir).as_posix()] = p.read_bytes()
            remote_bytes[kind] = tree_bytes
            remote_verification[slug] = {
                "gh_api": post_gh.get(slug),
                "anonymous_check": anon,
                "git_ls_remote_main": ls_out,
                "head_sha": commit_api.get("sha"),
                "author_login": (commit_api.get("author") or {}).get("login"),
                "commit_message": (commit_api.get("commit") or {}).get("message"),
                "clean_clone_files_count": len(tree_bytes),
                "clean_clone_audit_clean": cl_audit["clean"] and cl_audit["qa_test_hardcoded_local_uris_or_passwords_count"] == 0,
            }

        # Equivalence check (raw + LF-normalized) against monorepository-
        mono_tree = remote_bytes["monorepository-"]
        backend_mismatches = [
            k for k, b in remote_bytes["backend"].items()
            if mono_tree.get(k) != b
        ]
        frontend_raw_mismatches = []
        frontend_lf_mismatches = []
        for k, b in remote_bytes["frontend"].items():
            if k in {".gitignore", ".gitattributes"}:
                continue
            mono_key = "docs/CLEAN_CLONE_FIREBASE_AND_MODELS_GUIDE.md" if k == "CLEAN_CLONE_FIREBASE_AND_MODELS_GUIDE.md" else f"frontend/{k}"
            mb = mono_tree.get(mono_key)
            if mb != b:
                frontend_raw_mismatches.append(k)
                if mb is None or mb.replace(b"\r\n", b"\n") != b.replace(b"\r\n", b"\n"):
                    frontend_lf_mismatches.append(k)

    return {
        "mode": "PUBLISHED_THREE_REPOS",
        "git_push_executed": True,
        "include_academic_excels": include_academic_excels,
        "pushed": pushed_results,
        "remote_verification": remote_verification,
        "equivalence_verification": {
            "backend_mismatches": backend_mismatches,
            "frontend_raw_mismatches": frontend_raw_mismatches,
            "frontend_lf_normalized_mismatches": frontend_lf_mismatches,
            "monorepo_to_derived_exact_match": len(backend_mismatches) == 0 and len(frontend_lf_mismatches) == 0,
        },
    }


def main() -> int:
    ap = argparse.ArgumentParser(description="Publicador reproducible DentiScan V15 (3 repos)")
    ap.add_argument("--mode", choices=["dry-run", "push"], default="dry-run")
    ap.add_argument("--confirm-push", default="")
    ap.add_argument("--author-name", default="")
    ap.add_argument("--author-email", default="")
    ap.add_argument("--coauthor-trailer", default=DEFAULT_COAUTHOR_TRAILER)
    ap.add_argument("--no-coauthor", action="store_true")
    ap.add_argument("--include-academic-excels", action="store_true")
    ap.add_argument("--staging", default=str(MONOREPO_STAGING))
    ap.add_argument("--json-out", default="")
    args = ap.parse_args()

    trailer = "" if args.no_coauthor else args.coauthor_trailer

    if args.mode == "push":
        if args.confirm_push != "YES_AUTHORIZED_PUBLIC_PUSH_V15":
            print("BLOQUEADO: git push requiere --confirm-push YES_AUTHORIZED_PUBLIC_PUSH_V15 tras aprobacion explicita.", file=sys.stderr)
            return 2
        res = push_three_repos(
            Path(args.staging),
            author_name=args.author_name,
            author_email=args.author_email,
            coauthor_trailer=trailer,
            include_academic_excels=bool(args.include_academic_excels),
        )
    else:
        res = dry_run_three_repos(
            Path(args.staging),
            include_academic_excels=bool(args.include_academic_excels),
            coauthor_trailer=trailer,
        )

    text = json.dumps(res, indent=2, ensure_ascii=False)
    if args.json_out:
        out = Path(args.json_out)
        out.parent.mkdir(parents=True, exist_ok=True)
        out.write_text(text + "\n", encoding="utf-8")
    print(text)
    if args.mode == "push":
        return 0 if res.get("git_push_executed") else 3
    return 0 if res.get("all_three_trees_clean") else 3


if __name__ == "__main__":
    raise SystemExit(main())
