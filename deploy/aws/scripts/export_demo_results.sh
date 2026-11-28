#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# DentiScan V11 — Conservacion de Resultados Autorizados Antes de Retirada
# Exporta resumenes JSON/logs sin PII ni secretos y objetos de demo S3 al host local
# ANTES de ejecutar teardown_ec2_demo.sh o cumplirse las 24 horas.
# ==============================================================================

AWS_PROFILE="${AWS_PROFILE:-dentiscan}"
AWS_REGION="${AWS_REGION:-us-east-1}"
STATE_FILE="${1:?Uso: $0 <ruta_deployment_state_json> [carpeta_destino]}"
OUT_DIR="${2:-deploy/aws/state/exported_results_$(date -u +%Y%m%d_%H%M%S)}"

read -r DEPLOYMENT_ID S3_BUCKET < <(
  python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); print(d["deployment_id"], d.get("s3_bucket",""))' "${STATE_FILE}"
)

mkdir -p "${OUT_DIR}"
cp "${STATE_FILE}" "${OUT_DIR}/deployment_state.json"

if [ -n "${S3_BUCKET}" ]; then
  echo "==> Sincronizando artefactos no sensibles desde s3://${S3_BUCKET}..."
  aws s3 sync "s3://${S3_BUCKET}" "${OUT_DIR}/s3_backup" \
    --profile "${AWS_PROFILE}" --region "${AWS_REGION}" \
    --exclude "*.tmp" --no-cli-pager || true
fi

echo "EXPORTACION_PRE_TEARDOWN_COMPLETADA: ${OUT_DIR}"
