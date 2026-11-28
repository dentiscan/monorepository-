import os
import json
from datetime import datetime, timezone
from zoneinfo import ZoneInfo
from sqlalchemy import create_engine, text
from sqlalchemy.orm import sessionmaker

_db_user = os.environ.get("QA_DB_USER", "dentiscan_test_admin")
_db_pass = os.environ.get("QA_DB_PASS") or os.environ.get("POSTGRES_PASSWORD") or "placeholder_qa_db_password"
_db_host = os.environ.get("QA_DB_HOST", "dentiscan-postgres-test")
_db_port = os.environ.get("QA_DB_PORT", "5432")
_db_name = os.environ.get("QA_DB_NAME", "dentiscan_test_db")
DATABASE_URL = os.environ.get("DATABASE_URL") or f"postgresql://{_db_user}:{_db_pass}@{_db_host}:{_db_port}/{_db_name}"
engine = create_engine(DATABASE_URL)
Session = sessionmaker(bind=engine)
db = Session()

clinic_id = "18ebc141-3dbc-4e37-8a55-13b2dc2f65f8"

# Query profiles
rows = db.execute(text("""
    SELECT p.id, p.user_id, p.first_name, p.last_name, p.full_name, u.email, p.priority, p.created_at
    FROM identity_schema.patient_profiles p
    JOIN identity_schema.users u ON p.user_id = u.id
    WHERE p.clinic_id = :cid
    ORDER BY p.first_name
"""), {"cid": clinic_id}).fetchall()

print(f"Total profiles: {len(rows)}")

for r in rows:
    pid = r.id
    name = f"{r.first_name or ''} {r.last_name or ''}".strip() or r.full_name or "Paciente"
    
    # 1. Radiographs
    rads = db.execute(text("""
        SELECT id, original_filename, ai_status, created_at, image_url 
        FROM clinic_schema.patient_radiographs 
        WHERE patient_id = :pid AND clinic_id = :cid
        ORDER BY created_at DESC
    """), {"pid": pid, "cid": clinic_id}).fetchall()
    
    # 2. Budgets
    budgets = db.execute(text("""
        SELECT id, status, total_amount, is_current, created_at, updated_at
        FROM clinic_schema.treatment_budgets
        WHERE patient_id = :pid AND clinic_id = :cid
        ORDER BY created_at DESC
    """), {"pid": pid, "cid": clinic_id}).fetchall()
    
    # 3. Orders
    orders = db.execute(text("""
        SELECT id, order_number, concept, status, created_at
        FROM clinic_schema.clinical_orders
        WHERE patient_id = :pid AND clinic_id = :cid
        ORDER BY created_at DESC
    """), {"pid": pid, "cid": clinic_id}).fetchall()
    
    # 4. Appts
    appts = db.execute(text("""
        SELECT id, appointment_date, appointment_time, status, reason, appointment_type
        FROM clinic_schema.appointments
        WHERE patient_id = :pid AND clinic_id = :cid
        ORDER BY appointment_date DESC
    """), {"pid": pid, "cid": clinic_id}).fetchall()
    
    # 5. Events
    events = db.execute(text("""
        SELECT id, event_type, title, details_json, created_at
        FROM clinic_schema.clinical_events
        WHERE patient_id = :pid AND clinic_id = :cid
        ORDER BY created_at DESC
    """), {"pid": pid, "cid": clinic_id}).fetchall()
    
    # 6. Payments
    payments = db.execute(text("""
        SELECT id, amount, status, budget_id, created_at
        FROM clinic_schema.payment_transactions
        WHERE patient_id = :pid AND clinic_id = :cid AND status = 'COMPLETED'
    """), {"pid": pid, "cid": clinic_id}).fetchall()
    
    # Classify stage
    stage = "NO_ACTIVE_PROCESS"
    stage_label = "Sin proceso clínico activo"
    
    # Check treatment accepted
    accepted_budget = None
    for b in budgets:
        if b.status in ("APPROVED", "ACCEPTED", "PAID"):
            # check payment
            paid_tx = [tx for tx in payments if str(tx.budget_id) == str(b.id)]
            if paid_tx or b.status == "PAID" or len(payments) > 0:
                accepted_budget = b
                break
                
    sent_budget = None
    for b in budgets:
        if b.status == "SENT":
            sent_budget = b
            break
            
    # Check radiographs
    latest_rad = rads[0] if rads else None
    analyzing_rad = None
    completed_rad = None
    for rad in rads:
        if rad.ai_status in ("PROCESSING", "ANALYZING"):
            analyzing_rad = rad
            break
        elif rad.ai_status in ("COMPLETED", "SUCCESS") and not completed_rad:
            completed_rad = rad
            
    attended_xray_appt = None
    for a in appts:
        if a.status in ("ATENDIDA", "COMPLETED"):
            attended_xray_appt = a
            break
            
    latest_order = orders[0] if orders else None
    latest_eval = None
    for ev in events:
        if ev.event_type == "EVALUATION":
            latest_eval = ev
            break
            
    # Precedence logic:
    if analyzing_rad:
        stage = "ANALYZING_XRAY_AI"
        stage_label = "Analizando Radiografía (IA)"
    elif completed_rad and (not accepted_budget or (latest_rad and latest_rad.created_at > accepted_budget.created_at)):
        stage = "DIAGNOSIS_CONFIRMATION"
        stage_label = "Confirmación de Diagnóstico"
    elif sent_budget and (not accepted_budget or sent_budget.created_at > accepted_budget.created_at):
        stage = "TREATMENT_PLAN_SENT"
        stage_label = "Plan de Tratamiento Enviado"
    elif accepted_budget:
        stage = "TREATMENT_ACCEPTED"
        stage_label = "Tratamiento Aceptado"
    elif attended_xray_appt and not latest_rad:
        stage = "XRAY_PENDING"
        stage_label = "Radiografía Pendiente"
    elif latest_order and not latest_rad:
        stage = "XRAY_ORDER_SENT"
        stage_label = "Orden de Radiografía Enviada"
    elif latest_eval:
        stage = "PRE_EVALUATED_AI"
        stage_label = "Pre-evaluado por IA"
    else:
        stage = "NO_ACTIVE_PROCESS"
        stage_label = "Sin proceso clínico activo"
        
    print(f"[{pid[:8]}] {name}: {stage} ({stage_label})")
