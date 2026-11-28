"""
Guardas estrictas de seguridad para scripts QA y de pruebas de DentiScan.
Impiden que scripts automatizados o de escritura apunten accidentalmente al Stack Principal
(:8000, dentiscan-postgres o dentiscan_db) usando validacion multicriterio:
esquema, host, puerto, nombre real de base de datos, identidad de entorno y modo de ejecucion.
"""

from __future__ import annotations

import os
from urllib.parse import urlparse

import httpx

ALLOWED_HOSTS = {"127.0.0.1", "localhost", "10.0.2.2"}
FORBIDDEN_MAIN_HOSTS = {"dentiscan-postgres", "dentiscan-gateway", "dentiscan-clinic"}
ALLOWED_QA_DB_NAMES = {"dentiscan_test_db", "test_isolated_o090_db"}
ALLOWED_STAGING_DB_NAMES = {"dentiscan_staging_db", "dentiscan_rehearsal_db"}


def assert_safe_qa_api(
    base_url: str,
    *,
    allow_staging: bool = False,
    require_live_health: bool = True,
) -> dict:
    """
    Valida estrictamente que base_url apunte exclusivamente a QA (:8005)
    o Staging expresamente autorizado (:8009). Rechaza Principal (:8000) siempre.
    """
    parsed = urlparse((base_url or "").strip())
    scheme = (parsed.scheme or "").lower()
    host = (parsed.hostname or "").lower()
    port = parsed.port

    if scheme not in {"http", "https"} or not host or port is None:
        raise RuntimeError(f"BLOQUEO QA: URL invalida o sin puerto explicito: {base_url!r}")

    if host in FORBIDDEN_MAIN_HOSTS or host not in ALLOWED_HOSTS:
        raise RuntimeError(f"BLOQUEO QA: Host no autorizado para pruebas automatizadas: {host!r}")

    if port == 8000:
        raise RuntimeError("BLOQUEO QA: Prohibido ejecutar pruebas QA/escrituras sobre Gateway Principal (:8000).")

    if port == 8005:
        target_mode = "qa"
    elif port == 8009 and allow_staging and os.getenv("DENTISCAN_TARGET_ENV", "").lower() in {"staging", "rehearsal"}:
        target_mode = "staging"
    else:
        raise RuntimeError(
            f"BLOQUEO QA: Puerto {port} no autorizado (esperado :8005 QA, o :8009 Staging con DENTISCAN_TARGET_ENV=staging)."
        )

    health_info = {"mode": target_mode, "host": host, "port": port, "health_checked": False}
    if require_live_health:
        health_url = f"{scheme}://{host}:{port}/health"
        try:
            resp = httpx.get(health_url, timeout=4.0)
            if resp.status_code != 200:
                raise RuntimeError(f"Healthcheck HTTP {resp.status_code} en {health_url}")
            data = resp.json()
        except Exception as exc:
            raise RuntimeError(f"BLOQUEO QA: No se pudo validar identidad viva en {health_url}: {exc}") from exc

        guard = data.get("experimental_5ia_qa_guard") or {}
        env_val = str(guard.get("dentiscan_env") or data.get("environment") or "").lower()
        if env_val in {"production", "prod"}:
            raise RuntimeError(f"BLOQUEO QA: El endpoint {health_url} reporto entorno '{env_val}'.")
        if target_mode == "qa" and env_val not in {"testing", "qa"}:
            raise RuntimeError(
                f"BLOQUEO QA: Puerto :8005 reporto dentiscan_env='{env_val}' (esperado 'testing'/'qa'). Abortando."
            )
        health_info["health_checked"] = True
        health_info["dentiscan_env"] = env_val
    return health_info


def assert_safe_qa_db(
    db_url: str,
    *,
    allow_staging_db: bool = False,
    allow_isolated_db: bool = True,
    verify_connection: bool = False,
) -> dict:
    """
    Valida host, puerto, nombre real de base de datos y sesion activa (si verify_connection=True).
    Rechaza incondicionalmente dentiscan_db, puerto 5432 en localhost/dentiscan-postgres, etc.
    """
    raw = (db_url or "").strip()
    if not raw:
        raise RuntimeError("BLOQUEO DB: DATABASE_URL vacia o no definida.")

    norm_url = raw.replace("postgresql+psycopg2://", "postgresql://", 1)
    parsed = urlparse(norm_url)
    scheme = (parsed.scheme or "").lower()
    host = (parsed.hostname or "").lower()
    port = parsed.port
    db_name = parsed.path.lstrip("/")

    if not scheme.startswith("postgres") or not host or not db_name:
        raise RuntimeError("BLOQUEO DB: Cadena PostgreSQL invalida (se requiere host y base de datos explicitos).")

    if db_name == "dentiscan_db":
        raise RuntimeError("BLOQUEO DB: Acceso prohibido — destino es la base de datos Principal 'dentiscan_db'.")

    if host in FORBIDDEN_MAIN_HOSTS:
        raise RuntimeError(f"BLOQUEO DB: Host de pila Principal prohibido para scripts de prueba: {host!r}")

    allowed_dbs = set(ALLOWED_QA_DB_NAMES)
    if allow_staging_db and os.getenv("DENTISCAN_TARGET_ENV", "").lower() in {"staging", "rehearsal"}:
        allowed_dbs |= ALLOWED_STAGING_DB_NAMES
    if not allow_isolated_db:
        allowed_dbs.discard("test_isolated_o090_db")

    if db_name not in allowed_dbs:
        raise RuntimeError(f"BLOQUEO DB: Base de datos '{db_name}' fuera de la lista blanca QA/Staging: {sorted(allowed_dbs)}")

    # Validar pareja host/puerto
    if host in {"127.0.0.1", "localhost"}:
        allowed_ports = {5433}
        if allow_staging_db:
            allowed_ports.add(5434)
            if os.getenv("DENTISCAN_TARGET_ENV", "").lower() == "rehearsal":
                allowed_ports.add(5435)
        if port not in allowed_ports:
            raise RuntimeError(
                f"BLOQUEO DB: Puerto local {port} no autorizado para pruebas (nunca usar :5432 local). Permitidos: {sorted(allowed_ports)}"
            )
    elif host == "dentiscan-postgres-test":
        if port not in {None, 5432} or db_name != "dentiscan_test_db":
            raise RuntimeError("BLOQUEO DB: Host dentiscan-postgres-test requiere dentiscan_test_db.")
    elif host in {"dentiscan-postgres-staging", "postgres"} and (allow_staging_db or db_name == "test_isolated_o090_db"):
        pass
    else:
        raise RuntimeError(f"BLOQUEO DB: Combinacion host='{host}', port={port} no autorizada.")

    info = {"host": host, "port": port, "database": db_name, "verified_live": False}
    if verify_connection:
        import psycopg2

        conn = psycopg2.connect(norm_url)
        try:
            with conn.cursor() as cur:
                cur.execute("SELECT current_database(), inet_server_port(), current_user;")
                actual_db, server_port, actual_user = cur.fetchone()
            if actual_db == "dentiscan_db" or actual_db not in allowed_dbs:
                raise RuntimeError(f"BLOQUEO DB EN VIVO: current_database()='{actual_db}' no permitido.")
            info.update({"verified_live": True, "current_database": actual_db, "server_port": server_port, "user": actual_user})
        finally:
            conn.close()
    return info
