#!/bin/sh
set -e

echo "==> [Clinic Service] Running Alembic migrations on clinic_schema..."
alembic upgrade head

echo "==> [Clinic Service] Starting Uvicorn on port ${SERVICE_PORT:-8003}..."
exec uvicorn app.main:app --host 0.0.0.0 --port "${SERVICE_PORT:-8003}"
