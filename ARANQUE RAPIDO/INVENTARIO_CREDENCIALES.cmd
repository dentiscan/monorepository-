@echo off
rem ======================================================================
rem DentiScan - Administrador del Inventario Centralizado de Credenciales
rem ======================================================================
chcp 65001 >nul
title DentiScan - Inventario Centralizado de Credenciales

set "PYTHON_EXE="
if exist "%LOCALAPPDATA%\Programs\Python\Python310\python.exe" (
    set "PYTHON_EXE=%LOCALAPPDATA%\Programs\Python\Python310\python.exe"
    goto :found_python
)
for /d %%D in ("%LOCALAPPDATA%\Programs\Python\Python*") do (
    if exist "%%D\python.exe" (
        set "PYTHON_EXE=%%D\python.exe"
        goto :found_python
    )
)
for /f "tokens=*" %%I in ('where python.exe 2^>nul') do (
    set "PYTHON_EXE=%%I"
    goto :found_python
)

:found_python
if "%PYTHON_EXE%"=="" (
    echo [ERROR] No se encontro interprete Python.
    pause
    exit /b 1
)

set "SCRIPT_PY=%~dp0manage_credentials_inventory.py"
if not exist "%SCRIPT_PY%" set "SCRIPT_PY=%~dp0..\DentiScan_Secure\manage_credentials_inventory.py"

"%PYTHON_EXE%" "%SCRIPT_PY%" %*

if "%~1"=="" (
    echo.
    echo Uso complementario:
    echo   INVENTARIO_CREDENCIALES.cmd list-pending
    echo   INVENTARIO_CREDENCIALES.cmd confirm CRED-001
    echo   INVENTARIO_CREDENCIALES.cmd status
    echo.
    pause
)
