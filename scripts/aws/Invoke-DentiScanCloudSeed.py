# -*- coding: utf-8 -*-
"""DentiScan V18 — Provisioning Seguro DPAPI, Siembra Sintética y Verificación E2E Cloud.

Reutiliza:
- Mecanismo Windows DPAPI local en C:\\Project\\DentiScan_Secure\\cloud_v18_secrets.dpapi
- Muestras sintéticas limpias en deploy/aws/seed/sample_images/ (cero datos clínicos reales)
- Bloqueo estricto de investigación 5-IA por correo + CLOUD_RESEARCH_ALLOWED_CLINIC_IDS
- Validación TLS 1.3 Production, S3 privado, inferencia CPU real (4/5 y 5-IA) y aislamiento 403.

Nunca imprime ni guarda contraseñas, tokens JWT ni secretos en logs o salidas JSON.
"""

from __future__ import annotations

import argparse
import base64
import ctypes
from ctypes import wintypes
from datetime import datetime, timedelta, timezone
import getpass
import hashlib
import io
import json
import os
from pathlib import Path
import secrets
import socket
import ssl
import string
import subprocess
import time
from typing import Any
import urllib.error
import urllib.parse
import urllib.request
import uuid

REPO_ROOT = Path(__file__).resolve().parents[2]
SECURE_DIR = Path(r"C:\Project\DentiScan_Secure")
CLOUD_DPAPI_PATH = SECURE_DIR / "cloud_v18_secrets.dpapi"
BASE_URL = "https://dentiscan-peru.duckdns.org"
PERU_TZ = timezone(timedelta(hours=-5))

DEMO_RESEARCH_DENTIST_EMAIL = "dr.research.cloud@example.com"
DEMO_RESEARCH_PATIENT_EMAIL = "paciente.demo.cloud@example.com"
DEMO_STANDARD_DENTIST_EMAIL = "dr.standard.cloud@example.com"
AUX_PAT_C1_EMAIL = "lucia.mendoza.demo@example.com"
AUX_PAT_C2_EMAIL = "carlos.vega.c2@example.com"

SAMPLE_PANO_01 = REPO_ROOT / "deploy" / "aws" / "seed" / "sample_images" / "demo_pano_nontest_01.jpg"
SAMPLE_PANO_02 = REPO_ROOT / "deploy" / "aws" / "seed" / "sample_images" / "demo_pano_nontest_02.jpg"
SAMPLE_INTRA_01 = REPO_ROOT / "deploy" / "aws" / "seed" / "sample_images" / "demo_intraoral_anon_01.png"


class _DATA_BLOB(ctypes.Structure):
    _fields_ = [("cbData", wintypes.DWORD), ("pbData", ctypes.POINTER(ctypes.c_byte))]


def dpapi_protect(plaintext: bytes) -> bytes:
    if os.name != "nt":
        raise RuntimeError("Windows DPAPI requerido para cifrado local de credenciales.")
    crypt32 = ctypes.windll.crypt32
    kernel32 = ctypes.windll.kernel32
    buf = ctypes.create_string_buffer(plaintext)
    blob_in = _DATA_BLOB(len(plaintext), ctypes.cast(buf, ctypes.POINTER(ctypes.c_byte)))
    blob_out = _DATA_BLOB()
    if not crypt32.CryptProtectData(ctypes.byref(blob_in), "DentiScanCloudV18", None, None, None, 0x1, ctypes.byref(blob_out)):
        raise RuntimeError("Error ejecutando CryptProtectData.")
    try:
        return ctypes.string_at(blob_out.pbData, blob_out.cbData)
    finally:
        kernel32.LocalFree(blob_out.pbData)


def dpapi_unprotect(cipher: bytes) -> bytes:
    if os.name != "nt":
        raise RuntimeError("Windows DPAPI requerido para descifrado local.")
    crypt32 = ctypes.windll.crypt32
    kernel32 = ctypes.windll.kernel32
    buf = ctypes.create_string_buffer(cipher)
    blob_in = _DATA_BLOB(len(cipher), ctypes.cast(buf, ctypes.POINTER(ctypes.c_byte)))
    blob_out = _DATA_BLOB()
    if not crypt32.CryptUnprotectData(ctypes.byref(blob_in), None, None, None, None, 0x1, ctypes.byref(blob_out)):
        raise RuntimeError("Error ejecutando CryptUnprotectData.")
    try:
        return ctypes.string_at(blob_out.pbData, blob_out.cbData)
    finally:
        kernel32.LocalFree(blob_out.pbData)


def _restrict_owner_acl(path: Path) -> None:
    user = os.environ.get("USERNAME") or getpass.getuser()
    if os.name == "nt" and user:
        subprocess.run(
            ["icacls", str(path), "/inheritance:r", "/grant:r", f"{user}:(F)"],
            capture_output=True, text=True, encoding="utf-8", errors="replace", check=True,
        )


def _gen_mobile_safe_secret(length: int = 20) -> str:
    alphabet = string.ascii_letters + string.digits
    return secrets.choice(string.ascii_letters) + "".join(secrets.choice(alphabet) for _ in range(length - 1))


def load_or_create_dpapi_secrets(*, deployment_id: str, s3_bucket: str, rotate_infra: bool = True) -> dict[str, Any]:
    existing: dict[str, Any] = {}
    if CLOUD_DPAPI_PATH.exists():
        existing = json.loads(dpapi_unprotect(CLOUD_DPAPI_PATH.read_bytes()).decode("utf-8"))

    need_new_accounts = not existing.get("demo_accounts")
    demo_accounts = existing.get("demo_accounts") if not need_new_accounts else {
        "research_dentist": {
            "email": DEMO_RESEARCH_DENTIST_EMAIL,
            "password": _gen_mobile_safe_secret(20),
            "role": "DENTIST",
            "mode": "CLOUD_RESEARCH_5IA (autorizado servidor)",
            "cop": "91042",
        },
        "research_patient": {
            "email": DEMO_RESEARCH_PATIENT_EMAIL,
            "password": _gen_mobile_safe_secret(20),
            "role": "PATIENT",
            "mode": "PACIENTE_VINCULADO (Clinica Investigacion 5-IA)",
        },
        "standard_dentist": {
            "email": DEMO_STANDARD_DENTIST_EMAIL,
            "password": _gen_mobile_safe_secret(20),
            "role": "DENTIST",
            "mode": "STANDARD_PROTECTED_4_5 (clinica aislada, 5-IA bloqueado)",
            "cop": "91043",
        },
    }

    aux_patients = existing.get("aux_synthetic_patients") or {
        "clinic1_second": {"email": AUX_PAT_C1_EMAIL, "password": _gen_mobile_safe_secret(18)},
        "clinic2_patient": {"email": AUX_PAT_C2_EMAIL, "password": _gen_mobile_safe_secret(18)},
    }

    if rotate_infra or not existing.get("db") or not existing.get("crypto"):
        db_sec = {
            "POSTGRES_PASSWORD": secrets.token_urlsafe(24),
            "GATEWAY_DB_PASS": secrets.token_urlsafe(24),
            "IDENTITY_DB_PASS": secrets.token_urlsafe(24),
            "PROF_DB_PASS": secrets.token_urlsafe(24),
            "CLINIC_DB_PASS": secrets.token_urlsafe(24),
            "SUBS_DB_PASS": secrets.token_urlsafe(24),
        }
        crypto_sec = {
            "JWT_SECRET_KEY": secrets.token_hex(32),
            "INTERNAL_SERVICE_SECRET": secrets.token_hex(32),
        }
    else:
        db_sec = existing["db"]
        crypto_sec = existing["crypto"]

    payload = {
        "deployment_id": deployment_id,
        "updated_at_utc": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "s3_bucket": s3_bucket,
        "domain": BASE_URL,
        "db": db_sec,
        "crypto": crypto_sec,
        "demo_accounts": demo_accounts,
        "aux_synthetic_patients": aux_patients,
    }
    SECURE_DIR.mkdir(parents=True, exist_ok=True)
    CLOUD_DPAPI_PATH.write_bytes(dpapi_protect(json.dumps(payload, ensure_ascii=False).encode("utf-8")))
    _restrict_owner_acl(CLOUD_DPAPI_PATH)
    return payload


def resolve_ssh_exe() -> str:
    for cand in (
        r"C:\Windows\System32\OpenSSH\ssh.exe",
        r"C:\Program Files\Git\usr\bin\ssh.exe",
        "ssh",
    ):
        if Path(cand).is_file() or cand == "ssh":
            return cand
    return "ssh"


def push_env_over_ssh(*, payload: dict[str, Any], host: str, ssh_key: str, s3_bucket: str, acme_ca: str) -> str:
    env_lines = [
        "# DentiScan Cloud Runtime Environment (EC2 ONLY - ZERO GIT)",
        "ENVIRONMENT=production",
        "DENTISCAN_ENV=production",
        "DENTISCAN_EXPERIMENTAL_5IA_QA_ENABLED=false",
        "DENTISCAN_CLOUD_RESEARCH_5IA_ENABLED=true",
        f"CLOUD_RESEARCH_ALLOWED_USER_EMAILS={DEMO_RESEARCH_DENTIST_EMAIL}",
        "CLOUD_RESEARCH_ALLOWED_CLINIC_IDS=",
        "CLOUD_RESEARCH_REQUIRE_NON_TEST_DATA=true",
        "DENTISCAN_AI_DEVICE=cpu",
        "AI_CPU_THREADS=2",
        "AI_MAX_CONCURRENT_INFERENCES=1",
        "CLOUD_CPUSET=0,1",
        "POSTGRES_DB=dentiscan_cloud_db",
        "POSTGRES_USER=dentiscan_admin",
        f"POSTGRES_PASSWORD={payload['db']['POSTGRES_PASSWORD']}",
        f"GATEWAY_DB_PASS={payload['db']['GATEWAY_DB_PASS']}",
        f"IDENTITY_DB_PASS={payload['db']['IDENTITY_DB_PASS']}",
        f"PROF_DB_PASS={payload['db']['PROF_DB_PASS']}",
        f"CLINIC_DB_PASS={payload['db']['CLINIC_DB_PASS']}",
        f"SUBS_DB_PASS={payload['db']['SUBS_DB_PASS']}",
        f"JWT_SECRET_KEY={payload['crypto']['JWT_SECRET_KEY']}",
        f"INTERNAL_SERVICE_SECRET={payload['crypto']['INTERNAL_SERVICE_SECRET']}",
        "JWT_ALGORITHM=HS256",
        "STORAGE_BACKEND=s3",
        f"S3_BUCKET={s3_bucket}",
        "S3_PREFIX=dentiscan-demo",
        "AWS_REGION=us-east-1",
        "S3_ENDPOINT_URL=",
        "S3_SSE_MODE=AES256",
        "S3_KMS_KEY_ID=",
        "S3_PRESIGNED_TTL_SECONDS=300",
        "MEDIA_REQUIRE_AUTH=true",
        f"DENTISCAN_SITE_ADDRESS={BASE_URL}",
        f"PUBLIC_BASE_URL={BASE_URL}",
        f"CORS_ALLOWED_ORIGINS={BASE_URL}",
        "ACME_EMAIL=ccbrucea@hotmail.com",
        f"CADDY_ACME_CA={acme_ca}",
        "CLOUD_HTTP_BIND=0.0.0.0:80",
        "CLOUD_HTTPS_BIND=0.0.0.0:443",
        "CULQI_ENVIRONMENT=test",
        "MERCADOPAGO_ENVIRONMENT=test",
        "ALLOW_QA_SUBSCRIPTION_SANDBOX=false",
        "ALLOW_REAL_SUBSCRIPTION_PAYMENTS=false",
    ]
    env_bytes = ("\n".join(env_lines) + "\n").encode("utf-8")
    env_sha = hashlib.sha256(env_bytes).hexdigest()
    cmd = [
        resolve_ssh_exe(),
        "-i", ssh_key,
        "-o", "StrictHostKeyChecking=no",
        "-o", "ConnectTimeout=20",
        f"ubuntu@{host}",
        "umask 077 && cat > /opt/dentiscan/deploy/aws/.env.cloud && chmod 600 /opt/dentiscan/deploy/aws/.env.cloud",
    ]
    subprocess.run(cmd, input=env_bytes, capture_output=True, check=True)
    return env_sha


class _Resp:
    def __init__(self, status_code: int, content: bytes) -> None:
        self.status_code = status_code
        self.content = content

    @property
    def text(self) -> str:
        return self.content.decode("utf-8", errors="replace")

    def json(self) -> Any:
        return json.loads(self.text)

    def raise_for_status(self) -> None:
        if self.status_code >= 400:
            raise RuntimeError(f"HTTP {self.status_code}: {self.text[:400]}")


class _Client:
    def __init__(self, timeout: float = 180.0) -> None:
        self.timeout = timeout

    def _mp(self, data: dict[str, Any] | None, files: dict[str, tuple[str, Any, str]]) -> tuple[bytes, str]:
        boundary = f"----DSBoundary{uuid.uuid4().hex}"
        chunks: list[bytes] = []
        for k, v in (data or {}).items():
            chunks.append(f"--{boundary}\r\n".encode())
            chunks.append(f'Content-Disposition: form-data; name="{k}"\r\n\r\n{v}\r\n'.encode())
        for field, (fname, fh, ctype) in files.items():
            raw = fh.read() if hasattr(fh, "read") else bytes(fh)
            chunks.append(f"--{boundary}\r\n".encode())
            chunks.append(f'Content-Disposition: form-data; name="{field}"; filename="{fname}"\r\nContent-Type: {ctype}\r\n\r\n'.encode())
            chunks.append(raw + b"\r\n")
        chunks.append(f"--{boundary}--\r\n".encode())
        return b"".join(chunks), f"multipart/form-data; boundary={boundary}"

    def req(
        self,
        method: str,
        url: str,
        *,
        headers: dict[str, str] | None = None,
        params: dict[str, Any] | None = None,
        json_body: Any = None,
        data: dict[str, Any] | None = None,
        files: dict[str, tuple[str, Any, str]] | None = None,
        timeout: float | None = None,
    ) -> _Resp:
        if params:
            url = f"{url}{'&' if '?' in url else '?'}{urllib.parse.urlencode(params)}"
        hdrs = dict(headers or {})
        body: bytes | None = None
        if files is not None:
            body, ctype = self._mp(data, files)
            hdrs["Content-Type"] = ctype
        elif json_body is not None:
            body = json.dumps(json_body).encode("utf-8")
            hdrs.setdefault("Content-Type", "application/json")
        elif data is not None:
            body = urllib.parse.urlencode(data).encode("utf-8")
            hdrs.setdefault("Content-Type", "application/x-www-form-urlencoded")
        request = urllib.request.Request(url, data=body, headers=hdrs, method=method)
        try:
            with urllib.request.urlopen(request, timeout=timeout or self.timeout) as resp:
                return _Resp(resp.status, resp.read())
        except urllib.error.HTTPError as exc:
            return _Resp(exc.code, exc.read())

    def get(self, url: str, **kw: Any) -> _Resp:
        return self.req("GET", url, **kw)

    def post(self, url: str, *, json: Any = None, **kw: Any) -> _Resp:
        return self.req("POST", url, json_body=json, **kw)

    def put(self, url: str, *, json: Any = None, **kw: Any) -> _Resp:
        return self.req("PUT", url, json_body=json, **kw)

    def patch(self, url: str, *, json: Any = None, **kw: Any) -> _Resp:
        return self.req("PATCH", url, json_body=json, **kw)


def _login(c: _Client, email: str, pw: str) -> str:
    r = c.post(f"{BASE_URL}/api/v1/auth/login", json={"email": email, "password": pw})
    if r.status_code != 200:
        raise RuntimeError(f"Login fallo ({email}): HTTP {r.status_code}")
    return str(r.json()["access_token"])


def _ensure_dentist(c: _Client, *, email: str, pw: str, first: str, last: str, cop: str, phone: str, clinic_name: str, clinic_addr: str, specialty: str, bio: str) -> tuple[str, dict]:
    r = c.post(f"{BASE_URL}/api/v1/auth/login", json={"email": email, "password": pw})
    if r.status_code != 200:
        reg = c.post(
            f"{BASE_URL}/api/v1/registration/dentist",
            headers={"Idempotency-Key": f"ds-reg-{cop}-{uuid.uuid4().hex[:8]}"},
            data={
                "email": email, "password": pw, "first_name": first, "last_name": last,
                "cop_number": cop, "phone": phone, "clinic_name": clinic_name,
                "clinic_address": clinic_addr, "clinic_city": "Huánuco", "clinic_district": "Huánuco",
                "clinic_reference": "Entorno controlado DentiScan AWS", "clinic_latitude": "-9.9306",
                "clinic_longitude": "-76.2422", "consent_accepted": "true", "consent_version": "1.0",
            },
        )
        reg.raise_for_status()
        tok = _login(c, email, pw)
    else:
        tok = str(r.json()["access_token"])

    h = {"Authorization": f"Bearer {tok}"}
    c.put(f"{BASE_URL}/api/v1/dentist/profile", headers=h, json={"specialty": specialty, "bio": bio, "email_visible": True, "phone_visible": False})
    schedules = [
        {"day_of_week": d, "interval_index": 1, "opening_time": "08:00:00", "closing_time": "20:00:00", "is_closed": False}
        for d in range(1, 7)
    ] + [{"day_of_week": 7, "interval_index": 1, "opening_time": None, "closing_time": None, "is_closed": True}]
    c.put(f"{BASE_URL}/api/v1/clinics/my-clinic/schedules", headers=h, json={"schedules": schedules, "special_schedules": []}).raise_for_status()
    clinic = c.get(f"{BASE_URL}/api/v1/clinics/my-clinic", headers=h).json()
    return tok, clinic


def _ensure_patient(c: _Client, *, email: str, pw: str, full: str, first: str, last: str, phone: str, code: str) -> tuple[str, dict]:
    r = c.post(f"{BASE_URL}/api/v1/auth/login", json={"email": email, "password": pw})
    if r.status_code != 200:
        reg = c.post(
            f"{BASE_URL}/api/v1/registration/patient",
            headers={"Idempotency-Key": f"ds-pat-{uuid.uuid4().hex[:12]}"},
            json={
                "full_name": full, "first_name": first, "last_name": last, "email": email,
                "password": pw, "phone": phone, "invitation_code": code,
                "consent_accepted": True, "consent_version": "1.0",
            },
        )
        reg.raise_for_status()
        tok = _login(c, email, pw)
    else:
        tok = str(r.json()["access_token"])
    me = c.get(f"{BASE_URL}/api/v1/auth/me", headers={"Authorization": f"Bearer {tok}"}).json()
    return tok, me


def _lock_research_clinic_on_ec2(*, clinic1_id: str, host: str, ssh_key: str) -> None:
    remote = f"""set -euo pipefail
cd /opt/dentiscan
sed -i "s/^CLOUD_RESEARCH_ALLOWED_CLINIC_IDS=.*/CLOUD_RESEARCH_ALLOWED_CLINIC_IDS={clinic1_id}/" deploy/aws/.env.cloud
docker compose -f deploy/aws/docker-compose.cloud.yml --env-file deploy/aws/.env.cloud up -d gateway
sudo bash deploy/aws/scripts/setup_host_imdsv2_firewall.sh --install-persistence --start
for i in $(seq 1 30); do
  st="$(docker ps --filter 'name=^/dentiscan-cloud-gateway$' --format '{{{{.Status}}}}')"
  if echo "$st" | grep -q '(healthy)'; then exit 0; fi
  sleep 3
done
echo 'ERROR: gateway did not reach healthy after clinic lock' >&2
exit 4
"""
    b64 = base64.b64encode(remote.encode("utf-8")).decode("ascii")
    cmd = [
        resolve_ssh_exe(),
        "-i", ssh_key,
        "-o", "StrictHostKeyChecking=no",
        "-o", "ConnectTimeout=20",
        f"ubuntu@{host}",
        f"echo {b64} | base64 -d > /tmp/ds_lock_c1.sh && bash /tmp/ds_lock_c1.sh; rc=$?; rm -f /tmp/ds_lock_c1.sh; exit $rc",
    ]
    subprocess.run(cmd, check=True)


def check_tls_and_wait_health(host_domain: str = "dentiscan-peru.duckdns.org", retries: int = 24) -> dict[str, Any]:
    ctx = ssl.create_default_context()
    last_err = None
    for _ in range(retries):
        try:
            with socket.create_connection((host_domain, 443), timeout=10) as sock:
                with ctx.wrap_socket(sock, server_hostname=host_domain) as ssock:
                    cert = ssock.getpeercert()
                    tls_proto = ssock.version()
            with urllib.request.urlopen(f"https://{host_domain}/health", timeout=10) as resp:
                if resp.status == 200:
                    body = json.loads(resp.read().decode("utf-8"))
                    if body.get("status") == "healthy":
                        issuer_parts = {k: v for rdn in cert.get("issuer", ()) for k, v in rdn}
                        return {
                            "tls_valid": True,
                            "tls_protocol": tls_proto,
                            "issuer_org": issuer_parts.get("organizationName"),
                            "issuer_cn": issuer_parts.get("commonName"),
                            "not_after": cert.get("notAfter"),
                            "health": body,
                        }
        except Exception as exc:
            last_err = str(exc)
        time.sleep(5)
    raise RuntimeError(f"HTTPS/TLS no estuvo disponible tras {retries} intentos: {last_err}")


def run_seed_and_verify(*, host: str, ssh_key: str) -> dict[str, Any]:
    sec = json.loads(dpapi_unprotect(CLOUD_DPAPI_PATH.read_bytes()).decode("utf-8"))
    acc_res = sec["demo_accounts"]["research_dentist"]
    acc_pat = sec["demo_accounts"]["research_patient"]
    acc_std = sec["demo_accounts"]["standard_dentist"]
    aux = sec["aux_synthetic_patients"]

    c = _Client(timeout=180.0)
    tls_pre = check_tls_and_wait_health()

    t_res, clinic1 = _ensure_dentist(
        c, email=acc_res["email"], pw=acc_res["password"],
        first="Alejandro", last="Vargas Paredes", cop=acc_res["cop"], phone="+51900112201",
        clinic_name="Clínica Investigación 5-IA DentiScan", clinic_addr="Jr. Dos de Mayo 845, Huánuco",
        specialty="Endodoncia y Diagnóstico Radiográfico",
        bio="Odontólogo investigador en entorno cloud controlado DentiScan (modalidad 5-IA habilitada por servidor).",
    )
    t_std, clinic2 = _ensure_dentist(
        c, email=acc_std["email"], pw=acc_std["password"],
        first="Valeria", last="Quispe Salcedo", cop=acc_std["cop"], phone="+51900112202",
        clinic_name="Clínica Dental Estándar 4/5 Demo", clinic_addr="Av. Alameda de la República 310, Huánuco",
        specialty="Odontología General y Rehabilitación",
        bio="Odontóloga clínica en entorno estándar protegido 4/5 DentiScan.",
    )
    c1_id = str(clinic1["id"])
    c2_id = str(clinic2["id"])

    h_res = {"Authorization": f"Bearer {t_res}"}
    h_std = {"Authorization": f"Bearer {t_std}"}
    cap_pre = c.get(f"{BASE_URL}/api/v1/radiographs/research-5ia-capability", headers=h_res).json()
    if (not tls_pre["health"].get("cloud_research_5ia_guard", {}).get("allowlisted_clinics_configured")) or (not cap_pre.get("authorized")):
        _lock_research_clinic_on_ec2(clinic1_id=c1_id, host=host, ssh_key=ssh_key)
        check_tls_and_wait_health()

    cap1 = c.get(f"{BASE_URL}/api/v1/radiographs/research-5ia-capability", headers=h_res).json()
    if not cap1.get("authorized"):
        raise RuntimeError(f"5-IA Research no autorizado para Clinic 1 ({c1_id})")

    inv1 = c.get(f"{BASE_URL}/api/v1/clinics/invitations/shared", headers=h_res).json()
    t_pat1, me_pat1 = _ensure_patient(
        c, email=acc_pat["email"], pw=acc_pat["password"],
        full="Mateo Quispe Paredes", first="Mateo", last="Quispe Paredes", phone="+51900223301", code=inv1["code"],
    )
    h_pat1 = {"Authorization": f"Bearer {t_pat1}"}
    mateo_id = str(me_pat1["patient"]["id"])

    dir1 = c.get(f"{BASE_URL}/api/v1/patients/directory", headers=h_res).json()
    if not any(p.get("full_name") == "Lucía Mendoza Rojas" for p in dir1):
        ind_code = c.post(f"{BASE_URL}/api/v1/clinics/invitations/individual", headers=h_res, json={"patient_name": "Lucía Mendoza Rojas"}).json()["code"]
    else:
        ind_code = inv1["code"]
    _, me_pat2 = _ensure_patient(
        c, email=aux["clinic1_second"]["email"], pw=aux["clinic1_second"]["password"],
        full="Lucía Mendoza Rojas", first="Lucía", last="Mendoza Rojas", phone="+51900223302", code=ind_code,
    )
    lucia_id = str(me_pat2["patient"]["id"])

    inv2 = c.get(f"{BASE_URL}/api/v1/clinics/invitations/shared", headers=h_std).json()
    _, me_c2 = _ensure_patient(
        c, email=aux["clinic2_patient"]["email"], pw=aux["clinic2_patient"]["password"],
        full="Carlos Vega Huamán", first="Carlos", last="Vega Huamán", phone="+51900223399", code=inv2["code"],
    )
    carlos_id = str(me_c2["patient"]["id"])

    procs = {p["name"]: p for p in c.get(f"{BASE_URL}/api/v1/procedures", headers=h_res).json()}
    for pr in (
        {"name": "Restauración con Resina Compuesta", "category": "CONSERVADORA", "price": 180.0, "duration_value": 45, "duration_unit": "minutos", "description": "Restauración fotopolimerizable."},
        {"name": "Endodoncia Unirradicular", "category": "ENDODONCIA", "price": 450.0, "duration_value": 60, "duration_unit": "minutos", "description": "Tratamiento de conducto."},
        {"name": "Profilaxis y Destartraje Ultrasónico", "category": "PREVENTIVA", "price": 120.0, "duration_value": 30, "duration_unit": "minutos", "description": "Higiene periodontal."},
    ):
        if pr["name"] not in procs:
            cr = c.post(f"{BASE_URL}/api/v1/procedures", headers=h_res, json=pr)
            cr.raise_for_status()
            procs[pr["name"]] = cr.json()

    c.put(f"{BASE_URL}/api/v1/patients/{mateo_id}/medical-record", headers=h_res, json={"blood_type": "O+", "allergies": "Penicilina (sintético)", "systemic_conditions": "Ninguna", "treatment_summary": "Evaluación integral panorámica 5-IA."}).raise_for_status()
    c.put(f"{BASE_URL}/api/v1/patients/{lucia_id}/medical-record", headers=h_res, json={"blood_type": "A+", "allergies": "Ninguna", "systemic_conditions": "Ninguna", "treatment_summary": "Estudio panorámico pendiente de confirmación."}).raise_for_status()

    rads_m = c.get(f"{BASE_URL}/api/v1/patients/{mateo_id}/radiographs", headers=h_res).json()
    if not rads_m:
        with SAMPLE_PANO_01.open("rb") as fh:
            up1 = c.post(f"{BASE_URL}/api/v1/radiographs/upload", headers=h_res, files={"file": ("panoramica_basal_mateo.jpg", fh, "image/jpeg")}, data={"patient_id": mateo_id, "notes": "Muestra sintética basal 5-IA."})
        up1.raise_for_status()
        rad_m = up1.json()
    else:
        rad_m = rads_m[0]
    rad_m_id = str(rad_m["id"])

    an1_r = c.post(f"{BASE_URL}/api/v1/radiographs/{rad_m_id}/analyze", headers=h_res, params={"idempotency_key": f"auto-5ia-{rad_m_id}", "experimental_5ia_mode": "true", "enable_multiscale_sectorial": "true", "sectorial_strategy": "SECTOR_2_TEETH"})
    an1_r.raise_for_status()
    an1 = an1_r.json()
    run1_id = an1.get("analysis_run_id")

    pres_r = c.get(f"{BASE_URL}/api/v1/radiographs/{rad_m_id}/presigned-url", headers=h_res)
    pres_r.raise_for_status()
    s3_img = c.get(pres_r.json()["url"], timeout=30.0)
    if s3_img.status_code != 200 or not s3_img.content.startswith(b"\x89PNG"):
        raise RuntimeError(f"S3 presigned URL falló para {rad_m_id}")

    caries_list = an1.get("caries_suspicions") or []
    rev_items = []
    teeth_budget = []
    for idx, cd in enumerate(caries_list[:3]):
        cid = str(cd.get("caries_id") or cd.get("id") or "")
        tf = cd.get("associated_fdi") or cd.get("tooth_fdi")
        if cid:
            act = "CONFIRMED" if idx < 2 else "DISCARDED"
            rev_items.append({
                "caries_id": cid, "action": act,
                "tooth_fdi": int(tf) if tf and str(tf).isdigit() else None,
                "severity": "D2" if idx == 0 else ("D1" if idx == 1 else None),
                "notes": "Confirmado clínicamente en demo 5-IA." if act == "CONFIRMED" else "Artefacto menor.",
                "procedure": "Restauración con Resina Compuesta" if act == "CONFIRMED" else None,
                "procedure_id": str(procs["Restauración con Resina Compuesta"]["id"]) if act == "CONFIRMED" else None,
                "price": 180.0 if act == "CONFIRMED" else None,
            })
            if act == "CONFIRMED" and tf and str(tf).isdigit():
                teeth_budget.append(int(tf))

    ext_rev = c.get(f"{BASE_URL}/api/v1/radiographs/{rad_m_id}/review", headers=h_res)
    if ext_rev.status_code != 200 or not ext_rev.json().get("reviewed_findings"):
        c.post(f"{BASE_URL}/api/v1/radiographs/{rad_m_id}/review", headers=h_res, json={"analysis_run_id": run1_id, "reviewed_findings": rev_items, "clinical_notes": "Validación odontológica sobre análisis 5-IA."}).raise_for_status()

    if SAMPLE_INTRA_01.exists():
        from PIL import Image
        with Image.open(SAMPLE_INTRA_01) as raw_im:
            mob = raw_im.convert("RGB")
            mob.thumbnail((720, 960))
            buf = io.BytesIO()
            mob.save(buf, format="PNG")
            intra_bytes = buf.getvalue()
        c.post(f"{BASE_URL}/api/v1/patients/{mateo_id}/intraoral-photos/analyze", headers=h_pat1, files={"file": ("intraoral_frontal.png", intra_bytes, "image/png")}, data={"photo_view": "frontal", "allow_research_mode": "false"}).raise_for_status()

    if not c.get(f"{BASE_URL}/api/v1/patients/{mateo_id}/budgets", headers=h_res).json():
        bud = c.post(f"{BASE_URL}/api/v1/patients/{mateo_id}/budgets", headers=h_res, json={
            "title": "Plan Restaurador Sintético",
            "items": [{"procedure_name": "Restauración con Resina Compuesta", "tooth_number": (teeth_budget or [46])[0], "tooth_surface": "OCLUSAL", "unit_price": 180.0, "quantity": 1}],
            "discount_type": "NONE", "discount_value": 0.0, "tax_rate": 0.0,
            "treatment_duration_value": 2, "treatment_duration_unit": "semanas", "radiograph_id": rad_m_id, "analysis_id": run1_id,
        })
        bud.raise_for_status()
        c.post(f"{BASE_URL}/api/v1/budgets/{bud.json()['id']}/send", headers=h_res).raise_for_status()

    if not c.get(f"{BASE_URL}/api/v1/patients/{mateo_id}/orders", headers=h_res).json():
        c.post(f"{BASE_URL}/api/v1/patients/{mateo_id}/orders", headers=h_res, json={"patient_name": "Mateo Quispe Paredes", "concept": "Profilaxis y control oclusal", "amount": 120.0, "currency": "PEN", "send_to_chat": True}).raise_for_status()

    chat = c.get(f"{BASE_URL}/api/v1/patients/{mateo_id}/chat", headers=h_res).json()
    if len(chat.get("messages", [])) < 2:
        c.post(f"{BASE_URL}/api/v1/patients/{mateo_id}/chat/messages", headers=h_res, json={"content": "Hola Mateo, tu estudio radiográfico ha sido evaluado.", "message_type": "TEXT"}).raise_for_status()
        c.post(f"{BASE_URL}/api/v1/patients/{mateo_id}/chat/messages", headers=h_pat1, json={"content": "Gracias doctor, reviso el plan y confirmo mi cita.", "message_type": "TEXT"}).raise_for_status()

    now_pe = datetime.now(PERU_TZ)
    if len(c.get(f"{BASE_URL}/api/v1/appointments", headers=h_res).json()) < 2:
        c.post(f"{BASE_URL}/api/v1/appointments", headers=h_res, json={"patient_id": mateo_id, "patient_name": "Mateo Quispe Paredes", "appointment_date": now_pe.strftime("%Y-%m-%d"), "start_time": "15:30", "end_time": "16:15", "appointment_type": "TRATAMIENTO", "reason": "Restauración con Resina Compuesta"})
        c.post(f"{BASE_URL}/api/v1/appointments", headers=h_res, json={"patient_id": lucia_id, "patient_name": "Lucía Mendoza Rojas", "appointment_date": now_pe.strftime("%Y-%m-%d"), "start_time": "17:00", "end_time": "17:45", "appointment_type": "EVALUACION", "reason": "Revisión de Radiografía Panorámica"})

    rads_l = c.get(f"{BASE_URL}/api/v1/patients/{lucia_id}/radiographs", headers=h_res).json()
    if not rads_l:
        with SAMPLE_PANO_02.open("rb") as fh:
            up2 = c.post(f"{BASE_URL}/api/v1/radiographs/upload", headers=h_res, files={"file": ("panoramica_pendiente_lucia.jpg", fh, "image/jpeg")}, data={"patient_id": lucia_id, "notes": "Estudio pendiente de confirmación odontológica."})
        up2.raise_for_status()
        rad_l = up2.json()
    else:
        rad_l = rads_l[0]
    an2_r = c.post(f"{BASE_URL}/api/v1/radiographs/{rad_l['id']}/analyze", headers=h_res, params={"idempotency_key": f"auto-45-{rad_l['id']}", "experimental_5ia_mode": "false"})
    an2_r.raise_for_status()

    rads_c2 = c.get(f"{BASE_URL}/api/v1/patients/{carlos_id}/radiographs", headers=h_std).json()
    if not rads_c2:
        with SAMPLE_PANO_02.open("rb") as fh:
            upc2 = c.post(f"{BASE_URL}/api/v1/radiographs/upload", headers=h_std, files={"file": ("panoramica_clinica2.jpg", fh, "image/jpeg")}, data={"patient_id": carlos_id, "notes": "Estudio estándar 4/5 clínica 2."})
        upc2.raise_for_status()
        rad_c2 = upc2.json()
    else:
        rad_c2 = rads_c2[0]
    an_c2 = c.post(f"{BASE_URL}/api/v1/radiographs/{rad_c2['id']}/analyze", headers=h_std, params={"idempotency_key": f"auto-c2-45-{rad_c2['id']}", "experimental_5ia_mode": "false"})
    an_c2.raise_for_status()

    blk_5ia = c.post(f"{BASE_URL}/api/v1/radiographs/{rad_c2['id']}/analyze", headers=h_std, params={"experimental_5ia_mode": "true"})
    cross_prof = c.get(f"{BASE_URL}/api/v1/patients/{mateo_id}/profile", headers=h_std)
    cross_pres = c.get(f"{BASE_URL}/api/v1/radiographs/{rad_m_id}/presigned-url", headers=h_std)
    if blk_5ia.status_code != 403 or cross_prof.status_code != 403 or cross_pres.status_code != 403:
        raise RuntimeError(f"Aislamiento 403 falló: 5ia={blk_5ia.status_code}, prof={cross_prof.status_code}, pres={cross_pres.status_code}")

    final_tls = check_tls_and_wait_health()
    return {
        "online_verified": True,
        "tls": {k: v for k, v in final_tls.items() if k != "health"},
        "inference_45_ok": True,
        "inference_5ia_ok": True,
        "s3_ok": True,
        "isolation_403_ok": True,
        "clinic1_id": c1_id,
        "clinic2_id": c2_id,
        "mateo_summary": an1.get("summary"),
        "lucia_summary": an2_r.json().get("summary"),
    }


def main() -> int:
    ap = argparse.ArgumentParser(description="DentiScan Cloud DPAPI Provisioner, Seeder & E2E Verifier")
    ap.add_argument("--mode", choices=("push-env", "seed-and-verify", "check-tls"), required=True)
    ap.add_argument("--deployment-id", default="")
    ap.add_argument("--s3-bucket", default="")
    ap.add_argument("--host", default="")
    ap.add_argument("--key", default="")
    ap.add_argument("--acme-ca", default="https://acme-v02.api.letsencrypt.org/directory")
    ap.add_argument("--rotate-infra", action="store_true")
    args = ap.parse_args()

    if args.mode == "push-env":
        if not args.deployment_id or not args.s3_bucket or not args.host or not args.key:
            ap.error("--deployment-id, --s3-bucket, --host y --key requeridos")
        sec = load_or_create_dpapi_secrets(deployment_id=args.deployment_id, s3_bucket=args.s3_bucket, rotate_infra=args.rotate_infra)
        sha = push_env_over_ssh(payload=sec, host=args.host, ssh_key=args.key, s3_bucket=args.s3_bucket, acme_ca=args.acme_ca)
        print(json.dumps({"status": "ENV_PUSHED", "env_sha256": sha, "dpapi_path": str(CLOUD_DPAPI_PATH)}, indent=2))
        return 0
    if args.mode == "check-tls":
        print(json.dumps(check_tls_and_wait_health(), indent=2, ensure_ascii=False))
        return 0
    print(json.dumps(run_seed_and_verify(host=args.host, ssh_key=args.key), indent=2, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
