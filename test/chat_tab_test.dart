import 'dart:io';

import 'package:feiyang_pet/fy/fy.dart';
import 'package:feiyang_pet/panel/chat_tab.dart';
import 'package:feiyang_pet/plugins/chat_service.dart';
import 'package:feiyang_pet/plugins/plugin_registry.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_chat_process.dart';

class _TabHarness {
  _TabHarness({
    required this.root,
    required this.plugins,
    required this.service,
    required this.launches,
    required this.processes,
  });

  final Directory root;
  final PluginService plugins;
  final ChatService service;
  final List<ChatLaunchSpec> launches;
  final List<FakeChatProcess> processes;

  FakeChatProcess get proc => processes.last;

  Future<void> dispose() async {
    try {
      await service.shutdown().timeout(const Duration(seconds: 2));
    } catch (_) {}
    service.dispose();
    plugins.dispose();
    if (root.existsSync()) root.deleteSync(recursive: true);
  }
}

Future<_TabHarness> _createHarness({bool withPlugin = true}) async {
  final root = Directory.systemTemp.createTempSync('feiyang_chat_tab_');
  if (withPlugin) createChatPluginDir(root, displayName: '演示对话插件');
  final plugins = PluginService();
  await plugins.rescan(roots: [root]);
  final launches = <ChatLaunchSpec>[];
  final processes = <FakeChatProcess>[];
  final service = ChatService(
    plugins: plugins,
    launcher: (spec) async {
      launches.add(spec);
      final proc = FakeChatProcess();
      processes.add(proc);
      return proc;
    },
    shutdownGrace: const Duration(seconds: 2),
    cancelGrace: const Duration(seconds: 2),
    watchdog: const Duration(seconds: 30),
  );
  await service.load();
  final harness = _TabHarness(
    root: root,
    plugins: plugins,
    service: service,
    launches: launches,
    processes: processes,
  );
  addTearDown(harness.dispose);
  return harness;
}

Widget _wrap(ChatService service, {VoidCallback? onOpenPlugins}) {
  return ChangeNotifierProvider<ChatService>.value(
    value: service,
    child: MaterialApp(
      theme: FyTheme.dark(),
      home: MediaQuery(
        data: const MediaQueryData(
          size: Size(1100, 780),
          disableAnimations: true,
        ),
        child: Scaffold(body: ChatTab(onOpenPlugins: onOpenPlugins)),
      ),
    ),
  );
}

Future<void> _flush(WidgetTester tester, [int turns = 3]) async {
  for (var i = 0; i < turns; i++) {
    await tester.pump();
  }
}

Future<void> _bootReady(WidgetTester tester, _TabHarness h) async {
  await tester.pumpWidget(_wrap(h.service));
  await _flush(tester);
  expect(h.processes, isNotEmpty);
  h.proc.emit({
    'event': 'ready',
    'model': 'demo-model',
    'info': {'ctx': 4096},
  });
  await _flush(tester);
}

FyButton _button(WidgetTester tester, String label) {
  return tester.widget<FyButton>(find.widgetWithText(FyButton, label));
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('没有可用聊天插件时展示引导，可打开插件管理', (tester) async {
    final h = await _createHarness(withPlugin: false);
    var opened = 0;
    await tester.pumpWidget(_wrap(h.service, onOpenPlugins: () => opened++));
    await _flush(tester);

    expect(find.text('还没有可用的聊天插件'), findsOneWidget);
    expect(find.textContaining('安装并启用带 chat 能力'), findsOneWidget);
    expect(find.textContaining('模型与运行时由插件自行管理，宿主不下载模型'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);

    await tester.tap(find.widgetWithText(FyButton, '打开插件管理'));
    await tester.pump();
    expect(opened, 1);
  });

  testWidgets('流式气泡、生成指示、停止按钮、生成中可预输入草稿、用量与耗时', (tester) async {
    final h = await _createHarness();
    await tester.pumpWidget(_wrap(h.service));
    await _flush(tester);
    // 启动中提示与停止服务按钮。
    expect(find.text('正在启动对话服务…'), findsOneWidget);
    expect(find.textContaining('首次加载可能需要一会儿'), findsOneWidget);

    h.proc.emit({
      'event': 'ready',
      'model': 'demo-model',
      'info': {'ctx': 4096},
    });
    await _flush(tester);
    expect(find.text('演示对话插件'), findsOneWidget);
    expect(find.text('demo-model'), findsOneWidget);
    expect(find.textContaining('ctx: 4096'), findsOneWidget);
    expect(find.text('就绪'), findsOneWidget);
    expect(find.textContaining('和演示对话插件 聊聊吧'), findsOneWidget);

    // 输入框空态 2 行，最多自增到 6 行。
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.minLines, 2);
    expect(field.maxLines, 6);
    expect(field.keyboardType, TextInputType.multiline);

    await tester.enterText(find.byType(TextField), '早上好');
    await tester.pump();
    await tester.tap(find.widgetWithText(FyButton, '发送'));
    await _flush(tester);

    expect(h.proc.written, hasLength(1));
    final chat = h.proc.written.single;
    expect(chat['event'], 'chat');
    final id = chat['id']! as String;
    final msgs = (chat['messages']! as List).cast<Map<String, Object?>>();
    expect(msgs.map((m) => m['role']), ['system', 'user']);
    expect(msgs.last['content'], '早上好');
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      isEmpty,
    );
    expect(find.text('正在思考…'), findsOneWidget);
    expect(find.text('生成中'), findsOneWidget);
    expect(find.widgetWithText(FyButton, '停止'), findsOneWidget);
    expect(_button(tester, '发送').onPressed, isNull);

    // 生成中仍可在输入框里写下一条草稿。
    await tester.enterText(find.byType(TextField), '下一条草稿');
    await tester.pump();
    expect(find.text('下一条草稿'), findsOneWidget);
    expect(_button(tester, '发送').onPressed, isNull);
    expect(find.text('停止'), findsOneWidget);

    h.proc.emit({'event': 'delta', 'id': id, 'text': '你'});
    await _flush(tester);
    expect(h.service.entries.last.content, '你');
    expect(find.text('生成中'), findsOneWidget);
    h.proc.emit({'event': 'delta', 'id': id, 'text': '好'});
    await _flush(tester);
    expect(h.service.entries.last.content, '你好');
    expect(find.text('你好'), findsOneWidget);

    h.proc.emit({
      'event': 'chat_done',
      'id': id,
      'usage': {'promptTokens': 12, 'completionTokens': 2},
    });
    await _flush(tester);
    expect(find.text('就绪'), findsOneWidget);
    expect(find.textContaining('输入 12 / 输出 2 tokens'), findsOneWidget);
    expect(find.textContaining('用时 '), findsOneWidget);
    expect(find.text('停止'), findsNothing);
    // 草稿保留，发送按钮恢复可用。
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      '下一条草稿',
    );
    expect(_button(tester, '发送').onPressed, isNotNull);
  });

  testWidgets('单次回车只换行，500ms 内连按两次回车发送并清空输入', (tester) async {
    final h = await _createHarness();
    await _bootReady(tester, h);

    final input = find.byType(TextField);
    // 第一次回车（输入框/输入法插入一个换行）只换行、不发送。
    await tester.enterText(input, '第一行\n');
    await tester.pump();
    expect(tester.widget<TextField>(input).controller!.text, '第一行\n');
    expect(h.proc.written, isEmpty);

    // 超过 500ms 后再按一次回车仍只是换行。
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 550)),
    );
    await tester.enterText(input, '第一行\n\n');
    await tester.pump();
    expect(h.proc.written, isEmpty);
    expect(tester.widget<TextField>(input).controller!.text, '第一行\n\n');

    // 重新输入后，快速连续两次回车（两次相邻的换行插入）触发发送。
    await tester.enterText(input, '你好');
    await tester.pump();
    await tester.enterText(input, '你好\n');
    await tester.pump();
    expect(h.proc.written, isEmpty);
    await tester.enterText(input, '你好\n\n');
    await _flush(tester);
    expect(h.proc.written, hasLength(1));
    final chat = h.proc.written.single;
    expect(chat['event'], 'chat');
    final msgs = (chat['messages']! as List).cast<Map<String, Object?>>();
    expect(msgs.last['content'], '你好');
    // 发送后立即清空，不残留双回车产生的空行。
    expect(tester.widget<TextField>(input).controller!.text, isEmpty);

    h.proc.emit({'event': 'chat_done', 'id': chat['id'] as String});
    await _flush(tester);

    // 普通多行草稿（中间插入换行而非连续两次回车）不会误发送。
    await tester.enterText(input, '第一行\n第二行');
    await tester.pump();
    expect(tester.widget<TextField>(input).controller!.text, '第一行\n第二行');
    expect(h.proc.written, hasLength(1));
  });

  testWidgets('停止按钮发送 cancel；取消完成后显示已停止生成', (tester) async {
    final h = await _createHarness();
    await _bootReady(tester, h);

    await tester.enterText(find.byType(TextField), '数到一百');
    await tester.pump();
    await tester.tap(find.widgetWithText(FyButton, '发送'));
    await _flush(tester);
    final id = h.proc.written.single['id']! as String;

    await tester.tap(find.widgetWithText(FyButton, '停止'));
    await _flush(tester);
    expect(h.proc.written.last, {'event': 'cancel', 'id': id});
    expect(find.text('停止中…'), findsOneWidget);
    expect(_button(tester, '停止中…').onPressed, isNull);

    h.proc.emit({'event': 'delta', 'id': id, 'text': '一'});
    h.proc.emit({'event': 'chat_done', 'id': id, 'cancelled': true});
    await _flush(tester);
    expect(find.text('一'), findsOneWidget);
    expect(find.textContaining('已停止生成'), findsOneWidget);
    expect(find.text('就绪'), findsOneWidget);
    expect(find.text('停止'), findsNothing);
  });

  testWidgets('本轮 error 在气泡内联展示并可重试', (tester) async {
    final h = await _createHarness();
    await _bootReady(tester, h);

    await tester.enterText(find.byType(TextField), '会失败');
    await tester.pump();
    await tester.tap(find.widgetWithText(FyButton, '发送'));
    await _flush(tester);
    final first = h.proc.written.single;
    h.proc.emit({'event': 'error', 'id': first['id'], 'message': '生成失败：上下文超限'});
    await _flush(tester);
    expect(find.textContaining('回答失败：生成失败：上下文超限'), findsOneWidget);
    expect(find.widgetWithText(FyButton, '重试'), findsOneWidget);

    await tester.tap(find.widgetWithText(FyButton, '重试'));
    await _flush(tester);
    expect(h.proc.written, hasLength(2));
    final second = h.proc.written.last;
    expect(second['messages'], first['messages']);
    expect(second['id'], isNot(first['id']));

    h.proc.emit({'event': 'delta', 'id': second['id'], 'text': '这次成功'});
    h.proc.emit({'event': 'chat_done', 'id': second['id'] as String});
    await _flush(tester);
    expect(find.text('这次成功'), findsOneWidget);
    expect(find.textContaining('回答失败'), findsNothing);
    expect(find.text('就绪'), findsOneWidget);
  });

  testWidgets('fatal 展示错误面板、stderr 诊断与重试/重启按钮', (tester) async {
    final h = await _createHarness();
    await _bootReady(tester, h);

    h.proc.emitStderr('llama-server: model file not found');
    h.proc.emit({
      'event': 'fatal',
      'message': '缺少模型文件：models/model.gguf，请按插件说明自行准备',
    });
    await _flush(tester, 5);
    expect(find.textContaining('缺少模型文件'), findsOneWidget);
    expect(
      find.textContaining('llama-server: model file not found'),
      findsOneWidget,
    );
    expect(find.widgetWithText(FyButton, '重试'), findsOneWidget);
    expect(find.widgetWithText(FyButton, '重启服务'), findsOneWidget);
    expect(find.text('服务异常'), findsOneWidget);

    await tester.tap(find.widgetWithText(FyButton, '重试'));
    await _flush(tester, 5);
    expect(h.launches, hasLength(2));
    h.proc.emit({'event': 'ready', 'model': 'recovered'});
    await _flush(tester);
    expect(find.text('就绪'), findsOneWidget);
    expect(find.text('recovered'), findsOneWidget);
    expect(find.text('缺少模型文件：models/model.gguf，请按插件说明自行准备'), findsNothing);
  });

  testWidgets('启动阶段可停止服务，停止后可重新启动', (tester) async {
    final h = await _createHarness();
    await tester.pumpWidget(_wrap(h.service));
    await _flush(tester);
    expect(find.text('正在启动对话服务…'), findsOneWidget);

    await tester.tap(find.widgetWithText(FyButton, '停止服务'));
    await _flush(tester, 5);
    expect(find.text('对话服务已停止'), findsOneWidget);
    expect(h.proc.stdinCloseCalled, isTrue);

    await tester.tap(find.widgetWithText(FyButton, '启动服务'));
    await _flush(tester, 5);
    expect(h.launches, hasLength(2));
    expect(find.text('正在启动对话服务…'), findsOneWidget);
    h.proc.emit({'event': 'ready'});
    await _flush(tester);
    expect(find.text('就绪'), findsOneWidget);
  });

  testWidgets('人设可编辑保存并作为 system 消息发送，恢复默认可用', (tester) async {
    final h = await _createHarness();
    await _bootReady(tester, h);

    await tester.tap(find.widgetWithText(FyButton, '人设'));
    await _flush(tester);
    expect(find.text('人设 / 系统提示词'), findsOneWidget);
    expect(find.widgetWithText(FyButton, '保存人设'), findsOneWidget);

    // 打开编辑器后第一个 TextField 是人设输入框。
    await tester.enterText(find.byType(TextField).first, '只回答一个字');
    await tester.pump();
    await tester.tap(find.widgetWithText(FyButton, '保存人设'));
    await _flush(tester);
    expect(h.service.systemPrompt, '只回答一个字');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('chat.systemPrompt'), '只回答一个字');

    // 第二个 TextField 是对话输入框。
    await tester.enterText(find.byType(TextField).last, '问一个问题');
    await tester.pump();
    await tester.tap(find.widgetWithText(FyButton, '发送'));
    await _flush(tester);
    final chat = h.proc.written.single;
    final msgs = (chat['messages']! as List).cast<Map<String, Object?>>();
    expect(msgs.first, {'role': 'system', 'content': '只回答一个字'});
    expect(msgs.last, {'role': 'user', 'content': '问一个问题'});
    h.proc.emit({'event': 'chat_done', 'id': chat['id'] as String});
    await _flush(tester);

    await tester.tap(find.widgetWithText(FyButton, '恢复默认'));
    await _flush(tester);
    expect(h.service.systemPrompt, defaultChatSystemPrompt);
  });

  testWidgets('清空对话回到空状态；禁用插件后显示安装/启用引导', (tester) async {
    final h = await _createHarness();
    await _bootReady(tester, h);

    await tester.enterText(find.byType(TextField), '你好');
    await tester.pump();
    await tester.tap(find.widgetWithText(FyButton, '发送'));
    await _flush(tester);
    final chat = h.proc.written.single;
    h.proc.emit({'event': 'delta', 'id': chat['id'], 'text': '你好呀'});
    h.proc.emit({'event': 'chat_done', 'id': chat['id'] as String});
    await _flush(tester);
    expect(find.text('你好呀'), findsOneWidget);

    await tester.tap(find.widgetWithText(FyButton, '清空'));
    await _flush(tester);
    expect(find.text('你好呀'), findsNothing);
    expect(find.textContaining('聊聊吧'), findsOneWidget);

    await h.plugins.setEnabled('demo_chat', false);
    await _flush(tester, 6);
    expect(find.text('还没有可用的聊天插件'), findsOneWidget);
    expect(find.textContaining('模型与运行时由插件自行管理，宿主不下载模型'), findsOneWidget);
  });
}
