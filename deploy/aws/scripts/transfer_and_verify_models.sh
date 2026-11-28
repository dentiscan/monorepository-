#!/usr/bin/env bash
export MSYS_NO_PATHCONV=1
set -euo pipefail

# ==============================================================================
# DentiScan V13 — Transferencia Directa Segura PC -> EC2 de los 5 Checkpoints Oficiales
# Prioridad V13 (Seccion 4):
#  - NO guarda pesos en Git/GitHub y NO crea bucket S3 adicional para modelos.
#  - Verifica los 5 SHA-256 oficiales ANTES de transferir en el PC y DESPUES de
#    recibir en la instancia EC2 sobre SSH limitado a ADMIN_SSH_CIDR (/32).
#  - Admite `--dry-run` local sin conexion SSH.
# ==============================================================================

DRY_RUN=false
EC2_HOST=""
SSH_KEY=""
EC2_USER="${EC2_USER:-ubuntu}"
REMOTE_BASE="${REMOTE_BASE:-/opt/dentiscan}"

while [ "$#" -gt 0 ]; do
  case "$1" in
    --dry-run) DRY_RUN=true; shift ;;
    --host) EC2_HOST="$2"; shift 2 ;;
    --key) SSH_KEY="$2"; shift 2 ;;
    --user) EC2_USER="$2"; shift 2 ;;
    --remote-base) REMOTE_BASE="$2"; shift 2 ;;
    *) echo "Argumento desconocido: $1" >&2; exit 2 ;;
  esac
done

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../../.." && pwd)"
if command -v cygpath >/dev/null 2>&1; then
  REPO_ROOT_PY="$(cygpath -m "${REPO_ROOT}")"
else
  REPO_ROOT_PY="${REPO_ROOT}"
fi
PY_CMD="${PYTHON_BIN:-}"
if [ -z "${PY_CMD}" ]; then
  if [ -x "/c/Project/Proyecto_de_tesis_TP1/backend/ai_service/.venv/Scripts/python.exe" ]; then
    PY_CMD="/c/Project/Proyecto_de_tesis_TP1/backend/ai_service/.venv/Scripts/python.exe"
  elif command -v python3 >/dev/null 2>&1; then
    PY_CMD="$(command -v python3)"
  else
    PY_CMD="$(command -v python)"
  fi
fi

echo "==> [1/3] Verificando integridad SHA-256 local de los 5 checkpoints oficiales antes de transferir..."
CHECKPOINTS_JSON="$("${PY_CMD}" - "${REPO_ROOT_PY}" <<'PY' | tr -d '\r'
import json, sys
from pathlib import Path
root = Path(sys.argv[1])
sys.path.insert(0, str(root / "backend" / "ai_service"))
from provider_registry import OFFICIAL_SPECS, verify_checkpoint_integrity

rows = []
for key, spec in OFFICIAL_SPECS.items():
    res = verify_checkpoint_integrity(spec)
    if not res.get("ok"):
        raise SystemExit(f"BLOQUEADO: Checkpoint {key} fallo verificacion local: {res}")
    rel = Path(spec.checkpoint_path).relative_to(root).as_posix()
    rows.append({"key": key, "rel": rel, "sha256": res["sha256"], "size_bytes": res["size_bytes"]})
print(json.dumps(rows))
PY
)"

echo "  5/5 checkpoints verificados localmente."

if [ "${DRY_RUN}" = "true" ]; then
  echo "DRY_RUN_MODELS_TRANSFER_OK: 5/5 checkpoints listos para scp directo a EC2 sin bucket de modelos."
  echo "${CHECKPOINTS_JSON}"
  exit 0
fi

if [ -z "${EC2_HOST}" ] || [ -z "${SSH_KEY}" ]; then
  echo "BLOQUEADO: Indique --host <PUBLIC_IP> y --key <RUTA_PEM> (o use --dry-run)." >&2
  exit 2
fi

SSH_OPTS=(-i "${SSH_KEY}" -o StrictHostKeyChecking=accept-new -o ConnectTimeout=15)

echo "==> [2/3] Transfiriendo 5 checkpoints oficiales directamente a ${EC2_USER}@${EC2_HOST}:${REMOTE_BASE}..."
TRANSFERRED_COUNT=0
TRANSFERRED_BYTES=0
while IFS='|' read -r -u 3 REL_PATH EXPECTED_SHA EXPECTED_SIZE; do
  [ -z "${REL_PATH}" ] && continue
  LOCAL_FILE="${REPO_ROOT}/${REL_PATH}"
  REMOTE_FILE="${REMOTE_BASE}/${REL_PATH}"
  REMOTE_DIR="$(dirname "${REMOTE_FILE}")"
  ssh -n "${SSH_OPTS[@]}" "${EC2_USER}@${EC2_HOST}" "mkdir -p '${REMOTE_DIR}'"
  scp -q "${SSH_OPTS[@]}" "${LOCAL_FILE}" "${EC2_USER}@${EC2_HOST}:${REMOTE_FILE}" </dev/null

  echo "==> [3/3] Verificando SHA-256 remoto en EC2 para ${REL_PATH}..."
  ssh "${SSH_OPTS[@]}" "${EC2_USER}@${EC2_HOST}" "python3 - '${REMOTE_FILE}' '${EXPECTED_SHA}' '${EXPECTED_SIZE}' <<'RPY'
import hashlib, pathlib, sys
p, exp_sha, exp_size = pathlib.Path(sys.argv[1]), sys.argv[2], int(sys.argv[3])
data_size = p.stat().st_size
h = hashlib.sha256()
with p.open('rb') as fh:
    for ch in iter(lambda: fh.read(1024*1024), b''):
        h.update(ch)
actual_sha = h.hexdigest()
if data_size != exp_size or actual_sha != exp_sha:
    raise SystemExit(f'SHA_MISMATCH_REMOTE:{p}:got={actual_sha}/{data_size}')
print(f'REMOTE_SHA_OK:{p.name}:{actual_sha}:{data_size}')
RPY"
  TRANSFERRED_COUNT=$((TRANSFERRED_COUNT + 1))
  TRANSFERRED_BYTES=$((TRANSFERRED_BYTES + EXPECTED_SIZE))
done 3< <(
  "${PY_CMD}" - "${CHECKPOINTS_JSON}" <<'PY' | tr -d '\r'
import json, sys
for row in json.loads(sys.argv[1]):
    print(f"{row['rel']}|{row['sha256']}|{row['size_bytes']}")
PY
)

if [ "${TRANSFERRED_COUNT}" -ne 5 ] || [ "${TRANSFERRED_BYTES}" -ne 131082464 ]; then
  echo "ERROR CRITICO: Transferencia incompleta (${TRANSFERRED_COUNT}/5 modelos, ${TRANSFERRED_BYTES}/131082464 bytes)." >&2
  exit 3
fi
echo "TRANSFERENCIA_Y_SHA256_5_MODELOS_COMPLETA: ${TRANSFERRED_COUNT}/5 modelos (${TRANSFERRED_BYTES} bytes)"
