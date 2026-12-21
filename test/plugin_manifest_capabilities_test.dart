import 'dart:convert';
import 'dart:io';

import 'package:feiyang_pet/plugins/plugin_registry.dart';
import 'package:feiyang_pet/plugins/plugin_spec.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _platformKey = 'windows-x64';

Directory _createPluginDir(
  Directory parent,
  String name,
  Map<String, Object?> manifest, {
  bool writeEntryFile = true,
}) {
  final dir = Directory('${parent.path}${Platform.pathSeparator}$name')
    ..createSync(recursive: true);
  File(
    '${dir.path}${Platform.pathSeparator}plugin.json',
  ).writeAsStringSync(const JsonEncoder().convert(manifest));
  if (writeEntryFile) {
    final platforms = manifest['platforms'];
    if (platforms is Map && platforms[_platformKey] is Map) {
      final entry = (platforms[_platformKey] as Map)['entry'] as String?;
      if (entry != null && isSafePluginRelativePath(entry)) {
        final file = File(joinPluginPath(dir.path, entry));
        file.parent.createSync(recursive: true);
        file.writeAsBytesSync([0x4d, 0x5a]);
      }
    }
  }
  return dir;
}

Map<String, Object?> _manifest({
  String id = 'demo_plugin',
  Object? platforms,
  List<Object?>? actions,
  Object? capabilities,
}) {
  return {
    'protocolVersion': 1,
    'id': id,
    'name': '演示插件',
    'version': '1.0.0',
    'description': '用于测试',
    if (capabilities != null) 'capabilities': capabilities,
    'platforms':
        platforms ??
        {
          'windows-x64': {'entry': 'bin/tool.exe'},
        },
    'actions':
        actions ??
        [
          {
            'id': 'do_thing',
            'title': '做一件事',
            'accepts': ['*.pdf', 'directory'],
          },
        ],
  };
}

void main() {
  late Directory tempRoot;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tempRoot = await Directory.systemTemp.createTemp('feiyang_manifest_caps_');
  });

  tearDown(() async {
    if (tempRoot.existsSync()) await tempRoot.delete(recursive: true);
  });

  group('capabilities 解析', () {
    test('解析已知与未知能力，未知值静默保留且不影响动作加载', () {
      final dir = _createPluginDir(
        tempRoot,
        'chat_plugin',
        _manifest(
          id: 'chat_plugin',
          capabilities: ['chat', 'future_thing', 'skin'],
        ),
      );
      final plugin = FeiyangPlugin.load(dir, _platformKey);

      expect(plugin.status, PluginStatus.ok);
      expect(plugin.manifest!.capabilities, {'chat', 'future_thing', 'skin'});
      expect(plugin.manifest!.hasCapability('chat'), isTrue);
      expect(plugin.manifest!.hasCapability('events'), isFalse);
      expect(plugin.manifest!.hasCapability('future_thing'), isTrue);
      expect(plugin.manifest!.hasProcessCapability, isTrue);
      expect(plugin.manifest!.isContentOnly, isFalse);
      expect(plugin.isLoadable, isTrue);
    });

    test('缺省 capabilities 为空，保持旧版纯动作插件行为', () {
      final dir = _createPluginDir(tempRoot, 'legacy', _manifest(id: 'legacy'));
      final plugin = FeiyangPlugin.load(dir, _platformKey);
      expect(plugin.status, PluginStatus.ok);
      expect(plugin.manifest!.capabilities, isEmpty);
      expect(plugin.manifest!.hasCapability('chat'), isFalse);
      expect(plugin.isLoadable, isTrue);
    });

    test('capabilities 非数组或元素非字符串为清单无效', () {
      final notList = _createPluginDir(
        tempRoot,
        'caps_str',
        _manifest(id: 'caps_str', capabilities: 'chat'),
      );
      final p1 = FeiyangPlugin.load(notList, _platformKey);
      expect(p1.status, PluginStatus.badManifest);
      expect(p1.statusReason, contains('capabilities'));

      final badElement = _createPluginDir(
        tempRoot,
        'caps_elem',
        _manifest(id: 'caps_elem', capabilities: ['chat', 42]),
      );
      final p2 = FeiyangPlugin.load(badElement, _platformKey);
      expect(p2.status, PluginStatus.badManifest);
      expect(p2.statusReason, contains('capabilities'));

      final nullElement = _createPluginDir(
        tempRoot,
        'caps_null',
        _manifest(id: 'caps_null', capabilities: [null]),
      );
      expect(
        FeiyangPlugin.load(nullElement, _platformKey).status,
        PluginStatus.badManifest,
      );
    });
  });

  group('platforms 必填规则', () {
    test('声明进程能力 chat/events 时必须提供 platforms', () {
      for (final cap in ['chat', 'events']) {
        final manifest = _manifest(
          id: '${cap}_no_platforms',
          capabilities: [cap],
          actions: const [],
        )..remove('platforms');
        final dir = _createPluginDir(
          tempRoot,
          '${cap}_no_platforms',
          manifest,
          writeEntryFile: false,
        );
        final plugin = FeiyangPlugin.load(dir, _platformKey);
        expect(plugin.status, PluginStatus.badManifest, reason: cap);
        expect(plugin.statusReason, contains('platforms'), reason: cap);
      }
    });

    test('actions 非空时省略 platforms 仍为清单无效', () {
      final manifest = _manifest(id: 'actions_missing_platforms')
        ..remove('platforms');
      final dir = _createPluginDir(
        tempRoot,
        'actions_missing_platforms',
        manifest,
        writeEntryFile: false,
      );
      final plugin = FeiyangPlugin.load(dir, _platformKey);
      expect(plugin.status, PluginStatus.badManifest);
      expect(plugin.statusReason, contains('platforms'));
    });

    test('platforms 非对象为清单无效', () {
      final dir = _createPluginDir(
        tempRoot,
        'bad_platforms',
        _manifest(id: 'bad_platforms', platforms: ['windows-x64']),
        writeEntryFile: false,
      );
      final plugin = FeiyangPlugin.load(dir, _platformKey);
      expect(plugin.status, PluginStatus.badManifest);
      expect(plugin.statusReason, contains('platforms'));
    });

    test('仅 skin 且无 actions 的纯内容插件可省略 platforms 与入口，仍可用', () {
      final manifest =
          _manifest(id: 'skin_pack', capabilities: ['skin'], actions: const [])
            ..remove('platforms')
            ..remove('actions');
      final dir = _createPluginDir(
        tempRoot,
        'skin_pack',
        manifest,
        writeEntryFile: false,
      );
      final plugin = FeiyangPlugin.load(dir, _platformKey);

      expect(plugin.status, PluginStatus.ok);
      expect(plugin.isLoadable, isTrue);
      expect(plugin.platformEntry, isNull);
      expect(plugin.manifest!.hasCapability('skin'), isTrue);
      expect(plugin.manifest!.isContentOnly, isTrue);
      expect(plugin.statusReason, isNull);
    });

    test('skin 与 actions 组合、或与 chat 组合时仍要求 platforms', () {
      final skinWithActions = _manifest(
        id: 'skin_actions',
        capabilities: ['skin'],
      )..remove('platforms');
      final dir1 = _createPluginDir(
        tempRoot,
        'skin_actions',
        skinWithActions,
        writeEntryFile: false,
      );
      expect(
        FeiyangPlugin.load(dir1, _platformKey).status,
        PluginStatus.badManifest,
      );

      final chatWithSkin = _manifest(
        id: 'chat_skin',
        capabilities: ['chat', 'skin'],
        actions: const [],
      )..remove('platforms');
      final dir2 = _createPluginDir(
        tempRoot,
        'chat_skin',
        chatWithSkin,
        writeEntryFile: false,
      );
      final p2 = FeiyangPlugin.load(dir2, _platformKey);
      expect(p2.status, PluginStatus.badManifest);
      expect(p2.statusReason, contains('platforms'));
    });

    test('皮肤包声明了类平台但缺少当前平台入口时仍作为内容可用', () {
      final dir = _createPluginDir(
        tempRoot,
        'skin_other',
        _manifest(
          id: 'skin_other',
          capabilities: ['skin'],
          actions: const [],
          platforms: {
            'linux-x64': {'entry': 'bin/not-needed'},
          },
        ),
        writeEntryFile: false,
      );
      final plugin = FeiyangPlugin.load(dir, _platformKey);
      expect(plugin.status, PluginStatus.ok);
      expect(plugin.platformEntry, isNull);
      expect(plugin.isLoadable, isTrue);
    });
  });

  group('无输入动作', () {
    test('accepts 省略或为空数组解析为空列表', () {
      final dir = _createPluginDir(
        tempRoot,
        'cmd_plugin',
        _manifest(
          id: 'cmd_plugin',
          actions: [
            {'id': 'run_cleanup', 'title': '清理缓存'},
            {'id': 'show_logs', 'title': '打开日志', 'accepts': []},
          ],
        ),
      );
      final plugin = FeiyangPlugin.load(dir, _platformKey);
      expect(plugin.status, PluginStatus.ok);
      expect(plugin.manifest!.actions, hasLength(2));
      expect(plugin.manifest!.actions[0].accepts, isEmpty);
      expect(plugin.manifest!.actions[1].accepts, isEmpty);
    });

    test('无输入命令不出现在 Drop Hub 的路径匹配目标里', () async {
      _createPluginDir(
        tempRoot,
        'cmd_plugin',
        _manifest(
          id: 'cmd_plugin',
          actions: [
            {'id': 'run_cleanup', 'title': '清理缓存'},
            {
              'id': 'clean_pdf',
              'title': '清理 PDF',
              'accepts': ['*.pdf'],
            },
          ],
        ),
      );
      final service = PluginService();
      await service.rescan(roots: [tempRoot]);
      final pdfPath = '${tempRoot.path}${Platform.pathSeparator}scan.pdf';
      File(pdfPath).writeAsBytesSync([0x25, 0x50]);

      final targets = service.targetsForPaths([pdfPath]);
      expect(targets.map((t) => t.action.id), ['clean_pdf']);
    });
  });

  group('PluginService 扫描', () {
    test('纯内容皮肤包以 ok/loadable 进入插件列表（无入口）', () async {
      final manifest = _manifest(
        id: 'skin_pack',
        capabilities: ['skin'],
        actions: const [],
      )..remove('platforms');
      _createPluginDir(tempRoot, 'skin_pack', manifest, writeEntryFile: false);
      final service = PluginService();
      await service.rescan(roots: [tempRoot]);

      final skin = service.plugins.single;
      expect(skin.id, 'skin_pack');
      expect(skin.status, PluginStatus.ok);
      expect(skin.isLoadable, isTrue);
      expect(skin.platformEntry, isNull);
      expect(skin.manifest!.hasCapability('skin'), isTrue);
      service.dispose();
    });
  });
}
