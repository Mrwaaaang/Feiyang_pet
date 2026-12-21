import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'plugin_spec.dart';

/// 插件运行进度事件(对应 stdout 的 `progress` 行)。
class PluginProgressEvent {
  const PluginProgressEvent({
    required this.current,
    required this.total,
    required this.message,
    this.fileName = '',
    this.status = '',
    this.outputPath = '',
  });

  final int current;
  final int total;
  final String message;
  final String fileName;
  final String status;
  final String outputPath;
}

/// 插件运行结果事件(对应 stdout 的 `result` 行;一次运行至多一条)。
class PluginResultEvent {
  const PluginResultEvent({
    required this.status,
    this.summary = const {},
    this.outputs = const [],
    this.message,
  });

  /// `ok` / `partial` / `error`,由插件自行声明。
  final String status;
  final Map<String, Object?> summary;
  final List<String> outputs;
  final String? message;

  int summaryInt(String key) => (summary[key] as num?)?.toInt() ?? 0;
}

/// 解析插件 stdout 的单行 NDJSON 事件。
///
/// 未知事件类型、损坏行与空行返回 null(向前兼容:宿主忽略自己不认识的事件,
/// 插件打印的非 JSON 噪声不会中断解析)。
Object? parsePluginEventLine(String line) {
  final trimmed = line.trim();
  if (trimmed.isEmpty) return null;
  final Object? decoded;
  try {
    decoded = jsonDecode(trimmed);
  } on FormatException {
    return null;
  }
  if (decoded is! Map) return null;
  final map = decoded.cast<Object?, Object?>()
    ..removeWhere((key, _) => key is! String);
  switch (map['event']) {
    case 'progress':
      return PluginProgressEvent(
        current: (map['current'] as num?)?.toInt() ?? 0,
        total: (map['total'] as num?)?.toInt() ?? 0,
        message: (map['message'] as String?) ?? '',
        fileName: (map['file'] as String?) ?? '',
        status: (map['status'] as String?) ?? '',
        outputPath: (map['output'] as String?) ?? '',
      );
    case 'result':
      final summaryRaw = map['summary'];
      final outputsRaw = map['outputs'];
      return PluginResultEvent(
        status: (map['status'] as String?) ?? 'error',
        summary: summaryRaw is Map
            ? <String, Object?>{
                for (final entry in summaryRaw.entries) '${entry.key}': entry.value,
              }
            : const <String, Object?>{},
        outputs: outputsRaw is List<Object?>
            ? outputsRaw.whereType<String>().toList()
            : const <String>[],
        message: (map['message'] as String?)?.trim(),
      );
    default:
      return null;
  }
}

/// 构造运行请求的 JSON 载荷:文件列表走请求文件而非命令行参数,
/// 规避 Windows 命令行长度限制。
Map<String, Object?> buildPluginRequest({
  required String pluginId,
  required String actionId,
  required List<String> inputs,
  String? outputDir,
  Map<String, Object?> extraParams = const {},
}) {
  return <String, Object?>{
    'protocol': FeiyangPluginManifest.supportedProtocolVersion,
    'plugin': pluginId,
    'action': actionId,
    'params': <String, Object?>{
      'inputs': inputs,
      'outputDir': outputDir,
      ...extraParams,
    },
  };
}

/// 一次插件运行的收尾信息。
class PluginRunOutcome {
  const PluginRunOutcome({
    this.result,
    this.exitCode,
    this.cancelled = false,
    this.timedOut = false,
    this.startError,
    this.stderrTail = '',
  });

  final PluginResultEvent? result;
  final int? exitCode;

  /// 进程被 kill(用户取消或超时)。
  final bool cancelled;

  /// 取消来自宿主超时而非用户操作。
  final bool timedOut;
  final String? startError;
  final String stderrTail;

  /// 进程没有给出 result 事件且非正常退出(或根本没启动成功)。
  bool get failedWithoutResult =>
      !cancelled && result == null && (startError != null || (exitCode ?? 0) != 0);
}

/// 运行一个插件动作:写请求文件 → 启动入口进程 → 逐行解析 stdout 事件。
///
/// 每个 [PluginRunner] 同时只跑一个进程;取消与超时都是直接 kill 进程(与
/// DropHubService 旧的 worker 管理方式一致)。请求文件在运行结束后删除。
class PluginRunner {
  Process? _process;
  bool _cancelled = false;

  bool get isRunning => _process != null;

  /// 取消当前运行;运行中的 [run] 会以 [PluginRunOutcome.cancelled] 收尾。
  void cancel() {
    if (_process == null) return;
    _cancelled = true;
    _process?.kill();
    _process = null;
  }

  Future<PluginRunOutcome> run({
    required String pluginId,
    required String actionId,
    required String executable,
    required List<String> entryArgs,
    required List<String> inputs,
    String? outputDir,
    Map<String, Object?> extraParams = const {},
    Duration? timeout,
    void Function(Object event)? onEvent,
  }) async {
    if (_process != null) {
      return const PluginRunOutcome(startError: '该插件已有任务在运行');
    }
    _cancelled = false;
    File? requestFile;
    Timer? timeoutTimer;
    var timedOut = false;
    try {
      requestFile = await _writeRequestFile(
        pluginId: pluginId,
        actionId: actionId,
        inputs: inputs,
        outputDir: outputDir,
        extraParams: extraParams,
      );
      final process = await Process.start(executable, [
        ...entryArgs,
        '--request',
        requestFile.path,
      ]);
      _process = process;
      if (timeout != null) {
        timeoutTimer = Timer(timeout, () {
          timedOut = true;
          cancel();
        });
      }

      final stderrBuffer = StringBuffer();
      unawaited(
        process.stderr
            .transform(const Utf8Decoder(allowMalformed: true))
            .forEach(stderrBuffer.write)
            .catchError((_) {}),
      );

      PluginResultEvent? result;
      await for (final line in process.stdout
          .transform(const Utf8Decoder(allowMalformed: true))
          .transform(const LineSplitter())) {
        final event = parsePluginEventLine(line);
        if (event == null) continue;
        if (event is PluginResultEvent) result = event;
        onEvent?.call(event);
      }

      final exitCode = await process.exitCode;
      return PluginRunOutcome(
        result: result,
        exitCode: exitCode,
        cancelled: _cancelled,
        timedOut: timedOut,
        stderrTail: stderrBuffer.toString().trim(),
      );
    } catch (e) {
      return PluginRunOutcome(
        cancelled: _cancelled,
        timedOut: timedOut,
        startError: '启动插件失败: $e',
      );
    } finally {
      timeoutTimer?.cancel();
      _process = null;
      final file = requestFile;
      if (file != null) {
        try {
          if (file.existsSync()) file.deleteSync();
        } on FileSystemException {
          // 临时请求文件删除失败可以留待系统清理。
        }
      }
    }
  }

  Future<File> _writeRequestFile({
    required String pluginId,
    required String actionId,
    required List<String> inputs,
    String? outputDir,
    Map<String, Object?> extraParams = const {},
  }) async {
    final payload = buildPluginRequest(
      pluginId: pluginId,
      actionId: actionId,
      inputs: inputs,
      outputDir: outputDir,
      extraParams: extraParams,
    );
    final safeId = pluginId.replaceAll(RegExp(r'[^a-z0-9_]'), '');
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final file = File(
      '${Directory.systemTemp.path}${Platform.pathSeparator}'
      'feiyang_pet_plugin_${safeId}_$stamp.json',
    );
    await file.writeAsString(const JsonEncoder.withIndent('  ').convert(payload));
    return file;
  }
}
