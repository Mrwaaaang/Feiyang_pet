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

## 云上飞扬（foc_app）自有资产

以下内容为本项目作者的原创作品，随本项目一同以 AGPL-3.0 发布：

- `lib/fy/` 飞扬设计系统
- `lib/mascot/` 角色资产清单、台词库
- `assets/mascot/` 角色插画
- `design/` 角色源图

## 字体

| 字体 | 许可 | 文件 |
|---|---|---|
| Chakra Petch | SIL Open Font License 1.1 | `assets/fonts/chakra-petch-*.ttf` |
| IBM Plex Mono | SIL Open Font License 1.1 | `assets/fonts/ibm-plex-mono-*.ttf` |

分发时需要随包附带 OFL 文本。当前尚未加入，列在阶段 8 的收尾项中。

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
