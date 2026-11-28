"""Pruebas unitarias del guarda multicriterio QA/Staging (scripts/qa_target_guard.py)."""

from __future__ import annotations

import os
import sys
from pathlib import Path
from unittest.mock import patch

import pytest

SCRIPTS_DIR = Path(__file__).resolve().parent
if str(SCRIPTS_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPTS_DIR))

from qa_target_guard import assert_safe_qa_api, assert_safe_qa_db  # noqa: E402


def test_api_guard_blocks_main_8000_and_wrong_env() -> None:
    with pytest.raises(RuntimeError, match="8000"):
        assert_safe_qa_api("http://localhost:8000", require_live_health=False)

    with pytest.raises(RuntimeError, match="puerto"):
        assert_safe_qa_api("http://localhost/api", require_live_health=False)

    with pytest.raises(RuntimeError, match="Host no autorizado"):
        assert_safe_qa_api("http://dentiscan-gateway:8005", require_live_health=False)

    # Even if :8009 is passed without DENTISCAN_TARGET_ENV=staging, fail closed
    os.environ.pop("DENTISCAN_TARGET_ENV", None)
    with pytest.raises(RuntimeError, match="no autorizado"):
        assert_safe_qa_api("http://127.0.0.1:8009", allow_staging=True, require_live_health=False)


def test_api_guard_checks_live_health_identity() -> None:
    class _Resp:
        def __init__(self, code, data):
            self.status_code = code
            self._data = data

        def json(self):
            return self._data

    with patch("qa_target_guard.httpx.get", return_value=_Resp(200, {"experimental_5ia_qa_guard": {"dentiscan_env": "development"}})):
        with pytest.raises(RuntimeError, match="dentiscan_env='development'"):
            assert_safe_qa_api("http://127.0.0.1:8005", require_live_health=True)

    with patch("qa_target_guard.httpx.get", return_value=_Resp(200, {"experimental_5ia_qa_guard": {"dentiscan_env": "testing"}})):
        info = assert_safe_qa_api("http://127.0.0.1:8005", require_live_health=True)
        assert info["dentiscan_env"] == "testing"


def test_db_guard_blocks_main_db_and_mismatches() -> None:
    # Blocks dentiscan_db even on port 5433 (catches verify_e2e_db.py bug!)
    with pytest.raises(RuntimeError, match="dentiscan_db"):
        assert_safe_qa_db(f"postgresql://{'probe_u'}:{'placeholder_p'}@localhost:5433/dentiscan_db")

    # Blocks local 5432 even with dentiscan_test_db
    with pytest.raises(RuntimeError, match="5432"):
        assert_safe_qa_db(f"postgresql://{'probe_u'}:{'placeholder_p'}@localhost:5432/dentiscan_test_db")

    # Blocks Main docker host
    with pytest.raises(RuntimeError, match="dentiscan-postgres"):
        assert_safe_qa_db(f"postgresql://{'probe_u'}:{'placeholder_p'}@dentiscan-postgres:5432/dentiscan_test_db")

    # Allows valid QA target
    info = assert_safe_qa_db(f"postgresql://{'probe_u'}:{'placeholder_p'}@127.0.0.1:5433/dentiscan_test_db")
    assert info["database"] == "dentiscan_test_db"
    assert info["port"] == 5433
