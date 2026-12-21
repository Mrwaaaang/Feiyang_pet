import 'dart:convert';
import 'dart:io';

import 'package:feiyang_pet/fy/fy.dart';
import 'package:feiyang_pet/plugins/plugin_registry.dart';
import 'package:feiyang_pet/plugins/plugin_spec.dart';
import 'package:feiyang_pet/providers/config_provider.dart';
import 'package:feiyang_pet/providers/focus_provider.dart';
import 'package:feiyang_pet/providers/schedule_provider.dart';
import 'package:feiyang_pet/toolbox/drop_hub_service.dart';
import 'package:feiyang_pet/toolbox/toolbox_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 只记录 runTarget 的假插件服务：不真正启动进程，用来验证界面入口的参数。
class _RecordingPluginService extends PluginService {
  _RecordingPluginService(this._fakePlugins);

  final List<FeiyangPlugin> _fakePlugins;
  final List<PluginActionTarget> recorded = <PluginActionTarget>[];
  final Map<String, PluginRunState> _states = <String, PluginRunState>{};
  bool _enabled = true;

  @override
  bool get scanned => true;

  @override
  List<FeiyangPlugin> get plugins => _fakePlugins;

  @override
  String? get userPluginsRootPath => null;

  @override
  bool isEnabled(String pluginId) => _enabled;

  @override
  Future<void> setEnabled(String pluginId, bool enabled) async {
    _enabled = enabled;
    notifyListeners();
  }

  @override
  Future<void> rescan({List<Directory>? roots}) async {}

  @override
  PluginRunState runStateOf(String pluginId) =>
      _states.putIfAbsent(pluginId, PluginRunState.new);

  @override
  Future<void> runTarget(PluginActionTarget target) async {
    recorded.add(target);
  }

  @override
  Future<bool> openPluginsDirInExplorer() async => true;
}

void main() {
  late Directory root;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    root = Directory.systemTemp.createTempSync('feiyang_no_input_test_');
  });

  tearDown(() {
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  testWidgets('插件卡片：无输入命令直接以 inputs=[] 运行，不弹文件选择器；有输入动作仍走选择器', (tester) async {
    final platformKey = currentPlatformKey();
    final dir = Directory('${root.path}${Platform.pathSeparator}cmd_demo')
      ..createSync(recursive: true);
    File('${dir.path}${Platform.pathSeparator}plugin.json').writeAsStringSync(
      jsonEncode({
        'protocolVersion': 1,
        'id': 'cmd_demo',
        'name': '命令演示',
        'version': '1.0.0',
        'platforms': {
          platformKey: {'entry': 'bin/tool.exe', 'entryArgs': []},
        },
        'actions': [
          {'id': 'run_cleanup', 'title': '清理缓存'},
          {'id': 'show_logs', 'title': '打开日志', 'accepts': []},
          {
            'id': 'clean_pdf',
            'title': '清理 PDF',
            'accepts': ['*.pdf'],
          },
        ],
      }),
    );
    final entry = File(joinPluginPath(dir.path, 'bin/tool.exe'));
    entry.parent.createSync(recursive: true);
    entry.writeAsBytesSync([0x4d, 0x5a]);
    final plugin = FeiyangPlugin.load(dir, platformKey);
    expect(plugin.status, PluginStatus.ok);
    expect(plugin.manifest!.actions[0].accepts, isEmpty);
    expect(plugin.manifest!.actions[1].accepts, isEmpty);

    final plugins = _RecordingPluginService([plugin]);
    final hub = DropHubService();
    addTearDown(() {
      plugins.dispose();
      hub.dispose();
    });

    const channel = MethodChannel('feiyang_pet/drop_hub');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    var pickCalls = 0;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'pickFiles') {
        pickCalls++;
        return <Object?>[];
      }
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    final focus = FocusProvider();
    final config = ConfigProvider();
    final schedule = ScheduleProvider();
    addTearDown(() {
      focus.dispose();
      config.dispose();
      schedule.dispose();
    });

    tester.view.physicalSize = const Size(1100, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<PluginService>.value(value: plugins),
          ChangeNotifierProvider<DropHubService>.value(value: hub),
        ],
        child: MaterialApp(
          theme: FyTheme.dark(),
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(1100, 900),
              disableAnimations: true,
            ),
            child: Scaffold(
              body: SingleChildScrollView(
                child: ToolboxPanel(
                  focus: focus,
                  config: config,
                  schedule: schedule,
                  onReturnToPet: () {},
                  onShowSchedule: () {},
                  openPluginsOnStart: true,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('命令演示'), findsOneWidget);
    expect(find.text('清理缓存'), findsOneWidget);
    expect(find.text('打开日志'), findsOneWidget);

    // 省略 accepts 的命令按钮：不调用 pickFiles，直接 inputs=[]。
    await tester.tap(find.text('清理缓存'));
    await tester.pump();
    expect(pickCalls, 0);
    expect(plugins.recorded, hasLength(1));
    expect(plugins.recorded.last.action.id, 'run_cleanup');
    expect(plugins.recorded.last.inputs, isEmpty);

    // accepts 为空数组的命令按钮同样不弹选择器。
    await tester.tap(find.text('打开日志'));
    await tester.pump();
    expect(pickCalls, 0);
    expect(plugins.recorded, hasLength(2));
    expect(plugins.recorded.last.action.id, 'show_logs');
    expect(plugins.recorded.last.inputs, isEmpty);

    // 有输入规则的动作保持原行为：先弹文件选择器；用户取消（返回空）则不运行。
    await tester.tap(find.text('清理 PDF'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(pickCalls, 1);
    expect(plugins.recorded, hasLength(2));
  });
}
