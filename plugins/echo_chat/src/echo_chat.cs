// 回声对话插件（协议 v1「chat」能力参考实现）。
//
// 用途：
//   - 给宿主「对话」能力做真进程端到端联调（流式 delta、cancel、usage、EOF 停机）；
//   - 给插件开发者当最小可运行样例（见 docs/PLUGIN_DEV_GUIDE.md 第 5 节）。
// 行为：把最后一条用户消息（含完整历史）逐块流式复述；消息含「长」时慢速输出，
// 便于测试取消。不使用任何模型、不联网、不读文件；日志走 stderr，stdout 只放协议 JSON。
//
// 构建：powershell -ExecutionPolicy Bypass -File plugins\echo_chat\build.ps1
// 产物：build\echo_chat\echo_chat\（plugin.json + echo_chat.exe）
//
// 两个必须注意的坑（都实测踩过）：
//   1. 本文件必须保存为带 BOM 的 UTF-8——csc 对无 BOM 源码按系统 ANSI 代码页
//      （中文 Windows 为 GBK）解码，字符串字面量会乱码。build.ps1 已做断言。
//   2. .NET Framework 的 Console.OpenStandardInput()（__ConsoleStream）在
//      Dart/Flutter Process.start 创建的匿名管道上会永久阻塞（ReadLine 永远
//      收不到宿主写入的行，实测原始 Read 也一样挂起）。因此 stdin 必须用
//      ReadFile 直读标准输入句柄（Python/PyInstaller 等无此问题）。
using System;
using System.Collections.Generic;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;
using System.Web.Script.Serialization;

static class EchoChat
{
    static readonly object Gate = new object();
    static readonly JavaScriptSerializer Json = new JavaScriptSerializer();
    static StreamWriter stdout;
    static string currentId;
    static volatile bool cancelRequested;
    static Thread worker;

    [DllImport("kernel32.dll", SetLastError = true)]
    static extern IntPtr GetStdHandle(int nStdHandle);

    [DllImport("kernel32.dll", SetLastError = true)]
    static extern bool ReadFile(
        IntPtr hFile,
        byte[] lpBuffer,
        uint nNumberOfBytesToRead,
        out uint lpNumberOfBytesRead,
        IntPtr lpOverlapped);

    /// 从标准输入句柄逐行读取（UTF-8，支持 \n 与 \r\n）。
    /// 关闭 stdin（EOF）或断管时结束枚举。
    static IEnumerable<string> ReadStdinLines()
    {
        var handle = GetStdHandle(-10); // STD_INPUT_HANDLE
        var buffer = new byte[4096];
        var pending = new List<byte>();
        while (true)
        {
            uint n;
            if (!ReadFile(handle, buffer, (uint)buffer.Length, out n, IntPtr.Zero) || n == 0)
            {
                yield break; // EOF / broken pipe：协议停机信号
            }
            for (var i = 0; i < n; i++)
            {
                var b = buffer[i];
                if (b != 0x0A)
                {
                    pending.Add(b);
                    continue;
                }
                if (pending.Count > 0 && pending[pending.Count - 1] == 0x0D)
                {
                    pending.RemoveAt(pending.Count - 1);
                }
                yield return Encoding.UTF8.GetString(pending.ToArray());
                pending.Clear();
            }
        }
    }

    static void Emit(Dictionary<string, object> payload)
    {
        lock (Gate)
        {
            stdout.WriteLine(Json.Serialize(payload));
        }
    }

    static string LastUserText(object messages)
    {
        var result = string.Empty;
        // JavaScriptSerializer 把数组反序列化为 ArrayList（只实现非泛型 IEnumerable）
        var list = messages as System.Collections.IEnumerable;
        if (list == null) return result;
        foreach (var item in list)
        {
            var entry = item as Dictionary<string, object>;
            if (entry == null) continue;
            if (!"user".Equals(entry["role"])) continue;
            var text = entry["content"] as string;
            if (text != null) result = text;
        }
        return result;
    }

    static void HandleChat(Dictionary<string, object> message)
    {
        var id = message["id"] as string;
        var userText = LastUserText(message["messages"]);
        currentId = id;
        cancelRequested = false;
        worker = new Thread(() => StreamReply(id, userText));
        worker.IsBackground = true;
        worker.Start();
    }

    static void StreamReply(string id, string userText)
    {
        try
        {
            var slow = userText.Contains("长") || userText.Contains("慢慢");
            var reply = slow
                ? "这是一段用来测试取消的较长流式回复，" +
                  "我会慢慢说完这一大段话；如果你中途点击停止，" +
                  "我应该立刻停下来并立刻结束这一轮，" +
                  "不再输出剩下的内容，然后向你确认已经取消。"
                : "好的，我收到了你的消息：「" + userText +
                  "」。我是回声参考插件，不使用模型也不联网，" +
                  "只会把你最后这句话逐字复述一遍。";
            var chunkSize = 3;
            var delay = slow ? 220 : 80;
            var chunks = 0;
            for (var i = 0; i < reply.Length; i += chunkSize)
            {
                if (cancelRequested) break;
                var n = Math.Min(chunkSize, reply.Length - i);
                Emit(new Dictionary<string, object>
                {
                    { "event", "delta" },
                    { "id", id },
                    { "text", reply.Substring(i, n) },
                });
                chunks++;
                Thread.Sleep(delay);
            }
            Emit(new Dictionary<string, object>
            {
                { "event", "chat_done" },
                { "id", id },
                { "cancelled", cancelRequested },
                { "usage", new Dictionary<string, object>
                    {
                        { "promptTokens", userText.Length },
                        { "completionTokens", chunks },
                    } },
            });
        }
        catch (Exception ex)
        {
            Console.Error.WriteLine("stream failed: " + ex.Message);
            Emit(new Dictionary<string, object>
            {
                { "event", "error" },
                { "id", id },
                { "message", "回声插件输出中断，请重试。" },
            });
        }
    }

    static int Main()
    {
        // 输出方向：显式 UTF-8、写后立即 flush（stdout 只放协议 JSON 行）。
        stdout = new StreamWriter(Console.OpenStandardOutput(), new UTF8Encoding(false))
        {
            AutoFlush = true,
        };

        Emit(new Dictionary<string, object>
        {
            { "event", "ready" },
            { "model", "echo-demo" },
            { "info", new Dictionary<string, object>
                {
                    { "backend", "echo（参考插件，无模型）" },
                    { "supportsVision", false },
                } },
        });

        foreach (var raw in ReadStdinLines())
        {
            var line = raw.Trim();
            if (line.Length == 0) continue;
            Dictionary<string, object> message;
            try
            {
                message = Json.Deserialize<Dictionary<string, object>>(line);
            }
            catch (ArgumentException)
            {
                continue; // 非 JSON 行按协议静默忽略
            }
            if (message == null) continue;
            var name = message["event"] as string;
            if (name == "chat")
            {
                HandleChat(message);
            }
            else if (name == "cancel")
            {
                var cancelId = message["id"] as string;
                if (cancelId != null && cancelId == currentId) cancelRequested = true;
            }
            // 未知事件静默忽略（向前兼容）
        }
        // stdin EOF：协议停机信号。若有在途轮次，先按取消收尾（让宿主收到
        // chat_done {"cancelled":true}，而不是进程悄悄死掉），最多等 2 秒。
        if (worker != null && worker.IsAlive)
        {
            cancelRequested = true;
            worker.Join(2000);
        }
        return 0;
    }
}
