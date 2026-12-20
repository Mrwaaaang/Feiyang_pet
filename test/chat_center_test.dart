import 'dart:async';
import 'dart:io';

import 'package:feiyang_pet/chat/chat_center.dart';
import 'package:feiyang_pet/chat/chat_service.dart';
import 'package:feiyang_pet/providers/config_provider.dart';
import 'package:feiyang_pet/update/update_center.dart';
import 'package:feiyang_pet/update/update_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'chat_test_support.dart';
import 'update_test_support.dart';

void main() {
  late Directory root;
  late ConfigProvider config;
  late DlcPack visionPack;
  late DlcPack textPack;
  late DlcPack gemma34bPack;
  late FakeChatBackend backend;
  late UpdateCenter updates;
  late FakeChatUpdateService service;
  late ChatCenter chat;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    root = makeTestDir('chat_center');
    config = ConfigProvider();
    await config.load();
    visionPack = makeChatPack(
      id: 'chat-gemma4-e4b',
      name: 'Gemma 4 E4B',
      modelId: 'gemma4-e4b',
      supportsVision: true,
      size: 6513400437,
    );
    textPack = makeChatPack(
      id: 'chat-gemma3-1b',
      name: 'Gemma 3 1B',
      modelId: 'gemma3-1b',
      supportsVision: false,
    );
    gemma34bPack = makeChatPack(
      id: 'chat-gemma3-4b',
      name: 'Gemma 3 4B',
      modelId: 'gemma3-4b',
      supportsVision: true,
      size: 3230000000,
    );
    service =
        FakeChatUpdateService(
            supportDir: Directory('${root.path}/support'),
            installDir: Directory('${root.path}/install')
              ..createSync(recursive: true),
          )
          ..cachedCatalog = DlcCatalog(
            version: '2026.12',
            packs: [visionPack, gemma34bPack, textPack],
          )
          ..installedPacks = [
            installFakeChatPack(visionPack, root: root),
            installFakeChatPack(gemma34bPack, root: root),
            installFakeChatPack(textPack, root: root),
          ];
    updates = UpdateCenter(config: config, service: service);
    await updates.initialize();
    backend = FakeChatBackend();
    chat = ChatCenter(updates: updates, config: config, backend: backend);
  });

  tearDown(() {
    chat.dispose();
    updates.dispose();
    config.dispose();
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  test('DLC 目录区分图吧工具包与聊天模型包，并格式化大文件大小', () {
    expect(updates.dlcCatalog!.chatPacks.map((p) => p.id), [
      'chat-gemma4-e4b',
      'chat-gemma3-4b',
      'chat-gemma3-1b',
    ]);
    expect(updates.dlcCatalog!.toolPacks, isEmpty);
    expect(visionPack.isChatModel, isTrue);
    expect(gemma34bPack.isChatModel, isTrue);
    expect(gemma34bPack.chat!.supportsVision, isTrue);
    expect(textPack.chat!.supportsVision, isFalse);
    expect(formatBytes(6513400437), '6.07 GB');
    expect(formatBytes(834466434), '795.8 MB');
    expect(formatBytes(20776127), '19.8 MB');
  });

  test('加载模型、发送消息、拼接自定义性格前置提示词并保存到配置', () async {
    expect(chat.enginePhase, ChatEnginePhase.stopped);
    await chat.loadModel(visionPack);
    expect(chat.enginePhase, ChatEnginePhase.ready);
    expect(backend.startedPackIds, ['chat-gemma4-e4b']);
    expect(backend.lastPreferVulkan, isTrue);
    expect(chat.engineMessage, contains('Vulkan · Fake GPU'));
    expect(chat.isActive('chat-gemma4-e4b'), isTrue);
    expect(chat.supportsVision, isTrue);
    expect(chat.messages, isEmpty);

    backend.replyText = '绿色方块和红色圆圈，下面有 HELLO。';
    await chat.sendMessage(text: '你好，介绍一下自己。');
    expect(backend.lastModelId, 'gemma4-e4b');
    expect(backend.lastSystemPrompt, contains('温柔、自然、简洁'));
    expect(chat.messages.length, 2);
    expect(chat.messages.first.fromUser, isTrue);
    expect(chat.messages.last.text, backend.replyText);
    expect(chat.messages.last.meta, contains('1.2 秒'));
    expect(chat.messages.last.meta, contains('12 tokens'));
    expect(chat.generating, isFalse);

    await config.setChatPersonality('  你是一位严格的数学老师，回答必须分步骤。  ');
    expect(config.chatPersonality, '你是一位严格的数学老师，回答必须分步骤。');
    final persisted = ConfigProvider();
    await persisted.load();
    expect(persisted.chatPersonality, '你是一位严格的数学老师，回答必须分步骤。');
    persisted.dispose();

    await chat.sendMessage(text: '请解释一下 1+1。');
    expect(backend.lastSystemPrompt, contains('用户自定义性格'));
    expect(backend.lastSystemPrompt, contains('你是一位严格的数学老师，回答必须分步骤。'));
    expect(backend.lastSystemPrompt, contains('不要编造看不清的细节'));
    // 第二轮带上上一轮的用户与助手消息。
    expect(backend.lastTurns.length, 3);
    expect(backend.lastTurns.first.fromUser, isTrue);
    expect(backend.lastTurns[1].fromUser, isFalse);
    expect(backend.lastTurns.last.text, '请解释一下 1+1。');
  });

  test('Gemma 4 可携带图片；切换 Gemma 3 1B 后清空对话且拒绝图片', () async {
    await chat.loadModel(visionPack);
    await chat.sendMessage(
      text: '这张图片里有什么？',
      imagePath: r'C:\pictures\test.png',
    );
    expect(backend.lastTurns.last.imagePath, r'C:\pictures\test.png');
    expect(chat.messages.length, 2);

    await chat.loadModel(textPack);
    expect(chat.enginePhase, ChatEnginePhase.ready);
    expect(chat.isSelected('chat-gemma3-1b'), isTrue);
    expect(chat.isActive('chat-gemma4-e4b'), isFalse);
    expect(chat.messages, isEmpty);
    expect(chat.supportsVision, isFalse);
    expect(backend.startedPackIds, ['chat-gemma4-e4b', 'chat-gemma3-1b']);

    await expectLater(
      chat.sendMessage(text: '看看这张图', imagePath: r'C:\pictures\test.png'),
      throwsA(
        isA<ChatException>().having(
          (error) => error.message,
          'message',
          contains('官方仅支持文本'),
        ),
      ),
    );
    expect(chat.messages, isEmpty);
    expect(chat.generating, isFalse);

    await chat.sendMessage(text: '只聊天也可以。');
    expect(backend.lastTurns.single.imagePath, isNull);
    expect(
      backend.lastSystemPrompt,
      contains(ConfigProvider.kDefaultChatPersonality),
    );
    expect(chat.messages.length, 2);
  });

  test('用户可切换到 Gemma 3 4B 多模态并携带图片', () async {
    await chat.loadModel(gemma34bPack);
    expect(chat.enginePhase, ChatEnginePhase.ready);
    expect(chat.isSelected('chat-gemma3-4b'), isTrue);
    expect(chat.supportsVision, isTrue);
    await chat.sendMessage(
      text: '看看这张图。',
      imagePath: r'C:\pictures\sample.png',
    );
    expect(backend.lastModelId, 'gemma3-4b');
    expect(backend.lastTurns.single.imagePath, r'C:\pictures\sample.png');
    expect(chat.messages.length, 2);
    expect(chat.messages.last.text, '你好，我是飞扬娘。');
  });

  test('仅 CPU 开关传给后端；旧版已安装包提示重新下载更新', () async {
    await config.setChatAcceleration(ConfigProvider.kChatAccelerationCpu);
    await chat.loadModel(visionPack);
    expect(backend.lastPreferVulkan, isFalse);
    expect(backend.runtimeLabel, 'CPU · x64');
    expect(chat.engineMessage, contains('CPU · x64'));

    final newer = makeChatPack(
      id: 'chat-gemma3-1b',
      name: 'Gemma 3 1B',
      modelId: 'gemma3-1b',
      supportsVision: false,
      version: '2026.12.9',
    );
    expect(updates.isPackCurrent(textPack), isTrue);
    expect(updates.isPackCurrent(newer), isFalse);
    await expectLater(
      chat.loadModel(newer),
      throwsA(
        isA<ChatException>().having(
          (error) => error.message,
          'message',
          contains('有更新'),
        ),
      ),
    );
  });

  test('加载失败进入 error 并可重试；生成中禁止切换/清空', () async {
    backend.failStart = true;
    await chat.loadModel(visionPack);
    expect(chat.enginePhase, ChatEnginePhase.error);
    expect(chat.engineMessage, contains('模拟加载失败'));
    await chat.stopModel();
    expect(chat.enginePhase, ChatEnginePhase.stopped);

    backend.failStart = false;
    await chat.loadModel(visionPack);
    expect(chat.enginePhase, ChatEnginePhase.ready);

    final pending = Completer<ChatReply>();
    backend.pendingReply = pending;
    final sending = chat.sendMessage(text: '慢慢想');
    await Future<void>.delayed(Duration.zero);
    expect(chat.generating, isTrue);
    expect(chat.messages.single.text, '慢慢想');
    await expectLater(
      chat.loadModel(textPack),
      throwsA(
        isA<ChatException>().having(
          (error) => error.message,
          'message',
          contains('正在生成回答'),
        ),
      ),
    );
    expect(() => chat.clearConversation(), throwsA(isA<ChatException>()));

    pending.complete(const ChatReply(text: '想好了。'));
    await sending;
    expect(chat.generating, isFalse);
    expect(chat.messages.length, 2);
    expect(chat.messages.last.text, '想好了。');
    backend.pendingReply = null;

    chat.clearConversation();
    expect(chat.messages, isEmpty);
    await chat.shutdown();
    expect(chat.enginePhase, ChatEnginePhase.stopped);
    expect(backend.running, isFalse);
  });

  test('未安装模型包时不会启动后端；恢复默认性格清空自定义值', () async {
    await config.setChatPersonality('只输出一句话。');
    expect(config.chatPersonality, '只输出一句话。');
    await config.setChatPersonality('   ');
    expect(config.chatPersonality, ConfigProvider.kDefaultChatPersonality);

    final uninstalled = makeChatPack(
      id: 'chat-gemma4-e4b-extra',
      name: '未安装模型',
      modelId: 'gemma4-extra',
      supportsVision: true,
    );
    await expectLater(
      chat.loadModel(uninstalled),
      throwsA(
        isA<ChatException>().having(
          (error) => error.message,
          'message',
          contains('请先下载安装'),
        ),
      ),
    );
    expect(backend.startedPackIds, isEmpty);
    expect(chat.enginePhase, ChatEnginePhase.stopped);
  });

  test('流式回复：首段正文立即显示，随后增量更新并在结束时写入 meta', () async {
    await chat.loadModel(textPack);
    final pause = Completer<void>();
    backend
      ..streamDeltas = ['你', '好，', '世界']
      ..streamPause = pause;

    final future = chat.sendMessage(text: '打个招呼');
    await Future<void>.delayed(Duration.zero);
    expect(chat.generating, isTrue);
    expect(chat.messages.length, 2);
    expect(chat.messages.first.fromUser, isTrue);
    expect(chat.messages.last.fromUser, isFalse);
    expect(chat.messages.last.text, '你');
    expect(chat.messages.last.meta, isNull);

    pause.complete();
    await future;
    expect(chat.generating, isFalse);
    expect(chat.messages.length, 2);
    expect(chat.messages.last.text, '你好，世界');
    expect(chat.messages.last.meta, contains('1.2 秒'));
    expect(chat.messages.last.meta, contains('12 tokens'));
  });

  test('流式回复中途断开时保留已显示正文并标记回答中断', () async {
    await chat.loadModel(textPack);
    final pause = Completer<void>();
    backend
      ..streamDeltas = ['一半', '回答']
      ..streamPause = pause
      ..streamError = const ChatException('连接中断');

    final future = chat.sendMessage(text: '写长一点');
    await Future<void>.delayed(Duration.zero);
    expect(chat.messages.last.text, '一半');
    pause.complete();
    await future;
    expect(chat.generating, isFalse);
    expect(chat.generationError, contains('连接中断'));
    expect(chat.messages.length, 2);
    expect(chat.messages.last.text, '一半回答');
    expect(chat.messages.last.meta, '回答中断');
  });
}
