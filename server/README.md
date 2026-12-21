# 飞扬娘更新服务器与签名发布工具

这是独立于桌宠客户端的**只读更新 / DLC 资源服务器**与配套的 Ed25519 签名发布工具。服务器只做三件事：

1. 按平台提供 Ed25519 签名的应用热更新清单与对应的更新包 ZIP；
2. 可选提供签名的 DLC 目录与资源包 ZIP（例如工具箱插件、模型等大文件）；
3. 提供 `HEAD` / 单段 `Range` 下载与健康检查。

服务器不处理账号、上传或写入；不运行模型；不需要数据库。运行服务器只需要 Python 标准库（或打包后的 `FeiyangUpdateServer.exe`）。

> 本目录是可选的自托管发布工具，不改变客户端的离线定位。客户端是否使用更新服务器、信任哪把公钥，由各发行版自己决定。

## 目录结构

```text
server/
├─ update_server.py         # 只读 HTTP 服务器（标准库）
├─ publish_release.py       # 生成热更新 ZIP、可选 DLC ZIP，签发清单
├─ config.json              # 监听地址、端口、数据/模型目录
├─ requirements.txt         # 发布工具依赖（cryptography、PyInstaller）
├─ start_server.bat         # Windows 前台启动
├─ setup_firewall.ps1       # 可选：仅放行专用网络的 TCP 8787
├─ install_startup.ps1      # 可选：当前用户登录自启快捷方式
├─ pack_specs.json          # DLC 资源包定义示例（图吧工具目录）
└─ chat_pack_specs.json     # 大文件 DLC 定义示例（聊天模型与多架构运行时）
```

运行目录（不在仓库内，需自行部署）通常如下：

```text
<部署目录>/
├─ FeiyangUpdateServer.exe  # 或 update_server.py
├─ config.json
├─ keys/ed25519_private.key # 仅发布机持有，不要放进仓库/客户端
└─ data/
   ├─ update/stable.json                      # x64 签名热更新清单
   ├─ update/windows-arm64/stable.json        # 可选：ARM64 清单
   ├─ dlc/catalog.json                        # 可选：签名 DLC 目录
   └─ files/
      ├─ updates/feiyang_pet-<ver>-windows-<arch>-hotupdate.zip
      └─ dlc/<pack>-<version>.zip
```

`model_dir` 可指向另一个磁盘或 UNC 共享目录；`/models/<file>` 只读取该目录下的白名单/清单引用文件，不要求与 `data_dir` 同盘。

## 快速运行

```powershell
# 从源码运行（Python 3.11+）
python server\update_server.py --config server\config.json

# 发布前自检：验签已存在的清单、检查引用的文件、打印版本与资源包数量
python server\update_server.py --config server\config.json --check

# 可选：打成独立 exe（目录形态，目标机无需 Python）
python -m pip install -r server\requirements.txt
python -m PyInstaller --onedir --noconsole --name FeiyangUpdateServer --distpath dist --workpath build server\update_server.py
```

健康检查：`GET /health` 返回 JSON，包含 `status`、`serverVersion`、`update`（`version`/`build`，缺清单时为 `null`）、`dlcPacks`、`chatModels`；存在 ARM64 清单时增加 `updateArm64`。

### config.json

| 键 | 说明 |
|---|---|
| `bind_host` | 监听地址，默认 `0.0.0.0`；仅本机反向代理时建议 `127.0.0.1` |
| `port` | 监听端口，默认 `8787` |
| `data_dir` | 相对（配置目录或工作目录）或绝对的数据目录 |
| `model_dir` | 可选；大文件 DLC（`/models/...`）的存放目录，可指向共享盘或 UNC |
| `server_name` | 状态页/健康检查显示名 |
| `log_file` | 访问/错误日志路径 |

## HTTP 接口

| 方法与路径 | 说明 |
|---|---|
| `GET /` | 简单状态页（当前客户端清单版本、资源包列表） |
| `GET /health` | 健康检查：客户端版本、DLC/模型数量 |
| `GET /api/update/windows-x64/stable.json` | x64 热更新清单（Ed25519 封装，`Cache-Control: no-store`） |
| `GET /api/update/windows-arm64/stable.json` | 仅在 `data/update/windows-arm64/stable.json` 存在时提供 |
| `GET /api/dlc/catalog.json` | 可选 DLC 目录（签名的 `packs` 列表） |
| `GET /files/<相对路径>` | `data/files/` 下的热更新包与 DLC 文件；支持 `HEAD`、单段 `Range`，拒绝路径穿越 |
| `GET /models/<相对路径>` | `model_dir` 下由清单/目录引用的大文件；支持 `HEAD`、单段 `Range` |

所有签名清单为 `{"schema":1,"keyId":"...","payload":"<base64url JSON>","signature":"<base64 Ed25519>"}`；客户端用内置公钥验签后再使用 `payload`。

## 发布应用热更新

`publish_release.py` 读取一个已构建的 Release 目录，要求其中至少有：

- `feiyang_pet.exe`、`data/app.so`（基础应用文件）
- `version.json`：`{"version":"0.1.0","build":1,"platform":"windows-x64"}`（`build` 为整数；`platform` 可选，存在时用于校验目标平台）

```powershell
# 生成/重签 x64 清单与热更新包
python server\publish_release.py `
  --release-dir build\release\FeiyangPet-v0.1.0-windows-x64 `
  --data-dir server\data `
  --private-key <ed25519_private.key> `
  --key-id my-release-key `
  --notes-file server\update_notes.txt `
  --update-only

# ARM64（在 ARM64 主机构建产物后）
python server\publish_release.py --platform windows-arm64 --update-only ...
```

- 私钥文件为 **base64 编码的 32 字节 Ed25519 raw seed**（也兼容 64 字节 base64）；`publish_release.py` 会打印对应公钥（base64 raw）与 `keyId`。私钥必须只保存在发布机，不能放进仓库或客户端。
- 热更新 ZIP 默认排除 `tools/`、`dlc/`、用户数据与 `version.json` 以外的非应用内容；路径穿越/重复条目会被拒绝；同名旧热更新包会被清理。
- 可用 `--min-supported-build` 指定客户端最低可升级 build。

## 可选 DLC / 大文件

默认 `--pack-specs server\pack_specs.json` 会按声明把资源打包到 `data/files/dlc/` 并写出 `data/dlc/catalog.json`；`--chat-specs/--chat-assets/--models-out` 可同时打包大文件 DLC 到 `model_dir`。两个 JSON 是示例定义，按实际资源修改即可；`--update-only` 只重发热更新、不动 DLC，`--dlc-only` 反之。

## 部署与安全

- 仅作为可信网络/反向代理后的源站使用；需要公网或跨网访问时放到 HTTPS 反向代理（如 Cloudflare Tunnel、Caddy、Nginx）后，只暴露所需路径。
- 服务器不做登录与上传；Windows 上可用 `setup_firewall.ps1` 只放行 Private/Domain 的 8787 端口；`install_startup.ps1` 注册当前用户登录自启。
- 客户端只内置公钥；私钥、`data/` 与模型文件不进入源码仓库。
- 修改清单/脚本后跑一次 `--check`；使用 `--config` 与绝对路径启动打包后的 EXE，避免工作目录不一致。
