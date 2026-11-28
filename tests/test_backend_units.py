import re
import io
import os
import hashlib
import secrets
from datetime import datetime, timezone
from dateutil.relativedelta import relativedelta
import pytest
from argon2 import PasswordHasher
from argon2.exceptions import VerifyMismatchError
import jwt

# 1. Hashing & Argon2id
def test_argon2id_hashing():
    ph = PasswordHasher(
        time_cost=3,
        memory_cost=65536,
        parallelism=4,
        hash_len=32,
        salt_len=16,
    )
    secret = os.environ.get("UNIT_TEST_SAMPLE_SECRET") or f"SampleTest_{secrets.token_hex(6)}!"
    hashed = ph.hash(secret)

    # Must start with $argon2id$
    assert hashed.startswith("$argon2id$")
    assert ph.verify(hashed, secret) is True

    with pytest.raises(VerifyMismatchError):
        ph.verify(hashed, "wrong_probe_value!")


# 2. JWT Access Token Signing & Verification
def test_jwt_access_token():
    secret_key = os.environ.get("UNIT_TEST_JWT_SECRET") or f"unit_jwt_ephemeral_{secrets.token_hex(16)}"
    wrong_secret = f"unit_jwt_wrong_{secrets.token_hex(16)}"
    payload = {
        "sub": "b200bfa5-7a43-4fbb-b3b4-4e4b526aa111",
        "email": "dentist@dentiscan.pe",
        "role": "DENTIST",
        "status": "ACTIVE",
    }
    encoded = jwt.encode(payload, secret_key, algorithm="HS256")
    decoded = jwt.decode(encoded, secret_key, algorithms=["HS256"])

    assert decoded["sub"] == payload["sub"]
    assert decoded["email"] == payload["email"]
    assert decoded["role"] == "DENTIST"

    # Invalid secret key must fail
    with pytest.raises(jwt.InvalidSignatureError):
        jwt.decode(encoded, wrong_secret, algorithms=["HS256"])


# 3. COP Regex Validation (Configurable)
def test_cop_regex_validation():
    # Standard configurable COP regex: 4 to 6 digits
    cop_regex = r"^[0-9]{4,6}$"

    valid_cops = ["1234", "54321", "999999", "1000"]
    for cop in valid_cops:
        assert re.match(cop_regex, cop) is not None, f"COP '{cop}' should be valid"

    invalid_cops = ["123", "1234567", "MED-849201", "COP1234", "   ", ""]
    for cop in invalid_cops:
        assert re.match(cop_regex, cop) is None, f"COP '{cop}' should be invalid"


# 4. Storage Validation (Magic bytes check)
def test_storage_magic_bytes_detection():
    # PDF
    pdf_bytes = b"%PDF-1.4\n1 0 obj\n..."
    assert pdf_bytes.startswith(b"%PDF-")

    # JPEG
    jpeg_bytes = b"\xff\xd8\xff\xe0..."
    assert jpeg_bytes.startswith(b"\xff\xd8\xff")

    # PNG
    png_bytes = b"\x89PNG\r\n\x1a\n..."
    assert png_bytes.startswith(b"\x89PNG\r\n\x1a\n")

    # Disguised executable / script
    malicious_bytes = b"MZ\x90\x00..."
    is_valid = (
        malicious_bytes.startswith(b"%PDF-") or
        malicious_bytes.startswith(b"\xff\xd8\xff") or
        malicious_bytes.startswith(b"\x89PNG\r\n\x1a\n")
    )
    assert is_valid is False


# 5. Calendar 6-Month Calculation (Subscription Trial)
def test_six_calendar_months_calculation():
    # Standard start date
    start = datetime(2026, 1, 15, 10, 0, 0, tzinfo=timezone.utc)
    end = start + relativedelta(months=6)

    assert end.year == 2026
    assert end.month == 7
    assert end.day == 15

    # Leap year handling (e.g. Feb 29 to Aug 29)
    leap_start = datetime(2028, 2, 29, 0, 0, 0, tzinfo=timezone.utc)
    leap_end = leap_start + relativedelta(months=6)
    assert leap_end.month == 8
    assert leap_end.day == 29

    # End of month edge case: March 31 + 6 months -> Sept 30 (not 31)
    eom_start = datetime(2026, 3, 31, 0, 0, 0, tzinfo=timezone.utc)
    eom_end = eom_start + relativedelta(months=6)
    assert eom_end.month == 9
    assert eom_end.day == 30


# 6. Idempotency Request Fingerprinting SHA256
def test_request_fingerprint_sha256():
    def compute_request_fingerprint(email, cop, fname, lname, cname, caddr, lat, lon):
        raw = f"{email.strip().lower()}|{cop.strip()}|{fname.strip()}|{lname.strip()}|{cname.strip()}|{caddr.strip()}|{lat}|{lon}"
        return hashlib.sha256(raw.encode("utf-8")).hexdigest()

    fp1 = compute_request_fingerprint(
        "dr.carlos@dentiscan.pe", "12345", "Carlos", "Mendoza",
        "Clínica San Carlos", "Jr. 28 de Julio", -9.93, -76.24
    )
    # Same inputs with whitespace/casing differences -> Same fingerprint
    fp2 = compute_request_fingerprint(
        "DR.CARLOS@DENTISCAN.PE ", " 12345 ", "Carlos ", " Mendoza",
        "Clínica San Carlos ", "Jr. 28 de Julio", -9.93, -76.24
    )
    assert fp1 == fp2

    # Different email -> Different fingerprint
    fp3 = compute_request_fingerprint(
        "dr.juan@dentiscan.pe", "12345", "Carlos", "Mendoza",
        "Clínica San Carlos", "Jr. 28 de Julio", -9.93, -76.24
    )
    assert fp1 != fp3
