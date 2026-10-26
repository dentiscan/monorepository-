import json
from app.core.database import SessionLocal
from sqlalchemy import text

db = SessionLocal()
try:
    # 1. Check saga counts
    sagas = db.execute(text("SELECT status, count(*) FROM saga_schema.registration_sagas GROUP BY status")).fetchall()
    print("=== SAGA SCHEMA ===")
    for row in sagas:
        print(f"Status: {row[0]} -> Count: {row[1]}")

    # 2. Check sample completed saga details (no secrets)
    sample_saga = db.execute(text("SELECT idempotency_key, status, user_id, professional_id, clinic_id, subscription_id, created_at FROM saga_schema.registration_sagas WHERE status = 'COMPLETED' LIMIT 1")).fetchone()
    if sample_saga:
        print("\n=== SAMPLE COMPLETED SAGA ===")
        print(f"Idempotency Key: {sample_saga[0]}")
        print(f"Status: {sample_saga[1]}")
        print(f"User UUID: {sample_saga[2]}")
        print(f"Professional UUID: {sample_saga[3]}")
        print(f"Clinic UUID: {sample_saga[4]}")
        print(f"Subscription UUID: {sample_saga[5]}")

    # 3. Check sample failed (compensated) saga
    sample_failed = db.execute(text("SELECT idempotency_key, status, error_detail FROM saga_schema.registration_sagas WHERE status = 'FAILED' LIMIT 1")).fetchone()
    if sample_failed:
        print("\n=== SAMPLE COMPENSATED SAGA ===")
        print(f"Idempotency Key: {sample_failed[0]}")
        print(f"Status: {sample_failed[1]}")
        print(f"Error Detail: {sample_failed[2]}")
finally:
    db.close()
