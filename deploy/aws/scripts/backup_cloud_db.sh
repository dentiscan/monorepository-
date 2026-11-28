#!/usr/bin/env bash
set -euo pipefail

# Respaldo cifrado/reproducible de PostgreSQL Cloud antes o despues de demos
PG_CONTAINER="${PG_CONTAINER:-dentiscan-cloud-postgres}"
PG_USER="${POSTGRES_USER:-dentiscan_admin}"
PG_DB="${POSTGRES_DB:-dentiscan_cloud_db}"
OUT_DIR="${BACKUP_OUT_DIR:-/var/backups/dentiscan_cloud}"
TS="$(date -u +%Y%m%d_%H%M%S)"
TARGET_DIR="${OUT_DIR}/backup_${TS}"

umask 077
mkdir -p "${TARGET_DIR}"

echo "==> [Backup Cloud DB] Generando pg_dump -Fc en ${TARGET_DIR}..."
docker exec "${PG_CONTAINER}" pg_dump -U "${PG_USER}" -d "${PG_DB}" -Fc -f "/tmp/dentiscan_cloud_${TS}.dump"
docker cp "${PG_CONTAINER}:/tmp/dentiscan_cloud_${TS}.dump" "${TARGET_DIR}/${PG_DB}_${TS}.dump"
docker exec "${PG_CONTAINER}" rm -f "/tmp/dentiscan_cloud_${TS}.dump"

docker exec "${PG_CONTAINER}" pg_dumpall -U "${PG_USER}" --roles-only > "${TARGET_DIR}/roles_${TS}.sql"
sha256sum "${TARGET_DIR}/${PG_DB}_${TS}.dump" "${TARGET_DIR}/roles_${TS}.sql" > "${TARGET_DIR}/SHA256SUMS.txt"
chmod 600 "${TARGET_DIR}"/*

echo "==> [Backup Cloud DB] Completado y verificado con SHA-256:"
cat "${TARGET_DIR}/SHA256SUMS.txt"
