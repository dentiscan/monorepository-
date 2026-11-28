"""DentiScan V16 — Cliente Seguro de DuckDNS (sin tokens en argumentos CLI ni logs).

Caracteristicas de seguridad y verificacion:
1. Prohibe pasar el token por linea de comandos (--token no existe) para evitar fuga en historial/argv.
2. Lee el token unicamente desde:
   - Windows DPAPI protegido (`C:\\Project\\DentiScan_Secure\\duckdns_token.dpapi`),
   - archivo protegido (`--token-file`),
   - stdin (`--token-stdin`), o
   - variable de entorno (`--token-env`, por defecto `DUCKDNS_TOKEN`).
3. Envia la actualizacion a DuckDNS por HTTPS GET (metodo oficial requerido por duckdns.org; POST devuelve 405).
4. Redacta/enmascara cualquier coincidencia `token=...`, literal del token o variante URL-encoded en salidas y errores.
5. Rechaza IPs no globales/privadas al publicar DNS publico (evita apuntar dominio a 127.0.0.1 o 10.0.2.2).
6. Fija el dominio cloud definitivo de DentiScan V16 en https://dentiscan-peru.duckdns.org.
"""

from __future__ import annotations

import argparse
import ctypes
from ctypes import wintypes
import ipaddress
import json
import os
from pathlib import Path
import re
import socket
import sys
import time
import urllib.error
import urllib.parse
import urllib.request


DUCKDNS_UPDATE_URL = "https://www.duckdns.org/update"
DEFINITIVE_CLOUD_DOMAIN = "dentiscan-peru.duckdns.org"
DEFINITIVE_CLOUD_URL = f"https://{DEFINITIVE_CLOUD_DOMAIN}"
DEFAULT_CANDIDATES = (DEFINITIVE_CLOUD_DOMAIN,)
DEFAULT_DPAPI_PATH = Path(r"C:\Project\DentiScan_Secure\duckdns_token.dpapi")
SUBDOMAIN_RE = re.compile(r"^[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?$")


def normalize_duckdns_domain(raw: str) -> tuple[str, str]:
    clean = raw.strip().lower()
    if clean.startswith("https://"):
        clean = clean[8:]
    elif clean.startswith("http://"):
        clean = clean[7:]
    clean = clean.split("/", 1)[0].strip(".")
    if clean.endswith(".duckdns.org"):
        sub = clean[: -len(".duckdns.org")]
    else:
        sub = clean
    if not SUBDOMAIN_RE.fullmatch(sub):
        raise ValueError(f"Subdominio DuckDNS invalido: {raw!r}")
    return sub, f"{sub}.duckdns.org"


def validate_public_ipv4(ip: str) -> str:
    raw = ip.strip()
    try:
        addr = ipaddress.IPv4Address(raw)
    except Exception as exc:
        raise ValueError(f"Direccion IPv4 invalida ({raw!r}): {exc}") from exc
    if not addr.is_global:
        raise ValueError(f"Solo se permite IPv4 publica global en DuckDNS (recibido: {raw}).")
    return str(addr)


def redact_token(text: str, token: str | None = None) -> str:
    masked = re.sub(r"(?i)(token=)[^&\s\"']+", r"\1***REDACTED***", text)
    if token:
        tok = token.strip()
        if tok:
            masked = masked.replace(tok, "***REDACTED***")
            quoted = urllib.parse.quote_plus(tok)
            if quoted and quoted != tok:
                masked = masked.replace(quoted, "***REDACTED***")
    return masked


def _unprotect_windows_dpapi(blob: bytes) -> bytes:
    if os.name != "nt":
        raise RuntimeError("DPAPI solo esta disponible en Windows.")

    class DATA_BLOB(ctypes.Structure):
        _fields_ = [("cbData", wintypes.DWORD), ("pbData", ctypes.POINTER(ctypes.c_byte))]

    crypt32 = ctypes.windll.crypt32
    kernel32 = ctypes.windll.kernel32
    buf = ctypes.create_string_buffer(blob)
    blob_in = DATA_BLOB(len(blob), ctypes.cast(buf, ctypes.POINTER(ctypes.c_byte)))
    blob_out = DATA_BLOB()
    if not crypt32.CryptUnprotectData(
        ctypes.byref(blob_in),
        None,
        None,
        None,
        None,
        0x1,
        ctypes.byref(blob_out),
    ):
        raise RuntimeError("No se pudo descifrar duckdns_token.dpapi con el usuario actual de Windows.")
    try:
        return ctypes.string_at(blob_out.pbData, blob_out.cbData)
    finally:
        kernel32.LocalFree(blob_out.pbData)


def load_duckdns_secret(
    *,
    domain: str = "",
    dpapi_path: Path = DEFAULT_DPAPI_PATH,
    token_env: str = "DUCKDNS_TOKEN",
    token_file: str = "",
    token_stdin: bool = False,
) -> tuple[str, str, str]:
    """Retorna (subdomain, fqdn, token) sin exponer secretos en argv."""
    chosen_domain = domain.strip()
    token = ""

    if token_stdin:
        token = sys.stdin.read().strip()
    elif token_file:
        token = Path(token_file).read_text(encoding="utf-8").strip()
    elif os.environ.get(token_env, "").strip():
        token = os.environ[token_env].strip()
    elif dpapi_path.exists() and os.name == "nt":
        raw = _unprotect_windows_dpapi(dpapi_path.read_bytes())
        data = json.loads(raw.decode("utf-8"))
        token = str(data.get("token", "")).strip()
        if not chosen_domain:
            chosen_domain = str(data.get("fqdn") or data.get("subdomain") or "").strip()

    if not chosen_domain:
        chosen_domain = DEFINITIVE_CLOUD_DOMAIN
    if not token:
        raise ValueError(
            "Token DuckDNS no disponible. Configure con C:\\Project\\DentiScan_Secure\\CONFIGURAR_DUCKDNS.cmd, "
            "--token-file, --token-stdin o variable de entorno."
        )

    sub, fqdn = normalize_duckdns_domain(chosen_domain)
    return sub, fqdn, token


def resolve_ipv4_records(fqdn: str) -> list[str]:
    try:
        infos = socket.getaddrinfo(fqdn, 443, family=socket.AF_INET, type=socket.SOCK_STREAM)
    except socket.gaierror:
        return []
    ips: list[str] = []
    for info in infos:
        ip = info[4][0]
        if ip not in ips:
            ips.append(ip)
    return ips


def check_candidates(candidates: tuple[str, ...] = DEFAULT_CANDIDATES) -> list[dict[str, object]]:
    results: list[dict[str, object]] = []
    for raw in candidates:
        sub, fqdn = normalize_duckdns_domain(raw)
        ips = resolve_ipv4_records(fqdn)
        results.append(
            {
                "subdomain": sub,
                "fqdn": fqdn,
                "resolved_ipv4": ips,
                "has_active_a_record": bool(ips),
            }
        )
    return results


def update_duckdns_record(
    *,
    subdomain: str,
    token: str,
    ip: str = "",
    clear: bool = False,
    expected_current_ip: str = "",
    timeout_s: float = 15.0,
    opener=urllib.request.urlopen,
    resolver=resolve_ipv4_records,
) -> dict[str, object]:
    sub, fqdn = normalize_duckdns_domain(subdomain)
    tok = token.strip()
    if not tok:
        raise ValueError("Token DuckDNS vacio.")

    if clear and expected_current_ip.strip():
        expected_ip = validate_public_ipv4(expected_current_ip)
        current_ips = resolver(fqdn)
        if current_ips and expected_ip not in current_ips:
            return {
                "status": "SKIPPED_IP_MISMATCH",
                "subdomain": sub,
                "fqdn": fqdn,
                "expected_current_ip": expected_ip,
                "resolved_ipv4": current_ips,
                "cleared": False,
            }
        if not current_ips:
            return {
                "status": "ALREADY_EMPTY",
                "subdomain": sub,
                "fqdn": fqdn,
                "expected_current_ip": expected_ip,
                "resolved_ipv4": [],
                "cleared": False,
            }

    params: dict[str, str] = {"domains": sub, "token": tok, "verbose": "true"}
    if clear:
        params["clear"] = "true"
        target_ip = ""
    else:
        target_ip = validate_public_ipv4(ip)
        params["ip"] = target_ip

    query = urllib.parse.urlencode(params)
    req_url = f"{DUCKDNS_UPDATE_URL}?{query}"
    req = urllib.request.Request(
        req_url,
        method="GET",
        headers={"User-Agent": "DentiScan-V16/1.0"},
    )
    try:
        with opener(req, timeout=timeout_s) as resp:
            body = resp.read().decode("utf-8", errors="replace").strip()
            status_code = getattr(resp, "status", 200)
    except urllib.error.HTTPError as exc:
        detail = redact_token(f"HTTP {exc.code}: {exc.reason}", tok)
        raise RuntimeError(f"Error HTTP consultando DuckDNS para {fqdn}: {detail}") from None
    except urllib.error.URLError as exc:
        detail = redact_token(str(exc.reason), tok)
        raise RuntimeError(f"Error de red consultando DuckDNS para {fqdn}: {detail}") from None

    safe_body = redact_token(body, tok)
    lines = [ln.strip() for ln in safe_body.splitlines() if ln.strip()]
    ok = bool(lines and lines[0].upper() == "OK")
    if not ok:
        raise RuntimeError(f"DuckDNS rechazo la actualizacion para {fqdn} (HTTP {status_code}): {safe_body}")

    return {
        "status": "OK",
        "http_status": status_code,
        "subdomain": sub,
        "fqdn": fqdn,
        "target_ip": target_ip or None,
        "cleared": clear,
        "response_summary": lines,
    }


def wait_dns_propagation(
    fqdn: str,
    expected_ip: str,
    *,
    timeout_s: int = 120,
    interval_s: float = 5.0,
    resolver=resolve_ipv4_records,
    sleeper=time.sleep,
) -> dict[str, object]:
    deadline = time.monotonic() + max(1, timeout_s)
    last_ips: list[str] = []
    while True:
        last_ips = resolver(fqdn)
        if expected_ip in last_ips:
            return {"propagated": True, "fqdn": fqdn, "expected_ip": expected_ip, "resolved_ipv4": last_ips}
        if time.monotonic() >= deadline:
            return {"propagated": False, "fqdn": fqdn, "expected_ip": expected_ip, "resolved_ipv4": last_ips}
        sleeper(interval_s)


def build_parser() -> argparse.ArgumentParser:
    ap = argparse.ArgumentParser(
        description="Cliente DuckDNS seguro para DentiScan V16 (nunca recibe token por argv)."
    )
    ap.add_argument("--check-candidates", action="store_true", help="Verifica resolucion DNS actual del dominio definitivo dentiscan-peru.duckdns.org.")
    ap.add_argument("--domain", default=DEFINITIVE_CLOUD_DOMAIN, help="Subdominio o FQDN DuckDNS (default: dentiscan-peru.duckdns.org).")
    ap.add_argument("--ip", default="", help="IPv4 publica destino de la instancia EC2.")
    ap.add_argument("--clear", action="store_true", help="Limpia el registro IP en DuckDNS sin eliminar el dominio.")
    ap.add_argument("--expected-ip", default="", help="Con --clear, solo limpia DNS si aun resuelve a esta IPv4 eliminada.")
    ap.add_argument("--wait-dns", action="store_true", help="Espera propagacion DNS hasta que coincida con --ip.")
    ap.add_argument("--wait-timeout", type=int, default=120, help="Tiempo maximo de espera DNS en segundos (default: 120).")
    ap.add_argument("--dpapi-path", default=str(DEFAULT_DPAPI_PATH), help="Ruta al archivo duckdns_token.dpapi.")
    ap.add_argument("--token-env", default="DUCKDNS_TOKEN", help="Nombre de variable de entorno con el token.")
    ap.add_argument("--token-file", default="", help="Ruta a archivo temporal protegido con el token (sin CLI arg).")
    ap.add_argument("--token-stdin", action="store_true", help="Lee el token desde stdin.")
    return ap


def main(argv: list[str] | None = None) -> int:
    ap = build_parser()
    args = ap.parse_args(argv)

    if args.check_candidates:
        print(json.dumps({"candidates": check_candidates()}, indent=2, ensure_ascii=False))
        return 0

    if not args.clear and not args.ip:
        ap.error("Debe especificar --ip <IPv4_PUBLICA>, --clear, o --check-candidates.")

    token = ""
    try:
        sub, fqdn, token = load_duckdns_secret(
            domain=args.domain,
            dpapi_path=Path(args.dpapi_path),
            token_env=args.token_env,
            token_file=args.token_file,
            token_stdin=args.token_stdin,
        )
        res = update_duckdns_record(
            subdomain=sub,
            token=token,
            ip=args.ip,
            clear=args.clear,
            expected_current_ip=args.expected_ip,
        )
        if args.wait_dns and not args.clear:
            prop = wait_dns_propagation(fqdn, res["target_ip"], timeout_s=args.wait_timeout)
            res["dns_propagation"] = prop
        print(json.dumps(res, indent=2, ensure_ascii=False))
        return 0
    finally:
        token = ""


if __name__ == "__main__":
    raise SystemExit(main())
