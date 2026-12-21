# 示例：飞扬娘本地聊天插件（独立安装器）

这是通用插件安装器框架的**真实使用示例**：`feiyang_chat` 是一个带独立桌面窗口的插件（协议 v1，`windows-x64`）。完整安装器由本目录的清单 + 已构建的聊天应用载荷通过通用框架生成，发布在 [Mrwaaaang/Feiyang_pet 的插件 Release](https://github.com/Mrwaaaang/Feiyang_pet/releases/tag/plugin-feiyang-chat-v0.5.4)。

## 为什么只提交清单与脚本

聊天插件的 `app\` 是约 30MB 的独立 Flutter 桌面应用 + VC++ 运行库（安装器约 12MB），属于独立发布的可执行载荷，不放进上游核心仓库；本目录只保留生成安装器所需的**真实元数据与示例脚本**，任何人拿到构建好的载荷即可复现同一安装器。

## 文件

| 文件 | 说明 |
|---|---|
| `plugin.json` | 已发布聊天插件的真实协议 v1 清单：`id=feiyang_chat`、`version=0.5.4`、`platforms.windows-x64.entry=launcher.exe`、动作 `open_chat`（`accepts: ["*"]`，宿主当前会先弹文件框，入口忽略所选文件） |
| `installer.json` | 安装器扩展元数据：`shortcut="app/feiyang_pet.exe"`、`shortcutName="飞扬娘本地聊天"`，并显式 `appGuid="C9F1B2E4-7A6D-4E3B-9F2C-5D8A1B3E6F70"` 以兼容从上一版非框架安装器覆盖升级 |
| `launcher.cs` | 插件协议入口源码：`launcher.exe --request <临时请求文件>` 时以独立进程启动 `app\feiyang_pet.exe`，输出 `{"event":"result","status":"ok","summary":{"launched":true},"outputs":[]}` 后退出（用系统 C# 编译器 `csc.exe` 构建） |
| `build_example.ps1` | 一键示例脚本：读取已构建的聊天插件载荷，叠加本目录的 `plugin.json` / `installer.json`，调用通用 `build_plugin_installer.ps1` |

## 载荷布局（PayloadDir）

```text
<PayloadDir>/
├─ launcher.exe                 # launcher.cs 编译产物（x64）
├─ app\                         # 独立 Flutter 3.50.3 Windows x64 Release
│  ├─ feiyang_pet.exe
│  ├─ flutter_windows.dll
│  ├─ data\…（app.so / flutter_assets / icudtl.dat 等）
│  ├─ LICENSE.txt / THIRD-PARTY.md / licenses\OFL.txt
│  └─ version.json              # 0.5.4 / build 9 / platform windows-x64
└─ README.md                    # 插件使用者说明
```

`plugin.json` / `installer.json` 由本示例提供；载荷里即使也有同名文件，脚本会用示例里的真实清单覆盖到临时副本（不改动原载荷目录）。

## 复现安装器

```powershell
# 在仓库根目录；Iscc 在 PATH 或设置 INNO_SETUP_DIR，也可 -Iscc 指定
powershell -ExecutionPolicy Bypass -File tool\plugin_installer\examples\feiyang_chat\build_example.ps1 `
  -PayloadDir <已构建的 feiyang_chat 载荷目录> `
  -OutputDir dist
```

等价于通用框架命令：

```powershell
powershell -ExecutionPolicy Bypass -File tool\plugin_installer\build_plugin_installer.ps1 `
  -PluginDir <叠加了本目录两个清单的 feiyang_chat 目录> `
  -OutputDir dist `
  -OutputBaseFilename FeiyangPet-Plugin-feiyang_chat-Setup-0.5.4
```

预期输出：`dist\FeiyangPet-Plugin-feiyang_chat-Setup-0.5.4.exe`

| 项 | 值 |
|---|---|
| 插件 id | `feiyang_chat` |
| 显示名 | `飞扬娘本地聊天` |
| 版本 | `0.5.4` |
| AppId | `{C9F1B2E4-7A6D-4E3B-9F2C-5D8A1B3E6F70}`（由 `installer.json` 的 `appGuid` 保持旧安装器兼容） |
| 架构 | `windows-x64` → `ArchitecturesAllowed=x64compatible` |
| 安装目录 | `%APPDATA%\feiyang\Feiyang Pet\plugins\feiyang_chat\` |
| 快捷方式 | 开始菜单「飞扬娘本地聊天」+ 卸载项；可选桌面快捷方式；完成页启动项 |
| 实际产物 | 12,560,840 bytes，SHA-256 `3486f98f41fc9345044b14de84b46c9469baaa3fad5ea1b56c40fa02e87f014d`（同一载荷与工具链下可复现） |

## 已验证的安装行为

- 真实静默安装到 `%APPDATA%\feiyang\Feiyang Pet\plugins\feiyang_chat`：退出码 0；`plugin.json` / `installer.json` / `launcher.exe` / `app\feiyang_pet.exe` / `_plugin_icon.ico` 等落盘；注册卸载项 `飞扬娘本地聊天 0.5.4` 与开始菜单快捷方式；
- 从上一版安装器（同 AppId）覆盖升级：仅保留一条卸载项；
- 静默卸载退出码 0：插件目录、快捷方式、卸载项全部移除；卸载后重装成功；
- 从已安装目录调用 `launcher.exe --request <临时请求文件>`：输出合法 `result`，成功启动独立响应正常的 `Feiyang Chat` 窗口；
- 上游 `lib/plugins/plugin_spec.dart` 解析 `plugin.json` 为 `PluginStatus.ok`（windows-x64）。

## 说明

- 该示例只包含安装器生成相关的清单、入口源码与说明，不包含聊天应用/模型/推理运行时；安装器也不下载模型，模型在聊天窗口内首次使用时按需下载。
- `launcher.cs` 编译（x64）：`C:\Windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe /nologo /target:exe /platform:x64 /optimize+ /out:launcher.exe launcher.cs`。
- 插件本身按作者建议以独立插件形式发布，不属于核心应用功能，也不在本 PR 内；本 PR 只提供通用安装器框架及这个真实示例。
