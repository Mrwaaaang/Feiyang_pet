import 'dart:convert';
import 'dart:io';

import 'package:feiyang_pet/chat/chat_center.dart';
import 'package:feiyang_pet/chat/chat_service.dart';
import 'package:feiyang_pet/update/update_service.dart';
import 'package:flutter_test/flutter_test.dart';

import 'update_test_support.dart';

/// 真实服务器 + 真实签名 DLC + 真实推理：
/// FEIYANG_LIVE_CHAT_DLC_SERVER=http://127.0.0.1:18788
/// FEIYANG_LIVE_CHAT_DLC_MODELS=chat-gemma3-1b[,chat-gemma4-e4b]
/// FEIYANG_CHAT_TEST_IMAGE=<测试图片绝对路径（多模态模型用）>
void main() {
  final server = Platform.environment['FEIYANG_LIVE_CHAT_DLC_SERVER'];
  final raw = Platform.environment['FEIYANG_LIVE_CHAT_DLC_MODELS'] ?? '';
  final packIds = raw
      .split(',')
      .map((value) => value.trim())
      .where((value) => value.isNotEmpty)
      .toList();
  final imagePath = Platform.environment['FEIYANG_CHAT_TEST_IMAGE'];

  for (final packId in packIds) {
    test(
      '真实 DLC 全链路：$packId 下载校验、流式解压、加载与对话',
      () async {
        // 使用短路径 build\t：Vulkan 运行时在非常深的测试路径下可能触发驱动路径长度问题，
        // 真实客户端的 %APPDATA%\feiyang\Feiyang Pet\dlc 路径更短。
        final root = Directory('${Directory.current.path}/build/t');
        if (root.existsSync()) root.deleteSync(recursive: true);
        root.createSync(recursive: true);
        final service = UpdateService(
          supportDir: Directory('${root.path}/s'),
          installDir: Directory('${root.path}/i')..createSync(),
          currentVersion: '0.4.0',
          currentBuild: 4,
        );
        final base = Uri.parse(server!);
        final backend = LlamaChatBackend();
        try {
          final catalog = await service.fetchDlcCatalog(base);
          final pack = catalog.chatPacks.firstWhere(
            (item) => item.id == packId,
          );
          expect(pack.chat, isNotNull);
          final progress = <double>[];
          final phases = <String>[];
          final installed = await service.installDlcPack(
            pack,
            base,
            onProgress: progress.add,
            onPhase: phases.add,
          );
          expect(progress, isNotEmpty);
          expect(progress.last, 1.0);
          expect(phases, contains('installing'));
          final spec = pack.chat!;
          expect(
            File('${installed.directory.path}/${spec.serverExe}').existsSync(),
            isTrue,
          );
          expect(
            File('${installed.directory.path}/${spec.modelFile}').existsSync(),
            isTrue,
          );
          if (spec.mmprojFile != null) {
            expect(
              File(
                '${installed.directory.path}/${spec.mmprojFile!}',
              ).existsSync(),
              isTrue,
            );
          }
          expect(
            File('${installed.directory.path}/_installed.json').existsSync(),
            isTrue,
          );
          final loaded = await service.loadInstalledDlcPacks();
          expect(loaded.single.pack.id, packId);

          if (Platform.environment['FEIYANG_CHAT_DLC_DIAG'] == '1') {
            for (final runtime in spec.runtimes) {
              if (runtime.arch != 'x64') continue;
              final exe = '${installed.directory.path}/${runtime.serverExe}';
              if (!File(exe).existsSync()) continue;
              final diag = await Process.run(
                exe,
                const ['--list-devices'],
                workingDirectory: File(exe).parent.path,
                stdoutEncoding: utf8,
                stderrEncoding: utf8,
              );
              // ignore: avoid_print
              print(
                '[diag ${runtime.id}] exit=${diag.exitCode} out=${diag.stdout} err=${diag.stderr}',
              );
            }
          }

          await backend.start(installed, threads: 6);
          expect(backend.running, isTrue);
          // ignore: avoid_print
          print('[$packId] 运行时：${backend.runtimeLabel}');
          if (backend.fallbackInfo.isNotEmpty) {
            // ignore: avoid_print
            print('[$packId] 回退原因：${backend.fallbackInfo}');
          }
          final expectedRuntime =
              Platform.environment['FEIYANG_CHAT_EXPECT_RUNTIME'];
          if (expectedRuntime != null && expectedRuntime.isNotEmpty) {
            expect(backend.runtimeLabel, contains(expectedRuntime));
          }
          final reply = await backend.send(
            modelId: spec.modelId,
            turns: const [ChatTurn(fromUser: true, text: '用一句简短的中文介绍你自己。')],
            systemPrompt: buildChatSystemPrompt('简洁、友好。'),
            maxTokens: 80,
          );
          expect(reply.text.trim(), isNotEmpty);
          // ignore: avoid_print
          print('[$packId] DLC 真实回答：${reply.text.trim()}');

          if (spec.supportsVision) {
            expect(
              imagePath,
              isNotNull,
              reason: '多模态模型需要 FEIYANG_CHAT_TEST_IMAGE',
            );
            final imageReply = await backend.send(
              modelId: spec.modelId,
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
            print('[$packId] DLC 看图回答：${imageReply.text.trim()}');
            final lower = imageReply.text.toLowerCase();
            expect(
              lower.contains('hello') ||
                  imageReply.text.contains('绿') ||
                  imageReply.text.contains('红'),
              isTrue,
              reason: '看图回答应提到测试图片内容：${imageReply.text}',
            );
          }
          await backend.stop();
          expect(backend.running, isFalse);

          // 模型进程停止后应可卸载 DLC（如果 Windows 仍短暂占用，稍等重试一次）。
          Object? uninstallError;
          for (var attempt = 0; attempt < 5; attempt++) {
            try {
              await service.uninstallDlcPack(packId);
              uninstallError = null;
              break;
            } catch (error) {
              uninstallError = error;
              await Future<void>.delayed(const Duration(milliseconds: 500));
            }
          }
          expect(uninstallError, isNull);
          expect(installed.directory.existsSync(), isFalse);
          expect(await service.loadInstalledDlcPacks(), isEmpty);
        } finally {
          await backend.stop();
          if (root.existsSync() &&
              Platform.environment['FEIYANG_CHAT_DLC_KEEP'] != '1') {
            for (var attempt = 0; attempt < 8; attempt++) {
              try {
                root.deleteSync(recursive: true);
                break;
              } on FileSystemException {
                await Future<void>.delayed(const Duration(milliseconds: 400));
              }
            }
          }
        }
      },
      timeout: const Timeout(Duration(minutes: 15)),
      skip: server == null || packIds.isEmpty
          ? '需要设置 FEIYANG_LIVE_CHAT_DLC_SERVER 与 FEIYANG_LIVE_CHAT_DLC_MODELS'
          : false,
    );
  }
}
