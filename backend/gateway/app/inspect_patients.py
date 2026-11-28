import os
import httpx
from app.core.config import settings

headers = {"X-Internal-Service-Key": settings.INTERNAL_SERVICE_SECRET}
clinic_id = "18ebc141-3dbc-4e37-8a55-13b2dc2f65f8"

resp = httpx.get(f"{settings.IDENTITY_SERVICE_URL}/internal/patients/by-clinic/{clinic_id}", headers=headers)
patients = resp.json()
print(f"Total clinic patients: {len(patients)}")

for p in patients:
    pid = p["id"]
    name = f"{p.get('first_name', '')} {p.get('last_name', '')}".strip() or p.get("full_name", "S/N")
    
    # 1. Radiographs
    rad_resp = httpx.get(f"{settings.CLINIC_SERVICE_URL}/internal/patients/{pid}/radiographs?clinic_id={clinic_id}", headers=headers)
    rads = rad_resp.json() if rad_resp.status_code == 200 else []
    
    # 2. Events
    ev_resp = httpx.get(f"{settings.CLINIC_SERVICE_URL}/internal/patients/{pid}/clinical-events?clinic_id={clinic_id}", headers=headers)
    evs = ev_resp.json() if ev_resp.status_code == 200 else []
    
    # 3. Orders
    ord_resp = httpx.get(f"{settings.CLINIC_SERVICE_URL}/internal/patients/{pid}/clinical-orders?clinic_id={clinic_id}", headers=headers)
    orders = ord_resp.json() if ord_resp.status_code == 200 else []
    
    # 4. Budgets
    b_resp = httpx.get(f"{settings.CLINIC_SERVICE_URL}/internal/patients/{pid}/treatment-budgets?clinic_id={clinic_id}", headers=headers)
    budgets = b_resp.json() if b_resp.status_code == 200 else []
    
    # 5. Appts
    app_resp = httpx.get(f"{settings.CLINIC_SERVICE_URL}/internal/patients/{pid}/appointments?clinic_id={clinic_id}", headers=headers)
    appts = app_resp.json() if app_resp.status_code == 200 else []
    
    print(f"--- {name} ({pid[:8]}) ---")
    print(f"  Rads: {len(rads)} -> {[r.get('ai_status') for r in rads[:3]]}")
    print(f"  Evs: {len(evs)} -> {set([e.get('event_type') for e in evs])}")
    print(f"  Orders: {len(orders)} -> {[o.get('status') for o in orders]}")
    print(f"  Budgets: {len(budgets)} -> {[b.get('status') for b in budgets[:3]]}")
    print(f"  Appts: {len(appts)} -> {[a.get('status') for a in appts[:3]]}")
