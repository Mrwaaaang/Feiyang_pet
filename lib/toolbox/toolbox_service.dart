import 'dart:io';

import 'tubatu_catalog.dart';
import 'toolbox_models.dart';

abstract final class ToolboxService {
  static const _curatedItems = <ToolboxItem>[
    ToolboxItem(
      id: 'windows11',
      name: 'Windows 11 原版镜像',
      category: ToolboxCategory.system,
      description: '微软官方下载入口',
      detail: '下载前确认设备满足系统要求，并提前备份个人文件。',
      officialUrl:
          'https://www.microsoft.com/zh-cn/software-download/windows11',
      tags: ['微软', 'Windows', '系统镜像'],
    ),
    ToolboxItem(
      id: 'windows10',
      name: 'Windows 10 安装介质',
      category: ToolboxCategory.system,
      description: '微软官方 Windows 10 下载页面',
      detail:
          '微软已于 2025 年 10 月结束 Windows 10 常规支持。仅在兼容性等需要时使用，并先确认设备是否有适用的延长安全更新。',
      officialUrl:
          'https://www.microsoft.com/zh-cn/software-download/windows10',
      tags: ['微软', 'Windows', '系统镜像'],
    ),
    ToolboxItem(
      id: 'next-itellyou',
      name: 'NEXT ITellYou 镜像索引',
      category: ToolboxCategory.system,
      description: '第三方系统镜像索引与校验信息',
      detail: '这是第三方索引，不是微软官方来源。下载前核对版本、数字签名或校验值；有疑问时优先使用微软官方下载。',
      officialUrl: 'https://next.itellyou.cn/',
      isOfficialSource: false,
      tags: ['第三方镜像', '系统镜像', '校验'],
    ),
    ToolboxItem(
      id: 'wepe',
      name: '微PE工具箱',
      category: ToolboxCategory.system,
      description: '维护环境与启动盘制作工具',
      detail: '适用于系统维护和安装介质制作。请从项目官网查看版本及使用说明。',
      officialUrl: 'https://www.wepe.com.cn/',
      downloadUrl: 'https://www.wepe.com.cn/download.html',
      tags: ['PE', '维护', '启动盘'],
    ),
    ToolboxItem(
      id: 'ventoy',
      name: 'Ventoy',
      category: ToolboxCategory.system,
      description: '多系统启动盘制作工具',
      detail: '开源启动盘工具，可在支持的设备上从 U 盘选择镜像启动。',
      officialUrl: 'https://www.ventoy.net/',
      downloadUrl: 'https://www.ventoy.net/cn/download.html',
      isOpenSource: true,
      tags: ['开源', '多系统', '启动盘'],
    ),
    ToolboxItem(
      id: 'rufus',
      name: 'Rufus',
      category: ToolboxCategory.system,
      description: 'USB 安装介质制作工具',
      detail: '用于制作可启动 USB 介质；请按官网说明选择目标设备，避免误选磁盘。',
      officialUrl: 'https://rufus.ie/',
      downloadUrl: 'https://rufus.ie/zh/',
      isOpenSource: true,
      tags: ['开源', 'USB', '启动盘'],
    ),
    ToolboxItem(
      id: 'vc-runtime',
      name: 'Visual C++ 运行库',
      category: ToolboxCategory.runtimes,
      description: '微软官方 VC++ Redistributable 文档',
      detail: '查看受支持版本和对应架构的下载地址。',
      officialUrl:
          'https://learn.microsoft.com/zh-cn/cpp/windows/latest-supported-vc-redist',
      tags: ['微软', 'VC++', 'DLL'],
    ),
    ToolboxItem(
      id: 'vc-runtime-aio',
      name: 'Visual C++ 运行库合集',
      category: ToolboxCategory.runtimes,
      description: '社区维护的多版本 VC++ 安装合集',
      detail:
          '这是第三方开源维护项目，并非微软官方安装器。建议优先使用微软官方运行库；仅在需要安装多个旧版本时考虑，并先查看项目说明与发布文件。',
      officialUrl: 'https://github.com/abbodi1406/vcredist',
      downloadUrl: 'https://github.com/abbodi1406/vcredist/releases',
      isOpenSource: true,
      isOfficialSource: false,
      tags: ['社区维护', 'VC++', '旧版运行库'],
    ),
    ToolboxItem(
      id: 'directx',
      name: 'DirectX End-User Runtime',
      category: ToolboxCategory.runtimes,
      description: '微软官方 DirectX 组件下载',
      detail: '主要用于需要旧版 DirectX 组件的程序；安装前阅读微软页面说明。',
      officialUrl:
          'https://www.microsoft.com/zh-cn/download/details.aspx?id=35',
      tags: ['微软', 'DirectX', '游戏'],
    ),
    ToolboxItem(
      id: 'dotnet',
      name: '.NET 下载',
      category: ToolboxCategory.runtimes,
      description: '微软 .NET Runtime 与 SDK',
      detail: '按应用要求选择相应的 Runtime、Desktop Runtime 或 SDK。',
      officialUrl: 'https://dotnet.microsoft.com/zh-cn/download',
      tags: ['微软', '.NET', '运行时'],
    ),
    ToolboxItem(
      id: 'webview2',
      name: 'Microsoft Edge WebView2',
      category: ToolboxCategory.runtimes,
      description: '微软官方嵌入式网页运行环境',
      detail: '部分 Windows 桌面应用需要 WebView2 Runtime 才能显示内嵌网页。',
      officialUrl:
          'https://developer.microsoft.com/zh-cn/microsoft-edge/webview2/',
      tags: ['微软', 'WebView2', '运行时'],
    ),
    ToolboxItem(
      id: 'java-temurin',
      name: 'Eclipse Temurin Java',
      category: ToolboxCategory.runtimes,
      description: 'Eclipse Adoptium 提供的 OpenJDK 发行版',
      detail: '适用于需要 Java 的课程、开发工具和桌面程序。按应用要求选择 Java 版本及 Windows 架构。',
      officialUrl: 'https://adoptium.net/',
      downloadUrl: 'https://adoptium.net/temurin/releases/',
      isOpenSource: true,
      tags: ['Java', 'OpenJDK', '开发'],
    ),
    ToolboxItem(
      id: '7zip',
      name: '7-Zip',
      category: ToolboxCategory.software,
      description: '开源压缩与解压工具',
      detail: '支持常见压缩格式；下载时根据 Windows 设备架构选择版本。',
      officialUrl: 'https://www.7-zip.org/',
      downloadUrl: 'https://www.7-zip.org/download.html',
      isOpenSource: true,
      tags: ['开源', '压缩', '解压'],
    ),
    ToolboxItem(
      id: 'everything',
      name: 'Everything',
      category: ToolboxCategory.software,
      description: '本机文件快速搜索工具',
      detail: '在 NTFS 文件系统上建立文件名索引，安装前查看官网的隐私与索引说明。',
      officialUrl: 'https://www.voidtools.com/zh-cn/',
      downloadUrl: 'https://www.voidtools.com/zh-cn/downloads/',
      tags: ['搜索', '文件管理'],
    ),
    ToolboxItem(
      id: 'sumatra',
      name: 'Sumatra PDF',
      category: ToolboxCategory.software,
      description: '轻量文档阅读器',
      detail: '支持 PDF 和多种电子书格式；官网提供安装版与便携版。',
      officialUrl: 'https://www.sumatrapdfreader.org/',
      downloadUrl: 'https://www.sumatrapdfreader.org/download-free-pdf-viewer',
      isOpenSource: true,
      tags: ['开源', 'PDF', '阅读器'],
    ),
    ToolboxItem(
      id: 'geek-uninstaller',
      name: 'Geek Uninstaller',
      category: ToolboxCategory.software,
      description: '轻量级程序卸载与残留扫描工具',
      detail: '卸载前确认目标程序；清理残留时逐项检查，避免删除仍被其他程序使用的文件或注册表项。',
      officialUrl: 'https://geekuninstaller.com/',
      downloadUrl: 'https://geekuninstaller.com/download',
      tags: ['卸载', '系统维护'],
    ),
    ToolboxItem(
      id: 'tbtool',
      name: '图吧工具箱',
      category: ToolboxCategory.software,
      description: '硬件信息查看与检测工具集合',
      detail: '第三方硬件检测工具集合。部分测试可能让硬件高负载运行；使用前阅读工具说明并监控温度。',
      officialUrl: 'https://www.tbtool.cn/',
      isOfficialSource: false,
      tags: ['硬件检测', '温度', '验机'],
    ),
    ToolboxItem(
      id: 'potplayer',
      name: 'PotPlayer',
      category: ToolboxCategory.software,
      description: 'Windows 本地音视频播放器',
      detail: '下载时从项目官网进入，留意安装选项并取消不需要的附加内容。',
      officialUrl: 'https://potplayer.daum.net/',
      tags: ['播放器', '音视频'],
    ),
    ToolboxItem(
      id: 'nvidia',
      name: 'NVIDIA 显卡驱动',
      category: ToolboxCategory.drivers,
      description: 'NVIDIA 官方驱动下载',
      detail: '根据显卡型号和 Windows 版本选择驱动。',
      officialUrl: 'https://www.nvidia.cn/Download/index.aspx?lang=cn',
      tags: ['NVIDIA', '显卡', '驱动'],
    ),
    ToolboxItem(
      id: 'amd',
      name: 'AMD 显卡驱动',
      category: ToolboxCategory.drivers,
      description: 'AMD 官方驱动与支持',
      detail: '根据显卡型号和 Windows 版本选择驱动。',
      officialUrl: 'https://www.amd.com/zh-cn/support/download/drivers.html',
      tags: ['AMD', '显卡', '驱动'],
    ),
    ToolboxItem(
      id: 'intel',
      name: 'Intel 驱动支持',
      category: ToolboxCategory.drivers,
      description: 'Intel 官方驱动检测与下载',
      detail: '下载前核对设备型号，并优先遵循电脑厂商提供的驱动建议。',
      officialUrl: 'https://www.intel.cn/content/www/cn/zh/support/detect.html',
      tags: ['Intel', '显卡', '驱动'],
    ),
  ];

  /// 原有精选工具 + 图吧工具箱 2026.08 的硬件检测与系统维护目录。
  static final List<ToolboxItem> items = List.unmodifiable(<ToolboxItem>[
    ..._curatedItems,
    ...tubatuTools,
  ]);

  static const commands = <TroubleshootCommand>[
    TroubleshootCommand(
      id: 'battery-report',
      title: '生成电池报告',
      command:
          r'powercfg /batteryreport /output "%USERPROFILE%\Desktop\battery-report.html"',
      description: '生成包含设计容量和近期使用情况的本机电池报告。',
      steps: '在普通终端运行，完成后打开桌面上的 battery-report.html。',
    ),
    TroubleshootCommand(
      id: 'flush-dns',
      title: '刷新 DNS 缓存',
      command: 'ipconfig /flushdns',
      description: '清除本机 DNS 缓存，适用于域名解析异常时。',
      steps: '在 CMD 或 PowerShell 运行；通常无需重启。',
    ),
    TroubleshootCommand(
      id: 'sfc',
      title: '检查 Windows 系统文件',
      command: 'sfc /scannow',
      description: '扫描并尝试修复受保护的 Windows 系统文件。',
      steps: '使用管理员终端运行，过程可能需要一段时间。',
      requiresAdmin: true,
    ),
    TroubleshootCommand(
      id: 'dism',
      title: '修复 Windows 组件映像',
      command: 'DISM /Online /Cleanup-Image /RestoreHealth',
      description: '检查并尝试修复当前 Windows 组件映像。',
      steps: '使用管理员终端运行，并保持网络连接。',
      requiresAdmin: true,
    ),
    TroubleshootCommand(
      id: 'winsock',
      title: '重置 Winsock 网络目录',
      command: 'netsh winsock reset',
      description: '重置 Windows 网络套接字目录，可能影响网络相关软件配置。',
      steps: '使用管理员终端运行；执行后需要重启电脑。',
      risk: CommandRisk.caution,
    ),
    TroubleshootCommand(
      id: 'renew-ip',
      title: '重新获取本机网络地址',
      command: 'ipconfig /release\nipconfig /renew',
      description: '释放当前 DHCP 地址后重新申请，可能造成短暂断网。',
      steps: '在管理员终端逐行运行；远程连接中不要执行，以免中断会话。',
      risk: CommandRisk.caution,
      requiresAdmin: true,
    ),
    TroubleshootCommand(
      id: 'restart-update-services',
      title: '重启 Windows 更新服务',
      command:
          'Stop-Service -Name wuauserv -Force\nStop-Service -Name bits -Force\nStart-Service -Name bits\nStart-Service -Name wuauserv',
      description: '重启 Windows Update 与后台传输服务，排查更新卡住等问题。',
      steps: '仅在 PowerShell 管理员窗口运行；可能中断正在进行的系统更新。',
      risk: CommandRisk.caution,
      requiresAdmin: true,
    ),
  ];

  static const networkTargets = <NetworkProbeTarget>[
    NetworkProbeTarget(
      name: '川大统一认证',
      host: 'id.scu.edu.cn',
      port: 443,
      kind: ProbeKind.campus,
    ),
    NetworkProbeTarget(
      name: '川大教务系统',
      host: 'zhjw.scu.edu.cn',
      port: 80,
      kind: ProbeKind.campus,
    ),
    NetworkProbeTarget(
      name: '百度',
      host: 'www.baidu.com',
      port: 443,
      kind: ProbeKind.internet,
    ),
    NetworkProbeTarget(
      name: '哔哩哔哩',
      host: 'www.bilibili.com',
      port: 443,
      kind: ProbeKind.internet,
    ),
    NetworkProbeTarget(
      name: '微软',
      host: 'www.microsoft.com',
      port: 443,
      kind: ProbeKind.internet,
    ),
    NetworkProbeTarget(
      name: '阿里公共 DNS',
      host: '223.5.5.5',
      port: 53,
      kind: ProbeKind.dns,
    ),
    NetworkProbeTarget(
      name: 'DNSPod 公共 DNS',
      host: '119.29.29.29',
      port: 53,
      kind: ProbeKind.dns,
    ),
    NetworkProbeTarget(
      name: '清华 TUNA 镜像站',
      host: 'mirrors.tuna.tsinghua.edu.cn',
      port: 443,
      kind: ProbeKind.mirror,
    ),
    NetworkProbeTarget(
      name: 'GitHub',
      host: 'github.com',
      port: 443,
      kind: ProbeKind.international,
    ),
    NetworkProbeTarget(
      name: 'Google',
      host: 'www.google.com',
      port: 443,
      kind: ProbeKind.international,
    ),
    NetworkProbeTarget(
      name: 'OpenAI API',
      host: 'api.openai.com',
      port: 443,
      kind: ProbeKind.international,
    ),
    NetworkProbeTarget(
      name: 'Cloudflare',
      host: '1.1.1.1',
      port: 443,
      kind: ProbeKind.international,
    ),
  ];

  static List<ToolboxItem> itemsFor(ToolboxCategory category) =>
      items.where((item) => item.category == category).toList();

  static List<ToolboxItem> searchItems(String query) {
    final normalized = query.trim().toLowerCase();
    if (normalized.isEmpty) return items;
    return items.where((item) {
      return item.name.toLowerCase().contains(normalized) ||
          item.description.toLowerCase().contains(normalized) ||
          item.detail.toLowerCase().contains(normalized) ||
          item.category.label.toLowerCase().contains(normalized) ||
          item.tags.any((tag) => tag.toLowerCase().contains(normalized));
    }).toList();
  }

  static List<TroubleshootCommand> searchCommands(String query) {
    final normalized = query.trim().toLowerCase();
    if (normalized.isEmpty) return commands;
    return commands.where((command) {
      return command.title.toLowerCase().contains(normalized) ||
          command.command.toLowerCase().contains(normalized) ||
          command.description.toLowerCase().contains(normalized);
    }).toList();
  }

  static Future<void> openUrl(String value) async {
    final uri = Uri.tryParse(value);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) {
      throw ArgumentError.value(value, 'url', '仅支持有效的 HTTPS 链接。');
    }

    final result = await Process.run('rundll32.exe', [
      'url.dll,FileProtocolHandler',
      uri.toString(),
    ]);
    if (result.exitCode != 0) {
      throw ProcessException(
        'rundll32.exe',
        ['url.dll,FileProtocolHandler', uri.toString()],
        'Windows 无法打开该链接。',
        result.exitCode,
      );
    }
  }
}
