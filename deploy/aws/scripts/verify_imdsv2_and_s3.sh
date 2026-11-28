#!/usr/bin/env bash
export MSYS_NO_PATHCONV=1
set -euo pipefail

# ==============================================================================
# DentiScan V13 — Verificador Matrix Completo IMDSv2 (PUT Token) + S3 en Contenedores
# ==============================================================================

ENV_FILE="${1:-deploy/aws/.env.cloud}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROBE_PY="${SCRIPT_DIR}/verify_imdsv2_probe.py"

S3_BUCKET_VAL=""
AWS_REGION_VAL="us-east-1"
if [ -f "${ENV_FILE}" ]; then
  S3_BUCKET_VAL="$(grep -E '^S3_BUCKET=' "${ENV_FILE}" | head -n1 | cut -d= -f2- | tr -d '\r' || true)"
  AWS_REGION_VAL="$(grep -E '^AWS_REGION=' "${ENV_FILE}" | head -n1 | cut -d= -f2- | tr -d '\r' || true)"
  AWS_REGION_VAL="${AWS_REGION_VAL:-us-east-1}"
fi

echo "==> [1/2] Verificando IMDSv2 PUT token + acceso S3 con credenciales temporales en contenedores AUTORIZADOS..."
for cname in dentiscan-cloud-gateway dentiscan-cloud-professional; do
  docker cp "${PROBE_PY}" "${cname}:/tmp/verify_imdsv2_probe.py"
  docker exec "${cname}" python /tmp/verify_imdsv2_probe.py \
    --mode allow \
    --s3-bucket "${S3_BUCKET_VAL}" \
    --aws-region "${AWS_REGION_VAL}"
  docker exec "${cname}" rm -f /tmp/verify_imdsv2_probe.py >/dev/null 2>&1 || true
done

echo "==> [2/2] Verificando bloqueo real IMDSv2 PUT /latest/api/token en contenedores PROHIBIDOS..."
for cname in \
  dentiscan-cloud-caddy \
  dentiscan-cloud-ai-cpu \
  dentiscan-cloud-identity \
  dentiscan-cloud-clinic \
  dentiscan-cloud-subscription \
  dentiscan-cloud-postgres; do
  if docker exec "${cname}" python --version >/dev/null 2>&1; then
    docker cp "${PROBE_PY}" "${cname}:/tmp/verify_imdsv2_probe.py"
    docker exec "${cname}" python /tmp/verify_imdsv2_probe.py --mode deny
    docker exec "${cname}" rm -f /tmp/verify_imdsv2_probe.py >/dev/null 2>&1 || true
  else
    # Caddy / Postgres (Alpine sin Python): probar PUT real mediante wget/curl o nc con timeout 2s
    if docker exec "${cname}" sh -c 'wget -q --method=PUT --header="X-aws-ec2-metadata-token-ttl-seconds: 60" -T 2 -O /dev/null http://169.254.169.254/latest/api/token 2>/dev/null || nc -z -w 2 169.254.169.254 80 2>/dev/null'; then
      echo "FALLA CRITICA: ${cname} alcanzo IMDSv2 PUT 169.254.169.254:80." >&2
      exit 3
    fi
    echo "{\"container\":\"${cname}\",\"mode\":\"deny\",\"imdsv2_put_blocked\":true,\"credentials_exposed\":false}"
  fi
done
