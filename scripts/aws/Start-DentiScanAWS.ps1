# ==============================================================================
# Start-DentiScanAWS.ps1
# Automatizacion completa, idempotente y segura del encendido de DentiScan en AWS
# ==============================================================================

[CmdletBinding()]
param(
    [ValidateSet(1, 2, 4, 6, 12, 24)]
    [int]$Hours = 0,

    [switch]$StatusOnly,
    [switch]$CreditsOnly,
    [switch]$AcceptEconomicRisk,
    [switch]$NonInteractive,
    [switch]$DryRun
)

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
if (-not $scriptDir) { $scriptDir = (Get-Location).Path }
if (-not (Get-Module -Name "DentiScanAWS.Common")) {
    Import-Module (Join-Path $scriptDir "DentiScanAWS.Common.psm1") -Force -DisableNameChecking
}

$paths = Get-DentiScanAWSPaths -RepoRoot (Resolve-DentiScanRepoRoot -HintDir $scriptDir)

function Show-DentiScanStartMenu {
    Clear-Host
    Write-Host "========================================================================" -ForegroundColor Cyan
    Write-Host "             DENTISCAN — ADMINISTRACION CLOUD AWS                       " -ForegroundColor Cyan
    Write-Host "========================================================================" -ForegroundColor Cyan
    Write-Host ""
    Write-Host "  [1] Iniciar durante 1 hora." -ForegroundColor White
    Write-Host "  [2] Iniciar durante 2 horas." -ForegroundColor White
    Write-Host "  [3] Iniciar durante 4 horas." -ForegroundColor White
    Write-Host "  [4] Iniciar durante 6 horas (predeterminado)." -ForegroundColor Green
    Write-Host "  [5] Iniciar durante 12 horas." -ForegroundColor White
    Write-Host "  [6] Iniciar durante 24 horas." -ForegroundColor Yellow
    Write-Host "  [7] Consultar estado actual de AWS." -ForegroundColor Cyan
    Write-Host "  [8] Consultar creditos y costos disponibles." -ForegroundColor Cyan
    Write-Host "  [0] Salir." -ForegroundColor Gray
    Write-Host ""
    $choice = (Read-Host "Seleccione una opcion [0-8, Enter = 4]").Trim()
    if ([string]::IsNullOrWhiteSpace($choice)) { $choice = "4" }
    return $choice
}

if ($StatusOnly) {
    & (Join-Path $scriptDir "Get-DentiScanAWSStatus.ps1") -AllowInteractiveLogin:(-not $NonInteractive)
    exit $LASTEXITCODE
}
if ($CreditsOnly) {
    & (Join-Path $scriptDir "Get-DentiScanAWSStatus.ps1") -CreditsOnly -AllowInteractiveLogin:(-not $NonInteractive)
    exit $LASTEXITCODE
}

if (-not $NonInteractive -and $Hours -eq 0) {
    $choice = Show-DentiScanStartMenu
    switch ($choice) {
        '1' { $Hours = 1 }
        '2' { $Hours = 2 }
        '3' { $Hours = 4 }
        '4' { $Hours = 6 }
        '5' { $Hours = 12 }
        '6' { $Hours = 24 }
        '7' { & (Join-Path $scriptDir "Get-DentiScanAWSStatus.ps1") -AllowInteractiveLogin; return }
        '8' { & (Join-Path $scriptDir "Get-DentiScanAWSStatus.ps1") -CreditsOnly -AllowInteractiveLogin; return }
        '0' { Write-DentiScanAWSLog "Operacion cancelada por el usuario." -Level INFO; return }
        default { Write-DentiScanAWSLog "Opcion invalida ($choice). Cancelado." -Level WARN; return }
    }
} elseif ($Hours -eq 0) {
    $Hours = 6
}

# Bloqueo anti-concurrencia
try {
    Enter-DentiScanAWSLock -LockDir $paths.LockDir -Operation "START_AWS_${Hours}H"
} catch {
    Write-DentiScanAWSLog $_.Exception.Message -Level ERROR
    exit 3
}

try {
    Write-DentiScanAWSLog "=== [1/18] Preflight local (AWS CLI, Git Bash, Python, DPAPI, APK y 5 checkpoints) ===" -Level STEP -LogFile $paths.OpsLogPath
    $pre = Test-DentiScanAWSPreflight -Paths $paths
    foreach ($chk in $pre.Checks) {
        $lvl = if ($chk.Passed) { 'SUCCESS' } else { 'ERROR' }
        Write-DentiScanAWSLog ("  Preflight {0}: {1}" -f $chk.Component, $chk.Detail) -Level $lvl -LogFile $paths.OpsLogPath
    }
    if (-not $pre.Passed) {
        throw "Preflight fallido. Corrija los componentes faltantes antes de continuar."
    }

    Write-DentiScanAWSLog "=== [2/18] Verificando sesion AWS (perfil $($paths.Profile), region $($paths.Region)) ===" -Level STEP -LogFile $paths.OpsLogPath
    $session = Ensure-DentiScanAWSSession -Paths $paths -AllowInteractiveLogin:(-not $NonInteractive)
    if (-not $session.Authenticated) {
        throw "Sesion AWS no autenticada: $($session.Detail)"
    }
    Write-DentiScanAWSLog "Cuenta autorizada: $($session.AccountMasked) | Identidad: $($session.CallerArn)" -Level SUCCESS -LogFile $paths.OpsLogPath

    Write-DentiScanAWSLog "=== [3/18] Consultando despliegues vivos y residuos en AWS ===" -Level STEP -LogFile $paths.OpsLogPath
    $inv = Get-DentiScanAWSLiveInventory -Paths $paths -Session $session
    $httpsNow = Test-DentiScanHTTPSStatus -Domain $paths.CloudDomain
    $econ = Get-DentiScanAWSCreditsAndCosts -Paths $paths -Session $session -PlannedHours $Hours

    $tc = $inv.TotalCounts
    $existingAny = ($tc.EC2 + $tc.EBS + $tc.Snapshots + $tc.ElasticIP + $tc.S3 + $tc.Lambda + $tc.Scheduler + $tc.SecurityGroups + $tc.KeyPairs + $tc.IAMRoles + $tc.LogGroups) -gt 0

    $activeRunningDeps = @($inv.Deployments | Where-Object { $_.Ec2State -in @('running', 'pending', 'stopping', 'stopped') })
    $resumeMode = $false
    $resumeDep = $null

    if ($activeRunningDeps.Count -gt 0) {
        $dep = $activeRunningDeps[0]
        $times = Format-DentiScanTimestamps -CreatedAtUtc $dep.CreatedAtUtc -ExpiresAtUtc $dep.ExpiresAtUtc
        if ($dep.Ec2State -eq 'running' -and $httpsNow.HealthOk -and $httpsNow.TlsValid -and $dep.ScheduleState -eq 'ENABLED') {
            $curAct = Read-DentiScanAWSState -Path $paths.ActiveRecordPath
            if (-not $curAct -or $curAct.deployment_id -ne $dep.DeploymentId -or $curAct.status -ne "ONLINE_VERIFIED") {
                Write-DentiScanAWSStateAtomic -Path $paths.ActiveRecordPath -StateData @{
                    deployment_id     = $dep.DeploymentId
                    account_masked    = $session.AccountMasked
                    region            = $paths.Region
                    instance_id       = $dep.InstanceId
                    public_ip         = $dep.PublicIp
                    s3_bucket         = $dep.S3Bucket
                    schedule_name     = $dep.ScheduleName
                    created_at_utc    = $dep.CreatedAtUtc
                    expires_at_utc    = $dep.ExpiresAtUtc
                    status            = "ONLINE_VERIFIED"
                    state_file        = $dep.StateFile
                    last_verified_utc = (Get-Date).ToUniversalTime().ToString("yyyy-MM-ddTHH:mm:ssZ")
                }
            }
            Write-Host ""
            Write-Host "========================================================================" -ForegroundColor Green
            Write-Host "  DENTISCAN AWS YA ESTA ACTIVO Y SALUDABLE (SIN DUPLICADOS NI CAMBIO DE TTL)" -ForegroundColor Green
            Write-Host "========================================================================" -ForegroundColor Green
            Write-Host "  DeploymentId : $($dep.DeploymentId)"
            Write-Host "  EC2 / IP     : $($dep.InstanceId) [$($dep.Ec2State)] | $($dep.PublicIp)"
            Write-Host "  URL HTTPS    : $($paths.CloudUrl) (TLS valido hasta $($httpsNow.TlsNotAfter))"
            Write-Host "  Inicio UTC   : $($times.CreatedUtc) | Peru: $($times.CreatedPeru)"
            Write-Host "  Auto-Retiro  : $($times.ExpiresUtc) | Peru: $($times.ExpiresPeru) ($($dep.ScheduleState))"
            Write-Host "  Restante     : $($times.Remaining)"
            Write-Host "  Creditos     : USD $($econ.CreditsRemainingStr)"
            Write-Host "  Demo Creds   : $($paths.DemoViewerCmd)"
            Write-Host "  APK V16      : $($paths.ApkV16Path)"
            Write-Host "========================================================================" -ForegroundColor Green
            return
        }

        Write-DentiScanAWSLog "Existe un despliegue parcial o no saludable ($($dep.DeploymentId), EC2=$($dep.Ec2State), HTTPS=$($httpsNow.HealthOk))." -Level WARN -LogFile $paths.OpsLogPath
        $localStateFile = Join-Path $paths.StateDir "deployment_$($dep.DeploymentId).json"
        $pemPath = Join-Path $paths.StateDir "dentiscan-v13-key-$($dep.DeploymentId).pem"
        if (-not $NonInteractive -and $dep.Ec2State -eq 'running' -and (Test-Path $localStateFile) -and (Test-Path $pemPath)) {
            $opt = (Read-Host "Elija [1] Reanudar configuracion de software sobre $($dep.DeploymentId), [2] Ejecutar limpieza con Stop-DentiScanAWS, [0] Cancelar").Trim()
            if ($opt -eq '1') {
                $resumeMode = $true
                $resumeDep = $dep
            } elseif ($opt -eq '2') {
                & (Join-Path $scriptDir "Stop-DentiScanAWS.ps1") -DeploymentId $dep.DeploymentId
                return
            } else {
                Write-DentiScanAWSLog "Operacion cancelada por el usuario." -Level INFO
                return
            }
        } else {
            throw "BLOQUEADO: Despliegue previo activo o incompleto ($($dep.DeploymentId)). Resuelvalo con ARANQUE RAPIDO\aws\APAGAR_DENTISCAN_AWS.cmd antes de iniciar uno nuevo."
        }
    } elseif ($existingAny) {
        Write-DentiScanAWSLog "Se detectaron recursos residuales previos sin EC2 activa (EBS=$($tc.EBS), S3=$($tc.S3), Lambda=$($tc.Lambda), Scheduler=$($tc.Scheduler), IAM=$($tc.IAMRoles), Logs=$($tc.LogGroups))." -Level WARN -LogFile $paths.OpsLogPath
        if ($NonInteractive) {
            throw "BLOQUEADO: Existen residuos AWS previos. Limpie primero con ARANQUE RAPIDO\aws\APAGAR_DENTISCAN_AWS.cmd."
        }
        $cleanAns = (Read-Host "Desea abrir ARANQUE RAPIDO\aws\APAGAR_DENTISCAN_AWS.cmd para retirar los residuos de forma segura antes de desplegar? (S/N)").Trim()
        if ($cleanAns -match '^[sSyY]') {
            & (Join-Path $scriptDir "Stop-DentiScanAWS.ps1")
        }
        return
    }

    Write-DentiScanAWSLog "=== [4/18] Verificacion economica, piso minimo USD 20 y proteccion AWS Budgets ===" -Level STEP -LogFile $paths.OpsLogPath
    Write-Host ""
    Write-Host "  Resumen Economico para despliegue de $Hours hora(s):" -ForegroundColor Yellow
    Write-Host "  - Plan / Creditos Actuales   : $($econ.PlanType)/$($econ.PlanStatus) | USD $($econ.CreditsRemainingStr)"
    Write-Host "  - Consumo bruto estimado     : USD $($econ.EstimatedGrossStr)"
    Write-Host "  - Creditos proyectados cierre: USD $($econ.CreditsAfterEstStr) (minimo obligatorio: USD $($econ.MinRequiredFloorUsd))"
    Write-Host "  - IGV 18% Peru B2C estimado  : USD $($econ.EstimatedIgv18Str) sobre base bruta (los creditos NO cubren IGV y NO existe garantia de desembolso cero)." -ForegroundColor Yellow
    Write-Host "  - Presupuestos activos       : $($econ.Budgets.Count) DentiScan-V12-* + Default-Services-Monitor gratuito"
    Write-Host ""

    if (-not $econ.MeetsMinimumFloor) {
        throw "BLOQUEADO: Creditos insuficientes tras estimacion (USD $($econ.CreditsAfterEstUsd) < USD $($econ.MinRequiredFloorUsd)). Ningun recurso AWS creado."
    }

    if ($DryRun) {
        Write-DentiScanAWSLog "[DRY-RUN] Preflight, sesion, inventario limpio y validacion economica aprobados para ${Hours}h. No se crearon recursos AWS." -Level SUCCESS
        return
    }

    if (-not $resumeMode) {
        if (-not $AcceptEconomicRisk) {
            if ($NonInteractive) {
                throw "BLOQUEADO: Despliegue no interactivo requiere -AcceptEconomicRisk."
            }
            $ecoAns = (Read-Host "Escriba exactamente ACEPTO para confirmar el gasto temporal por $Hours hora(s) y aceptar el posible IGV (cualquier otro texto cancela)").Trim()
            if ($ecoAns -cne 'ACEPTO') {
                Write-DentiScanAWSLog "Despliegue cancelado antes de crear recursos AWS." -Level INFO
                return
            }
        }
    }

    $pyBash = ConvertTo-GitBashPath -WindowsPath $paths.Python
    if (-not $resumeMode) {
        # Reconciliar presupuestos solo si falta alguno; nunca duplicar
        if ($econ.Budgets.Count -lt 5) {
            Write-DentiScanAWSLog "Reconciliando los 5 presupuestos DentiScan-V12-* (setup_budgets_alerts.sh)..." -Level STEP -LogFile $paths.OpsLogPath
            $rcB = Invoke-DentiScanGitBash -GitBashExe $paths.GitBash -WorkingDirectory $paths.RepoRoot -EnvVars @{
                PYTHON_BIN                  = $pyBash
                CONFIRM_AWS_BUDGETS_SETUP   = "YES_CREATE_DENTISCAN_V13_BUDGETS"
                ALERT_EMAIL                 = "ccbrucea@hotmail.com"
            } -CommandString "bash deploy/aws/billing/setup_budgets_alerts.sh"
            if ($rcB -ne 0) { throw "Fallo reconciliacion de AWS Budgets (rc=$rcB)." }
        } else {
            Write-DentiScanAWSLog "Reutilizando $($econ.Budgets.Count) presupuestos DentiScan-V12-* existentes sin duplicados." -Level INFO -LogFile $paths.OpsLogPath
        }

        $deploymentId = "dsv18-" + (Get-Date).ToUniversalTime().ToString("yyyyMMddHHmmss")
        $stateFileWin = Join-Path $paths.StateDir "deployment_${deploymentId}.json"
        $stateFileBash = ConvertTo-GitBashPath -WindowsPath $stateFileWin
        $adminCidr = Get-DentiScanPublicIPv4CIDR

        Write-DentiScanAWSStateAtomic -Path $paths.ActiveRecordPath -StateData @{
            deployment_id     = $deploymentId
            account_masked    = $session.AccountMasked
            region            = $paths.Region
            ttl_hours         = $Hours
            status            = "PRE_PROVISIONING"
            state_file        = $stateFileWin
            created_at_utc    = (Get-Date).ToUniversalTime().ToString("yyyy-MM-ddTHH:mm:ssZ")
            last_verified_utc = (Get-Date).ToUniversalTime().ToString("yyyy-MM-ddTHH:mm:ssZ")
        }

        Write-DentiScanAWSLog "=== [5-6/18] Ejecutando deploy_ec2_demo.sh (Auto-Teardown ${Hours}h ANTES de EC2, CIDR=$adminCidr) ===" -Level STEP -LogFile $paths.OpsLogPath
        $riskStmt = "Autorizo el despliegue temporal de DentiScan durante $Hours horas en AWS y acepto el riesgo economico e IGV ($deploymentId)."
        $rcDep = Invoke-DentiScanGitBash -GitBashExe $paths.GitBash -WorkingDirectory $paths.RepoRoot -EnvVars @{
            PYTHON_BIN                   = $pyBash
            DEPLOYMENT_ID                = $deploymentId
            TTL_HOURS                    = [string]$Hours
            ADMIN_SSH_CIDR               = $adminCidr
            ROLLBACK_ON_FAILURE          = "true"
            CONFIRM_AWS_DEPLOY           = "YES_AUTHORIZED_WITH_STOP_GATE_CLEARED"
            CONFIRM_TAX_AND_BILLING_OK   = "RISK_ACCEPTED_BY_OWNER"
            OWNER_RISK_ACCEPTANCE_STATEMENT = $riskStmt
        } -CommandString "bash deploy/aws/scripts/deploy_ec2_demo.sh"
        if ($rcDep -ne 0) {
            Write-DentiScanAWSStateAtomic -Path $paths.ActiveRecordPath -StateData @{
                deployment_id     = $deploymentId
                account_masked    = $session.AccountMasked
                region            = $paths.Region
                status            = "FAILED_DEPLOY_ROLLED_BACK"
                last_verified_utc = (Get-Date).ToUniversalTime().ToString("yyyy-MM-ddTHH:mm:ssZ")
            }
            throw "deploy_ec2_demo.sh fallo (rc=$rcDep). Se ejecuto rollback acotado."
        }
    } else {
        $deploymentId = $resumeDep.DeploymentId
        $stateFileWin = Join-Path $paths.StateDir "deployment_${deploymentId}.json"
        Write-DentiScanAWSLog "Reanudando provision de software sobre EC2 existente ($deploymentId)..." -Level STEP -LogFile $paths.OpsLogPath
    }

    $depData = Read-DentiScanAWSState -Path $stateFileWin
    if (-not $depData -or -not $depData.public_ip -or -not $depData.instance_id) {
        throw "Estado incompleto tras deploy_ec2_demo.sh: $stateFileWin"
    }

    $publicIp = [string]$depData.public_ip
    $instanceId = [string]$depData.instance_id
    $s3Bucket = [string]$depData.s3_bucket
    $pemWin = Join-Path $paths.StateDir ("{0}.pem" -f $depData.key_name)
    Set-DentiScanPemOwnerAcl -PemPath $pemWin

    Write-DentiScanAWSStateAtomic -Path $paths.ActiveRecordPath -StateData @{
        deployment_id     = $deploymentId
        account_masked    = $session.AccountMasked
        region            = $paths.Region
        instance_id       = $instanceId
        public_ip         = $publicIp
        volume_id         = [string]$depData.volume_id
        s3_bucket         = $s3Bucket
        schedule_name     = [string]$depData.auto_teardown_schedule_name
        created_at_utc    = [string]$depData.created_at_utc
        expires_at_utc    = [string]$depData.expires_at_utc
        status            = "INFRA_READY_CONFIGURING_SOFTWARE"
        state_file        = $stateFileWin
        last_verified_utc = (Get-Date).ToUniversalTime().ToString("yyyy-MM-ddTHH:mm:ssZ")
    }

    try {
        Write-DentiScanAWSLog "=== [7-8/18] Empaquetando codigo permitido, preparando EC2 e instalando Docker ===" -Level STEP -LogFile $paths.OpsLogPath
        $bundlePath = Join-Path $paths.StateDir "dentiscan_code_bundle_active.tar.gz"
        $manifestPath = Join-Path $paths.StateDir "bundle_manifest_${deploymentId}.json"
        & $paths.Python (Join-Path $paths.DeployAwsDir "scripts\package_ec2_bundle.py") --out $bundlePath --json-out $manifestPath | Out-Null
        if ($LASTEXITCODE -ne 0) { throw "package_ec2_bundle.py fallo" }

        Invoke-DentiScanSSHCommand -Paths $paths -HostIp $publicIp -KeyPath $pemWin -ScriptContent @"
set -euo pipefail
sudo mkdir -p /opt/dentiscan
sudo chown -R ubuntu:ubuntu /opt/dentiscan
"@
        $oldEA = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        & $paths.ScpExe -i $pemWin -o StrictHostKeyChecking=no $bundlePath "ubuntu@${publicIp}:/opt/dentiscan/dentiscan_code_bundle.tar.gz"
        $scpRc = $LASTEXITCODE
        $ErrorActionPreference = $oldEA
        if ($scpRc -ne 0) { throw "scp bundle fallo (rc=$scpRc)" }

        Invoke-DentiScanSSHCommand -Paths $paths -HostIp $publicIp -KeyPath $pemWin -ScriptContent @"
set -euo pipefail
cd /opt/dentiscan
tar -xzf dentiscan_code_bundle.tar.gz
rm -f dentiscan_code_bundle.tar.gz
find /opt/dentiscan/deploy/aws/scripts -name '*.sh' -exec chmod +x {} +
mkdir -p /opt/dentiscan/IA/DENTISCAN_AI_HANDOFF_LAPTOP_TO_PC_v1/models/intraoral /opt/dentiscan/IA/DENTISCAN_AI_HANDOFF_LAPTOP_TO_PC_v1/models/panoramic
if ! command -v docker >/dev/null 2>&1 || ! docker compose version >/dev/null 2>&1; then
  export DEBIAN_FRONTEND=noninteractive
  sudo apt-get update -qq
  sudo apt-get install -y -qq ca-certificates curl gnupg lsb-release jq iptables-persistent >/dev/null
  sudo install -m 0755 -d /etc/apt/keyrings
  curl -fsSL https://download.docker.com/linux/ubuntu/gpg | sudo gpg --batch --yes --dearmor -o /etc/apt/keyrings/docker.gpg
  sudo chmod a+r /etc/apt/keyrings/docker.gpg
  . /etc/os-release
  echo "deb [arch=`$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] https://download.docker.com/linux/ubuntu `${VERSION_CODENAME} stable" | sudo tee /etc/apt/sources.list.d/docker.list >/dev/null
  sudo apt-get update -qq
  sudo apt-get install -y -qq docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin >/dev/null
  sudo systemctl enable --now docker
  sudo usermod -aG docker ubuntu
fi
"@

        Write-DentiScanAWSLog "=== [9/18] Transfiriendo y verificando por SHA-256 los 5 checkpoints oficiales ===" -Level STEP -LogFile $paths.OpsLogPath
        $pemBash = ConvertTo-GitBashPath -WindowsPath $pemWin
        $rcMod = Invoke-DentiScanGitBash -GitBashExe $paths.GitBash -WorkingDirectory $paths.RepoRoot -EnvVars @{ PYTHON_BIN = $pyBash } -CommandString "bash deploy/aws/scripts/transfer_and_verify_models.sh --host $publicIp --key '$pemBash'"
        if ($rcMod -ne 0) { throw "transfer_and_verify_models.sh fallo (rc=$rcMod)" }

        $intraDir = Join-Path $paths.RepoRoot "IA\DENTISCAN_AI_HANDOFF_LAPTOP_TO_PC_v1\models\intraoral"
        if (Test-Path $intraDir) {
            $oldEA = $ErrorActionPreference
            $ErrorActionPreference = 'Continue'
            & $paths.ScpExe -i $pemWin -o StrictHostKeyChecking=no -r "$intraDir\*" "ubuntu@${publicIp}:/opt/dentiscan/IA/DENTISCAN_AI_HANDOFF_LAPTOP_TO_PC_v1/models/intraoral/"
            $intraRc = $LASTEXITCODE
            $ErrorActionPreference = $oldEA
            if ($intraRc -ne 0) { Write-DentiScanAWSLog "Aviso: transferencia intraoral devolvio rc=$intraRc" -Level WARN -LogFile $paths.OpsLogPath }
        }

        Write-DentiScanAWSLog "=== [10/18] Configurando secretos DPAPI (.env.cloud chmod 600 via SSH stdin) ===" -Level STEP -LogFile $paths.OpsLogPath
        $seedPy = Join-Path $paths.ScriptsAwsDir "Invoke-DentiScanCloudSeed.py"
        & $paths.Python $seedPy --mode push-env --deployment-id $deploymentId --s3-bucket $s3Bucket --host $publicIp --key $pemWin --rotate-infra
        if ($LASTEXITCODE -ne 0) { throw "Fallo provisioning seguro de .env.cloud" }

        Write-DentiScanAWSLog "=== [14/18] Actualizando DuckDNS ($($paths.CloudDomain) -> $publicIp) antes del desafio TLS ===" -Level STEP -LogFile $paths.OpsLogPath
        & $paths.Python (Join-Path $paths.DeployAwsDir "scripts\update_duckdns.py") --domain $paths.CloudDomain --ip $publicIp --wait-dns
        if ($LASTEXITCODE -ne 0) { throw "Fallo actualizacion DuckDNS" }

        Write-DentiScanAWSLog "=== [11-12/18] Build Docker + Firewall IMDSv2 + PostgreSQL Alembic + 8 contenedores + S3 verify ===" -Level STEP -LogFile $paths.OpsLogPath
        Invoke-DentiScanSSHCommand -Paths $paths -HostIp $publicIp -KeyPath $pemWin -ScriptContent @'
set -euo pipefail
cd /opt/dentiscan
docker compose -f deploy/aws/docker-compose.cloud.yml --env-file deploy/aws/.env.cloud build
sudo bash deploy/aws/scripts/setup_host_imdsv2_firewall.sh --install-persistence
bash deploy/aws/scripts/init_cloud_db.sh
sudo bash deploy/aws/scripts/setup_host_imdsv2_firewall.sh --install-persistence --start
for i in $(seq 1 40); do
  healthy_cnt="$(docker ps --filter 'name=dentiscan-cloud-' --format '{{.Names}}|{{.Status}}' | grep -c '(healthy)' || true)"
  total_cnt="$(docker ps --filter 'name=dentiscan-cloud-' --format '{{.Names}}' | wc -l | tr -d ' ')"
  if [ "$total_cnt" -ge 8 ] && [ "$healthy_cnt" -ge 8 ]; then
    break
  fi
  sleep 5
done
test "$(docker ps --filter 'name=dentiscan-cloud-' --format '{{.Names}}|{{.Status}}' | grep -c '(healthy)')" -ge 8
'@

        Write-DentiScanAWSLog "=== [13,15-17/18] TLS Let's Encrypt, bloqueo 5-IA, siembra sintetica y verificacion inferencia/S3/403 ===" -Level STEP -LogFile $paths.OpsLogPath
        $seedOut = & $paths.Python $seedPy --mode seed-and-verify --host $publicIp --key $pemWin
        if ($LASTEXITCODE -ne 0) { throw "seed-and-verify E2E fallo (rc=$LASTEXITCODE)" }
        $seedObj = ($seedOut -join "`n") | ConvertFrom-Json
        if (-not $seedObj.online_verified) { throw "Verificacion integral E2E no alcanzo online_verified=true." }
    } catch {
        Write-DentiScanAWSLog "ERROR durante configuracion/verificacion EC2: $($_.Exception.Message)" -Level ERROR -LogFile $paths.OpsLogPath
        Write-DentiScanAWSStateAtomic -Path $paths.ActiveRecordPath -StateData @{
            deployment_id     = $deploymentId
            account_masked    = $session.AccountMasked
            region            = $paths.Region
            instance_id       = $instanceId
            public_ip         = $publicIp
            s3_bucket         = $s3Bucket
            schedule_name     = [string]$depData.auto_teardown_schedule_name
            created_at_utc    = [string]$depData.created_at_utc
            expires_at_utc    = [string]$depData.expires_at_utc
            status            = "FAILED_SOFTWARE_OR_VERIFY"
            state_file        = $stateFileWin
            last_verified_utc = (Get-Date).ToUniversalTime().ToString("yyyy-MM-ddTHH:mm:ssZ")
        }
        $rbAns = if ($NonInteractive) { "S" } else { (Read-Host "¿Desea ejecutar rollback inmediato en AWS para eliminar EC2/S3 y evitar gastos? (S/N)").Trim() }
        if ($rbAns -match '^[sSyY]') {
            $stateBash = ConvertTo-GitBashPath -WindowsPath $stateFileWin
            Invoke-DentiScanGitBash -GitBashExe $paths.GitBash -WorkingDirectory $paths.RepoRoot -EnvVars @{
                PYTHON_BIN            = $pyBash
                CONFIRM_AWS_TEARDOWN  = "YES_DELETE_DENTISCAN_DEMO_ONLY"
            } -CommandString "bash deploy/aws/scripts/teardown_ec2_demo.sh --state-file '$stateBash' --deployment-id '$deploymentId' --bucket '$s3Bucket'" | Out-Null
        }
        throw
    }

    # Verificacion final antes de declarar ONLINE
    $finalHttps = Test-DentiScanHTTPSStatus -Domain $paths.CloudDomain
    $finalEcon = Get-DentiScanAWSCreditsAndCosts -Paths $paths -Session $session -PlannedHours $Hours
    if (-not ($finalHttps.HealthOk -and $finalHttps.TlsValid)) {
        throw "Fallo chequeo final HTTPS/TLS previo a declarar ONLINE."
    }

    Write-DentiScanAWSStateAtomic -Path $paths.ActiveRecordPath -StateData @{
        deployment_id     = $deploymentId
        account_masked    = $session.AccountMasked
        region            = $paths.Region
        instance_id       = $instanceId
        public_ip         = $publicIp
        volume_id         = [string]$depData.volume_id
        s3_bucket         = $s3Bucket
        schedule_name     = [string]$depData.auto_teardown_schedule_name
        created_at_utc    = [string]$depData.created_at_utc
        expires_at_utc    = [string]$depData.expires_at_utc
        status            = "ONLINE_VERIFIED"
        state_file        = $stateFileWin
        last_verified_utc = (Get-Date).ToUniversalTime().ToString("yyyy-MM-ddTHH:mm:ssZ")
    }

    $tsFmt = Format-DentiScanTimestamps -CreatedAtUtc $depData.created_at_utc -ExpiresAtUtc $depData.expires_at_utc
    Write-Host ""
    Write-Host "========================================================================" -ForegroundColor Green
    Write-Host "                         DENTISCAN AWS — ONLINE                         " -ForegroundColor Green
    Write-Host "========================================================================" -ForegroundColor Green
    Write-Host "  DeploymentId            : $deploymentId"
    Write-Host "  Estado EC2              : running ($instanceId | m7i-flex.large)"
    Write-Host "  IP publica              : $publicIp"
    Write-Host "  URL HTTPS               : $($paths.CloudUrl)"
    Write-Host "  Certificado HTTPS valido: SI ($($finalHttps.TlsProtocol) | $($finalHttps.TlsIssuer) | Expira: $($finalHttps.TlsNotAfter))"
    Write-Host "  Contenedores saludables : 8/8"
    Write-Host "  Checkpoints verificados : 5/5 (131,082,464 B)"
    Write-Host "  PostgreSQL operativo    : SI (Alembic actualizado)"
    Write-Host "  Amazon S3 operativo     : SI ($s3Bucket)"
    Write-Host "  Pruebas de inferencia   : 4/5 Clinica OK | 5-IA Research OK | Aislamiento 403 OK"
    Write-Host "  Creditos disponibles    : USD $($finalEcon.CreditsRemainingStr)"
    Write-Host "  Consumo estimado (${Hours}h)  : USD $($finalEcon.EstimatedGrossStr) bruto (+ posible IGV 18%: USD $($finalEcon.EstimatedIgv18Str))"
    Write-Host "  Fecha/hora de inicio    : $($tsFmt.CreatedUtc)  |  $($tsFmt.CreatedPeru)"
    Write-Host "  Retirada automatica     : $($tsFmt.ExpiresUtc)  |  $($tsFmt.ExpiresPeru)"
    Write-Host "  Tiempo restante         : $($tsFmt.Remaining)"
    Write-Host "  Credenciales demo       : $($paths.DemoViewerCmd) (cifradas DPAPI, cero texto plano)"
    Write-Host "  APK compatible          : $($paths.ApkV16Path)"
    Write-Host "========================================================================" -ForegroundColor Green
    Write-Host "Nota: Al cerrar esta ventana, DentiScan seguira activo en AWS hasta su" -ForegroundColor Cyan
    Write-Host "retirada automatica ($($tsFmt.ExpiresPeru)) o ejecucion de ARANQUE RAPIDO\aws\APAGAR_DENTISCAN_AWS.cmd." -ForegroundColor Cyan
    Write-Host ""
} finally {
    Exit-DentiScanAWSLock -LockDir $paths.LockDir
}
