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

**后续（2026-12-21 核对）**：ADR-013 已固定为单窗口三形态；`AGENTS.md` 硬约定禁止重新引入 `desktop_multi_window`（实测崩溃，见 `docs/ROADMAP.md` 阶段 4）。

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

**验证范围**：自动化测试使用模拟 HTTP 响应验证认证、Cookie 隔离、验证码重试与续期上限；真实川大账号与校园网环境已由用户于 2026-12-16 手动验证通过（见 `docs/ROADMAP.md` 阶段 6）。

## ADR-007 不接入任何 foc_app 业务

不读工单、不读大修、不接登录态。课表与工具箱都是本地功能。

**理由**：独立应用不应继承云上飞扬的账号与权限面。

## ADR-008 Windows 桌宠态采用色键透明

**状态（2026-12-21 更新）**：Windows 11 ARM64 设备普通桌宠态通过；x64/125% 透明复验通过；点击穿透受控复验通过（样式位与行为均成立，产品尚未接线启用）。详见 `docs/ROADMAP.md` 阶段 0 复验记录。

**背景**：`window_manager.setBackgroundColor(Colors.transparent)` 使用的旧式 Accent Policy、
DWM 单独扩展及分层 alpha 方案都曾在实机显示黑底。DWM 扩展本身不足以让 Flutter 表面按预期透明。

**决定**：桌宠态使用 `WS_EX_LAYERED`、`SetLayeredWindowAttributes(LWA_COLORKEY)` 和
`DwmExtendFrameIntoClientArea` 全客户区扩展。Flutter 用 `WindowService.transparencyKeyColor`
填充桌宠画布；切到面板时移除分层样式并重置 DWM margins，收回桌宠后重新启用。禁止调用
`window_manager.setBackgroundColor`。

**理由**：色键方式已在当前设备消除黑底；分层合成只在小尺寸桌宠态需要，面板为不透明窗口，不应持续承担该开销。

**权衡与验证**：近黑色键减少了亮色边缘污染，但色键透明可能仍有抗锯齿边缘差异。用户确认当前设备普通桌宠态透明正常；
在 Release 版切换面板后关闭分层样式，用户确认面板明显更流畅。x64/125% 下透明复验通过（2026-12-21）；
点击穿透受控复验通过、尚未在产品接线启用；构建和单元测试不能代替这些实机验证。

## ADR-009 教学周按学期开始日期在本地计算

**背景**：导入的教务 JSON 不包含学期开始日期，无法仅凭课程周次判断今天属于第几教学周。

**决定**：用户在课表面板设置学期开始日期；本地以该日期所在的周日作为第 1 周起点，按日历日期计算当前教学周。应用跨日运行时会在本地午夜重新计算。保留周次选择供用户浏览其他周。

**理由**：不猜测校历日期，也不为课表浏览增加联网请求；周界口径与 Bugaoshan 的教学周计算一致。

**权衡**：更换学期后需确认并更新开始日期；周次选择至少扩展到自动识别的周次，并将自动周次限制在 52 周内，避免遗漏当前周或因旧日期生成过长列表。

## ADR-010 下一节课程提醒在本地按校区时刻计算

**背景**：教务导入数据提供星期、周次、节次和地点，但不含课程的实际起止时刻。

**决定**：按课程地点识别江安、望江或华西校区，并使用相应的 12 节预设时间表；只在学期开始日期已设置、当前教学周仍有课程数据且地点/节次可识别时计算下一节。桌宠在开课前 15 分钟气泡提醒，同一运行周期内每节课最多一次；静音、隐藏或打开面板时不提醒（静音默认不提醒，但开启「关闭说话时仍提醒上课」`silentCourseReminderEnabled` 后允许）。未知校区或无效节次不猜测时刻。

**依据**：时间表预设参考 Bugaoshan 的 [`ScheduleConfig`](https://github.com/The-Brotherhood-of-SCU/Bugaoshan/blob/69e37b32575e585a2263421762047671e69d9bfa/lib/models/schedule_config.dart)；提醒逻辑仅在本地运行，不增加通知插件或网络请求。

**权衡与验证**：提醒提前量暂固定为 15 分钟；江安、望江/华西预设及边界逻辑已加入定向测试；两套 12 节时刻已与上游 Bugaoshan `models/schedule_config.dart`（main @ `5760c5f`）逐节交叉验证一致（2026-12-21，见 `docs/ROADMAP.md` 阶段 5 记录）；在校生实机抽验仍欢迎。

## ADR-011 工具箱面向日常用户并保持操作可控

**背景**：工具箱应提供 FOC 式的用户常用系统工具入口，而不是仓库开发者命令；桌宠自身的专注和课表能力也应能从这里快速访问。

**决定**：以代码内维护的工具目录提供 Windows/启动盘、运行环境、实用软件与显卡驱动分类；官方与第三方来源清楚标记，不托管安装包。链接仅接受 HTTPS 并交给 Windows 默认浏览器打开。排障命令只复制、不自动执行，并分别标注管理员权限和潜在影响。网络诊断仅在用户主动操作时连接固定的校内、国内和国际 TCP 节点；国际节点不参与国内网络状态判断，也不发送凭据或课表数据。快捷操作复用现有 Provider。

**理由**：满足日常用户查找工具和基础排障的需求，同时避免自动修改系统、引入账号同步或新的依赖。

**权衡与验证**：工具链接和版本需要随时间维护；第三方镜像/安装合集须由用户自行核对校验值与适用性。TCP 可达性不能判断认证或服务可用性，目标也可能被网络策略屏蔽。Windows 剪贴板、默认浏览器和网络检查已由用户于 2026-12-16 手动验证通过（见 `docs/ROADMAP.md` 阶段 7）。

## ADR-012 Drop Hub 用原生拖放 + 本地 worker，不引入 Flutter 拖拽依赖

**后续（2026-12-21 核对）**：拖放链路已由 ADR-013 升级为 OLE `IDropTarget` 与单窗口三形态；去水印 worker 已由 ADR-018 迁至 `plugins/csmark_remover/` 成为本地插件，基础包不再随包 worker。以下为当时的决策原文。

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

## ADR-015 发布加固：单实例保护、真正解除占用粉碎与异常兜底

**背景**：首次公开 Release 前的质量审计发现多项隐患：缺乏单实例互斥导致双开互抢热键与配置；`flutter_window.cpp` 的 `SetNextFrameCallback` 首帧抢先 `Show()` 产生大窗闪烁；无全局异常日志与透明降级；`DeleteDirectoryRecursive` 未拦截符号链接/目录联接且强删只是简单删除而非解除占用粉碎；`csmark_worker.py` 宽泛匹配 `"cs"` 可能误删批注且 `--console` 弹黑框；开机自启调用 `reg` 子进程且未校验便携版路径变化；多屏与任务栏工作区未按显示器 DPI 独立折算。

**决定**：
- **单实例与防闪烁**：`windows/runner/main.cpp` 使用 `Local\FeiyangPet_SingleInstance_Mutex` 保证单实例，二次启动通过自定义消息 `FeiyangPet_ActivateInstance` 唤起已有窗口；移除 `flutter_window.cpp` 中 `SetNextFrameCallback` 的抢先 `Show()`，完全交由 `window_manager.waitUntilReadyToShow` 控制首次显身。
  **现状核对（2026-12-21）**：`windows/runner/flutter_window.cpp` 仍保留模板自带的 `SetNextFrameCallback(... Show())` 回调；实际生效的防闪烁改动是 `main.cpp` 初始窗口设为 240×320 与 `waitUntilReadyToShow` 时序。若要彻底移除该回调需另做并实机复验。
- **真正解除占用并粉碎**：`windows/runner/drop_hub_channel.cpp` 对路径剥离 `\\?\` / `\\?\UNC\` 前缀后保护系统目录与用户根目录（profile/desktop/documents 根本身），递归操作全面拦截 `FILE_ATTRIBUTE_REPARSE_POINT`（仅移除链接节点本身）；`GetLockingProcesses` 扩展支持目录枚举；`ForceDeletePath` 按「直接粉碎（≤64MB 普通文件单遍零覆写 + 截断）→ 自动结束非系统/非 Explorer 占用进程并等待句柄释放重试 → 可选 `MOVEFILE_DELAY_UNTIL_REBOOT` 重启后删除兜底」执行，返回结构化结果给 Dart 层展示。
- **异常兜底、多屏与系统集成**：新增 `lib/core/app_logger.dart` 并接入 `runZonedGuarded` / `FlutterError.onError` / `PlatformDispatcher.instance.onError` 落盘 `crash.log`（256KB 限容）；透明合成失败降级记录日志而不崩溃；`WindowService` 改为按 `MonitorFromPoint` + `rcWork` + `GetDpiForMonitor` 计算多屏工作区；`AutostartService` 改用 Win32 注册表 API 并校验 exe 路径一致性；`PetShell` 开启 `setPreventClose(true)` 处理面板/桌宠关闭清理。
- **Worker 与打包合规**：`csmark_worker.py` 收紧批注匹配规则避免误删，`build_worker.ps1` 改 `--noconsole`，`DropHubService` 持有进程句柄支持取消与退出清理；补齐 `assets/fonts/OFL.txt`、`AboutTab` 的 `--dart-define=APP_VERSION` 注入与开源致谢，并新增 `tool/package_release.ps1` 一键产出便携 ZIP 与 `SHA256SUMS.txt`。
  **后续**：worker 管理与运行逻辑已由 ADR-018 迁至 `PluginService`（`DropHubService` 不再持有 worker 逻辑），worker 脚本迁至 `plugins/csmark_remover/`。

**权衡**：零字节单遍覆写主要针对机械盘/基础文件粉碎，在 SSD 损耗均衡与日志型文件系统下不能保证物理介质绝对不可恢复；重启后删除需要管理员权限，界面已给出明确提示。

## ADR-016 安装版用 Inno Setup 6，卸载以「Geek / HiBit 扫不出残留」为目标

**背景**：此前只有绿色 ZIP。实机检查发现，一个早期安装包卸载后，Windows 自己记的账（「记住我的应用」备份、开始菜单快捷方式历史、跳转列表等）仍留在注册表里，会被卸载工具扫成残留。

**决定**：
- **安装器**：Inno Setup 6（`tool/installer/feiyang_pet.iss`，由 `tool/build_installer.ps1` 调用，`package_release.ps1` 默认多出安装包并重写 `SHA256SUMS.txt`）。仅当前用户安装、不申请管理员权限，装到 `%LOCALAPPDATA%\Programs\Feiyang Pet`；允许 x64 与支持 x64 模拟的 Windows 11 on ARM。
- **安装目录内不做通配符清空**：程序文件、快捷方式与卸载键交给 Inno 安装日志精确删除。官方文档明确反对清空 `{app}`，用户误装到系统目录时会造成灾难。
- **运行期痕迹由脚本精确清理**：开机自启值（仅在确实指向本次安装时删，避免误伤便携版）；`%APPDATA%\feiyang`、兜底路径 `%TEMP%\feiyang_tray.ico` 与凭据 `FeiyangPet.SCU.Schedule`（交互卸载询问、默认删，静默卸载用 `/KEEPDATA=1` 保留）；系统按 exe 路径记的账（`MuiCache`、兼容性助手、`FeatureUsage`、`JumplistData`、托盘设置，按安装目录前缀匹配）；开始菜单快捷方式历史 `UFH\SHC` 与「记住我的应用」备份列表 `AppListBackup`（JSON 文本，按内容挑出本应用的条目）。
- **关闭进程按安装目录圈定**：先 `WM_CLOSE` 让应用走正常退出流程（保存位置、移除托盘图标、释放热键），面板态补发一次，仍不退出才强制结束；不碰从别处运行的便携版或调试版。
- **随包带 VC++ 运行库**：`msvcp140.dll`、`vcruntime140.dll`、`vcruntime140_1.dll` 以应用本地部署方式随绿色包与安装包分发（`tool/copy_vc_runtime.ps1`），未装过 VC++ 2015-2022 x64 运行库的机器也能直接启动。
- **安装向导展示许可协议**：`LicenseFile` 指向 `tool/installer/license.txt`（UTF-8 带 BOM 保证中文渲染），先给中文摘要（免费使用、修改与再分发要点及免责声明，注明仅供参考），再附 AGPL-3.0 英文原文，不改动协议本体；顺带删除了仓库 LICENSE 尾部初始化时遗留的上游 EULA 引用行，两种包内的 LICENSE 已同步。

**踩到的坑**：
- 官方安装包不再附带简体中文，`ChineseSimplified.isl` 需随仓库带上。
- Inno 写卸载键前会先删掉同名旧键，`[Registry]` 段放不住自定义值，只能在 `ssPostInstall` 补写。
- 开始菜单在快捷方式消失后 2–4 秒才异步补写「磁贴已移除」备份，卸载器一开始就删快捷方式，再轮询等它出现后删除（上限 5 秒）。
- Inno 6.7 的卸载器分两阶段：外部看到的启动进程约 4 秒即返回，真正的清理在隐藏的第二阶段完成，所以清理主体放在 `usUninstall`；调用方必须等全部卸载进程退出再判定结果。
- `Setup.exe` 启动器会派生 `Setup.tmp` 子进程承载安装向导窗口（与卸载器两阶段同理），自动化脚本应按窗口类全局找向导，而不是盯启动器 pid；新编译出的安装包首次启动可能因杀软扫描明显变慢。

**验证**：本机（Windows 11 ARM64）保留数据与删除数据两种模式共 9 轮静默安装 / 卸载，证据见 `docs/ROADMAP.md`「安装版与零残留卸载」。另于 2026-12-21 在本机 x64 完成静默安装 / 卸载轮次（含插件目录进程圈定），见 `docs/ROADMAP.md`「插件体系与去水印插件化」。

**残留的已知项**：Inno 会在 `%TEMP%` 留下 `is-XXXXXXXXXX-uninstall.tmp\_unins.tmp`（卸载器自己的副本，运行中无法自删，Inno 设计为下次运行时清理），目录名不含产品名，卸载工具不会归到本应用；应用本地运行库不随 Windows Update 更新，换工具链版本时需重新打包。

## ADR-017 官网介绍页用无框架的单文件静态页，素材自包含

**背景**：需要一页挂在飞扬官网的介绍页，并沿用云上飞扬官网（foc.feiyang.ac.cn）的视觉语言。

**决定**：
- 页面放在 `website/`：单个 `index.html` 内联全部样式与约 30 行脚本，不引入框架、打包器或第三方请求；设计变量、组件类名与分节结构直接沿用云上飞扬官网页，部署时整个目录原样上传。
- 字体用 Chakra Petch 与 IBM Plex Mono 的 latin woff2 子集（与应用自带的是同两套 OFL 字体），立绘是 `assets/mascot/pose/*_dark.webp` 的原样副本，保证目录自包含、可挂在任意路径。
- 界面图是 release 构建的真实截图，不是拼出来的示意图；课表、教师名、文件名全部是虚构的示例数据，不使用任何人的真实课表。
- 下载地址写死为 GitHub Release 的版本化直链，版本号同时出现在地址里，发新版时全局搜索版本号即可全部找到。
  **现状（2026-12-21 核对）**：页面下载链接指向自有服务器 `https://pet.feiyang.ac.cn/dl/` 的同名附件（GitHub Release 直链备用）；`og:image` 已为绝对地址 `https://pet.feiyang.ac.cn/img/og.jpg`。

**权衡**：立绘与字体在仓库里各多了一份副本，重新生成角色资产后需要重新复制；GitHub 直链在国内可能较慢，需要时可换成自有服务器镜像；截图会随界面改版过时，更新步骤记在 `docs/ASSETS.md`。

**验证**：本机浏览器在 360 / 390 / 820 / 1100 / 1280 / 1440 六种宽度下逐屏检查，无横向溢出；页面引用的 6 个字体、6 张截图与 3 张立绘全部加载成功（本地服务器日志零 404）。

## ADR-018 本地插件体系：目录约定 + 清单 + 进程外 NDJSON worker，去水印移出基础包

**背景**：PDF 去水印（PyInstaller + PyMuPDF）占发布包约 69 MB，却不是核心功能；且构建脚本不指定
Python 架构，在 ARM64 设备上会静默产出无法在 x64 机器运行的 worker exe。需要一套通用的本地插件
接口，把这类「重体积、非核心、进程外」的功能拆成按需安装的插件，并修正架构问题。

**决定**：
- **插件形态**：每个插件是一个目录（`plugin.json` + 载荷），宿主只做四件事——发现、启停、按清单
  启动入口进程、解析 stdout NDJSON。不加载任何插件代码（无 DLL/Dart isolate/WebView），崩溃隔离
  天然成立。协议规格见 `docs/PLUGIN_PROTOCOL.md`。
- **分发**：GitHub Release 发布插件 zip（顶层为 id 同名目录），用户手动解压到用户数据目录
  `%APPDATA%\feiyang\Feiyang Pet\plugins`，应用内「工具箱 → 插件管理」负责扫描、启停、动作入口。
  不做应用内在线下载、不做签名校验与自动更新——保持「除教务登录外不联网」的应用立场；将来若做
  在线分发，需另行 ADR（staging → 校验 → 原子换名可参考已评估的更新器思路）。
- **目录**：插件放用户数据目录而非安装目录——安装版卸载时 `%APPDATA%\feiyang` 本就会被整体清理
  （ADR-016），不会像装在 `{app}` 那样把用户自装插件残留成卸载残留；卸载清单在删数据前增加对
  `plugins` 目录的进程圈定（`feiyang_pet.iss` 的 `PluginDataDir`），避免 worker 占用导致清理失败。
- **基础包零插件**：`package_release.ps1` 不再把 worker 暂存进 `tools\csmark_remover`，基础 ZIP 与
  安装包都不含去水印引擎；插件包由 `plugins\csmark_remover\build_plugin.ps1` 单独产出并纳入
  `SHA256SUMS.txt`。
- **x64 构建**：`build_worker.ps1` 全程 PE 机器类型校验（宿主 Python、venv、产物都必须是
  `0x8664`），venv 架构不符自动重建，非 x64 立即失败并给出修复指引；新增 `-PythonExe` 参数。ARM64
  设备须装 x64 Python 或改在 x64 机器 / CI 构建。
- **运行契约**：文件列表经 `%TEMP%` 下的请求 JSON 传入（`--request`），规避命令行长度限制；进度
  为 stdout NDJSON（`progress` / `result` 事件）；未知事件与非 JSON 行静默忽略；取消即 kill，
  每插件单飞行，退出时统一取消（原 DropHubService worker 管理逻辑整体迁入 `PluginService`）。
- **借鉴来源**：GitHub 开放 PR #2 的清单描述符 fail-fast 解析与 PE 机器类型校验思路被采纳；其
  默认远程更新源、启动联网检查与 Ed25519 信封明确不采纳（政策冲突）。PR #1（fy 按钮悬停态修复）
  与插件无关，属 `lib/fy` 上游问题，本仓库未动。
  **后续**：PR #1 已于 `48fc730` 合并（`lib/fy/fy_button.dart` / `lib/fy/fy_primitives.dart`
  的悬停修复与 `test/fy_button_hover_test.dart` 回归测试）。

**理由**：Flutter 没有安全的进程内插件机制；进程外可执行 + 文本协议是唯一既零依赖又稳定的方案，
且与既有 worker 实现同构，迁移成本最低。体积上，基础包直减约 69 MB。

**权衡**：手动解压的安装体验不如应用内下载；插件 zip 与基础包分开下载，Release 页多一个附件；
契约只覆盖「命令式文件工具」，UI 扩展类插件（自绘界面）不在本协议内，将来有需求时另立扩展点
（**后续**：能力扩展见 ADR-019 / ADR-020——`chat`、`events`、`skin` 与无输入动作，协议已定义、
宿主待实现）。

**验证**：`flutter analyze` 0 error；`flutter test` 全量（含 21 项插件新测试；后续补 2 项超时单测，
共 23 项）通过；worker 单测
6 项通过；`build_worker.ps1` 在 x64 Python 上产出 PE 机器 `0x8664` 的 worker（实测），非 PE 输入
正确拒绝；`build_plugin.ps1` 产出 69.14 MB 插件 zip，布局（顶层 id 目录 + plugin.json + onedir）
经脚本断言验证。实机安装/运行插件的验证记录见 `docs/ROADMAP.md`「插件体系与去水印插件化」。

## ADR-019 对话能力（chat）插件协议：先定接口与开发文档

**背景**：社区 PR #2 曾把本地聊天（llama.cpp / Gemma）直接内置进宿主与面板，说明「本地对话」有真实需求；但把模型、运行时与聊天界面全塞进本体，与插件化和体积收敛的方向相悖。现有插件协议（ADR-018）只覆盖一次性文件工具（`actions`）。需要给「对话类插件」预先定出公开接口，并留下给后来者的插件开发文档，让其他人或后续的我们能照契约开发插件。

**决定**：
- 协议 v1 新增可选字段 `capabilities: string[]`，首个能力值 `chat`（对话后端）；缺省即纯动作插件，未知能力静默忽略（向前兼容），类型非法按清单无效处理。
- 对话类插件以**常驻进程 + stdin/stdout 双向 NDJSON** 服务形式提供能力：清单声明 `capabilities: ["chat"]`，宿主不带 `--request` 启动；插件→宿主事件 `ready` / `delta` / `chat_done` / `error` / `fatal`，宿主→插件请求 `chat` / `cancel`；宿主每轮发送完整历史（system 提示词在宿主侧），一轮在途、带唯一请求 id、每轮恰好一条终结事件；`cancel` 应迅速回 `chat_done{cancelled:true}`；停机先关 stdin（EOF），插件须清理自拉起的子进程、宿主 2 秒后强杀；不套用动作契约的 10 分钟总超时与每插件单飞行；建议单轮看门狗 120 秒无事件。
- 资源与隐私立场不变：模型权重与第三方运行时由用户自备、手动放进插件目录（如 `models/`、`runtime/`），宿主不下载、不联网更新；插件自行拉起的子进程只监听环回地址并在退出时清理。
- **本轮只定接口与文档**：扩展 `docs/PLUGIN_PROTOCOL.md` 的「能力声明 capabilities」「对话服务契约」两节，新增 `docs/PLUGIN_DEV_GUIDE.md`（上手、最小示例、对话插件骨架、llama.cpp 配方、模拟宿主联调脚本、常见坑）。宿主对 `capabilities` 的解析、对话界面、长驻服务管理与 llama.cpp 参考插件都不在本轮实现，后续另立任务。
- 借鉴 PR #2 已验证的思路：流式 delta、取消与终态、ready/error 事件、系统提示词放宿主侧、能力声明（视觉/上下文长度等后续可在 `info` 扩展）；明确不采纳：内置聊天 Tab、在线签名 DLC 模型下载与更新服务器、把 HTTP/SSE 当作插件协议（随机端口/健康轮询复杂度）、以 `process.kill` 作为唯一取消手段。

**理由**：先落接口与文档，后续宿主实现与第三方插件才有稳定契约；纯文档改动不往宿主塞未来才用的代码，符合仓库「不为将来可能需要的抽象先写死代码」的约定。

**权衡**：接口先行意味着在宿主实现之前无法端到端验证，只能按文档用模拟宿主脚本联调；实现时若契约需调整，按协议版本演进。旧版宿主无视未知字段：chat 插件在旧宿主里只会作为无动作插件显示卡片，不影响现有功能。

**验证**：纯文档变更，无代码改动；对示例 `plugin.json` 与 NDJSON 事件做 JSON 解析抽检、`PLUGIN_PROTOCOL.md` 与 `PLUGIN_DEV_GUIDE.md` 事件/字段名逐一对照、相对链接存在性检查（记录见 `docs/ROADMAP.md`「插件体系与去水印插件化」节）。

## ADR-020 扩展插件能力规范：events 事件服务、skin 内容包与无输入动作

**背景**：对话能力协议（ADR-019）定稿后，插件协议还只有「动作」与「对话」两类能力。用户希望先把其他类型的插件规范写好，方便以后开发。经代码探索确认宿主已有可承接的接缝：桌宠生命周期事件集中在 `PetShell`，气泡通道 `PetDirector.sayNotice` 现成（但托盘无通知 API、右键菜单 8 行已满，均不承诺）；立绘是 10 个 `MascotPose` 枚举 + 单一图片加载入口（`MascotWidget` → `FloatingMascot`），皮肤包可只替换部分姿态；动作按钮目前总会弹文件选择器，适合补「无输入命令」约定；台词是 Dart 静态常量 + 关键词过滤 + 规则内联文案，自定义台词包需先重构宿主。

**决定**：
- 能力分两类写入 `docs/PLUGIN_PROTOCOL.md`：**进程能力**（`chat`、`events`，需要 `platforms.entry`）与**内容能力**（`skin`，纯数据可省略 `platforms`）；`platforms` 必填规则同步调整（只声明内容能力且无 `actions` 时可省略）。
- **`events` 事件服务**：复用对话服务的常驻 stdio NDJSON 生命周期（`ready`/`fatal`、日志走 stderr、EOF 停机、不套用动作契约的 10 分钟超时）；宿主→插件 `host_event{name,data,ts?}`，插件→宿主 `say{text,durationMs,highlight,allowWhenSilent}`（走现有提示气泡通道）与 `error`/`fatal`。v1 稳定承诺 8 个事件：`app_start`、`day_change`、`focus_started`、`focus_finished`、`rest_finished`、`focus_stopped`、`course_reminder`（结构化字段）、`file_dropped`；未知事件名/字段向前兼容；`say` 约束文案长度（约 40 汉字）与频率（建议 ≥10 秒）。
- **`skin` 皮肤（立绘）包**：清单 `skin.poses.<姿态> = {file, dark?}`，键为 10 个姿态名；缺省/缺失/解码失败回退内置立绘；同一时间只应用一个皮肤；素材规格（透明底、底对齐、360–720px、整包建议 ≤2MB、命中区提示）为建议而非强校验；不修改内置 `assets/mascot/`（仍由 `gen_mascot.py` 生成）。
- **无输入动作**：`actions[].accepts` 省略或空数组 = 命令按钮，只在插件管理卡片显示，点击直接以 `params.inputs: []` 运行，不进 Drop Hub 匹配。
- **台词包（`lines`）仅登记为「暂不规划」**，不定义契约（需先重构 `PetLines` 数据源，且规则内联文案无法覆盖）。
- `docs/PLUGIN_DEV_GUIDE.md` 同步：概览表、字段/契约速查、事件插件 Python 骨架、皮肤包清单/目录/素材规格、状态表（各能力宿主实现待做）。
- 本轮仍为**纯文档/规范**，不改宿主代码；`capabilities` 解析、服务管理、皮肤渲染、无输入动作按钮调整均待后续实现。

**理由**：先把可承接的能力边界定清楚，后续宿主实现与第三方插件才有依据；事件服务与皮肤包成本低、价值明确；`lines` 需要宿主重构，不硬写空契约。

**权衡**：`course_reminder`/`file_dropped` 仅在桌宠可见且非面板态产生，需在文档写明；`say` 受气泡优先级仲裁与静音开关影响，插件不保证一定显示；皮肤只覆盖 10 姿态（`expr`/`figure` 宿主暂未消费，不纳入）；协议事件字段与宿主现实现存在差异（`course_reminder` 现 payload 只有文本，结构化字段待实现时补齐）。

**验证**：纯文档自检——示例 `plugin.json`/NDJSON 可解析、Python 骨架可编译、事件/字段名跨两份文档一致、相对链接存在；记录见 `docs/ROADMAP.md`「插件体系与去水印插件化」节。

## ADR-021 应用内检查更新：双源清单 + 引导下载，不自动替换

**背景**：ADR-018 自设「将来若做在线分发/自动更新需另行 ADR」；v0.1.0 发布在即、插件已拆分，需要一个让用户知道新版本存在的应用内通道。PR #2 的更新体系（签名 DLC + 自有更新服务器 + 重启替换脚本）证明该需求存在，但其默认启动联网、Ed25519 签名与自替换机制此前被明确不采纳。据此按「提示 + 引导下载」的轻量形态立项。

**决定**：
- **检查时机**：启动后延迟 8 秒静默检查一次（每次会话最多一次，距上次检查 ≥24 小时才真正发请求），设置页提供「启动时自动检查更新」开关（默认开）与「检查更新」手动按钮；关闭后启动不发任何请求。
- **双源取最新**：源 1 = 飞扬官网 `https://pet.feiyang.ac.cn/dl/latest.json`（发布时随 `/dl/` 部署的轻量清单：version/notes/setupUrl）；源 2 = GitHub Releases 匿名 API `api.github.com/repos/gkxqh/Feiyang_pet/releases/latest`（tag_name + assets 直链；匿名限流 403/429 视为源不可用、静默降级到另一源）。两源各取版本最高者；双源都失败时手动检查提示重试，自动检查静默（只记 crash.log）。
- **版本比较**：语义化逐段数字比较（忽略 `v` 前缀与 `+build` 后缀，段数不齐补 0），不依赖发布侧标记。
- **交付方式**：只提示 + 引导下载——展示新版本号/说明/下载直链（官网 Setup 附件或 GitHub asset），用户手动下载安装；安装版重装时靠固定 AppId 识别为升级，绿色版解压覆盖。**宿主不自替换文件、不做静默升级、不做 Ed25519 签名**（HTTPS + 发布附带的 `SHA256SUMS.txt` 校验即可满足当前威胁模型）；`%TEMP%` 不落盘更新包，无新增卸载清理位置。
- **口径更新**：「除教务登录外不联网」→「除教务登录与检查更新外不联网」；检查请求只含当前版本号，不含任何个人信息；插件（模型/运行时）仍由用户自备、宿主不下载（ADR-019 口径不变）；插件更新为待规划。
- **范围**：仅宿主本体；提供「跳过此版本」（记录到 `update.skippedVersion`，后续检查标记「已跳过」）。

**理由**：不加依赖（复用 `http`）、不自替换（规避 Windows 运行中文件锁定与替换脚本风险）、双源提高国内可达性；用户已在插件化后接受「手动解压/下载」的分发形态，引导下载是体验与风险的平衡点。

**权衡**：自动检查每次启动多一次版本查询请求（可关）；GitHub 匿名 API 限流可能导致该源缺席；不自替换意味着用户仍需手动运行安装包/解压覆盖。

**验证**：单测（MockClient）覆盖双源取最新、单源降级、限流 403、同版本不提示、自动检查开关/24h 节流/手动绕过、跳过版本标记；实机验证见 `docs/ROADMAP.md`「应用内检查更新」节。

## ADR-022 工具箱目录内容能力（toolbox）与图吧目录插件化

**背景**：社区分支 `feat/tubatu-toolbox-catalog` 把图吧工具箱 2026.08 的 64 款工具与 7 个分类直接并入了核心 `ToolboxCategory` 枚举、`ToolboxService.items` 与 `lib/toolbox/tubatu_catalog.dart`。这样做的问题：① 第三方目录成为核心 Dart 静态数据，每增改一条工具都要改宿主代码并重发宿主；② `ToolboxCategory` 是编译期封闭枚举，第三方分类只能通过修改核心代码加入；③ 与 ADR-018/019/020 的插件化方向不一致——已有 `skin` 内容能力，但缺少承载「外部工具/链接目录」的内容能力。需要把这份目录迁出核心，成为可独立分发的内容插件，并让 `toolbox` 与 `skin` 同级地成为可复用内容能力。

**决定**：
- 协议 v1 新增内容能力 `toolbox`（`docs/PLUGIN_PROTOCOL.md`「工具箱目录能力」）。清单 `"capabilities": ["toolbox"]`，可选 `"toolbox": {"catalog": "toolbox.json"}`；`catalog` 必须是插件目录内相对路径（复用 `isSafePluginRelativePath` 拒绝绝对路径、盘符与 `..`），缺省 `toolbox.json`。
- 宿主 `plugin_spec.dart` 解析 `capabilities`（字符串数组，去空白、去重；非数组/元素非字符串 ⇒ 清单无效；未知能力静默忽略）并提供 `hasCapability`。平台校验调整为：`actions` 非空或含进程能力（`chat`/`events`）时必须提供 `platforms` 与当前平台入口（入口文件存在性检查不变）；只声明内容能力（`skin`/`toolbox`，可含未知值）且无动作的纯内容包可省略 `platforms`/`entry`，以 `PluginStatus.ok` 加载（`platformEntry == null`，`isLoadable` 仅看 `status == ok`）。原有动作插件加载/校验行为不变。
- 目录 JSON（UTF-8，`schemaVersion: 1`）：顶层 `schemaVersion`、可选 `sourceLabel`、`categories[]`（`id`/`title`/`description?`）、`tools[]`（必填 `id`/`name`/`category`/`url`；可选 `summary`/`detail`/`risk`/`vendor`/`tags`/`official`/`openSource`，缺省分别为 `''`/`''`/空/空/`[]`/`true`/`false`）。未知字段（顶层/分类/工具）一律忽略，缺失可选字段取默认值。`url` 仅允许有效 HTTPS（scheme https、host 非空、无 userinfo）；分类与工具 id 按格式校验且目录内唯一；工具 `category` 必须引用本目录声明的分类。任何 JSON/结构/字段/URL 错误使整份目录无效（fail-fast），但只降级为「该插件不贡献条目」并在插件管理卡片显示原因：插件本体仍为 `ok`，不影响内置工具、其他插件与宿主运行。
- 宿主新增 `lib/plugins/toolbox_catalog.dart`（`ToolboxCatalog.parseJsonText/parseMap` 校验与 `ToolboxPluginCatalog.load` 从插件目录加载）与 `lib/toolbox/toolbox_directory.dart`（`ToolboxDirectory.fromCatalogs`：内置 `ToolboxService.items` + 启用插件目录的只读合并视图）。`PluginService` 在每次 `rescan` 时读取所有已发现且 `PluginStatus.ok` 的 `toolbox` 插件目录（无论启停），暴露 `enabledToolboxCatalogs`（仅已启用）、`toolboxCatalogOf(pluginId)` 与 `toolboxCatalogError(pluginId)`；`setEnabled`/`rescan` 沿用既有 `notifyListeners` 驱动面板重建，因此启用/停用/重扫/删除插件即时生效。核心 `ToolboxService` 仍只含原有内置精选目录，不引入任何图吧静态数据；`tubatu_catalog.dart` 不进入核心。
- 合并与去重：内置分类保持原顺序与描述；插件分类 id 与内置枚举名相同则并入内置分类（不覆盖内置标题/描述），新 id 按插件 id 字典序追加、重复 id 先到先得；条目内置在前，插件条目按插件 id 字典序、目录内顺序追加；工具 id 重复时内置优先、插件之间先到先得（与文件系统/扫描顺序无关的确定性策略）。搜索覆盖名称、摘要、详情、分类标题、标签、厂商、来源徽标与插件显示名。
- 渲染与安全：不新增专区，条目直接进入现有「工具箱 → 查找工具」的分类与搜索结果；行上 `meta` 显示来源徽标（目录 `sourceLabel`，缺省为插件显示名）以及按需的「第三方来源」「开源」「注意」（`risk` 非空时），详情弹层显示来源徽标、厂商、标签、摘要、详情、风险警告条、来源插件名与链接域名。全部文本经 Flutter `Text`/`FyTag`/`FyMono` 纯文本渲染，不解析 HTML/Markdown、不拼接命令或路径；点击条目只打开详情，唯一点击动作「复制官网」/「访问官网」复用 `ToolboxService.openUrl`（仅接受有效 HTTPS，经 `rundll32.exe url.dll,FileProtocolHandler` 交系统默认浏览器打开），目录 schema 没有下载地址、脚本或入口字段，宿主不下载、不安装、不执行任何条目。
- 数据迁移：新增 `plugins/tubatu_toolbox/`：`plugin.json`（协议 v1、id `tubatu_toolbox`、名称「图吧工具箱目录」、版本 1.0.0、`capabilities: ["toolbox"]`、`toolbox.catalog: "toolbox.json"`）、`toolbox.json`（由 `feat/tubatu-toolbox-catalog` 的 `tubatu_catalog.dart` 经临时脚本一次性转换：64 条、7 个分类 `cpu`/`memory`/`gpu`/`storage`/`display`/`stress`/`maintenance`、`sourceLabel: "图吧收录"`；逐条保留名称、分类、厂商、摘要、详情、HTTPS 来源与标签，以及 24 条 `official:false`、1 条 `openSource:true`；分支数据没有独立 risk 字段，风险提示原样保留在 `detail` 中，schema 的 `risk` 供后续插件使用）、`README.md`（用法、来源与第三方声明、无二进制、安全边界）。不包含任何第三方二进制、皮肤、数据库、图标或安装包；基础包与安装包仍不内置任何插件。
- 文档同步：`docs/PLUGIN_PROTOCOL.md`（能力表、`capabilities` 规则、新增「工具箱目录能力」、打包例外、宿主侧实现索引）、`docs/PLUGIN_DEV_GUIDE.md`（概览表、字段速查、新增第 8 节工具箱目录包开发、状态表）、`docs/THIRD-PARTY.md` 与 `README.md` 的来源声明；`plugins/tubatu_toolbox/README.md` 承载插件自身的安装/第三方说明。

**理由**：把目录从核心 Dart 常量改为纯数据插件后，新增/更新第三方工具只需修改 JSON 并重新分发插件包，不必改宿主代码或重新发布宿主；`toolbox` 与 `skin` 同属「无进程、宿主渲染」的内容能力，符合 ADR-018 的插件化与依赖/体积克制。未选择「留在核心静态数据」：虽实现简单、无需安装，但会让核心承担第三方目录维护与版本漂移，并持续扩大编译期枚举与核心代码；保留核心已有 `tbtool`（图吧工具箱官网入口）作为基础推荐即可。也未选择「插件自带 HTML/WebView 目录页」：宿主纯文本渲染 + 固定详情弹层足以覆盖目录需求，避免引入 HTML 注入面与额外渲染依赖。

**权衡**：
- 用户需安装并启用 `tubatu_toolbox` 内容插件后才会看到 64 条目录；基础包默认没有这些条目（与「基础包零插件」一致），未安装时仍可使用内置精选工具与「图吧工具箱」官网入口。
- 目录 fail-fast 可能因单条笔误让整份目录不显示，但插件管理页给出精确原因，且不会崩溃或影响其它来源；作者改 JSON 后重新扫描即可。
- 目录不包含下载链接与自动安装/执行能力，用户仍需自行从厂商页面下载并核对来源、签名或校验值；部分第三方工具风险较高，风险提示主要依赖详情文本（图吧数据没有结构化风险等级），schema 仅提供可选 `risk` 字符串。
- 发布脚本本轮未把 `tubatu_toolbox` 自动打进 Release（`tool/package_release.ps1` 仍只自动构建 csmark_remover 插件包）；该插件可像皮肤包一样直接压缩目录分发，后续如需自动打包再增加纯内容 zip 步骤。
- `capabilities` 解析是公共代码：本分支实现 `toolbox` 消费与纯内容包校验放宽，`chat`/`events` 服务管理与 `skin` 图片渲染仍待实现；与并行分支合并时保留各自的消费者即可，本分支的解析与测试不依赖它们。

**验证**：`flutter analyze --no-pub` 0 error / 0 warning（仅历史 info，共 49 条，含新增 Widget 测试的 material 导入提示）；`flutter test --no-pub` 全量 **160 项通过**（含新增 `test/toolbox_catalog_test.dart` 30 项与 `test/toolbox_plugin_widget_test.dart` 3 项；既有 `test/plugin_registry_test.dart`、`test/toolbox_items_test.dart` 等全部通过）。新增测试覆盖：capabilities 解析/去重/未知能力忽略/非法类型、纯 toolbox 无 platforms 为 ok、纯 skin 无 platforms 为 ok、toolbox+actions 缺 platforms 无效、toolbox+actions 缺入口文件无效、chat 无 platforms 无效、`toolbox.catalog` 形状与路径防逃逸；目录字段/默认值/未知字段忽略/BOM/HTTPS/分类引用/重复 id/非法类型等；内置+插件合并、内置分类并入、确定性去重、搜索覆盖详情/厂商/来源徽标；`PluginService` 加载/来源徽标/启停/持久化停用/自定义目录路径/缺失或无效目录降级/重扫增删与修改/真实仓库插件 `plugins/tubatu_toolbox` 加载出 64 条与 7 个分类且全部 HTTPS；Widget 测试覆盖条目渲染、「图吧收录」徽标、风险「注意」、详情/来源插件名/厂商、停用/重启用/移除后的即时隐藏恢复，以及无效目录时内置分类仍可见且插件管理页显示「工具箱目录不可用」与原因。
