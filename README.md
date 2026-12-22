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
- **接住你的文件**：把文件往飞扬娘身上拖，侧边抽屉展开接住，随时可以拖到其他App或文件夹中。附带文件占用急救（查占用 / 强删）和几个文本小工具；PDF 去水印（扫描全能王）等重体积功能以**本地插件**形式按需安装（基础包不含，Release 页单独下载插件包，解压到插件目录即可，详见 `docs/PLUGIN_PROTOCOL.md`）。当前宿主已实现动作型插件（`actions`，含无输入命令）、`capabilities` 解析与 `chat` 对话能力的服务管理/对话界面——仅在安装了已启用的聊天插件时才动态出现「对话」Tab，首次打开时才拉起插件服务，宿主不内置模型、不下载模型；`events` / `skin` 的宿主实现仍待做，开发见 `docs/PLUGIN_DEV_GUIDE.md`。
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

### 可关闭的行为设置（设置 → 互动与提醒 10 项 + 设置 → 桌宠窗口 1 项）

以下 11 项开关中，除「关闭说话时仍提醒上课」外默认全部开启，不需要的都可以单独关掉（仅保存在本机）：

| 开关 | 关闭后的效果 |
| :--- | :--- |
| **启动问候** | 打开应用时不弹时段、节日和考试周问候（节日祝福开启时每天最多一次；「关闭说话」下暂不触发） |
| **课前 15 分钟提醒** | 不再检查和弹出上课提醒（开启时仍需窗口可见；「关闭说话」下默认暂停，可开启「关闭说话时仍提醒上课」放行） |
| **关闭说话时仍提醒上课** | 开启后，即使台词风格为「关闭说话」，也会保留课前 15 分钟高亮提醒 |
| **专注与休息自动换姿** | 专注/休息期间不再自动切「酷」/「咖啡」，右键菜单也不会限制手动换姿 |
| **深夜犯困姿态** | `23:00–04:59` 不再自动切犯困「咖啡」姿态并放开右键换姿，深夜开场问候回到常规站姿 |
| **部位互动** | 不再区分摸头与戳脸（含考试周深夜彩蛋），点击统一走随机闲聊（「关闭说话」下暂不触发） |
| **连戳生气反应** | 3 秒内连续点击 3 次仍按普通点击处理，不触发 `生气` 与左右抖动（「关闭说话」下暂不触发） |
| **拖动惊讶反馈** | 拖动窗口时静默移动，不切 `震惊` 表情也不弹气泡（「关闭说话」下暂不触发） |
| **呼吸与微动效** | 动效总开关：关闭后停止上下浮动以及点头、轻跳、抖动等全部角色动效 |
| **上下浮动** | 停止桌宠待机与面板角色（关于/工具箱）的持续上下浮动，仍保留点头、轻跳、抖动等微动效；互动说明页姿态图鉴始终不上下浮动 |
| **双击打开面板** | 关闭后双击不再展开面板（仍可通过右键菜单、托盘或中转抽屉的「打开完整面板」打开） |

> 在「人格 → 台词风格」选 **关闭说话** 后，受影响的 5 项开关（启动问候、课前提醒、部位互动、连戳生气、拖动惊讶）会暂时变灰停用，原有的开关状态会保留；开启「关闭说话时仍提醒上课」后课前提醒开关不再置灰，仅其余 4 项置灰。换姿提示也会暂停，但文件拖放、抽屉操作和刚切到静音时的确认提示仍会显示。

## 快捷键

| 快捷键 | 功能 |
| :--- | :--- |
| `Ctrl + Alt + J` | 显示 / 隐藏桌宠 |
| `Ctrl + Alt + O` | 开始 / 暂停专注 |
| `←` / `→` | 课表切换上 / 下周 |
| `Esc` | 从面板收回成桌宠 |

## 本地构建

### 环境要求

- Flutter `3.50+`（本项目在 `3.50.3` / Dart `3.14.3` 验证）
- Visual Studio 2022 生成工具（「使用 C++ 的桌面开发」）
- Windows SDK `10.0.26100`（或 `10.0.22621`）
- Windows 已开启「开发人员模式」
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

# 构建「PDF 去扫描水印」插件包（基础包不含插件；产物在 build\release\，解压到
# %APPDATA%\feiyang\Feiyang Pet\plugins 即可使用。ARM64 设备需显式 -PythonExe 指定 x64 Python）
powershell -ExecutionPolicy Bypass -File plugins\csmark_remover\build_plugin.ps1

# 一键发布打包：检查 → 测试 → Release 构建 → 绿色 ZIP → 插件包 → 安装包，并生成 SHA256SUMS.txt
powershell -ExecutionPolicy Bypass -File tool\package_release.ps1
# 只重编安装包（需要已暂存的绿色包）
powershell -ExecutionPolicy Bypass -File tool\build_installer.ps1
```

> 国内拉依赖慢时，可先设置 `PUB_HOSTED_URL=https://pub.flutter-io.cn` 与 `FLUTTER_STORAGE_BASE_URL=https://storage.flutter-io.cn`。

> **Windows ARM64 原生打包**：在 ARM64 主机运行 `tool\package_release.ps1 -Architecture arm64 -SkipPlugins`，会递归校验 release 目录与暂存目录内所有可执行文件/DLL 的 PE 架构并生成 `...-windows-arm64` 绿色包、安装包与对应 `latest.json`；x64 主机请求 arm64 会直接拒绝，ARM64 打包未传 `-SkipPlugins` 也会报错（当前本地插件仍为 x64 专用）。详见 [docs/WIN_ON_ARM.md](docs/WIN_ON_ARM.md)。

## 项目结构

```text
lib/
  core/        Win32 窗口形态、点击穿透、全屏检测、托盘、热键、开机自启、日志
  fy/          UI 设计系统与深浅双色主题
  mascot/      角色资产、配色、台词与交互组件
  panel/       面板壳层与各独立 Tab（课表 / 专注 / 设置 / 互动说明 / 关于；工具箱页在 toolbox/toolbox_panel.dart）
  pet/         桌宠外壳、台词池、导演规则引擎（director/）与可插拔渲染层（renderer/）
  plugins/     本地插件层：清单解析、NDJSON 运行器与注册表（当前实现动作型插件）
  providers/   配置、番茄钟、课表与考表状态管理
  schedule/    课表/考表解析、在线认证拉取、内置校历与节次时刻
  toolbox/     Drop Hub 抽屉、工具目录、网络诊断、插件管理页与文本微工具
  views/       入场弹跳与浮动待机等通用动效组件
plugins/        插件源码与构建脚本（csmark_remover/：PDF 去扫描水印与 build_plugin.ps1）
assets/         角色 WebP（深浅双版）、字体、托盘图标、校历 JSON、README 头图
design/         角色美术源图（PSD 不入库）
docs/           路线图、架构、技术决策、插件协议与开发指南、移植清单、资产、许可与验证手册
tool/           环境引导（bootstrap）、角色资产/图标生成、VC++ 运行库复制与发布/安装包脚本
website/        官网介绍页：静态单文件 HTML，与云上飞扬官网同一设计语言
```

## 官网介绍页

`website/` 是挂在飞扬官网的介绍页源码：单个 `index.html` 加同目录的字体、立绘与截图，不需要构建，整个目录原样上传即可部署。设计与[云上飞扬](https://foc.feiyang.ac.cn)官网页一致（深色终端区 + 浅色工程图纸区），页面里的截图是 v0.1.0 的实机界面，课表与文件名均为示例数据。

本地预览：在 `website/` 下执行 `python -m http.server`，或直接用浏览器打开 `index.html`。发新版时按 `index.html` 顶部注释搜索版本号与下载地址同步更新；素材说明与截图做法见[美术资产](docs/ASSETS.md)。

## 隐私与安全说明

- 课表、考表、暂存路径与应用设置均**仅保存在本机**，无自有服务器，不收集数据上传。
- 除教务登录与检查更新外宿主不联网：检查更新只向更新源（飞扬官网 / GitHub）发送当前版本号，不含任何个人信息，可在设置里关闭；聊天等插件能力的模型、运行时与是否联网由插件作者负责并在插件说明中写清，宿主不下载模型、不上传对话记录（对话记录仅保存在本机，可在对话页清空），生成内容仅供参考。
- 统一认证密码经 HTTPS + SM2 提交，仅在勾选「记住密码」并登录成功后存入 Windows 凭据管理器；Access Token 仅驻留内存。
- 教务处接口本身使用 HTTP 明文，请尽量在校园网或可靠 VPN 下使用；不希望在线登录可随时改用备选 JSON 导入。
- 安装版卸载时会询问是否一并删除本地课表、设置和已记住的教务账号；卸载后不留下程序文件、快捷方式与注册表残留。

## 文档索引

- [路线图](docs/ROADMAP.md)
- [架构说明（含桌宠触发逻辑）](docs/ARCHITECTURE.md)
- [技术决策 (ADR)](docs/DECISIONS.md)
- [本地插件协议](docs/PLUGIN_PROTOCOL.md)
- [插件开发指南](docs/PLUGIN_DEV_GUIDE.md)
- [Bugaoshan 移植清单](docs/PORTING.md)
- [美术资产](docs/ASSETS.md)
- [第三方与许可](docs/THIRD-PARTY.md)
- [Drop Hub Release 验证手册](docs/VERIFY_DROP_HUB_RELEASE.md)

## 开源许可与致谢

本项目以 **AGPL-3.0** 协议开源。

- **飞扬娘形象初稿** · **MisakaMikotoOmO** ： [`GitHub`](https://github.com/Mrwaaaang) ， [`Web`](http://misakamikoto.com.cn/) 

- **课表解析与统一认证** ： [Bugaoshan](https://github.com/The-Brotherhood-of-SCU/Bugaoshan)（AGPL-3.0）
- **PDF 去水印思路与引擎**（随「PDF 去扫描水印」插件分发） ：[CSMarkRemover](https://github.com/crabfeather/CSMarkRemover)（MIT）， [PyMuPDF](https://github.com/pymupdf/PyMuPDF)（AGPL-3.0）
