@echo off
chcp 65001 >nul
title DentiScan - Detener Entorno de Desarrollo y QA
cd /d "%~dp0"

echo ======================================================================
echo           DENTISCAN - DETENER ENTORNO DE DESARROLLO Y QA              
echo ======================================================================
echo.

where powershell >nul 2>&1
if %ERRORLEVEL% NEQ 0 (
    echo [ERROR] No se encontro PowerShell en el sistema PATH.
    echo Por favor asegurese de tener Windows PowerShell instalado.
    pause
    exit /b 1
)

set "SCRIPT_PATH=%~dp0scripts\dev\Stop-DentiScan.ps1"
if not exist "%SCRIPT_PATH%" set "SCRIPT_PATH=%~dp0..\scripts\dev\Stop-DentiScan.ps1"

powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT_PATH%" %*

if %ERRORLEVEL% NEQ 0 (
    echo.
    echo [AVISO] El proceso finalizo con codigo de salida %ERRORLEVEL%.
)

echo.
echo Presione cualquier tecla para cerrar esta ventana...
pause >nul
