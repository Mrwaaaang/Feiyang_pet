# Builds the "PDF 去扫描水印" plugin release package:
# worker (x64, PE-checked) + plugin.json → a single zip + SHA256.
# The zip extracts to a csmark_remover\ folder that users drop into
# %APPDATA%\feiyang\Feiyang Pet\plugins.
# Usage (PowerShell 5+):
#   powershell -ExecutionPolicy Bypass -File plugins\csmark_remover\build_plugin.ps1
#   powershell -ExecutionPolicy Bypass -File plugins\csmark_remover\build_plugin.ps1 -Version 0.1.0
#   powershell ... -PythonExe "C:\Python312\python.exe"   (passed through to build_worker.ps1)

param(
  [string]$Version = "",
  [string]$PythonExe = ""
)

$ErrorActionPreference = "Stop"

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$RepoRoot = (Resolve-Path (Join-Path $ScriptDir "..\..")).Path
Set-Location $RepoRoot

# Read version from plugin.json if not explicitly provided.
if ([string]::IsNullOrWhiteSpace($Version)) {
  $manifestText = Get-Content (Join-Path $ScriptDir "plugin.json") -Raw
  if ($manifestText -match '"version"\s*:\s*"([^"]+)"') {
    $Version = $Matches[1]
  }
}
if ([string]::IsNullOrWhiteSpace($Version)) {
  throw "Failed to determine plugin version from plugin.json."
}

$CleanVersion = $Version.Trim()
if ($CleanVersion.StartsWith("v")) {
  $CleanVersion = $CleanVersion.Substring(1)
}
$PlusIdx = $CleanVersion.IndexOf("+")
if ($PlusIdx -ge 0) {
  $CleanVersion = $CleanVersion.Substring(0, $PlusIdx)
}
Write-Host "Packaging plugin version: v$CleanVersion"

Write-Host "=== Step 1/3: Worker unit tests ==="
python -I (Join-Path $ScriptDir "test_csmark_worker.py")
if ($LASTEXITCODE -ne 0) { throw "test_csmark_worker.py failed." }

Write-Host "=== Step 2/3: Building worker (x64, PE-checked) ==="
$buildWorkerArgs = @(
  "-ExecutionPolicy", "Bypass",
  "-File", (Join-Path $ScriptDir "build_worker.ps1")
)
if (-not [string]::IsNullOrWhiteSpace($PythonExe)) {
  $buildWorkerArgs += @("-PythonExe", $PythonExe)
}
powershell @buildWorkerArgs
if ($LASTEXITCODE -ne 0) { throw "build_worker.ps1 failed." }

Write-Host "=== Step 3/3: Staging plugin & zip ==="
$WorkerDist = Join-Path $RepoRoot "build\worker_dist\csmark_remover"
$WorkerExe = Join-Path $WorkerDist "csmark_remover.exe"
if (-not (Test-Path $WorkerExe)) {
  throw "Worker exe not found at $WorkerExe. Run build_worker.ps1 first."
}

$PluginStage = Join-Path $RepoRoot "build\plugin_dist\csmark_remover"
if (Test-Path $PluginStage) {
  Remove-Item -Path $PluginStage -Recurse -Force
}
New-Item -ItemType Directory -Path (Join-Path $PluginStage "csmark_remover") -Force | Out-Null
Copy-Item -Path (Join-Path $ScriptDir "plugin.json") -Destination (Join-Path $PluginStage "plugin.json") -Force
Copy-Item -Path (Join-Path $WorkerDist "*") -Destination (Join-Path $PluginStage "csmark_remover") -Recurse -Force

$ZipName = "FeiyangPet-Plugin-CsmarkRemover-v$CleanVersion-windows-x64.zip"
$ZipPath = Join-Path $RepoRoot "build\release\$ZipName"
if (-not (Test-Path (Join-Path $RepoRoot "build\release"))) {
  New-Item -ItemType Directory -Path (Join-Path $RepoRoot "build\release") -Force | Out-Null
}
if (Test-Path $ZipPath) {
  Remove-Item -Path $ZipPath -Force
}
Compress-Archive -Path $PluginStage -DestinationPath $ZipPath -Force

$Hash = (Get-FileHash -Path $ZipPath -Algorithm SHA256).Hash.ToLowerInvariant()
$ZipSizeMb = [Math]::Round(((Get-Item $ZipPath).Length / 1MB), 2)
Write-Host ""
Write-Host "Plugin package ready:"
Write-Host "  ZIP:    $ZipPath ($ZipSizeMb MB)"
Write-Host "  SHA256: $Hash"
Write-Host "Users extract it into %APPDATA%\feiyang\Feiyang Pet\plugins so that"
Write-Host "  <plugins>\csmark_remover\plugin.json exists, then rescan in the app."
