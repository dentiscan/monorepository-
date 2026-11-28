# ==============================================================================
# Stop-DentiScan.ps1
# Sistema de Detencion Segura y Selectiva del Entorno DentiScan
# ==============================================================================

[CmdletBinding()]
param(
    [ValidateSet('FlutterEmulator', 'FlutterDevice', 'Emulator', 'AI', 'BackendQA', 'AllQA', 'AllMain', 'KeePassXC', 'Main', 'All')]
    [string]$Action,

    [switch]$Force,
    [switch]$DryRun,
    [switch]$NonInteractive
)

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
if (-not $scriptDir) { $scriptDir = (Get-Location).Path }
$modulePath = Join-Path $scriptDir "DentiScanCommon.psm1"

Import-Module $modulePath -Force -DisableNameChecking

$paths = Get-DentiScanPaths
$state = Get-DentiScanState

# ------------------------------------------------------------------------------
# Menu Interactivo si no se especifico una accion directa
# ------------------------------------------------------------------------------
if (-not $NonInteractive -and -not $PSBoundParameters.ContainsKey('Action')) {
    Clear-Host
    Write-Host "======================================================================" -ForegroundColor Cyan
    Write-Host "           DENTISCAN - DETENCION Y ADMINISTRACION DE SERVICIOS        " -ForegroundColor Cyan
    Write-Host "======================================================================" -ForegroundColor Cyan
    Write-Host "Seleccione los componentes que desea detener:`n" -ForegroundColor Gray
    Write-Host "  [1] Detener solo Flutter en el emulador" -ForegroundColor White
    Write-Host "  [2] Detener solo Flutter en el celular fisico" -ForegroundColor White
    Write-Host "  [3] Cerrar solamente el emulador administrado" -ForegroundColor White
    Write-Host "  [4] Detener solamente el servicio de IA (:8008)" -ForegroundColor White
    Write-Host "  [5] Detener Backend y PostgreSQL QA (:8005, :5433)" -ForegroundColor Yellow
    Write-Host "  [6] Detener el entorno QA completo (IA, Backend, PostgreSQL, Flutter y Emulador)" -ForegroundColor Red
    Write-Host "  [7] Detener Pila Principal / Produccion Local (:8000)" -ForegroundColor Yellow
    Write-Host "  [8] Cerrar KeePassXC [Requiere confirmacion expresa]" -ForegroundColor Magenta
    Write-Host "  [9] Consultar estado actual de los servicios" -ForegroundColor Cyan
    Write-Host "  [10] Cancelar y salir (Sin realizar cambios)" -ForegroundColor Gray
    Write-Host ""

    $choice = Read-Host "Ingrese una opcion [1-10]"
    if ($choice) { $choice = $choice.Trim() }

    switch ($choice) {
        '1' { $Action = 'FlutterEmulator' }
        '2' { $Action = 'FlutterDevice' }
        '3' { $Action = 'Emulator' }
        '4' { $Action = 'AI' }
        '5' { $Action = 'BackendQA' }
        '6' { $Action = 'AllQA' }
        '7' { $Action = 'Main' }
        '8' { $Action = 'KeePassXC' }
        '9' {
            & (Join-Path $scriptDir "Get-DentiScanStatus.ps1")
            return
        }
        default {
            Write-DentiScanLog "Operacion cancelada por el usuario. No se realizo ningun cambio." -Level INFO
            return
        }
    }
} elseif (-not $Action) {
    $Action = 'AllQA'
}

# ------------------------------------------------------------------------------
# Confirmaciones de Seguridad
# ------------------------------------------------------------------------------
if (-not $NonInteractive -and -not $Force) {
    $actionDesc = switch ($Action) {
        'FlutterEmulator' { "Consola de Flutter en el Emulador Android" }
        'FlutterDevice'   { "Consola de Flutter en el Celular Fisico USB" }
        'Emulator'        { "Emulador Android en ejecucion" }
        'AI'              { "Servicio de Inteligencia Artificial (:8008)" }
        'BackendQA'       { "Contenedores Docker de Backend QA y PostgreSQL QA (:8005, :5433)" }
        'AllQA'           { "Todo el entorno QA (IA, Backend QA, PostgreSQL QA, Flutter y Emulador)" }
        'KeePassXC'       { "Gestor de contrasenas KeePassXC" }
        'Main'            { "Stack Principal (:8000, :5432)" }
        'AllMain'         { "Stack Principal + IA (:8008) + Flutter + Emulador" }
        'All'             { "Absolutamente todos los servicios activos" }
    }

    Write-Host "`nEsta a punto de detener: $actionDesc" -ForegroundColor Yellow
    if ($Action -ne 'KeePassXC') {
        Write-Host "Los datos en los volumenes de PostgreSQL se conservaran intactos." -ForegroundColor Green
    } else {
        Write-Host "Asegurese de haber guardado cambios pendientes en su boveda antes de continuar." -ForegroundColor Magenta
    }

    $confirm = Read-Host "¿Confirmar detencion? (S/N)"
    if ($confirm -notmatch "^[sSyY]") {
        Write-DentiScanLog "Detencion cancelada por el usuario." -Level INFO
        return
    }
}

Write-DentiScanLog "Iniciando secuencia de detencion: $Action (DryRun: $DryRun)..." -Level STEP
$dockerReady = Test-DockerEngineRunning

# ==============================================================================
# 1. DETENER FLUTTER EN EMULADOR
# ==============================================================================
if ($Action -eq 'FlutterEmulator' -or $Action -eq 'AllQA' -or $Action -eq 'AllMain' -or $Action -eq 'All') {
    Write-DentiScanLog "Deteniendo sesion de Flutter en el emulador..." -Level STEP
    if ($DryRun) {
        Write-DentiScanLog "[DryRun] Se terminaria el proceso registrado de Flutter en el emulador." -Level INFO
    } else {
        Stop-DentiScanFlutterSession -Target Emulator -Force:$Force | Out-Null
    }
}

# ==============================================================================
# 2. DETENER FLUTTER EN CELULAR FISICO
# ==============================================================================
if ($Action -eq 'FlutterDevice' -or $Action -eq 'AllQA' -or $Action -eq 'AllMain' -or $Action -eq 'All') {
    Write-DentiScanLog "Deteniendo sesion de Flutter en el celular fisico..." -Level STEP
    if ($DryRun) {
        Write-DentiScanLog "[DryRun] Se terminaria el proceso registrado de Flutter en el celular USB." -Level INFO
    } else {
        Stop-DentiScanFlutterSession -Target Device -Force:$Force | Out-Null
    }
}

# ==============================================================================
# 3. CERRAR EMULADOR ANDROID
# ==============================================================================
if ($Action -eq 'Emulator' -or $Action -eq 'AllQA' -or $Action -eq 'AllMain' -or $Action -eq 'All') {
    Write-DentiScanLog "Cerrando emulador Android..." -Level STEP
    if ($DryRun) {
        Write-DentiScanLog "[DryRun] Se ejecutaria: adb emu kill para apagar el emulador ordenadamente." -Level INFO
    } else {
        Stop-DentiScanEmulator -Force:$Force | Out-Null
    }
}

# ==============================================================================
# 4. DETENER SERVICIO DE IA (:8008)
# ==============================================================================
if ($Action -eq 'AI' -or $Action -eq 'AllQA' -or $Action -eq 'AllMain' -or $Action -eq 'All') {
    Write-DentiScanLog "Deteniendo Servicio de Inteligencia Artificial (:8008)..." -Level STEP
    if ($DryRun) {
        Stop-DentiScanAIService -Force:$Force -DryRun | Out-Null
    } else {
        $aiStopOk = Stop-DentiScanAIService -Force:$Force
        if (-not $aiStopOk) {
            Write-DentiScanLog "Detencion de :8008 rechazada por politica de identidad." -Level ERROR
            exit 1
        }
        if ($Action -eq 'AI' -and $dockerReady) {
            $gwChk = Test-HttpHealthEndpoint -Uri "http://127.0.0.1:8005/health" -TimeoutSec 2
            if ($gwChk.IsHealthy -and $gwChk.ResponseBody) {
                try {
                    $gwObj = $gwChk.ResponseBody | ConvertFrom-Json
                    if ($gwObj.experimental_5ia_qa_guard.allowed_in_env -eq $true) {
                        Write-DentiScanLog "Restaurando Gateway QA (:8005) a modo seguro por defecto (5-IA=false) al detener IA..." -Level INFO
                        Ensure-DentiScanQAContainersReady -EnableExperimental5IA:$false | Out-Null
                    }
                } catch {}
            }
        }
    }
}

# ==============================================================================
# 5. DETENER CONTENEDORES BACKEND QA (DOCKER)
# ==============================================================================
if ($Action -eq 'BackendQA' -or $Action -eq 'AllQA' -or $Action -eq 'All') {
    Write-DentiScanLog "Deteniendo contenedores Docker QA (docker-compose.test.yml)..." -Level STEP
    $composeFileTest = Join-Path $paths.RepoRoot "docker-compose.test.yml"

    if (-not $dockerReady) {
        Write-DentiScanLog "Docker Engine no esta en ejecucion. No hay contenedores que detener." -Level INFO
    } elseif (Test-Path $composeFileTest) {
        if ($DryRun) {
            Write-DentiScanLog "[DryRun] Se ejecutaria: docker compose -f docker-compose.test.yml --env-file .env.test stop" -Level INFO
        } else {
            $stopQa = Invoke-DentiScanDockerCompose -ComposeFile $composeFileTest -EnvFile $paths.EnvTestFile -CommandArgs "stop"
            if (-not $stopQa.Success) {
                Write-DentiScanLog "Error deteniendo contenedores QA: $($stopQa.Combined)" -Level ERROR
                exit 1
            }
            Write-DentiScanLog "Contenedores QA detenidos de forma no destructiva (volumenes preservados)." -Level SUCCESS
        }
    }
}

# ==============================================================================
# 6. DETENER PILA PRINCIPAL SI APLICA
# ==============================================================================
if ($Action -eq 'Main' -or $Action -eq 'AllMain' -or $Action -eq 'All') {
    Write-DentiScanLog "Deteniendo contenedores de Pila Principal (docker-compose.yml)..." -Level STEP
    $composeFileMain = Join-Path $paths.RepoRoot "docker-compose.yml"

    if (-not $dockerReady) {
        Write-DentiScanLog "Docker Engine no esta en ejecucion. No hay contenedores que detener." -Level INFO
    } elseif (Test-Path $composeFileMain) {
        if ($DryRun) {
            Write-DentiScanLog "[DryRun] Se ejecutaria: docker compose -f docker-compose.yml --env-file .env.local stop" -Level INFO
        } else {
            $stopMain = Invoke-DentiScanDockerCompose -ComposeFile $composeFileMain -EnvFile $paths.EnvLocalFile -CommandArgs "stop"
            if (-not $stopMain.Success) {
                Write-DentiScanLog "Error deteniendo Pila Principal: $($stopMain.Combined)" -Level ERROR
                exit 1
            }
            Write-DentiScanLog "Pila Principal detenida de forma no destructiva (volumenes preservados)." -Level SUCCESS
        }
    }
}

# ==============================================================================
# 7. CERRAR KEEPASSXC (SOLO BAJO ACCION EXPRESA)
# ==============================================================================
if ($Action -eq 'KeePassXC') {
    Write-DentiScanLog "Cerrando gestor de contrasenas KeePassXC..." -Level STEP
    if ($DryRun) {
        Write-DentiScanLog "[DryRun] Se cerraria el proceso KeePassXC.exe verificado." -Level INFO
    } else {
        Stop-DentiScanKeePassXC -Force:$Force | Out-Null
    }
}

# ------------------------------------------------------------------------------
# Actualizacion de Registro de Estado
# ------------------------------------------------------------------------------
if (-not $DryRun) {
    if ($Action -eq 'AllQA' -or $Action -eq 'AllMain' -or $Action -eq 'All') {
        $state['active_stack'] = 'None'
    }
    $state['last_stopped'] = (Get-Date).ToString("o")
    Set-DentiScanState -State $state
}

Write-DentiScanLog "Detencion finalizada. Estado actual de los servicios:" -Level STEP
& (Join-Path $scriptDir "Get-DentiScanStatus.ps1")
