# ==============================================================================
# Test-DentiScanSyntax.ps1
# Validador de Sintaxis AST para Scripts de Administracion DentiScan
# ==============================================================================

[CmdletBinding()]
param()

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
if (-not $scriptDir) { $scriptDir = (Get-Location).Path }
$repoRoot = (Resolve-Path (Join-Path $scriptDir "..\..")).Path

$files = @(
    (Join-Path $scriptDir "Start-DentiScan.ps1"),
    (Join-Path $scriptDir "Stop-DentiScan.ps1"),
    (Join-Path $scriptDir "Get-DentiScanStatus.ps1"),
    (Join-Path $scriptDir "DentiScanCommon.psm1"),
    (Join-Path $scriptDir "Reset-DentiScanDentistPassword.ps1"),
    (Join-Path $repoRoot "scratch\secure_password_terminal.ps1")
)

$allPassed = $true

Write-Host "======================================================================" -ForegroundColor Cyan
Write-Host "       DENTISCAN - VALIDACION AST DE SINTAXIS POWERSHELL 5.1          " -ForegroundColor Cyan
Write-Host "======================================================================" -ForegroundColor Cyan

foreach ($file in $files) {
    $tokens = $null
    $errors = $null

    [System.Management.Automation.Language.Parser]::ParseFile(
        $file,
        [ref]$tokens,
        [ref]$errors
    ) | Out-Null

    $relPath = $file.Replace($repoRoot, "").TrimStart("\/")

    if ($errors.Count -gt 0) {
        $allPassed = $false
        Write-Host " [FAIL] $relPath ($($errors.Count) errores)" -ForegroundColor Red
        foreach ($err in $errors) {
            Write-Host "        Linea $($err.Extent.StartLineNumber): $($err.Message)" -ForegroundColor Red
        }
    } else {
        Write-Host " [PASS] $relPath (0 errores de sintaxis)" -ForegroundColor Green
    }
}

Write-Host "======================================================================" -ForegroundColor Cyan

if (-not $allPassed) {
    throw "Se detectaron errores de sintaxis en los scripts."
}

