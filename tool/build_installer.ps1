#Requires -Version 5.1
<#
.SYNOPSIS
  一键构建飞扬娘桌面助手的 Windows 发布包与 Inno Setup 安装程序。

.DESCRIPTION
  依次检查品牌图标、拉取依赖、静态分析、测试、构建 PDF 去水印 worker、
  构建 Flutter Release、组装发布目录，并调用 Inno Setup 编译安装程序。
  默认输出：dist\FeiyangPet-Setup-<version>.exe 及同名 .sha256。

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File tool\build_installer.ps1

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File tool\build_installer.ps1 `
    -Flutter D:\flutter\bin\flutter.bat -Iscc "C:\Program Files (x86)\Inno Setup 6\ISCC.exe"

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File tool\build_installer.ps1 -SkipChecks -SkipWorker
#>
[CmdletBinding()]
param(
    [string]$Flutter,
    [string]$Iscc,
    [string]$VcRuntimeDir,
    [string]$Python = 'python',
    [ValidateSet('auto', 'x64', 'arm64')]
    [string]$Architecture = 'auto',
    [switch]$SkipPubGet,
    [switch]$SkipChecks,
    [switch]$SkipWorker,
    [switch]$SkipAppBuild,
    [switch]$NoInstaller
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$env:FLUTTER_SUPPRESS_ANALYTICS = 'true'

function Write-Step {
    param([string]$Message)
    Write-Host ''
    Write-Host "==> $Message" -ForegroundColor Cyan
}

function Resolve-FlutterPath {
    param([string]$Requested)

    $candidates = New-Object System.Collections.Generic.List[string]
    if ($Requested) {
        $candidates.Add($Requested) | Out-Null
    }
    if ($env:FLUTTER_ROOT) {
        $candidates.Add((Join-Path $env:FLUTTER_ROOT 'bin\flutter.bat')) | Out-Null
    }
    $command = Get-Command 'flutter.bat' -ErrorAction SilentlyContinue
    if (-not $command) {
        $command = Get-Command 'flutter' -ErrorAction SilentlyContinue
    }
    if ($command -and $command.Source) {
        $candidates.Add($command.Source) | Out-Null
    }
    foreach ($path in @(
        (Join-Path $env:USERPROFILE 'flutter\bin\flutter.bat'),
        'C:\src\flutter\bin\flutter.bat',
        'C:\flutter\bin\flutter.bat',
        'D:\flutter\bin\flutter.bat'
    )) {
        $candidates.Add($path) | Out-Null
    }

    foreach ($candidate in $candidates) {
        if (-not $candidate) { continue }
        $resolved = $null
        try {
            $resolved = (Resolve-Path -LiteralPath $candidate -ErrorAction Stop).Path
        } catch {
            continue
        }
        if (Test-Path -LiteralPath $resolved -PathType Container) {
            $bat = Join-Path $resolved 'bin\flutter.bat'
            if (Test-Path -LiteralPath $bat -PathType Leaf) {
                return (Resolve-Path -LiteralPath $bat).Path
            }
            continue
        }
        if (Test-Path -LiteralPath $resolved -PathType Leaf) {
            return $resolved
        }
    }

    throw '未找到 Flutter SDK。请用 -Flutter 指定 flutter.bat，或把 Flutter 3.50+ 的 bin 目录加入 PATH。'
}

function Resolve-IsccPath {
    param([string]$Requested)

    $candidates = New-Object System.Collections.Generic.List[string]
    if ($Requested) {
        $candidates.Add($Requested) | Out-Null
    }
    if ($env:INNO_SETUP_HOME) {
        $candidates.Add((Join-Path $env:INNO_SETUP_HOME 'ISCC.exe')) | Out-Null
    }
    $command = Get-Command 'ISCC.exe' -ErrorAction SilentlyContinue
    if (-not $command) {
        $command = Get-Command 'iscc' -ErrorAction SilentlyContinue
    }
    if ($command -and $command.Source) {
        $candidates.Add($command.Source) | Out-Null
    }
    foreach ($path in @(
        (Join-Path ${env:ProgramFiles(x86)} 'Inno Setup 6\ISCC.exe'),
        (Join-Path $env:ProgramFiles 'Inno Setup 6\ISCC.exe'),
        (Join-Path $env:LOCALAPPDATA 'Programs\Inno Setup 6\ISCC.exe'),
        (Join-Path ${env:ProgramFiles(x86)} 'Inno Setup 7\ISCC.exe'),
        (Join-Path $env:ProgramFiles 'Inno Setup 7\ISCC.exe'),
        (Join-Path $env:LOCALAPPDATA 'Programs\Inno Setup 7\ISCC.exe')
    )) {
        if ($path) { $candidates.Add($path) | Out-Null }
    }

    foreach ($candidate in $candidates) {
        if (-not $candidate) { continue }
        $resolved = $null
        try {
            $resolved = (Resolve-Path -LiteralPath $candidate -ErrorAction Stop).Path
        } catch {
            continue
        }
        if (Test-Path -LiteralPath $resolved -PathType Container) {
            $exe = Join-Path $resolved 'ISCC.exe'
            if (Test-Path -LiteralPath $exe -PathType Leaf) {
                return (Resolve-Path -LiteralPath $exe).Path
            }
            continue
        }
        if (Test-Path -LiteralPath $resolved -PathType Leaf) {
            return $resolved
        }
    }

    throw '未找到 Inno Setup（ISCC.exe）。请安装 Inno Setup 6.5+，或用 -Iscc 指定 ISCC.exe 的路径。'
}

function Resolve-VcRuntimeDir {
    param([string]$Requested, [string]$Architecture = 'x64')

    if ($Requested) {
        $resolved = (Resolve-Path -LiteralPath $Requested -ErrorAction Stop).Path
        if (Test-Path -LiteralPath $resolved -PathType Leaf) {
            $resolved = Split-Path -Parent $resolved
        }
        if (-not (Test-Path -LiteralPath (Join-Path $resolved 'msvcp140.dll') -PathType Leaf)) {
            throw "指定的运行库目录缺少 msvcp140.dll：$resolved"
        }
        return $resolved
    }

    $crtArch = if ($Architecture -eq 'arm64') { 'arm64' } else { 'x64' }
    $vsRequires = if ($Architecture -eq 'arm64') {
        'Microsoft.VisualStudio.Component.VC.Tools.ARM64'
    } else {
        'Microsoft.VisualStudio.Component.VC.Tools.x86.x64'
    }
    $vsRoots = New-Object System.Collections.Generic.List[string]
    $vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
    if (Test-Path -LiteralPath $vswhere -PathType Leaf) {
        $installations = & $vswhere -latest -products * -requires $vsRequires -property installationPath 2>$null
        foreach ($installation in @($installations)) {
            if ($installation -and $installation.Trim()) {
                $vsRoots.Add($installation.Trim()) | Out-Null
            }
        }
    }
    foreach ($fallback in @(
        'C:\Program Files\Microsoft Visual Studio\2022\Community',
        'C:\Program Files\Microsoft Visual Studio\2022\Professional',
        'C:\Program Files\Microsoft Visual Studio\2022\Enterprise',
        'C:\Program Files\Microsoft Visual Studio\2022\BuildTools',
        'C:\Program Files (x86)\Microsoft Visual Studio\2019\BuildTools'
    )) {
        $vsRoots.Add($fallback) | Out-Null
    }

    foreach ($vsRoot in $vsRoots) {
        $redistRoot = Join-Path $vsRoot 'VC\Redist\MSVC'
        if (-not (Test-Path -LiteralPath $redistRoot -PathType Container)) { continue }
        $crtDirs = @(Get-ChildItem -LiteralPath $redistRoot -Directory -Recurse -ErrorAction SilentlyContinue |
            Where-Object {
                $_.Name -like 'Microsoft.VC14*.CRT' -and
                $_.Parent.Name -eq $crtArch -and
                $_.FullName -notmatch '\\onecore\\'
            })
        foreach ($crt in @($crtDirs | Sort-Object FullName -Descending)) {
            if (Test-Path -LiteralPath (Join-Path $crt.FullName 'msvcp140.dll') -PathType Leaf) {
                return $crt.FullName
            }
        }
    }

    throw "未找到随 Visual Studio 提供的 VC++ $Architecture 运行库（msvcp140.dll / vcruntime140*.dll）。请安装对应架构的 Visual Studio 2022 C++ 生成工具（ARM64 需要 ARM64 生成工具组件），或用 -VcRuntimeDir 指定 Microsoft.VC143.CRT 的 $Architecture 目录。"
}

function Get-PeMachine {
    param([Parameter(Mandatory = $true)][string]$Path)
    $stream = [System.IO.File]::Open($Path, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::ReadWrite)
    try {
        $reader = New-Object System.IO.BinaryReader($stream)
        $stream.Position = 0x3C
        $peOffset = $reader.ReadInt32()
        $stream.Position = $peOffset
        $signature = $reader.ReadUInt32()
        if ($signature -ne 0x4550) { throw "不是有效的 PE 文件：$Path" }
        return [int]$reader.ReadUInt16()
    } finally {
        $stream.Dispose()
    }
}

function Invoke-Native {
    param(
        [Parameter(Mandatory = $true)][string]$FilePath,
        [string[]]$Arguments = @(),
        [string]$ErrorMessage = '命令执行失败'
    )
    & $FilePath @Arguments
    if ($LASTEXITCODE -ne 0) {
        throw "$ErrorMessage（退出码 $LASTEXITCODE）"
    }
}

$repoRoot = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).Path
$hostArch = if ($env:PROCESSOR_ARCHITECTURE -eq 'ARM64') { 'arm64' } else { 'x64' }
$targetArch = if ($Architecture -eq 'auto') { $hostArch } else { $Architecture }
if ($targetArch -ne $hostArch) {
    throw "当前宿主为 $hostArch，不能交叉构建 $targetArch：Flutter 3.50 的 Windows 桌面 AOT 需要在目标架构主机上原生构建（Windows ARM64 版本请在 Windows ARM64 主机上使用 ARM64 Flutter SDK 运行本脚本）。"
}
$platformSlug = "windows-$targetArch"
$expectedMachine = if ($targetArch -eq 'arm64') { 0xAA64 } else { 0x8664 }
$archSuffix = if ($targetArch -eq 'arm64') { '-arm64' } else { '' }
$archAllowed = if ($targetArch -eq 'arm64') { 'arm64' } else { 'x64compatible' }
$flutterPath = Resolve-FlutterPath -Requested $Flutter
$pythonCommand = Get-Command $Python -ErrorAction SilentlyContinue
if (-not $pythonCommand -or -not $pythonCommand.Source) {
    throw "未找到 Python（$Python）。构建 PDF worker 与检查图标需要 Python 3。"
}
$pythonPath = $pythonCommand.Source
$isccPath = $null
if (-not $NoInstaller) {
    $isccPath = Resolve-IsccPath -Requested $Iscc
}
$vcRuntimePath = Resolve-VcRuntimeDir -Requested $VcRuntimeDir -Architecture $targetArch

Push-Location $repoRoot
try {
    $pubspec = Get-Content -LiteralPath 'pubspec.yaml' -Raw -Encoding UTF8
    $versionMatch = [regex]::Match(
        $pubspec,
        '(?m)^version:\s*([0-9]+\.[0-9]+\.[0-9]+)(?:\+([0-9]+))?\s*$'
    )
    if (-not $versionMatch.Success) {
        throw '无法从 pubspec.yaml 读取应用版本（期望格式：0.1.0 或 0.1.0+1）。'
    }
    $appVersion = $versionMatch.Groups[1].Value
    $buildNumber = if ($versionMatch.Groups[2].Success -and $versionMatch.Groups[2].Value) {
        $versionMatch.Groups[2].Value
    } else {
        '0'
    }
    $version4 = "$appVersion.$buildNumber"

    Write-Host "飞扬娘桌面助手 v$appVersion（build $buildNumber，$platformSlug）" -ForegroundColor Green
    Write-Host "Flutter : $flutterPath"
    Write-Host "Python  : $pythonPath"
    Write-Host "VC 运行库: $vcRuntimePath"
    if ($isccPath) { Write-Host "ISCC    : $isccPath" }

    Write-Step '检查品牌应用图标与安装向导图片'
    & $pythonPath -c 'import PIL' 2>$null
    if ($LASTEXITCODE -ne 0) {
        throw '当前 Python 缺少 Pillow。请先执行：python -m pip install Pillow'
    }
    Invoke-Native -FilePath $pythonPath -Arguments @('tool\gen_app_icon.py', '--check') `
        -ErrorMessage '应用图标或安装图片已过期，请运行 python tool\gen_app_icon.py 更新'

    if (-not $SkipPubGet) {
        Write-Step '拉取 Dart/Flutter 依赖'
        Invoke-Native -FilePath $flutterPath -Arguments @('pub', 'get') -ErrorMessage 'flutter pub get 失败'
    }

    if (-not $SkipChecks) {
        Write-Step '静态分析（仅 error 阻断构建）'
        Invoke-Native -FilePath $flutterPath `
            -Arguments @('analyze', '--no-pub', '--no-fatal-infos', '--no-fatal-warnings') `
            -ErrorMessage 'flutter analyze 发现 error'

        Write-Step '运行单元测试与 Widget 测试'
        Invoke-Native -FilePath $flutterPath -Arguments @('test', '--no-pub') -ErrorMessage 'flutter test 失败'
    }

    if (-not $SkipWorker) {
        Write-Step '构建 PDF 去水印 worker（PyInstaller onedir）'
        Invoke-Native -FilePath 'powershell.exe' `
            -Arguments @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', 'tool\csmark_remover\build_worker.ps1', '-Python', $pythonPath) `
            -ErrorMessage 'PDF worker 构建失败'
    }

    if (-not $SkipAppBuild) {
        Write-Step '构建 Flutter Windows Release'
        Invoke-Native -FilePath $flutterPath -Arguments @('build', 'windows', '--release', '--no-pub') `
            -ErrorMessage 'Flutter Windows Release 构建失败'
    }

    Write-Step '组装自包含发布目录'
    $appDir = Join-Path $repoRoot "build\windows\$targetArch\runner\Release"
    if (-not (Test-Path -LiteralPath (Join-Path $appDir 'feiyang_pet.exe') -PathType Leaf)) {
        throw "未找到 Release 应用：$appDir\feiyang_pet.exe。请先完成 Flutter Windows Release 构建。"
    }
    $workerDir = Join-Path $repoRoot 'build\worker_dist\csmark_remover'
    if (-not (Test-Path -LiteralPath (Join-Path $workerDir 'csmark_remover.exe') -PathType Leaf)) {
        throw "未找到 PDF worker：$workerDir\csmark_remover.exe。请先构建 worker，或去掉 -SkipWorker。"
    }
    $corePeFiles = @{
        (Join-Path $appDir 'feiyang_pet.exe') = 'Flutter 主程序'
        (Join-Path $appDir 'flutter_windows.dll') = 'Flutter 引擎'
        (Join-Path $workerDir 'csmark_remover.exe') = 'PDF 去水印 worker'
    }
    foreach ($entry in $corePeFiles.GetEnumerator()) {
        if (-not (Test-Path -LiteralPath $entry.Key -PathType Leaf)) { continue }
        $machine = Get-PeMachine -Path $entry.Key
        if ($machine -ne $expectedMachine) {
            throw "$($entry.Value) 架构不匹配：$($entry.Key) 的 PE Machine=0x$($machine.ToString('X4'))，目标 $targetArch 需要 0x$($expectedMachine.ToString('X4'))。ARM64 构建请使用 ARM64 Python/PyMuPDF 重新生成 build\worker_venv 与 worker。"
        }
    }

    $releaseRoot = Join-Path $repoRoot 'build\release'
    $stageDir = Join-Path $releaseRoot 'FeiyangPet'
    if (Test-Path -LiteralPath $stageDir) {
        $resolvedStage = (Resolve-Path -LiteralPath $stageDir).Path
        if (-not $resolvedStage.StartsWith($releaseRoot, [System.StringComparison]::OrdinalIgnoreCase)) {
            throw "拒绝清理不在 build\release 下的目录：$resolvedStage"
        }
        Remove-Item -LiteralPath $resolvedStage -Recurse -Force
    }
    New-Item -ItemType Directory -Path $stageDir -Force | Out-Null

    Copy-Item -Path (Join-Path $appDir '*') -Destination $stageDir -Recurse -Force
    $toolsDir = Join-Path $stageDir 'tools'
    New-Item -ItemType Directory -Path $toolsDir -Force | Out-Null
    Copy-Item -LiteralPath $workerDir -Destination $toolsDir -Recurse -Force
    Copy-Item -LiteralPath 'LICENSE' -Destination (Join-Path $stageDir 'LICENSE.txt') -Force
    Copy-Item -LiteralPath 'docs\THIRD-PARTY.md' -Destination (Join-Path $stageDir 'THIRD-PARTY.md') -Force
    Copy-Item -Path (Join-Path $vcRuntimePath '*.dll') -Destination $stageDir -Force
    # 通用联网搜索桥接组件（与独立聊天插件共用同一 feiyang_chat_bridge.exe / web_search.py）。
    $chatBridgeDir = Join-Path $repoRoot 'assets\chat_bridge'
    if (Test-Path -LiteralPath (Join-Path $chatBridgeDir 'feiyang_chat_bridge.exe') -PathType Leaf) {
        Copy-Item -LiteralPath (Join-Path $chatBridgeDir 'feiyang_chat_bridge.exe') -Destination $stageDir -Force
        if (Test-Path -LiteralPath (Join-Path $chatBridgeDir '_internal') -PathType Container) {
            Copy-Item -LiteralPath (Join-Path $chatBridgeDir '_internal') -Destination $stageDir -Recurse -Force
        }
    }

    $manifest = [ordered]@{
        name       = '飞扬娘桌面助手'
        version    = $appVersion
        build      = [int]$buildNumber
        platform   = $platformSlug
        builtAtUtc = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
    }
    $manifestText = ($manifest | ConvertTo-Json -Depth 4) + "`n"
    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText((Join-Path $stageDir 'version.json'), $manifestText, $utf8NoBom)

    $required = @(
        'feiyang_pet.exe',
        'flutter_windows.dll',
        'msvcp140.dll',
        'vcruntime140.dll',
        'vcruntime140_1.dll',
        'data\app.so',
        'data\icudtl.dat',
        'tools\csmark_remover\csmark_remover.exe',
        'LICENSE.txt',
        'THIRD-PARTY.md',
        'version.json'
    )
    foreach ($rel in $required) {
        if (-not (Test-Path -LiteralPath (Join-Path $stageDir $rel) -PathType Leaf)) {
            throw "发布目录缺少必要文件：$rel"
        }
    }
    foreach ($rel in @('feiyang_pet.exe', 'flutter_windows.dll', 'tools\csmark_remover\csmark_remover.exe')) {
        $machine = Get-PeMachine -Path (Join-Path $stageDir $rel)
        if ($machine -ne $expectedMachine) {
            throw "发布目录中的 $rel 架构不匹配：0x$($machine.ToString('X4')) ≠ 0x$($expectedMachine.ToString('X4'))"
        }
    }
    $stageFiles = @(Get-ChildItem -LiteralPath $stageDir -Recurse -File)
    $stageSizeMb = [math]::Round((($stageFiles | Measure-Object -Property Length -Sum).Sum) / 1MB, 1)
    Write-Host "发布目录：$stageDir"
    Write-Host "已暂存 $($stageFiles.Count) 个文件，约 $stageSizeMb MB。"

    if ($NoInstaller) {
        Write-Host '已指定 -NoInstaller，跳过 Inno Setup 编译。' -ForegroundColor Yellow
        return
    }

    Write-Step '编译 Inno Setup 安装程序'
    $distDir = Join-Path $repoRoot 'dist'
    New-Item -ItemType Directory -Path $distDir -Force | Out-Null
    $setupPath = Join-Path $distDir "FeiyangPet-Setup-$appVersion$archSuffix.exe"
    $hashPath = "$setupPath.sha256"
    foreach ($old in @($setupPath, $hashPath)) {
        if (Test-Path -LiteralPath $old) { Remove-Item -LiteralPath $old -Force }
    }

    $issPath = Join-Path $repoRoot 'tool\installer\FeiyangPet.iss'
    $isccArgs = @(
        '/Qp',
        "/DMyAppVersion=$appVersion",
        "/DMyVersion4=$version4",
        "/DMyArchAllowed=$archAllowed",
        "/DMyArchMode=$archAllowed",
        "/DMyOutputSuffix=$archSuffix",
        "/O$distDir",
        $issPath
    )
    Invoke-Native -FilePath $isccPath -Arguments $isccArgs -ErrorMessage 'Inno Setup 编译失败'

    if (-not (Test-Path -LiteralPath $setupPath -PathType Leaf)) {
        throw "Inno Setup 未生成预期的安装程序：$setupPath"
    }
    $setupInfo = Get-Item -LiteralPath $setupPath
    $hash = (Get-FileHash -LiteralPath $setupPath -Algorithm SHA256).Hash.ToLowerInvariant()
    [System.IO.File]::WriteAllText($hashPath, "$hash  $($setupInfo.Name)`n", $utf8NoBom)
    $signature = Get-AuthenticodeSignature -LiteralPath $setupPath

    Write-Step '构建完成'
    Write-Host "安装程序：$($setupInfo.FullName)" -ForegroundColor Green
    Write-Host ('大小    ：{0:N1} MB' -f ($setupInfo.Length / 1MB))
    Write-Host "SHA-256 ：$hash"
    Write-Host "校验文件：$hashPath"
    Write-Host "签名状态：$($signature.Status)（未配置代码签名证书时属正常）"
} finally {
    Pop-Location
}
