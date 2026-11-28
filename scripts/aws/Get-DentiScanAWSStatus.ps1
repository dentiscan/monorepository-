# ==============================================================================
# Get-DentiScanAWSStatus.ps1
# Consulta read-only de estado vivo AWS, TLS/HTTPS, creditos, costos y residuos
# Nunca modifica ni elimina recursos AWS.
# ==============================================================================

[CmdletBinding()]
param(
    [string]$DeploymentId,
    [switch]$CreditsOnly,
    [switch]$CheckResiduals,
    [switch]$AllowInteractiveLogin,
    [switch]$AsJson
)

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
if (-not $scriptDir) { $scriptDir = (Get-Location).Path }
if (-not (Get-Module -Name "DentiScanAWS.Common")) {
    Import-Module (Join-Path $scriptDir "DentiScanAWS.Common.psm1") -Force -DisableNameChecking
}

$paths = Get-DentiScanAWSPaths -RepoRoot (Resolve-DentiScanRepoRoot -HintDir $scriptDir)
$session = Ensure-DentiScanAWSSession -Paths $paths -AllowInteractiveLogin:$AllowInteractiveLogin

if (-not $session.Authenticated) {
    if ($AsJson) {
        @{ authenticated = $false; detail = $session.Detail } | ConvertTo-Json -Depth 4
    } else {
        Write-DentiScanAWSLog "No hay sesion AWS activa para '$($paths.Profile)': $($session.Detail)" -Level WARN
        Write-Host "Ejecute ARANQUE RAPIDO\aws\INICIAR_DENTISCAN_AWS.cmd o 'aws login --profile dentiscan --region us-east-1'." -ForegroundColor Yellow
    }
    exit 1
}

$econ = Get-DentiScanAWSCreditsAndCosts -Paths $paths -Session $session -PlannedHours 6
$inv = $null
$https = $null
if (-not $CreditsOnly) {
    $inv = Get-DentiScanAWSLiveInventory -Paths $paths -Session $session
    $https = Test-DentiScanHTTPSStatus -Domain $paths.CloudDomain
}

if ($AsJson) {
    @{
        session   = $session
        economics = $econ
        inventory = $inv
        https     = $https
    } | ConvertTo-Json -Depth 8
    exit 0
}

Write-Host ""
Write-Host "========================================================================" -ForegroundColor Cyan
Write-Host "           DENTISCAN — ESTADO Y ECONOMIA CLOUD AWS ($($paths.Region))          " -ForegroundColor Cyan
Write-Host "========================================================================" -ForegroundColor Cyan
Write-Host "Cuenta AWS  : $($session.AccountMasked) | Identidad: $($session.CallerArn)"
Write-Host "Plan / Saldo: $($econ.PlanType)/$($econ.PlanStatus) | Creditos disponibles: USD $($econ.CreditsRemainingStr) (piso minimo: USD $($econ.MinRequiredFloorUsd))"
Write-Host "Facturacion : $($econ.CostExplorerNote)"
Write-Host "Aviso IGV   : En Peru B2C los creditos promocionales NO cubren impuestos (IGV 18%); AWS Billing Support sin confirmacion de desembolso cero." -ForegroundColor Yellow

Write-Host ""
Write-Host "Estimacion de consumo On-Demand (m7i-flex.large + IPv4 + EBS 30GiB + S3):" -ForegroundColor Cyan
foreach ($h in @(1, 2, 4, 6, 12, 24)) {
    $e = Get-DentiScanPlannedCostEstimate -CreditsRemainingUsd $econ.CreditsRemainingUsd -PlannedHours $h
    Write-Host ("  - {0,2}h: Bruto est. USD {1,-7} | IGV 18% ref. USD {2,-7} | Creditos restantes est. USD {3}" -f $h, $e.EstimatedGrossStr, $e.EstimatedIgv18Str, $e.CreditsAfterEstStr)
}

Write-Host ""
Write-Host "Presupuestos AWS existentes ($($econ.Budgets.Count)):" -ForegroundColor Cyan
if ($econ.Budgets.Count -eq 0) {
    Write-Host "  (Sin presupuestos DentiScan registrados)" -ForegroundColor DarkGray
} else {
    foreach ($b in $econ.Budgets) {
        Write-Host ("  - {0,-38} Limite: USD {1,-6} Actual: USD {2,-6} IncludeTax={3} IncludeCredit={4}" -f $b.Name, $b.LimitUsd, $b.ActualUsd, $b.IncludeTax, $b.IncCredit)
    }
}

if ($CreditsOnly) { return }

Write-Host ""
Write-Host "Inventario Vivo DentiScan en AWS ($($paths.Region)):" -ForegroundColor Cyan
$tc = $inv.TotalCounts
Write-Host ("  EC2={0} | EBS={1} | Snapshots={2} | ElasticIP={3} | S3={4} | Lambda={5} | Scheduler={6} | SG={7} | KeyPairs={8} | IAMRoles={9} | LogGroups={10}" -f `
    $tc.EC2, $tc.EBS, $tc.Snapshots, $tc.ElasticIP, $tc.S3, $tc.Lambda, $tc.Scheduler, $tc.SecurityGroups, $tc.KeyPairs, $tc.IAMRoles, $tc.LogGroups)

$deps = @($inv.Deployments)
if ($DeploymentId) {
    $deps = @($deps | Where-Object { $_.DeploymentId -eq $DeploymentId })
}

if ($deps.Count -eq 0) {
    Write-Host "`n  Estado: OFFLINE (0 despliegues ni residuos activos en AWS)." -ForegroundColor Green
} else {
    foreach ($d in $deps) {
        $times = Format-DentiScanTimestamps -CreatedAtUtc $d.CreatedAtUtc -ExpiresAtUtc $d.ExpiresAtUtc
        Write-Host "`n  --- DeploymentId: $($d.DeploymentId) ---" -ForegroundColor Yellow
        Write-Host "    EC2         : $($d.InstanceId) [$($d.Ec2State)] | IP: $($d.PublicIp)"
        Write-Host "    S3 Bucket   : $($d.S3Bucket)"
        Write-Host "    AutoTeardown: $($d.ScheduleName) [$($d.ScheduleState)] $($d.ScheduleExpr)"
        Write-Host "    Inicio UTC  : $($times.CreatedUtc)  | Peru: $($times.CreatedPeru)"
        Write-Host "    Retiro UTC  : $($times.ExpiresUtc)  | Peru: $($times.ExpiresPeru)"
        Write-Host "    Restante    : $($times.Remaining)"
        $dc = $d.Counts
        Write-Host ("    Recursos    : EC2={0} EBS={1} Snap={2} EIP={3} S3={4} Lam={5} Sch={6} SG={7} Key={8} IAM={9} Logs={10}" -f `
            $dc.EC2, $dc.EBS, $dc.Snapshots, $dc.ElasticIP, $dc.S3, $dc.Lambda, $dc.Scheduler, $dc.SecurityGroups, $dc.KeyPairs, $dc.IAMRoles, $dc.LogGroups)
    }
}

Write-Host ""
Write-Host "Endpoint HTTPS & Dominio ($($https.Domain)):" -ForegroundColor Cyan
Write-Host "  DNS IPv4    : $(if ($https.ResolvedIps.Count -gt 0) { $https.ResolvedIps -join ', ' } else { 'Sin IP publicada (OFFLINE)' })"
Write-Host "  TLS Valido  : $($https.TlsValid) ($($https.TlsProtocol)) $(if ($https.TlsIssuer) { "| Emisor: $($https.TlsIssuer) | Expira: $($https.TlsNotAfter)" })"
Write-Host "  HTTPS Health: $(if ($https.HealthOk) { 'HTTP 200 healthy' } else { 'Fuera de linea / no disponible' })"

if ($CheckResiduals) {
    $hasAny = ($tc.EC2 + $tc.EBS + $tc.Snapshots + $tc.ElasticIP + $tc.S3 + $tc.Lambda + $tc.Scheduler + $tc.SecurityGroups + $tc.KeyPairs + $tc.IAMRoles + $tc.LogGroups) -gt 0
    if ($hasAny) {
        Write-Host "`n[RESIDUOS DETECTADOS] Revise el listado anterior o use ARANQUE RAPIDO\aws\APAGAR_DENTISCAN_AWS.cmd para limpiar." -ForegroundColor Yellow
    } else {
        Write-Host "`n[LIMPIO] Cero recursos residuales DentiScan detectados en AWS." -ForegroundColor Green
    }
}
Write-Host ""
