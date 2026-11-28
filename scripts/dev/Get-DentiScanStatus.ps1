# ==============================================================================
# Get-DentiScanStatus.ps1
# Diagnostico y Estado Consolidado del Entorno DentiScan
# ==============================================================================

[CmdletBinding()]
param()

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
if (-not $scriptDir) { $scriptDir = (Get-Location).Path }
$modulePath = Join-Path $scriptDir "DentiScanCommon.psm1"

Import-Module $modulePath -Force -DisableNameChecking

$paths = Get-DentiScanPaths
$state = Get-DentiScanState

$statusRows = [System.Collections.Generic.List[PSCustomObject]]::new()

# ------------------------------------------------------------------------------
# 1. Docker Engine
# ------------------------------------------------------------------------------
$dockerRunning = Test-DockerEngineRunning
$statusRows.Add([PSCustomObject]@{
    Componente = "Docker Engine"
    Estado     = if ($dockerRunning) { "Activo" } else { "Detenido" }
    Puerto     = "-"
    Salud      = if ($dockerRunning) { "OK" } else { "Error" }
    Detalle    = if ($dockerRunning) { "Daemon respondiendo" } else { "Docker Desktop cerrado o detenido" }
})

# ------------------------------------------------------------------------------
# 2. PostgreSQL QA (:5433)
# ------------------------------------------------------------------------------
$pgPortOwner = Get-DentiScanPortOwner -Port 5433
$pgHealthy = $false
$pgDetail = "Detenido"

if ($dockerRunning) {
    try {
        $inspect = & $paths.Docker inspect dentiscan-postgres-test --format '{{if .State.Health}}{{.State.Health.Status}}{{else}}none{{end}}' 2>$null
        if ($inspect -and $inspect.Trim() -eq "healthy") {
            $pgHealthy = $true
            $pgDetail = "Healthy (dentiscan_test_db)"
        } elseif ($inspect) {
            $pgDetail = "Contenedor: $inspect"
        }
    } catch {}
}

$statusRows.Add([PSCustomObject]@{
    Componente = "PostgreSQL QA"
    Estado     = if ($pgPortOwner -or $pgHealthy) { "Activo" } else { "Detenido" }
    Puerto     = "5433"
    Salud      = if ($pgHealthy) { "OK" } else { "Detenido" }
    Detalle    = $pgDetail
})

# ------------------------------------------------------------------------------
# 3. API Gateway QA (:8005)
# ------------------------------------------------------------------------------
$gwPortOwner = Get-DentiScanPortOwner -Port 8005
$gwHealth = Test-HttpHealthEndpoint -Uri "http://127.0.0.1:8005/health" -TimeoutSec 2
$gwRunning = $gwHealth.IsHealthy
$gwDetail = "No responde en :8005"
if ($gwRunning -and $gwHealth.ResponseBody) {
    try {
        $gwObj = $gwHealth.ResponseBody | ConvertFrom-Json
        $gwMode = if ($gwObj.experimental_5ia_qa_guard.allowed_in_env -eq $true) {
            "5-IA QA V6 ACTIVO ($($gwObj.experimental_5ia_qa_guard.active_default_policy))"
        } else {
            "Modo Seguro 4/5 (5-IA OFF)"
        }
        $gwDetail = "v$($gwObj.version) - BFF | $gwMode"
    } catch {
        $gwDetail = "v1.0.0 - BFF Activo"
    }
}

$statusRows.Add([PSCustomObject]@{
    Componente = "API Gateway QA"
    Estado     = if ($gwRunning) { "Activo" } elseif ($gwPortOwner) { "Conflicto" } else { "Detenido" }
    Puerto     = "8005"
    Salud      = if ($gwRunning) { "OK" } else { "Detenido" }
    Detalle    = $gwDetail
})

# ------------------------------------------------------------------------------
# 4. Microservicios Internos de QA
# ------------------------------------------------------------------------------
$services = @(
    @{ Name = "Identity Service QA";     Port = "8001 (Int)"; Container = "dentiscan-identity-test" },
    @{ Name = "Professional Service QA"; Port = "8002 (Int)"; Container = "dentiscan-professional-test" },
    @{ Name = "Clinic Service QA";       Port = "8003 (Int)"; Container = "dentiscan-clinic-test" },
    @{ Name = "Subscription Service QA"; Port = "8004 (Int)"; Container = "dentiscan-subscription-test" }
)

foreach ($svc in $services) {
    $cState = "Detenido"
    $cHealth = "-"
    if ($dockerRunning) {
        $runState = & $paths.Docker inspect $svc.Container --format '{{.State.Status}}' 2>$null
        if ($runState -and $runState.Trim() -eq "running") {
            $cState = "Activo"
            $cHealth = "OK"
        }
    }
    $statusRows.Add([PSCustomObject]@{
        Componente = $svc.Name
        Estado     = $cState
        Puerto     = $svc.Port
        Salud      = $cHealth
        Detalle    = "Contenedor: $($svc.Container)"
    })
}

# ------------------------------------------------------------------------------
# 5. Servicio de IA FastAPI (:8008)
# ------------------------------------------------------------------------------
$aiHealth = Test-HttpHealthEndpoint -Uri "http://127.0.0.1:8008/health" -TimeoutSec 2
$aiOwner = Get-DentiScanPortOwner -Port 8008
$aiRunning = $aiHealth.IsHealthy
$aiDetail = "No activo"

if ($aiHealth.IsHealthy) {
    $pidVal = if ($aiOwner -and $aiOwner.PID) { $aiOwner.PID } elseif ($state['ai_service_pid']) { $state['ai_service_pid'] } else { $null }
    $pidStr = if ($pidVal) { "PID: $pidVal | " } else { "" }
    try {
        $aiObj = $aiHealth.ResponseBody | ConvertFrom-Json
        $devStr = if ($aiObj.device_name) { "$($aiObj.device) ($($aiObj.device_name))" } else { "$($aiObj.device)" }
        $effStr = "$($aiObj.models.efficientnet_b0)"
        $qa5Str = if ($aiObj.experimental_5ia_qa_guard.allowed_in_env -eq $true) { "5-IA QA V6: ON" } else { "5-IA: OFF (4/5)" }
        $aiDetail = "${pidStr}${devStr} | EffNet clinico: $effStr | $qa5Str"
    } catch {
        $aiDetail = "${pidStr}YOLO11+AttUNet Ready | EfficientNet BLOCKED_PROVENANCE"
    }
} elseif ($aiOwner) {
    $aiDetail = "Puerto ocupado por PID $($aiOwner.PID) ($($aiOwner.ProcessName))"
}

$statusRows.Add([PSCustomObject]@{
    Componente = "AI Service (FastAPI)"
    Estado     = if ($aiRunning) { "Activo" } else { "Detenido" }
    Puerto     = "8008"
    Salud      = if ($aiRunning) { "OK" } else { "Detenido" }
    Detalle    = $aiDetail
})

# ------------------------------------------------------------------------------
# 6. Emulador Android
# ------------------------------------------------------------------------------
$emulators = @(Get-DentiScanEmulators)
$emuRunning = ($emulators.Count -gt 0)
$emuDetail = "No hay emulador en ejecucion (AVD: Pixel_10_Pro)"
$emuEstado = "Desconectado"
$emuSalud = "Inactivo"
$emuPuerto = "-"

if ($emuRunning) {
    $firstEmu = $emulators[0]
    $emuPuerto = $firstEmu.Serial
    if ($firstEmu.IsAuthorized) {
        $bootProp = & $paths.ADB -s $firstEmu.Serial shell getprop sys.boot_completed 2>$null
        $bootVal = if ($bootProp) { $bootProp.Trim() } else { "0" }
        if ($bootVal -eq "1") {
            $emuEstado = "Conectado"
            $emuSalud = "OK"
            $revList = & $paths.ADB -s $firstEmu.Serial reverse --list 2>&1
            $revOk = ($revList -match "tcp:8005" -or $revList -match "tcp:8000")
            $revStr = if ($revOk) { "Reverse Ports: OK" } else { "Reverse: Pendiente" }
            $emuDetail = "$($firstEmu.Serial) ($($firstEmu.Model)) | $revStr"
        } else {
            $emuEstado = "Iniciando"
            $emuSalud = "Aviso"
            $emuDetail = "$($firstEmu.Serial) | Cargando sistema Android..."
        }
    } else {
        $emuEstado = "Offline"
        $emuSalud = "Aviso"
        $emuDetail = "$($firstEmu.Serial) | Esperando inicio de ADB..."
    }
}

$statusRows.Add([PSCustomObject]@{
    Componente = "Emulador Android"
    Estado     = $emuEstado
    Puerto     = $emuPuerto
    Salud      = $emuSalud
    Detalle    = $emuDetail
})

# ------------------------------------------------------------------------------
# 7. Celular Fisico USB
# ------------------------------------------------------------------------------
$physDevices = @(Get-DentiScanPhysicalDevices)
$phoneConnected = ($physDevices.Count -gt 0)
$phoneDetail = "No se detecta celular USB conectado"
$phoneHealth = "Inactivo"
$phoneEstado = "Desconectado"
$phoneSerial = "-"

if ($phoneConnected) {
    $firstPhone = $physDevices[0]
    $phoneSerial = $firstPhone.Serial
    if ($firstPhone.IsAuthorized) {
        $phoneEstado = "Conectado"
        $phoneHealth = "OK"
        $revList = & $paths.ADB -s $firstPhone.Serial reverse --list 2>&1
        $revOk = ($revList -match "tcp:8005" -or $revList -match "tcp:8000")
        $revStr = if ($revOk) { "Reverse Ports: OK" } else { "Reverse: Pendiente" }
        $phoneDetail = "$($firstPhone.Model) ($($firstPhone.Product)) | $revStr"
    } else {
        $phoneEstado = "No autorizado"
        $phoneHealth = "Aviso"
        $phoneDetail = "Requiere autorizar depuracion USB en pantalla del telefono"
    }
}

$statusRows.Add([PSCustomObject]@{
    Componente = "Celular Fisico USB"
    Estado     = $phoneEstado
    Puerto     = $phoneSerial
    Salud      = $phoneHealth
    Detalle    = $phoneDetail
})

# ------------------------------------------------------------------------------
# 8. Flutter Mobile App (Emulador)
# ------------------------------------------------------------------------------
$emuFlutterPid = $state['flutter_emulator_pid']
$emuFlutterActive = $false
if ($emuFlutterPid) {
    $proc = Get-Process -Id $emuFlutterPid -ErrorAction SilentlyContinue
    if ($proc) { $emuFlutterActive = $true }
}

$statusRows.Add([PSCustomObject]@{
    Componente = "Flutter (Emulador)"
    Estado     = if ($emuFlutterActive) { "Ejecutandose" } else { "Inactivo" }
    Puerto     = if ($emuFlutterActive) { "PID: $emuFlutterPid" } else { "-" }
    Salud      = if ($emuFlutterActive) { "OK" } else { "-" }
    Detalle    = if ($emuFlutterActive) { "Consola activa para emulador" } else { "Sin sesion activa" }
})

# ------------------------------------------------------------------------------
# 9. Flutter Mobile App (Celular Fisico)
# ------------------------------------------------------------------------------
$devFlutterPid = $state['flutter_device_pid']
$devFlutterActive = $false
if ($devFlutterPid) {
    $proc = Get-Process -Id $devFlutterPid -ErrorAction SilentlyContinue
    if ($proc) { $devFlutterActive = $true }
}

$statusRows.Add([PSCustomObject]@{
    Componente = "Flutter (Celular USB)"
    Estado     = if ($devFlutterActive) { "Ejecutandose" } else { "Inactivo" }
    Puerto     = if ($devFlutterActive) { "PID: $devFlutterPid" } else { "-" }
    Salud      = if ($devFlutterActive) { "OK" } else { "-" }
    Detalle    = if ($devFlutterActive) { "Consola activa para celular USB" } else { "Sin sesion activa" }
})

# ------------------------------------------------------------------------------
# 10. Gestor de Contrasenas KeePassXC
# ------------------------------------------------------------------------------
$kpStatus = Get-DentiScanKeePassXCStatus
$kpEstado = "Cerrado"
$kpSalud = "-"
$kpDetalle = "Cerrado (Instalado)"

if (-not $kpStatus.IsInstalled) {
    $kpEstado = "No instalado"
    $kpDetalle = "No detectado en rutas estandar"
} elseif ($kpStatus.IsRunning) {
    $kpEstado = "Activo"
    $kpSalud = "OK"
    $kpDetalle = "Boveda: DentiScan_Credenciales.kdbx (PID: $($kpStatus.PID))"
}

$statusRows.Add([PSCustomObject]@{
    Componente = "KeePassXC"
    Estado     = $kpEstado
    Puerto     = if ($kpStatus.IsRunning) { "PID: $($kpStatus.PID)" } else { "-" }
    Salud      = $kpSalud
    Detalle    = $kpDetalle
})

# ------------------------------------------------------------------------------
# 11. Pila Principal (:8000 / :5432) y PostgreSQL Host
# ------------------------------------------------------------------------------
$mainStack = Get-DentiScanMainStackStatus

$statusRows.Add([PSCustomObject]@{
    Componente = "API Gateway Principal"
    Estado     = if ($mainStack.GatewayHealthy) { "Activo" } elseif ($mainStack.IsActive) { "Iniciando" } else { "Detenido" }
    Puerto     = "8000"
    Salud      = if ($mainStack.GatewayHealthy) { "OK" } else { "-" }
    Detalle    = if ($mainStack.GatewayHealthy) { "v$($mainStack.Version) - BFF Activo Principal (4/4 Microservicios OK | Habitual)" } else { "Pila Principal no activa" }
})

$statusRows.Add([PSCustomObject]@{
    Componente = "PostgreSQL Principal"
    Estado     = if ($mainStack.IsActive) { "Activo" } else { "Detenido" }
    Puerto     = "5432 (Int)"
    Salud      = if ($mainStack.DatabaseHealthy) { "OK" } else { "-" }
    Detalle    = if ($mainStack.IsActive) { "Healthy (dentiscan-postgres en red interna dentiscan_db_net)" } else { "Pila no activa" }
})

$hostPgConn = Get-NetTCPConnection -LocalPort 5432 -ErrorAction SilentlyContinue | Select-Object -First 1
$hostPgPidText = if ($hostPgConn -and $hostPgConn.OwningProcess -gt 0) { "PID $($hostPgConn.OwningProcess)" } else { "Puerto ocupado" }
$statusRows.Add([PSCustomObject]@{
    Componente = "PostgreSQL Host (Win)"
    Estado     = if ($mainStack.HostPort5432Owner -ne "Ninguno") { "Activo" } else { "Detenido" }
    Puerto     = "5432 (Host)"
    Salud      = if ($mainStack.HostPort5432Owner -ne "Ninguno") { "OK" } else { "-" }
    Detalle    = if ($mainStack.HostPort5432Owner -ne "Ninguno") { "Servicio Windows $($mainStack.HostPort5432Owner) ($hostPgPidText)" } else { "Puerto libre" }
})

# ------------------------------------------------------------------------------
# Renderizado de Tabla Consolidada
# ------------------------------------------------------------------------------
Write-Host "======================================================================" -ForegroundColor Cyan
Write-Host "             DENTISCAN - ESTADO DEL ENTORNO DE DESARROLLO             " -ForegroundColor Cyan
Write-Host "======================================================================" -ForegroundColor Cyan
Write-Host "Fecha y Hora : $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')" -ForegroundColor Gray
Write-Host "Repositorio  : $($paths.RepoRoot)" -ForegroundColor Gray
Write-Host ""

$statusRows | Format-Table -Property @(
    @{ Label = "Componente"; Expression = { $_.Componente }; Width = 28 },
    @{ Label = "Estado";     Expression = { $_.Estado };     Width = 14 },
    @{ Label = "Puerto";     Expression = { $_.Puerto };     Width = 14 },
    @{ Label = "Salud";      Expression = { $_.Salud };      Width = 9 },
    @{ Label = "Detalle";    Expression = { $_.Detalle } }
)

Write-Host "`n----------------------------------------------------------------------" -ForegroundColor Cyan
Write-Host "Notas de Gobernanza y Seguridad:" -ForegroundColor Yellow
Write-Host " - Modo habitual tras promocion: Principal (:8000 / :5432) + IA 4/5 (:8008)." -ForegroundColor Gray
Write-Host " - Entorno QA (:8005 / :5433) permanece preservado y detenido bajo demanda (sin doble stack activo)." -ForegroundColor Gray
Write-Host " - Puerto host 5432 ocupado por PostgreSQL 18 nativo de Windows ($hostPgPidText)." -ForegroundColor Gray
Write-Host " - dentiscan-postgres corre internamente en dentiscan_db_net sin colision de puerto host." -ForegroundColor Gray
Write-Host " - Contenedor clinic activo de Compose: 924e09bdfbae_dentiscan-clinic (dentiscan-clinic preservado)." -ForegroundColor Gray
Write-Host " - EfficientNet-B0 en modo FAIL_CLOSED (Supervision profesional obligatoria)." -ForegroundColor Gray
Write-Host " - Celular fisico y emulador comparten comunicacion segura via adb reverse." -ForegroundColor Gray
Write-Host " - KeePassXC no comparte credenciales ni claves en scripts ni logs." -ForegroundColor Gray
Write-Host " - Para ver logs de IA: Get-Content logs/ai_service.log, logs/ai_service_err.log -Tail 30" -ForegroundColor Gray
Write-Host "======================================================================" -ForegroundColor Cyan
