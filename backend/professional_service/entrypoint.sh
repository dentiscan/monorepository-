#!/bin/sh
set -e

echo "==> [Professional Service] Running Alembic migrations on professional_schema..."
alembic upgrade head

echo "==> [Professional Service] Starting Uvicorn on port ${SERVICE_PORT:-8002}..."
exec uvicorn app.main:app --host 0.0.0.0 --port "${SERVICE_PORT:-8002}"
