#!/bin/sh
set -e

echo "==> [API Gateway] Running Alembic migrations on saga_schema..."
alembic upgrade head

echo "==> [API Gateway] Starting Uvicorn on port ${SERVICE_PORT:-8000}..."
exec uvicorn app.main:app --host 0.0.0.0 --port "${SERVICE_PORT:-8000}"
