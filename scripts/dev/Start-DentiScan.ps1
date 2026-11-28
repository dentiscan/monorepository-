# ==============================================================================
# Start-DentiScan.ps1
# Lanzador Unificado Habitual (Principal :8000) con Aislamiento QA (:8005)
# ==============================================================================

[CmdletBinding()]
param(
    [ValidateSet('Main', 'Emulator', 'Device', 'QA', 'EmulatorQA', 'DeviceQA', 'KeePassXC', 'Inventory', 'ResetDentist')]
    [string]$Action,

    [ValidateSet('Main', 'QA')]
    [string]$Mode = 'Main',

    [string]$DeviceSerial,
    [int]$EmulatorTimeout = 300,
    [switch]$WithKeePassXC,
    [switch]$DisableExperimental5IA,
    [switch]$DryRun,
    [switch]$NonInteractive
)

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
if (-not $scriptDir) { $scriptDir = (Get-Location).Path }
Import-Module (Join-Path $scriptDir "DentiScanCommon.psm1") -Force -DisableNameChecking

$paths = Get-DentiScanPaths

if (-not $NonInteractive -and -not $PSBoundParameters.ContainsKey('Action') -and -not $PSBoundParameters.ContainsKey('Mode')) {
    Clear-Host
    Write-Host "======================================================================" -ForegroundColor Cyan
    Write-Host "           DENTISCAN - ADMINISTRADOR PRINCIPAL Y QA                   " -ForegroundColor Cyan
    Write-Host "======================================================================" -ForegroundColor Cyan
    Write-Host "Flujo Habitual (Stack Principal unico :8000 / :5432 + IA 4/5 :8008):`n" -ForegroundColor Gray
    Write-Host "  [1] Iniciar Stack Principal (:8000 / :5432) + IA Clinica 4/5 (:8008) [Habitual]" -ForegroundColor Green
    Write-Host "  [2] Ejecutar DentiScan Flutter en Emulador Android (Pixel 10 Pro) -> Principal (:8000)" -ForegroundColor White
    Write-Host "  [3] Ejecutar DentiScan Flutter en Celular Fisico USB -> Principal (:8000)" -ForegroundColor White
    Write-Host "`nEntorno QA / Investigacion 5-IA Aislado (Bajo demanda - detiene Principal sin perder datos):" -ForegroundColor Yellow
    Write-Host "  [4] Iniciar Backend QA (:8005 / :5433) + IA 5-IA V6 (:8008)" -ForegroundColor Yellow
    Write-Host "  [5] Ejecutar Flutter Emulador en modo QA Experimental 5-IA (:8005)" -ForegroundColor Yellow
    Write-Host "`nSeguridad, Credenciales y Diagnostico:" -ForegroundColor Cyan
    Write-Host "  [6] Abrir KeePassXC (Gestor de Contrasenas)" -ForegroundColor Cyan
    Write-Host "  [7] Consultar Inventario de Credenciales (Excel / KeePassXC)" -ForegroundColor Cyan
    Write-Host "  [8] Restablecer contrasena Odontologo (KeePassXC)" -ForegroundColor Magenta
    Write-Host "  [9] Consultar Estado Completo de Servicios" -ForegroundColor Cyan
    Write-Host "  [0] Salir" -ForegroundColor Gray
    Write-Host ""

    $choice = (Read-Host "Ingrese una opcion [0-9]").Trim()
    switch ($choice) {
        '1' { $Action = 'Main';       $Mode = 'Main' }
        '2' { $Action = 'Emulator';   $Mode = 'Main' }
        '3' { $Action = 'Device';     $Mode = 'Main' }
        '4' { $Action = 'QA';         $Mode = 'QA' }
        '5' { $Action = 'EmulatorQA'; $Mode = 'QA' }
        '6' { $Action = 'KeePassXC' }
        '7' { $Action = 'Inventory' }
        '8' { $Action = 'ResetDentist' }
        '9' { & (Join-Path $scriptDir "Get-DentiScanStatus.ps1"); return }
        default { Write-DentiScanLog "Operacion cancelada." -Level INFO; return }
    }
} elseif (-not $Action) {
    $Action = $Mode
}

if ($Action -in @('QA', 'EmulatorQA', 'DeviceQA')) { $Mode = 'QA' }
$useExperimental5IA = ($Mode -eq 'QA') -and (-not $DisableExperimental5IA)

Write-DentiScanLog "Ejecutando accion: $Action (Modo: $Mode, 5-IA=$useExperimental5IA, DryRun: $DryRun)..." -Level STEP

if ($Action -in @('Main', 'QA')) {
    $ok = Ensure-DentiScanBackendReady -Mode $Mode -EnableExperimental5IA:$useExperimental5IA -DryRun:$DryRun -NonInteractive:$NonInteractive
    if (-not $ok -and -not $DryRun) { exit 1 }
    if (-not $DryRun) { & (Join-Path $scriptDir "Get-DentiScanStatus.ps1") }
    return
}

if ($Action -in @('Emulator', 'EmulatorQA')) {
    $ready = Ensure-DentiScanBackendReady -Mode $Mode -EnableExperimental5IA:$useExperimental5IA -DryRun:$DryRun -NonInteractive:$NonInteractive
    if (-not $ready -and -not $DryRun) { exit 1 }

    $emuSerial = if ($DryRun) { "emulator-5554" } else { Start-DentiScanEmulator -AvdName "Pixel_10_Pro" -TimeoutSeconds $EmulatorTimeout -Mode $Mode }
    if (-not $emuSerial) { exit 1 }
    Start-DentiScanFlutterSession -Target Emulator -DeviceSerial $emuSerial -Mode $Mode -EnableExperimental5IA:$useExperimental5IA -DryRun:$DryRun | Out-Null
    return
}

if ($Action -in @('Device', 'DeviceQA')) {
    $ready = Ensure-DentiScanBackendReady -Mode $Mode -EnableExperimental5IA:$useExperimental5IA -DryRun:$DryRun -NonInteractive:$NonInteractive
    if (-not $ready -and -not $DryRun) { exit 1 }

    $selectedSerial = if ($DryRun) {
        "device-usb-dryrun"
    } else {
        $physDevices = @(Get-DentiScanPhysicalDevices)
        if ($physDevices.Count -eq 0) { Write-DentiScanLog "No se detecto celular USB." -Level ERROR; return }
        $targetDev = $physDevices[0]
        if (-not $targetDev.IsAuthorized) { Write-DentiScanLog "Autorice depuracion USB en el dispositivo." -Level ERROR; return }
        Set-DentiScanDeviceReversePorts -DeviceSerial $targetDev.Serial -Mode $Mode | Out-Null
        $targetDev.Serial
    }
    Start-DentiScanFlutterSession -Target Device -DeviceSerial $selectedSerial -Mode $Mode -EnableExperimental5IA:$useExperimental5IA -DryRun:$DryRun | Out-Null
    return
}

if ($Action -eq 'KeePassXC') { Start-DentiScanKeePassXC -DryRun:$DryRun | Out-Null; return }
if ($Action -eq 'Inventory') {
    $invCmd = @((Join-Path $paths.RepoRoot "ARANQUE RAPIDO\INVENTARIO_CREDENCIALES.cmd"), (Join-Path $paths.RepoRoot "INVENTARIO_CREDENCIALES.cmd"), "C:\Project\DentiScan_Secure\INVENTARIO_CREDENCIALES.cmd") | Where-Object { Test-Path $_ } | Select-Object -First 1
    if ($invCmd) {
        if ($DryRun) { Write-DentiScanLog "[DryRun] Se consultaria $invCmd status" -Level INFO }
        else { & cmd.exe /c "`"$invCmd`" status" }
    }
    return
}
if ($Action -eq 'ResetDentist') {
    $dialogPy = Join-Path $paths.RepoRoot "scratch\secure_password_dialog.py"
    if (Test-Path $dialogPy) {
        if ($DryRun) { Write-DentiScanLog "[DryRun] Se lanzaria $dialogPy" -Level INFO; return }
        & $paths.Python $dialogPy
        return
    }
    if (-not $DryRun) { & (Join-Path $scriptDir "Reset-DentiScanDentistPassword.ps1") }
    return
}
