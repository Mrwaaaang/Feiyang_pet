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
>此项目尚在开发过程中，处于高频迭代期，部分功能尚不完善，因此目前暂不提供release版本。

一只蹲在你桌面角落、偶尔探头催你去上课的飞扬娘。

目标用户为SCU在校学生。平时安安静静当你的桌面搭档，到了点会冒气泡提醒你下一节课，也能顺手接住你从各种窗口拖过来的文件。

## 她能干什么

- **看课表**：支持川大统一认证登录拉取，显示课程详细信息，`←` / `→` 方向键切换显示周。
- **盯校历与考表**：校历自动识别开学日期，课表顶栏的倒计时可在设置里切换 **关闭 / 全部事件 / 考试与假期**。考表平时收起在课表下方，考试周自动展开，考场、座位号、倒计时一目了然。
- **接住你的文件**：把文件往飞扬娘身上拖，侧边抽屉展开接住，随时可以拖到其他App或文件夹中。顺便自带 PDF 去水印（扫描全能王）、文件占用急救（查占用 / 强删）和几个文本小工具。
- **陪你专注**：内置番茄钟（15 / 25 / 50 分钟），计时开始后自动换上酷酷的姿态陪你干活，休息时端起咖啡。
- **不打扰地常驻**：托盘图标、全局热键（`Ctrl+Alt+J` 显隐 / `Ctrl+Alt+O` 专注）、开机自启、前台全屏自动隐身（打游戏看电影不遮挡）。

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
```

> 国内拉依赖慢时，可先设置 `PUB_HOSTED_URL=https://pub.flutter-io.cn` 与 `FLUTTER_STORAGE_BASE_URL=https://storage.flutter-io.cn`。

## 项目结构

```text
lib/
  core/        Win32 窗口形态、点击穿透、全屏检测、托盘、热键、开机自启
  fy/          UI 设计系统与深浅双色主题
  mascot/      角色资产、配色、台词与交互组件
  panel/       面板壳层与各独立 Tab（课表 / 跨行网格 / 专注 / 设置 / 关于）
  pet/         桌宠窗口与场景台词库
  providers/   配置、番茄钟、课表与考表状态管理
  schedule/    课表/考表解析、在线认证拉取、内置校历与节次时刻
  toolbox/     Drop Hub 抽屉、工具目录、网络诊断与文本微工具
assets/        角色 WebP（深浅双版）、字体、托盘图标、校历 JSON、README 头图
docs/          架构、路线图、技术决策与验证手册
tool/          环境引导、角色资产生成与 PDF worker 构建脚本
```

## 隐私与安全说明

- 课表、考表、暂存路径与应用设置均**仅保存在本机**，无自有服务器，不收集遥测。
- 统一认证密码经 HTTPS + SM2 提交，仅在勾选「记住密码」并登录成功后存入 Windows 凭据管理器；Access Token 仅驻留内存。
- 教务处接口本身使用 HTTP 明文，请尽量在校园网或可靠 VPN 下使用；不希望在线登录可随时改用备选 JSON 导入。

## 文档索引

- [路线图](docs/ROADMAP.md)
- [架构说明](docs/ARCHITECTURE.md)
- [技术决策 (ADR)](docs/DECISIONS.md)
- [Bugaoshan 移植清单](docs/PORTING.md)
- [美术资产](docs/ASSETS.md)
- [第三方与许可](docs/THIRD-PARTY.md)

## 开源许可

本项目以 **AGPL-3.0** 协议开源。

其中课表解析、考表解析、校历数据与统一认证相关实现复用自 [Bugaoshan](https://github.com/The-Brotherhood-of-SCU/Bugaoshan)，详见 [THIRD-PARTY.md](docs/THIRD-PARTY.md)。
