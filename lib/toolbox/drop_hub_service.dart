import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'drop_hub_models.dart';

class DropHubService extends ChangeNotifier {
  static const _channel = MethodChannel('feiyang_pet/drop_hub');
  static const _kStash = 'dropHub.stash.v1';

  final List<DropStashItem> _stash = [];
  int _dropSignal = 0;
  int _activateSignal = 0;
  List<DropStashItem> _lastDroppedBatch = const [];
  bool _isDraggingOver = false;
  int _draggingFileCount = 0;

  bool _pdfCleaning = false;
  bool _pdfCancelled = false;
  Process? _pdfProcess;
  PdfCleanProgress? _pdfProgress;
  PdfCleanSummary? _lastPdfSummary;
  String? _lastPdfError;

  List<DropStashItem> get stash => List.unmodifiable(_stash);
  int get dropSignal => _dropSignal;
  int get activateSignal => _activateSignal;
  List<DropStashItem> get lastDroppedBatch => _lastDroppedBatch;
  bool get isDraggingOver => _isDraggingOver;
  int get draggingFileCount => _draggingFileCount;
  int get missingCount => _stash.where((e) => !e.exists).length;

  bool get pdfCleaning => _pdfCleaning;
  PdfCleanProgress? get pdfProgress => _pdfProgress;
  PdfCleanSummary? get lastPdfSummary => _lastPdfSummary;
  String? get lastPdfError => _lastPdfError;

  Future<void> init() async {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onFilesDropped') {
        final raw = call.arguments;
        if (raw is List<Object?>) {
          final paths = raw.whereType<String>().toList();
          if (paths.isNotEmpty) {
            handleIncomingPaths(paths);
          }
        }
      } else if (call.method == 'onDragStateChanged') {
        final raw = call.arguments;
        if (raw is Map<Object?, Object?>) {
          final entering = raw['entering'] == true;
          final rawCount = raw['fileCount'];
          final count = rawCount is int
              ? rawCount
              : int.tryParse('$rawCount') ?? 0;
          setDragState(entering: entering, fileCount: count);
        }
      } else if (call.method == 'onSecondInstanceLaunched') {
        _activateSignal++;
        notifyListeners();
      }
      return null;
    });

    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getStringList(_kStash) ?? const <String>[];
    for (final path in stored) {
      if (path.trim().isEmpty) continue;
      final item = DropStashItem.fromPath(path);
      if (!_stash.any((existing) => existing.path == item.path)) {
        _stash.add(item);
      }
    }
    if (_stash.isNotEmpty) notifyListeners();
  }

  Future<void> _persistStash() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_kStash, _stash.map((e) => e.path).toList());
  }

  void setDragState({required bool entering, int fileCount = 0}) {
    final nextCount = entering ? fileCount : 0;
    if (_isDraggingOver == entering && _draggingFileCount == nextCount) return;
    _isDraggingOver = entering;
    _draggingFileCount = nextCount;
    notifyListeners();
  }

  void handleIncomingPaths(List<String> paths) {
    final added = <DropStashItem>[];
    for (final raw in paths) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty) continue;
      final item = DropStashItem.fromPath(trimmed);
      added.add(item);
      if (!_stash.any((existing) => existing.path == item.path)) {
        _stash.add(item);
      }
    }
    if (added.isEmpty) return;
    _lastDroppedBatch = List.unmodifiable(added);
    _dropSignal++;
    notifyListeners();
    unawaited(_persistStash());
  }

  void removeStashAt(int index) {
    if (index < 0 || index >= _stash.length) return;
    _stash.removeAt(index);
    notifyListeners();
    unawaited(_persistStash());
  }

  void removePaths(Iterable<String> paths) {
    final targets = paths.toSet();
    final before = _stash.length;
    _stash.removeWhere((item) => targets.contains(item.path));
    if (_stash.length == before) return;
    notifyListeners();
    unawaited(_persistStash());
  }

  int pruneMissing() {
    final before = _stash.length;
    _stash.removeWhere((item) => !item.exists);
    final removed = before - _stash.length;
    if (removed > 0) {
      notifyListeners();
      unawaited(_persistStash());
    }
    return removed;
  }

  void clearStash() {
    if (_stash.isEmpty) return;
    _stash.clear();
    notifyListeners();
    unawaited(_persistStash());
  }

  Future<bool> copyFilesToClipboard(List<String> paths) async {
    if (paths.isEmpty) return false;
    try {
      final ok = await _channel.invokeMethod<bool>('copyFilesToClipboard', {
        'paths': paths,
      });
      return ok ?? false;
    } on PlatformException {
      return false;
    }
  }

  Future<List<String>> readClipboardFiles() async {
    try {
      final raw = await _channel.invokeMethod<List<Object?>>(
        'readClipboardFiles',
      );
      if (raw == null) return const [];
      return raw.whereType<String>().toList();
    } on PlatformException {
      return const [];
    }
  }

  Future<List<String>> pickFiles() async {
    try {
      final raw = await _channel.invokeMethod<List<Object?>>('pickFiles');
      if (raw == null) return const [];
      return raw.whereType<String>().toList();
    } on PlatformException {
      return const [];
    }
  }

  Future<int> pasteFilesFromClipboard() async {
    final paths = await readClipboardFiles();
    if (paths.isEmpty) return 0;
    handleIncomingPaths(paths);
    return paths.length;
  }

  Future<int> pickAndAddFiles() async {
    final paths = await pickFiles();
    if (paths.isEmpty) return 0;
    handleIncomingPaths(paths);
    return paths.length;
  }

  Future<String> startDragOut(List<String> paths) async {
    if (paths.isEmpty) return 'empty';
    try {
      final result = await _channel.invokeMethod<String>('startDragOut', {
        'paths': paths,
      });
      return result ?? 'failed';
    } on PlatformException {
      return 'failed';
    }
  }

  Future<List<LockingProcessInfo>> getLockingProcesses(String path) async {
    try {
      final raw = await _channel.invokeMethod<List<Object?>>(
        'getLockingProcesses',
        {'path': path},
      );
      if (raw == null) return const [];
      return raw
          .whereType<Map<Object?, Object?>>()
          .map(LockingProcessInfo.fromMap)
          .toList();
    } on PlatformException {
      return const [];
    }
  }

  Future<bool> terminateProcess(int pid) async {
    try {
      final ok = await _channel.invokeMethod<bool>('terminateProcess', {
        'pid': pid,
      });
      return ok ?? false;
    } on PlatformException {
      return false;
    }
  }

  Future<ForceDeleteResult> forceDelete(
    String path, {
    bool unlockProcesses = true,
    bool shredContent = true,
    bool scheduleOnReboot = false,
  }) async {
    try {
      final raw = await _channel.invokeMethod<Object?>('forceDelete', {
        'path': path,
        'unlockProcesses': unlockProcesses,
        'shredContent': shredContent,
        'scheduleOnReboot': scheduleOnReboot,
      });

      ForceDeleteResult result;
      if (raw is bool) {
        result = ForceDeleteResult(
          ok: raw,
          status: raw ? 'deleted' : 'failed',
          error: raw ? null : '强删粉碎失败',
        );
      } else if (raw is Map<Object?, Object?>) {
        final ok = raw['ok'] == true;
        final status = (raw['status'] as String?) ?? (ok ? 'deleted' : 'failed');
        final killedRaw = raw['killedProcesses'];
        final killed = killedRaw is List<Object?>
            ? killedRaw.whereType<String>().toList()
            : const <String>[];
        final locksRaw = raw['remainingLocks'];
        final remainingLocks = locksRaw is List<Object?>
            ? locksRaw
                  .whereType<Map<Object?, Object?>>()
                  .map(LockingProcessInfo.fromMap)
                  .toList()
            : const <LockingProcessInfo>[];
        result = ForceDeleteResult(
          ok: ok,
          status: status,
          killedProcesses: killed,
          remainingLocks: remainingLocks,
          scheduledOnReboot:
              raw['scheduledOnReboot'] == true || status == 'scheduled_reboot',
          error: raw['error'] as String?,
        );
      } else {
        result = const ForceDeleteResult(
          ok: false,
          status: 'failed',
          error: '强删粉碎返回异常',
        );
      }

      if (result.ok && !result.scheduledOnReboot) {
        _stash.removeWhere((item) => item.path == path);
        notifyListeners();
        unawaited(_persistStash());
      }
      return result;
    } on PlatformException catch (e) {
      return ForceDeleteResult(
        ok: false,
        status: 'failed',
        error: e.message ?? '强删粉碎失败',
      );
    }
  }

  Future<bool> openInExplorer(String path) async {
    try {
      final ok = await _channel.invokeMethod<bool>('openInExplorer', {
        'path': path,
      });
      return ok ?? false;
    } on PlatformException {
      return false;
    }
  }

  Directory? _findProjectRoot(Directory start) {
    var dir = start;
    for (var i = 0; i < 8; i++) {
      if (File('${dir.path}${Platform.pathSeparator}pubspec.yaml').existsSync()) {
        return dir;
      }
      final parent = dir.parent;
      if (parent.path == dir.path) break;
      dir = parent;
    }
    return null;
  }

  ({String executable, List<String> prefixArgs})? _resolveWorkerCommand() {
    final exeDir = File(Platform.resolvedExecutable).parent;
    for (final base in <Directory>[exeDir, Directory.current]) {
      final bundledExe =
          '${base.path}${Platform.pathSeparator}tools'
          '${Platform.pathSeparator}csmark_remover'
          '${Platform.pathSeparator}csmark_remover.exe';
      if (File(bundledExe).existsSync()) {
        return (executable: bundledExe, prefixArgs: const []);
      }
    }

    // 开发调试期：从 exe 目录或当前目录向上找仓库，回退到本地 Python 脚本。
    for (final base in <Directory>[exeDir, Directory.current]) {
      final root = _findProjectRoot(base);
      if (root == null) continue;
      final workerDist =
          '${root.path}${Platform.pathSeparator}build'
          '${Platform.pathSeparator}worker_dist'
          '${Platform.pathSeparator}csmark_remover'
          '${Platform.pathSeparator}csmark_remover.exe';
      if (File(workerDist).existsSync()) {
        return (executable: workerDist, prefixArgs: const []);
      }
      final devScript =
          '${root.path}${Platform.pathSeparator}tool'
          '${Platform.pathSeparator}csmark_remover'
          '${Platform.pathSeparator}csmark_worker.py';
      if (File(devScript).existsSync()) {
        return (executable: 'python', prefixArgs: [devScript]);
      }
    }
    return null;
  }

  Future<PdfCleanSummary?> runPdfWatermarkRemoval(List<String> inputs) async {
    if (_pdfCleaning || inputs.isEmpty) return null;
    final cmd = _resolveWorkerCommand();
    if (cmd == null) {
      _lastPdfError =
          '未找到去水印组件（tools/csmark_remover/csmark_remover.exe 或开发脚本）';
      notifyListeners();
      return null;
    }

    _pdfCleaning = true;
    _pdfCancelled = false;
    _pdfProgress = null;
    _lastPdfSummary = null;
    _lastPdfError = null;
    notifyListeners();

    final args = <String>[
      ...cmd.prefixArgs,
      for (final p in inputs) ...['--input', p],
    ];

    try {
      final process = await Process.start(cmd.executable, args);
      _pdfProcess = process;
      final stderrBuffer = StringBuffer();
      unawaited(
        process.stderr
            .transform(const Utf8Decoder(allowMalformed: true))
            .forEach(stderrBuffer.write)
            .catchError((_) {}),
      );

      await for (final line
          in process.stdout
              .transform(const Utf8Decoder(allowMalformed: true))
              .transform(const LineSplitter())) {
        final trimmed = line.trim();
        if (trimmed.isEmpty) continue;
        try {
          final map = jsonDecode(trimmed) as Map<String, Object?>;
          final event = map['event'] as String?;
          if (event == 'start') {
            final total = (map['total'] as num?)?.toInt() ?? 0;
            _pdfProgress = PdfCleanProgress(
              current: 0,
              total: total,
              fileName: '',
              status: 'running',
              message: total == 0 ? '未发现可处理的 PDF 文件' : '准备处理 $total 个 PDF…',
            );
            notifyListeners();
          } else if (event == 'progress') {
            _pdfProgress = PdfCleanProgress(
              current: (map['current'] as num?)?.toInt() ?? 0,
              total: (map['total'] as num?)?.toInt() ?? 0,
              fileName: (map['file'] as String?) ?? '',
              status: (map['status'] as String?) ?? 'ok',
              message: (map['message'] as String?) ?? '',
              outputPath: (map['output'] as String?) ?? '',
            );
            notifyListeners();
          } else if (event == 'done') {
            final dirsRaw = (map['output_dirs'] as List<Object?>?) ?? const [];
            _lastPdfSummary = PdfCleanSummary(
              success: (map['success'] as num?)?.toInt() ?? 0,
              skipped: (map['skipped'] as num?)?.toInt() ?? 0,
              errors: (map['errors'] as num?)?.toInt() ?? 0,
              outputDirs: dirsRaw.whereType<String>().toList(),
            );
            notifyListeners();
          }
        } catch (_) {
          // Ignore non-JSON stdout noise.
        }
      }

      final exitCode = await process.exitCode;
      if (_pdfCancelled) {
        _lastPdfError = '已取消 PDF 去水印任务';
        return null;
      }
      if (_lastPdfSummary == null && exitCode != 0) {
        _lastPdfError = stderrBuffer.isEmpty
            ? '去水印进程异常退出（code=$exitCode）'
            : stderrBuffer.toString().trim();
      }
      return _lastPdfSummary;
    } catch (e) {
      if (_pdfCancelled) {
        _lastPdfError = '已取消 PDF 去水印任务';
      } else {
        _lastPdfError = '启动去水印工具失败: $e';
      }
      return null;
    } finally {
      _pdfProcess = null;
      _pdfCleaning = false;
      notifyListeners();
    }
  }

  /// 取消当前正在运行的 PDF 去水印 worker，避免应用退出或用户中止时留下孤儿进程。
  void cancelPdfWatermarkRemoval() {
    final proc = _pdfProcess;
    if (proc == null) return;
    _pdfCancelled = true;
    proc.kill();
    _pdfProcess = null;
    notifyListeners();
  }

  @override
  void dispose() {
    cancelPdfWatermarkRemoval();
    super.dispose();
  }
}
