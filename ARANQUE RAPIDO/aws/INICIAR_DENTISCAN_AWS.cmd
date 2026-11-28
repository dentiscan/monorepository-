@echo off
chcp 65001 >nul
title DentiScan - Administracion Cloud AWS
setlocal EnableExtensions

set "LAUNCHER_DIR=%~dp0"
if "%LAUNCHER_DIR:~-1%"=="\" set "LAUNCHER_DIR=%LAUNCHER_DIR:~0,-1%"
for %%I in ("%LAUNCHER_DIR%\..\..") do set "REPO_ROOT=%%~fI"
cd /d "%REPO_ROOT%"

echo ======================================================================
echo           DENTISCAN - ADMINISTRACION CLOUD AWS (INICIO)
echo ======================================================================
echo.

where powershell >nul 2>&1
if %ERRORLEVEL% NEQ 0 (
    echo [ERROR] No se encontro PowerShell en el sistema PATH.
    echo Por favor asegurese de tener Windows PowerShell 5.1+ instalado.
    pause
    exit /b 1
)

set "SCRIPT_PATH=%REPO_ROOT%\scripts\aws\Start-DentiScanAWS.ps1"
if not exist "%SCRIPT_PATH%" (
    echo [ERROR] No se encontro el script: %SCRIPT_PATH%
    pause
    exit /b 1
)

powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT_PATH%" %*
set "PS_EXIT=%ERRORLEVEL%"

if %PS_EXIT% NEQ 0 (
    echo.
    echo [AVISO] El proceso finalizo con codigo de salida %PS_EXIT%.
)

if not "%DENTISCAN_NO_PAUSE%"=="1" (
    echo.
    echo Presione cualquier tecla para cerrar esta ventana...
    pause >nul
)
exit /b %PS_EXIT%
