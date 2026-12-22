# 回声对话（echo_chat，参考插件）

飞扬娘本地插件协议 v1「对话能力（`capabilities: ["chat"]`）」的**最小可运行参考实现**：
把最后一条用户消息逐块流式复述，支持取消；**不使用任何模型、不联网、不读文件**。
主要用途：

1. 宿主「对话」能力的真进程端到端联调（流式 `delta`、`cancel`、`usage`、EOF 停机）；
2. 给插件开发者当最小样例（契约讲解见 `docs/PLUGIN_DEV_GUIDE.md` 第 5 节，
   协议见 `docs/PLUGIN_PROTOCOL.md`「对话服务契约」）。

仅作参考与本地验证，**不随基础包分发**；正式聊天插件（本地大模型推理）由社区按协议另行开发，
模型与运行时由插件自备（见 ADR-019/021）。

## 构建

需要 Windows 自带的 .NET Framework 4.x（`csc.exe`），无其他依赖：

```powershell
powershell -ExecutionPolicy Bypass -File plugins\echo_chat\build.ps1
```

产物为可直接加载的插件目录 `build\echo_chat\echo_chat\`（`plugin.json` + `echo_chat.exe`）。

## 安装与验证

把 `build\echo_chat\echo_chat\` 整个文件夹复制到 `%APPDATA%\feiyang\Feiyang Pet\plugins\echo_chat`，
打开面板「工具箱 → 本地插件 → 插件管理」点「重新扫描」并启用；侧栏会动态出现「对话」Tab
（仅在启用 chat 插件时显示），首次打开该 Tab 时宿主才拉起本插件进程（懒启动）。

验证要点（对应协议）：

- 启动后宿主显示「就绪」与 `ready.info`（`model: echo-demo`）；
- 发送消息 → 回复逐字流式出现，结束后显示耗时与 usage（`promptTokens` / `completionTokens`）；
- 消息里包含「长」→ 回复放慢速度，中途点「停止」→ 立即收尾并显示「已停止生成」；
- 关闭应用 → 宿主先关 stdin，插件读到 EOF 后自行退出（本插件无子进程需清理）；
- 对话记录保存在本机 `chat.history`（最多 200 条），可在对话页清空。

## 实现说明

- 入口 `echo_chat.exe` 由 `src/echo_chat.cs` 编译（C# 5 / .NET Framework 4，零第三方依赖）。
- **stdin/stdout 必须显式按 UTF-8 重配置**（管道重定向下 .NET 默认按系统 ANSI 代码页解码，
  中文 Windows 为 GBK——这是插件最常见的坑，见开发指南「常见坑」一节）。
- **不能用 `Console.OpenStandardInput()` 读宿主管道**：.NET Framework 的 `__ConsoleStream`
  在 Dart/Flutter `Process.start` 创建的匿名管道上会永久阻塞（实测连原始 `Read` 也一样挂起；
  Python 等无此问题）。本插件用 P/Invoke `ReadFile(GetStdHandle(STD_INPUT_HANDLE))` 直读并
  自己按行拆分，EOF/断管即停机；stdout 用 `Console.OpenStandardOutput()` 正常。
- stdout 只写协议 JSON 行（写后立即 flush）；诊断日志走 stderr。
- `cancel`：收到与当前轮匹配的 `cancel` 后停止输出，尽快回
  `chat_done {"cancelled":true}`；EOF 后直接退出。
- 源文件必须保存为**带 BOM 的 UTF-8**（csc 对无 BOM 源码按系统代码页解码，中文字面量会乱码；
  `build.ps1` 已做断言）。
