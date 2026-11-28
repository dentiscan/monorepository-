import openpyxl, urllib.request, json, re
from collections import defaultdict

wb = openpyxl.load_workbook(r"C:\Project\DentiScan_Secure\CUENTAS_QA_DENTISCAN.xlsx", data_only=True)
sheet = wb.active
email = "dr.controlled.qa@dentiscan.pe"
pwd = None
for row in sheet.iter_rows(values_only=True):
    if row and len(row) >= 5 and str(row[3]).strip() == email:
        pwd = str(row[4]).strip()
        break

data = json.dumps({"email": email, "password": pwd}).encode("utf-8")
req = urllib.request.Request("http://localhost:8005/api/v1/auth/login", data=data, headers={"Content-Type": "application/json"})
with urllib.request.urlopen(req) as resp:
    token = json.loads(resp.read().decode())["access_token"]

pid = "573b3b70-75bd-4f65-9ff0-047fd3416f22"
req_t = urllib.request.Request(f"http://localhost:8005/api/v1/patients/{pid}/timeline", headers={"Authorization": f"Bearer {token}"})
with urllib.request.urlopen(req_t) as rt:
    events = json.loads(rt.read().decode())

def parse_details(d):
    if not d: return {}
    if isinstance(d, dict): return d
    try: return json.loads(d)
    except: return {}

orders = defaultdict(list)
evals = defaultdict(list)
xrays = defaultdict(list)
plans = defaultdict(list)
approved = defaultdict(list)
others = []

for e in events:
    et = (e.get("event_type") or "").upper()
    dt = parse_details(e.get("details_json"))
    title = e.get("title", "")
    desc = e.get("description", "")
    
    if et in ("CLINICAL_ORDER", "APPOINTMENT_CONFIRMED") or "order_id" in dt or "ORD-" in title or "ORD-" in desc:
        oid = dt.get("order_id")
        if not oid:
            m = re.search(r"ORD-\d{4}-\d{4}", title + " " + desc)
            oid = m.group(0) if m else "ORD-GENERIC"
        orders[oid].append(e)
    elif et in ("EVALUATION", "INTRAORAL_EVALUATION") or "evaluation_id" in dt:
        evalid = dt.get("evaluation_id") or e.get("created_at", "")[:10]
        evals[evalid].append(e)
    elif et == "XRAY" or "analysis_id" in dt:
        xid = dt.get("analysis_id") or dt.get("radiograph_id") or e.get("created_at", "")[:10]
        xrays[xid].append(e)
    elif et == "BUDGET_SENT" or "TREATMENT_PLAN" in et:
        pname = "Plan Clínico"
        if "Plan A" in desc or "Plan A" in title: pname = "Plan A · Restaurador"
        elif "Presupuesto" in title: pname = "Presupuesto General"
        plans[pname].append(e)
    elif et == "BUDGET_APPROVED":
        pname = "Presupuesto Aprobado"
        approved[pname].append(e)
    else:
        others.append(e)

print(f"Original raw events: {len(events)}")
print(f"Grouped Clinical Episodes:")
print(f"  - Clinical Orders: {len(orders)} episodes ({sum(len(v) for v in orders.values())} raw events)")
for k, v in orders.items():
    print(f"      * Order {k}: {len(v)} events (Latest: {v[0].get('title')})")
print(f"  - Evaluations: {len(evals)} episodes ({sum(len(v) for v in evals.values())} raw events)")
for k, v in evals.items():
    print(f"      * Eval {k}: {len(v)} events")
print(f"  - X-Rays: {len(xrays)} episodes ({sum(len(v) for v in xrays.values())} raw events)")
print(f"  - Plans Generated: {len(plans)} episodes ({sum(len(v) for v in plans.values())} raw events)")
for k, v in plans.items():
    print(f"      * Plan {k}: {len(v)} events")
print(f"  - Budgets Approved: {len(approved)} episodes ({sum(len(v) for v in approved.values())} raw events)")
print(f"  - Other events: {len(others)}")
