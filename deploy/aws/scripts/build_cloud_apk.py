"""DentiScan V16 — Configuracion y Compilador Seguro de APK Android Cloud HTTPS.

Fija el compilado final de DentiScan_Cloud_Android_V16.apk exclusivamente hacia:
  https://dentiscan-peru.duckdns.org
con perfil cloud-demo-5ia, DENTISCAN_ENV=production, usesCleartextTraffic=false
y firma Release externa verificada por apksigner (sin exponer secretos).
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import urllib.parse


REPO_ROOT = Path(__file__).resolve().parents[3]
FRONTEND_DIR = REPO_ROOT / "frontend"
DEFAULT_KEY_PROPS = FRONTEND_DIR / "android" / "key.properties"
DEFAULT_KEYSTORE = Path(r"C:\Project\DentiScan_Secure\dentiscan-release.jks")
DEFAULT_APK_BUILT = FRONTEND_DIR / "build" / "app" / "outputs" / "flutter-apk" / "app-release.apk"
DEFAULT_APK_OUT = REPO_ROOT / "docs" / "entrega" / "V16" / "DentiScan_Cloud_Android_V16.apk"

DEFINITIVE_CLOUD_URL = "https://dentiscan-peru.duckdns.org"
DEFINITIVE_PROFILE = "cloud-demo-5ia"
DEFINITIVE_ENV = "production"


def validate_cloud_base_url(url: str) -> str:
    clean = url.strip().rstrip("/")
    parsed = urllib.parse.urlparse(clean)
    if parsed.scheme.lower() != "https" or not parsed.netloc:
        raise ValueError(f"API_BASE_URL debe usar HTTPS publico (recibido: {url!r}).")
    host = (parsed.hostname or "").lower()
    if host in {"localhost", "127.0.0.1", "10.0.2.2"} or host.startswith(("10.", "192.168.")) or host.endswith((".local", ".invalid")):
        raise ValueError(f"Host prohibido para APK cloud: {host!r}")
    if clean != DEFINITIVE_CLOUD_URL:
        raise ValueError(
            f"Dominio definitivo fijado exclusivamente en {DEFINITIVE_CLOUD_URL} (recibido: {clean})."
        )
    return clean


def resolve_cloud_apk_build_plan(
    *,
    api_base_url: str = DEFINITIVE_CLOUD_URL,
    output_apk: Path = DEFAULT_APK_OUT,
    key_properties_path: Path = DEFAULT_KEY_PROPS,
    keystore_path: Path = DEFAULT_KEYSTORE,
) -> dict[str, object]:
    url = validate_cloud_base_url(api_base_url)
    flutter_cmd = [
        "flutter",
        "build",
        "apk",
        "--release",
        f"--dart-define=API_BASE_URL={url}",
        f"--dart-define=DENTISCAN_PROFILE={DEFINITIVE_PROFILE}",
        f"--dart-define=DENTISCAN_ENV={DEFINITIVE_ENV}",
        "--dart-define=DENTISCAN_CLOUD_RESEARCH_5IA_OPT_IN=true",
        "-Pdentiscan.httpsOnly=true",
    ]
    return {
        "api_base_url": url,
        "dentiscan_profile": DEFINITIVE_PROFILE,
        "dentiscan_env": DEFINITIVE_ENV,
        "cloud_research_5ia_opt_in": True,
        "https_only": True,
        "uses_cleartext_traffic": False,
        "key_properties_path": str(key_properties_path),
        "key_properties_exists": key_properties_path.exists(),
        "keystore_path": str(keystore_path),
        "keystore_exists": keystore_path.exists(),
        "output_apk": str(output_apk),
        "flutter_cmd": flutter_cmd,
    }


def _find_build_tool(exe_name: str) -> str:
    local_app = Path(os.environ.get("LOCALAPPDATA", ""))
    bt_root = local_app / "Android" / "Sdk" / "build-tools"
    if bt_root.is_dir():
        versions = sorted([p for p in bt_root.iterdir() if p.is_dir()], reverse=True)
        for ver in versions:
            cand = ver / exe_name
            if cand.is_file():
                return str(cand)
    found = shutil.which(exe_name)
    if found:
        return found
    raise FileNotFoundError(f"No se encontro herramienta Android SDK: {exe_name}")


def build_and_verify_apk(
    *,
    api_base_url: str = DEFINITIVE_CLOUD_URL,
    output_apk: Path = DEFAULT_APK_OUT,
    key_properties_path: Path = DEFAULT_KEY_PROPS,
    keystore_path: Path = DEFAULT_KEYSTORE,
) -> dict[str, object]:
    plan = resolve_cloud_apk_build_plan(
        api_base_url=api_base_url,
        output_apk=output_apk,
        key_properties_path=key_properties_path,
        keystore_path=keystore_path,
    )
    if not key_properties_path.is_file():
        raise FileNotFoundError(f"Falta {key_properties_path} para firma Release.")
    if not keystore_path.is_file():
        raise FileNotFoundError(f"Falta {keystore_path} para firma Release.")

    flutter_bin = shutil.which("flutter") or "flutter"
    cmd = [flutter_bin] + list(plan["flutter_cmd"][1:])
    subprocess.run(cmd, cwd=str(FRONTEND_DIR), check=True)

    if not DEFAULT_APK_BUILT.is_file():
        raise FileNotFoundError(f"Flutter finalizo sin generar {DEFAULT_APK_BUILT}")

    output_apk.parent.mkdir(parents=True, exist_ok=True)
    shutil.copy2(DEFAULT_APK_BUILT, output_apk)

    apksigner = _find_build_tool("apksigner.bat" if os.name == "nt" else "apksigner")
    sig_res = subprocess.run(
        [apksigner, "verify", "--verbose", "--print-certs", str(output_apk)],
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
        check=True,
    )

    aapt2 = _find_build_tool("aapt2.exe" if os.name == "nt" else "aapt2")
    man_res = subprocess.run(
        [aapt2, "dump", "xmltree", str(output_apk), "--file", "AndroidManifest.xml"],
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
        check=True,
    )
    if "usesCleartextTraffic(0x010104ec)=false" not in man_res.stdout:
        raise RuntimeError("Fallo de seguridad: usesCleartextTraffic=false no verificado en AndroidManifest.xml")

    apk_sha256 = hashlib.sha256(output_apk.read_bytes()).hexdigest()
    return {
        "status": "APK_BUILT_AND_VERIFIED",
        "output_apk": str(output_apk),
        "apk_size_bytes": output_apk.stat().st_size,
        "apk_sha256": apk_sha256,
        "api_base_url": plan["api_base_url"],
        "uses_cleartext_traffic": False,
        "apksigner_summary": [ln.strip() for ln in sig_res.stdout.splitlines() if ln.strip()],
    }


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description="Compilador cloud V16 para https://dentiscan-peru.duckdns.org")
    ap.add_argument("--dry-run", action="store_true", help="Valida plan y precondiciones sin compilar APK.")
    ap.add_argument("--api-base-url", default=DEFINITIVE_CLOUD_URL, help="URL HTTPS definitiva del backend cloud.")
    ap.add_argument("--out", default=str(DEFAULT_APK_OUT), help="Ruta final de DentiScan_Cloud_Android_V16.apk.")
    args = ap.parse_args(argv)

    if args.dry_run:
        plan = resolve_cloud_apk_build_plan(
            api_base_url=args.api_base_url,
            output_apk=Path(args.out),
        )
        plan["mode"] = "DRY_RUN"
        print(json.dumps(plan, indent=2, ensure_ascii=False))
        return 0

    res = build_and_verify_apk(
        api_base_url=args.api_base_url,
        output_apk=Path(args.out),
    )
    print(json.dumps(res, indent=2, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
