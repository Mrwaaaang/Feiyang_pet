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

  for (final size in const [Size(1040, 740), Size(900, 780), Size(720, 720)]) {
    testWidgets(
      '聊天页在 ${size.width.toInt()}×${size.height.toInt()} 下就绪空对话不溢出且状态可见',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final root = makeTestDir('chat_layout');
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
        final gemma34bPack = makeChatPack(
          id: 'chat-gemma3-4b',
          name: 'Gemma 3 4B',
          modelId: 'gemma3-4b',
          supportsVision: true,
          size: 3230000000,
        );
        final textPack = makeChatPack(
          id: 'chat-gemma3-1b',
          name: 'Gemma 3 1B',
          modelId: 'gemma3-1b',
          supportsVision: false,
          size: 834466434,
        );
        final service =
            FakeChatUpdateService(
                supportDir: Directory('${root.path}/support'),
                installDir: Directory('${root.path}/install')
                  ..createSync(recursive: true),
              )
              ..cachedCatalog = DlcCatalog(
                version: '2026.12.1',
                packs: [visionPack, gemma34bPack, textPack],
              )
              ..installedPacks = [installFakeChatPack(textPack, root: root)];
        final updates = UpdateCenter(config: config, service: service);
        await updates.initialize();
        final backend = FakeChatBackend();
        final chat = ChatCenter(
          updates: updates,
          config: config,
          backend: backend,
        );
        await chat.loadModel(textPack);
        addTearDown(() {
          chat.dispose();
          updates.dispose();
          config.dispose();
        });
        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider<ConfigProvider>.value(value: config),
              ChangeNotifierProvider<UpdateCenter>.value(value: updates),
              ChangeNotifierProvider<ChatCenter>.value(value: chat),
            ],
            child: MaterialApp(
              theme: FyTheme.dark(),
              home: MediaQuery(
                data: MediaQueryData(size: size, disableAnimations: true),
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
          ),
        );
        await tester.pump();
        expect(
          find.textContaining('Vulkan · Fake GPU'),
          findsOneWidget,
          reason: '就绪状态应显示实际运行时/GPU',
        );
        expect(find.text('介绍一下你自己'), findsOneWidget);
        expect(tester.takeException(), isNull, reason: '不应有 RenderFlex/布局溢出异常');
      },
    );
  }
}
