@echo off
chcp 65001 >nul
title DentiScan - Administracion Cloud AWS
cd /d "%~dp0"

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

set "SCRIPT_PATH=%~dp0scripts\aws\Start-DentiScanAWS.ps1"
if not exist "%SCRIPT_PATH%" (
    echo [ERROR] No se encontro el script: %SCRIPT_PATH%
    pause
    exit /b 1
)

powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT_PATH%" %*

if %ERRORLEVEL% NEQ 0 (
    echo.
    echo [AVISO] El proceso finalizo con codigo de salida %ERRORLEVEL%.
)

echo.
echo Presione cualquier tecla para cerrar esta ventana...
pause >nul
