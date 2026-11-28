# Verificacion portable de integridad SHA-256 para YOLO11-Findings (V29_A2_20261125)
$ErrorActionPreference = 'Stop'

$root = Split-Path -Parent $PSScriptRoot
$manifestTxtPath = Join-Path $root 'MANIFEST_SHA256.txt'
$installJsonPath = Join-Path $root 'MANIFIESTO_INSTALACION.json'

if (!(Test-Path -LiteralPath $manifestTxtPath -PathType Leaf)) {
    throw "No existe MANIFEST_SHA256.txt en $root"
}
if (!(Test-Path -LiteralPath $installJsonPath -PathType Leaf)) {
    throw "No existe MANIFIESTO_INSTALACION.json en $root"
}

$verifiedTxt = 0
foreach ($rawLine in Get-Content -LiteralPath $manifestTxtPath -Encoding UTF8) {
    $line = $rawLine.Trim()
    if ([string]::IsNullOrWhiteSpace($line)) { continue }
    $parts = $line -split '\s{2,}', 2
    if ($parts.Count -ne 2) {
        throw "Formato invalido en MANIFEST_SHA256.txt: $line"
    }
    $expectedHash = $parts[0].Trim().ToLowerInvariant()
    $relPosix = $parts[1].Trim()
    if ($relPosix -eq 'MANIFEST_SHA256.txt') {
        throw 'MANIFEST_SHA256.txt no debe incluirse a si mismo.'
    }
    $targetPath = Join-Path $root ($relPosix.Replace('/', [IO.Path]::DirectorySeparatorChar))
    if (!(Test-Path -LiteralPath $targetPath -PathType Leaf)) {
        throw "Archivo faltante listado en MANIFEST_SHA256.txt: $relPosix"
    }
    $actualHash = (Get-FileHash -LiteralPath $targetPath -Algorithm SHA256).Hash.ToLowerInvariant()
    if ($actualHash -ne $expectedHash) {
        throw "SHA-256 incorrecto en MANIFEST_SHA256.txt para: $relPosix"
    }
    $verifiedTxt++
}

$manifestJson = Get-Content -LiteralPath $installJsonPath -Raw -Encoding UTF8 | ConvertFrom-Json
$verifiedJson = 0
foreach ($entry in $manifestJson.archivos_carga_util) {
    $relPosix = [string]$entry.ruta_relativa
    $targetPath = Join-Path $root ($relPosix.Replace('/', [IO.Path]::DirectorySeparatorChar))
    if (!(Test-Path -LiteralPath $targetPath -PathType Leaf)) {
        throw "Archivo faltante segun MANIFIESTO_INSTALACION.json: $relPosix"
    }
    $item = Get-Item -LiteralPath $targetPath
    if ($item.Length -ne [int64]$entry.tamano_bytes) {
        throw "Tamano incorrecto segun MANIFIESTO_INSTALACION.json: $relPosix"
    }
    $actualHash = (Get-FileHash -LiteralPath $targetPath -Algorithm SHA256).Hash.ToLowerInvariant()
    if ($actualHash -ne ([string]$entry.sha256).ToLowerInvariant()) {
        throw "SHA-256 incorrecto en MANIFIESTO_INSTALACION.json para: $relPosix"
    }
    $verifiedJson++
}

$ckptTarget = Join-Path $root 'modelo\best.pt'
$ckptHash = (Get-FileHash -LiteralPath $ckptTarget -Algorithm SHA256).Hash.ToLowerInvariant()
if ($ckptHash -ne '68ffd63c0e157ae8dceedb375a674d58f30789ee552b30fbe1ae92b77a522de5') {
    throw "Hash del checkpoint oficial no coincide: $ckptHash"
}

Write-Host "VERIFICACION INTEGRIDAD OK | MANIFEST_SHA256=$verifiedTxt archivos | MANIFIESTO_INSTALACION=$verifiedJson archivos | Checkpoint=$ckptHash" -ForegroundColor Green
Write-Host "Estado tecnico: $($manifestJson.standardized_statuses.technical_status) | Implementacion: $($manifestJson.standardized_statuses.implementation_status)"
