"""
DentiScan Pytest Configuration & Isolation Enforcer
===================================================
Automatically safeguards all Pytest runs:
1. Blocks execution if DENTISCAN_TEST_ENV != 'isolated_qa'.
2. Blocks any attempt to connect to DEV Gateway (port 8000) or 'dentiscan_db'.
3. Validates QA Gateway (port 8005) and 'dentiscan_test_db'.
4. Provides deterministic, reusable fixtures to eliminate account sprawl.
"""

import os
import sys

# Ensure project root and tests dir are on Python path
CURRENT_DIR = os.path.dirname(os.path.abspath(__file__))
PROJECT_ROOT = os.path.dirname(CURRENT_DIR)
if PROJECT_ROOT not in sys.path:
    sys.path.insert(0, PROJECT_ROOT)
if CURRENT_DIR not in sys.path:
    sys.path.insert(0, CURRENT_DIR)

# Enforce microservice path resolution with Gateway at highest priority
for _svc in [
    "backend/professional_service",
    "backend/identity_service",
    "backend/subscription_service",
    "backend/clinic_service",
    "backend/gateway",
]:
    _svc_path = os.path.join(PROJECT_ROOT, _svc)
    if _svc_path in sys.path:
        sys.path.remove(_svc_path)
    sys.path.insert(0, _svc_path)

from tests.qa_env import (
    load_local_env_test,
    build_qa_db_url,
    get_qa_test_password,
    get_test_secret,
)

load_local_env_test()

# Default test environment variables for unit test Settings instantiation
os.environ.setdefault("DATABASE_URL", build_qa_db_url())
os.environ.setdefault(
    "JWT_SECRET_KEY",
    get_test_secret("JWT_SECRET_KEY", "placeholder_test_jwt_secret_key_min_32_bytes"),
)
os.environ.setdefault(
    "INTERNAL_SERVICE_SECRET",
    get_test_secret("INTERNAL_SERVICE_SECRET", "placeholder_test_internal_secret"),
)
if os.environ.get("POSTGRES_PASSWORD") and "QA_DB_PASS" not in os.environ:
    os.environ["QA_DB_PASS"] = os.environ["POSTGRES_PASSWORD"]

# Enforce fallback microservice URLs on BaseSettings so Settings objects across microservices never collide
try:
    from pydantic_settings import BaseSettings

    _orig_getattr = getattr(BaseSettings, "__getattr__", None)
    def _fallback_settings_getattr(self, item):
        _fallbacks = {
            "IDENTITY_SERVICE_URL": "http://identity-service:8001",
            "PROFESSIONAL_SERVICE_URL": "http://professional-service:8002",
            "CLINIC_SERVICE_URL": "http://clinic-service:8003",
            "SUBSCRIPTION_SERVICE_URL": "http://subscription-service:8004",
        }
        if item in _fallbacks:
            return _fallbacks[item]
        if _orig_getattr:
            return _orig_getattr(self, item)
        raise AttributeError(f"{type(self).__name__} has no attribute '{item}'")

    BaseSettings.__getattr__ = _fallback_settings_getattr
except ImportError:
    pass

import pytest
import requests

from qa_safety_guard import (
    verify_all_guards,
    SecurityGuardException,
    QA_GATEWAY_PORT,
    QA_DB_NAME,
    QA_CONTAINER
)

QA_GATEWAY_URL = f"http://localhost:{QA_GATEWAY_PORT}"


def pytest_configure(config):
    """Early security check before tests are collected or executed."""
    try:
        verify_all_guards(QA_GATEWAY_URL)
    except SecurityGuardException as e:
        pytest.exit(f"\n[SECURITY LOCK TRIGGERED]\n{e}\n", returncode=1)


@pytest.fixture(scope="session", autouse=True)
def enforce_test_session_guard():
    """Session-level guard validating the isolated environment throughout test execution."""
    verify_all_guards(QA_GATEWAY_URL)
    yield


@pytest.fixture(scope="session")
def qa_gateway_url():
    """Returns the dedicated QA Gateway URL (Port 8005)."""
    return QA_GATEWAY_URL


@pytest.fixture(scope="session")
def qa_deterministic_dentist(qa_gateway_url):
    """
    Deterministic QA Dentist Fixture:
    Registers a single fixed QA dentist in dentiscan_test_db once per test session.
    Reused across all tests without generating new accounts.
    """
    dentist_payload = {
        "email": "qa.dentist.fixture@dentiscan.pe",
        "password": get_qa_test_password("QA_DETERMINISTIC_DENTIST_PASSWORD"),
        "first_name": "Carlos",
        "last_name": "QA-Deterministic",
        "cop_number": "990001",
        "clinic_name": "Clínica QA Determinista",
        "phone": "+51 987654320"
    }

    # Attempt login first
    login_res = requests.post(f"{qa_gateway_url}/api/v1/auth/login", json={
        "email": dentist_payload["email"],
        "password": dentist_payload["password"]
    })

    if login_res.status_code == 200:
        data = login_res.json()
        token = data.get("access_token") or data.get("data", {}).get("access_token")
        user = data.get("user") or data.get("data", {}).get("user", {})
        return {
            "email": dentist_payload["email"],
            "password": dentist_payload["password"],
            "token": token,
            "dentist_id": user.get("id")
        }

    # Register if not present
    reg_res = requests.post(
        f"{qa_gateway_url}/api/v1/registration/dentist",
        data={
            "email": dentist_payload["email"],
            "password": dentist_payload["password"],
            "first_name": dentist_payload["first_name"],
            "last_name": dentist_payload["last_name"],
            "cop_number": dentist_payload["cop_number"],
            "clinic_name": dentist_payload["clinic_name"],
            "phone": dentist_payload["phone"],
            "clinic_address": "Jr. QA 123",
            "clinic_latitude": -9.93,
            "clinic_longitude": -76.24,
            "schedules_json": "[]",
            "consent_version": "1.0",
            "consent_accepted": "true"
        },
        headers={"Idempotency-Key": "idem-qa-seed-dentist-990001"}
    )

    if reg_res.status_code == 201:
        reg_data = reg_res.json()
        token = reg_data.get("access_token") or reg_data.get("data", {}).get("access_token")
        user = reg_data.get("user") or reg_data.get("data", {}).get("user", {})
        return {
            "email": dentist_payload["email"],
            "password": dentist_payload["password"],
            "token": token,
            "dentist_id": user.get("id")
        }
    
    # If registration returns error, raise fixture error
    raise RuntimeError(f"Failed to provision QA Deterministic Dentist: {reg_res.text}")


@pytest.fixture(scope="session")
def qa_deterministic_patient(qa_gateway_url):
    """
    Deterministic QA Patient Fixture:
    Registers a single fixed QA patient in dentiscan_test_db once per test session.
    Reused across all tests without generating new accounts.
    """
    patient_payload = {
        "full_name": "Anthony QA-Deterministic",
        "email": "qa.patient.fixture@dentiscan.pe",
        "password": get_qa_test_password("QA_DETERMINISTIC_PATIENT_PASSWORD"),
        "phone": "+51 987654321",
        "consent_accepted": True,
        "consent_version": "1.0"
    }

    # Attempt login first
    login_res = requests.post(f"{qa_gateway_url}/api/v1/auth/login", json={
        "email": patient_payload["email"],
        "password": patient_payload["password"]
    })

    if login_res.status_code == 200:
        data = login_res.json()
        token = data.get("access_token") or data.get("data", {}).get("access_token")
        user = data.get("user") or data.get("data", {}).get("user", {})
        return {
            "email": patient_payload["email"],
            "password": patient_payload["password"],
            "token": token,
            "patient_id": user.get("id")
        }

    # Register if not present
    reg_res = requests.post(
        f"{qa_gateway_url}/api/v1/registration/patient",
        json=patient_payload
    )

    if reg_res.status_code == 201:
        reg_data = reg_res.json()
        token = reg_data.get("access_token") or reg_data.get("data", {}).get("access_token")
        user = reg_data.get("user") or reg_data.get("data", {}).get("user", {})
        return {
            "email": patient_payload["email"],
            "password": patient_payload["password"],
            "token": token,
            "patient_id": user.get("id")
        }

    raise RuntimeError(f"Failed to provision QA Deterministic Patient: {reg_res.text}")
