$ErrorActionPreference = 'Continue'
$log = 'D:\feiyang_pet\sdk_fix3.log'
"start $(Get-Date)" | Out-File -FilePath $log -Encoding utf8

# The UCRT extension product expects its CABs next to the cached MSI.
foreach ($name in '12a529d45b148a2d28290a8a7535b37b.cab','4c59234340aaf3a96ec480c1aad8d179.cab','576cff9c50e8085ab8d9c28ee12bac3e.cab') {
    $srcCab = "E:\Installers\$name"
    $dstCab = "C:\Windows\Installer\$name"
    if (Test-Path -LiteralPath $srcCab) {
        Copy-Item -LiteralPath $srcCab -Destination $dstCab -Force -ErrorAction SilentlyContinue
        "cab $name present: $(Test-Path -LiteralPath $dstCab)" | Out-File -FilePath $log -Encoding utf8 -Append
    }
}

$setup = $null
foreach ($d in 'E','F','G','H') {
    if (Test-Path -LiteralPath "${d}:\WinSDKSetup.exe") { $setup = "${d}:\WinSDKSetup.exe"; break }
}

if ($setup) {
    $p = Start-Process -FilePath $setup -ArgumentList '/features','+','/q','/norestart','/ceip','off','/log','D:\feiyang_pet\sdk_install3.log' -PassThru -Wait
    "sdk setup exit: $($p.ExitCode)" | Out-File -FilePath $log -Encoding utf8 -Append
} else {
    'iso not mounted' | Out-File -FilePath $log -Encoding utf8 -Append
}

$uap = 'D:\Windows Kits\10\DesignTime\CommonConfiguration\Neutral\UAP\10.0.26100.0\UAP.props'
"uap props: $(Test-Path -LiteralPath $uap)" | Out-File -FilePath $log -Encoding utf8 -Append
'finish' | Out-File -FilePath $log -Encoding utf8 -Append
