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
│  角色 + 气泡 + 暂存数量角标              │
└──────────────┬─────────────────────────┘
      拖入文件 / 点击角标 / 托盘 / 热键
               ↓
┌─ 侧边抽屉态：透明 / 置顶 / 520×320 ─────┐
│  桌宠 240 + 中转站 280，朝屏幕内侧展开   │
└──────────────┬─────────────────────────┘
               ↓
┌─ 面板窗：常规窗口 ─────────────────────┐
│  [课表] [工具箱] [专注] [设置] [关于]   │
└────────────────────────────────────────┘
```

采用**单窗口三形态**：桌宠 240×320、侧边中转抽屉 520×320、完整面板 1040×740（按屏幕 DPI 工作区自动收敛，左侧紧凑导航栏 132px），三种形态共用同一窗口与同一棵 Provider 树。抽屉态用于文件拖入与暂存，保持透明置顶；面板态为不透明常规窗口。`desktop_multi_window` 已实测不兼容当前运行环境，不列入既定演进计划；若未来确有同时显示需求，需另行验证并记录 ADR。详见 `docs/DECISIONS.md` ADR-013。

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
    academic_calendar.dart   内置校历解析、周日换周、节假日/考试周倒计时模式
    exam_info.dart           教务考表 HTML 解析与考试信息模型
    jwxt_schedule_parser.dart 粘贴导入解析与校验
    scu_online_schedule_service.dart 统一认证、SSO、学期/课表/考表在线读取
    semester_week.dart       根据学期开始日期计算教学周
    course_timetable.dart    校区节次时间表与今日下一节计算
    scheduled_course.dart    课程领域模型
  panel/
    panel_view.dart          面板壳层、紧凑侧栏、全局与 ← / → 切周快捷键
    schedule_tab.dart        课表页、可折叠考表区、登录教务与 JSON 导入
    weekly_timetable_grid.dart Stack 跨行周课表网格与课程详情弹窗
    focus_tab.dart           番茄钟倒计时与今日统计
    settings_tab.dart        外观、人格、校历倒计时模式、窗口设置
    about_tab.dart           应用简介、快捷键与仓库地址
  toolbox/
    toolbox_models.dart      工具分类、命令风险与网络检测结果
    toolbox_service.dart     用户工具目录、搜索与 HTTPS 链接
    network_diag_service.dart 固定目标 TCP 连通性检查
    toolbox_panel.dart       工具分类、排障与桌宠快捷操作界面
    drop_hub_models.dart     暂存项、占用进程、去水印事件模型
    drop_hub_service.dart    拖放事件、暂存持久化、原生能力封装
    drop_hub_view.dart       完整面板中的中转站、急救箱与文本微工具界面
    drop_hub_mini_shelf.dart 桌宠侧边抽屉态：拖入引导、暂存列表、拖出与免拖拽操作
    text_micro_tools.dart    字数统计、JSON/时间戳/URL 文本工具
  pet/
    pet_shell.dart       角色布局、气泡、手势
  fy/                    设计系统（原样）
  mascot/                资产清单、台词、配色
  views/common/          入场弹跳与浮动待机
```

在线课表读取已实现，真实川大账户与校园网环境已由用户手动验证通过。教务接口使用 HTTP 明文；登录前提示风险，访问令牌只保存在内存，密码仅在用户选择后存入 Windows 凭据管理器。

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
| L1 | 桌宠气泡 | 一句话、专注倒计时、下一节提醒、收到文件提示 |
| L2 | 今日卡 | 今日下一节（当前节与剩余节数待实现） |
| L3 | 面板周视图 | 7 天 × 12 节网格；按教学周展示课程，冲突课程分列 |

## 数据流

```
Bugaoshan ──复制 JSON──┐
教务处接口 ──在线拉取──┴→ JwxtScheduleParser → ScheduledCourse[] → 本地 JSON → 界面

拖入文件 → OLE IDropTarget（RegisterDragDrop，DragEnter 即展开抽屉）
        → DropHubChannel（MethodChannel feiyang_pet/drop_hub）
        → DropHubService → 本地暂存路径列表 dropHub.stash.v1
                                      │
                                      └→ csmark worker（NDJSON 进度）→ 输出目录

拖出文件 → DropHubService.startDragOut → DoDragDrop（CF_HDROP，仅 DROPEFFECT_COPY）
```

`WM_DROPFILES` 保留为兼容路径；拖入与拖出全程只复制、不移动源文件。

除用户主动请求教务读取外，桌宠只读本地课表，不向应用自有服务器上报数据。Drop Hub 的文件路径只在本地保存与传递，去水印 worker 在应用进程外运行。
