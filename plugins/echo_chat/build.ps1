# Builds the echo_chat reference plugin (protocol v1 "chat" capability demo).
# Output: build\echo_chat\echo_chat\  (plugin.json + echo_chat.exe)
# Install for testing: copy that folder to %APPDATA%\feiyang\Feiyang Pet\plugins\echo_chat
# Usage: powershell -ExecutionPolicy Bypass -File plugins\echo_chat\build.ps1
# Requires .NET Framework 4.x (csc.exe ships with Windows). No other dependencies.

$ErrorActionPreference = "Stop"

$Here = Split-Path -Parent $MyInvocation.MyCommand.Path
$RepoRoot = (Resolve-Path (Join-Path $Here "..\..")).Path
$Source = Join-Path $Here "src\echo_chat.cs"
$OutDir = Join-Path $RepoRoot "build\echo_chat\echo_chat"

# csc decodes BOM-less sources with the system ANSI codepage (GBK on Chinese
# Windows), which would corrupt the Chinese string literals.
$head = [System.IO.File]::ReadAllBytes($Source)[0..2]
if ($head[0] -ne 0xEF -or $head[1] -ne 0xBB -or $head[2] -ne 0xBF) {
  throw "src\echo_chat.cs must be saved as UTF-8 with BOM (see the header note in the source)."
}

$Csc = Join-Path $env:WINDIR "Microsoft.NET\Framework64\v4.0.30319\csc.exe"
if (-not (Test-Path $Csc)) {
  $Csc = Join-Path $env:WINDIR "Microsoft.NET\Framework\v4.0.30319\csc.exe"
}
if (-not (Test-Path $Csc)) { throw "csc.exe not found (needs .NET Framework 4.x)." }

New-Item -ItemType Directory -Path $OutDir -Force | Out-Null
& $Csc /nologo /target:exe /platform:anycpu /r:System.Web.Extensions.dll `
  "/out:$OutDir\echo_chat.exe" $Source
if ($LASTEXITCODE -ne 0) { throw "csc failed with exit code $LASTEXITCODE." }

Copy-Item (Join-Path $Here "plugin.json") (Join-Path $OutDir "plugin.json") -Force
$exe = Get-Item (Join-Path $OutDir "echo_chat.exe")
Write-Host "Echo chat plugin built: $OutDir ($($exe.Length) bytes)"
Write-Host "Install: copy the folder to `%APPDATA%\feiyang\Feiyang Pet\plugins\echo_chat, then rescan plugins."
