#!/usr/bin/env bash
export MSYS_NO_PATHCONV=1
set -euo pipefail

# ==============================================================================
# DentiScan V12 — Presupuestos y Alertas AWS Budgets (Con Lectura de Verificacion)
# Correcciones V12 (Seccion 4.4):
#  - Elimina `>/dev/null 2>&1 || true`; solo actualiza presupuestos DentiScan-V12-*
#    existentes y falla si create/update devuelve error
#  - Verifica por lectura real (describe-budget, notifications y subscribers)
#  - Incluye IncludeTax=true explicitamente y distingue umbral bruto vs neto
#  - Recordatorio claro: AWS Budgets es monitoreo con latencia, NO corta EC2 solo
# ==============================================================================

resolve_aws_bin() {
  if [ -n "${AWS_BIN:-}" ] && [ -x "${AWS_BIN}" ]; then echo "${AWS_BIN}"; return 0; fi
  if command -v aws >/dev/null 2>&1; then command -v aws; return 0; fi
  for cand in "/c/Program Files/Amazon/AWSCLIV2/aws.exe" "/c/Program Files (x86)/Amazon/AWSCLIV2/aws.exe"; do
    if [ -x "${cand}" ]; then echo "${cand}"; return 0; fi
  done
  echo "ERROR: AWS CLI no encontrado." >&2; return 1
}

resolve_python_bin() {
  if [ -n "${PYTHON_BIN:-}" ] && [ -x "${PYTHON_BIN}" ]; then echo "${PYTHON_BIN}"; return 0; fi
  for cand in \
    "c:/Project/Proyecto_de_tesis_TP1/backend/ai_service/.venv/Scripts/python.exe" \
    "/c/Project/Proyecto_de_tesis_TP1/backend/ai_service/.venv/Scripts/python.exe" \
    "$(command -v python3 2>/dev/null || true)" \
    "$(command -v python 2>/dev/null || true)"; do
    if [ -n "${cand}" ] && "${cand}" -c "import sys; sys.exit(0 if sys.version_info >= (3,10) else 1)" >/dev/null 2>&1; then
      echo "${cand}"; return 0
    fi
  done
  echo "ERROR: Python >= 3.10 no disponible." >&2; return 1
}

AWS_CMD="$(resolve_aws_bin)"
PY_CMD="$(resolve_python_bin)"
aws_cli() { MSYS_NO_PATHCONV=1 "${AWS_CMD}" --no-cli-pager "$@" | tr -d '\r'; }

AWS_PROFILE="${AWS_PROFILE:-dentiscan}"
AWS_REGION="${AWS_REGION:-us-east-1}"
AUTHORIZED_AWS_ACCOUNT_SHA256="${AUTHORIZED_AWS_ACCOUNT_SHA256:-2da2336d3493485094fb37561e0d3b14eb26d7017bb44d43c51e194c376b660a}"
ALERT_EMAIL="${ALERT_EMAIL:-}"
CHECK_ONLY="${CHECK_ONLY:-false}"

if [ "${1:-}" = "--check-only" ]; then
  CHECK_ONLY="true"
fi

if [ "${AWS_PROFILE}" != "dentiscan" ]; then
  echo "BLOQUEADO: Perfil AWS obligatorio 'dentiscan' (recibido: ${AWS_PROFILE})." >&2
  exit 2
fi

ACCOUNT_ID="$(aws_cli sts get-caller-identity --profile "${AWS_PROFILE}" --query Account --output text)"
"${PY_CMD}" - "${ACCOUNT_ID}" "${AUTHORIZED_AWS_ACCOUNT_SHA256}" <<'PY'
import hashlib, sys
acct, expected = sys.argv[1].strip(), sys.argv[2].strip()
if hashlib.sha256(acct.encode("utf-8")).hexdigest() != expected:
    raise SystemExit("BLOQUEADO: Cuenta AWS no coincide con SHA-256 autorizado.")
PY
MASKED_ACCT="${ACCOUNT_ID:0:4}****${ACCOUNT_ID:8:4}"

if [ "${CHECK_ONLY}" = "true" ]; then
  echo "==> [CHECK-ONLY] Listando presupuestos existentes en cuenta ${MASKED_ACCT}..."
  aws_cli budgets describe-budgets --profile "${AWS_PROFILE}" --account-id "${ACCOUNT_ID}" --output json
  exit 0
fi

if [ -z "${ALERT_EMAIL}" ] || [[ "${ALERT_EMAIL}" == *"example.invalid"* ]]; then
  echo "BLOQUEADO: Defina ALERT_EMAIL real del responsable antes de crear notificaciones AWS Budgets." >&2
  exit 2
fi

if [ "${CONFIRM_AWS_BUDGETS_SETUP:-}" != "YES_CREATE_DENTISCAN_V12_BUDGETS" ] && [ "${CONFIRM_AWS_BUDGETS_SETUP:-}" != "YES_CREATE_DENTISCAN_V13_BUDGETS" ]; then
  echo "BLOQUEADO: STOP GATE activo. Para aplicar presupuestos defina CONFIRM_AWS_BUDGETS_SETUP=YES_CREATE_DENTISCAN_V13_BUDGETS" >&2
  exit 2
fi

reconcile_budget() {
  local name="$1"
  local amount="$2"
  local include_credit="$3"

  local budget_json
  budget_json="$("${PY_CMD}" - "${name}" "${amount}" "${include_credit}" <<'PY'
import json, sys
b_name, b_amt, inc_cred = sys.argv[1], sys.argv[2], sys.argv[3].lower() == "true"
print(json.dumps({
    "BudgetName": b_name,
    "BudgetLimit": {"Amount": b_amt, "Unit": "USD"},
    "CostTypes": {
        "IncludeTax": True,
        "IncludeSubscription": True,
        "UseBlended": False,
        "IncludeRefund": False,
        "IncludeCredit": inc_cred,
        "IncludeUpfront": True,
        "IncludeRecurring": True,
        "IncludeOtherSubscription": True,
        "IncludeSupport": True,
        "IncludeDiscount": True,
        "UseAmortized": False,
    },
    "TimeUnit": "MONTHLY",
    "BudgetType": "COST",
}))
PY
)"

  set +e
  local desc_out
  desc_out="$(aws_cli budgets describe-budget --profile "${AWS_PROFILE}" --account-id "${ACCOUNT_ID}" --budget-name "${name}" --output json 2>&1)"
  local desc_rc=$?
  set -e

  if [ "${desc_rc}" -eq 0 ]; then
    echo "  -> Actualizando presupuesto DentiScan existente: ${name}"
    aws_cli budgets update-budget --profile "${AWS_PROFILE}" --account-id "${ACCOUNT_ID}" --new-budget "${budget_json}" >/dev/null
  elif printf '%s' "${desc_out}" | grep -q "NotFoundException"; then
    echo "  -> Creando presupuesto DentiScan nuevo: ${name}"
    local notifs_json
    notifs_json="$("${PY_CMD}" - "${ALERT_EMAIL}" <<'PY'
import json, sys
email = sys.argv[1]
notifs = []
for thr in (80.0, 100.0):
    notifs.append({
        "Notification": {
            "NotificationType": "ACTUAL",
            "ComparisonOperator": "GREATER_THAN",
            "Threshold": thr,
            "ThresholdType": "PERCENTAGE",
        },
        "Subscribers": [{"SubscriptionType": "EMAIL", "Address": email}],
    })
print(json.dumps(notifs))
PY
)"
    aws_cli budgets create-budget --profile "${AWS_PROFILE}" --account-id "${ACCOUNT_ID}" \
      --budget "${budget_json}" --notifications-with-subscribers "${notifs_json}" >/dev/null
  else
    echo "ERROR consultando presupuesto ${name}: ${desc_out}" >&2
    return 1
  fi

  # Lectura real obligatoria de verificacion (budget + notifications + subscribers)
  local rb_budget rb_notifs rb_sub_ok
  rb_budget="$(aws_cli budgets describe-budget --profile "${AWS_PROFILE}" --account-id "${ACCOUNT_ID}" --budget-name "${name}" --output json)"
  rb_notifs="$(aws_cli budgets describe-notifications-for-budget --profile "${AWS_PROFILE}" --account-id "${ACCOUNT_ID}" --budget-name "${name}" --output json)"

  "${PY_CMD}" - "${name}" "${amount}" "${include_credit}" "${rb_budget}" "${rb_notifs}" "${AWS_PROFILE}" "${ACCOUNT_ID}" "${ALERT_EMAIL}" "${AWS_CMD}" <<'PY'
import json, subprocess, sys
b_name, exp_amt, exp_cred, raw_b, raw_n, prof, acct, exp_email, aws_bin = sys.argv[1:]
b = json.loads(raw_b).get("Budget", {})
if float(b["BudgetLimit"]["Amount"]) != float(exp_amt):
    raise SystemExit(f"VERIFICACION FALLIDA {b_name}: Amount={b['BudgetLimit']['Amount']} != {exp_amt}")
ct = b.get("CostTypes", {})
if ct.get("IncludeTax") is not True:
    raise SystemExit(f"VERIFICACION FALLIDA {b_name}: IncludeTax debe ser True")
if bool(ct.get("IncludeCredit")) != (exp_cred.lower() == "true"):
    raise SystemExit(f"VERIFICACION FALLIDA {b_name}: IncludeCredit no coincide")
notifs = json.loads(raw_n).get("Notifications", [])
if len(notifs) < 1:
    raise SystemExit(f"VERIFICACION FALLIDA {b_name}: sin notificaciones registradas")
sub_ok = False
for n in notifs:
    subs_raw = subprocess.check_output([
        aws_bin, "budgets", "describe-subscribers-for-notification",
        "--profile", prof, "--account-id", acct, "--budget-name", b_name,
        "--notification", json.dumps(n), "--output", "json", "--no-cli-pager"
    ], text=True)
    subs = json.loads(subs_raw).get("Subscribers", [])
    if any(s.get("Address") == exp_email for s in subs):
        sub_ok = True
if not sub_ok:
    raise SystemExit(f"VERIFICACION FALLIDA {b_name}: subscriber {exp_email} no encontrado")
print(f"  [VERIFICADO] {b_name} | Limit=USD {exp_amt} | IncludeTax=True | IncludeCredit={ct.get('IncludeCredit')} | Notifs={len(notifs)}")
PY
}

echo "==> Reconciliando y verificando 5 presupuestos DentiScan V12 en cuenta ${MASKED_ACCT}..."
reconcile_budget "DentiScan-V12-Gross-05USD" "5.0" "false"
reconcile_budget "DentiScan-V12-Gross-10USD" "10.0" "false"
reconcile_budget "DentiScan-V12-Gross-15USD" "15.0" "false"
reconcile_budget "DentiScan-V12-Gross-20USD" "20.0" "false"
reconcile_budget "DentiScan-V12-NetOutOfPocket-0.10USD" "0.1" "true"

echo "NOTA DE CONTROL: AWS Budgets monitorea consumo bruto (con IncludeTax=True) y consumo neto tras creditos,"
echo "pero tiene latencia de actualizacion de facturacion y NO apaga instancias EC2 automaticamente."
