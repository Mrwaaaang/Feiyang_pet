# 飞扬娘本地插件协议(v1)

本文是插件协议的规格书,面向插件作者。宿主实现见 `lib/plugins/`,首个参考实现是
`plugins/csmark_remover/`(PDF 去扫描水印)。新手上路、最小示例与打包/联调步骤见
[插件开发指南](PLUGIN_DEV_GUIDE.md)。

## 设计原则

- **进程外运行**:宿主不加载插件代码(DLL/Dart/JS 都不支持),插件是独立可执行程序,
  崩溃或卡死不影响桌宠本体。
- **零网络依赖**:插件安装是纯本地动作(解压到目录),宿主不提供在线下载、签名校验或
  自动更新;插件自身是否联网由作者自负,宿主不代为声明。
- **向前兼容**:宿主忽略不认识的清单字段与事件类型;`protocolVersion` 不匹配时插件
  目录整体标为「清单无效」,不会半加载。
- **最小接口**:一个清单文件 + 运行契约,没有别的。按 `capabilities` 分两种形态:
  - **动作型**(默认):`--request` 一次性运行,做文件批处理;UI 接缝是清单的 `actions`
    (接什么文件、按钮叫什么)与启停开关。
  - **对话型**(`capabilities` 含 `chat`):常驻进程,stdin/stdout 双向 NDJSON 提供服务,
    由宿主统一对话界面接入(宿主侧尚未实现,见「对话服务契约」末尾)。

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
| `capabilities` | — | 能力数组,见「能力声明 capabilities」;缺省为纯动作插件 |
| `platforms` | ✅ | 键为 `<os>-<arch>`:`windows-x64`、`windows-arm64`、`linux-x64`…宿主按自身平台取用 |
| `platforms.<k>.entry` | ✅ | 插件目录内的**相对路径**(正斜杠);绝对路径、盘符、`..` 一律拒绝 |
| `platforms.<k>.entryArgs` | — | 传给入口的固定参数 |
| `actions` | — | 动作数组;为空则插件只在管理页展示,不出现在文件操作入口 |
| `actions[].id` | ✅ | 同 `id` 规则 |
| `actions[].title` | ✅ | 按钮文案 |
| `actions[].accepts` | — | 接受的条目:`*`(任意文件)、`directory`(文件夹)、`*.pdf`(扩展名)、精确文件名 |

宿主加载失败的降级:缺文件/JSON 损坏/字段非法 → **清单无效**(展示原因);平台未声明 →
**不支持的平台**;入口文件不存在 → **清单无效**。三种状态都不影响宿主运行。

## 能力声明 capabilities

`plugin.json` 的可选字段 `capabilities` 是一个字符串数组,用于声明「动作」之外的能力。
缺省或空数组即普通动作插件,与现有插件完全兼容。

| 能力值 | 含义 | 宿主接入 |
|---|---|---|
| `chat` | 对话后端:常驻服务,接收消息并流式返回回复 | 宿主检测到**已启用且可加载**的 `chat` 插件时提供对话入口;界面与服务管理待宿主实现(见「对话服务契约」) |

- 未知的能力字符串宿主要**静默忽略**(向前兼容),插件仍按动作插件规则加载。
- `capabilities` 必须是字符串数组;类型不对(非数组、元素非字符串)视为清单无效。
- 声明了 `chat` 的插件,其 `entry` 是**常驻服务入口**,启动方式见「对话服务契约」
  (不带 `--request`);它仍可同时声明 `actions`,按动作插件规则照常运行。
- 能力可以组合,宿主只按自己认识的能力值行事。

对话类插件的最小清单:

```json
{
  "protocolVersion": 1,
  "id": "llama_chat",
  "name": "本地对话 (llama.cpp)",
  "version": "0.1.0",
  "description": "用 llama.cpp 本地模型聊天",
  "capabilities": ["chat"],
  "platforms": {
    "windows-x64": { "entry": "llama_chat/llama_chat.exe", "entryArgs": [] }
  }
}
```

## 运行契约:动作(actions)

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

## 对话服务契约(capabilities 含 `chat`)

对话类插件是一个**常驻进程**:宿主启动它之后保持运行,通过 **stdin/stdout 双向 NDJSON** 通信
——宿主发请求,插件流式回事件。它不套用动作契约的 `--request` 请求文件、10 分钟总超时与
「每插件单飞行」规则(见下面「生命周期」)。

### 启动与就绪

- 宿主执行 `<插件目录>/<entry> [entryArgs…]`,**不带 `--request`**;工作目录为插件目录。
- stdin 与 stdout 都是 UTF-8、每行一个 JSON、写后立即 flush。stdout 只放协议事件;
  诊断日志写到 stderr(宿主只保存用于报错兜底)。
- 插件完成初始化(模型加载、子进程探测等)后发一条 `ready`;在此之前宿主显示「正在启动」。
  本地模型首次加载可能达分钟级,宿主不设总加载超时(用户随时可取消/停用)。
- 就绪后可以多次收到 `chat` 请求;插件应能持续工作,直到 stdin 关闭。

### 事件总表

方向「插件 → 宿主」(stdout):

| event | 字段 | 说明 |
|---|---|---|
| `ready` | 可选 `model`(字符串)、`info`(对象) | 服务就绪,可开始对话;模型热重载后可再发一次 |
| `delta` | `id`、`text` | 助手回复的流式**增量**文本(宿主按序追加) |
| `chat_done` | `id`、可选 `cancelled`(bool,默认 false)、可选 `usage`(如 `{"promptTokens":12,"completionTokens":34}`) | 一轮的**终结事件**:正常结束或被取消 |
| `error` | `id`(可选)、`message` | 本轮失败(带 `id`);不带 `id` 表示服务级错误。宿主展示 `message` |
| `fatal` | `message` | 服务无法工作(缺模型/缺运行时/初始化失败);宿主展示后停止进程,等用户处理后重试 |

方向「宿主 → 插件」(stdin):

| event | 字段 | 说明 |
|---|---|---|
| `chat` | `id`、`messages`(数组)、可选 `params`(对象) | 请求一轮回答;`messages` 是包含系统提示词在内的**完整历史**:`[{"role":"system"\|"user"\|"assistant","content":"..."}]`,宿主每轮全量发送,插件无需保存对话状态;`params` 由宿主透传,插件自释 |
| `cancel` | `id` | 请求中止该 `id` 这一轮生成;插件应尽快停止解码并回 `chat_done {cancelled:true}` |

约定:

- **每个 `chat` 的 `id` 由宿主生成、唯一**;插件必须在同一 `id` 上先发若干 `delta`(可为 0 条),
  再发**恰好一条**终结事件:`chat_done` 或 `error`。
- **一轮在途**:宿主保证同一服务同时最多一轮未结束(串行发送 `chat`),插件无需处理并发。
  收到 `cancel` 后仍可继续服务后续 `chat`(不必重启进程)。
- **未知事件、非 JSON 行**:宿主静默忽略,插件不应依赖宿主会理解自定义事件;
  反向地,插件遇到不认识的 stdin 事件也应忽略(宿主先升级时不至于崩)。
- **取消容错**:宿主发出 `cancel` 后若 2 秒内没有收到该 `id` 的 `chat_done`,视同已停止
  (丢弃本轮后续 `delta`),插件随后迟到的 `delta` 会被宿主按 `id` 忽略。
- **`error` / `fatal` 的 `message`** 面向用户,用简体中文、可操作(如「缺少模型文件:
  models/model.gguf,请下载后放入插件目录」);与用户无关的诊断细节走 stderr。

最小交互时序:

```text
宿主                                             插件
 │ -- 启动 entry(无 --request) ──────────────────▶ │
 │ ◀─ stdout {"event":"ready","model":"…"} ─────── │
 │ -- stdin  {"event":"chat","id":"1","messages":[…]} ▶ │
 │ ◀─ stdout {"event":"delta","id":"1","text":"你"} ─ │
 │ ◀─ stdout {"event":"delta","id":"1","text":"好"} ─ │
 │ ◀─ stdout {"event":"chat_done","id":"1"} ────── │
 │ -- stdin  {"event":"chat","id":"2",…} ────────▶ │
 │ -- stdin  {"event":"cancel","id":"2"} ────────▶ │
 │ ◀─ stdout {"event":"chat_done","id":"2","cancelled":true} │
 │ -- 关闭 stdin(EOF) ───────────────────────────▶ │
 │ ◀─ 清理子进程后退出 ──────────────────────────── │
```

### 生命周期

- **启动时机**:宿主在检测到已启用且可加载的 `chat` 插件时(应用启动/启用插件/重新扫描/
  打开对话入口)拉起服务;同 id 的旧进程须先停掉再起新的。
- **不套用动作契约的超时与单飞行**:对话服务进程不设 10 分钟总超时。单轮看门狗由宿主侧实现
  决定(建议:连续 120 秒没有任何事件按超时处理并展示错误)。
- **停机顺序**:宿主先**关闭 stdin(EOF)**,插件必须停止自己拉起的子进程(例如
  llama-server)后退出;宿主等待 2 秒仍未退出则强杀进程,并在退出应用时保证没有孤儿进程。
  插件不得把子进程留到自己被杀之后继续运行。
- **崩溃/意外退出**:宿主向用户展示「对话服务已退出」并提供重试;不无限自动重启。
- **`fatal` 之后**:宿主停止该进程并保留提示;用户修好文件后可通过「重试/重新启用」再次启动。

### 资源与隐私约定

- **模型权重与第三方运行时由用户自备**:宿主不提供下载、不联网更新。插件把所需文件放在
  自己目录下(推荐 `models/`、`runtime/` 子目录),缺少时用 `fatal` 给出可操作的中文提示。
- 插件若自行启动子进程(如本地推理服务),必须只监听环回地址并在退出时清理(见上「停机顺序」)。
- 宿主不收集、不上传对话内容;模型是什么、是否联网由插件作者自负,须在插件说明中写清。

> **宿主实现状态**:以上「对话服务契约」为已定稿的接口。宿主侧的对话界面、`capabilities` 解析
> 与长驻服务管理**尚未实现**(排期见 `docs/ROADMAP.md` 的「插件体系」节);当前版本
> (v0.1.0)的宿主只消费动作插件。开发对话插件时可按本契约实现,并用「插件开发指南」里的
> 模拟宿主脚本联调。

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
| 对话能力(`capabilities: ["chat"]`) | 协议见本文「对话服务契约」;**宿主实现待做**(尚未解析 capabilities、无对话界面/服务管理) |
