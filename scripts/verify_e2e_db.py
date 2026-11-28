import os
import json
import psycopg2
from psycopg2.extras import RealDictCursor

from qa_target_guard import assert_safe_qa_db

# Requiere DATABASE_URL explicito apuntando a QA (:5433 / dentiscan_test_db) o Staging autorizado
db_url = os.environ.get("DATABASE_URL")
assert_safe_qa_db(db_url or "", allow_staging_db=True, verify_connection=True)

try:
    conn = psycopg2.connect(db_url)
    cursor = conn.cursor(cursor_factory=RealDictCursor)
    
    email = "dr.valentin.e2e@dentiscan.pe"
    cop = "68124"
    
    # 1. Identity
    cursor.execute("""
        SELECT id, email, role, is_active, created_at, 
               concat(substring(hashed_password from 1 for 15), '...') as password_hash_sample
        FROM identity_schema.users 
        WHERE email = %s
    """, (email,))
    user = cursor.fetchone()
    
    # 2. Professional
    cursor.execute("""
        SELECT id, user_id, first_name, last_name, cop_number, consent_accepted, consent_version, consent_accepted_at
        FROM professional_schema.professionals
        WHERE cop_number = %s
    """, (cop,))
    prof = cursor.fetchone()
    
    # 3. Documents
    cursor.execute("""
        SELECT id, professional_id, file_name, file_path, document_type, uploaded_at
        FROM professional_schema.credential_documents
        WHERE professional_id = %s
    """, (prof["id"] if prof else None,))
    docs = cursor.fetchall()
    
    # 4. Clinic
    cursor.execute("""
        SELECT id, professional_id, name, address, latitude, longitude, created_at
        FROM clinic_schema.clinics
        WHERE professional_id = %s
    """, (prof["id"] if prof else None,))
    clinic = cursor.fetchone()
    
    # 5. Schedules
    cursor.execute("""
        SELECT id, clinic_id, day_of_week, open_time, close_time, is_closed
        FROM clinic_schema.schedules
        WHERE clinic_id = %s
        ORDER BY id
    """, (clinic["id"] if clinic else None,))
    schedules = cursor.fetchall()
    
    # 6. Subscription
    cursor.execute("""
        SELECT id, user_id, plan_type, status, start_date, end_date, created_at
        FROM subscription_schema.subscriptions
        WHERE user_id = %s
    """, (user["id"] if user else None,))
    subscription = cursor.fetchone()
    
    # 7. Saga
    cursor.execute("""
        SELECT saga_id, user_id, current_step, status, started_at, completed_at,
               request_payload ? 'password' as contains_clear_password
        FROM saga_schema.registration_sagas
        WHERE user_id = %s
    """, (user["id"] if user else None,))
    saga = cursor.fetchone()
    
    def json_serial(obj):
        if hasattr(obj, 'isoformat'):
            return obj.isoformat()
        return str(obj)

    report = {
        "identity_user": user,
        "professional": prof,
        "credential_documents": docs,
        "clinic": clinic,
        "schedules_count": len(schedules),
        "schedules_sample": schedules[:3],
        "subscription": subscription,
        "registration_saga": saga
    }
    
    print(json.dumps(report, indent=2, default=json_serial))

except Exception as e:
    print(f"ERROR: {e}")
