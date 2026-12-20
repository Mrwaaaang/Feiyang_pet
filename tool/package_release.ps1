# Builds a reproducible Windows Release for Feiyang Pet: the portable ZIP, then the
# installer (tool\build_installer.ps1). SHA256SUMS.txt covers both.
# Usage (PowerShell 5+):
#   powershell -ExecutionPolicy Bypass -File tool\package_release.ps1
#   powershell -ExecutionPolicy Bypass -File tool\package_release.ps1 -Version 0.1.0
#   powershell -ExecutionPolicy Bypass -File tool\package_release.ps1 -SkipWorker -SkipChecks -SkipInstaller

param(
  [string]$Version = "",
  [ValidateSet("auto", "x64", "arm64")][string]$Architecture = "auto",
  [string]$Python = "python",
  [switch]$SkipWorker,
  [switch]$SkipChecks,
  [switch]$SkipInstaller
)

$ErrorActionPreference = "Stop"

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$RepoRoot = (Resolve-Path (Join-Path $ScriptDir "..")).Path
Set-Location $RepoRoot

$HostArch = if ($env:PROCESSOR_ARCHITECTURE -eq "ARM64") { "arm64" } else { "x64" }
$TargetArch = if ($Architecture -eq "auto") { $HostArch } else { $Architecture }
if ($TargetArch -ne $HostArch) {
  throw "Flutter 3.50 Windows desktop AOT cannot cross-build $TargetArch on a $HostArch host. Run this script on a native $TargetArch Windows machine."
}
$ExpectedMachine = if ($TargetArch -eq "arm64") { 0xAA64 } else { 0x8664 }

function Get-PeMachine {
  param([Parameter(Mandatory = $true)][string]$Path)
  $stream = [System.IO.File]::Open($Path, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::ReadWrite)
  try {
    $reader = New-Object System.IO.BinaryReader($stream)
    $stream.Position = 0x3C
    $peOffset = $reader.ReadInt32()
    $stream.Position = $peOffset
    if ($reader.ReadUInt32() -ne 0x4550) { throw "Not a valid PE file: $Path" }
    return [int]$reader.ReadUInt16()
  } finally { $stream.Dispose() }
}

function Resolve-FlutterBat {
  $cmd = Get-Command flutter.bat -ErrorAction SilentlyContinue
  if ($cmd) { return $cmd.Source }
  $cmd2 = Get-Command flutter -ErrorAction SilentlyContinue
  if ($cmd2) { return $cmd2.Source }
  $candidates = @(
    "C:\flutter\bin\flutter.bat",
    "D:\flutter\bin\flutter.bat"
  )
  foreach ($candidate in $candidates) {
    if (Test-Path $candidate) { return $candidate }
  }
  throw "Could not find Flutter SDK. Add flutter to PATH or install to C:\flutter or D:\flutter."
}

$Flutter = Resolve-FlutterBat
Write-Host "Using Flutter: $Flutter"

# Read version from pubspec.yaml if not explicitly provided.
if ([string]::IsNullOrWhiteSpace($Version)) {
  $pubspecLines = Get-Content (Join-Path $RepoRoot "pubspec.yaml")
  foreach ($line in $pubspecLines) {
    if ($line -match '^\s*version:\s*([0-9A-Za-z.\-+]+)\s*$') {
      $Version = $Matches[1]
      break
    }
  }
}
if ([string]::IsNullOrWhiteSpace($Version)) {
  throw "Failed to determine app version from pubspec.yaml."
}

$CleanVersion = $Version.Trim()
if ($CleanVersion.StartsWith("v")) {
  $CleanVersion = $CleanVersion.Substring(1)
}
$PlusIdx = $CleanVersion.IndexOf("+")
if ($PlusIdx -ge 0) {
  $CleanVersion = $CleanVersion.Substring(0, $PlusIdx)
}
$BuildNumber = 1
if ($Version.Trim() -match '\+(\d+)') {
  $BuildNumber = [int]$Matches[1]
}
if ($BuildNumber -le 0) { $BuildNumber = 1 }
Write-Host "Packaging version: v$CleanVersion ($TargetArch)"

if (-not $SkipChecks) {
  Write-Host "=== Step 1/6: Static analysis (fail on errors only) ==="
  $prevEAP = $ErrorActionPreference
  $ErrorActionPreference = "Continue"
  $analyzeOutput = & $Flutter analyze --no-pub 2>&1 | ForEach-Object { "$_" }
  $ErrorActionPreference = $prevEAP
  $analyzeOutput | ForEach-Object { Write-Host $_ }
  $analyzeErrors = $analyzeOutput | Where-Object { $_ -match '^\s*error\s+-' }
  if ($analyzeErrors) {
    throw "flutter analyze reported error-level issues."
  }

  Write-Host "=== Step 2/6: Flutter unit & widget tests ==="
  & $Flutter test --no-pub
  if ($LASTEXITCODE -ne 0) { throw "flutter test failed." }

  Write-Host "=== Step 3/6: Mascot asset & PDF worker checks ==="
  & $Python (Join-Path $RepoRoot "tool\gen_mascot.py") --check
  if ($LASTEXITCODE -ne 0) { throw "gen_mascot.py --check failed." }

  & $Python (Join-Path $RepoRoot "tool\gen_icon.py") --check
  if ($LASTEXITCODE -ne 0) { throw "gen_icon.py --check failed." }

  $prevEAP = $ErrorActionPreference
  $ErrorActionPreference = "Continue"
  & $Python (Join-Path $RepoRoot "tool\csmark_remover\test_csmark_worker.py")
  $workerTestExit = $LASTEXITCODE
  $ErrorActionPreference = $prevEAP
  if ($workerTestExit -ne 0) { throw "test_csmark_worker.py failed." }
}

Write-Host "=== Step 4/6: Building Flutter Windows Release ==="
& $Flutter build windows --release --no-pub --dart-define="APP_VERSION=$CleanVersion"
if ($LASTEXITCODE -ne 0) { throw "flutter build windows --release failed." }

$WorkerDist = Join-Path $RepoRoot "build\worker_dist\csmark_remover"
if (-not $SkipWorker) {
  Write-Host "=== Building csmark_remover worker (--noconsole) ==="
  powershell -ExecutionPolicy Bypass -File (Join-Path $RepoRoot "tool\csmark_remover\build_worker.ps1") -Python $Python
  if ($LASTEXITCODE -ne 0) { throw "build_worker.ps1 failed." }
}

Write-Host "=== Step 5/6: Staging release bundle & ZIP ==="
$ReleaseBuildDir = Join-Path $RepoRoot "build\windows\$TargetArch\runner\Release"
if (-not (Test-Path (Join-Path $ReleaseBuildDir "feiyang_pet.exe"))) {
  throw "Release executable not found at $ReleaseBuildDir\feiyang_pet.exe"
}

$ReleaseRoot = Join-Path $RepoRoot "build\release"
$BundleName = "FeiyangPet-v$CleanVersion-windows-$TargetArch"
$StageDir = Join-Path $ReleaseRoot $BundleName
$ZipPath = Join-Path $ReleaseRoot "$BundleName.zip"
$ChecksumPath = Join-Path $ReleaseRoot "SHA256SUMS.txt"

if (Test-Path $StageDir) {
  Remove-Item -Path $StageDir -Recurse -Force
}
if (Test-Path $ZipPath) {
  Remove-Item -Path $ZipPath -Force
}
New-Item -ItemType Directory -Path $StageDir -Force | Out-Null

Copy-Item -Path (Join-Path $ReleaseBuildDir "*") -Destination $StageDir -Recurse -Force

# App-local VC++ runtime so the build starts without the system-wide redistributable.
& (Join-Path $ScriptDir "copy_vc_runtime.ps1") -Destination $StageDir -Architecture $TargetArch

# Bundle standalone PDF watermark worker if available.
$WorkerExe = Join-Path $WorkerDist "csmark_remover.exe"
if (Test-Path $WorkerExe) {
  $TargetWorkerDir = Join-Path $StageDir "tools\csmark_remover"
  New-Item -ItemType Directory -Path $TargetWorkerDir -Force | Out-Null
  Copy-Item -Path (Join-Path $WorkerDist "*") -Destination $TargetWorkerDir -Recurse -Force
} else {
  Write-Warning "csmark_remover.exe not found at $WorkerExe. PDF watermark removal will require Python + PyMuPDF."
}

# Refuse to ship a mixed-architecture bundle: the Flutter app, engine and PDF worker
# must all match the target architecture that the installer and updater will publish.
$PeChecks = @{
  (Join-Path $ReleaseBuildDir "feiyang_pet.exe") = "Flutter app"
  (Join-Path $ReleaseBuildDir "flutter_windows.dll") = "Flutter engine"
  (Join-Path $WorkerDist "csmark_remover.exe") = "PDF worker"
}
foreach ($entry in $PeChecks.GetEnumerator()) {
  if (-not (Test-Path -LiteralPath $entry.Key -PathType Leaf)) { continue }
  $machine = Get-PeMachine -Path $entry.Key
  if ($machine -ne $ExpectedMachine) {
    throw "$($entry.Value) architecture mismatch: $($entry.Key) is 0x$($machine.ToString('X4')), expected 0x$($ExpectedMachine.ToString('X4')) for $TargetArch. Use a native $TargetArch Python/PyMuPDF to rebuild build\worker_venv and the worker."
  }
}

# Bundle open-source & font license notices.
Copy-Item -Path (Join-Path $RepoRoot "LICENSE") -Destination (Join-Path $StageDir "LICENSE") -Force
Copy-Item -Path (Join-Path $RepoRoot "docs\THIRD-PARTY.md") -Destination (Join-Path $StageDir "THIRD-PARTY.md") -Force
$LicensesDir = Join-Path $StageDir "licenses"
New-Item -ItemType Directory -Path $LicensesDir -Force | Out-Null
Copy-Item -Path (Join-Path $RepoRoot "assets\fonts\OFL.txt") -Destination (Join-Path $LicensesDir "OFL.txt") -Force

# Version manifest consumed by the in-app updater and by server\publish_release.py.
$VersionManifest = @{
  name = "飞扬娘桌面助手"
  version = $CleanVersion
  build = $BuildNumber
  platform = "windows-$TargetArch"
  builtAtUtc = (Get-Date).ToUniversalTime().ToString("yyyy-MM-ddTHH:mm:ssZ")
} | ConvertTo-Json
$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
[System.IO.File]::WriteAllText((Join-Path $StageDir "version.json"), $VersionManifest, $Utf8NoBom)

Compress-Archive -Path $StageDir -DestinationPath $ZipPath -Force

$Hash = (Get-FileHash -Path $ZipPath -Algorithm SHA256).Hash.ToLowerInvariant()
$ZipFileName = Split-Path -Leaf $ZipPath
$ChecksumLine = "$Hash  $ZipFileName"
Set-Content -Path $ChecksumPath -Value $ChecksumLine -Encoding ascii

$ZipSizeMb = [Math]::Round(((Get-Item $ZipPath).Length / 1MB), 2)
Write-Host ""
Write-Host "Release bundle ready:"
Write-Host "  ZIP:    $ZipPath ($ZipSizeMb MB)"
Write-Host "  SHA256: $Hash"
Write-Host "  Sums:   $ChecksumPath"
Write-Host "Note: verify on a clean $TargetArch Windows machine (VC++ Redistributable, transparency, click-through, Drop Hub)."

if (-not $SkipInstaller) {
  Write-Host "=== Step 6/6: Building installer ==="
  # Rewrites SHA256SUMS.txt so it covers both the ZIP and the Setup EXE.
  & (Join-Path $ScriptDir "build_installer.ps1") -Version $CleanVersion -Architecture $TargetArch
}
