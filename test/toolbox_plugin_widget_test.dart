import 'dart:convert';
import 'dart:io';

import 'package:feiyang_pet/fy/fy.dart';
import 'package:feiyang_pet/plugins/plugin_registry.dart';
import 'package:feiyang_pet/providers/config_provider.dart';
import 'package:feiyang_pet/providers/focus_provider.dart';
import 'package:feiyang_pet/providers/schedule_provider.dart';
import 'package:feiyang_pet/toolbox/drop_hub_service.dart';
import 'package:feiyang_pet/toolbox/toolbox_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, Object?> _toolboxManifest({
  String id = 'tubatu_toolbox',
  String name = '图吧工具箱目录',
}) => <String, Object?>{
  'protocolVersion': 1,
  'id': id,
  'name': name,
  'version': '1.0.0',
  'description': '仅包含工具目录与来源链接',
  'capabilities': ['toolbox'],
  'toolbox': {'catalog': 'toolbox.json'},
};

Map<String, Object?> _toolboxCatalog() => <String, Object?>{
  'schemaVersion': 1,
  'sourceLabel': '图吧收录',
  'categories': [
    {'id': 'cpu', 'title': '处理器工具', 'description': '图吧收录：频率、温度、跑分与稳定性工具'},
  ],
  'tools': [
    {
      'id': 'cpuz',
      'name': 'CPU-Z',
      'category': 'cpu',
      'summary': '处理器、主板、内存与显卡参数速查',
      'detail':
          'CPUID 出品的轻量硬件信息工具，可查看 CPU 型号、频率、缓存、主板、内存 SPD 与简单跑分。图吧工具箱 2026.08 收录。',
      'risk': '写入设置前请先备份。',
      'url': 'https://www.cpuid.com/softwares/cpu-z.html',
      'vendor': 'CPUID',
      'tags': ['处理器', '频率', 'SPD'],
    },
  ],
};

void _writePlugin(
  Directory root, {
  String dirName = 'tubatu_toolbox',
  String id = 'tubatu_toolbox',
  String name = '图吧工具箱目录',
  String? catalogText,
}) {
  final dir = Directory('${root.path}${Platform.pathSeparator}$dirName')
    ..createSync(recursive: true);
  File(
    '${dir.path}${Platform.pathSeparator}plugin.json',
  ).writeAsStringSync(jsonEncode(_toolboxManifest(id: id, name: name)));
  if (catalogText != null) {
    File(
      '${dir.path}${Platform.pathSeparator}toolbox.json',
    ).writeAsStringSync(catalogText);
  }
}

Future<
  ({
    ConfigProvider config,
    FocusProvider focus,
    ScheduleProvider schedule,
    PluginService plugins,
  })
>
_pumpToolbox(WidgetTester tester, Directory root) async {
  tester.view.physicalSize = const Size(1100, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final config = ConfigProvider();
  final focus = FocusProvider();
  final schedule = ScheduleProvider();
  final plugins = PluginService();
  final hub = DropHubService();
  await config.load();
  await focus.load();
  await schedule.load();
  await plugins.rescan(roots: [root]);
  addTearDown(() {
    config.dispose();
    focus.dispose();
    schedule.dispose();
    plugins.dispose();
    hub.dispose();
  });

  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<ConfigProvider>.value(value: config),
        ChangeNotifierProvider<FocusProvider>.value(value: focus),
        ChangeNotifierProvider<ScheduleProvider>.value(value: schedule),
        ChangeNotifierProvider<DropHubService>.value(value: hub),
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
  return (config: config, focus: focus, schedule: schedule, plugins: plugins);
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  late Directory tempRoot;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tempRoot = await Directory.systemTemp.createTemp('feiyang_toolbox_ui_');
  });

  tearDown(() async {
    if (tempRoot.existsSync()) await tempRoot.delete(recursive: true);
  });

  testWidgets('插件目录条目渲染在工具分类中并显示来源徽标与详情', (tester) async {
    _writePlugin(tempRoot, catalogText: jsonEncode(_toolboxCatalog()));
    await _pumpToolbox(tester, tempRoot);

    // 内置分类保持不变,插件分类与内置并列。
    expect(find.text('装机与启动盘'), findsOneWidget);
    final cpuCategory = find.text('处理器工具');
    expect(cpuCategory, findsOneWidget);
    await tester.ensureVisible(cpuCategory);
    await tester.pump();
    await tester.tap(cpuCategory);
    await _settle(tester);

    expect(find.text('CPU-Z'), findsOneWidget);
    expect(find.textContaining('图吧收录'), findsWidgets);
    // risk 非空:行上标注「注意」。
    expect(find.textContaining('注意'), findsOneWidget);

    await tester.tap(find.text('CPU-Z'));
    await _settle(tester);
    expect(find.textContaining('CPUID 出品的轻量硬件信息工具'), findsOneWidget);
    expect(find.text('访问官网'), findsOneWidget);
    expect(find.text('复制官网'), findsOneWidget);
    expect(find.textContaining('风险提示'), findsOneWidget);
    expect(find.text('来源插件：图吧工具箱目录'), findsOneWidget);
    expect(find.text('CPUID'), findsOneWidget);
    expect(find.text('www.cpuid.com'), findsOneWidget);
  });

  testWidgets('停用、重新启用与移除插件后目录条目即时隐藏和恢复', (tester) async {
    _writePlugin(tempRoot, catalogText: jsonEncode(_toolboxCatalog()));
    final providers = await _pumpToolbox(tester, tempRoot);
    expect(find.text('处理器工具'), findsOneWidget);

    await providers.plugins.setEnabled('tubatu_toolbox', false);
    await _settle(tester);
    expect(find.text('处理器工具'), findsNothing);
    expect(find.text('CPU-Z'), findsNothing);
    expect(find.text('装机与启动盘'), findsOneWidget);

    await providers.plugins.setEnabled('tubatu_toolbox', true);
    await _settle(tester);
    expect(find.text('处理器工具'), findsOneWidget);

    // 进入分类看到条目,然后重新扫描删除插件目录,界面回到只剩内置目录。
    final cpuCategory = find.text('处理器工具');
    await tester.ensureVisible(cpuCategory);
    await tester.pump();
    await tester.tap(cpuCategory);
    await _settle(tester);
    expect(find.text('CPU-Z'), findsOneWidget);

    Directory(
      '${tempRoot.path}${Platform.pathSeparator}tubatu_toolbox',
    ).deleteSync(recursive: true);
    await providers.plugins.rescan(roots: [tempRoot]);
    await _settle(tester);
    expect(find.text('CPU-Z'), findsNothing);
    expect(find.text('处理器工具'), findsNothing);
    expect(find.text('装机与启动盘'), findsOneWidget);
  });

  testWidgets('无效目录优雅降级:内置工具仍可用,插件管理页给出原因', (tester) async {
    _writePlugin(tempRoot, catalogText: '{not valid json');
    await _pumpToolbox(tester, tempRoot);

    expect(find.text('装机与启动盘'), findsOneWidget);
    expect(find.text('处理器工具'), findsNothing);
    expect(find.text('CPU-Z'), findsNothing);

    final pluginRow = find.text('插件管理');
    await tester.ensureVisible(pluginRow);
    await tester.pump();
    await tester.tap(pluginRow);
    await _settle(tester);

    expect(find.text('图吧工具箱目录'), findsOneWidget);
    expect(find.text('工具箱目录'), findsOneWidget);
    expect(find.textContaining('工具箱目录不可用'), findsOneWidget);
    expect(find.textContaining('JSON'), findsOneWidget);
  });
}
