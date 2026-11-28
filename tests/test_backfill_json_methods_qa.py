"""
QA Automated Test for backfill_json_payment_methods.py.
Validates:
1. --dry-run mode does not commit to database.
2. Real execution maps unverified prototype methods to status='LEGACY_UNVERIFIED' with provider_token=NULL.
3. Verified tokens (if any) map to ACTIVE.
4. Idempotency: second run detects existing records and skips duplicates without error.
5. The source JSON file is preserved 100% untouched.
"""
import os as _os, sys as _sys
_REPO_ROOT = _os.path.dirname(_os.path.dirname(_os.path.abspath(__file__)))
if _REPO_ROOT not in _sys.path:
    _sys.path.insert(0, _REPO_ROOT)
from tests.qa_env import build_qa_db_url

import os
import json
import uuid
import pytest
import psycopg2
from psycopg2.extras import RealDictCursor

from tests.qa_safety_guard import verify_environment_flag, QA_DB_NAME, QA_DB_PORT
from backend.clinic_service.scripts.backfill_json_payment_methods import run_backfill

verify_environment_flag()

QA_DB_URL = build_qa_db_url()
FIXTURE_JSON_PATH = "backend/clinic_service/tests/test_backfill_fixture.json"


@pytest.fixture(scope="module")
def sample_json_fixture():
    os.makedirs(os.path.dirname(FIXTURE_JSON_PATH), exist_ok=True)
    user1_id = str(uuid.uuid4())
    user2_id = str(uuid.uuid4())

    data = {
        user1_id: [
            {
                "id": str(uuid.uuid4()),
                "type": "TARJETA",
                "brand": "Visa",
                "last_four": "4242",
                "holder": "Paciente Uno Legacy",
                "exp_month": "12",
                "exp_year": "2027",
                "provider_token": "proto_dummy_token_123"  # Non-authentic token
            },
            {
                "id": str(uuid.uuid4()),
                "type": "YAPE",
                "phone_number": "987654321",
                "subtype": "Autopago"
            }
        ],
        user2_id: [
            {
                "id": str(uuid.uuid4()),
                "type": "TARJETA",
                "brand": "Mastercard",
                "last_four": "5555",
                "holder": "Paciente Dos Verified",
                "exp_month": "08",
                "exp_year": "2029",
                "provider_token": "crd_live_authentic_token_mock_9999"  # Authentic token format
            }
        ]
    }

    raw_json = json.dumps(data, indent=2)
    with open(FIXTURE_JSON_PATH, "w", encoding="utf-8") as f:
        f.write(raw_json)

    yield {"path": FIXTURE_JSON_PATH, "raw_json": raw_json, "user1_id": user1_id, "user2_id": user2_id}

    # Teardown: remove fixture file and DB rows
    if os.path.exists(FIXTURE_JSON_PATH):
        os.remove(FIXTURE_JSON_PATH)

    conn = psycopg2.connect(QA_DB_URL)
    cur = conn.cursor()
    cur.execute("DELETE FROM clinic_schema.patient_payment_methods WHERE user_id IN (%s, %s);", (user1_id, user2_id))
    conn.commit()
    cur.close()
    conn.close()


def test_backfill_dry_run_and_live(sample_json_fixture):
    fixture_path = sample_json_fixture["path"]
    user1_id = sample_json_fixture["user1_id"]
    user2_id = sample_json_fixture["user2_id"]

    # 1. Test Dry Run: stats must show items, but database must have 0 rows
    dry_stats = run_backfill(json_path=fixture_path, db_url=QA_DB_URL, dry_run=True)
    assert dry_stats["records_read"] == 3
    assert dry_stats["legacy_unverified"] == 2
    assert dry_stats["active_verified"] == 1
    assert dry_stats["inserted"] == 3

    conn = psycopg2.connect(QA_DB_URL)
    cur = conn.cursor(cursor_factory=RealDictCursor)
    cur.execute("SELECT COUNT(*) FROM clinic_schema.patient_payment_methods WHERE user_id IN (%s, %s);", (user1_id, user2_id))
    assert cur.fetchone()["count"] == 0, "Dry run must NOT persist records to database!"

    # 2. Test Live Run
    live_stats = run_backfill(json_path=fixture_path, db_url=QA_DB_URL, dry_run=False)
    assert live_stats["inserted"] == 3
    assert live_stats["skipped_duplicate"] == 0

    # Verify rows in database
    cur.execute("SELECT * FROM clinic_schema.patient_payment_methods WHERE user_id = %s;", (user1_id,))
    user1_rows = cur.fetchall()
    assert len(user1_rows) == 2
    for r in user1_rows:
        assert r["status"] == "LEGACY_UNVERIFIED", "Prototype unverified methods must be LEGACY_UNVERIFIED"
        assert r["provider_token"] is None, "provider_token must be NULL for unverified methods"

    cur.execute("SELECT * FROM clinic_schema.patient_payment_methods WHERE user_id = %s;", (user2_id,))
    user2_rows = cur.fetchall()
    assert len(user2_rows) == 1
    assert user2_rows[0]["status"] == "ACTIVE"
    assert user2_rows[0]["provider_token"] == "crd_live_authentic_token_mock_9999"

    # 3. Test Idempotency (second live run)
    idemp_stats = run_backfill(json_path=fixture_path, db_url=QA_DB_URL, dry_run=False)
    assert idemp_stats["inserted"] == 0, "Second run must insert 0 records"
    assert idemp_stats["skipped_duplicate"] == 3, "Second run must skip all 3 duplicates"

    # 4. Verify original JSON file remains 100% identical and untouched
    with open(fixture_path, "r", encoding="utf-8") as f:
        current_json = f.read()
    assert current_json == sample_json_fixture["raw_json"], "Source JSON file must remain 100% untouched!"

    cur.close()
    conn.close()

