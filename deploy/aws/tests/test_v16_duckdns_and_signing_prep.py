"""Pruebas V16 de preparacion segura DuckDNS, Caddy, Gateway y APK Cloud (sin recursos AWS)."""

from __future__ import annotations

import io
import os
from pathlib import Path
import sys
import urllib.error

import pytest


REPO_ROOT = Path(__file__).resolve().parents[3]
AWS_DEPLOY_DIR = REPO_ROOT / "deploy" / "aws"
SCRIPTS_DIR = AWS_DEPLOY_DIR / "scripts"
GATEWAY_DIR = REPO_ROOT / "backend" / "gateway"
sys.path.insert(0, str(SCRIPTS_DIR))
sys.path.insert(0, str(GATEWAY_DIR))

import build_cloud_apk  # noqa: E402
import package_ec2_bundle  # noqa: E402
import update_duckdns  # noqa: E402


class _FakeHttpResponse:
    def __init__(self, body: str, status: int = 200) -> None:
        self._raw = body.encode("utf-8")
        self.status = status

    def read(self) -> bytes:
        return self._raw

    def __enter__(self) -> "_FakeHttpResponse":
        return self

    def __exit__(self, exc_type, exc, tb) -> None:
        return None


def test_update_duckdns_refuses_literal_token_cli_flag() -> None:
    parser = update_duckdns.build_parser()
    with pytest.raises(SystemExit):
        parser.parse_args(["--domain", "dentiscan-peru", "--ip", "54.1.2.3", "--token", "secret"])
    assert parser.get_default("domain") == "dentiscan-peru.duckdns.org"


def test_normalize_domain_and_public_ipv4_validation() -> None:
    assert update_duckdns.normalize_duckdns_domain("dentiscan-peru") == (
        "dentiscan-peru",
        "dentiscan-peru.duckdns.org",
    )
    assert update_duckdns.normalize_duckdns_domain("https://dentiscan-peru.duckdns.org/") == (
        "dentiscan-peru",
        "dentiscan-peru.duckdns.org",
    )
    with pytest.raises(ValueError):
        update_duckdns.normalize_duckdns_domain("invalid domain with spaces")

    assert update_duckdns.validate_public_ipv4("54.81.200.10") == "54.81.200.10"
    for forbidden_ip in ("127.0.0.1", "10.0.2.2", "192.168.1.50", "169.254.169.254", "0.0.0.0"):
        with pytest.raises(ValueError):
            update_duckdns.validate_public_ipv4(forbidden_ip)


def test_update_duckdns_uses_get_and_redacts_token_on_error() -> None:
    secret_tok = "11112222-3333-4444-5555-666677778888"
    captured: dict[str, object] = {}

    def ok_opener(req, timeout=15.0):
        captured["url"] = req.full_url
        captured["method"] = req.get_method()
        return _FakeHttpResponse("OK\n54.81.200.10\nUPDATED", 200)

    res = update_duckdns.update_duckdns_record(
        subdomain="dentiscan-peru.duckdns.org",
        token=secret_tok,
        ip="54.81.200.10",
        opener=ok_opener,
    )
    assert res["status"] == "OK"
    assert res["fqdn"] == "dentiscan-peru.duckdns.org"
    assert captured["method"] == "GET"
    assert str(captured["url"]).startswith("https://www.duckdns.org/update?")
    assert f"token={secret_tok}" in str(captured["url"])

    def ko_opener(req, timeout=15.0):
        return _FakeHttpResponse(f"KO\ntoken={secret_tok} literal={secret_tok}", 200)

    with pytest.raises(RuntimeError) as exc_info:
        update_duckdns.update_duckdns_record(
            subdomain="dentiscan-peru",
            token=secret_tok,
            ip="54.81.200.10",
            opener=ko_opener,
        )
    msg = str(exc_info.value)
    assert secret_tok not in msg
    assert "***REDACTED***" in msg

    def http_err_opener(req, timeout=15.0):
        raise urllib.error.HTTPError(req.full_url, 405, f"Method Not Allowed token={secret_tok}", None, None)

    with pytest.raises(RuntimeError) as http_exc:
        update_duckdns.update_duckdns_record(
            subdomain="dentiscan-peru",
            token=secret_tok,
            clear=True,
            opener=http_err_opener,
        )
    http_msg = str(http_exc.value)
    assert secret_tok not in http_msg
    assert "405" in http_msg


def test_load_secret_supports_stdin_file_env_without_dpapi(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    tok_file = tmp_path / "tok.txt"
    tok_file.write_text("file-tok-0000-1111\n", encoding="utf-8")
    sub, fqdn, tok = update_duckdns.load_duckdns_secret(
        dpapi_path=tmp_path / "missing.dpapi",
        token_env="UNSET_DUCK_ENV",
        token_file=str(tok_file),
    )
    assert (sub, fqdn, tok) == ("dentiscan-peru", "dentiscan-peru.duckdns.org", "file-tok-0000-1111")

    monkeypatch.setenv("DS_TEST_DUCK_TOKEN", "env-tok-0000-2222")
    sub2, fqdn2, tok2 = update_duckdns.load_duckdns_secret(
        domain="dentiscan-peru",
        dpapi_path=tmp_path / "missing.dpapi",
        token_env="DS_TEST_DUCK_TOKEN",
    )
    assert (sub2, fqdn2, tok2) == ("dentiscan-peru", "dentiscan-peru.duckdns.org", "env-tok-0000-2222")

    monkeypatch.setattr(sys, "stdin", io.StringIO("stdin-tok-0000-3333\n"))
    sub3, fqdn3, tok3 = update_duckdns.load_duckdns_secret(
        domain="dentiscan-peru",
        dpapi_path=tmp_path / "missing.dpapi",
        token_stdin=True,
    )
    assert (sub3, fqdn3, tok3) == ("dentiscan-peru", "dentiscan-peru.duckdns.org", "stdin-tok-0000-3333")


def test_wait_dns_propagation_matches_expected_ip() -> None:
    attempts = {"n": 0}

    def fake_resolver(_fqdn: str) -> list[str]:
        attempts["n"] += 1
        return [] if attempts["n"] < 2 else ["54.81.200.10"]

    res = update_duckdns.wait_dns_propagation(
        "dentiscan-peru.duckdns.org",
        "54.81.200.10",
        timeout_s=10,
        interval_s=0.1,
        resolver=fake_resolver,
        sleeper=lambda _s: None,
    )
    assert res["propagated"] is True
    assert res["resolved_ipv4"] == ["54.81.200.10"]

    skip_res = update_duckdns.update_duckdns_record(
        subdomain="dentiscan-peru.duckdns.org",
        token="11112222-3333-4444-5555-666677778888",
        clear=True,
        expected_current_ip="54.81.200.10",
        resolver=lambda _fqdn: ["198.51.100.99"],
        opener=lambda _req, timeout=15.0: (_ for _ in ()).throw(AssertionError("No debe limpiar otro despliegue")),
    )
    assert skip_res["status"] == "SKIPPED_IP_MISMATCH"
    assert skip_res["cleared"] is False

    clear_res = update_duckdns.update_duckdns_record(
        subdomain="dentiscan-peru.duckdns.org",
        token="11112222-3333-4444-5555-666677778888",
        clear=True,
        expected_current_ip="54.81.200.10",
        resolver=lambda _fqdn: ["54.81.200.10"],
        opener=lambda _req, timeout=15.0: _FakeHttpResponse("OK\n\nUPDATED", 200),
    )
    assert clear_res["status"] == "OK" and clear_res["cleared"] is True


def test_risk_accepted_by_owner_gate_pathway_in_deploy_script() -> None:
    deploy_src = (SCRIPTS_DIR / "deploy_ec2_demo.sh").read_text(encoding="utf-8")
    assert "RISK_ACCEPTED_BY_OWNER" in deploy_src
    assert "PENDING_UNASSIGNED_NO_TAX_CONFIRMATION" in deploy_src
    assert "OWNER_RISK_ACCEPTANCE_STATEMENT" in deploy_src
    assert "MIN_REQUIRED_CREDITS_USD" in deploy_src


def test_definitive_cloud_domain_and_email_across_caddy_compose_env_gateway_and_apk(tmp_path: Path) -> None:
    caddy = (AWS_DEPLOY_DIR / "Caddyfile").read_text(encoding="utf-8")
    assert "https://dentiscan-peru.duckdns.org" in caddy
    assert "ccbrucea@hotmail.com" in caddy
    assert "example.invalid" not in caddy

    env_ex = (AWS_DEPLOY_DIR / ".env.cloud.example").read_text(encoding="utf-8")
    assert "DENTISCAN_SITE_ADDRESS=https://dentiscan-peru.duckdns.org" in env_ex
    assert "PUBLIC_BASE_URL=https://dentiscan-peru.duckdns.org" in env_ex
    assert "CORS_ALLOWED_ORIGINS=https://dentiscan-peru.duckdns.org" in env_ex
    assert "ACME_EMAIL=ccbrucea@hotmail.com" in env_ex
    assert "example.invalid" not in env_ex

    compose = (AWS_DEPLOY_DIR / "docker-compose.cloud.yml").read_text(encoding="utf-8")
    assert "DENTISCAN_SITE_ADDRESS: ${DENTISCAN_SITE_ADDRESS:-https://dentiscan-peru.duckdns.org}" in compose
    assert "ACME_EMAIL: ${ACME_EMAIL:-ccbrucea@hotmail.com}" in compose
    assert "PUBLIC_BASE_URL: ${PUBLIC_BASE_URL:-https://dentiscan-peru.duckdns.org}" in compose
    assert "CORS_ALLOWED_ORIGINS: ${CORS_ALLOWED_ORIGINS:-https://dentiscan-peru.duckdns.org}" in compose

    plan = build_cloud_apk.resolve_cloud_apk_build_plan(
        key_properties_path=tmp_path / "missing_key.properties",
        keystore_path=tmp_path / "missing.jks",
    )
    assert plan["api_base_url"] == "https://dentiscan-peru.duckdns.org"
    assert plan["dentiscan_profile"] == "cloud-demo-5ia"
    assert plan["https_only"] is True
    assert plan["uses_cleartext_traffic"] is False
    assert "--dart-define=API_BASE_URL=https://dentiscan-peru.duckdns.org" in plan["flutter_cmd"]

    with pytest.raises(ValueError):
        build_cloud_apk.validate_cloud_base_url("http://dentiscan-peru.duckdns.org")
    with pytest.raises(ValueError):
        build_cloud_apk.validate_cloud_base_url("https://dentiscan.duckdns.org")


def test_gateway_cors_origin_policy() -> None:
    cfg_py = (GATEWAY_DIR / "app" / "core" / "config.py").read_text(encoding="utf-8")
    main_py = (GATEWAY_DIR / "app" / "main.py").read_text(encoding="utf-8")
    assert "PUBLIC_BASE_URL" in cfg_py
    assert "CORS_ALLOWED_ORIGINS" in cfg_py
    assert "get_cors_allowed_origins" in cfg_py
    assert "settings.get_cors_allowed_origins()" in main_py

    # Evaluar comportamiento mediante pydantic_settings si esta disponible en el entorno actual
    try:
        from app.core.config import Settings
    except Exception:
        return

    s_cloud = Settings(
        DATABASE_URL="postgresql+psycopg2://u:p@localhost:5432/db",
        PUBLIC_BASE_URL="https://dentiscan-peru.duckdns.org",
        CORS_ALLOWED_ORIGINS="https://dentiscan-peru.duckdns.org",
        _env_file=None,
    )
    assert s_cloud.get_cors_allowed_origins() == ["https://dentiscan-peru.duckdns.org"]

    s_local = Settings(
        DATABASE_URL="postgresql+psycopg2://u:p@localhost:5432/db",
        _env_file=None,
    )
    assert s_local.get_cors_allowed_origins() == ["*"]


def test_bundle_allowlist_and_exclusions_for_v16() -> None:
    plan = package_ec2_bundle.collect_bundle_entries(REPO_ROOT, include_models=False)
    paths = {str(item["path"]) for item in plan["included_files"]}
    assert "deploy/aws/scripts/update_duckdns.py" in paths
    assert "deploy/aws/scripts/build_cloud_apk.py" in paths

    assert package_ec2_bundle.verify_bundle_path("frontend/android/key.properties")[0] is False
    assert package_ec2_bundle.verify_bundle_path("DentiScan_Secure/dentiscan-release.jks")[0] is False
    assert package_ec2_bundle.verify_bundle_path("DentiScan_Secure/duckdns_token.dpapi")[0] is False
    assert package_ec2_bundle.verify_bundle_path("backups/dentiscan-release.jks.enc")[0] is False
    assert package_ec2_bundle.verify_bundle_path("deploy/aws/duckdns_token.dpapi")[0] is False
    assert package_ec2_bundle.verify_bundle_path("deploy/aws/.env.cloud")[0] is False
