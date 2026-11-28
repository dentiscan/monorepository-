import json
import os
import random
import secrets
import uuid
import os as _os, sys as _sys
_REPO_ROOT = _os.path.dirname(_os.path.dirname(_os.path.abspath(__file__)))
if _REPO_ROOT not in _sys.path:
    _sys.path.insert(0, _REPO_ROOT)
from tests.qa_env import get_qa_test_password
import pytest
import httpx
from tests.qa_safety_guard import verify_all_guards, clean_qa_user

GATEWAY_BASE_URL = os.environ.get("GATEWAY_QA_URL", "http://localhost:8005")
verify_all_guards(GATEWAY_BASE_URL)


def _register_dentist(prefix: str = "subs") -> tuple:
    unique_suffix = uuid.uuid4().hex[:6]
    email = f"dr.{prefix}.{unique_suffix}@dentiscan.pe"
    password = get_qa_test_password("QA_TEST_DENTIST_PASSWORD")
    pdf_content = b"%PDF-1.4\n1 0 obj\n<<\n/Type /Catalog\n>>\nendobj\ntrailer\n<<\n>>\n%%EOF"
    files = {"credential_file": ("colegiatura_cop.pdf", pdf_content, "application/pdf")}
    schedules = [
        {"day_of_week": 1, "interval_index": 1, "opening_time": "08:00", "closing_time": "18:00", "is_closed": False}
    ]
    form_data = {
        "email": email,
        "password": password,
        "first_name": "Valeria",
        "last_name": "Sánchez",
        "phone": "+51962000111",
        "clinic_name": f"Clínica {prefix} {unique_suffix}",
        "clinic_address": "Jr. San Martín 450",
        "clinic_city": "Huánuco",
        "clinic_district": "Huánuco",
        "clinic_latitude": -9.9306,
        "clinic_longitude": -76.2422,
        "schedules_json": json.dumps(schedules),
        "consent_accepted": True,
        "consent_version": "1.0",
    }
    resp = None
    with httpx.Client(base_url=GATEWAY_BASE_URL, timeout=30.0) as client:
        for _ in range(10):
            form_data["cop_number"] = f"{secrets.randbelow(89000) + 10000}"
            headers = {"Idempotency-Key": f"idem-sub-{uuid.uuid4().hex[:16]}"}
            resp = client.post(
                "/api/v1/registration/dentist",
                data=form_data,
                files=files,
                headers=headers,
            )
            if resp.status_code == 201:
                break

        assert resp is not None and resp.status_code == 201, f"Registro falló: {resp.text if resp else 'No response'}"

        login_resp = client.post(
            "/api/v1/auth/login",
            json={"email": email, "password": password, "role": "DENTIST"},
        )
        assert login_resp.status_code == 200, f"Login falló: {login_resp.text}"
        token = login_resp.json()["access_token"]
        return token, resp.json(), email


class TestSubscriptionsAndAccount:
    """HU0034, HU0035, HU0036, HU0037, HU0038, HU0062, HU0064"""

    def test_hu0034_trial_indicator_and_expiry_simulation(self):
        token, _, email = _register_dentist()
        headers = {"Authorization": f"Bearer {token}"}

        try:
            with httpx.Client(base_url=GATEWAY_BASE_URL, timeout=15.0) as client:
                # 1. Check initial TRIAL status (HU0034 CA1)
                status_resp = client.get("/api/v1/subscriptions/status", headers=headers)
                assert status_resp.status_code == 200
                status_data = status_resp.json()
                assert status_data["status"] == "TRIAL"
                assert status_data["is_trial"] is True
                assert status_data["is_active"] is True
                assert status_data["is_read_only"] is False
                assert status_data["days_remaining"] > 150

                # 2. Simulate 3 days remaining -> Alert turns warning/red (HU0034 CA2)
                sim_resp = client.post(
                    "/api/v1/subscriptions/simulate-expiry",
                    headers=headers,
                    json={"days_remaining": 3},
                )
                assert sim_resp.status_code == 200
                sim_data = sim_resp.json()
                assert sim_data["days_remaining"] == 3
                assert sim_data["is_warning"] is True
                assert sim_data["is_active"] is True

                # 3. Simulate expired -> Read-Only mode activated (HU0038 CA1, CA2)
                exp_resp = client.post(
                    "/api/v1/subscriptions/simulate-expiry",
                    headers=headers,
                    json={"days_remaining": 0},
                )
                assert exp_resp.status_code == 200
                exp_data = exp_resp.json()
                assert exp_data["status"] == "EXPIRED"
                assert exp_data["is_read_only"] is True
                assert exp_data["is_active"] is False
        finally:
            clean_qa_user(email)

    def test_hu0035_plans_catalog(self):
        token, _, email = _register_dentist()
        headers = {"Authorization": f"Bearer {token}"}

        try:
            with httpx.Client(base_url=GATEWAY_BASE_URL, timeout=15.0) as client:
                resp = client.get("/api/v1/subscriptions/plans", headers=headers)
                assert resp.status_code == 200
                plans = resp.json()
                assert len(plans) >= 2

                codes = [p["code"] for p in plans]
                assert "PRO_MONTHLY" in codes
                assert "CLINIC_ANNUAL" in codes

                pro = next(p for p in plans if p["code"] == "PRO_MONTHLY")
                assert pro["price_cents"] == 7900
                assert pro["currency"] == "PEN"
                assert "patients_limit" in pro["features"]

                annual = next(p for p in plans if p["code"] == "CLINIC_ANNUAL")
                assert annual["price_cents"] == 79000
                assert annual["currency"] == "PEN"
        finally:
            clean_qa_user(email)

    def test_hu0036_checkout_payment_rejection_and_success(self):
        token, _, email = _register_dentist()
        headers = {"Authorization": f"Bearer {token}"}

        try:
            with httpx.Client(base_url=GATEWAY_BASE_URL, timeout=15.0) as client:
                # 1. Rejection simulation (card ending in 0002) - HU0036 CA2
                fail_resp = client.post(
                    "/api/v1/subscriptions/checkout",
                    headers=headers,
                    json={
                        "plan_code": "PRO_MONTHLY",
                        "customer_name": "Dra. Valeria Sánchez",
                        "customer_ruc_dni": "00000000",
                        "payment_method": "TARJETA",
                        "card_number": "4111111111110002",
                        "card_holder": "Valeria Sanchez",
                        "card_exp_month": "12",
                        "card_exp_year": "2028",
                        "card_cvv": "123",
                    },
                )
                assert fail_resp.status_code == 402
                assert "rechazada" in fail_resp.json()["detail"].lower()

                # Verify subscription remains in original state
                status_check = client.get("/api/v1/subscriptions/status", headers=headers)
                assert status_check.json()["status"] == "TRIAL"

                # 2. Approved payment (HU0036 CA1, CA3)
                succ_resp = client.post(
                    "/api/v1/subscriptions/checkout",
                    headers=headers,
                    json={
                        "plan_code": "PRO_MONTHLY",
                        "customer_name": "Dra. Valeria Sánchez",
                        "customer_ruc_dni": "00000000",
                        "payment_method": "TARJETA",
                        "card_number": "4111111111114242",
                        "card_holder": "Valeria Sanchez",
                        "card_exp_month": "12",
                        "card_exp_year": "2028",
                        "card_cvv": "123",
                    },
                )
                assert succ_resp.status_code == 200
                data = succ_resp.json()

                # Subscription is ACTIVE and read-only is lifted immediately
                sub = data["subscription"]
                assert sub["status"] == "ACTIVE"
                assert sub["is_trial"] is False
                assert sub["is_read_only"] is False
                assert sub["plan"]["code"] == "PRO_MONTHLY"

                # Payment record
                payment = data["payment"]
                assert payment["status"] == "PAID"
                assert payment["amount_cents"] == 7900
                assert payment["card_last_four"] == "4242"

                # Invoice record (HU0037 CA1)
                invoice = data["invoice"]
                assert invoice["invoice_number"].startswith("FAC-2026-")
                assert invoice["total_cents"] == 7900
                assert invoice["igv_cents"] > 0
                assert invoice["subtotal_cents"] + invoice["igv_cents"] == 7900
        finally:
            clean_qa_user(email)

    def test_hu0037_invoices_history_and_download(self):
        token, _, email = _register_dentist()
        headers = {"Authorization": f"Bearer {token}"}
        email_other = None

        try:
            with httpx.Client(base_url=GATEWAY_BASE_URL, timeout=15.0) as client:
                # Complete checkout to create invoice
                client.post(
                    "/api/v1/subscriptions/checkout",
                    headers=headers,
                    json={
                        "plan_code": "CLINIC_ANNUAL",
                        "customer_name": "Clínica Sanitas SAC",
                        "customer_ruc_dni": "20123456789",
                        "payment_method": "TARJETA",
                        "card_number": "4111111111114242",
                    },
                )

                # Get invoice history (HU0037 CA3)
                invs_resp = client.get("/api/v1/subscriptions/invoices", headers=headers)
                assert invs_resp.status_code == 200
                invoices = invs_resp.json()
                assert len(invoices) >= 1
                inv = invoices[0]
                assert "FAC-2026-" in inv["invoice_number"]

                # Detail
                det_resp = client.get(f"/api/v1/subscriptions/invoices/{inv['id']}", headers=headers)
                assert det_resp.status_code == 200
                assert det_resp.json()["total_cents"] == 79000

                # HTML Download (HU0037 CA1, CA4)
                dl_resp = client.get(f"/api/v1/subscriptions/invoices/{inv['id']}/download", headers=headers)
                assert dl_resp.status_code == 200
                assert "FACTURA ELECTRÓNICA" in dl_resp.text
                assert "DENTISCAN PERÚ S.A.C." in dl_resp.text
                assert "SUNAT" in dl_resp.text

                # Multi-tenant rejection
                token_other, _, email_other = _register_dentist("other")
                headers_other = {"Authorization": f"Bearer {token_other}"}

                unauth_det = client.get(f"/api/v1/subscriptions/invoices/{inv['id']}", headers=headers_other)
                assert unauth_det.status_code == 403

                unauth_dl = client.get(f"/api/v1/subscriptions/invoices/{inv['id']}/download", headers=headers_other)
                assert unauth_dl.status_code == 403
        finally:
            clean_qa_user(email)
            if email_other:
                clean_qa_user(email_other)

    def test_hu0062_dentist_profile_and_specialty(self):
        token, _, email = _register_dentist()
        headers = {"Authorization": f"Bearer {token}"}

        try:
            with httpx.Client(base_url=GATEWAY_BASE_URL, timeout=15.0) as client:
                # 1. Consult profile
                prof_resp = client.get("/api/v1/dentist/profile", headers=headers)
                assert prof_resp.status_code == 200
                prof_data = prof_resp.json()
                assert prof_data["specialty"] == "Odontología General"

                # 2. Update profile (HU0062 CA1, CA3)
                upd_resp = client.put(
                    "/api/v1/dentist/profile",
                    headers=headers,
                    json={
                        "first_name": "Valeria Elena",
                        "last_name": "Sánchez Mendoza",
                        "specialty": "Ortodoncia y Ortopedia Maxilar",
                        "phone": "+51999888777",
                        "secondary_phone": "+5114443322",
                        "bio": "Especialista en alineación dental y odontología estética digital.",
                        "phone_visible": True,
                        "email_visible": False,
                    },
                )
                assert upd_resp.status_code == 200
                upd_data = upd_resp.json()
                assert upd_data["first_name"] == "Valeria Elena"
                assert upd_data["specialty"] == "Ortodoncia y Ortopedia Maxilar"
                assert upd_data["email_visible"] is False

                # 3. Validation: empty name (HU0062 CA2)
                fail_resp = client.put(
                    "/api/v1/dentist/profile",
                    headers=headers,
                    json={"first_name": "   "},
                )
                assert fail_resp.status_code == 422

                # 4. Upload photo (Figma O-039 / HU0062)
                dummy_png = b"\x89PNG\r\n\x1a\n\x00\x00\x00\rIHDR\x00\x00\x00\x01\x00\x00\x00\x01\x08\x06\x00\x00\x00\x1f\x15c4\x00\x00\x00\nIDATx\x9cc\x00\x01\x00\x00\x05\x00\x01\r\n-\xb4\x00\x00\x00\x00IEND\xaeB`\x82"
                photo_resp = client.post(
                    "/api/v1/dentist/profile/photo",
                    headers=headers,
                    files={"file": ("profile_photo.png", dummy_png, "image/png")},
                )
                assert photo_resp.status_code == 200
                photo_data = photo_resp.json()
                assert "profile_photo_url" in photo_data
                assert photo_data["profile_photo_url"].startswith("/api/v1/media/avatars/")

                # 5. Verify avatar serving
                avatar_url = photo_data["profile_photo_url"]
                serve_resp = client.get(avatar_url)
                assert serve_resp.status_code == 200
                assert serve_resp.content == dummy_png

                # 6. Verify /auth/me and /dentist/profile reflect photo
                me_resp = client.get("/api/v1/auth/me", headers=headers)
                assert me_resp.status_code == 200
                assert me_resp.json()["professional"]["profile_photo_url"] == avatar_url

                # 7. Change password test
                chg_resp = client.post(
                    "/api/v1/dentist/change-password",
                    headers=headers,
                    json={
                        "old_password": get_qa_test_password("QA_TEST_DENTIST_PASSWORD"),
                        "new_password": get_qa_test_password("QA_TEST_DENTIST_PASSWORD_NEW"),
                    },
                )
                assert chg_resp.status_code == 200
                assert "access_token" in chg_resp.json()

                # Verify old password no longer works
                dentist_email = me_resp.json()["user"]["email"]
                bad_login = client.post(
                    "/api/v1/auth/login",
                    json={"email": dentist_email, "password": get_qa_test_password("QA_TEST_DENTIST_PASSWORD"), "role": "DENTIST"},
                )
                assert bad_login.status_code == 401
        finally:
            clean_qa_user(email)

    def test_hu0064_user_preferences_and_reset(self):
        token, _, email = _register_dentist()
        headers = {"Authorization": f"Bearer {token}"}

        try:
            with httpx.Client(base_url=GATEWAY_BASE_URL, timeout=15.0) as client:
                # 1. Initial preferences (HU0064 CA1)
                pref_resp = client.get("/api/v1/settings/preferences", headers=headers)
                assert pref_resp.status_code == 200
                pref_data = pref_resp.json()
                assert pref_data["theme_mode"] == "SYSTEM"
                assert pref_data["push_notifications_enabled"] is True

                # 2. Update preferences
                upd_resp = client.put(
                    "/api/v1/settings/preferences",
                    headers=headers,
                    json={
                        "theme_mode": "DARK",
                        "push_notifications_enabled": False,
                        "share_anonymous_telemetry": True,
                    },
                )
                assert upd_resp.status_code == 200
                upd_data = upd_resp.json()
                assert upd_data["theme_mode"] == "DARK"
                assert upd_data["push_notifications_enabled"] is False
                assert upd_data["share_anonymous_telemetry"] is True

                # 3. Reset to defaults (HU0064 CA4)
                rst_resp = client.post("/api/v1/settings/preferences/reset", headers=headers)
                assert rst_resp.status_code == 200
                rst_data = rst_resp.json()
                assert rst_data["theme_mode"] == "SYSTEM"
                assert rst_data["push_notifications_enabled"] is True
                assert rst_data["share_anonymous_telemetry"] is False
        finally:
            clean_qa_user(email)
