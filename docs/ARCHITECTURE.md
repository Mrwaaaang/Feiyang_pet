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
    settings_tab.dart        外观、人格、11 项互动与提醒开关、校历倒计时模式、窗口设置
    pet_guide_tab.dart       面向用户的互动与姿态说明页（实时状态、10 姿态图鉴、触发条件与 FAQ）
    about_tab.dart           应用简介、快捷键与仓库地址
  toolbox/
    toolbox_models.dart      工具分类、命令风险与网络检测结果
    toolbox_service.dart     用户工具目录、搜索与 HTTPS 链接
    tubatu_catalog.dart      图吧工具箱 2026.08 精选工具索引（只含分类、说明与来源链接）
    network_diag_service.dart 固定目标 TCP 连通性检查
    toolbox_panel.dart       工具分类、排障与桌宠快捷操作界面
    drop_hub_models.dart     暂存项、占用进程、去水印事件模型
    drop_hub_service.dart    拖放事件、暂存持久化、原生能力封装
    drop_hub_view.dart       完整面板中的中转站、急救箱与文本微工具界面
    drop_hub_mini_shelf.dart 桌宠侧边抽屉态：拖入引导、暂存列表、拖出与免拖拽操作
    text_micro_tools.dart    字数统计、JSON/时间戳/URL 文本工具
  update/
    update_models.dart       更新清单、产物校验、DLC 目录模型与服务器地址规范化
    update_signature.dart    Ed25519 验签封装与内置公钥
    update_service.dart      检查/下载/校验/解压、DLC 安装卸载与重启助手调度
    update_center.dart       跨 Tab 的更新与资源包状态（ChangeNotifier）
    apply_update_script.dart 重启时备份、替换、回滚并重新启动的 PowerShell 助手
    software_update_section.dart 「关于 → 软件更新」界面
  chat/
    chat_service.dart        多运行时（x64/ARM64 × Vulkan/CPU）选择、Vulkan 设备探测/回退、进程管理与多模态请求
    chat_center.dart         聊天模型选择/加载/停止、对话历史、自定义性格 System Prompt 拼接
    chat_tab.dart            「聊天」Tab：模型 DLC 卡片、消息气泡、图片选择与自定义性格弹窗
  pet/
    pet_shell.dart       桌宠外壳：系统事件转发、手势、8 行右键菜单、气泡与三形态切换
    pet_lines.dart       基础台词池（冷面 / 元气各 65 句，10 个场景）
    director/
      pet_facts.dart       标准事件枚举、触碰部位、时段划分与黑板快照 PetWorldState
      pet_performance.dart 语义表情/动作、优先级、触发频次策略与分拍演出模型
      pet_rule.dart        声明式规则与特异性匹配评分
      pet_catalog.dart     内置 18 条响应规则（复用 PetLines 并补充语义映射）
      pet_director.dart    导演状态机：归一化、匹配仲裁、冷却/记忆落盘、分拍播放与 4 层状态栈
    renderer/
      pet_avatar_renderer.dart  与后端解耦的 PetAvatarState 与抽象渲染器接口
      sprite_avatar_renderer.dart WebP 姿态投影、部位判定与呼吸/微动效渲染器
  fy/                    设计系统（原样）
  mascot/                资产清单、台词、配色
  views/common/          入场弹跳与浮动待机
```

在线课表读取已实现，真实川大账户与校园网环境已由用户手动验证通过。教务接口使用 HTTP 明文；登录前提示风险，访问令牌只保存在内存，密码仅在用户选择后存入 Windows 凭据管理器。

## 桌宠触发逻辑与演出架构

桌宠交互采用「壳脑分离、语义解耦」三段式管线：外壳只负责采集系统信号与绘制气泡，导演层统一负责匹配规则、仲裁优先级与合成语义状态，渲染层只消费与后端无关的 `PetAvatarState`。

```text
系统事件 / 用户手势（PetShell）
  → 黑板快照 PetWorldState + 标准事件 PetEvent
  → 导演引擎 PetDirector（连戳归一化 → 条件过滤 → 频次/冷却 → 特异性匹配 → 加权抽取 → 优先级仲裁 → 分拍播放）
  → 4 层状态栈合成 PetAvatarState（Reaction > Activity > Ambient > Base）
  → 渲染后端 PetAvatarRenderer（当前为 SpriteAvatarRenderer，预留 Live2D 接入位）
```

### 1. 黑板状态与时段划分

`PetWorldState` 保存当前世界事实：

- **已接入字段**：`now`（衍生 `timeSlot` 与 `YYYY-MM-DD` `dateKey`）、`tone`（`cold` / `lively` / `mixed` / `silent`）、`basePose`（用户手选常驻姿态）、`focusPhase`（`idle` / `focus` / `rest`）、`focusRunning`（区分运行中与暂停态提示）、`isDraggingFileOver`、`isExamWeek`、`holidayKey`、`holidayGreeting`、`sessionMinutes`（未接键鼠传感器前兜底过滤久坐闲聊），以及 11 项持久化行为开关（`silentCourseReminderEnabled` 默认 `false`，其余默认 `true`）：
  `bootGreetingEnabled`、`courseReminderEnabled`、`silentCourseReminderEnabled`、`focusPoseOverrideEnabled`、`lateNightSleepyEnabled`、`hitZoneReactionsEnabled`、`rapidTapAngryEnabled`、`dragReactionEnabled`、`animationsEnabled`、`floatingEnabled`、`doubleTapPanelEnabled`。
- **预留字段（暂无传感器写入）**：`idleMinutes`、`continuousActiveMinutes`（用于后续键鼠空闲打盹与久坐提醒；`resolveAvatarState()` 已消费 `idleMinutes >= 10`，`effectiveActiveMinutes` 取 `continuousActiveMinutes` 与 `sessionMinutes` 较大值）。

`PetTimeSlot` 按小时划分：`05:00–10:59` `morning`、`11:00–13:59` `noon`、`14:00–17:59` `afternoon`、`18:00–22:59` `evening`、`23:00–04:59` `lateNight`。

### 2. 外部事件采集与派发入口（`PetShell`）

| 来源 | 触发时机 | 派发事件 / 动作 |
| :--- | :--- | :--- |
| 启动首帧 / 跨日 | `_syncCalendarForDate()` 读取内置校历全部学期 `eventsOn(now)`，写入 `isExamWeek` / `holidayKey` / `holidayGreeting`（始终生成问候并在切换 `tone` 时刷新）；启动首帧额外派发 | `appBoot` |
| 单击角色 | `onTapUp` 经 `PetTapArbiter`（`300ms` 窗口）仲裁：无后续点击后调用 `avatarRenderer.hitTest()` 派发 | `tap`（含 `hitZone`） |
| 连续点击 | 快速连击（间隔 `≤ 300ms`）由 `PetTapArbiter` 在第 3 下及后续直接派发并抑制双击开面板；慢速 3 连击（`3s` 窗口内）由 `PetDirector._previewNormalizedEvent()` 预判升级，仅在演出实际启动时提交滑窗（触发 `rapidTap` 后清空） | `rapidTap`（含 `tapStreak`） |
| 拖动窗口 | `onPanStart` 先取消待定点击仲裁；抽屉态下阻止桌宠侧拖动并提示先收起抽屉，否则调用 `windowManager.startDragging()` | `dragStart` |
| 双击角色 | `PetTapArbiter` 识别间隔 `≤ 300ms` 的 2 次点击；开启 `rapidTapAngryEnabled` 且非静音时再等 `300ms` 确认无第 3 次点击 | 打开完整面板（不走导演层） |
| 右键 / 长按 | `onSecondaryTap` / `onLongPress` 先调用 `_director.refreshClock()`，再弹出菜单 | 打开 8 行菜单（姿态/台词直选子菜单、专注控制、中转站、面板、隐藏到托盘、退出） |
| 文件拖入悬停 | `DropHubService.isDraggingOver` 由 `false` 变 `true` 且不在面板态 | 更新黑板 + `fileDragEnter`（带 `count`）+ 自动展开侧边抽屉 |
| 文件拖入离开 | 悬停结束且 `_shelfAutoOpened && stash.isEmpty` | 延迟 `300ms` 自动收起抽屉 |
| 文件暂存完成 | `DropHubService.dropSignal` 变化且不在面板态 | `fileDropped`（带 `count`）+ 固定打开侧边抽屉 |
| 番茄钟切换 | `FocusProvider` 变更时同步 `focusPhase`/`focusRunning` 并按文案变化节流刷新托盘菜单（避免每秒重建），消费状态事件 | `focusStarted` / `focusFinished` / `restFinished` / `focusStopped` |
| 分钟轮询 / 恢复可见 | 每 `1` 分钟 `_onMinuteTick()`（及收起面板/恢复显示时）刷新黑板时钟、跨午夜重算校历，并执行 `_checkCourseReminder()`；仅在 `!_panelMode && !_userHidden && !_autoHidden && courseReminderEnabled && tone != silent` 时检查 `(0, 15m]` 窗口，按 `reminderKey` 去重 | `courseReminder`（带 `text`） |
| 菜单 / 抽屉反馈 | 切换姿态/台词、抽屉操作反馈均以 `PetPriority.system` 发出（姿态提示与切回有声设 `allowWhenSilent: false`，切到静音与抽屉反馈保留 `allowWhenSilent: true`） | `systemNotice` |

> `PetEventType.dragEnd` 与 `PetEventType.hourTick` 当前仅在枚举中预留，尚未绑定派发源。

### 3. 规则匹配、频次控制与优先级仲裁（`PetDirector`）

每次 `dispatch()` 按以下步骤决策：

1. **连戳预判**：`tap` 在 `3s` 滑动窗口内累计达 `3` 次时预判转为 `rapidTap`；关闭 `rapidTapAngryEnabled` 时清空历史点击计数并保持为普通 `tap`。仅在演出通过仲裁并实际启动后才提交滑窗，触发 `rapidTap` 后立即清空滑窗。
2. **条件过滤**：逐条调用 `PetRule.matchSpecificity(world, event)`；事件类型不匹配、`tone == silent` 且未设 `allowWhenSilent`、功能开关 `enabled` 返回 `false`（不计入特异性分值），或任一限定字段不满足时返回 `null`。
3. **频次与记忆检查（`TriggerScope`）**：
   - `cooldown`：内存记录 `_lastTriggeredAt`，未满 `cooldown` 跳过；
   - `oncePerSession`：本次进程生命周期内仅触发一次；
   - `oncePerDay`：通过 `PetMemoryStore`（默认 `SharedPreferences`，键前缀 `pet.ruleDate.<ruleId>`）记录 `YYYY-MM-DD`，跨重启同一天不重复触发。
4. **特异性评分**：仅保留得分最高的一组候选规则。计分公式为：基础 `+1`、`tones` `+1`、`hitZone` `+2`、`timeSlots` `+1`、`requireExamWeek` `+2`、`minTapStreak` `+3`、`predicate` `+2`。
5. **加权随机**：若最高分有多条规则，按 `weight`（默认 `10`）随机抽取一条。
6. **优先级仲裁与竞态保护**：演出优先级为 `ambient (0) < interaction (1) < system (2) < critical (3)`。在 `await _recordRuleTrigger` 前后双重校验：新演出优先级**低于**当前优先级、或异步等待期间已被更新的同级派发（`_dispatchSeq`）超越时直接丢弃；同级最新或更高级直接打断替换。
7. **分拍播放**：启动首拍 `PetBeat`，开始与每次切拍都自增 `motionRevision` / `beatRevision`（气泡以 `beatRevision:activeLine` 为 Key 确保连续同文案也能重播动画）；每拍到期自动进入下一拍，最后一拍结束后清空覆盖层。展开完整面板时会主动调用 `clearActivePerformance()` 立即收起气泡。

### 4. 内置规则表（`PetCatalog`，共 18 条）

| 规则 ID | 事件 | 额外条件（特异性分） | 频次 / 冷却 | 优先级 | 表现（表情 / 动作 / 时长） | 特殊标记 |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| `boot.calendar_event` | `appBoot` | `holidayGreeting` 非空（3）；受 `bootGreetingEnabled` 控制 | `oncePerDay` | `system` | 考试周 `cool/salute`，其余 `happy/wave`（6s） | 当天重启后降级为时段问候 |
| `boot.late_night` | `appBoot` | `lateNight`（2）；受 `bootGreetingEnabled` 与 `lateNightSleepyEnabled` 控制 | `oncePerSession` | `system` | `sleepy/sipCoffee`（5s） | 复用 `PetMoment.night` |
| `boot.time_of_day` | `appBoot` | 无（1）；受 `bootGreetingEnabled` 控制 | `oncePerSession` | `system` | 早 `happy/salute`、午 `happy/nod`、下午 `neutral/wave`、晚 `wink/idle`、深夜 `sleepy/sipCoffee`（关犯困时 `neutral/idle`）（5s） | 复用 `PetLines.greetingForHour` |
| `tap.exam_late_head` | `tap` | `head` + `lateNight` + `isExamWeek=true`（6）；受 `hitZoneReactionsEnabled` 控制 | 冷却 20s | `interaction` | `happy/nod`（5s） | 考试周深夜摸头彩蛋 |
| `tap.head` | `tap` | `head`（3）；受 `hitZoneReactionsEnabled` 控制 | 冷却 3s | `interaction` | `happy/nod`（4s） | 冷却内回落到 `tap.general` |
| `tap.face` | `tap` | `face`（3）；受 `hitZoneReactionsEnabled` 控制 | 冷却 3s | `interaction` | `wink/bounce`（4s） | 冷却内回落到 `tap.general` |
| `tap.general` | `tap` | 无（1） | 无冷却 | `interaction` | 由 `_inferTapExpression` 按关键词推断（4s） | `PetLines.pickTap` 按时段/活跃时长过滤 |
| `tap.rapid_angry` | `rapidTap` | `tapStreak >= 3`（4）；受 `rapidTapAngryEnabled` 控制 | 冷却 6s | `interaction` | `angry/shake`（4s） | 冷却内回落到 `tap.rapid_cooldown` |
| `tap.rapid_cooldown` | `rapidTap` | 无（1）；受 `rapidTapAngryEnabled` 控制 | 冷却 1s | `interaction` | `angry/shake`（2s） | 生气冷却期内继续连戳的简短反馈 |
| `drag.start` | `dragStart` | 无（1）；受 `dragReactionEnabled` 控制 | 冷却 4s | `interaction` | `shocked/shake`（4s） | 复用 `PetMoment.drag` |
| `drop.enter` | `fileDragEnter` | 无（1） | 无冷却 | `critical` | `shocked/bounce`（4s） | `allowWhenSilent`（可刷新刚结束的暂存气泡） |
| `drop.completed` | `fileDropped` | 无（1） | 无冷却 | `critical` | `happy/thumbsUp`（8s） | `highlight`、`allowWhenSilent` |
| `focus.started` | `focusStarted` | 无（1） | 无冷却 | `system` | `cool/nod`（4s） | 复用 `PetMoment.focusStart` |
| `focus.finished` | `focusFinished` | 无（1） | 无冷却 | `system` | 双拍：`happy/thumbsUp`（3s）→ `happy/sipCoffee`（4s） | 自动衔接休息态 |
| `focus.rest_finished` | `restFinished` | 无（1） | 无冷却 | `system` | `happy/wave`（5s） | 复用 `PetMoment.breakTime` |
| `focus.stopped` | `focusStopped` | 无（1） | 无冷却 | `system` | `neutral/idle`（4s） | `PetLines.pickTap` 按时段/活跃时长过滤 |
| `schedule.course_reminder` | `courseReminder` | `payload['text']` 非空（1）；受 `courseReminderEnabled` 控制 | 无冷却 | `critical` | `cool/salute`（10s） | `highlight`；目前 `silent` 时不触发 |
| `system.notice` | `systemNotice` | `payload['text']` 非空（1） | 无冷却 | 默认 `interaction` | 取 payload 指定，默认 4s | 由 `payload['allowWhenSilent']`（默认 `true`）决定 |

通用单击（`tap.general`）按文案关键词推断表情与动作，未命中时高冷风格取 `cool/idle`、其余取 `wink/nod`：

- 含 `咖啡` / `喝水` / `喝口水` / `喝完` → `happy / sipCoffee`
- 含 `睡` / `熬夜` / `哈欠` → `sleepy / idle`
- 含 `加油` / `厉害` / `努力` / `奖励`（排除 `不是奖励`）→ `happy / thumbsUp`
- 含 `保存` / `报错` / `罢工` → `shocked / bounce`
- 含 `别戳` / `砸` / `抖腿` → `angry / shake`

### 5. 4 层状态栈与渲染投影

`PetDirector.resolveAvatarState()` 按以下优先级从低到高叠层合成，临时演出结束后自动回退，不修改用户持久化设置 `ConfigProvider.pose`：

| 优先级 | 层级 | 来源条件 | 语义输出 |
| :---: | :--- | :--- | :--- |
| 1（最高） | `Reaction`（瞬时演出层） | 存在 `activeBeat` | 覆盖非空的 `beat.expression` / `beat.motion` |
| 2 | `Activity`（业务活动层） | `isDraggingFileOver` /（`focusPoseOverrideEnabled` 下的）`focus` / `rest` | 悬停 `shocked/bounce`；专注 `cool/idle`；休息 `happy/sipCoffee` |
| 3 | `Ambient`（环境持续层） | （`lateNightSleepyEnabled` 下的）`lateNight`（23:00–04:59）或 `idleMinutes >= 10` | `sleepy/idle` |
| 4（最低） | `Base`（用户手选层） | `ConfigProvider.pose` | 按默认映射转换为语义状态 |

当 `Reaction` / `Activity` / `Ambient` 均未激活时，`useFallbackPoseDirectly = true`，`SpriteAvatarRenderer.resolvePose()` 直接回显用户选定的 `MascotPose`。否则按「动作优先、表情兜底」投影到 WebP 姿态：

- **动作优先**：`sipCoffee → coffee`、`thumbsUp → thumbsup`、`salute → salute`、`wave → lively`；
- **表情兜底**：`angry → angry`、`shocked → shocked`、`cool → cool`、`wink → wink`、`happy → smile`、`sleepy → coffee`、`neutral → stand`。

`SpriteAvatarRenderer` 同时负责两件事：

- **部位判定（`hitTest`）**：按角色靠底对齐、参考高度 `240` 计算归一化纵向比例 `relY`；`relY < 0.0` 或 `> 1.05` 为 `unknown`，`< 0.28` 为 `head`，`< 0.52` 为 `face`，其余为 `body`。
- **待机与瞬时微动效**：呼吸/上下浮动循环 `2600ms`（纵向 `-4px`）；`motionRevision` 变化时触发 `420ms` 瞬时动作（`bounce` 上跳 `10px`、`nod` 下沉 `6px`、`shake` 水平衰减抖动 `6px`）。`SpriteAvatarRenderer` 向内层 `MascotWidget` 传入 `floating: false`，避免与外层呼吸动效双重叠加。当 `PetAvatarState.floatingEnabled == false` 时仅停止呼吸循环并将纵向基准偏移归位到 `0.0`，保留一次性微动效；当 `PetAvatarState.animationsEnabled == false` 或系统开启「减少动态效果」（`MediaQuery.disableAnimationsOf`）时停止全部动画并归位到 `0.0`。

### 6. 用户侧说明页与 Live2D 预留边界

面板新增独立 **「互动说明」** Tab（`lib/panel/pet_guide_tab.dart`，索引 `4`；`关于` 顺延至索引 `5`），以用户视角展示当前覆盖层状态、10 种姿态立绘说明（缩略图固定传 `floating: false` 不上下浮动）、触发条件与 FAQ，并与「设置 → 互动与提醒」中的 9 项开关互跳。持续覆盖判定统一抽取为 `PetPoseOverride`（位于 `lib/pet/director/pet_facts.dart`，优先级 `fileDragOver > focus/focusPaused > rest/restPaused > lateNight > idleSleepy`），供 `PetDirector`、`PetShell` 右键菜单、`SettingsTab`、`ToolboxPanel`、`PetGuideTab` 与 `AboutTab` 共享同一份真值：

- **右键菜单锁定与说明**：`PetShell._showMenu()` 先调用 `_director.refreshClock()`；当 `poseOverride.isActive` 时置灰禁用 `换姿态` 并显示对应锁定原因（如 `深夜犯困锁定` / `专注中锁定` / `专注暂停锁定` / `休息中锁定`）。姿态子菜单顶部在覆盖期补防御性说明行，勾选项目标注 `默认`，切换通知使用 `PetPriority.system` 与 `allowWhenSilent: false`。
- **设置 / 工具箱 / 关于同步提示**：改标「默认姿态」，工具箱与关于页立绘直接回显 `override.displayPose` 与桌宠一致，处于覆盖期时展示 `editDefaultHint` / 警告标签与切换 Toast（设置页切台词风格与默认姿态同样弹 Toast，校历倒计时注明不影响启动问候）。`SettingsTab` 在 `MascotTone.silent` 下将受影响的 5 项开关置灰并标 `已静音暂停`，在系统开启「减少动态效果」时于「呼吸与微动效」旁标 `系统已减弱`；`FocusTab` 在计时期间用 `IgnorePointer` + `Opacity(0.45)` + `Semantics(enabled: false)` 禁用时长分段控件并显示 `计时中锁定` 标签（不修改 `lib/fy`）。
- **气泡防误触与全屏托盘**：专注条与气泡容器拦截点击防穿透到角色头顶；全屏暂隐期间点击托盘或显隐热键改为临时解除暂隐（`_suppressAutoHide`），不再误置 `_userHidden`，并在退出全屏后自动恢复默认策略；托盘菜单文案支持 `显示桌宠` / `显示桌宠（全屏暂隐）` / `隐藏到托盘`。
- **动效全链路同步**：`MascotWidget` 读取 `ConfigProvider.petAnimationsEnabled` 与 `petFloatingEnabled` 并传给 `FloatingMascot`（结合组件级 `floating` 参数），后者同时监听 `animationsEnabled`、`floatingEnabled` 与动态变化的 `MediaQuery.disableAnimationsOf(context)`。

`PetAvatarState` 已预留 `lookTarget`（归一化视线坐标，当前默认 `Offset.zero`）、`isSpeaking`（当前是否有气泡文本）和 `motionRevision`（区分续播与重播）。后续接入 Live2D 时只需实现新的 `PetAvatarRenderer` 子类并在 `PetShell(avatarRenderer: ...)` 注入，上层黑板、规则与状态栈无需改动。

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

## 热更新与 DLC 资源包

```
更新服务器（server/update_server.py 或独立 exe）
  ├─ /api/update/windows-x64/stable.json   签名封装（x64；ARM64 为 /api/update/windows-arm64/stable.json）
  ├─ /api/dlc/catalog.json                 签名封装：7 个图吧工具包 + 3 个聊天模型包
  ├─ /files/...                            热更新 zip / 图吧 DLC zip（支持 Range）
  └─ /models/...                           聊天模型 DLC zip（服务器 model_dir → Z 盘共享目录，支持 Range）

UpdateCenter（ChangeNotifier，应用根 Provider）
  ├─ 软件更新：按 Abi.current() 选 windows-x64 / windows-arm64 通道 → 验签清单 → 下载对应架构 zip → SHA-256 → 解压 → 校验 version/build/platform
  │            → 写 pending_update.json → 重启时 PowerShell 助手备份替换/回滚
  │            → 只替换应用文件，保留 tools/、dlc/ 与 %APPDATA% 用户数据
  └─ DLC：获取/缓存签名目录 → 选择下载 → SHA-256 → 安全解压到
           %APPDATA%\feiyang\Feiyang Pet\dlc\<pack-id>\ → 写入 _installed.json
           → 工具详情通过已安装包映射直接启动对应 exe；可单独卸载

ChatCenter（ChangeNotifier，应用根 Provider；ConfigProvider 保存自定义性格）
  ├─ 模型包：DlcCatalog.chatPacks = Gemma 4 E4B（多模态）/ Gemma 3 4B（多模态）/ Gemma 3 1B（仅文本）
  │          → 下载约 6.58GB/3.44GB/0.90GB 的 2026.12.1 DLC zip → 流式解压（上限 16 GiB）
  │          → dlc\chat-*\runtime\{x64-cpu,x64-vulkan,arm64-cpu,arm64-vulkan}\llama-server.exe + models\*.gguf + mmproj
  ├─ 推理：启动 llama-server.exe（仅 127.0.0.1 随机端口）→ /health 就绪
  │        → 默认 auto：同架构 Vulkan 优先（--list-devices 探测、-ngl 99/-fa auto/--device VulkanN/--split-mode none/-np 1）
  │        → 无 Vulkan 设备/驱动缺失/加载失败自动回退同架构 CPU；Vulkan：关 则只用 CPU；不跨架构运行
  │        → POST /v1/chat/completions；Gemma 4 发送 chat_template_kwargs.enable_thinking=false
  │        → 图片以 data URL 随 user 消息发送；Gemma 3 1B 清单 supportsVision=false，UI 禁用图片
  │        → 停止模型/退出应用时 kill 子进程；WindowService.beforeQuit 触发清理
  └─ 自定义性格：ConfigProvider.chatPersonality（本机 SharedPreferences）
           → buildChatSystemPrompt() 把用户前置提示词追加在内置 System Prompt 之后，随每条对话发送
```

更新清单封装为 `{keyId, payload, signature}`：签名覆盖 base64 解码后的 payload 原始字节，客户端先验签再解析 JSON。图吧工具目录仍只提供静态说明与来源链接；安装包不包含任何第三方工具二进制，DLC zip 由服务器单独提供并由用户按包选择安装。服务器只读、不处理上传，局域网 HTTP 仅在可信网络使用。

Windows ARM64 的原生构建、更新通道、安装器/worker 架构校验与 Vulkan 实测/未验证硬件见 `docs/WIN_ON_ARM.md`。
