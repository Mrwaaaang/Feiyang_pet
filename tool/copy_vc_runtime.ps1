# Copies the Visual C++ runtime DLLs next to the app (app-local deployment), so the
# build starts on machines that never had the VC++ 2015-2022 Redistributable.
# package_release.ps1 calls this while staging the bundle; it can also be run against
# an already staged bundle.
# Usage:
#   powershell -ExecutionPolicy Bypass -File tool\copy_vc_runtime.ps1 -Destination build\release\FeiyangPet-v0.1.0-windows-x64
#   powershell -ExecutionPolicy Bypass -File tool\copy_vc_runtime.ps1 -Destination build\release\FeiyangPet-v0.1.0-windows-arm64 -Architecture arm64

param(
  [Parameter(Mandatory = $true)][string]$Destination,
  [ValidateSet("auto", "x64", "arm64")][string]$Architecture = "auto"
)

$ErrorActionPreference = "Stop"
$HostArchRaw = $env:PROCESSOR_ARCHITEW6432
if ([string]::IsNullOrWhiteSpace($HostArchRaw)) { $HostArchRaw = $env:PROCESSOR_ARCHITECTURE }
$HostArch = switch -Regex ($HostArchRaw) {
  '^(?i)ARM64$' { "arm64"; break }
  '^(?i)AMD64$' { "x64"; break }
  default { throw "Unsupported host architecture: '$HostArchRaw' (expected AMD64 or ARM64)." }
}
$TargetArch = if ($Architecture -eq "auto") { $HostArch } else { $Architecture }
if ($TargetArch -ne $HostArch) {
  throw "Cannot bundle $TargetArch VC++ runtime on a $HostArch host: native build requires the matching architecture."
}

# Exactly the DLLs that feiyang_pet.exe imports.
$RuntimeDlls = @("msvcp140.dll", "vcruntime140.dll", "vcruntime140_1.dll")

function Resolve-VcRedistDir {
  $roots = @()
  $vswhere = Join-Path ${env:ProgramFiles(x86)} "Microsoft Visual Studio\Installer\vswhere.exe"
  if (Test-Path $vswhere) {
    $roots += @(& $vswhere -all -products '*' -property installationPath 2>$null)
  }
  if (-not $roots) {
    $roots += @(Get-ChildItem "${env:ProgramFiles(x86)}\Microsoft Visual Studio", "$env:ProgramFiles\Microsoft Visual Studio" -Directory -ErrorAction SilentlyContinue | ForEach-Object { $_.FullName })
  }
  foreach ($root in $roots) {
    $redist = Get-ChildItem (Join-Path $root "VC\Redist\MSVC") -Directory -ErrorAction SilentlyContinue |
      Where-Object { $_.Name -match '^\d+\.\d+\.\d+' } |
      Sort-Object { [version]$_.Name } -Descending | Select-Object -First 1
    if ($redist) {
      $crt = Get-ChildItem (Join-Path $redist.FullName $TargetArch) -Directory -Filter "Microsoft.VC*.CRT" -ErrorAction SilentlyContinue |
        Select-Object -First 1
      if ($crt) { return $crt.FullName }
    }
  }
  return $null
}

if (-not (Test-Path -LiteralPath $Destination -PathType Container)) {
  throw "Destination directory not found: $Destination"
}

$VcRedistDir = Resolve-VcRedistDir
if (-not $VcRedistDir) {
  Write-Warning "Visual C++ $TargetArch runtime not found. The bundle will need the VC++ 2015-2022 $TargetArch Redistributable on the target machine."
  return
}

foreach ($dll in $RuntimeDlls) {
  $source = Join-Path $VcRedistDir $dll
  if (-not (Test-Path $source)) { throw "Missing $dll in $VcRedistDir" }
  Copy-Item -LiteralPath $source -Destination (Join-Path $Destination $dll) -Force
}
Write-Host "Bundled VC++ runtime from $VcRedistDir ($($RuntimeDlls -join ', '))"
