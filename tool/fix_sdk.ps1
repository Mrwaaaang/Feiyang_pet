# Repair the broken Universal CRT Extension SDK product, then reinstall SDK 26100.
# ASCII only: PowerShell 5.1 misreads UTF-8 Chinese scripts without a BOM.
$ErrorActionPreference = 'Continue'
$log = 'D:\feiyang_pet\sdk_fix2.log'
"start $(Get-Date)" | Out-File -FilePath $log -Encoding utf8

# 1. Restore the cached MSI the broken product expects.
$src = 'E:\Installers\Universal CRT Extension SDK-x86_en-us.msi'
$dst = 'C:\Windows\Installer\Universal CRT Extension SDK-x86_en-us.msi'
if (Test-Path -LiteralPath $src) {
    Copy-Item -LiteralPath $src -Destination $dst -Force -ErrorAction SilentlyContinue
    "cached msi present: $(Test-Path -LiteralPath $dst)" | Out-File -FilePath $log -Encoding utf8 -Append
} else {
    "source msi missing: $src" | Out-File -FilePath $log -Encoding utf8 -Append
}

# 2. Repair the UCRT product directly from the ISO.
if (Test-Path -LiteralPath $src) {
    $arg = "/i `"$src`" /qn /norestart REINSTALL=ALL REINSTALLMODE=vamus KITSROOT=`"D:\Windows Kits\10\`" /l*v `"D:\feiyang_pet\ucrt_repair.log`""
    $p = Start-Process -FilePath 'msiexec.exe' -ArgumentList $arg -Wait -PassThru
    "ucrt repair exit: $($p.ExitCode)" | Out-File -FilePath $log -Encoding utf8 -Append
}

# 3. Re-run the full SDK setup.
$setup = $null
foreach ($d in 'E','F','G','H') {
    if (Test-Path -LiteralPath "${d}:\WinSDKSetup.exe") { $setup = "${d}:\WinSDKSetup.exe"; break }
}
if ($setup) {
    $p = Start-Process -FilePath $setup -ArgumentList '/features','+','/q','/norestart','/ceip','off','/log','D:\feiyang_pet\sdk_iso_install2.log' -PassThru -Wait
    "sdk setup exit: $($p.ExitCode)" | Out-File -FilePath $log -Encoding utf8 -Append
} else {
    'iso not mounted' | Out-File -FilePath $log -Encoding utf8 -Append
}

'finish' | Out-File -FilePath $log -Encoding utf8 -Append
