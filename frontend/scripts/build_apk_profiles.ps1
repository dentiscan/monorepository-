# ==============================================================================
# build_apk_profiles.ps1 — Compilacion diferenciada DentiScan V10
# ==============================================================================
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [ValidateSet('local-dev', 'qa-5ia', 'cloud-demo-https', 'cloud-demo-5ia', 'cloud-standard-protected', 'verify-release', 'verify-release-5ia')]
    [string]$Profile,

    [string]$HttpsBaseUrl = ""
)

$ErrorActionPreference = 'Stop'
$frontendDir = Split-Path -Parent $PSScriptRoot
Push-Location $frontendDir
$prevEap = $ErrorActionPreference
try {
    $ErrorActionPreference = 'Continue'
    switch ($Profile) {
        'local-dev' {
            flutter build apk --debug --dart-define=DENTISCAN_PROFILE=local --dart-define=DENTISCAN_EXPERIMENTAL_5IA_QA=false
        }
        'qa-5ia' {
            flutter build apk --debug --dart-define=DENTISCAN_PROFILE=qa --dart-define=API_BASE_URL=http://10.0.2.2:8005 --dart-define=DENTISCAN_ENV=testing --dart-define=DENTISCAN_EXPERIMENTAL_5IA_QA=true
        }
        'cloud-demo-https' {
            if (-not $HttpsBaseUrl.StartsWith("https://")) { throw "Se requiere HttpsBaseUrl con esquema https:// real." }
            flutter build apk --release --android-project-arg dentiscan.httpsOnly=true --dart-define=DENTISCAN_PROFILE=cloud-demo --dart-define=API_BASE_URL=$HttpsBaseUrl --dart-define=DENTISCAN_ENV=production --dart-define=DENTISCAN_EXPERIMENTAL_5IA_QA=false --dart-define=DENTISCAN_CLOUD_RESEARCH_5IA_OPT_IN=false
        }
        'cloud-demo-5ia' {
            if (-not $HttpsBaseUrl.StartsWith("https://")) { throw "Se requiere HttpsBaseUrl con esquema https:// real." }
            flutter build apk --release --android-project-arg dentiscan.httpsOnly=true --dart-define=DENTISCAN_PROFILE=cloud-demo-5ia --dart-define=API_BASE_URL=$HttpsBaseUrl --dart-define=DENTISCAN_ENV=production --dart-define=DENTISCAN_EXPERIMENTAL_5IA_QA=false --dart-define=DENTISCAN_CLOUD_RESEARCH_5IA_OPT_IN=true
        }
        'cloud-standard-protected' {
            if (-not $HttpsBaseUrl.StartsWith("https://")) { throw "Se requiere HttpsBaseUrl con esquema https:// real." }
            flutter build apk --release --android-project-arg dentiscan.httpsOnly=true --dart-define=DENTISCAN_PROFILE=cloud-standard --dart-define=API_BASE_URL=$HttpsBaseUrl --dart-define=DENTISCAN_ENV=production --dart-define=DENTISCAN_EXPERIMENTAL_5IA_QA=false --dart-define=DENTISCAN_CLOUD_RESEARCH_5IA_OPT_IN=false
        }
        'verify-release' {
            # Compilacion tecnica de verificacion local sin URL productiva real
            flutter build apk --release --android-project-arg dentiscan.httpsOnly=true --dart-define=DENTISCAN_PROFILE=verify-release --dart-define=API_BASE_URL=https://demo-pendiente.example.invalid --dart-define=DENTISCAN_ENV=production --dart-define=DENTISCAN_EXPERIMENTAL_5IA_QA=false --dart-define=DENTISCAN_CLOUD_RESEARCH_5IA_OPT_IN=false
        }
        'verify-release-5ia' {
            # Compilacion tecnica de verificacion perfil cloud-demo-5ia (sin emitir APK publico final)
            flutter build apk --release --android-project-arg dentiscan.httpsOnly=true --dart-define=DENTISCAN_PROFILE=cloud-demo-5ia --dart-define=API_BASE_URL=https://demo-pendiente.example.invalid --dart-define=DENTISCAN_ENV=production --dart-define=DENTISCAN_EXPERIMENTAL_5IA_QA=false --dart-define=DENTISCAN_CLOUD_RESEARCH_5IA_OPT_IN=true
        }
    }
    if ($LASTEXITCODE -ne 0) {
        throw "flutter build apk failed with exit code $LASTEXITCODE"
    }
} finally {
    $ErrorActionPreference = $prevEap
    Pop-Location
}
