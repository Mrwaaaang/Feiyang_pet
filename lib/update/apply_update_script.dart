/// 应用热更新的 PowerShell 助手。
///
/// 客户端先退出，脚本等待旧进程结束后把 staging 中的文件复制到安装目录；
/// 覆盖前按相对路径备份到 backupDir，复制失败则回滚并重新启动原程序。
/// 脚本不处理 `tools/` 与 DLC：热更新包本身不包含这些用户资源。
const String kApplyUpdateScript = r'''
$ErrorActionPreference = 'Stop'
$configPath = $args[0]
$cfg = Get-Content -LiteralPath $configPath -Raw -Encoding UTF8 | ConvertFrom-Json
$logFile = [string]$cfg.logFile

function Write-UpdateLog([string]$message) {
    try {
        Add-Content -LiteralPath $logFile -Value ((Get-Date).ToString('o') + ' ' + $message) -Encoding UTF8 -ErrorAction SilentlyContinue
    } catch { }
}

$installDir = [System.IO.Path]::GetFullPath([string]$cfg.installDir)
$sourceDir = [System.IO.Path]::GetFullPath([string]$cfg.sourceDir)
$backupDir = [System.IO.Path]::GetFullPath([string]$cfg.backupDir)
$exePath = Join-Path $installDir ([string]$cfg.exeName)
$copied = New-Object System.Collections.Generic.List[string]
$created = New-Object System.Collections.Generic.List[string]
$ok = $false

try {
    Write-UpdateLog ("apply start; waiting for pid " + [string]$cfg.parentPid)
    $deadline = (Get-Date).AddSeconds(30)
    while ((Get-Process -Id ([int]$cfg.parentPid) -ErrorAction SilentlyContinue) -and ((Get-Date) -lt $deadline)) {
        Start-Sleep -Milliseconds 300
    }
    Start-Sleep -Milliseconds 700
    New-Item -ItemType Directory -Path $backupDir -Force | Out-Null
    $files = @(Get-ChildItem -LiteralPath $sourceDir -Recurse -File)
    foreach ($file in $files) {
        $rel = $file.FullName.Substring($sourceDir.Length).TrimStart('\')
        $dst = Join-Path $installDir $rel
        $bak = Join-Path $backupDir $rel
        $dstParent = Split-Path -Parent $dst
        if (-not (Test-Path -LiteralPath $dstParent -PathType Container)) {
            New-Item -ItemType Directory -Path $dstParent -Force | Out-Null
        }
        if (Test-Path -LiteralPath $dst -PathType Leaf) {
            $bakParent = Split-Path -Parent $bak
            if (-not (Test-Path -LiteralPath $bakParent -PathType Container)) {
                New-Item -ItemType Directory -Path $bakParent -Force | Out-Null
            }
            Copy-Item -LiteralPath $dst -Destination $bak -Force
        } else {
            $created.Add($rel)
        }
        Copy-Item -LiteralPath $file.FullName -Destination $dst -Force
        $copied.Add($rel)
    }
    Write-UpdateLog ("copied " + [string]$copied.Count + " files")
    if ($cfg.pendingFile -and (Test-Path -LiteralPath ([string]$cfg.pendingFile))) {
        Remove-Item -LiteralPath ([string]$cfg.pendingFile) -Force -ErrorAction SilentlyContinue
    }
    $ok = $true
} catch {
    Write-UpdateLog ("apply failed: " + $_.Exception.Message)
    foreach ($rel in $copied) {
        $dst = Join-Path $installDir $rel
        $bak = Join-Path $backupDir $rel
        try {
            if (Test-Path -LiteralPath $bak -PathType Leaf) {
                Copy-Item -LiteralPath $bak -Destination $dst -Force
            } elseif (Test-Path -LiteralPath $dst -PathType Leaf) {
                Remove-Item -LiteralPath $dst -Force -ErrorAction SilentlyContinue
            }
        } catch {
            Write-UpdateLog ("rollback item failed: " + $rel + " " + $_.Exception.Message)
        }
    }
    Write-UpdateLog "rollback complete"
} finally {
    try {
        if (Test-Path -LiteralPath $exePath -PathType Leaf) {
            Start-Process -FilePath $exePath -WorkingDirectory $installDir | Out-Null
            Write-UpdateLog ("relaunch requested; ok=" + [string]$ok)
        }
    } catch {
        Write-UpdateLog ("relaunch failed: " + $_.Exception.Message)
    }
}
''';
