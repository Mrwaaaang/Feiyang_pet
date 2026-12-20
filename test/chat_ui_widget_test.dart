import 'dart:convert';
import 'dart:io';

import 'package:feiyang_pet/chat/chat_center.dart';
import 'package:feiyang_pet/chat/chat_tab.dart';
import 'package:feiyang_pet/fy/fy.dart';
import 'package:feiyang_pet/providers/config_provider.dart';
import 'package:feiyang_pet/update/update_center.dart';
import 'package:feiyang_pet/update/update_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'chat_test_support.dart';
import 'update_test_support.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('聊天页可加载 Gemma 3 1B、对话、自定义性格并保存', (tester) async {
    tester.view.physicalSize = const Size(900, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final root = makeTestDir('chat_ui_text');
    addTearDown(() {
      if (root.existsSync()) root.deleteSync(recursive: true);
    });

    final config = ConfigProvider();
    await config.load();
    final visionPack = makeChatPack(
      id: 'chat-gemma4-e4b',
      name: 'Gemma 4 E4B',
      modelId: 'gemma4-e4b',
      supportsVision: true,
      size: 6513400437,
    );
    final textPack = makeChatPack(
      id: 'chat-gemma3-1b',
      name: 'Gemma 3 1B',
      modelId: 'gemma3-1b',
      supportsVision: false,
      size: 834466434,
    );
    final gemma34bPack = makeChatPack(
      id: 'chat-gemma3-4b',
      name: 'Gemma 3 4B',
      modelId: 'gemma3-4b',
      supportsVision: true,
      size: 3230000000,
    );
    final service =
        FakeChatUpdateService(
            supportDir: Directory('${root.path}/support'),
            installDir: Directory('${root.path}/install')
              ..createSync(recursive: true),
          )
          ..cachedCatalog = DlcCatalog(
            version: '2026.12',
            packs: [visionPack, gemma34bPack, textPack],
          )
          ..installedPacks = [installFakeChatPack(textPack, root: root)];
    final updates = UpdateCenter(config: config, service: service);
    await updates.initialize();
    final backend = FakeChatBackend()..replyText = '你好，我是 1B 小模型。';
    final chat = ChatCenter(updates: updates, config: config, backend: backend);
    addTearDown(() {
      chat.dispose();
      updates.dispose();
      config.dispose();
    });

    await tester.pumpWidget(_wrap(config, updates, chat));
    await tester.pump();

    expect(find.text('本地聊天小模型'), findsOneWidget);
    expect(find.text('Gemma 4 E4B'), findsOneWidget);
    expect(find.text('Gemma 3 4B'), findsOneWidget);
    expect(find.text('Gemma 3 1B'), findsOneWidget);
    expect(find.text('多模态'), findsNWidgets(2));
    expect(find.text('仅文本'), findsOneWidget);
    expect(find.text('Vulkan：自动'), findsOneWidget);
    expect(find.text('下载并加载'), findsNWidgets(2));
    expect(find.text('加载'), findsOneWidget);
    expect(find.textContaining('6.07 GB'), findsOneWidget);
    expect(find.textContaining('795.8 MB'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('加载'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(chat.enginePhase, ChatEnginePhase.ready);
    expect(backend.startedPackIds, ['chat-gemma3-1b']);
    expect(find.textContaining('当前模型官方仅支持文本'), findsOneWidget);
    final imageButton = find.widgetWithText(FyButton, '图片');
    expect(tester.widget<FyButton>(imageButton).onPressed, isNull);
    expect(find.textContaining('当前正在使用'), findsOneWidget);

    final input = find.byType(TextField).first;
    await tester.enterText(input, '你好');
    await tester.pump();
    await tester.tap(find.text('发送'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('你好'), findsOneWidget);
    expect(find.text('你好，我是 1B 小模型。'), findsOneWidget);
    expect(backend.lastTurns.single.text, '你好');
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('自定义性格'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('自定义聊天性格'), findsOneWidget);
    expect(find.textContaining('前置提示词'), findsWidgets);
    await tester.enterText(
      find.byType(TextField).last,
      '你是一位古灵精怪的历史老师，用讲故事的方式回答。',
    );
    await tester.tap(find.text('保存性格'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(config.chatPersonality, '你是一位古灵精怪的历史老师，用讲故事的方式回答。');
    expect(find.text('性格：你是一位古灵精怪的历史老师，用讲故事的方式回答。'), findsOneWidget);
    expect(find.text('自定义聊天性格'), findsNothing);

    await tester.enterText(find.byType(TextField).first, '今天讲什么？');
    await tester.pump();
    await tester.tap(find.text('发送'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(backend.lastSystemPrompt, contains('你是一位古灵精怪的历史老师'));
    expect(backend.lastSystemPrompt, contains('用户自定义性格'));
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Vulkan：自动'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(config.chatAcceleration, ConfigProvider.kChatAccelerationCpu);
    expect(find.text('Vulkan：关'), findsOneWidget);
    expect(chat.enginePhase, ChatEnginePhase.stopped);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Gemma 4 E4B 多模态启用图片按钮，可显示用户图片和模型回答', (tester) async {
    tester.view.physicalSize = const Size(900, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final root = makeTestDir('chat_ui_vision');
    addTearDown(() {
      if (root.existsSync()) root.deleteSync(recursive: true);
    });

    final config = ConfigProvider();
    await config.load();
    final visionPack = makeChatPack(
      id: 'chat-gemma4-e4b',
      name: 'Gemma 4 E4B',
      modelId: 'gemma4-e4b',
      supportsVision: true,
      size: 6513400437,
    );
    final textPack = makeChatPack(
      id: 'chat-gemma3-1b',
      name: 'Gemma 3 1B',
      modelId: 'gemma3-1b',
      supportsVision: false,
      size: 834466434,
    );
    final gemma34bPack = makeChatPack(
      id: 'chat-gemma3-4b',
      name: 'Gemma 3 4B',
      modelId: 'gemma3-4b',
      supportsVision: true,
      size: 3230000000,
    );
    final service =
        FakeChatUpdateService(
            supportDir: Directory('${root.path}/support'),
            installDir: Directory('${root.path}/install')
              ..createSync(recursive: true),
          )
          ..cachedCatalog = DlcCatalog(
            version: '2026.12',
            packs: [visionPack, gemma34bPack, textPack],
          )
          ..installedPacks = [installFakeChatPack(visionPack, root: root)];
    final updates = UpdateCenter(config: config, service: service);
    await updates.initialize();
    final backend = FakeChatBackend()
      ..replyText = '图片里有一个绿色方块、一个红色圆圈，下面写着 HELLO。';
    final chat = ChatCenter(updates: updates, config: config, backend: backend);
    addTearDown(() {
      chat.dispose();
      updates.dispose();
      config.dispose();
    });

    final png = File('${root.path}/sample.png')
      ..writeAsBytesSync(
        base64Decode(
          'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAFgQIAH5Z5WQAAAABJRU5ErkJggg==',
        ),
      );
    await tester.pumpWidget(_wrap(config, updates, chat));
    await tester.pump();
    await tester.tap(find.text('加载'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(chat.enginePhase, ChatEnginePhase.ready);
    expect(chat.supportsVision, isTrue);
    expect(find.textContaining('当前模型官方仅支持文本'), findsNothing);
    final imageButton = find.widgetWithText(FyButton, '图片');
    expect(tester.widget<FyButton>(imageButton).onPressed, isNotNull);

    // 用后端直接发起一条带图的对话，等同于选好图片后点击发送的模型调用。
    await chat.sendMessage(text: '这张图片里有什么？', imagePath: png.path);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(backend.lastModelId, 'gemma4-e4b');
    expect(backend.lastTurns.single.imagePath, png.path);
    expect(find.text('这张图片里有什么？'), findsOneWidget);
    expect(find.text(backend.replyText), findsOneWidget);
    expect(find.byType(Image), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}

Widget _wrap(ConfigProvider config, UpdateCenter updates, ChatCenter chat) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<ConfigProvider>.value(value: config),
      ChangeNotifierProvider<UpdateCenter>.value(value: updates),
      ChangeNotifierProvider<ChatCenter>.value(value: chat),
    ],
    child: MaterialApp(
      theme: FyTheme.dark(),
      home: MediaQuery(
        data: const MediaQueryData(
          size: Size(900, 780),
          disableAnimations: true,
        ),
        child: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: const ChatTab(),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
