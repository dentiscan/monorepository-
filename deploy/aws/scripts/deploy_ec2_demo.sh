#!/usr/bin/env bash
export MSYS_NO_PATHCONV=1
set -Eeuo pipefail

# ==============================================================================
# DentiScan V13 — Runbook Reproducible e Idempotente de Despliegue AWS EC2
# Correcciones V13 (Seccion 2.1):
#  - Control explicito if/else en comandos falibles (head-bucket 404/403, tagging)
#    eliminando cualquier disparo espurio de trap ERR
#  - Arma auto-retirada (Lambda + Scheduler) ANTES de ec2 run-instances, cerrando
#    el intervalo desprotegido entre creacion EC2 y programacion de retirada
#  - Limpieza determinista de lock (.deploy.lock) en salida normal, error e
#    interrupciones INT/TERM solo cuando el PID propietario corresponde
#  - Permisos EC2 S3 separados por nivel bucket/objeto (sin acciones invalidas)
#  - Cuenta AWS fijada por SHA-256 (0503****8386), perfil 'dentiscan', us-east-1
# ==============================================================================

resolve_aws_bin() {
  if [ -n "${AWS_BIN:-}" ] && [ -x "${AWS_BIN}" ]; then
    echo "${AWS_BIN}"
    return 0
  fi
  if command -v aws >/dev/null 2>&1; then
    command -v aws
    return 0
  fi
  for cand in \
    "/c/Program Files/Amazon/AWSCLIV2/aws.exe" \
    "/c/Program Files (x86)/Amazon/AWSCLIV2/aws.exe"; do
    if [ -x "${cand}" ]; then
      echo "${cand}"
      return 0
    fi
  done
  echo "ERROR: AWS CLI no encontrado en PATH ni en Program Files." >&2
  return 1
}

resolve_python_bin() {
  if [ -n "${PYTHON_BIN:-}" ] && [ -x "${PYTHON_BIN}" ]; then
    echo "${PYTHON_BIN}"
    return 0
  fi
  for cand in \
    "c:/Project/Proyecto_de_tesis_TP1/backend/ai_service/.venv/Scripts/python.exe" \
    "/c/Project/Proyecto_de_tesis_TP1/backend/ai_service/.venv/Scripts/python.exe" \
    "$(command -v python3 2>/dev/null || true)" \
    "$(command -v python 2>/dev/null || true)"; do
    if [ -n "${cand}" ] && "${cand}" -c "import sys; sys.exit(0 if sys.version_info >= (3,10) else 1)" >/dev/null 2>&1; then
      echo "${cand}"
      return 0
    fi
  done
  echo "ERROR: Interprete Python >= 3.10 no disponible." >&2
  return 1
}

AWS_CMD="$(resolve_aws_bin)"
PY_CMD="$(resolve_python_bin)"

aws_cli() {
  MSYS_NO_PATHCONV=1 "${AWS_CMD}" --no-cli-pager "$@" | tr -d '\r'
}

AWS_PROFILE="${AWS_PROFILE:-dentiscan}"
AWS_REGION="${AWS_REGION:-us-east-1}"
AUTHORIZED_AWS_ACCOUNT_SHA256="${AUTHORIZED_AWS_ACCOUNT_SHA256:-2da2336d3493485094fb37561e0d3b14eb26d7017bb44d43c51e194c376b660a}"
INSTANCE_TYPE="${INSTANCE_TYPE:-m7i-flex.large}"
EBS_SIZE_GB="${EBS_SIZE_GB:-30}"
MIN_REQUIRED_CREDITS_USD="${MIN_REQUIRED_CREDITS_USD:-20.0}"
TTL_HOURS="${TTL_HOURS:-24}"
ROLLBACK_ON_FAILURE="${ROLLBACK_ON_FAILURE:-true}"
SLEEP_IAM_SECONDS="${SLEEP_IAM_SECONDS:-10}"

PROJECT_TAG="${PROJECT_TAG:-dentiscan-v13-demo}"
MANAGED_BY="${MANAGED_BY:-dentiscan-v13}"
DEPLOYMENT_ID="${DEPLOYMENT_ID:-dsv13-$(date -u +%Y%m%d%H%M%S)}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
AWS_DEPLOY_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
STATE_DIR="${STATE_DIR:-${AWS_DEPLOY_DIR}/state}"
mkdir -p "${STATE_DIR}"
if command -v cygpath >/dev/null 2>&1; then
  STATE_DIR="$(cygpath -m "${STATE_DIR}")"
fi
STATE_FILE="${STATE_DIR}/deployment_${DEPLOYMENT_ID}.json"
LOCK_DIR="${STATE_DIR}/.deploy.lock"
LOCK_ACQUIRED=false
DEPLOY_COMPLETED=false

cleanup_lock() {
  if [ "${LOCK_ACQUIRED}" = "true" ] && [ -f "${LOCK_DIR}/pid" ]; then
    local owner_pid
    owner_pid="$(cut -d: -f1 "${LOCK_DIR}/pid" 2>/dev/null || true)"
    if [ "${owner_pid}" = "$$" ]; then
      rm -rf "${LOCK_DIR}"
    fi
  fi
}

on_exit() {
  cleanup_lock
}
trap on_exit EXIT

# Validaciones previas fail-closed (no crean ningun recurso AWS)
if [ "${AWS_PROFILE}" != "dentiscan" ]; then
  echo "BLOQUEADO: El perfil AWS obligatorio es 'dentiscan' (recibido: ${AWS_PROFILE})." >&2
  exit 2
fi
if [ "${AWS_REGION}" != "us-east-1" ]; then
  echo "BLOQUEADO: La region autorizada es us-east-1 (recibida: ${AWS_REGION})." >&2
  exit 2
fi
if [ "${ALLOW_NONSTANDARD_SPEC:-}" != "YES_APPROVED_NEW_SPEC" ]; then
  if [ "${INSTANCE_TYPE}" != "m7i-flex.large" ] || [ "${EBS_SIZE_GB}" != "30" ]; then
    echo "BLOQUEADO: Especificacion fija m7i-flex.large y EBS gp3 30 GiB salvo nueva aprobacion explicita." >&2
    exit 2
  fi
fi

# Validar TTL entero positivo (1..24h por defecto, hasta 168h solo si esta autorizado)
"${PY_CMD}" - "${TTL_HOURS}" "${ALLOW_EXTENDED_TTL_UP_TO_168H:-}" <<'PY'
import re, sys
raw_ttl, ext_flag = sys.argv[1], sys.argv[2]
if not re.fullmatch(r"[1-9][0-9]*", raw_ttl):
    raise SystemExit(f"BLOQUEADO: TTL_HOURS debe ser entero positivo (recibido: {raw_ttl!r}).")
ttl = int(raw_ttl)
if ttl < 1 or ttl > 168:
    raise SystemExit(f"BLOQUEADO: TTL_HOURS fuera de rango permitido 1..168h ({ttl}).")
if ttl > 24 and ext_flag != "YES_EXPLICITLY_AUTHORIZED":
    raise SystemExit(f"BLOQUEADO: La caducidad inicial maxima es 24 horas (TTL_HOURS={ttl}).")
PY

# No permitir reducir artificialmente el piso de creditos (< USD 20.00)
"${PY_CMD}" - "${MIN_REQUIRED_CREDITS_USD}" <<'PY'
import sys
try:
    val = float(sys.argv[1])
except ValueError:
    raise SystemExit("BLOQUEADO: MIN_REQUIRED_CREDITS_USD invalido.")
if val < 20.0:
    raise SystemExit(f"BLOQUEADO: No se permite reducir el minimo de creditos exigido por debajo de USD 20.0 ({val}).")
PY

echo "==> [1/8] Verificacion real de identidad fijada, plan, saldo, cuotas e idempotencia..."
CALLER_JSON="$(aws_cli sts get-caller-identity --profile "${AWS_PROFILE}" --output json)"
read -r ACCOUNT_ID CALLER_ARN < <(
  "${PY_CMD}" -c 'import json,sys; d=json.load(sys.stdin); print(d["Account"], d["Arn"])' <<< "${CALLER_JSON}" | tr -d '\r'
)
read -r MASKED_ACCT ACCT_TAG_HASH MASKED_CALLER_ARN < <(
  "${PY_CMD}" - "${ACCOUNT_ID}" "${AUTHORIZED_AWS_ACCOUNT_SHA256}" "${CALLER_ARN}" "${AUTHORIZED_AWS_ACCOUNT_ID:-}" <<'PY' | tr -d '\r'
import hashlib, sys
acct, expected_sha, caller_arn, explicit_id = sys.argv[1:5]
actual_sha = hashlib.sha256(acct.encode("utf-8")).hexdigest()
if explicit_id and acct != explicit_id:
    raise SystemExit("BLOQUEADO: Cuenta AWS no coincide con AUTHORIZED_AWS_ACCOUNT_ID explicito.")
if actual_sha != expected_sha:
    raise SystemExit("BLOQUEADO: Cuenta AWS no coincide con SHA-256 autorizado fijado.")
masked = f"{acct[:4]}****{acct[-4:]}" if len(acct) >= 8 else "****"
masked_arn = caller_arn.replace(acct, masked)
print(masked, actual_sha[:10], masked_arn)
PY
)

PLAN_JSON="$(aws_cli freetier get-account-plan-state --region "${AWS_REGION}" --profile "${AWS_PROFILE}" --output json)"
read -r PLAN_TYPE PLAN_STATUS CREDITS_USD < <(
  "${PY_CMD}" - "${PLAN_JSON}" <<'PY' | tr -d '\r'
import json, sys
d = json.loads(sys.stdin.read() if len(sys.argv) < 2 else sys.argv[1])
c = d.get("accountPlanRemainingCredits", {}).get("amount", 0.0)
print(d.get("accountPlanType", ""), d.get("accountPlanStatus", ""), float(c))
PY
)
echo "  Cuenta fijada: ${MASKED_ACCT} | Identidad: ${MASKED_CALLER_ARN} | Plan: ${PLAN_TYPE}/${PLAN_STATUS} | Creditos: USD ${CREDITS_USD}"

if [ "${PLAN_STATUS}" != "ACTIVE" ] || { [ "${PLAN_TYPE}" != "PAID" ] && [ "${PLAN_TYPE}" != "FREE" ]; }; then
  echo "BLOQUEADO: Estado de plan AWS no valido (${PLAN_TYPE}/${PLAN_STATUS})." >&2
  exit 2
fi

"${PY_CMD}" - "${CREDITS_USD}" "${MIN_REQUIRED_CREDITS_USD}" <<'PY'
import sys
cur, req = float(sys.argv[1]), float(sys.argv[2])
if cur < req:
    raise SystemExit(f"BLOQUEADO: Creditos disponibles ({cur} USD) menores al minimo exigido ({req} USD).")
PY

# STOP GATE ECONOMICO (no desactivable por variable unica ni bypasseable)
# Admite dos vias explicitas y auditables sin falsear respuesta de AWS Support:
#  1) CONFIRM_TAX_AND_BILLING_OK=YES_BILLING_CONFIRMED_ZERO_OUT_OF_POCKET
#  2) CONFIRM_TAX_AND_BILLING_OK=RISK_ACCEPTED_BY_OWNER + OWNER_RISK_ACCEPTANCE_STATEMENT (>=20 chars)
ECONOMIC_GATE_MODE=""
AWS_SUPPORT_TAX_STATUS=""
OWNER_RISK_STATEMENT="${OWNER_RISK_ACCEPTANCE_STATEMENT:-}"
if [ "${CONFIRM_AWS_DEPLOY:-}" != "YES_AUTHORIZED_WITH_STOP_GATE_CLEARED" ]; then
  ECONOMIC_GATE_MODE=""
elif [ "${CONFIRM_TAX_AND_BILLING_OK:-}" = "YES_BILLING_CONFIRMED_ZERO_OUT_OF_POCKET" ]; then
  ECONOMIC_GATE_MODE="TAX_AND_BILLING_CONFIRMED_ZERO_OUT_OF_POCKET"
  AWS_SUPPORT_TAX_STATUS="CONFIRMED_ZERO_OUT_OF_POCKET"
elif [ "${CONFIRM_TAX_AND_BILLING_OK:-}" = "RISK_ACCEPTED_BY_OWNER" ]; then
  if [ "${#OWNER_RISK_STATEMENT}" -lt 20 ]; then
    echo "BLOQUEADO: RISK_ACCEPTED_BY_OWNER exige OWNER_RISK_ACCEPTANCE_STATEMENT explicito (>= 20 chars)." >&2
    exit 2
  fi
  ECONOMIC_GATE_MODE="RISK_ACCEPTED_BY_OWNER"
  AWS_SUPPORT_TAX_STATUS="PENDING_UNASSIGNED_NO_TAX_CONFIRMATION"
fi

if [ -z "${ECONOMIC_GATE_MODE}" ]; then
  echo "==========================================================================="
  echo "STOP GATE ECONOMICO ACTIVO (V16)"
  echo "Cuenta: ${MASKED_ACCT} (${PLAN_TYPE}/${PLAN_STATUS}) | Creditos: USD ${CREDITS_USD}"
  echo "Falta autorizacion humana expresa o declaracion auditada RISK_ACCEPTED_BY_OWNER."
  echo "Ningun recurso AWS facturable ha sido creado."
  echo "==========================================================================="
  exit 2
fi
echo "  Compuerta economica: ${ECONOMIC_GATE_MODE} | Estado soporte AWS: ${AWS_SUPPORT_TAX_STATUS}"

# Validar ADMIN_SSH_CIDR individual global /32
ADMIN_SSH_CIDR="${ADMIN_SSH_CIDR:?Defina ADMIN_SSH_CIDR con IP publica autorizada exacta (/32)}"
"${PY_CMD}" - "${ADMIN_SSH_CIDR}" <<'PY'
import ipaddress, sys
raw = sys.argv[1].strip()
try:
    net = ipaddress.IPv4Network(raw, strict=True)
except Exception as exc:
    raise SystemExit(f"BLOQUEADO: ADMIN_SSH_CIDR invalido ({raw}): {exc}")
if net.prefixlen != 32 or not net.network_address.is_global:
    raise SystemExit(f"BLOQUEADO: ADMIN_SSH_CIDR debe ser una IPv4 publica individual /32 (recibido: {raw}).")
PY

# Lock atomico anti-concurrencia
if ! mkdir "${LOCK_DIR}" 2>/dev/null; then
  echo "BLOQUEADO: Existe otro despliegue en ejecucion (${LOCK_DIR})." >&2
  exit 3
fi
echo "$$:${DEPLOYMENT_ID}" > "${LOCK_DIR}/pid"
LOCK_ACQUIRED=true

# Verificar idempotencia frente a reintentos (instancias activas DentiScan existentes)
EXISTING_INST="$(aws_cli ec2 describe-instances --profile "${AWS_PROFILE}" --region "${AWS_REGION}" \
  --filters "Name=tag:Project,Values=${PROJECT_TAG},dentiscan-v12-demo,dentiscan-v11-demo" "Name=instance-state-name,Values=pending,running,stopping,stopped" \
  --query 'Reservations[*].Instances[*].InstanceId' --output text)"
if [ -n "${EXISTING_INST}" ] && [ "${EXISTING_INST}" != "None" ]; then
  echo "IDEMPOTENCIA: Ya existe una instancia DentiScan (${EXISTING_INST}). No se lanzara otra." >&2
  exit 3
fi

CREATED_AT_UTC="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
EXPIRES_AT_UTC="$("${PY_CMD}" -c 'import datetime,sys; print((datetime.datetime.now(datetime.timezone.utc)+datetime.timedelta(hours=int(sys.argv[1]))).strftime("%Y-%m-%dT%H:%M:%SZ"))' "${TTL_HOURS}" | tr -d '\r')"

VCPU_QUOTA="$(aws_cli service-quotas get-service-quota --profile "${AWS_PROFILE}" --region "${AWS_REGION}" --service-code ec2 --quota-code L-1216C47A --query 'Quota.Value' --output text)"
"${PY_CMD}" - "${VCPU_QUOTA}" <<'PY'
import sys
if float(sys.argv[1]) < 2.0:
    raise SystemExit("BLOQUEADO: Cuota EC2 vCPU Standard insuficiente (< 2 vCPU).")
PY

# Identificadores deterministicos del despliegue (sin almacenar bucket ni recursos antes de crearlos)
S3_BUCKET="${S3_BUCKET:-dentiscan-v13-media-${ACCT_TAG_HASH}-${DEPLOYMENT_ID}}"
IAM_ROLE_NAME="DentiScanV13EC2Role-${DEPLOYMENT_ID}"
IAM_PROFILE_NAME="DentiScanV13EC2Profile-${DEPLOYMENT_ID}"
SG_NAME="dentiscan-v13-sg-${DEPLOYMENT_ID}"
KEY_NAME="${KEY_NAME:-dentiscan-v13-key-${DEPLOYMENT_ID}}"

update_state() {
  "${PY_CMD}" - "${STATE_FILE}" "$@" <<'PY'
import json, sys
path = sys.argv[1]
data = json.load(open(path, encoding="utf-8")) if sys.argv[2] != "__INIT__" else {}
for arg in sys.argv[2:]:
    if arg == "__INIT__":
        continue
    k, v = arg.split("=", 1)
    data[k] = v
with open(path, "w", encoding="utf-8") as fh:
    json.dump(data, fh, indent=2)
PY
}

has_provisioned_resources() {
  "${PY_CMD}" - "${STATE_FILE}" <<'PY'
import json, sys
try:
    d = json.load(open(sys.argv[1], encoding="utf-8"))
except Exception:
    raise SystemExit(1)
keys = (
    "s3_bucket",
    "ec2_iam_role_name",
    "ec2_iam_profile_name",
    "security_group_id",
    "key_name",
    "auto_teardown_lambda_name",
    "auto_teardown_schedule_name",
    "instance_id",
)
raise SystemExit(0 if any(d.get(k) for k in keys) else 1)
PY
}

update_state "__INIT__" \
  "account_id=${ACCOUNT_ID}" \
  "region=${AWS_REGION}" \
  "project_tag=${PROJECT_TAG}" \
  "managed_by=${MANAGED_BY}" \
  "deployment_id=${DEPLOYMENT_ID}" \
  "created_at_utc=${CREATED_AT_UTC}" \
  "expires_at_utc=${EXPIRES_AT_UTC}" \
  "ttl_hours=${TTL_HOURS}" \
  "economic_gate_mode=${ECONOMIC_GATE_MODE}" \
  "aws_billing_support_status=${AWS_SUPPORT_TAX_STATUS}" \
  "owner_risk_acceptance=${OWNER_RISK_STATEMENT}" \
  "credits_at_deploy_usd=${CREDITS_USD}" \
  "status=PROVISIONING_IN_PROGRESS"

ABORT_HANDLED=false
on_abort() {
  local sig="${1:-ERR}"
  local line="${2:-0}"
  local rc=$?
  if [ "${DEPLOY_COMPLETED}" = "true" ] || [ "${ABORT_HANDLED}" = "true" ]; then
    return 0
  fi
  ABORT_HANDLED=true
  trap - ERR INT TERM
  set +e
  update_state "status=FAILED_PARTIAL_DEPLOY" "last_error_rc=${rc}" "abort_signal=${sig}" "abort_line=${line}" >/dev/null 2>&1
  echo "ABORTADO (${sig}, linea=${line}, rc=${rc}). Estado persistido en: ${STATE_FILE}" >&2
  if [ "${ROLLBACK_ON_FAILURE}" = "true" ] && has_provisioned_resources; then
    echo "==> Ejecutando rollback acotado obligatorio para DeploymentId=${DEPLOYMENT_ID}..."
    CONFIRM_AWS_TEARDOWN="YES_DELETE_DENTISCAN_DEMO_ONLY" \
      AUTHORIZED_AWS_ACCOUNT_SHA256="${AUTHORIZED_AWS_ACCOUNT_SHA256}" \
      AWS_BIN="${AWS_CMD}" \
      PYTHON_BIN="${PY_CMD}" \
      bash "${SCRIPT_DIR}/teardown_ec2_demo.sh" --state-file "${STATE_FILE}"
  else
    echo "==> Sin recursos propios que revertir en STATE_FILE."
  fi
  cleanup_lock
  if [ "${rc}" -eq 0 ]; then
    exit 1
  fi
  exit "${rc}"
}
trap 'on_abort ERR ${LINENO}' ERR
trap 'on_abort INT ${LINENO}' INT
trap 'on_abort TERM ${LINENO}' TERM

echo "==> [2/8] Verificando disponibilidad exclusiva S3 sin activar trap ERR en 404..."
HEAD_ERR=""
HEAD_RC=0
if HEAD_ERR="$(aws_cli s3api head-bucket --profile "${AWS_PROFILE}" --bucket "${S3_BUCKET}" 2>&1)"; then
  HEAD_RC=0
else
  HEAD_RC=$?
fi

S3_CREATED_THIS_RUN=false
if [ "${HEAD_RC}" -eq 0 ]; then
  TAG_PROJ="" ; TAG_MGR="" ; TAG_DEP=""
  if TAG_PROJ="$(aws_cli s3api get-bucket-tagging --profile "${AWS_PROFILE}" --bucket "${S3_BUCKET}" --query "TagSet[?Key=='Project'].Value | [0]" --output text 2>/dev/null)"; then :; else TAG_PROJ=""; fi
  if TAG_MGR="$(aws_cli s3api get-bucket-tagging --profile "${AWS_PROFILE}" --bucket "${S3_BUCKET}" --query "TagSet[?Key=='ManagedBy'].Value | [0]" --output text 2>/dev/null)"; then :; else TAG_MGR=""; fi
  if TAG_DEP="$(aws_cli s3api get-bucket-tagging --profile "${AWS_PROFILE}" --bucket "${S3_BUCKET}" --query "TagSet[?Key=='DeploymentId'].Value | [0]" --output text 2>/dev/null)"; then :; else TAG_DEP=""; fi
  if [ "${TAG_PROJ}" != "${PROJECT_TAG}" ] || [ "${TAG_MGR}" != "${MANAGED_BY}" ] || [ "${TAG_DEP}" != "${DEPLOYMENT_ID}" ]; then
    echo "SEGURIDAD: El bucket ${S3_BUCKET} ya existe y pertenece a otro DeploymentId/entorno (Project='${TAG_PROJ}', DeploymentId='${TAG_DEP}'). Abortando sin modificarlo ni registrarlo para teardown." >&2
    trap - ERR INT TERM
    update_state "status=BLOCKED_BUCKET_COLLISION" >/dev/null 2>&1 || true
    exit 3
  fi
elif printf '%s' "${HEAD_ERR}" | grep -Eqi '(403|Forbidden|AccessDenied)'; then
  echo "SEGURIDAD: head-bucket devolvio AccessDenied/403 para ${S3_BUCKET} (pertenece a otra cuenta AWS). Abortando sin tocarlo." >&2
  trap - ERR INT TERM
  update_state "status=BLOCKED_FOREIGN_BUCKET" >/dev/null 2>&1 || true
  exit 3
elif printf '%s' "${HEAD_ERR}" | grep -Eqi '(404|Not Found|NoSuchBucket)'; then
  aws_cli s3api create-bucket --profile "${AWS_PROFILE}" --bucket "${S3_BUCKET}" --region "${AWS_REGION}" >/dev/null
  S3_CREATED_THIS_RUN=true
else
  echo "ERROR inesperado en head-bucket (rc=${HEAD_RC}): ${HEAD_ERR}" >&2
  trap - ERR INT TERM
  update_state "status=FAILED_HEAD_BUCKET" "last_error_rc=${HEAD_RC}" >/dev/null 2>&1 || true
  exit 3
fi

# Registrar bucket propio SOLO despues de crear o confirmar propiedad exacta del DeploymentId
update_state "s3_bucket=${S3_BUCKET}" "s3_created_by_this_run=${S3_CREATED_THIS_RUN}" "s3_tagged=false"

aws_cli s3api put-public-access-block --profile "${AWS_PROFILE}" --bucket "${S3_BUCKET}" \
  --public-access-block-configuration "BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true"
aws_cli s3api put-bucket-encryption --profile "${AWS_PROFILE}" --bucket "${S3_BUCKET}" \
  --server-side-encryption-configuration '{"Rules":[{"ApplyServerSideEncryptionByDefault":{"SSEAlgorithm":"AES256"}}]}'
aws_cli s3api put-bucket-policy --profile "${AWS_PROFILE}" --bucket "${S3_BUCKET}" \
  --policy "{\"Version\":\"2012-10-17\",\"Statement\":[{\"Sid\":\"DenyInsecureTransport\",\"Effect\":\"Deny\",\"Principal\":\"*\",\"Action\":\"s3:*\",\"Resource\":[\"arn:aws:s3:::${S3_BUCKET}\",\"arn:aws:s3:::${S3_BUCKET}/*\"],\"Condition\":{\"Bool\":{\"aws:SecureTransport\":\"false\"}}}]}"
aws_cli s3api put-bucket-tagging --profile "${AWS_PROFILE}" --bucket "${S3_BUCKET}" \
  --tagging "TagSet=[{Key=Project,Value=${PROJECT_TAG}},{Key=DeploymentId,Value=${DEPLOYMENT_ID}},{Key=ExpiresAt,Value=${EXPIRES_AT_UTC}},{Key=ManagedBy,Value=${MANAGED_BY}}]"
update_state "s3_tagged=true"

echo "==> [3/8] Creando rol IAM minimo exclusivo para EC2 (${IAM_ROLE_NAME})..."
TRUST_EC2='{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Principal":{"Service":"ec2.amazonaws.com"},"Action":"sts:AssumeRole"}]}'
aws_cli iam create-role --profile "${AWS_PROFILE}" --role-name "${IAM_ROLE_NAME}" --assume-role-policy-document "${TRUST_EC2}" \
  --tags "Key=Project,Value=${PROJECT_TAG}" "Key=DeploymentId,Value=${DEPLOYMENT_ID}" "Key=ExpiresAt,Value=${EXPIRES_AT_UTC}" "Key=ManagedBy,Value=${MANAGED_BY}" >/dev/null
update_state "ec2_iam_role_name=${IAM_ROLE_NAME}"

EC2_S3_POLICY="$("${PY_CMD}" - "${S3_BUCKET}" <<'PY'
import json, sys
bkt = sys.argv[1]
print(json.dumps({
    "Version": "2012-10-17",
    "Statement": [
        {
            "Sid": "DentiScanS3BucketLevelRead",
            "Effect": "Allow",
            "Action": [
                "s3:ListBucket",
                "s3:ListBucketMultipartUploads",
                "s3:GetBucketPublicAccessBlock",
                "s3:GetEncryptionConfiguration",
            ],
            "Resource": f"arn:aws:s3:::{bkt}",
        },
        {
            "Sid": "DentiScanS3ObjectLevelRW",
            "Effect": "Allow",
            "Action": [
                "s3:GetObject",
                "s3:PutObject",
                "s3:DeleteObject",
                "s3:AbortMultipartUpload",
            ],
            "Resource": f"arn:aws:s3:::{bkt}/*",
        },
    ],
}))
PY
)"
aws_cli iam put-role-policy --profile "${AWS_PROFILE}" --role-name "${IAM_ROLE_NAME}" \
  --policy-name "DentiScanV13S3ScopedAccess" \
  --policy-document "${EC2_S3_POLICY}" >/dev/null

aws_cli iam create-instance-profile --profile "${AWS_PROFILE}" --instance-profile-name "${IAM_PROFILE_NAME}" \
  --tags "Key=Project,Value=${PROJECT_TAG}" "Key=DeploymentId,Value=${DEPLOYMENT_ID}" "Key=ExpiresAt,Value=${EXPIRES_AT_UTC}" >/dev/null
update_state "ec2_iam_profile_name=${IAM_PROFILE_NAME}"

aws_cli iam add-role-to-instance-profile --profile "${AWS_PROFILE}" --instance-profile-name "${IAM_PROFILE_NAME}" --role-name "${IAM_ROLE_NAME}"
sleep "${SLEEP_IAM_SECONDS}"

echo "==> [4/8] Configurando Security Group y KeyPair etiquetados..."
VPC_ID="$(aws_cli ec2 describe-vpcs --profile "${AWS_PROFILE}" --region "${AWS_REGION}" --filters "Name=is-default,Values=true" --query 'Vpcs[0].VpcId' --output text)"
SUBNET_ID="${SUBNET_ID:-$(aws_cli ec2 describe-subnets --profile "${AWS_PROFILE}" --region "${AWS_REGION}" --filters "Name=vpc-id,Values=${VPC_ID}" --query 'Subnets[0].SubnetId' --output text)}"
SECURITY_GROUP_ID="$(aws_cli ec2 create-security-group --profile "${AWS_PROFILE}" --region "${AWS_REGION}" \
  --group-name "${SG_NAME}" --description "DentiScan V13 Demo SG (HTTP/HTTPS + Admin SSH /32)" --vpc-id "${VPC_ID}" \
  --tag-specifications "ResourceType=security-group,Tags=[{Key=Project,Value=${PROJECT_TAG}},{Key=DeploymentId,Value=${DEPLOYMENT_ID}},{Key=ExpiresAt,Value=${EXPIRES_AT_UTC}},{Key=ManagedBy,Value=${MANAGED_BY}}]" \
  --query 'GroupId' --output text)"
update_state "vpc_id=${VPC_ID}" "subnet_id=${SUBNET_ID}" "security_group_id=${SECURITY_GROUP_ID}" "security_group_name=${SG_NAME}"

aws_cli ec2 authorize-security-group-ingress --profile "${AWS_PROFILE}" --region "${AWS_REGION}" --group-id "${SECURITY_GROUP_ID}" --protocol tcp --port 80 --cidr 0.0.0.0/0 >/dev/null
aws_cli ec2 authorize-security-group-ingress --profile "${AWS_PROFILE}" --region "${AWS_REGION}" --group-id "${SECURITY_GROUP_ID}" --protocol tcp --port 443 --cidr 0.0.0.0/0 >/dev/null
aws_cli ec2 authorize-security-group-ingress --profile "${AWS_PROFILE}" --region "${AWS_REGION}" --group-id "${SECURITY_GROUP_ID}" --protocol tcp --port 22 --cidr "${ADMIN_SSH_CIDR}" >/dev/null

KEY_OUT_PEM="${STATE_DIR}/${KEY_NAME}.pem"
aws_cli ec2 create-key-pair --profile "${AWS_PROFILE}" --region "${AWS_REGION}" --key-name "${KEY_NAME}" \
  --tag-specifications "ResourceType=key-pair,Tags=[{Key=Project,Value=${PROJECT_TAG}},{Key=DeploymentId,Value=${DEPLOYMENT_ID}},{Key=ExpiresAt,Value=${EXPIRES_AT_UTC}},{Key=ManagedBy,Value=${MANAGED_BY}}]" \
  --query 'KeyMaterial' --output text > "${KEY_OUT_PEM}"
chmod 600 "${KEY_OUT_PEM}"
update_state "key_name=${KEY_NAME}"

echo "==> [5/8] Armando auto-retirada en AWS ANTES de crear instancia EC2 (${EXPIRES_AT_UTC})..."
AWS_BIN="${AWS_CMD}" \
PYTHON_BIN="${PY_CMD}" \
AUTHORIZED_AWS_ACCOUNT_SHA256="${AUTHORIZED_AWS_ACCOUNT_SHA256}" \
SLEEP_IAM_SECONDS="${SLEEP_IAM_SECONDS}" \
bash "${SCRIPT_DIR}/setup_auto_teardown.sh" "${STATE_FILE}"
update_state "pre_ec2_teardown_armed=true"

echo "==> [6/8] Lanzando EC2 ${INSTANCE_TYPE} (${EBS_SIZE_GB} GiB gp3) con IMDSv2 HopLimit=2..."
AMI_ID="$(aws_cli ssm get-parameters --profile "${AWS_PROFILE}" --region "${AWS_REGION}" \
  --names /aws/service/canonical/ubuntu/server/24.04/stable/current/amd64/hvm/ebs-gp3/ami-id \
  --query 'Parameters[0].Value' --output text)"

INSTANCE_ID="$(aws_cli ec2 run-instances \
  --profile "${AWS_PROFILE}" --region "${AWS_REGION}" \
  --image-id "${AMI_ID}" \
  --instance-type "${INSTANCE_TYPE}" \
  --key-name "${KEY_NAME}" \
  --security-group-ids "${SECURITY_GROUP_ID}" \
  --subnet-id "${SUBNET_ID}" \
  --iam-instance-profile "Name=${IAM_PROFILE_NAME}" \
  --associate-public-ip-address \
  --metadata-options "HttpTokens=required,HttpEndpoint=enabled,HttpPutResponseHopLimit=2,InstanceMetadataTags=disabled" \
  --block-device-mappings "[{\"DeviceName\":\"/dev/sda1\",\"Ebs\":{\"VolumeSize\":${EBS_SIZE_GB},\"VolumeType\":\"gp3\",\"DeleteOnTermination\":true,\"Encrypted\":true}}]" \
  --tag-specifications \
    "ResourceType=instance,Tags=[{Key=Name,Value=${PROJECT_TAG}},{Key=Project,Value=${PROJECT_TAG}},{Key=DeploymentId,Value=${DEPLOYMENT_ID}},{Key=ExpiresAt,Value=${EXPIRES_AT_UTC}},{Key=ManagedBy,Value=${MANAGED_BY}}]" \
    "ResourceType=volume,Tags=[{Key=Project,Value=${PROJECT_TAG}},{Key=DeploymentId,Value=${DEPLOYMENT_ID}},{Key=ExpiresAt,Value=${EXPIRES_AT_UTC}},{Key=ManagedBy,Value=${MANAGED_BY}}]" \
  --query 'Instances[0].InstanceId' --output text)"
update_state "ami_id=${AMI_ID}" "instance_id=${INSTANCE_ID}" "status=EC2_LAUNCHED"

aws_cli ec2 wait instance-running --profile "${AWS_PROFILE}" --region "${AWS_REGION}" --instance-ids "${INSTANCE_ID}"
INST_NET_RAW="$(aws_cli ec2 describe-instances --profile "${AWS_PROFILE}" --region "${AWS_REGION}" --instance-ids "${INSTANCE_ID}" \
  --query 'Reservations[0].Instances[0].[PublicIpAddress,BlockDeviceMappings[0].Ebs.VolumeId]' --output text)"
read -r PUBLIC_IP VOLUME_ID <<< "${INST_NET_RAW}"
if [ -z "${PUBLIC_IP}" ] || [ "${PUBLIC_IP}" = "None" ] || [ -z "${VOLUME_ID}" ] || [ "${VOLUME_ID}" = "None" ]; then
  echo "ERROR: No se pudo resolver PublicIpAddress o VolumeId para ${INSTANCE_ID}." >&2
  false
fi
update_state "volume_id=${VOLUME_ID}" "public_ip=${PUBLIC_IP}" "status=DEPLOY_INFRA_READY"

DEPLOY_COMPLETED=true
trap - ERR INT TERM
echo "==> [7/8] Despliegue base completado. Inventario: ${STATE_FILE}"
echo "  INSTANCE_ID=${INSTANCE_ID} | PUBLIC_IP=${PUBLIC_IP} | VOLUME_ID=${VOLUME_ID} | S3_BUCKET=${S3_BUCKET}"
echo "==> [8/8] Secuencia siguiente: package_ec2_bundle.py + transfer_and_verify_models.sh + setup_host_imdsv2_firewall.sh --install-persistence --start"
