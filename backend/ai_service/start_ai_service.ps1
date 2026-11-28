$ErrorActionPreference = "Stop"
$RepoRoot = "C:\Project\Proyecto_de_tesis_TP1"
$VenvPython = Join-Path $RepoRoot "backend\ai_service\.venv\Scripts\python.exe"
if (-not (Test-Path $VenvPython)) {
    throw "No existe el entorno virtual aislado en $VenvPython"
}
Set-Location $RepoRoot
& $VenvPython -m uvicorn backend.ai_service.main:app --host 0.0.0.0 --port 8008
