@echo off
chcp 65001 >nul
title DentiScan - Consultar Estado de Servicios
cd /d "%~dp0"

echo ======================================================================
echo           DENTISCAN - CONSULTAR ESTADO DE SERVICIOS                  
echo ======================================================================
echo.

where powershell >nul 2>&1
if %ERRORLEVEL% NEQ 0 (
    echo [ERROR] No se encontro PowerShell en el sistema PATH.
    echo Por favor asegurese de tener Windows PowerShell instalado.
    pause
    exit /b 1
)

set "SCRIPT_PATH=%~dp0scripts\dev\Get-DentiScanStatus.ps1"
if not exist "%SCRIPT_PATH%" set "SCRIPT_PATH=%~dp0..\scripts\dev\Get-DentiScanStatus.ps1"

powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT_PATH%" %*

echo.
echo Presione cualquier tecla para cerrar esta ventana...
pause >nul
