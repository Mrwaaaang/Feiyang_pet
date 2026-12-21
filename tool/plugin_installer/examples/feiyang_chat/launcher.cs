using System;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;

// 飞扬娘本地聊天插件的动作入口：
// 宿主以 --request <临时请求文件> 启动本程序；本程序只负责以独立进程启动
// 独立聊天应用（app\feiyang_pet.exe），随后按插件协议 v1 输出 result 并退出。
// 聊天窗口独立于宿主，不会占用插件运行的 10 分钟超时。
internal static class Program
{
    private const uint CREATE_NEW_PROCESS_GROUP = 0x00000200;
    private const uint DETACHED_PROCESS = 0x00000008;

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    private struct STARTUPINFO
    {
        public int cb;
        public string lpReserved;
        public string lpDesktop;
        public string lpTitle;
        public int dwX;
        public int dwY;
        public int dwXSize;
        public int dwYSize;
        public int dwXCountChars;
        public int dwYCountChars;
        public int dwFillAttribute;
        public uint dwFlags;
        public short wShowWindow;
        public short cbReserved2;
        public IntPtr lpReserved2;
        public IntPtr hStdInput;
        public IntPtr hStdOutput;
        public IntPtr hStdError;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct PROCESS_INFORMATION
    {
        public IntPtr hProcess;
        public IntPtr hThread;
        public uint dwProcessId;
        public uint dwThreadId;
    }

    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern bool CreateProcess(
        string lpApplicationName,
        string lpCommandLine,
        IntPtr lpProcessAttributes,
        IntPtr lpThreadAttributes,
        bool bInheritHandles,
        uint dwCreationFlags,
        IntPtr lpEnvironment,
        string lpCurrentDirectory,
        ref STARTUPINFO lpStartupInfo,
        out PROCESS_INFORMATION lpProcessInformation);

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern bool CloseHandle(IntPtr handle);

    private static void EmitResult(string status, bool launched, string message)
    {
        string escaped = (message ?? string.Empty)
            .Replace("\\", "\\\\")
            .Replace("\"", "\\\"")
            .Replace("\r", string.Empty)
            .Replace("\n", " ");
        string line = "{\"event\":\"result\",\"status\":\"" + status +
            "\",\"summary\":{\"launched\":" + (launched ? "true" : "false") +
            "},\"outputs\":[]";
        if (!string.IsNullOrEmpty(escaped))
        {
            line += ",\"message\":\"" + escaped + "\"";
        }
        Console.WriteLine(line + "}");
        Console.Out.Flush();
    }

    private static int Main(string[] args)
    {
        Console.OutputEncoding = new UTF8Encoding(false);
        try
        {
            string baseDir = AppDomain.CurrentDomain.BaseDirectory;
            string appDir = Path.Combine(baseDir, "app");
            string exe = Path.Combine(appDir, "feiyang_pet.exe");
            if (!File.Exists(exe))
            {
                EmitResult("error", false, "聊天应用不存在: " + exe);
                return 1;
            }
            STARTUPINFO si = new STARTUPINFO();
            si.cb = Marshal.SizeOf(typeof(STARTUPINFO));
            PROCESS_INFORMATION pi;
            bool ok = CreateProcess(
                exe,
                null,
                IntPtr.Zero,
                IntPtr.Zero,
                false,
                CREATE_NEW_PROCESS_GROUP | DETACHED_PROCESS,
                IntPtr.Zero,
                appDir,
                ref si,
                out pi);
            if (!ok)
            {
                EmitResult("error", false, "启动聊天应用失败 (Win32 " + Marshal.GetLastWin32Error() + "): " + exe);
                return 1;
            }
            if (pi.hThread != IntPtr.Zero) CloseHandle(pi.hThread);
            if (pi.hProcess != IntPtr.Zero) CloseHandle(pi.hProcess);
            EmitResult("ok", true, string.Empty);
            return 0;
        }
        catch (Exception ex)
        {
            EmitResult("error", false, ex.Message);
            return 1;
        }
    }
}
