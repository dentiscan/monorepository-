#!/usr/bin/env bash
export MSYS_NO_PATHCONV=1
set -Eeuo pipefail

# ==============================================================================
# DentiScan V13 — Firewall Host IMDSv2 Persistente Pre-Exposicion Docker
# Correcciones V13 (Seccion 2.4):
#  1. Usa puentes fijos (`br-ds-public` 172.28.10.0/24, `br-ds-aws` 172.28.20.0/24)
#     e IPs fijas en docker-compose.cloud.yml, sobreviviendo recreaciones de red.
#  2. Cadena dedicada `DENTISCAN-IMDSV2` enganchada en cabeza de `DOCKER-USER`:
#       - ALLOW unicamente `-i br-ds-aws -s 172.28.20.10/32` (gateway) y
#         `-i br-ds-aws -s 172.28.20.20/32` (professional-service) hacia 169.254.169.254:80
#       - DROP por defecto para Caddy (`172.28.10.10`), ai-cpu, postgres, identity,
#         clinic, subscription y cualquier otro contenedor o puente Docker.
#  3. `--install-persistence` instala script `/usr/local/sbin/dentiscan-apply-imdsv2-firewall.sh`
#     y unidad systemd `dentiscan-imdsv2-firewall.service` tras reinicios y restarts Docker.
#  4. `--start` levanta contenedores ya blindados y ejecuta `verify_imdsv2_and_s3.sh`
#     probando token `PUT /latest/api/token` en autorizados vs prohibidos y acceso S3 real.
# ==============================================================================

if [ "$(id -u)" -ne 0 ]; then
  echo "Ejecutar con sudo en el servidor Linux EC2 autorizado." >&2
  exit 2
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
AWS_DEPLOY_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
COMPOSE_FILE="${COMPOSE_FILE:-${AWS_DEPLOY_DIR}/docker-compose.cloud.yml}"
ENV_FILE="${ENV_FILE:-${AWS_DEPLOY_DIR}/.env.cloud}"

START_STACK=false
INSTALL_PERSISTENCE=false
for arg in "$@"; do
  case "${arg}" in
    --start) START_STACK=true ;;
    --install-persistence) INSTALL_PERSISTENCE=true ;;
    *) echo "Argumento desconocido: ${arg}" >&2; exit 2 ;;
  esac
done

apply_imdsv2_chain() {
  iptables -N DENTISCAN-IMDSV2 2>/dev/null || true
  iptables -F DENTISCAN-IMDSV2
  iptables -A DENTISCAN-IMDSV2 -m conntrack --ctstate ESTABLISHED,RELATED -j RETURN
  iptables -A DENTISCAN-IMDSV2 -i br-ds-aws -s 172.28.20.10/32 -p tcp --dport 80 -j RETURN
  iptables -A DENTISCAN-IMDSV2 -i br-ds-aws -s 172.28.20.20/32 -p tcp --dport 80 -j RETURN
  iptables -A DENTISCAN-IMDSV2 -j DROP

  while iptables -D DOCKER-USER -d 169.254.169.254/32 -j DENTISCAN-IMDSV2 2>/dev/null; do :; done
  iptables -I DOCKER-USER 1 -d 169.254.169.254/32 -j DENTISCAN-IMDSV2
}

if [ "${INSTALL_PERSISTENCE}" = "true" ]; then
  echo "==> Instalando persistencia systemd para firewall IMDSv2 ante reinicios y recreaciones Docker..."
  cat > /usr/local/sbin/dentiscan-apply-imdsv2-firewall.sh <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
iptables -N DENTISCAN-IMDSV2 2>/dev/null || true
iptables -F DENTISCAN-IMDSV2
iptables -A DENTISCAN-IMDSV2 -m conntrack --ctstate ESTABLISHED,RELATED -j RETURN
iptables -A DENTISCAN-IMDSV2 -i br-ds-aws -s 172.28.20.10/32 -p tcp --dport 80 -j RETURN
iptables -A DENTISCAN-IMDSV2 -i br-ds-aws -s 172.28.20.20/32 -p tcp --dport 80 -j RETURN
iptables -A DENTISCAN-IMDSV2 -j DROP
while iptables -D DOCKER-USER -d 169.254.169.254/32 -j DENTISCAN-IMDSV2 2>/dev/null; do :; done
iptables -I DOCKER-USER 1 -d 169.254.169.254/32 -j DENTISCAN-IMDSV2
EOF
  chmod 0755 /usr/local/sbin/dentiscan-apply-imdsv2-firewall.sh

  if [ -f "${AWS_DEPLOY_DIR}/systemd/dentiscan-imdsv2-firewall.service" ]; then
    cp "${AWS_DEPLOY_DIR}/systemd/dentiscan-imdsv2-firewall.service" /etc/systemd/system/dentiscan-imdsv2-firewall.service
    chmod 0644 /etc/systemd/system/dentiscan-imdsv2-firewall.service
    systemctl daemon-reload
    systemctl enable --now dentiscan-imdsv2-firewall.service
  fi
  if command -v netfilter-persistent >/dev/null 2>&1; then
    netfilter-persistent save >/dev/null 2>&1 || true
  fi
fi

echo "==> [1/4] Pre-creando redes Docker aisladas sin arrancar servicios (--no-start)..."
docker compose -f "${COMPOSE_FILE}" --env-file "${ENV_FILE}" up --no-start

docker network inspect dentiscan_cloud_public_net >/dev/null
docker network inspect dentiscan_cloud_aws_egress_net >/dev/null

echo "==> [2/4] Aplicando cadena DENTISCAN-IMDSV2 sobre DOCKER-USER (gateway + professional-service unicamente)..."
apply_imdsv2_chain

echo "==> [3/4] Estado activo de iptables:"
iptables -S DOCKER-USER
iptables -S DENTISCAN-IMDSV2

if [ "${START_STACK}" = "true" ]; then
  echo "==> [4/4] Iniciando contenedores ya blindados y verificando IMDSv2 PUT + S3..."
  docker compose -f "${COMPOSE_FILE}" --env-file "${ENV_FILE}" up -d
  # Reaplicar despues de up -d en caso de recreacion completa de redes
  apply_imdsv2_chain
  bash "${SCRIPT_DIR}/verify_imdsv2_and_s3.sh" "${ENV_FILE}"
  echo "IMDSV2_Y_S3_VERIFICADOS_OK"
else
  echo "REDES_Y_IMDSV2_PROTEGIDOS_ANTES_DE_ARRANQUE: ejecutar con --start para iniciar y verificar."
fi
