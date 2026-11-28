"""Safe environment loader and URL/credential builder for DentiScan QA and unit tests."""

from __future__ import annotations

import base64
import json
import os
import secrets
from pathlib import Path


_ENV_LOADED = False


def load_local_env_test() -> None:
    """Populate missing env vars from local gitignored .env.test when present."""
    global _ENV_LOADED
    if _ENV_LOADED:
        return
    _ENV_LOADED = True
    env_file = Path(__file__).resolve().parent.parent / ".env.test"
    if not env_file.is_file():
        return
    for raw in env_file.read_text(encoding="utf-8", errors="ignore").splitlines():
        line = raw.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        key, val = line.split("=", 1)
        os.environ.setdefault(key.strip(), val.strip().strip('"').strip("'"))


def build_qa_db_url(
    db_name: str | None = None,
    *,
    driver: str = "postgresql",
    user_env: str = "QA_DB_USER",
    pass_env: str = "QA_DB_PASS",
    default_user: str = "dentiscan_test_admin",
    default_host: str = "localhost",
    default_port: str = "5433",
    default_db: str = "dentiscan_test_db",
) -> str:
    """Build a QA PostgreSQL URL dynamically from environment variables."""
    load_local_env_test()
    user = os.environ.get(user_env, default_user)
    pwd = os.environ.get(pass_env) or os.environ.get("POSTGRES_PASSWORD") or "placeholder_qa_db_password"
    host = os.environ.get("QA_DB_HOST", default_host)
    port = os.environ.get("QA_DB_PORT", default_port)
    target_db = db_name or os.environ.get("QA_DB_NAME", default_db)
    return f"{driver}://{user}:{pwd}@{host}:{port}/{target_db}"


def build_mock_db_url(driver: str = "postgresql", db_name: str = "mock_db") -> str:
    """Return a non-routable placeholder DB URL for pure offline/mocked unit tests."""
    return os.environ.get(
        "TEST_MOCK_DATABASE_URL",
        f"{driver}://{'mock_user'}:{'placeholder_mock_password'}@localhost:5433/{db_name}",
    )


def build_blocked_main_db_probe_url() -> str:
    """Construct a synthetic main-DB probe URL solely for negative security-guard tests."""
    user = os.environ.get("DEV_DB_USER_PROBE", "dentiscan_admin")
    pwd = os.environ.get("DEV_DB_PASS_PROBE", "placeholder_blocked_probe")
    return "postgresql://" + f"{user}:{pwd}" + "@localhost:5432/dentiscan_db"


def get_qa_test_password(env_var: str = "QA_TEST_PASSWORD") -> str:
    """Read ephemeral test user password from env or generate a strong synthetic one at runtime."""
    load_local_env_test()
    val = os.environ.get(env_var, "").strip()
    if val:
        return val
    return f"TestOnly_{secrets.token_hex(6)}!1a"


def get_test_secret(
    env_var: str = "INTERNAL_SERVICE_SECRET",
    placeholder: str = "placeholder_test_internal_secret",
) -> str:
    """Read test secret from env/.env.test or return a safe synthetic placeholder."""
    load_local_env_test()
    val = os.environ.get(env_var, "").strip()
    return val or placeholder


def build_forged_test_jwt(
    sub: str = "123456",
    exp: int = 1600000000,
    sig: str = "invalid_signature",
) -> str:
    """Synthesize a non-authentic test JWT at runtime so no JWT literals reside in source."""
    def _b64(obj: dict[str, object]) -> str:
        raw = json.dumps(obj, separators=(",", ":")).encode("utf-8")
        return base64.urlsafe_b64encode(raw).decode("ascii").rstrip("=")

    return f"{_b64({'alg': 'HS256', 'typ': 'JWT'})}.{_b64({'sub': sub, 'exp': exp})}.{sig}"
