@echo off
rem ======================================================================
rem DentiScan - Restablecer Contrasena Odontologo QA (Ventana Interactiva)
rem ======================================================================
setlocal enabledelayedexpansion

cd /d "%~dp0"
set "REPO_ROOT=%~dp0"
if "%REPO_ROOT:~-1%"=="\" set "REPO_ROOT=%REPO_ROOT:~0,-1%"

set "PYTHON_EXE="

rem 1. Probar Python 3.10 oficial (con httpx y tkinter instalados)
if exist "%LOCALAPPDATA%\Programs\Python\Python310\python.exe" (
    set "PYTHON_EXE=%LOCALAPPDATA%\Programs\Python\Python310\python.exe"
    goto :found_python
)

rem 2. Probar otros interpretes en LocalAppData Programs
for /d %%D in ("%LOCALAPPDATA%\Programs\Python\Python*") do (
    if exist "%%D\python.exe" (
        set "PYTHON_EXE=%%D\python.exe"
        goto :found_python
    )
)

rem 3. Probar interprete en PATH
for /f "tokens=*" %%I in ('where python.exe 2^>nul') do (
    set "PYTHON_EXE=%%I"
    goto :found_python
)

:found_python
if "%PYTHON_EXE%"=="" (
    echo [ERROR] No se encontro un interprete Python en el sistema.
    pause
    exit /b 1
)

set "DIALOG_PY=%REPO_ROOT%\scratch\secure_password_dialog.py"
if not exist "%DIALOG_PY%" set "DIALOG_PY=%REPO_ROOT%\..\scratch\secure_password_dialog.py"

if not exist "%DIALOG_PY%" (
    echo [ERROR] No se encontro el script interactivo: %DIALOG_PY%
    pause
    exit /b 1
)

echo [INFO] Utilizando interprete: %PYTHON_EXE%
echo [INFO] Abriendo ventana interactiva de recuperacion segura...

"%PYTHON_EXE%" "%DIALOG_PY%"
set "PY_EXIT=%ERRORLEVEL%"

if %PY_EXIT% NEQ 0 (
    echo.
    echo [AVISO] La aplicacion finalizo con codigo: %PY_EXIT%
)

echo.
echo Presione cualquier tecla para cerrar esta ventana...
pause >nul
exit /b %PY_EXIT%
