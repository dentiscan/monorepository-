# ==============================================================================
# DentiScanAWS.Common.psm1
# Modulo comun PowerShell 5.1 para administracion autonoma de DentiScan en AWS
# Reglas permanentes:
#  - Perfil fijo 'dentiscan', region fija 'us-east-1', cuenta fijada por SHA-256
#  - Cero llaves IAM permanentes, cero contraseñas en texto plano o logs
#  - Resolucion explicita de Git Bash (nunca WSL bash.exe)
#  - Contrastado contra recursos vivos AWS + estado atomico local + bloqueo PID
# ==============================================================================

Set-StrictMode -Off

function Get-SafeProp {
    param($Obj, [string]$Name, $Default = $null)
    if ($null -eq $Obj) { return $Default }
    if ($Obj -is [System.Collections.IDictionary]) {
        if ($Obj.Contains($Name)) { return $Obj[$Name] }
        return $Default
    }
    $prop = $Obj.PSObject.Properties[$Name]
    if ($prop) { return $prop.Value }
    return $Default
}

$script:AUTHORIZED_ACCOUNT_SHA256 = "2da2336d3493485094fb37561e0d3b14eb26d7017bb44d43c51e194c376b660a"
$script:AWS_PROFILE = "dentiscan"
$script:AWS_REGION = "us-east-1"
$script:PROJECT_TAGS = @("dentiscan-v13-demo", "dentiscan-v12-demo", "dentiscan-v11-demo")
$script:DEFAULT_PROJECT_TAG = "dentiscan-v13-demo"
$script:MANAGED_BY = "dentiscan-v13"
$script:MIN_CREDITS_FLOOR_USD = 20.0
$script:EXPECTED_APK_SHA256 = "ed4a0112321a2ecf5cf4b1a251e3437bc47a6bdedbecaba8f39848859a847f38"
$script:CLOUD_DOMAIN = "dentiscan-peru.duckdns.org"
$script:CLOUD_URL = "https://dentiscan-peru.duckdns.org"
$script:PERU_TZ_OFFSET_HOURS = -5

function Resolve-DentiScanRepoRoot {
    [CmdletBinding()]
    param([string]$HintDir)

    if ($env:DENTISCAN_REPO_ROOT -and (Test-Path (Join-Path $env:DENTISCAN_REPO_ROOT "deploy\aws\docker-compose.cloud.yml"))) {
        return (Resolve-Path $env:DENTISCAN_REPO_ROOT).Path
    }
    $probe = if ($HintDir) { $HintDir } elseif ($PSScriptRoot) { $PSScriptRoot } else { (Get-Location).Path }
    $probe = (Resolve-Path $probe).Path
    while ($probe) {
        if ((Test-Path (Join-Path $probe "deploy\aws\docker-compose.cloud.yml")) -and (Test-Path (Join-Path $probe "backend\ai_service"))) {
            return $probe
        }
        $parent = Split-Path -Parent $probe
        if (-not $parent -or $parent -eq $probe) { break }
        $probe = $parent
    }
    return (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
}

function Resolve-GitBashExecutable {
    [CmdletBinding()]
    param()

    $candidates = @(
        "$env:ProgramFiles\Git\bin\bash.exe",
        "$env:ProgramFiles\Git\usr\bin\bash.exe",
        "${env:ProgramFiles(x86)}\Git\bin\bash.exe",
        "C:\Program Files\Git\bin\bash.exe",
        "C:\Program Files\Git\usr\bin\bash.exe"
    )
    $pathBash = Get-Command bash.exe -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source -ErrorAction SilentlyContinue
    if ($pathBash) { $candidates += $pathBash }

    foreach ($cand in $candidates) {
        if (-not $cand -or -not (Test-Path $cand)) { continue }
        $lower = $cand.ToLowerInvariant()
        if ($lower -like "*\system32\bash.exe" -or $lower -like "*\windowsapps\bash.exe") {
            continue
        }
        if ($lower -like "*\git\*") {
            return $cand
        }
    }
    return $null
}

function Resolve-AWSPythonExecutable {
    [CmdletBinding()]
    param([string]$RepoRoot)

    $secureVenvPy = "C:\Project\DentiScan_Secure\.aws_ops_venv\Scripts\python.exe"
    $candidates = @(
        $secureVenvPy,
        (Join-Path $RepoRoot "deploy\aws\.venv\Scripts\python.exe"),
        (Join-Path $RepoRoot "backend\ai_service\.venv\Scripts\python.exe")
    )
    $sysPy = Get-Command python.exe -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source -ErrorAction SilentlyContinue
    if ($sysPy) { $candidates += $sysPy }
    if (Test-Path "C:\Users\bruce\AppData\Local\Programs\Python\Python312\python.exe") {
        $candidates += "C:\Users\bruce\AppData\Local\Programs\Python\Python312\python.exe"
    }

    $fallbackPy = $null
    foreach ($py in ($candidates | Select-Object -Unique)) {
        if (-not $py -or -not (Test-Path $py)) { continue }
        if (-not $fallbackPy) { $fallbackPy = $py }
        try {
            $oldEA = $ErrorActionPreference
            $ErrorActionPreference = 'Continue'
            & $py -c "import sys, boto3, awscrt; sys.exit(0 if sys.version_info >= (3,10) else 1)" 2>$null | Out-Null
            $rc = $LASTEXITCODE
            $ErrorActionPreference = $oldEA
            if ($rc -eq 0) {
                return [PSCustomObject]@{ Path = $py; HasBoto3Crt = $true }
            }
        } catch {
            $ErrorActionPreference = 'Continue'
        }
    }
    return [PSCustomObject]@{ Path = $fallbackPy; HasBoto3Crt = $false }
}

function Get-DentiScanAWSPaths {
    [CmdletBinding()]
    param([string]$RepoRoot)

    if (-not $RepoRoot) { $RepoRoot = Resolve-DentiScanRepoRoot }
    $deployAwsDir = Join-Path $RepoRoot "deploy\aws"
    $stateDir = Join-Path $deployAwsDir "state"
    $secureDir = "C:\Project\DentiScan_Secure"

    $awsExe = @(
        "C:\Program Files\Amazon\AWSCLIV2\aws.exe",
        "C:\Program Files (x86)\Amazon\AWSCLIV2\aws.exe",
        (Get-Command aws.exe -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source -ErrorAction SilentlyContinue)
    ) | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1

    $sshExe = @(
        "C:\Windows\System32\OpenSSH\ssh.exe",
        "$env:ProgramFiles\Git\usr\bin\ssh.exe",
        (Get-Command ssh.exe -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source -ErrorAction SilentlyContinue)
    ) | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1

    $scpExe = @(
        "C:\Windows\System32\OpenSSH\scp.exe",
        "$env:ProgramFiles\Git\usr\bin\scp.exe",
        (Get-Command scp.exe -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source -ErrorAction SilentlyContinue)
    ) | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1

    $pyInfo = Resolve-AWSPythonExecutable -RepoRoot $RepoRoot
    $gitBash = Resolve-GitBashExecutable

    return [PSCustomObject]@{
        RepoRoot         = $RepoRoot
        ScriptsAwsDir    = Join-Path $RepoRoot "scripts\aws"
        DeployAwsDir     = $deployAwsDir
        StateDir         = $stateDir
        LockDir          = Join-Path $stateDir ".aws_ops.lock"
        DeployLockDir    = Join-Path $stateDir ".deploy.lock"
        ActiveRecordPath = Join-Path $stateDir "active_aws_deployment.json"
        OpsLogPath       = Join-Path $stateDir "aws_ops.log"
        SecureDir        = $secureDir
        DuckDnsDpapiPath = Join-Path $secureDir "duckdns_token.dpapi"
        CloudSecretsPath = Join-Path $secureDir "cloud_v18_secrets.dpapi"
        DemoViewerCmd    = Join-Path $secureDir "VER_CUENTAS_DEMO_V18.cmd"
        ApkV16Path       = Join-Path $RepoRoot "docs\entrega\V16\DentiScan_Cloud_Android_V16.apk"
        SampleImagesDir  = Join-Path $deployAwsDir "seed\sample_images"
        AwsCli           = $awsExe
        GitBash          = $gitBash
        SshExe           = $sshExe
        ScpExe           = $scpExe
        Python           = $pyInfo.Path
        PythonHasBotoCrt = $pyInfo.HasBoto3Crt
        CloudDomain      = $script:CLOUD_DOMAIN
        CloudUrl         = $script:CLOUD_URL
        Profile          = $script:AWS_PROFILE
        Region           = $script:AWS_REGION
    }
}

function ConvertTo-GitBashPath {
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)][string]$WindowsPath)

    $full = $WindowsPath -replace '\\', '/'
    if ($full -match '^([A-Za-z]):/(.*)$') {
        return "/" + $matches[1].ToLowerInvariant() + "/" + $matches[2]
    }
    return $full
}

function Protect-SanitizedText {
    [CmdletBinding()]
    param([string]$Text)

    if (-not $Text) { return "" }
    $out = $Text -replace '(?i)(token=)[^&\s"'']+', '$1***REDACTED***'
    $out = $out -replace '(?i)(password|jwt_secret|secret_key|internal_service_secret)\s*[:=]\s*[^\s,;]+', '$1=***REDACTED***'
    return $out
}

function Write-DentiScanAWSLog {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$Message,
        [ValidateSet('INFO', 'STEP', 'WARN', 'ERROR', 'SUCCESS')][string]$Level = 'INFO',
        [string]$LogFile
    )

    $safe = Protect-SanitizedText -Text $Message
    $ts = (Get-Date).ToString("yyyy-MM-dd HH:mm:ss")
    $color = switch ($Level) {
        'STEP'    { 'Cyan' }
        'WARN'    { 'Yellow' }
        'ERROR'   { 'Red' }
        'SUCCESS' { 'Green' }
        default   { 'White' }
    }
    Write-Host "[$ts] [$Level] $safe" -ForegroundColor $color
    if ($LogFile) {
        try {
            $dir = Split-Path -Parent $LogFile
            if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
            Add-Content -Path $LogFile -Value "[$ts] [$Level] $safe" -Encoding UTF8
        } catch {}
    }
}

function Format-DentiScanTimestamps {
    [CmdletBinding()]
    param(
        [string]$CreatedAtUtc,
        [string]$ExpiresAtUtc
    )

    $nowUtc = (Get-Date).ToUniversalTime()
    $createdUtcStr = $CreatedAtUtc
    $createdPeStr = "-"
    $expiresUtcStr = $ExpiresAtUtc
    $expiresPeStr = "-"
    $remainingStr = "Desconocido"
    $isExpired = $false

    if ($CreatedAtUtc) {
        try {
            $dtC = [DateTimeOffset]::Parse($CreatedAtUtc, [System.Globalization.CultureInfo]::InvariantCulture).UtcDateTime
            $createdUtcStr = $dtC.ToString("yyyy-MM-dd HH:mm:ss 'UTC'")
            $createdPeStr = $dtC.AddHours($script:PERU_TZ_OFFSET_HOURS).ToString("yyyy-MM-dd HH:mm:ss 'PET (UTC-5)'")
        } catch {}
    }
    if ($ExpiresAtUtc) {
        try {
            $dtE = [DateTimeOffset]::Parse($ExpiresAtUtc, [System.Globalization.CultureInfo]::InvariantCulture).UtcDateTime
            $expiresUtcStr = $dtE.ToString("yyyy-MM-dd HH:mm:ss 'UTC'")
            $expiresPeStr = $dtE.AddHours($script:PERU_TZ_OFFSET_HOURS).ToString("yyyy-MM-dd HH:mm:ss 'PET (UTC-5)'")
            $diff = $dtE - $nowUtc
            if ($diff.TotalSeconds -le 0) {
                $isExpired = $true
                $remainingStr = "EXPIRADO (auto-retirada en curso o pendiente)"
            } else {
                $remainingStr = "{0}h {1}m {2}s" -f [int][Math]::Floor($diff.TotalHours), $diff.Minutes, $diff.Seconds
            }
        } catch {}
    }
    return [PSCustomObject]@{
        CreatedUtc  = $createdUtcStr
        CreatedPeru = $createdPeStr
        ExpiresUtc  = $expiresUtcStr
        ExpiresPeru = $expiresPeStr
        Remaining   = $remainingStr
        IsExpired   = $isExpired
    }
}

function Get-MaskedAccountId {
    [CmdletBinding()]
    param([string]$AccountId)

    if (-not $AccountId -or $AccountId.Length -lt 8) { return "****" }
    return "{0}****{1}" -f $AccountId.Substring(0, 4), $AccountId.Substring($AccountId.Length - 4, 4)
}

function Get-StringSha256Hex {
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)][string]$Value)

    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $bytes = [System.Text.Encoding]::UTF8.GetBytes($Value)
        $hash = $sha.ComputeHash($bytes)
        return ([System.BitConverter]::ToString($hash) -replace '-', '').ToLowerInvariant()
    } finally {
        $sha.Dispose()
    }
}

function Get-FileSha256Hex {
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)][string]$Path)

    $sha = [System.Security.Cryptography.SHA256]::Create()
    $fs = [System.IO.File]::OpenRead($Path)
    try {
        $hash = $sha.ComputeHash($fs)
        return ([System.BitConverter]::ToString($hash) -replace '-', '').ToLowerInvariant()
    } finally {
        $fs.Dispose()
        $sha.Dispose()
    }
}

function Enter-DentiScanAWSLock {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$LockDir,
        [Parameter(Mandatory = $true)][string]$Operation,
        [string]$DeploymentId = ""
    )

    $parent = Split-Path -Parent $LockDir
    if (-not (Test-Path $parent)) { New-Item -ItemType Directory -Force -Path $parent | Out-Null }

    $pidFile = Join-Path $LockDir "pid.json"
    $acquired = $false
    try {
        [System.IO.Directory]::CreateDirectory($LockDir) | Out-Null
        if (Test-Path $pidFile) {
            throw "LOCK_EXISTS"
        }
        $acquired = $true
    } catch {
        if (Test-Path $pidFile) {
            try {
                $info = Get-Content -Path $pidFile -Raw -Encoding UTF8 | ConvertFrom-Json
                $ownerPid = [int]$info.pid
                $proc = Get-Process -Id $ownerPid -ErrorAction SilentlyContinue
                if ($proc -and $ownerPid -ne $PID) {
                    throw "BLOQUEADO: Ya existe una operacion AWS en curso (PID=$ownerPid, Operacion=$($info.operation), Inicio=$($info.started_at_utc)). Espere a que finalice."
                }
                if ($ownerPid -ne $PID) {
                    Write-DentiScanAWSLog "Detectado bloqueo huerfano de ejecucion previa interrumpida (PID=$ownerPid inactivo). Recuperando..." -Level WARN
                    Remove-Item -Path $LockDir -Recurse -Force -ErrorAction SilentlyContinue
                    [System.IO.Directory]::CreateDirectory($LockDir) | Out-Null
                    $acquired = $true
                } else {
                    $acquired = $true
                }
            } catch {
                if ($_.Exception.Message -like "BLOQUEADO:*") { throw }
                Remove-Item -Path $LockDir -Recurse -Force -ErrorAction SilentlyContinue
                [System.IO.Directory]::CreateDirectory($LockDir) | Out-Null
                $acquired = $true
            }
        } else {
            # Directorio lock vacio sin pid.json (interrupcion exacta al crear)
            Start-Sleep -Milliseconds 300
            if (-not (Test-Path $pidFile)) {
                $acquired = $true
            } else {
                throw "BLOQUEADO: Operacion AWS concurrente detectada."
            }
        }
    }

    if ($acquired) {
        $meta = @{
            pid            = $PID
            operation      = $Operation
            deployment_id  = $DeploymentId
            started_at_utc = (Get-Date).ToUniversalTime().ToString("yyyy-MM-ddTHH:mm:ssZ")
        } | ConvertTo-Json -Depth 3
        $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
        [System.IO.File]::WriteAllText($pidFile, $meta, $utf8NoBom)
    }
}

function Exit-DentiScanAWSLock {
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)][string]$LockDir)

    $pidFile = Join-Path $LockDir "pid.json"
    if (Test-Path $pidFile) {
        try {
            $info = Get-Content -Path $pidFile -Raw -Encoding UTF8 | ConvertFrom-Json
            if ([int]$info.pid -eq $PID) {
                Remove-Item -Path $LockDir -Recurse -Force -ErrorAction SilentlyContinue
            }
        } catch {}
    } elseif (Test-Path $LockDir) {
        Remove-Item -Path $LockDir -Recurse -Force -ErrorAction SilentlyContinue
    }
}

function Read-DentiScanAWSState {
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)][string]$Path)

    if (-not (Test-Path $Path)) { return $null }
    try {
        return (Get-Content -Path $Path -Raw -Encoding UTF8 | ConvertFrom-Json)
    } catch {
        return $null
    }
}

function Write-DentiScanAWSStateAtomic {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][hashtable]$StateData
    )

    $dir = Split-Path -Parent $Path
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
    $tmp = "$Path.tmp.$PID"
    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    $json = $StateData | ConvertTo-Json -Depth 6
    [System.IO.File]::WriteAllText($tmp, $json, $utf8NoBom)
    Move-Item -Path $tmp -Destination $Path -Force
}

function Invoke-DentiScanAWSCli {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$AwsExe,
        [Parameter(Mandatory = $true)][string[]]$Arguments,
        [switch]$AllowFailure
    )

    $fullArgs = @("--no-cli-pager") + $Arguments
    $oldEA = $ErrorActionPreference
    $oldPager = $env:AWS_PAGER
    $ErrorActionPreference = 'Continue'
    $env:AWS_PAGER = ""
    try {
        $raw = & $AwsExe @fullArgs 2>&1
        $rc = $LASTEXITCODE
    } finally {
        $ErrorActionPreference = $oldEA
        $env:AWS_PAGER = $oldPager
    }
    $text = ($raw | ForEach-Object { $_.ToString() }) -join "`n"
    if ($rc -ne 0 -and -not $AllowFailure) {
        throw "AWS CLI fallo (rc=$rc): $($text.Trim())"
    }
    return [PSCustomObject]@{
        ExitCode = $rc
        Output   = $text.Trim()
        Success  = ($rc -eq 0)
    }
}

function Invoke-DentiScanGitBash {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$GitBashExe,
        [Parameter(Mandatory = $true)][string]$CommandString,
        [hashtable]$EnvVars = @{},
        [string]$WorkingDirectory
    )

    $lower = $GitBashExe.ToLowerInvariant()
    if ($lower -like "*\system32\bash.exe" -or $lower -like "*\windowsapps\bash.exe") {
        throw "BLOQUEADO: Se rechazo el ejecutable WSL bash.exe ($GitBashExe). Use Git Bash."
    }

    $saved = @{}
    foreach ($k in $EnvVars.Keys) {
        $saved[$k] = [System.Environment]::GetEnvironmentVariable($k, "Process")
        [System.Environment]::SetEnvironmentVariable($k, [string]$EnvVars[$k], "Process")
    }
    $savedMSYS = [System.Environment]::GetEnvironmentVariable("MSYS_NO_PATHCONV", "Process")
    [System.Environment]::SetEnvironmentVariable("MSYS_NO_PATHCONV", "1", "Process")

    if ($WorkingDirectory) { Push-Location $WorkingDirectory }
    $oldEA = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        & $GitBashExe --noprofile --norc -c $CommandString
        $rc = $LASTEXITCODE
    } finally {
        $ErrorActionPreference = $oldEA
        if ($WorkingDirectory) { Pop-Location }
        [System.Environment]::SetEnvironmentVariable("MSYS_NO_PATHCONV", $savedMSYS, "Process")
        foreach ($k in $EnvVars.Keys) {
            [System.Environment]::SetEnvironmentVariable($k, $saved[$k], "Process")
        }
    }
    return $rc
}

function Ensure-DentiScanAWSSession {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]$Paths,
        [switch]$AllowInteractiveLogin
    )

    if (-not $Paths.AwsCli) {
        throw "BLOQUEADO: AWS CLI v2 no esta instalado."
    }

    $probe = Invoke-DentiScanAWSCli -AwsExe $Paths.AwsCli -Arguments @(
        "sts", "get-caller-identity", "--profile", $Paths.Profile, "--region", $Paths.Region, "--output", "json"
    ) -AllowFailure

    if (-not $probe.Success) {
        $isExpired = ($probe.Output -match 'Token|Expired|login|credentials|SSO|refresh|Unable to locate')
        if (-not $AllowInteractiveLogin) {
            return [PSCustomObject]@{
                Authenticated = $false
                Expired       = $isExpired
                AccountMasked = $null
                AccountHashOk = $false
                Detail        = $probe.Output
            }
        }
        Write-DentiScanAWSLog "La sesion AWS del perfil '$($Paths.Profile)' no esta activa o expiro." -Level WARN
        Write-Host "Detalle: $($probe.Output)" -ForegroundColor DarkGray
        $resp = (Read-Host "¿Desea iniciar sesion ahora con 'aws login --profile $($Paths.Profile) --region $($Paths.Region)' en el navegador? (S/N)").Trim()
        if ($resp -notmatch '^[sSyY]') {
            return [PSCustomObject]@{
                Authenticated = $false
                Expired       = $true
                AccountMasked = $null
                AccountHashOk = $false
                Detail        = "Reautenticacion cancelada por el usuario."
            }
        }

        $oldEA = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        & $Paths.AwsCli login --profile $Paths.Profile --region $Paths.Region
        $loginRc = $LASTEXITCODE
        $ErrorActionPreference = $oldEA
        if ($loginRc -ne 0) {
            throw "Fallo 'aws login --profile $($Paths.Profile) --region $($Paths.Region)' (rc=$loginRc)."
        }
        $probe = Invoke-DentiScanAWSCli -AwsExe $Paths.AwsCli -Arguments @(
            "sts", "get-caller-identity", "--profile", $Paths.Profile, "--region", $Paths.Region, "--output", "json"
        )
    }

    $idObj = $probe.Output | ConvertFrom-Json
    $acctId = [string]$idObj.Account
    $acctSha = Get-StringSha256Hex -Value $acctId
    if ($acctSha -ne $script:AUTHORIZED_ACCOUNT_SHA256) {
        throw "BLOQUEADO: Cuenta AWS activa no coincide con SHA-256 autorizado para DentiScan."
    }
    $masked = Get-MaskedAccountId -AccountId $acctId
    $maskedArn = ([string]$idObj.Arn).Replace($acctId, $masked)

    return [PSCustomObject]@{
        Authenticated = $true
        Expired       = $false
        AccountId     = $acctId
        AccountMasked = $masked
        CallerArn     = $maskedArn
        AccountHashOk = $true
        Profile       = $Paths.Profile
        Region        = $Paths.Region
    }
}

function Get-DentiScanPublicIPv4CIDR {
    [CmdletBinding()]
    param()

    $urls = @("https://checkip.amazonaws.com", "https://api.ipify.org")
    foreach ($u in $urls) {
        try {
            $resp = Invoke-RestMethod -Uri $u -TimeoutSec 10
            $ip = ([string]$resp).Trim()
            $parsed = $null
            if ([System.Net.IPAddress]::TryParse($ip, [ref]$parsed) -and $parsed.AddressFamily -eq [System.Net.Sockets.AddressFamily]::InterNetwork) {
                return "$ip/32"
            }
        } catch {}
    }
    throw "No se pudo resolver su IPv4 publica actual para ADMIN_SSH_CIDR (/32)."
}

function Get-DentiScanPlannedCostEstimate {
    [CmdletBinding()]
    param(
        [double]$CreditsRemainingUsd,
        [int]$PlannedHours = 6
    )

    $fracMonth = $PlannedHours / 730.0
    $ec2Usd = 0.09576 * $PlannedHours
    $ipv4Usd = 0.0050 * $PlannedHours
    $ebsUsd = 0.08 * 30 * $fracMonth
    $s3Usd = (0.023 * 2.0 * $fracMonth) + 0.014
    $grossEst = [Math]::Round($ec2Usd + $ipv4Usd + $ebsUsd + $s3Usd, 4)
    $igvGrossWorst = [Math]::Round($grossEst * 0.18, 4)
    $afterCredits = [Math]::Round($CreditsRemainingUsd - $grossEst, 2)
    return [PSCustomObject]@{
        PlannedHours        = $PlannedHours
        EstimatedGrossUsd   = $grossEst
        EstimatedIgv18Usd   = $igvGrossWorst
        CreditsAfterEstUsd  = $afterCredits
        EstimatedGrossStr   = $grossEst.ToString("0.0000", [System.Globalization.CultureInfo]::InvariantCulture)
        EstimatedIgv18Str   = $igvGrossWorst.ToString("0.0000", [System.Globalization.CultureInfo]::InvariantCulture)
        CreditsAfterEstStr  = $afterCredits.ToString("0.00", [System.Globalization.CultureInfo]::InvariantCulture)
        CreditsRemainingStr = ([Math]::Round($CreditsRemainingUsd, 2)).ToString("0.00", [System.Globalization.CultureInfo]::InvariantCulture)
    }
}

function Get-DentiScanAWSCreditsAndCosts {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]$Paths,
        [Parameter(Mandatory = $true)]$Session,
        [int]$PlannedHours = 6
    )

    $planRes = Invoke-DentiScanAWSCli -AwsExe $Paths.AwsCli -Arguments @(
        "freetier", "get-account-plan-state", "--profile", $Paths.Profile, "--region", $Paths.Region, "--output", "json"
    )
    $planObj = $planRes.Output | ConvertFrom-Json
    $remObj = Get-SafeProp $planObj "accountPlanRemainingCredits"
    $creditsUsd = [double](Get-SafeProp $remObj "amount" 0.0)
    $planType = [string](Get-SafeProp $planObj "accountPlanType" "")
    $planStatus = [string](Get-SafeProp $planObj "accountPlanStatus" "")

    $est = Get-DentiScanPlannedCostEstimate -CreditsRemainingUsd $creditsUsd -PlannedHours $PlannedHours
    $meetsFloor = ($planStatus -eq "ACTIVE") -and ($creditsUsd -ge $script:MIN_CREDITS_FLOOR_USD) -and ($est.CreditsAfterEstUsd -ge $script:MIN_CREDITS_FLOOR_USD)

    $budgetsRes = Invoke-DentiScanAWSCli -AwsExe $Paths.AwsCli -Arguments @(
        "budgets", "describe-budgets", "--profile", $Paths.Profile, "--account-id", $Session.AccountId, "--output", "json"
    ) -AllowFailure
    $dsBudgets = @()
    $allBudgets = @()
    if ($budgetsRes.Success -and $budgetsRes.Output) {
        try {
            $bList = Get-SafeProp ($budgetsRes.Output | ConvertFrom-Json) "Budgets" @()
            foreach ($b in $bList) {
                $bName = [string](Get-SafeProp $b "BudgetName" "")
                $allBudgets += $bName
                if ($bName -like "DentiScan-*") {
                    $bLim = Get-SafeProp $b "BudgetLimit"
                    $calc = Get-SafeProp $b "CalculatedSpend"
                    $actS = Get-SafeProp $calc "ActualSpend"
                    $ct = Get-SafeProp $b "CostTypes"
                    $dsBudgets += [PSCustomObject]@{
                        Name       = $bName
                        LimitUsd   = [string](Get-SafeProp $bLim "Amount" "0")
                        ActualUsd  = [string](Get-SafeProp $actS "Amount" "0.0")
                        IncludeTax = [bool](Get-SafeProp $ct "IncludeTax" $false)
                        IncCredit  = [bool](Get-SafeProp $ct "IncludeCredit" $false)
                    }
                }
            }
        } catch {}
    }

    $ceNote = "Cost Explorer no disponible o con latencia normal de Billing."
    $ceTotalUsd = $null
    try {
        $startStr = (Get-Date).ToUniversalTime().AddDays(-3).ToString("yyyy-MM-dd")
        $endStr = (Get-Date).ToUniversalTime().AddDays(1).ToString("yyyy-MM-dd")
        $ceRes = Invoke-DentiScanAWSCli -AwsExe $Paths.AwsCli -Arguments @(
            "ce", "get-cost-and-usage", "--profile", $Paths.Profile, "--region", $Paths.Region,
            "--time-period", "Start=$startStr,End=$endStr", "--granularity", "MONTHLY",
            "--metrics", "UnblendedCost", "--output", "json"
        ) -AllowFailure
        if ($ceRes.Success -and $ceRes.Output) {
            $ceObj = $ceRes.Output | ConvertFrom-Json
            $rbt = @(Get-SafeProp $ceObj "ResultsByTime" @())
            if ($rbt.Count -gt 0) {
                $amt = 0.0
                foreach ($rt in $rbt) {
                    $tot = Get-SafeProp $rt "Total"
                    $uc = Get-SafeProp $tot "UnblendedCost"
                    if ($uc) {
                        $amt += [double](Get-SafeProp $uc "Amount" 0.0)
                    }
                }
                $ceTotalUsd = [Math]::Round($amt, 4)
                $ceTotalStr = $ceTotalUsd.ToString("0.0000", [System.Globalization.CultureInfo]::InvariantCulture)
                $ceNote = "Cost Explorer bruto reciente ($startStr a $endStr, sujeto a latencia AWS): USD $ceTotalStr"
            }
        }
    } catch {}

    return [PSCustomObject]@{
        PlanType              = $planType
        PlanStatus            = $planStatus
        CreditsRemainingUsd   = [Math]::Round($creditsUsd, 2)
        CreditsRemainingStr   = $est.CreditsRemainingStr
        MinRequiredFloorUsd   = $script:MIN_CREDITS_FLOOR_USD
        PlannedHours          = $PlannedHours
        EstimatedGrossUsd     = $est.EstimatedGrossUsd
        EstimatedGrossStr     = $est.EstimatedGrossStr
        EstimatedIgv18Usd     = $est.EstimatedIgv18Usd
        EstimatedIgv18Str     = $est.EstimatedIgv18Str
        CreditsAfterEstUsd    = $est.CreditsAfterEstUsd
        CreditsAfterEstStr    = $est.CreditsAfterEstStr
        MeetsMinimumFloor     = $meetsFloor
        Budgets               = $dsBudgets
        AllBudgetNames        = $allBudgets
        CostExplorerNote      = $ceNote
        CostExplorerRecentUsd = $ceTotalUsd
    }
}

function Test-DentiScanAWSPreflight {
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)]$Paths)

    $checks = [System.Collections.Generic.List[PSCustomObject]]::new()
    $okAll = $true

    $addCheck = {
        param([string]$Name, [bool]$Ok, [string]$Detail)
        $checks.Add([PSCustomObject]@{ Component = $Name; Passed = $Ok; Detail = $Detail })
        if (-not $Ok) { $script:preflightFailed = $true }
    }
    $script:preflightFailed = $false

    & $addCheck "AWS CLI v2" ([bool]$Paths.AwsCli) $(if ($Paths.AwsCli) { $Paths.AwsCli } else { "No encontrado aws.exe" })
    $bashOk = [bool]$Paths.GitBash -and ($Paths.GitBash.ToLowerInvariant() -notlike "*system32*")
    & $addCheck "Git Bash (sin WSL)" $bashOk $(if ($bashOk) { $Paths.GitBash } else { "No encontrado Git Bash en Program Files\Git" })
    & $addCheck "Python + boto3[crt]" ([bool]$Paths.Python -and $Paths.PythonHasBotoCrt) $(if ($Paths.Python) { "$($Paths.Python) (boto3+awscrt=$($Paths.PythonHasBotoCrt))" } else { "Python >=3.10 no disponible" })
    & $addCheck "OpenSSH ssh/scp" ([bool]$Paths.SshExe -and [bool]$Paths.ScpExe) $(if ($Paths.SshExe) { $Paths.SshExe } else { "ssh/scp faltantes" })

    $duckOk = Test-Path $Paths.DuckDnsDpapiPath
    & $addCheck "Token DuckDNS DPAPI" $duckOk $(if ($duckOk) { "Cifrado presente ($($Paths.DuckDnsDpapiPath))" } else { "Falta $($Paths.DuckDnsDpapiPath)" })

    $apkOk = $false
    $apkDetail = "No existe $($Paths.ApkV16Path)"
    if (Test-Path $Paths.ApkV16Path) {
        $apkSha = Get-FileSha256Hex -Path $Paths.ApkV16Path
        $apkOk = ($apkSha -eq $script:EXPECTED_APK_SHA256)
        $apkDetail = if ($apkOk) { "SHA-256 verificado ($($apkSha.Substring(0,12))...)" } else { "SHA-256 distinto al oficial" }
    }
    & $addCheck "APK Release V16" $apkOk $apkDetail

    $modelsOk = $false
    $modelsDetail = "No validado"
    if ($bashOk -and $Paths.Python) {
        $pyBash = ConvertTo-GitBashPath -WindowsPath $Paths.Python
        $rcM = Invoke-DentiScanGitBash -GitBashExe $Paths.GitBash -WorkingDirectory $Paths.RepoRoot -EnvVars @{ PYTHON_BIN = $pyBash } -CommandString "bash deploy/aws/scripts/transfer_and_verify_models.sh --dry-run >/dev/null"
        $modelsOk = ($rcM -eq 0)
        $modelsDetail = if ($modelsOk) { "5/5 checkpoints oficiales verificados (131,082,464 B)" } else { "Fallo verificacion SHA-256 checkpoints (rc=$rcM)" }
    }
    & $addCheck "5 Checkpoints IA" $modelsOk $modelsDetail

    $okAll = (-not $script:preflightFailed)
    return [PSCustomObject]@{
        Passed = $okAll
        Checks = $checks
    }
}

function Get-DentiScanAWSLiveInventory {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]$Paths,
        [Parameter(Mandatory = $true)]$Session
    )

    $projCsv = ($script:PROJECT_TAGS -join ",")
    $tagFilter = @(
        "Name=tag:Project,Values=$projCsv",
        "Name=tag:ManagedBy,Values=$($script:MANAGED_BY)"
    )

    $ec2Res = Invoke-DentiScanAWSCli -AwsExe $Paths.AwsCli -Arguments (@(
        "ec2", "describe-instances", "--profile", $Paths.Profile, "--region", $Paths.Region,
        "--filters"
    ) + $tagFilter + @("Name=instance-state-name,Values=pending,running,stopping,stopped", "--output", "json"))
    $ec2Obj = $ec2Res.Output | ConvertFrom-Json
    $ec2List = @()
    foreach ($r in (Get-SafeProp $ec2Obj "Reservations" @())) {
        foreach ($inst in (Get-SafeProp $r "Instances" @())) {
            $tags = Get-SafeProp $inst "Tags" @()
            $depTag = ($tags | Where-Object { (Get-SafeProp $_ "Key") -eq "DeploymentId" } | Select-Object -First 1)
            $expTag = ($tags | Where-Object { (Get-SafeProp $_ "Key") -eq "ExpiresAt" } | Select-Object -First 1)
            $ec2List += [PSCustomObject]@{
                InstanceId   = [string](Get-SafeProp $inst "InstanceId" "")
                State        = [string](Get-SafeProp (Get-SafeProp $inst "State") "Name" "")
                InstanceType = [string](Get-SafeProp $inst "InstanceType" "")
                PublicIp     = [string](Get-SafeProp $inst "PublicIpAddress" "")
                LaunchTime   = [string](Get-SafeProp $inst "LaunchTime" "")
                DeploymentId = [string](Get-SafeProp $depTag "Value" "")
                ExpiresAt    = [string](Get-SafeProp $expTag "Value" "")
            }
        }
    }

    $volRes = Invoke-DentiScanAWSCli -AwsExe $Paths.AwsCli -Arguments (@(
        "ec2", "describe-volumes", "--profile", $Paths.Profile, "--region", $Paths.Region, "--filters"
    ) + $tagFilter + @("Name=status,Values=available,in-use,creating", "--output", "json"))
    $volObj = $volRes.Output | ConvertFrom-Json
    $vols = @()
    foreach ($v in @(Get-SafeProp $volObj "Volumes" @())) {
        $vt = Get-SafeProp $v "Tags" @()
        $dt = Get-SafeProp ($vt | Where-Object { (Get-SafeProp $_ "Key") -eq "DeploymentId" } | Select-Object -First 1) "Value" ""
        $vols += [PSCustomObject]@{ VolumeId = (Get-SafeProp $v "VolumeId" ""); State = (Get-SafeProp $v "State" ""); Size = (Get-SafeProp $v "Size" 0); DeploymentId = [string]$dt }
    }

    $snapRes = Invoke-DentiScanAWSCli -AwsExe $Paths.AwsCli -Arguments (@(
        "ec2", "describe-snapshots", "--profile", $Paths.Profile, "--region", $Paths.Region, "--owner-ids", "self", "--filters"
    ) + $tagFilter + @("--output", "json"))
    $snapObj = $snapRes.Output | ConvertFrom-Json
    $snaps = @()
    foreach ($s in @(Get-SafeProp $snapObj "Snapshots" @())) {
        $st = Get-SafeProp $s "Tags" @()
        $dt = Get-SafeProp ($st | Where-Object { (Get-SafeProp $_ "Key") -eq "DeploymentId" } | Select-Object -First 1) "Value" ""
        $snaps += [PSCustomObject]@{ SnapshotId = (Get-SafeProp $s "SnapshotId" ""); DeploymentId = [string]$dt }
    }

    $eipRes = Invoke-DentiScanAWSCli -AwsExe $Paths.AwsCli -Arguments (@(
        "ec2", "describe-addresses", "--profile", $Paths.Profile, "--region", $Paths.Region, "--filters"
    ) + $tagFilter + @("--output", "json"))
    $eipObj = $eipRes.Output | ConvertFrom-Json
    $eips = @()
    foreach ($a in @(Get-SafeProp $eipObj "Addresses" @())) {
        $at = Get-SafeProp $a "Tags" @()
        $dt = Get-SafeProp ($at | Where-Object { (Get-SafeProp $_ "Key") -eq "DeploymentId" } | Select-Object -First 1) "Value" ""
        $eips += [PSCustomObject]@{ AllocationId = (Get-SafeProp $a "AllocationId" ""); PublicIp = (Get-SafeProp $a "PublicIp" ""); DeploymentId = [string]$dt }
    }

    $sgRes = Invoke-DentiScanAWSCli -AwsExe $Paths.AwsCli -Arguments (@(
        "ec2", "describe-security-groups", "--profile", $Paths.Profile, "--region", $Paths.Region, "--filters"
    ) + $tagFilter + @("--output", "json"))
    $sgObj = $sgRes.Output | ConvertFrom-Json
    $sgs = @()
    foreach ($g in @(Get-SafeProp $sgObj "SecurityGroups" @())) {
        $gt = Get-SafeProp $g "Tags" @()
        $dt = Get-SafeProp ($gt | Where-Object { (Get-SafeProp $_ "Key") -eq "DeploymentId" } | Select-Object -First 1) "Value" ""
        $sgs += [PSCustomObject]@{ GroupId = (Get-SafeProp $g "GroupId" ""); GroupName = (Get-SafeProp $g "GroupName" ""); DeploymentId = [string]$dt }
    }

    $kpRes = Invoke-DentiScanAWSCli -AwsExe $Paths.AwsCli -Arguments (@(
        "ec2", "describe-key-pairs", "--profile", $Paths.Profile, "--region", $Paths.Region, "--filters"
    ) + $tagFilter + @("--output", "json"))
    $kpObj = $kpRes.Output | ConvertFrom-Json
    $kps = @()
    foreach ($k in @(Get-SafeProp $kpObj "KeyPairs" @())) {
        $kt = Get-SafeProp $k "Tags" @()
        $dt = Get-SafeProp ($kt | Where-Object { (Get-SafeProp $_ "Key") -eq "DeploymentId" } | Select-Object -First 1) "Value" ""
        $kps += [PSCustomObject]@{ KeyName = (Get-SafeProp $k "KeyName" ""); DeploymentId = [string]$dt }
    }

    $bktRes = Invoke-DentiScanAWSCli -AwsExe $Paths.AwsCli -Arguments @("s3api", "list-buckets", "--profile", $Paths.Profile, "--output", "json")
    $s3Buckets = @()
    foreach ($b in @(Get-SafeProp ($bktRes.Output | ConvertFrom-Json) "Buckets" @())) {
        $bName = [string](Get-SafeProp $b "Name" "")
        if ($bName -like "dentiscan-v*-media-*") {
            $tagOut = Invoke-DentiScanAWSCli -AwsExe $Paths.AwsCli -Arguments @("s3api", "get-bucket-tagging", "--profile", $Paths.Profile, "--bucket", $bName, "--output", "json") -AllowFailure
            $tagP = ""; $tagM = ""; $tagD = ""
            if ($tagOut.Success -and $tagOut.Output) {
                $tObj = Get-SafeProp ($tagOut.Output | ConvertFrom-Json) "TagSet" @()
                $tagP = [string](Get-SafeProp ($tObj | Where-Object { (Get-SafeProp $_ "Key") -eq "Project" } | Select-Object -First 1) "Value" "")
                $tagM = [string](Get-SafeProp ($tObj | Where-Object { (Get-SafeProp $_ "Key") -eq "ManagedBy" } | Select-Object -First 1) "Value" "")
                $tagD = [string](Get-SafeProp ($tObj | Where-Object { (Get-SafeProp $_ "Key") -eq "DeploymentId" } | Select-Object -First 1) "Value" "")
            }
            if (($tagP -in $script:PROJECT_TAGS) -and ($tagM -eq $script:MANAGED_BY)) {
                $s3Buckets += [PSCustomObject]@{ Bucket = $bName; DeploymentId = $tagD }
            }
        }
    }

    $schRes = Invoke-DentiScanAWSCli -AwsExe $Paths.AwsCli -Arguments @("scheduler", "list-schedules", "--profile", $Paths.Profile, "--region", $Paths.Region, "--name-prefix", "dentiscan-", "--output", "json")
    $scheds = @()
    foreach ($sc in @(Get-SafeProp ($schRes.Output | ConvertFrom-Json) "Schedules" @())) {
        $scName = [string](Get-SafeProp $sc "Name" "")
        $det = Invoke-DentiScanAWSCli -AwsExe $Paths.AwsCli -Arguments @("scheduler", "get-schedule", "--profile", $Paths.Profile, "--region", $Paths.Region, "--name", $scName, "--output", "json") -AllowFailure
        $expr = ""; $st = [string](Get-SafeProp $sc "State" ""); $dep = ""
        if ($scName -match '^dentiscan-v\d+-teardown-(.+)$') { $dep = $matches[1] }
        if ($det.Success -and $det.Output) {
            $dObj = $det.Output | ConvertFrom-Json
            $expr = [string](Get-SafeProp $dObj "ScheduleExpression" "")
            $st = [string](Get-SafeProp $dObj "State" $st)
        }
        $scheds += [PSCustomObject]@{ Name = $scName; State = $st; ScheduleExpression = $expr; DeploymentId = $dep }
    }

    $lamRes = Invoke-DentiScanAWSCli -AwsExe $Paths.AwsCli -Arguments @("lambda", "list-functions", "--profile", $Paths.Profile, "--region", $Paths.Region, "--output", "json")
    $lambdas = @()
    foreach ($fn in @(Get-SafeProp ($lamRes.Output | ConvertFrom-Json) "Functions" @())) {
        $fnName = [string](Get-SafeProp $fn "FunctionName" "")
        if ($fnName -like "dentiscan-*-auto-teardown-*") {
            $dep = ""
            if ($fnName -match '^dentiscan-v\d+-auto-teardown-(.+)$') { $dep = $matches[1] }
            $lambdas += [PSCustomObject]@{ FunctionName = $fnName; DeploymentId = $dep }
        }
    }

    $iamRes = Invoke-DentiScanAWSCli -AwsExe $Paths.AwsCli -Arguments @("iam", "list-roles", "--profile", $Paths.Profile, "--output", "json")
    $roles = @()
    foreach ($rl in @(Get-SafeProp ($iamRes.Output | ConvertFrom-Json) "Roles" @())) {
        $rName = [string](Get-SafeProp $rl "RoleName" "")
        if ($rName -match '^DentiScanV\d+(?:EC2|Lambda|Sched)Role-(.+)$') {
            $roles += [PSCustomObject]@{ RoleName = $rName; DeploymentId = $matches[1] }
        }
    }

    $lgRes1 = Invoke-DentiScanAWSCli -AwsExe $Paths.AwsCli -Arguments @("logs", "describe-log-groups", "--profile", $Paths.Profile, "--region", $Paths.Region, "--log-group-name-prefix", "/dentiscan-v", "--output", "json")
    $lgRes2 = Invoke-DentiScanAWSCli -AwsExe $Paths.AwsCli -Arguments @("logs", "describe-log-groups", "--profile", $Paths.Profile, "--region", $Paths.Region, "--log-group-name-prefix", "/aws/lambda/dentiscan-", "--output", "json")
    $logGroups = @()
    $lgAll = @(Get-SafeProp ($lgRes1.Output | ConvertFrom-Json) "logGroups" @()) + @(Get-SafeProp ($lgRes2.Output | ConvertFrom-Json) "logGroups" @())
    foreach ($lg in $lgAll) {
        if (-not $lg) { continue }
        $lgName = [string](Get-SafeProp $lg "logGroupName" "")
        if (-not $lgName) { continue }
        $dep = ""
        if ($lgName -match '/dentiscan-v\d+/(.+)$') { $dep = $matches[1] }
        elseif ($lgName -match '/aws/lambda/dentiscan-v\d+-auto-teardown-(.+)$') { $dep = $matches[1] }
        $logGroups += [PSCustomObject]@{ LogGroupName = $lgName; DeploymentId = $dep }
    }

    # Agrupar por DeploymentId
    $localStateMap = @{}
    if (Test-Path $Paths.StateDir) {
        Get-ChildItem -Path $Paths.StateDir -Filter "deployment_*.json" -ErrorAction SilentlyContinue | ForEach-Object {
            try {
                $obj = Get-Content -Path $_.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
                if ($obj.deployment_id) {
                    $localStateMap[[string]$obj.deployment_id] = [PSCustomObject]@{ File = $_.FullName; Data = $obj }
                }
            } catch {}
        }
    }

    $allDepIds = [System.Collections.Generic.HashSet[string]]::new()
    foreach ($item in ($ec2List + $vols + $snaps + $eips + $sgs + $kps + $s3Buckets + $scheds + $lambdas + $roles + $logGroups)) {
        if ($item.DeploymentId) { [void]$allDepIds.Add([string]$item.DeploymentId) }
    }

    $deployments = @()
    foreach ($did in ($allDepIds | Sort-Object)) {
        $dEc2 = @($ec2List | Where-Object { $_.DeploymentId -eq $did })
        $dVol = @($vols | Where-Object { $_.DeploymentId -eq $did })
        $dSnap = @($snaps | Where-Object { $_.DeploymentId -eq $did })
        $dEip = @($eips | Where-Object { $_.DeploymentId -eq $did })
        $dS3 = @($s3Buckets | Where-Object { $_.DeploymentId -eq $did })
        $dSg = @($sgs | Where-Object { $_.DeploymentId -eq $did })
        $dKp = @($kps | Where-Object { $_.DeploymentId -eq $did })
        $dSch = @($scheds | Where-Object { $_.DeploymentId -eq $did })
        $dLam = @($lambdas | Where-Object { $_.DeploymentId -eq $did })
        $dRoles = @($roles | Where-Object { $_.DeploymentId -eq $did })
        $dLg = @($logGroups | Where-Object { $_.DeploymentId -eq $did })
        $stEntry = if ($localStateMap.ContainsKey($did)) { $localStateMap[$did] } else { $null }
        $firstEc2 = if ($dEc2.Count -gt 0) { $dEc2[0] } else { $null }
        $firstSch = if ($dSch.Count -gt 0) { $dSch[0] } else { $null }

        $deployments += [PSCustomObject]@{
            DeploymentId = $did
            StateFile    = if ($stEntry) { $stEntry.File } else { $null }
            LocalData    = if ($stEntry) { $stEntry.Data } else { $null }
            InstanceId   = if ($firstEc2) { $firstEc2.InstanceId } else { $null }
            Ec2State     = if ($firstEc2) { $firstEc2.State } else { $null }
            PublicIp     = if ($firstEc2) { $firstEc2.PublicIp } else { $null }
            S3Bucket     = if ($dS3.Count -gt 0) { $dS3[0].Bucket } else { $null }
            ScheduleName = if ($firstSch) { $firstSch.Name } else { $null }
            ScheduleExpr = if ($firstSch) { $firstSch.ScheduleExpression } else { $null }
            ScheduleState = if ($firstSch) { $firstSch.State } else { $null }
            ExpiresAtUtc = if ($stEntry -and $stEntry.Data.expires_at_utc) { [string]$stEntry.Data.expires_at_utc } elseif ($firstEc2 -and $firstEc2.ExpiresAt) { [string]$firstEc2.ExpiresAt } else { $null }
            CreatedAtUtc = if ($stEntry -and $stEntry.Data.created_at_utc) { [string]$stEntry.Data.created_at_utc } else { $null }
            Counts       = [PSCustomObject]@{
                EC2 = $dEc2.Count; EBS = $dVol.Count; Snapshots = $dSnap.Count; ElasticIP = $dEip.Count
                S3 = $dS3.Count; Lambda = $dLam.Count; Scheduler = $dSch.Count
                SecurityGroups = $dSg.Count; KeyPairs = $dKp.Count; IAMRoles = $dRoles.Count; LogGroups = $dLg.Count
            }
        }
    }

    return [PSCustomObject]@{
        AccountMasked = $Session.AccountMasked
        Region        = $Session.Region
        Deployments   = $deployments
        TotalCounts   = [PSCustomObject]@{
            EC2 = $ec2List.Count; EBS = $vols.Count; Snapshots = $snaps.Count; ElasticIP = $eips.Count
            S3 = $s3Buckets.Count; Lambda = $lambdas.Count; Scheduler = $scheds.Count
            SecurityGroups = $sgs.Count; KeyPairs = $kps.Count; IAMRoles = $roles.Count; LogGroups = $logGroups.Count
        }
    }
}

function Test-DentiScanHTTPSStatus {
    [CmdletBinding()]
    param([string]$Domain = $script:CLOUD_DOMAIN)

    $resolvedIps = @()
    try {
        $resolvedIps = @([System.Net.Dns]::GetHostAddresses($Domain) | Where-Object { $_.AddressFamily -eq [System.Net.Sockets.AddressFamily]::InterNetwork } | ForEach-Object { $_.IPAddressToString })
    } catch {}

    $tlsOk = $false; $tlsIssuer = $null; $tlsNotAfter = $null; $tlsProto = $null
    try {
        $tcp = New-Object System.Net.Sockets.TcpClient
        $ar = $tcp.BeginConnect($Domain, 443, $null, $null)
        if ($ar.AsyncWaitHandle.WaitOne(5000, $false)) {
            $tcp.EndConnect($ar)
            $ssl = New-Object System.Net.Security.SslStream($tcp.GetStream(), $false)
            $ssl.AuthenticateAsClient($Domain)
            $cert = New-Object System.Security.Cryptography.X509Certificates.X509Certificate2($ssl.RemoteCertificate)
            $tlsProto = $ssl.SslProtocol.ToString()
            $tlsIssuer = $cert.Issuer
            $tlsNotAfter = $cert.NotAfter.ToUniversalTime().ToString("yyyy-MM-dd HH:mm:ss 'UTC'")
            $tlsOk = ($cert.NotAfter -gt (Get-Date))
            $ssl.Dispose()
        }
        $tcp.Dispose()
    } catch {}

    $healthOk = $false; $healthCode = $null; $healthObj = $null
    try {
        $resp = Invoke-WebRequest -Uri "https://$Domain/health" -TimeoutSec 8 -UseBasicParsing
        $healthCode = [int]$resp.StatusCode
        if ($healthCode -eq 200) {
            $healthObj = $resp.Content | ConvertFrom-Json
            $healthOk = ($healthObj.status -eq "healthy")
        }
    } catch {}

    return [PSCustomObject]@{
        Domain       = $Domain
        ResolvedIps  = $resolvedIps
        TlsValid     = $tlsOk
        TlsProtocol  = $tlsProto
        TlsIssuer    = $tlsIssuer
        TlsNotAfter  = $tlsNotAfter
        HealthOk     = $healthOk
        HealthStatus = $healthCode
        HealthBody   = $healthObj
    }
}

function Set-DentiScanPemOwnerAcl {
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)][string]$PemPath)

    if (-not (Test-Path $PemPath)) { throw "Llave PEM no encontrada: $PemPath" }
    $user = "$env:USERDOMAIN\$env:USERNAME"
    $oldEA = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    & icacls $PemPath /inheritance:r /grant:r "${user}:(R)" | Out-Null
    $rc = $LASTEXITCODE
    $ErrorActionPreference = $oldEA
    if ($rc -ne 0) { throw "No se pudo fijar ACL segura en $PemPath (icacls rc=$rc)" }
}

function Invoke-DentiScanSSHCommand {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]$Paths,
        [Parameter(Mandatory = $true)][string]$HostIp,
        [Parameter(Mandatory = $true)][string]$KeyPath,
        [Parameter(Mandatory = $true)][string]$ScriptContent
    )

    $lf = $ScriptContent -replace "`r`n", "`n"
    $b64 = [Convert]::ToBase64String([System.Text.UTF8Encoding]::new($false).GetBytes($lf))
    $remoteCmd = "echo $b64 | base64 -d > /tmp/ds_aws_step.sh && bash /tmp/ds_aws_step.sh; rc=`$?; rm -f /tmp/ds_aws_step.sh; exit `$rc"

    $oldEA = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    & $Paths.SshExe -i $KeyPath -o StrictHostKeyChecking=no -o ConnectTimeout=20 -o ServerAliveInterval=20 "ubuntu@$HostIp" $remoteCmd
    $rc = $LASTEXITCODE
    $ErrorActionPreference = $oldEA
    if ($rc -ne 0) {
        throw "Fallo comando remoto SSH en ubuntu@$HostIp (rc=$rc)"
    }
}

Export-ModuleMember -Function @(
    'Resolve-DentiScanRepoRoot',
    'Resolve-GitBashExecutable',
    'Resolve-AWSPythonExecutable',
    'Get-DentiScanAWSPaths',
    'ConvertTo-GitBashPath',
    'Protect-SanitizedText',
    'Write-DentiScanAWSLog',
    'Format-DentiScanTimestamps',
    'Get-MaskedAccountId',
    'Get-StringSha256Hex',
    'Get-FileSha256Hex',
    'Enter-DentiScanAWSLock',
    'Exit-DentiScanAWSLock',
    'Read-DentiScanAWSState',
    'Write-DentiScanAWSStateAtomic',
    'Invoke-DentiScanAWSCli',
    'Invoke-DentiScanGitBash',
    'Ensure-DentiScanAWSSession',
    'Get-DentiScanPublicIPv4CIDR',
    'Get-DentiScanPlannedCostEstimate',
    'Get-DentiScanAWSCreditsAndCosts',
    'Test-DentiScanAWSPreflight',
    'Get-DentiScanAWSLiveInventory',
    'Test-DentiScanHTTPSStatus',
    'Set-DentiScanPemOwnerAcl',
    'Invoke-DentiScanSSHCommand'
)
