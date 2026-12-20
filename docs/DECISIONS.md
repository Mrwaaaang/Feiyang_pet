# 技术决策

## ADR-001 使用 Flutter 桌面，而不是 Tauri / Electron

**背景**：最初按「纯粹独立应用」考虑过 Tauri。

**决定**：Flutter。

**理由**：
- 课表要复用 Bugaoshan（Flutter）的解析与认证代码，换栈等于重写
- fy 设计系统与角色组件是 Dart 实现，可直接复制
- Bugaoshan 已有 Windows/Linux 桌面运行经验（`window_manager`）

**代价**：体积与常驻内存高于 Tauri；透明与点击穿透需要自写平台代码。

## ADR-002 以 AGPL-3.0 开源

**背景**：Bugaoshan 是 AGPL-3.0，复制其代码会传染。

**决定**：整个项目 AGPL-3.0，README 与 THIRD-PARTY 署名。

**影响**：不能闭源分发；若要闭源，只能 clean-room 重写课表部分。

## ADR-003 Windows 首发

**理由**：目标用户以 Windows 校园机为主；透明与穿透在 Windows 上最可控。macOS 需要额外处理，Linux 需要改 GTK runner。

## ADR-004 MVP 用单窗口双形态

**背景**：Flutter 多窗口仍不成熟，`desktop_multi_window` 有稳定性风险。

**决定**：一个小窗口承载桌宠，展开时把同一窗口放大为面板。稳定后再评估第二窗口。

**代价**：打开面板时桌宠暂时不可见，可接受。

**验证（阶段 4）**：先按第二窗口方案接了 `desktop_multi_window 0.2.1`，
第二窗口能创建但 Flutter 视图不绘制，随后进程以 `0xC0000005` 崩溃，
因此退回本 ADR 的单窗口方案并实机跑通。

## ADR-005 课表只做路径 1 与路径 2

| 路径 | 说明 | 采用 |
|---|---|---|
| 1 | 在线拉取（川大统一认证 + 教务接口） | 是 |
| 2 | 教务处 JSON 粘贴 | 是（路径 1 的降级方案） |
| 3 | Bugaoshan 分享 JSON | 否 |
| 4 | ICS 文件 | 否 |

**理由**：路径 2 覆盖教务系统夜间关站、验证码异常、用户不愿登录等场景，必须保留。

## ADR-006 凭据策略：系统凭据库 + OCR 续期

**决定**：
- 仅在用户勾选「记住密码」且登录成功后，学号与密码通过现有 `win32` 依赖写入 Windows 凭据管理器；取消勾选会删除已保存凭据
- access token 只放内存，TTL 1 小时
- 仅在会话失效证据明确时，才用保存的凭据 + 本机验证码 OCR 自动续期；每次只重登录并重试请求一次
- 仅服务端明确返回 `invalid_captcha` 时重试验证码，最多 5 次；凭据错误不触发验证码重试
- 连续 3 次自动续期认证失败后关闭自动续期，需用户检查凭据并手动登录
- SSO 仅允许 `id.scu.edu.cn` HTTPS 与 `zhjw.scu.edu.cn` HTTP；Bearer Token 不发送到教务主机，Cookie 按主机隔离
- 登录前明确告知教务接口使用 HTTP 明文；保留 JSON 粘贴导入作为网络/登录失败的降级方案
- 不写自定义 OCR，不后台轮询，失败不循环重试

**权衡**：密码落盘带来风险，但川大 token 只有 1 小时且无 refresh token，不存密码就必须每小时重登。

**验证范围**：自动化测试使用模拟 HTTP 响应验证认证、Cookie 隔离、验证码重试与续期上限；真实账户登录与校园网环境仍需本机手动验证。

## ADR-007 不接入任何 foc_app 业务

不读工单、不读大修、不接登录态。课表与工具箱都是本地功能。

**理由**：独立应用不应继承云上飞扬的账号与权限面。

## ADR-008 Windows 桌宠态采用色键透明

**状态**：当前 Windows 11 ARM64 设备普通桌宠态通过；标准 x64 与点击穿透状态待复验。

**背景**：`window_manager.setBackgroundColor(Colors.transparent)` 使用的旧式 Accent Policy、
DWM 单独扩展及分层 alpha 方案都曾在实机显示黑底。DWM 扩展本身不足以让 Flutter 表面按预期透明。

**决定**：桌宠态使用 `WS_EX_LAYERED`、`SetLayeredWindowAttributes(LWA_COLORKEY)` 和
`DwmExtendFrameIntoClientArea` 全客户区扩展。Flutter 用 `WindowService.transparencyKeyColor`
填充桌宠画布；切到面板时移除分层样式并重置 DWM margins，收回桌宠后重新启用。禁止调用
`window_manager.setBackgroundColor`。

**理由**：色键方式已在当前设备消除黑底；分层合成只在小尺寸桌宠态需要，面板为不透明窗口，不应持续承担该开销。

**权衡与验证**：近黑色键减少了亮色边缘污染，但色键透明可能仍有抗锯齿边缘差异。用户确认当前设备普通桌宠态透明正常；
在 Release 版切换面板后关闭分层样式，用户确认面板明显更流畅。点击穿透与标准 x64 设备仍需实机复验，
构建和单元测试不能代替这些验证。

## ADR-009 教学周按学期开始日期在本地计算

**背景**：导入的教务 JSON 不包含学期开始日期，无法仅凭课程周次判断今天属于第几教学周。

**决定**：用户在课表面板设置学期开始日期；本地以该日期所在的周日作为第 1 周起点，按日历日期计算当前教学周。应用跨日运行时会在本地午夜重新计算。保留周次选择供用户浏览其他周。

**理由**：不猜测校历日期，也不为课表浏览增加联网请求；周界口径与 Bugaoshan 的教学周计算一致。

**权衡**：更换学期后需确认并更新开始日期；周次选择至少扩展到自动识别的周次，并将自动周次限制在 52 周内，避免遗漏当前周或因旧日期生成过长列表。

## ADR-010 下一节课程提醒在本地按校区时刻计算

**背景**：教务导入数据提供星期、周次、节次和地点，但不含课程的实际起止时刻。

**决定**：按课程地点识别江安、望江或华西校区，并使用相应的 12 节预设时间表；只在学期开始日期已设置、当前教学周仍有课程数据且地点/节次可识别时计算下一节。桌宠在开课前 15 分钟气泡提醒，同一运行周期内每节课最多一次；静音、隐藏或打开面板时不提醒。未知校区或无效节次不猜测时刻。

**依据**：时间表预设参考 Bugaoshan 的 [`ScheduleConfig`](https://github.com/The-Brotherhood-of-SCU/Bugaoshan/blob/69e37b32575e585a2263421762047671e69d9bfa/lib/models/schedule_config.dart)；提醒逻辑仅在本地运行，不增加通知插件或网络请求。

**权衡与验证**：提醒提前量暂固定为 15 分钟；江安、望江/华西预设及边界逻辑已加入定向测试，但真实课表时刻仍待用户实机核对。

## ADR-011 工具箱面向日常用户并保持操作可控

**背景**：工具箱应提供 FOC 式的用户常用系统工具入口，而不是仓库开发者命令；桌宠自身的专注和课表能力也应能从这里快速访问。

**决定**：以代码内维护的工具目录提供 Windows/启动盘、运行环境、实用软件与显卡驱动分类；官方与第三方来源清楚标记，不托管安装包。链接仅接受 HTTPS 并交给 Windows 默认浏览器打开。排障命令只复制、不自动执行，并分别标注管理员权限和潜在影响。网络诊断仅在用户主动操作时连接固定的校内、国内和国际 TCP 节点；国际节点不参与国内网络状态判断，也不发送凭据或课表数据。快捷操作复用现有 Provider。

**理由**：满足日常用户查找工具和基础排障的需求，同时避免自动修改系统、引入账号同步或新的依赖。

**权衡与验证**：工具链接和版本需要随时间维护；第三方镜像/安装合集须由用户自行核对校验值与适用性。TCP 可达性不能判断认证或服务可用性，目标也可能被网络策略屏蔽。Windows 剪贴板、默认浏览器和网络检查仍需手动验证。

## ADR-012 Drop Hub 用原生拖放 + 本地 worker，不引入 Flutter 拖拽依赖

**背景**：需要一个跨应用的中转区：把文件从浏览器/微信拖到桌宠，再从桌宠拖到其它应用；同时提供 PDF 去水印与文件占用急救。

**决定**：
- Windows runner 注册 `WM_DROPFILES`，用 `MethodChannel('feiyang_pet/drop_hub')` 把路径交给 Dart；拖出用 OLE `DoDragDrop` 提供 `CF_HDROP`
- 暂存只存路径字符串到 `dropHub.stash.v1`，不复制文件内容；重启后恢复列表
- 占用检测用 Restart Manager，强删直接调用 Win32 删除；系统盘根目录与 Windows/Program Files/ProgramData 等目录列入拒绝名单
- PDF 去水印走独立 Python + PyMuPDF worker，stdout 输出 NDJSON；发布时用 PyInstaller 打成 `tools/csmark_remover/csmark_remover.exe`，开发期回退仓库脚本
- 不新增 Flutter 依赖；只用现有 `win32`、`provider`、`shared_preferences`

**理由**：跨进程/跨应用拖放必须由 OS 提供，Flutter 侧拖拽插件无法直接接收资源管理器拖入；独立 worker 避免把 Python 解释器与 PDF 解析库带进主进程。

**权衡与验证**：强删绕过回收站且可能结束用户进程，界面必须二次确认；worker 未随包时开发版依赖本机 Python 与 PyMuPDF。原生桥与 Dart 服务已构建/单测通过，跨应用拖放、真实扫描件去水印和强删权限仍需用户实机确认。

## ADR-013 Drop Hub 升级为单窗口三形态、OLE IDropTarget 与强制复制语义

**背景**：ADR-012 的 `WM_DROPFILES` 方案只能在松手后触发，且会自动跳进完整面板；此外 `DoDragDrop` 允许 `DROPEFFECT_MOVE`，在同盘拖拽时存在误移动用户源文件的风险，触屏设备也缺少免拖拽操作路径。

**决定**：
- **单窗口三形态**：保留禁用 `desktop_multi_window` 的硬约定，新增 `520×320` 的侧边中转抽屉态（桌宠 `240` + 抽屉 `280`），按屏幕左右剩余宽度自动朝内侧展开并维持透明置顶；收起后保留数量角标。
- **OLE `IDropTarget`**：在 `windows/runner/drop_hub_channel.cpp` 中使用 `RegisterDragDrop` 注册 `DropHubTarget`，在 `DragEnter` / `DragLeave` 阶段即时通知 Dart 展开或收回抽屉，并显示引导气泡与投放区；`WM_DROPFILES` 保留为兼容路径。
- **强制复制语义**：`DragEnter` / `DragOver` / `Drop` 与 `DoDragDrop` 严格只返回/允许 `DROPEFFECT_COPY`；写入剪贴板 `CF_HDROP` 时同时写入 `CFSTR_PREFERREDDROPEFFECT = DROPEFFECT_COPY`。
- **触屏与免拖拽闭环**：`DropHubMiniShelf` 按钮热区 ≥44×44，窗口拖动仅限顶部 Grip 条；提供原生 `IFileOpenDialog` 添加、剪贴板 `CF_HDROP` 读取粘贴、全部复制、左滑移出与失效路径检测。

## ADR-014 桌宠导演层、行为开关、点击仲裁与说明页

**背景**：早期桌宠外壳直接拼装台词和姿态，缺少统一优先级仲裁、部位互动、连戳生气、行为开关与面向用户的说明页；同时快速连戳 3 下容易在第 2 下被双击识别器抢先打开面板，深夜犯困等覆盖态也缺少跨界面统一提示。

**决定**：
- **导演层与 4 层状态栈**：在 `lib/pet/director/` 落地黑板快照（`PetWorldState`）、声明式规则引擎（`PetRule` / `PetCatalog`）、分拍编排器与 4 层状态栈（`Reaction > Activity > Ambient > Base`），通过 `PetPoseOverride` 统一对外输出锁定与覆盖原因，供右键菜单、设置、工具箱、关于与互动说明页共享。
- **可插拔渲染后端**：在 `lib/pet/renderer/` 抽取 `PetAvatarRenderer` 与 `PetAvatarState`（预留 `lookTarget`、`isSpeaking`、`motionRevision`），默认以 `SpriteAvatarRenderer` 投影 WebP 并拆离呼吸/微动效与内层 `FloatingMascot` 浮动，避免双重叠加。
- **点击仲裁与行为开关**：`PetTapArbiter` 仲裁单击、双击开面板与 3+ 连戳生气；`ConfigProvider` 持久化 11 项行为开关（含 `silentCourseReminderEnabled` 与 `doubleTapPanelEnabled`）；面板新增独立「互动说明」Tab（索引 `4`），`README.md` 与 `docs/ARCHITECTURE.md` 同步维护技术与用户双视角说明。

**验证**：单元测试与组件测试全量通过，`flutter analyze` 0 error/warning，Windows Release 构建并实机复验。
