import 'package:feiyang_pet/fy/fy.dart';
import 'package:feiyang_pet/plugins/plugin_registry.dart';
import 'package:feiyang_pet/providers/config_provider.dart';
import 'package:feiyang_pet/providers/focus_provider.dart';
import 'package:feiyang_pet/providers/schedule_provider.dart';
import 'package:feiyang_pet/toolbox/toolbox_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('图吧工具直接出现在工具分类页并可打开详情', (tester) async {
    tester.view.physicalSize = const Size(1100, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final config = ConfigProvider();
    final focus = FocusProvider();
    final schedule = ScheduleProvider();
    final plugins = PluginService();
    await config.load();
    await focus.load();
    await schedule.load();
    addTearDown(() {
      config.dispose();
      focus.dispose();
      schedule.dispose();
      plugins.dispose();
    });

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<ConfigProvider>.value(value: config),
          ChangeNotifierProvider<FocusProvider>.value(value: focus),
          ChangeNotifierProvider<ScheduleProvider>.value(value: schedule),
          ChangeNotifierProvider<PluginService>.value(value: plugins),
        ],
        child: MaterialApp(
          theme: FyTheme.dark(),
          home: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: Scaffold(
              body: SingleChildScrollView(
                child: ToolboxPanel(
                  focus: focus,
                  config: config,
                  schedule: schedule,
                  onReturnToPet: () {},
                  onShowSchedule: () {},
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('图吧专区'), findsNothing);
    final cpuCategory = find.text('处理器工具');
    expect(cpuCategory, findsOneWidget);
    await tester.ensureVisible(cpuCategory);
    await tester.pump();
    await tester.tap(cpuCategory);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('CPU-Z'), findsOneWidget);
    expect(find.text('图吧收录'), findsWidgets);
    await tester.tap(find.text('CPU-Z'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('CPUID 出品的轻量硬件信息工具'), findsOneWidget);
    expect(find.text('访问官网'), findsOneWidget);
  });
}
