#!/usr/bin/env bash
set -euo pipefail

# Inicializa esquemas, roles y aplica migraciones Alembic (0001..0019) en PostgreSQL cloud
COMPOSE_FILE="${COMPOSE_FILE:-deploy/aws/docker-compose.cloud.yml}"
ENV_FILE="${ENV_FILE:-deploy/aws/.env.cloud}"

echo "==> [DentiScan Cloud DB] Verificando salud de PostgreSQL privado..."
docker compose -f "${COMPOSE_FILE}" --env-file "${ENV_FILE}" up -d postgres

for i in $(seq 1 30); do
  if docker exec dentiscan-cloud-postgres pg_isready -U "${POSTGRES_USER:-dentiscan_admin}" >/dev/null 2>&1; then
    break
  fi
  sleep 2
done

echo "==> [DentiScan Cloud DB] Ejecutando migraciones Alembic en microservicios..."
for svc in identity-service professional-service clinic-service subscription-service gateway; do
  echo "  -> Migrando ${svc}..."
  docker compose -f "${COMPOSE_FILE}" --env-file "${ENV_FILE}" run --rm --no-deps --entrypoint "" "${svc}" alembic upgrade head
done

echo "==> [DentiScan Cloud DB] Aplicando permisos read-only cross-schema para clinic_user..."
docker exec dentiscan-cloud-postgres psql -U "${POSTGRES_USER:-dentiscan_admin}" -d "${POSTGRES_DB:-dentiscan_cloud_db}" -v ON_ERROR_STOP=1 <<'SQL'
GRANT USAGE ON SCHEMA identity_schema TO clinic_user;
GRANT SELECT ON TABLE identity_schema.patient_profiles, identity_schema.users TO clinic_user;
ALTER DEFAULT PRIVILEGES FOR ROLE identity_user IN SCHEMA identity_schema GRANT SELECT ON TABLES TO clinic_user;
SQL

echo "==> [DentiScan Cloud DB] Revisando revision final de clinic_schema:"
docker exec dentiscan-cloud-postgres psql -U "${POSTGRES_USER:-dentiscan_admin}" -d "${POSTGRES_DB:-dentiscan_cloud_db}" \
  -At -c "SELECT version_num FROM clinic_schema.alembic_version;"
