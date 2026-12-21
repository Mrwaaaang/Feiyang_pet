# Creates a Startup shortcut for the current user (no Administrator required).
$serverDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$exe = Join-Path $serverDir 'FeiyangUpdateServer.exe'
$config = Join-Path $serverDir 'config.json'
if (-not (Test-Path -LiteralPath $exe)) {
    Write-Host "FeiyangUpdateServer.exe not found next to this script." -ForegroundColor Red
    exit 1
}
$startup = [Environment]::GetFolderPath('Startup')
$shell = New-Object -ComObject WScript.Shell
$shortcut = $shell.CreateShortcut((Join-Path $startup 'FeiyangUpdateServer.lnk'))
$shortcut.TargetPath = $exe
$shortcut.Arguments = '--config "' + $config + '"'
$shortcut.WorkingDirectory = $serverDir
$shortcut.WindowStyle = 7
$shortcut.Description = 'Feiyang local update and DLC server'
$shortcut.Save()
Write-Host "Startup shortcut created for the current user: $startup" -ForegroundColor Green
