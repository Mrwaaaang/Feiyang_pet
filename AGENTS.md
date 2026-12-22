# AGENTS.md

给在这个仓库里工作的 AI 编码代理的项目约定。人类开发者也可以直接看。

## 项目是什么

「飞扬娘桌面助手」：Windows 桌面上的常驻小角色。独立应用，与云上飞扬（foc_app）、
大修系统**没有任何业务接口依赖**，只借用角色形象与 fy 设计语言。目标用户与 FOC 重合
（四川大学学生），后续会挂课表与工具箱。

技术栈：Flutter 桌面（Windows 首发）。复用三份现成代码：`foc_app/lib/fy`（设计系统）、
`foc_app/lib/mascot`（角色组件）、Bugaoshan（课表解析与认证，AGPL-3.0）。

## 环境

- Flutter 3.50+ / Dart 3.14（本机 SDK 在 `D:\flutter`，特意没装 C 盘；换设备以 PATH 里的为准）
- Visual Studio 2022 生成工具（MSVC v143）+ Windows SDK 10.0.26100
- Windows 已开启「开发人员模式」（插件创建符号链接需要）
- 国内网络慢时先设镜像再 `pub get`：
  `PUB_HOSTED_URL=https://pub.flutter-io.cn`、`FLUTTER_STORAGE_BASE_URL=https://storage.flutter-io.cn`
- 本机 shell 是 Windows PowerShell 5：**不支持 `&&` / `||`**，串行用 `;`，判断用
  `if ($LASTEXITCODE -eq 0) { ... }`

## 常用命令

| 目的 | 命令 |
|---|---|
| 拉依赖 | `D:\flutter\bin\flutter.bat pub get` |
| 静态检查 | `D:\flutter\bin\flutter.bat analyze` |
| 单元测试 | `D:\flutter\bin\flutter.bat test` |
| 调试构建 | `D:\flutter\bin\flutter.bat build windows --debug` |
| 运行产物 | `build\windows\x64\runner\Debug\feiyang_pet.exe` |
| 热重载调试 | `D:\flutter\bin\flutter.bat run -d windows` |
| 重新生成角色资产 | `python tool\gen_mascot.py`（`--check` 只校验不写盘） |
| 构建去水印插件包（x64 校验内建） | `powershell -ExecutionPolicy Bypass -File plugins\csmark_remover\build_plugin.ps1` |
| 发布打包（绿色包 + 插件包 + 安装包 + `SHA256SUMS.txt`） | `powershell -ExecutionPolicy Bypass -File tool\package_release.ps1`（`-SkipInstaller` 只出绿色包与插件包，`-SkipPlugins` 不出插件包） |
| 只重编安装包 | `powershell -ExecutionPolicy Bypass -File tool\build_installer.ps1`（需已暂存的绿色包与 Inno Setup 6） |
| 首次生成 `windows/` 平台目录 | `powershell -ExecutionPolicy Bypass -File tool\bootstrap.ps1` |

`flutter analyze` 允许存在历史 info（`material.dart` 弃用提示等），**以没有 error 为准**。

## 代码地图

```
lib/
  main.dart            读配置 → 建桌宠窗 → 挂 Provider
  app.dart             MaterialApp + fy 主题 + 全局事件
  fy/                  飞扬设计系统（从 foc_app 原样复制，只接受同步回上游的小修复）
  mascot/              角色资产清单、配色、台词、交互组件
  providers/
    config_provider.dart    外观 / 台词风格 / 姿态 / 缩放 / 窗口位置 / 11 项互动与提醒开关
    focus_provider.dart     番茄钟纯状态机（idle → focus → rest）
    schedule_provider.dart  本地课表、教学周与下一节课计算
  schedule/                 校历、考表 HTML 解析、教务认证与课表解析、节次时间表
  toolbox/                  Drop Hub 抽屉/视图、工具目录、网络诊断、文本微工具、插件管理页
  plugins/                  本地插件层：plugin_spec.dart（清单解析）、plugin_runner.dart（请求文件/进程/NDJSON）、
                            plugin_registry.dart（扫描发现、启停持久化、动作匹配与运行编排）
  core/                     系统集成层，UI 不直接调 win32
    window_service.dart     窗口尺寸、置顶、透明、显隐、桌宠 ↔ 抽屉 ↔ 面板三形态切换
    click_through.dart      点击穿透（按 PID 找窗口）
    fullscreen_watcher.dart 前台全屏检测
    tray_service.dart       托盘图标与菜单
    hotkey_service.dart     全局热键
    autostart_service.dart  开机自启（写 HKCU Run）
    app_logger.dart         全局异常日志（crash.log）
  pet/
    pet_shell.dart          桌宠外壳：系统事件转发、手势、8 行右键菜单、气泡与三形态切换
    pet_lines.dart          基础台词池（冷面 / 元气各 65 句，10 个场景）
    director/               导演核心：黑板事实、规则引擎、18 条内置规则、分拍播放器与 4 层状态栈
    renderer/               可插拔渲染后端：PetAvatarRenderer 抽象与 SpriteAvatarRenderer 实现
  panel/                    面板壳层：6 个内置 Tab（课表 / 工具箱 / 专注 / 设置 / 互动说明 / 关于）+ 仅在启用 chat 插件时动态出现的「对话」Tab（chat_tab）
  views/common/        入场与浮动动效
assets/                角色 webp（深浅双版）、字体、托盘 ico、校历 JSON、README 头图
design/                美术源图（PSD 不入库）
docs/                  路线图、架构、决策、插件协议与插件开发指南、移植清单、资产、第三方、验证手册
plugins/               插件源码与构建脚本（如 csmark_remover/：去水印 worker + plugin.json + 打包脚本）；
                       基础发布包不含任何插件，插件 zip 单独产出发布
tool/                  bootstrap.ps1、gen_mascot.py、gen_icon.py、copy_vc_runtime.ps1、发布/安装包脚本、
                       installer/（Inno Setup 脚本、中文语言文件与许可协议）、scu_schedule_export.js（教务 JSON 导出脚本）
website/               官网介绍页：静态单文件 HTML（与云上飞扬官网同一设计语言），整目录可直接部署；界面截图只用虚构示例数据
```

## 架构要点

- **单窗口三形态**：同一个无边框窗口，桌宠态 `240×320`（透明、置顶、不进任务栏）、
  侧边中转抽屉态 `520×320`（桌宠 `240` + 中转站 `280`，透明、置顶、朝屏幕内侧展开）、
  完整面板态 `1040×740`（不透明、取消置顶、进任务栏、居中，按屏幕工作区收敛）。切换逻辑在
  `WindowService.enterPanel / enterDropShelf / restorePet`，界面分支在 `PetShell.build` 的
  `_panelMode` 与 `_shelfMode`。
- **桌宠触发架构（壳脑分离）**：`PetShell` 不再直接拼装台词或维护姿态覆盖逻辑，而是向
  `PetDirector` 同步黑板状态 `PetWorldState` 并派发 `PetEvent`。规则表在
  `lib/pet/director/pet_catalog.dart`（按特异性评分、频次策略与优先级仲裁，支持多拍演出），
  最终通过 4 层状态栈（`Reaction > Activity > Ambient > Base`）合成语义快照 `PetAvatarState`
  交给 `PetAvatarRenderer`（默认 `SpriteAvatarRenderer`，预留 Live2D 替换边界）。完整规则表与
  边界见 `docs/ARCHITECTURE.md`「桌宠触发逻辑与演出架构」。
- **状态共享**：桌宠、抽屉和面板在同一棵 Provider 树下，直接 `context.watch`，不需要跨窗口同步。
- **纯状态机**：`FocusProvider` 只算时间与事件，不碰 UI；用 `consumeEvent()` 让桌宠交由 `PetDirector` 演出。
- **数据本地化**：配置在 `%APPDATA%\feiyang\Feiyang Pet\shared_preferences.json`（键带 `flutter.` 前缀，
  含 11 项 `pet.*Enabled` 行为开关、`oncePerDay` 规则触发记忆键前缀 `pet.ruleDate.`、`plugin.disabled.*` 插件停用键、`update.*` 更新检查键与 `chat.systemPrompt` / `chat.history` 对话人设与本地历史）；课表与暂存路径存本地 JSON。除教务登录与检查更新外不联网（检查请求只含版本号，不含个人信息，见 ADR-021），不上报任何数据。
- **本地插件（壳外工具）**：去水印等非核心重体积功能是进程外插件，目录约定与运行契约见
  `docs/PLUGIN_PROTOCOL.md`（取舍见 ADR-018），插件开发上手、示例与联调见 `docs/PLUGIN_DEV_GUIDE.md`。
  协议已定义可选 `capabilities` 字段：进程能力 `chat`（对话后端）/`events`（事件钩子）与内容能力
  `skin`（皮肤立绘包），以及 `actions[].accepts` 留空的无输入动作；契约见协议对应章节与
  `docs/PLUGIN_DEV_GUIDE.md`（ADR-019/020）。**宿主已实现 `capabilities` 解析、纯内容清单加载、
  `chat` 常驻服务管理/对话界面（`lib/plugins/chat_service.dart`、`lib/panel/chat_tab.dart`：仅启用 chat 插件时通过
  `PluginService.hasEnabledCapability` 动态显示「对话」Tab，首次打开才懒启动插件进程，对话历史本地持久化）与
  无输入动作；`events` 服务管理/事件推送与 `skin` 渲染仍待实现**。插件装在
  `%APPDATA%\feiyang\Feiyang Pet\plugins`，
  基础包与安装包**不内置任何插件**；`lib/toolbox/drop_hub_service.dart` 不再持有任何 worker 逻辑，
  插件进程统一由 `PluginService` 管理并在退出时取消。新增插件放 `plugins/<id>/`，worker 若是
  PyInstaller 产物必须过 x64 PE 校验（`build_worker.ps1` 内建，ARM64 机器要显式用 x64 Python）；
  扩一种新插件类型/能力前先改 `docs/PLUGIN_PROTOCOL.md` 再动宿主代码。

## 硬约定（改代码前先读）

1. **不要重新引入 `desktop_multi_window`**。阶段 4 实测：第二窗口能创建但 Flutter 视图
   不绘制，随后进程 `0xC0000005` 崩溃。要「面板常驻 + 桌宠同时可见」请另想办法并先写 ADR。
2. **坐标空间**：`window_manager.setPosition/getPosition` 是逻辑像素，DPI 感知进程里
   `GetSystemMetrics` 是物理像素。150% 缩放下差 1.5 倍，混用会把窗口推到屏幕外。
   折算规则见 `WindowService._place`（`GetDpiForSystem() / 96`）。
3. **找窗口按 PID 枚举**，不要 `FindWindow('FLUTTER_RUNNER_WIN32_WINDOW')`——所有 Flutter
   应用类名相同，实测会抓到机器上的 FlClash。
4. **热键注册是静默失败**：`hotkey_manager` 忽略 `RegisterHotKey` 返回值。换键位必须实机
   按一次验证，不能只看代码。
5. **右键菜单最多 8 行**（每行 36 高）：菜单画在 240×320 的窗口里，超了会被裁掉。当前 8 行为
   `换姿态`（子菜单；由 `PetPoseOverride` 统一决定锁定与原因提示，如专注/休息/深夜犯困/拖入/打盹；子菜单勾选标 `默认`）、`换台词`（子菜单）、`开始专注/暂停/继续`、`专注时长/结束本轮`、
   `打开中转站`、`打开面板`、`隐藏到托盘`、`退出`。
6. **位置保存要同时判断 `_panelMode` 与 `_shelfMode`**：面板、抽屉和桌宠是同一个窗口，非纯桌宠态的移动事件不能写成桌宠坐标；
   切面板或展开抽屉前先 `_savePosition()`。
7. **仅桌宠态透明**：不要给桌宠铺底色、方格或大面积不透明容器；`WindowService.transparencyKeyColor`
   是 Win32 色键透明所需的唯一例外，fy 的 40px 方格底纹只属于面板。桌宠态使用
   `WS_EX_LAYERED`、`SetLayeredWindowAttributes(LWA_COLORKEY)` 与 DWM 全客户区扩展；
   面板态必须关闭分层样式并重置 DWM margins，避免大窗口继续承担透明合成开销，收回桌宠时再恢复。
   不要用 `window_manager.setBackgroundColor`。点击穿透恢复交互时只清除 `WS_EX_TRANSPARENT`，
   必须保留桌宠态的 `WS_EX_LAYERED`。
8. **角色资产由脚本生成**：`design/png/chibi|normal` → `tool/gen_mascot.py` → `assets/mascot/`
   + `lib/mascot/mascot_assets.dart`。不要手改生成物；新差分先放源图再跑脚本。
9. **文案范围**：日常闲聊台词写桌宠语境（问候、专注、摸鱼、被拖动），不要出现工单、值班等运维业务；
   `PetLines` 每种人格每个场景保留充足语料，新增或调整规则优先修改 `lib/pet/director/pet_catalog.dart`，并同步更新
   `docs/ARCHITECTURE.md`、`lib/panel/pet_guide_tab.dart`、`README.md` 与 `test/pet_director_test.dart`。
10. **依赖克制**：新增依赖前先确认现有插件做不到，并在 `docs/DECISIONS.md` 记一笔。
11. **UI 与弹窗规范**：面板内确认框与详情弹层统一使用 `showFyConfirm` 或与之一致的垂直通电裁切弹层（左侧 3px 强调色条），不使用原生 `AlertDialog`；大卡片默认不开启 `cut: true` 切角。
12. **安装版的卸载清单在 `tool/installer/feiyang_pet.iss`**：应用新增任何运行期落盘或注册表写入位置，都必须同步补上卸载清理并实机验证；清理按安装目录或完整路径精确匹配，不要用通配符清空 `{app}`，也不要按进程名结束进程。

## 完成标准

- `flutter analyze` 无 error；`flutter test` 通过。
- 窗口 / 托盘 / 热键 / 透明这类系统集成改动，**必须实机构建并截图或看日志验证**，
  纯代码推断不算完成。
- 阶段完成时更新 `docs/ROADMAP.md`（把状态改为已完成并写验证证据）；
  做技术取舍时补 `docs/DECISIONS.md` 的 ADR。
- 提交信息按正规开源项目写法（Conventional Commits）：用中文写一句话主题，前缀 `feat:` / `fix:` / `docs:` / `chore:` / `refactor:` / `test:` 等，需要时用正文分点补充。**不使用「阶段 X」这类说法**，按改动本身描述。

## 不要做

- 不要顺手重构 `lib/fy`；它原样复用于 foc_app，改样式请在调用处覆盖。目前已同步的小修复仅限：`FyPanel` 切角改为 `bottomRight: Fy.cutLarge`、`FyButton` / `FyPressRow` 禁用后释放悬停/按下高亮（PR #1）、`fy_theme_reveal.dart` 的 `late` 变量声明顺序；再改之前先确认上游是否也该有同样修复。
- 不要把临时脚本、截图、日志留在仓库里（`build/` 与 `*.log` 已被忽略，但仍别提交）。
- 不要新增说明性 `.md` 文档，除非用户明确要求。
- 除 `lib/pet/director/` 与 `lib/pet/renderer/` 已明确预留的屏幕感知与 Live2D 边界外，不要为了「将来可能需要」额外加抽象层、配置项或兼容分支。
