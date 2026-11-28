# ==============================================================================
# Stop-DentiScanAWS.ps1
# Retirada segura, auditada y verificada de infraestructura temporal AWS
# Detecta dinamicamente cualquier despliegue/residuo sin IDs fijos.
# ==============================================================================

[CmdletBinding()]
param(
    [string]$DeploymentId,
    [switch]$StatusOnly,
    [switch]$CheckResidualsOnly,
    [switch]$RetireExtraBudgets,
    [switch]$Force,
    [switch]$NonInteractive,
    [switch]$DryRun
)

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
if (-not $scriptDir) { $scriptDir = (Get-Location).Path }
if (-not (Get-Module -Name "DentiScanAWS.Common")) {
    Import-Module (Join-Path $scriptDir "DentiScanAWS.Common.psm1") -Force -DisableNameChecking
}

$paths = Get-DentiScanAWSPaths -RepoRoot (Resolve-DentiScanRepoRoot -HintDir $scriptDir)

function Show-DentiScanStopMenu {
    Clear-Host
    Write-Host "========================================================================" -ForegroundColor Cyan
    Write-Host "               DENTISCAN — RETIRADA SEGURA AWS                          " -ForegroundColor Cyan
    Write-Host "========================================================================" -ForegroundColor Cyan
    Write-Host ""
    Write-Host "  [1] Apagar y eliminar infraestructura temporal." -ForegroundColor Red
    Write-Host "  [2] Consultar estado actual." -ForegroundColor Cyan
    Write-Host "  [3] Verificar residuos de despliegues anteriores." -ForegroundColor Yellow
    Write-Host "  [0] Salir." -ForegroundColor Gray
    Write-Host ""
    return (Read-Host "Seleccione una opcion [0-3]").Trim()
}

if ($StatusOnly) {
    & (Join-Path $scriptDir "Get-DentiScanAWSStatus.ps1") -AllowInteractiveLogin:(-not $NonInteractive)
    exit $LASTEXITCODE
}
if ($CheckResidualsOnly) {
    & (Join-Path $scriptDir "Get-DentiScanAWSStatus.ps1") -CheckResiduals -AllowInteractiveLogin:(-not $NonInteractive)
    exit $LASTEXITCODE
}

if (-not $NonInteractive -and -not $DeploymentId -and -not $Force) {
    $opt = Show-DentiScanStopMenu
    switch ($opt) {
        '1' { }
        '2' { & (Join-Path $scriptDir "Get-DentiScanAWSStatus.ps1") -AllowInteractiveLogin; return }
        '3' { & (Join-Path $scriptDir "Get-DentiScanAWSStatus.ps1") -CheckResiduals -AllowInteractiveLogin; return }
        '0' { Write-DentiScanAWSLog "Operacion cancelada." -Level INFO; return }
        default { Write-DentiScanAWSLog "Opcion invalida ($opt). Cancelado." -Level WARN; return }
    }
}

try {
    Enter-DentiScanAWSLock -LockDir $paths.LockDir -Operation "STOP_AWS" -DeploymentId $DeploymentId
} catch {
    Write-DentiScanAWSLog $_.Exception.Message -Level ERROR
    exit 3
}

try {
    if (-not $paths.GitBash) { throw "BLOQUEADO: Git Bash requerido para ejecutar teardown_ec2_demo.sh (no usar WSL)." }
    if (-not $paths.PythonHasBotoCrt) { throw "BLOQUEADO: Se requiere Python con boto3[crt] ($($paths.Python)) para vaciar S3 y credenciales aws login." }

    $session = Ensure-DentiScanAWSSession -Paths $paths -AllowInteractiveLogin:(-not $NonInteractive)
    if (-not $session.Authenticated) {
        throw "Sesion AWS no autenticada: $($session.Detail)"
    }

    $inv = Get-DentiScanAWSLiveInventory -Paths $paths -Session $session
    $deps = @($inv.Deployments)

    if ($DeploymentId) {
        $matched = @($deps | Where-Object { $_.DeploymentId -eq $DeploymentId })
        if ($matched.Count -eq 0) {
            # Tambien intentar con archivo de estado local si existe
            $candState = Join-Path $paths.StateDir "deployment_${DeploymentId}.json"
            if (Test-Path $candState) {
                $dObj = Read-DentiScanAWSState -Path $candState
                $matched = @([PSCustomObject]@{
                    DeploymentId = $DeploymentId; StateFile = $candState; LocalData = $dObj
                    InstanceId = $dObj.instance_id; Ec2State = "unknown"; PublicIp = $dObj.public_ip
                    S3Bucket = $dObj.s3_bucket; ScheduleName = $dObj.auto_teardown_schedule_name
                    ExpiresAtUtc = $dObj.expires_at_utc; CreatedAtUtc = $dObj.created_at_utc
                })
            }
        }
        $deps = $matched
    }

    if ($deps.Count -eq 0) {
        $tc0 = $inv.TotalCounts
        $zeroAll = ($tc0.EC2 + $tc0.EBS + $tc0.Snapshots + $tc0.ElasticIP + $tc0.S3 + $tc0.Lambda + $tc0.Scheduler + $tc0.SecurityGroups + $tc0.KeyPairs + $tc0.IAMRoles + $tc0.LogGroups) -eq 0
        Write-Host ""
        Write-Host "========================================================================" -ForegroundColor Green
        Write-Host "                        DENTISCAN AWS — OFFLINE                         " -ForegroundColor Green
        Write-Host "========================================================================" -ForegroundColor Green
        Write-Host "  EC2                         : $($tc0.EC2)"
        Write-Host "  EBS                         : $($tc0.EBS)"
        Write-Host "  Snapshots                   : $($tc0.Snapshots)"
        Write-Host "  Elastic IP                  : $($tc0.ElasticIP)"
        Write-Host "  S3 temporal                 : $($tc0.S3)"
        Write-Host "  Lambda temporal             : $($tc0.Lambda)"
        Write-Host "  Scheduler temporal          : $($tc0.Scheduler)"
        Write-Host "  Security Groups temporales  : $($tc0.SecurityGroups)"
        Write-Host "  KeyPairs temporales         : $($tc0.KeyPairs)"
        Write-Host "  Roles IAM temporales        : $($tc0.IAMRoles)"
        Write-Host "  CloudWatch LogGroups temp.  : $($tc0.LogGroups)"
        if ($zeroAll) {
            Write-Host "`n  Dictamenes:" -ForegroundColor Cyan
            Write-Host "   - BACKEND_CLOUD_OFFLINE"
            Write-Host "   - AWS_DEPLOYMENT_BILLABLE_RESOURCES_ZERO"
            Write-Host "   - TEARDOWN_VERIFICADO_COMPLETO"
            Write-Host "   - LOCAL_PROJECT_PRESERVED | APK_PRESERVED | GITHUB_PRESERVED"
        }
        Write-Host "`n  Nota: No se declara costo historico cero; AWS Billing puede actualizar cargos posteriormente." -ForegroundColor Yellow
        Write-Host "========================================================================" -ForegroundColor Green
        return
    }

    $target = $deps[0]
    if ($deps.Count -gt 1) {
        if ($NonInteractive) {
            throw "AMBIGUEDAD: Se detectaron $($deps.Count) despliegues ($($deps.DeploymentId -join ', ')). Especifique -DeploymentId."
        }
        Write-Host "`nSe detectaron multiples despliegues/residuos DentiScan en AWS:" -ForegroundColor Yellow
        for ($i = 0; $i -lt $deps.Count; $i++) {
            $item = $deps[$i]
            Write-Host ("  [{0}] {1} | EC2={2} ({3}) | S3={4} | Expira={5}" -f ($i + 1), $item.DeploymentId, $item.InstanceId, $item.Ec2State, $item.S3Bucket, $item.ExpiresAtUtc)
        }
        $selRaw = (Read-Host "Seleccione el numero del despliegue a retirar [1-$($deps.Count)]").Trim()
        $selIdx = 0
        if (-not [int]::TryParse($selRaw, [ref]$selIdx) -or $selIdx -lt 1 -or $selIdx -gt $deps.Count) {
            throw "Seleccion invalida ($selRaw). Operacion cancelada."
        }
        $target = $deps[$selIdx - 1]
    }

    $targetId = [string]$target.DeploymentId
    $targetBucket = [string]$target.S3Bucket
    $targetStateFile = [string]$target.StateFile
    $targetPublicIp = [string]$target.PublicIp
    $times = Format-DentiScanTimestamps -CreatedAtUtc $target.CreatedAtUtc -ExpiresAtUtc $target.ExpiresAtUtc

    Write-Host ""
    Write-Host "========================================================================" -ForegroundColor Red
    Write-Host "  CONFIRMACION DE RETIRADA TEMPORAL AWS: $targetId" -ForegroundColor Red
    Write-Host "========================================================================" -ForegroundColor Red
    Write-Host "  Cuenta / Region : $($session.AccountMasked) / $($paths.Region)"
    Write-Host "  EC2 / IP        : $($target.InstanceId) [$($target.Ec2State)] | $targetPublicIp"
    Write-Host "  S3 temporal     : $targetBucket (objetos, versiones y cargas incompletas)"
    Write-Host "  Auto-Retirada   : $($target.ScheduleName) (expiraba: $($times.ExpiresPeru))"
    Write-Host "  ADVERTENCIA     : Los datos creados exclusivamente en este entorno cloud temporal SE PERDERAN." -ForegroundColor Yellow
    Write-Host "  CONSERVA        : Proyecto local, BD local, 5 modelos, APK V16, Keystore, KeePassXC, GitHub y V1-V17." -ForegroundColor Green
    Write-Host "========================================================================" -ForegroundColor Red

    if ($DryRun) {
        Write-DentiScanAWSLog "[DRY-RUN] Se retiraria exclusivamente $targetId (bucket=$targetBucket). Ningun recurso eliminado." -Level SUCCESS
        return
    }

    if (-not $Force) {
        if ($NonInteractive) { throw "BLOQUEADO: Retirada no interactiva requiere -Force." }
        $ack = (Read-Host "Escriba exactamente APAGAR-AWS para ejecutar la retirada completa (cualquier otro texto cancela)").Trim()
        if ($ack -cne 'APAGAR-AWS') {
            Write-DentiScanAWSLog "Retirada cancelada por el usuario. La infraestructura permanece activa." -Level INFO
            return
        }
    }

    $pyBash = ConvertTo-GitBashPath -WindowsPath $paths.Python
    $argsList = @("--deployment-id", $targetId)
    if ($targetStateFile -and (Test-Path $targetStateFile)) {
        $stBash = ConvertTo-GitBashPath -WindowsPath $targetStateFile
        $argsList += @("--state-file", "'$stBash'")
    }
    if ($targetBucket) {
        $argsList += @("--bucket", $targetBucket)
    }

    Write-DentiScanAWSLog "Ejecutando teardown_ec2_demo.sh para $targetId..." -Level STEP -LogFile $paths.OpsLogPath
    $cmdTeardown = "bash deploy/aws/scripts/teardown_ec2_demo.sh " + ($argsList -join " ")
    $rcTd = Invoke-DentiScanGitBash -GitBashExe $paths.GitBash -WorkingDirectory $paths.RepoRoot -EnvVars @{
        PYTHON_BIN           = $pyBash
        CONFIRM_AWS_TEARDOWN = "YES_DELETE_DENTISCAN_DEMO_ONLY"
    } -CommandString $cmdTeardown

    # Verificar que DuckDNS no siga apuntando a la IP retirada (solo limpiar si apunta a esa IP)
    $httpsCheck = Test-DentiScanHTTPSStatus -Domain $paths.CloudDomain
    if ($targetPublicIp -and ($httpsCheck.ResolvedIps -contains $targetPublicIp)) {
        Write-DentiScanAWSLog "Limpiando registro DuckDNS que aun apuntaba a IP retirada ($targetPublicIp)..." -Level STEP -LogFile $paths.OpsLogPath
        & $paths.Python (Join-Path $paths.DeployAwsDir "scripts\update_duckdns.py") --domain $paths.CloudDomain --clear --expected-ip $targetPublicIp | Out-Null
    }

    Write-DentiScanAWSLog "Ejecutando verificacion final obligatoria (--verify-only)..." -Level STEP -LogFile $paths.OpsLogPath
    $cmdVerify = "bash deploy/aws/scripts/teardown_ec2_demo.sh --verify-only " + ($argsList -join " ")
    $rcVer = Invoke-DentiScanGitBash -GitBashExe $paths.GitBash -WorkingDirectory $paths.RepoRoot -EnvVars @{
        PYTHON_BIN = $pyBash
    } -CommandString $cmdVerify

    # Revision transparente de presupuestos (conservar Default-Services-Monitor gratuito; permitir retirar extra solo bajo solicitud/confirmacion)
    $econPost = Get-DentiScanAWSCreditsAndCosts -Paths $paths -Session $session -PlannedHours 6
    $retiredBudgetsCount = 0
    if ($econPost.Budgets.Count -gt 0 -and -not $DryRun) {
        $doRetire = [bool]$RetireExtraBudgets
        if (-not $doRetire -and -not $NonInteractive) {
            Write-Host "`nPresupuestos DentiScan activos ($($econPost.Budgets.Count)): Default-Services-Monitor permanece intacto." -ForegroundColor Cyan
            $bAns = (Read-Host "Elija [K] Conservar presupuestos DentiScan-V12-* para futuros despliegues (recomendado) o [R] Retirar presupuestos DentiScan-* (K/R, Enter=K)").Trim()
            if ($bAns -match '^[rR]$') { $doRetire = $true }
        }
        if ($doRetire) {
            foreach ($b in $econPost.Budgets) {
                if ($b.Name -like "DentiScan-*" -and $b.Name -ne "Default-Services-Monitor") {
                    $delB = Invoke-DentiScanAWSCli -AwsExe $paths.AwsCli -Arguments @(
                        "budgets", "delete-budget", "--profile", $paths.Profile, "--account-id", $session.AccountId, "--budget-name", $b.Name
                    ) -AllowFailure
                    if ($delB.Success) { $retiredBudgetsCount++ }
                }
            }
            if ($retiredBudgetsCount -gt 0) {
                $econPost = Get-DentiScanAWSCreditsAndCosts -Paths $paths -Session $session -PlannedHours 6
            }
        }
    }
    $postInv = Get-DentiScanAWSLiveInventory -Paths $paths -Session $session
    $postTarget = @($postInv.Deployments | Where-Object { $_.DeploymentId -eq $targetId })
    $c = if ($postTarget.Count -gt 0) { $postTarget[0].Counts } else {
        [PSCustomObject]@{ EC2 = 0; EBS = 0; Snapshots = 0; ElasticIP = 0; S3 = 0; Lambda = 0; Scheduler = 0; SecurityGroups = 0; KeyPairs = 0; IAMRoles = 0; LogGroups = 0 }
    }
    $resSum = $c.EC2 + $c.EBS + $c.Snapshots + $c.ElasticIP + $c.S3 + $c.Lambda + $c.Scheduler + $c.SecurityGroups + $c.KeyPairs + $c.IAMRoles + $c.LogGroups

    if ($rcTd -eq 0 -and $rcVer -eq 0 -and $resSum -eq 0) {
        if (Test-Path $paths.ActiveRecordPath) {
            $curAct = Read-DentiScanAWSState -Path $paths.ActiveRecordPath
            if ($curAct -and $curAct.deployment_id -eq $targetId) {
                Write-DentiScanAWSStateAtomic -Path $paths.ActiveRecordPath -StateData @{
                    deployment_id     = $targetId
                    account_masked    = $session.AccountMasked
                    region            = $paths.Region
                    status            = "TEARDOWN_VERIFICADO_COMPLETO"
                    last_verified_utc = (Get-Date).ToUniversalTime().ToString("yyyy-MM-ddTHH:mm:ssZ")
                }
            }
        }
    }

    Write-Host ""
    Write-Host "========================================================================" -ForegroundColor $(if ($resSum -eq 0 -and $rcTd -eq 0 -and $rcVer -eq 0) { 'Green' } else { 'Yellow' })
    Write-Host "                        DENTISCAN AWS — OFFLINE                         " -ForegroundColor $(if ($resSum -eq 0 -and $rcTd -eq 0 -and $rcVer -eq 0) { 'Green' } else { 'Yellow' })
    Write-Host "========================================================================" -ForegroundColor $(if ($resSum -eq 0 -and $rcTd -eq 0 -and $rcVer -eq 0) { 'Green' } else { 'Yellow' })
    Write-Host "  DeploymentId                : $targetId"
    Write-Host "  EC2                         : $($c.EC2)"
    Write-Host "  EBS                         : $($c.EBS)"
    Write-Host "  Snapshots                   : $($c.Snapshots)"
    Write-Host "  Elastic IP                  : $($c.ElasticIP)"
    Write-Host "  S3 temporal                 : $($c.S3)"
    Write-Host "  Lambda temporal             : $($c.Lambda)"
    Write-Host "  Scheduler temporal          : $($c.Scheduler)"
    Write-Host "  Security Groups temporales  : $($c.SecurityGroups)"
    Write-Host "  KeyPairs temporales         : $($c.KeyPairs)"
    Write-Host "  Roles IAM temporales        : $($c.IAMRoles)"
    Write-Host "  CloudWatch LogGroups temp.  : $($c.LogGroups)"
    Write-Host "  Presupuestos DentiScan      : $($econPost.Budgets.Count) activos (Default-Services-Monitor gratuito intacto)"

    if ($resSum -eq 0 -and $rcTd -eq 0 -and $rcVer -eq 0) {
        Write-Host "`n  Dictamenes Verificados:" -ForegroundColor Cyan
        Write-Host "   - BACKEND_CLOUD_OFFLINE"
        Write-Host "   - AWS_DEPLOYMENT_BILLABLE_RESOURCES_ZERO"
        Write-Host "   - TEARDOWN_VERIFICADO_COMPLETO"
        Write-Host "   - LOCAL_PROJECT_PRESERVED"
        Write-Host "   - APK_PRESERVED"
        Write-Host "   - GITHUB_PRESERVED"
    } else {
        Write-Host "`n  [ALERTA] Quedan residuos verificados o errores (teardown_rc=$rcTd, verify_rc=$rcVer)." -ForegroundColor Red
        Write-Host "  Por seguridad, las salvaguardas pendientes NO fueron ocultadas." -ForegroundColor Yellow
    }
    Write-Host "`n  Aviso Billing: No se declara costo historico cero; Billing de AWS puede actualizar cargos posteriormente." -ForegroundColor Yellow
    Write-Host "========================================================================" -ForegroundColor Cyan
    if ($resSum -ne 0 -or $rcTd -ne 0 -or $rcVer -ne 0) { exit 4 }
} finally {
    Exit-DentiScanAWSLock -LockDir $paths.LockDir
}
