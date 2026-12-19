# 飞扬娘桌面助手

一只住在桌面上的飞扬娘。独立应用，与云上飞扬（foc_app）和大修系统**没有任何业务接口依赖**，只借用角色形象与设计语言。

目标用户与 FOC 高度重合：四川大学在校学生。

## 是什么

- 桌面上常驻的小角色：专注计时、健康提醒、课表、工具箱
- 右键菜单或托盘可展开成面板：倒计时、今日统计、外观设置
- 全局热键、托盘、开机自启、全屏自动让位
- 没有账号体系（只有按需的教务系统登录）、不联网也能用
- 提醒由角色动作 + 气泡完成，默认不弹系统通知

## 不是什么

- 不是云上飞扬的客户端，不读工单、不读大修数据
- 不是养成游戏：没有饱食度、没有死亡机制、没有签到金币

## 当前进度

已完成基本桌宠（姿态、气泡、右键菜单、位置记忆）、专注番茄钟、常驻化（托盘 / 热键 / 自启 /
全屏勿扰），以及单窗口三形态界面：桌宠 240×320、侧边中转抽屉 520×320、完整面板 760×620。
课表支持 JSON 校验/预览、本地保存、自动/手动教学周与 7×12 周网格；在线导入已由用户在真实账号
与校园网验证通过。工具箱包含 Drop Hub（跨应用拖放中转、OLE 拖入即时展开、强制复制语义、
PDF 去水印、文件占用急救、文本微工具），release 版已由用户实机验证、功能全部正常。
校区节次时刻仍待实机核对。教务接口使用 HTTP 明文，应用在登录前提示风险，同时保留 JSON 导入。
详见[路线图](docs/ROADMAP.md)。

## 快速开始

前提：

- Flutter 3.50+（本项目在 3.50.3 / Dart 3.14.3 验证）
- Visual Studio 2022 生成工具，含「使用 C++ 的桌面开发」工作负载
- Windows SDK 10.0.26100（或 10.0.22621）
- Windows 已开启「开发人员模式」（插件需要创建符号链接）

```powershell
# 1. 生成 Windows 平台目录（首次执行一次）
powershell -ExecutionPolicy Bypass -File tool\bootstrap.ps1

# 2. 运行
flutter run -d windows
```

检查与打包：

```powershell
flutter analyze                    # 以没有 error 为准
flutter test                       # 单元测试
flutter build windows --debug      # 产物：build\windows\x64\runner\Debug\feiyang_pet.exe
flutter build windows --release

# 生成 PDF 去水印 worker（发布时把 build\worker_dist\csmark_remover 复制到应用目录 tools\）
powershell -ExecutionPolicy Bypass -File tool\csmark_remover\build_worker.ps1
```

若 `flutter pub get` 在改过 `pubspec.yaml` 的 SDK 约束后仍报语言版本错误，
删掉 `.dart_tool/package_config.json` 重新 `pub get` 即可。

国内网络拉依赖慢时，先设置 `PUB_HOSTED_URL=https://pub.flutter-io.cn` 与
`FLUTTER_STORAGE_BASE_URL=https://storage.flutter-io.cn`。

## 目录

```
lib/
  main.dart            读配置 → 建桌宠窗 → 挂 Provider
  app.dart             MaterialApp + fy 主题
  fy/                  飞扬设计系统（从 foc_app 原样复制）
  mascot/              角色资产清单、配色、台词、交互组件
  providers/           配置、番茄钟、课表状态
  schedule/            课表解析、在线导入与课程模型
  core/                窗口、点击穿透、全屏检测、托盘、热键、开机自启
  pet/                 桌宠窗与桌宠语境台词库
  panel/               面板形态（专注 / 课表 / 工具箱 / 设置 / 关于）
  toolbox/             工具目录、网络诊断、Drop Hub 抽屉态与文本微工具
  views/common/        入场与浮动动效
windows/runner/        Win32 宿主与 drop_hub_channel（拖放/强删桥）
assets/                角色 webp（深浅双版）、字体、托盘图标
design/                美术源图（PSD 未入库）
docs/                  路线图、架构、决策、移植清单、资产、第三方
tool/                  启动脚本与角色资产生成脚本
```

## 文档

- [AGENTS.md](AGENTS.md) —— 给 AI 代理的开发约定与踩坑清单
- [路线图](docs/ROADMAP.md)
- [架构](docs/ARCHITECTURE.md)
- [技术决策](docs/DECISIONS.md)
- [Bugaoshan 移植清单](docs/PORTING.md)
- [美术资产](docs/ASSETS.md)
- [第三方与许可](docs/THIRD-PARTY.md)

## 许可

AGPL-3.0。项目复用了 [Bugaoshan](https://github.com/The-Brotherhood-of-SCU/Bugaoshan) 的课表解析与认证代码，按其许可要求以 AGPL-3.0 开源，详见 [THIRD-PARTY](docs/THIRD-PARTY.md)。
