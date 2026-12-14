$ErrorActionPreference = 'Continue'
$log = 'D:\feiyang_pet\ucrt_step.log'
"start $(Get-Date)" | Out-File -FilePath $log -Encoding utf8

$jobs = @(
    'E:\Installers\Universal CRT Headers Libraries and Sources-x86_en-us.msi',
    'E:\Installers\Universal CRT Tools x64-x64_en-us.msi'
)

foreach ($msi in $jobs) {
    if (-not (Test-Path -LiteralPath $msi)) {
        "missing: $msi" | Out-File -FilePath $log -Encoding utf8 -Append
        continue
    }
    $name = Split-Path $msi -Leaf
    $msiLog = 'D:\feiyang_pet\msi_' + ($name -replace '[^a-zA-Z0-9]', '_') + '.log'
    $arg = "/i `"$msi`" /qn /norestart KITSROOT=`"D:\Windows Kits\10\`" /l*v `"$msiLog`""
    $p = Start-Process -FilePath 'msiexec.exe' -ArgumentList $arg -Wait -PassThru
    "$name exit: $($p.ExitCode)" | Out-File -FilePath $log -Encoding utf8 -Append
}

'finish' | Out-File -FilePath $log -Encoding utf8 -Append
