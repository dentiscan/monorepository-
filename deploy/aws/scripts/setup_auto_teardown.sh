#!/usr/bin/env bash
export MSYS_NO_PATHCONV=1
set -Eeuo pipefail

# ==============================================================================
# DentiScan V13 — Configurador de Auto-Retirada Server-Side (Scheduler + Lambda)
# Correcciones V13 (Secciones 2.2 y 2.3):
#  - Elimina accion IAM invalida s3:HeadBucket (reemplazada por s3:ListBucket en ARN bucket)
#  - Separa acciones nivel bucket vs nivel objeto en S3
#  - Otorga permisos de autolimpieza exacta para Lambda, su ExecutionRole y Logs propios
#  - Otorga scheduler:GetSchedule/UpdateSchedule + iam:PassRole (condicion Scheduler)
#    para reprogramacion acotada ante fallos parciales (sin depender de one-shot usado)
#  - Distingue explicitamente:
#      * EventBridge Scheduler Target RetryPolicy -> reintentos de entrega Scheduler->Lambda
#      * Lambda EventInvokeConfig (max-retry-attempts 2) -> reintentos asincronos en excepcion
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

STATE_FILE="${1:?Uso: setup_auto_teardown.sh <deploy_state.json>}"
if [ ! -f "${STATE_FILE}" ]; then
  echo "ERROR: No existe STATE_FILE=${STATE_FILE}" >&2
  exit 2
fi

AWS_PROFILE="${AWS_PROFILE:-dentiscan}"
AWS_REGION="${AWS_REGION:-us-east-1}"
AUTHORIZED_AWS_ACCOUNT_SHA256="${AUTHORIZED_AWS_ACCOUNT_SHA256:-2da2336d3493485094fb37561e0d3b14eb26d7017bb44d43c51e194c376b660a}"
SLEEP_IAM_SECONDS="${SLEEP_IAM_SECONDS:-10}"
MAX_RECOVERY_ATTEMPTS="${MAX_RECOVERY_ATTEMPTS:-6}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if command -v cygpath >/dev/null 2>&1; then
  STATE_FILE="$(cygpath -m "${STATE_FILE}")"
  SCRIPT_DIR_NATIVE="$(cygpath -m "${SCRIPT_DIR}")"
else
  SCRIPT_DIR_NATIVE="${SCRIPT_DIR}"
fi

if [ "${AWS_PROFILE}" != "dentiscan" ] || [ "${AWS_REGION}" != "us-east-1" ]; then
  echo "BLOQUEADO: Perfil/region invalidos (${AWS_PROFILE}/${AWS_REGION})." >&2
  exit 2
fi

ACCOUNT_ID="$(aws_cli sts get-caller-identity --profile "${AWS_PROFILE}" --query Account --output text)"
"${PY_CMD}" - "${ACCOUNT_ID}" "${AUTHORIZED_AWS_ACCOUNT_SHA256}" <<'PY'
import hashlib, sys
acct, expected = sys.argv[1].strip(), sys.argv[2].strip()
actual = hashlib.sha256(acct.encode("utf-8")).hexdigest()
if actual != expected:
    raise SystemExit("BLOQUEADO: Cuenta AWS activa no coincide con SHA-256 autorizado.")
PY

read -r ST_ACCT PROJECT_TAG MANAGED_BY DEPLOYMENT_ID EXPIRES_AT_UTC S3_BUCKET SG_ID KEY_NAME EC2_ROLE EC2_PROF < <(
  "${PY_CMD}" - "${STATE_FILE}" <<'PY' | tr -d '\r'
import json, sys
d = json.load(open(sys.argv[1], encoding="utf-8"))
print(
    d.get("account_id", ""),
    d.get("project_tag", "dentiscan-v13-demo"),
    d.get("managed_by", "dentiscan-v13"),
    d.get("deployment_id", ""),
    d.get("expires_at_utc", ""),
    d.get("s3_bucket", ""),
    d.get("security_group_id", ""),
    d.get("key_name", ""),
    d.get("ec2_iam_role_name", ""),
    d.get("ec2_iam_profile_name", ""),
)
PY
)

if [ -z "${DEPLOYMENT_ID}" ] || [ "${ST_ACCT}" != "${ACCOUNT_ID}" ] || [ -z "${EXPIRES_AT_UTC}" ]; then
  echo "BLOQUEADO: State file inconsistente o incompleto para auto-retirada." >&2
  exit 2
fi

LAMBDA_ROLE_NAME="DentiScanV13LambdaRole-${DEPLOYMENT_ID}"
LAMBDA_FN_NAME="dentiscan-v13-auto-teardown-${DEPLOYMENT_ID}"
SCHED_ROLE_NAME="DentiScanV13SchedRole-${DEPLOYMENT_ID}"
SCHED_NAME="dentiscan-v13-teardown-${DEPLOYMENT_ID}"
APP_LOG_GROUP="/dentiscan-v13/${DEPLOYMENT_ID}"
LAMBDA_LOG_GROUP="/aws/lambda/${LAMBDA_FN_NAME}"
RUN_AT_SCHED="${EXPIRES_AT_UTC%Z}"

"${PY_CMD}" - "${LAMBDA_ROLE_NAME}" "${SCHED_ROLE_NAME}" <<'PY'
import sys
for nm in sys.argv[1:]:
    if len(nm) > 64:
        raise SystemExit(f"BLOQUEADO: Nombre de rol IAM excede 64 caracteres ({len(nm)}): {nm}")
PY

update_state() {
  "${PY_CMD}" - "${STATE_FILE}" "$@" <<'PY'
import json, sys
path = sys.argv[1]
data = json.load(open(path, encoding="utf-8"))
for arg in sys.argv[2:]:
    k, v = arg.split("=", 1)
    data[k] = v
with open(path, "w", encoding="utf-8") as fh:
    json.dump(data, fh, indent=2)
PY
}

# 1. Pre-crear LogGroup de Lambda con retencion fija de 7 dias
LOG_OUT=""
LOG_RC=0
if LOG_OUT="$(aws_cli logs create-log-group --profile "${AWS_PROFILE}" --region "${AWS_REGION}" --log-group-name "${LAMBDA_LOG_GROUP}" 2>&1)"; then
  LOG_RC=0
else
  LOG_RC=$?
fi
if [ "${LOG_RC}" -ne 0 ] && ! printf '%s' "${LOG_OUT}" | grep -q "ResourceAlreadyExistsException"; then
  echo "ERROR creando LogGroup ${LAMBDA_LOG_GROUP}: ${LOG_OUT}" >&2
  exit 3
fi
aws_cli logs put-retention-policy --profile "${AWS_PROFILE}" --region "${AWS_REGION}" \
  --log-group-name "${LAMBDA_LOG_GROUP}" --retention-in-days 7 >/dev/null
aws_cli logs tag-resource --profile "${AWS_PROFILE}" --region "${AWS_REGION}" \
  --resource-arn "arn:aws:logs:${AWS_REGION}:${ACCOUNT_ID}:log-group:${LAMBDA_LOG_GROUP}" \
  --tags "Project=${PROJECT_TAG},ManagedBy=${MANAGED_BY},DeploymentId=${DEPLOYMENT_ID}" >/dev/null

# 2. Rol IAM Lambda con acciones oficiales AWS Service Authorization Reference y ARNs exactos
TRUST_LAMBDA='{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Principal":{"Service":"lambda.amazonaws.com"},"Action":"sts:AssumeRole"}]}'
LAMBDA_ROLE_ARN="$(aws_cli iam create-role --profile "${AWS_PROFILE}" --role-name "${LAMBDA_ROLE_NAME}" \
  --assume-role-policy-document "${TRUST_LAMBDA}" \
  --tags "Key=Project,Value=${PROJECT_TAG}" "Key=ManagedBy,Value=${MANAGED_BY}" "Key=DeploymentId,Value=${DEPLOYMENT_ID}" \
  --query 'Role.Arn' --output text)"
update_state "auto_teardown_lambda_role=${LAMBDA_ROLE_NAME}"

LAMBDA_POLICY_DOC="$("${PY_CMD}" - "${AWS_REGION}" "${ACCOUNT_ID}" "${PROJECT_TAG}" "${MANAGED_BY}" "${DEPLOYMENT_ID}" "${S3_BUCKET}" "${SG_ID}" "${EC2_ROLE}" "${EC2_PROF}" "${SCHED_ROLE_NAME}" "${SCHED_NAME}" "${LAMBDA_ROLE_NAME}" "${LAMBDA_FN_NAME}" "${LAMBDA_LOG_GROUP}" "${APP_LOG_GROUP}" <<'PY'
import json, sys
reg, acct, proj, mgr, dep, bkt, sg, ec2_role, ec2_prof, sched_role, sched_name, l_role, fn_name, l_lg, a_lg = sys.argv[1:]
tag_cond = {"StringEquals": {"aws:ResourceTag/Project": proj, "aws:ResourceTag/ManagedBy": mgr, "aws:ResourceTag/DeploymentId": dep}}

iam_role_arns = [
    f"arn:aws:iam::{acct}:role/{sched_role}",
]
if ec2_role:
    iam_role_arns.append(f"arn:aws:iam::{acct}:role/{ec2_role}")

statements = [
    {
        "Sid": "CloudWatchLogsBoundedExact",
        "Effect": "Allow",
        "Action": ["logs:CreateLogStream", "logs:PutLogEvents"],
        "Resource": f"arn:aws:logs:{reg}:{acct}:log-group:{l_lg}:*",
    },
    {
        "Sid": "CloudWatchDeleteExactLogGroups",
        "Effect": "Allow",
        "Action": ["logs:DeleteLogGroup"],
        "Resource": [
            f"arn:aws:logs:{reg}:{acct}:log-group:{a_lg}",
            f"arn:aws:logs:{reg}:{acct}:log-group:{l_lg}",
        ],
    },
    {
        "Sid": "Ec2DescribeScopedRead",
        "Effect": "Allow",
        "Action": [
            "ec2:DescribeInstances",
            "ec2:DescribeVolumes",
            "ec2:DescribeSnapshots",
            "ec2:DescribeAddresses",
            "ec2:DescribeSecurityGroups",
            "ec2:DescribeKeyPairs",
        ],
        "Resource": "*",
    },
    {
        "Sid": "Ec2MutateExactTaggedDeployment",
        "Effect": "Allow",
        "Action": [
            "ec2:TerminateInstances",
            "ec2:DeleteVolume",
            "ec2:DeleteSnapshot",
            "ec2:ReleaseAddress",
            "ec2:DeleteKeyPair",
        ],
        "Resource": "*",
        "Condition": tag_cond,
    },
    {
        "Sid": "Ec2DeleteExactSecurityGroup",
        "Effect": "Allow",
        "Action": ["ec2:DeleteSecurityGroup"],
        "Resource": f"arn:aws:ec2:{reg}:{acct}:security-group/{sg}",
        "Condition": tag_cond,
    },
    {
        "Sid": "IamDeleteExactRolesAndSelfCleanup",
        "Effect": "Allow",
        "Action": ["iam:ListRolePolicies", "iam:DeleteRolePolicy", "iam:DeleteRole"],
        "Resource": iam_role_arns,
    },
    {
        "Sid": "IamPassExactSchedulerRoleOnRecovery",
        "Effect": "Allow",
        "Action": ["iam:PassRole"],
        "Resource": f"arn:aws:iam::{acct}:role/{sched_role}",
        "Condition": {"StringEquals": {"iam:PassedToService": "scheduler.amazonaws.com"}},
    },
    {
        "Sid": "SchedulerRecoveryAndCleanupExact",
        "Effect": "Allow",
        "Action": ["scheduler:GetSchedule", "scheduler:UpdateSchedule", "scheduler:DeleteSchedule"],
        "Resource": f"arn:aws:scheduler:{reg}:{acct}:schedule/default/{sched_name}",
    },
    {
        "Sid": "LambdaSelfCleanupExactFunction",
        "Effect": "Allow",
        "Action": ["lambda:DeleteFunction"],
        "Resource": f"arn:aws:lambda:{reg}:{acct}:function:{fn_name}",
    },
]
if ec2_prof:
    statements.append({
        "Sid": "IamDeleteExactInstanceProfile",
        "Effect": "Allow",
        "Action": ["iam:RemoveRoleFromInstanceProfile", "iam:DeleteInstanceProfile"],
        "Resource": f"arn:aws:iam::{acct}:instance-profile/{ec2_prof}",
    })
if bkt:
    statements.append({
        "Sid": "S3CleanupExactBucketLevel",
        "Effect": "Allow",
        "Action": [
            "s3:ListBucket",
            "s3:ListBucketVersions",
            "s3:ListBucketMultipartUploads",
            "s3:GetBucketTagging",
            "s3:DeleteBucket",
        ],
        "Resource": f"arn:aws:s3:::{bkt}",
    })
    statements.append({
        "Sid": "S3CleanupExactObjectLevel",
        "Effect": "Allow",
        "Action": [
            "s3:AbortMultipartUpload",
            "s3:DeleteObject",
            "s3:DeleteObjectVersion",
        ],
        "Resource": f"arn:aws:s3:::{bkt}/*",
    })
print(json.dumps({"Version": "2012-10-17", "Statement": statements}))
PY
)"

aws_cli iam put-role-policy --profile "${AWS_PROFILE}" --role-name "${LAMBDA_ROLE_NAME}" \
  --policy-name "DentiScanV13TeardownExactScope" --policy-document "${LAMBDA_POLICY_DOC}" >/dev/null
sleep "${SLEEP_IAM_SECONDS}"

# 3. Empaquetar, desplegar Lambda y configurar EventInvokeConfig (reintentos asincronos)
TMP_ZIP="$(mktemp /tmp/dsv13_lambda_XXXXXX.zip)"
trap 'rm -f "${TMP_ZIP}"' EXIT
if command -v cygpath >/dev/null 2>&1; then
  TMP_ZIP_NATIVE="$(cygpath -m "${TMP_ZIP}")"
else
  TMP_ZIP_NATIVE="${TMP_ZIP}"
fi
"${PY_CMD}" - "${SCRIPT_DIR_NATIVE}/teardown_lambda.py" "${TMP_ZIP_NATIVE}" <<'PY'
import sys, zipfile
src, dst = sys.argv[1], sys.argv[2]
with zipfile.ZipFile(dst, "w", zipfile.ZIP_DEFLATED) as zf:
    zf.write(src, arcname="teardown_lambda.py")
PY

LAMBDA_ARN="$(aws_cli lambda create-function --profile "${AWS_PROFILE}" --region "${AWS_REGION}" \
  --function-name "${LAMBDA_FN_NAME}" \
  --runtime python3.12 \
  --role "${LAMBDA_ROLE_ARN}" \
  --handler teardown_lambda.lambda_handler \
  --zip-file "fileb://${TMP_ZIP_NATIVE}" \
  --timeout 300 \
  --memory-size 256 \
  --tags "Project=${PROJECT_TAG},ManagedBy=${MANAGED_BY},DeploymentId=${DEPLOYMENT_ID},ExpiresAt=${EXPIRES_AT_UTC}" \
  --query 'FunctionArn' --output text)"
update_state "auto_teardown_lambda_name=${LAMBDA_FN_NAME}" "auto_teardown_lambda_arn=${LAMBDA_ARN}" "auto_teardown_lambda_log_group=${LAMBDA_LOG_GROUP}" "app_log_group=${APP_LOG_GROUP}"

# Politica asincrona Lambda (reintentos si el handler falla en tiempo de ejecucion)
aws_cli lambda put-function-event-invoke-config --profile "${AWS_PROFILE}" --region "${AWS_REGION}" \
  --function-name "${LAMBDA_FN_NAME}" \
  --maximum-retry-attempts 2 \
  --maximum-event-age-in-seconds 3600 >/dev/null

# 4. Rol Scheduler acotado exclusivamente al Lambda exacto y schedule at(...)
TRUST_SCHED='{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Principal":{"Service":"scheduler.amazonaws.com"},"Action":"sts:AssumeRole"}]}'
SCHED_ROLE_ARN="$(aws_cli iam create-role --profile "${AWS_PROFILE}" --role-name "${SCHED_ROLE_NAME}" \
  --assume-role-policy-document "${TRUST_SCHED}" \
  --tags "Key=Project,Value=${PROJECT_TAG}" "Key=ManagedBy,Value=${MANAGED_BY}" "Key=DeploymentId,Value=${DEPLOYMENT_ID}" \
  --query 'Role.Arn' --output text)"
update_state "auto_teardown_scheduler_role=${SCHED_ROLE_NAME}"

aws_cli iam put-role-policy --profile "${AWS_PROFILE}" --role-name "${SCHED_ROLE_NAME}" \
  --policy-name "InvokeExactTeardownLambda" \
  --policy-document "{\"Version\":\"2012-10-17\",\"Statement\":[{\"Effect\":\"Allow\",\"Action\":[\"lambda:InvokeFunction\"],\"Resource\":\"${LAMBDA_ARN}\"}]}" >/dev/null
sleep "${SLEEP_IAM_SECONDS}"

PAYLOAD_JSON="$("${PY_CMD}" - "${PROJECT_TAG}" "${MANAGED_BY}" "${DEPLOYMENT_ID}" "${AWS_REGION}" "${AUTHORIZED_AWS_ACCOUNT_SHA256}" "${S3_BUCKET}" "${SG_ID}" "${KEY_NAME}" "${EC2_ROLE}" "${EC2_PROF}" "${SCHED_NAME}" "${SCHED_ROLE_NAME}" "${LAMBDA_FN_NAME}" "${LAMBDA_ROLE_NAME}" "${LAMBDA_LOG_GROUP}" "${APP_LOG_GROUP}" "${MAX_RECOVERY_ATTEMPTS}" <<'PY'
import json, sys
proj, mgr, dep, reg, acct_sha, bkt, sg, kn, er, ep, sn, sr, lfn, lrn, llg, alg, max_rec = sys.argv[1:]
print(json.dumps({
    "project_tag": proj,
    "managed_by": mgr,
    "deployment_id": dep,
    "region": reg,
    "expected_account_sha256": acct_sha,
    "s3_bucket": bkt,
    "security_group_id": sg,
    "key_name": kn,
    "ec2_iam_role_name": er,
    "ec2_iam_profile_name": ep,
    "schedule_name": sn,
    "scheduler_role_name": sr,
    "lambda_function_name": lfn,
    "lambda_role_name": lrn,
    "lambda_log_group": llg,
    "app_log_group": alg,
    "recovery_attempt": 0,
    "max_recovery_attempts": int(max_rec),
    "separate_admin_role_cleanup": True,
}))
PY
)"

# Target RetryPolicy de EventBridge Scheduler cubre fallos de entrega Scheduler -> Lambda
aws_cli scheduler create-schedule --profile "${AWS_PROFILE}" --region "${AWS_REGION}" \
  --name "${SCHED_NAME}" \
  --schedule-expression "at(${RUN_AT_SCHED})" \
  --schedule-expression-timezone "UTC" \
  --flexible-time-window '{"Mode":"OFF"}' \
  --action-after-completion NONE \
  --target "{\"Arn\":\"${LAMBDA_ARN}\",\"RoleArn\":\"${SCHED_ROLE_ARN}\",\"RetryPolicy\":{\"MaximumEventAgeInSeconds\":3600,\"MaximumRetryAttempts\":20},\"Input\":$( "${PY_CMD}" -c 'import json,sys; print(json.dumps(sys.argv[1]))' "${PAYLOAD_JSON}" )}" >/dev/null
update_state "auto_teardown_schedule_name=${SCHED_NAME}"

echo "AUTO_TEARDOWN_CONFIGURADO: schedule=${SCHED_NAME} at(${RUN_AT_SCHED} UTC) lambda=${LAMBDA_FN_NAME}"
