# Builds a reproducible Windows Release for Feiyang Pet: the portable ZIP, the
# optional local-plugin packages, then the installer (tool\build_installer.ps1).
# SHA256SUMS.txt covers all of them. The base bundle ships NO plugins; users
# install plugins by extracting their zip into %APPDATA%\feiyang\Feiyang Pet\plugins.
# Usage (PowerShell 5+):
#   powershell -ExecutionPolicy Bypass -File tool\package_release.ps1
#   powershell -ExecutionPolicy Bypass -File tool\package_release.ps1 -Version 0.1.0
#   powershell -ExecutionPolicy Bypass -File tool\package_release.ps1 -SkipPlugins -SkipChecks -SkipInstaller

param(
  [string]$Version = "",
  [switch]$SkipPlugins,
  [switch]$SkipChecks,
  [switch]$SkipInstaller
)

$ErrorActionPreference = "Stop"

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$RepoRoot = (Resolve-Path (Join-Path $ScriptDir "..")).Path
Set-Location $RepoRoot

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
Write-Host "Packaging version: v$CleanVersion"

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

  Write-Host "=== Step 3/6: Mascot asset checks ==="
  python (Join-Path $RepoRoot "tool\gen_mascot.py") --check
  if ($LASTEXITCODE -ne 0) { throw "gen_mascot.py --check failed." }

  python (Join-Path $RepoRoot "tool\gen_icon.py") --check
  if ($LASTEXITCODE -ne 0) { throw "gen_icon.py --check failed." }
}

Write-Host "=== Step 4/6: Building Flutter Windows Release ==="
& $Flutter build windows --release --dart-define="APP_VERSION=$CleanVersion"
if ($LASTEXITCODE -ne 0) { throw "flutter build windows --release failed." }

Write-Host "=== Step 5/6: Staging release bundle & ZIP ==="
$ReleaseBuildDir = Join-Path $RepoRoot "build\windows\x64\runner\Release"
if (-not (Test-Path (Join-Path $ReleaseBuildDir "feiyang_pet.exe"))) {
  throw "Release executable not found at $ReleaseBuildDir\feiyang_pet.exe"
}

$ReleaseRoot = Join-Path $RepoRoot "build\release"
$BundleName = "FeiyangPet-v$CleanVersion-windows-x64"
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
& (Join-Path $ScriptDir "copy_vc_runtime.ps1") -Destination $StageDir

# Bundle open-source & font license notices.
Copy-Item -Path (Join-Path $RepoRoot "LICENSE") -Destination (Join-Path $StageDir "LICENSE") -Force
Copy-Item -Path (Join-Path $RepoRoot "docs\THIRD-PARTY.md") -Destination (Join-Path $StageDir "THIRD-PARTY.md") -Force
$LicensesDir = Join-Path $StageDir "licenses"
New-Item -ItemType Directory -Path $LicensesDir -Force | Out-Null
Copy-Item -Path (Join-Path $RepoRoot "assets\fonts\OFL.txt") -Destination (Join-Path $LicensesDir "OFL.txt") -Force

Compress-Archive -Path $StageDir -DestinationPath $ZipPath -Force

# Local plugin packages (separate downloads; the base bundle ships none).
$PluginZipNames = @()
if (-not $SkipPlugins) {
  Write-Host "=== Building local plugin packages ==="
  powershell -ExecutionPolicy Bypass -File (Join-Path $RepoRoot "plugins\csmark_remover\build_plugin.ps1") -Version $CleanVersion
  if ($LASTEXITCODE -ne 0) { throw "build_plugin.ps1 failed." }
  $PluginZipNames += "FeiyangPet-Plugin-CsmarkRemover-v$CleanVersion-windows-x64.zip"
}

# SHA256SUMS covers the base zip plus every plugin zip produced above;
# build_installer.ps1 rewrites it again with the Setup EXE included.
$ChecksumLines = @()
$Hash = (Get-FileHash -Path $ZipPath -Algorithm SHA256).Hash.ToLowerInvariant()
$ZipFileName = Split-Path -Leaf $ZipPath
$ChecksumLines += "$Hash  $ZipFileName"
foreach ($name in $PluginZipNames) {
  $pluginZip = Join-Path $ReleaseRoot $name
  if (Test-Path $pluginZip) {
    $pluginHash = (Get-FileHash -Path $pluginZip -Algorithm SHA256).Hash.ToLowerInvariant()
    $ChecksumLines += "$pluginHash  $name"
  }
}
Set-Content -Path $ChecksumPath -Value $ChecksumLines -Encoding ascii

$ZipSizeMb = [Math]::Round(((Get-Item $ZipPath).Length / 1MB), 2)
Write-Host ""
Write-Host "Release bundle ready:"
Write-Host "  ZIP:    $ZipPath ($ZipSizeMb MB)"
Write-Host "  SHA256: $Hash"
Write-Host "  Sums:   $ChecksumPath"
Write-Host "Note: verify on a clean x64 Windows machine (VC++ Redistributable, transparency, click-through, Drop Hub)."

# Update manifest for the in-app update checker (deploy next to the release
# files at https://pet.feiyang.ac.cn/dl/latest.json; see ADR-021).
$UpdateManifest = [ordered]@{
  version    = $CleanVersion
  notes      = "$CleanVersion 发布。"
  setupUrl   = "https://pet.feiyang.ac.cn/dl/FeiyangPet-v$CleanVersion-windows-x64-Setup.exe"
  zipUrl     = "https://pet.feiyang.ac.cn/dl/FeiyangPet-v$CleanVersion-windows-x64.zip"
  sumsUrl    = "https://pet.feiyang.ac.cn/dl/SHA256SUMS.txt"
  releaseUrl = "https://github.com/gkxqh/Feiyang_pet/releases/tag/v$CleanVersion"
}
$ManifestPath = Join-Path $ReleaseRoot "latest.json"
# BOM-less UTF-8：检查器按纯 JSON 解析，PS5 默认 utf8 会带 BOM 导致解析失败。
[System.IO.File]::WriteAllText($ManifestPath,
  ($UpdateManifest | ConvertTo-Json),
  [System.Text.UTF8Encoding]::new($false))
Write-Host "  Update manifest: $ManifestPath (deploy to /dl/latest.json)"

if (-not $SkipInstaller) {
  Write-Host "=== Step 6/6: Building installer ==="
  # Rewrites SHA256SUMS.txt so it covers both the ZIP and the Setup EXE.
  & (Join-Path $ScriptDir "build_installer.ps1") -Version $CleanVersion
}
