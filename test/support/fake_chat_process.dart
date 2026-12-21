import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:feiyang_pet/plugins/chat_service.dart';
import 'package:feiyang_pet/plugins/plugin_spec.dart';

/// 假对话服务进程：记录宿主写入的 NDJSON，并可脚本化地推回 stdout/stderr 与退出。
class FakeChatProcess implements ChatProcessHandle {
  FakeChatProcess({this.onEvent, this.exitOnStdinClose = true});

  final StreamController<List<int>> _stdout = StreamController<List<int>>();
  final StreamController<List<int>> _stderr = StreamController<List<int>>();
  final Completer<int> _exit = Completer<int>();

  /// 宿主每写入一条 JSON 行时同步回调（测试里可据此回事件或安排稍后的事件）。
  final void Function(FakeChatProcess proc, Map<String, Object?> event)?
  onEvent;

  /// 收到 stdin EOF 后是否自动以 0 退出（模拟守约插件）。
  bool exitOnStdinClose;

  final List<String> writtenLines = <String>[];
  final List<Map<String, Object?>> written = <Map<String, Object?>>[];
  bool stdinClosed = false;
  bool stdinCloseCalled = false;
  bool killed = false;
  bool _exited = false;

  bool get hasExited => _exited;

  @override
  Stream<List<int>> get stdout => _stdout.stream;

  @override
  Stream<List<int>> get stderr => _stderr.stream;

  @override
  Future<int> get exitCode => _exit.future;

  void emit(Map<String, Object?> event) {
    if (_stdout.isClosed) return;
    _stdout.add(utf8.encode('${jsonEncode(event)}\n'));
  }

  void emitRawLine(String line) {
    if (_stdout.isClosed) return;
    _stdout.add(utf8.encode('$line\n'));
  }

  void emitStderr(String text) {
    if (_stderr.isClosed) return;
    _stderr.add(utf8.encode(text));
  }

  Future<void> exit([int code = 0]) async {
    if (_exited) return;
    _exited = true;
    if (!_exit.isCompleted) _exit.complete(code);
    if (!_stdout.isClosed) await _stdout.close();
    if (!_stderr.isClosed) await _stderr.close();
  }

  @override
  Future<void> writeLine(String line) async {
    if (!_exit.isCompleted) {
      writtenLines.add(line);
      final trimmed = line.trim();
      if (trimmed.isNotEmpty) {
        try {
          final decoded = jsonDecode(trimmed);
          if (decoded is Map) {
            final map = <String, Object?>{
              for (final entry in decoded.entries) '${entry.key}': entry.value,
            };
            written.add(map);
            onEvent?.call(this, map);
          }
        } on FormatException {
          // 宿主写入的必须是合法 JSON 行；解析失败留给断言发现 writtenLines 内容。
        }
      }
    }
  }

  @override
  Future<void> closeStdin() async {
    stdinCloseCalled = true;
    if (stdinClosed) return;
    stdinClosed = true;
    if (exitOnStdinClose) await exit(0);
  }

  @override
  Future<void> kill() async {
    killed = true;
    await exit(-1);
  }

  Future<void> dispose() async {
    await exit(0);
  }
}

const _platformKey = 'windows-x64';

/// 在 [parent] 下创建一个哑 chat 插件目录（入口为空的占位文件；测试用假启动器）。
Directory createChatPluginDir(
  Directory parent, {
  String id = 'demo_chat',
  String displayName = '演示对话插件',
  String version = '1.0.0',
  List<String> capabilities = const ['chat'],
  String entry = 'bin/chat.exe',
  List<String> entryArgs = const [],
  List<Map<String, Object?>> actions = const [],
}) {
  final dir = Directory('${parent.path}${Platform.pathSeparator}$id')
    ..createSync(recursive: true);
  final manifest = <String, Object?>{
    'protocolVersion': 1,
    'id': id,
    'name': displayName,
    'version': version,
    'capabilities': capabilities,
    'platforms': {
      _platformKey: {'entry': entry, 'entryArgs': entryArgs},
    },
    'actions': actions,
  };
  File(
    '${dir.path}${Platform.pathSeparator}plugin.json',
  ).writeAsStringSync(jsonEncode(manifest));
  final entryFile = File(joinPluginPath(dir.path, entry));
  entryFile.parent.createSync(recursive: true);
  entryFile.writeAsBytesSync([0x4d, 0x5a]);
  return dir;
}

/// 轮询等待条件成立（真实异步事件，比如 StreamController 投递）。
Future<void> waitUntil(
  bool Function() condition, {
  Duration timeout = const Duration(seconds: 3),
  String description = 'condition',
}) async {
  final watch = Stopwatch()..start();
  while (!condition()) {
    if (watch.elapsed > timeout) {
      throw TimeoutException('等待超时: $description');
    }
    await Future<void>.delayed(const Duration(milliseconds: 2));
  }
}

/// 等待若干微任务/事件轮次，让 StreamController 的事件送达监听者。
Future<void> pumpEvents([int turns = 4]) async {
  for (var i = 0; i < turns; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}
