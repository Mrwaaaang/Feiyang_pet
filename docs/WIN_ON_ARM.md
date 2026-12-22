# Windows ARM64 原生构建与打包

本文只说明 **飞扬娘主程序的原生 Windows ARM64 构建、绿色包与安装包打包**。本地插件（如 PDF 去水印）当前仍是 x64 专用（见 ADR-018），不在本流程内；在 ARM64 主机打包基础应用时请传 `-SkipPlugins`。

## 为什么不交叉构建

Flutter 3.50.3 的 Windows 桌面 AOT 只在目标架构主机上原生构建：x64 宿主上的 `flutter build windows` 固定产出 x64，并用 x64 `gen_snapshot.exe` 生成快照。把 x64 文件改名为 ARM64 只会得到无法启动或立即崩溃的包，因此构建脚本在 x64 主机请求 `-Architecture arm64` 时会直接报错，不会产出假 ARM64 包。

## 前置条件（Windows ARM64 主机）

1. Windows 11 ARM64 电脑（如 Snapdragon X / Adreno）。
2. **ARM64 Flutter SDK 3.50.3+**；`flutter --version` 与 Dart/Engine 都运行在 ARM64 上。把 `flutter` 加入 PATH。
3. Visual Studio 2022 的 C++ ARM64 生成工具与 Windows SDK（提供 `Host*\arm64\cl.exe` 与 `VC\Redist\MSVC\*\arm64\Microsoft.VC143.CRT`）。
4. Inno Setup 6（含 `arm64` 常量支持；本流程在 Inno Setup 6.7.4 验证语法）。`ISCC.exe` 在 PATH，或设置 `INNO_SETUP_DIR`。
5. Python 3 + Pillow（用于 `tool\gen_mascot.py --check`、`tool\gen_icon.py --check`）。
6. 先在仓库根目录运行一次 `flutter pub get`（打包脚本其余步骤都以 `--no-pub` 运行）。

## 打包命令

必须在 ARM64 主机上运行（`PROCESSOR_ARCHITECTURE=ARM64` 时默认自动选择 `arm64`，也可显式传入）：

```powershell
flutter pub get
powershell -ExecutionPolicy Bypass -File tool\package_release.ps1 `
  -Architecture arm64 `
  -SkipPlugins
```

默认会执行：静态分析（仅 error 阻断）→ 单元/Widget 测试 → 角色与图标资产校验 → `flutter build windows --release --no-pub --dart-define=APP_VERSION=<version>` → 暂存 → VC++ 运行库 → 绿色 ZIP → Inno 安装包 → `SHA256SUMS.txt`。迭代时可用 `-SkipChecks`、`-SkipInstaller`。

输出（`<version>` 取自 `pubspec.yaml`，当前为 `0.1.0`）：

- `build\windows\arm64\runner\Release\feiyang_pet.exe`（Flutter 按宿主架构输出）
- `build\release\FeiyangPet-v<version>-windows-arm64.zip`
- `build\release\FeiyangPet-v<version>-windows-arm64-Setup.exe`
- `build\release\SHA256SUMS.txt`

x64 打包保持原命令与输出不变：`tool\package_release.ps1` → `build\release\FeiyangPet-v<version>-windows-x64.zip` / `...-windows-x64-Setup.exe`。

只重编安装包（已有 ARM64 暂存目录时）：

```powershell
powershell -ExecutionPolicy Bypass -File tool\build_installer.ps1 -Architecture arm64
```

## 脚本具体做了什么

| 脚本 | 行为 |
|---|---|
| `tool\package_release.ps1` | 解析架构（`auto/x64/arm64`，兼容 32 位 PowerShell 的 `PROCESSOR_ARCHITEW6432`）；拒绝非原生交叉构建；读取 `build\windows\<arch>\runner\Release`；**递归校验 release 目录以及暂存目录（含复制后的 VC++ CRT）内所有 `.exe` / `.dll` 的 PE Machine**（x64=`0x8664`，ARM64=`0xAA64`），混入任何异架构二进制都会失败；动态命名 `FeiyangPet-v<version>-windows-<arch>`；`latest.json` 的 `setupUrl`/`zipUrl` 按目标架构生成；ARM64 打包未传 `-SkipPlugins` 时直接报错（插件包目前仅 x64）。 |
| `tool\copy_vc_runtime.ps1` | 新增 `-Architecture auto/x64/arm64`；从 Visual Studio 的 `VC\Redist\MSVC\*\arm64`（或 `x64`）读取 `Microsoft.VC*.CRT`，复制 `msvcp140.dll`、`vcruntime140.dll`、`vcruntime140_1.dll`；目标架构与宿主不匹配时拒绝。 |
| `tool\build_installer.ps1` | 新增 `-Architecture auto/x64/arm64`；选择对应暂存目录与插件校验和过滤；向 Inno 传入 `/DMyArch`、`/DMyArchAllowed`、`/DMyArchMode`；x64 输出 `...-windows-x64-Setup.exe`，ARM64 输出 `...-windows-arm64-Setup.exe`。 |
| `tool\installer\feiyang_pet.iss` | 新增可覆盖宏 `MyArch`、`MyArchAllowed`、`MyArchMode`（默认仍为 x64）；`ArchitecturesAllowed` / `ArchitecturesInstallIn64BitMode` 对 ARM64 为 `arm64`，源目录与输出文件名使用 `windows-{#MyArch}`。上游的许可协议页、关闭旧版本与零残留卸载逻辑保持不变。 |

## 插件说明

- 基础 ZIP/安装包按上游 ADR-018 不含任何插件；`plugins\csmark_remover` 当前只支持 x64。`package_release.ps1` 在目标架构非 x64 且未传 `-SkipPlugins` 时会直接报错。
- ARM64 主机默认 PATH 的 `python` 是 ARM64 时，`build_worker.ps1` 会按设计拒绝产出 x64 worker，因此基础 ARM64 打包请传 `-SkipPlugins`；需要 x64 插件包时在 x64 机器构建，或在 ARM64 主机用 `-PythonExe` 指向 x64 Python 运行 `plugins\csmark_remover\build_plugin.ps1`（上游既有流程）。

## 验证边界

本次代码提交在 x64 开发机（Windows 11，Flutter 3.50.3）上验证了：

- x64 `tool\package_release.ps1 -Architecture x64 -SkipPlugins` 完整产出绿色 ZIP 与安装包，PE 校验通过；
- x64 主机传入 `-Architecture arm64` 时，`package_release.ps1`、`build_installer.ps1`、`copy_vc_runtime.ps1` 均在修改任何产物前明确拒绝；
- Inno Setup 6.7.4 使用 `/DMyArch=arm64 /DMyArchAllowed=arm64 /DMyArchMode=arm64` 编译语法通过（输出 `...-windows-arm64-Setup.exe`；测试用的暂存内容为 x64 占位，不代表 ARM64 应用产物）。

尚未验证（需要真实 ARM64 硬件）：ARM64 Flutter SDK 原生构建、ARM64 应用启动与托盘/透明/拖放/热键等实机交互、ARM64 安装/卸载实跑，以及 ARM64 包的更新检查/发布链路。拿到 ARM64 主机后请按本文命令构建并复验。

## 与更新清单的关系

`tool\package_release.ps1` 生成的 `latest.json` 中 `setupUrl`/`zipUrl` 指向本次构建的 `windows-<arch>` 产物。在同时发布 x64 与 ARM64 安装包之前，需要先扩展更新清单（例如按架构分别提供下载地址）并在 `UpdateService` 里按当前运行架构选择，避免两个架构的构建互相覆盖清单里的下载链接。
