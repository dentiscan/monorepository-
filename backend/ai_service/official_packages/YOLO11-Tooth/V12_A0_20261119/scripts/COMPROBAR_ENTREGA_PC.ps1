# Verificacion de integridad; Windows PowerShell 5.1 y PowerShell 7.
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$mfPath = Join-Path $root 'MANIFIESTO_INSTALACION.json'
if (!(Test-Path -LiteralPath $mfPath)) { throw 'No existe MANIFIESTO_INSTALACION.json. La entrega no fue instalada por el instalador.' }
$m = Get-Content -LiteralPath $mfPath -Raw -Encoding UTF8 | ConvertFrom-Json
$count=0
foreach ($file in $m.archivos) {
    $rel = [string]$file.ruta_relativa
    $path = Join-Path $root ($rel.Replace('/', [IO.Path]::DirectorySeparatorChar))
    if (!(Test-Path -LiteralPath $path -PathType Leaf)) { throw "Archivo faltante: $rel" }
    $real = (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash.ToLowerInvariant()
    if ($real -ne ([string]$file.sha256).ToLowerInvariant()) { throw "HASH incorrecto: $rel" }
    $count++
}
Write-Host "Verificacion OK: $count archivos sin cambios." -ForegroundColor Green
Write-Host 'El resultado no reemplaza pruebas reales de inferencia ni validacion clinica.'
