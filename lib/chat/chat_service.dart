import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../update/update_models.dart';
import '../update/update_service.dart';

class ChatException implements Exception {
  const ChatException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// 发送给本地模型的一条对话消息。
class ChatTurn {
  const ChatTurn({required this.fromUser, required this.text, this.imagePath});

  final bool fromUser;
  final String text;
  final String? imagePath;
}

/// 保证发送给模型的历史严格 user/assistant 交替：
/// 失败/停止生成可能留下连续 user（甚至重复重试同一问题），合并并去重；丢弃空消息和孤立 assistant。
List<ChatTurn> normalizeAlternatingTurns(List<ChatTurn> turns) {
  final out = <ChatTurn>[];
  for (final turn in turns) {
    final hasContent =
        turn.text.trim().isNotEmpty ||
        (turn.fromUser && turn.imagePath != null && turn.imagePath!.trim().isNotEmpty);
    if (!hasContent) continue;
    if (out.isEmpty) {
      if (!turn.fromUser) continue;
      out.add(turn);
      continue;
    }
    final prev = out.last;
    if (prev.fromUser != turn.fromUser) {
      out.add(turn);
      continue;
    }
    final prevText = prev.text.trim();
    final nextText = turn.text.trim();
    final text = prevText.isEmpty
        ? nextText
        : nextText.isEmpty
        ? prevText
        : prevText == nextText
        ? prevText
        : '$prevText\n\n$nextText';
    out[out.length - 1] = prev.fromUser
        ? ChatTurn(
            fromUser: true,
            text: text,
            imagePath: prev.imagePath ?? turn.imagePath,
          )
        : ChatTurn(fromUser: false, text: text);
  }
  return out;
}

class ChatReply {
  const ChatReply({
    required this.text,
    this.promptTokens,
    this.completionTokens,
    this.duration,
  });

  final String text;
  final int? promptTokens;
  final int? completionTokens;
  final Duration? duration;
}

/// 从 OpenAI 兼容的 message/delta.content 中提取文本。
String chatContentText(Object? content) {
  if (content is String) return content;
  if (content is List) {
    final buffer = StringBuffer();
    for (final item in content) {
      if (item is Map && item['type'] == 'text' && item['text'] is String) {
        buffer.write(item['text']);
      }
    }
    return buffer.toString();
  }
  return '';
}

/// 逐行累积 llama-server 的 `/v1/chat/completions` SSE 流。
///
/// 只把 `delta.content` 作为可见文本交给调用方；某些量化模板仍可能吐出
/// `reasoning_content`，先单独累积，若最终没有正文再作为兜底回答。
class ChatStreamAccumulator {
  final StringBuffer _content = StringBuffer();
  final StringBuffer _reasoning = StringBuffer();
  int? promptTokens;
  int? completionTokens;
  bool done = false;

  /// 本次 [addLine] 新增的可见正文片段（不含 reasoning 与 usage）。
  List<String> addLine(String rawLine) {
    var line = rawLine;
    if (line.endsWith('\r')) line = line.substring(0, line.length - 1);
    if (line.isEmpty || line.startsWith(':')) return const [];
    if (!line.startsWith('data:')) return const [];
    final payload = line.substring(5).trim();
    if (payload.isEmpty) return const [];
    if (payload == '[DONE]') {
      done = true;
      return const [];
    }
    Object? decoded;
    try {
      decoded = jsonDecode(payload);
    } catch (_) {
      // 忽略 keep-alive 或非 JSON 注释行，不让一次坏行毁掉整段已生成内容。
      return const [];
    }
    if (decoded is! Map) return const [];
    final error = decoded['error'];
    if (error is Map && error['message'] is String) {
      throw ChatException('模型推理失败：${(error['message'] as String).trim()}');
    }
    final usage = decoded['usage'];
    if (usage is Map) {
      promptTokens = (usage['prompt_tokens'] as num?)?.toInt() ?? promptTokens;
      completionTokens =
          (usage['completion_tokens'] as num?)?.toInt() ?? completionTokens;
    }
    final choices = decoded['choices'];
    if (choices is! List || choices.isEmpty || choices.first is! Map) {
      return const [];
    }
    final first = Map<String, dynamic>.from(choices.first as Map);
    final delta = first['delta'];
    final message = first['message'];
    final source = delta is Map
        ? Map<String, dynamic>.from(delta)
        : message is Map
        ? Map<String, dynamic>.from(message)
        : const <String, dynamic>{};
    final reasoning = chatContentText(source['reasoning_content']);
    if (reasoning.isNotEmpty) _reasoning.write(reasoning);
    final content = chatContentText(source['content']);
    if (content.isEmpty) return const [];
    _content.write(content);
    return [content];
  }

  /// 流结束后用于气泡的最终文本：优先正文，空正文时退回 reasoning。
  String get text {
    final content = _content.toString().trim();
    if (content.isNotEmpty) return content;
    return _reasoning.toString().trim();
  }
}

/// 可替换的本地推理后端边界，便于 Widget 测试注入假推理器。
abstract class ChatBackend {
  bool get running;
  int? get port;
  String get logTail;

  /// 当前/上一次加载使用的运行时标签，例如 `Vulkan · NVIDIA GeForce ...` 或 `CPU · x64`。
  String get runtimeLabel;

  /// 自动回退时记录被跳过的运行时及原因，便于界面诊断。
  String get fallbackInfo;

  Future<void> start(
    InstalledDlcPack installed, {
    int threads = 6,
    bool preferVulkan = true,
    String? forcedVulkanDevice,
  });

  Future<ChatReply> send({
    required String modelId,
    required List<ChatTurn> turns,
    required String systemPrompt,
    int maxTokens = 512,
    void Function(String delta)? onDelta,
  });

  Future<void> stop();
}

/// 当前进程运行所在的 Windows 架构，与 DLC 清单里的 arch 字段对应。
String currentChatArch() {
  final abi = Abi.current();
  if (abi == Abi.windowsArm64) return 'arm64';
  if (abi == Abi.windowsX64) return 'x64';
  return abi.toString().contains('arm64') ? 'arm64' : 'x64';
}

/// 按当前 CPU 架构与加速偏好排列候选运行时。
///
/// auto：先尝试同架构的 Vulkan 运行时（Snapdragon Adreno / ARM Mali / AMD
/// Radeon / Intel Arc 等走同一 Vulkan 路径），再回退同架构 CPU。
/// cpu：只用同架构 CPU 运行时。不会把 x64 二进制交给 ARM64 进程执行。
List<ChatRuntimeRef> selectChatRuntimes(
  DlcChatSpec spec, {
  required String arch,
  required bool preferVulkan,
}) {
  final matching = [
    for (final runtime in spec.runtimes)
      if (runtime.arch == arch) runtime,
  ];
  final vulkan = [
    for (final runtime in matching)
      if (runtime.isVulkan) runtime,
  ];
  final cpu = [
    for (final runtime in matching)
      if (!runtime.isVulkan) runtime,
  ];
  if (!preferVulkan) return cpu;
  return [...vulkan, ...cpu];
}

class VulkanDevice {
  const VulkanDevice({
    required this.id,
    required this.name,
    required this.memory,
  });

  final String id;
  final String name;
  final String memory;

  String get label => '$id · $name';
}

/// 解析 `llama-server --list-devices` 输出中的 Vulkan 设备行。
List<VulkanDevice> parseVulkanDevices(String output) {
  final result = <VulkanDevice>[];
  final pattern = RegExp(r'^\s*(Vulkan\d+):\s*(.+?)\s*\(([^()]*)\)\s*$');
  for (final line in const LineSplitter().convert(output)) {
    final match = pattern.firstMatch(line);
    if (match == null) continue;
    result.add(
      VulkanDevice(
        id: match.group(1)!,
        name: match.group(2)!.trim(),
        memory: match.group(3)!.trim(),
      ),
    );
  }
  return result;
}

/// 从设备列表选一个用于推理的 GPU：默认第一块（通常为独显或唯一 GPU）；
/// 可用环境变量 `FEIYANG_CHAT_VULKAN_DEVICE` 强制指定（如 `Vulkan1`）。
VulkanDevice? pickVulkanDevice(
  List<VulkanDevice> devices, {
  String? forcedDevice,
}) {
  if (devices.isEmpty) return null;
  final explicit = forcedDevice?.trim();
  final forced = (explicit != null && explicit.isNotEmpty)
      ? explicit
      : Platform.environment['FEIYANG_CHAT_VULKAN_DEVICE']?.trim();
  if (forced != null && forced.isNotEmpty) {
    for (final device in devices) {
      if (device.id == forced || device.name == forced) return device;
    }
  }
  return devices.first;
}

class _RuntimeAttemptFailure implements Exception {
  const _RuntimeAttemptFailure(this.message);

  final String message;
}

/// 使用随聊天 DLC 分发的 llama.cpp `llama-server.exe` 在 127.0.0.1 上推理。
///
/// 同一份 DLC 可以带多个运行时目录（x64/ARM64 的 CPU 与 Vulkan）。默认按架构
/// 选择 Vulkan（可覆盖 Snapdragon Adreno、ARM Mali、AMD Radeon、Intel Arc 等
/// Vulkan 设备），探测/启动失败时自动回退到同架构 CPU 运行时。
class LlamaChatBackend implements ChatBackend {
  Process? _process;
  HttpClient? _client;
  int? _port;
  int? _exitCode;
  bool _starting = false;
  String _modelAlias = '';
  String _runtimeLabel = '未加载';
  ChatRuntimeRef? _activeRuntime;
  final List<String> _fallbackReasons = [];
  final List<String> _logs = [];

  @override
  bool get running => _process != null && _port != null && _exitCode == null;

  @override
  int? get port => _port;

  @override
  String get logTail => _logs.join('\n');

  @override
  String get runtimeLabel => _runtimeLabel;

  @override
  String get fallbackInfo => _fallbackReasons.join('\n');

  ChatRuntimeRef? get activeRuntime => _activeRuntime;

  void _addLog(String line) {
    final trimmed = line.trimRight();
    if (trimmed.isEmpty) return;
    _logs.add(trimmed);
    if (_logs.length > 120) {
      _logs.removeRange(0, _logs.length - 120);
    }
  }

  /// 启动指定的单个运行时进程，并等待 /health 就绪。
  Future<void> _launchRuntime({
    required ChatRuntimeRef runtime,
    required String exe,
    required String model,
    required String? mmproj,
    required DlcChatSpec spec,
    required int threads,
    required VulkanDevice? vulkanDevice,
    required String arch,
  }) async {
    final port = await _freePort();
    _modelAlias = spec.modelId;
    _logs.clear();
    final args = <String>[
      '-m',
      model,
      if (mmproj != null) ...['--mmproj', mmproj],
      '-c',
      '${spec.contextLength}',
      '-t',
      '${threads.clamp(1, 16)}',
      '--host',
      '127.0.0.1',
      '--port',
      '$port',
      '--alias',
      spec.modelId,
      '--jinja',
      '-np',
      '1',
      if (runtime.isVulkan && vulkanDevice != null) ...[
        // 1B/4B 小模型全部卸载到单块 Vulkan 设备，避免在核显 + 独显之间按层拆分。
        '-ngl',
        '99',
        '-fa',
        'auto',
        '--device',
        vulkanDevice.id,
        '--split-mode',
        'none',
        '--main-gpu',
        '0',
      ],
    ];
    Process process;
    try {
      process = await Process.start(
        exe,
        args,
        workingDirectory: File(exe).parent.path,
        runInShell: false,
        mode: ProcessStartMode.normal,
      );
    } on ProcessException catch (error) {
      throw _RuntimeAttemptFailure('无法启动 ${runtime.label}：${error.message}');
    }
    _process = process;
    _port = port;
    _exitCode = null;
    process.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen(_addLog, onError: (_) {});
    process.stderr
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen(_addLog, onError: (_) {});
    unawaited(
      process.exitCode.then((code) {
        if (identical(_process, process)) {
          _exitCode = code;
        }
      }),
    );
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10)
      ..idleTimeout = const Duration(seconds: 30);
    _client = client;

    // Vulkan 首次加载需要编译/缓存 shader，给它 3 分钟；CPU 给 6 分钟。
    final wait = runtime.isVulkan
        ? const Duration(minutes: 3)
        : const Duration(minutes: 6);
    final deadline = DateTime.now().add(wait);
    while (DateTime.now().isBefore(deadline)) {
      if (!identical(_process, process)) {
        throw const _RuntimeAttemptFailure('模型加载已被取消。');
      }
      if (_exitCode != null) {
        final code = _exitCode;
        final tail = _tail();
        throw _RuntimeAttemptFailure(
          '进程提前退出（退出码 $code）。${tail.isEmpty ? '' : '\n$tail'}',
        );
      }
      try {
        final request = await client.getUrl(
          Uri.parse('http://127.0.0.1:$port/health'),
        );
        final response = await request.close().timeout(
          const Duration(seconds: 2),
        );
        await response.drain<void>();
        if (response.statusCode == HttpStatus.ok) {
          _activeRuntime = runtime;
          _runtimeLabel = runtime.isVulkan && vulkanDevice != null
              ? 'Vulkan · ${vulkanDevice.label}'
              : 'CPU · $arch';
          return;
        }
      } catch (_) {
        // 进程还在加载模型，继续等待。
      }
      await Future<void>.delayed(const Duration(milliseconds: 350));
    }
    final tail = _tail();
    throw _RuntimeAttemptFailure(
      '加载超时（${wait.inMinutes} 分钟）。${tail.isEmpty ? '' : '\n$tail'}',
    );
  }

  Future<int> _freePort() async {
    final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final port = socket.port;
    await socket.close();
    return port;
  }

  Future<VulkanDevice?> _probeVulkan(
    String exe, {
    required String forcedDevice,
  }) async {
    final result = await Process.run(
      exe,
      const ['--list-devices'],
      workingDirectory: File(exe).parent.path,
      stdoutEncoding: utf8,
      stderrEncoding: utf8,
      runInShell: false,
    ).timeout(const Duration(seconds: 25));
    final output = '${result.stdout}\n${result.stderr}';
    final devices = parseVulkanDevices(output);
    if (result.exitCode != 0 || devices.isEmpty) {
      final hint = output.trim();
      throw _RuntimeAttemptFailure(
        '未检测到可用的 Vulkan 设备'
        '${hint.isEmpty ? '' : '：${hint.length > 300 ? hint.substring(0, 300) : hint}'}',
      );
    }
    final selected = pickVulkanDevice(devices, forcedDevice: forcedDevice);
    return selected;
  }

  @override
  Future<void> start(
    InstalledDlcPack installed, {
    int threads = 6,
    bool preferVulkan = true,
    String? forcedVulkanDevice,
  }) async {
    final spec = installed.pack.chat;
    if (spec == null) {
      throw const ChatException('这个资源包不是聊天模型。');
    }
    if (_starting) {
      throw const ChatException('模型正在加载，请稍候。');
    }
    _starting = true;
    try {
      await stop();
      _fallbackReasons.clear();
      final model = p.join(installed.directory.path, spec.modelFile);
      final mmproj = spec.mmprojFile == null
          ? null
          : p.join(installed.directory.path, spec.mmprojFile!);
      for (final path in [model, if (mmproj != null) mmproj]) {
        if (!await File(path).exists()) {
          throw ChatException('模型资源包不完整，缺少：${p.basename(path)}。请重新下载安装。');
        }
      }
      final arch = currentChatArch();
      final candidates = selectChatRuntimes(
        spec,
        arch: arch,
        preferVulkan: preferVulkan,
      );
      if (candidates.isEmpty) {
        throw ChatException('这个模型包没有适用于当前 $arch 架构的推理运行时，请更新到最新资源包。');
      }
      final failures = <String>[];
      for (final runtime in candidates) {
        final exe = p.join(installed.directory.path, runtime.serverExe);
        if (!await File(exe).exists()) {
          failures.add('${runtime.label}：缺少 ${runtime.serverExe}');
          continue;
        }
        String? lastFailure;
        for (var attempt = 0; attempt < 2; attempt++) {
          try {
            VulkanDevice? vulkanDevice;
            if (runtime.isVulkan) {
              vulkanDevice = await _probeVulkan(
                exe,
                forcedDevice: forcedVulkanDevice ?? '',
              );
            }
            await _launchRuntime(
              runtime: runtime,
              exe: exe,
              model: model,
              mmproj: mmproj,
              spec: spec,
              threads: threads,
              vulkanDevice: vulkanDevice,
              arch: arch,
            );
            return;
          } on _RuntimeAttemptFailure catch (error) {
            lastFailure = error.message;
            await _terminateProcess();
            _logs.clear();
          } on TimeoutException {
            lastFailure = '探测 Vulkan 设备超时。';
            await _terminateProcess();
            _logs.clear();
          } on ProcessException catch (error) {
            lastFailure = '无法运行 ${runtime.label}：${error.message}';
            await _terminateProcess();
            _logs.clear();
          }
          if (attempt == 0) {
            await Future<void>.delayed(const Duration(milliseconds: 300));
          }
        }
        failures.add('${runtime.label}：${lastFailure ?? '未知错误'}');
        _fallbackReasons.add('${runtime.label}：${lastFailure ?? '未知错误'}');
      }
      await stop();
      throw ChatException(
        '模型加载失败，已尝试 ${candidates.length} 个运行时。\n${failures.join('\n')}',
      );
    } finally {
      _starting = false;
    }
  }

  String _tail() {
    if (_logs.isEmpty) return '';
    final lines = _logs.length > 10 ? _logs.sublist(_logs.length - 10) : _logs;
    return lines.join('\n');
  }

  Future<String> _imageDataUrl(String path) async {
    final file = File(path);
    if (!await file.exists()) {
      throw const ChatException('找不到所选图片，请重新选择。');
    }
    final bytes = await file.readAsBytes();
    if (bytes.isEmpty) {
      throw const ChatException('所选图片是空文件。');
    }
    if (bytes.length > 12 * 1024 * 1024) {
      throw const ChatException('图片过大（上限 12 MB），请压缩后再发送。');
    }
    final ext = p.extension(path).toLowerCase();
    final mime = switch (ext) {
      '.jpg' || '.jpeg' => 'image/jpeg',
      '.png' => 'image/png',
      '.webp' => 'image/webp',
      '.bmp' => 'image/bmp',
      _ => throw const ChatException('图片格式不支持，请选择 JPG、PNG、WebP 或 BMP 图片。'),
    };
    return 'data:$mime;base64,${base64Encode(bytes)}';
  }

  @override
  Future<ChatReply> send({
    required String modelId,
    required List<ChatTurn> turns,
    required String systemPrompt,
    int maxTokens = 512,
    void Function(String delta)? onDelta,
  }) async {
    final client = _client;
    final port = _port;
    if (client == null || port == null || !running) {
      throw const ChatException('模型尚未加载，请先选择并加载一个模型。');
    }
    final started = DateTime.now();
    final messages = <Map<String, dynamic>>[
      {'role': 'system', 'content': systemPrompt},
    ];
    for (final turn in normalizeAlternatingTurns(turns)) {
      if (turn.fromUser) {
        final hasImage = turn.imagePath != null && turn.imagePath!.isNotEmpty;
        if (hasImage) {
          final parts = <Map<String, dynamic>>[];
          if (turn.text.trim().isNotEmpty) {
            parts.add({'type': 'text', 'text': turn.text});
          }
          parts.add({
            'type': 'image_url',
            'image_url': {'url': await _imageDataUrl(turn.imagePath!)},
          });
          messages.add({'role': 'user', 'content': parts});
        } else {
          messages.add({'role': 'user', 'content': turn.text});
        }
      } else {
        messages.add({'role': 'assistant', 'content': turn.text});
      }
    }
    final body = <String, dynamic>{
      'model': _modelAlias.isEmpty ? modelId : _modelAlias,
      'messages': messages,
      'max_tokens': maxTokens,
      // 联网资料 RAG 时降低温度，减少小模型脱离资料即兴发挥。
      'temperature': systemPrompt.contains('【联网搜索资料】') ? 0.15 : 0.7,
      'stream': true,
      'stream_options': {'include_usage': true},
      if (modelId.startsWith('gemma4'))
        'chat_template_kwargs': {'enable_thinking': false},
    };
    try {
      final request = await client.postUrl(
        Uri.parse('http://127.0.0.1:$port/v1/chat/completions'),
      );
      request.headers.contentType = ContentType.json;
      request.headers.set(HttpHeaders.acceptHeader, 'text/event-stream');
      request.add(utf8.encode(jsonEncode(body)));
      final response = await request.close().timeout(
        const Duration(minutes: 8),
        onTimeout: () {
          throw const ChatException('模型响应超时，请尝试缩短问题或切换到 Gemma 3 1B。');
        },
      );
      if (response.statusCode != HttpStatus.ok) {
        final raw = await response.transform(utf8.decoder).join();
        String? message;
        try {
          final decoded = jsonDecode(raw);
          if (decoded is Map && decoded['error'] is Map) {
            final value = (decoded['error'] as Map)['message'];
            if (value is String) message = value;
          }
        } catch (_) {}
        throw ChatException(
          message is String && message.trim().isNotEmpty
              ? '模型推理失败：${message.trim()}'
              : '模型推理失败（HTTP ${response.statusCode}）。',
        );
      }
      // llama-server 在 stream=true 时按 SSE 逐块返回；LineSplitter 会处理
      // 跨网络包被拆开的 JSON 行，每收到一段正文就立即通过 onDelta 刷新气泡。
      final accumulator = ChatStreamAccumulator();
      final lines = response
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .timeout(const Duration(minutes: 8));
      await for (final line in lines) {
        for (final delta in accumulator.addLine(line)) {
          onDelta?.call(delta);
        }
      }
      final text = accumulator.text;
      if (text.isEmpty) {
        throw const ChatException('模型返回了空回答，请重试或把问题说得更具体。');
      }
      return ChatReply(
        text: text,
        promptTokens: accumulator.promptTokens,
        completionTokens: accumulator.completionTokens,
        duration: DateTime.now().difference(started),
      );
    } on ChatException {
      rethrow;
    } on SocketException {
      throw const ChatException('无法连接本地模型进程，请重新加载模型。');
    } on TimeoutException {
      throw const ChatException('模型响应超时，请稍后重试。');
    } on HttpException catch (error) {
      throw ChatException('本地模型通信失败：${error.message}');
    }
  }

  Future<void> _terminateProcess() async {
    final process = _process;
    _process = null;
    _port = null;
    _exitCode = null;
    _client?.close(force: true);
    _client = null;
    if (process != null) {
      try {
        process.kill();
      } catch (_) {}
      try {
        await process.exitCode.timeout(const Duration(seconds: 4));
      } catch (_) {
        // 进程可能已退出或被安全软件拦截。
      }
    }
  }

  @override
  Future<void> stop() async {
    await _terminateProcess();
    _activeRuntime = null;
    _runtimeLabel = '未加载';
  }
}
