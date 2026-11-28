# UTF-8 BOM
[CmdletBinding()]
param(
    [string]$Email = "dr.controlled.qa@dentiscan.pe",
    [string]$GatewayUrl = "http://localhost:8005/api/v1"
)

$ErrorActionPreference = "Stop"

Write-Host "======================================================================" -ForegroundColor Cyan
Write-Host "     DENTISCAN QA — RESTABLECIMIENTO CONTROLADO DE ODONTOLOGO        " -ForegroundColor Cyan
Write-Host "======================================================================" -ForegroundColor Cyan
Write-Host "Cuenta destino : $Email" -ForegroundColor Yellow
Write-Host "Gateway QA     : $GatewayUrl" -ForegroundColor Yellow
Write-Host "Mecanismo      : Flujo Oficial de Backend (OTP / Reset-Password)" -ForegroundColor Yellow
Write-Host "======================================================================`n" -ForegroundColor Cyan

# 1. Solicitar OTP oficial al Gateway QA
Write-Host "[PASO 1/4] Solicitando token de recuperacion al Gateway QA..." -ForegroundColor Cyan
$forgotBody = @{ email = $Email } | ConvertTo-Json
try {
    $forgotResp = Invoke-RestMethod -Uri "$GatewayUrl/auth/forgot-password" -Method Post -Body $forgotBody -ContentType "application/json" -TimeoutSec 10
}
catch {
    Write-Host "[ERROR] No se pudo conectar al Gateway QA ($GatewayUrl): $_" -ForegroundColor Red
    exit 1
}

if (-not $forgotResp.dev_otp) {
    Write-Host "[ERROR] El Gateway QA no retorno dev_otp. Verifique que el entorno sea QA/Test." -ForegroundColor Red
    exit 1
}

# 2. Validar OTP oficial para obtener reset_token
Write-Host "[OK] Codigo OTP generado por Identity Service QA." -ForegroundColor Green
Write-Host "[INFO] Validando codigo OTP para obtener token de autorizacion..." -ForegroundColor Cyan

$verifyBody = @{ email = $Email; otp = $forgotResp.dev_otp } | ConvertTo-Json
try {
    $verifyResp = Invoke-RestMethod -Uri "$GatewayUrl/auth/verify-otp" -Method Post -Body $verifyBody -ContentType "application/json" -TimeoutSec 10
}
catch {
    Write-Host "[ERROR] Fallo la verificacion del codigo OTP: $_" -ForegroundColor Red
    exit 1
}

if (-not $verifyResp.reset_token) {
    Write-Host "[ERROR] No se recibio reset_token en la respuesta." -ForegroundColor Red
    exit 1
}
$resetToken = $verifyResp.reset_token
Write-Host "[OK] Token de autorizacion de restablecimiento obtenido exitosamente." -ForegroundColor Green

# 3. Solicitar la nueva contrasena al usuario de forma enmascarada
Write-Host "`n[PASO 2/4] INGRESO SEGURO DE LA NUEVA CONTRASENA:" -ForegroundColor Cyan
Write-Host " Asegurese de haber generado y guardado previamente la contrasena en:" -ForegroundColor Yellow
Write-Host " KeePassXC -> 'DentiScan — Tesis / Usuarios de prueba QA / Odontologo — Dr. Carlos Valdivia QA (Controlado)'" -ForegroundColor White
Write-Host " (La entrada no se mostrara en pantalla ni quedara en logs)`n" -ForegroundColor DarkGray

$securePass = Read-Host -Prompt "Pegue o escriba la contrasena de KeePassXC" -AsSecureString
if (-not $securePass) {
    Write-Host "[ERROR] No se ingreso ninguna contrasena. Operacion cancelada." -ForegroundColor Red
    exit 1
}

# Convertir de SecureString a texto plano en memoria temporal solo para la peticion HTTP
$bstr = [System.Runtime.InteropServices.Marshal]::SecureStringToBSTR($securePass)
$plainPass = [System.Runtime.InteropServices.Marshal]::PtrToStringAuto($bstr)
[System.Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr)

if ($plainPass.Length -lt 8) {
    Write-Host "[ERROR] La contrasena debe tener al menos 8 caracteres segun la politica de seguridad." -ForegroundColor Red
    $plainPass = $null
    [System.GC]::Collect()
    exit 1
}

# 4. Enviar restablecimiento oficial
Write-Host "`n[PASO 3/4] Enviando actualizacion al Identity Service QA..." -ForegroundColor Cyan
$resetBody = @{
    email = $Email
    reset_token = $resetToken
    new_password = $plainPass
} | ConvertTo-Json

try {
    $resetResult = Invoke-RestMethod -Uri "$GatewayUrl/auth/reset-password" -Method Post -Body $resetBody -ContentType "application/json" -TimeoutSec 10
    Write-Host "[OK] $($resetResult.message)" -ForegroundColor Green
}
catch {
    $errMsg = $_.Exception.Message
    Write-Host "[ERROR] Fallo el restablecimiento en el backend: $errMsg" -ForegroundColor Red
    $plainPass = $null
    [System.GC]::Collect()
    exit 1
}

# 5. Prueba de verificacion de login real
Write-Host "`n[PASO 4/4] Verificando inicio de sesion real contra POST /api/v1/auth/login..." -ForegroundColor Cyan
$loginBody = @{
    email = $Email
    password = $plainPass
} | ConvertTo-Json

# Limpiar contrasena en texto plano de memoria inmediatamente
$plainPass = $null
[System.GC]::Collect()

try {
    $loginResp = Invoke-RestMethod -Uri "$GatewayUrl/auth/login" -Method Post -Body $loginBody -ContentType "application/json" -TimeoutSec 10
}
catch {
    $errMsg = $_.Exception.Message
    Write-Host "[ERROR] El inicio de sesion real fallo con la nueva contrasena: $errMsg" -ForegroundColor Red
    exit 1
}

if ($loginResp.access_token) {
    Write-Host "[PASS] Inicio de sesion exitoso (HTTP 200 OK)." -ForegroundColor Green
    Write-Host "       Token Bearer emitido correctamente por el BFF Gateway." -ForegroundColor Green
    
    # Validar integridad relacional de la cuenta
    $user = $loginResp.user
    $dentist = $loginResp.dentist
    $clinic = $loginResp.clinic

    $roleOk = if ($user.role -eq 'DENTIST') { '[CORRECTO]' } else { '[FALLO]' }
    $roleColor = if ($user.role -eq 'DENTIST') { 'Green' } else { 'Red' }
    
    Write-Host "`n----------------------------------------------------------------------" -ForegroundColor DarkCyan
    Write-Host "COMPROBACION DE INTEGRIDAD RELACIONAL DE LA CUENTA:" -ForegroundColor Cyan
    Write-Host " Rol asignado        : $($user.role) $roleOk" -ForegroundColor $roleColor
    Write-Host " Estado de cuenta    : $($user.status)" -ForegroundColor Green
    Write-Host " Nombre profesional  : $($dentist.first_name) $($dentist.last_name)" -ForegroundColor Green
    Write-Host " Numero COP          : $($dentist.cop_number)" -ForegroundColor Green
    Write-Host " Clinica asignada    : $($clinic.name)" -ForegroundColor Green
    Write-Host " ID Clinica          : $($clinic.id)" -ForegroundColor Green
    Write-Host "----------------------------------------------------------------------" -ForegroundColor DarkCyan
    Write-Host "`n[EXITO TOTAL] La cuenta esta lista para iniciar sesion desde Flutter o Swagger UI." -ForegroundColor Green
} else {
    Write-Host "[ERROR] No se recibio access_token en la respuesta de login." -ForegroundColor Red
    exit 1
}

