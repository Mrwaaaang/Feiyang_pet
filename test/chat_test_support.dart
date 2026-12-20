import 'dart:async';
import 'dart:io';

import 'package:feiyang_pet/chat/chat_service.dart';
import 'package:feiyang_pet/update/update_models.dart';
import 'package:feiyang_pet/update/update_service.dart';

class FakeChatUpdateService extends UpdateService {
  FakeChatUpdateService({required super.supportDir, required super.installDir})
    : super(currentVersion: '0.4.0', currentBuild: 4);

  DlcCatalog? cachedCatalog;
  List<InstalledDlcPack> installedPacks = [];
  String? launchedToolId;

  @override
  Future<AppUpdateManifest?> checkAppUpdate(Uri base) async => null;

  @override
  Future<DlcCatalog?> loadCachedDlcCatalog() async => cachedCatalog;

  @override
  Future<List<InstalledDlcPack>> loadInstalledDlcPacks() async =>
      List.of(installedPacks);

  @override
  Future<StagedUpdate?> loadPendingUpdate() async => null;

  @override
  Future<void> launchDlcTool(
    InstalledDlcPack installed,
    DlcToolRef tool,
  ) async {
    launchedToolId = tool.toolId;
  }
}

class FakeChatBackend implements ChatBackend {
  @override
  bool running = false;

  @override
  int? port = 12345;

  @override
  String logTail = 'fake backend log';

  @override
  String runtimeLabel = 'CPU · x64';

  @override
  String fallbackInfo = '';

  bool failStart = false;
  bool lastPreferVulkan = true;
  int startCount = 0;
  int stopCount = 0;
  final List<String> startedPackIds = [];
  String? lastModelId;
  String? lastSystemPrompt;
  List<ChatTurn> lastTurns = [];
  Completer<ChatReply>? pendingReply;
  String replyText = '你好，我是飞扬娘。';
  List<String> streamDeltas = const [];
  Completer<void>? streamPause;
  Object? streamError;

  @override
  Future<void> start(
    InstalledDlcPack installed, {
    int threads = 6,
    bool preferVulkan = true,
    String? forcedVulkanDevice,
  }) async {
    startCount++;
    lastPreferVulkan = preferVulkan;
    runtimeLabel = preferVulkan ? 'Vulkan · Fake GPU' : 'CPU · x64';
    startedPackIds.add(installed.pack.id);
    if (failStart) {
      throw const ChatException('模拟加载失败：内存不足');
    }
    running = true;
  }

  @override
  Future<ChatReply> send({
    required String modelId,
    required List<ChatTurn> turns,
    required String systemPrompt,
    int maxTokens = 512,
    void Function(String delta)? onDelta,
  }) async {
    lastModelId = modelId;
    lastTurns = List.of(turns);
    lastSystemPrompt = systemPrompt;
    final pending = pendingReply;
    if (pending != null) return pending.future;
    if (streamDeltas.isNotEmpty) {
      for (var i = 0; i < streamDeltas.length; i++) {
        onDelta?.call(streamDeltas[i]);
        if (i == 0 && streamPause != null) await streamPause!.future;
      }
      final error = streamError;
      if (error != null) throw error;
      return ChatReply(
        text: streamDeltas.join().trim(),
        promptTokens: 42,
        completionTokens: 12,
        duration: const Duration(milliseconds: 1200),
      );
    }
    onDelta?.call(replyText);
    return ChatReply(
      text: replyText,
      promptTokens: 42,
      completionTokens: 12,
      duration: const Duration(milliseconds: 1200),
    );
  }

  @override
  Future<void> stop() async {
    stopCount++;
    running = false;
    runtimeLabel = '未加载';
  }
}

DlcPack makeChatPack({
  required String id,
  required String name,
  required String modelId,
  required bool supportsVision,
  int size = 834466434,
  int contextLength = 4096,
  String quantization = 'Q4_K_M',
  String version = '2026.12.1',
}) {
  return DlcPack.fromJson({
    'id': id,
    'name': name,
    'version': version,
    'category': 'chat',
    'kind': 'chat_model',
    'description': '$name 测试模型包。',
    'size': size,
    'sha256': 'a' * 64,
    'url': '/models/$id-2026.12.zip',
    'tools': <Object>[],
    'chat': {
      'modelId': modelId,
      'runtime': 'llama.cpp b13418 (CPU x64)',
      'quantization': quantization,
      'contextLength': contextLength,
      'supportsVision': supportsVision,
      'serverExe': 'runtime/x64-cpu/llama-server.exe',
      'modelFile': 'models/$id.gguf',
      'mmprojFile': supportsVision ? 'models/$id-mmproj.gguf' : null,
      'license': 'Gemma Terms of Use',
      'runtimes': [
        {
          'id': 'x64-vulkan',
          'arch': 'x64',
          'backend': 'vulkan',
          'serverExe': 'runtime/x64-vulkan/llama-server.exe',
          'label': 'x64 Vulkan',
        },
        {
          'id': 'x64-cpu',
          'arch': 'x64',
          'backend': 'cpu',
          'serverExe': 'runtime/x64-cpu/llama-server.exe',
          'label': 'x64 CPU',
        },
        {
          'id': 'arm64-vulkan',
          'arch': 'arm64',
          'backend': 'vulkan',
          'serverExe': 'runtime/arm64-vulkan/llama-server.exe',
          'label': 'ARM64 Vulkan',
        },
        {
          'id': 'arm64-cpu',
          'arch': 'arm64',
          'backend': 'cpu',
          'serverExe': 'runtime/arm64-cpu/llama-server.exe',
          'label': 'ARM64 CPU',
        },
      ],
    },
  });
}

InstalledDlcPack installFakeChatPack(DlcPack pack, {required Directory root}) {
  final dir = Directory('${root.path}/dlc/${pack.id}')
    ..createSync(recursive: true);
  File('${dir.path}/${pack.chat!.serverExe}')
    ..parent.createSync(recursive: true)
    ..writeAsStringSync('fake');
  File('${dir.path}/${pack.chat!.modelFile}')
    ..parent.createSync(recursive: true)
    ..writeAsStringSync('fake');
  final mmproj = pack.chat!.mmprojFile;
  if (mmproj != null) {
    File('${dir.path}/$mmproj')
      ..parent.createSync(recursive: true)
      ..writeAsStringSync('fake');
  }
  return InstalledDlcPack(
    pack: pack,
    directory: dir,
    installedAt: DateTime.utc(2026, 12, 20),
  );
}
