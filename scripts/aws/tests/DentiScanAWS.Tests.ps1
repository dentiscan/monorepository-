# ==============================================================================
# DentiScanAWS.Tests.ps1 (Pester 3.4 compatible)
# Suite automatizada offline + verificacion read-only para V18 AWS Launchers
# Cero recursos AWS reales modificados; sin literales de credenciales reales.
# ==============================================================================

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..\..\..")).Path
$awsScriptsDir = Join-Path $repoRoot "scripts\aws"
$commonModulePath = Join-Path $awsScriptsDir "DentiScanAWS.Common.psm1"
$startScriptPath = Join-Path $awsScriptsDir "Start-DentiScanAWS.ps1"
$stopScriptPath = Join-Path $awsScriptsDir "Stop-DentiScanAWS.ps1"
$statusScriptPath = Join-Path $awsScriptsDir "Get-DentiScanAWSStatus.ps1"

Import-Module $commonModulePath -Force -DisableNameChecking

function New-MockPathsSandbox {
    param([string]$BaseDir)

    $stateDir = Join-Path $BaseDir "deploy\aws\state"
    $deployAwsDir = Join-Path $BaseDir "deploy\aws"
    $scriptsDir = Join-Path $BaseDir "deploy\aws\scripts"
    $seedDir = Join-Path $BaseDir "deploy\aws\seed\sample_images"
    $secureDir = Join-Path $BaseDir "secure_mock"
    $aiDir = Join-Path $BaseDir "backend\ai_service"
    foreach ($d in @($stateDir, $scriptsDir, $seedDir, $secureDir, $aiDir)) {
        New-Item -ItemType Directory -Force -Path $d | Out-Null
    }
    Set-Content -Path (Join-Path $deployAwsDir "docker-compose.cloud.yml") -Value "# mock" -Encoding UTF8

    $pyLog = Join-Path $BaseDir "py_calls.log"
    $mockPy = Join-Path $BaseDir "mock_py.cmd"
    $pyBody = @"
@echo off
echo %*>>"$pyLog"
echo {"online_verified":true,"tls":{"tls_valid":true},"inference_45_ok":true,"inference_5ia_ok":true,"s3_ok":true,"isolation_403_ok":true}
exit /b 0
"@
    Set-Content -Path $mockPy -Value $pyBody -Encoding ASCII

    $scpLog = Join-Path $BaseDir "scp_calls.log"
    $mockScp = Join-Path $BaseDir "mock_scp.cmd"
    Set-Content -Path $mockScp -Value "@echo off`r`necho %*>>`"$scpLog`"`r`nexit /b 0" -Encoding ASCII

    $mockGitBash = "C:\Program Files\Git\bin\bash.exe"
    if (-not (Test-Path $mockGitBash)) {
        $mockGitBash = Join-Path $BaseDir "Git\bin\bash.exe"
        New-Item -ItemType Directory -Force -Path (Split-Path -Parent $mockGitBash) | Out-Null
        Set-Content -Path $mockGitBash -Value "mock" -Encoding ASCII
    }

    return [PSCustomObject]@{
        RepoRoot         = $BaseDir
        ScriptsAwsDir    = $awsScriptsDir
        DeployAwsDir     = $deployAwsDir
        StateDir         = $stateDir
        LockDir          = (Join-Path $stateDir ".aws_ops.lock")
        DeployLockDir    = (Join-Path $stateDir ".deploy.lock")
        ActiveRecordPath = (Join-Path $stateDir "active_aws_deployment.json")
        OpsLogPath       = (Join-Path $stateDir "aws_ops.log")
        SecureDir        = $secureDir
        DuckDnsDpapiPath = (Join-Path $secureDir "duckdns_token.dpapi")
        CloudSecretsPath = (Join-Path $secureDir "cloud_v18_secrets.dpapi")
        DemoViewerCmd    = (Join-Path $secureDir "VER_CUENTAS_DEMO_V18.cmd")
        ApkV16Path       = (Join-Path $repoRoot "docs\entrega\V16\DentiScan_Cloud_Android_V16.apk")
        SampleImagesDir  = $seedDir
        AwsCli           = "C:\Program Files\Amazon\AWSCLIV2\aws.exe"
        GitBash          = $mockGitBash
        SshExe           = "C:\Windows\System32\OpenSSH\ssh.exe"
        ScpExe           = $mockScp
        Python           = $mockPy
        PythonHasBotoCrt = $true
        CloudDomain      = "dentiscan-peru.duckdns.org"
        CloudUrl         = "https://dentiscan-peru.duckdns.org"
        Profile          = "dentiscan"
        Region           = "us-east-1"
    }
}

function New-MockEmptyInventory {
    return [PSCustomObject]@{
        AccountMasked = "1111****3333"
        Region        = "us-east-1"
        Deployments   = @()
        TotalCounts   = [PSCustomObject]@{
            EC2 = 0; EBS = 0; Snapshots = 0; ElasticIP = 0; S3 = 0; Lambda = 0
            Scheduler = 0; SecurityGroups = 0; KeyPairs = 0; IAMRoles = 0; LogGroups = 0
        }
    }
}

function New-MockActiveInventory {
    param([string]$StateFilePath, [string]$Ec2State = "running", [string]$ScheduleState = "ENABLED")

    $depObj = [PSCustomObject]@{
        DeploymentId  = "dsv18-test00000001"
        StateFile     = $StateFilePath
        LocalData     = $null
        InstanceId    = "i-0mock000000000001"
        Ec2State      = $Ec2State
        PublicIp      = "198.51.100.42"
        S3Bucket      = "dentiscan-v13-media-mock-dsv18-test00000001"
        ScheduleName  = "dentiscan-v13-teardown-dsv18-test00000001"
        ScheduleExpr  = "at(2026-11-28T23:00:00)"
        ScheduleState = $ScheduleState
        ExpiresAtUtc  = "2026-11-28T23:00:00Z"
        CreatedAtUtc  = "2026-11-28T17:00:00Z"
        Counts        = [PSCustomObject]@{
            EC2 = $(if ($Ec2State) { 1 } else { 0 }); EBS = 1; Snapshots = 0; ElasticIP = 0; S3 = 1
            Lambda = 1; Scheduler = 1; SecurityGroups = 1; KeyPairs = 1; IAMRoles = 3; LogGroups = 1
        }
    }
    return [PSCustomObject]@{
        AccountMasked = "1111****3333"
        Region        = "us-east-1"
        Deployments   = @($depObj)
        TotalCounts   = $depObj.Counts
    }
}

Describe "DentiScan V18 AWS Automation Suite (14 Escenarios Obligatorios)" {

    Context "Escenario 1: Inicio exitoso completo" {
        It "Inicio exitoso con sesion valida, preflight, presupuesto, deploy, TLS y estado ONLINE_VERIFIED" {
            $sbDir = Join-Path $TestDrive "sc1"
            $mockPaths = New-MockPathsSandbox -BaseDir $sbDir
            $emptyInv = New-MockEmptyInventory
            $mockEcon = [PSCustomObject]@{
                PlanType = "PAID"; PlanStatus = "ACTIVE"; CreditsRemainingUsd = 159.98; CreditsRemainingStr = "159.98"
                MinRequiredFloorUsd = 20.0; PlannedHours = 6; EstimatedGrossUsd = 0.6387; EstimatedGrossStr = "0.6387"
                EstimatedIgv18Usd = 0.1150; EstimatedIgv18Str = "0.1150"; CreditsAfterEstUsd = 159.34; CreditsAfterEstStr = "159.34"
                MeetsMinimumFloor = $true
                Budgets = @(@{Name="DentiScan-V12-Gross-05USD"},@{Name="DentiScan-V12-Gross-10USD"},@{Name="DentiScan-V12-Gross-15USD"},@{Name="DentiScan-V12-Gross-20USD"},@{Name="DentiScan-V12-NetOutOfPocket-0.10USD"})
                AllBudgetNames = @("Default-Services-Monitor"); CostExplorerNote = "OK"; CostExplorerRecentUsd = 0.0
            }

            Mock Get-DentiScanAWSPaths { return $mockPaths }
            Mock Test-DentiScanAWSPreflight { return [PSCustomObject]@{ Passed = $true; Checks = @() } }
            Mock Ensure-DentiScanAWSSession { return [PSCustomObject]@{ Authenticated = $true; AccountId = "111122223333"; AccountMasked = "1111****3333"; CallerArn = "arn:aws:iam::1111****3333:root" } }
            Mock Get-DentiScanAWSLiveInventory { return $emptyInv }
            Mock Test-DentiScanHTTPSStatus { return [PSCustomObject]@{ Domain = "dentiscan-peru.duckdns.org"; ResolvedIps = @("198.51.100.42"); TlsValid = $true; TlsProtocol = "Tls13"; TlsIssuer = "Let's Encrypt"; TlsNotAfter = "2027-02-26"; HealthOk = $true } }
            Mock Get-DentiScanAWSCreditsAndCosts { return $mockEcon }
            Mock Get-DentiScanPublicIPv4CIDR { return "198.51.100.10/32" }
            Mock Set-DentiScanPemOwnerAcl { }
            Mock Invoke-DentiScanSSHCommand { }
            Mock Invoke-DentiScanGitBash {
                param($GitBashExe, $CommandString, $EnvVars, $WorkingDirectory)
                if ($CommandString -like "*deploy_ec2_demo.sh*") {
                    $did = $EnvVars["DEPLOYMENT_ID"]
                    $sf = Join-Path $mockPaths.StateDir "deployment_${did}.json"
                    @{
                        deployment_id = $did; instance_id = "i-0sc1mock"; public_ip = "198.51.100.42"; volume_id = "vol-0sc1"
                        s3_bucket = "dentiscan-v13-media-mock-$did"; key_name = "dentiscan-v13-key-$did"
                        auto_teardown_schedule_name = "dentiscan-v13-teardown-$did"
                        created_at_utc = "2026-11-28T17:00:00Z"; expires_at_utc = "2026-11-28T23:00:00Z"
                    } | ConvertTo-Json | Set-Content -Path $sf -Encoding UTF8
                    Set-Content -Path (Join-Path $mockPaths.StateDir "dentiscan-v13-key-${did}.pem") -Value "MOCK" -Encoding ASCII
                }
                return 0
            }

            & $startScriptPath -Hours 6 -AcceptEconomicRisk -NonInteractive | Out-Null

            Assert-MockCalled Invoke-DentiScanGitBash -ParameterFilter { $CommandString -like "*deploy_ec2_demo.sh*" } -Times 1 -Exactly
            Assert-MockCalled Invoke-DentiScanGitBash -ParameterFilter { $CommandString -like "*transfer_and_verify_models.sh*" } -Times 1 -Exactly
            (Test-Path $mockPaths.ActiveRecordPath) | Should Be $true
            $act = Get-Content $mockPaths.ActiveRecordPath -Raw | ConvertFrom-Json
            $act.status | Should Be "ONLINE_VERIFIED"
            (Test-Path $mockPaths.LockDir) | Should Be $false
        }
    }

    Context "Escenario 2: Sesion expirada y reautenticacion" {
        It "Inicio con sesion expirada y reautenticacion interactiva via aws login" {
            $sbDir = Join-Path $TestDrive "sc2"
            $mockPaths = New-MockPathsSandbox -BaseDir $sbDir
            $fakeAwsBat = Join-Path $sbDir "fake_aws_login.cmd"
            Set-Content -Path $fakeAwsBat -Value "@echo off`r`nexit /b 0" -Encoding ASCII
            $mockPaths.AwsCli = $fakeAwsBat

            $global:dsSc2ProbeCount = 0
            $global:dsSc2ShaHex = Get-StringSha256Hex -Value "111122223333"
            InModuleScope DentiScanAWS.Common {
                $script:savedShaForTest = $script:AUTHORIZED_ACCOUNT_SHA256
                $script:AUTHORIZED_ACCOUNT_SHA256 = $global:dsSc2ShaHex
            }
            try {
                Mock -ModuleName DentiScanAWS.Common Invoke-DentiScanAWSCli {
                    $global:dsSc2ProbeCount++
                    if ($global:dsSc2ProbeCount -eq 1) {
                        return [PSCustomObject]@{ ExitCode = 1; Output = "Error retrieving credentials: Token has expired (aws login requerido)"; Success = $false }
                    }
                    return [PSCustomObject]@{ ExitCode = 0; Output = '{"Account":"111122223333","Arn":"arn:aws:iam::111122223333:root"}'; Success = $true }
                }
                Mock -ModuleName DentiScanAWS.Common Read-Host { return "S" }

                $sess = Ensure-DentiScanAWSSession -Paths $mockPaths -AllowInteractiveLogin
                $sess.Authenticated | Should Be $true
                $sess.AccountMasked | Should Be "1111****3333"
                $global:dsSc2ProbeCount | Should Be 2
            } finally {
                InModuleScope DentiScanAWS.Common {
                    $script:AUTHORIZED_ACCOUNT_SHA256 = $script:savedShaForTest
                }
                Remove-Variable -Name dsSc2ProbeCount, dsSc2ShaHex -Scope Global -ErrorAction SilentlyContinue
            }
        }
    }

    Context "Escenario 3: Cancelacion antes de crear recursos" {
        It "Cancelacion explicita del usuario antes de provisionar no crea recursos AWS" {
            $sbDir = Join-Path $TestDrive "sc3"
            $mockPaths = New-MockPathsSandbox -BaseDir $sbDir
            $emptyInv = New-MockEmptyInventory
            $mockEcon = [PSCustomObject]@{
                PlanType = "PAID"; PlanStatus = "ACTIVE"; CreditsRemainingUsd = 159.98; CreditsRemainingStr = "159.98"
                MinRequiredFloorUsd = 20.0; PlannedHours = 6; EstimatedGrossUsd = 0.6387; EstimatedGrossStr = "0.6387"
                EstimatedIgv18Usd = 0.1150; EstimatedIgv18Str = "0.1150"; CreditsAfterEstUsd = 159.34; CreditsAfterEstStr = "159.34"
                MeetsMinimumFloor = $true; Budgets = @(@{Name="DentiScan-V12-Gross-05USD"}); AllBudgetNames = @(); CostExplorerNote = "OK"; CostExplorerRecentUsd = 0.0
            }

            Mock Get-DentiScanAWSPaths { return $mockPaths }
            Mock Test-DentiScanAWSPreflight { return [PSCustomObject]@{ Passed = $true; Checks = @() } }
            Mock Ensure-DentiScanAWSSession { return [PSCustomObject]@{ Authenticated = $true; AccountId = "111122223333"; AccountMasked = "1111****3333"; CallerArn = "arn:aws:iam::1111****3333:root" } }
            Mock Get-DentiScanAWSLiveInventory { return $emptyInv }
            Mock Test-DentiScanHTTPSStatus { return [PSCustomObject]@{ Domain = "dentiscan-peru.duckdns.org"; ResolvedIps = @(); TlsValid = $false; HealthOk = $false } }
            Mock Get-DentiScanAWSCreditsAndCosts { return $mockEcon }
            Mock Read-Host { return "CANCELAR" }
            Mock Invoke-DentiScanGitBash { return 0 }

            & $startScriptPath -Hours 6 | Out-Null

            Assert-MockCalled Invoke-DentiScanGitBash -ParameterFilter { $CommandString -like "*deploy_ec2_demo.sh*" } -Times 0 -Exactly
            (Test-Path $mockPaths.ActiveRecordPath) | Should Be $false
        }
    }

    Context "Escenario 4: Creditos insuficientes bajo USD 20" {
        It "Creditos insuficientes bajo piso USD 20 tras estimacion bloquean despliegue" {
            $sbDir = Join-Path $TestDrive "sc4"
            $mockPaths = New-MockPathsSandbox -BaseDir $sbDir
            $emptyInv = New-MockEmptyInventory
            $estLow = Get-DentiScanPlannedCostEstimate -CreditsRemainingUsd 20.50 -PlannedHours 24
            $mockEconLow = [PSCustomObject]@{
                PlanType = "PAID"; PlanStatus = "ACTIVE"; CreditsRemainingUsd = 20.50; CreditsRemainingStr = "20.50"
                MinRequiredFloorUsd = 20.0; PlannedHours = 24; EstimatedGrossUsd = $estLow.EstimatedGrossUsd; EstimatedGrossStr = $estLow.EstimatedGrossStr
                EstimatedIgv18Usd = $estLow.EstimatedIgv18Usd; EstimatedIgv18Str = $estLow.EstimatedIgv18Str
                CreditsAfterEstUsd = $estLow.CreditsAfterEstUsd; CreditsAfterEstStr = $estLow.CreditsAfterEstStr
                MeetsMinimumFloor = $false; Budgets = @(); AllBudgetNames = @(); CostExplorerNote = "OK"; CostExplorerRecentUsd = 0.0
            }

            Mock Get-DentiScanAWSPaths { return $mockPaths }
            Mock Test-DentiScanAWSPreflight { return [PSCustomObject]@{ Passed = $true; Checks = @() } }
            Mock Ensure-DentiScanAWSSession { return [PSCustomObject]@{ Authenticated = $true; AccountId = "111122223333"; AccountMasked = "1111****3333"; CallerArn = "arn:aws:iam::1111****3333:root" } }
            Mock Get-DentiScanAWSLiveInventory { return $emptyInv }
            Mock Test-DentiScanHTTPSStatus { return [PSCustomObject]@{ Domain = "dentiscan-peru.duckdns.org"; ResolvedIps = @(); TlsValid = $false; HealthOk = $false } }
            Mock Get-DentiScanAWSCreditsAndCosts { return $mockEconLow }
            Mock Invoke-DentiScanGitBash { return 0 }

            $thrownMsg = ""
            try { & $startScriptPath -Hours 24 -AcceptEconomicRisk -NonInteractive } catch { $thrownMsg = $_.Exception.Message }
            $thrownMsg | Should Match "BLOQUEADO: Creditos insuficientes"
            Assert-MockCalled Invoke-DentiScanGitBash -ParameterFilter { $CommandString -like "*deploy_ec2_demo.sh*" } -Times 0 -Exactly
        }
    }

    Context "Escenario 5: Despliegue activo sin duplicacion ni reinicio TTL" {
        It "Despliegue activo y saludable no duplica recursos ni reinicia TTL" {
            $sbDir = Join-Path $TestDrive "sc5"
            $mockPaths = New-MockPathsSandbox -BaseDir $sbDir
            $sf = Join-Path $mockPaths.StateDir "deployment_dsv18-test00000001.json"
            '{"deployment_id":"dsv18-test00000001","expires_at_utc":"2026-11-28T23:00:00Z","created_at_utc":"2026-11-28T17:00:00Z"}' | Set-Content $sf -Encoding UTF8
            $activeInv = New-MockActiveInventory -StateFilePath $sf
            $mockEcon = [PSCustomObject]@{
                PlanType = "PAID"; PlanStatus = "ACTIVE"; CreditsRemainingUsd = 159.98; CreditsRemainingStr = "159.98"
                MinRequiredFloorUsd = 20.0; PlannedHours = 6; EstimatedGrossUsd = 0.6387; EstimatedGrossStr = "0.6387"
                EstimatedIgv18Usd = 0.1150; EstimatedIgv18Str = "0.1150"; CreditsAfterEstUsd = 159.34; CreditsAfterEstStr = "159.34"
                MeetsMinimumFloor = $true; Budgets = @(@{Name="D"}); AllBudgetNames = @(); CostExplorerNote = "OK"; CostExplorerRecentUsd = 0.0
            }

            Mock Get-DentiScanAWSPaths { return $mockPaths }
            Mock Test-DentiScanAWSPreflight { return [PSCustomObject]@{ Passed = $true; Checks = @() } }
            Mock Ensure-DentiScanAWSSession { return [PSCustomObject]@{ Authenticated = $true; AccountId = "111122223333"; AccountMasked = "1111****3333"; CallerArn = "arn:aws:iam::1111****3333:root" } }
            Mock Get-DentiScanAWSLiveInventory { return $activeInv }
            Mock Test-DentiScanHTTPSStatus { return [PSCustomObject]@{ Domain = "dentiscan-peru.duckdns.org"; ResolvedIps = @("198.51.100.42"); TlsValid = $true; TlsProtocol = "Tls13"; TlsIssuer = "Let's Encrypt"; TlsNotAfter = "2027-02-26"; HealthOk = $true } }
            Mock Get-DentiScanAWSCreditsAndCosts { return $mockEcon }
            Mock Invoke-DentiScanGitBash { return 0 }

            & $startScriptPath -Hours 2 -NonInteractive | Out-Null

            Assert-MockCalled Invoke-DentiScanGitBash -ParameterFilter { $CommandString -like "*deploy_ec2_demo.sh*" } -Times 0 -Exactly
            Assert-MockCalled Invoke-DentiScanGitBash -ParameterFilter { $CommandString -like "*setup_auto_teardown.sh*" } -Times 0 -Exactly
            $act = Get-Content $mockPaths.ActiveRecordPath -Raw | ConvertFrom-Json
            $act.deployment_id | Should Be "dsv18-test00000001"
            $act.status | Should Be "ONLINE_VERIFIED"
        }
    }

    Context "Escenario 6: Bloqueo anti-concurrencia" {
        It "Bloqueo anti-concurrencia impide ejecuciones paralelas cuando otro PID activo posee el lock" {
            $sbDir = Join-Path $TestDrive "sc6"
            $mockPaths = New-MockPathsSandbox -BaseDir $sbDir
            $sleeper = Start-Process -FilePath "powershell.exe" -ArgumentList "-NoProfile","-Command","Start-Sleep -Seconds 15" -PassThru -WindowStyle Hidden
            try {
                New-Item -ItemType Directory -Force -Path $mockPaths.LockDir | Out-Null
                @{ pid = $sleeper.Id; operation = "START_AWS_6H"; started_at_utc = "2026-11-28T17:00:00Z" } | ConvertTo-Json | Set-Content (Join-Path $mockPaths.LockDir "pid.json") -Encoding UTF8

                $blocked = $false
                try {
                    Enter-DentiScanAWSLock -LockDir $mockPaths.LockDir -Operation "STOP_AWS"
                } catch {
                    if ($_.Exception.Message -like "BLOQUEADO: Ya existe una operacion AWS en curso*") { $blocked = $true }
                }
                $blocked | Should Be $true
            } finally {
                if ($sleeper -and -not $sleeper.HasExited) { Stop-Process -Id $sleeper.Id -Force -ErrorAction SilentlyContinue }
            }
        }
    }

    Context "Escenario 7: Fallo parcial y rollback automatico" {
        It "Fallo parcial en configuracion Docker ejecuta rollback automatico via teardown_ec2_demo.sh" {
            $sbDir = Join-Path $TestDrive "sc7"
            $mockPaths = New-MockPathsSandbox -BaseDir $sbDir
            $emptyInv = New-MockEmptyInventory
            $mockEcon = [PSCustomObject]@{
                PlanType = "PAID"; PlanStatus = "ACTIVE"; CreditsRemainingUsd = 159.98; CreditsRemainingStr = "159.98"
                MinRequiredFloorUsd = 20.0; PlannedHours = 6; EstimatedGrossUsd = 0.6387; EstimatedGrossStr = "0.6387"
                EstimatedIgv18Usd = 0.1150; EstimatedIgv18Str = "0.1150"; CreditsAfterEstUsd = 159.34; CreditsAfterEstStr = "159.34"
                MeetsMinimumFloor = $true; Budgets = @(@{Name="1"},@{Name="2"},@{Name="3"},@{Name="4"},@{Name="5"}); AllBudgetNames = @(); CostExplorerNote = "OK"; CostExplorerRecentUsd = 0.0
            }

            Mock Get-DentiScanAWSPaths { return $mockPaths }
            Mock Test-DentiScanAWSPreflight { return [PSCustomObject]@{ Passed = $true; Checks = @() } }
            Mock Ensure-DentiScanAWSSession { return [PSCustomObject]@{ Authenticated = $true; AccountId = "111122223333"; AccountMasked = "1111****3333"; CallerArn = "arn:aws:iam::1111****3333:root" } }
            Mock Get-DentiScanAWSLiveInventory { return $emptyInv }
            Mock Test-DentiScanHTTPSStatus { return [PSCustomObject]@{ Domain = "dentiscan-peru.duckdns.org"; ResolvedIps = @(); TlsValid = $false; HealthOk = $false } }
            Mock Get-DentiScanAWSCreditsAndCosts { return $mockEcon }
            Mock Get-DentiScanPublicIPv4CIDR { return "198.51.100.10/32" }
            Mock Set-DentiScanPemOwnerAcl { }
            $script:sshCallN = 0
            Mock Invoke-DentiScanSSHCommand {
                $script:sshCallN++
                if ($script:sshCallN -ge 3) { throw "Simulated Docker compose failure" }
            }
            Mock Invoke-DentiScanGitBash {
                param($GitBashExe, $CommandString, $EnvVars, $WorkingDirectory)
                if ($CommandString -like "*deploy_ec2_demo.sh*") {
                    $did = $EnvVars["DEPLOYMENT_ID"]
                    $sf = Join-Path $mockPaths.StateDir "deployment_${did}.json"
                    @{
                        deployment_id = $did; instance_id = "i-0sc7fail"; public_ip = "198.51.100.42"; volume_id = "vol-0sc7"
                        s3_bucket = "dentiscan-v13-media-mock-$did"; key_name = "dentiscan-v13-key-$did"
                        auto_teardown_schedule_name = "dentiscan-v13-teardown-$did"
                        created_at_utc = "2026-11-28T17:00:00Z"; expires_at_utc = "2026-11-28T23:00:00Z"
                    } | ConvertTo-Json | Set-Content -Path $sf -Encoding UTF8
                    Set-Content -Path (Join-Path $mockPaths.StateDir "dentiscan-v13-key-${did}.pem") -Value "MOCK" -Encoding ASCII
                }
                return 0
            }

            $failedAsExpected = $false
            try { & $startScriptPath -Hours 6 -AcceptEconomicRisk -NonInteractive } catch { $failedAsExpected = $true }
            $failedAsExpected | Should Be $true
            Assert-MockCalled Invoke-DentiScanGitBash -ParameterFilter { $CommandString -like "*teardown_ec2_demo.sh*" } -Times 1 -Exactly
            $act = Get-Content $mockPaths.ActiveRecordPath -Raw | ConvertFrom-Json
            $act.status | Should Be "FAILED_SOFTWARE_OR_VERIFY"
        }
    }

    Context "Escenario 8: Recuperacion tras reinicio de Windows" {
        It "Recuperacion tras reinicio de Windows limpia lock huerfano de PID muerto" {
            $sbDir = Join-Path $TestDrive "sc8"
            $mockPaths = New-MockPathsSandbox -BaseDir $sbDir
            New-Item -ItemType Directory -Force -Path $mockPaths.LockDir | Out-Null
            @{ pid = 999999; operation = "START_AWS_6H"; started_at_utc = "2026-11-28T10:00:00Z" } | ConvertTo-Json | Set-Content (Join-Path $mockPaths.LockDir "pid.json") -Encoding UTF8

            Enter-DentiScanAWSLock -LockDir $mockPaths.LockDir -Operation "RECOVERY_CHECK"
            $lockObj = Get-Content (Join-Path $mockPaths.LockDir "pid.json") -Raw | ConvertFrom-Json
            [int]$lockObj.pid | Should Be $PID
            Exit-DentiScanAWSLock -LockDir $mockPaths.LockDir
            (Test-Path $mockPaths.LockDir) | Should Be $false
        }
    }

    Context "Escenario 9: Retirada completa exitosa" {
        It "Retirada completa exitosa deja 0 recursos facturables, limpia DuckDNS y emite 6 dictamenes" {
            $sbDir = Join-Path $TestDrive "sc9"
            $mockPaths = New-MockPathsSandbox -BaseDir $sbDir
            $sf = Join-Path $mockPaths.StateDir "deployment_dsv18-test00000001.json"
            '{"deployment_id":"dsv18-test00000001","expires_at_utc":"2026-11-28T23:00:00Z","created_at_utc":"2026-11-28T17:00:00Z"}' | Set-Content $sf -Encoding UTF8
            Write-DentiScanAWSStateAtomic -Path $mockPaths.ActiveRecordPath -StateData @{ deployment_id = "dsv18-test00000001"; status = "ONLINE_VERIFIED" }

            $script:invSeq9 = 0
            $activeInv = New-MockActiveInventory -StateFilePath $sf
            $emptyInv = New-MockEmptyInventory
            $mockEcon = [PSCustomObject]@{ Budgets = @(@{Name="DentiScan-V12-Gross-05USD"}); AllBudgetNames = @("Default-Services-Monitor") }

            Mock Get-DentiScanAWSPaths { return $mockPaths }
            Mock Ensure-DentiScanAWSSession { return [PSCustomObject]@{ Authenticated = $true; AccountId = "111122223333"; AccountMasked = "1111****3333" } }
            Mock Get-DentiScanAWSCreditsAndCosts { return $mockEcon }
            Mock Get-DentiScanAWSLiveInventory {
                $script:invSeq9++
                if ($script:invSeq9 -eq 1) { return $activeInv }
                return $emptyInv
            }
            Mock Test-DentiScanHTTPSStatus { return [PSCustomObject]@{ Domain = "dentiscan-peru.duckdns.org"; ResolvedIps = @("198.51.100.42"); TlsValid = $false; HealthOk = $false } }
            Mock Invoke-DentiScanGitBash { return 0 }

            & $stopScriptPath -Force -NonInteractive | Out-Null

            Assert-MockCalled Invoke-DentiScanGitBash -ParameterFilter { $CommandString -like "*teardown_ec2_demo.sh --deployment-id*" -and $CommandString -notlike "*--verify-only*" } -Times 1 -Exactly
            Assert-MockCalled Invoke-DentiScanGitBash -ParameterFilter { $CommandString -like "*teardown_ec2_demo.sh --verify-only*" } -Times 1 -Exactly
            $pyCalls = Get-Content (Join-Path $sbDir "py_calls.log") -Raw
            $pyCalls | Should Match "update_duckdns\.py.*--clear.*198\.51\.100\.42"
            $actAfter = Get-Content $mockPaths.ActiveRecordPath -Raw | ConvertFrom-Json
            $actAfter.status | Should Be "TEARDOWN_VERIFICADO_COMPLETO"
        }
    }

    Context "Escenario 10: Retirada sin despliegues activos" {
        It "Retirada cuando no hay despliegues activos ni residuos informa OFFLINE sin errores" {
            $sbDir = Join-Path $TestDrive "sc10"
            $mockPaths = New-MockPathsSandbox -BaseDir $sbDir
            $emptyInv = New-MockEmptyInventory

            Mock Get-DentiScanAWSPaths { return $mockPaths }
            Mock Ensure-DentiScanAWSSession { return [PSCustomObject]@{ Authenticated = $true; AccountId = "111122223333"; AccountMasked = "1111****3333" } }
            Mock Get-DentiScanAWSLiveInventory { return $emptyInv }
            Mock Invoke-DentiScanGitBash { return 0 }

            & $stopScriptPath -Force -NonInteractive | Out-Null
            Assert-MockCalled Invoke-DentiScanGitBash -Times 0 -Exactly
        }
    }

    Context "Escenario 11: Deteccion de residuos parciales" {
        It "Deteccion de residuos parciales bloquea nuevo arranque hasta ejecutar limpieza" {
            $sbDir = Join-Path $TestDrive "sc11"
            $mockPaths = New-MockPathsSandbox -BaseDir $sbDir
            $orphanInv = [PSCustomObject]@{
                AccountMasked = "1111****3333"; Region = "us-east-1"
                Deployments = @([PSCustomObject]@{
                    DeploymentId = "dsv18-orphan01"; InstanceId = $null; Ec2State = $null; PublicIp = $null
                    S3Bucket = "dentiscan-v13-media-mock-orphan"; ScheduleName = $null; ScheduleState = $null
                    Counts = [PSCustomObject]@{ EC2=0;EBS=1;Snapshots=0;ElasticIP=0;S3=1;Lambda=1;Scheduler=0;SecurityGroups=1;KeyPairs=0;IAMRoles=1;LogGroups=1 }
                })
                TotalCounts = [PSCustomObject]@{ EC2=0;EBS=1;Snapshots=0;ElasticIP=0;S3=1;Lambda=1;Scheduler=0;SecurityGroups=1;KeyPairs=0;IAMRoles=1;LogGroups=1 }
            }
            $mockEcon = [PSCustomObject]@{
                PlanType="PAID"; PlanStatus="ACTIVE"; CreditsRemainingUsd=159.98; CreditsRemainingStr="159.98"; MinRequiredFloorUsd=20.0
                EstimatedGrossUsd=0.6; EstimatedGrossStr="0.6000"; EstimatedIgv18Usd=0.1; EstimatedIgv18Str="0.1000"; CreditsAfterEstUsd=159.3; CreditsAfterEstStr="159.30"
                MeetsMinimumFloor=$true; Budgets=@(); AllBudgetNames=@(); CostExplorerNote="OK"
            }

            Mock Get-DentiScanAWSPaths { return $mockPaths }
            Mock Test-DentiScanAWSPreflight { return [PSCustomObject]@{ Passed = $true; Checks = @() } }
            Mock Ensure-DentiScanAWSSession { return [PSCustomObject]@{ Authenticated = $true; AccountId = "111122223333"; AccountMasked = "1111****3333"; CallerArn = "arn:aws:iam::1111****3333:root" } }
            Mock Get-DentiScanAWSLiveInventory { return $orphanInv }
            Mock Test-DentiScanHTTPSStatus { return [PSCustomObject]@{ Domain = "dentiscan-peru.duckdns.org"; ResolvedIps = @(); TlsValid = $false; HealthOk = $false } }
            Mock Get-DentiScanAWSCreditsAndCosts { return $mockEcon }
            Mock Invoke-DentiScanGitBash { return 0 }

            $errTxt = ""
            try { & $startScriptPath -Hours 6 -AcceptEconomicRisk -NonInteractive } catch { $errTxt = $_.Exception.Message }
            $errTxt | Should Match "BLOQUEADO: Existen residuos AWS previos"
            Assert-MockCalled Invoke-DentiScanGitBash -ParameterFilter { $CommandString -like "*deploy_ec2_demo.sh*" } -Times 0 -Exactly
        }
    }

    Context "Escenario 12: Preservacion de recursos ajenos" {
        It "Preservacion absoluta de recursos ajenos en inventario y politica de presupuestos" {
            $sbDir = Join-Path $TestDrive "sc12"
            $mockPaths = New-MockPathsSandbox -BaseDir $sbDir
            $fakeSess = [PSCustomObject]@{ Authenticated = $true; AccountId = "111122223333"; AccountMasked = "1111****3333"; Region = "us-east-1" }

            Mock -ModuleName DentiScanAWS.Common Invoke-DentiScanAWSCli {
                param($AwsExe, $Arguments)
                $joined = $Arguments -join " "
                if ($joined -like "*s3api list-buckets*") {
                    return [PSCustomObject]@{ Success = $true; ExitCode = 0; Output = '{"Buckets":[{"Name":"foreign-company-backups"},{"Name":"personal-photos-2026"}]}' }
                }
                if ($joined -like "*scheduler list-schedules*") {
                    return [PSCustomObject]@{ Success = $true; ExitCode = 0; Output = '{"Schedules":[]}' }
                }
                if ($joined -like "*lambda list-functions*") {
                    return [PSCustomObject]@{ Success = $true; ExitCode = 0; Output = '{"Functions":[{"FunctionName":"unrelated-billing-helper"}]}' }
                }
                if ($joined -like "*iam list-roles*") {
                    return [PSCustomObject]@{ Success = $true; ExitCode = 0; Output = '{"Roles":[{"RoleName":"AWSServiceRoleForSupport"},{"RoleName":"MyPersonalAdminRole"}]}' }
                }
                return [PSCustomObject]@{ Success = $true; ExitCode = 0; Output = '{}' }
            }

            $inv = Get-DentiScanAWSLiveInventory -Paths $mockPaths -Session $fakeSess
            $inv.TotalCounts.S3 | Should Be 0
            $inv.TotalCounts.Lambda | Should Be 0
            $inv.TotalCounts.IAMRoles | Should Be 0
            $inv.TotalCounts.Scheduler | Should Be 0
        }
    }

    Context "Escenario 13: Contrato auto-retirada con PC apagada" {
        It "Contrato de auto-retirada con PC apagada (EventBridge Scheduler + Lambda autonoma)" {
            $setupAutoSh = Get-Content (Join-Path $repoRoot "deploy\aws\scripts\setup_auto_teardown.sh") -Raw
            $lambdaPy = Get-Content (Join-Path $repoRoot "deploy\aws\scripts\teardown_lambda.py") -Raw
            $setupAutoSh | Should Match "--action-after-completion"
            $setupAutoSh | Should Match "MaximumRetryAttempts"
            $setupAutoSh | Should Match "at\("
            $lambdaPy | Should Match "delete_bucket"
            $lambdaPy | Should Match "terminate_instances"
            $lambdaPy | Should Match "AUTO_TEARDOWN_BILLABLE_CLEAN_PENDING_ADMIN_CLEANUP"
        }
    }

    Context "Escenario 14: Integridad real read-only APK, checkpoints, Git Bash, sintaxis y secretos" {
        It "Integridad real read-only de APK V16, 5 checkpoints IA, Git Bash sin WSL, sintaxis y cero secretos" {
            $realPaths = Get-DentiScanAWSPaths -RepoRoot $repoRoot
            $realPaths.GitBash | Should Not BeNullOrEmpty
            $realPaths.GitBash.ToLowerInvariant() | Should Not Match "\\system32\\bash\.exe"
            $realPaths.PythonHasBotoCrt | Should Be $true

            $apkHash = Get-FileSha256Hex -Path $realPaths.ApkV16Path
            $apkHash | Should Be "ed4a0112321a2ecf5cf4b1a251e3437bc47a6bdedbecaba8f39848859a847f38"

            $psTargets = @(
                $commonModulePath, $startScriptPath, $stopScriptPath, $statusScriptPath,
                (Join-Path $awsScriptsDir "tests\DentiScanAWS.Tests.ps1")
            )
            foreach ($pt in $psTargets) {
                $tk = $null; $er = $null
                [void][System.Management.Automation.Language.Parser]::ParseFile($pt, [ref]$tk, [ref]$er)
                $er.Count | Should Be 0
            }

            $pyBash = ConvertTo-GitBashPath -WindowsPath $realPaths.Python
            $rcModels = Invoke-DentiScanGitBash -GitBashExe $realPaths.GitBash -WorkingDirectory $repoRoot -EnvVars @{ PYTHON_BIN = $pyBash } -CommandString "bash deploy/aws/scripts/transfer_and_verify_models.sh --dry-run >/dev/null"
            $rcModels | Should Be 0

            # Verificar reubicacion limpia en ARANQUE RAPIDO\aws sin duplicados en raiz ni alterar INICIAR_DENTISCAN.cmd
            $cmdStartMoved = Join-Path $repoRoot "ARANQUE RAPIDO\aws\INICIAR_DENTISCAN_AWS.cmd"
            $cmdStopMoved = Join-Path $repoRoot "ARANQUE RAPIDO\aws\APAGAR_DENTISCAN_AWS.cmd"
            (Test-Path $cmdStartMoved) | Should Be $true
            (Test-Path $cmdStopMoved) | Should Be $true
            (Test-Path (Join-Path $repoRoot "INICIAR_DENTISCAN_AWS.cmd")) | Should Be $false
            (Test-Path (Join-Path $repoRoot "APAGAR_DENTISCAN_AWS.cmd")) | Should Be $false
            (Test-Path (Join-Path $repoRoot "INICIAR_DENTISCAN.cmd")) | Should Be $true
            (Get-Content $cmdStartMoved -Raw) | Should Match 'Start-DentiScanAWS\.ps1'
            (Get-Content $cmdStopMoved -Raw) | Should Match 'Stop-DentiScanAWS\.ps1'

            # Confirmar cero secretos ni claves AWS permanentes en los artefactos nuevos
            $akiaPat = "AKIA" + "[0-9A-Z]{16}"
            $pkPat = "-----BEGIN " + "[A-Z0-9 ]*" + "PRIV" + "ATE KEY"
            $scanFiles = @($psTargets) + @(
                (Join-Path $awsScriptsDir "Invoke-DentiScanCloudSeed.py"),
                $cmdStartMoved,
                $cmdStopMoved
            )
            foreach ($sf in $scanFiles) {
                $txt = Get-Content $sf -Raw
                ($txt -match $akiaPat) | Should Be $false
                ($txt -match $pkPat) | Should Be $false
            }
        }
    }
}
