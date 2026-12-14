# 首次执行：生成 Windows 平台目录并拉取依赖。
# 之后直接 `flutter run -d windows` 即可。
$ErrorActionPreference = 'Stop'

if (-not (Get-Command flutter -ErrorAction SilentlyContinue)) {
    Write-Host '未找到 Flutter SDK。请先安装 Flutter 3.22+ 并加入 PATH。' -ForegroundColor Red
    Write-Host '下载：https://docs.flutter.dev/get-started/install/windows'
    exit 1
}

Push-Location (Join-Path $PSScriptRoot '..')
try {
    Write-Host '启用 Windows 桌面支持…'
    flutter config --enable-windows-desktop | Out-Null

    Write-Host '生成平台目录（已存在的文件不会被覆盖）…'
    flutter create --platforms=windows --project-name feiyang_pet .

    Write-Host '拉取依赖…'
    flutter pub get

    Write-Host '完成。运行：flutter run -d windows' -ForegroundColor Green
}
finally {
    Pop-Location
}
