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

阶段 0–4 已完成：环境验证、基本桌宠、专注闭环、常驻化（托盘 / 热键 / 自启 / 全屏勿扰）、
单窗口双形态面板。阶段 5 课表粘贴导入包含 JSON 校验/预览、本地保存与手动教学周周视图；
阶段 6 在线导入已实现统一认证和课表拉取，但真实川大账户与校园网环境尚待手动验证。
自动推算教学周和下一节提醒仍待完成。教务接口使用 HTTP 明文，应用在登录前提示风险，同时保留 JSON 导入。详见[路线图](docs/ROADMAP.md)。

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
  providers/           配置与番茄钟状态机
  schedule/            课表解析、在线导入与课程模型
  core/                窗口、点击穿透、全屏检测、托盘、热键、开机自启
  pet/                 桌宠窗与桌宠语境台词库
  panel/               面板形态（专注 / 设置 / 关于）
  views/common/        入场与浮动动效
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
