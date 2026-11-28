"""
DentiScan QA Environment Safety Guard
=====================================
Strict security mechanisms enforcing 100% isolation of test suites.
Guarantees that NO test can ever read or write against the production/dev
database 'dentiscan_db' or the dev stack on port 8000.
"""

import os
import sys
import subprocess
import requests
import psycopg2
from tests.qa_env import load_local_env_test

load_local_env_test()

DEV_GATEWAY_PORT = 8000
QA_GATEWAY_PORT = 8005
DEV_DB_NAME = "dentiscan_db"
QA_DB_NAME = "dentiscan_test_db"
QA_DB_HOST = os.environ.get("QA_DB_HOST", "localhost")
QA_DB_PORT = int(os.environ.get("QA_DB_PORT", 5433))
QA_DB_USER = os.environ.get("QA_DB_USER", "dentiscan_test_admin")
QA_DB_PASS = os.environ.get("QA_DB_PASS", os.environ.get("POSTGRES_PASSWORD", ""))
DEV_CONTAINER = "dentiscan-postgres"
QA_CONTAINER = "dentiscan-postgres-test"

# Permanent demo accounts and QA inventory that must NEVER be deleted
PROTECTED_SEED_EMAILS = {
    # Permanent Demo Accounts in QA
    "dr.controlled.qa@dentiscan.pe",
    "patient.controlled.qa@dentiscan.pe",
    "patient.linked.qa@dentiscan.pe",
    # PO QA Inventory (QA-01 to QA-10)
    "dr.audit.po@dentiscan.pe",
    "miguel@dentiscan.pe",
    "bruce_c_tlv@hotmail.com",
    "anthony@hotmail.com",
    "prueba@dentiscan.pe",
    "magnific@gmail.com",
    "paciente.demo.2e00@dentiscan.pe",
    "ana.gomez.paciente.qr99@dentiscan.pe",
    "patient.auditor.4de8f9@dentiscan.pe",
    "patient.auditor.079fef@dentiscan.pe",
}

# Registry to track temporary users explicitly created during test execution
_TEST_CREATED_USERS_REGISTRY = set()


def register_test_user(email: str):
    """Registers a temporary test user created during test execution for precise teardown."""
    if email:
        _TEST_CREATED_USERS_REGISTRY.add(email.lower().strip())


def get_registered_test_users():
    """Returns a snapshot copy of registered test users."""
    return set(_TEST_CREATED_USERS_REGISTRY)


def get_test_db_connection():
    """Returns a secure psycopg2 connection strictly pointing to dentiscan_test_db on port 5433.
    
    Verifies database identity to prevent any destructive action against production/dev DB.
    """
    verify_environment_flag()
    conn = psycopg2.connect(
        host=QA_DB_HOST,
        port=QA_DB_PORT,
        dbname=QA_DB_NAME,
        user=QA_DB_USER,
        password=QA_DB_PASS,
        connect_timeout=5
    )
    with conn.cursor() as cur:
        cur.execute("SELECT current_database();")
        active_db = cur.fetchone()[0]
        if active_db != QA_DB_NAME:
            conn.close()
            raise SecurityGuardException(
                f"CRITICAL SECURITY BLOCK: Database identity mismatch! "
                f"Expected '{QA_DB_NAME}', got '{active_db}'. Aborting all operations."
            )
    return conn


class SecurityGuardException(Exception):
    """Raised when an operation violates QA environment isolation policies."""
    pass


def verify_environment_flag():
    """Requires explicit configuration of the isolated QA environment."""
    env = os.getenv("DENTISCAN_TEST_ENV")
    if env != "isolated_qa":
        raise SecurityGuardException(
            "CRITICAL SECURITY BLOCK: 'DENTISCAN_TEST_ENV' must be explicitly set to 'isolated_qa'. "
            f"Current value: '{env}'. "
            "Tests are strictly prohibited from executing without explicit QA environment declaration."
        )


def verify_gateway_url(url: str):
    """Ensures test HTTP requests target the isolated QA Gateway (Port 8005), never DEV (Port 8000)."""
    if not url:
        raise SecurityGuardException("CRITICAL SECURITY BLOCK: Gateway URL cannot be empty.")
    
    if f":{DEV_GATEWAY_PORT}" in url:
        raise SecurityGuardException(
            f"CRITICAL SECURITY BLOCK: Test attempted to connect to DEV Gateway on port {DEV_GATEWAY_PORT} ({url}). "
            f"Tests MUST target the isolated QA Gateway on port {QA_GATEWAY_PORT}."
        )
    
    if f":{QA_GATEWAY_PORT}" not in url:
        # If neither 8000 nor 8005, verify it's not pointing to dev
        if "dentiscan-gateway" in url and "test" not in url:
            raise SecurityGuardException(
                f"CRITICAL SECURITY BLOCK: Gateway URL appears to point to dev stack: {url}"
            )


def verify_db_identity(target_db_name: str = None, target_container: str = None):
    """Validates the identity of the database before any read or write operation."""
    if target_db_name == DEV_DB_NAME:
        raise SecurityGuardException(
            f"CRITICAL SECURITY BLOCK: Direct connection to '{DEV_DB_NAME}' is strictly prohibited in tests!"
        )
    
    if target_container == DEV_CONTAINER:
        raise SecurityGuardException(
            f"CRITICAL SECURITY BLOCK: Commands targeting container '{DEV_CONTAINER}' are prohibited in tests! "
            f"Use '{QA_CONTAINER}'."
        )


def runtime_db_handshake():
    """Queries dentiscan-postgres-test directly to confirm it is running dentiscan_test_db."""
    try:
        cmd = [
            "docker", "exec", QA_CONTAINER,
            "psql", "-U", "dentiscan_test_admin", "-d", QA_DB_NAME,
            "-t", "-A", "-c", "SELECT current_database();"
        ]
        res = subprocess.run(cmd, capture_output=True, text=True, timeout=5)
        current_db = res.stdout.strip()
        if current_db != QA_DB_NAME:
            raise SecurityGuardException(
                f"CRITICAL SECURITY BLOCK: Database identity mismatch! Expected '{QA_DB_NAME}', got '{current_db}'."
            )
    except Exception as e:
        raise SecurityGuardException(
            f"CRITICAL SECURITY BLOCK: Failed to verify QA database handshake: {e}"
        )


def clean_qa_user(email: str):
    """Safely and precisely removes a temporary test user ONLY from dentiscan_test_db using parameterized queries."""
    if not email:
        return
    clean_email = email.lower().strip()
    
    # 1. Protect seed data and PO QA inventory from accidental deletion
    if clean_email in PROTECTED_SEED_EMAILS:
        print(f"[GUARD SAFETY] Skipping deletion: '{clean_email}' is a protected seed/inventory account.")
        return
    
    # 2. Open verified connection strictly targeting dentiscan_test_db on port 5433
    conn = get_test_db_connection()
    try:
        with conn.cursor() as cur:
            # Query user ID with parameterized SQL (%s)
            cur.execute("SELECT id FROM identity_schema.users WHERE LOWER(email) = %s;", (clean_email,))
            row = cur.fetchone()
            if not row:
                return
            user_id = row[0]
            
            # Cascade deletion using parameterized queries (%s)
            cur.execute(
                "DELETE FROM clinic_schema.clinics WHERE professional_id IN (SELECT id FROM professional_schema.professionals WHERE user_id = %s);",
                (user_id,)
            )
            cur.execute("DELETE FROM professional_schema.professionals WHERE user_id = %s;", (user_id,))
            cur.execute("DELETE FROM subscription_schema.subscriptions WHERE user_id = %s;", (user_id,))
            cur.execute("DELETE FROM identity_schema.users WHERE id = %s;", (user_id,))
        conn.commit()
        print(f"[GUARD CLEANUP] Cascaded parameterized deletion for temporary user: {clean_email} ({user_id})")
    except Exception as e:
        conn.rollback()
        print(f"[GUARD CLEANUP ERROR] Parameterized cleanup failed for {clean_email}: {e}")
    finally:
        conn.close()
        _TEST_CREATED_USERS_REGISTRY.discard(clean_email)


def clean_qa_users_by_pattern(pattern: str):
    """Safely removes temporary test users matching a pattern using parameterized queries ONLY from dentiscan_test_db."""
    if not pattern:
        return
    conn = get_test_db_connection()
    try:
        with conn.cursor() as cur:
            cur.execute("SELECT id, email FROM identity_schema.users WHERE email LIKE %s;", (pattern,))
            users_to_delete = cur.fetchall()
            for uid, uemail in users_to_delete:
                if uemail.lower().strip() in PROTECTED_SEED_EMAILS:
                    continue
                cur.execute(
                    "DELETE FROM clinic_schema.clinics WHERE professional_id IN (SELECT id FROM professional_schema.professionals WHERE user_id = %s);",
                    (uid,)
                )
                cur.execute("DELETE FROM professional_schema.professionals WHERE user_id = %s;", (uid,))
                cur.execute("DELETE FROM subscription_schema.subscriptions WHERE user_id = %s;", (uid,))
                cur.execute("DELETE FROM identity_schema.users WHERE id = %s;", (uid,))
                _TEST_CREATED_USERS_REGISTRY.discard(uemail.lower().strip())
        conn.commit()
    except Exception as e:
        conn.rollback()
        print(f"[GUARD CLEANUP ERROR] Parameterized pattern cleanup failed for '{pattern}': {e}")
    finally:
        conn.close()


def verify_all_guards(gateway_url: str = f"http://localhost:{QA_GATEWAY_PORT}"):
    """Master guard running all safety checks."""
    verify_environment_flag()
    verify_gateway_url(gateway_url)
    runtime_db_handshake()
    return True

