import os, uuid, json
from datetime import datetime, timezone
from sqlalchemy import create_engine, text
from sqlalchemy.orm import sessionmaker

_db_user = os.environ.get("QA_DB_USER", "dentiscan_test_admin")
_db_pass = os.environ.get("QA_DB_PASS") or os.environ.get("POSTGRES_PASSWORD") or "placeholder_qa_db_password"
_db_host = os.environ.get("QA_DB_HOST", "dentiscan-postgres-test")
_db_port = os.environ.get("QA_DB_PORT", "5432")
_db_name = os.environ.get("QA_DB_NAME", "dentiscan_test_db")
DATABASE_URL = os.environ.get("DATABASE_URL") or f"postgresql+psycopg2://{_db_user}:{_db_pass}@{_db_host}:{_db_port}/{_db_name}"
engine = create_engine(DATABASE_URL)
Session = sessionmaker(bind=engine)
db = Session()
clinic_id = uuid.UUID("18ebc141-3dbc-4e37-8a55-13b2dc2f65f8")

prof_rows = db.execute(text("""
    SELECT p.id, p.user_id, p.first_name, p.last_name, p.full_name, u.email, p.priority, p.created_at
    FROM identity_schema.patient_profiles p
    JOIN identity_schema.users u ON p.user_id = u.id
    WHERE p.clinic_id = :cid
    ORDER BY p.first_name
"""), {"cid": clinic_id}).fetchall()

all_cases = []
for pr in prof_rows:
    pid = pr.id
    # Rads
    rads = db.execute(text("""
        SELECT id, original_filename, anonymized_filename, image_url, ai_status, created_at
        FROM clinic_schema.patient_radiographs
        WHERE patient_id = :pid AND clinic_id = :cid
        ORDER BY created_at DESC
    """), {"pid": pid, "cid": clinic_id}).fetchall()
    
    # Budgets
    budgets = db.execute(text("""
        SELECT id, status, total_amount, is_current, created_at, updated_at
        FROM clinic_schema.treatment_budgets
        WHERE patient_id = :pid AND clinic_id = :cid
        ORDER BY created_at DESC
    """), {"pid": pid, "cid": clinic_id}).fetchall()
    
    # Orders
    orders = db.execute(text("""
        SELECT id, order_number, concept, status, created_at
        FROM clinic_schema.clinical_orders
        WHERE patient_id = :pid AND clinic_id = :cid
        ORDER BY created_at DESC
    """), {"pid": pid, "cid": clinic_id}).fetchall()
    
    # Appts
    appts = db.execute(text("""
        SELECT id, appointment_date, start_time, status, reason, appointment_type
        FROM clinic_schema.appointments
        WHERE patient_id = :pid AND clinic_id = :cid
        ORDER BY appointment_date DESC
    """), {"pid": pid, "cid": clinic_id}).fetchall()
    
    # Events
    events = db.execute(text("""
        SELECT id, event_type, title, details_json, created_at
        FROM clinic_schema.clinical_events
        WHERE patient_id = :pid AND clinic_id = :cid
        ORDER BY created_at DESC
    """), {"pid": pid, "cid": clinic_id}).fetchall()
    
    # Payments
    payments = db.execute(text("""
        SELECT id, amount, status, budget_id, created_at
        FROM clinic_schema.payment_transactions
        WHERE patient_id = :pid AND clinic_id = :cid AND status = 'COMPLETED'
    """), {"pid": pid, "cid": clinic_id}).fetchall()
    
    # Tooth states
    teeth = db.execute(text("""
        SELECT tooth_number, status, condition_notes
        FROM clinic_schema.tooth_states
        WHERE patient_id = :pid AND clinic_id = :cid
    """), {"pid": pid, "cid": clinic_id}).fetchall()

    # Precedence logic
    analyzing_rad = next((r for r in rads if (r.ai_status or "").upper() in ("PROCESSING", "ANALYZING", "IN_PROGRESS")), None)
    completed_rad = next((r for r in rads if (r.ai_status or "").upper() in ("COMPLETED", "SUCCESS")), None)
    latest_rad = rads[0] if rads else None
    
    accepted_budget = None
    for b in budgets:
        if (b.status or "").upper() in ("APPROVED", "ACCEPTED", "PAID"):
            paid_tx = [tx for tx in payments if str(tx.budget_id) == str(b.id)]
            if (b.status or "").upper() == "PAID" or paid_tx or len(payments) > 0:
                accepted_budget = b
                break
                
    sent_budget = next((b for b in budgets if (b.status or "").upper() == "SENT"), None)
    attended_xray_appt = next((a for a in appts if (a.status or "").upper() in ("ATENDIDA", "COMPLETED")), None)
    paid_xray_order = next((o for o in orders if (o.status or "").upper() == "PAGADA"), None)
    latest_order = orders[0] if orders else None
    latest_eval = next((e for e in events if e.event_type == "EVALUATION"), None)
    
    # Risk calculation
    severities = []
    for t in teeth:
        cn = (t.condition_notes or "").upper()
        if any(k in cn for k in ["D4", "PULPAR", "CRITIC", "CRÍTICO"]): severities.append("ALTO")
        elif any(k in cn for k in ["D3", "AVANZAD", "SEVER", "PROFUND"]): severities.append("ALTO")
        elif any(k in cn for k in ["D2", "MODERAD"]): severities.append("MODERADO")
        elif any(k in cn for k in ["D1", "INICIAL", "LEVE"]): severities.append("BAJO")
        
    for ev in events:
        if ev.details_json and isinstance(ev.details_json, dict):
            triage = ev.details_json.get("triage", {})
            top_p = (triage.get("top_prediction") or "").lower()
            conf = float(triage.get("confidence", 0.0))
            if "ulcer" in top_p or ("caries" in top_p and conf > 0.6):
                severities.append("ALTO")
            elif "caries" in top_p or "calculus" in top_p:
                severities.append("MODERADO")
            elif "normal" in top_p:
                severities.append("BAJO")
                
    prio_str = (pr.priority or "").upper()
    if prio_str in ("ALTA", "HIGH", "URGENTE"): severities.append("ALTO")
    elif prio_str in ("MEDIA", "MEDIUM"): severities.append("MODERADO")
    elif prio_str in ("BAJA", "LOW"): severities.append("BAJO")
    
    if "ALTO" in severities:
        risk_level = "ALTO"
        risk_label = "ALTO RIESGO"
    elif "MODERADO" in severities:
        risk_level = "MODERADO"
        risk_label = "MODERADO RIESGO"
    elif "BAJO" in severities:
        risk_level = "BAJO"
        risk_label = "BAJO RIESGO"
    else:
        risk_level = "NO_DETERMINADO"
        risk_label = "Riesgo no determinado"
        
    # Stage determination
    if analyzing_rad:
        stage = "ANALYZING_XRAY_AI"
        stage_label = "Analizando Radiografía (IA)"
        nav_target = "o058"
        nav_payload = {"radiograph_id": str(analyzing_rad.id), "image_url": analyzing_rad.image_url}
    elif completed_rad and (not accepted_budget or (latest_rad and accepted_budget and latest_rad.created_at > accepted_budget.created_at)):
        stage = "DIAGNOSIS_CONFIRMATION"
        stage_label = "Confirmación de Diagnóstico"
        nav_target = "o006"
        nav_payload = {"radiograph_id": str(completed_rad.id), "image_url": completed_rad.image_url}
    elif sent_budget and (not accepted_budget or (sent_budget and accepted_budget and sent_budget.created_at > accepted_budget.created_at)):
        stage = "TREATMENT_PLAN_SENT"
        stage_label = "Plan de Tratamiento Enviado"
        nav_target = "chat"
        nav_payload = {"budget_id": str(sent_budget.id)}
    elif accepted_budget:
        stage = "TREATMENT_ACCEPTED"
        stage_label = "Tratamiento Aceptado"
        nav_target = "3d_model"
        nav_payload = {"budget_id": str(accepted_budget.id)}
    elif (attended_xray_appt or paid_xray_order) and not latest_rad:
        stage = "XRAY_PENDING"
        stage_label = "Radiografía Pendiente"
        nav_target = "o007"
        nav_payload = {"patient_id": str(pid)}
    elif latest_order and not latest_rad:
        stage = "XRAY_ORDER_SENT"
        stage_label = "Orden de Radiografía Enviada"
        nav_target = "chat"
        nav_payload = {"order_id": str(latest_order.id)}
    elif latest_eval and not latest_rad:
        stage = "PRE_EVALUATED_AI"
        stage_label = "Pre-evaluado por IA"
        nav_target = "o033"
        nav_payload = {"evaluation_id": str(latest_eval.id)}
    else:
        stage = "NO_ACTIVE_PROCESS"
        stage_label = "Sin proceso clínico activo"
        nav_target = "profile"
        nav_payload = {"patient_id": str(pid)}
        
    all_cases.append({
        "name": pr.full_name or f"{pr.first_name} {pr.last_name}",
        "stage": stage,
        "stage_label": stage_label,
        "risk_level": risk_level,
        "risk_label": risk_label,
        "nav_target": nav_target,
        "nav_payload": nav_payload,
    })

print(f"Total evaluated cases: {len(all_cases)}")
for c in all_cases:
    print(f"[{c['name']}]: {c['stage_label']} | {c['risk_label']} -> nav: {c['nav_target']}")
