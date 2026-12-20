# 路线图

原则：先做成一只能用的桌宠，再用最小的本地功能验证课表是否有用。产品定位是「了解川大课表、又不打扰人的桌面学习搭档」；课程提醒优先于泛化健康提醒。

| 阶段 | 目标 | 主要产出 | 验收标准 | 状态 |
|---|---|---|---|---|
| 0 | 环境验证 | 透明窗口 + 设计系统 + 角色渲染 | 透明、置顶、拖拽、穿透四项在 Windows 全通过 | 本机透明通过，穿透与 x64 待复验 |
| 1 | 基本桌宠 | 角色、姿态、气泡、右键 / 触屏长按菜单、设置持久化 | 桌上有只会动、能拖、能藏的角色 | 已完成 |
| 2 | 专注闭环 | 番茄钟、休息提醒、当日统计 | 跑完一轮 25 分钟，角色状态正确变化 | 已完成 |
| 3 | 常驻化 | 托盘、全局热键、开机自启、全屏勿扰 | 全屏时自动消失，退出后恢复 | 已完成 |
| 4 | 面板窗 | 单窗口三形态（桌宠 / 侧边中转抽屉 / 面板） | 托盘打开面板不打断桌宠 | 已完成 |
| 5 | 课表·粘贴 | 校验/预览、自动选周、7 天 × 12 节周视图、今日/下一节提示 | 可导入、纠错、重启恢复；下一节判断经实机验证 | 代码完成（周视图与测试已通过；校区时刻待实机核对） |
| 6 | 课表·在线 | 统一认证、验证码 OCR、学期/课表读取、凭据安全保存与有限自动续期 | 模拟响应测试与真实账号/校园网手动验证通过；风险提示与 JSON 降级保留 | 已完成 |
| 7 | 工具箱 | 补齐 FOC 常用系统镜像、运行库、软件、显卡驱动、网络诊断与排障命令，并增加桌宠快捷功能 | 来源清晰标注；命令只复制、不执行并标注权限/风险；国际节点不影响国内网络结论；交互手动验证通过 | 已完成 |
| 8 | 收尾 | 打包、许可文本、稳定性与无障碍复查 | 干净机器安装可运行；常见 DPI/多屏场景通过 | 进行中（P0/P1 发布加固、文件粉碎引擎、OFL、打包脚本、安装版与零残留卸载已落地；本地聊天/Vulkan、签名更新服务器与 DLC、Windows ARM64 构建适配已落地；点击穿透、干净机实跑、江安/望江时刻、ARM64 原生应用与 Adreno/Mali/Arc 实机 Vulkan 待复验） |

## 产品方向与执行顺序

特色能力围绕「课表驱动、安静陪伴」：先让用户可靠导入课表并查看本周安排，再依据学期起始日期判断教学周、计算今日下一节，最后接入可关闭的桌宠提醒。课表空档匹配专注时长属于后续增强，默认只建议、不自动启动计时。

阶段 5 分为以下验收切片：

1. 粘贴教务 JSON，给出明确校验结果与导入预览；确认后本地保存，重启可恢复。
2. 由用户设置学期开始日期，按周日为教学周起点自动选择当前周；保留手动切换浏览其他周。课表以 7 天 × 12 节网格展示，并处理同一时段的重叠课程。
3. 结合校区节次时间表计算今日下一节，并在开始前 15 分钟通过桌宠气泡提醒；代码已接入，江安/望江时间表仍需实机核对。

### 阶段 5 定向验证记录（2026-12-15）

| 项目 | 结果 |
|---|---|
| 定向测试 | `flutter test --no-pub test/course_timetable_test.dart test/jwxt_schedule_parser_test.dart test/semester_week_test.dart`：12 项通过 |
| 静态分析 | 无 error；38 条 info 级提示 |
| Windows Debug | `flutter build windows --debug --no-pub` 成功 |
| 周视图 | Widget 测试通过：7 天 × 12 节网格、按周筛选与重叠课程显示（滚动后断言） |
| 全量测试 | `flutter test --no-pub`：45 项通过（2026-12-19） |
| 校区时刻实测 | 尚未实机核对；当前采用 Bugaoshan 江安、望江/华西预设 |

阶段 6 不是 MVP 前置条件。已评估并向用户说明：统一认证使用 HTTPS，但教务接口使用 HTTP 明文，课表数据和教务会话 Cookie 存在被同网段观察或篡改的风险；用户接受该风险后实施。登录前明确提示，密码仅在用户选择后存入 Windows 凭据管理器，验证码 OCR 在本机运行，保留 JSON 粘贴导入作为失败降级。自动化测试基于模拟响应；真实川大账号和校园网环境已由用户手动验证通过（2026-12-16）。

### 阶段 6 验证记录

| 项目 | 结果 |
|---|---|
| 单元测试 | `flutter test`：12 项通过，包含模拟认证、Cookie 隔离、验证码重试与自动续期上限 |
| 静态分析 | `flutter analyze`：无 error/warning；有 info 级提示（包括 Material 弃用） |
| Windows 构建 | `flutter build windows --release` 成功；debug 产物因旧版应用正在运行而被文件锁定 |
| 真实教务账号 | 用户已在真实账号与校园网环境手动验证，结果正常（2026-12-16） |

### 阶段 7 实现说明

工具箱面向普通用户，补齐 FOC 的系统镜像、常用运行库、实用软件、独立显卡驱动、网络诊断与排障命令入口；第三方镜像/合集会明确标记，不托管安装包。排障命令只复制，不会自动执行，并将管理员权限与系统影响分开标注。网络诊断由用户主动触发，检查固定的校内、国内、镜像站及国际 TCP 节点；国际连接状态不参与国内网络结论。桌宠快捷区复用已有 Provider，提供专注计时切换、今日统计、下一节倒计时、课表跳转、姿态切换与收回桌宠。

实现使用现有 Flutter/Windows 能力，不新增依赖；链接仅允许 HTTPS 并交给 Windows 默认浏览器。网络诊断结果只代表 TCP 连通性，不代表服务、账号或校园网认证状态。剪贴板、默认浏览器及实际网络节点已由用户手动验证通过（2026-12-16）。

| 项目 | 结果 |
|---|---|
| 全量测试 | `flutter test --no-pub`：45 项通过，覆盖工具目录、风险/权限标注、HTTPS 校验、网络诊断、Drop Hub 与周视图 |
| 静态分析 | 无 error/warning；37 条 info（包含 Flutter Material 弃用提示） |
| Windows Debug | `flutter build windows --debug --no-pub` 成功 |
| 剪贴板 / 默认浏览器 / 网络节点 | 用户已在本机手动验证，结果正常（2026-12-16） |

### 附加模块：Drop Hub（拖放中转站）

工具箱内新增的本地文件与文本工具模块，采用单窗口三形态中的侧边抽屉态；状态：**release 版已由用户实机验证通过，功能全部正常（2026-12-19）**。

| 项 | 实现 | 验证 |
|---|---|---|
| 三形态切换 | 桌宠 240×320 → 侧边中转抽屉 520×320（桌宠 240 + 抽屉 280，按屏幕剩余空间朝内侧展开）→ 完整面板 1040×740；抽屉态保持透明与置顶 | release 实机验证：拖入时靠近即展开、收起后回原位 |
| 拖入 | OLE `IDropTarget`（`RegisterDragDrop`）在 `DragEnter` 阶段即时展开抽屉并提示文件数，松手后 `onFilesDropped` 经 MethodChannel 通知 Dart；`WM_DROPFILES` 保留为兼容路径；列表去重，路径写入 `dropHub.stash.v1`，重启恢复 | `test/drop_hub_service_test.dart`：去重、持久化恢复、移除/清空、通道返回值；实机确认 DragEnter 即时展开 |
| 强制复制语义 | `DragEnter` / `DragOver` / `Drop` 与 `DoDragDrop` 只返回 `DROPEFFECT_COPY`，剪贴板 `CF_HDROP` 同时写入 `CFSTR_PREFERREDDROPEFFECT = COPY`；拖入与拖出都不移动源文件 | release 实机验证：同盘拖入、跨应用拖出源文件均未被移动 |
| 拖出 | `DoDragDrop` 提供 `CF_HDROP`，可拖到资源管理器/微信/IDE；支持多选批量拖出 | 实机验证跨应用拖出与多选拖出正常 |
| 免拖拽路径 | 抽屉顶栏「添加」走 `IFileOpenDialog`、「添加剪贴板中的项目」读 `CF_HDROP`；按钮热区 ≥44×44，窗口仅顶部 Grip 可拖动 | 实机验证添加与剪贴板粘贴正常 |
| PDF 去水印 | 本地 Python + PyMuPDF worker，逐文件输出 NDJSON 进度；优先用随包 `tools/csmark_remover/csmark_remover.exe`，开发期回退仓库脚本 | `tool/csmark_remover/test_csmark_worker.py` 3 项通过；release 实机验证通过 |
| 急救箱 | Restart Manager 查询占用进程、可结束进程、可绕过回收站强删；系统盘根目录与 Windows/Program Files 等目录拒绝删除 | release 实机验证通过 |
| 文本微工具 | 字数统计、JSON 格式化、时间戳转换、URL 解码 | `test/text_micro_tools_test.dart` 通过；release 实机验证通过 |
| 持久化与稳定性 | 暂存路径重启恢复、失效路径检测、透明与置顶在桌宠/抽屉态保持 | release 实机验证通过 |

验证手册：`docs/VERIFY_DROP_HUB_RELEASE.md`（用户亲自执行，逐项记录）。

发布前需运行 `powershell -ExecutionPolicy Bypass -File tool\csmark_remover\build_worker.ps1`，把生成的 `build\worker_dist\csmark_remover` 整个目录复制到应用目录的 `tools\csmark_remover`。未打包 worker 时开发版会回退到仓库 Python 脚本（需要本机有 PyMuPDF）。

### 近期交互与课表迭代（2026-12-19）

| 项 | 实现 | 验证 |
|---|---|---|
| 桌面端面板重构 | 面板放大至 `1040×740`（按 DPI 工作区收敛），左侧栏收窄为 `132px`；导航顺序调整为 **课表 → 工具箱 → 专注 → 设置 → 关于**；待机时隐藏顶栏「待机」角标，仅专注中显示「计时中」 | 实机截图确认 |
| 跨行大字课表 | 改用 `Stack` 跨行课程卡片，1–12 节一屏完整呈现，表头附带具体日期；左侧节次横线与右侧网格严丝合缝对齐；支持 `←` / `→` 方向键快速切换上下周 | `weekly_timetable_widget_test.dart` 通过（无渲染溢出） |
| 模块化拆分 | 将原 `panel_view.dart` 按职责拆分为 `panel_view.dart`、`schedule_tab.dart`、`weekly_timetable_grid.dart`、`focus_tab.dart`、`settings_tab.dart`、`about_tab.dart` | `flutter analyze` 0 error |
| 校历与倒计时设置 | 接入内置 `academic_calendar.json`，自动匹配开学日期（显示 `（自动识别）`，按钮改为 `手动选择日期`）；设置页新增 **事件倒计时**：`关闭 / 全部事件 / 考试与假期` 三档切换 | `academic_calendar_test.dart` 通过 |
| 考表在线同步 | 复用教务会话抓取 `/student/examinationManagement/examPlan/index` HTML 并正则解析；离线持久化至 `schedule.exams.v1`；平时收起在课表下方，考试周自动展开 | `exam_info_test.dart` 通过；真实教务账号实机拉取成功 |
| 登录与关于页精简 | 「登录教务系统」区精简紧凑，JSON 粘贴改为单行输入框并补充 4 步导出指引；关于页移除进度区块与 `STAGE` 标签，补充 GitHub 仓库信息 | 实机验证通过 |

### 安装版与零残留卸载（2026-12-20）

Windows 安装版用 Inno Setup 6.7.3 编译（`tool/installer/feiyang_pet.iss`）。`tool/package_release.ps1` 现在依次产出绿色 ZIP、安装包，并重写覆盖两者的 `SHA256SUMS.txt`；两种包都随带 VC++ 运行库。取舍与踩坑见 `docs/DECISIONS.md` ADR-016。

| 项 | 实现 | 验证（本机 Windows 11 ARM64 build 26300，静默安装 / 卸载） |
|---|---|---|
| 安装 | 仅当前用户、免管理员，装到 `%LOCALAPPDATA%\Programs\Feiyang Pet`；简体中文向导；可选桌面快捷方式 | 静默安装约 14 秒，194 个文件落盘；交互向导截图确认中文与图标正常 |
| 程序文件与快捷方式 | 交给 Inno 安装日志精确删除，不用通配符清空 `{app}` | 安装目录、开始菜单组、卸载键在两种卸载模式下均消失 |
| 关闭占用进程 | 只圈定安装目录：先 `WM_CLOSE` 让应用正常退出，面板态补发一次，仍不退出才强制结束 | 带窗口、无窗口两个占位进程均被关闭；同名的开发版进程未受影响 |
| 注册表记账 | 自启值（仅在指向本次安装时删）、`MuiCache`、兼容性助手、`FeatureUsage`、`JumplistData`、托盘设置、`UFH\SHC`、`AppListBackup` | 保留数据模式 6 轮、删除数据模式 3 轮后，全 HKCU 搜索安装路径与安装包路径均无匹配；开发版自身的记账条目与其他 15 个应用的备份条目原样保留 |
| 异步补写的备份 | 卸载一开始就删快捷方式，再轮询等待系统补写的「磁贴已移除」记录（上限 5 秒） | 监测到该记录在快捷方式删除后约 4 秒写入，随后被清除；未处理时它会残留到下次 |
| 本地数据 | 交互卸载询问是否删除（默认删）；静默卸载默认删，`/KEEPDATA=1` 保留 | 删除模式：`%APPDATA%\feiyang`、`%TEMP%\feiyang_tray.ico`、凭据 `FeiyangPet.SCU.Schedule` 全部清除（备份后实测并已还原）；保留模式三者原样 |
| VC++ 运行库 | `msvcp140.dll`、`vcruntime140.dll`、`vcruntime140_1.dll` 应用本地部署 | 安装后 3/3 落盘，均为 x64 且微软签名有效；干净机实跑待验 |

已知项：卸载器启动进程约 4 秒即返回，完整清理由 Inno 的第二阶段在后台继续（本机约 10 秒内结束），外部调用方应等全部进程退出再判定；Inno 自身会在 `%TEMP%` 留下不含产品名的 `is-XXXXXXXXXX-uninstall.tmp`，由它下次运行时清理。本机此前由早期安装包遗留的 `AppListBackup`、`UFH\SHC`、`JumplistData` 条目已在验证中一并清除。

### 图吧工具目录与可选 DLC（2026-12-20）

| 项目 | 结果 |
|---|---|
| 图吧目录整合 | 基于图吧工具箱 2026.08 官方安装包（MD5 `b5b1e170f50f192a647824e8a3126df2`，innounp 解包）整理 64 款工具；保留原有 4 个分类，新增处理器、内存、显卡、硬盘、显示与外设、烤机与综合检测、系统维护 7 个分类，直接进入现有「查找工具 / 工具分类」与搜索；合计 85 款工具、11 个分类。每条带「图吧收录」、用途、详情、风险提示与 HTTPS 来源；不设独立专区、不捆绑第三方二进制 |
| 图吧 DLC | 64 款工具按 7 个可选资源包（处理器/内存/显卡/硬盘/显示外设/烤机/系统维护）从更新服务器按需下载，安装到应用数据目录 `dlc/<pack-id>/`；安装后在对应工具详情里「启动本机工具」，可单独卸载 |
| 验证 | `toolbox_items_test.dart` 覆盖分类、搜索（含详情）、唯一 ID 与来源链接；`tubatu_toolbox_widget_test.dart` 验证分类页、搜索与 CPU-Z 详情；全量测试见下 |

### 签名更新服务器、DLC 与热更新（2026-12-20）

| 项目 | 结果 |
|---|---|
| 更新协议 | 新增 `lib/update/`：Ed25519 签名清单（`/api/update/<platform>/stable.json`）与 DLC 目录（`/api/dlc/catalog.json`），客户端内置公钥验签、SHA-256 校验、安全解压（拒绝路径穿越）与待应用状态持久化；热更新包只替换应用文件，保留 `tools/`、`dlc/` 与 `%APPDATA%` 用户数据 |
| 更新服务器 | 新增 `server/update_server.py`（纯 Python 标准库、只读、支持 HEAD/Range 与 `/models` 模型目录、平台化健康检查）与 `server/publish_release.py` 发布工具（重签清单、生成绿色/热更新包、DLC zip）；`server/README.md`、`DEPLOY_PROMPT.md` 记录部署与重新发布步骤；PyInstaller 打包为 `FeiyangUpdateServer.exe`。大模型 DLC 放共享目录 `model_dir`，不复制到服务器系统盘 |
| 多架构通道 | 客户端按 `Abi.current()` 访问 `windows-x64` / `windows-arm64` 清单，下载对应架构 zip 并校验 `version.json.platform`；`publish_release.py --platform windows-arm64 --update-only` 输出 ARM64 热更新；服务器按需返回 `updateArm64` |
| 热更新可靠性 | 修复 PowerShell 5.1 detached 启动静默失效（改用 `cmd.exe /d /c start "" /b powershell.exe ...`，真实路径含空格测试通过）；修复更新退出绕过清理导致 `flutter_windows.dll` 原生崩溃（`WindowService` 统一 `addBeforeQuitHook`，托盘与更新退出共用幂等清理：保存位置、停止全屏监听/计时器、释放热键与托盘、解除关闭拦截）；旧版已装客户端需手动运行一次新版安装包才能获得修复 |
| 主地址域名化 | 默认主地址 `https://feiyangup.misakamikoto.com.cn`（Cloudflare 命名隧道 `misaka` 的 ingress `feiyangup → 127.0.0.1:8787`，在服务器 `D:\MisakaServer\cloudflared-named.yml` 配置；仅重启 cloudflared，不动 Caddy/MisakaServer/端口与防火墙）；旧默认 `http://192.168.10.35:8787` 启动时自动迁移并持久化，自定义地址保持不变；公网 DNS/HTTPS、签名清单、热更新与 DLC Range 均验证通过，`https://misakamikoto.com.cn/` 保持正常。公网只读服务建议配合 Cloudflare Access/WAF/限速 |

### 本地聊天小模型、Vulkan 与 Windows ARM64（2026-12-20）

| 项目 | 结果 |
|---|---|
| 聊天模型 DLC | 新增「聊天」页与 `lib/chat/`：Gemma 4 E4B（多模态）、Gemma 3 4B（多模态）、Gemma 3 1B（轻量纯文本）；模型与 `llama.cpp b13418` 运行时作为签名 DLC 下载、SHA-256 校验、流式解压（上限 16 GiB，模型读取不整包进内存），仅监听 `127.0.0.1` 随机端口；Gemma 3 1B 清单 `supportsVision=false`，UI 明确禁用图片；Gemma 4 请求带 `chat_template_kwargs.enable_thinking=false`。支持自定义前置性格（最多 2000 字，本机保存，恢复默认）、图片选择（JPG/PNG/WebP/BMP，12 MB 上限）与卸载释放空间 |
| Vulkan 与回退 | 2026.12.1 三款 DLC 各内置 `x64-cpu` / `x64-vulkan` / `arm64-cpu` / `arm64-vulkan` 四套官方运行时，GGUF 共用；默认 `Vulkan：自动`：按当前架构优先同架构 Vulkan（`--list-devices` 探测、`-ngl 99 -fa auto --device VulkanN --split-mode none --main-gpu 0 -np 1`），无设备/驱动缺失/加载失败自动回退同架构 CPU，并可切 `Vulkan：关`；就绪状态显示实际运行时与 GPU 名；`FEIYANG_CHAT_VULKAN_DEVICE` 可指定多 GPU；绝不跨架构运行 |
| 实测与边界 | 本机 x64 实测：RTX 5080 上 Gemma 3 1B/3 4B/4 E4B 文本与多模态图片推理通过（1B Vulkan 生成约 319 tok/s，CPU 约 55 tok/s）；AMD Radeon 610M 上 1B Vulkan 通过（约 24 tok/s，弱核显慢于 CPU，故保留纯 CPU 开关）；删除 Vulkan DLL 自动回退 CPU；三款新 DLC 自动 Vulkan 端到端下载/解压/加载/对话/卸载通过。**未实机验证**：ARM64 原生应用、ARM64 PDF worker、Snapdragon Adreno / ARM Mali / Intel Arc 的 Vulkan 实际驱动与性能 |
| 整程序 ARM64 与发布 | `tool/package_release.ps1`、`tool/build_installer.ps1`、`tool/copy_vc_runtime.ps1` 支持 `-Architecture auto/x64/arm64`，原生构建校验 app/engine/PDF worker PE 架构（0x8664/0xAA64），`tool/csmark_remover/build_worker.ps1 -Python` 支持 ARM64 Python（PyMuPDF/PyInstaller 均有 win_arm64 wheel）；`tool/installer/feiyang_pet.iss` 按 `/DMyArch*` 输出 `...-windows-x64-Setup.exe` / `...-windows-arm64-Setup.exe`；x64 宿主请求 arm64 直接拒绝（Flutter 3.50.3 无原生 ARM64 交叉 AOT），完整步骤见 `docs/WIN_ON_ARM.md` |
| 聊天页布局 | 标题/性格与按钮自适应，服务器地址全宽显示；运行时/GPU 状态移到底部信息区；空对话使用 `LayoutBuilder + SingleChildScrollView + ConstrainedBox(minHeight)`，在 1040×740 实际面板、900×780、720×720 下不溢出、不遮挡快捷提问与输入框 |
| 版本与验证 | 版本 `0.5.2+7`；合并上游最新 `main`（保留单实例/异常日志/多屏/安装版等全部改进）后 `flutter analyze --no-pub --no-fatal-infos --no-fatal-warnings` 无 error/warning，全量 `flutter test --no-pub` **124 项通过 + 1 项按环境变量启用的服务器联调跳过**；本分支 `tool\package_release.ps1` 在 x64 主机实跑（绿色 ZIP + `version.json` + Inno 安装包），`-Architecture arm64` 在 x64 宿主被拒绝、Inno arm64 参数语法编译通过；真实后端/公网服务器联调在独立环境通过 |

扩张原则：先验证川大用户的课表闭环，再考虑 ICS/其他学校适配；工具箱优先解决常见 Windows 使用问题，不做软件托管或自动系统修改。本地聊天小模型以可选 DLC 提供、不依赖云端账号；暂不规划养成/签到、账号同步、后台数据采集或插件体系。

## 阶段 0 的具体验证项

| 验证项 | 实现 | 风险 |
|---|---|---|
| 透明窗口 | 无边框 + `WS_EX_LAYERED` 色键 + DWM 全客户区扩展；面板态关闭分层 | 当前设备普通桌宠态通过；点击穿透与 x64 待复验 |
| 置顶 | `setAlwaysOnTop(true)` | 低 |
| 拖拽 | `startDragging()` | 低 |
| 点击穿透 | `win32` 设置 `WS_EX_TRANSPARENT \| WS_EX_LAYERED` | 恢复交互时必须保留 `WS_EX_LAYERED`，只清除 `WS_EX_TRANSPARENT` |

结论直接决定窗口架构：穿透不成立时，退回「小型可穿透区域」或「单窗口双形态」。

### 阶段 0 验证结果（2026-12-14，Windows 11 build 26200）

| 验证项 | 结果 | 证据 |
|---|---|---|
| 透明 | 未通过 | 用户在当前 Windows 11 环境确认多个新构建普通与穿透状态均为黑底；仍需修复 |
| 置顶 | ✅ | `WS_EX_TOPMOST` 置位 |
| 无边框 | ✅ | 无标题栏、无边框 |
| 拖拽 | ✅ | 拖拽后窗口位置 (10,10) → (110,60) |
| 点击穿透 | ✅ | 扩展样式 `0x00000108` → `0x00080128`，8 秒后自动恢复 |
| 穿透时渲染 | ✅ | 加上 `WS_EX_LAYERED` 后画面无破损 |

**踩到的坑**：`window_manager.setBackgroundColor(Colors.transparent)` 在 Windows 使用旧式
Accent Policy，部分 Windows 11 环境仍会显示黑底；透明合成改由
`DwmExtendFrameIntoClientArea` 全客户区扩展尝试负责（当前实机仍失败）。恢复鼠标交互时若同时清除
`WS_EX_LAYERED`，Flutter 透明窗也会变成黑底，因此只清除 `WS_EX_TRANSPARENT` 并保留分层窗口样式。
Flutter 所有应用的窗口类名都是 `FLUTTER_RUNNER_WIN32_WINDOW`，
用 `FindWindow(类名)` 会命中机器上其它 Flutter 应用（实测抓到了 FlClash 的窗口）。
已改为按当前进程 ID 枚举窗口，见 `lib/core/click_through.dart`。

**复测（2026-12-15）**：在本机 Windows 11 ARM64 build 26300、Flutter 3.50.2、Adreno 740 上，
全屏截图确认桌宠外仍是黑色矩形。Skia、提前扩展 DWM、对子视图启用分层、仅 DWM 合成及 Accent Policy
均未消除黑底；相关实验改动已撤回，阶段 0 透明验收仍未通过。

**后续复测（2026-12-15）**：用户确认最新色键候选在当前设备普通桌宠态已透明；移除面板态的分层样式后，用户确认面板明显更流畅。
标准 x64 设备与点击穿透状态尚未用此候选复验。

## 阶段 1 已完成的内容

| 项 | 实现 | 验证 |
|---|---|---|
| 姿态切换 | 右键菜单循环 10 种姿态（站立/微笑/点赞/敬礼/酷/挥手/咖啡/眨眼/生气/震惊），持久化 `pet.pose` | 咖啡姿态实机确认 |
| 台词风格 | 冷面 / 元气 / 混合 / 关闭，持久化 `pet.tone` | 开场问候随语气变化 |
| 台词库 | `lib/pet/pet_lines.dart`，两种人格各 30 句以上，按 9 个场景分组 | 不涉及工单/校园事务 |
| 尺寸 | 小 0.8 / 中 1.0 / 大 1.2 | — |
| 待机呼吸 | ±4px、2600ms；系统「减少动态效果」时静止 | 视觉确认 |
| 气泡 | 单击说话，4 秒收起；开场按时段问候；拖动时说一句 | 实机确认 |
| 生成脚本 | `tool/gen_mascot.py` 入库，覆盖 10 姿态 / 1 表情 / 1 立绘，共 1.09MB | `--check` 通过 |
| 位置记忆 | 拖动停止 500ms 后落盘，启动时恢复并夹回屏幕内 | 拖到 (2038,922)，重启精确恢复 |
| 应用标识 | 数据目录 `%APPDATA%\feiyang\Feiyang Pet` | 已生效 |

**第二个坑（坐标空间）**：`window_manager` 的 `setPosition` / `getPosition` 用逻辑像素，
而 DPI 感知进程里的 `GetSystemMetrics(SM_CXSCREEN)` 返回物理像素。150% 缩放下二者差 1.5 倍，
直接把物理值传给 `setPosition` 会把窗口推到屏幕外（实测窗口跑到 3408,1776）。
必须按 `GetDpiForSystem() / 96` 折算，见 `WindowService._place`。

## 阶段 2 已完成的内容

`FocusProvider` 是纯状态机，不碰 UI；桌宠监听 `consumeEvent()` 决定台词与姿态。

| 项 | 实现 | 验证 |
|---|---|---|
| 阶段 | 待机 → 专注 → 休息 → 待机 | 用 1 分钟时长跑通全流程 |
| 倒计时 | 顶部 `// FOCUS` / `// REST` / `// PAUSED` + mm:ss 等宽数字 | 实机确认 |
| 暂停 / 继续 / 结束 | 右键菜单第一项随状态切换 | 暂停后时间停住 |
| 时长 | 15 / 25 / 50 分钟循环切换，`pet.focusMinutes` | — |
| 休息 | 默认 5 分钟，专注结束自动进入 | 实机确认 |
| 统计 | 当日轮数与分钟数，跨天自动清零 | `statsRounds=1`、`statsMinutes=1` 落盘 |
| 姿态联动 | 专注强制 `cool`，休息强制 `coffee`，待机跟随用户选择 | 实机确认 |
| 台词联动 | 开始 / 结束 / 休息 / 停止分别取对应场景台词 | 实机确认 |

注意：菜单改成 7 行内的紧凑布局，才能放进 240×320 的窗口。

## 阶段 3 已完成的内容

| 项 | 实现 | 验证 |
|---|---|---|
| 托盘 | `tray_manager`，图标由 `08_Chibi_Wink_Smirk` 生成 ICO；左键显示/隐藏，右键弹出菜单含专注与退出 | 初始化无异常 |
| 全局热键 | `Ctrl+Alt+J` 显示/隐藏，`Ctrl+Alt+O` 开始/暂停专注 | 两个热键实机生效 |
| 开机自启 | 写 `HKCU\...\Run`，不申请管理员权限；菜单内开关 | 开关可写注册表 |
| 全屏勿扰 | 前台窗口铺满主屏时自动隐藏，退出全屏恢复 | 用全屏窗口测试：全屏中隐藏、结束后恢复 |
| 用户隐藏与自动隐藏 | 取并集，任一为真即收起；恢复时重新置顶 | — |

**坑：热键注册是静默失败**。`hotkey_manager` 的 Windows 端直接忽略
`RegisterHotKey` 的返回值，被其它程序占用时既不报错也不触发。最初用
`Ctrl+Alt+P` 完全不响应，换成 `Ctrl+Alt+J` 才成功。后续如果换键位，
必须实机验证而不是只看代码。

## 阶段 4 已完成的内容

先说结论：**多窗口方案实测崩溃，按预案退化为单窗口双形态**。

| 项 | 实现 | 验证 |
|---|---|---|
| 面板切换 | 同一个窗口从 240×320 放大到 760×620，居中显示，不再置顶、进任务栏 | 实机截图确认尺寸 1140×930（150% 缩放）且居中 |
| 面板布局 | 左侧 `FyRail` 三段（专注 / 设置 / 关于），右侧 `FyTopBar` + `FyBody`，方格底纹 | 实机截图确认 |
| 专注页 | 大号 mm:ss、24 格进度、开始 / 暂停 / 结束、15/25/50 分段直选、今日轮数与分钟 | 点「开始专注」后进入 RUNNING 并倒计时（24:58） |
| 设置页 | 主题、台词风格、姿态、尺寸、开机自启 | 代码接同一组 Provider，未逐项点击 |
| 关于页 | 角色立绘、快捷键、后续阶段、AGPL 署名 | 实机截图确认 |
| 收回桌宠 | 返回箭头 / Esc，恢复小窗尺寸与上次位置 | 往返实测：360×480 物理（240×320 逻辑）、右下角原位 |
| 位置保护 | 切面板前先落盘桌宠坐标；面板拖动不覆盖桌宠位置 | 代码约束（`onWindowMove` / `_savePosition` 均判断 `_panelMode`） |

**为什么放弃多窗口**：按原方案接入 `desktop_multi_window 0.2.1` 后，
第二窗口能创建、能设置标题，但 Flutter 视图始终不绘制（白板），
随后整个进程以 `0xC0000005`（访问冲突）退出。两个引擎都起得来（日志里两条
Impeller 初始化），因此判定为插件与当前 Flutter/Impeller 不兼容，而不是我们的
窗口参数问题。继续修需要改插件 C++，风险与收益不成比例。

**单窗口形态的约束**：面板打开时桌宠不可见（同一块窗口）；面板尺寸固定、
不可缩放；拖面板时用 `windowManager.startDragging()`（无边框，靠栏区拖动）。
后续如果要「面板常驻 + 桌宠同时可见」，再评估第二窗口或拆成 WebView 方案。


## 可以砍掉的部分

多宠同屏、皮肤包、插件沙箱、系统监控、媒体歌词、系统通知、Linux 支持、后台定时刷新课表。这些都不进 MVP。

### 聊天流式吐字与输入优化 v0.5.3（2026-12-21）

| 项 | 实现 | 验证 |
|---|---|---|
| SSE 流式回复 | 聊天后端改用 `stream: true` + `stream_options.include_usage`，逐行解析 SSE，`delta.content` 每块即时刷新助手气泡；最终写回文本与用时/tokens，中途断开保留正文并标「回答中断」 | `chat_stream_test.dart`、`chat_center_test.dart`；真实 Gemma 3 1B 收到 17 段增量、首段 597 ms、整段 649 ms |
| 输入框优化 | 单按 Enter 换行，500 ms 内快速连按两次 Enter 直接发送；不误吞空白/生成中回车；生成中仍可预输入下一条；发送后立即清空输入与待发图片，失败时恢复 | `chat_ui_widget_test.dart` 新增流式/双回车测试；全量 `flutter test --no-pub` 129 项通过 + 1 项环境跳过 |
| 发布 | 版本 `0.5.3+8`；x64 安装包 `dist\FeiyangPet-Setup-0.5.3.exe` 33,911,466 bytes，SHA-256 `0fb12bbf36574d7c917ca3136ea66be0e2139b179a57649a667cc9c1b23cce3a`；签名热更新 `feiyang_pet-0.5.3-windows-x64-hotupdate.zip` 15,351,246 bytes 已发布到更新服务器 | 待远程部署回执与清单校验后补充 |

### 聊天输入框增大 v0.5.4（2026-12-21）

| 项 | 实现 | 验证 |
|---|---|---|
| 输入框加大 | `FyField` 新增可选 `minLines`；聊天页输入框 `minLines: 2`、`maxLines: 6`，空输入保留两行高度、输入后自动长到最多六行 | `chat_layout_test.dart`、`chat_ui_widget_test.dart` 全部通过；PR 分支全量 `flutter test --no-pub` 129 项通过 + 1 项环境跳过，`flutter analyze` 无 error/warning |
| 版本与发布 | 版本 `0.5.4+9`；本地安装包 `FeiyangPet-Setup-0.5.4.exe` SHA-256 `15732ad1867b197d223e4226df7c43dd6cb73bce24f21640f81803362c175628`；签名热更新 `feiyang_pet-0.5.4-windows-x64-hotupdate.zip` 15,351,669 bytes | 本机已升级并运行 `0.5.4 / build 9`；更新服务器同步与公网验证见产品侧 ROADMAP |
