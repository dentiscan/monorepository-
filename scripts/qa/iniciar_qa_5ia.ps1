# ==============================================================================
# iniciar_qa_5ia.ps1
# Arranque controlado y reproducible de las 5 IA oficiales en entorno QA aislado.
# NUNCA modifica produccion (:8000 / :5432) ni interactua con telefonos fisicos.
# ==============================================================================
[CmdletBinding()]
param(
    [switch]$NoFlutterLaunch,
    [switch]$InstallApkOnly,
    [switch]$DryRun
)

$ErrorActionPreference = "Stop"

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$RepoRoot = (Resolve-Path (Join-Path $ScriptDir "..\..")).Path
$ComposeTest = Join-Path $RepoRoot "docker-compose.test.yml"
$EnvTestFile = Join-Path $RepoRoot ".env.test"
$AiVenvPython = Join-Path $RepoRoot "backend\ai_service\.venv\Scripts\python.exe"
$AiServiceDir = Join-Path $RepoRoot "backend\ai_service"
$FrontendDir = Join-Path $RepoRoot "frontend"
$StateDir = Join-Path $RepoRoot ".dentiscan_state"
$LogsDir = Join-Path $RepoRoot "logs"

$AdbCandidates = @(
    "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe",
    "C:\Users\bruce\AppData\Local\Android\Sdk\platform-tools\adb.exe",
    (Get-Command adb.exe -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source -ErrorAction SilentlyContinue)
) | Where-Object { $_ -and (Test-Path $_) }
$AdbExe = $AdbCandidates | Select-Object -First 1
if (-not $AdbExe) { throw "No se encontro adb.exe en Android Sdk platform-tools." }

$FlutterExe = @(
    "C:\dev\flutter\bin\flutter.bat",
    (Get-Command flutter.bat -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source -ErrorAction SilentlyContinue)
) | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1
if (-not $FlutterExe) { throw "No se encontro flutter.bat." }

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
    if ($resp.StatusCode -lt 200 -or $resp.StatusCode -ge 300) {
        throw "HTTP $($resp.StatusCode) en $Uri"
    }
    return ($resp.Content | ConvertFrom-Json)
}

Write-Host "======================================================================" -ForegroundColor Cyan
Write-Host " DENTISCAN V5 - ARRANQUE CONTROLADO 5 IA EN QA (SOLO EMULATOR-5554)   " -ForegroundColor Cyan
Write-Host "======================================================================" -ForegroundColor Cyan

# 1. Verificar emulator-5554 exclusivamente (sin tocar telefonos fisicos)
Write-Host "[1/9] Verificando dispositivo Android emulator-5554..." -ForegroundColor Yellow
$adbOut = & $AdbExe devices 2>&1 | Out-String
if ($adbOut -notmatch "(?m)^emulator-5554\s+device\b") {
    throw "emulator-5554 no esta conectado o listo ('adb devices' debe mostrar 'emulator-5554 device'). No se usara ningun telefono fisico."
}
Write-Host "      OK: emulator-5554 disponible." -ForegroundColor Green

# 2. Verificar entorno QA aislado
Write-Host "[2/9] Verificando archivos de entorno QA aislado..." -ForegroundColor Yellow
if (-not (Test-Path $ComposeTest)) { throw "Falta $ComposeTest" }
if (-not (Test-Path $EnvTestFile)) { throw "Falta $EnvTestFile (ver .env.test.example)" }
if (-not (Test-Path $AiVenvPython)) { throw "Falta entorno virtual IA en $AiVenvPython" }

$envMap = Read-DotEnvMap $EnvTestFile
$envValue = if ($envMap["ENVIRONMENT"]) { $envMap["ENVIRONMENT"].Trim().ToLower() } else { "testing" }
if ($envValue -notin @("test", "testing", "qa", "development", "dev")) {
    throw "ENVIRONMENT='$envValue' en .env.test no corresponde a QA permitido. Abortando."
}
Write-Host "      OK: Entorno QA validado ($envValue) y aislado de produccion (:8000 / :5432 intactos)." -ForegroundColor Green

# 3. Comprobar integridad SHA-256 de los 5 checkpoints oficiales
Write-Host "[3/9] Verificando integridad SHA-256 en disco de los 5 modelos oficiales..." -ForegroundColor Yellow
$ckptCheckPy = @"
import json, sys
sys.path.insert(0, r'$AiServiceDir')
from provider_registry import OFFICIAL_SPECS, verify_checkpoint_integrity
results = {k: verify_checkpoint_integrity(spec) for k, spec in OFFICIAL_SPECS.items()}
failed = {k: v for k, v in results.items() if not v.get('ok')}
assert results['efficientnet_b0']['sha256'] == '6554f71223d0438d4c4f908e66eca2e2a89fe7125fda38f7a46c83bb380c1adc'
print(json.dumps({k: {'ok': v['ok'], 'version_tag': v['version_tag'], 'sha256_prefix': (v['sha256'] or '')[:16]} for k, v in results.items()}))
if failed:
    sys.exit(2)
"@
$ckptJson = & $AiVenvPython -c $ckptCheckPy
if ($LASTEXITCODE -ne 0) {
    throw "Fallo la verificacion SHA-256 de los 5 checkpoints oficiales."
}
Write-Host "      OK: 5 checkpoints oficiales verificados -> $ckptJson" -ForegroundColor Green

if ($DryRun) {
    Write-Host "[DryRun] Simulacion completada hasta validacion de checkpoints y configuracion QA." -ForegroundColor Cyan
    return
}

New-Item -ItemType Directory -Force -Path $StateDir | Out-Null
New-Item -ItemType Directory -Force -Path $LogsDir | Out-Null

# 4. Iniciar / configurar servicio IA CUDA QA (:8008) con bandera experimental explicita
Write-Host "[4/9] Configurando Servicio IA QA (:8008) con CUDA y 5-IA Doble-ROI..." -ForegroundColor Yellow
$needAiRestart = $true
try {
    $aiHealthPre = Invoke-JsonGet "http://127.0.0.1:8008/health" 2
    if ($aiHealthPre.experimental_5ia_qa_guard.allowed_in_env -eq $true -and
        $aiHealthPre.experimental_5ia_qa_guard.active_default_policy -eq "DUAL_ROI_MAX_CONFIDENCE_SEVERITY_TIE_V1") {
        $needAiRestart = $false
        Write-Host "      OK: Servicio IA (:8008) ya activo con experimental 5-IA habilitado en QA." -ForegroundColor Green
    }
} catch {
    $needAiRestart = $true
}

if ($needAiRestart) {
    # Detener unicamente listeners verificados pertenecientes al Servicio IA DentiScan (:8008)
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
                throw "BLOQUEO PUERTO 8008: El PID $targetPid ($($procCim.Name)) es ajeno al Servicio IA DentiScan ($($procCim.ExecutablePath)). Se rechaza su detencion."
            }
            Stop-Process -Id $targetPid -Force -ErrorAction Stop
        }
        Start-Sleep -Seconds 2
    }

    $env:ENVIRONMENT = "testing"
    $env:DENTISCAN_ENV = "testing"
    $env:DENTISCAN_EXPERIMENTAL_5IA_QA_ENABLED = "true"
    if ($envMap["INTERNAL_SERVICE_SECRET"]) {
        $env:INTERNAL_SERVICE_SECRET = $envMap["INTERNAL_SERVICE_SECRET"]
    }

    $aiOutLog = Join-Path $LogsDir "ai_service_qa_5ia.out.log"
    $aiErrLog = Join-Path $LogsDir "ai_service_qa_5ia.err.log"
    $aiProc = Start-Process -FilePath $AiVenvPython `
        -ArgumentList "-m", "uvicorn", "backend.ai_service.main:app", "--host", "0.0.0.0", "--port", "8008" `
        -WorkingDirectory $RepoRoot `
        -RedirectStandardOutput $aiOutLog `
        -RedirectStandardError $aiErrLog `
        -WindowStyle Hidden `
        -PassThru
    $aiProc.Id | Out-File -FilePath (Join-Path $StateDir "ai_service_qa_5ia.pid") -Encoding ascii

    $aiReady = $false
    for ($i = 0; $i -lt 30; $i++) {
        Start-Sleep -Seconds 2
        try {
            $h = Invoke-JsonGet "http://127.0.0.1:8008/health" 2
            if ($h.status -eq "healthy") { $aiReady = $true; break }
        } catch {}
    }
    if (-not $aiReady) {
        throw "El Servicio IA (:8008) no respondio healthy tras 60s. Revise $aiErrLog"
    }
    Write-Host "      OK: Servicio IA CUDA QA iniciado (PID $($aiProc.Id))." -ForegroundColor Green
}

# 5 & 6. Iniciar / configurar Gateway y PostgreSQL QA con modo experimental explicito
Write-Host "[5/9] Iniciando PostgreSQL QA (:5433) y Gateway QA (:8005)..." -ForegroundColor Yellow
Write-Host "[6/9] Habilitando modo experimental 5-IA explicitamente en Gateway QA..." -ForegroundColor Yellow
$env:ENVIRONMENT = "testing"
$env:DENTISCAN_ENV = "testing"
$env:DENTISCAN_EXPERIMENTAL_5IA_QA_ENABLED = "true"
$env:DENTISCAN_EXPERIMENTAL_DEFAULT_POLICY = "DUAL_ROI_MAX_CONFIDENCE_SEVERITY_TIE_V1"

& docker compose -f $ComposeTest --env-file $EnvTestFile up -d postgres-test identity-service-test professional-service-test clinic-service-test subscription-service-test | Out-Host
if ($LASTEXITCODE -ne 0) { throw "Fallo docker compose up de servicios base QA." }

& docker compose -f $ComposeTest --env-file $EnvTestFile up -d --force-recreate --no-deps gateway-test | Out-Host
if ($LASTEXITCODE -ne 0) { throw "Fallo docker compose force-recreate de gateway-test QA." }

$gwReady = $false
for ($i = 0; $i -lt 25; $i++) {
    Start-Sleep -Seconds 2
    try {
        $hg = Invoke-JsonGet "http://127.0.0.1:8005/health" 3
        if ($hg.status -eq "healthy") { $gwReady = $true; break }
    } catch {}
}
if (-not $gwReady) { throw "Gateway QA (:8005) no reporto healthy tras 50s." }
Write-Host "      OK: PostgreSQL QA (:5433) y Gateway QA (:8005) operativos y saludables." -ForegroundColor Green

# 7 & 8. Verificar politica activa y health checks completos
Write-Host "[7/9] Verificando politica activa DUAL_ROI_MAX_CONFIDENCE_SEVERITY_TIE_V1..." -ForegroundColor Yellow
Write-Host "[8/9] Verificando endpoints de salud y preservacion fail-closed clinica..." -ForegroundColor Yellow
$aiHealth = Invoke-JsonGet "http://127.0.0.1:8008/health" 5
$gwHealth = Invoke-JsonGet "http://127.0.0.1:8005/health" 5

if ([string]$aiHealth.models.efficientnet_b0 -notlike "BLOCKED_PROVENANCE*") {
    throw "Violacion fail-closed: models.efficientnet_b0 no esta en BLOCKED_PROVENANCE ($($aiHealth.models.efficientnet_b0))."
}
if ($aiHealth.experimental_5ia_qa_guard.allowed_in_env -ne $true) {
    throw "Guard IA experimental sigue deshabilitado en :8008."
}
if ($aiHealth.experimental_5ia_qa_guard.active_default_policy -ne "DUAL_ROI_MAX_CONFIDENCE_SEVERITY_TIE_V1") {
    throw "Politica IA inesperada: $($aiHealth.experimental_5ia_qa_guard.active_default_policy)"
}
if ($gwHealth.database -ne $true -or $gwHealth.experimental_5ia_qa_guard.allowed_in_env -ne $true) {
    throw "Gateway QA (:8005) no confirma PostgreSQL o guarda experimental 5-IA."
}
if ($gwHealth.experimental_5ia_qa_guard.active_default_policy -ne "DUAL_ROI_MAX_CONFIDENCE_SEVERITY_TIE_V1") {
    throw "Politica Gateway inesperada: $($gwHealth.experimental_5ia_qa_guard.active_default_policy)"
}

Write-Host "      AI Device          : $($aiHealth.device) ($($aiHealth.device_name))" -ForegroundColor Cyan
Write-Host "      Compuerta Clinica  : $($aiHealth.models.efficientnet_b0) (4/5 clinico preservado)" -ForegroundColor Cyan
Write-Host "      Guardia IA 5-IA QA : allowed=$($aiHealth.experimental_5ia_qa_guard.allowed_in_env) | env=$($aiHealth.experimental_5ia_qa_guard.environment)" -ForegroundColor Cyan
Write-Host "      Guardia GW 5-IA QA : allowed=$($gwHealth.experimental_5ia_qa_guard.allowed_in_env) | db=$($gwHealth.database)" -ForegroundColor Cyan
Write-Host "      Politica Activa V5 : $($aiHealth.experimental_5ia_qa_guard.active_default_policy)" -ForegroundColor Green

# 9. Ejecutar o preparar Flutter en emulator-5554
$FlutterCmd = "flutter run -d emulator-5554 --target-platform android-x64 --dart-define=API_BASE_URL=http://10.0.2.2:8005 --dart-define=DENTISCAN_EXPERIMENTAL_5IA_QA=true --dart-define=DENTISCAN_ENV=testing"
Write-Host "[9/9] Comando Flutter QA para emulator-5554:" -ForegroundColor Yellow
Write-Host "      $FlutterCmd" -ForegroundColor White

if ($InstallApkOnly) {
    Push-Location $FrontendDir
    try {
        & $FlutterExe build apk --debug --split-per-abi `
            --dart-define=API_BASE_URL=http://10.0.2.2:8005 `
            --dart-define=DENTISCAN_EXPERIMENTAL_5IA_QA=true `
            --dart-define=DENTISCAN_ENV=testing
        if ($LASTEXITCODE -ne 0) { throw "Error compilando APK x86_64 debug QA." }
        $apk = Join-Path $FrontendDir "build\app\outputs\flutter-apk\app-x86_64-debug.apk"
        $prevErrPref = $ErrorActionPreference
        $ErrorActionPreference = "Continue"
        $instOut = & $AdbExe -s emulator-5554 install -r $apk 2>&1 | Out-String
        $instExit = $LASTEXITCODE
        $ErrorActionPreference = $prevErrPref
        if ($instExit -ne 0 -and $instOut -match "INSTALL_FAILED_INSUFFICIENT_STORAGE") {
            Write-Host "      Aviso: espacio justo en emulator-5554; liberando cache y reintentando..." -ForegroundColor Yellow
            & $AdbExe -s emulator-5554 shell "pm trim-caches 2G" | Out-Null
            $ErrorActionPreference = "Continue"
            $instOut = & $AdbExe -s emulator-5554 install -r $apk 2>&1 | Out-String
            $instExit = $LASTEXITCODE
            if ($instExit -ne 0) {
                & $AdbExe -s emulator-5554 uninstall com.dentiscan.frontend | Out-Null
                $instOut = & $AdbExe -s emulator-5554 install -r $apk 2>&1 | Out-String
                $instExit = $LASTEXITCODE
            }
            $ErrorActionPreference = $prevErrPref
        }
        Write-Host $instOut
        if ($instExit -ne 0) { throw "Error instalando APK en emulator-5554." }
        Write-Host "      OK: APK x86_64 instalado en emulator-5554." -ForegroundColor Green
    } finally {
        Pop-Location
    }
} elseif (-not $NoFlutterLaunch) {
    Push-Location $FrontendDir
    try {
        & $FlutterExe run -d emulator-5554 --target-platform android-x64 `
            --dart-define=API_BASE_URL=http://10.0.2.2:8005 `
            --dart-define=DENTISCAN_EXPERIMENTAL_5IA_QA=true `
            --dart-define=DENTISCAN_ENV=testing
    } finally {
        Pop-Location
    }
}
