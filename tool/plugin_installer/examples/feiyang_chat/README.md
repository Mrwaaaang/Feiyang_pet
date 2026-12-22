# 飞扬娘本地聊天插件 v0.7.0（双模式 + 通用联网搜索）

遵循飞扬娘本地插件协议 v1。本版本把聊天能力升级为**双模式**，以适配作者最新插件协议：

1. **宿主对话服务模式（作者协议 `capabilities: ["chat"]`）**：宿主不带参数启动 `feiyang_chat_bridge.exe` 时，它是一个常驻 stdio NDJSON 对话后端，按协议提供 `ready` / `delta` / `chat_done` / `error` / `fatal`，支持 `chat` 全量历史、`cancel` 快速取消、stdin EOF 清理 `llama-server` 子进程。宿主统一提供对话界面，插件只做本地模型推理后端。
2. **独立窗口动作回退（兼容当前宿主 v0.1.0）**：宿主以 `--request <请求文件>` 调用同一入口时，启动 `app\feiyang_pet.exe`（独立 `Feiyang Chat` 桌面窗口）并输出一条 `result` 后退出。当前上游宿主只实现了动作型插件，尚未解析 `capabilities`；因此 v0.1.0 上仍走这个完全可用的独立窗口，等宿主实现 `chat` 能力后同一插件无需改动即可被宿主对话界面接入。

> 对比说明：作者的 `capabilities:["chat"]`（常驻双向 NDJSON、宿主统一 UI/服务管理、`cancel`、`ready/delta/chat_done/fatal` 生命周期、无输入动作、`events`/`skin` 扩展）在架构上更先进；但它目前在上游只有文档与协议，宿主实现明确为「待实现」。全量切换会让聊天在当前 v0.1.0 宿主上不可用，因此采用双模式：现在可用，未来原生接入。

## 安装

运行安装程序（由通用插件安装器框架生成）：

```text
FeiyangPet-Plugin-feiyang_chat-Setup-0.7.0.exe
```

- 仅当前用户安装，无需管理员权限；自动装到宿主扫描目录：
  `%APPDATA%\feiyang\Feiyang Pet\plugins\feiyang_chat\`
- 默认创建开始菜单快捷方式「飞扬娘本地聊天」与卸载项；桌面快捷方式可选；完成页可启动独立窗口。
- 沿用 AppId `{C9F1B2E4-7A6D-4E3B-9F2C-5D8A1B3E6F70}`，可从 0.5.4 安装器覆盖升级，仅保留一条卸载项。
- 卸载在 Windows「设置 → 应用」或开始菜单操作；仅移除插件文件与快捷方式，保留已下载的模型与配置。

## 使用

### 当前宿主（v0.1.0，仅动作插件）

- 开始菜单/桌面快捷方式直接打开独立 `Feiyang Chat` 窗口；或在宿主「工具箱 → 插件管理 → 重新扫描」后点击「打开本地聊天」。当前协议动作入口会先弹文件选择框，**任选一个文件确认**即可（插件忽略该文件）；也可把任意文件拖入中转站触发。
- 首次在独立窗口点模型卡片「下载并加载」：模型与 `llama.cpp` 运行时从更新服务器 `https://feiyangup.misakamikoto.com.cn` 按需下载、校验 SHA-256，存到 `%APPDATA%\feiyang\Feiyang Pet\dlc\chat-*`（与主程序共享）。独立窗口保留全部体验：三款 Gemma、Vulkan/CPU 自动回退、流式逐字、单 Enter 换行/快速双回车发送、生成中预输入、2–6 行输入框、自定义性格、图片输入、模型切换/停止/卸载。

### 未来宿主（实现 `capabilities: ["chat"]` 后）

宿主检测到 `"capabilities": ["chat"]` 后不带参数启动 `feiyang_chat_bridge.exe`，通过 stdin/stdout NDJSON 对话：发送 `{"event":"chat","id":"…","messages":[…],"params":{…}}`，接收 `delta` 与恰好一条 `chat_done`/`error`；`cancel` 立即回 `chat_done{cancelled:true}`；关闭 stdin 后服务清理子进程并退出。宿主拥有对话界面与 system 提示词，插件仅提供本地推理后端。

- 模型选择：默认优先 `chat-gemma3-1b`（启动快），否则取第一个已安装聊天模型；可用环境变量 `FEIYANG_CHAT_MODEL` 指定包 id / modelId / 显示名。支持图片时由宿主按 OpenAI messages 格式发送。
- 加速：默认先试 Vulkan，再自动回退 CPU；`FEIYANG_CHAT_ACCEL=cpu` 或 `FEIYANG_CHAT_VULKAN=0` 强制 CPU；`FEIYANG_CHAT_VULKAN_DEVICE=Vulkan1` 指定设备。
- 资源约定：默认读取本插件与独立窗口共享的 `%APPDATA%\feiyang\Feiyang Pet\dlc\chat-*`（由插件自己的窗口下载/管理，宿主不下载模型）；也支持作者推荐的插件目录自备布局：`<插件目录>\models\*.gguf`（可选 `mmproj*.gguf`）与 `<插件目录>\runtime\**\llama-server.exe`。
- `params`：支持 `max_tokens`/`maxTokens`（默认 512，上限 8192）与 `temperature`（默认 0.7）；忽略未知字段。
- 输出仅 `llama-server.exe` 监听 `127.0.0.1` 随机端口；对话只在内存中，插件与宿主均不上传；stderr 只放诊断日志。

## 手动联调（模拟宿主）

```powershell
# 直接运行源码（需要本机已有下载好的聊天模型，或设置 FEIYANG_CHAT_MODEL）
python -X utf8 work\feiyang-chat-plugin\src\bridge.py
# 然后往 stdin 逐行写 JSON：
# {"event":"chat","id":"1","messages":[{"role":"user","content":"你好"}]}
# {"event":"cancel","id":"1"}
```

协议事件与字段见上游 `docs/PLUGIN_PROTOCOL.md` 的「对话服务契约」。已实测：Vulkan 启动 ready（约 3.4s）→ 完整回复（4 个 delta + `chat_done` + usage）→ 长回答中途 `cancel` 在 0.6s 内回 `chat_done{cancelled:true}` → 下一轮 0.08s 正常完成 → 关闭 stdin 后 0.1s 退出且无残留 `llama-server`。

## 隐私与卸载

- 对话历史仅存在于当前窗口内存/宿主请求中，关闭即清空；更新服务器只提供签名清单与文件下载，不接收对话或使用记录。
- 卸载只移除插件文件/快捷方式；已下载的模型和配置默认保留（与主程序共享），如需清理请删除 `%APPDATA%\feiyang\Feiyang Pet\dlc\chat-*` 与配置中的 `chat.*` 键。

## 许可

- 代码 AGPL-3.0；见 `app\LICENSE.txt` 与 `app\THIRD-PARTY.md`。
- 模型权重不随安装包分发；须遵守对应 Gemma 条款与 llama.cpp MIT 许可。

作者：Mrwaaaang · 项目主页：<https://github.com/Mrwaaaang/Feiyang_pet>

## 通用联网搜索（v0.7.0）

聊天插件现在自带与模型/前端解耦的**通用搜索层**：同一套配置同时服务宿主 `chat` 常驻服务与独立 `Feiyang Chat` 窗口，不依赖模型原生 tool calling，Gemma 3/4 等普通聊天模型也能用。

### 架构

- `web_search.py`（随 `feiyang_chat_bridge.exe` 打包）：
  - `SearchProvider` 适配器：`bing`（默认，免密钥）、`duckduckgo`、`searxng`（自托管 JSON）、`tavily`、`brave`；通过统一配置切换；
  - `plan_search()`：判定是否需要联网（`trigger=auto|always|command`），支持显式命令 `/search 关键词`、`/搜索 关键词`、`搜索：关键词`；自动模式对闲聊/创作/改写不搜索，对实时信息与事实性问题自动搜索并清理问句噪声；
  - 检索结果可抓取前 N 个页面正文节选；抓取只访问公网 HTTP/HTTPS，拒绝 localhost/私网/链路本地/保留地址（SSRF 防护），限制大小与超时；
  - 输出可审计的来源上下文（标题/URL/摘要/正文节选）与回答末尾的来源列表。
- **宿主 `chat` 服务模式**：`bridge.py` 在本地推理前按配置检索，把资料拼入 system 消息，模型流式回答后追加 `联网搜索：查询词（提供方）` 与 `[1] 标题 — URL` 来源列表；`params.web_search=false` 可单轮关闭，`"always"` 强制检索；搜索失败只写 stderr，不阻断本地回答。
- **独立窗口**：`lib/chat/web_search_client.dart` 调用同一 `feiyang_chat_bridge.exe --search-for-chat <消息>`（不重复实现搜索/解析逻辑），`ChatCenter` 负责注入上下文、追加来源与展示状态；标题栏新增「联网搜索：开/关」开关（本机持久化 `chat.webSearch`）。
- 两个前端和所有模型共用同一提供方/配置；新增搜索服务只需在 `PROVIDERS` 注册一个适配器。

### 配置

把 `chat_search.example.json` 复制为 `%APPDATA%\feiyang\Feiyang Pet\chat_search.json` 按需修改（键均可省略）：

| 键 | 默认 | 说明 |
|---|---|---|
| `enabled` | `true` | 总开关；关闭后不发起任何搜索请求 |
| `provider` | `"auto"` | `auto`（按已配置密钥/URL 选择：searxng > tavily > brave > bing）、`bing`、`duckduckgo`、`searxng`、`tavily`、`brave`、`off` |
| `trigger` | `"auto"` | `auto` 自动判断；`always` 每条用户消息都先搜索；`command` 只有 `/search` 等显式命令才搜索 |
| `max_results` | `5` | 1–10 |
| `fetch_pages` | `2` | 抓取前 N 个结果正文节选（0 关闭） |
| `timeout_seconds` | `15` | 搜索/抓取超时 |
| `searxng_url` | `""` | SearXNG 实例根地址（需允许 JSON 输出） |
| `tavily_api_key` / `brave_api_key` | `""` | 使用对应服务的 API Key |

环境变量统一覆盖：`FEIYANG_SEARCH_ENABLED=0/1`、`FEIYANG_SEARCH_PROVIDER`、`FEIYANG_SEARCH_TRIGGER`、`FEIYANG_SEARCH_COUNT`、`FEIYANG_SEARCH_FETCH`、`FEIYANG_SEARCH_TIMEOUT`、`FEIYANG_SEARCH_SEARXNG_URL`、`FEIYANG_SEARCH_TAVILY_KEY`、`FEIYANG_SEARCH_BRAVE_KEY`。默认的 Bing 免密钥通道直连 `cn.bing.com`，国内一般可用；如遇改版/验证码或需要更高质量，请切换 SearXNG/Tavily/Brave。

### 使用与隐私

- 独立窗口默认开启自动联网搜索：直接提问「今天成都天气怎么样？」或输入 `/search 四川大学官网`；搜索完成后状态区显示「已联网搜索「…」· bing · N 个来源」，回答末尾列出来源 URL。点击「联网搜索：开」可关闭（关闭后完全按本地模型回答）。
- 宿主 `chat` 服务自动生效；如需单轮关闭，宿主可在 `params` 传 `{"web_search": false}`。
- **只把搜索查询词/抓取请求发送给所选搜索服务与结果网站**；本地对话历史与模型推理仍只在本机，不上传给模型/搜索服务（查询词本身会发给搜索提供方，请勿搜索密码等敏感内容）。来源资料可能包含过时/错误信息，回答会标注来源编号供核对，请自行判断。