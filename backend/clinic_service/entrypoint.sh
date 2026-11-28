#!/bin/sh
set -e

echo "==> [Clinic Service] Checking Alembic revision on clinic_schema..."
if [ "${RUN_ALEMBIC_UPGRADE:-false}" = "true" ]; then
    echo "==> [Clinic Service] Applying Alembic migrations (alembic upgrade head)..."
    alembic upgrade head
else
    alembic current
fi

echo "==> [Clinic Service] Starting Uvicorn on port ${SERVICE_PORT:-8003}..."
exec uvicorn app.main:app --host 0.0.0.0 --port "${SERVICE_PORT:-8003}"
