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
| 8 | 收尾 | 打包、许可文本、稳定性与无障碍复查 | 干净机器安装可运行；常见 DPI/多屏场景通过 | 进行中（Windows 安装程序与一键打包已落地；导演交互、说明页与 11 项开关已落地；干净机器安装复验、江安/望江时刻与点击穿透待复验） |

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

### 图吧工具箱目录整合（2026-12-20）

| 项目 | 结果 |
|---|---|
| 数据来源 | 图吧工具箱 2026.08 官方安装包（MD5 `b5b1e170f50f192a647824e8a3126df2`）；用 innounp 2.72.0 解包，读取 `tools/` 实际目录与可执行文件版本信息，整理出 64 款工具 |
| 目录位置 | 不新增独立「图吧专区」；原有 4 个分类保留，新增处理器工具、内存工具、显卡工具、硬盘工具、显示与外设、烤机与综合检测、系统维护 7 个分类，直接进入「查找工具 / 工具分类」页面；合计 85 款工具、11 个分类 |
| 收录原则 | 排除游戏平台下载、加速器、流量卡、检查更新、皮肤编辑器等推广/启动器条目，以及与现有软件区重复的条目；每条带「图吧收录」标签、用途、详情、风险提示与 HTTPS 来源链接，无法确认独立官网的条目链接到图吧官网并标注「第三方来源」 |
| 交互 | 保留现有分类 / 搜索 / 详情结构；搜索覆盖详情文本，可用「图吧」「SMART」「内存时序」等检索；详情对第三方来源显示「复制来源链接 / 打开来源页」。未打包第三方程序，未改变工具箱不托管安装包的边界 |
| 验证 | 新增 3 项目录单测与 1 项 Widget 测试，全量 `flutter test --no-pub` 共 86 项通过；`flutter analyze --no-pub --no-fatal-infos --no-fatal-warnings` 无 error（44 条 info/warning）；Windows Release 构建与载荷校验见下 |

### 发布安装器（2026-12-20）

| 项目 | 结果 |
|---|---|
| 应用构建 | `flutter analyze --no-pub --no-fatal-infos --no-fatal-warnings` 无 error（44 条 info/warning）；`flutter test --no-pub` 86 项全部通过；Flutter 3.50.3 构建 0.2.0 Windows x64 Release 成功（版本号 0.2.0+2） |
| PDF worker | 固定 PyInstaller 6.22.3 + PyMuPDF 1.28.2，3 项单测通过；对含“Scanned by CamScanner”的样例 PDF 运行，NDJSON 报告 `success=1` 并生成 `_clean.pdf`（约 57 MB） |
| 安装包 | Inno Setup 6.7.4 编译 `dist\FeiyangPet-Setup-0.2.0.exe`（33,667,929 bytes，SHA-256 `151ae0da73c700edcba2f8f6bb563593a9b8a386344c703662f03d9a7729c9c4`）；包含 64 款图吧目录数据；随包 87 个文件约 90 MB：Flutter 运行库与数据、`tools\csmark_remover`、VC++ x64 运行库（14.44.35112）、许可文本（含图吧目录归属说明）与 `version.json` |
| 载荷校验 | 用 innounp 2.72.0 解包最终安装包，`{app}` 下 87 个文件与 `build\release\FeiyangPet` 逐一 SHA-256 一致；版本清单为 `0.2.0` / build 2；解包后的 worker `--help` 通过；在本机安全策略限制下预置数据目录后，解包后的主程序可创建并显示窗口 |
| 安装流程验证 | `tool\verify_installer.ps1` 已实现静默安装、快捷方式/自启/卸载登记检查、启动、运行中覆盖安装与卸载保留数据；本机因安全策略拒绝未签名 Inno Setup 进程写桌面、开始菜单与 HKCU，安装按设计回滚（退出码 5），完整的端到端安装流程待在普通 Windows 桌面环境复验 |
| 品牌图标 | 用角色源图生成多尺寸 `windows\runner\resources\app_icon.ico` 与安装向导图片；`python tool\gen_app_icon.py --check` 通过；安装程序与主程序均含图标资源 |

> 本机构建时未开启 Windows“开发人员模式”，`flutter pub get` 在创建插件符号链接时退出；改用与符号链接等价的目录 junction 后以 `-SkipPubGet` 完成分析、测试与构建。普通构建机启用开发者模式后可直接运行一键打包脚本。

### 热更新、本地更新服务器与可选 DLC（2026-12-20）

| 项目 | 结果 |
|---|---|
| 客户端版本 | `0.3.0+3`；新增 `lib/update/`（更新清单/验签/下载校验/解压/重启助手/UpdateCenter/软件更新界面）；「关于 → 软件更新」可保存服务器地址、检查/下载并重启更新；工具箱原查找页新增 7 个可选资源包卡片，安装后工具详情可「启动本机工具」并可卸载 |
| 更新安全 | 清单采用 Ed25519 签名封装（`keyId + payload + signature`，默认 `feiyang-local-v1` 公钥内置）；zip 核对字节数与 SHA-256，解压拒绝绝对路径、`..` 与越界文件；重启助手先等待旧 PID，退出后备份并替换应用文件，失败回滚并重启旧程序；`tools/`、`dlc/` 与用户数据不进入热更新包 |
| 本地服务器 | `server/update_server.py` + PyInstaller 独立 `FeiyangUpdateServer.exe`（onedir，无需 Python）；只读提供 `/health`、`/api/update/windows-x64/stable.json`、`/api/dlc/catalog.json`、`/files/...`（Range/HEAD）与浏览器状态页；`--check` 数据校验通过；`publish_release.py` 生成 0.3.0 热更新 zip（62 文件，14.5 MB）与 7 个 DLC zip（处理器 19.8MB / 内存 9.6MB / 显卡 16.3MB / 硬盘 57.7MB / 显示与外设 1.7MB / 烤机与综合 85.0MB / 系统维护 9.5MB，共约 199.6MB） |
| 服务端验证 | 本机启动真实服务器 exe：`/health` 返回 `status=ok`、`update.version=0.3.0`、`dlcPacks=7`；两份清单 Ed25519 验签通过；`Range: bytes=0-1023` 返回 206 且内容与全量前 1KB 一致；`../`、URL 编码 `..` 路径请求返回 400/404；本机联调测试（`FEIYANG_LIVE_SERVER`）经真实 HTTP 完成验签、DLC 下载安装/读取/卸载、热更新 62 文件下载解压与 pending 校验 |
| 客户端测试 | 新增签名（3）、更新服务（5）、重启助手（1）、更新与 DLC UI（2）以及真实服务器联调（1）测试；全量 97 项通过 + 1 项按环境启用的联调通过；`flutter analyze --no-pub --no-fatal-infos --no-fatal-warnings` 无 error。Widget 测试覆盖 820px 窄面板下更新页/资源包卡片无溢出、Toast 计时、检查更新按钮、已安装资源包从 CPU-Z 详情启动 |
| 新安装包 | Inno Setup 6.7.4 编译 `dist\FeiyangPet-Setup-0.3.0.exe`（33,825,918 bytes，SHA-256 `565df69f0b03b51c9d747e7330c05024aefeefd66f36d0414f0788a18acf191b`）；用 innounp 2.72.0 解包 88 个文件与 `build\release\FeiyangPet` 逐一 SHA-256 一致；版本清单 `0.3.0` / build 3；解包后主程序在预置数据目录后可创建窗口 |
| 服务器交付 | `dist\server\` 含 `FeiyangUpdateServer.exe` + `_internal`、`config.json`、`data`（签名清单+全部 zip）、`keys`、`publish_release.py`/`pack_specs.json`、启动/防火墙/自启脚本、`README.md`、`DEPLOY_PROMPT.md`；`dist\服务器部署提示词.md` 为可直接粘贴的提示词；共用盘 `Z:\FeiyangUpdateServer` 已同步最终版 |
| 服务器部署 | 已部署到 Mesh 机器 `DESKTOP-MFTL3N0`（Win10 Pro 19045 x64，192.168.10.35，用户 Panasonic，8GB 内存）：`C:\FeiyangUpdateServer` 37 文件 / 241,849,997 字节与 Z 盘一致，`--check` 通过；PID 11164 监听 0.0.0.0:8787；`Feiyang Update Server` 防火墙规则（Inbound/Allow/TCP 8787/Domain,Private）与当前用户登录自启快捷方式均生效；17:14:42 从构建机 192.168.10.73 请求 `/health`、`/api/update/windows-x64/stable.json`、`/api/dlc/catalog.json` 均 HTTP 200（`/health` 返回 `status=ok`、update=0.3.0/build 3、dlcPacks=7） |

### 本地聊天小模型、自定义性格与三模型 DLC（2026-12-20）

| 项目 | 结果 |
|---|---|
| 客户端版本 | `0.4.0+4`；面板新增「聊天」Tab（既有 Tab 索引不变）；`lib/chat/chat_service.dart`（`ChatBackend`/`LlamaChatBackend`，本机 `llama-server.exe` 进程管理 + OpenAI 兼容多模态请求）、`chat_center.dart`（模型加载/停止/对话/System Prompt）、`chat_tab.dart`（模型 DLC 卡片、气泡、图片选择、自定义性格弹窗）；面板退出/热更新重启前由 `WindowService.beforeQuit` 停止模型子进程 |
| 三款可选模型 | **Gemma 4 E4B**（多模态，Q4_K_M + BF16 视觉投影器，DLC `chat-gemma4-e4b-2026.12.zip`，6,513,400,437 bytes，SHA-256 `26ec8cd77ccbdf82082745add662760357adb4176b5758a29260935ddf4b745b`）；**Gemma 3 4B**（多模态，Q4_K_M + F16 投影器，`chat-gemma3-4b-2026.12.zip`，3,378,671,944 bytes，SHA-256 `d7d1d21033efc300a92cd88181779587781108832a995fc564af7978465535a2`）；**Gemma 3 1B**（官方仅文本，Q4_K_M，`chat-gemma3-1b-2026.12.zip`，834,466,434 bytes，SHA-256 `ba52b7851863e7179e573f09627f193ab0682ade554310e1ed9017b18190d714`）。每个 zip 自带 `llama.cpp b13418` Windows CPU 运行时（52 个运行时文件）与 `licenses/` |
| 能力边界与自定义性格 | `DlcCatalog` 区分 `kind: tool` 与 `kind: chat_model`（含 `supportsVision/contextLength/quantization/serverExe/modelFile/mmprojFile`）；Gemma 4 E4B / Gemma 3 4B 启用图片按钮并要求选择 JPG/PNG/WebP/BMP（≤12MB）；Gemma 3 1B 禁用图片并提示仅支持文本；`Gemma 4` 请求设置 `chat_template_kwargs.enable_thinking=false` 避免思考占满输出。`ConfigProvider.chatPersonality`（本机 `chat.personality`，最多 2000 字）通过 `buildChatSystemPrompt()` 追加在内置 System Prompt 后随每条对话发给模型，留空/恢复默认回到 `kDefaultChatPersonality` |
| 模型 DLC 打包与 Z 盘 | `server/chat_pack_specs.json` + `publish_release.py --chat-specs/--chat-assets/--models-out` 生成三个聊天 DLC；GGUF 用 ZIP_STORED、运行时用 ZIP_DEFLATED 并自动 Zip64；三个 zip 保存在 `Z:\FeiyangModels`（约 10.5GB，不复制到服务器 C 盘）。服务器新增 `model_dir`（UNC `\\192.168.10.1\sda1\FeiyangModels`）与只读 `/models/...` 路由（Range/HEAD、路径限制在模型目录内）；最终 `catalogVersion=2026.12`、10 个资源包（图吧 7 + 聊天 3），0.4.0 热更新包 15,339,904 bytes / SHA-256 `a919fb41a3a13cc315509724e520b20f77447e63aceb34c3d623237ea06313b9` |
| 大包流式解压 | `UpdateService._extractZip` 改为 `InputFileStream` + `ZipDecoder.decodeStream` + `OutputFileStream` 逐条写盘，解压上限 16 GiB；安装后校验运行时、模型与投影器文件存在。真实从服务器下载并流式解压：Gemma 3 1B（0.83GB）约 10s、Gemma 3 4B（3.38GB）约 64s、Gemma 4 E4B（6.51GB）约 1m51s（含加载、对话、卸载） |
| 自动化测试 | `flutter analyze --no-pub --no-fatal-infos --no-fatal-warnings` 无 error/warning（仅历史 info）；全量 `flutter test --no-pub` **105 项通过 + 1 项按环境变量启用的服务器联调跳过**。新增 ChatCenter 6 项（加载/对话/自定义性格持久化/多模态与纯文本边界/Gemma 3 4B 切换/失败重试/生成中锁定/未安装拒绝）、聊天 UI 2 项（三模型卡片在 720px 内容宽度不溢出、加载 Gemma 3 1B、对话、自定义性格保存并拼入 System Prompt、Gemma 4 图片按钮启用并展示图片气泡）、DLC 流式解压与真实服务器联调 |
| 真实模型与 DLC 验证 | `live_chat_backend_test` 用真实 `llama-server.exe` 运行三模型：Gemma 3 1B 文本回答、Gemma 4 E4B 与 Gemma 3 4B 看图回答（均正确说出绿色方块/红色圆圈/文字 HELLO）；`live_chat_dlc_test` 对真实更新服务器（签名目录+真实 zip）全链路下载→SHA-256→流式解压→加载→文本/图片推理→卸载，三个模型全部通过（日志：`build\live_chat_backend*.log`、`build\live_chat_dlc*.log`）；`live_server_integration_test` 对 0.4.0 服务器验证验签、0.4.0 热更新包（含 pending）、10 个目录项与图吧 DLC 安装/卸载通过 |
| 新安装包 | Inno Setup 6.7.4 编译 `dist\FeiyangPet-Setup-0.4.0.exe`（33,906,092 bytes，SHA-256 `b28ff5d422b94b0ea97641a32525b27d90c6348a8d80ccdd539f6226557f4350`）；innounp 2.72.0 解包 88 个文件与 `build\release\FeiyangPet` 逐文件 SHA-256 一致（缺失 0、多余 0、差异 0），`version.json` 为 `0.4.0`/build 4；解包后主程序在预置数据目录可创建窗口并响应 |
| 服务器包与远程部署 | `dist\server\` / `Z:\FeiyangUpdateServer` 已更新为最终 0.4.0 数据版服务端（新 `model_dir`/`/models/` 源码与重新打包的 `FeiyangUpdateServer.exe`、config、data、publisher、README、`DEPLOY_PROMPT.md`）；0.4.0/三模型 ZIP 已同步 Z 盘并核对大小/SHA-256。`DESKTOP-MFTL3N0` 已完成覆盖升级并重启；17:51 从构建机 192.168.10.73 跨主机验证：`http://192.168.10.35:8787/health` 返回 `status=ok`、`update.version=0.4.0`、`build=4`、`dlcPacks=10`、`chatModels=3`；0.4.0 更新清单与目录 Ed25519 验签通过；三个 `/models/chat-*.zip` 的 Range 请求均返回 206 且 `Content-Range` 总字节数（6,513,400,437 / 3,378,671,944 / 834,466,434）与清单一致；`/files/updates/feiyang_pet-0.4.0-windows-x64-hotupdate.zip` 与 `tb-display` 的 Range 也返回 206；Dart `live_server_integration_test` 针对远端服务器完成 0.3.0→0.4.0 验签、热更新包下载/pending 与图吧 DLC 下载安装/卸载（4 秒通过） |

### Windows ARM64 适配、Vulkan 加速与 v0.5.0（2026-12-20）

| 项目 | 结果 |
|---|---|
| 客户端版本 | `0.5.0+5`；聊天模型多架构运行时、Vulkan GPU 加速与自动回退 CPU；「Vulkan：自动 / 关」开关并显示实际后端/GPU 名称；旧版 DLC 识别为「更新并加载」。客户端热更新按 `windows-x64` / `windows-arm64` 通道隔离并校验 `version.json.platform`；`ChatBackend.fallbackInfo` 记录回退原因 |
| 多架构 Vulkan DLC | 2026.12.1 的三款聊天 DLC 每个内置 4 套官方 `llama.cpp b13418` 运行时（`x64-cpu` 51 个 PE、`x64-vulkan` 52 个、`arm64-cpu` 37 个、`arm64-vulkan` 38 个；全部 PE Machine 审计为 0x8664 / 0xAA64，无混入）：`chat-gemma4-e4b-2026.12.1.zip` 6,579,302,992 bytes（SHA-256 `8c10b14f10526c32b14c5a14b6225194529d89b695866543d96eb69a98b2efe9`）、`chat-gemma3-4b-2026.12.1.zip` 3,444,574,499 bytes（`c27c184ea22701b620bae762d26cadca2de38cacee196d16154a1eb5748ccbc5`）、`chat-gemma3-1b-2026.12.1.zip` 900,368,989 bytes（`09331323eb937464706bab9c3a6cda81e45d7b4bc893eb4ea200fd314853ce3a`）；`catalogVersion=2026.12.1`、10 个资源包（图吧 7 + 聊天 3），Z 盘 `Z:\FeiyangModels` 同步新版 zip |
| Vulkan 策略与真实验证 | 运行时探测 `llama-server --list-devices`；默认 `Vulkan0`，可用 `FEIYANG_CHAT_VULKAN_DEVICE=Vulkan1` 指定；Vulkan 参数 `-ngl 99 -fa auto --device <id> --split-mode none --main-gpu 0 -np 1 -c 4096`。真实 `llama-server` 在本机 NVIDIA RTX 5080（Vulkan0）上运行 Gemma 3 1B / 3 4B / 4 E4B 文本与（多模态）图片回答全部通过，三款 2026.12.1 新 DLC 自动 Vulkan 全链路（下载→SHA-256→流式解压 182 运行时文件→加载→推理→卸载）全部通过；Gemma 3 1B 在 AMD Radeon(TM) 610M（Vulkan1）真实推理通过；删除测试 DLC 的 `ggml-vulkan.dll` 后自动回退 `CPU · x64` 并正常回答 |
| 性能观测（Gemma 3 1B，96 tokens） | CPU x64 6 线程：Prompt 76 ms / 生成 54.6 tok/s / 总 1.82s；Vulkan NVIDIA RTX 5080：Prompt 574 ms / 319.1 tok/s / 总 0.89s（生成约 5.8×）；Vulkan AMD Radeon 610M 弱 iGPU：Prompt 2,057 ms / 23.6 tok/s / 总 6.09s（慢于 CPU，界面保留「Vulkan：关」）。这些是本机驱动下观测值；**Snapdragon Adreno、ARM Mali、Intel Arc 与 ARM64 实机 Vulkan 尚未在对应硬件上验证** |
| ARM64 整程序适配 | `tool\build_installer.ps1` 支持 `-Architecture auto/x64/arm64`，按宿主选择架构、ARM64 VC++ CRT、`build\windows\arm64\runner\Release`、PE 校验（0xAA64）、`version.json.platform=windows-arm64`、Inno `arm64` 参数与输出后缀 `-arm64`；x64 宿主请求 arm64 会明确拒绝（Flutter 3.50.3 无原生 ARM64 交叉 AOT）；`tool\csmark_remover\build_worker.ps1 -Python` 支持 ARM64 Python（PyMuPDF 1.28.2 / PyInstaller 6.22.3 均有 win_arm64 wheel）；安装向导文案改为架构中立 “WINDOWS DESKTOP”；`update_server.py` 支持 `/api/update/windows-arm64/stable.json` 与 `/health.updateArm64`，`publish_release.py --platform windows-arm64 --update-only` 生成 ARM64 热更新；完整步骤见 [WIN_ON_ARM.md](WIN_ON_ARM.md) |
| 自动化测试 | `flutter analyze --no-pub --no-fatal-infos --no-fatal-warnings` 无 error/warning；全量 `flutter test --no-pub` **111 项通过 + 1 项按环境变量启用的服务器联调跳过**；新增聊天运行时排序/旧清单兼容/Vulkan 设备解析（含 Adreno/Mali/Arc/Radeon 样例）/加速开关持久化、CPU 回退标志、旧版 DLC 更新提示、ARM64 更新通道与跨平台包拒绝测试；真实 DLC/后端联调单独启用并全部通过 |
| 最终 x64 安装包 | Inno Setup 6.7.4 编译 `dist\FeiyangPet-Setup-0.5.0.exe`（33,910,732 bytes，SHA-256 `50952c4697f299ff13f1e5dccb96f1eeea15c04c0f295a17a9f02eef777d3bac`）；innounp 2.72.0 解包 88 个文件与 `build\release\FeiyangPet` 逐文件 SHA-256 一致（missing/extra/hashDiff 均 0）；`version.json` 为 `0.5.0`/build 5/`windows-x64`；解包后主程序在预置数据目录可创建并响应窗口 |
| 发布包与远程部署 | 0.5.0 x64 热更新包 `feiyang_pet-0.5.0-windows-x64-hotupdate.zip` 15,341,954 bytes，SHA-256 `62c82dbb74f19e88ed3e7a1e92e4559dee0867813f0d46a4a61996d3a70d3733`；服务器最终包（含新 exe、`/models`、多架构路由、更新清单、2026.12.1 目录、README/DEPLOY_PROMPT/WIN_ON_ARM）同步 Z 盘并升级 `DESKTOP-MFTL3N0`。18:34 从 192.168.10.73 跨主机验证：`http://192.168.10.35:8787/health` 返回 `update.version=0.5.0`、`build=5`、`dlcPacks=10`、`chatModels=3`；x64 更新清单与目录 Ed25519 验签通过（热更新包 15,341,954 bytes / `62c82dbb…d3733`）；catalog `2026.12.1` 含 7 图吧 + 3 聊天（每包四运行时）；三个新版 `/models/chat-*-2026.12.1.zip` Range 均 206 且 `Content-Range` 总字节与清单一致（6,579,302,992 / 3,444,574,499 / 900,368,989）；`/api/update/windows-arm64/stable.json` 按预期 404（尚未发布 ARM64 应用构建）；`live_server_integration_test` 对远端完成 0.5.0 验签、热更新包/pending 与图吧 DLC 安装卸载（5 秒通过） |

### 按键悬停/禁用高亮残留修复 v0.5.1（2026-12-20）

| 项目 | 结果 |
|---|---|
| 用户反馈 | 部分按键出现 bug；进一步确认为很多会随鼠标判定改色的可点击按键出现显示异常 |
| 根因 | `FyButton` 的 `InkWell` 在点击回调里把按钮切到 `busy`/禁用（或异步按钮触发重建）后，不再派发可靠的鼠标松开/移出事件；旧代码在 `onHighlightChanged(false)`/`onHover(false)` 里因 `!enabled` 直接 return，`_pressed`/`_hovered` 残留为 true。即使异步操作结束恢复启用，按钮仍被 `_active` 判定为激活，`_wipe` 停在 1，底色反色且文字由两层裁剪叠加呈现，表现为主按钮/次要按钮/危险按钮卡在高亮、文字反色或半截擦入；图标按钮 `FyIconButton` 与可按行 `FyPressRow` 存在同类状态残留风险 |
| 修复 | `FyButton.didUpdateWidget` 在按钮变为 busy/禁用时立即清除 `_pressed`/`_hovered` 并动画回退；`onHighlightChanged`/`onHover` 始终处理 false（松开/离开），只在禁用时忽略新的高亮进入；`FyIconButton` 禁用时复位 `_active` 且忽略禁用状态下高亮进入；`FyPressRow` 在 `onTap` 变 null 时复位 `_pressed`。不改变任何视觉设计或业务逻辑 |
| 回归测试 | 新增 `test/fy_button_hover_test.dart`：① 悬停 → 点击 → 进入 busy → 移开指针 → busy 恢复，断言高亮层已释放；② 悬停 → 点击后变为禁用 → 重新启用，断言不再残留高亮。修复前用例 1 复现失败（2 个文字层），修复后 2/2 通过；全量 `flutter test --no-pub` **113 项通过 + 1 项按环境变量启用的服务器联调跳过**；analyze 无 error/warning |
| 发布 | 客户端 `0.5.1+6`；x64 安装包 `dist\FeiyangPet-Setup-0.5.1.exe`（33,905,587 bytes，SHA-256 `fcb042dc9e441e1b7941ed2ba3d9670efa9ff3689d94ef7b239ba3d5b9184fac`），innounp 解包 88 个文件与发布目录逐文件 SHA-256 一致，`version.json` 为 `0.5.1`/build 6/`windows-x64`；x64 热更新包 `feiyang_pet-0.5.1-windows-x64-hotupdate.zip` 15,342,257 bytes，SHA-256 `2d45b94f13052c6eadafbf2dcba6f7b95ae9bd7b5aa8fa133f17960d6d6c08ca`；服务器清单更新为 `0.5.1`/build 6（data/update/stable.json 1,199 bytes，SHA-256 `8e2fdf16e911da5dfce1a2d14017d9b7042cba8f524d0f4854acf78be3cbb73b`）；服务器 bundle/Z 盘同步并经逐文件校验（39 个文件，缺失/不一致/多余均 0；修复了 SMB 覆盖小文件未截断导致 stable.json/update_notes 残留旧尾部的问题）；`DESKTOP-MFTL3N0` 已升级，22:21 跨主机验证 `/health` 返回 `update.version=0.5.1`、`build=6`、`dlcPacks=10`、`chatModels=3`，清单验签通过，新热更新 zip Range 206（15,342,257 bytes）、旧 0.5.0 热更新 zip 404、ARM64 清单仍 404，目录仍为 2026.12.1 / 10 包；Dart `live_server_integration_test` 针对远端 0.5.1 在 1 秒内通过；0.5.0 的三模型多架构 Vulkan/CPU 运行时、DLC 与 ARM64 就绪链路保持不变 |

### 更新服务器主地址域名化、热更新修复与聊天布局修复 v0.5.2（2026-12-20）

| 项目 | 结果 |
|---|---|
| 主地址与旧配置迁移 | `ConfigProvider.kDefaultUpdateServerUrl` 改为 `https://feiyangup.misakamikoto.com.cn`；`load()` 将旧默认值 `http://192.168.10.35:8787`（兼容尾斜杠/无协议）迁移到新域名并持久化，其他自定义地址不变；`normalizeUpdateServerUrl` 错误示例同步更新。新增 `test/update_server_default_test.dart` 三项并更新 `update_ui_widget_test` 默认值断言 |
| 域名与隧道（服务器电脑） | 只读排查确认 `DESKTOP-MFTL3N0` 的 `D:\MisakaServer` 已有 cloudflared 命名隧道 `misaka` 与 Caddy，但无 `feiyangup` ingress/DNS；已在 `D:\MisakaServer\cloudflared-named.yml` 增加 `feiyangup.misakamikoto.com.cn → http://127.0.0.1:8787`（备份原配置）并创建 Cloudflare DNS 路由，仅重启 cloudflared（未动 Caddy/MisakaServer/更新服务器/端口/防火墙）。公网 DNS 已由 NXDOMAIN 变为 Cloudflare A 记录；23:04 起 `https://feiyangup.misakamikoto.com.cn/health` 返回 200；原有 `https://misakamikoto.com.cn/`、`www` 仍正常返回 200 |
| 热更新失败根因（逻辑问题） | 用户真实安装 `D:\FeiYangPet\Feiyang Pet` 的 `updates` 下残留 `apply_update.ps1/json` 与 `staging-0.5.1` 但没有 `apply_update.log`/backup；Windows 事件日志（只读取证）显示旧 0.5.0.5 在 `flutter_windows.dll` 以 `0xc0000005/0xc000041d` 崩溃且与 `apply_update.json.parentPid` 一致，正常托盘退出无此类事件。① `Process.start('powershell.exe', ..., mode: detached)` 在 PowerShell 5.1 上静默退出、脚本不执行；② 更新退出直接调用 `WindowService.quit()` 绕过托盘退出清理，托盘/热键/全屏监听仍连着即将销毁的引擎导致原生崩溃 |
| 热更新修复 | `scheduleApplyUpdate` 改为 `cmd.exe /d /c start "" /b powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File <script> <config>`（detached），真实探测（路径含空格）下日志/备份/替换/pending 清理/重启全部成功；新增 `test/apply_update_detached_test.dart`（修复前探测 20 秒无日志，修复后 2 秒通过）。`WindowService` 新增可去重 `addBeforeQuitHook`，`quit()` 先执行聊天 shutdown、再执行 PetShell 的 `_cleanupBeforeQuit`（保存位置、停全屏监听、置空并销毁热键/托盘，单项失败不阻塞），最后 `windowManager.destroy()`；`_quit()` 与更新退出共用该路径；新增 `test/window_service_quit_test.dart` 验证调用顺序与容错。CUA 桌面自动化授权超时，未执行点击式实机热更新回归（真实 appdata 已整体备份并恢复，临时 E2E 数据已清理） |
| 聊天页布局修复（用户截图） | 0.5.0/0.5.1 在真实面板窗口出现运行时状态行与快捷提问/输入框重叠：新增的独立状态行压缩了空对话高度，且长域名在左侧标题栏被挤成多行、模型卡与输入区固定高度使空对话溢出。修复：标题/性格与按钮自适应（宽度 <620 时按钮另起一行），服务器地址行改为全宽；运行时/GPU 状态移到底部信息区与纯文本提示并列，不再占用对话上方空间；`_emptyConversation` 使用 `LayoutBuilder + SingleChildScrollView + ConstrainedBox(minHeight)` 居中且空间不足时可滚动，任何高度不溢出。新增 `test/chat_layout_test.dart` 在 1040×740（实际面板）、900×780、720×720 三种尺寸下加载好 Gemma 3 1B 空对话，断言无异常且 `Vulkan · Fake GPU` 状态、快捷提问可见；全量 `flutter test --no-pub` **121 项通过 + 1 项按环境变量启用的服务器联调跳过**；analyze 无 error/warning |
| 发布与远程验证 | 客户端 `0.5.2+7`；x64 安装包 `dist\FeiyangPet-Setup-0.5.2.exe` 33,911,392 bytes，SHA-256 `bfbb34514abb9af7464fa32d13bee627e1b7453bf352ad2b9c640ebb06d0f83b`，innounp 解包 88 文件与发布目录逐一哈希一致，`version.json` 为 `0.5.2`/build 7/`windows-x64`；热更新包 `feiyang_pet-0.5.2-windows-x64-hotupdate.zip` 15,343,640 bytes，SHA-256 `cedd251d2ed79be6907fd6897a5c12ba7005de0f2e6d0ca22a3cf01343370768`；`data/update/stable.json` 1,895 bytes，SHA-256 `225e392d768be3d1c1cf98fad9dad75da65c2c2ffff8b473f9d3fa1ea0bea443`（5 条更新说明）。服务器 `DESKTOP-MFTL3N0` 已升级：`http://192.168.10.35:8787/health` 与 `https://feiyangup.misakamikoto.com.cn/health` 均返回 `update.version=0.5.2`、`build=7`、`dlcPacks=10`、`chatModels=3`；公网域名的更新清单/DLC 目录 Ed25519 验签通过，新热更新包 Range 206（15,343,640 bytes）、旧 0.5.1 URL 404、ARM64 清单 404；Dart `live_server_integration_test` 直接针对 `https://feiyangup.misakamikoto.com.cn` 完成验签、热更新包下载/pending 与图吧 DLC 下载安装卸载（18 秒通过） |

> 注意：已安装 **0.5.1 及更早版本** 的客户端内嵌的是旧的热更新助手启动逻辑，无法靠自身修复；本次需要手动运行一次 `FeiyangPet-Setup-0.5.2.exe` 覆盖安装（保留用户数据与 DLC），之后从 0.5.2 起的后续热更新即可正常工作。0.5.0/0.5.1 的用户请勿再通过旧版「重启并更新」尝试升级到 0.5.2。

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

| 项目 | 结果 |
|---|---|
| 流式回复 | `LlamaChatBackend` 改为 SSE（`stream: true` + `stream_options.include_usage`），`ChatStreamAccumulator` 逐行解析，`delta.content` 每段即时经 `onDelta` 更新助手气泡；结束写回最终文本与用时/tokens，中途断开保留正文并标「回答中断」 |
| 输入交互 | 单按 Enter 换行；500ms 内快速连按两次 Enter 移除两处换行并发送，空白/生成中不误发；生成中可预输入下一条；发送即清空输入与待发图片，同步校验失败恢复；首段正文到达后隐藏「正在思考…」 |
| 自动化 | `chat_stream_test.dart` 2 项、`chat_center_test.dart` 2 项流式测试、`chat_ui_widget_test.dart` 1 项双回车/流式/预输入测试；`flutter analyze --no-pub --no-fatal-infos --no-fatal-warnings` 无 error/warning；全量 `flutter test --no-pub` **126 项通过 + 1 项环境跳过** |
| 真实模型 | `live_chat_backend_test.dart` 在 NVIDIA RTX 5080 Vulkan 上跑 Gemma 3 1B：17 段增量，首段 597 ms、整段 649 ms，拼接文本与最终回复一致 |
| 构建 | `0.5.3+8`，`tool\build_installer.ps1 -Architecture x64 -SkipWorker` 全量检查/测试/Release 构建/Inno 编译成功；`dist\FeiyangPet-Setup-0.5.3.exe` 33,911,466 bytes，SHA-256 `0fb12bbf36574d7c917ca3136ea66be0e2139b179a57649a667cc9c1b23cce3a`；`build\release\FeiyangPet\version.json` 为 `0.5.3`/build 8/`windows-x64` |
| 热更新与部署 | 用更新服务器 venv 的 `publish_release.py --update-only` 重签：`feiyang_pet-0.5.3-windows-x64-hotupdate.zip` 15,351,246 bytes，62 files，SHA-256 `654a398f70fd8bb7…`。首次复制到共享盘的清单尾部残留旧数据（1895 字节）导致服务器解析失败，已用二进制截断重写修复为完整 1603 字节（SHA-256 `d30fd33e19c3dbbf…`），并在 DESKTOP-MFTL3N0 重跑 `finish-deploy-053.ps1` 完成同步与重启。最终验证：公网 `/health` 与 LAN `192.168.10.35:8787/health` 均 HTTP 200、`update.version=0.5.3`、`update.build=8`、`dlcPacks=10`、`chatModels=3`；公网签名清单 1603 字节可解析为 0.5.3/8，公网实际下载热更新 zip 15,351,246 bytes 且 SHA-256 与清单一致；`test/live_server_integration_test.dart` 对公网真实服务器的 Ed25519 验签、热更新下载校验/staging/`version.json` 0.5.3/8 与 DLC 安装卸载全部通过 |
| 本机升级与联调 | 用 `FeiyangPet-Setup-0.5.3.exe` 静默覆盖安装到 `D:\FeiYangPet\Feiyang Pet`，注册表 `DisplayVersion=0.5.3`、安装目录 `version.json` 为 0.5.3/build 8；新进程启动并 Responding；临时本地更新服务器（127.0.0.1:8799，同服务器数据）运行 `test/live_server_integration_test.dart` 通过：真实验签清单 0.5.3/8、下载并校验 15MB 热更新包、写入 staging 并读取 version.json、DLC 安装/卸载全部通过 |

### 聊天输入框增大 v0.5.4（2026-12-21）

| 项目 | 结果 |
|---|---|
| 改动 | `FyField` 增加可选 `minLines`；聊天输入框设为 `minLines: 2`、`maxLines: 6`，空输入保留两行高度、输入后自动增高到最多六行；单/双回车、生成中可预输入、发送即清空逻辑不变 |
| 验证 | `chat_layout_test.dart`（1040×740、900×780、720×720 无溢出）与 `chat_ui_widget_test.dart` 全部通过；构建脚本全量测试 **126 项通过 + 1 项环境跳过**，analyze 无 error/warning |
| 构建与安装 | `0.5.4+9`，`dist\FeiyangPet-Setup-0.5.4.exe` 32.3 MB，SHA-256 `15732ad1867b197d223e4226df7c43dd6cb73bce24f21640f81803362c175628`；已静默升级本机到 `0.5.4 / build 9` 并启动（PID 44992，Responding） |
| 热更新与部署 | 重签 `feiyang_pet-0.5.4-windows-x64-hotupdate.zip` 15,351,669 bytes，SHA-256 `4d77fd8f6ff828d94e869e2bd512adaf4d7d6a84b85ecdf52668d97bd4cedd08`；用二进制删写把完整 1591 字节清单与新 zip 写入共享盘，并由 mesh 派发 DESKTOP-MFTL3N0 运行 `finish-deploy-latest.ps1` 完成同步重启。验证：公网与 LAN `health` 均 HTTP 200、`update.version=0.5.4`、`update.build=9`、`dlcPacks=10`、`chatModels=3`；公网签名清单 1591 字节解码 0.5.4/9，实际下载热更新包 15,351,669 bytes、SHA-256 与清单一致；`test/live_server_integration_test.dart` 对公网真实服务器验签/下载/staging（0.5.4/9）/DLC 安装卸载全部通过 |
