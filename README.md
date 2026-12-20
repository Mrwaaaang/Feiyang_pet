<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/readme_hero_dark.png">
    <source media="(prefers-color-scheme: light)" srcset="assets/readme_hero_light.png">
    <img alt="飞扬娘桌面助手" src="assets/readme_hero_dark.png" width="100%">
  </picture>
</p>

<p align="center">
  <img alt="Platform: Windows" src="https://img.shields.io/badge/Platform-Windows-0078D6?style=flat-square&logo=windows&logoColor=white">
  <img alt="Built with Flutter" src="https://img.shields.io/badge/Flutter-3.50+-02569B?style=flat-square&logo=flutter&logoColor=white">
  <img alt="License: AGPL-3.0" src="https://img.shields.io/badge/License-AGPL--3.0-FF4D2E?style=flat-square">
</p>

# 飞扬娘桌面助手

> [!NOTE]
> 项目还在开发中，部分功能尚未完善，欢迎共建！

一只蹲在你桌面角落、偶尔探头催你去上课的飞扬娘。

目标用户为SCU在校学生。平时安安静静当你的桌面搭档，到了点会冒气泡提醒你下一节课，也能顺手接住你从各种窗口拖过来的文件。

## 她能干什么

- **看课表**：支持川大统一认证登录拉取、显示周课表和课程详情。
- **盯校历与考表**：校历自动识别开学日期，课表顶栏的倒计时可在设置里切换 **关闭 / 全部事件 / 考试与假期**。考表平时收起在课表下方，考试周自动展开，考场、座位号、倒计时一目了然。
- **接住你的文件**：把文件往飞扬娘身上拖，侧边抽屉展开接住，随时可以拖到其他App或文件夹中。顺便自带 PDF 去水印（扫描全能王）、文件占用急救（查占用 / 强删）和几个文本小工具。
- **硬件与系统工具箱**：在「工具箱 → 查找工具」的现有分类里直接提供从图吧工具箱 2026.08 精选的 64 款工具，覆盖处理器、内存、显卡、硬盘、显示与外设、烤机与综合检测、系统维护；可按名称、用途或「图吧」搜索。工具作为 7 个可选 DLC 资源包从更新服务器按需下载安装，安装后可在详情中直接启动；安装包本体不捆绑第三方程序。
- **热更新与可选 DLC**：在「关于 → 软件更新」填写更新服务器地址，可检查、下载并重启应用更新；清单使用 Ed25519 签名，更新包与资源包使用 SHA-256 校验，替换前自动备份、失败回滚。默认更新服务器为 `https://feiyangup.misakamikoto.com.cn`（HTTPS 经 Cloudflare 隧道到局域网更新服务器）；旧版保存的默认地址 `http://192.168.10.35:8787` 会自动迁移，其他自定义地址保持不变。
- **本地聊天小模型（离线 + Vulkan 加速）**：面板新增「聊天」页，从更新服务器按需下载并选择运行 **Gemma 4 E4B（多模态）**、**Gemma 3 4B（多模态）** 或 **Gemma 3 1B（轻量纯文本）**。模型与 `llama.cpp` 运行时作为签名 DLC 拉取，每个 DLC 同时内置 **x64 与 ARM64 的 Vulkan、CPU 四种运行时**；默认 Vulkan 优先、按当前架构自动选择运行时，失败自动回退 CPU，也可在聊天页将 `Vulkan：自动` 切为 `Vulkan：关`。大文件放在 Z 盘共享目录；支持文字与图片对话（Gemma 3 1B 官方无视觉能力，仅文本）。可点「自定义性格」填写前置提示词，它会追加在 System Prompt 后交给模型，并保存在本机。
- **Windows ARM64 就绪与 GPU 适配**：应用、更新清单、热更新包、构建脚本、安装器与 PDF worker 均按 `x64 / arm64` 架构拆分；Windows ARM64 版本需在 ARM64 主机上用 ARM64 Flutter SDK 原生构建（见 [docs/WIN_ON_ARM.md](docs/WIN_ON_ARM.md)）。Gemma 3 1B 等模型通过 Vulkan 面向 Snapdragon Adreno、ARM Mali、AMD Radeon、Intel Arc 等设备进行 GPU 层卸载优化。当前环境为 x64，已实测 NVIDIA RTX 5080 / AMD Radeon 610M 的 Vulkan 与回退 CPU；ARM64 实机与 Intel Arc 的 Vulkan 性能尚待对应硬件验证。
- **陪你专注**：内置番茄钟（15 / 25 / 50 分钟），专注中自动切换酷酷姿态陪你干活，本轮完成时先点赞夸奖再衔接端咖啡休息。
- **有反应的情境互动**：摸头和戳脸会有不同回应，3 秒连戳会生气，拖动窗口会惊讶；还带校历节日问候（每天一次）和深夜犯困态。上课提醒与文件暂存气泡会高亮停留，不会被普通闲聊顶掉。
- **不打扰地常驻**：托盘图标、全局热键（`Ctrl+Alt+J` 显隐 / `Ctrl+Alt+O` 专注）、开机自启、前台全屏自动隐身（打游戏看电影不遮挡）。

## 桌宠互动

双击飞扬娘打开完整面板后，在左侧 **「互动说明」** 页面可随时查看实时生效状态与当前姿态预览、**「图鉴」** 中可以查看所有姿态和触发条件，双击卡片可设为默认姿态、触发条件与常见问题。也可以在 **「设置 → 人格 → 默认姿态」** 中选择默认姿态。

### 快捷操作

| 操作 | 效果 |
| :--- | :--- |
| 单击（头 / 脸 / 身） | 点头部附近（约上部 28%）是摸头，脸部（约 28%–52%）是戳脸，其余位置是随机闲聊；摸头和戳脸各有 3 秒间隔，间隔内再点会随机闲聊；考试周深夜摸头有专属彩蛋（间隔 20 秒） |
| 3 秒内连戳 ≥ 3 次 | 切生气表情并左右抖动 4 秒（快速连点不会误触双击开面板）；生气后重新计数，6 秒内继续连点会简短回应 2 秒 |
| 拖动 | 移动窗口并切换惊讶表情（间隔 4 秒），停下 0.5 秒后自动保存位置；中转抽屉展开时桌宠侧不可拖动，手柄拖动为临时移动、收起后回原位 |
| 双击 | 打开完整面板（开启连戳生气且非静音时，第 2 次点击后等待约 300ms 确认无第 3 次再展开） |
| 右键 / 长按 | 8 行菜单：姿态/台词直选子菜单（专注、休息、深夜或拖入文件期间暂不可手动换姿，子菜单勾选处标「默认」）、专注控制、打开中转站、打开面板、隐藏到托盘、退出 |
| 拖入文件 | 悬停惊讶并展开侧边中转抽屉，移开且暂存为空时 0.3 秒后收起；松手暂存后点赞并高亮提示 8 秒 |

### 姿态是怎么决定的？

桌宠按以下优先级从高到低叠层显示，临时反应播完自动回退，**不会修改你在菜单或设置里选好的默认姿态**：

1. **临时反应**：点击、拖动、专注节点、文件拖入/暂存、课前 15 分钟提醒（8–10 秒高亮提醒优先级最高，期间单击闲聊不会顶掉它）。
2. **业务状态**：文件拖入悬停、专注计时中（`酷`）、休息阶段（`咖啡`）。
3. **深夜环境**：本机时间 `23:00–04:59` 自动切为犯困的 `咖啡` 姿态。
4. **你的默认姿态**：以上都不生效时，精确显示你手动选择的常驻姿态。

### 图鉴（10 种姿态）

| 姿态 | 何时出现 |
| :--- | :--- |
| **站立** | 默认待机姿态；手动结束一轮专注；或关闭「深夜犯困姿态」后的深夜开场问候 |
| **微笑** | 摸头（含考试周深夜彩蛋）、午间（`11:00–13:59`）开场问候 |
| **点赞** | 专注刚结束夸奖你时（前 3 秒）、文件暂存成功（高亮 8 秒）、闲聊提到「加油 / 厉害 / 努力 / 奖励」 |
| **敬礼** | 开课前 15 分钟提醒（高亮 10 秒）、早上（`05:00–10:59`）开场问候、考试周启动祝福 |
| **酷** | 专注计时中常驻、开始专注时、高冷风格日常闲聊 |
| **挥手** | 节日开场问候、下午（`14:00–17:59`）开场问候、休息时间结束提醒起身 |
| **咖啡** | 休息阶段常驻、专注结束提醒喝水时（4 秒）、深夜（`23:00–04:59`）犯困与问候、闲聊提到「咖啡 / 喝水 / 喝口水 / 喝完 / 睡 / 熬夜 / 哈欠」 |
| **眨眼** | 戳脸蛋、晚间（`18:00–22:59`）开场问候、元气/混合风格日常闲聊 |
| **生气** | 3 秒内连戳达到 3 次、闲聊提到「别戳 / 砸 / 抖腿」 |
| **震惊** | 拖动窗口、把文件拖到角色上悬停、闲聊提到「保存 / 报错 / 罢工」 |

### 可关闭的行为设置（设置 → 互动与提醒）

以下 11 项开关中，除「关闭说话时仍提醒上课」外默认全部开启，不需要的都可以单独关掉（仅保存在本机）：

| 开关 | 关闭后的效果 |
| :--- | :--- |
| **启动问候** | 打开应用时不弹时段、节日和考试周问候（节日祝福开启时每天最多一次；「关闭说话」下暂不触发） |
| **课前 15 分钟提醒** | 不再检查和弹出上课提醒（开启时仍需非「关闭说话」且窗口未隐藏） |
| **关闭说话时仍提醒上课** | 开启后，即使台词风格为「关闭说话」，也会保留课前 15 分钟高亮提醒 |
| **专注与休息自动换姿** | 专注/休息期间不再自动切「酷」/「咖啡」，右键菜单也不会限制手动换姿 |
| **深夜犯困姿态** | `23:00–04:59` 不再自动切犯困「咖啡」姿态并放开右键换姿，深夜开场问候回到常规站姿 |
| **部位互动** | 不再区分摸头与戳脸（含考试周深夜彩蛋），点击统一走随机闲聊（「关闭说话」下暂不触发） |
| **连戳生气反应** | 3 秒内连续点击 3 次仍按普通点击处理，不触发 `生气` 与左右抖动（「关闭说话」下暂不触发） |
| **拖动惊讶反馈** | 拖动窗口时静默移动，不切 `震惊` 表情也不弹气泡（「关闭说话」下暂不触发） |
| **呼吸与微动效** | 动效总开关：关闭后停止上下浮动以及点头、轻跳、抖动等全部角色动效 |
| **上下浮动** | 停止桌宠待机与面板角色（关于/工具箱）的持续上下浮动，仍保留点头、轻跳、抖动等微动效；互动说明页姿态图鉴始终不上下浮动 |
| **双击打开面板** | 关闭后双击不再展开面板（仍可通过右键菜单、托盘或快捷键打开） |

> 在「人格 → 台词风格」选 **关闭说话** 后，受影响的 5 项开关（启动问候、课前提醒、部位互动、连戳生气、拖动惊讶）会暂时变灰停用，原有的开关状态会保留；换姿提示也会暂停，但文件拖放、抽屉操作和刚切到静音时的确认提示仍会显示。

## 快捷键

| 快捷键 | 功能 |
| :--- | :--- |
| `Ctrl + Alt + J` | 显示 / 隐藏桌宠 |
| `Ctrl + Alt + O` | 开始 / 暂停专注 |
| `←` / `→` | 课表切换上 / 下周 |
| `Esc` | 从面板收回成桌宠 |

## 安装、升级与卸载

Windows 安装包由 `tool\installer\feiyang_pet.iss`（Inno Setup 6）生成，默认位于 `build\release\FeiyangPet-v<version>-windows-x64-Setup.exe`（ARM64 原生构建为 `...-windows-arm64-Setup.exe`），与同目录的绿色 ZIP 一起由 `build\release\SHA256SUMS.txt` 校验：

- **按当前用户安装**到 `%LOCALAPPDATA%\Programs\Feiyang Pet`，不需要管理员权限，也不写入系统 `PATH`。
- 安装包自带 Flutter 运行库、角色资产、PDF 去水印 worker、VC++ 运行库与许可文件，不需要另装 Python 或 Visual C++ 运行库。
- 再次运行新版安装包即可覆盖升级，安装器会先关闭正在运行的飞扬娘；课表、设置等本机数据位于 `%APPDATA%\feiyang\Feiyang Pet`，升级时保留。
- 卸载会清理程序文件、快捷方式、开机自启项、卸载登记与已保存的教务凭据，并询问是否一并删除本地课表、设置等用户数据（详见 ADR-016）。
- 本地构建未配置代码签名证书，正式分发前应使用 Authenticode 证书签名。

支持静默安装与卸载，便于批量部署：

```powershell
# 静默安装到指定目录
FeiyangPet-v0.5.2-windows-x64-Setup.exe /VERYSILENT /SUPPRESSMSGBOXES /NORESTART /DIR="D:\Apps\Feiyang Pet" /LOG="install.log"

# 静默卸载
"$env:LOCALAPPDATA\Programs\Feiyang Pet\unins000.exe" /VERYSILENT /SUPPRESSMSGBOXES /NORESTART
```

## 热更新与本地更新服务器

更新服务器是一个只读的本地 HTTP 文件服务，目标是局域网里的 Windows 10 物理机；随包的 `dist\server\`（或 [server/README.md](server/README.md)）包含独立 exe、签名私钥、清单、7 个图吧工具 zip、发布工具、部署脚本和给服务器 AI 的 [部署提示词](server/DEPLOY_PROMPT.md)。3 个聊天模型 DLC zip（2026.12.1，约 6.58 GB / 3.44 GB / 0.90 GB，每个内含 x64/ARM64 的 Vulkan 与 CPU 运行时）存放在 Z 盘 `Z:\FeiyangModels`，由服务器 `model_dir` 从共享盘读取，不复制到服务器 C 盘。

- **客户端更新**：打开「关于 → 软件更新」，服务器地址默认为 `https://feiyangup.misakamikoto.com.cn`（旧版默认 `http://192.168.10.35:8787` 自动迁移，也可手动填写局域网直连地址）→「保存并检查更新」→「下载更新」→「重启并更新」。客户端先校验清单 Ed25519 签名，再下载并按清单校验 SHA-256，解压校验 `version.json` 与 `platform` 后写入待应用状态；重启时由 PowerShell 助手等待旧进程退出、备份并替换应用文件，失败则回滚并重新启动。个人数据、`tools/` 里的 PDF worker 和已安装的 `dlc/` 资源包不会被覆盖。
- **图吧 DLC**：到「工具箱 → 查找工具 → 图吧工具资源包」点「获取资源包列表」或「刷新资源包列表」，再按需点某个包的「下载安装」。资源包保存在应用数据目录 `dlc/<pack-id>/`，安装后对应分类页的详情弹窗会出现「启动本机工具」，也可以随时卸载。服务器提供 7 个包：处理器、内存、显卡、硬盘、显示与外设、烤机与综合检测、系统维护。
- **聊天模型、Vulkan 与自定义性格**：到「聊天」页点「获取模型列表」，在 Gemma 4 E4B、Gemma 3 4B（均为图片 + 文字多模态）和 Gemma 3 1B（轻量文本，不支持图片）中任选其一，点「下载并加载」。模型以签名 DLC 从 `/models/` 下载、核对 SHA-256 后流式解压；`llama.cpp b13418` 推理进程只监听 `127.0.0.1`。默认 `Vulkan：自动`：按当前架构先尝试同架构 Vulkan 运行时，自动探测并选择 GPU（可用 `FEIYANG_CHAT_VULKAN_DEVICE=Vulkan1` 强制设备），1B/4B 小模型全部层卸载到单块 GPU（`-ngl 99`、关闭跨 GPU 分层），Vulkan 缺失/加载失败自动回退同架构 CPU；顶部可切 `Vulkan：关` 强制 CPU。模型卡片显示 Vulkan 标记、已安装旧版时显示「更新并加载」；加载后状态行显示实际运行时与 GPU 名称。可停止模型释放内存或卸载模型包。输入框旁「图片」可选择 JPG/PNG/WebP/BMP 图片（多模态模型才可用）；顶部「自定义性格」可写最多 2000 字的前置提示词，它追加在内置 System Prompt 后随每条消息交给模型，留空/恢复默认回到飞扬娘默认性格。回复通过 SSE 流式逐字显示，首段正文到达就开始出字，结束时再补充用时与 tokens；输入框空着时保留两行高度、输入后自动长到最多六行；单按 Enter 换行，快速连按两次 Enter 直接发送，发送后立即清空输入与待发图片，生成回复时仍可先输入下一条。
- **服务器地址**：服务器返回的包 URL 都是相对路径，不绑定主机名；主地址为 `https://feiyangup.misakamikoto.com.cn`（HTTPS 经 Cloudflare 命名隧道转发到局域网更新服务器的 `127.0.0.1:8787`）；直连 `http://192.168.10.35:8787` 为局域网明文 HTTP，只在可信局域网使用。公网部署建议在 Cloudflare 侧配置 Access / WAF / 限速。
- **安全边界**：服务器只读、不做登录或上传；签名私钥只保存在服务器 `keys\ed25519_private.key`（不随客户端或仓库分发），客户端只内置公钥（`lib/update/update_signature.dart`）。
- **发布新版本**：更新 `version.json` / `pubspec.yaml` 与版本常量并构建 Release 后，用服务器包 `publisher\publish_release.py` 重签清单、生成热更新 zip 与 DLC zip；详见 [server/README.md](server/README.md)。

## 本地构建

### 环境要求

- Flutter `3.50+`（本项目在 `3.50.3` / Dart `3.14.3` 验证）
- Visual Studio 2022 生成工具（「使用 C++ 的桌面开发」）
- Windows SDK `10.0.26100`（或 `10.0.22621`）
- Windows 已开启「开发人员模式」
- Python `3.11+`（用于图标/角色资产检查、PDF worker 构建与发布脚本；ARM64 构建时传入 ARM64 Python）
- Inno Setup 6（仅构建安装包需要）：`winget install JRSoftware.InnoSetup`

### 跑起来

```powershell
# 首次生成 Windows 平台目录
powershell -ExecutionPolicy Bypass -File tool\bootstrap.ps1

# 启动调试
flutter run -d windows
```

### 检查与打包

```powershell
flutter analyze                    # 以无 error 为准
flutter test                       # 跑单元与 Widget 测试
flutter build windows --release    # Release 产物：build\windows\x64\runner\Release\feiyang_pet.exe

# 构建 PDF 去水印 worker（发布时将 build\worker_dist\csmark_remover 复制到应用目录 tools\）
powershell -ExecutionPolicy Bypass -File tool\csmark_remover\build_worker.ps1

# 一键发布打包：检查 → 测试 → Release 构建 → 绿色 ZIP → 安装包，并生成 SHA256SUMS.txt
powershell -ExecutionPolicy Bypass -File tool\package_release.ps1
# 只重编安装包（需要已暂存的绿色包）
powershell -ExecutionPolicy Bypass -File tool\build_installer.ps1
```

> 国内拉依赖慢时，可先设置 `PUB_HOSTED_URL=https://pub.flutter-io.cn` 与 `FLUTTER_STORAGE_BASE_URL=https://storage.flutter-io.cn`。

### 一键发布与安装包

安装好 Flutter、Python 与 Inno Setup 后，在仓库根目录执行 `tool\package_release.ps1`：依次做静态检查、测试、角色/图标/PDF worker 检查、Release 构建、PDF worker 构建、暂存绿色包（附带 VC++ 运行库与许可）、压缩 ZIP，并调用 `tool\build_installer.ps1` 生成 Inno 安装包与 `build\release\SHA256SUMS.txt`。只重编安装包时直接运行 `tool\build_installer.ps1`（需要已暂存的绿色包）；`-SkipChecks`、`-SkipWorker`、`-SkipInstaller` 可跳过对应步骤。安装器脚本为 `tool\installer\feiyang_pet.iss`，带零残留卸载、当前用户安装与教务凭据清理。

- 默认输出：`build\release\FeiyangPet-v<version>-windows-x64.zip`、`build\release\FeiyangPet-v<version>-windows-x64-Setup.exe`。
- 图标由 `tool\gen_icon.py` 生成与校验；角色资产生成与校验为 `tool\gen_mascot.py`。
- **Windows ARM64 原生构建**：在 Windows ARM64 主机上使用 ARM64 Flutter SDK 与 ARM64 Python 运行 `powershell -ExecutionPolicy Bypass -File tool\package_release.ps1 -Architecture arm64 -Python <ARM64 python.exe>`；脚本会校验 `feiyang_pet.exe`、`flutter_windows.dll` 与 PDF worker 的 PE 架构一致，输出 `...-windows-arm64.zip` / `...-windows-arm64-Setup.exe`，并将安装器限定为 `ArchitecturesAllowed=arm64`。x64 主机不能交叉构建 ARM64 应用（Flutter 3.50.3 Windows AOT 仅支持原生目标），脚本会直接拒绝。发布 ARM64 热更新时用 `server/publisher/publish_release.py --platform windows-arm64 --update-only`。

完整架构矩阵、验证边界与 ARM64 主机步骤见 [docs/WIN_ON_ARM.md](docs/WIN_ON_ARM.md)。

## 项目结构

```text
lib/
  core/        Win32 窗口形态、点击穿透、全屏检测、托盘、热键、开机自启
  fy/          UI 设计系统与深浅双色主题
  mascot/      角色资产、配色、台词与交互组件
  panel/       面板壳层与各独立 Tab（课表 / 跨行网格 / 专注 / 设置 / 互动说明 / 关于）
  pet/         桌宠外壳、台词池、导演规则引擎（director/）与可插拔渲染层（renderer/）
  providers/   配置、番茄钟、课表与考表状态管理
  schedule/    课表/考表解析、在线认证拉取、内置校历与节次时刻
  toolbox/     Drop Hub 抽屉、工具目录、网络诊断与文本微工具
  update/      热更新、Ed25519 验签、DLC 下载安装、重启替换助手与更新界面
  chat/        本地聊天模型后端（llama-server 进程与对话请求）、ChatCenter 与聊天页 UI
assets/        角色 WebP（深浅双版）、字体、托盘图标、校历 JSON、README 头图
docs/          架构、路线图、技术决策与验证手册
  tool/          环境引导、角色/图标生成、PDF worker 构建、绿色包/安装包脚本与 installer/
server/        本地更新服务器源码、图吧/聊天模型 DLC 打包与签名发布工具、部署说明与提示词
```

Windows ARM64 原生构建、架构矩阵、PDF worker/安装器/更新通道注意事项与当前验证边界见 [docs/WIN_ON_ARM.md](docs/WIN_ON_ARM.md)。

## 隐私与安全说明

- 课表、考表、暂存路径与应用设置均**仅保存在本机**，无自有服务器，不收集数据上传。
- 软件更新与图吧 DLC 只访问你在「关于 → 软件更新」填写的更新服务器：主地址为 `https://feiyangup.misakamikoto.com.cn`（HTTPS，经 Cloudflare 隧道到更新服务器 `127.0.0.1:8787`）；如手动改为 `http://192.168.10.35:8787` 则是局域网明文 HTTP，只在可信局域网使用。下载内容必须通过 Ed25519 签名清单与 SHA-256 校验；不会上传课表、账号或使用记录。
- 聊天模型在下载它的本机运行（`llama-server.exe` 只监听 `127.0.0.1`），对话与图片不会上传到更新服务器；聊天历史只保存在当前会话内存，自定义性格提示词保存在本机配置。不要把账号密码、API Key 或不愿交给本地模型的敏感图片发给它。
- GPU 加速只通过 Vulkan 运行时在本机显卡执行，模型权重与输入不会因此离开本机；Vulkan 设备探测与回退原因显示在聊天状态中。`Vulkan：关` 可随时回到纯 CPU。
- 统一认证密码经 HTTPS + SM2 提交，仅在勾选「记住密码」并登录成功后存入 Windows 凭据管理器；Access Token 仅驻留内存。
- 教务处接口本身使用 HTTP 明文，请尽量在校园网或可靠 VPN 下使用；不希望在线登录可随时改用备选 JSON 导入。
- 安装版卸载时会询问是否一并删除本地课表、设置和已记住的教务账号；卸载后不留下程序文件、快捷方式与注册表残留。

## 文档索引

- [路线图](docs/ROADMAP.md)
- [架构说明（含桌宠触发逻辑）](docs/ARCHITECTURE.md)
- [技术决策 (ADR)](docs/DECISIONS.md)
- [Bugaoshan 移植清单](docs/PORTING.md)
- [美术资产](docs/ASSETS.md)
- [第三方与许可](docs/THIRD-PARTY.md)

## 开源许可与致谢

本项目以 **AGPL-3.0** 协议开源。

- **飞扬娘形象初稿** · **MisakaMikotoOmO** ： [`GitHub`](https://github.com/Mrwaaaang) ， [`Web`](http://misakamikoto.com.cn/) 

- **课表解析与统一认证** ： [Bugaoshan](https://github.com/The-Brotherhood-of-SCU/Bugaoshan)（AGPL-3.0）
- **PDF 去水印思路与引擎** ：[CSMarkRemover](https://github.com/crabfeather/CSMarkRemover)（MIT）， [PyMuPDF](https://github.com/pymupdf/PyMuPDF)（AGPL-3.0）
