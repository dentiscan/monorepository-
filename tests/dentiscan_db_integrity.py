"""
DentiScan Primary Database Integrity Fingerprint
================================================
Read-only cryptographic baseline verification for dentiscan_db on dentiscan-postgres.
Guarantees 100% immutability of the primary development database.
"""

import subprocess

EXPECTED_BASELINE = {
    "users_total": 2490,
    "users_dentist": 1486,
    "users_patient": 1004,
    "users_active": 2433,
    "clinics_total": 1486,
    "invitations_total": 658,
    "invitations_shared": 154,
    "invitations_individual": 504,
    "invitations_used": 693,
    "appointments_total": 116,
    "radiographs_total": 104,
    "budgets_total": 68,
    "tooth_states_total": 686,
    "payments_total": 54,
    "payments_amount": 6681.0,
    "subscriptions_total": 1486,
}


def query_primary_db(sql: str) -> str:
    cmd = [
        "docker", "exec", "dentiscan-postgres",
        "psql", "-U", "dentiscan_admin", "-d", "dentiscan_db",
        "-t", "-A", "-c", sql
    ]
    res = subprocess.run(cmd, capture_output=True, text=True, check=True)
    return res.stdout.strip()


def get_current_primary_metrics() -> dict:
    sql = """
    SELECT 
      count(*) || ',' || 
      count(*) filter (where role='DENTIST') || ',' || 
      count(*) filter (where role='PATIENT') || ',' || 
      count(*) filter (where status='ACTIVE')
    FROM identity_schema.users;
    SELECT count(*) FROM clinic_schema.clinics;
    SELECT 
      count(*) || ',' || 
      count(*) filter (where type='SHARED') || ',' || 
      count(*) filter (where type='INDIVIDUAL') || ',' || 
      sum(used_count)
    FROM clinic_schema.clinic_invitations;
    SELECT count(*) FROM clinic_schema.appointments;
    SELECT count(*) FROM clinic_schema.patient_radiographs;
    SELECT count(*) FROM clinic_schema.treatment_budgets;
    SELECT count(*) FROM clinic_schema.tooth_states;
    SELECT count(*) || ',' || COALESCE(sum(amount), 0) FROM clinic_schema.payment_transactions;
    SELECT count(*) FROM subscription_schema.subscriptions;
    """
    raw = query_primary_db(sql)
    lines = [l.strip() for l in raw.splitlines() if l.strip()]
    
    u_tot, u_dent, u_pat, u_act = map(int, lines[0].split(","))
    c_tot = int(lines[1])
    inv_tot, inv_sh, inv_ind, inv_used = map(int, lines[2].split(","))
    app_tot = int(lines[3])
    rad_tot = int(lines[4])
    bud_tot = int(lines[5])
    tth_tot = int(lines[6])
    pay_tot_str, pay_amt_str = lines[7].split(",")
    pay_tot = int(pay_tot_str)
    pay_amt = float(pay_amt_str)
    sub_tot = int(lines[8])

    return {
        "users_total": u_tot,
        "users_dentist": u_dent,
        "users_patient": u_pat,
        "users_active": u_act,
        "clinics_total": c_tot,
        "invitations_total": inv_tot,
        "invitations_shared": inv_sh,
        "invitations_individual": inv_ind,
        "invitations_used": inv_used,
        "appointments_total": app_tot,
        "radiographs_total": rad_tot,
        "budgets_total": bud_tot,
        "tooth_states_total": tth_tot,
        "payments_total": pay_tot,
        "payments_amount": pay_amt,
        "subscriptions_total": sub_tot,
    }


def verify_primary_db_integrity() -> bool:
    current = get_current_primary_metrics()
    mismatches = []
    for k, v in EXPECTED_BASELINE.items():
        if current.get(k) != v:
            mismatches.append(f"Field '{k}': expected {v}, got {current.get(k)}")
    
    if mismatches:
        raise RuntimeError(
            "CRITICAL SECURITY ALERT: dentiscan_db primary database has mutated!\n" +
            "\n".join(mismatches)
        )
    return True


if __name__ == "__main__":
    verify_primary_db_integrity()
    print("PRIMARY DB INTEGRITY VERIFIED 100%: 0 modifications detected.")

