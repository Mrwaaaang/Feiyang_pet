import 'dart:io';

import 'package:feiyang_pet/fy/fy.dart';
import 'package:feiyang_pet/panel/about_tab.dart';
import 'package:feiyang_pet/providers/config_provider.dart';
import 'package:feiyang_pet/providers/focus_provider.dart';
import 'package:feiyang_pet/providers/schedule_provider.dart';
import 'package:feiyang_pet/toolbox/toolbox_panel.dart';
import 'package:feiyang_pet/update/update_center.dart';
import 'package:feiyang_pet/update/update_models.dart';
import 'package:feiyang_pet/update/update_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'update_test_support.dart';

class FakeUpdateService extends UpdateService {
  FakeUpdateService({required super.supportDir, required super.installDir})
    : super(currentVersion: '0.3.0', currentBuild: 3);

  AppUpdateManifest? updateManifest;
  DlcCatalog? cachedCatalog;
  List<InstalledDlcPack> installedPacks = [];
  String? launchedToolId;

  @override
  Future<AppUpdateManifest?> checkAppUpdate(Uri base) async => updateManifest;

  @override
  Future<DlcCatalog?> loadCachedDlcCatalog() async => cachedCatalog;

  @override
  Future<List<InstalledDlcPack>> loadInstalledDlcPacks() async =>
      List.of(installedPacks);

  @override
  Future<StagedUpdate?> loadPendingUpdate() async => null;

  @override
  Future<void> launchDlcTool(
    InstalledDlcPack installed,
    DlcToolRef tool,
  ) async {
    launchedToolId = tool.toolId;
  }
}

Widget _wrap(
  Widget child, {
  required ConfigProvider config,
  UpdateCenter? updates,
}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<ConfigProvider>.value(value: config),
      ChangeNotifierProvider<FocusProvider>(create: (_) => FocusProvider()),
      ChangeNotifierProvider<ScheduleProvider>(
        create: (_) => ScheduleProvider(),
      ),
      ChangeNotifierProvider<UpdateCenter>.value(value: updates!),
    ],
    child: MaterialApp(
      theme: FyTheme.dark(),
      home: MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: Scaffold(body: SingleChildScrollView(child: child)),
      ),
    ),
  );
}

DlcPack _packJson(String id, String name, String category, String toolId) {
  return DlcPack.fromJson({
    'id': id,
    'name': name,
    'version': '2026.08',
    'category': category,
    'description': '$name 用于测试界面的长说明文字，应该在窄屏下自动换行而不会溢出。',
    'size': 33554432,
    'sha256': 'a' * 64,
    'url': '/files/dlc/$id-2026.08.zip',
    'tools': [
      {
        'toolId': toolId,
        'name': toolId,
        'executable': '处理器工具/CPUZ/cpuz_x64.exe',
      },
    ],
  });
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('关于页软件更新区在窄面板内不溢出，并可检查到新版本', (tester) async {
    tester.view.physicalSize = const Size(820, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final root = makeTestDir('update_ui_about');
    addTearDown(() {
      if (root.existsSync()) root.deleteSync(recursive: true);
    });

    final config = ConfigProvider();
    await config.load();
    final service =
        FakeUpdateService(
            supportDir: Directory('${root.path}/support'),
            installDir: Directory('${root.path}/install'),
          )
          ..updateManifest = AppUpdateManifest(
            version: '0.4.0',
            build: 4,
            minSupportedBuild: 1,
            publishedAt: '2026-12-20T16:00:00+08:00',
            notes: ['新增在线图吧工具资源包，并修复工具箱分类列表的若干界面问题。', '更新助手会在重启时自动备份并替换应用文件。'],
            package: const ArtifactRef(
              url: '/files/updates/feiyang_pet-0.4.0-windows-x64-hotupdate.zip',
              sha256:
                  '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef',
              size: 12 * 1024 * 1024,
            ),
          );
    final center = UpdateCenter(config: config, service: service);
    await center.initialize();
    addTearDown(() {
      center.dispose();
      config.dispose();
    });

    await tester.pumpWidget(
      _wrap(
        AboutTab(config: config),
        config: config,
        updates: center,
      ),
    );
    await tester.pump();
    await tester.ensureVisible(find.text('软件更新'));
    await tester.pump();
    expect(find.textContaining('当前版本 v0.3.0（build 3）'), findsOneWidget);
    expect(config.updateServerUrl, 'https://feiyangup.misakamikoto.com.cn');
    expect(find.textContaining(config.updateServerUrl), findsOneWidget);
    final checkButton = find.text('保存并检查更新');
    await tester.ensureVisible(checkButton);
    await tester.pump();
    await tester.tap(checkButton);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('发现新版本 v0.4.0（build 4，12.0 MB）。'), findsOneWidget);
    expect(find.text('下载更新'), findsOneWidget);
    expect(find.textContaining('新增在线图吧工具资源包'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('资源包直接显示在查找工具页；已安装后可从 CPU-Z 详情启动', (tester) async {
    tester.view.physicalSize = const Size(820, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final root = makeTestDir('update_ui_dlc');
    addTearDown(() {
      if (root.existsSync()) root.deleteSync(recursive: true);
    });
    final install = Directory('${root.path}/install');
    final installedDir = Directory('${root.path}/support/dlc/tb-cpu');
    File('${installedDir.path}/处理器工具/CPUZ/cpuz_x64.exe')
      ..parent.createSync(recursive: true)
      ..writeAsBytesSync([1, 2, 3]);
    final pack = _packJson('tb-cpu', '处理器工具资源包', 'cpu', 'cpuz');
    final storage = _packJson('tb-storage', '硬盘工具资源包', 'storage', 'cpuz');
    final service =
        FakeUpdateService(
            supportDir: Directory('${root.path}/support'),
            installDir: install,
          )
          ..cachedCatalog = DlcCatalog(
            version: '2026.08',
            packs: [pack, storage],
          )
          ..installedPacks = [
            InstalledDlcPack(
              pack: pack,
              directory: installedDir,
              installedAt: DateTime.utc(2026, 12, 20),
            ),
          ];
    final config = ConfigProvider();
    final focus = FocusProvider();
    final schedule = ScheduleProvider();
    await config.load();
    await focus.load();
    await schedule.load();
    final center = UpdateCenter(config: config, service: service);
    await center.initialize();
    addTearDown(() {
      center.dispose();
      config.dispose();
      focus.dispose();
      schedule.dispose();
    });

    await tester.pumpWidget(
      _wrap(
        ToolboxPanel(
          focus: focus,
          config: config,
          schedule: schedule,
          onReturnToPet: () {},
          onShowSchedule: () {},
        ),
        config: config,
        updates: center,
      ),
    );
    await tester.pump();
    expect(find.text('图吧工具资源包'), findsOneWidget);
    expect(find.text('处理器工具资源包'), findsOneWidget);
    expect(find.text('硬盘工具资源包'), findsOneWidget);
    expect(find.text('已安装'), findsOneWidget);
    expect(tester.takeException(), isNull);

    final category = find.text('处理器工具');
    await tester.ensureVisible(category);
    await tester.pump();
    await tester.tap(category);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('CPU-Z'), findsOneWidget);
    expect(find.textContaining('可启动'), findsWidgets);
    await tester.tap(find.text('CPU-Z'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('启动本机工具'), findsOneWidget);
    await tester.tap(find.text('启动本机工具'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(service.launchedToolId, 'cpuz');
    expect(tester.takeException(), isNull);
    // 启动成功后的 Toast 有 2 秒停留和退出动画，等它结束以免留下 pending timer。
    await tester.pump(const Duration(seconds: 4));
    await tester.pump(const Duration(milliseconds: 400));
  });
}
