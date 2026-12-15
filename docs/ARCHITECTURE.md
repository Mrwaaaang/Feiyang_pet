# 架构

## 技术选型

Flutter 桌面（Windows 首发）。选它的原因不是跨平台，而是三份现成代码都能复用：

| 复用对象 | 来源 |
|---|---|
| fy 设计系统 | `foc_app/lib/fy` |
| 角色组件与台词 | `foc_app/lib/mascot` |
| 课表解析与认证 | Bugaoshan（AGPL-3.0） |

## 窗口模型

```
┌─ 桌宠窗：无边框 / 透明 / 置顶 / 可穿透 ─┐
│  角色 + 气泡                            │
└──────────────┬─────────────────────────┘
      点击 / 托盘 / 热键
               ↓
┌─ 面板窗：常规窗口 ─────────────────────┐
│  [专注] [课表] [工具箱] [设置]          │
└────────────────────────────────────────┘
```

采用**单窗口双形态**：小尺寸为桌宠，大尺寸为面板。`desktop_multi_window` 已实测不兼容当前运行环境，不列入既定演进计划；若未来确有同时显示需求，需另行验证并记录 ADR。

## 模块

```
lib/
  main.dart              初始化窗口后启动
  app.dart               Provider + MaterialApp + fy 主题
  core/
    window_service.dart  窗口尺寸、置顶、透明、拖拽、显隐
    click_through.dart   Windows 点击穿透（win32）
  providers/
    config_provider.dart 主题、台词风格、显示开关、持久化
    focus_provider.dart  番茄钟状态机与统计
    schedule_provider.dart 本地课表与教学周
  schedule/
    jwxt_schedule_parser.dart 粘贴导入解析与校验
    scu_online_schedule_service.dart 统一认证、SSO、学期与课表在线读取
    scheduled_course.dart 课程领域模型
  pet/
    pet_shell.dart       角色布局、气泡、手势
  fy/                    设计系统（原样）
  mascot/                资产清单、台词、配色
  views/common/          入场弹跳与浮动待机
```

后续阶段新增：

```
  toolbox/                本地工具箱
```

在线课表读取已实现，但真实川大账户与校园网环境仍待手动验证。教务接口使用 HTTP 明文；登录前提示风险，访问令牌只保存在内存，密码仅在用户选择后存入 Windows 凭据管理器。

## 角色状态机

| 状态 | 触发 | 姿态 |
|---|---|---|
| idle | 无会话 | stand |
| focus | 计时中 | smile |
| break | 休息中 | lively |
| done | 本轮完成 | thumbsup |
| late | 23:00 后 | coffee（待导入） |
| poked | 被点击 | angry / wink（待导入） |

状态由计时器与课表驱动，不使用随机数。动效遵循 fy：`snap` / `mech` / `ease`，减弱动态时归零。

## 信息三层

| 层 | 位置 | 内容 |
|---|---|---|
| L1 | 桌宠气泡 | 一句话 + 真实倒计时 |
| L2 | 今日卡 | 当前节、下一节、剩余节数 |
| L3 | 面板周视图 | 7 列 × 12 节网格 |

## 数据流

```
Bugaoshan ──复制 JSON──┐
教务处接口 ──在线拉取──┴→ JwxtScheduleParser → ScheduledCourse[] → 本地 JSON → 界面
```

除用户主动请求教务读取外，桌宠只读本地课表，不向应用自有服务器上报数据。
