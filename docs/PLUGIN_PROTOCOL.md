# 飞扬娘本地插件协议(v1)

本文是插件协议的规格书,面向插件作者。宿主实现见 `lib/plugins/`,首个参考实现是
`plugins/csmark_remover/`(PDF 去扫描水印)。

## 设计原则

- **进程外运行**:宿主不加载插件代码(DLL/Dart/JS 都不支持),插件是独立可执行程序,
  崩溃或卡死不影响桌宠本体。
- **零网络依赖**:插件安装是纯本地动作(解压到目录),宿主不提供在线下载、签名校验或
  自动更新;插件自身是否联网由作者自负,宿主不代为声明。
- **向前兼容**:宿主忽略不认识的清单字段与事件类型;`protocolVersion` 不匹配时插件
  目录整体标为「清单无效」,不会半加载。
- **最小接口**:一个清单文件 + 一个「请求文件 → stdout NDJSON」运行契约,没有别的。
  UI 只有两类接缝:清单里的 `actions`(接什么文件、按钮叫什么)与启停开关。

## 目录与发现

```
%APPDATA%\feiyang\Feiyang Pet\plugins\     ← 用户插件根(正式)
<仓库>\build\plugins\                      ← 仅 debug 构建附加扫描(开发调试用)
```

- 每个插件占一个子目录,目录内**必须**有 `plugin.json`;没有就视为普通目录跳过。
- 同一插件 id 出现在多个根时,用户数据目录优先。
- 插件无独立的卸载器:删掉子目录、或在插件管理页停用即可;安装版卸载时会随
  `%APPDATA%\feiyang` 一起清理。

## 清单 plugin.json

```json
{
  "protocolVersion": 1,
  "id": "csmark_remover",
  "name": "PDF 去扫描水印",
  "version": "0.1.0",
  "description": "一句话用途说明",
  "author": "作者或组织",
  "license": "MIT / AGPL-3.0",
  "homepage": "https://…",
  "platforms": {
    "windows-x64": { "entry": "csmark_remover/csmark_remover.exe", "entryArgs": [] }
  },
  "actions": [
    { "id": "clean_pdf_watermark", "title": "PDF 去扫描水印",
      "accepts": ["*.pdf", "directory"] }
  ]
}
```

| 字段 | 必填 | 说明 |
|---|---|---|
| `protocolVersion` | ✅ | 必须是 `1`;其它值整个插件不可用 |
| `id` | ✅ | `^[a-z][a-z0-9_]{1,63}$`,全仓库唯一 |
| `name` | ✅ | 界面显示名 |
| `version` | ✅ | 任意非空字符串,建议 semver |
| `description` / `author` / `license` / `homepage` | — | 展示用 |
| `platforms` | ✅ | 键为 `<os>-<arch>`:`windows-x64`、`windows-arm64`、`linux-x64`…宿主按自身平台取用 |
| `platforms.<k>.entry` | ✅ | 插件目录内的**相对路径**(正斜杠);绝对路径、盘符、`..` 一律拒绝 |
| `platforms.<k>.entryArgs` | — | 传给入口的固定参数 |
| `actions` | — | 动作数组;为空则插件只在管理页展示,不出现在文件操作入口 |
| `actions[].id` | ✅ | 同 `id` 规则 |
| `actions[].title` | ✅ | 按钮文案 |
| `actions[].accepts` | — | 接受的条目:`*`(任意文件)、`directory`(文件夹)、`*.pdf`(扩展名)、精确文件名 |

宿主加载失败的降级:缺文件/JSON 损坏/字段非法 → **清单无效**(展示原因);平台未声明 →
**不支持的平台**;入口文件不存在 → **清单无效**。三种状态都不影响宿主运行。

## 运行契约

宿主这样启动一次动作:

```
<插件目录>/<entry> [entryArgs…] --request <临时请求文件>
```

请求文件(JSON,UTF-8,运行结束由宿主删除):

```json
{
  "protocol": 1,
  "plugin": "csmark_remover",
  "action": "clean_pdf_watermark",
  "params": {
    "inputs": ["C:\\path\\a.pdf", "C:\\path\\folder"],
    "outputDir": null
  }
}
```

- 文件列表走请求文件而非命令行参数,规避 Windows 命令行长度限制。
- `outputDir` 目前恒为 null;动作约定输出路径(如输入文件旁的 `cleaned/`),
  并通过 `result.outputs` 告知宿主。
- `params` 里可以有动作自定义的额外键;宿主不解释,只透传。

### stdout 事件(NDJSON,每行一个 JSON,UTF-8,写后立即 flush)

```jsonl
{"event":"progress","current":0,"total":3,"message":"准备处理 3 个 PDF…"}
{"event":"progress","current":1,"total":3,"file":"a.pdf","status":"ok","output":"…","message":"…"}
{"event":"result","status":"ok","summary":{"success":2,"skipped":1,"errors":0},"outputs":["C:\\path\\cleaned"]}
```

| 事件 | 字段 | 说明 |
|---|---|---|
| `progress` | `current`/`total`/`message`,可选 `file`/`status`/`output` | 可发任意多次;宿主展示为进度条/文本 |
| `result` | `status`(`ok`/`partial`/`error`)、`summary`(对象)、`outputs`(字符串数组),可选 `message` | 一次运行至多一条,作为收尾;`outputs` 通常是输出目录,宿主提供「打开」按钮 |

约定:

- **编码**:stdout 与 stderr 都必须是 UTF-8。注意 Python 等运行时在管道下默认按系统
  locale(中文 Windows 为 GBK)编码,需在进程启动时显式重配置
  (参考 `csmark_worker.py` 的 `stream.reconfigure(encoding="utf-8")`)。
- **超时**:宿主对单次运行为 10 分钟兜底超时(`PluginService.runTimeout`),到时等同
  取消——直接 kill 进程并在界面提示「已自动中断」。长批处理应尽量按文件粒度发
  `progress`,让用户看到进展;协议 v1 暂不支持插件声明自定义时长。
- **退出码**:0 表示无错误;非 0 表示有失败项。宿主在「没有 `result` 事件且非 0 退出」时,
  把 stderr 内容作为错误展示。
- **stderr**:自由文本,只在异常路径使用;不要用它输出进度。
- **未知事件、非 JSON 行**:宿主静默忽略——插件可以打印自己的日志,但别指望宿主展示。
- **取消**:宿主直接 kill 进程(不会有优雅关闭消息);长时间动作应尽量按文件粒度发
  `progress`,让取消及时生效。

## 打包与分发

插件 zip 的布局(**顶层必须有 id 同名目录**,解压后 `plugin.json` 落在二级):

```
FeiyangPet-Plugin-CsmarkRemover-v0.1.0-windows-x64.zip
└── csmark_remover/
    ├── plugin.json
    └── csmark_remover/          ← PyInstaller onedir 载荷
        ├── csmark_remover.exe
        └── _internal/…
```

用户把 zip 解压到插件根(得到 `<plugins>\csmark_remover\plugin.json`),在
「工具箱 → 插件管理」点「重新扫描」。发布包按目标平台命名,如
`…-windows-x64.zip`;构建入口 `plugins/<id>/build_plugin.ps1`(worker 构建、单测门禁
与 PE 机器类型校验内建,产物一律 x64)。

## 宿主侧实现索引

| 逻辑 | 位置 |
|---|---|
| 清单解析与校验、平台键(`Abi.current()`) | `lib/plugins/plugin_spec.dart` |
| 请求文件、进程启动、NDJSON 解析、取消 | `lib/plugins/plugin_runner.dart` |
| 扫描发现、启停持久化、动作匹配、运行编排 | `lib/plugins/plugin_registry.dart` |
| 管理页 UI | `lib/toolbox/toolbox_panel.dart`(插件管理) |
| 中转站动作按钮 | `lib/toolbox/drop_hub_view.dart` |
