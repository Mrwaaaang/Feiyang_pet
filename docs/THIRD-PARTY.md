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

## 图吧工具箱（工具目录参考）

- 官网：<https://www.tbtool.cn/>（参考版本：2026.08）
- 参考范围：`lib/toolbox/tubatu_catalog.dart` 中的分类思路、工具名称、功能说明与来源链接，基于图吧工具箱 2026.08 官方安装包中的目录结构和可执行文件版本信息整理。
- 不包含图吧工具箱的程序二进制、皮肤、数据库、图标或安装包；各工具的著作权与许可归原作者所有，使用前请阅读对应官网或来源页的说明。
- 本项目与图吧工具箱没有隶属或背书关系；未单列可确认独立官网的条目在应用中统一链接到图吧官网，并标记为「第三方来源」。
- 更新服务器数据目录的 `data\files\dlc\*.zip` 是按需下载的图吧工具 DLC 资源包（由本机已有的图吧工具箱 2026.08 安装包重打包），只应在你自有或获授权的环境中使用；它们不进入客户端安装包或源码仓库，公开分发前请自行核对各工具许可。DLC 清单与热更新清单的 Ed25519 私钥只保存在服务器部署目录的 `keys/` 中，不随客户端或仓库分发。

## 本地聊天模型与推理运行时（可选 DLC）

- **llama.cpp**（<https://github.com/ggml-org/llama.cpp>，MIT License）：Z 盘模型目录中每个 `chat-*-2026.12.1.zip` 包含四套官方 `llama.cpp` 预编译运行时：`llama-b13418-bin-win-cpu-x64.zip`、`llama-b13418-bin-win-vulkan-x64.zip`、`llama-b13418-bin-win-cpu-arm64.zip`、`llama-b13418-bin-win-vulkan-arm64.zip`（分别放在 `runtime/x64-cpu`、`runtime/x64-vulkan`、`runtime/arm64-cpu`、`runtime/arm64-vulkan`）；`ggml-vulkan.dll` 由官方 Vulkan 包提供，Vulkan loader `vulkan-1.dll` 由系统显卡驱动提供，不随包分发。许可文本随包放在 `licenses/LICENSE-llama.cpp.txt` 与各运行时目录的 `LICENSE-LLVM-OpenMP`。本项目不修改 llama.cpp。
- **Gemma 模型权重**（Google，Gemma Terms of Use；GGUF 仓库元数据标注 Apache-2.0）：聊天 DLC 使用 `gemma-4-E4B-it-Q4_K_M.gguf` + `mmproj-gemma-4-E4B-BF16.gguf`（Gemma 4 E4B，多模态，来源本机已安装的 Ollama `gemma4:e4b` 的标准 GGUF blob 与官方 `ggml-org/gemma-4-E4B-it-GGUF` 对应量化）、`gemma-3-4b-it-Q4_K_M.gguf` + `mmproj-gemma-3-4b-F16.gguf`（Gemma 3 4B，多模态；模型来自 Ollama `gemma3:4b` 的 GGUF blob，视觉投影器来自 `unsloth/gemma-3-4b-it-GGUF` 的 `mmproj-F16.gguf`，通过 ModelScope 镜像获取）以及 `gemma-3-1b-it-Q4_K_M.gguf`（Gemma 3 1B，纯文本；模型来自 Ollama `gemma3:1b` 的 GGUF blob）。
- **不随安装包分发**：模型权重与 llama.cpp 运行时体积约 10GB，只存放在服务器的共享模型目录（`model_dir`，例如 `Z:\FeiyangModels`）并按需下载到客户端应用数据目录 `dlc\`；源码仓库和 `FeiyangPet-v*-windows-*-Setup.exe` 安装包不包含它们。使用/分发模型须遵守 [Gemma Terms of Use](https://ai.google.dev/gemma/terms)；本项目不声称拥有这些模型权重或运行时，也不对模型生成内容的准确性作出保证。
- **Windows ARM64 构建工具**：应用在 ARM64 主机上使用 Flutter 3.50.3 ARM64 引擎、Microsoft VC++ ARM64 运行库、PyInstaller 6.22.3 / PyMuPDF 1.28.2（均有 `win_arm64` wheel）与 Inno Setup 6.7.4；这些工具只在构建时使用，不改变其原有许可。当前仓库只交付已实际构建验证的 x64 安装包。
- **对话隐私**：模型进程只监听客户端本机回环地址 `127.0.0.1`；对话文本、图片与自定义性格提示词都直接发送给本机 llama-server，不经过更新服务器。更新服务器仅提供已签名的模型 zip 文件下载。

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

## 安装包构建工具

- **Inno Setup 6**：<https://jrsoftware.org/isinfo.php>（Inno Setup License）
  - 用途：`tool/installer/feiyang_pet.iss` 编译为 Windows 安装程序；仅构建期使用，安装界面保留 Inno Setup 版本标识。
- **简体中文语言文件**：`tool/installer/ChineseSimplified.isl` 取自 Inno Setup 官方仓库 `is-6_7_3` 的社区翻译（`Files/Languages/Unofficial`，维护者 Zhenghan Yang），随仓库原样分发。

## Microsoft Visual C++ 运行库

- 来源：Visual Studio 2022 生成工具附带的可再发行目录 `VC\Redist\MSVC\<版本>\x64\Microsoft.VC143.CRT`
- 文件：`msvcp140.dll`、`vcruntime140.dll`、`vcruntime140_1.dll`
- 复用范围：`feiyang_pet.exe` 与插件 DLL 动态链接的 C++ 运行库。以应用本地部署方式随绿色包与安装包分发（`tool/copy_vc_runtime.ps1`），使未安装 VC++ 2015-2022 x64 运行库的机器也能直接运行。
