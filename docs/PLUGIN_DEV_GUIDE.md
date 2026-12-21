# 插件开发指南

写给想给飞扬娘写本地插件的人(也包括以后的我们)。规格细节以
[插件协议](PLUGIN_PROTOCOL.md) 为准,本文是上手步骤、示例与踩坑清单。

## 0. 概览

动作型与常驻服务型插件是**进程外**的独立可执行程序:宿主不加载插件代码,只按清单启动进程、读它的
stdout NDJSON;皮肤包与工具箱目录包是纯内容包(无进程、无 stdout 契约),宿主直接读取插件目录里的
图片或 JSON。插件安装是纯本地的(解压到目录),宿主不联网下载插件;插件自身的模型/运行时也由用户自备(见第 5 节)。

| 形态 | 声明方式 | 做什么 | 宿主接入 |
|---|---|---|---|
| **动作型**(默认) | 清单里的 `actions` | 一次性文件批处理:输入文件 → 输出结果(`accepts` 留空 = 无输入命令) | 「工具箱 → 插件管理」动作按钮;Drop Hub 里对暂存文件出按钮。参考实现 `plugins/csmark_remover/` |
| **对话型** | `capabilities: ["chat"]` | 常驻服务:接收对话消息并流式返回回复 | **协议已定稿;capabilities 解析与校验已支持,常驻服务与对话界面待实现**(见 [协议](PLUGIN_PROTOCOL.md)「对话服务契约」与本文第 5 节) |
| **事件型** | `capabilities: ["events"]` | 常驻服务:接收宿主生命周期事件,可让桌宠冒气泡(`say`) | **协议已定稿;清单解析已支持,宿主事件推送与服务管理待实现**(协议「事件服务契约」、本文第 6 节) |
| **皮肤包** | `capabilities: ["skin"]` | 纯内容包(无进程):替换 10 个姿态的立绘文件 | **协议已定稿;清单解析与纯内容包放宽已支持,立绘渲染与皮肤选择界面待实现**(协议「皮肤能力」、本文第 7 节) |
| **工具箱目录包** | `capabilities: ["toolbox"]` | 纯内容包(无进程):提供外部工具/链接的只读目录,由宿主渲染进现有「工具箱」界面 | **已实现**(协议「工具箱目录能力」、本文第 8 节);参考插件 `plugins/tubatu_toolbox/` |
| **台词包** | — | 自定义台词 | **暂不规划**:台词是宿主代码常量并带关键词过滤,需先重构宿主;仅在协议里登记 |

插件目录:

```
%APPDATA%\feiyang\Feiyang Pet\plugins\<id>\plugin.json   ← 正式(用户手动解压到这里)
<仓库>\build\plugins\<id>\plugin.json                    ← 仅 debug 构建附加扫描,本地开发用
```

`id` 必须匹配 `^[a-z][a-z0-9_]{1,63}$`;同 id 两个根都有时用户数据目录优先。装好/改完
在「工具箱 → 插件管理」点「重新扫描」。

## 1. 快速上手:最小动作插件

**`plugin.json`**

```json
{
  "protocolVersion": 1,
  "id": "hello_tool",
  "name": "示例工具",
  "version": "0.1.0",
  "description": "把输入文件列一遍",
  "platforms": {
    "windows-x64": { "entry": "hello_tool/hello_tool.exe", "entryArgs": [] }
  },
  "actions": [
    { "id": "list_files", "title": "列出文件(示例)", "accepts": ["*"] }
  ]
}
```

**worker 骨架(一次性动作)**

```python
#!/usr/bin/env python3
import argparse, json, sys
from pathlib import Path

def emit(payload: dict) -> None:
    print(json.dumps(payload, ensure_ascii=False), flush=True)

def main() -> int:
    # 管道下 Python 默认按系统 locale(中文 Windows 是 GBK)输出,必须显式切 UTF-8
    for stream in (sys.stdin, sys.stdout, sys.stderr):
        if stream is not None and hasattr(stream, "reconfigure"):
            stream.reconfigure(encoding="utf-8")

    parser = argparse.ArgumentParser()
    parser.add_argument("--request", "-r", required=True)
    args = parser.parse_args()
    request = json.loads(Path(args.request).read_text(encoding="utf-8"))
    inputs = list(request["params"].get("inputs") or [])

    emit({"event": "progress", "current": 0, "total": len(inputs), "message": "开始…"})
    for i, path in enumerate(inputs, 1):
        emit({"event": "progress", "current": i, "total": len(inputs),
              "file": Path(path).name, "status": "ok", "message": "处理完毕"})
    emit({"event": "result", "status": "ok",
          "summary": {"success": len(inputs), "skipped": 0, "errors": 0},
          "outputs": []})
    return 0

if __name__ == "__main__":
    sys.exit(main())
```

**打包 zip(布局约定)**

```
FeiyangPet-Plugin-HelloTool-v0.1.0-windows-x64.zip
└── hello_tool/            ← 顶层目录名 = 插件 id
    ├── plugin.json
    └── hello_tool/        ← PyInstaller onedir 载荷(或你的任意可执行文件)
        ├── hello_tool.exe
        └── _internal/…
```

用户解压到插件根 → 得到 `<plugins>\hello_tool\plugin.json`。仓库里
`plugins/csmark_remover/build_plugin.ps1` 是可抄的参考流水线:单测门禁 → PyInstaller
onedir 构建 → **PE 机器类型校验(必须 x64,0x8664)** → 组装 zip + SHA256。

## 2. 清单字段速查

完整字段语义见 [PLUGIN_PROTOCOL.md](PLUGIN_PROTOCOL.md)「清单 plugin.json」。要点:

- 必填:`protocolVersion`(=1)、`id`、`name`、`version`;`platforms` 仅在进程型插件
  (声明 `chat`/`events` 或 `actions` 非空)时必填——纯内容包(`skin`/`toolbox` 且无 `actions`)
  可省略 `platforms` 与入口(宿主已按此规则加载)。
- `platforms.<os-arch>.entry` 必须是**插件目录内的相对路径**(推荐正斜杠,反斜杠会被规范化接受;
  拒绝绝对路径、盘符、`..`)。
- `actions[].accepts` 取值:`*`(任意文件,不匹配文件夹)、`directory`(磁盘上存在的文件夹)、
  `*.pdf`(按文件名匹配扩展名)、精确文件名(按文件名匹配);规则不区分大小写、首尾空白忽略。
  **省略或空数组 = 无输入动作(命令)**,见 3.4。
- `capabilities` 是可选字符串数组:`chat`(第 5 节)、`events`(第 6 节)、`skin`(第 7 节)、
  `toolbox`(第 8 节);未知值宿主静默忽略,类型非法(非数组/元素非字符串)按清单无效处理。
  `skin` 能力另有顶层 `skin` 字段(见 7.1),`toolbox` 能力另有可选顶层 `toolbox` 字段
  (见第 8 节)。宿主已解析 `capabilities` 并实现 `toolbox`;其余能力的宿主实现进度见第 11 节。
- 解析是 fail-fast:必填字段缺失/类型错误、JSON 解析失败或字段值非法时,整个插件显示
  「清单无效」并给出原因(不会半加载)。

## 3. 运行契约速查

### 3.1 动作型(已实现)

```
<插件目录>/<entry> [entryArgs…] --request <宿主写的临时请求 JSON>
```

请求文件:`{"protocol":1,"plugin":"<id>","action":"<actionId>","params":{"inputs":[...],"outputDir":null}}`。
stdout 逐行 NDJSON:`progress`(`current`/`total`/`message`,可选 `file`/`status`/`output`)
可发多次;`result`(`status`: `ok`/`partial`/`error`,`summary` 对象,`outputs` 目录数组,
可选 `message`)收尾一次。退出码 0 无错误。宿主 10 分钟兜底超时,取消=直接 kill(不清理子进程);
同一插件同一时刻只跑一个动作(单飞行,重复触发被忽略)。stderr 只在「没有 result 且非 0 退出」时
作为错误展示(stderr 为空时显示「插件异常退出(code=…)」)。

### 3.2 对话型(宿主待实现,接口已定稿,见第 5 节)

```
<插件目录>/<entry> [entryArgs…]          ← 不带 --request,常驻
```

stdin/stdout 双向 NDJSON:`ready` → 循环(`chat` → `delta`×N → `chat_done`/`error`)→
stdin EOF 时清理子进程退出。

### 3.3 事件型(宿主待实现,接口已定稿,见第 6 节)

```
<插件目录>/<entry> [entryArgs…]          ← 不带 --request,常驻
```

与对话型的进程/生命周期规则相同,但方向是:宿主往 stdin 发
`{"event":"host_event","name":"<事件名>","data":{…}}`;插件往 stdout 回 `ready` / `say`
(桌宠气泡:`text` + 可选 `durationMs`/`highlight`/`allowWhenSilent`)/ `error` / `fatal`。
事件名与 `data` 字段见协议「事件服务契约」。

### 3.4 无输入动作(宿主待实现,已定稿)

`actions[].accepts` 省略或为空数组 → 该动作是**无输入命令**:宿主只在插件管理卡片上出按钮,
点击直接运行(`params.inputs: []`),不弹文件选择器、不进 Drop Hub 匹配。其余同 3.1。
宿主当前版本的「插件管理」页动作按钮仍会先弹文件选择器,待宿主按约定调整。

## 4. 本地联调(动作插件)

开发期把插件目录放到仓库的 `build\plugins\hello_tool\`(仅 **debug 构建**会额外扫这个根,
不污染正式插件目录),在「工具箱 → 插件管理」点「重新扫描」即可看到:

```powershell
mkdir build\plugins\hello_tool
# 拷入 plugin.json 与入口可执行文件(entry 必须是 PE 可执行文件,如 PyInstaller 产出的 exe;
# 不能直接指向 .bat/.py 脚本——入口由宿主用 CreateProcess 直接启动)
flutter run -d windows
```

单独跑 worker 不需要宿主(便于调试协议)。注意 Windows PowerShell 5 的 `echo '…' > 文件` 默认写
UTF-16LE 带 BOM,worker 按 UTF-8 读会失败;用 .NET 写无 BOM 的 UTF-8:

```powershell
[System.IO.File]::WriteAllText("$PWD\req.json",
  '{"protocol":1,"plugin":"hello_tool","action":"list_files","params":{"inputs":["C:\\Windows\\win.ini"]}}',
  [System.Text.UTF8Encoding]::new($false))
hello_tool.exe --request req.json
```

## 5. 对话插件开发(`capabilities: ["chat"]`)

> 状态提示:**协议已定稿;宿主已解析 `capabilities` 并按规则校验 `platforms`/入口,但对话界面与
> 常驻服务管理尚未实现**。本节告诉你怎么按契约把插件做出来,以及怎么用模拟宿主脚本自行联调;
> 等宿主实现后直接可用。

### 5.1 契约要点(详见协议「对话服务契约」)

1. 清单加 `"capabilities": ["chat"]`,`entry` 是**常驻服务入口**(宿主不带 `--request` 启动)。
2. 启动后初始化,完成后发 `{"event":"ready","model":"…"}`(`model` 与 `info` 都是可选信息字段,
   宿主可展示);起不来就发 `{"event":"fatal","message":"面向用户的中文原因"}` 并退出。
3. 宿主往 stdin 写 `{"event":"chat","id":"…","messages":[…],"params":{…}}`(每轮全量历史,
   含 system 消息);你回若干 `{"event":"delta","id":"…","text":"…"}`,最后恰好一条
   `{"event":"chat_done","id":"…"}` 或 `{"event":"error","id":"…","message":"…"}`。
4. `{"event":"cancel","id":"…"}` 时尽快停止生成并回 `chat_done{"cancelled":true}`。
5. 宿主关闭 stdin(EOF)即停机信号:先终止你自己拉起的子进程(如 llama-server)再退出。
6. stdout **只放 JSON 行**(UTF-8,写后 flush);日志一律写 stderr。

### 5.2 最小对话插件骨架(Python)

```python
#!/usr/bin/env python3
"""最小对话插件:逐字回显。真实插件把 run_chat 换成模型推理。"""
import json, sys, threading, time

_cancels: dict[str, threading.Event] = {}

def emit(payload: dict) -> None:
    print(json.dumps(payload, ensure_ascii=False), flush=True)

def run_chat(req_id: str, messages: list) -> None:
    cancel = _cancels[req_id] = threading.Event()
    try:
        text = next((m.get("content", "") for m in reversed(messages)
                     if m.get("role") == "user"), "")
        reply = f"收到:{text}"
        for ch in reply:
            if cancel.is_set():
                emit({"event": "chat_done", "id": req_id, "cancelled": True})
                return
            emit({"event": "delta", "id": req_id, "text": ch})
            time.sleep(0.02)
        emit({"event": "chat_done", "id": req_id})
    except Exception as exc:  # noqa: BLE001
        emit({"event": "error", "id": req_id, "message": f"生成失败:{exc}"})
    finally:
        _cancels.pop(req_id, None)

def main() -> int:
    for stream in (sys.stdin, sys.stdout, sys.stderr):
        if stream is not None and hasattr(stream, "reconfigure"):
            stream.reconfigure(encoding="utf-8")

    # TODO: 在这里加载模型 / 启动子进程;失败示例:
    # emit({"event":"fatal","message":"缺少模型文件:models/model.gguf,请下载后放入插件目录"})
    # return 1
    emit({"event": "ready", "model": "echo-demo"})

    for line in sys.stdin:                 # EOF = 宿主在停机
        line = line.strip()
        if not line:
            continue
        try:
            event = json.loads(line)
        except ValueError:
            continue                       # 非 JSON 忽略
        if not isinstance(event, dict):
            continue
        kind, req_id = event.get("event"), str(event.get("id", ""))
        if kind == "chat":
            # 独立线程处理,主线程继续读 stdin,这样 cancel 才收得到
            threading.Thread(
                target=run_chat, args=(req_id, event.get("messages") or []),
                daemon=True).start()
        elif kind == "cancel":
            ev = _cancels.get(req_id)
            if ev is not None:
                ev.set()
        # 不认识的 event 直接忽略
    # TODO: 在此终止你拉起的子进程(如 llama-server)
    return 0

if __name__ == "__main__":
    sys.exit(main())
```

### 5.3 llama.cpp 参考配方(本地大模型)

这是协议的主要目标场景:用户自己准备运行时和模型,插件做「翻译层」。

1. **用户准备**:从 llama.cpp Releases 下载 Windows x64 包(CPU 版 `llama-bXXXX-bin-win-cpu-x64.zip`
   或 Vulkan 版 `…-win-vulkan-x64.zip`),解压出 `llama-server.exe` 等放进插件目录的
   `runtime/`;GGUF 模型放进 `models/`。宿主不下载、不代管这些文件。
2. **启动**:找模型(`models/*.gguf`,可按 `params`/插件约定选择)与运行时,缺任何一样就发
   `fatal`,文案给出文件路径与处理办法。以空闲端口启动 `llama-server.exe`:
   ```
   llama-server.exe -m models\<model>.gguf --host 127.0.0.1 --port <port> -c 4096 -ngl 99
   ```
   (`-ngl` 仅 GPU/Vulkan 构建可用;可先试 Vulkan 失败再回退 CPU——探测失败原因记 stderr)。
   轮询 `GET http://127.0.0.1:<port>/health` 直到 200 后发 `ready`。大模型首次加载可达分钟级,
   期间不要发协议事件。
3. **转发对话**:收到 `chat` → `POST /v1/chat/completions`,body 例如
   `{"messages":[<宿主给的 messages>],"stream":true}`;逐行读 SSE 响应里的 `data:` 行,
   解析 `choices[0].delta.content` 作为 `delta` 事件转发(空增量忽略);遇到 `data: [DONE]`
   或流结束发 `chat_done`(可在 `usage` 里附 `promptTokens`/`completionTokens`)。
4. **取消**:把当前 HTTP 连接/流读循环中断,回 `chat_done{"cancelled":true}`(llama-server
   本身无需重启,后续 `chat` 继续用同一个服务)。
5. **停机**:stdin EOF 或收到宿主结束信号 → 先终止 `llama-server.exe` 子进程再退出;
   不要把子进程留成孤儿。**只监听 127.0.0.1**,不要 `--host 0.0.0.0`。
6. 出错时:`chat` 这一轮失败发 `error`(`id` + 中文 `message`);`llama-server` 整个挂掉发
   `fatal` 并退出,让宿主走「对话服务已退出」的提示。

### 5.4 用模拟宿主联调

没有宿主聊天界面时,用一个脚本当宿主(把入口换成你的 exe):

```python
#!/usr/bin/env python3
"""模拟宿主:喂一条 chat 并验证取消,打印事件,最后关 stdin 模拟停机。"""
import json, subprocess

proc = subprocess.Popen(
    [r"<插件目录>\<entry>"],
    stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=None,
    text=True, encoding="utf-8")

def send(obj) -> None:
    proc.stdin.write(json.dumps(obj, ensure_ascii=False) + "\n")
    proc.stdin.flush()

def wait_terminal(req_id: str) -> None:
    for line in proc.stdout:
        line = line.strip()
        if not line:
            continue
        print(line)
        try:
            ev = json.loads(line)
        except ValueError:
            continue
        if ev.get("id") == req_id and ev.get("event") in ("chat_done", "error"):
            return

send({"event": "chat", "id": "1",
      "messages": [{"role": "user", "content": "你好"}]})
wait_terminal("1")
# 取消路径:发一条长回答后立刻 cancel,应尽快收到 chat_done{cancelled:true}
send({"event": "chat", "id": "2",
      "messages": [{"role": "user", "content": "数到一百"}]})
send({"event": "cancel", "id": "2"})
wait_terminal("2")
proc.stdin.close()          # EOF:模拟宿主停机
try:
    proc.wait(timeout=5)
except subprocess.TimeoutExpired:
    proc.kill()
```

逐项检查:有 `ready`、`delta` 拼起来等于完整回复、恰好一条 `chat_done`、第二条收到
`chat_done` 且 `cancelled` 为 true、关 stdin 后进程退出且无残留子进程。

## 6. 事件/提醒插件开发(`capabilities: ["events"]`)

> 状态:协议已定稿;宿主已支持清单 `capabilities` 解析与校验,常驻服务、事件推送与气泡回调尚未实现
> (与第 5 节对话能力同批待做)。可按契约先写、用模拟宿主联调。

### 6.1 契约要点(详见协议「事件服务契约」)

1. 清单加 `"capabilities": ["events"]`;入口是常驻服务(与对话插件相同的启动/就绪/停机规则:
   不带 `--request`、`ready`/`fatal`、stdout 只放 JSON 行、日志走 stderr、stdin EOF 时清理子进程退出)。
2. 宿主推事件:`{"event":"host_event","name":"focus_finished","data":{…},"ts":"…"}`;无需回应。
   宿主可能新增事件名/字段,不认识的直接忽略。
3. 要提醒用户就发 `{"event":"say","text":"…","durationMs":4000,"highlight":false}`;`text` 控制在
   约 40 个汉字内(240×320 桌宠窗气泡只放得下 2–3 行);静音模式下默认不显示,除非
   `allowWhenSilent: true`。别刷屏(建议间隔 ≥ 10 秒)。
4. 宿主当前承诺的事件:`app_start`、`day_change`、`focus_started`、`focus_finished`、
   `rest_finished`、`focus_stopped`、`course_reminder`、`file_dropped`(字段见协议表)。

### 6.2 最小事件插件骨架(Python)

```python
#!/usr/bin/env python3
"""事件插件示例:番茄钟结束时让桌宠冒一句话。"""
import json, sys

def emit(payload: dict) -> None:
    print(json.dumps(payload, ensure_ascii=False), flush=True)

def main() -> int:
    for stream in (sys.stdin, sys.stdout, sys.stderr):
        if stream is not None and hasattr(stream, "reconfigure"):
            stream.reconfigure(encoding="utf-8")
    emit({"event": "ready"})
    for line in sys.stdin:                 # EOF = 宿主在停机
        line = line.strip()
        if not line:
            continue
        try:
            ev = json.loads(line)
        except ValueError:
            continue
        if not isinstance(ev, dict) or ev.get("event") != "host_event":
            continue
        name, data = ev.get("name"), ev.get("data") or {}
        if name == "focus_finished":
            emit({"event": "say",
                  "text": f"专注完成了,已经 {data.get('todayMinutes', 0)} 分钟啦,起来休息一下~",
                  "durationMs": 6000, "highlight": True})
        elif name == "course_reminder":
            emit({"event": "say",
                  "text": f"下节课:{data.get('courseName', '')} {data.get('remainingMinutes', '')} 分钟后开始"})
        # 不认识的事件名 / 字段:忽略
    return 0

if __name__ == "__main__":
    sys.exit(main())
```

联调方式同 5.4:用模拟宿主脚本往 stdin 写
`{"event":"host_event","name":"focus_finished","data":{"todayMinutes":50}}`,看 stdout 是否回 `say`;
再关 stdin 看进程是否干净退出。

## 7. 皮肤(立绘)包开发(`capabilities: ["skin"]`)

> 状态:协议已定稿;宿主已支持清单 `capabilities` 解析与纯内容包省略 `platforms` 的加载,立绘渲染与
> 皮肤选择界面尚未实现。皮肤是纯内容包,不需要可执行文件。

### 7.1 清单

```json
{
  "protocolVersion": 1,
  "id": "my_skin",
  "name": "示例皮肤",
  "version": "0.1.0",
  "description": "给飞扬娘换一套立绘",
  "capabilities": ["skin"],
  "skin": {
    "poses": {
      "stand":    { "file": "pose/stand.webp", "dark": "pose/stand_dark.webp" },
      "smile":    { "file": "pose/smile.webp", "dark": "pose/smile_dark.webp" },
      "coffee":   { "file": "pose/coffee.webp" },
      "thumbsup": { "file": "pose/thumbsup.webp", "dark": "pose/thumbsup_dark.webp" }
    }
  }
}
```

- 姿态名(10 个):`stand`(站立)· `smile`(微笑)· `thumbsup`(点赞)· `salute`(敬礼)· `cool`(酷)·
  `lively`(挥手)· `coffee`(咖啡)· `wink`(眨眼)· `angry`(生气)· `shocked`(震惊);未提供的姿态
  宿主回退内置立绘,所以可以只替换你要改的几个。
- 每个姿态:`file`(浅色主题,必填)、`dark`(深色主题,可选;缺省回退 `file`)。宿主默认主题是深色,
  建议两份都给。
- 路径必须是插件目录内相对路径(不能绝对路径/盘符/`..`;与 `entry` 同样的防逃逸校验)。

### 7.2 目录与打包(zip)

```
FeiyangPet-Plugin-MySkin-v0.1.0.zip
└── my_skin/
    ├── plugin.json
    └── pose/
        ├── stand.webp
        ├── stand_dark.webp
        └── …
```

纯内容包没有 `platforms`/构建脚本,直接压缩目录即可,不需要 PE 校验。

### 7.3 素材规格(建议)

规格以 [协议](PLUGIN_PROTOCOL.md)「皮肤能力 → 素材要求」为准(透明底、底对齐、约 360–720px、
整套建议 ≤ 2MB、命中区 28% / 52% 建议)。补充两条:

- 当前宿主默认主题是深色,`dark` 变体建议务必提供。
- 不要修改仓库 `assets/mascot/`(生成物,由 `tool/gen_mascot.py` 生成);皮肤全部放在插件目录。

## 8. 工具箱目录包开发(`capabilities: ["toolbox"]`)

> 状态:**已实现**(协议「工具箱目录能力」)。纯内容包,不需要可执行文件;参考插件 `plugins/tubatu_toolbox/`。

### 8.1 清单与目录

`plugin.json`(关键字段):

```json
{
  "protocolVersion": 1,
  "id": "my_toolbox",
  "name": "我的工具箱目录",
  "version": "1.0.0",
  "description": "一份外部工具目录",
  "capabilities": ["toolbox"],
  "toolbox": { "catalog": "toolbox.json" }
}
```

- `toolbox` 可省略(默认读 `toolbox.json`);`toolbox.catalog` 必须是插件目录内相对路径(拒绝绝对路径、盘符与 `..`)。
- 纯目录插件不要写 `platforms`/`entry`/`actions`;若同时写了非空 `actions`,就需要按进程型插件提供入口。

`toolbox.json` 最小示例:

```json
{
  "schemaVersion": 1,
  "sourceLabel": "示例收录",
  "categories": [
    { "id": "cpu", "title": "处理器工具", "description": "频率、温度与跑分" }
  ],
  "tools": [
    {
      "id": "cpuz",
      "name": "CPU-Z",
      "category": "cpu",
      "summary": "处理器、主板、内存与显卡参数速查",
      "detail": "CPUID 出品的轻量硬件信息工具……",
      "risk": "可选的风险提示",
      "url": "https://www.cpuid.com/softwares/cpu-z.html",
      "vendor": "CPUID",
      "tags": ["处理器", "频率", "SPD"]
    }
  ]
}
```

字段语义、默认值、校验与合并/去重规则以 [协议](PLUGIN_PROTOCOL.md)「工具箱目录能力」为准。要点:

- 目录只放**引用/推荐**:`url` 必须是有效 HTTPS 链接;宿主只在详情里显示并由用户点击「访问官网」用系统默认浏览器打开,不下载、不安装、不执行。
- 文本按纯文本渲染,不支持 HTML/Markdown;未知字段忽略,可选字段缺省有默认值(`summary`/`detail` 为 `''`,`tags` 为 `[]`,`official` 为 `true`,`openSource` 为 `false`,`risk`/`vendor` 为空)。
- 目录无效/缺失不会拖垮宿主:插件仍可加载,插件管理卡片显示「工具箱目录不可用:原因」,不贡献条目;内置工具与其他插件不受影响。
- 行上来源徽标取 `sourceLabel`,缺省为插件显示名;`official:false` 标「第三方来源」,`openSource:true` 标「开源」;`risk` 非空标「注意」并在详情显示警告条。
- 搜索覆盖名称、摘要、详情、分类标题、标签、厂商、来源徽标与插件显示名。
- 条目 `id` 全局去重:内置优先,插件之间按插件 id 字典序先到先得;分类 id 与内置同名时并入内置分类,新分类按插件 id 字典序追加。
- 启用/停用开关、「重新扫描」与删除插件目录后重新扫描都会即时更新界面;宿主不复制目录到别处,每次扫描从插件目录重新读取。

### 8.2 目录与打包(zip)

```text
FeiyangPet-Plugin-MyToolbox-v1.0.0.zip
└── my_toolbox/
    ├── plugin.json
    ├── toolbox.json
    └── README.md(可选)
```

纯内容包没有 `platforms`/构建脚本与 PE 校验,直接压缩 `<id>/` 目录即可,顶层必须是 `<id>/`。
本地联调:把目录放到 `%APPDATA%\feiyang\Feiyang Pet\plugins\my_toolbox\`(或 debug 构建的
`build/plugins/`),在「工具箱 → 插件管理」点「重新扫描」并启用;条目应出现在「查找工具」的分类与
搜索中。停用或删除目录后重新扫描,条目随即隐藏。参考插件 `plugins/tubatu_toolbox/` 含 64 条、
7 个分类与完整来源声明,可作为搬运自有目录的模板。

## 9. 进程型插件打包与分发

(纯内容包 `skin`/`toolbox` 不走本节流程,见 7.2、8.2 与协议「打包与分发」的例外说明。)

- 构建产物:PyInstaller `--onedir` 可执行目录(参考 `plugins/csmark_remover/build_worker.ps1`)。
- **架构校验**:插件可执行文件必须是 x64 PE(`0x8664`);打包脚本里做 PE 机器类型检查
  (参考 `plugins/csmark_remover/build_worker.ps1` 的 `Assert-X64Pe`,ARM64 机器需显式
  使用 x64 Python)。宿主清单校验不检查 PE,启动失败时显示「启动插件失败」。
- zip 顶层是 `<id>/` 目录,内含 `plugin.json` 与载荷;命名建议
  `FeiyangPet-Plugin-<Name>-v<ver>-windows-x64.zip`,构建脚本打印 SHA256(汇总写入
  `SHA256SUMS.txt` 由 `tool/package_release.ps1` 完成)。
- 大资源(模型/运行时)**不要打进插件 zip**:让用户按插件自带说明(如 `README.md`)自行下载放到
  插件目录的约定子目录。常驻服务型(`chat`/`events`)插件启动时检查缺失并发 `fatal`;动作型插件
  用 `result` 的 `error` 状态 + `message`(或 stderr + 非 0 退出)报告缺失。
- 清单里可写 `homepage` 指向插件说明/发布页。

## 10. 常见坑

- **管道编码**:Python 在管道下按系统 locale(中文 Windows=GBK)编解码,中文事件会乱码、读 stdin
  时可能直接报解码错误。启动时把 `sys.stdin` / `sys.stdout` / `sys.stderr` 都
  `reconfigure(encoding="utf-8")`(本例已做)。
- **stdout 混入日志**:宿主只认 JSON 行,非 JSON 行会丢;调试打印一律走 stderr。
- **忘了 flush**:每行写完要 flush,否则宿主收不到。
- **一行太长/无换行**:NDJSON 必须以 `\n` 结束;一个 JSON 对象占一行。
- **action 加了 `--request` 忘记解析**:请求文件是 UTF-8 JSON,路径可能是中文,按 UTF-8 读。
- **超时**:动作插件 10 分钟一刀切;长任务按文件粒度发 `progress` 让用户能取消。
- **入口路径**:必须相对插件目录;`..`、绝对路径会被清单校验拒绝。
- **对话/事件服务的子进程**:用户按 Ctrl+C 或宿主强杀时,记得先关掉 llama-server 之类子进程。
- **事件插件的 `say` 刷屏**:宿主可能限流/丢弃;控制频率与文案长度。
- **皮肤路径**:沿用 `file`/`dark` 相对插件目录的路径,别写绝对路径;只改插件目录,别碰
  `assets/mascot/`(脚本生成物)。

## 11. 当前状态与路线

| 能力 | 协议 | 宿主实现 |
|---|---|---|
| 动作型(`actions`,一次性文件工具) | 已定稿 | **已实现**(v0.1.0) |
| 无输入动作(`accepts` 省略/空) | 已定稿(协议「无输入动作」) | **待实现**:宿主动作按钮当前仍会先弹文件选择器 |
| 对话型(`capabilities: ["chat"]`) | 已定稿(本文第 5 节 + 协议「对话服务契约」) | **部分实现**:`capabilities` 解析、类型校验与 platforms 必填规则已支持;对话界面、长驻服务管理与启停待实现;排期见 `docs/ROADMAP.md` |
| 事件型(`capabilities: ["events"]`) | 已定稿(本文第 6 节 + 协议「事件服务契约」) | **部分实现**:`capabilities` 解析与 platforms 校验已支持;宿主事件推送、服务管理、气泡回调(气泡通道 `sayNotice` 已存在)待实现 |
| 皮肤包(`capabilities: ["skin"]`) | 已定稿(本文第 7 节 + 协议「皮肤能力」) | **部分实现**:`capabilities` 解析与纯内容包省略 `platforms` 的放宽已支持;本地图片渲染与皮肤选择界面待实现 |
| 工具箱目录包(`capabilities: ["toolbox"]`) | 已定稿(本文第 8 节 + 协议「工具箱目录能力」) | **已实现**:清单解析与纯内容放松宽、目录解析/校验、启停/重扫更新、与内置工具合并去重、来源徽标/风险提示/详情/HTTPS 外链;参考插件 `plugins/tubatu_toolbox/` |
| 台词包(`lines`) | **暂不规划**(仅登记) | — |

宿主实现这些能力时,会按 [PLUGIN_PROTOCOL.md](PLUGIN_PROTOCOL.md) 的契约解析
`capabilities`、管理常驻服务进程、接入对话界面 / 事件推送 / 皮肤渲染;`capabilities` 解析与
`toolbox` 内容能力已经落地,其余能力的宿主实现进度见上表;已按本指南开发的插件无需改动。
