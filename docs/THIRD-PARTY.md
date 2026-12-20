# 第三方与许可

## 本项目的许可

AGPL-3.0，见根目录 `LICENSE`。

## Bugaoshan

- 项目：<https://github.com/The-Brotherhood-of-SCU/Bugaoshan>
- 许可：AGPL-3.0
- 复用范围：教务系统登录、Cookie 会话、课表接口调用与解析（`scu_backend/core`、`scu_backend/zhjw` 的部分文件，以及课程/配置模型）
- 要求：本项目因此以 AGPL-3.0 开源；修改后的源码需按许可提供

Copyright (c) The-Brotherhood-of-SCU 及贡献者。

## CSMarkRemover & PyMuPDF（PDF 去水印工具）

- `crabfeather/CSMarkRemover`：<https://github.com/crabfeather/CSMarkRemover>（MIT 许可）
  - 复用范围：扫描全能王（CamScanner）PDF 水印清理思路与逻辑（`tool/csmark_remover/csmark_worker.py`）。
- `PyMuPDF`（`fitz`）：<https://github.com/pymupdf/PyMuPDF>（AGPL-3.0 许可）
  - 复用范围：作为本地 PDF 处理 Worker 的底层解析与保存引擎，与本项目同为 AGPL-3.0 开源发布。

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

## 在线导入使用的依赖

| 依赖 | 许可 | 用途 |
|---|---|---|
| `window_manager` | MIT | 窗口控制 |
| `win32` / `ffi` | BSD-3 / MIT | 点击穿透、Windows 凭据管理器 |
| `provider` | MIT | 状态管理 |
| `shared_preferences` | BSD-3 | 本地设置 |
| `http` | BSD-3 | 教务接口请求 |
| `dart_sm` | Apache-2.0 | SM2 密码加密 |
| `scu_ocr_lite` | Apache-2.0 | 本机验证码 OCR |

`scu_ocr_lite` 固定到上游 Git commit `6fa09e88676505e2e55376456c1b7716f07a6112`。其 README 标注 MIT，但仓库内 LICENSE 文件标注 Apache-2.0；以上按 LICENSE 文件记录，分发前应再次核验。
