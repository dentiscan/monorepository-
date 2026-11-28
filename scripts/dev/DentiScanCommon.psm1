# ==============================================================================
# DentiScanCommon.psm1
# Modulo PowerShell para Administracion, Orquestacion y Health Checks de DentiScan
# ==============================================================================

# ------------------------------------------------------------------------------
# 1. Resolucion Dinamica de Rutas y Herramientas del Sistema
# ------------------------------------------------------------------------------
function Get-DentiScanPaths {
    [CmdletBinding()]
    param()

    $scriptDir = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Definition }
    if (-not $scriptDir) { $scriptDir = (Get-Location).Path }
    if ($env:DENTISCAN_REPO_ROOT -and (Test-Path (Join-Path $env:DENTISCAN_REPO_ROOT "docker-compose.yml"))) {
        $repoRoot = (Resolve-Path $env:DENTISCAN_REPO_ROOT).Path
    } else {
        $probe = (Resolve-Path $scriptDir).Path
        $repoRoot = $null
        while ($probe) {
            if ((Test-Path (Join-Path $probe "docker-compose.yml")) -and (Test-Path (Join-Path $probe "backend\ai_service"))) {
                $repoRoot = $probe
                break
            }
            $parent = Split-Path -Parent $probe
            if (-not $parent -or $parent -eq $probe) { break }
            $probe = $parent
        }
        if (-not $repoRoot) { $repoRoot = (Resolve-Path (Join-Path $scriptDir "..\..")).Path }
    }

    # Python del entorno aislado IA (PyTorch CUDA RTX 4070 + YOLO11 + Attention U-Net + FastAPI)
    $aiVenvPython = Join-Path $repoRoot "backend\ai_service\.venv\Scripts\python.exe"

    # Python general (para scripts auxiliares / Tkinter / Excel)
    $pythonFound = @(
        "C:\Users\bruce\AppData\Local\Programs\Python\Python310\python.exe",
        (Get-Command python.exe -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source -ErrorAction SilentlyContinue)
    ) | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1
    $pythonPath = if ($pythonFound) { $pythonFound } else { "python.exe" }
    $aiPythonPath = if (Test-Path $aiVenvPython) { $aiVenvPython } else { $pythonPath }

    # Docker CLI
    $dockerFound = @(
        "C:\Users\bruce\AppData\Local\Programs\DockerDesktop\resources\bin\docker.exe",
        "C:\Program Files\Docker\Docker\resources\bin\docker.exe",
        (Get-Command docker.exe -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source -ErrorAction SilentlyContinue)
    ) | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1
    $dockerPath = if ($dockerFound) { $dockerFound } else { "docker.exe" }

    # Docker Desktop Application
    $dockerDesktopFound = @(
        "C:\Users\bruce\AppData\Local\Programs\DockerDesktop\Docker Desktop.exe",
        "C:\Program Files\Docker\Docker\Docker Desktop.exe"
    ) | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1
    $dockerDesktopPath = if ($dockerDesktopFound) { $dockerDesktopFound } else { $null }

    # Flutter CLI
    $flutterFound = @(
        "C:\dev\flutter\bin\flutter.bat",
        (Get-Command flutter.bat -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source -ErrorAction SilentlyContinue)
    ) | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1
    $flutterPath = if ($flutterFound) { $flutterFound } else { "flutter.bat" }

    # Android SDK / ADB / Emulator
    $sdkRoot = if ($env:ANDROID_HOME -and (Test-Path $env:ANDROID_HOME)) {
        $env:ANDROID_HOME
    } elseif ($env:ANDROID_SDK_ROOT -and (Test-Path $env:ANDROID_SDK_ROOT)) {
        $env:ANDROID_SDK_ROOT
    } elseif (Test-Path "C:\Users\bruce\AppData\Local\Android\Sdk") {
        "C:\Users\bruce\AppData\Local\Android\Sdk"
    } else {
        "$env:LOCALAPPDATA\Android\Sdk"
    }

    $adbFound = @(
        (Join-Path $sdkRoot "platform-tools\adb.exe"),
        (Get-Command adb.exe -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source -ErrorAction SilentlyContinue)
    ) | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1
    $adbPath = if ($adbFound) { $adbFound } else { "adb.exe" }

    $emulatorFound = @(
        (Join-Path $sdkRoot "emulator\emulator.exe"),
        (Get-Command emulator.exe -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source -ErrorAction SilentlyContinue)
    ) | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1
    $emulatorPath = if ($emulatorFound) { $emulatorFound } else { "emulator.exe" }

    # KeePassXC
    $keepassCandidates = @(
        "$env:ProgramFiles\KeePassXC\KeePassXC.exe",
        "${env:ProgramFiles(x86)}\KeePassXC\KeePassXC.exe",
        "$env:LOCALAPPDATA\Programs\KeePassXC\KeePassXC.exe",
        "$env:ProgramW6432\KeePassXC\KeePassXC.exe"
    )
    $keepassFound = $keepassCandidates | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1
    if (-not $keepassFound) {
        $cmdKp = Get-Command KeePassXC.exe -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source -ErrorAction SilentlyContinue
        if ($cmdKp) { $keepassFound = $cmdKp }
    }
    $keepassPath = if ($keepassFound) { $keepassFound } else { $null }

    # Directorios de Estado y Logs (Locales, excluidos en .gitignore)
    $stateDir = Join-Path $repoRoot ".dentiscan_state"
    $logsDir = Join-Path $repoRoot "logs"

    return [PSCustomObject]@{
        RepoRoot          = $repoRoot
        Python            = $pythonPath
        AiPython          = $aiPythonPath
        Docker            = $dockerPath
        DockerDesktop     = $dockerDesktopPath
        Flutter           = $flutterPath
        ADB               = $adbPath
        Emulator          = $emulatorPath
        KeePassXC         = $keepassPath
        SdkRoot           = $sdkRoot
        ComposeMainFile   = (Join-Path $repoRoot "docker-compose.yml")
        EnvLocalFile      = (Join-Path $repoRoot ".env.local")
        ComposeTestFile   = (Join-Path $repoRoot "docker-compose.test.yml")
        EnvTestFile       = (Join-Path $repoRoot ".env.test")
        StateDir          = $stateDir
        StateFile         = (Join-Path $stateDir "state.json")
        LogsDir           = $logsDir
        AiServiceLog      = (Join-Path $logsDir "ai_service.log")
        AiServiceErrLog   = (Join-Path $logsDir "ai_service_err.log")
    }
}

function Read-DentiScanDotEnv {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path
    )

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

# ------------------------------------------------------------------------------
# 2. Sistema de Registro (Logging con Timestamps y Colores)
# ------------------------------------------------------------------------------
function Write-DentiScanLog {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Message,

        [ValidateSet('INFO', 'SUCCESS', 'WARN', 'ERROR', 'STEP', 'RAW')]
        [string]$Level = 'INFO'
    )

    $timestamp = (Get-Date).ToString("yyyy-MM-dd HH:mm:ss")
    switch ($Level) {
        'INFO' {
            Write-Host "[$timestamp] [INFO]    $Message" -ForegroundColor Gray
        }
        'SUCCESS' {
            Write-Host "[$timestamp] [OK]      $Message" -ForegroundColor Green
        }
        'WARN' {
            Write-Host "[$timestamp] [AVISO]   $Message" -ForegroundColor Yellow
        }
        'ERROR' {
            Write-Host "[$timestamp] [ERROR]   $Message" -ForegroundColor Red
        }
        'STEP' {
            Write-Host "`n[$timestamp] >>> $Message" -ForegroundColor Cyan
        }
        'RAW' {
            Write-Host $Message
        }
        default {
            Write-Host "[$timestamp] [INFO]    $Message" -ForegroundColor Gray
        }
    }
}

# ------------------------------------------------------------------------------
# 3. Gestion Segura de Estado Local (Idempotencia y Preservacion)
# ------------------------------------------------------------------------------
function Get-DentiScanState {
    [CmdletBinding()]
    param()

    $paths = Get-DentiScanPaths
    $defaultState = @{
        ai_service_pid              = $null
        ai_service_start_time       = $null
        ai_service_managed          = $false
        emulator_started_by_manager = $false
        flutter_emulator_pid        = $null
        flutter_device_pid          = $null
        flutter_pid                 = $null
        last_flutter_target         = $null
        last_flutter_serial         = $null
        active_stack                = $null
        last_checked                = $null
    }

    if (-not (Test-Path $paths.StateFile)) {
        return $defaultState
    }

    try {
        $content = Get-Content -Path $paths.StateFile -Raw -Encoding UTF8
        $parsed = $content | ConvertFrom-Json
        if ($parsed) {
            foreach ($prop in $parsed.PSObject.Properties) {
                $defaultState[$prop.Name] = $prop.Value
            }
        }
        return $defaultState
    } catch {
        return $defaultState
    }
}

function Set-DentiScanState {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]$State
    )

    $paths = Get-DentiScanPaths
    if (-not (Test-Path $paths.StateDir)) {
        New-Item -ItemType Directory -Path $paths.StateDir -Force | Out-Null
    }

    $State['last_updated'] = (Get-Date).ToString("o")
    $json = $State | ConvertTo-Json -Depth 5
    Set-Content -Path $paths.StateFile -Value $json -Encoding UTF8
}

# ------------------------------------------------------------------------------
# 4. Inspeccion de Puertos y Verificacion Anticolision de Procesos
# ------------------------------------------------------------------------------
function Get-DentiScanPortOwner {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [int]$Port
    )

    try {
        # Priorizar listeners reales con OwningProcess > 0; excluir sockets residuales TimeWait (PID 0).
        $allConns = @(Get-NetTCPConnection -LocalPort $Port -ErrorAction SilentlyContinue)
        $connection = $allConns | Where-Object { $_.State -eq 'Listen' -and $_.OwningProcess -gt 0 } | Select-Object -First 1
        if (-not $connection) {
            $connection = $allConns | Where-Object { $_.State -ne 'TimeWait' -and $_.OwningProcess -gt 0 } | Select-Object -First 1
        }
        if (-not $connection) {
            # Fallback activo: prueba de conexion TCP mediante Sockets
            $tcpSuccess = $false
            try {
                $client = New-Object System.Net.Sockets.TcpClient
                $iar = $client.BeginConnect("127.0.0.1", $Port, $null, $null)
                $connected = $iar.AsyncWaitHandle.WaitOne(300, $false)
                if ($connected -and $client.Connected) {
                    $client.EndConnect($iar)
                    $tcpSuccess = $true
                }
                $client.Close()
            } catch {}

            if ($tcpSuccess) {
                return [PSCustomObject]@{
                    Port        = $Port
                    PID         = $null
                    ProcessName = "Servicio Activo (TCP)"
                    CommandLine = ""
                }
            }
            return $null
        }

        $pidVal = $connection.OwningProcess
        $proc = if ($pidVal -and $pidVal -gt 0) { Get-Process -Id $pidVal -ErrorAction SilentlyContinue } else { $null }

        $commandLine = ""
        try {
            if ($pidVal -and $pidVal -gt 0) {
                $cimProc = Get-CimInstance Win32_Process -Filter "ProcessId = $pidVal" -ErrorAction SilentlyContinue
                if ($cimProc) {
                    $commandLine = $cimProc.CommandLine
                }
            }
        } catch {}

        return [PSCustomObject]@{
            Port        = $Port
            PID         = $pidVal
            ProcessName = if ($proc) { $proc.ProcessName } else { "Desconocido" }
            CommandLine = $commandLine
        }
    } catch {
        return $null
    }
}

# ------------------------------------------------------------------------------
# 5. Comprobacion de Salud HTTP Nativa (Health Checks)
# ------------------------------------------------------------------------------
function Test-HttpHealthEndpoint {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Uri,

        [int]$TimeoutSec = 3
    )

    try {
        $request = [System.Net.HttpWebRequest]::Create($Uri)
        $request.Timeout = $TimeoutSec * 1000
        $request.Method = "GET"

        $response = $request.GetResponse()
        $statusCode = [int]$response.StatusCode
        $reader = New-Object System.IO.StreamReader($response.GetResponseStream())
        $body = $reader.ReadToEnd()
        $reader.Close()
        $response.Close()

        $isHealthy = ($statusCode -ge 200 -and $statusCode -lt 300)
        return [PSCustomObject]@{
            IsHealthy   = $isHealthy
            StatusCode  = $statusCode
            ResponseBody = $body
            Error       = $null
        }
    } catch {
        return [PSCustomObject]@{
            IsHealthy   = $false
            StatusCode  = 0
            ResponseBody = ""
            Error       = $_.Exception.Message
        }
    }
}

# ------------------------------------------------------------------------------
# 6. Comprobacion y Recuperacion de Docker Desktop
# ------------------------------------------------------------------------------
function Test-DockerEngineRunning {
    [CmdletBinding()]
    param()

    $paths = Get-DentiScanPaths
    try {
        $info = & $paths.Docker info 2>&1
        if ($LASTEXITCODE -eq 0 -and ($info -match "Server Version" -or $info -match "Operating System")) {
            return $true
        }
    } catch {}
    return $false
}

function Start-DockerDesktopAndWait {
    [CmdletBinding()]
    param(
        [int]$TimeoutSeconds = 60
    )

    $paths = Get-DentiScanPaths
    if (Test-DockerEngineRunning) {
        Write-DentiScanLog "Docker Engine ya esta operativo y respondiendo." -Level SUCCESS
        return $true
    }

    if (-not $paths.DockerDesktop -or -not (Test-Path $paths.DockerDesktop)) {
        Write-DentiScanLog "No se encontro el ejecutable de Docker Desktop en las rutas estandar." -Level ERROR
        return $false
    }

    Write-DentiScanLog "Iniciando aplicacion Docker Desktop..." -Level INFO
    Start-Process -FilePath $paths.DockerDesktop -WindowStyle Minimized

    Write-DentiScanLog "Esperando a que Docker Engine termine de arrancar (limite: ${TimeoutSeconds}s)..." -Level INFO
    $elapsed = 0
    while ($elapsed -lt $TimeoutSeconds) {
        Start-Sleep -Seconds 3
        $elapsed += 3
        if (Test-DockerEngineRunning) {
            Write-DentiScanLog "Docker Engine se ha iniciado correctamente (${elapsed}s)." -Level SUCCESS
            return $true
        }
        Write-Host "." -NoNewline -ForegroundColor Gray
    }

    Write-Host ""
    Write-DentiScanLog "Tiempo de espera agotado (${TimeoutSeconds}s). Docker Desktop tardo demasiado en responder." -Level ERROR
    return $false
}

# ------------------------------------------------------------------------------
# 6.1 Ejecucion Segura y Aislada de Docker Compose (PowerShell 5.1 Native Safe)
# ------------------------------------------------------------------------------
function Invoke-DentiScanDockerCompose {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$ComposeFile,

        [string]$EnvFile,

        [Parameter(Mandatory = $true)]
        [string]$CommandArgs,

        [switch]$Silent
    )

    $paths = Get-DentiScanPaths
    if (-not (Test-DockerEngineRunning)) {
        return [PSCustomObject]@{
            ExitCode = 1
            Success  = $false
            StdOut   = ""
            StdErr   = "Docker Engine no esta en ejecucion."
            Combined = "Docker Engine no esta en ejecucion."
        }
    }

    # Construccion segura de argumentos evitando desbordamiento de pipeline en PS 5.1
    $arguments = "compose -f `"$ComposeFile`""
    if ($EnvFile -and (Test-Path $EnvFile)) {
        $arguments += " --env-file `"$EnvFile`""
    }
    $arguments += " $CommandArgs"

    $pinfo = New-Object System.Diagnostics.ProcessStartInfo
    $pinfo.FileName = $paths.Docker
    $pinfo.Arguments = $arguments
    $pinfo.RedirectStandardOutput = $true
    $pinfo.RedirectStandardError = $true
    $pinfo.UseShellExecute = $false
    $pinfo.CreateNoWindow = $true

    try {
        $proc = [System.Diagnostics.Process]::Start($pinfo)
        $stdout = $proc.StandardOutput.ReadToEnd()
        $stderr = $proc.StandardError.ReadToEnd()
        $proc.WaitForExit()

        $combined = ($stdout + "`n" + $stderr).Trim()
        if (-not $Silent -and $combined) {
            Write-Host $combined -ForegroundColor Gray
        }

        return [PSCustomObject]@{
            ExitCode = $proc.ExitCode
            Success  = ($proc.ExitCode -eq 0)
            StdOut   = $stdout
            StdErr   = $stderr
            Combined = $combined
        }
    } catch {
        return [PSCustomObject]@{
            ExitCode = -1
            Success  = $false
            StdOut   = ""
            StdErr   = $_.Exception.Message
            Combined = $_.Exception.Message
        }
    }
}

# ------------------------------------------------------------------------------
# 7. Administracion del Servicio de IA FastAPI (:8008)
# ------------------------------------------------------------------------------
function Test-IsDentiScanAIProcess {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [int]$TargetPid
    )

    if ($TargetPid -le 0) {
        return [PSCustomObject]@{ IsDentiScan = $false; Reason = "PID invalido ($TargetPid)." }
    }

    $paths = Get-DentiScanPaths
    $procOs = Get-Process -Id $TargetPid -ErrorAction SilentlyContinue
    $procCim = Get-CimInstance Win32_Process -Filter "ProcessId = $TargetPid" -ErrorAction SilentlyContinue
    if (-not $procCim -or -not $procOs) {
        return [PSCustomObject]@{ IsDentiScan = $false; Reason = "Proceso PID $TargetPid no accesible o inexistente." }
    }
    if ([int]$procCim.ProcessId -ne $TargetPid) {
        return [PSCustomObject]@{ IsDentiScan = $false; Reason = "Discrepancia de PID ($TargetPid != $($procCim.ProcessId))." }
    }

    $exePath = if ($procCim.ExecutablePath) { $procCim.ExecutablePath.Trim() } else { "" }
    $cmdLine = if ($procCim.CommandLine) { $procCim.CommandLine.Trim() } else { "" }
    $expectedVenvPy = [System.IO.Path]::GetFullPath($paths.AiPython)
    $expectedRepoRoot = [System.IO.Path]::GetFullPath($paths.RepoRoot).TrimEnd('\') + '\'

    $venvBasePy = $null
    $pyVenvCfg = Join-Path $paths.RepoRoot "backend\ai_service\.venv\pyvenv.cfg"
    if (Test-Path $pyVenvCfg) {
        $homeLine = Get-Content -Path $pyVenvCfg -ErrorAction SilentlyContinue | Where-Object { $_ -match '^\s*home\s*=' } | Select-Object -First 1
        if ($homeLine) {
            $homeDir = ($homeLine -split '=', 2)[1].Trim()
            $candBasePy = Join-Path $homeDir "python.exe"
            if (Test-Path $candBasePy) {
                $venvBasePy = [System.IO.Path]::GetFullPath($candBasePy)
            }
        }
    }

    $exeMatchesProject = $false
    if ($exePath) {
        try {
            $fullExe = [System.IO.Path]::GetFullPath($exePath)
            if ($fullExe -ieq $expectedVenvPy) {
                $exeMatchesProject = $true
            } elseif ($fullExe.StartsWith($expectedRepoRoot, [System.StringComparison]::OrdinalIgnoreCase) -and ($procCim.Name -match '^python')) {
                $exeMatchesProject = $true
            } elseif ($venvBasePy -and ($fullExe -ieq $venvBasePy)) {
                # En Windows (uv/venv), .venv\Scripts\python.exe actua como trampoline hacia home\python.exe preservando argv[0] y/o ParentProcessId.
                $escapedVenvPy = [regex]::Escape($expectedVenvPy)
                $cmdStartsWithVenv = ($cmdLine -match ("^\s*`"?" + $escapedVenvPy + "`"?(\s|$)"))
                $parentIsVenv = $false
                if ($procCim.ParentProcessId -and $procCim.ParentProcessId -gt 0) {
                    $parentCim = Get-CimInstance Win32_Process -Filter "ProcessId = $($procCim.ParentProcessId)" -ErrorAction SilentlyContinue
                    if ($parentCim -and $parentCim.ExecutablePath) {
                        $parentFull = [System.IO.Path]::GetFullPath($parentCim.ExecutablePath.Trim())
                        if ($parentFull -ieq $expectedVenvPy) {
                            $parentIsVenv = $true
                        }
                    }
                }
                if ($cmdStartsWithVenv -or $parentIsVenv) {
                    $exeMatchesProject = $true
                }
            }
        } catch {}
    }

    $cmdMatchesAi = ($cmdLine -match '\buvicorn\b') -and ($cmdLine -match 'backend\.ai_service\.main:app')
    $portMatches = ($cmdLine -match '(?:--port\s*=?\s*8008\b)')

    $isValid = ($exeMatchesProject -and $cmdMatchesAi -and $portMatches)
    $reason = if ($isValid) {
        "Proceso IA DentiScan verificado"
    } else {
        "Identity check failed (exeOk=$exeMatchesProject, cmdOk=$cmdMatchesAi, portOk=$portMatches, exe='$exePath')"
    }

    return [PSCustomObject]@{
        IsDentiScan    = $isValid
        PID            = $TargetPid
        ProcessName    = $procCim.Name
        ExecutablePath = $exePath
        CommandLine    = $cmdLine
        Reason         = $reason
    }
}

function Start-DentiScanAIService {
    [CmdletBinding()]
    param(
        [switch]$DryRun,
        [ValidateSet('QA', 'Main')]
        [string]$Mode = 'Main',
        [bool]$EnableExperimental5IA = $false
    )

    $paths = Get-DentiScanPaths
    $state = Get-DentiScanState
    $desired5ia = ($Mode -eq 'QA') -and [bool]$EnableExperimental5IA
    $expectedEnv = if ($Mode -eq 'Main') { 'development' } else { 'testing' }

    $health = Test-HttpHealthEndpoint -Uri "http://127.0.0.1:8008/health" -TimeoutSec 3
    if ($health.IsHealthy) {
        $owner = Get-DentiScanPortOwner -Port 8008
        $pidInfo = if ($owner -and $owner.PID) { " (PID: $($owner.PID))" } else { "" }
        $modeMatches = $false
        $deviceLabel = "desconocido"
        try {
            $parsedHealth = $health.ResponseBody | ConvertFrom-Json
            $guardAllowed = [bool]$parsedHealth.experimental_5ia_qa_guard.allowed_in_env
            $actualEnv = "$($parsedHealth.experimental_5ia_qa_guard.dentiscan_env)"
            $modeMatches = ($guardAllowed -eq $desired5ia) -and ($actualEnv -eq $expectedEnv)
            $deviceLabel = "$($parsedHealth.device) ($($parsedHealth.device_name))"
        } catch {}

        if ($modeMatches) {
            $modeText = if ($desired5ia) { "5-IA QA V6 Activa" } else { "Modo Clinico 4/5 ($expectedEnv)" }
            Write-DentiScanLog "Servicio IA ya activo y saludable en :8008$pidInfo | Dispositivo: $deviceLabel | $modeText." -Level SUCCESS
            if (-not $DryRun -and $owner -and $owner.PID) {
                $state['ai_service_pid'] = $owner.PID
                $state['ai_service_managed'] = $true
                Set-DentiScanState -State $state
            }
            return $true
        }

        if ($DryRun) {
            Write-DentiScanLog "[DryRun] Servicio IA :8008$pidInfo corre en modo distinto ($actualEnv). En ejecucion real se reiniciaria hacia Mode=$Mode (5-IA=$desired5ia)." -Level INFO
            return $true
        }

        Write-DentiScanLog "Servicio IA (:8008)$pidInfo activo en modo distinto a $Mode (5-IA=$desired5ia). Reiniciando de forma segura..." -Level INFO
        $stopped = Stop-DentiScanAIService -Force
        if (-not $stopped) {
            Write-DentiScanLog "No se detuvo :8008 por seguridad (proceso no validado). Abortando arranque de IA." -Level ERROR
            return $false
        }
    }

    $owner = Get-DentiScanPortOwner -Port 8008
    if ($owner) {
        $idCheck = Test-IsDentiScanAIProcess -TargetPid ([int]$owner.PID)
        if (-not $idCheck.IsDentiScan) {
            Write-DentiScanLog "BLOQUEO PUERTO 8008: Ocupado por proceso ajeno PID $($owner.PID) ($($owner.ProcessName)). No se detendra ni bajo -Force." -Level ERROR
            return $false
        }
        Write-DentiScanLog "Puerto 8008 ocupado por proceso IA DentiScan sin /health (PID $($owner.PID))." -Level WARN
        return $false
    }

    if ($DryRun) {
        Write-DentiScanLog "[DryRun] Se iniciaria IA en :8008 ($($paths.AiPython) -m uvicorn backend.ai_service.main:app --host 0.0.0.0 --port 8008 | Mode=$Mode, ENV=$expectedEnv, 5-IA=$desired5ia)." -Level INFO
        return $true
    }

    $modeSummary = if ($desired5ia) { "5-IA QA V6 habilitada ($expectedEnv)" } else { "Modo Clinico 4/5 ($expectedEnv, 5-IA=false)" }
    Write-DentiScanLog "Iniciando Servicio IA (FastAPI/PyTorch) en :8008 | $modeSummary..." -Level INFO

    New-Item -ItemType Directory -Path $paths.StateDir -Force | Out-Null
    New-Item -ItemType Directory -Path $paths.LogsDir -Force | Out-Null

    $targetEnvPath = if ($Mode -eq 'Main') { $paths.EnvLocalFile } else { $paths.EnvTestFile }
    $envMap = Read-DentiScanDotEnv -Path $targetEnvPath
    $prevEnv = @{
        ENVIRONMENT                           = $env:ENVIRONMENT
        DENTISCAN_ENV                         = $env:DENTISCAN_ENV
        DENTISCAN_EXPERIMENTAL_5IA_QA_ENABLED = $env:DENTISCAN_EXPERIMENTAL_5IA_QA_ENABLED
        DENTISCAN_EXPERIMENTAL_DEFAULT_POLICY = $env:DENTISCAN_EXPERIMENTAL_DEFAULT_POLICY
        INTERNAL_SERVICE_SECRET               = $env:INTERNAL_SERVICE_SECRET
    }

    $aiProcess = $null
    try {
        $env:ENVIRONMENT = $expectedEnv
        $env:DENTISCAN_ENV = $expectedEnv
        $env:DENTISCAN_EXPERIMENTAL_5IA_QA_ENABLED = if ($desired5ia) { "true" } else { "false" }
        $env:DENTISCAN_EXPERIMENTAL_DEFAULT_POLICY = "DUAL_ROI_MAX_CONFIDENCE_SEVERITY_TIE_V1"
        if ($envMap["INTERNAL_SERVICE_SECRET"]) {
            $env:INTERNAL_SERVICE_SECRET = $envMap["INTERNAL_SERVICE_SECRET"]
        }

        $aiProcess = Start-Process -FilePath $paths.AiPython `
            -ArgumentList @("-m", "uvicorn", "backend.ai_service.main:app", "--host", "0.0.0.0", "--port", "8008") `
            -WorkingDirectory $paths.RepoRoot `
            -RedirectStandardOutput $paths.AiServiceLog `
            -RedirectStandardError $paths.AiServiceErrLog `
            -WindowStyle Hidden `
            -PassThru
    } finally {
        foreach ($k in $prevEnv.Keys) {
            if ($null -eq $prevEnv[$k]) { Remove-Item "Env:$k" -ErrorAction SilentlyContinue }
            else { Set-Item "Env:$k" -Value $prevEnv[$k] }
        }
    }

    if (-not $aiProcess) { return $false }
    $aiProcess.Id | Out-File -FilePath (Join-Path $paths.StateDir "ai_service.pid") -Encoding ascii

    $elapsed = 0
    while ($elapsed -lt 60) {
        Start-Sleep -Seconds 2
        $elapsed += 2
        if ($aiProcess.HasExited) { return $false }
        $check = Test-HttpHealthEndpoint -Uri "http://127.0.0.1:8008/health" -TimeoutSec 2
        if ($check.IsHealthy) {
            $state['ai_service_pid'] = $aiProcess.Id
            $state['ai_service_start_time'] = (Get-Date).ToString("o")
            $state['ai_service_managed'] = $true
            Set-DentiScanState -State $state
            Write-DentiScanLog "Servicio IA respondiendo en :8008 (${elapsed}s) | $modeSummary." -Level SUCCESS
            return $true
        }
    }
    return $false
}

function Stop-DentiScanAIService {
    [CmdletBinding()]
    param(
        [switch]$Force,
        [switch]$DryRun
    )

    $paths = Get-DentiScanPaths
    $state = Get-DentiScanState
    $listenOwners = @()
    try {
        $conns = Get-NetTCPConnection -LocalPort 8008 -State Listen -ErrorAction SilentlyContinue
        if ($conns) {
            $listenOwners = @($conns | Where-Object { $_.OwningProcess -gt 0 } | Select-Object -ExpandProperty OwningProcess -Unique)
        }
    } catch {}

    if ($listenOwners.Count -eq 0) {
        $owner = Get-DentiScanPortOwner -Port 8008
        if ($owner -and $owner.PID) {
            $listenOwners = @([int]$owner.PID)
        } elseif ($state['ai_service_pid']) {
            $pAlive = Get-Process -Id $state['ai_service_pid'] -ErrorAction SilentlyContinue
            if ($pAlive) { $listenOwners = @([int]$state['ai_service_pid']) }
        }
    }

    if ($listenOwners.Count -eq 0) {
        Write-DentiScanLog "No se detecto proceso activo en el puerto 8008." -Level INFO
        if (-not $DryRun) {
            $state['ai_service_pid'] = $null
            $state['ai_service_managed'] = $false
            Set-DentiScanState -State $state
        }
        return $true
    }

    foreach ($targetPid in $listenOwners) {
        $idCheck = Test-IsDentiScanAIProcess -TargetPid ([int]$targetPid)
        if (-not $idCheck.IsDentiScan) {
            Write-DentiScanLog "BLOQUEO SEGURIDAD PUERTO 8008: El proceso PID $targetPid ($($idCheck.ProcessName)) NO pertenece al Servicio IA DentiScan ($($idCheck.Reason))." -Level ERROR
            Write-DentiScanLog "Incluso con -Force, se RECHAZA detener procesos ajenos al proyecto." -Level ERROR
            return $false
        }

        if ($DryRun) {
            Write-DentiScanLog "[DryRun] Se detendria proceso IA DentiScan verificado PID $targetPid ($($idCheck.ExecutablePath))." -Level INFO
            continue
        }

        Write-DentiScanLog "Deteniendo servicio de IA DentiScan verificado (PID: $targetPid)..." -Level INFO
        try {
            Stop-Process -Id $targetPid -Force:$Force -ErrorAction Stop
            Start-Sleep -Seconds 2
            Write-DentiScanLog "Servicio de IA (PID $targetPid) detenido limpiamente." -Level SUCCESS
        } catch {
            Write-DentiScanLog "Error deteniendo PID $($targetPid): $($_.Exception.Message)" -Level ERROR
            return $false
        }
    }

    if (-not $DryRun) {
        foreach ($pidFile in @("ai_service.pid", "ai_service_qa_5ia.pid", "ai_service_default_off.pid")) {
            $pf = Join-Path $paths.StateDir $pidFile
            if (Test-Path $pf) { Remove-Item $pf -Force -ErrorAction SilentlyContinue }
        }
        $state['ai_service_pid'] = $null
        $state['ai_service_managed'] = $false
        Set-DentiScanState -State $state
    }
    return $true
}

# ------------------------------------------------------------------------------
# 8. Descubrimiento de Dispositivos Android (Fisicos y Emuladores)
# ------------------------------------------------------------------------------
function Get-DentiScanAndroidDevices {
    [CmdletBinding()]
    param()

    $paths = Get-DentiScanPaths
    $raw = & $paths.ADB devices -l 2>&1
    $results = [System.Collections.Generic.List[PSCustomObject]]::new()

    foreach ($line in $raw) {
        $trimmed = $line.Trim()
        if (-not $trimmed -or $trimmed -match "^List of devices" -or $trimmed -match "^\*") {
            continue
        }
        $parts = $trimmed -split "\s+"
        if ($parts.Count -lt 2) { continue }
        $serial = $parts[0]
        $state = $parts[1]
        $isEmulator = ($serial -like "emulator-*")

        $model = if ($trimmed -match "model:([^\s]+)") { $matches[1] } else { if ($isEmulator) { "Android Emulator" } else { "Dispositivo USB" } }
        $product = if ($trimmed -match "product:([^\s]+)") { $matches[1] } else { "" }
        $device = if ($trimmed -match "device:([^\s]+)") { $matches[1] } else { "" }

        $displayName = if ($isEmulator) {
            "Emulador Android ($serial - $model)"
        } else {
            "Celular Android ($serial - $model)"
        }

        $results.Add([PSCustomObject]@{
            Serial       = $serial
            State        = $state
            IsEmulator   = $isEmulator
            Model        = $model
            Product      = $product
            Device       = $device
            DisplayName  = $displayName
            IsAuthorized = ($state -eq "device")
        })
    }
    return $results
}

function Get-DentiScanPhysicalDevices {
    [CmdletBinding()]
    param()
    return @(Get-DentiScanAndroidDevices | Where-Object { -not $_.IsEmulator })
}

function Get-DentiScanEmulators {
    [CmdletBinding()]
    param()
    return @(Get-DentiScanAndroidDevices | Where-Object { $_.IsEmulator })
}

# ------------------------------------------------------------------------------
# 9. Configuracion de Red ADB Reverse por Dispositivo Especifico
# ------------------------------------------------------------------------------
function Set-DentiScanDeviceReversePorts {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$DeviceSerial,

        [ValidateSet('QA', 'Main')]
        [string]$Mode = 'Main'
    )

    $paths = Get-DentiScanPaths
    Write-DentiScanLog "Configurando puertos inversos ADB en dispositivo $DeviceSerial (Modo: $Mode)..." -Level INFO

    if ($Mode -eq 'QA') {
        & $paths.ADB -s $DeviceSerial reverse tcp:8000 tcp:8005 2>&1 | Out-Null
        & $paths.ADB -s $DeviceSerial reverse tcp:8005 tcp:8005 2>&1 | Out-Null
        & $paths.ADB -s $DeviceSerial reverse tcp:8008 tcp:8008 2>&1 | Out-Null
        Write-DentiScanLog "Puertos ADB configurados en $($DeviceSerial): tcp:8000 -> :8005, tcp:8005 -> :8005, tcp:8008 -> :8008" -Level SUCCESS
    } else {
        & $paths.ADB -s $DeviceSerial reverse tcp:8000 tcp:8000 2>&1 | Out-Null
        & $paths.ADB -s $DeviceSerial reverse tcp:8008 tcp:8008 2>&1 | Out-Null
        Write-DentiScanLog "Puertos ADB configurados en $($DeviceSerial): tcp:8000 -> :8000, tcp:8008 -> :8008" -Level SUCCESS
    }

    # Validar listado
    $revList = & $paths.ADB -s $DeviceSerial reverse --list 2>&1
    $has8005 = ($revList -match "tcp:8005")
    $has8000 = ($revList -match "tcp:8000")
    if ($has8005 -or $has8000) {
        Write-DentiScanLog "Verificacion de puertos inversos en $($DeviceSerial): OK" -Level SUCCESS
        return $true
    } else {
        Write-DentiScanLog "Aviso: ADB reverse no mostro puertos activos en $DeviceSerial." -Level WARN
        return $false
    }
}

function Set-DentiScanReversePorts {
    [CmdletBinding()]
    param(
        [ValidateSet('QA', 'Main')]
        [string]$Mode = 'Main'
    )

    $devices = Get-DentiScanAndroidDevices | Where-Object { $_.IsAuthorized }
    if ($devices.Count -eq 0) {
        Write-DentiScanLog "No hay dispositivos Android autorizados conectados para configurar reverse ports." -Level INFO
        return $false
    }

    foreach ($d in $devices) {
        Set-DentiScanDeviceReversePorts -DeviceSerial $d.Serial -Mode $Mode | Out-Null
    }
    return $true
}

# ------------------------------------------------------------------------------
# 10. Emulador Android (Arranque, Espera y Cierre)
# ------------------------------------------------------------------------------
function Start-DentiScanEmulator {
    [CmdletBinding()]
    param(
        [string]$AvdName = "Pixel_10_Pro",
        [int]$TimeoutSeconds = 300,
        [ValidateSet('QA', 'Main')]
        [string]$Mode = 'Main',
        [switch]$ColdBoot
    )

    $paths = Get-DentiScanPaths
    $state = Get-DentiScanState

    # 1. Comprobar si ya existe un emulador completamente listo (sys.boot_completed=1)
    $emulators = @(Get-DentiScanEmulators)
    foreach ($emu in $emulators) {
        if ($emu.IsAuthorized) {
            $bootCheck = & $paths.ADB -s $emu.Serial shell getprop sys.boot_completed 2>$null
            if ($bootCheck -and $bootCheck.Trim() -eq "1") {
                Write-DentiScanLog "Emulador Android ya activo y listo: $($emu.Serial) ($($emu.Model))." -Level SUCCESS
                Set-DentiScanDeviceReversePorts -DeviceSerial $emu.Serial -Mode $Mode | Out-Null
                return $emu.Serial
            }
        }
    }

    # 2. Comprobar si ya existe un emulador en proceso de arranque (offline o boot en progreso)
    # o si el proceso qemu-system-x86_64 ya esta ejecutandose
    $existingProcess = Get-Process -Name qemu-system-x86_64, emulator -ErrorAction SilentlyContinue | Select-Object -First 1
    $emuProcess = $null

    if ($emulators.Count -gt 0) {
        $firstEmu = $emulators[0]
        Write-DentiScanLog "Se detecto instancia existente de emulador ($($firstEmu.Serial), estado: $($firstEmu.State)). Esperando finalizacion de arranque..." -Level INFO
    } elseif ($existingProcess) {
        Write-DentiScanLog "Se detecto proceso de emulador en ejecucion (PID: $($existingProcess.Id), $($existingProcess.ProcessName)). Esperando conexion ADB..." -Level INFO
        $emuProcess = $existingProcess
    } else {
        # 3. Iniciar proceso del emulador
        Write-DentiScanLog "Iniciando emulador Android '$AvdName'..." -Level INFO

        $emuArgs = "-avd $AvdName"
        if ($ColdBoot) {
            $emuArgs += " -no-snapshot-load"
        }

        try {
            $emuProcess = Start-Process -FilePath $paths.Emulator -ArgumentList $emuArgs -WindowStyle Minimized -PassThru
            $state['emulator_started_by_manager'] = $true
            Set-DentiScanState -State $state
            Write-DentiScanLog "Proceso de emulador iniciado con PID $($emuProcess.Id)." -Level SUCCESS
        } catch {
            Write-DentiScanLog "Fallo al ejecutar el emulador: $($_.Exception.Message)" -Level ERROR
            return $null
        }
    }

    # 4. Espera estructurada con diagnostico en tiempo real (Polling cada 5 segundos)
    Write-DentiScanLog "Esperando inicializacion completa del sistema Android (limite: ${TimeoutSeconds}s)..." -Level INFO

    $elapsed = 0
    $interval = 5
    $currentTimeout = $TimeoutSeconds

    while ($elapsed -lt $currentTimeout) {
        Start-Sleep -Seconds $interval
        $elapsed += $interval

        $minElapsed = [math]::Floor($elapsed / 60).ToString("00")
        $secElapsed = ($elapsed % 60).ToString("00")
        $minLimit   = [math]::Floor($currentTimeout / 60).ToString("00")
        $secLimit   = ($currentTimeout % 60).ToString("00")
        $timeStr    = "[$($minElapsed):$secElapsed / $($minLimit):$secLimit]"

        # A. Verificar si el proceso del emulador murio prematuramente
        if ($emuProcess) {
            if ($emuProcess.HasExited) {
                $qemuAlive = Get-Process -Name qemu-system-x86_64 -ErrorAction SilentlyContinue | Select-Object -First 1
                if (-not $qemuAlive) {
                    Write-Host ""
                    Write-DentiScanLog "El proceso del emulador se detuvo inesperadamente (ExitCode: $($emuProcess.ExitCode))." -Level ERROR
                    return $null
                } else {
                    $emuProcess = $qemuAlive
                }
            }
        }

        # B. Consultar dispositivos emuladores en ADB
        $activeEmulators = @(Get-DentiScanEmulators)

        if ($activeEmulators.Count -eq 0) {
            Write-Host "$timeStr Inicializando hardware virtual y proceso QEMU..." -ForegroundColor Gray
            continue
        }

        $targetEmu = $activeEmulators[0]
        $ser = $targetEmu.Serial

        if (-not $targetEmu.IsAuthorized) {
            Write-Host "$timeStr Emulador detectado ($ser, $($targetEmu.State)). Cargando kernel de Android..." -ForegroundColor Yellow
            continue
        }

        # C. El dispositivo ya esta en estado 'device'; verificar boot_completed
        $bootProp = & $paths.ADB -s $ser shell getprop sys.boot_completed 2>$null
        $bootVal = if ($bootProp) { $bootProp.Trim() } else { "0" }

        if ($bootVal -ne "1") {
            $animProp = & $paths.ADB -s $ser shell getprop init.svc.bootanim 2>$null
            $animVal = if ($animProp) { $animProp.Trim() } else { "running" }
            Write-Host "$timeStr Android iniciando servicios del sistema ($ser, animacion: $animVal)..." -ForegroundColor Cyan
            continue
        }

        # D. sys.boot_completed es 1; validar disponibilidad del Package Manager
        $pmCheck = & $paths.ADB -s $ser shell pm path android 2>$null
        if ($pmCheck -and $pmCheck -match "package:") {
            Write-Host ""
            Write-DentiScanLog "Emulador Android ($ser) completamente iniciado y listo (${elapsed}s)." -Level SUCCESS

            Set-DentiScanDeviceReversePorts -DeviceSerial $ser -Mode $Mode | Out-Null
            return $ser
        } else {
            Write-Host "$timeStr Esperando que el Package Manager de Android este listo..." -ForegroundColor Cyan
            continue
        }
    }

    Write-Host ""
    Write-DentiScanLog "El emulador no completo el arranque dentro de los ${currentTimeout} segundos." -Level WARN

    $stillRunning = Get-Process -Name qemu-system-x86_64, emulator -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($stillRunning) {
        Write-Host "El proceso del emulador sigue activo (PID: $($stillRunning.Id))." -ForegroundColor Yellow
        $extend = Read-Host "¿Desea esperar 120 segundos adicionales para que termine de arrancar? (S/N)"
        if ($extend -match "^[sSyY]") {
            return (Start-DentiScanEmulator -AvdName $AvdName -TimeoutSeconds 120)
        }
    }

    Write-DentiScanLog "Espera de arranque del emulador finalizada sin conexion." -Level WARN
    return $null
}

function Stop-DentiScanEmulator {
    [CmdletBinding()]
    param(
        [switch]$Force
    )

    $paths = Get-DentiScanPaths
    $state = Get-DentiScanState

    $emulators = @(Get-DentiScanEmulators)
    if ($emulators.Count -eq 0) {
        Write-DentiScanLog "No hay emuladores Android activos para cerrar." -Level INFO
        $state['emulator_started_by_manager'] = $false
        Set-DentiScanState -State $state
        return $true
    }

    foreach ($emu in $emulators) {
        $serial = $emu.Serial
        Write-DentiScanLog "Enviando senal de apagado ordenado al emulador Android ($serial)..." -Level INFO
        try {
            & $paths.ADB -s $serial emu kill | Out-Null
            Start-Sleep -Seconds 2
            Write-DentiScanLog "Emulador Android ($serial) cerrado correctamente." -Level SUCCESS
        } catch {
            Write-DentiScanLog "No se pudo cerrar el emulador mediante ADB: $($_.Exception.Message)" -Level WARN
            if ($Force) {
                Get-Process -Name qemu-system-x86_64, emulator -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
            }
        }
    }

    $state['emulator_started_by_manager'] = $false
    Set-DentiScanState -State $state
    return $true
}

# ------------------------------------------------------------------------------
# 11. Integracion con KeePassXC (Gestor de Credenciales)
# ------------------------------------------------------------------------------
function Get-DentiScanKeePassXCStatus {
    [CmdletBinding()]
    param()

    $paths = Get-DentiScanPaths
    $proc = Get-Process KeePassXC -ErrorAction SilentlyContinue | Select-Object -First 1
    $officialVault = "C:\Project\DentiScan_Secure\DentiScan_Credenciales.kdbx"

    return [PSCustomObject]@{
        IsInstalled = ($null -ne $paths.KeePassXC)
        Path        = $paths.KeePassXC
        VaultPath   = $officialVault
        VaultExists = (Test-Path $officialVault)
        IsRunning   = ($null -ne $proc)
        PID         = if ($proc) { $proc.Id } else { $null }
    }
}

function Start-DentiScanKeePassXC {
    [CmdletBinding()]
    param(
        [switch]$DryRun
    )

    $status = Get-DentiScanKeePassXCStatus
    if (-not $status.IsInstalled) {
        Write-DentiScanLog "KeePassXC no se encuentra instalado en las rutas estandar del sistema." -Level WARN
        Write-DentiScanLog "Descarga recomendada: https://keepassxc.org/" -Level INFO
        return $false
    }

    if ($status.IsRunning) {
        Write-DentiScanLog "KeePassXC ya se encuentra en ejecucion (PID: $($status.PID))." -Level SUCCESS
        return $true
    }

    Write-DentiScanLog "Iniciando gestor de contrasenas KeePassXC..." -Level INFO
    $vaultArgs = if ($status.VaultExists) { "`"$($status.VaultPath)`"" } else { "" }

    if ($DryRun) {
        Write-DentiScanLog "[DryRun] Se ejecutaria: '$($status.Path)' $vaultArgs" -Level INFO
        return $true
    }

    try {
        if ($status.VaultExists) {
            Start-Process -FilePath $status.Path -ArgumentList $vaultArgs
        } else {
            Start-Process -FilePath $status.Path
        }
        Start-Sleep -Seconds 2
        $newProc = Get-Process KeePassXC -ErrorAction SilentlyContinue | Select-Object -First 1
        $pidStr = if ($newProc) { "PID: $($newProc.Id)" } else { "Activo" }
        Write-DentiScanLog "KeePassXC abierto correctamente ($pidStr). Boveda: $($status.VaultPath). Desbloquee su boveda personalmente." -Level SUCCESS
        return $true
    } catch {
        Write-DentiScanLog "No se pudo abrir KeePassXC: $($_.Exception.Message)" -Level ERROR
        return $false
    }
}

function Stop-DentiScanKeePassXC {
    [CmdletBinding()]
    param(
        [switch]$Force
    )

    $status = Get-DentiScanKeePassXCStatus
    if (-not $status.IsRunning) {
        Write-DentiScanLog "KeePassXC no se encuentra en ejecucion." -Level INFO
        return $true
    }

    Write-DentiScanLog "Cerrando KeePassXC (PID: $($status.PID))..." -Level INFO
    try {
        Stop-Process -Id $status.PID -ErrorAction Stop
        Start-Sleep -Seconds 1
        Write-DentiScanLog "KeePassXC cerrado exitosamente." -Level SUCCESS
        return $true
    } catch {
        Write-DentiScanLog "No se pudo cerrar normalmente KeePassXC: $($_.Exception.Message)" -Level WARN
        if ($Force) {
            Stop-Process -Id $status.PID -Force -ErrorAction SilentlyContinue
            return $true
        }
        return $false
    }
}

# ------------------------------------------------------------------------------
# 12. Comprobacion y Aseguramiento de Backend QA (Reutilizacion sin duplicacion)
# ------------------------------------------------------------------------------
function Test-DentiScanBackendReady {
    [CmdletBinding()]
    param(
        [ValidateSet('Main', 'QA')]
        [string]$Mode = 'Main'
    )

    if (-not (Test-DockerEngineRunning)) { return $false }
    $paths = Get-DentiScanPaths
    $aiHealth = Test-HttpHealthEndpoint -Uri "http://127.0.0.1:8008/health" -TimeoutSec 2
    if (-not $aiHealth.IsHealthy) { return $false }

    if ($Mode -eq 'Main') {
        $pgInspect = & $paths.Docker inspect dentiscan-postgres --format '{{if .State.Health}}{{.State.Health.Status}}{{else}}none{{end}}' 2>$null
        if (-not ($pgInspect -and $pgInspect.Trim() -eq "healthy")) { return $false }
        $gwHealth = Test-HttpHealthEndpoint -Uri "http://127.0.0.1:8000/health" -TimeoutSec 2
        return [bool]$gwHealth.IsHealthy
    }

    $pgInspect = & $paths.Docker inspect dentiscan-postgres-test --format '{{if .State.Health}}{{.State.Health.Status}}{{else}}none{{end}}' 2>$null
    if (-not ($pgInspect -and $pgInspect.Trim() -eq "healthy")) { return $false }
    $gwHealth = Test-HttpHealthEndpoint -Uri "http://127.0.0.1:8005/health" -TimeoutSec 2
    return [bool]$gwHealth.IsHealthy
}

function Test-DentiScanOpposingStackSafeToStop {
    [CmdletBinding()]
    param(
        [ValidateSet('Main', 'QA')]
        [string]$OpposingStack,
        [switch]$DryRun
    )

    $paths = Get-DentiScanPaths
    if (-not (Test-DockerEngineRunning)) { return $true }

    # 1. Comprobar conexiones TCP establecidas activas hacia Gateway o IA antes de detener
    $targetGwPort = if ($OpposingStack -eq 'Main') { 8000 } else { 8005 }
    $activeHttp = @(Get-NetTCPConnection -LocalPort $targetGwPort -State Established -ErrorAction SilentlyContinue)
    if ($activeHttp.Count -gt 0 -and -not $DryRun) {
        Write-DentiScanLog "Detectadas $($activeHttp.Count) conexiones HTTP activas en :$targetGwPort. Esperando cierre ordenado (3s)..." -Level WARN
        Start-Sleep -Seconds 3
    }

    # 2. Comprobar transacciones SQL activas en la DB del stack opuesto (sin matar escrituras en vuelo)
    $pgCtr = if ($OpposingStack -eq 'Main') { "dentiscan-postgres" } else { "dentiscan-postgres-test" }
    $pgState = & $paths.Docker inspect $pgCtr --format '{{.State.Status}}' 2>$null
    if ($pgState -and $pgState.Trim() -eq "running") {
        $envPath = if ($OpposingStack -eq 'Main') { $paths.EnvLocalFile } else { $paths.EnvTestFile }
        $envMap = Read-DentiScanDotEnv -Path $envPath
        $pgUser = $envMap["POSTGRES_USER"]
        $pgDb = $envMap["POSTGRES_DB"]
        if ($pgUser -and $pgDb) {
            $sql = "SELECT count(*) FROM pg_stat_activity WHERE datname = '$pgDb' AND state = 'active' AND pid <> pg_backend_pid() AND query NOT ILIKE '%pg_stat_activity%';"
            $activeQueries = & $paths.Docker exec $pgCtr psql -U $pgUser -d $pgDb -At -c $sql 2>$null
            $qCount = 0
            [int]::TryParse("$activeQueries".Trim(), [ref]$qCount) | Out-Null
            if ($qCount -gt 0) {
                if ($DryRun) {
                    Write-DentiScanLog "[DryRun] Aviso: $qCount transacciones SQL activas detectadas en $pgCtr ($pgDb)." -Level WARN
                } else {
                    Write-DentiScanLog "Hay $qCount transacciones activas en $pgCtr ($pgDb). Esperando drenaje..." -Level WARN
                    Start-Sleep -Seconds 4
                    $activeAfter = & $paths.Docker exec $pgCtr psql -U $pgUser -d $pgDb -At -c $sql 2>$null
                    $qAfter = 0
                    [int]::TryParse("$activeAfter".Trim(), [ref]$qAfter) | Out-Null
                    if ($qAfter -gt 0) {
                        Write-DentiScanLog "BLOQUEO CAMBIO DE ENTORNO: Persisten $qAfter operaciones activas en $pgDb. Finalicelas antes de cambiar de stack." -Level ERROR
                        return $false
                    }
                }
            }
        }
    }
    return $true
}

function Stop-DentiScanOpposingStackIfRunning {
    [CmdletBinding()]
    param(
        [ValidateSet('Main', 'QA')]
        [string]$TargetMode,
        [switch]$DryRun
    )

    $paths = Get-DentiScanPaths
    if (-not (Test-DockerEngineRunning)) { return $true }

    if ($TargetMode -eq 'Main') {
        $qaRunning = & $paths.Docker ps --filter "name=dentiscan-.*-test" --format "{{.Names}}" 2>$null
        if ($qaRunning) {
            $safe = Test-DentiScanOpposingStackSafeToStop -OpposingStack 'QA' -DryRun:$DryRun
            if (-not $safe) { return $false }
            if ($DryRun) {
                Write-DentiScanLog "[DryRun] Se ejecutaria: docker compose -f docker-compose.test.yml --env-file .env.test stop (sin borrar volumenes QA)." -Level INFO
                return $true
            }
            Write-DentiScanLog "Deteniendo entorno QA (docker compose stop, volumenes preservados) para mantener solo Stack Principal activo..." -Level INFO
            $stopQaRes = Invoke-DentiScanDockerCompose -ComposeFile $paths.ComposeTestFile -EnvFile $paths.EnvTestFile -CommandArgs "stop"
            if (-not $stopQaRes.Success) {
                Write-DentiScanLog "Error deteniendo entorno QA para cambiar a Main: $($stopQaRes.Combined)" -Level ERROR
                return $false
            }
        }
    } else {
        $mainRunning = & $paths.Docker ps --filter "name=^dentiscan-(gateway|postgres|identity|professional|clinic|subscription)$" --format "{{.Names}}" 2>$null
        if ($mainRunning) {
            $safe = Test-DentiScanOpposingStackSafeToStop -OpposingStack 'Main' -DryRun:$DryRun
            if (-not $safe) { return $false }
            if ($DryRun) {
                Write-DentiScanLog "[DryRun] Se ejecutaria: docker compose -f docker-compose.yml --env-file .env.local stop (sin borrar volumenes)." -Level INFO
                return $true
            }
            Write-DentiScanLog "Deteniendo Stack Principal de forma no destructiva (docker compose stop) para aislar QA..." -Level INFO
            $stopMainRes = Invoke-DentiScanDockerCompose -ComposeFile $paths.ComposeMainFile -EnvFile $paths.EnvLocalFile -CommandArgs "stop"
            if (-not $stopMainRes.Success) {
                Write-DentiScanLog "Error deteniendo Stack Principal para cambiar a QA: $($stopMainRes.Combined)" -Level ERROR
                return $false
            }
        }
    }
    return $true
}

function Ensure-DentiScanMainContainersReady {
    [CmdletBinding()]
    param([switch]$DryRun)

    $paths = Get-DentiScanPaths
    if (-not (Test-Path $paths.ComposeMainFile) -or -not (Test-Path $paths.EnvLocalFile)) {
        Write-DentiScanLog "Falta docker-compose.yml o .env.local." -Level ERROR
        return $false
    }

    if (-not (Stop-DentiScanOpposingStackIfRunning -TargetMode 'Main' -DryRun:$DryRun)) { return $false }

    $gwHealth = Test-HttpHealthEndpoint -Uri "http://127.0.0.1:8000/health" -TimeoutSec 2
    $pgInspect = if (Test-DockerEngineRunning) { & $paths.Docker inspect dentiscan-postgres --format '{{if .State.Health}}{{.State.Health.Status}}{{else}}none{{end}}' 2>$null } else { "" }
    $pgHealthy = ($pgInspect -and $pgInspect.Trim() -eq "healthy")
    if ($gwHealth.IsHealthy -and $pgHealthy) {
        Write-DentiScanLog "PostgreSQL Principal (:5432) y API Gateway Principal (:8000) ya estan activos y saludables (Modo 4/5)." -Level SUCCESS
        return $true
    }

    if ($DryRun) {
        Write-DentiScanLog "[DryRun] Se ejecutaria: docker compose -f docker-compose.yml --env-file .env.local up -d" -Level INFO
        return $true
    }

    Write-DentiScanLog "Levantando Stack Principal DentiScan (docker-compose.yml)..." -Level INFO
    $res = Invoke-DentiScanDockerCompose -ComposeFile $paths.ComposeMainFile -EnvFile $paths.EnvLocalFile -CommandArgs "up -d"
    if (-not $res.Success) { Write-DentiScanLog "Aviso docker compose Main: $($res.StdErr)" -Level WARN }

    $elapsed = 0
    while ($elapsed -lt 45) {
        $chk = Test-HttpHealthEndpoint -Uri "http://127.0.0.1:8000/health" -TimeoutSec 2
        if ($chk.IsHealthy) {
            Write-DentiScanLog "Stack Principal (:8000 / :5432) operativo y saludable." -Level SUCCESS
            return $true
        }
        Start-Sleep -Seconds 2
        $elapsed += 2
    }
    Write-DentiScanLog "API Gateway Principal (:8000) no respondio tras ${elapsed}s." -Level ERROR
    return $false
}

function Ensure-DentiScanQAContainersReady {
    [CmdletBinding()]
    param(
        [bool]$EnableExperimental5IA = $true,
        [switch]$DryRun
    )

    $paths = Get-DentiScanPaths
    $desired5ia = [bool]$EnableExperimental5IA
    if (-not (Test-Path $paths.ComposeTestFile) -or -not (Test-Path $paths.EnvTestFile)) {
        Write-DentiScanLog "Falta docker-compose.test.yml o .env.test." -Level ERROR
        return $false
    }

    if (-not (Stop-DentiScanOpposingStackIfRunning -TargetMode 'QA' -DryRun:$DryRun)) { return $false }

    $gwHealth = Test-HttpHealthEndpoint -Uri "http://127.0.0.1:8005/health" -TimeoutSec 2
    $pgInspect = if (Test-DockerEngineRunning) { & $paths.Docker inspect dentiscan-postgres-test --format '{{if .State.Health}}{{.State.Health.Status}}{{else}}none{{end}}' 2>$null } else { "" }
    $pgHealthy = ($pgInspect -and $pgInspect.Trim() -eq "healthy")
    $gwGuardMatch = $false
    if ($gwHealth.IsHealthy -and $gwHealth.ResponseBody) {
        try { $gwGuardMatch = ([bool]($gwHealth.ResponseBody | ConvertFrom-Json).experimental_5ia_qa_guard.allowed_in_env -eq $desired5ia) } catch {}
    }

    if ($gwHealth.IsHealthy -and $pgHealthy -and $gwGuardMatch) {
        Write-DentiScanLog "Entorno QA (:8005 / :5433) ya activo y saludable (5-IA=$desired5ia)." -Level SUCCESS
        return $true
    }

    if ($DryRun) {
        Write-DentiScanLog "[DryRun] Se levantaria docker-compose.test.yml --env-file .env.test (5-IA QA=$desired5ia)." -Level INFO
        return $true
    }

    $prevEnv = @{
        ENVIRONMENT                           = $env:ENVIRONMENT
        DENTISCAN_ENV                         = $env:DENTISCAN_ENV
        DENTISCAN_EXPERIMENTAL_5IA_QA_ENABLED = $env:DENTISCAN_EXPERIMENTAL_5IA_QA_ENABLED
        DENTISCAN_EXPERIMENTAL_DEFAULT_POLICY = $env:DENTISCAN_EXPERIMENTAL_DEFAULT_POLICY
    }
    try {
        $env:ENVIRONMENT = "testing"
        $env:DENTISCAN_ENV = "testing"
        $env:DENTISCAN_EXPERIMENTAL_5IA_QA_ENABLED = if ($desired5ia) { "true" } else { "false" }
        $env:DENTISCAN_EXPERIMENTAL_DEFAULT_POLICY = "DUAL_ROI_MAX_CONFIDENCE_SEVERITY_TIE_V1"

        $cmdArgs = if ($gwHealth.IsHealthy -and $pgHealthy -and -not $gwGuardMatch) { "up -d --force-recreate --no-deps gateway-test" } else { "up -d" }
        Invoke-DentiScanDockerCompose -ComposeFile $paths.ComposeTestFile -EnvFile $paths.EnvTestFile -CommandArgs $cmdArgs | Out-Null

        $elapsed = 0
        while ($elapsed -lt 35) {
            $chk = Test-HttpHealthEndpoint -Uri "http://127.0.0.1:8005/health" -TimeoutSec 2
            if ($chk.IsHealthy -and $chk.ResponseBody) {
                try {
                    if ([bool]($chk.ResponseBody | ConvertFrom-Json).experimental_5ia_qa_guard.allowed_in_env -eq $desired5ia) {
                        Write-DentiScanLog "API Gateway QA (:8005) operativo (5-IA QA V6=$desired5ia)." -Level SUCCESS
                        return $true
                    }
                } catch {}
            }
            Start-Sleep -Seconds 2
            $elapsed += 2
        }
        return $false
    } finally {
        foreach ($k in $prevEnv.Keys) {
            if ($null -eq $prevEnv[$k]) { Remove-Item "Env:$k" -ErrorAction SilentlyContinue }
            else { Set-Item "Env:$k" -Value $prevEnv[$k] }
        }
    }
}

function Ensure-DentiScanBackendReady {
    [CmdletBinding()]
    param(
        [ValidateSet('Main', 'QA')]
        [string]$Mode = 'Main',
        [switch]$DryRun,
        [switch]$NonInteractive,
        [bool]$EnableExperimental5IA = $false
    )

    Write-DentiScanLog "Preparando Backend ($Mode) e IA (:8008) sin stacks simultaneos..." -Level STEP
    if (-not (Test-DockerEngineRunning)) {
        if ($DryRun) {
            Write-DentiScanLog "[DryRun] Se verificaria/iniciaria Docker Desktop." -Level WARN
        } elseif (-not (Start-DockerDesktopAndWait -TimeoutSeconds 60)) {
            return $false
        }
    }

    $stackOk = if ($Mode -eq 'Main') {
        Ensure-DentiScanMainContainersReady -DryRun:$DryRun
    } else {
        Ensure-DentiScanQAContainersReady -EnableExperimental5IA:$EnableExperimental5IA -DryRun:$DryRun
    }
    if (-not $stackOk -and -not $DryRun) { return $false }

    $aiOk = Start-DentiScanAIService -DryRun:$DryRun -Mode $Mode -EnableExperimental5IA:($Mode -eq 'QA' -and $EnableExperimental5IA)
    if (-not $aiOk -and -not $DryRun) { return $false }

    if (-not $DryRun) {
        $state = Get-DentiScanState
        $state['active_stack'] = $Mode
        $state['last_started'] = (Get-Date).ToString("o")
        Set-DentiScanState -State $state
    }
    return $true
}

# ------------------------------------------------------------------------------
# 12.1 Diagnostico Exhaustivo de la Pila Principal (Main Stack / :8000 / :5432)
# ------------------------------------------------------------------------------
function Get-DentiScanMainStackStatus {
    [CmdletBinding()]
    param()

    $paths = Get-DentiScanPaths
    $dockerOk = Test-DockerEngineRunning

    # 1. Comprobacion de salud HTTP nativa en el Gateway (:8000)
    $gwHealth = Test-HttpHealthEndpoint -Uri "http://127.0.0.1:8000/health" -TimeoutSec 3
    $isDbHealthy = $false
    $version = ""
    $downstream = @{}

    if ($gwHealth.IsHealthy -and $gwHealth.ResponseBody) {
        try {
            $parsed = $gwHealth.ResponseBody | ConvertFrom-Json
            $isDbHealthy = [bool]$parsed.database
            $version = $parsed.version
            if ($parsed.downstream_services) {
                $downstream = $parsed.downstream_services
            }
        } catch {}
    }

    # 2. Comprobacion de los 6 contenedores Docker que componen la Pila Principal
    $containersDef = @(
        @{ Service = "gateway";              Container = "dentiscan-gateway";       Port = "8000" },
        @{ Service = "postgres";             Container = "dentiscan-postgres";      Port = "5432 (Int)" },
        @{ Service = "identity-service";     Container = "dentiscan-identity";      Port = "8001 (Int)" },
        @{ Service = "professional-service"; Container = "dentiscan-professional";  Port = "8002 (Int)" },
        @{ Service = "clinic-service";       Container = "dentiscan-clinic";        Port = "8003 (Int)" },
        @{ Service = "subscription-service"; Container = "dentiscan-subscription";  Port = "8004 (Int)" }
    )

    $containerResults = @()
    $runningCount = 0

    if ($dockerOk) {
        foreach ($c in $containersDef) {
            $targetContainer = $c.Container

            # Resolver clinic-service en caso de colision historica con 924e09bdfbae_dentiscan-clinic
            if ($c.Container -eq "dentiscan-clinic") {
                $replaceInspect = & $paths.Docker inspect 924e09bdfbae_dentiscan-clinic --format '{{.State.Status}}' 2>$null
                if ($replaceInspect -and $replaceInspect.Trim() -eq "running") {
                    $targetContainer = "924e09bdfbae_dentiscan-clinic"
                }
            }

            $cState = & $paths.Docker inspect $targetContainer --format '{{.State.Status}}' 2>$null
            $cHealth = & $paths.Docker inspect $targetContainer --format '{{if .State.Health}}{{.State.Health.Status}}{{else}}none{{end}}' 2>$null

            $isRun = ($cState -and $cState.Trim() -eq "running")
            if ($isRun) { $runningCount++ }

            $containerResults += [PSCustomObject]@{
                Service       = $c.Service
                ContainerName = $targetContainer
                Port          = $c.Port
                Status        = if ($cState) { $cState.Trim() } else { "detenido" }
                Health        = if ($cHealth) { $cHealth.Trim() } else { "none" }
                IsRunning     = $isRun
            }
        }
    }

    # 3. Identificacion del proceso en puerto 5432 del Host Windows
    $hostPgOwner = Get-DentiScanPortOwner -Port 5432
    $hostPgName = if ($hostPgOwner) { $hostPgOwner.ProcessName } else { "Ninguno" }

    $isStackRunning = ($gwHealth.IsHealthy -or $runningCount -ge 4)

    return [PSCustomObject]@{
        IsActive           = $isStackRunning
        GatewayHealthy     = $gwHealth.IsHealthy
        GatewayStatusCode  = $gwHealth.StatusCode
        Version            = $version
        DatabaseHealthy    = $isDbHealthy
        DownstreamServices = $downstream
        RunningContainers  = $runningCount
        TotalContainers    = $containersDef.Count
        Containers         = $containerResults
        HostPort5432Owner  = $hostPgName
    }
}

# ------------------------------------------------------------------------------
# 13. Administracion de Sesiones Flutter (Emulador y Celular Fisico)
# ------------------------------------------------------------------------------
function Start-DentiScanFlutterSession {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateSet('Emulator', 'Device')]
        [string]$Target,

        [Parameter(Mandatory = $true)]
        [string]$DeviceSerial,

        [ValidateSet('QA', 'Main')]
        [string]$Mode = 'Main',

        [bool]$EnableExperimental5IA = $false,

        [switch]$DryRun
    )

    $paths = Get-DentiScanPaths
    $state = Get-DentiScanState
    $frontendDir = Join-Path $paths.RepoRoot "frontend"

    $pidKey = if ($Target -eq 'Emulator') { 'flutter_emulator_pid' } else { 'flutter_device_pid' }
    $existingPid = $state[$pidKey]

    if (-not $DryRun -and $existingPid) {
        $proc = Get-Process -Id $existingPid -ErrorAction SilentlyContinue
        if ($proc) {
            Write-DentiScanLog "Ya existe una consola de Flutter en ejecucion para $Target (PID: $existingPid)." -Level WARN
            $reopen = Read-Host "¿Desea iniciar una nueva sesion adicional de Flutter en $DeviceSerial? (S/N)"
            if ($reopen -notmatch "^[sSyY]") {
                Write-DentiScanLog "Operacion cancelada. Se mantiene la sesion actual." -Level INFO
                return $true
            }
        }
    }

    Write-DentiScanLog "Preparando ejecucion de DentiScan Flutter en $Target ($DeviceSerial)..." -Level STEP

    $apiUrl = if ($Mode -eq 'Main') {
        if ($Target -eq 'Emulator') { "http://10.0.2.2:8000" } else { "http://127.0.0.1:8000" }
    } else {
        if ($Target -eq 'Emulator') { "http://10.0.2.2:8005" } else { "http://127.0.0.1:8005" }
    }

    $flutterArgs = "run -d $DeviceSerial --dart-define=API_BASE_URL=$apiUrl"
    if ($Mode -eq 'QA' -and $EnableExperimental5IA) {
        $flutterArgs += " --dart-define=DENTISCAN_EXPERIMENTAL_5IA_QA=true --dart-define=DENTISCAN_ENV=testing"
    } else {
        $flutterArgs += " --dart-define=DENTISCAN_EXPERIMENTAL_5IA_QA=false --dart-define=DENTISCAN_ENV=development"
    }

    $title = if ($Target -eq 'Emulator') { "DentiScan Flutter - Emulador ($DeviceSerial)" } else { "DentiScan Flutter - Celular Fisico ($DeviceSerial)" }

    $cmdString = "cd '$frontendDir'; `$host.UI.RawUI.WindowTitle = '$title'; Write-Host '===================================================' -ForegroundColor Cyan; Write-Host '   $title   ' -ForegroundColor Cyan; Write-Host '   API: $apiUrl | Modo: $Mode (5-IA=$EnableExperimental5IA)   ' -ForegroundColor Gray; Write-Host '===================================================' -ForegroundColor Cyan; & '$($paths.Flutter)' $flutterArgs"

    if ($DryRun) {
        Write-DentiScanLog "[DryRun] Se ejecutaria en consola independiente: flutter $flutterArgs en frontend/" -Level INFO
        return $true
    }

    if ($Target -eq 'Emulator') {
        # Evita INSTALL_FAILED_INSUFFICIENT_STORAGE por caches acumuladas en el emulador
        & $paths.ADB -s $DeviceSerial shell "pm trim-caches 2G" 2>&1 | Out-Null
    }

    $proc = Start-Process powershell.exe -ArgumentList @("-NoExit", "-Command", $cmdString) -PassThru
    Start-Sleep -Seconds 2

    $state[$pidKey] = $proc.Id
    $state['last_flutter_target'] = $Target
    $state['last_flutter_serial'] = $DeviceSerial
    Set-DentiScanState -State $state

    Write-DentiScanLog "Consola de Flutter abierta en una ventana independiente (PID: $($proc.Id)) | $flutterArgs" -Level SUCCESS
    return $true
}

function Stop-DentiScanFlutterSession {
    [CmdletBinding()]
    param(
        [ValidateSet('Emulator', 'Device', 'All')]
        [string]$Target = 'All',

        [switch]$Force
    )

    $state = Get-DentiScanState
    $targetsToStop = if ($Target -eq 'All') { @('Emulator', 'Device') } else { @($Target) }

    foreach ($t in $targetsToStop) {
        $pidKey = if ($t -eq 'Emulator') { 'flutter_emulator_pid' } else { 'flutter_device_pid' }
        $targetPid = $state[$pidKey]

        if (-not $targetPid) {
            Write-DentiScanLog "No hay ninguna sesion activa de Flutter registrada para $t." -Level INFO
            continue
        }

        Write-DentiScanLog "Deteniendo consola de Flutter para $t (PID: $targetPid)..." -Level INFO
        try {
            & taskkill /PID $targetPid /T /F 2>&1 | Out-Null
            Start-Sleep -Seconds 1
            Write-DentiScanLog "Consola de Flutter para $t finalizada exitosamente." -Level SUCCESS
        } catch {
            Write-DentiScanLog "No se pudo detener el proceso de Flutter ($targetPid): $($_.Exception.Message)" -Level WARN
        }

        $state[$pidKey] = $null
    }

    Set-DentiScanState -State $state
    return $true
}

# ------------------------------------------------------------------------------
# Exportacion de Miembros del Modulo
# ------------------------------------------------------------------------------
Export-ModuleMember -Function `
    Get-DentiScanPaths, `
    Read-DentiScanDotEnv, `
    Write-DentiScanLog, `
    Get-DentiScanState, `
    Set-DentiScanState, `
    Get-DentiScanPortOwner, `
    Test-HttpHealthEndpoint, `
    Test-DockerEngineRunning, `
    Start-DockerDesktopAndWait, `
    Invoke-DentiScanDockerCompose, `
    Test-IsDentiScanAIProcess, `
    Start-DentiScanAIService, `
    Stop-DentiScanAIService, `
    Get-DentiScanAndroidDevices, `
    Get-DentiScanPhysicalDevices, `
    Get-DentiScanEmulators, `
    Set-DentiScanDeviceReversePorts, `
    Set-DentiScanReversePorts, `
    Start-DentiScanEmulator, `
    Stop-DentiScanEmulator, `
    Get-DentiScanKeePassXCStatus, `
    Start-DentiScanKeePassXC, `
    Stop-DentiScanKeePassXC, `
    Test-DentiScanBackendReady, `
    Test-DentiScanOpposingStackSafeToStop, `
    Stop-DentiScanOpposingStackIfRunning, `
    Ensure-DentiScanMainContainersReady, `
    Ensure-DentiScanQAContainersReady, `
    Ensure-DentiScanBackendReady, `
    Get-DentiScanMainStackStatus, `
    Start-DentiScanFlutterSession, `
    Stop-DentiScanFlutterSession
