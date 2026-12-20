# 飞扬娘本地更新服务器（Windows 10/11 x64）

这是给飞扬娘桌面助手 0.5.2+ 使用的局域网更新、DLC 与聊天模型资源服务器。它只读本地文件，提供应用热更新清单、DLC 目录与 zip 下载；不需要安装 Python、IIS 或数据库。

- 7 个图吧工具资源包：存放在服务器 `data\files\dlc\`。
- 3 个聊天模型资源包（2026.12.1）：`Gemma 4 E4B`（多模态）、`Gemma 3 4B`（多模态）、`Gemma 3 1B`（轻量纯文本）。每个 zip 同时带 `x64-cpu`、`x64-vulkan`、`arm64-cpu`、`arm64-vulkan` 四套 llama.cpp b13418 运行时；体积约 6.58GB / 3.44GB / 0.90GB，**zip 放在 Z 盘 `Z:\FeiyangModels`**（服务器按 `config.json` 的 `model_dir` 读取共享目录，例如 `Z:\FeiyangModels`），不复制到服务器 C 盘。
- 大模型推理由客户端按自身 CPU 架构选择包内运行时，在**下载它的客户端电脑上**执行（默认 Vulkan 优先、失败自动回退 CPU）；服务器只负责签名清单和传输 zip，不运行模型。

## 目录内容

| 路径 | 作用 |
|---|---|
| `FeiyangUpdateServer.exe` + `_internal/` | 可直接运行的独立服务器（PyInstaller 打包，无需 Python） |
| `config.json` | 监听地址、端口、数据目录、模型目录、日志文件 |
| `start_server.bat` | 前台启动脚本（便于观察日志） |
| `setup_firewall.ps1` | 管理员运行：创建 TCP 8787 的 Private/Domain 入站规则 |
| `install_startup.ps1` | 当前用户运行：创建开机登录自启快捷方式 |
| `data/update/stable.json` | 客户端更新清单（Ed25519 签名封装） |
| `data/dlc/catalog.json` | 10 个资源包目录（7 个图吧工具 + 3 个聊天模型，Ed25519 签名封装） |
| `data/files/` | 热更新 zip 与 7 个图吧工具 zip（客户端会校验 SHA-256） |
| `keys/ed25519_private.key` | 发布工具用的签名私钥，**只保存在服务器上，不要外传** |
| `keys/ed25519_public.key` | 对应公钥；客户端源码 `lib/update/update_signature.dart` 已内置 |
| `publisher/` | 以后重新发布热更新、图吧工具或聊天模型 DLC 的 Python 工具、包定义与更新说明 |
| `server_source/update_server.py` | 服务器源码（便于审查/自行运行） |
| `Z:\FeiyangModels` | 聊天模型 DLC zip 实际存放处（示例：`Z:\FeiyangModels`） |

## 启动

1. 把整个服务器文件夹复制到本机，例如 `C:\FeiyangUpdateServer`。不要只复制 exe。模型 zip 不需要复制到 C 盘，留在 Z 盘即可。
2. 确认本机可以访问 Z 盘共享（资源管理器打开 `Z:\FeiyangModels`（或对应的 UNC 路径）能看到 3 个 `chat-*.zip`）。
3. 双击 `start_server.bat`，或在 PowerShell 运行：

   ```powershell
   cd C:\FeiyangUpdateServer
   .\FeiyangUpdateServer.exe --config .\config.json
   ```

4. 浏览器打开 `http://127.0.0.1:8787/`，能看到客户端版本和全部资源包即成功；健康检查 `http://127.0.0.1:8787/health` 应返回 `update.version=0.5.2`、`update.build=7`、`dlcPacks=10`、`chatModels=3`（如果已发布 ARM64 热更新清点，还会有 `updateArm64`）。
5. 如需从局域网其它电脑访问，用**管理员** PowerShell 执行一次：

   ```powershell
   powershell -ExecutionPolicy Bypass -File .\setup_firewall.ps1
   ```

   规则只放行 TCP 8787 的专用/域网络。网络配置必须是“专用网络”。
6. 设置当前用户登录后自启（可选，不需要管理员）：

   ```powershell
   powershell -ExecutionPolicy Bypass -File .\install_startup.ps1
   ```

## 配置与接口

`config.json` 默认值：

```json
{
  "bind_host": "0.0.0.0",
  "port": 8787,
  "data_dir": "data",
  "model_dir": "Z:\\FeiyangModels",
  "server_name": "飞扬娘本地更新服务器",
  "log_file": "server.log"
}
```

- `port` 冲突时改成其它空闲端口（如 8788），同时更新防火墙规则端口和客户端里的服务器地址。
- `bind_host` 为 `0.0.0.0` 才能被局域网访问；只本机访问时可设 `127.0.0.1`。
- `model_dir` 指向存放聊天模型 DLC zip 的目录，可用 UNC 或 `Z:\FeiyangModels`；它不要求与 `data_dir` 在同一磁盘。`--check` 会确认签名清单引用的模型文件都在该目录中。
- 日志写入同目录 `server.log`。

| 接口 | 说明 |
|---|---|
| `GET /health` | 状态、客户端版本、DLC 数量、聊天模型数量 |
| `GET /api/update/windows-x64/stable.json` | 客户端更新清单（Ed25519 签名封装，`no-store`） |
| `GET /api/update/windows-arm64/stable.json` | ARM64 客户端更新清单（发布 ARM64 版本后存在；不存在时 404） |
| `GET /api/dlc/catalog.json` | 图吧工具 + 聊天模型目录（Ed25519 签名封装，`no-store`） |
| `GET /files/<path>` | 热更新包与图吧工具 zip；支持单段 `Range` 与 `HEAD` |
| `GET /models/<path>` | 聊天模型 DLC zip（来自 `model_dir`）；支持单段 `Range` 与 `HEAD` |
| `GET /` | 浏览器状态页 |

服务器不接受 POST/PUT/DELETE，不执行 `data`/`model_dir` 中的任何文件；`/files/` 与 `/models/` 的路径都被限制在各自根目录内。

## 在飞扬娘里使用

- 「关于 → 软件更新」：服务器地址默认 `https://feiyangup.misakamikoto.com.cn`（主地址，HTTPS 经 Cloudflare 隧道到本服务器 8787）；局域网直连可填 `http://<更新服务器IP>:8787`。旧版默认地址会自动迁移到新主地址。点「保存并检查更新」；有新版时依次点「下载更新」→「重启并更新」。
- 「工具箱 → 查找工具 → 图吧工具资源包」：点「获取资源包列表」，按需下载安装 7 个图吧工具包；装好后到对应分类的工具详情里点「启动本机工具」。
- 「聊天」页：点「获取模型列表」后可选三个聊天模型：
  - **Gemma 4 E4B（多模态）**：图片 + 文字；界面显示约 6.13 GB（6,579,302,992 字节），首次加载稍慢，建议可用内存 8 GB 以上。
  - **Gemma 3 4B（多模态）**：图片 + 文字；界面显示约 3.21 GB（3,444,574,499 字节），体积和内存占用介于另外两者之间。
  - **Gemma 3 1B（仅文本）**：轻量纯文本，不支持图片；界面显示约 858.7 MB（900,368,989 字节），图片按钮会被禁用并提示切换到多模态模型。
  - 点「下载并加载」会从服务器拉取该模型的 DLC zip，下载时校验 SHA-256、流式解压到应用数据目录 `dlc/<pack-id>/`，然后按当前架构启动 `runtime\<x64|arm64>-<vulkan|cpu>\llama-server.exe`（只监听 `127.0.0.1` 随机端口）。默认 `Vulkan：自动`：`--list-devices` 探测 GPU 后用 `-ngl 99 -fa auto --device VulkanN --split-mode none -np 1` 全部层卸载到单块设备；无 Vulkan 设备/驱动/加载失败自动回退同架构 CPU。顶部按钮可切 `Vulkan：关`。加载后状态行显示实际运行时与 GPU 名。已安装 2026.12 旧版会显示「更新并加载」。可点「停止模型」释放内存，或卸载模型包。
  - 点「自定义性格」可填写前置提示词（最多 2000 字）：它追加在内置 System Prompt 之后，每次对话随消息交给本地模型，保存在本机，不发送到更新服务器。
- 清单与 zip 校验：更新/DLC 清单必须通过 Ed25519 验签；zip 必须通过 SHA-256 校验。校验失败会拒绝安装并提示。
- 服务器地址与性格保存在本机；默认更新服务器指向 `https://feiyangup.misakamikoto.com.cn`，旧版默认 `http://<更新服务器IP>:8787` 会在启动时自动迁移；其他自定义地址保持不变。主地址由服务器电脑上的 cloudflared 命名隧道 `misaka`（`<cloudflared 配置目录>\cloudflared-named.yml`）转发到 `http://127.0.0.1:8787`，公网 DNS 的 `feiyangup` 记录需指向该隧道。

## 以后重新发布更新 / 资源包

服务器运行中可以直接替换 `data/` 与 Z 盘模型文件，无需重启。发布工具 `publisher/publish_release.py` 需要 Python 3.10+ 与 `requirements.txt` 中的 `cryptography`（仅发布时用，运行服务器不需要 Python）。

1. 版本号同步：`pubspec.yaml`、`lib/core/app_version.dart`、`lib/panel/about_tab.dart`、`lib/panel/panel_view.dart` 与 Release 的 `version.json` 必须一致；Release 目录含 `feiyang_pet.exe`、`data/app.so`、`version.json`、`tools/`。
2. 发布图吧工具 + 聊天模型 + 客户端（在服务器包目录运行；`--chat-assets` 指向本机准备好的大模型素材目录）：

   ```powershell
   python -m pip install -r .\publisher\requirements.txt
   python .\publisher\publish_release.py `
     --release-dir D:\build\FeiyangPet `
     --tubatu-dir D:\图吧解包\app `
     --data-dir .\data `
     --private-key .\keys\ed25519_private.key `
     --key-id feiyang-local-v1 `
     --pack-specs .\publisher\pack_specs.json `
     --chat-specs .\publisher\chat_pack_specs.json `
     --chat-assets D:\chat-assets `
     --models-out Z:\FeiyangModels `
   --notes-file .\update_notes.txt
   ```

   - `--chat-assets` 目录结构：`runtime\x64-cpu\`、`runtime\x64-vulkan\`、`runtime\arm64-cpu\`、`runtime\arm64-vulkan\`（分别为官方 llama.cpp b13418 的 win-cpu-x64 / win-vulkan-x64 / win-cpu-arm64 / win-vulkan-arm64 解压目录）、`models\gemma-4-E4B-it-Q4_K_M.gguf`、`models\mmproj-gemma-4-E4B-BF16.gguf`、`models\gemma-3-4b-it-Q4_K_M.gguf`、`models\mmproj-gemma-3-4b-F16.gguf`、`models\gemma-3-1b-it-Q4_K_M.gguf`、`licenses\LICENSE-*.txt`；`chat_pack_specs.json` 的 `defaultRuntimes` 描述四种运行时的包内路径与清单字段。
   - `--models-out` 是聊天 DLC zip 的输出目录，必须与服务器 `config.json` 的 `model_dir` 指向同一位置（本机 `Z:\FeiyangModels`）；2026.12.1 聊天 zip 约 6.58 GB / 3.44 GB / 0.90 GB，构建时需要足够本地磁盘。
   - ARM64 应用版本构建完成后，用 `--platform windows-arm64 --update-only` 发布 `data/update/windows-arm64/stable.json` 与 `feiyang_pet-<version>-windows-arm64-hotupdate.zip`；默认 `--platform windows-x64`，只清理同平台旧热更新包。Windows ARM64 原生构建步骤与验证边界见服务器包内 `WIN_ON_ARM.md`（或仓库 `docs/WIN_ON_ARM.md`）。
   - `--update-only` 只发客户端热更新；`--dlc-only` 只重打图吧工具与聊天模型 DLC。
   - 发布后备份 `keys\ed25519_private.key`；私钥遗失后旧客户端无法验证新清单，只能更换公钥重编译客户端。
3. 新的热更新包只包含应用文件，不包含 `tools/`（PDF 去水印 worker）或已安装 DLC；客户端替换应用文件时会保留个人数据、worker 和 `dlc/`。
4. 发布完成后运行 `FeiyangUpdateServer.exe --config .\config.json --check`，应输出“数据校验通过”以及客户端版本与资源包数量；再用状态页/浏览器确认。

## 安全和排障

- **只在可信局域网使用**。这是明文 HTTP 服务，没有登录、上传或公网防护；不要把 8787 端口映射到公网。
- **聊天模型在客户端本机运行**：下载 6 GB 级模型需要 C 盘/DLC 所在盘有足够空间（建议至少 15 GB 空闲）；Gemma 4 E4B 需要较充足内存，内存不足时优先选 Gemma 3 4B 或 Gemma 3 1B。模型进程只监听 `127.0.0.1`；退出应用时会自动停止模型子进程。
- **Gemma 3 1B 不支持图片**：这是官方模型能力限制（只有文本权重，没有视觉投影器），不是故障；图片对话请选择 Gemma 4 E4B 或 Gemma 3 4B。
- **自定义性格**：只作为 System Prompt 附加文本保存在本机，不写入服务器清单；不让模型知道你的 API Key 等秘密，也不要把私人图片发给不可信模型/服务器。
- **局域网打不开**：确认服务器启动日志显示 `0.0.0.0:8787`、防火墙规则存在、网络为专用、客户端填写服务器局域网 IP；先在本机打开 `http://127.0.0.1:8787/health`，再从另一台机验证。若本机 `--check` 报 `/models/...` 文件缺失，检查 `model_dir` 的 UNC 访问与 Z 盘目录里的模型 zip。
- **端口被占用**：`netstat -ano | findstr :8787` 查占用，改 `config.json` 的 `port` 后重启并同步改防火墙规则和客户端地址。
- **客户端提示签名失败 / 校验失败**：说明不是这套密钥签出的清单，或 zip 被改写/损坏/下载不完整；不要绕过校验。用 `--check` 与状态页确认，再重新发布或重新下载。
- **模型加载慢或失败**：首次加载大模型需要几十秒；检查剩余内存与 DLC 解压目录空间。查看聊天页错误提示；若显卡驱动/安全软件拦截未知 exe，可先检查 `%APPDATA%\feiyang\Feiyang Pet\dlc\chat-*\runtime\llama-server.exe` 与 `models\*.gguf` 是否完整。
- **Vulkan / GPU 加速**：默认先探测同架构 Vulkan；若显卡驱动过旧、缺少 `vulkan-1.dll`、Vulkan 设备不可用或加载失败，会自动回退同架构 CPU（`fallbackInfo` 记录原因）。Snapdragon Adreno / ARM Mali 需要 ARM64 驱动与 `arm64-vulkan`，AMD Radeon / Intel Arc x64 使用 `x64-vulkan`；弱核显（如 AMD Radeon 610M 实测）可能比 CPU 慢，可点聊天页「Vulkan：关」切纯 CPU。多 GPU 机器默认 `Vulkan0`，可用环境变量 `FEIYANG_CHAT_VULKAN_DEVICE=Vulkan1` 强制指定。
- **Windows ARM64**：服务器端不限制客户端架构；客户端/更新清单/安装器/worker 的 ARM64 原生构建需在 Windows ARM64 主机上进行，x64 主机构建 ARM64 应用会被脚本拒绝（详见 `WIN_ON_ARM.md`）。当前服务器上的 x64 热更新清单适用于 x86_64 客户端；ARM64 清单要等对应 Release 发布。
- **图吧工具版权**：图吧 DLC 由本机已有的图吧工具箱 2026.08 安装包按目录重新打包，仅用于你自有的局域网分发；请遵守图吧工具箱及各工具原作者的许可，不要公开分发这些 zip。聊天模型遵循 Gemma Terms of Use，llama.cpp 为 MIT 许可；许可文本随包附在 `licenses/`。
