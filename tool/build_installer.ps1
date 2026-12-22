# Builds the Windows installer from the staged portable bundle, then refreshes
# SHA256SUMS.txt with every release artifact of this version.
# tool\package_release.ps1 calls this as its last step; run it alone to rebuild
# only the installer from an existing bundle.
# Usage (PowerShell 5+):
#   powershell -ExecutionPolicy Bypass -File tool\build_installer.ps1
#   powershell -ExecutionPolicy Bypass -File tool\build_installer.ps1 -Version 0.1.0
#   powershell -ExecutionPolicy Bypass -File tool\build_installer.ps1 -Architecture arm64

param(
  [string]$Version = "",
  [ValidateSet("auto", "x64", "arm64")][string]$Architecture = "auto"
)

$ErrorActionPreference = "Stop"

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$RepoRoot = (Resolve-Path (Join-Path $ScriptDir "..")).Path
Set-Location $RepoRoot

$HostArchRaw = $env:PROCESSOR_ARCHITEW6432
if ([string]::IsNullOrWhiteSpace($HostArchRaw)) { $HostArchRaw = $env:PROCESSOR_ARCHITECTURE }
$HostArch = switch -Regex ($HostArchRaw) {
  '^(?i)ARM64$' { "arm64"; break }
  '^(?i)AMD64$' { "x64"; break }
  default { throw "Unsupported host architecture: '$HostArchRaw' (expected AMD64 or ARM64)." }
}
$TargetArch = if ($Architecture -eq "auto") { $HostArch } else { $Architecture }
if ($TargetArch -ne $HostArch) {
  throw "Flutter 3.50 Windows desktop AOT cannot cross-build $TargetArch on a $HostArch host. Run this script on a native $TargetArch Windows machine."
}
$ArchAllowed = if ($TargetArch -eq "arm64") { "arm64" } else { "x64compatible" }

function Resolve-ISCC {
  $cmd = Get-Command ISCC.exe -ErrorAction SilentlyContinue
  if ($cmd) { return $cmd.Source }
  if ($env:INNO_SETUP_DIR -and (Test-Path (Join-Path $env:INNO_SETUP_DIR "ISCC.exe"))) {
    return (Join-Path $env:INNO_SETUP_DIR "ISCC.exe")
  }
  $candidates = @(
    (Join-Path ${env:ProgramFiles(x86)} "Inno Setup 6"),
    (Join-Path $env:ProgramFiles "Inno Setup 6"),
    (Join-Path $env:LOCALAPPDATA "Programs\Inno Setup 6")
  )
  foreach ($candidate in $candidates) {
    $exe = Join-Path $candidate "ISCC.exe"
    if (Test-Path $exe) { return $exe }
  }
  throw "Could not find Inno Setup 6. Install it with 'winget install JRSoftware.InnoSetup' or set INNO_SETUP_DIR."
}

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

$ISCC = Resolve-ISCC
Write-Host "Using Inno Setup: $ISCC"
Write-Host "Packaging installer version: v$CleanVersion"

$ReleaseRoot = Join-Path $RepoRoot "build\release"
$BundleName = "FeiyangPet-v$CleanVersion-windows-$TargetArch"
$StageDir = Join-Path $ReleaseRoot $BundleName
if (-not (Test-Path (Join-Path $StageDir "feiyang_pet.exe"))) {
  throw "Staged bundle not found at $StageDir. Run tool\package_release.ps1 first."
}

Write-Host "Compiling installer (lzma2/max, this can take a few minutes)..."
& $ISCC "/Qp" "/DMyAppVersion=$CleanVersion" "/DMyArch=$TargetArch" "/DMyArchAllowed=$ArchAllowed" "/DMyArchMode=$ArchAllowed" (Join-Path $ScriptDir "installer\feiyang_pet.iss")
if ($LASTEXITCODE -ne 0) { throw "ISCC failed with exit code $LASTEXITCODE." }

$SetupName = "$BundleName-Setup.exe"
$SetupPath = Join-Path $ReleaseRoot $SetupName
if (-not (Test-Path $SetupPath)) {
  throw "Installer not produced at $SetupPath"
}

# Checksums cover every artifact of this version present in build\release
# (base zip, installer, and any local plugin packages).
$ChecksumPath = Join-Path $ReleaseRoot "SHA256SUMS.txt"
$lines = @()
$artifactNames = @("$BundleName.zip", $SetupName)
Get-ChildItem $ReleaseRoot -Filter "FeiyangPet-Plugin-*-windows-$TargetArch.zip" | ForEach-Object {
  $artifactNames += $_.Name
}
foreach ($name in $artifactNames) {
  $path = Join-Path $ReleaseRoot $name
  if (Test-Path $path) {
    $lines += "{0}  {1}" -f (Get-FileHash -Path $path -Algorithm SHA256).Hash.ToLowerInvariant(), $name
  }
}
Set-Content -Path $ChecksumPath -Value $lines -Encoding ascii

$SetupSizeMb = [Math]::Round(((Get-Item $SetupPath).Length / 1MB), 2)
Write-Host ""
Write-Host "Installer ready:"
Write-Host "  Setup:  $SetupPath ($SetupSizeMb MB)"
Write-Host "  Sums:   $ChecksumPath"
Write-Host "Note: verify a silent install/uninstall cycle on a real machine before publishing (see docs/ROADMAP.md)."
