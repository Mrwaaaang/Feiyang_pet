# Windows ARM64 与 Vulkan 加速（Win-on-ARM 构建指南）

本文记录飞扬娘 0.5.2 的 ARM64 适配、Gemma 3 1B 等聊天模型的 Vulkan 路径、构建命令与**当前实际验证边界**。

## 一句话结论

- **x64（当前构建机）**：已用本分支的 `tool\package_release.ps1` 流程构建绿色包/安装包并验证；三款聊天 DLC 已内置 x64/ARM64 的 Vulkan 与 CPU 运行时；实测 NVIDIA RTX 5080、AMD Radeon 610M（iGPU）Vulkan、Vulkan 失败自动回退 CPU。
- **ARM64**：代码、更新通道、构建/安装/worker 脚本与模型运行时已全部按 ARM64 准备；**本机是 AMD x64 主机，不能产出可验证的原生 ARM64 AOT 应用程序**，因此没有把 x64 安装包改名冒充 ARM64 版本。请在 Windows ARM64 主机上按下面的命令原生构建，再用 ARM64 实机验证托盘/热键/透明/文件拖放/聊天 Vulkan 等项目。
- **原因**：Flutter 3.50.3 的 `flutter build windows` 在 x64 宿主上把目标平台固定为 `windows-x64`（`packages/flutter_tools/lib/src/commands/build_windows.dart`），本地 SDK 缓存也只有 `windows-x64` 引擎与 x64 `gen_snapshot.exe`；Windows 桌面 AOT 需要在目标架构主机上原生构建。实际 ARM64 引擎产物（`windows-arm64-release`）与 MSVC ARM64 工具虽然存在，但 x64 无法运行 ARM64 `gen_snapshot`，所以这里只做静态 PE/脚本验证，不伪造构建结果。

## 架构矩阵

| 组件 | x64 | ARM64 | 说明 |
|---|---|---|---|
| 飞扬娘 Flutter 主程序/插件 | 已构建并运行验证 | 待 ARM64 主机原生构建 | Dart/FFI 使用 `IntPtr`/`win32` 指针宽度安全；全部 Windows 插件（window_manager、tray_manager、hotkey_manager、path_provider、shared_preferences、screen_retriever）从源码由 MSVC ARM64 编译 |
| VC++ 运行库 | 随包附带 `VC\Redist\...\x64\Microsoft.VC143.CRT` | 随包附带 ARM64 CRT | `tool/copy_vc_runtime.ps1 -Architecture` 按目标架构选择 `x64` / `arm64` 目录 |
| PDF 去水印 worker | PyInstaller onedir（x64）已构建 | 需要 ARM64 Python 重新构建 | PyMuPDF 1.28.2 与 PyInstaller 6.22.3 都提供 `win_arm64` wheel；`tool\csmark_remover\build_worker.ps1 -Python <ARM64 python.exe>` 可在 ARM64 主机原生生成；构建脚本会检查 worker 的 PE Machine=0xAA64，混入 x64 worker 会直接失败 |
| 聊天推理运行时 | x64 CPU + x64 Vulkan | ARM64 CPU + ARM64 Vulkan | 官方 `llama.cpp` b13418 `win-cpu-x64`、`win-cpu-arm64`、`win-vulkan-x64`、`win-vulkan-arm64`；三款聊天 DLC 每个都带 4 种运行时；模型 GGUF 共用 |
| 热更新客户端 | `/api/update/windows-x64/stable.json`、`*-windows-x64.zip` | `/api/update/windows-arm64/stable.json`、`*-windows-arm64.zip` | `UpdateService` 按 `Abi.current()` 选择通道并校验 `version.json.platform`，拒绝跨架构热更新包 |
| 更新服务器 | 双平台路由 | 存在 ARM64 清单时 `/health` 增加 `updateArm64` | `publish_release.py --platform windows-arm64 ...` 生成 `data/update/windows-arm64/stable.json`；`/health` 的 `update` 仍表示 x64 主清单 |
| 安装器 | `build\release\FeiyangPet-v0.5.2-windows-x64-Setup.exe`（`x64compatible`） | `build\release\FeiyangPet-v0.5.2-windows-arm64-Setup.exe`（`ArchitecturesAllowed=arm64`） | `tool/installer/feiyang_pet.iss` 由 `tool/build_installer.ps1` 传入 `/DMyArch` / `/DMyArchAllowed` / `/DMyArchMode`；Inno Setup 6.7.4 支持 `arm64` 常量（已在本机编译验证 x64 与 arm64 参数语法）；版本默认由 `pubspec.yaml` 读取 |
| 图标与版本清单 | `tool/gen_icon.py` 生成 `app_icon.ico` / `tray.ico`（无架构字样） | 同左 | `tool/package_release.ps1` 写入 `version.json`（`name/version/build/platform/builtAtUtc`）；应用内“关于”由 `--dart-define=APP_VERSION` 注入版本号 |

## 在 Windows ARM64 主机原生构建

前置条件：

1. Windows 11 ARM64（Snapdragon X / Adreno 等）或可运行 ARM64 Flutter SDK 的 Windows ARM64 主机。
2. **ARM64 Flutter SDK 3.50.3+**（从 Flutter 官网选择 Windows ARM64 archive；`flutter --version` 的 Dart/Engine 运行在 ARM64 上）。x64 主机上的 Flutter 不能交叉构建。
3. Visual Studio 2022 的 C++ ARM64 生成工具与 Windows SDK（含 `VC\Tools\MSVC\*\bin\Host*\arm64\cl.exe`、`VC\Redist\MSVC\*\arm64\Microsoft.VC143.CRT`）。
4. ARM64 Python 3.12/3.13（含 pip、Pillow）；`flutter pub get` 能创建 ARM64 插件链接。
5. Inno Setup 6.7.4 的 `ISCC.exe`。

在干净的 ARM64 仓库副本中运行（`PROCESSOR_ARCHITECTURE=ARM64` 时自动识别，也可显式 `-Architecture arm64`；`flutter`、`python` 与 `ISCC.exe` 需在 PATH 中，或按脚本提示设置 `INNO_SETUP_DIR`）：

```powershell
flutter pub get
powershell -ExecutionPolicy Bypass -File tool\package_release.ps1 `
  -Architecture arm64 `
  -Python C:\Python313-arm64\python.exe
```

脚本会：

- 用 `flutter build windows --release --dart-define=APP_VERSION=0.5.2` 在 ARM64 主机生成 `build\windows\arm64\runner\Release`（Flutter 3.50 的架构相关输出路径）；
- 用 `build_worker.ps1 -Python <ARM64 python.exe>` 创建 `build\worker_venv` 并构建 ARM64 `csmark_remover.exe`（若该目录是旧 x64 venv，请先删除 `build\worker_venv`、`build\worker_dist` 后重试）；
- 调用 `tool/copy_vc_runtime.ps1 -Architecture arm64` 读取 ARM64 VC++ CRT 并复制到发布目录；
- 校验 `feiyang_pet.exe`、`flutter_windows.dll`（以及已构建的 `build\worker_dist\csmark_remover\csmark_remover.exe`）的 PE Machine 均为 `0xAA64`；任何 x64 文件混入都会报错；
- 暂存 `build\release\FeiyangPet-v0.5.2-windows-arm64`，写入 `version.json`（`"platform": "windows-arm64"`、`build: 7`），压缩为 `FeiyangPet-v0.5.2-windows-arm64.zip`；
- 调用 `tool/build_installer.ps1 -Architecture arm64`，向 `tool/installer/feiyang_pet.iss` 传 `/DMyArch=arm64` / `/DMyArchAllowed=arm64` / `/DMyArchMode=arm64`，输出 `build\release\FeiyangPet-v0.5.2-windows-arm64-Setup.exe`，并写入覆盖 ZIP 与安装包的 `SHA256SUMS.txt`。

> 在 x64 主机上运行 `-Architecture arm64` 会在构建开始前直接拒绝（Flutter 3.50 Windows AOT 不支持 x64→ARM64 交叉编译），避免误把 x64 文件命名为 ARM64 包。

### 发布 ARM64 热更新

ARM64 完整安装包构建完成后，在服务器包目录运行（用同一把签名私钥；`--platform` 必须与 Release `version.json` 的 platform 一致）：

```powershell
python .\publisher\publish_release.py `
  --platform windows-arm64 `
  --release-dir C:\build\FeiyangPet `
  --data-dir .\data `
  --private-key .\keys\ed25519_private.key `
  --key-id feiyang-local-v1 `
  --notes-file .\publisher\update_notes.txt `
  --update-only
```

输出 `data\files\updates\feiyang_pet-0.5.2-windows-arm64-hotupdate.zip` 与 `data\update\windows-arm64\stable.json`；更新服务器的 `/api/update/windows-arm64/stable.json` 即可被 ARM64 客户端读取，`--check` 会同时校验已存在的 ARM64 清单。x64 的 `stable.json` 与热更新包不受影响。重新启动服务器后用 `GET /health` 查看：存在 ARM64 清单时会出现 `"updateArm64": {"version": "...", "build": ...}`。

## Gemma 3 1B 等模型的 Vulkan 运行时

### DLC 结构（2026.12.1）

三款聊天 DLC（`chat-gemma4-e4b`、`chat-gemma3-4b`、`chat-gemma3-1b`）都带 4 个运行时目录：

```
runtime/x64-cpu/llama-server.exe      官方 b13418 win-cpu-x64（52 文件）
runtime/x64-vulkan/llama-server.exe   官方 b13418 win-vulkan-x64（53 文件，含 ggml-vulkan.dll）
runtime/arm64-cpu/llama-server.exe    官方 b13418 win-cpu-arm64（38 文件，PE 0xAA64）
runtime/arm64-vulkan/llama-server.exe 官方 b13418 win-vulkan-arm64（39 文件，PE 0xAA64，含 ggml-vulkan.dll）
models/gemma-*.gguf                    三个模型共用同一份 GGUF（Gemma 3 1B 约 806 MB）
licenses/                              Gemma 与 llama.cpp 许可文本
```

清单 `chat.runtimes` 为 `{id, arch, backend, label, serverExe}`；`chat.serverExe` 保留为 `runtime/x64-cpu/llama-server.exe` 以兼容旧客户端。2026.12.1 版本更换了运行时目录和压缩包 SHA-256，客户端会把 2026.12 的旧安装识别为“有更新”，点「更新并加载」时会先停止正在运行的旧模型再替换。

| DLC | 版本 | 字节数 | SHA-256 |
|---|---|---|---|
| `chat-gemma4-e4b-2026.12.1.zip` | 2026.12.1 | 6,579,302,992 | `8c10b14f10526c32b14c5a14b6225194529d89b695866543d96eb69a98b2efe9` |
| `chat-gemma3-4b-2026.12.1.zip` | 2026.12.1 | 3,444,574,499 | `c27c184ea22701b620bae762d26cadca2de38cacee196d16154a1eb5748ccbc5` |
| `chat-gemma3-1b-2026.12.1.zip` | 2026.12.1 | 900,368,989 | `09331323eb937464706bab9c3a6cda81e45d7b4bc893eb4ea200fd314853ce3a` |

### 运行时选择与 GPU 参数

`lib/chat/chat_service.dart`：

- `currentChatArch()` 用 `dart:ffi` 的 `Abi.current()`：`Abi.windowsArm64 → arm64`，`Abi.windowsX64 → x64`。**不会把 x64 exe 当作 ARM64 运行时使用。**
- `selectChatRuntimes()`：`auto`（默认）返回 `[同架构 Vulkan, 同架构 CPU]`；`Vulkan：关` 只返回同架构 CPU。
- `LlamaChatBackend.start()`：先对 Vulkan 运行时执行 `llama-server.exe --list-devices` 探测：
  - 解析 `Vulkan0: <设备名> (<显存>)` 行；默认选第一块设备（`Vulkan0`，通常是独显或唯一 GPU）；可用环境变量 `FEIYANG_CHAT_VULKAN_DEVICE=Vulkan1`（设备 ID 或名称片段/全名）指定设备。
  - 可用设备时使用 Vulkan 参数：`-ngl 99 -fa auto --device <VulkanN> --split-mode none --main-gpu 0 -np 1`；1B/4B 全部层放到一块 GPU，避免核显 + 独显按层拆分反而变慢。
  - 无法找到 `ggml-vulkan.dll`/`vulkan-1.dll`、没有 Vulkan 设备、探测非零退出、加载失败/超时，都会自动尝试下一个候选（同架构 CPU），并记录回退原因；`ChatBackend.fallbackInfo` 可通过状态/诊断查看。
- 聊天页「Vulkan：自动 / 关」按钮保存到本机 `chat.acceleration`，切换时会停止当前模型，重新加载后生效；模型卡片展示 `Vulkan` 标记，就绪状态显示 `Vulkan · Vulkan0 · <GPU>` 或 `CPU · x64` / `CPU · arm64`。

### 面向硬件

| 设备/平台 | 使用运行时 | 说明 |
|---|---|---|
| Snapdragon X / Adreno（Windows ARM64） | `arm64-vulkan` | 需 Windows ARM64 的 Adreno Vulkan 驱动/loader；驱动缺失或失败自动回退 `arm64-cpu`。1B 模型小，适合 iGPU；可用「Vulkan：自动」观察实际是否使用 GPU |
| ARM Mali（Windows ARM64，需厂商 Vulkan 驱动） | `arm64-vulkan` | 同上；没有 Vulkan 驱动的设备自动回退 ARM64 CPU；模型/输入不出本机 |
| AMD Radeon（x64） | `x64-vulkan` | 独显全部层卸载；多 GPU 时默认 `Vulkan0`，或用 `FEIYANG_CHAT_VULKAN_DEVICE` 指定。弱核显（如 Radeon 610M）Vulkan 可能慢于 CPU，见下表，可点「Vulkan：关」 |
| Intel Arc（x64） | `x64-vulkan` | 与 NVIDIA/AMD 共用 Vulkan 后端；集成 Intel UHD 等弱核显可能 CPU 更快，按需切 CPU |
| NVIDIA（额外验证） | `x64-vulkan` | 已在本构建机实测 |

> Vulkan 运行时依赖系统已安装的显卡驱动与 Vulkan loader（`vulkan-1.dll` 随驱动提供，不随 DLC 重复分发）；若系统只有 `vulkan-1.dll` 缺失，会被安全跳过并回退 CPU。

### 本机实测（2026-12-20，AMD Ryzen 9 9955HX / 61.7 GB RAM，Gemma 3 1B Q4_K_M，96 tokens）

| 运行时 | 设备 | Prompt 处理 | 生成速度 | 总耗时 |
|---|---|---:|---:|---:|
| `x64-cpu`（6 线程） | CPU | 76 ms | 54.6 tok/s | 1.82 s |
| `x64-vulkan`（4 线程） | NVIDIA GeForce RTX 5080 Laptop GPU（Vulkan0） | 574 ms | 319.1 tok/s | 0.89 s |
| `x64-vulkan`（4 线程） | AMD Radeon(TM) 610M iGPU（Vulkan1） | 2,057 ms | 23.6 tok/s | 6.09 s |

说明：Vulkan 首次加载有 shader/管线初始化开销；AMD Radeon 610M 是低功耗入门级 iGPU，在此测试里比 6 线程 CPU 慢，所以界面保留「Vulkan：关」。RTX 5080 的 Vulkan 生成速度约为 CPU 的 5.8 倍。**上述数字是特定驱动与模型下的观测值，不代表所有 Snapdragon Adreno / ARM Mali / AMD Radeon / Intel Arc 设备。**

### 自动化验证已覆盖

- `flutter test --no-pub`：Gemma 三模型选择、Vulkan/CPU 排序、旧清单兼容、设备列表解析、加速开关持久化、DLC 版本更新检测、聊天 UI/自定义性格/图片等。
- 真实 `llama-server`：Gemma 3 1B、Gemma 3 4B、Gemma 4 E4B 均在 `Vulkan0 NVIDIA RTX 5080` 上完成文本与（多模态模型）图片推理；Gemma 3 1B 在 `Vulkan1 AMD Radeon(TM) 610M` 上完成文本推理。
- 真实 DLC 全链路（本地服务器新 2026.12.1 zip）：三款 DLC 下载→SHA-256→流式解压（各含 182 个运行时文件）→自动 Vulkan 加载→推理→卸载全部通过。
- 回退：将测试 DLC 的 `runtime/x64-vulkan/ggml-vulkan.dll` 移除后，自动回退 `CPU · x64` 并正常回答。
- 合并上游最新 `main` 后，x64 的 `tool/package_release.ps1` 打包阶段已用 `-SkipChecks -SkipWorker` 实跑（Release 构建 → 绿色包 + `version.json` → Inno 安装包）并校验载荷；检查与测试单独运行通过；`package_release.ps1 -Architecture arm64` / `build_installer.ps1 -Architecture arm64` 在 x64 主机会明确拒绝。
- 合并上游最新 `main` 后全量 `flutter test --no-pub` **124 项通过 + 1 项按环境变量启用的服务器联调跳过**，`flutter analyze --no-pub --no-fatal-infos --no-fatal-warnings` 无 error/warning；合并后的 x64 `package_release.ps1 -SkipChecks -SkipWorker` 打包流程实跑产出 ZIP 与 Inno 安装包，`version.json` 为 `0.5.2`/build 7/`windows-x64`；`build_installer.ps1` 的 arm64 参数仅做语法编译验证（未产出 ARM64 可交付安装包）。

### 尚未验证（需要真实硬件）

- Windows ARM64 主机上的 Flutter ARM64 原生构建、安装、启动与 UI 交互（托盘、全局热键、透明、拖放等系统集成必须实机复验）。
- ARM64 `csmark_remover`（PyInstaller/PyMuPDF win_arm64 wheel）构建与 PDF 处理。
- Snapdragon Adreno、ARM Mali、Intel Arc 的 Vulkan 实机驱动与性能；不同 Vulkan 驱动版本、显存/共享内存策略、长时间稳定性。
- ARM64 热更新从 ARM64 清单到 `apply_update.ps1` 重启替换的实机确认。

拿到 Windows ARM64 实机后请按本页「原生构建」步骤构建并逐项复验；如果 Snapdragon/Mali 的 Vulkan 驱动导致启动异常，默认会自动回退 ARM64 CPU，也可在聊天页关闭 Vulkan 加速。
