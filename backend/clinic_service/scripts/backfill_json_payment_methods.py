"""
Script de Backfill Idempotente y Seguro de Métodos de Pago Prototipo JSON hacia PostgreSQL.
Cumple con las directrices del Product Owner:
- Preserva el archivo JSON original intacto (cero mutaciones o borrados).
- Clasifica métodos prototipo sin token bancario oficial como status = 'LEGACY_UNVERIFIED'.
- Asigna provider_token = NULL para métodos no verificados (cero invención de tokens).
- Soporte para modo simulación (--dry-run).
- Idempotencia: previene duplicados en ejecuciones sucesivas.
- Diseñado para ejecutarse en QA (dentiscan_test_db).
"""

import os
import sys
import json
import uuid
import argparse
from urllib.parse import urlparse
import psycopg2
from datetime import datetime, timezone


def assert_safe_backfill_target(db_url: str) -> None:
    """Bloquea ejecucion de backfill sobre dentiscan_db o hosts/puertos de Principal."""
    norm = (db_url or "").strip().replace("postgresql+psycopg2://", "postgresql://", 1)
    parsed = urlparse(norm)
    host = (parsed.hostname or "").lower()
    db_name = parsed.path.lstrip("/")
    if not host or not db_name or db_name == "dentiscan_db" or host == "dentiscan-postgres":
        raise SystemExit(f"BLOQUEO SEGURIDAD BACKFILL: Destino '{host}/{db_name}' no autorizado. Use dentiscan_test_db.")
    if db_name not in {"dentiscan_test_db", "dentiscan_staging_db", "dentiscan_rehearsal_db"}:
        raise SystemExit(f"BLOQUEO SEGURIDAD BACKFILL: Base '{db_name}' fuera de lista blanca QA/Staging.")


def parse_args():
    parser = argparse.ArgumentParser(description="Backfill seguro de métodos JSON hacia PostgreSQL")
    parser.add_argument("--json-path", default="backend/gateway/data/patient_payment_methods.json", help="Ruta al archivo JSON")
    parser.add_argument("--db-url", required=True, help="Cadena de conexión PostgreSQL (QA)")
    parser.add_argument("--dry-run", action="store_true", help="Ejecutar en modo simulación sin persistir cambios")
    return parser.parse_args()


def to_valid_uuid(val: str) -> str:
    try:
        return str(uuid.UUID(val))
    except (ValueError, AttributeError):
        return str(uuid.uuid5(uuid.NAMESPACE_DNS, str(val)))


def run_backfill(json_path: str, db_url: str, dry_run: bool = False):
    assert_safe_backfill_target(db_url)
    print(f"[{datetime.now().isoformat()}] INICIANDO BACKFILL DE MÉTODOS DE PAGO")
    print(f"Modo: {'DRY-RUN (Simulación sin escrituras)' if dry_run else 'LIVE (Persistencia en base de datos)'}")
    print(f"Archivo JSON fuente: {json_path}")

    if not os.path.exists(json_path):
        print(f"ADVERTENCIA: Archivo JSON no encontrado en {json_path}. Cero registros para importar.")
        return {"total": 0, "inserted": 0, "skipped": 0, "legacy_unverified": 0}

    with open(json_path, "r", encoding="utf-8") as f:
        data = json.load(f)

    conn = psycopg2.connect(db_url)
    cur = conn.cursor()

    stats = {
        "users_processed": 0,
        "records_read": 0,
        "inserted": 0,
        "skipped_duplicate": 0,
        "legacy_unverified": 0,
        "active_verified": 0,
    }

    for user_key, methods in data.items():
        user_uuid = to_valid_uuid(user_key)
        stats["users_processed"] += 1

        for m in methods:
            stats["records_read"] += 1
            m_type = (m.get("type") or "TARJETA").upper().strip()
            norm_type = "TARJETA" if m_type in ("CARD", "TARJETA") else "YAPE"

            # Detección de autenticidad: prototipos no poseen token Culqi auténtico
            raw_token = m.get("provider_token")
            has_authentic_token = bool(raw_token and raw_token.startswith(("crd_", "ype_")) and len(raw_token) > 20)

            if has_authentic_token:
                m_status = "ACTIVE"
                p_token = raw_token
                stats["active_verified"] += 1
            else:
                m_status = "LEGACY_UNVERIFIED"
                p_token = None
                stats["legacy_unverified"] += 1

            # Comprobar idempotencia: ¿existe ya un registro para este usuario y tipo o ID?
            method_uuid = to_valid_uuid(m.get("id") or str(uuid.uuid4()))
            cur.execute("""
                SELECT id FROM clinic_schema.patient_payment_methods
                WHERE id = %s OR (user_id = %s AND type = %s AND status = %s);
            """, (method_uuid, user_uuid, norm_type, m_status))
            
            if cur.fetchone():
                stats["skipped_duplicate"] += 1
                continue

            # Mapeo de campos sanitizados
            brand = m.get("brand") or ("Visa" if norm_type == "TARJETA" else None)
            last_four = m.get("last_four")
            holder = m.get("holder") or m.get("holder_name")
            exp_m = m.get("exp_month")
            exp_y = m.get("exp_year")
            phone = m.get("phone_number")
            subtype = m.get("subtype") or ("Autopago" if norm_type == "YAPE" else None)

            if not dry_run:
                cur.execute("""
                    INSERT INTO clinic_schema.patient_payment_methods (
                        id, user_id, patient_id, type, provider, provider_token,
                        brand, last_four, holder_name, exp_month, exp_year,
                        phone_number, yape_subtype, status, created_at, updated_at
                    ) VALUES (
                        %s, %s, %s, %s, 'CULQI', %s,
                        %s, %s, %s, %s, %s,
                        %s, %s, %s, NOW(), NOW()
                    );
                """, (
                    method_uuid, user_uuid, user_uuid, norm_type, p_token,
                    brand, last_four, holder, exp_m, exp_y,
                    phone, subtype, m_status
                ))

            stats["inserted"] += 1

    if not dry_run:
        conn.commit()
    else:
        conn.rollback()

    cur.close()
    conn.close()

    print("\n" + "=" * 50)
    print("REPORTE DE RESULTADOS DE BACKFILL")
    print("=" * 50)
    print(f"Usuarios evaluados:         {stats['users_processed']}")
    print(f"Registros leídos en JSON:   {stats['records_read']}")
    print(f"Insertados en PostgreSQL:   {stats['inserted']}")
    print(f" - Como LEGACY_UNVERIFIED:  {stats['legacy_unverified']}")
    print(f" - Como ACTIVE (verificado):{stats['active_verified']}")
    print(f"Duplicados omitidos:        {stats['skipped_duplicate']}")
    print("Archivo JSON original conservado al 100% sin mutaciones.")
    print("=" * 50 + "\n")

    return stats


if __name__ == "__main__":
    args = parse_args()
    run_backfill(args.json_path, args.db_url, dry_run=args.dry_run)

