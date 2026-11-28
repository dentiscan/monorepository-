#!/usr/bin/env bash
set -euo pipefail

# Restauracion reproducible en base temporal o destino autorizado previo a corte
if [ "$#" -lt 1 ]; then
  echo "Uso: $0 <ruta_al_archivo.dump> [nombre_bd_destino]"
  exit 2
fi

DUMP_FILE="$1"
TARGET_DB="${2:-dentiscan_cloud_restore_verify}"
PG_CONTAINER="${PG_CONTAINER:-dentiscan-cloud-postgres}"
PG_USER="${POSTGRES_USER:-dentiscan_admin}"

if [ ! -f "${DUMP_FILE}" ]; then
  echo "Error: dump no encontrado: ${DUMP_FILE}"
  exit 1
fi

echo "==> [Restore Cloud DB] Copiando ${DUMP_FILE} al contenedor..."
docker cp "${DUMP_FILE}" "${PG_CONTAINER}:/tmp/restore_target.dump"
docker exec "${PG_CONTAINER}" psql -U "${PG_USER}" -d postgres -c "DROP DATABASE IF EXISTS ${TARGET_DB};"
docker exec "${PG_CONTAINER}" psql -U "${PG_USER}" -d postgres -c "CREATE DATABASE ${TARGET_DB} OWNER ${PG_USER};"
docker exec "${PG_CONTAINER}" pg_restore -U "${PG_USER}" -d "${TARGET_DB}" --no-owner --role="${PG_USER}" "/tmp/restore_target.dump"
docker exec "${PG_CONTAINER}" rm -f /tmp/restore_target.dump

echo "==> [Restore Cloud DB] Conteo de tablas restauradas en ${TARGET_DB}:"
docker exec "${PG_CONTAINER}" psql -U "${PG_USER}" -d "${TARGET_DB}" -At -c \
  "SELECT count(*) FROM information_schema.tables WHERE table_schema IN ('saga_schema','identity_schema','professional_schema','clinic_schema','subscription_schema');"
