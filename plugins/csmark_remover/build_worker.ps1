# Builds the standalone csmark_remover worker (--onedir, x64 only).
# Usage (PowerShell 5+):
#   powershell -ExecutionPolicy Bypass -File plugins\csmark_remover\build_worker.ps1
#   powershell -ExecutionPolicy Bypass -File plugins\csmark_remover\build_worker.ps1 -PythonExe "C:\Python312\python.exe"
# Dependencies are installed into build\worker_venv, not the global Python.
#
# 架构说明:PyInstaller 产物架构跟随宿主 Python。在 ARM64 设备上用 ARM64 Python
# 构建会静默产出无法在 x64 机器上运行的 exe,所以脚本全程做 PE 机器类型校验
# (Python、venv、最终产物都必须是 x64);venv 架构不符时自动重建。

param(
  [string]$PythonExe = ""
)

$ErrorActionPreference = "Stop"

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$RepoRoot = Resolve-Path (Join-Path $ScriptDir "..\..")
$WorkerPy = Join-Path $ScriptDir "csmark_worker.py"
$DistDir = Join-Path $RepoRoot "build\worker_dist"
$WorkDir = Join-Path $RepoRoot "build\worker_build"
$VenvDir = Join-Path $RepoRoot "build\worker_venv"
$ExpectedMachine = 0x8664  # IMAGE_FILE_MACHINE_AMD64

function Get-PEMachine([string]$Path) {
  $stream = [System.IO.File]::OpenRead($Path)
  try {
    $reader = New-Object System.IO.BinaryReader($stream)
    $stream.Position = 0x3C
    $peOffset = $reader.ReadInt32()
    if ($peOffset -le 0 -or ($peOffset + 6) -gt $stream.Length) {
      throw "无效的 PE 文件: $Path"
    }
    $stream.Position = $peOffset
    $signature = $reader.ReadBytes(4)
    if ($signature[0] -ne 0x50 -or $signature[1] -ne 0x45) {
      throw "不是 PE 可执行文件: $Path"
    }
    return $reader.ReadUInt16()
  } finally {
    $stream.Dispose()
  }
}

function Assert-X64Pe([string]$Path, [string]$What) {
  $machine = Get-PEMachine $Path
  if ($machine -ne $ExpectedMachine) {
    $archName = switch ($machine) {
      0x8664 { "x64" }
      0xAA64 { "ARM64" }
      0x014C { "x86" }
      default { ("0x{0:X4}" -f $machine) }
    }
    throw "$What 不是 x64（检测到 $archName）：$Path。`n请改用 x64 Python 构建：`n  - ARM64 设备可安装 python.org 的 64 位 Windows 安装包，再用 -PythonExe 指定；`n  - 或改在 x64 机器 / CI 上运行本脚本。"
  }
}

# 选择宿主 Python：显式参数优先，否则用 PATH 上的 python。
if ([string]::IsNullOrWhiteSpace($PythonExe)) {
  $cmd = Get-Command python.exe -ErrorAction SilentlyContinue
  if (-not $cmd) {
    throw "未找到 python.exe。请安装 x64 Python，或用 -PythonExe 指定其路径。"
  }
  $PythonExe = $cmd.Source
}
if (-not (Test-Path $PythonExe)) {
  throw "指定的 Python 不存在: $PythonExe"
}
Assert-X64Pe $PythonExe "宿主 Python"
Write-Host "Host Python (x64): $PythonExe"

# venv 架构跟随创建它的 Python；发现架构不符时强制重建。
$VenvPython = Join-Path $VenvDir "Scripts\python.exe"
if ((Test-Path $VenvPython) -and (Test-Path (Join-Path $VenvDir "pyvenv.cfg"))) {
  try {
    Assert-X64Pe $VenvPython "venv Python"
  } catch {
    Write-Host "现有 venv 架构不符，重建中…"
    Remove-Item -Path $VenvDir -Recurse -Force
  }
}
if (-not (Test-Path $VenvPython)) {
  & $PythonExe -m venv $VenvDir
  if ($LASTEXITCODE -ne 0) { throw "venv 创建失败" }
}
Assert-X64Pe $VenvPython "venv Python"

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

$WorkerExe = Join-Path $DistDir "csmark_remover\csmark_remover.exe"
if (-not (Test-Path $WorkerExe)) {
  throw "未找到构建产物: $WorkerExe"
}
Assert-X64Pe $WorkerExe "csmark_remover.exe"

Write-Host "Worker built (x64): $WorkerExe"
