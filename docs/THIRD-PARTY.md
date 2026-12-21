# 第三方与许可

## 本项目的许可

AGPL-3.0，见根目录 `LICENSE`。

## Bugaoshan

- 项目：<https://github.com/The-Brotherhood-of-SCU/Bugaoshan>
- 许可：AGPL-3.0
- 复用范围：教务系统登录、Cookie 会话、课表接口调用与解析（`scu_backend/core`、`scu_backend/zhjw` 的部分文件，以及课程/配置模型；上游分支口径见 `docs/PORTING.md`）、考表 HTML 解析思路（`lib/schedule/exam_info.dart`）与校历资源 `academic_calendar.json`（`assets/academic_calendar.json`）
- 要求：本项目因此以 AGPL-3.0 开源；修改后的源码需按许可提供

Copyright (c) The-Brotherhood-of-SCU 及贡献者。

## CSMarkRemover & PyMuPDF（PDF 去水印工具，随「PDF 去扫描水印」插件分发）

- `crabfeather/CSMarkRemover`：<https://github.com/crabfeather/CSMarkRemover>（MIT 许可）
  - 复用范围：扫描全能王（CamScanner）PDF 水印清理思路与逻辑（`plugins/csmark_remover/csmark_worker.py`）。
- `PyMuPDF`（`fitz`）：<https://github.com/pymupdf/PyMuPDF>（AGPL-3.0 许可）
  - 复用范围：作为本地 PDF 处理 Worker 的底层解析与保存引擎，与本项目同为 AGPL-3.0 开源发布。
- 分发方式：该功能自 2026-12-21 起是本地插件（协议见 `docs/PLUGIN_PROTOCOL.md`），不随基础
  发布包分发；插件 zip 由 `plugins/csmark_remover/build_plugin.ps1` 单独构建。

## 图吧工具箱（工具目录参考，随「图吧工具箱目录」内容插件分发）

- 官网：<https://www.tbtool.cn/>（参考版本：2026.08）
- 参考范围：`plugins/tubatu_toolbox/toolbox.json` 中的分类思路、工具名称、功能说明、风险提示与来源链接，基于图吧工具箱 2026.08 官方安装包中的目录结构与可执行文件版本信息整理；配套说明见 `plugins/tubatu_toolbox/README.md`。
- 分发方式：该目录自 2026-12-21 起是本地内容插件（`capabilities: ["toolbox"]`，协议见 `docs/PLUGIN_PROTOCOL.md`「工具箱目录能力」），不随基础发布包分发；插件只含 `plugin.json`、`toolbox.json` 与说明文件，直接压缩 `plugins/tubatu_toolbox/` 目录即可分发。
- 不包含图吧工具箱或任何第三方工具的程序二进制、皮肤、数据库、图标或安装包；各工具的名称、商标、著作权与许可归原作者或所属公司所有，使用前请阅读对应官网或来源页的说明与许可。
- 本项目与图吧工具箱没有隶属或背书关系；未单列可确认独立官网的条目在目录中统一链接到图吧官网，并标记为「第三方来源」（`official: false`）。工具官网、版本与许可会随时间变化，目录需要维护；部分工具（如 DDU、RWEverything、DiskGenius、内存盘 / 低格工具）的风险提示保留在详情中。宿主只展示目录条目与 HTTPS 外链，不下载、不安装、不执行任何第三方程序。

## 飞扬娘形象初稿致谢

- 画手：**MisakaMikotoOmO**
- GitHub：<https://github.com/Mrwaaaang>
- 个人网站：<http://misakamikoto.com.cn/>
- 抖音：MisakaMikotoOmO
- 说明：飞扬娘形象初稿贡献者；仅限本项目开源语境使用，不构成额外商业授权。

## 云上飞扬（foc_app）自有资产

以下内容为本项目作者的原创作品，随本项目一同以 AGPL-3.0 发布：

- `lib/fy/` 飞扬设计系统
- `lib/mascot/` 角色资产清单、台词库
- `assets/mascot/` 角色插画
- `design/` 角色源图

## 字体

| 字体 | 许可 | 文件 | 版权声明 |
|---|---|---|---|
| Chakra Petch | SIL Open Font License 1.1 | `assets/fonts/chakra-petch-*.ttf` | Copyright 2018 The Chakra Petch Project Authors |
| IBM Plex Mono | SIL Open Font License 1.1 | `assets/fonts/ibm-plex-mono-*.ttf` | Copyright 2017 IBM Corp. All rights reserved. |

SIL OFL 1.1 许可全文及版权声明已随仓库存放于 `assets/fonts/OFL.txt`；运行 `tool/package_release.ps1` 打包 Release 时会自动将 `LICENSE`、`THIRD-PARTY.md` 与 `licenses/OFL.txt` 一并放入发布包。

`website/fonts/` 下的同名 `.woff2` 是这两套字体的 latin 子集，供官网介绍页自托管使用，许可相同。

## 第三方依赖

| 依赖 | 许可 | 用途 |
|---|---|---|
| `window_manager` | MIT | 窗口控制 |
| `win32` / `ffi` | BSD-3-Clause | 点击穿透、Windows 凭据管理器、窗口句柄等原生调用 |
| `provider` | MIT | 状态管理 |
| `shared_preferences` | BSD-3 | 本地设置 |
| `http` | BSD-3 | 教务接口请求 |
| `tray_manager` | MIT | 托盘图标与菜单 |
| `hotkey_manager` | MIT | 全局热键 |
| `path_provider` | BSD-3-Clause | 应用数据目录 |
| `dart_sm` | Apache-2.0 | SM2 密码加密 |
| `scu_ocr_lite` | Apache-2.0 | 本机验证码 OCR |

`scu_ocr_lite` 固定到上游 Git commit `6fa09e88676505e2e55376456c1b7716f07a6112`。其 README 标注 MIT，但仓库内 LICENSE 文件标注 Apache-2.0；以上按 LICENSE 文件记录，分发前应再次核验。
开发期另用 `flutter_lints`（BSD-3-Clause，仅构建期检查，不随产物分发）。

## 安装包构建工具

- **Inno Setup 6**：<https://jrsoftware.org/isinfo.php>（Inno Setup License）
  - 用途：`tool/installer/feiyang_pet.iss` 编译为 Windows 安装程序；仅构建期使用，安装界面保留 Inno Setup 版本标识。
- **简体中文语言文件**：`tool/installer/ChineseSimplified.isl` 取自 Inno Setup 官方仓库 `is-6_7_3` 的社区翻译（`Files/Languages/Unofficial`，维护者 Zhenghan Yang），随仓库原样分发。

## Microsoft Visual C++ 运行库

- 来源：Visual Studio 2022 生成工具附带的可再发行目录 `VC\Redist\MSVC\<版本>\x64\Microsoft.VC143.CRT`
- 文件：`msvcp140.dll`、`vcruntime140.dll`、`vcruntime140_1.dll`
- 复用范围：`feiyang_pet.exe` 动态链接的 C++ 运行库。以应用本地部署方式随绿色包与安装包分发（`tool/copy_vc_runtime.ps1`），使未安装 VC++ 2015-2022 x64 运行库的机器也能直接运行。
