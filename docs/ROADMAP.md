# 路线图

原则：先做成一只能用的桌宠，再用最小的本地功能验证课表是否有用。产品定位是「了解川大课表、又不打扰人的桌面学习搭档」；课程提醒优先于泛化健康提醒。

| 阶段 | 目标 | 主要产出 | 验收标准 | 状态 |
|---|---|---|---|---|
| 0 | 环境验证 | 透明窗口 + 设计系统 + 角色渲染 | 透明、置顶、拖拽、穿透四项在 Windows 全通过 | 已完成（色键透明在 x64/125% 复验通过；点击穿透受控复验通过——样式位与行为均成立，产品上尚未接线启用；见阶段 0 复验记录） |
| 1 | 基本桌宠 | 角色、姿态、气泡、右键 / 触屏长按菜单、设置持久化 | 桌上有只会动、能拖、能藏的角色 | 已完成 |
| 2 | 专注闭环 | 番茄钟、休息提醒、当日统计 | 跑完一轮 25 分钟，角色状态正确变化 | 已完成 |
| 3 | 常驻化 | 托盘、全局热键、开机自启、全屏勿扰 | 全屏时自动消失，退出后恢复 | 已完成 |
| 4 | 面板窗 | 单窗口三形态（桌宠 / 侧边中转抽屉 / 面板） | 托盘打开面板不打断桌宠 | 已完成 |
| 5 | 课表·粘贴 | 校验/预览、自动选周、7 天 × 12 节周视图、今日/下一节提示 | 可导入、纠错、重启恢复；下一节判断经实机验证 | 已完成（周视图与测试已通过；校区时刻已与上游 Bugaoshan 预设逐节交叉验证一致） |
| 6 | 课表·在线 | 统一认证、验证码 OCR、学期/课表读取、凭据安全保存与有限自动续期 | 模拟响应测试与真实账号/校园网手动验证通过；风险提示与 JSON 降级保留 | 已完成 |
| 7 | 工具箱 | 补齐 FOC 常用系统镜像、运行库、软件、显卡驱动、网络诊断与排障命令，并增加桌宠快捷功能 | 来源清晰标注；命令只复制、不执行并标注权限/风险；国际节点不影响国内网络结论；交互手动验证通过 | 已完成 |
| 8 | 收尾 | 打包、许可文本、稳定性与无障碍复查 | 干净机器安装可运行；常见 DPI/多屏场景通过 | 进行中（P0/P1 发布加固、文件粉碎引擎、OFL、打包脚本、安装版与零残留卸载、本地插件体系与去水印插件化、官网介绍页、对话/events/skin 插件能力规范已落地、chat 能力宿主实现（按插件动态出现的「对话」Tab、懒启动、本地历史）与无输入动作已落地；ARM64 分架构打包脚本已落地（待 ARM64 实机验证）；应用内检查更新已落地；x64 透明与点击穿透已复验、江安/望江时刻已与上游交叉验证一致、debug 抽屉黑屏已修复、安装版含插件进程圈定的卸载轮次通过；剩余：干净机实跑与 GitHub Release v0.1.0 发布） |

## 产品方向与执行顺序

特色能力围绕「课表驱动、安静陪伴」：先让用户可靠导入课表并查看本周安排，再依据学期起始日期判断教学周、计算今日下一节，最后接入可关闭的桌宠提醒。课表空档匹配专注时长属于后续增强，默认只建议、不自动启动计时。

阶段 5 分为以下验收切片：

1. 粘贴教务 JSON，给出明确校验结果与导入预览；确认后本地保存，重启可恢复。
2. 由用户设置学期开始日期，按周日为教学周起点自动选择当前周；保留手动切换浏览其他周。课表以 7 天 × 12 节网格展示，并处理同一时段的重叠课程。
3. 结合校区节次时间表计算今日下一节，并在开始前 15 分钟通过桌宠气泡提醒；代码已接入，江安/望江时间表已与上游 Bugaoshan 预设逐节交叉验证一致（2026-12-21，见下方阶段 5 记录）。

### 阶段 5 定向验证记录（2026-12-15）

| 项目 | 结果 |
|---|---|
| 定向测试 | `flutter test --no-pub test/course_timetable_test.dart test/jwxt_schedule_parser_test.dart test/semester_week_test.dart`：12 项通过 |
| 静态分析 | 无 error；38 条 info 级提示 |
| Windows Debug | `flutter build windows --debug --no-pub` 成功 |
| 周视图 | Widget 测试通过：7 天 × 12 节网格、按周筛选与重叠课程显示（滚动后断言） |
| 全量测试 | `flutter test --no-pub`：45 项通过（2026-12-19） |
| 校区时刻核对（2026-12-21） | 与上游 Bugaoshan `lib/models/schedule_config.dart`（main @ 5760c5f）的江安、望江/华西 4-5-3 预设**逐节比对全部一致**：本地 `lib/schedule/course_timetable.dart` 两套 12 节时刻与上游秒级相同（如江安第 1 节 08:15–09:00、望江第 1 节 08:00–08:45）。数据来源即上游移植，等于上游口径复核；在校生若发现某节课与教务处实际作息有出入，欢迎提 issue |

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
| PDF 去水印（历史：2026-12-21 起已迁至 `plugins/csmark_remover/` 成为本地插件，基础包不再随包 worker，见下方「插件体系与去水印插件化」） | 当时：本地 Python + PyMuPDF worker，逐文件输出 NDJSON 进度；随包 `tools/csmark_remover/csmark_remover.exe`，开发期回退仓库脚本 | 当时：`test_csmark_worker.py` 3 项通过；release 实机验证通过（现为 6 项） |
| 急救箱 | Restart Manager 查询占用进程、可结束进程、可绕过回收站强删；系统盘根目录与 Windows/Program Files 等目录拒绝删除 | release 实机验证通过 |
| 文本微工具 | 字数统计、JSON 格式化、时间戳转换、URL 解码 | `test/text_micro_tools_test.dart` 通过；release 实机验证通过 |
| 持久化与稳定性 | 暂存路径重启恢复、失效路径检测、透明与置顶在桌宠/抽屉态保持 | release 实机验证通过 |

验证手册：`docs/VERIFY_DROP_HUB_RELEASE.md`（已按插件化后的流程更新，可作为 release 回归清单逐项执行记录）。

2026-12-21 起 PDF 去水印已是本地插件、基础包不再内置 worker（见下方「插件体系与去水印插件化」）。`tool\package_release.ps1` 默认会自动调用 `plugins\csmark_remover\build_plugin.ps1` 产出插件 zip（`-SkipPlugins` 可跳过）；仅在需要单独构建插件包时才手动运行 `build_plugin.ps1`。

### 近期交互与课表迭代（2026-12-19）

| 项 | 实现 | 验证 |
|---|---|---|
| 桌面端面板重构 | 面板放大至 `1040×740`（按 DPI 工作区收敛），左侧栏收窄为 `132px`；导航顺序为 **课表 → 工具箱 → 专注 → 设置 → 互动说明 → 关于**；顶栏状态角标仅在专注 / 休息 / 暂停时显示「专注中 / 休息中 / 已暂停」，待机时隐藏 | 实机截图确认 |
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
| 许可协议 | 向导新增「许可协议」页：`LicenseFile` 指向 `tool/installer/license.txt`（UTF-8 带 BOM，中文摘要在前、AGPL-3.0 英文原文在后）；顺带删除仓库 LICENSE 尾部初始化时残留的上游 EULA 引用行（指向不存在的 `docs/legal/eula.md`），绿色包与安装包内的 LICENSE 已同步 | 实机查看：中文渲染正常、源码地址识别为链接；未接受时「下一步」置灰，点「我同意」后亮起；查看后退出，安装目录 / 卸载键 / 数据目录均未产生 |

已知项：卸载器启动进程约 4 秒即返回，完整清理由 Inno 的第二阶段在后台继续（本机约 10 秒内结束），外部调用方应等全部进程退出再判定；Inno 自身会在 `%TEMP%` 留下不含产品名的 `is-XXXXXXXXXX-uninstall.tmp`，由它下次运行时清理。本机此前由早期安装包遗留的 `AppListBackup`、`UFH\SHC`、`JumplistData` 条目已在验证中一并清除。

### 插件体系与去水印插件化（2026-12-21）

PDF 去水印（约 69 MB）移出基础包成为首个本地插件；新增通用插件接口与协议（`docs/PLUGIN_PROTOCOL.md`，取舍见 ADR-018），其 worker 构建改为强制 x64 并做 PE 机器类型校验。

| 项 | 实现 | 验证 |
|---|---|---|
| 插件接口 | `lib/plugins/`：`plugin_spec.dart`（清单 fail-fast 解析、`windows-x64` 平台键、entry 路径防逃逸、accepts 匹配）、`plugin_runner.dart`（`--request` 请求文件、stdout NDJSON、取消即 kill）、`plugin_registry.dart`（扫描发现、`plugin.disabled.*` 启停持久化、动作目标匹配、每插件单飞行、退出统一取消） | `test/plugin_registry_test.dart`（16 项）+ `test/plugin_runner_test.dart`（7 项，含后补的 2 项超时单测）= 23 项通过（清单损坏/路径逃逸/平台不匹配/启停恢复/取消与超时等） |
| 管理页 | 工具箱新增「插件管理」页（扫描、打开插件目录、启停、动作按钮、进度与输出目录）；Drop Hub 的去水印按钮改为按插件动作渲染，插件缺失时给安装指引；抽屉 PDF 角标以插件可用为前提 | `flutter analyze` 0 error；`flutter test` 全量通过 |
| 首个插件 | `tool/csmark_remover/` 迁至 `plugins/csmark_remover/`：worker 改为 `--request` 契约（`progress`/`result` 事件），补 `plugin.json`（v1，`clean_pdf_watermark` 动作）；stdout/stderr 显式重配置为 UTF-8（管道下 Python 默认按系统 locale/GBK 编码，宿主收到的中文会乱码）；`import fitz` 改 `import pymupdf` 消除上游弃用警告 | `test_csmark_worker.py` 6 项通过（含空输入与未知协议拒绝） |
| x64 修复 | `build_worker.ps1`：`-PythonExe` 参数，宿主 Python / venv / 产物三级 PE 机器类型校验（非 `0x8664` 即失败并给修复指引），venv 架构不符自动重建 | x64 Python 实测产出 `0x8664` worker；非 PE 输入正确拒绝 |
| 协议端到端 | 独立 Dart 验证脚本走完整链路：真实插件目录清单加载 → 请求文件 → 真实 worker 进程处理真造的水印 PDF → NDJSON 事件 → 产物校验 → `%TEMP%` 无请求文件残留 | 16 项检查全部通过（含中文进度按 UTF-8 解码、stderr 干净、`result.outputs` 指向输出目录） |
| 插件打包 | 新增 `build_plugin.ps1`（单测门禁 → worker 构建 → 组装 → zip + SHA256）；`package_release.ps1` 移除 worker 暂存、默认自动调用 `build_plugin.ps1` 产出插件 zip（`-SkipPlugins` 才跳过），基础包零插件；`SHA256SUMS.txt` 覆盖插件 zip | 产出 `FeiyangPet-Plugin-CsmarkRemover-v0.1.0-windows-x64.zip`（69.14 MB），顶层布局与 plugin.json/exe 位置经脚本断言 |
| 安装版 | `feiyang_pet.iss` 新增 `PluginDataDir`：卸载删数据前圈定关闭插件目录下的进程，防止 worker 占用导致 `%APPDATA%\feiyang` 清理失败 | 2026-12-21 本机 x64 静默安装/卸载轮次（Inno 6.7.3，安装包 12.5 MB / 57 个文件、不含 tools/）：启动已装应用并在插件目录放一个长驻探针进程（`plugins\plugin_probe.exe`，复制自 ping）→ 静默卸载（默认删数据）→ 应用与探针进程均被关闭（**插件目录进程圈定生效**）、安装目录与 `%APPDATA%\feiyang`（含 plugins）消失、卸载键/自启值/开始菜单组无残留；MuiCache 仅剩开发版 build 目录的记账（卸载器按设计不碰便携版/调试版）；`%TEMP%` 残留 Inno 自留 `is-*.tmp`（已知项） |
| 应用内全流程 | 解压插件 zip → 插件管理页重扫描 → 卡片（可用标签/启用开关/动作按钮）→ 启停即时生效（停用置灰动作、重启用恢复）→ 插件页动作按钮经原生文件选择器选 PDF 运行（结果「成功 1,跳过 0,失败 0」+ 打开输出目录）→ Drop Hub 按清单渲染「PDF 去扫描水印 (1)」按钮并运行成功 → 抽屉条目显示「PDF · 点击可去水印」门禁提示 | debug 与 release 双构建实机逐屏截图验证（2026-12-21，x64/125% 缩放）；安装版卸载见上一节「安装版」。 |
| debug 抽屉黑屏（已修复，2026-12-21） | 根因两层，均为 debug 断言中断整帧（release 把断言编译掉了所以正常）：① Flutter 3.50 语义碎片化断言 `!semantics.parentDataDirty`——桌宠↔抽屉「条件切换子树结构」触发 `flushSemantics` 抛异常（语义树被 UIA/读屏客户端开启时命中）；改为**结构恒定**的 `Stack + Positioned + Offstage`，只改位置与可见性。② 潜伏布局 bug：抽屉「添加」按钮内部 Row 含 `Flexible` 却从外层 Row 拿到无界宽度，debug 布局断言再次中断帧；用 `ConstrainedBox(maxWidth: 64)` 给有界约束并让其收缩排版。另：中转站多输出目录不再出现一排同名「打开输出目录」按钮（去重；多目录带目录名，尾名相撞带父目录） | x64/125% 实机：debug 构建右键→打开中转站抽屉正常渲染并往返重复通过、抽屉→面板→Esc 回桌宠正常；release 回归正常；两个不同目录的 PDF 跑去水印后按钮显示「打开 pet-e2e/cleaned」「打开 pet-e2e2/cleaned」。遗留：面板→桌宠切换瞬态有既有 debug 溢出警告（与本次改动无关，未处理）。尝试过但无效并已回退：runner ForceRedraw 通道、FLUTTERVIEW 子窗口 1px 脉冲、禁用 Impeller（Skia 同样复现，非渲染后端问题） |
| 对话能力协议（2026-12-21，仅接口与文档） | 插件协议 v1 追加可选 `capabilities` 字段（首个能力 `chat`）与「对话服务契约」：常驻 stdio NDJSON 双向协议（`ready`/`delta`/`chat_done`/`error`/`fatal` ↔ `chat`/`cancel`）、生命周期（不套用 10 分钟超时；停机先关 stdin、插件须清理子进程、2s 后强杀）、模型/运行时由用户自备；新增 `docs/PLUGIN_DEV_GUIDE.md`（插件开发指南：最小动作插件、对话插件 Python 骨架、llama.cpp 配方、模拟宿主联调脚本、常见坑）；取舍见 ADR-019。宿主实现见下方「对话（chat）插件能力宿主实现」行 | 纯文档自检：示例 JSON/NDJSON 可解析、两份文档事件与字段名一致、相对链接存在；无代码改动 |
| 插件能力规范扩展（2026-12-21，仅接口与文档） | `docs/PLUGIN_PROTOCOL.md` 能力分「进程能力（chat/events，需 entry）」与「内容能力（skin，可无 platforms）」；新增「事件服务契约」（`host_event{name,data,ts?}` ↔ `say{text,durationMs,highlight,allowWhenSilent}`/`error`/`fatal`，v1 承诺 8 个宿主事件：app_start/day_change/focus_*/course_reminder/file_dropped）、「皮肤能力」（`skin.poses.<姿态>={file,dark?}` 10 姿态映射、缺失回退内置、单皮肤激活、素材建议）、动作契约补充「无输入动作」（`accepts` 省略/空 = 命令按钮）；台词包 `lines` 仅登记「暂不规划」；开发指南新增第 6/7 节（事件插件 Python 骨架、皮肤包清单/目录/规格）与状态表；取舍见 ADR-020。**宿主实现（capabilities 解析、事件推送、皮肤渲染、无输入动作按钮）均待做** | 纯文档自检：示例 JSON/NDJSON 可解析、Python 骨架可编译、两份文档事件与字段名一致、相对链接存在；无代码改动 |
| ARM64 分架构打包（2026-12-22，合入 PR #3 并适配） | `package_release.ps1` / `copy_vc_runtime.ps1` / `build_installer.ps1` 支持 `-Architecture auto/x64/arm64`（`PROCESSOR_ARCHITEW6432` 兼容 32 位 PowerShell）；x64 主机请求 arm64 直接拒绝；递归校验 release 目录与暂存目录（含复制后的 VC++ CRT）内 `.exe/.dll` 的 PE Machine（x64 `0x8664` / ARM64 `0xAA64`）；产物名、Inno 宏、`latest.json` URL 按架构生成；ARM64 打包未传 `-SkipPlugins` 报错（插件包目前仅 x64）；新增 `docs/WIN_ON_ARM.md` | x64 主机脚本语法/交叉构建拒绝逻辑复验；**ARM64 原生构建、启动与安装/卸载待 ARM64 实机验证** | `tool/package_release.ps1`、`build_installer.ps1`、`copy_vc_runtime.ps1`、`tool/installer/feiyang_pet.iss`、`docs/WIN_ON_ARM.md` |
| 对话（chat）插件能力宿主实现（2026-12-21，2026-12-22 适配合入 PR #7） | 解析 `capabilities`/纯内容清单并兼容无输入动作；新增 `ChatService`（常驻 stdio NDJSON、流式 delta、取消、120s 看门狗、退出清理 PID 树）与面板「对话」Tab（流式气泡、停止、错误/fatal/崩溃重试、完整历史、可编辑人设、单 Enter 换行/500ms 双 Enter 发送、2–6 行输入、生成中预输入）；模型/运行时不下载（由插件自备），宿主只做通用前端。适配要点：内置 Tab 固定用稳定字符串 id，仅存在已启用且可加载的 chat 插件时通过 `PluginService.hasEnabledCapability("chat")` 动态显示「对话」Tab；移除启动时自动拉起，改为首次打开对话 Tab 才懒启动；对话历史本地持久化（`chat.history`，上限 200 条，可清空）；界面标注「内容由 AI 生成，仅供参考」；纯内容包规则收紧为必须声明已认识的内容能力；插件 stdout 单行限长 256KB | `flutter analyze --no-pub` 0 error/0 warning；`flutter test --no-pub` 全量通过（新增动态 Tab/懒启动/本地历史测试）；作者原 PR 真实 `feiyang_chat v0.6.0` 冒烟记录见 PR | 新增 `lib/plugins/chat_service.dart`、`lib/panel/chat_tab.dart` 与测试；`events`/`skin` 宿主实现仍待做 |
| 应用内检查更新（2026-12-21） | 双源检查：飞扬官网 `/dl/latest.json` 清单 + GitHub Releases 匿名 API（403/429 限流静默降级），取版本最高者；语义化逐段版本比较（忽略 v 前缀与 +build）；启动 8 秒后静默检查（可关、每会话一次、距上次 ≥24h），设置页「更新」区手动检查/自动开关/跳过版本/查看更新（引导下载官网 Setup 直链或发布页，**不自替换文件**）；`lib/core/app_version.dart` 收敛版本常量；`package_release.ps1` 生成 `latest.json` 更新清单 | 取舍见 ADR-021；`test/update_service_test.dart` 12 项（双源取最新/单源降级/限流 403/同版本不提示/自动开关与 24h 节流/手动绕过/跳过版本标记）通过；实机验证见下方「应用内检查更新」节 |

### 官网介绍页（2026-12-20）

`website/` 新增挂在飞扬官网的介绍页：单个 `index.html`（内联样式与脚本）加 `fonts/`、`mascot/`、`img/`，与云上飞扬官网页同一套设计语言，整目录可直接部署。取舍见 `docs/DECISIONS.md` ADR-017，素材说明见 `docs/ASSETS.md`。

| 项 | 实现 | 验证 |
|---|---|---|
| 页面结构 | 状态条、编号导航、Hero、01 她能做什么、02 界面与形态（浅色图纸区，放实机截图）、03 下载与上手、04 关于 | 桌面 1440 / 1280 / 1100、平板 820、手机 390 / 360 六种宽度逐屏截图检查，无横向溢出，导航在 1060 以上完整显示 |
| 界面截图 | v0.1.0 暂存 release 构建在 200% 缩放下实机截取：课表 / 专注 / 工具箱面板，桌宠气泡、右键菜单与抽屉态；透明窗口的色键底已抠除 | 预置的示例课表、教师名与文件名均为虚构；截图完成后已删除临时数据目录 |
| 资源加载 | 6 个 woff2 字体、6 张截图、3 张立绘、内联图标 | 本地服务器日志全部 200 / 304，零 404 |
| 下载与部署 | 页面内下载直链指向自有服务器 `https://pet.feiyang.ac.cn/dl/` 的同名附件（GitHub Release 直链备用）；`og:image` 已为绝对地址 `https://pet.feiyang.ac.cn/img/og.jpg` | 2026-12-21 核对：`website/index.html` 顶部注释与各下载链接一致；部署时把 `build/release/` 的安装包 / 绿色包 / 插件包上传到 `/dl/` |

扩张原则：先验证川大用户的课表闭环，再考虑 ICS/其他学校适配；工具箱优先解决常见 Windows 使用问题，不做软件托管或自动系统修改。非核心重体积功能走本地插件（见「插件体系与去水印插件化」），但插件只做本地手动安装，不规划在线插件市场、养成/签到、账号同步或后台数据采集。对话（本地大模型聊天）以后端插件能力（`capabilities: ["chat"]`）的形式可选提供——宿主已实现通用服务管理与对话界面，但仅在用户自行安装并启用 chat 插件时才动态出现「对话」Tab（懒启动、本地历史）；宿主本体不内置模型、不下载模型、不默认联网。

## 阶段 0 的具体验证项

| 验证项 | 实现 | 风险 |
|---|---|---|
| 透明窗口 | 无边框 + `WS_EX_LAYERED` 色键 + DWM 全客户区扩展；面板态关闭分层 | x64/125% 透明复验通过（2026-12-21）；点击穿透受控复验通过、产品尚未接线启用 |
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

**x64 复验（2026-12-21，Windows 11 x64 125% 缩放，Flutter 3.50.3）**：
- 透明：色键方案在 x64/125% 下桌宠态透明正常（多轮实机截图确认，无黑底/黑框）；面板、抽屉、右键菜单、气泡均正常。冷启动曾偶发一次桌宠面全透明空白（重启即正常，之后多轮未再复现，留观察）。
- 点击穿透（受控实验）：临时在 `setupPetWindow` 里 `+10s → applyClickThrough(true)`、`+70s → applyClickThrough(false)`，测完改动已回退（仓库里穿透尚未接线启用）。实测：扩展样式基准 `0x00080008`（LAYERED|TOPMOST）→ 穿透期 `0x00080028`（+TRANSPARENT）→ 恢复后 `0x00080008`（TRANSPARENT 清零、LAYERED 保留）；穿透期点击桌宠位置无任何反应（被穿透到下层窗口）且画面无破损，恢复后点击恢复正常弹气泡/换姿态。结论：x64 下点击穿透样式与行为均成立。

## 阶段 1 已完成的内容

| 项 | 实现 | 验证 |
|---|---|---|
| 姿态切换 | 右键菜单循环 10 种姿态（站立/微笑/点赞/敬礼/酷/挥手/咖啡/眨眼/生气/震惊），持久化 `pet.pose`（当时版本；现为 8 行菜单 + 姿态子菜单直选） | 咖啡姿态实机确认 |
| 台词风格 | 冷面 / 元气 / 混合 / 关闭，持久化 `pet.tone` | 开场问候随语气变化 |
| 台词库 | `lib/pet/pet_lines.dart`，两种人格各 65 句，按 10 个场景分组 | 不涉及工单/校园事务 |
| 尺寸 | 小 0.8 / 中 1.0 / 大 1.2 | — |
| 待机呼吸 | ±4px、2600ms；系统「减少动态效果」时静止 | 视觉确认 |
| 气泡 | 单击说话，4 秒收起；开场按时段问候；拖动时说一句 | 实机确认 |
| 生成脚本 | `tool/gen_mascot.py` 入库，覆盖 10 姿态 / 1 表情 / 1 立绘，共约 1.06MB（2026-12-21 实测 `--check`：1088.4 KB / 3072 KB 预算） | `--check` 通过 |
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
| 暂停 / 继续 / 结束 | 右键菜单第一项随状态切换（当时版本；现专注控制位于右键菜单第 3 行） | 暂停后时间停住 |
| 时长 | 15 / 25 / 50 分钟循环切换，`pet.focusMinutes` | — |
| 休息 | 默认 5 分钟，专注结束自动进入 | 实机确认 |
| 统计 | 当日轮数与分钟数，跨天自动清零 | `statsRounds=1`、`statsMinutes=1` 落盘 |
| 姿态联动 | 专注强制 `cool`，休息强制 `coffee`，待机跟随用户选择 | 实机确认 |
| 台词联动 | 开始 / 结束 / 休息 / 停止分别取对应场景台词 | 实机确认 |

注意：菜单需紧凑布局才能放进 240×320 的窗口；当前为 8 行上限（每行 36 高），与 AGENTS.md 硬约定一致。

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

> 上表为阶段 4 当时的形态；2026-12-19 面板重构后为 `1040×740`、6 个 Tab（含「互动说明」）、左侧 132px 紧凑侧栏（非 `FyRail`），关于页已移除「后续阶段」区块。

**为什么放弃多窗口**：按原方案接入 `desktop_multi_window 0.2.1` 后，
第二窗口能创建、能设置标题，但 Flutter 视图始终不绘制（白板），
随后整个进程以 `0xC0000005`（访问冲突）退出。两个引擎都起得来（日志里两条
Impeller 初始化），因此判定为插件与当前 Flutter/Impeller 不兼容，而不是我们的
窗口参数问题。继续修需要改插件 C++，风险与收益不成比例。

**单窗口形态的约束**：面板打开时桌宠不可见（同一块窗口）；面板尺寸固定、
不可缩放；拖面板时用 `windowManager.startDragging()`（无边框，靠栏区拖动）。
后续如果要「面板常驻 + 桌宠同时可见」，再评估第二窗口或拆成 WebView 方案。

## 可以砍掉的部分

多宠同屏、皮肤包（2026-12-21 已作为 `skin` 内容能力插件登记规范，宿主未实现）、插件沙箱、系统监控、媒体歌词、系统通知、Linux 支持、后台定时刷新课表。这些都不进 MVP。
