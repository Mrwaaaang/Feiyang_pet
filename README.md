# 飞扬娘桌面助手

一只住在桌面上的飞扬娘。独立应用，与云上飞扬（foc_app）和大修系统**没有任何业务接口依赖**，只借用角色形象与设计语言。

目标用户与 FOC 高度重合：四川大学在校学生。

## 是什么

- 桌面上常驻的小角色：专注计时、健康提醒、课表、工具箱
- 没有账号体系（只有按需的教务系统登录）、不联网也能用
- 提醒由角色动作 + 气泡完成，默认不弹系统通知

## 不是什么

- 不是云上飞扬的客户端，不读工单、不读大修数据
- 不是养成游戏：没有饱食度、没有死亡机制、没有签到金币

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

若 `flutter pub get` 在改过 `pubspec.yaml` 的 SDK 约束后仍报语言版本错误，
删掉 `.dart_tool/package_config.json` 重新 `pub get` 即可。

## 目录

```
lib/
  fy/                 飞扬设计系统（从 foc_app 原样复制）
  mascot/             角色资产清单、台词、配色
  views/common/       入场与浮动动效
  providers/          应用配置
  core/               窗口、点击穿透
  pet/                桌宠窗口内容
assets/
  mascot/             角色 webp（深浅双版）
  fonts/              Chakra Petch / IBM Plex Mono
design/               美术源图（PNG，PSD 未入库）
docs/                 路线图、架构、决策、移植清单
tool/                 启动脚本
```

## 文档

- [路线图](docs/ROADMAP.md)
- [架构](docs/ARCHITECTURE.md)
- [技术决策](docs/DECISIONS.md)
- [Bugaoshan 移植清单](docs/PORTING.md)
- [美术资产](docs/ASSETS.md)
- [第三方与许可](docs/THIRD-PARTY.md)

## 许可

AGPL-3.0。项目复用了 [Bugaoshan](https://github.com/The-Brotherhood-of-SCU/Bugaoshan) 的课表解析与认证代码，按其许可要求以 AGPL-3.0 开源，详见 [THIRD-PARTY](docs/THIRD-PARTY.md)。
