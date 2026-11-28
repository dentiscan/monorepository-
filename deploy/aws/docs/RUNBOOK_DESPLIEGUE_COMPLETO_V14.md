# DentiScan V14 — Secuencia Reproducible Completa de Despliegue y Cierre AWS (Tras Aprobación del STOP GATE)

> **Estado actual:** **`BLOCKED_COST_GATE`** (`0` recursos AWS creados; pendiente respuesta AWS Billing Support sobre IGV 18% Perú B2C y confirmación humana expresa).

## Pre-requisitos Obligatorios Antes de Ejecutar
1. Confirmar fecha de vencimiento del crédito (`USD 100.0`, prevista `2027-08-05`) en AWS Console *Billing > Credits* y recibir respuesta del ticket humano en *AWS Billing Support*.
2. Verificar sesión activa `aws login` del perfil `dentiscan` en `us-east-1` (`aws sts get-caller-identity --profile dentiscan`).
3. Confirmar IPv4 pública actual (`/32`) para `ADMIN_SSH_CIDR` y dominio HTTPS (DuckDNS + Let's Encrypt).

## Paso 1 — Presupuestos con Lectura de Verificación (Sin Silenciar Errores)
```bash
CONFIRM_AWS_BUDGETS_SETUP=YES_CREATE_DENTISCAN_V13_BUDGETS \
ALERT_EMAIL="<correo-responsable>" \
bash deploy/aws/billing/setup_budgets_alerts.sh
```

## Paso 2 — Provisión AWS Base + Auto-Retirada Armada ANTES de EC2 (`[5/8]` antes de `[6/8]`)
```bash
CONFIRM_AWS_DEPLOY=YES_AUTHORIZED_WITH_STOP_GATE_CLEARED \
CONFIRM_TAX_AND_BILLING_OK=YES_BILLING_CONFIRMED_ZERO_OUT_OF_POCKET \
ADMIN_SSH_CIDR="<IP_PUBLICA>/32" \
TTL_HOURS=24 \
bash deploy/aws/scripts/deploy_ec2_demo.sh
```
- Crea bucket S3 privado (`SSE-S3 AES256`, HTTPS-only, `PublicAccessBlock` true, triple etiqueta) exclusivamente para archivos de la aplicación (sin crear bucket adicional de modelos).
- Crea rol EC2 mínimo, Security Group, KeyPair.
- Arma **Lambda + EventInvokeConfig (`max-retry-attempts=2`) + Scheduler (`RetryPolicy` entrega + reprogramación acotada + `separate_admin_role_cleanup=True`)** **antes** de `ec2 run-instances`.
- Lanza `m7i-flex.large` (`30 GiB gp3` cifrado, IMDSv2 `HttpTokens=required, HopLimit=2`).

## Paso 3 — Transferencia Segura Allowlist de Código (Sin Pesos ni Secretos)
```bash
python deploy/aws/scripts/package_ec2_bundle.py --out deploy/aws/state/dentiscan_code_bundle.tar.gz
scp -i deploy/aws/state/<KEY>.pem deploy/aws/state/dentiscan_code_bundle.tar.gz ubuntu@<PUBLIC_IP>:/tmp/
ssh -i deploy/aws/state/<KEY>.pem ubuntu@<PUBLIC_IP> "sudo mkdir -p /opt/dentiscan && sudo tar -xzf /tmp/dentiscan_code_bundle.tar.gz -C /opt/dentiscan && sudo chown -R ubuntu:ubuntu /opt/dentiscan && rm -f /tmp/dentiscan_code_bundle.tar.gz"
```

## Paso 4 — Transferencia Directa PC -> EC2 de los 5 Checkpoints Oficiales (`125.01 MiB`)
```bash
bash deploy/aws/scripts/transfer_and_verify_models.sh \
  --host <PUBLIC_IP> \
  --key deploy/aws/state/<KEY>.pem \
  --remote-base /opt/dentiscan
```
- Valida SHA-256 antes de transferir en PC y después de escribir en disco cifrado EC2 (`official_packages/...`).
- Conserva modelos en disco local EC2 para inferencia CPU (`4/5` estándar protegido por defecto + `5-IA` investigación servidor solo para correos/clínicas autorizados; cero cambios a umbrales/modelos/controles clínicos).

## Paso 5 — Configuración `.env.cloud`, Docker + `uv`, Firewall IMDSv2 Persistente e HTTPS
1. En EC2, instalar Docker Engine + Docker Compose plugin y copiar `deploy/aws/.env.cloud.example` -> `deploy/aws/.env.cloud` poblando secretos fuertes desde KeePassXC / generador local (y `S3_BUCKET`, `DENTISCAN_SITE_ADDRESS`, `ACME_EMAIL`, staging Let's Encrypt inicialmente).
2. Ejecutar firewall IMDSv2 + persistencia systemd **antes** de levantar servicios:
```bash
cd /opt/dentiscan
sudo COMPOSE_FILE=deploy/aws/docker-compose.cloud.yml ENV_FILE=deploy/aws/.env.cloud \
  bash deploy/aws/scripts/setup_host_imdsv2_firewall.sh --install-persistence --start
```
- Verifica `PUT /latest/api/token` autorizado y S3 en `gateway` + `professional-service`, y bloqueo `PUT` en `caddy`, `ai-cpu`, `identity`, `clinic`, `subscription`, `postgres` sin imprimir credenciales.

## Paso 6 — Compilación APK Cloud Final (Únicamente con HTTPS Real Operativo)
- Compilar APK apuntando exclusivamente al dominio HTTPS definitivo de EC2 tras verificar salud de Gateway + IA + S3.

## Paso 7 — Cierre Administrativo Final y Auditoría Verificable con Perfil `dentiscan` (V14)
- **Retirada principal autónoma (independiente del PC):** al vencer el TTL, `teardown_lambda.py` elimina todos los recursos facturables (`EC2`, `EBS`, `Snapshots`, `EIP`, `S3`), verifica `0` residuos, elimina `SecurityGroup`, `KeyPair`, `EC2 IAM`, `Scheduler`, `SchedulerRole`, `AppLogGroup`, `LambdaFunction` y `LambdaLogGroup` **sin revocar su propio `LambdaRole`**, y reporta `AUTO_TEARDOWN_BILLABLE_CLEAN_PENDING_ADMIN_CLEANUP` con `DentiScanV13LambdaRole-<ID>` (`USD 0.00/mes`).
- **Cierre administrativo final desde PC (`--profile dentiscan`):**
```bash
# 1. Ejecutar cierre manual o limpieza administrativa final del rol auxiliar y cualquier residual
CONFIRM_AWS_TEARDOWN=YES_DELETE_DENTISCAN_DEMO_ONLY \
bash deploy/aws/scripts/teardown_ec2_demo.sh --deployment-id <DEPLOYMENT_ID>

# 2. Auditoria read-only verificable (facturables + Lambda + Scheduler + Roles + Logs)
bash deploy/aws/scripts/teardown_ec2_demo.sh --deployment-id <DEPLOYMENT_ID> --verify-only
```
- Sólo declara `TEARDOWN_VERIFICADO_COMPLETO` cuando `BILLABLE_RESIDS` y `AUX_RESIDS` están vacíos (`exit 0`). Si queda cualquier auxiliar residual, imprime recurso y costo potencial exacto (`USD 0.00` IAM/SG/Schedule/Lambda inactivo; `< USD 0.01` retención mínima de logs) y retorna código `4`.
