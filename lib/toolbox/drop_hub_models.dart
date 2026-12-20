import 'dart:io';

class DropStashItem {
  const DropStashItem({
    required this.path,
    required this.name,
    required this.isDirectory,
    required this.isPdf,
    required this.isImage,
    required this.addedAt,
  });

  factory DropStashItem.fromPath(String rawPath) {
    final normalized = rawPath.trim();
    final isDir = Directory(normalized).existsSync();
    final sepIndex = normalized.lastIndexOf(Platform.pathSeparator);
    final slashIndex = normalized.lastIndexOf('/');
    final cut = sepIndex > slashIndex ? sepIndex : slashIndex;
    final name = cut >= 0 && cut + 1 < normalized.length
        ? normalized.substring(cut + 1)
        : normalized;
    final lower = name.toLowerCase();
    final isPdf = !isDir && lower.endsWith('.pdf');
    const imageExts = ['.png', '.jpg', '.jpeg', '.webp', '.bmp', '.gif'];
    final isImage = !isDir && imageExts.any(lower.endsWith);
    return DropStashItem(
      path: normalized,
      name: name,
      isDirectory: isDir,
      isPdf: isPdf,
      isImage: isImage,
      addedAt: DateTime.now(),
    );
  }

  final String path;
  final String name;
  final bool isDirectory;
  final bool isPdf;
  final bool isImage;
  final DateTime addedAt;

  bool get exists =>
      isDirectory ? Directory(path).existsSync() : File(path).existsSync();
}

class LockingProcessInfo {
  const LockingProcessInfo({
    required this.pid,
    required this.name,
    required this.appType,
  });

  factory LockingProcessInfo.fromMap(Map<Object?, Object?> map) {
    final rawPid = map['pid'];
    final pid = rawPid is int ? rawPid : int.tryParse('$rawPid') ?? 0;
    final rawType = map['appType'];
    final appType = rawType is int ? rawType : int.tryParse('$rawType') ?? 0;
    return LockingProcessInfo(
      pid: pid,
      name: (map['name'] as String?) ?? '未知进程',
      appType: appType,
    );
  }

  final int pid;
  final String name;
  final int appType;

  /// Windows Restart Manager `RmCritical` (6) 为系统关键进程，不建议自动结束。
  bool get isCritical => appType == 6;

  /// Windows Restart Manager `RmExplorer` (4) 为资源管理器外壳。
  bool get isExplorer => appType == 4;
}

class ForceDeleteResult {
  const ForceDeleteResult({
    required this.ok,
    required this.status,
    this.killedProcesses = const [],
    this.remainingLocks = const [],
    this.scheduledOnReboot = false,
    this.error,
  });

  final bool ok;
  final String status;
  final List<String> killedProcesses;
  final List<LockingProcessInfo> remainingLocks;
  final bool scheduledOnReboot;
  final String? error;

  String get displayMessage {
    if (ok) {
      if (scheduledOnReboot || status == 'scheduled_reboot') {
        return '已加入系统重启后删除计划（下次开机生效）';
      }
      if (killedProcesses.isNotEmpty) {
        return '已解除 ${killedProcesses.length} 个进程占用并彻底粉碎';
      }
      return '已彻底粉碎';
    }
    return switch (status) {
      'protected' => '受保护的系统目录或用户根目录不允许粉碎删除',
      'not_found' => '文件或目录不存在',
      'need_admin' => '计划重启后删除需要管理员权限，请以管理员身份运行后重试',
      'locked' =>
        remainingLocks.isNotEmpty
            ? '仍有 ${remainingLocks.length} 个进程占用（系统关键进程、资源管理器或高权限程序），可手动处理或计划重启后删除'
            : '仍无法粉碎（可能被系统/高权限进程占用，可尝试以管理员身份运行或计划重启后删除）',
      _ => error ?? '强删粉碎失败',
    };
  }
}

class PdfCleanProgress {
  const PdfCleanProgress({
    required this.current,
    required this.total,
    required this.fileName,
    required this.status,
    required this.message,
    this.outputPath = '',
  });

  final int current;
  final int total;
  final String fileName;
  final String status;
  final String message;
  final String outputPath;
}

class PdfCleanSummary {
  const PdfCleanSummary({
    required this.success,
    required this.skipped,
    required this.errors,
    required this.outputDirs,
  });

  final int success;
  final int skipped;
  final int errors;
  final List<String> outputDirs;
}

class TextStats {
  const TextStats({
    required this.totalChars,
    required this.nonWhitespaceChars,
    required this.chineseChars,
    required this.englishWords,
    required this.lines,
  });

  final int totalChars;
  final int nonWhitespaceChars;
  final int chineseChars;
  final int englishWords;
  final int lines;
}
