# 插件开发指南

写给想给飞扬娘写本地插件的人(也包括以后的我们)。规格细节以
[插件协议](PLUGIN_PROTOCOL.md) 为准,本文是上手步骤、示例与踩坑清单。

## 0. 概览

插件是**进程外**的独立可执行程序:宿主不加载插件代码,只按清单启动进程、读它的
stdout NDJSON。插件安装是纯本地的(解压到目录),宿主不联网下载任何东西。

| 形态 | 声明方式 | 做什么 | 宿主接入 |
|---|---|---|---|
| **动作型**(默认) | 清单里的 `actions` | 一次性文件批处理:输入文件 → 输出结果 | 「工具箱 → 插件管理」动作按钮;Drop Hub 里对暂存文件出按钮。参考实现 `plugins/csmark_remover/` |
| **对话型** | `capabilities: ["chat"]` | 常驻服务:接收对话消息并流式返回回复 | **协议已定稿,宿主尚未实现**(见 [协议](PLUGIN_PROTOCOL.md)「对话服务契约」与本文第 5 节) |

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
    for stream in (sys.stdout, sys.stderr):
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

- 必填:`protocolVersion`(=1)、`id`、`name`、`version`、`platforms`。
- `platforms.<os-arch>.entry` 必须是**插件目录内的相对路径**(正斜杠,拒绝绝对路径、盘符、`..`)。
- `actions[].accepts` 取值:`*`(任意文件)、`directory`(文件夹)、`*.pdf`(扩展名,不区分大小写)、精确文件名。
- `capabilities` 是可选字符串数组,目前只定义了 `chat`(见第 5 节)。
- 解析是 fail-fast:任何字段非法整个插件显示「清单无效」并给出原因(不会半加载)。

## 3. 运行契约速查

### 3.1 动作型(已实现)

```
<插件目录>/<entry> [entryArgs…] --request <宿主写的临时请求 JSON>
```

请求文件:`{"protocol":1,"plugin":"<id>","action":"<actionId>","params":{"inputs":[...],"outputDir":null}}`。
stdout 逐行 NDJSON:`progress`(`current`/`total`/`message`,可选 `file`/`status`/`output`)
可发多次;`result`(`status`: `ok`/`partial`/`error`,`summary` 对象,`outputs` 目录数组,
可选 `message`)收尾一次。退出码 0 无错误。宿主 10 分钟兜底超时,取消=直接 kill。
stderr 只在「没有 result 且非 0 退出」时展示。

### 3.2 对话型(宿主待实现,接口已定稿,见第 5 节)

```
<插件目录>/<entry> [entryArgs…]          ← 不带 --request,常驻
```

stdin/stdout 双向 NDJSON:`ready` → 循环(`chat` → `delta`×N → `chat_done`/`error`)→
stdin EOF 时清理子进程退出。

## 4. 本地联调(动作插件)

开发期把插件目录放到仓库的 `build\plugins\hello_tool\`(仅 **debug 构建**会额外扫这个根,
不污染正式插件目录),在「工具箱 → 插件管理」点「重新扫描」即可看到:

```powershell
mkdir build\plugins\hello_tool
# 拷入 plugin.json 与入口可执行文件(entry 必须是 PE 可执行文件,如 PyInstaller 产出的 exe;
# 不能直接指向 .bat/.py 脚本——入口由宿主用 CreateProcess 直接启动)
flutter run -d windows
```

单独跑 worker 不需要宿主(便于调试协议):

```powershell
echo '{"protocol":1,"plugin":"hello_tool","action":"list_files","params":{"inputs":["C:\\Windows\\win.ini"]}}' > req.json
hello_tool.exe --request req.json
```

## 5. 对话插件开发(`capabilities: ["chat"]`)

> 状态提示:**协议已定稿,但宿主(v0.1.0 及本文档所在版本)尚未实现对话能力的解析、
> 界面与服务管理**。本节告诉你怎么按契约把插件做出来,以及怎么用模拟宿主脚本自行联调;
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
    for stream in (sys.stdout, sys.stderr):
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
"""模拟宿主:喂一条 chat、打印事件、最后关 stdin 模拟停机。"""
import json, subprocess

proc = subprocess.Popen(
    [r"<插件目录>\<entry>"],
    stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=None,
    text=True, encoding="utf-8")

def send(obj) -> None:
    proc.stdin.write(json.dumps(obj, ensure_ascii=False) + "\n")
    proc.stdin.flush()

send({"event": "chat", "id": "1",
      "messages": [{"role": "user", "content": "你好"}]})
for line in proc.stdout:
    line = line.strip()
    if not line:
        continue
    print(line)
    try:
        ev = json.loads(line)
    except ValueError:
        continue
    if ev.get("id") == "1" and ev.get("event") in ("chat_done", "error"):
        break
proc.stdin.close()          # EOF:模拟宿主停机
try:
    proc.wait(timeout=5)
except subprocess.TimeoutExpired:
    proc.kill()
```

逐项检查:有 `ready`、`delta` 拼起来等于完整回复、恰好一条 `chat_done`、`cancel` 有响应、
关 stdin 后进程退出且无残留子进程。

## 6. 打包与分发

- 构建产物:PyInstaller `--onedir` 可执行目录(参考 `plugins/csmark_remover/build_worker.ps1`)。
- **架构校验**:插件可执行文件必须是 x64 PE(`0x8664`);打包脚本里做 PE 机器类型检查
  (参考 `plugins/csmark_remover/build_worker.ps1` 的 `Assert-X64Pe`,ARM64 机器需显式
  使用 x64 Python)。
- zip 顶层是 `<id>/` 目录,内含 `plugin.json` 与载荷;命名建议
  `FeiyangPet-Plugin-<Name>-v<ver>-windows-x64.zip`,附 SHA256。
- 大资源(模型/运行时)**不要打进插件 zip**:让用户按插件自带说明(如 `README.md`)自行下载放到
  插件目录的约定子目录;插件启动时检查缺失并发 `fatal`。
- 清单里可写 `homepage` 指向插件说明/发布页。

## 7. 常见坑

- **管道编码**:Python 在管道下按系统 locale(中文 Windows=GBK)输出,中文事件会乱码。
  启动时 `stream.reconfigure(encoding="utf-8")`(本例已做)。
- **stdout 混入日志**:宿主只认 JSON 行,非 JSON 行会丢;调试打印一律走 stderr。
- **忘了 flush**:每行写完要 flush,否则宿主收不到。
- **一行太长/无换行**:NDJSON 必须以 `\n` 结束;一个 JSON 对象占一行。
- **action 加了 `--request` 忘记解析**:请求文件是 UTF-8 JSON,路径可能是中文,按 UTF-8 读。
- **超时**:动作插件 10 分钟一刀切;长任务按文件粒度发 `progress` 让用户能取消。
- **入口路径**:必须相对插件目录;`..`、绝对路径会被清单校验拒绝。
- **对话服务的子进程**:用户按 Ctrl+C 或宿主强杀时,记得先关掉 llama-server 之类子进程。

## 8. 当前状态与路线

| 能力 | 协议 | 宿主实现 |
|---|---|---|
| 动作型(`actions`,一次性文件工具) | 已定稿 | **已实现**(v0.1.0) |
| 对话型(`capabilities: ["chat"]`) | 已定稿(本文第 5 节 + 协议「对话服务契约」) | **待实现**:capabilities 解析、对话界面、长驻服务管理与启停;排期见 `docs/ROADMAP.md` |

宿主实现对话能力时,会按 [PLUGIN_PROTOCOL.md](PLUGIN_PROTOCOL.md) 的契约解析
`capabilities`、管理 `chat` 服务进程并在面板接入统一对话界面;已按本指南开发的插件无需改动。
