import 'dart:io';

import 'package:feiyang_pet/chat/chat_center.dart';
import 'package:feiyang_pet/chat/chat_service.dart';
import 'package:feiyang_pet/update/update_service.dart';
import 'package:flutter_test/flutter_test.dart';

import 'chat_test_support.dart';

/// 由环境变量显式启用的真实 llama-server 推理测试：
/// FEIYANG_CHAT_LIVE_MODELS=gemma3-1b,gemma4-e4b,gemma3-4b
/// FEIYANG_CHAT_LOCAL_ROOT=<包含已安装模型目录的路径>
/// FEIYANG_CHAT_TEST_IMAGE=<带绿色方块/红色圆圈/HELLO 的 PNG 路径>
void main() {
  final modelsRaw = Platform.environment['FEIYANG_CHAT_LIVE_MODELS'];
  final localRoot = Platform.environment['FEIYANG_CHAT_LOCAL_ROOT'];
  final imagePath = Platform.environment['FEIYANG_CHAT_TEST_IMAGE'];
  final models = (modelsRaw ?? '')
      .split(',')
      .map((item) => item.trim())
      .where((item) => item.isNotEmpty)
      .toList();

  for (final model in models) {
    test('真实 llama-server 运行 Gemma 模型：$model', () async {
      final vision = model == 'gemma4-e4b' || model == 'gemma3-4b';
      final pack = makeChatPack(
        id: 'chat-$model',
        name: model,
        modelId: model,
        supportsVision: vision,
      );
      final installed = InstalledDlcPack(
        pack: pack,
        directory: Directory('$localRoot/chat-$model'),
        installedAt: DateTime.utc(2026, 12, 20),
      );
      final backend = LlamaChatBackend();
      try {
        await backend.start(installed, threads: 6);
        expect(backend.running, isTrue);
        expect(backend.port, isNotNull);
        // ignore: avoid_print
        print('[$model] 运行时：${backend.runtimeLabel}');
        final expectedRuntime =
            Platform.environment['FEIYANG_CHAT_EXPECT_RUNTIME'];
        if (expectedRuntime != null && expectedRuntime.isNotEmpty) {
          expect(backend.runtimeLabel, contains(expectedRuntime));
        }

        final streamed = <String>[];
        final watch = Stopwatch()..start();
        Duration? firstDeltaAt;
        final textReply = await backend.send(
          modelId: model,
          turns: const [
            ChatTurn(fromUser: true, text: '用一句简短的中文介绍你自己，不要思考过程。'),
          ],
          systemPrompt: buildChatSystemPrompt('简洁友好。'),
          maxTokens: 80,
          onDelta: (delta) {
            firstDeltaAt ??= watch.elapsed;
            streamed.add(delta);
          },
        );
        expect(textReply.text.trim(), isNotEmpty);
        expect(streamed, isNotEmpty, reason: '流式响应应逐块触发 onDelta');
        expect(streamed.join().trim(), textReply.text.trim());
        // ignore: avoid_print
        print(
          '[$model] 流式回答（${streamed.length} 段，首段 ${firstDeltaAt?.inMilliseconds} ms，'
          '总计 ${textReply.duration?.inMilliseconds} ms）：${textReply.text.trim()}',
        );

        if (vision) {
          expect(
            imagePath,
            isNotNull,
            reason: '多模态模型测试需要设置 FEIYANG_CHAT_TEST_IMAGE',
          );
          final imageReply = await backend.send(
            modelId: model,
            turns: [
              ChatTurn(
                fromUser: true,
                text: '用一句中文回答：这张图片里有什么颜色、形状和文字？',
                imagePath: imagePath,
              ),
            ],
            systemPrompt: kChatSystemPrompt,
            maxTokens: 140,
          );
          expect(imageReply.text.trim(), isNotEmpty);
          // ignore: avoid_print
          print('[$model] 看图回答：${imageReply.text.trim()}');
          final lower = imageReply.text.toLowerCase();
          expect(
            lower.contains('hello') ||
                imageReply.text.contains('绿') ||
                imageReply.text.contains('红'),
            isTrue,
            reason: '多模态回答应提到测试图片中的内容：${imageReply.text}',
          );
        }
      } finally {
        await backend.stop();
      }
      expect(backend.running, isFalse);
    }, timeout: const Timeout(Duration(minutes: 8)));
  }
}
