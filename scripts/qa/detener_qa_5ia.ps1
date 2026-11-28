# ==============================================================================
# detener_qa_5ia.ps1
# Restaura el entorno QA a configuracion segura por defecto (5-IA APAGADA),
# o detiene completamente los servicios QA si se especifica -StopServices.
# NUNCA modifica contenedores de produccion (:8000 / :5432).
# ==============================================================================
[CmdletBinding()]
param(
    [switch]$StopServices
)

$ErrorActionPreference = "Stop"

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$RepoRoot = (Resolve-Path (Join-Path $ScriptDir "..\..")).Path
$ComposeTest = Join-Path $RepoRoot "docker-compose.test.yml"
$EnvTestFile = Join-Path $RepoRoot ".env.test"
$AiVenvPython = Join-Path $RepoRoot "backend\ai_service\.venv\Scripts\python.exe"
$StateDir = Join-Path $RepoRoot ".dentiscan_state"
$LogsDir = Join-Path $RepoRoot "logs"

function Read-DotEnvMap([string]$Path) {
    $map = @{}
    if (-not (Test-Path $Path)) { return $map }
    foreach ($line in Get-Content -Path $Path -Encoding UTF8) {
        $t = $line.Trim()
        if (-not $t -or $t.StartsWith("#")) { continue }
        $idx = $t.IndexOf("=")
        if ($idx -gt 0) {
            $k = $t.Substring(0, $idx).Trim()
            $v = $t.Substring($idx + 1).Trim().Trim('"').Trim("'")
            $map[$k] = $v
        }
    }
    return $map
}

function Invoke-JsonGet([string]$Uri, [int]$TimeoutSec = 5) {
    $resp = Invoke-WebRequest -Uri $Uri -UseBasicParsing -TimeoutSec $TimeoutSec
    return ($resp.Content | ConvertFrom-Json)
}

Write-Host "======================================================================" -ForegroundColor Cyan
Write-Host " DENTISCAN V5 - CIERRE Y RESTAURACION SEGURA (5-IA OFF POR DEFECTO)   " -ForegroundColor Cyan
Write-Host "======================================================================" -ForegroundColor Cyan

# 1. Detener unicamente listeners verificados del Servicio IA DentiScan en :8008
Write-Host "[1/3] Deteniendo instancia IA DentiScan (:8008) previa verificacion de identidad..." -ForegroundColor Yellow
$aiConns = Get-NetTCPConnection -LocalPort 8008 -State Listen -ErrorAction SilentlyContinue
if ($aiConns) {
    $expectedVenvPy = [System.IO.Path]::GetFullPath($AiVenvPython)
    $venvBasePy = $null
    $pyVenvCfg = Join-Path $RepoRoot "backend\ai_service\.venv\pyvenv.cfg"
    if (Test-Path $pyVenvCfg) {
        $hl = Get-Content -Path $pyVenvCfg -ErrorAction SilentlyContinue | Where-Object { $_ -match '^\s*home\s*=' } | Select-Object -First 1
        if ($hl) {
            $cand = Join-Path (($hl -split '=', 2)[1].Trim()) "python.exe"
            if (Test-Path $cand) { $venvBasePy = [System.IO.Path]::GetFullPath($cand) }
        }
    }
    $pids8008 = $aiConns | Where-Object { $_.OwningProcess -gt 0 } | Select-Object -ExpandProperty OwningProcess -Unique
    foreach ($targetPid in $pids8008) {
        $procCim = Get-CimInstance Win32_Process -Filter "ProcessId = $targetPid" -ErrorAction SilentlyContinue
        if (-not $procCim) { throw "No se pudo inspeccionar proceso PID $targetPid en puerto 8008." }
        $fullExe = if ($procCim.ExecutablePath) { [System.IO.Path]::GetFullPath($procCim.ExecutablePath.Trim()) } else { "" }
        $cmdLine = if ($procCim.CommandLine) { $procCim.CommandLine.Trim() } else { "" }
        $exeOk = ($fullExe -ieq $expectedVenvPy)
        if (-not $exeOk -and $venvBasePy -and ($fullExe -ieq $venvBasePy)) {
            $escapedVenvPy = [regex]::Escape($expectedVenvPy)
            $parentOk = $false
            if ($procCim.ParentProcessId -gt 0) {
                $pCim = Get-CimInstance Win32_Process -Filter "ProcessId = $($procCim.ParentProcessId)" -ErrorAction SilentlyContinue
                if ($pCim -and $pCim.ExecutablePath -and ([System.IO.Path]::GetFullPath($pCim.ExecutablePath.Trim()) -ieq $expectedVenvPy)) { $parentOk = $true }
            }
            if (($cmdLine -match ("^\s*`"?" + $escapedVenvPy + "`"?(\s|$)")) -or $parentOk) { $exeOk = $true }
        }
        $cmdOk = ($cmdLine -match '\buvicorn\b') -and ($cmdLine -match 'backend\.ai_service\.main:app') -and ($cmdLine -match '--port\s*=?\s*8008\b')
        if (-not ($exeOk -and $cmdOk)) {
            throw "BLOQUEO PUERTO 8008: El PID $targetPid ($($procCim.Name)) no pertenece a DentiScan IA ($($procCim.ExecutablePath)). Se rechaza su detencion."
        }
        Stop-Process -Id $targetPid -Force -ErrorAction Stop
    }
    Start-Sleep -Seconds 2
}

$envMap = Read-DotEnvMap $EnvTestFile
$env:ENVIRONMENT = "testing"
$env:DENTISCAN_ENV = "testing"
$env:DENTISCAN_EXPERIMENTAL_5IA_QA_ENABLED = "false"

if ($StopServices) {
    Write-Host "[2/3] Deteniendo contenedores QA (docker-compose.test.yml, sin borrar volumenes)..." -ForegroundColor Yellow
    if ((Test-Path $ComposeTest) -and (Test-Path $EnvTestFile)) {
        & docker compose -f $ComposeTest --env-file $EnvTestFile stop | Out-Host
    }
    Write-Host "[3/3] Servicios QA detenidos. Produccion (:8000 / :5432) intacta." -ForegroundColor Green
    return
}

# 2. Restaurar Gateway QA con bandera experimental OFF por defecto
Write-Host "[2/3] Restaurando Gateway QA (:8005) en modo seguro por defecto (5-IA=false)..." -ForegroundColor Yellow
& docker compose -f $ComposeTest --env-file $EnvTestFile up -d --force-recreate --no-deps gateway-test | Out-Host
if ($LASTEXITCODE -ne 0) { throw "Error restaurando gateway-test a configuracion segura por defecto." }

# 3. Reiniciar Servicio IA (:8008) en modo seguro por defecto (4/5 + BLOCKED_PROVENANCE)
Write-Host "[3/3] Reiniciando Servicio IA (:8008) en modo seguro por defecto (5-IA=false)..." -ForegroundColor Yellow
if ($envMap["INTERNAL_SERVICE_SECRET"]) {
    $env:INTERNAL_SERVICE_SECRET = $envMap["INTERNAL_SERVICE_SECRET"]
}
New-Item -ItemType Directory -Force -Path $StateDir | Out-Null
New-Item -ItemType Directory -Force -Path $LogsDir | Out-Null

$aiProc = Start-Process -FilePath $AiVenvPython `
    -ArgumentList "-m", "uvicorn", "backend.ai_service.main:app", "--host", "0.0.0.0", "--port", "8008" `
    -WorkingDirectory $RepoRoot `
    -RedirectStandardOutput (Join-Path $LogsDir "ai_service_default_off.out.log") `
    -RedirectStandardError (Join-Path $LogsDir "ai_service_default_off.err.log") `
    -WindowStyle Hidden `
    -PassThru
$aiProc.Id | Out-File -FilePath (Join-Path $StateDir "ai_service_default_off.pid") -Encoding ascii

$aiReady = $false
for ($i = 0; $i -lt 30; $i++) {
    Start-Sleep -Seconds 2
    try {
        $h = Invoke-JsonGet "http://127.0.0.1:8008/health" 2
        if ($h.status -eq "healthy") { $aiReady = $true; break }
    } catch {}
}
if (-not $aiReady) { throw "Servicio IA (:8008) no respondio tras restauracion default-OFF." }

$gwReady = $false
for ($i = 0; $i -lt 25; $i++) {
    Start-Sleep -Seconds 2
    try {
        $hg = Invoke-JsonGet "http://127.0.0.1:8005/health" 2
        if ($hg.status -eq "healthy") { $gwReady = $true; break }
    } catch {}
}
if (-not $gwReady) { throw "Gateway QA (:8005) no respondio tras restauracion default-OFF." }

$aiH = Invoke-JsonGet "http://127.0.0.1:8008/health" 5
$gwH = Invoke-JsonGet "http://127.0.0.1:8005/health" 5
if ($aiH.experimental_5ia_qa_guard.allowed_in_env -ne $false -or $aiH.experimental_5ia_qa_guard.qa_flag_enabled -ne $false) {
    throw "ERROR: Guard IA no quedo deshabilitado tras restauracion."
}
if ([string]$aiH.models.efficientnet_b0 -notlike "BLOCKED_PROVENANCE*") {
    throw "ERROR: Compuerta clinica IA no conservo BLOCKED_PROVENANCE ($($aiH.models.efficientnet_b0))."
}
if ($gwH.experimental_5ia_qa_guard.allowed_in_env -ne $false -or $gwH.experimental_5ia_qa_guard.qa_flag_enabled -ne $false) {
    throw "ERROR: Guard Gateway no quedo deshabilitado tras restauracion."
}

Write-Host "      OK: QA restaurado en configuracion segura por defecto (5-IA bloqueada HTTP 403, compuerta clinica BLOCKED_PROVENANCE)." -ForegroundColor Green
