# Builds the standalone out-of-the-box csmark_remover worker (--onedir).
# Usage (PowerShell 5+):
#   powershell -ExecutionPolicy Bypass -File tool\csmark_remover\build_worker.ps1
# Dependencies are installed into build\worker_venv, not the global Python.

$ErrorActionPreference = "Stop"

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$RepoRoot = Resolve-Path (Join-Path $ScriptDir "..\..")
$WorkerPy = Join-Path $ScriptDir "csmark_worker.py"
$DistDir = Join-Path $RepoRoot "build\worker_dist"
$WorkDir = Join-Path $RepoRoot "build\worker_build"
$VenvDir = Join-Path $RepoRoot "build\worker_venv"

if (-not (Test-Path $VenvDir)) {
  python -m venv $VenvDir
}
$VenvPython = Join-Path $VenvDir "Scripts\python.exe"

& $VenvPython -m pip install --upgrade pip pyinstaller pymupdf
if ($LASTEXITCODE -ne 0) { throw "pip install failed" }

& $VenvPython -m PyInstaller `
  --onedir `
  --noconfirm `
  --clean `
  --noconsole `
  --name csmark_remover `
  --distpath $DistDir `
  --workpath $WorkDir `
  --specpath $WorkDir `
  $WorkerPy
if ($LASTEXITCODE -ne 0) { throw "PyInstaller failed" }

Write-Host "Worker built at: $DistDir\csmark_remover\csmark_remover.exe"
Write-Host "Copy '$DistDir\csmark_remover' into '<app_dir>\tools\csmark_remover' for release packaging."
