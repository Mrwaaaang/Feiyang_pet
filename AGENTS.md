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
| 首次生成 `windows/` 平台目录 | `powershell -ExecutionPolicy Bypass -File tool\bootstrap.ps1` |

`flutter analyze` 允许存在历史 info（`material.dart` 弃用提示等），**以没有 error 为准**。

## 代码地图

```
lib/
  main.dart            读配置 → 建桌宠窗 → 挂 Provider
  app.dart             MaterialApp + fy 主题 + 全局事件
  fy/                  飞扬设计系统（从 foc_app 原样复制，尽量不改）
  mascot/              角色资产清单、配色、台词、交互组件
  providers/
    config_provider.dart  外观 / 台词风格 / 姿态 / 缩放 / 窗口位置
    focus_provider.dart   番茄钟纯状态机（idle → focus → rest）
  core/                系统集成层，UI 不直接调 win32
    window_service.dart    窗口尺寸、置顶、透明、显隐、桌宠 ↔ 面板切换
    click_through.dart     点击穿透（按 PID 找窗口）
    fullscreen_watcher.dart 前台全屏检测
    tray_service.dart      托盘图标与菜单
    hotkey_service.dart    全局热键
    autostart_service.dart 开机自启（写 HKCU Run）
  pet/
    pet_shell.dart     桌宠窗：角色、气泡、手势、右键菜单、托盘/热键接入
    pet_lines.dart     桌宠语境台词库（冷面 / 元气各 61 句，9 个场景）
  panel/
    panel_view.dart    面板形态：专注 / 设置 / 关于
  views/common/        入场与浮动动效
assets/                角色 webp（深浅双版）、字体、托盘 ico
design/                美术源图（PSD 不入库）
docs/                  路线图、架构、决策、移植清单、资产、第三方
tool/                  bootstrap.ps1、gen_mascot.py
```

## 架构要点

- **单窗口双形态**：同一个无边框窗口，桌宠态 240×320（透明、置顶、不进任务栏），
  面板态 760×620（不透明、取消置顶、进任务栏、居中）。切换逻辑在
  `WindowService.enterPanel / restorePet`，界面分支在 `PetShell.build` 的 `_panelMode`。
- **状态共享**：桌宠和面板在同一棵 Provider 树下，直接 `context.watch`，不需要跨窗口同步。
- **纯状态机**：`FocusProvider` 只算时间与事件，不碰 UI；用 `consumeEvent()` 让桌宠决定说什么话。
- **数据本地化**：配置在 `%APPDATA%\feiyang\Feiyang Pet\shared_preferences.json`（键带 `flutter.` 前缀）；
  课表阶段会存本地 JSON。除教务登录外不联网，不上报任何数据。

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
5. **右键菜单最多 8 行**（每行 36 高）：菜单画在 240×320 的窗口里，超了会被裁掉。
6. **位置保存要判断 `_panelMode`**：面板和桌宠是同一个窗口，面板的移动事件不能写成桌宠坐标；
   切面板前先 `_savePosition()`。
7. **仅桌宠态透明**：不要给桌宠铺底色、方格或大面积不透明容器；`WindowService.transparencyKeyColor`
   是 Win32 色键透明所需的唯一例外，fy 的 40px 方格底纹只属于面板。桌宠态使用
   `WS_EX_LAYERED`、`SetLayeredWindowAttributes(LWA_COLORKEY)` 与 DWM 全客户区扩展；
   面板态必须关闭分层样式并重置 DWM margins，避免大窗口继续承担透明合成开销，收回桌宠时再恢复。
   不要用 `window_manager.setBackgroundColor`。点击穿透恢复交互时只清除 `WS_EX_TRANSPARENT`，
   必须保留桌宠态的 `WS_EX_LAYERED`。
8. **角色资产由脚本生成**：`design/png/chibi|normal` → `tool/gen_mascot.py` → `assets/mascot/`
   + `lib/mascot/mascot_assets.dart`。不要手改生成物；新差分先放源图再跑脚本。
9. **文案范围**：台词写桌宠语境（问候、专注、摸鱼、被拖动），不要出现工单、值班、校园业务；
   每种人格每个场景至少 20 句。
10. **依赖克制**：新增依赖前先确认现有插件做不到，并在 `docs/DECISIONS.md` 记一笔。

## 完成标准

- `flutter analyze` 无 error；`flutter test` 通过。
- 窗口 / 托盘 / 热键 / 透明这类系统集成改动，**必须实机构建并截图或看日志验证**，
  纯代码推断不算完成。
- 阶段完成时更新 `docs/ROADMAP.md`（把状态改为已完成并写验证证据）；
  做技术取舍时补 `docs/DECISIONS.md` 的 ADR。
- 提交信息按正规开源项目写法（Conventional Commits）：用中文写一句话主题，前缀 `feat:` / `fix:` / `docs:` / `chore:` / `refactor:` / `test:` 等，需要时用正文分点补充。**不使用「阶段 X」这类说法**，按改动本身描述。

## 不要做

- 不要顺手重构 `lib/fy`；它原样复用于 foc_app，改样式请在调用处覆盖。
- 不要把临时脚本、截图、日志留在仓库里（`build/` 与 `*.log` 已被忽略，但仍别提交）。
- 不要新增说明性 `.md` 文档，除非用户明确要求。
- 不要为了「将来可能需要」加抽象层、配置项或兼容分支。
