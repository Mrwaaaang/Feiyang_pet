enum ToolboxCategory {
  system('装机与启动盘', 'Windows 原版镜像、PE 与启动盘工具'),
  runtimes('常用运行库', 'VC++、DirectX、.NET 与 Java 等运行环境'),
  software('实用软件', '压缩、文件搜索、卸载与日常效率工具'),
  cpu('处理器工具', '图吧收录：频率、温度、跑分与稳定性工具'),
  memory('内存工具', '图吧收录：内存 SPD、时序、稳定性与内存盘'),
  gpu('显卡工具', '图吧收录：显卡信息、驱动清理与视频解码检测'),
  storage('硬盘工具', '图吧收录：硬盘 SMART、测速、分区与空间分析'),
  display('显示与外设', '图吧收录：屏幕测试、色域与键鼠外设检测'),
  stress('烤机与综合检测', '图吧收录：烤机压力测试、温度监控与整机信息'),
  maintenance('系统维护', '图吧收录：电池、蓝屏、进程与系统修复工具'),
  drivers('显卡驱动', 'NVIDIA、AMD 与 Intel 官方驱动入口');

  const ToolboxCategory(this.label, this.description);

  final String label;
  final String description;
}

class ToolboxItem {
  const ToolboxItem({
    required this.id,
    required this.name,
    required this.category,
    required this.description,
    required this.detail,
    required this.officialUrl,
    this.downloadUrl,
    this.isOpenSource = false,
    this.isOfficialSource = true,
    this.tags = const [],
  });

  final String id;
  final String name;
  final ToolboxCategory category;
  final String description;
  final String detail;
  final String officialUrl;
  final String? downloadUrl;
  final bool isOpenSource;
  final bool isOfficialSource;
  final List<String> tags;
}

enum CommandRisk {
  safe('常规', '常规检查或维护操作'),
  caution('注意', '会修改系统或网络设置，操作前先阅读说明');

  const CommandRisk(this.label, this.description);

  final String label;
  final String description;
}

class TroubleshootCommand {
  const TroubleshootCommand({
    required this.id,
    required this.title,
    required this.command,
    required this.description,
    required this.steps,
    this.risk = CommandRisk.safe,
    this.requiresAdmin = false,
  });

  final String id;
  final String title;
  final String command;
  final String description;
  final String steps;
  final CommandRisk risk;
  final bool requiresAdmin;
}

enum ProbeKind { campus, dns, internet, mirror, international }

extension ProbeKindLabel on ProbeKind {
  String get label => switch (this) {
    ProbeKind.campus => '校内',
    ProbeKind.dns => 'DNS',
    ProbeKind.internet => '国内互联网',
    ProbeKind.mirror => '镜像站',
    ProbeKind.international => '国际网络',
  };
}

class NetworkProbeTarget {
  const NetworkProbeTarget({
    required this.name,
    required this.host,
    required this.port,
    required this.kind,
  });

  final String name;
  final String host;
  final int port;
  final ProbeKind kind;
}

class NetworkProbeResult {
  const NetworkProbeResult({
    required this.target,
    required this.success,
    required this.elapsedMilliseconds,
    this.error,
  });

  final NetworkProbeTarget target;
  final bool success;
  final int elapsedMilliseconds;
  final String? error;
}

enum NetworkHealth {
  unknown,
  online,
  campusAuthPossible,
  serviceUnavailable,
  offline,
}

class NetworkHealthSummary {
  const NetworkHealthSummary({
    required this.health,
    required this.title,
    required this.description,
  });

  final NetworkHealth health;
  final String title;
  final String description;
}
