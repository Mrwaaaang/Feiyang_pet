import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:feiyang_pet/fy/fy_theme.dart';
import 'package:feiyang_pet/panel/chat_tab.dart';
import 'package:feiyang_pet/panel/panel_view.dart';
import 'package:feiyang_pet/plugins/chat_service.dart';
import 'package:feiyang_pet/plugins/plugin_registry.dart';
import 'package:feiyang_pet/providers/config_provider.dart';
import 'package:feiyang_pet/providers/focus_provider.dart';
import 'package:feiyang_pet/providers/schedule_provider.dart';

import 'support/fake_chat_process.dart';

Future<void> _pumpTurns(WidgetTester tester, [int turns = 8]) async {
  for (var i = 0; i < turns; i++) {
    await tester.pump(const Duration(milliseconds: 5));
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('对话 Tab 由 chat 插件动态贡献：未装隐藏、装上显示、打开才启动、停用后隐藏并停止', (tester) async {
    tester.view.physicalSize = const Size(1040, 740);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final root = Directory.systemTemp.createTempSync('feiyang_panel_chat_tab_');
    addTearDown(() {
      if (root.existsSync()) root.deleteSync(recursive: true);
    });
    createChatPluginDir(root, id: 'demo_chat');

    final plugins = PluginService();
    final config = ConfigProvider();
    final focus = FocusProvider();
    final schedule = ScheduleProvider();
    final launches = <ChatLaunchSpec>[];
    final processes = <FakeChatProcess>[];
    final chat = ChatService(
      plugins: plugins,
      launcher: (spec) async {
        launches.add(spec);
        final proc = FakeChatProcess();
        processes.add(proc);
        return proc;
      },
      shutdownGrace: const Duration(milliseconds: 100),
    );
    addTearDown(() {
      chat.dispose();
      plugins.dispose();
      config.dispose();
      focus.dispose();
      schedule.dispose();
    });
    await chat.load();

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<ConfigProvider>.value(value: config),
          ChangeNotifierProvider<FocusProvider>.value(value: focus),
          ChangeNotifierProvider<ScheduleProvider>.value(value: schedule),
          ChangeNotifierProvider<PluginService>.value(value: plugins),
          ChangeNotifierProvider<ChatService>.value(value: chat),
        ],
        child: MaterialApp(
          theme: FyTheme.dark(),
          home: PanelView(
            autostart: false,
            onToggleAutostart: (_) {},
            onClose: () {},
          ),
        ),
      ),
    );
    await tester.pump();

    // 没有 chat 插件：内置侧栏保持 6 项，没有「对话」，也不会拉起任何进程。
    expect(find.text('对话'), findsNothing);
    expect(find.text('课表'), findsWidgets);
    expect(find.text('工具箱'), findsOneWidget);
    expect(find.text('专注'), findsOneWidget);
    expect(find.text('设置'), findsOneWidget);
    expect(find.text('互动说明'), findsOneWidget);
    expect(find.text('关于'), findsOneWidget);
    expect(launches, isEmpty);

    // 扫描到已启用的 chat 插件后，宿主动态多出「对话」Tab，但仍不自动启动进程。
    await plugins.rescan(roots: [root]);
    await tester.pump();
    await tester.pump();
    expect(find.text('对话'), findsOneWidget);
    expect(launches, isEmpty);

    // 用户第一次点开「对话」Tab 才懒启动聊天插件进程。
    await tester.tap(find.text('对话'));
    await _pumpTurns(tester);
    expect(find.byType(ChatTab), findsOneWidget);
    expect(find.textContaining('内容由 AI 生成'), findsOneWidget);
    expect(launches, hasLength(1));
    expect(processes, hasLength(1));
    processes.last.emit({'event': 'ready', 'model': 'demo-model'});
    await _pumpTurns(tester);
    expect(chat.status, ChatServiceStatus.ready);

    // 停用插件：对话 Tab 隐藏并回到内置课表；聊天服务停机转为 noPlugin。
    await plugins.setEnabled('demo_chat', false);
    for (var i = 0; i < 40 && chat.status != ChatServiceStatus.noPlugin; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(chat.status, ChatServiceStatus.noPlugin);
    expect(processes.last.stdinCloseCalled, isTrue);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(find.text('对话'), findsNothing);
    expect(find.byType(ChatTab), findsNothing);
    expect(find.text('课表'), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
