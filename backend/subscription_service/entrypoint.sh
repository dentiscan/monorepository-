#!/bin/sh
set -e

echo "==> [Subscription Service] Running Alembic migrations on subscription_schema..."
alembic upgrade head

echo "==> [Subscription Service] Starting Uvicorn on port ${SERVICE_PORT:-8004}..."
exec uvicorn app.main:app --host 0.0.0.0 --port "${SERVICE_PORT:-8004}"
