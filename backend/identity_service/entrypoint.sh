#!/bin/sh
set -e

echo "==> [Identity Service] Running Alembic migrations on identity_schema..."
alembic upgrade head

echo "==> [Identity Service] Starting Uvicorn on port ${SERVICE_PORT:-8001}..."
exec uvicorn app.main:app --host 0.0.0.0 --port "${SERVICE_PORT:-8001}"
