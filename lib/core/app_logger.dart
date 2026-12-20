import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// 轻量本地崩溃与错误日志：写入应用支持目录下的 `crash.log`，供发版后排障。
abstract final class AppLogger {
  static const int _maxBytes = 256 * 1024;
  static Future<void> _writeQueue = Future<void>.value();

  static void logError(
    String source,
    Object error, [
    StackTrace? stackTrace,
  ]) {
    if (kDebugMode) {
      debugPrint('[$source] $error');
      if (stackTrace != null) {
        debugPrint('$stackTrace');
      }
    }
    final entry = StringBuffer()
      ..writeln('=== ${DateTime.now().toIso8601String()} [$source] ===')
      ..writeln(error);
    if (stackTrace != null) {
      entry.writeln(stackTrace);
    }
    entry.writeln();
    _enqueueWrite(entry.toString());
  }

  static void _enqueueWrite(String text) {
    _writeQueue = _writeQueue.then((_) async {
      try {
        final dir = await getApplicationSupportDirectory();
        if (!dir.existsSync()) {
          await dir.create(recursive: true);
        }
        final file = File('${dir.path}${Platform.pathSeparator}crash.log');
        if (file.existsSync() && file.lengthSync() > _maxBytes) {
          final existing = await file.readAsString();
          final keepFrom = existing.length ~/ 2;
          await file.writeAsString(
            '--- log truncated ---\n${existing.substring(keepFrom)}$text',
            flush: true,
          );
          return;
        }
        await file.writeAsString(text, mode: FileMode.append, flush: true);
      } catch (_) {
        // 日志落盘失败时静默忽略，避免引发二次异常。
      }
    });
  }
}
