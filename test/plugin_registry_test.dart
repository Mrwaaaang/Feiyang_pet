import 'dart:convert';
import 'dart:io';

import 'package:feiyang_pet/plugins/plugin_registry.dart';
import 'package:feiyang_pet/plugins/plugin_spec.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 当前测试宿主的平台键(flush_test 跑在 Windows x64 上,即 windows-x64)。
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
      // 只为合法的相对路径写哑文件；非法路径(绝对/逃逸)由加载校验直接拒绝。
      if (entry != null && isSafePluginRelativePath(entry)) {
        final file = File(joinPluginPath(dir.path, entry));
        file.parent.createSync(recursive: true);
        file.writeAsBytesSync([0x4d, 0x5a]); // 'MZ' dummy payload
      }
    }
  }
  return dir;
}

Map<String, Object?> _manifest({
  String id = 'demo_plugin',
  int protocolVersion = 1,
  Object? platforms,
  List<Object?>? actions,
}) {
  return {
    'protocolVersion': protocolVersion,
    'id': id,
    'name': '演示插件',
    'version': '1.0.0',
    'description': '用于测试',
    'platforms':
        platforms ?? {'windows-x64': {'entry': 'bin/tool.exe'}},
    'actions': actions ??
        [
          {'id': 'do_thing', 'title': '做一件事', 'accepts': ['*.pdf', 'directory']},
        ],
  };
}

void main() {
  late Directory tempRoot;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tempRoot = await Directory.systemTemp.createTemp('feiyang_plugin_test_');
  });

  tearDown(() async {
    if (tempRoot.existsSync()) {
      await tempRoot.delete(recursive: true);
    }
  });

  group('FeiyangPlugin.load', () {
    test('loads a valid manifest with existing entry', () {
      final dir = _createPluginDir(tempRoot, 'demo_plugin', _manifest());
      final plugin = FeiyangPlugin.load(dir, _platformKey);

      expect(plugin.status, PluginStatus.ok);
      expect(plugin.isLoadable, isTrue);
      expect(plugin.id, 'demo_plugin');
      expect(plugin.displayName, '演示插件');
      expect(plugin.version, '1.0.0');
      expect(plugin.platformEntry!.entry, 'bin/tool.exe');
      expect(plugin.manifest!.actions, hasLength(1));
      expect(plugin.manifest!.actions.first.accepts, ['*.pdf', 'directory']);
    });

    test('missing plugin.json is a bad manifest', () {
      final dir = Directory('${tempRoot.path}${Platform.pathSeparator}empty')
        ..createSync(recursive: true);
      final plugin = FeiyangPlugin.load(dir, _platformKey);

      expect(plugin.status, PluginStatus.badManifest);
      expect(plugin.statusReason, contains('plugin.json'));
      expect(plugin.manifest, isNull);
    });

    test('corrupt JSON reports the parse failure reason', () {
      final dir = Directory('${tempRoot.path}${Platform.pathSeparator}broken')
        ..createSync(recursive: true);
      File(
        '${dir.path}${Platform.pathSeparator}plugin.json',
      ).writeAsStringSync('{not json');
      final plugin = FeiyangPlugin.load(dir, _platformKey);

      expect(plugin.status, PluginStatus.badManifest);
      expect(plugin.statusReason, contains('JSON'));
    });

    test('unsupported protocol version is rejected', () {
      final dir = _createPluginDir(
        tempRoot,
        'future',
        _manifest(id: 'future', protocolVersion: 99),
      );
      final plugin = FeiyangPlugin.load(dir, _platformKey);

      expect(plugin.status, PluginStatus.badManifest);
      expect(plugin.statusReason, contains('协议版本'));
    });

    test('path escape via .. is rejected', () {
      final dir = _createPluginDir(
        tempRoot,
        'escaper',
        _manifest(
          id: 'escaper',
          platforms: {
            'windows-x64': {'entry': '../evil.exe'},
          },
        ),
      );
      final plugin = FeiyangPlugin.load(dir, _platformKey);

      expect(plugin.status, PluginStatus.badManifest);
      expect(plugin.statusReason, contains('相对路径'));
    });

    test('absolute entry path is rejected', () {
      final dir = _createPluginDir(
        tempRoot,
        'absolute',
        _manifest(
          id: 'absolute',
          platforms: {
            'windows-x64': {'entry': 'C:/Windows/System32/cmd.exe'},
          },
        ),
      );
      final plugin = FeiyangPlugin.load(dir, _platformKey);

      expect(plugin.status, PluginStatus.badManifest);
      expect(plugin.statusReason, contains('相对路径'));
    });

    test('missing entry file on disk is reported', () {
      final dir = _createPluginDir(
        tempRoot,
        'no_entry',
        _manifest(id: 'no_entry'),
        writeEntryFile: false,
      );
      final plugin = FeiyangPlugin.load(dir, _platformKey);

      expect(plugin.status, PluginStatus.badManifest);
      expect(plugin.statusReason, contains('入口文件不存在'));
    });

    test('non-string optional field is a bad manifest, not a crash', () {
      final manifest = _manifest(id: 'bad_desc')..['description'] = 123;
      final dir = _createPluginDir(
        tempRoot,
        'bad_desc',
        manifest,
        writeEntryFile: false,
      );
      final plugin = FeiyangPlugin.load(dir, _platformKey);

      expect(plugin.status, PluginStatus.badManifest);
      expect(plugin.statusReason, contains('description'));
    });

    test('non-list accepts / entryArgs are bad manifests', () {
      final badAccepts = _manifest(
        id: 'bad_accepts',
        actions: [
          {'id': 'a', 'title': 'A', 'accepts': '*.pdf'},
        ],
      );
      final dir1 = _createPluginDir(
        tempRoot,
        'bad_accepts',
        badAccepts,
        writeEntryFile: false,
      );
      expect(
        FeiyangPlugin.load(dir1, _platformKey).status,
        PluginStatus.badManifest,
      );

      final badArgs = _manifest(
        id: 'bad_args',
        platforms: {
          'windows-x64': {'entry': 'bin/tool.exe', 'entryArgs': 'oops'},
        },
      );
      final dir2 = _createPluginDir(
        tempRoot,
        'bad_args',
        badArgs,
        writeEntryFile: false,
      );
      final p2 = FeiyangPlugin.load(dir2, _platformKey);
      expect(p2.status, PluginStatus.badManifest);
      expect(p2.statusReason, contains('entryArgs'));
    });

    test('non-UTF-8 plugin.json degrades to bad manifest', () {
      final dir = Directory(
        '${tempRoot.path}${Platform.pathSeparator}bad_encoding',
      )..createSync(recursive: true);
      File(
        '${dir.path}${Platform.pathSeparator}plugin.json',
      ).writeAsBytesSync([0xff, 0xfe, 0x00, 0x7b]);
      final plugin = FeiyangPlugin.load(dir, _platformKey);

      expect(plugin.status, PluginStatus.badManifest);
      expect(plugin.statusReason, contains('plugin.json'));
    });

    test('undeclared platform is unsupported, not broken', () {
      final dir = _createPluginDir(
        tempRoot,
        'linux_only',
        _manifest(
          id: 'linux_only',
          platforms: {
            'linux-x64': {'entry': 'bin/tool'},
          },
        ),
      );
      final plugin = FeiyangPlugin.load(dir, _platformKey);

      expect(plugin.status, PluginStatus.unsupportedPlatform);
      expect(plugin.isLoadable, isFalse);
      expect(plugin.statusReason, contains('linux-x64'));
    });
  });

  group('pluginActionAccepts', () {
    final action = PluginAction(
      id: 'clean',
      title: '清理',
      accepts: ['*.pdf', 'directory'],
    );

    test('accepts pdf files case-insensitively', () {
      expect(
        pluginActionAccepts(action, isDirectory: false, path: 'C:/x/scan.PDF'),
        isTrue,
      );
      expect(
        pluginActionAccepts(action, isDirectory: false, path: '/tmp/a.pdf'),
        isTrue,
      );
    });

    test('rejects other files and accepts directories', () {
      expect(
        pluginActionAccepts(action, isDirectory: false, path: '/tmp/note.txt'),
        isFalse,
      );
      expect(
        pluginActionAccepts(action, isDirectory: true, path: '/tmp/folder'),
        isTrue,
      );
    });

    test('wildcard star matches any file but not directories', () {
      final star = PluginAction(id: 'all', title: '全部', accepts: ['*']);
      expect(
        pluginActionAccepts(star, isDirectory: false, path: '/x/anything.bin'),
        isTrue,
      );
      expect(
        pluginActionAccepts(star, isDirectory: true, path: '/x/folder'),
        isFalse,
      );
    });
  });

  group('PluginService', () {
    test('rescan discovers plugins and skips broken ones gracefully', () async {
      _createPluginDir(tempRoot, 'demo_plugin', _manifest(id: 'demo_plugin'));
      final broken = Directory('${tempRoot.path}${Platform.pathSeparator}broken')
        ..createSync(recursive: true);
      File(
        '${broken.path}${Platform.pathSeparator}plugin.json',
      ).writeAsStringSync('}');

      final service = PluginService();
      await service.rescan(roots: [tempRoot]);

      expect(service.scanned, isTrue);
      expect(service.plugins, hasLength(2));
      final demo = service.plugins.firstWhere((p) => p.id == 'demo_plugin');
      expect(demo.status, PluginStatus.ok);
      final brokenPlugin = service.plugins.firstWhere((p) => p.id == 'broken');
      expect(brokenPlugin.status, PluginStatus.badManifest);
      expect(service.userPluginsRootPath, tempRoot.path);
    });

    test('first scan wins when the same id appears in two roots', () async {
      _createPluginDir(tempRoot, 'demo_plugin', _manifest(id: 'demo_plugin'));
      final secondRoot =
          await Directory.systemTemp.createTemp('feiyang_plugin_second_');
      addTearDown(() => secondRoot.delete(recursive: true));
      _createPluginDir(secondRoot, 'demo_plugin', _manifest(id: 'demo_plugin'));

      final service = PluginService();
      await service.rescan(roots: [tempRoot, secondRoot]);

      expect(service.plugins, hasLength(1));
      // 用户数据目录(tempRoot)里的插件优先。
      expect(
        service.plugins.first.directory.path,
        joinPluginPath(tempRoot.path, 'demo_plugin'),
      );
    });

    test('targetsForPaths matches actions and skips disabled plugins', () async {
      _createPluginDir(tempRoot, 'demo_plugin', _manifest(id: 'demo_plugin'));
      final service = PluginService();
      await service.rescan(roots: [tempRoot]);

      // directory 规则要求路径真实存在。
      final realDir = Directory(
        '${tempRoot.path}${Platform.pathSeparator}folder',
      )..createSync();
      final pdfPath = '${tempRoot.path}${Platform.pathSeparator}scan.pdf';
      File(pdfPath).writeAsBytesSync([0x25, 0x50]);
      final txtPath = '${tempRoot.path}${Platform.pathSeparator}note.txt';
      File(txtPath).writeAsStringSync('hello');

      final targets = service.targetsForPaths([pdfPath, txtPath, realDir.path]);
      expect(targets, hasLength(1));
      expect(targets.first.action.id, 'do_thing');
      // 接受 *.pdf 与 directory,但不接受 txt。
      expect(targets.first.inputs, [pdfPath, realDir.path]);

      await service.setEnabled('demo_plugin', false);
      expect(service.isEnabled('demo_plugin'), isFalse);
      expect(service.targetsForPaths([pdfPath]), isEmpty);

      await service.setEnabled('demo_plugin', true);
      expect(service.isEnabled('demo_plugin'), isTrue);
      expect(service.targetsForPaths([pdfPath]), hasLength(1));

      await service.setEnabled('demo_plugin', false);
      expect(service.isEnabled('demo_plugin'), isFalse);
      expect(service.targetsForPaths(['C:/tmp/scan.pdf']), isEmpty);

      await service.setEnabled('demo_plugin', true);
      expect(service.isEnabled('demo_plugin'), isTrue);
      expect(service.targetsForPaths(['C:/tmp/scan.pdf']), hasLength(1));
    });

    test('enabled state persists in SharedPreferences across instances', () async {
      _createPluginDir(tempRoot, 'demo_plugin', _manifest(id: 'demo_plugin'));
      final service = PluginService();
      await service.rescan(roots: [tempRoot]);
      await service.setEnabled('demo_plugin', false);

      // 模拟重启:新实例从持久化记忆恢复。
      final revived = PluginService();
      await revived.loadEnabledState();
      expect(revived.isEnabled('demo_plugin'), isFalse);
    });

    test('runStateOf returns a stable per-plugin state object', () async {
      final service = PluginService();
      await service.rescan(roots: [tempRoot]);

      final state = service.runStateOf('demo_plugin');
      expect(state.running, isFalse);
      expect(identical(service.runStateOf('demo_plugin'), state), isTrue);
    });
  });
}
