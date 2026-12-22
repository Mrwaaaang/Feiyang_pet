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
