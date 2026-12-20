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

## ADR-015 发布加固：单实例保护、真正解除占用粉碎与异常兜底

**背景**：首次公开 Release 前的质量审计发现多项隐患：缺乏单实例互斥导致双开互抢热键与配置；`main.cpp` 首帧抢先 `Show()` 产生大窗闪烁；无全局异常日志与透明降级；`DeleteDirectoryRecursive` 未拦截符号链接/目录联接且强删只是简单删除而非解除占用粉碎；`csmark_worker.py` 宽泛匹配 `"cs"` 可能误删批注且 `--console` 弹黑框；开机自启调用 `reg` 子进程且未校验便携版路径变化；多屏与任务栏工作区未按显示器 DPI 独立折算。

**决定**：
- **单实例与防闪烁**：`windows/runner/main.cpp` 使用 `Local\FeiyangPet_SingleInstance_Mutex` 保证单实例，二次启动通过自定义消息 `FeiyangPet_ActivateInstance` 唤起已有窗口；移除 `flutter_window.cpp` 中 `SetNextFrameCallback` 的抢先 `Show()`，完全交由 `window_manager.waitUntilReadyToShow` 控制首次显身。
- **真正解除占用并粉碎**：`windows/runner/drop_hub_channel.cpp` 对路径剥离 `\\?\` / `\\?\UNC\` 前缀后保护系统目录与用户根目录（profile/desktop/documents 根本身），递归操作全面拦截 `FILE_ATTRIBUTE_REPARSE_POINT`（仅移除链接节点本身）；`GetLockingProcesses` 扩展支持目录枚举；`ForceDeletePath` 按「直接粉碎（≤64MB 普通文件单遍零覆写 + 截断）→ 自动结束非系统/非 Explorer 占用进程并等待句柄释放重试 → 可选 `MOVEFILE_DELAY_UNTIL_REBOOT` 重启后删除兜底」执行，返回结构化结果给 Dart 层展示。
- **异常兜底、多屏与系统集成**：新增 `lib/core/app_logger.dart` 并接入 `runZonedGuarded` / `FlutterError.onError` / `PlatformDispatcher.instance.onError` 落盘 `crash.log`（256KB 限容）；透明合成失败降级记录日志而不崩溃；`WindowService` 改为按 `MonitorFromPoint` + `rcWork` + `GetDpiForMonitor` 计算多屏工作区；`AutostartService` 改用 Win32 注册表 API 并校验 exe 路径一致性；`PetShell` 开启 `setPreventClose(true)` 处理面板/桌宠关闭清理。
- **Worker 与打包合规**：`csmark_worker.py` 收紧批注匹配规则避免误删，`build_worker.ps1` 改 `--noconsole`，`DropHubService` 持有进程句柄支持取消与退出清理；补齐 `assets/fonts/OFL.txt`、`AboutTab` 的 `--dart-define=APP_VERSION` 注入与开源致谢，并新增 `tool/package_release.ps1` 一键产出便携 ZIP 与 `SHA256SUMS.txt`。

**权衡**：零字节单遍覆写主要针对机械盘/基础文件粉碎，在 SSD 损耗均衡与日志型文件系统下不能保证物理介质绝对不可恢复；重启后删除需要管理员权限，界面已给出明确提示。

## ADR-016 安装版用 Inno Setup 6，卸载以「Geek / HiBit 扫不出残留」为目标

**背景**：此前只有绿色 ZIP。实机检查发现，一个早期安装包卸载后，Windows 自己记的账（「记住我的应用」备份、开始菜单快捷方式历史、跳转列表等）仍留在注册表里，会被卸载工具扫成残留。

**决定**：
- **安装器**：Inno Setup 6（`tool/installer/feiyang_pet.iss`，由 `tool/build_installer.ps1` 调用，`package_release.ps1` 默认多出安装包并重写 `SHA256SUMS.txt`）。仅当前用户安装、不申请管理员权限，装到 `%LOCALAPPDATA%\Programs\Feiyang Pet`；允许 x64 与支持 x64 模拟的 Windows 11 on ARM。
- **安装目录内不做通配符清空**：程序文件、快捷方式与卸载键交给 Inno 安装日志精确删除。官方文档明确反对清空 `{app}`，用户误装到系统目录时会造成灾难。
- **运行期痕迹由脚本精确清理**：开机自启值（仅在确实指向本次安装时删，避免误伤便携版）；`%APPDATA%\feiyang`、兜底路径 `%TEMP%\feiyang_tray.ico` 与凭据 `FeiyangPet.SCU.Schedule`（交互卸载询问、默认删，静默卸载用 `/KEEPDATA=1` 保留）；系统按 exe 路径记的账（`MuiCache`、兼容性助手、`FeatureUsage`、`JumplistData`、托盘设置，按安装目录前缀匹配）；开始菜单快捷方式历史 `UFH\SHC` 与「记住我的应用」备份列表 `AppListBackup`（JSON 文本，按内容挑出本应用的条目）。
- **关闭进程按安装目录圈定**：先 `WM_CLOSE` 让应用走正常退出流程（保存位置、移除托盘图标、释放热键），面板态补发一次，仍不退出才强制结束；不碰从别处运行的便携版或调试版。
- **随包带 VC++ 运行库**：`msvcp140.dll`、`vcruntime140.dll`、`vcruntime140_1.dll` 以应用本地部署方式随绿色包与安装包分发（`tool/copy_vc_runtime.ps1`），未装过 VC++ 2015-2022 x64 运行库的机器也能直接启动。

**踩到的坑**：
- 官方安装包不再附带简体中文，`ChineseSimplified.isl` 需随仓库带上。
- Inno 写卸载键前会先删掉同名旧键，`[Registry]` 段放不住自定义值，只能在 `ssPostInstall` 补写。
- 开始菜单在快捷方式消失后 2–4 秒才异步补写「磁贴已移除」备份，卸载器一开始就删快捷方式，再轮询等它出现后删除（上限 5 秒）。
- Inno 6.7 的卸载器分两阶段：外部看到的启动进程约 4 秒即返回，真正的清理在隐藏的第二阶段完成，所以清理主体放在 `usUninstall`；调用方必须等全部卸载进程退出再判定结果。

**验证**：本机（Windows 11 ARM64）保留数据与删除数据两种模式共 9 轮静默安装 / 卸载，证据见 `docs/ROADMAP.md`「安装版与零残留卸载」。

**残留的已知项**：Inno 会在 `%TEMP%` 留下 `is-XXXXXXXXXX-uninstall.tmp\_unins.tmp`（卸载器自己的副本，运行中无法自删，Inno 设计为下次运行时清理），目录名不含产品名，卸载工具不会归到本应用；应用本地运行库不随 Windows Update 更新，换工具链版本时需重新打包。

## ADR-017 图吧工具并入现有工具分类，不设专区、不捆绑二进制

**背景**：用户希望把图吧工具箱里的各类工具也整合进飞扬娘，并明确要求放在「查找工具 / 工具分类」页面里，不新增「图吧专区」页面。

**决定**：
- 参照图吧工具箱 2026.08 官方安装包中真实的工具目录与可执行文件版本信息，精选 64 款硬件检测、跑分烤机、外设屏幕与系统维护工具；排除游戏平台下载、加速器、流量卡、检查更新、皮肤编辑器等推广/启动器条目，也排除与现有目录重复的软件。
- 保留原有 4 个分类，新增处理器工具、内存工具、显卡工具、硬盘工具、显示与外设、烤机与综合检测、系统维护 7 个分类，直接进入现有「工具分类」列表与搜索。
- 每个条目使用 `tubatu_catalog.dart` 中的 `_tuba(...)` 构建，自动带「图吧收录」与厂商标签；说明中注明「图吧工具箱 2026.08 收录」。可确认独立官网的给官网 HTTPS 链接，无法确认的以图吧官网作为来源页并标为 `isOfficialSource: false`。
- 不新增独立页面、不打包第三方程序、不自动执行第三方 EXE；仍沿用现有不托管安装包的目录模式。搜索范围补上 `detail`，详情弹窗对第三方来源显示「复制来源链接 / 打开来源页」。

**理由**：满足入口位置与目录丰富度，同时保持原有安全边界与界面结构，避免为 60 多款第三方工具引入逐个下载、版本跟踪或自动启动逻辑。

**权衡与验证**：工具官网、版本与许可会随时间变化，目录需要维护；部分工具（如 DDU、RWEverything、DiskGenius、内存盘、低格/扩容测试）必须在详情中保留风险提示。已用单元测试校验分类、搜索、唯一 ID 与 HTTPS 链接，并用 Widget 测试验证新分类直接出现在工具分类页、点击 CPU-Z 可打开详情。

## ADR-018 热更新用签名清单 + 重启替换助手；图吧工具改成可选 DLC

**背景**：用户需要在自己的局域网 Win10 物理机上运行更新服务器，让客户端可以热更新，并把图吧工具改为可选择的在线 DLC 资源包；安装包本体不捆绑 200MB 以上的第三方工具，也不希望更新时丢失个人数据、PDF worker 或已下载的工具包。

**决定**：
- **服务器**：`server/update_server.py` 是纯标准库只读 HTTP 服务，提供 `/health`、签名更新清单、签名 DLC 目录和 `/files/`（支持 Range/HEAD）。用 PyInstaller 打成 `FeiyangUpdateServer.exe` 单目录包，目标机不需要 Python；`publish_release.py` 与 `pack_specs.json` 负责构建热更新 zip、7 个 DLC zip 与 Ed25519 签名清单。部署到 Mesh 目标机 `DESKTOP-MFTL3N0`（192.168.10.35:8787），共享盘 `Z:`（SMB 192.168.10.1）作为传输通道。
- **签名与完整性**：清单封装为 `{keyId, payload(base64), signature(base64)}`，Ed25519 签名覆盖 payload 原始字节；客户端内置公钥验证后才解析 JSON。zip 下载完成后核对清单中的字节数与 SHA-256，解压时拒绝绝对路径、`..`、盘符和超过 1.5 GiB 的膨胀内容；服务器不托管签名私钥的分发副本，只保存在服务器包 `keys/`。
- **热更新应用**：客户端把 `feiyang_pet-<version>-windows-x64` 热更新 zip 解到应用数据目录 `updates/staging-<version>` 并校验 `version.json`，写 `pending_update.json`。用户点「重启并更新」时启动 PowerShell 助手并退出；助手等待旧 PID 结束，按相对路径备份并覆盖安装目录，成功则重启，失败则回滚并重启旧程序。更新包排除 `tools/` 与 `dlc/`，只替换应用文件。
- **图吧 DLC**：7 个资源包按 7 个新分类打包，zip 内保留图吧 `tools/` 下的相对目录；目录清单包含 `toolId/name/executable`。客户端把资源包装到 `%APPDATA%\feiyang\Feiyang Pet\dlc\<pack-id>\`，读取 `_installed.json` 恢复安装状态，并在工具详情中提供「启动本机工具」和资源包卡片的「卸载」。在线测试类工具没有本地 exe，仍保留来源链接。
- **依赖**：新增 `cryptography`（Ed25519 验签），把已是传递依赖的 `archive`、`crypto` 与 `path` 提升为直接依赖；没有引入网络下载库或新状态管理库，DLC/更新状态使用现有 `provider` 的 `ChangeNotifier`。默认更新服务器地址为 `http://192.168.10.35:8787`，仍可在「关于 → 软件更新」填写覆盖。

**理由**：签名清单避免把服务器地址或明文哈希当作信任根；重启替换助手比在运行中替换 DLL/exe 可靠，并能保留用户数据；DLC 把 200MB 级第三方工具从安装器剥离，仍保持图吧工具直接出现在原有查找分类页。

**代价与验证**：需要维护 Ed25519 私钥与版本号；热更新不是 Live Reload，必须重启一次。局域网 HTTP 无加密，只适用于可信局域网，公网需要前置 HTTPS 反向代理。服务端、签名、下载校验、ZIP 路径穿越、更新助手、DLC 安装/卸载与 UI 均有自动化测试；真实服务器联调覆盖验签、热更新包、DLC 下载安装与卸载。

## ADR-019 本地聊天小模型走签名 DLC + 自带 llama.cpp CPU 运行时；自定义性格用前置 System Prompt

**背景**：用户要在「飞扬娘」里加入聊天小模型，模型从更新服务器以 DLC 拉取、大文件资源放在 Z 盘共享目录；需要支持多模态，并可在 Gemma 4 E4B、Gemma 3 1B 以及后来追加的 Gemma 3 4B 之间选择；还要能自定义聊天性格（用前置提示词实现）。

**决定**：
- **运行方式**：聊天在下载 DLC 的客户端本机 CPU 上运行。每个聊天 DLC 自带 `llama.cpp b13418` 的 Windows x64 CPU 运行时（`runtime/llama-server.exe` + DLL，MIT 许可）及 GGUF 模型；使用 `Q4_K_M` 量化与 4096 上下文，不依赖用户预先安装 Ollama/Python。发布时本机 Ollama 仅用于取得标准 GGUF blob（Gemma 4 E4B `Q4_K_M` + BF16 视觉投影器约 6.07 GB DLC；Gemma 3 4B `Q4_K_M` + F16 投影器约 3 GB 多；Gemma 3 1B `Q4_K_M` 约 0.8 GB + 运行时）。
- **能力边界如实标注**：Gemma 4 E4B 与 Gemma 3 4B 的清单 `supportsVision=true`，支持图片 URL（data URL）与文字；Gemma 3 1B 官方没有视觉权重/投影器，清单 `supportsVision=false`，UI 禁用图片按钮并提示切换到多模态模型。每个包在 `DlcCatalog` 中有 `kind: chat_model` 与 `chat` 元数据（modelId、量化、上下文、serverExe、modelFile、mmprojFile、supportsVision），既有图吧工具包 `kind` 默认为 `tool`，工具箱只展示工具包，聊天页只展示聊天包。
- **资源放 Z 盘**：服务器新增配置 `model_dir`（默认 UNC `\\192.168.10.1\sda1\FeiyangModels`），新增只读路由 `/models/<path>` 并限制根目录；3 个聊天 DLC zip 直接放 Z 盘，不复制到服务器 C 盘。签名目录由 `publisher/publish_release.py --chat-specs ... --chat-assets ... --models-out Z:\FeiyangModels` 生成；工具/热更新文件仍在 `data/files`。
- **大包传输与解压**：`publish_release.py` 对 `.gguf` 使用 ZIP_STORED（已量化，免重复压缩），运行时与其他文件 ZIP_DEFLATED，自动 Zip64。客户端下载仍流式写 `.part` 并校验 SHA-256；`UpdateService._extractZip` 改为 `InputFileStream` + `ZipDecoder.decodeStream` + `OutputFileStream` 逐条流式解压，上限从 1.5 GiB 放宽到 16 GiB，避免把 5GB+ 模型读入内存；解压后校验 `serverExe/modelFile/mmprojFile` 存在才落 `_installed.json`，失败清理 staging。
- **推理进程与生命周期**：`ChatBackend` 抽象（`LlamaChatBackend` 默认实现）启动 `llama-server.exe` 仅绑定 `127.0.0.1` 随机端口，轮询 `/health` 就绪；模型加载失败带日志尾部提示。`ChatCenter` 是应用根 Provider，同一时间只加载一个模型；切换会停止旧进程并清空对话，停止/卸载释放内存；`WindowService.beforeQuit` 钩子确保退出应用/热更新重启前 kill 子进程。请求走 OpenAI 兼容 `/v1/chat/completions`；Gemma 4 发送 `chat_template_kwargs.enable_thinking=false`，避免思考内容占满输出；图片以 data URL 放在 user 消息的 `content` 数组，限制 12 MB 与 JPG/PNG/WebP/BMP。
- **UI 与自定义性格**：面板导航在末尾新增「聊天」Tab（不改既有 Tab 索引），不另建独立模型管理页。聊天页顶部三张模型卡片展示「多模态/仅文本」、量化、上下文、大小、下载进度、加载/停止/卸载；「自定义性格」弹窗写最多 2000 字前置提示词，经 `ConfigProvider.setChatPersonality` 存本机 `chat.personality`；`buildChatSystemPrompt()` 将用户提示词追加在内置身份/中文/图片诚实性 System Prompt 之后作为每条请求的系统消息；留空或恢复默认回到 `ConfigProvider.kDefaultChatPersonality`。聊天历史仅保存在内存，不持久化、不发给更新服务器。
- **依赖与实现手段**：没有新增 Flutter 第三方依赖（沿用 `archive`/`cryptography`/`provider`/`path`）；图片选择在 Windows 上用系统自带 `powershell.exe` 的 WinForms `OpenFileDialog`，避免引入原生文件选择插件；HTTP 使用 `dart:io HttpClient`。服务器仍是纯标准库，PyInstaller 重打包。

**理由**：自带 llama.cpp + 签名 DLC 使客户端零预装、完全离线推理且模型与服务器可独立更新；GGUF 放 Z 盘避免占用服务器 C 盘与安装包体积；把视觉能力写进签名清单能诚实处理 Gemma 3 1B 没有视觉能力的事实，而不是假装多模态；前置提示词实现自定义性格无需微调，可随时改、可恢复默认且完全本地。

**代价与验证**：CPU 推理速度有限（本机 6 线程 Gemma 4 E4B 约十几 token/s，8GB 内存机器上 E4B 可能吃紧，可改选 Gemma 3 4B/1B），首次加载 4B 模型需要数秒到数十秒；当前为非流式返回，长回答要等完整结果；每次只加载一个模型，切换会清空对话。验证覆盖单元/Widget 测试、`llama-server` 真实文本/图片推理、真实服务器签名 DLC 的下载-流式解压-加载-对话-卸载全链路（Gemma 3 1B、Gemma 4 E4B、Gemma 3 4B 均通过），以及 Windows 10 服务器部署与跨主机访问。

## ADR-020 多架构 Vulkan/CPU 推理运行时 DLC 与 Windows ARM64 原生构建策略

**背景**：用户要求提升整个程序的 ARM 适用性（或推出 Win-on-ARM 版本），并特别要求聊天机器人 Gemma 3 1B 针对 Snapdragon Adreno、ARM Mali、AMD Radeon、Intel Arc 做 Vulkan 优化。当前构建机是 AMD Ryzen 9 9955HX（x64）+ RTX 5080 Laptop + Radeon 610M iGPU，没有 ARM64 设备。

**决定**：
- **推理运行时多架构化**：三款聊天 DLC（Gemma 4 E4B / Gemma 3 4B / Gemma 3 1B）升级为 `2026.12.1`，每个 zip 带 `runtime/{x64-cpu,x64-vulkan,arm64-cpu,arm64-vulkan}` 四套官方 `llama.cpp b13418` 运行时（GGUF 模型共用一份）；清单 `chat.runtimes` 带 `{id, arch, backend, label, serverExe}`，保留 `chat.serverExe=runtime/x64-cpu/llama-server.exe` 兼容旧客户端。DLC 体积分别约 6.58GB/3.44GB/0.90GB。已装 2026.12 的客户端用版本+SHA 检测为旧版（`isPackCurrent`），聊天卡片出现「更新并加载」，更新前先停掉旧模型进程，避免目录占用。
- **Vulkan 策略与 GPU 适配**：`currentChatArch()` 用 `dart:ffi Abi.current()` 判定 x64/arm64；`selectChatRuntimes()` 在 `auto` 下返回 `[同架构 Vulkan, 同架构 CPU]`，纯 CPU 模式只给 CPU；绝不跨架构启动 exe。`LlamaChatBackend` 先跑 `llama-server --list-devices` 解析 `VulkanN: <设备名> (<显存>)`，默认选第一块设备（`Vulkan0`，多 GPU 时可用 `FEIYANG_CHAT_VULKAN_DEVICE` 强制），然后以 `-ngl 99 -fa auto --device VulkanN --split-mode none --main-gpu 0 -np 1 -c 4096` 把模型全部层卸载到单块 GPU，避免核显+独显跨卡拆分。探测失败/缺 Vulkan DLL/加载失败或超时自动尝试同架构 CPU，并记录 `fallbackInfo`；聊天页「Vulkan：自动/关」持久化到 `chat.acceleration`，就绪状态显示实际 `Vulkan · Vulkan0 · <GPU>` 或 `CPU · x64/arm64`。Vulkan loader `vulkan-1.dll` 由系统显卡驱动提供，不重复分发。
- **诚实的能力/性能边界**：设备名/显存来自运行时探测，不按厂商写死；所有列出的厂商共走 Vulkan 路径。本机实测：NVIDIA RTX 5080 的 1B 生成 319.1 tok/s（CPU 54.6 tok/s，约 5.8×）；AMD Radeon 610M iGPU 23.6 tok/s，慢于 CPU，因此必须保留纯 CPU 开关；不把特定机器的速度推断为 Snapdragon/Mali/Intel Arc 的结果。该优化面向 Vulkan，不提供 OpenCL/SYCL/OEM 专属后端。
- **更新链路按架构隔离**：`UpdateService` 新增 `platform`（默认 `currentUpdatePlatform()`，x64 host → windows-x64，ARM64 → windows-arm64），按 `/api/update/<platform>/stable.json` 拉清单、按 `...-<platform>.zip` 落包，并校验热更新包 `version.json.platform` 与当前平台一致；`publish_release.py` 新增 `--platform windows-arm64`，写 `data/update/windows-arm64/stable.json` 且只清理同平台旧包；`update_server.py` 增加 `/api/update/windows-arm64/stable.json` 与 `/health.updateArm64`，`--check` 校验存在的 ARM64 清单。该设计不改变现有 x64 地址与行为。
- **整程序 ARM64 适配**：`tool/package_release.ps1`、`tool/build_installer.ps1` 与 `tool/copy_vc_runtime.ps1` 增加 `-Architecture auto|x64|arm64`（默认由 `PROCESSOR_ARCHITECTURE` 决定）；`package_release.ps1` 在原生 ARM64 主机上输出 `build\windows\arm64\runner\Release`、暂存 `FeiyangPet-v<ver>-windows-arm64`、校验 `feiyang_pet.exe` / `flutter_windows.dll` / PDF worker 的 PE Machine（x64=0x8664，arm64=0xAA64）并调用 `copy_vc_runtime.ps1` 复制对应架构 CRT；`build_installer.ps1` 向 `tool/installer/feiyang_pet.iss` 传入 `/DMyArch` / `/DMyArchAllowed` / `/DMyArchMode`，Inno 6.7.4 支持 `arm64` 常量，输出为 `FeiyangPet-v<ver>-windows-arm64-Setup.exe`，x64 输出名保持 `...-windows-x64-Setup.exe`。`tool/csmark_remover/build_worker.ps1` 新增 `-Python`，在 ARM64 主机用 ARM64 Python 构建（PyMuPDF 1.28.2 与 PyInstaller 6.22.3 均有 `win_arm64` wheel）；`package_release.ps1 -Python <ARM64 python.exe>` 会传给 worker 与图标/角色资产检查。Dart/FFI 代码使用指针宽度安全的 `win32`/`IntPtr` API，不引入 x64 假设。
- **不伪造 ARM64 应用程序**：Flutter 3.50.3 的 `flutter build windows` 在 x64 宿主把目标架构固定为 `windows-x64`，本地 SDK 只有 x64 引擎/x64 `gen_snapshot.exe`（`WindowsEngineArtifacts` 只下载宿主架构），Windows 桌面 AOT 只能原生在目标架构主机上构建。因此本机不产出/不命名 ARM64 安装包，脚本对 x64 宿主 `-Architecture arm64` 直接报错并说明；实际 ARM64 构建命令、发布命令与实机复验清单写在 `docs/WIN_ON_ARM.md`。

**理由**：用官方多架构 `llama.cpp` 运行时而不是只编译单一厂商后端，可以让同一份签名 DLC 同时覆盖 x64/ARM64 与 CPU/Vulkan；运行时按架构自动选择、失败回退，避免把错误架构二进制交给系统执行；更新清单按平台隔离可避免 ARM64 客户端误装 x64 热更新。原生 ARM64 应用不能在 x64 构建机可靠 AOT，因此明确区分“已交付的 x64 版本 + ARM64 就绪管线/运行时”与“待在 ARM64 硬件上产出并验证的安装包”，不夸大验证范围。

**代价与验证**：三款 DLC 各增加约 100–130MB 运行时（总计约 10.9GB 于 Z 盘）；Vulkan 首次加载有 shader 开销，弱核显可能慢于 CPU；旧版已安装的 2026.12 DLC 需要重新下载 2026.12.1。自动化与真实 x64 验证：三款新 DLC 自动 Vulkan 全链路下载/流式解压/推理/卸载通过；Gemma 3 1B 在 NVIDIA RTX 5080 与 AMD Radeon 610M Vulkan 实测，移除 Vulkan DLL 自动回退 CPU 实测；单测覆盖运行时排序/旧清单兼容/设备解析/加速开关/旧版更新提示/ARM64 更新通道与跨平台包拒绝。未验证：ARM64 原生应用构建与运行、ARM64 PDF worker、Snapdragon Adreno/ARM Mali/Intel Arc 的真实 Vulkan 驱动与性能、ARM64 热更新应用。需要按 `docs/WIN_ON_ARM.md` 在真实 ARM64 硬件上继续验收。

## ADR-021 更新服务器主地址域名化、热更新可靠性修复与聊天页布局适配

**背景**：更新服务器长期只有局域网地址 `http://192.168.10.35:8787`；用户要求改用主域名 `feiyangup.misakamikoto.com.cn`，并在实际点击「重启并更新」时遇到失败，随后还反馈聊天页在真实面板窗口下运行时/GPU 状态与快捷提问、输入框互相遮挡。

**根因**：
- 域名：`DESKTOP-MFTL3N0` 的 `D:\MisakaServer` 已有 Cloudflare 命名隧道 `misaka` 与 Caddy，但 ingress 只有根域/`www` → `8080`、`pocket` → `3083`，没有 `feiyangup` 规则；Cloudflare DNS 也没有 `feiyangup` 记录。
- 热更新：旧 0.5.0.5 点击更新后在 `flutter_windows.dll` 发生 `0xc0000005/0xc000041d` 崩溃且 `updates` 目录没有 `apply_update.log`/backup。① `Process.start('powershell.exe', ..., mode: ProcessStartMode.detached)` 在 Windows PowerShell 5.1 上静默退出、脚本不执行；② 更新退出直接调用 `WindowService.quit()`，绕过托盘退出的位置保存、热键/托盘/全屏监听清理，插件仍挂着即将销毁的引擎。
- 聊天布局：新增的运行时/GPU 状态独立占用一行，域名变长后标题栏的服务器地址被挤成多行；模型卡片、输入区为固定高度时 `_emptyConversation` 所需高度超过剩余空间，导致状态行覆盖快捷提问与输入框。

**决定**：
- **主地址与迁移**：`ConfigProvider.kDefaultUpdateServerUrl` 改为 `https://feiyangup.misakamikoto.com.cn`；`load()` 将旧默认值 `http://192.168.10.35:8787`（兼容尾斜杠/缺省协议）迁移到新域名并持久化，其他自定义地址保持不变；`normalizeUpdateServerUrl` 的错误示例同步更新。
- **隧道**：在服务器电脑的既有 `D:\MisakaServer\cloudflared-named.yml` 备份后增加 `feiyangup.misakamikoto.com.cn → http://127.0.0.1:8787`（放在 catch-all 前），用既有 `misaka` 隧道创建对应 Cloudflare DNS 路由，仅重启 cloudflared；不改 Caddy/MisakaServer/更新服务器端口与防火墙，保留 `https://misakamikoto.com.cn/` 原有站点。
- **更新助手启动**：`scheduleApplyUpdate` 改用 `cmd.exe /d /c start "" /b powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File <script> <config>`（Dart `ProcessStartMode.detached`），避开 PowerShell 5.1 detached 静默失效；助手脚本的等待旧 PID、备份、复制、回滚、清理 pending 与重启逻辑不变。
- **统一退出清理**：`WindowService` 新增可去重的 `addBeforeQuitHook`；`quit()` 先执行聊天 `shutdown`，再依次执行额外清理钩子（每项 5 秒超时、单项失败不阻塞），最后才 `windowManager.destroy()`。`PetShell` 注册幂等的 `_cleanupBeforeQuit`（取消计时器、停全屏监听与 PDF 取消、保存位置、释放热键与托盘并解除关闭拦截），托盘退出 `_quit` 与热更新退出共用这条路径；托盘退出仍先立即隐藏窗口保持响应。
- **聊天页布局**：标题/性格与按钮自适应（宽度 <620 时按钮另起一行），服务器地址单独占全宽一行；运行时/GPU 状态移到底部信息区（与「仅文本」提示同区），不再占用对话上方空间；`_emptyConversation` 用 `LayoutBuilder + SingleChildScrollView + ConstrainedBox(minHeight)`，空间不足时可滚动而不溢出。

**理由与代价**：域名提供稳定的公网 HTTPS 主地址，隧道在服务器电脑上独立运行，不依赖客户端记住局域网 IP；迁移只替换旧默认值，不覆盖自定义值。`cmd start /b` 是 Windows 自带机制，不引入新依赖；统一退出钩子同时保留托盘退出的快速隐藏与异常兜底。布局调整不改变聊天业务逻辑，仅在高度不足时允许空对话滚动。

**验证**：`test/update_server_default_test.dart` 覆盖默认域名、旧地址迁移持久化、自定义地址保留；`test/apply_update_detached_test.dart` 用真实 detached 启动（路径含空格）验证日志/备份/替换/pending 清理/重启（修复前探测无日志，修复后 2 秒通过）；`test/window_service_quit_test.dart` 验证退出顺序为聊天 shutdown → 托盘/热键清理 → 容错 → window manager destroy；`test/chat_layout_test.dart` 在 1040×740（实际面板）、900×780、720×720 下加载就绪空对话，断言无布局异常且运行时状态、快捷提问可见。合并上游最新 main 后全量 `flutter test --no-pub` 通过。公网 `https://feiyangup.misakamikoto.com.cn/health`、签名清单与 DLC 目录验证通过，Dart 联调测试直接走该域名通过。未做：切换测试使用桌面自动化授权超时，未完成点击式实机更新回归；旧版内嵌的更新助手无法自修，需要手动运行一次新版安装包覆盖安装。

## ADR-022 聊天 SSE 流式吐字与双回车发送

**背景**：聊天后端原先使用 `stream: false`，要等完整 `ChatReply` 返回才一次性追加助手气泡；生成期间用户只能看到「正在思考…」，输入框也在整次请求结束前不可用、发送后不立即清空。

**决定**：
- **后端 SSE 流式**：`LlamaChatBackend.send` 改为 `stream: true` + `stream_options.include_usage`，通过 `utf8.decoder → LineSplitter → ChatStreamAccumulator` 逐行解析 `data:`，`delta.content` 每块即时经 `onDelta` 回调；`reasoning_content` 单独累积，最终无正文时兜底；兼容 content 数组、usage 尾包、注释/keep-alive/坏行与 `[DONE]`；事件空闲 8 分钟超时、非 200 读取 JSON 错误信息转 `ChatException`。
- **中心增量更新气泡**：`ChatCenter.sendMessage` 收到首个非空 delta 即创建助手消息，随后按同 id 替换文本并通知 UI；结束时写回最终 trim 文本与「用时 · tokens」meta。中途断开保留已显示正文并标注「回答中断」，同时显示 `generationError`；生成 token 变化后忽略迟到增量。
- **输入优化**：`ChatTab` 监听输入控制器；单次换行插入记录时间与光标，500ms 内紧接插入第二个换行且两次相邻时移除这两个换行、恢复发送前内容并发送。模型未就绪、生成中或内容为空时不触发双回车发送；生成中仍可先输入下一条；`_send` 在请求前立即清空输入与待发图片，同步校验失败时恢复。首段正文出现后隐藏「正在思考…」行，由助手气泡直接增长。

**验证**：`test/chat_stream_test.dart`（SSE 正文/usage/`[DONE]`、reasoning 兜底、错误事件/坏行）；`chat_center_test.dart` 新增增量更新、结束写 meta、中断保留正文标记；`chat_ui_widget_test.dart` 新增单回车只换行、快速双回车发送并立即清空无空行、流式首段未完成时可见、生成中可预输入；真实 `llama-server` Gemma 3 1B 收到 17 段增量（首段 597 ms、整段 649 ms），文本一致。合并后全量 `flutter test --no-pub` 129 项通过 + 1 项按环境跳过的服务器联调，`flutter analyze --no-pub --no-fatal-infos --no-fatal-warnings` 无 error/warning。

**权衡**：Gemma 4 请求 `enable_thinking=false`，当前直接显示正文流；reasoning-only 解答在流结束后兜底显示。暂不支持中途取消当前回答（仍可停止模型），后续可在 ChatCenter 增加取消令牌并中断 HTTP 流。

## ADR-023 聊天输入框增高

**背景**：聊天输入框此前空着时只有单行高度、最多显示三行，输入长问题时可用空间偏小。

**决定**：`FyField` 增加可选的 `minLines` 参数（默认保持所有既有表单行为不变）；聊天输入框设为 `minLines: 2`、`maxLines: 6`，空输入时保留两行高度，内容增多时自动增大到最多六行。单/双回车发送、生成中可预输入、发送后立即清空与失败恢复逻辑保持不变。

**验证**：`test/chat_layout_test.dart` 在 1040×740、900×780、720×720 下无溢出且输入区可见；`test/chat_ui_widget_test.dart` 全部流式/双回车/多模态测试通过；全量 `flutter test --no-pub` 129 项通过 + 1 项环境跳过，`flutter analyze --no-pub --no-fatal-infos --no-fatal-warnings` 无 error/warning。
