#Requires -Version 5.1
<#
.SYNOPSIS
  在当前用户环境中冒烟验证飞扬娘安装程序：安装、快捷方式、自启、启动、覆盖安装、卸载。

.DESCRIPTION
  测试使用含空格的临时安装目录 build\verify\Feiyang Pet 和隔离的测试任务，不修改已有安装。
  若检测到同一 AppId 的既有安装、正在运行的飞扬娘或同名快捷方式，会直接退出，
  避免把开发机上的正式安装卸载掉。

  测试启动会短暂运行已安装的应用，并在 %APPDATA%\feiyang\Feiyang Pet 写入
  应用自己的本地数据；若该目录在测试前不存在，脚本结束时会清理本次测试数据。
  已有用户数据不会被覆盖或删除。

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File tool\verify_installer.ps1 `
    -Installer dist\FeiyangPet-Setup-0.1.0.exe

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File tool\verify_installer.ps1 `
    -Installer dist\FeiyangPet-Setup-0.1.0.exe -KeepInstalled
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$Installer,

    [int]$LaunchWaitSeconds = 25,

    [switch]$SkipLaunch,

    [switch]$KeepInstalled,

    [ValidateSet('auto', 'x64', 'arm64')]
    [string]$Architecture = 'auto'
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

$AppId = '{7C5E3395-6E42-4B3A-A82B-5D6C0E5E4C91}'
$UninstallKey = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\${AppId}_is1"
$RunKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
$RunValueName = 'FeiyangPet'
$AppName = '飞扬娘桌面助手'
$AppExeName = 'feiyang_pet.exe'
$DesktopLnkName = "$AppName.lnk"
$hostArch = if ($env:PROCESSOR_ARCHITECTURE -eq 'ARM64') { 'arm64' } else { 'x64' }
$targetArch = if ($Architecture -eq 'auto') { $hostArch } else { $Architecture }
$platformSlug = "windows-$targetArch"

$repoRoot = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).Path
$installerPath = (Resolve-Path -LiteralPath $Installer).Path
$testRoot = Join-Path $repoRoot 'build\verify'
$installDir = Join-Path $testRoot 'Feiyang Pet'
$installLog = Join-Path $testRoot 'install.log'
$upgradeLog = Join-Path $testRoot 'upgrade.log'
$uninstallLog = Join-Path $testRoot 'uninstall.log'
$reportPath = Join-Path $testRoot 'report.json'

$desktopDir = [Environment]::GetFolderPath('DesktopDirectory')
$programsDir = [Environment]::GetFolderPath('Programs')
$desktopLnk = Join-Path $desktopDir $DesktopLnkName
$startMenuDir = Join-Path $programsDir $AppName
$startMenuLnk = Join-Path $startMenuDir "$AppName.lnk"
$appDataRoot = Join-Path $env:APPDATA 'feiyang'
$appDataDir = Join-Path $appDataRoot 'Feiyang Pet'
$sentinelPath = Join-Path $appDataDir 'installer-verify-sentinel.txt'

$checks = New-Object System.Collections.ArrayList
$report = [ordered]@{
    installer  = $installerPath
    installDir = $installDir
    startedAt  = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
    status     = 'running'
    checks     = $checks
}
$startedDataRoot = Test-Path -LiteralPath $appDataRoot
$startedDataDir = Test-Path -LiteralPath $appDataDir
$installed = $false
$appProcess = $null
$failure = $null

function Write-Utf8NoBom {
    param([string]$Path, [string]$Text)
    $encoding = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText($Path, $Text, $encoding)
}

function Assert-Check {
    param([bool]$Condition, [string]$Message, [string]$Detail = '')
    $entry = [ordered]@{
        name   = $Message
        status = if ($Condition) { 'passed' } else { 'failed' }
        detail = $Detail
    }
    [void]$checks.Add($entry)
    if (-not $Condition) {
        throw "验证失败：$Message $(if ($Detail) { "（$Detail）" })"
    }
    Write-Host "[通过] $Message" -ForegroundColor Green
}

function Get-RunValue {
    $item = Get-ItemProperty -LiteralPath $RunKey -ErrorAction SilentlyContinue
    if ($null -eq $item) { return $null }
    $property = $item.PSObject.Properties[$RunValueName]
    if ($null -eq $property) { return $null }
    return [string]$property.Value
}

function Get-ShortcutTarget {
    param([string]$Path)
    $shell = New-Object -ComObject WScript.Shell
    return [string]$shell.CreateShortcut($Path).TargetPath
}

function Invoke-Setup {
    param(
        [string]$LogPath,
        [string]$Tasks = 'desktopicon,autostart'
    )
    $argLine = @(
        '/VERYSILENT',
        '/SUPPRESSMSGBOXES',
        '/NORESTART',
        ('/DIR="{0}"' -f $installDir),
        ('/TASKS={0}' -f $Tasks),
        ('/LOG="{0}"' -f $LogPath)
    ) -join ' '
    $process = Start-Process -FilePath $installerPath -ArgumentList $argLine -PassThru -Wait
    return $process.ExitCode
}

function Invoke-Uninstaller {
    $uninstaller = Join-Path $installDir 'unins000.exe'
    if (-not (Test-Path -LiteralPath $uninstaller -PathType Leaf)) {
        return $false
    }
    $argLine = @(
        '/VERYSILENT',
        '/SUPPRESSMSGBOXES',
        '/NORESTART',
        ('/LOG="{0}"' -f $uninstallLog)
    ) -join ' '
    $process = Start-Process -FilePath $uninstaller -ArgumentList $argLine -PassThru -Wait
    Write-Host "卸载程序退出码：$($process.ExitCode)"
    $deadline = (Get-Date).AddSeconds(45)
    while ((Test-Path -LiteralPath $installDir) -and (Get-Date) -lt $deadline) {
        Start-Sleep -Milliseconds 400
    }
    return $true
}

try {
    if (-not (Test-Path -LiteralPath $installerPath -PathType Leaf)) {
        throw "安装程序不存在：$installerPath"
    }
    if (Test-Path -LiteralPath $UninstallKey) {
        throw "当前用户已安装飞扬娘（$UninstallKey）。请在干净的测试账户中验证，或先手动卸载已有版本。"
    }
    $running = @(Get-Process -Name 'feiyang_pet', 'csmark_remover' -ErrorAction SilentlyContinue)
    if ($running.Count -gt 0) {
        throw '飞扬娘或去水印 worker 正在运行，请先退出后再验证安装程序。'
    }
    foreach ($path in @($desktopLnk, $startMenuDir)) {
        if (Test-Path -LiteralPath $path) {
            throw "发现同名快捷方式/开始菜单目录，拒绝覆盖：$path"
        }
    }
    if (Get-RunValue) {
        throw "发现既有开机自启项 HKCU\...\Run\$RunValueName，拒绝覆盖。"
    }

    if (Test-Path -LiteralPath $testRoot) {
        $resolvedTestRoot = (Resolve-Path -LiteralPath $testRoot).Path
        if (-not $resolvedTestRoot.StartsWith($repoRoot, [System.StringComparison]::OrdinalIgnoreCase)) {
            throw "拒绝清理仓库外的测试目录：$resolvedTestRoot"
        }
        Remove-Item -LiteralPath $resolvedTestRoot -Recurse -Force
    }
    New-Item -ItemType Directory -Path $testRoot -Force | Out-Null
    [void](New-Item -ItemType Directory -Path $appDataDir -Force)
    Write-Utf8NoBom -Path $sentinelPath -Text "installer verification $(Get-Date -Format o)`n"

    $installerInfo = Get-Item -LiteralPath $installerPath
    $installerHash = (Get-FileHash -LiteralPath $installerPath -Algorithm SHA256).Hash.ToLowerInvariant()
    $report['installerSha256'] = $installerHash
    $report['installerBytes'] = $installerInfo.Length
    Write-Host "验证安装程序：$installerPath"
    Write-Host "SHA-256：$installerHash"
    Assert-Check ($installerInfo.Length -gt 10MB) '安装程序体积合理（包含应用与 PDF worker）' "$($installerInfo.Length) bytes"

    Write-Host ''
    Write-Host '--- 1. 静默安装 ---' -ForegroundColor Cyan
    $exitCode = Invoke-Setup -LogPath $installLog
    if ($exitCode -ne 0) {
        throw "静默安装失败，退出码 $exitCode。日志：$installLog"
    }
    $installed = $true
    $installedExe = Join-Path $installDir $AppExeName
    $installedWorker = Join-Path $installDir 'tools\csmark_remover\csmark_remover.exe'
    $installedManifest = Join-Path $installDir 'version.json'
    Assert-Check (Test-Path -LiteralPath $installedExe -PathType Leaf) '已安装主程序 feiyang_pet.exe'
    Assert-Check (Test-Path -LiteralPath $installedWorker -PathType Leaf) '已安装 PDF 去水印 worker'
    Assert-Check (Test-Path -LiteralPath $installedManifest -PathType Leaf) '已安装版本清单 version.json'
    Assert-Check (Test-Path -LiteralPath (Join-Path $installDir 'LICENSE.txt') -PathType Leaf) '已安装 AGPL 许可文本'
    Assert-Check (Test-Path -LiteralPath (Join-Path $installDir 'unins000.exe') -PathType Leaf) '已安装卸载程序 unins000.exe'
    $runtimeFiles = @('msvcp140.dll', 'vcruntime140.dll', 'vcruntime140_1.dll')
    $missingRuntime = @($runtimeFiles | Where-Object {
        -not (Test-Path -LiteralPath (Join-Path $installDir $_) -PathType Leaf)
    })
    Assert-Check ($missingRuntime.Count -eq 0) "已随包安装 VC++ $targetArch 运行库，无需另行安装" ($missingRuntime -join ', ')

    $manifest = Get-Content -LiteralPath $installedManifest -Raw -Encoding UTF8 | ConvertFrom-Json
    $report['appVersion'] = [string]$manifest.version
    Assert-Check ($manifest.name -eq $AppName -and $manifest.platform -eq $platformSlug) '版本清单内容正确'
    Write-Host "已安装应用版本：$($manifest.version) (build $($manifest.build))"

    if (Test-Path -LiteralPath $UninstallKey) {
        $uninstall = Get-ItemProperty -LiteralPath $UninstallKey
        $displayName = [string]$uninstall.DisplayName
        $displayVersion = [string]$uninstall.DisplayVersion
        $publisher = [string]$uninstall.Publisher
        $displayIcon = [string]$uninstall.DisplayIcon
        $uninstallString = [string]$uninstall.UninstallString
        Assert-Check ($displayName -like "$AppName*") '控制面板登记：显示名称正确' $displayName
        Assert-Check ($displayVersion -eq [string]$manifest.version) '控制面板登记：版本与发布版本一致' $displayVersion
        Assert-Check ($publisher -eq 'Feiyang Pet') '控制面板登记：发布者正确' $publisher
        Assert-Check ($uninstallString -like "*$installDir*unins000.exe*") '控制面板登记：卸载命令指向安装目录' $uninstallString
        Assert-Check ($displayIcon -like "*$AppExeName*") '控制面板登记：图标指向主程序' $displayIcon
    } else {
        throw "未找到卸载登记项：$UninstallKey"
    }

    Assert-Check (Test-Path -LiteralPath $desktopLnk -PathType Leaf) '已创建桌面快捷方式'
    Assert-Check ((Get-ShortcutTarget $desktopLnk) -eq $installedExe) '桌面快捷方式指向已安装主程序'
    Assert-Check (Test-Path -LiteralPath $startMenuLnk -PathType Leaf) '已创建开始菜单快捷方式'
    Assert-Check ((Get-ShortcutTarget $startMenuLnk) -eq $installedExe) '开始菜单快捷方式指向已安装主程序'

    $expectedRunValue = '"' + $installedExe + '"'
    $actualRunValue = Get-RunValue
    Assert-Check ($actualRunValue -eq $expectedRunValue) '开机自启项写入 HKCU Run 且指向安装目录' ([string]$actualRunValue)

    Write-Host ''
    Write-Host '--- 2. 随包组件 ---' -ForegroundColor Cyan
    $workerHelp = & $installedWorker --help 2>&1 | Out-String
    Assert-Check ($LASTEXITCODE -eq 0 -and $workerHelp -match 'CamScanner|watermark') '随包 PDF worker 可在安装目录独立启动' ($workerHelp -split "`n" | Select-Object -First 1)

    if (-not $SkipLaunch) {
        Write-Host ''
        Write-Host '--- 3. 启动桌宠与覆盖升级 ---' -ForegroundColor Cyan
        $appProcess = Start-Process -FilePath $installedExe -WorkingDirectory $installDir -PassThru
        $deadline = (Get-Date).AddSeconds($LaunchWaitSeconds)
        do {
            Start-Sleep -Milliseconds 500
            $appProcess.Refresh()
        } while (-not $appProcess.HasExited -and $appProcess.MainWindowHandle -eq 0 -and (Get-Date) -lt $deadline)
        Assert-Check (-not $appProcess.HasExited) '已安装主程序启动后保持运行' "PID $($appProcess.Id)"
        Assert-Check ($appProcess.MainWindowHandle -ne 0) '桌宠窗口已创建并显示' ("HWND $($appProcess.MainWindowHandle)，标题：$($appProcess.MainWindowTitle)")

        $upgradeExit = Invoke-Setup -LogPath $upgradeLog
        if ($upgradeExit -ne 0) {
            throw "覆盖安装失败，退出码 $upgradeExit。日志：$upgradeLog"
        }
        $deadline = (Get-Date).AddSeconds(15)
        do {
            $appProcess.Refresh()
            if ($appProcess.HasExited) { break }
            Start-Sleep -Milliseconds 400
        } while ((Get-Date) -lt $deadline)
        Assert-Check $appProcess.HasExited '覆盖安装会自动关闭正在运行的桌宠，不残留文件占用'
        Assert-Check (Test-Path -LiteralPath $installedExe -PathType Leaf) '覆盖安装后主程序仍在'
        Assert-Check (Test-Path -LiteralPath $installedWorker -PathType Leaf) '覆盖安装后 worker 仍在'
        Assert-Check ((Get-ShortcutTarget $desktopLnk) -eq $installedExe) '覆盖安装后桌面快捷方式仍正确'
        Assert-Check ((Get-RunValue) -eq $expectedRunValue) '覆盖安装后开机自启项仍正确'
    } else {
        Write-Host '已指定 -SkipLaunch，跳过启动与运行中覆盖升级测试。' -ForegroundColor Yellow
    }

    if ($KeepInstalled) {
        $installed = $false
        $report['status'] = 'passed-kept-installed'
        Write-Host ''
        Write-Host "已保留安装：$installDir（快捷方式与自启项也已保留）。" -ForegroundColor Yellow
        Write-Host '请手动检查后运行该目录的 unins000.exe 卸载。'
    } else {
        Write-Host ''
        Write-Host '--- 4. 卸载与数据保留 ---' -ForegroundColor Cyan
        $ran = Invoke-Uninstaller
        if (-not $ran) { throw '找不到 unins000.exe，无法执行卸载验证。' }
        $installed = $false

        $deadline = (Get-Date).AddSeconds(15)
        while ((Test-Path -LiteralPath $UninstallKey) -and (Get-Date) -lt $deadline) {
            Start-Sleep -Milliseconds 400
        }
        Assert-Check (-not (Test-Path -LiteralPath $installDir)) '卸载后安装目录已清理' $installDir
        Assert-Check (-not (Test-Path -LiteralPath $UninstallKey)) '卸载后 HKCU 卸载登记已移除'
        Assert-Check (-not (Test-Path -LiteralPath $desktopLnk)) '卸载后桌面快捷方式已移除'
        Assert-Check (-not (Test-Path -LiteralPath $startMenuDir)) '卸载后开始菜单组已移除'
        Assert-Check (-not (Get-RunValue)) '卸载后开机自启项已移除'
        Assert-Check (Test-Path -LiteralPath $sentinelPath -PathType Leaf) '卸载保留 %APPDATA% 下的用户数据（哨兵文件仍在）'
        $report['status'] = 'passed'
    }
} catch {
    $failure = $_
    $report['status'] = 'failed'
    $report['error'] = $_.Exception.Message
    Write-Host ''
    Write-Host "[失败] $($_.Exception.Message)" -ForegroundColor Red
} finally {
    if ($null -ne $appProcess) {
        try {
            $appProcess.Refresh()
            if (-not $appProcess.HasExited) {
                [void]$appProcess.CloseMainWindow()
                if (-not $appProcess.WaitForExit(4000)) {
                    Stop-Process -Id $appProcess.Id -Force -ErrorAction SilentlyContinue
                }
            }
        } catch {
            Stop-Process -Id $appProcess.Id -Force -ErrorAction SilentlyContinue
        }
    }

    if ($installed -and -not $KeepInstalled) {
        try {
            [void](Invoke-Uninstaller)
        } catch {
            Write-Warning "清理测试安装失败：$($_.Exception.Message)"
        }
    }

    # 哨兵文件仅用于验证卸载保留数据，收尾时移除；若测试前已有用户数据则保持原样。
    if (Test-Path -LiteralPath $sentinelPath) {
        Remove-Item -LiteralPath $sentinelPath -Force -ErrorAction SilentlyContinue
    }
    if (-not $KeepInstalled) {
        if (-not $startedDataDir -and (Test-Path -LiteralPath $appDataDir)) {
            Remove-Item -LiteralPath $appDataDir -Recurse -Force -ErrorAction SilentlyContinue
        }
        if (-not $startedDataRoot -and (Test-Path -LiteralPath $appDataRoot)) {
            $remaining = @(Get-ChildItem -LiteralPath $appDataRoot -Force -ErrorAction SilentlyContinue)
            if ($remaining.Count -eq 0) {
                Remove-Item -LiteralPath $appDataRoot -Force -ErrorAction SilentlyContinue
            }
        }
    }

    $report['finishedAt'] = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
    if (Test-Path -LiteralPath $testRoot) {
        Write-Utf8NoBom -Path $reportPath -Text (($report | ConvertTo-Json -Depth 6) + "`n")
    }
}

if ($null -ne $failure) {
    exit 1
}
exit 0
