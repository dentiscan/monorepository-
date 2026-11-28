"""DentiScan V19 — End-to-End Payment Ownership, Coexistence, Sandbox & Security Regression Suite.

Executes against isolated QA Gateway (:8005) and PostgreSQL (:5433), plus
direct Cloud-mode simulation (ENVIRONMENT=production, REAL_PAYMENTS_ENABLED=False).
Uses ephemeral runtime credentials only and cleans up all created test accounts.
"""

from __future__ import annotations

import os
import random
import secrets
import sys
import uuid
from decimal import Decimal
from pathlib import Path

import httpx
import psycopg2
import pytest

from tests.qa_safety_guard import (
    QA_GATEWAY_PORT,
    clean_qa_users_by_pattern,
    get_test_db_connection,
    register_test_user,
    verify_all_guards,
)

GATEWAY_QA_URL = os.environ.get("GATEWAY_QA_URL", f"http://localhost:{QA_GATEWAY_PORT}")
REPO_ROOT = Path(__file__).resolve().parents[1]


def _ephemeral_secret() -> str:
    return f"V19_{secrets.token_urlsafe(12)}!9a"


def _auth_header(token: str) -> dict:
    return {"Authorization": f"Bearer {token}"}


def _register_and_login_dentist(client: httpx.Client, tag: str) -> dict:
    email = f"v19_test_dent_{tag}@example.com"
    pwd = _ephemeral_secret()
    register_test_user(email)
    resp = None
    for _attempt in range(5):
        cop = f"{random.randint(100000, 999999)}"
        resp = client.post(
            "/api/v1/registration/dentist",
            headers={"Idempotency-Key": f"v19dent-{tag}-{uuid.uuid4().hex[:8]}"},
            data={
                "email": email,
                "password": pwd,
                "first_name": "Mateo",
                "last_name": f"Valdez{tag}",
                "cop_number": cop,
                "phone": "999888777",
                "clinic_name": f"Clinica V19 {tag}",
                "clinic_address": "Av. Universitaria 123",
                "clinic_city": "Lima",
                "clinic_district": "San Miguel",
                "clinic_latitude": "-12.075",
                "clinic_longitude": "-77.082",
                "consent_accepted": "true",
                "consent_version": "1.0",
            },
        )
        if resp.status_code != 409:
            break
    assert resp is not None and resp.status_code == 201, f"Dentist registration failed: {resp.status_code} {resp.text}"
    reg = resp.json()

    login = client.post("/api/v1/auth/login", json={"email": email, "password": pwd})
    assert login.status_code == 200, f"Dentist login failed: {login.status_code} {login.text}"
    ldata = login.json()

    dash = client.get("/api/v1/clinics/dashboard", headers=_auth_header(ldata["access_token"]))
    assert dash.status_code == 200, f"Dashboard failed: {dash.status_code} {dash.text}"
    clinic_id = dash.json()["clinic_id"]

    return {
        "email": email,
        "token": ldata["access_token"],
        "headers": _auth_header(ldata["access_token"]),
        "user_id": ldata["user"]["id"],
        "clinic_id": clinic_id,
        "reg": reg,
    }


def _register_and_login_patient(client: httpx.Client, tag: str, invitation_code: str | None = None) -> dict:
    email = f"v19_test_pat_{tag}@example.com"
    pwd = _ephemeral_secret()
    register_test_user(email)
    body = {
        "email": email,
        "password": pwd,
        "full_name": f"Lucia Mendoza {tag}",
        "phone": "987654321",
        "consent_accepted": True,
        "consent_version": "1.0",
    }
    if invitation_code:
        body["invitation_code"] = invitation_code
    reg = client.post("/api/v1/registration/patient", json=body)
    assert reg.status_code == 201, f"Patient registration failed: {reg.status_code} {reg.text}"
    reg_data = reg.json()

    login = client.post("/api/v1/auth/login", json={"email": email, "password": pwd})
    assert login.status_code == 200, f"Patient login failed: {login.status_code} {login.text}"
    ldata = login.json()
    pat = reg_data["patient"]
    return {
        "email": email,
        "token": ldata["access_token"],
        "headers": _auth_header(ldata["access_token"]),
        "user_id": str(ldata["user"]["id"]),
        "profile_id": str(pat["id"]),
    }


def _create_send_and_approve_budget(
    client: httpx.Client,
    dentist_headers: dict,
    patient_headers: dict,
    patient_profile_id: str,
    title: str,
    amount: float,
) -> dict:
    c_resp = client.post(
        f"/api/v1/patients/{patient_profile_id}/budgets",
        headers=dentist_headers,
        json={
            "title": title,
            "treatment_duration_value": 2,
            "treatment_duration_unit": "semanas",
            "items": [
                {
                    "procedure_name": "Endodoncia + Corona Cerámica",
                    "tooth_number": 16,
                    "unit_price": amount,
                    "quantity": 1,
                }
            ],
        },
    )
    assert c_resp.status_code == 201, f"Create budget failed: {c_resp.status_code} {c_resp.text}"
    budget = c_resp.json()
    bid = budget["id"]

    s_resp = client.post(f"/api/v1/budgets/{bid}/send", headers=dentist_headers)
    assert s_resp.status_code == 200, f"Send budget failed: {s_resp.status_code} {s_resp.text}"

    a_resp = client.patch(
        f"/api/v1/budgets/{bid}/status",
        headers=patient_headers,
        json={"status": "APPROVED"},
    )
    assert a_resp.status_code == 200, f"Approve budget failed: {a_resp.status_code} {a_resp.text}"
    return a_resp.json()


def _cleanup_v19_test_users():
    conn = get_test_db_connection()
    try:
        with conn.cursor() as cur:
            cur.execute("SELECT id::text FROM identity_schema.users WHERE email LIKE %s;", ("v19_test_%@example.com",))
            uids = [r[0] for r in cur.fetchall()]
            if uids:
                cur.execute(
                    "SELECT id::text FROM clinic_schema.clinics WHERE professional_id IN (SELECT id FROM professional_schema.professionals WHERE user_id = ANY(%s::uuid[]));",
                    (uids,),
                )
                cids = [r[0] for r in cur.fetchall()]
                if cids:
                    cur.execute("DELETE FROM clinic_schema.user_notifications WHERE clinic_id = ANY(%s::uuid[]);", (cids,))
                    cur.execute("DELETE FROM clinic_schema.payment_transactions WHERE clinic_id = ANY(%s::uuid[]);", (cids,))
                    cur.execute("DELETE FROM clinic_schema.installments WHERE plan_id IN (SELECT id FROM clinic_schema.installment_plans WHERE clinic_id = ANY(%s::uuid[]));", (cids,))
                    cur.execute("DELETE FROM clinic_schema.installment_plans WHERE clinic_id = ANY(%s::uuid[]);", (cids,))
                    cur.execute("DELETE FROM clinic_schema.treatment_budgets WHERE clinic_id = ANY(%s::uuid[]);", (cids,))
                    cur.execute("DELETE FROM clinic_schema.chat_threads WHERE clinic_id = ANY(%s::uuid[]);", (cids,))
                    cur.execute("UPDATE clinic_schema.clinics SET is_active = false WHERE id = ANY(%s::uuid[]);", (cids,))
                    # Only delete clinics with no immutable audit references in invitation_redemptions
                    cur.execute(
                        "DELETE FROM clinic_schema.clinics c WHERE c.id = ANY(%s::uuid[]) AND NOT EXISTS (SELECT 1 FROM clinic_schema.invitation_redemptions r WHERE r.clinic_id = c.id);",
                        (cids,),
                    )
                cur.execute(
                    "DELETE FROM clinic_schema.patient_payment_methods pm WHERE pm.user_id = ANY(%s::uuid[]) AND NOT EXISTS (SELECT 1 FROM clinic_schema.patient_merchant_authorizations ma WHERE ma.payment_method_id = pm.id);",
                    (uids,),
                )
                cur.execute(
                    "DELETE FROM clinic_schema.patient_merchant_authorizations ma WHERE ma.patient_id = ANY(%s::uuid[]) AND NOT EXISTS (SELECT 1 FROM clinic_schema.patient_merchant_authorization_events ev WHERE ev.authorization_id = ma.id);",
                    (uids,),
                )
                cur.execute("DELETE FROM professional_schema.professionals WHERE user_id = ANY(%s::uuid[]);", (uids,))
                cur.execute("DELETE FROM subscription_schema.subscriptions WHERE user_id = ANY(%s::uuid[]);", (uids,))
                cur.execute("DELETE FROM identity_schema.users WHERE id = ANY(%s::uuid[]);", (uids,))
        conn.commit()
    finally:
        conn.close()


@pytest.fixture(scope="module", autouse=True)
def _v19_guard_and_cleanup():
    verify_all_guards(GATEWAY_QA_URL)
    _cleanup_v19_test_users()
    yield
    _cleanup_v19_test_users()


def test_01_permanent_code_linking_dual_id_ownership_and_card_yape_e2e():
    """Verifies permanent code link, dual IDs (user_id != profile_id), Tarjeta + Yape coexistence, and patient endpoints."""
    tag = uuid.uuid4().hex[:6]
    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=20.0) as client:
        dentist = _register_and_login_dentist(client, f"pcode_{tag}")
        shared_res = client.get("/api/v1/clinics/invitations/shared", headers=dentist["headers"])
        assert shared_res.status_code == 200
        perm_code = shared_res.json()["code"]

        patient = _register_and_login_patient(client, f"pcode_{tag}")
        assert patient["user_id"] != patient["profile_id"], "Dual identity model expected"

        link_res = client.post(
            "/api/v1/patients/me/link-invitation",
            headers=patient["headers"],
            json={"code": perm_code},
        )
        assert link_res.status_code == 200, f"Link permanent code failed: {link_res.text}"

        # Register BOTH Tarjeta and Yape simultaneously
        card_res = client.post(
            "/api/v1/patient/payment-methods",
            headers=patient["headers"],
            json={
                "type": "TARJETA",
                "card_token": f"demo_card_token_{tag}",
                "card_holder": "Lucia Mendoza",
                "brand": "Visa",
                "last_four": "4242",
                "card_exp_month": "10",
                "card_exp_year": "2030",
            },
        )
        assert card_res.status_code == 201, card_res.text
        card_pm = card_res.json()

        yape_res = client.post(
            "/api/v1/patient/payment-methods",
            headers=patient["headers"],
            json={
                "type": "YAPE",
                "phone_number": "987654321",
                "approval_code": "123456",
            },
        )
        assert yape_res.status_code == 201, yape_res.text
        yape_pm = yape_res.json()

        methods = client.get("/api/v1/patient/payment-methods", headers=patient["headers"])
        assert methods.status_code == 200
        mdata = methods.json()
        assert len(mdata["methods"]) == 2
        assert {m["type"] for m in mdata["methods"]} == {"TARJETA", "YAPE"}

        # Budget 1 (#3018B879 replica S/ 710.00) -> pay via Card (1 installment cash)
        b1 = _create_send_and_approve_budget(
            client, dentist["headers"], patient["headers"], patient["profile_id"], "Plan #3018B879 Replica", 710.0
        )
        # Also create v2 DRAFT (should not block v1 APPROVED!)
        draft_v2 = client.post(
            f"/api/v1/patients/{patient['profile_id']}/budgets",
            headers=dentist["headers"],
            json={
                "title": "Plan #3018B879 v2 Draft",
                "plan_id": b1.get("plan_id"),
                "items": [{"procedure_name": "Ajuste v2", "tooth_number": 16, "unit_price": 710.0, "quantity": 1}],
            },
        )
        assert draft_v2.status_code == 201

        plan_res = client.post(
            "/api/v1/patient/installment-plans",
            headers=patient["headers"],
            json={
                "budget_id": b1["id"],
                "clinic_id": dentist["clinic_id"],
                "total_amount": 710.0,
                "number_of_installments": 1,
                "budget_version": 1,
                "charge_mode": "MANUAL",
                "payment_method_id": card_pm["id"],
                "installments": [{"installment_number": 1, "due_date": "2026-12-15", "amount": 710.0}],
            },
        )
        assert plan_res.status_code in (200, 201), f"Ownership fix regression: {plan_res.status_code} {plan_res.text}"
        plan1 = plan_res.json()
        inst1_id = plan1["installments"][0]["id"]

        # Switch to Yape BEFORE paying! Recreates/updates unpaid plan method cleanly
        switch_res = client.post(
            "/api/v1/patient/installment-plans",
            headers=patient["headers"],
            json={
                "budget_id": b1["id"],
                "clinic_id": dentist["clinic_id"],
                "total_amount": 710.0,
                "number_of_installments": 1,
                "budget_version": 1,
                "charge_mode": "MANUAL",
                "payment_method_id": yape_pm["id"],
                "installments": [{"installment_number": 1, "due_date": "2026-12-15", "amount": 710.0}],
            },
        )
        assert switch_res.status_code in (200, 201), switch_res.text
        inst1_id = switch_res.json()["installments"][0]["id"]

        # Negative sandbox Yape OTP 000000 must fail safely and NOT mutate budget
        bad_yape = client.post(
            f"/api/v1/patient/installments/{inst1_id}/pay",
            headers=patient["headers"],
            json={
                "amount": 710.0,
                "payment_method_id": yape_pm["id"],
                "yape_phone": "987 654 321",
                "yape_otp": "000000",
                "attempt_id": f"v19_fail_{tag}",
            },
        )
        assert bad_yape.status_code in (400, 402), bad_yape.text

        # Valid Yape payment
        pay_yape = client.post(
            f"/api/v1/patient/installments/{inst1_id}/pay",
            headers=patient["headers"],
            json={
                "amount": 710.0,
                "payment_method_id": yape_pm["id"],
                "yape_phone": "987 654 321",
                "yape_otp": "654321",
                "attempt_id": f"v19_yape_{tag}",
            },
        )
        assert pay_yape.status_code == 200, pay_yape.text
        pdata = pay_yape.json()
        assert pdata["status"] == "success"
        assert pdata["plan_status"] == "COMPLETED"
        assert pdata["payment_method"] == "YAPE"
        assert pdata["is_simulated"] is True
        assert pdata["real_payments_enabled"] is False
        assert pdata["payment_mode"] == "SANDBOX_SIMULATED"

        # Same attempt_id -> idempotent replay (no double charge!)
        replay = client.post(
            f"/api/v1/patient/installments/{inst1_id}/pay",
            headers=patient["headers"],
            json={
                "amount": 710.0,
                "payment_method_id": yape_pm["id"],
                "yape_phone": "987 654 321",
                "attempt_id": f"v19_yape_{tag}",
            },
        )
        assert replay.status_code == 200 and replay.json().get("idempotent_replay") is True

        # New attempt_id on PAID installment -> rejected cleanly
        dup_pay = client.post(
            f"/api/v1/patient/installments/{inst1_id}/pay",
            headers=patient["headers"],
            json={
                "amount": 710.0,
                "payment_method_id": yape_pm["id"],
                "yape_phone": "987 654 321",
                "attempt_id": f"v19_dup2_{tag}",
            },
        )
        assert dup_pay.status_code in (400, 409)

        # Patient /payments and /chat/threads/{id}/read no longer return 404 for PATIENT role
        pat_payments = client.get(f"/api/v1/patients/{patient['profile_id']}/payments", headers=patient["headers"])
        assert pat_payments.status_code == 200, pat_payments.text
        assert len(pat_payments.json()) >= 1
        assert pat_payments.json()[0]["payment_method"] == "YAPE"

        threads = client.get("/api/v1/chat/threads", headers=patient["headers"])
        assert threads.status_code == 200
        if threads.json():
            tid = threads.json()[0]["id"]
            mark_read = client.patch(f"/api/v1/chat/threads/{tid}/read", headers=patient["headers"])
            assert mark_read.status_code == 200, mark_read.text

        # Dentist O-044 operations reflect exact patient name + YAPE (not "Paciente" / "Cuotas (Tarjeta)")
        ops = client.get(f"/api/v1/finances/operations?search={tag}", headers=dentist["headers"])
        assert ops.status_code == 200
        op_items = ops.json()["operations"]
        assert any(o["status"] == "PAGADO" and o["payment_method"] == "YAPE" and tag in o["patient_name"] for o in op_items), op_items


def test_02_individual_invitation_card_installments_reuse_and_cross_account_test_instruments():
    """Verifies individual invite linking, 3-cuota Card AUTO_DEBIT/reuse across budgets, and same 4242/987654321 across test accounts."""
    tag = uuid.uuid4().hex[:6]
    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=20.0) as client:
        dentist = _register_and_login_dentist(client, f"ind_{tag}")
        ind_res = client.post(
            "/api/v1/clinics/invitations/individual",
            headers=dentist["headers"],
            json={"patient_name": f"Paciente Indiv {tag}"},
        )
        assert ind_res.status_code == 201
        ind_code = ind_res.json()["code"]

        # Patient A links at registration using individual code; Patient B uses SAME synthetic 4242 & 987654321 in Clinic B!
        pat_a = _register_and_login_patient(client, f"indA_{tag}", invitation_code=ind_code)
        dentist_b = _register_and_login_dentist(client, f"indB_{tag}")
        shared_b = client.get("/api/v1/clinics/invitations/shared", headers=dentist_b["headers"]).json()["code"]
        pat_b = _register_and_login_patient(client, f"indB_{tag}", invitation_code=shared_b)

        for p_info, suffix in ((pat_a, f"a_{tag}"), (pat_b, f"b_{tag}")):
            r_c = client.post(
                "/api/v1/patient/payment-methods",
                headers=p_info["headers"],
                json={
                    "type": "TARJETA",
                    "card_token": f"demo_card_token_{suffix}",
                    "card_holder": "Test Holder",
                    "brand": "Visa",
                    "last_four": "4242",
                    "card_exp_month": "11",
                    "card_exp_year": "2031",
                },
            )
            assert r_c.status_code == 201, f"Card conflict across test accounts: {r_c.text}"
            r_y = client.post(
                "/api/v1/patient/payment-methods",
                headers=p_info["headers"],
                json={"type": "YAPE", "phone_number": "987654321", "approval_code": "112233"},
            )
            assert r_y.status_code == 201, f"Yape phone conflict across test accounts: {r_y.text}"
            p_info["card_id"] = r_c.json()["id"]
            p_info["yape_id"] = r_y.json()["id"]

        # Grant merchant mandate & create 3-cuota AUTO_DEBIT plan for Patient A
        mandate = client.post(
            "/api/v1/patient/merchant-authorizations",
            headers=pat_a["headers"],
            json={
                "payment_method_id": pat_a["card_id"],
                "clinic_id": dentist["clinic_id"],
                "consent_given": True,
                "terms_version": "v1.0",
            },
        )
        assert mandate.status_code in (200, 201), mandate.text
        auth_id = mandate.json()["id"]

        b_cuotas = _create_send_and_approve_budget(
            client, dentist["headers"], pat_a["headers"], pat_a["profile_id"], "Plan Ortodoncia 3 Cuotas", 900.0
        )
        p_cuotas = client.post(
            "/api/v1/patient/installment-plans",
            headers=pat_a["headers"],
            json={
                "budget_id": b_cuotas["id"],
                "clinic_id": dentist["clinic_id"],
                "total_amount": 900.0,
                "number_of_installments": 3,
                "budget_version": 1,
                "charge_mode": "AUTO_DEBIT",
                "payment_method_id": pat_a["card_id"],
                "authorization_id": auth_id,
                "installments": [
                    {"installment_number": 1, "due_date": "2026-12-01", "amount": 300.0},
                    {"installment_number": 2, "due_date": "2027-01-01", "amount": 300.0},
                    {"installment_number": 3, "due_date": "2027-02-01", "amount": 300.0},
                ],
            },
        )
        assert p_cuotas.status_code in (200, 201), p_cuotas.text
        insts = p_cuotas.json()["installments"]

        # Pay quota 1 via reused saved Card
        pay1 = client.post(
            f"/api/v1/patient/installments/{insts[0]['id']}/pay",
            headers=pat_a["headers"],
            json={
                "amount": 300.0,
                "payment_method_id": pat_a["card_id"],
                "card_token": f"demo_card_fresh_{tag}_1",
                "attempt_id": f"v19_c1_{tag}",
            },
        )
        assert pay1.status_code == 200, pay1.text
        assert pay1.json()["plan_pending_balance"] == 600.0

        # Active cuotas must block modifying/deleting Card
        del_card = client.delete(f"/api/v1/patient/payment-methods/{pat_a['card_id']}", headers=pat_a["headers"])
        assert del_card.status_code == 403

        # Reuse saved Card WITHOUT re-registering on Budget #2 (cash) while Cuotas 2 & 3 remain on Budget #1!
        b2 = _create_send_and_approve_budget(
            client, dentist["headers"], pat_a["headers"], pat_a["profile_id"], "Plan Profilaxis 2", 180.0
        )
        p2 = client.post(
            "/api/v1/patient/installment-plans",
            headers=pat_a["headers"],
            json={
                "budget_id": b2["id"],
                "clinic_id": dentist["clinic_id"],
                "total_amount": 180.0,
                "number_of_installments": 1,
                "budget_version": 1,
                "charge_mode": "MANUAL",
                "payment_method_id": pat_a["card_id"],
                "installments": [{"installment_number": 1, "due_date": "2026-12-10", "amount": 180.0}],
            },
        )
        assert p2.status_code in (200, 201), p2.text
        pay_b2 = client.post(
            f"/api/v1/patient/installments/{p2.json()['installments'][0]['id']}/pay",
            headers=pat_a["headers"],
            json={
                "amount": 180.0,
                "payment_method_id": pat_a["card_id"],
                "card_token": f"demo_card_fresh_{tag}_b2",
                "attempt_id": f"v19_b2_{tag}",
            },
        )
        assert pay_b2.status_code == 200, pay_b2.text
        assert pay_b2.json()["plan_status"] == "COMPLETED"

        # Cross-patient isolation: Patient B MUST get 403 when trying to create plan or read payments for Patient A!
        attack_plan = client.post(
            "/api/v1/patient/installment-plans",
            headers=pat_b["headers"],
            json={
                "budget_id": b_cuotas["id"],
                "clinic_id": dentist["clinic_id"],
                "total_amount": 900.0,
                "number_of_installments": 1,
                "budget_version": 1,
                "installments": [{"installment_number": 1, "due_date": "2026-12-01", "amount": 900.0}],
            },
        )
        assert attack_plan.status_code == 403

        attack_pay = client.post(
            f"/api/v1/patient/installments/{insts[1]['id']}/pay",
            headers=pat_b["headers"],
            json={"amount": 300.0, "yape_phone": "987654321", "attempt_id": f"v19_atk_{tag}"},
        )
        assert attack_pay.status_code == 403

        attack_hist = client.get(f"/api/v1/patients/{pat_a['profile_id']}/payments", headers=pat_b["headers"])
        assert attack_hist.status_code == 403

        # Tampered amount & stale budget version must fail cleanly
        b3 = _create_send_and_approve_budget(
            client, dentist["headers"], pat_a["headers"], pat_a["profile_id"], "Plan Integridad", 400.0
        )
        bad_amt = client.post(
            "/api/v1/patient/installment-plans",
            headers=pat_a["headers"],
            json={
                "budget_id": b3["id"],
                "clinic_id": dentist["clinic_id"],
                "total_amount": 10.0,
                "number_of_installments": 1,
                "budget_version": 1,
                "installments": [{"installment_number": 1, "due_date": "2026-12-01", "amount": 10.0}],
            },
        )
        assert bad_amt.status_code == 400

        bad_ver = client.post(
            "/api/v1/patient/installment-plans",
            headers=pat_a["headers"],
            json={
                "budget_id": b3["id"],
                "clinic_id": dentist["clinic_id"],
                "total_amount": 400.0,
                "number_of_installments": 1,
                "budget_version": 99,
                "installments": [{"installment_number": 1, "due_date": "2026-12-01", "amount": 400.0}],
            },
        )
        assert bad_ver.status_code == 409


def test_03_cloud_production_env_sandbox_payments_and_no_sql_grant_http_fallback(monkeypatch):
    """Simulates AWS V18 flags (ENVIRONMENT=production, REAL_PAYMENTS_ENABLED=False, SQL permission blocked) inside clinic_service."""
    clinic_root = REPO_ROOT / "backend" / "clinic_service"
    sys.path.insert(0, str(clinic_root))
    conn = get_test_db_connection()
    # Set QA DB URL from existing psycopg2 connection params
    from tests.qa_safety_guard import QA_DB_HOST, QA_DB_PASS, QA_DB_PORT, QA_DB_USER, QA_DB_NAME
    os.environ["DATABASE_URL"] = f"postgresql+psycopg2://{QA_DB_USER}:{QA_DB_PASS}@{QA_DB_HOST}:{QA_DB_PORT}/{QA_DB_NAME}"
    conn.close()

    # Create real dentist + patient + budget via Gateway QA first, then exercise clinic_service directly in simulated AWS mode
    tag = uuid.uuid4().hex[:6]
    with httpx.Client(base_url=GATEWAY_QA_URL, timeout=20.0) as client:
        dentist = _register_and_login_dentist(client, f"cloudsim_{tag}")
        perm = client.get("/api/v1/clinics/invitations/shared", headers=dentist["headers"]).json()["code"]
        pat = _register_and_login_patient(client, f"cloudsim_{tag}", invitation_code=perm)
        budget = _create_send_and_approve_budget(
            client, dentist["headers"], pat["headers"], pat["profile_id"], "Plan Cloud Simulado", 500.0
        )
        yape = client.post(
            "/api/v1/patient/payment-methods",
            headers=pat["headers"],
            json={"type": "YAPE", "phone_number": "987654321", "approval_code": "123456"},
        )
        assert yape.status_code == 201
        yape_id = yape.json()["id"]

    # Evict cached gateway app module cleanly so we can inspect clinic_service directly
    for mod in [m for m in list(sys.modules) if m == "app" or m.startswith("app.")]:
        sys.modules.pop(mod, None)

    import app.core.config as clinic_cfg
    import app.core.identity_resolver as id_res
    import app.api.patient_finances as pf
    from app.core.database import SessionLocal
    from app.schemas.patient_payments import InstallmentPlanCreate, PayInstallmentRequest
    from fastapi import HTTPException

    monkeypatch.setattr(clinic_cfg.settings, "ENVIRONMENT", "production")
    monkeypatch.setattr(clinic_cfg.settings, "REAL_PAYMENTS_ENABLED", False)
    monkeypatch.setattr(clinic_cfg.settings, "ALLOW_PAYMENT_SIMULATION", False)
    # Simulate missing cross-schema SQL privilege + resolve via Identity HTTP mock pointing at real Gateway user/profile
    monkeypatch.setattr(id_res, "_query_sql_profiles_for_identifiers", lambda db_s, ids: ([], False))
    monkeypatch.setattr(
        id_res,
        "fetch_patient_profile_via_http",
        lambda ident, by_user=False, timeout=2.5: {"id": pat["profile_id"], "user_id": pat["user_id"]}
        if str(ident) in (pat["profile_id"], pat["user_id"])
        else None,
    )
    monkeypatch.setattr(
        id_res,
        "fetch_user_via_http",
        lambda uid, timeout=2.5: {"id": pat["user_id"], "email": pat["email"], "status": "ACTIVE"}
        if str(uid) == pat["user_id"]
        else None,
    )

    db = SessionLocal()
    try:
        # 1. Ownership check passes even with SQL blocked and ENVIRONMENT=production!
        plan = pf.create_patient_installment_plan(
            user_id=uuid.UUID(pat["user_id"]),
            payload=InstallmentPlanCreate(
                budget_id=uuid.UUID(budget["id"]),
                clinic_id=uuid.UUID(dentist["clinic_id"]),
                total_amount=Decimal("500.00"),
                number_of_installments=1,
                budget_version=1,
                payment_method_id=uuid.UUID(yape_id),
                installments=[{"installment_number": 1, "due_date": "2026-12-20", "amount": Decimal("500.00")}],
            ),
            db=db,
        )
        inst_id = plan.installments[0].id

        # 2. Yape payment succeeds as sandbox simulated EVEN under ENVIRONMENT=production + REAL_PAYMENTS_ENABLED=False!
        res_pay = pf.pay_installment(
            installment_id=inst_id,
            payload=PayInstallmentRequest(
                amount=Decimal("500.00"),
                payment_method_id=uuid.UUID(yape_id),
                yape_phone="987 654 321",
                attempt_id=f"v19_cloud_yape_{tag}",
            ),
            x_patient_id=pat["user_id"],
            x_user_email=pat["email"],
            x_staff_user_id=None,
            x_staff_role=None,
            x_staff_clinic_id=None,
            db=db,
        )
        assert res_pay["status"] == "success"
        assert res_pay["is_simulated"] is True
        assert res_pay["real_payments_enabled"] is False
        assert res_pay["payment_mode"] == "SANDBOX_SIMULATED"
        assert res_pay["charge_id"].startswith("SIM-YAPE-")

        # 3. Non-demo tok_mp_* token with @example.com STILL enforces pre-commit email rejection even in AWS flags!
        with pytest.raises(HTTPException) as exc_mp:
            pf.pay_installment(
                installment_id=inst_id,
                payload=PayInstallmentRequest(
                    amount=Decimal("500.00"),
                    card_token=f"tok_mp_non_demo_{tag}",
                    attempt_id=f"v19_non_demo_{tag}",
                ),
                x_patient_id=pat["user_id"],
                x_user_email=pat["email"],
                x_staff_user_id=None,
                x_staff_role=None,
                x_staff_clinic_id=None,
                db=db,
            )
        assert exc_mp.value.status_code == 400
    finally:
        db.close()
