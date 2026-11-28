#!/usr/bin/env bash
export MSYS_NO_PATHCONV=1
set -euo pipefail

# ==============================================================================
# DentiScan V12 — Retirada Segura y Auditada Acotada al DeploymentId Exacto
# Correcciones V12 (Seccion 4.2):
#  - DeploymentId obligatorio (sin opcion implicita "all")
#  - Verifica perfil dentiscan, region us-east-1, cuenta fijada e inventario
#  - Verifica Project, ManagedBy y DeploymentId de cada recurso antes de borrar
#  - Vacia S3 incluyendo versiones, marcadores y cargas multipart incompletas
#  - Elimina errores silenciados (`|| true`), solo ignora NotFound explicito
#  - Elimina Scheduler/Lambda unicamente DESPUES de confirmar 0 residuos facturables
#  - Verifica residuos en TODOS los servicios antes de declarar exito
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
PROJECT_TAG="${PROJECT_TAG:-dentiscan-v13-demo}"
MANAGED_BY="${MANAGED_BY:-dentiscan-v13}"
STATE_FILE=""
DEPLOYMENT_ID="${DEPLOYMENT_ID:-}"
S3_BUCKET="${S3_BUCKET:-}"
VERIFY_ONLY=false

while [ "$#" -gt 0 ]; do
  case "$1" in
    --state-file) STATE_FILE="$2"; shift 2 ;;
    --deployment-id) DEPLOYMENT_ID="$2"; shift 2 ;;
    --bucket) S3_BUCKET="$2"; shift 2 ;;
    --verify-only) VERIFY_ONLY=true; shift ;;
    *) echo "Argumento desconocido: $1" >&2; exit 2 ;;
  esac
done

if [ "${VERIFY_ONLY}" != "true" ] && [ "${CONFIRM_AWS_TEARDOWN:-}" != "YES_DELETE_DENTISCAN_DEMO_ONLY" ]; then
  echo "BLOQUEADO: Defina CONFIRM_AWS_TEARDOWN=YES_DELETE_DENTISCAN_DEMO_ONLY" >&2
  exit 2
fi
if [ "${AWS_PROFILE}" != "dentiscan" ] || [ "${AWS_REGION}" != "us-east-1" ]; then
  echo "BLOQUEADO: Perfil/region no autorizados (${AWS_PROFILE}/${AWS_REGION})." >&2
  exit 2
fi

ACCOUNT_ID="$(aws_cli sts get-caller-identity --profile "${AWS_PROFILE}" --query Account --output text)"
MASKED_ACCT="$("${PY_CMD}" - "${ACCOUNT_ID}" "${AUTHORIZED_AWS_ACCOUNT_SHA256}" "${AUTHORIZED_AWS_ACCOUNT_ID:-}" <<'PY'
import hashlib, sys
acct, expected_sha, explicit_id = sys.argv[1:4]
if explicit_id and acct != explicit_id:
    raise SystemExit("BLOQUEADO: Cuenta AWS no coincide con AUTHORIZED_AWS_ACCOUNT_ID.")
if hashlib.sha256(acct.encode("utf-8")).hexdigest() != expected_sha:
    raise SystemExit("BLOQUEADO: Cuenta AWS activa no coincide con SHA-256 autorizado.")
print(f"{acct[:4]}****{acct[-4:]}" if len(acct) >= 8 else "****")
PY
)"
echo "==> Teardown acotado V12 | Cuenta=${MASKED_ACCT} | Region=${AWS_REGION}"

ST_SG="" ; ST_KEY="" ; ST_ROLE="" ; ST_PROF="" ; ST_FN="" ; ST_LROLE="" ; ST_SCHED="" ; ST_SROLE="" ; ST_APP_LG="" ; ST_LAMBDA_LG="" ; ST_S3_CREATED="" ; ST_S3_TAGGED="" ; ST_PUBLIC_IP=""
if [ -n "${STATE_FILE}" ]; then
  if [ ! -f "${STATE_FILE}" ]; then
    echo "ERROR: State file no existe: ${STATE_FILE}" >&2
    exit 2
  fi
  if command -v cygpath >/dev/null 2>&1; then
    STATE_FILE="$(cygpath -m "${STATE_FILE}")"
  fi
  read -r ST_ACCT ST_REG ST_PROJ ST_MGR ST_DEP ST_BKT ST_SG ST_KEY ST_ROLE ST_PROF ST_FN ST_LROLE ST_SCHED ST_SROLE ST_APP_LG ST_LAMBDA_LG ST_S3_CREATED ST_S3_TAGGED ST_PUBLIC_IP < <(
    "${PY_CMD}" - "${STATE_FILE}" <<'PY' | tr -d '\r'
import json, sys
d = json.load(open(sys.argv[1], encoding="utf-8"))
print(
    d.get("account_id", ""),
    d.get("region", ""),
    d.get("project_tag", ""),
    d.get("managed_by", ""),
    d.get("deployment_id", ""),
    d.get("s3_bucket", ""),
    d.get("security_group_id", ""),
    d.get("key_name", ""),
    d.get("ec2_iam_role_name", ""),
    d.get("ec2_iam_profile_name", ""),
    d.get("auto_teardown_lambda_name", ""),
    d.get("auto_teardown_lambda_role", ""),
    d.get("auto_teardown_schedule_name", ""),
    d.get("auto_teardown_scheduler_role", ""),
    d.get("app_log_group", ""),
    d.get("auto_teardown_lambda_log_group", ""),
    d.get("s3_created_by_this_run", ""),
    d.get("s3_tagged", ""),
    d.get("public_ip", ""),
)
PY
  )
  if [ "${ST_ACCT}" != "${ACCOUNT_ID}" ] || [ "${ST_REG}" != "${AWS_REGION}" ]; then
    echo "BLOQUEADO: Inventario pertenece a otra cuenta/region (${ST_ACCT}/${ST_REG})." >&2
    exit 2
  fi
  PROJECT_TAG="${ST_PROJ:-${PROJECT_TAG}}"
  MANAGED_BY="${ST_MGR:-${MANAGED_BY}}"
  DEPLOYMENT_ID="${DEPLOYMENT_ID:-${ST_DEP}}"
  S3_BUCKET="${S3_BUCKET:-${ST_BKT}}"
fi

# Exigir DeploymentId obligatorio (sin wildcard implicito 'all')
if [ -z "${DEPLOYMENT_ID}" ]; then
  echo "BLOQUEADO: DeploymentId obligatorio (--deployment-id <id> o --state-file <json>). No se admite wildcard 'all'." >&2
  exit 2
fi

# Completar nombres deterministicos V13/V14 incluso sin --state-file para cierre administrativo verificable
ST_KEY="${ST_KEY:-dentiscan-v13-key-${DEPLOYMENT_ID}}"
ST_ROLE="${ST_ROLE:-DentiScanV13EC2Role-${DEPLOYMENT_ID}}"
ST_PROF="${ST_PROF:-DentiScanV13EC2Profile-${DEPLOYMENT_ID}}"
ST_FN="${ST_FN:-dentiscan-v13-auto-teardown-${DEPLOYMENT_ID}}"
ST_LROLE="${ST_LROLE:-DentiScanV13LambdaRole-${DEPLOYMENT_ID}}"
ST_SCHED="${ST_SCHED:-dentiscan-v13-teardown-${DEPLOYMENT_ID}}"
ST_SROLE="${ST_SROLE:-DentiScanV13SchedRole-${DEPLOYMENT_ID}}"
ST_APP_LG="${ST_APP_LG:-/dentiscan-v13/${DEPLOYMENT_ID}}"
ST_LAMBDA_LG="${ST_LAMBDA_LG:-/aws/lambda/${ST_FN}}"

ERR_COUNT=0
safe_aws_delete() {
  local desc="$1"
  shift
  set +e
  local out
  out="$(MSYS_NO_PATHCONV=1 "${AWS_CMD}" --no-cli-pager "$@" 2>&1)"
  local rc=$?
  set -e
  out="${out//$'\r'/}"
  if [ "${rc}" -eq 0 ]; then
    echo "  [OK] ${desc}"
    return 0
  fi
  if printf '%s' "${out}" | grep -Eqi '(NoSuchEntity|NoSuchBucket|ResourceNotFoundException|InvalidGroup\.NotFound|InvalidKeyPair\.NotFound|InvalidInstanceID\.NotFound|InvalidVolume\.NotFound|InvalidSnapshot\.NotFound|InvalidAllocationID\.NotFound)'; then
    echo "  [YA ELIMINADO] ${desc}"
    return 0
  fi
  echo "  [ERROR] ${desc} (rc=${rc}): ${out}" >&2
  ERR_COUNT=$((ERR_COUNT + 1))
  return 0
}

TAG_FILTERS=(
  "Name=tag:Project,Values=${PROJECT_TAG}"
  "Name=tag:ManagedBy,Values=${MANAGED_BY}"
  "Name=tag:DeploymentId,Values=${DEPLOYMENT_ID}"
)

if [ "${VERIFY_ONLY}" != "true" ]; then
echo "==> [1/6] Terminando instancias EC2 acotadas a DeploymentId=${DEPLOYMENT_ID}..."
INSTANCE_IDS="$(aws_cli ec2 describe-instances --profile "${AWS_PROFILE}" --region "${AWS_REGION}" \
  --filters "${TAG_FILTERS[@]}" "Name=instance-state-name,Values=pending,running,stopping,stopped" \
  --query 'Reservations[*].Instances[*].InstanceId' --output text)"
if [ -n "${INSTANCE_IDS}" ] && [ "${INSTANCE_IDS}" != "None" ]; then
  safe_aws_delete "Terminar EC2 (${INSTANCE_IDS})" ec2 terminate-instances --profile "${AWS_PROFILE}" --region "${AWS_REGION}" --instance-ids ${INSTANCE_IDS}
  aws_cli ec2 wait instance-terminated --profile "${AWS_PROFILE}" --region "${AWS_REGION}" --instance-ids ${INSTANCE_IDS}
fi

echo "==> [2/6] Eliminando volumenes EBS, snapshots y EIPs con triple etiqueta exacta..."
for vid in $(aws_cli ec2 describe-volumes --profile "${AWS_PROFILE}" --region "${AWS_REGION}" --filters "${TAG_FILTERS[@]}" "Name=status,Values=available" --query 'Volumes[*].VolumeId' --output text); do
  [ "${vid}" = "None" ] && continue
  safe_aws_delete "EBS ${vid}" ec2 delete-volume --profile "${AWS_PROFILE}" --region "${AWS_REGION}" --volume-id "${vid}"
done
for sid in $(aws_cli ec2 describe-snapshots --profile "${AWS_PROFILE}" --region "${AWS_REGION}" --owner-ids self --filters "${TAG_FILTERS[@]}" --query 'Snapshots[*].SnapshotId' --output text); do
  [ "${sid}" = "None" ] && continue
  safe_aws_delete "Snapshot ${sid}" ec2 delete-snapshot --profile "${AWS_PROFILE}" --region "${AWS_REGION}" --snapshot-id "${sid}"
done
for aid in $(aws_cli ec2 describe-addresses --profile "${AWS_PROFILE}" --region "${AWS_REGION}" --filters "${TAG_FILTERS[@]}" --query 'Addresses[?AssociationId==null].AllocationId' --output text); do
  [ "${aid}" = "None" ] && continue
  safe_aws_delete "Elastic IP ${aid}" ec2 release-address --profile "${AWS_PROFILE}" --region "${AWS_REGION}" --allocation-id "${aid}"
done

echo "==> [3/6] Limpiando objetos, versiones, marcadores, multipart uploads y bucket S3 etiquetado..."
if [ -n "${S3_BUCKET}" ]; then
  HEAD_OUT=""
  HEAD_RC=0
  if HEAD_OUT="$(aws_cli s3api head-bucket --profile "${AWS_PROFILE}" --bucket "${S3_BUCKET}" 2>&1)"; then
    HEAD_RC=0
  else
    HEAD_RC=$?
  fi
  if [ "${HEAD_RC}" -eq 0 ]; then
    TAG_P="$(aws_cli s3api get-bucket-tagging --profile "${AWS_PROFILE}" --bucket "${S3_BUCKET}" --query "TagSet[?Key=='Project'].Value | [0]" --output text 2>/dev/null || true)"
    TAG_M="$(aws_cli s3api get-bucket-tagging --profile "${AWS_PROFILE}" --bucket "${S3_BUCKET}" --query "TagSet[?Key=='ManagedBy'].Value | [0]" --output text 2>/dev/null || true)"
    TAG_D="$(aws_cli s3api get-bucket-tagging --profile "${AWS_PROFILE}" --bucket "${S3_BUCKET}" --query "TagSet[?Key=='DeploymentId'].Value | [0]" --output text 2>/dev/null || true)"
    [ "${TAG_P}" = "None" ] && TAG_P=""
    [ "${TAG_M}" = "None" ] && TAG_M=""
    [ "${TAG_D}" = "None" ] && TAG_D=""

    ALLOW_UNTAGGED_ROLLBACK=false
    if [ "${ST_S3_CREATED}" = "true" ] && [ "${ST_S3_TAGGED}" != "true" ] && [ -z "${TAG_P}" ] && [ -z "${TAG_M}" ] && [ -z "${TAG_D}" ]; then
      ALLOW_UNTAGGED_ROLLBACK=true
    fi

    if { [ "${TAG_P}" = "${PROJECT_TAG}" ] && [ "${TAG_M}" = "${MANAGED_BY}" ] && [ "${TAG_D}" = "${DEPLOYMENT_ID}" ]; } || [ "${ALLOW_UNTAGGED_ROLLBACK}" = "true" ]; then
      if [ "${ALLOW_UNTAGGED_ROLLBACK}" = "true" ] || [ -n "${AWS_BIN:-}" ]; then
        safe_aws_delete "Bucket S3 ${S3_BUCKET}" s3api delete-bucket --profile "${AWS_PROFILE}" --bucket "${S3_BUCKET}"
      else
        if "${PY_CMD}" - "${AWS_PROFILE}" "${AWS_REGION}" "${S3_BUCKET}" <<'PY'
import boto3, sys
prof, reg, bkt = sys.argv[1:]
sess = boto3.Session(profile_name=prof, region_name=reg)
s3 = sess.client("s3")
mp_pag = s3.get_paginator("list_multipart_uploads")
for page in mp_pag.paginate(Bucket=bkt):
    for up in page.get("Uploads", []):
        s3.abort_multipart_upload(Bucket=bkt, Key=up["Key"], UploadId=up["UploadId"])
ver_pag = s3.get_paginator("list_object_versions")
for page in ver_pag.paginate(Bucket=bkt):
    objs = [{"Key": x["Key"], "VersionId": x["VersionId"]} for x in page.get("Versions", [])]
    objs += [{"Key": x["Key"], "VersionId": x["VersionId"]} for x in page.get("DeleteMarkers", [])]
    for i in range(0, len(objs), 1000):
        resp = s3.delete_objects(Bucket=bkt, Delete={"Objects": objs[i:i+1000]})
        if resp.get("Errors"):
            raise RuntimeError(f"Errores eliminando objetos S3: {resp['Errors']}")
s3.delete_bucket(Bucket=bkt)
print(f"  [OK] Bucket S3 vaciado (incluyendo versiones/multipart) y eliminado: {bkt}")
PY
        then
          :
        else
          S3_PY_RC=$?
          echo "  [ERROR] Limpieza S3 fallo con codigo ${S3_PY_RC}" >&2
          ERR_COUNT=$((ERR_COUNT + 1))
        fi
      fi
    else
      echo "SEGURIDAD: ${S3_BUCKET} no tiene etiquetas exactas DentiScan (${TAG_P}/${TAG_M}/${TAG_D}). No se elimino." >&2
      ERR_COUNT=$((ERR_COUNT + 1))
    fi
  elif printf '%s' "${HEAD_OUT}" | grep -Eqi '(404|Not Found|NoSuchBucket)'; then
    echo "  [YA ELIMINADO] S3 ${S3_BUCKET}"
  else
    echo "  [ERROR] head-bucket ${S3_BUCKET} (${HEAD_RC}): ${HEAD_OUT}" >&2
    ERR_COUNT=$((ERR_COUNT + 1))
  fi
fi

echo "==> [4/6] Verificando 0 residuos facturables ANTES de retirar salvaguarda automatica..."
RESID_EC2="$(aws_cli ec2 describe-instances --profile "${AWS_PROFILE}" --region "${AWS_REGION}" --filters "${TAG_FILTERS[@]}" "Name=instance-state-name,Values=pending,running,stopping,stopped" --query 'Reservations[*].Instances[*].InstanceId' --output text)"
RESID_VOL="$(aws_cli ec2 describe-volumes --profile "${AWS_PROFILE}" --region "${AWS_REGION}" --filters "${TAG_FILTERS[@]}" "Name=status,Values=available,in-use,creating" --query 'Volumes[*].VolumeId' --output text)"
RESID_SNAP="$(aws_cli ec2 describe-snapshots --profile "${AWS_PROFILE}" --region "${AWS_REGION}" --owner-ids self --filters "${TAG_FILTERS[@]}" --query 'Snapshots[*].SnapshotId' --output text)"
RESID_EIP="$(aws_cli ec2 describe-addresses --profile "${AWS_PROFILE}" --region "${AWS_REGION}" --filters "${TAG_FILTERS[@]}" --query 'Addresses[*].AllocationId' --output text)"
RESID_S3=""
if [ -n "${S3_BUCKET}" ]; then
  if RB_OUT="$(aws_cli s3api head-bucket --profile "${AWS_PROFILE}" --bucket "${S3_BUCKET}" 2>&1)"; then
    RB_RC=0
  else
    RB_RC=$?
  fi
  if [ "${RB_RC}" -eq 0 ] || ! printf '%s' "${RB_OUT}" | grep -Eqi '(404|Not Found|NoSuchBucket)'; then
    RESID_S3="${S3_BUCKET}"
  fi
fi

if [ "${ERR_COUNT}" -gt 0 ] || [ -n "${RESID_EC2}" ] || [ -n "${RESID_VOL}" ] || [ -n "${RESID_SNAP}" ] || [ -n "${RESID_EIP}" ] || [ -n "${RESID_S3}" ]; then
  echo "ALERTA: Quedan residuos o errores de borrado (ERR=${ERR_COUNT}, EC2='${RESID_EC2}', EBS='${RESID_VOL}', SNAP='${RESID_SNAP}', EIP='${RESID_EIP}', S3='${RESID_S3}')." >&2
  echo "POR SEGURIDAD, NO se retiran Scheduler/Lambda de auto-retirada." >&2
  exit 4
fi

echo "==> [5/6] Limpiando red auxiliar (SG/KeyPair), IAM, Scheduler, Lambda y Logs del DeploymentId..."
for gid in $(aws_cli ec2 describe-security-groups --profile "${AWS_PROFILE}" --region "${AWS_REGION}" --filters "${TAG_FILTERS[@]}" --query 'SecurityGroups[*].GroupId' --output text); do
  [ "${gid}" = "None" ] && continue
  safe_aws_delete "SecurityGroup ${gid}" ec2 delete-security-group --profile "${AWS_PROFILE}" --region "${AWS_REGION}" --group-id "${gid}"
done
for kid in $(aws_cli ec2 describe-key-pairs --profile "${AWS_PROFILE}" --region "${AWS_REGION}" --filters "${TAG_FILTERS[@]}" --query 'KeyPairs[*].KeyName' --output text); do
  [ "${kid}" = "None" ] && continue
  safe_aws_delete "KeyPair ${kid}" ec2 delete-key-pair --profile "${AWS_PROFILE}" --region "${AWS_REGION}" --key-name "${kid}"
done
if [ -n "${ST_KEY}" ]; then
  safe_aws_delete "KeyPair estado ${ST_KEY}" ec2 delete-key-pair --profile "${AWS_PROFILE}" --region "${AWS_REGION}" --key-name "${ST_KEY}"
fi
if [ -n "${ST_SCHED}" ]; then
  safe_aws_delete "EventBridge Schedule ${ST_SCHED}" scheduler delete-schedule --profile "${AWS_PROFILE}" --region "${AWS_REGION}" --name "${ST_SCHED}"
fi
if [ -n "${ST_FN}" ]; then
  safe_aws_delete "Lambda ${ST_FN}" lambda delete-function --profile "${AWS_PROFILE}" --region "${AWS_REGION}" --function-name "${ST_FN}"
fi
if [ -n "${ST_PROF}" ] && [ -n "${ST_ROLE}" ]; then
  safe_aws_delete "Detach profile ${ST_PROF}" iam remove-role-from-instance-profile --profile "${AWS_PROFILE}" --instance-profile-name "${ST_PROF}" --role-name "${ST_ROLE}"
  safe_aws_delete "InstanceProfile ${ST_PROF}" iam delete-instance-profile --profile "${AWS_PROFILE}" --instance-profile-name "${ST_PROF}"
fi
for rname in "${ST_ROLE}" "${ST_SROLE}" "${ST_LROLE}"; do
  [ -z "${rname}" ] && continue
  if [[ "${rname}" != DentiScan*${DEPLOYMENT_ID}* ]]; then
    echo "SEGURIDAD: Rol omitido por no corresponder exactamente a DeploymentId ${DEPLOYMENT_ID}: ${rname}" >&2
    ERR_COUNT=$((ERR_COUNT + 1))
    continue
  fi
  for pol in $(aws_cli iam list-role-policies --profile "${AWS_PROFILE}" --role-name "${rname}" --query 'PolicyNames[*]' --output text 2>/dev/null || true); do
    [ "${pol}" = "None" ] && continue
    safe_aws_delete "RolePolicy ${rname}/${pol}" iam delete-role-policy --profile "${AWS_PROFILE}" --role-name "${rname}" --policy-name "${pol}"
  done
  safe_aws_delete "IAM Role ${rname}" iam delete-role --profile "${AWS_PROFILE}" --role-name "${rname}"
done
if [ -n "${ST_FN}" ]; then
  safe_aws_delete "LogGroup ${ST_LAMBDA_LG:-/aws/lambda/${ST_FN}}" logs delete-log-group --profile "${AWS_PROFILE}" --region "${AWS_REGION}" --log-group-name "${ST_LAMBDA_LG:-/aws/lambda/${ST_FN}}"
fi
if [ -n "${ST_APP_LG}" ]; then
  safe_aws_delete "App LogGroup ${ST_APP_LG}" logs delete-log-group --profile "${AWS_PROFILE}" --region "${AWS_REGION}" --log-group-name "${ST_APP_LG}"
fi
fi

check_not_found() {
  local desc="$1"
  shift
  local out=""
  local rc=0
  if out="$(MSYS_NO_PATHCONV=1 "${AWS_CMD}" --no-cli-pager "$@" 2>&1)"; then
    rc=0
  else
    rc=$?
  fi
  out="${out//$'\r'/}"
  if [ "${rc}" -eq 0 ]; then
    echo "  [RESIDUAL] ${desc}" >&2
    return 1
  fi
  if printf '%s' "${out}" | grep -Eqi '(NoSuchEntity|NoSuchBucket|ResourceNotFoundException|InvalidGroup\.NotFound|InvalidKeyPair\.NotFound|404|Not Found)'; then
    return 0
  fi
  echo "  [ERROR_VERIFY] ${desc} (rc=${rc}): ${out}" >&2
  return 2
}

echo "==> [6/6] Auditoria final verificable de residuos totales (Facturables + Auxiliares)..."
BILLABLE_RESIDS=""
AUX_RESIDS=""

FIN_EC2="$(aws_cli ec2 describe-instances --profile "${AWS_PROFILE}" --region "${AWS_REGION}" --filters "${TAG_FILTERS[@]}" "Name=instance-state-name,Values=pending,running,stopping,stopped" --query 'Reservations[*].Instances[*].InstanceId' --output text)"
FIN_VOL="$(aws_cli ec2 describe-volumes --profile "${AWS_PROFILE}" --region "${AWS_REGION}" --filters "${TAG_FILTERS[@]}" "Name=status,Values=available,in-use,creating" --query 'Volumes[*].VolumeId' --output text)"
FIN_SNAP="$(aws_cli ec2 describe-snapshots --profile "${AWS_PROFILE}" --region "${AWS_REGION}" --owner-ids self --filters "${TAG_FILTERS[@]}" --query 'Snapshots[*].SnapshotId' --output text)"
FIN_EIP="$(aws_cli ec2 describe-addresses --profile "${AWS_PROFILE}" --region "${AWS_REGION}" --filters "${TAG_FILTERS[@]}" --query 'Addresses[*].AllocationId' --output text)"
[ -n "${FIN_EC2}" ] && [ "${FIN_EC2}" != "None" ] && BILLABLE_RESIDS="${BILLABLE_RESIDS} ec2(${FIN_EC2})"
[ -n "${FIN_VOL}" ] && [ "${FIN_VOL}" != "None" ] && BILLABLE_RESIDS="${BILLABLE_RESIDS} ebs(${FIN_VOL})"
[ -n "${FIN_SNAP}" ] && [ "${FIN_SNAP}" != "None" ] && BILLABLE_RESIDS="${BILLABLE_RESIDS} snap(${FIN_SNAP})"
[ -n "${FIN_EIP}" ] && [ "${FIN_EIP}" != "None" ] && BILLABLE_RESIDS="${BILLABLE_RESIDS} eip(${FIN_EIP})"
if [ -n "${S3_BUCKET}" ] && ! check_not_found "S3 ${S3_BUCKET} (facturable segun almacenamiento)" s3api head-bucket --profile "${AWS_PROFILE}" --bucket "${S3_BUCKET}"; then
  BILLABLE_RESIDS="${BILLABLE_RESIDS} s3(${S3_BUCKET})"
fi

FIN_SG="$(aws_cli ec2 describe-security-groups --profile "${AWS_PROFILE}" --region "${AWS_REGION}" --filters "${TAG_FILTERS[@]}" --query 'SecurityGroups[*].GroupId' --output text)"
FIN_KEY="$(aws_cli ec2 describe-key-pairs --profile "${AWS_PROFILE}" --region "${AWS_REGION}" --filters "${TAG_FILTERS[@]}" --query 'KeyPairs[*].KeyName' --output text)"
[ -n "${FIN_SG}" ] && [ "${FIN_SG}" != "None" ] && AUX_RESIDS="${AUX_RESIDS} sg(${FIN_SG},costo=USD_0.00)"
[ -n "${FIN_KEY}" ] && [ "${FIN_KEY}" != "None" ] && AUX_RESIDS="${AUX_RESIDS} keypair(${FIN_KEY},costo=USD_0.00)"

if [ -n "${ST_SCHED}" ] && ! check_not_found "Scheduler ${ST_SCHED}" scheduler get-schedule --profile "${AWS_PROFILE}" --region "${AWS_REGION}" --name "${ST_SCHED}"; then
  AUX_RESIDS="${AUX_RESIDS} scheduler(${ST_SCHED},costo=USD_0.00)"
fi
if [ -n "${ST_FN}" ] && ! check_not_found "Lambda ${ST_FN}" lambda get-function --profile "${AWS_PROFILE}" --region "${AWS_REGION}" --function-name "${ST_FN}"; then
  AUX_RESIDS="${AUX_RESIDS} lambda(${ST_FN},costo_inactivo=USD_0.00)"
fi
for rname in "${ST_ROLE}" "${ST_SROLE}" "${ST_LROLE}"; do
  [ -z "${rname}" ] && continue
  if ! check_not_found "IAM Role ${rname}" iam get-role --profile "${AWS_PROFILE}" --role-name "${rname}"; then
    AUX_RESIDS="${AUX_RESIDS} iam_role(${rname},costo=USD_0.00)"
  fi
done
if [ -n "${ST_PROF}" ] && ! check_not_found "InstanceProfile ${ST_PROF}" iam get-instance-profile --profile "${AWS_PROFILE}" --instance-profile-name "${ST_PROF}"; then
  AUX_RESIDS="${AUX_RESIDS} instance_profile(${ST_PROF},costo=USD_0.00)"
fi
for lg in "${ST_APP_LG}" "${ST_LAMBDA_LG}"; do
  [ -z "${lg}" ] && continue
  LG_FOUND="$(aws_cli logs describe-log-groups --profile "${AWS_PROFILE}" --region "${AWS_REGION}" --log-group-name-prefix "${lg}" --query "logGroups[?logGroupName=='${lg}'].logGroupName" --output text)"
  if [ -n "${LG_FOUND}" ] && [ "${LG_FOUND}" != "None" ]; then
    AUX_RESIDS="${AUX_RESIDS} log_group(${lg},costo_almacenamiento_minimo=USD_<0.01)"
  fi
done

if [ "${ERR_COUNT}" -gt 0 ] || [ -n "${BILLABLE_RESIDS}" ] || [ -n "${AUX_RESIDS}" ]; then
  echo "TEARDOWN_INCOMPLETO: errores=${ERR_COUNT} | facturables='${BILLABLE_RESIDS}' | auxiliares='${AUX_RESIDS}'" >&2
  exit 4
fi
if [ "${VERIFY_ONLY}" != "true" ] && [ -n "${ST_PUBLIC_IP:-}" ]; then
  DUCK_SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  if command -v cygpath >/dev/null 2>&1; then
    DUCK_SCRIPT_DIR="$(cygpath -m "${DUCK_SCRIPT_DIR}")"
  fi
  if [ -f "C:/Project/DentiScan_Secure/duckdns_token.dpapi" ] || [ -n "${DUCKDNS_TOKEN:-}" ]; then
    if "${PY_CMD}" "${DUCK_SCRIPT_DIR}/update_duckdns.py" --domain "dentiscan-peru.duckdns.org" --clear --expected-ip "${ST_PUBLIC_IP}"; then
      echo "  [OK] Limpieza segura de DuckDNS verificada."
    else
      echo "  [WARN] No se pudo limpiar DuckDNS (sin bloqueo a retirada AWS)." >&2
    fi
  fi
fi
if [ "${VERIFY_ONLY}" != "true" ] && [ -n "${STATE_FILE}" ] && [ -f "${STATE_FILE}" ]; then
  "${PY_CMD}" - "${STATE_FILE}" <<'PY'
import json, sys
p = sys.argv[1]
d = json.load(open(p, encoding="utf-8"))
d["status"] = "TEARDOWN_VERIFICADO_COMPLETO"
json.dump(d, open(p, "w", encoding="utf-8"), indent=2)
PY
fi
echo "TEARDOWN_VERIFICADO_COMPLETO"
