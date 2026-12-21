import 'dart:convert';
import 'dart:io';

import 'package:feiyang_pet/plugins/plugin_registry.dart';
import 'package:feiyang_pet/plugins/plugin_spec.dart';
import 'package:feiyang_pet/plugins/toolbox_catalog.dart';
import 'package:feiyang_pet/toolbox/toolbox_directory.dart';
import 'package:feiyang_pet/toolbox/toolbox_models.dart';
import 'package:feiyang_pet/toolbox/toolbox_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _platformKey = 'windows-x64';

Map<String, Object?> _baseManifest() => <String, Object?>{
  'protocolVersion': 1,
  'id': 'demo_plugin',
  'name': '演示插件',
  'version': '1.0.0',
  'platforms': {
    'windows-x64': {'entry': 'bin/tool.exe'},
  },
  'actions': [
    {'id': 'do_thing', 'title': '做一件事'},
  ],
};

Map<String, Object?> _contentManifest({
  String id = 'demo_toolbox',
  String name = '演示工具箱目录',
  String catalog = 'toolbox.json',
}) => <String, Object?>{
  'protocolVersion': 1,
  'id': id,
  'name': name,
  'version': '1.0.0',
  'description': '仅目录',
  'capabilities': ['toolbox'],
  'toolbox': {'catalog': catalog},
};

Map<String, Object?> _validCatalogMap() => <String, Object?>{
  'schemaVersion': 1,
  'sourceLabel': '演示收录',
  'categories': <Object?>[
    <String, Object?>{'id': 'cpu', 'title': '处理器工具', 'description': '处理器相关'},
  ],
  'tools': <Object?>[
    <String, Object?>{
      'id': 'cpuz',
      'name': 'CPU-Z',
      'category': 'cpu',
      'summary': '参数速查',
      'detail': '查看 CPU、主板与内存 SPD 信息。',
      'vendor': 'CPUID',
      'url': 'https://www.cpuid.com/softwares/cpu-z.html',
      'tags': ['处理器', 'SPD'],
    },
  ],
};

void _expectInvalidCatalog(void Function(Map<String, Object?> map) mutate) {
  final map = _validCatalogMap();
  mutate(map);
  expect(
    () => ToolboxCatalog.parseMap(map.cast<Object?, Object?>()),
    throwsA(isA<ToolboxCatalogException>()),
  );
}

void _writePlugin(
  Directory root,
  String dirName,
  Map<String, Object?> manifest, {
  String? catalogText,
  String catalogPath = 'toolbox.json',
  bool writeEntryFile = true,
}) {
  final dir = Directory('${root.path}${Platform.pathSeparator}$dirName')
    ..createSync(recursive: true);
  File(
    '${dir.path}${Platform.pathSeparator}plugin.json',
  ).writeAsStringSync(jsonEncode(manifest));
  if (catalogText != null) {
    final file = File(joinPluginPath(dir.path, catalogPath));
    file.parent.createSync(recursive: true);
    file.writeAsStringSync(catalogText);
  }
  final platforms = manifest['platforms'];
  if (writeEntryFile && platforms is Map && platforms[_platformKey] is Map) {
    final entry = (platforms[_platformKey] as Map)['entry'];
    if (entry is String && isSafePluginRelativePath(entry)) {
      final file = File(joinPluginPath(dir.path, entry));
      file.parent.createSync(recursive: true);
      file.writeAsBytesSync([0x4d, 0x5a]);
    }
  }
}

ToolboxPluginCatalog _pluginCatalog(
  String pluginId,
  String pluginName,
  String badge,
  Map<String, Object?> catalogMap,
) {
  return ToolboxPluginCatalog(
    source: ToolboxCatalogSource(
      pluginId: pluginId,
      pluginName: pluginName,
      badge: badge,
    ),
    catalog: ToolboxCatalog.parseMap(catalogMap.cast<Object?, Object?>()),
  );
}

void main() {
  group('FeiyangPluginManifest capabilities', () {
    test('parses capabilities, dedupes and exposes hasCapability', () {
      final map = _baseManifest()
        ..['capabilities'] = ['chat', 'future_cap', 'chat', ' toolbox '];
      final manifest = FeiyangPluginManifest.parseMap(
        map.cast<Object?, Object?>(),
      );

      expect(manifest.capabilities, ['chat', 'future_cap', 'toolbox']);
      expect(manifest.hasCapability('chat'), isTrue);
      expect(manifest.hasCapability('future_cap'), isTrue);
      expect(manifest.hasCapability('toolbox'), isTrue);
      expect(manifest.hasCapability('skin'), isFalse);
      expect(manifest.hasProcessCapability, isTrue);
      expect(manifest.isPureContent, isFalse);
      expect(manifest.toolboxCatalog, 'toolbox.json');
    });

    test('missing capabilities defaults to an empty action plugin', () {
      final manifest = FeiyangPluginManifest.parseMap(
        _baseManifest().cast<Object?, Object?>(),
      );
      expect(manifest.capabilities, isEmpty);
      expect(manifest.hasProcessCapability, isFalse);
      expect(manifest.isPureContent, isFalse);
    });

    test('non-list or non-string capabilities are bad manifests', () {
      expect(
        () => FeiyangPluginManifest.parseMap(
          (_baseManifest()..['capabilities'] = 'toolbox')
              .cast<Object?, Object?>(),
        ),
        throwsA(isA<PluginManifestException>()),
      );
      expect(
        () => FeiyangPluginManifest.parseMap(
          (_baseManifest()..['capabilities'] = ['toolbox', 1])
              .cast<Object?, Object?>(),
        ),
        throwsA(isA<PluginManifestException>()),
      );
    });

    test('toolbox field validates shape and safe relative catalog path', () {
      final custom = _baseManifest()
        ..['capabilities'] = ['toolbox']
        ..['toolbox'] = {'catalog': 'data/tools.json'};
      final manifest = FeiyangPluginManifest.parseMap(
        custom.cast<Object?, Object?>(),
      );
      expect(manifest.toolboxCatalog, 'data/tools.json');
      expect(manifest.isPureContent, isFalse); // actions 非空

      for (final bad in <Object?>[
        'toolbox.json',
        {'catalog': 1},
        {'catalog': '../outside.json'},
        {'catalog': 'C:/Windows/tools.json'},
        {'catalog': '/etc/tools.json'},
        {'catalog': 'sub/../tools.json'},
        {'catalog': ''},
      ]) {
        expect(
          () => FeiyangPluginManifest.parseMap(
            (_baseManifest()..['toolbox'] = bad).cast<Object?, Object?>(),
          ),
          throwsA(isA<PluginManifestException>()),
          reason: '$bad',
        );
      }
    });
  });

  group('FeiyangPlugin.load content capabilities', () {
    late Directory tempRoot;

    setUp(() async {
      tempRoot = await Directory.systemTemp.createTemp('feiyang_toolbox_spec_');
    });

    tearDown(() async {
      if (tempRoot.existsSync()) await tempRoot.delete(recursive: true);
    });

    FeiyangPlugin load(
      String dirName,
      Map<String, Object?> manifest, {
      bool writeEntryFile = true,
    }) {
      _writePlugin(tempRoot, dirName, manifest, writeEntryFile: writeEntryFile);
      return FeiyangPlugin.load(
        Directory('${tempRoot.path}${Platform.pathSeparator}$dirName'),
        _platformKey,
      );
    }

    test('pure toolbox content plugin loads ok without platforms/actions', () {
      final manifest = _contentManifest()..remove('toolbox');
      final plugin = load('pure_toolbox', manifest);

      expect(plugin.status, PluginStatus.ok);
      expect(plugin.isLoadable, isTrue);
      expect(plugin.platformEntry, isNull);
      expect(plugin.manifest!.hasCapability('toolbox'), isTrue);
      expect(plugin.manifest!.isPureContent, isTrue);
      expect(plugin.manifest!.toolboxCatalog, 'toolbox.json');
    });

    test('pure skin content plugin also loads without platforms', () {
      final plugin = load('pure_skin', {
        'protocolVersion': 1,
        'id': 'pure_skin',
        'name': '纯皮肤',
        'version': '1.0.0',
        'capabilities': ['skin'],
      });
      expect(plugin.status, PluginStatus.ok);
      expect(plugin.isLoadable, isTrue);
      expect(plugin.manifest!.hasCapability('skin'), isTrue);
    });

    test('unknown capabilities are ignored alongside a known content one', () {
      final manifest = _contentManifest()
        ..['capabilities'] = ['toolbox', 'future_cap'];
      final plugin = load('future_toolbox', manifest);
      expect(plugin.status, PluginStatus.ok);
      expect(plugin.isLoadable, isTrue);
      expect(plugin.manifest!.hasCapability('future_cap'), isTrue);
    });

    test('toolbox with actions but missing platforms is invalid', () {
      final manifest = _contentManifest()
        ..remove('toolbox')
        ..['actions'] = [
          {'id': 'do_thing', 'title': '做一件事'},
        ];
      final plugin = load('mixed_no_platforms', manifest);
      expect(plugin.status, PluginStatus.badManifest);
      expect(plugin.isLoadable, isFalse);
      expect(plugin.statusReason, contains('platforms'));
    });

    test(
      'toolbox with actions and platforms still requires the entry file',
      () {
        final manifest = _contentManifest()
          ..['platforms'] = {
            'windows-x64': {'entry': 'bin/missing.exe'},
          }
          ..['actions'] = [
            {'id': 'do_thing', 'title': '做一件事'},
          ];
        final plugin = load(
          'mixed_missing_entry',
          manifest,
          writeEntryFile: false,
        );
        expect(plugin.status, PluginStatus.badManifest);
        expect(plugin.statusReason, contains('入口文件不存在'));
      },
    );

    test('process capability without platforms is invalid', () {
      final plugin = load('chat_no_platforms', {
        'protocolVersion': 1,
        'id': 'chat_no_platforms',
        'name': '对话插件',
        'version': '1.0.0',
        'capabilities': ['chat'],
      });
      expect(plugin.status, PluginStatus.badManifest);
      expect(plugin.statusReason, contains('platforms'));
    });

    test('content + process capability without platforms is invalid', () {
      final manifest = _contentManifest()
        ..['capabilities'] = ['toolbox', 'chat'];
      final plugin = load('mixed_chat', manifest);
      expect(plugin.status, PluginStatus.badManifest);
      expect(plugin.statusReason, contains('platforms'));
    });

    test('unknown-only capability keeps the action-plugin platform rule', () {
      final plugin = load('unknown_only', {
        'protocolVersion': 1,
        'id': 'unknown_only',
        'name': '未知能力',
        'version': '1.0.0',
        'capabilities': ['future_cap'],
      });
      expect(plugin.status, PluginStatus.badManifest);
      expect(plugin.statusReason, contains('platforms'));
    });

    test('existing action plugin behavior is unchanged', () {
      final plugin = load('action_plugin', _baseManifest());
      expect(plugin.status, PluginStatus.ok);
      expect(plugin.isLoadable, isTrue);
      expect(plugin.platformEntry!.entry, 'bin/tool.exe');
    });
  });

  group('ToolboxCatalog.parseJsonText', () {
    test(
      'parses full entries, defaults optional fields and ignores unknown',
      () {
        final catalog = ToolboxCatalog.parseJsonText(
          jsonEncode(<String, Object?>{
            'schemaVersion': 1,
            'sourceLabel': '图吧收录',
            'futureTopLevel': {'anything': true},
            'categories': [
              {
                'id': 'cpu',
                'title': '处理器工具',
                'description': '处理器相关',
                'future': 1,
              },
              {'id': 'misc', 'title': '杂项'},
            ],
            'tools': [
              {
                'id': 'cpuz',
                'name': 'CPU-Z',
                'category': 'cpu',
                'summary': '摘要',
                'detail': '详情',
                'risk': '写 SPD 有风险',
                'url': 'https://www.cpuid.com/softwares/cpu-z.html',
                'vendor': 'CPUID',
                'tags': ['处理器', ' SPD ', ''],
                'official': false,
                'openSource': true,
                'futureField': ['ignored'],
              },
              {
                'id': 'minimal',
                'name': 'Minimal',
                'category': 'misc',
                'url': 'https://example.com/',
              },
            ],
          }),
        );

        expect(catalog.sourceLabel, '图吧收录');
        expect(catalog.categories, hasLength(2));
        expect(catalog.categories[1].description, '');
        final cpuz = catalog.tools[0];
        expect(cpuz.name, 'CPU-Z');
        expect(cpuz.summary, '摘要');
        expect(cpuz.detail, '详情');
        expect(cpuz.risk, '写 SPD 有风险');
        expect(cpuz.vendor, 'CPUID');
        expect(cpuz.tags, ['处理器', 'SPD']);
        expect(cpuz.isOfficialSource, isFalse);
        expect(cpuz.isOpenSource, isTrue);
        expect(cpuz.url, 'https://www.cpuid.com/softwares/cpu-z.html');

        final minimal = catalog.tools[1];
        expect(minimal.summary, '');
        expect(minimal.detail, '');
        expect(minimal.risk, isNull);
        expect(minimal.vendor, isNull);
        expect(minimal.tags, isEmpty);
        expect(minimal.isOfficialSource, isTrue);
        expect(minimal.isOpenSource, isFalse);
      },
    );

    test('accepts a UTF-8 BOM and missing sourceLabel', () {
      final catalog = ToolboxCatalog.parseJsonText(
        '\uFEFF${jsonEncode(_validCatalogMap()..remove('sourceLabel'))}',
      );
      expect(catalog.sourceLabel, isNull);
      expect(catalog.tools.single.id, 'cpuz');
    });

    test('rejects malformed JSON and non-object top level', () {
      for (final text in <String>['{not json', '[]', '"text"', '']) {
        expect(
          () => ToolboxCatalog.parseJsonText(text),
          throwsA(isA<ToolboxCatalogException>()),
          reason: text,
        );
      }
    });

    test('rejects unsupported schemaVersion', () {
      for (final version in <Object?>[null, 2, '1', 0]) {
        _expectInvalidCatalog((map) {
          if (version == null) {
            map.remove('schemaVersion');
          } else {
            map['schemaVersion'] = version;
          }
        });
      }
    });

    test('rejects malformed categories', () {
      _expectInvalidCatalog((map) => map.remove('categories'));
      _expectInvalidCatalog((map) => map['categories'] = 'cpu');
      _expectInvalidCatalog(
        (map) => (map['categories']! as List).add('not-an-object'),
      );
      _expectInvalidCatalog(
        (map) => ((map['categories']! as List).first as Map)['id'] = 'CPU!',
      );
      _expectInvalidCatalog(
        (map) => ((map['categories']! as List).first as Map).remove('title'),
      );
      _expectInvalidCatalog(
        (map) =>
            (map['categories']! as List).add({'id': 'cpu', 'title': '重复分类'}),
      );
      _expectInvalidCatalog(
        (map) => ((map['categories']! as List).first as Map)['description'] = 1,
      );
    });

    test('rejects malformed tool entries', () {
      _expectInvalidCatalog((map) => map.remove('tools'));
      _expectInvalidCatalog((map) => map['tools'] = {});
      _expectInvalidCatalog(
        (map) => (map['tools']! as List).add('not-an-object'),
      );

      Map<String, Object?> tool(Map<String, Object?> map) =>
          (map['tools']! as List).first as Map<String, Object?>;

      _expectInvalidCatalog((map) => tool(map).remove('id'));
      _expectInvalidCatalog((map) => tool(map)['id'] = 'Bad Id');
      _expectInvalidCatalog((map) => tool(map).remove('name'));
      _expectInvalidCatalog((map) => tool(map)['name'] = '  ');
      _expectInvalidCatalog((map) => tool(map)['category'] = 'gpu');
      _expectInvalidCatalog((map) => tool(map).remove('url'));
      _expectInvalidCatalog((map) => tool(map)['url'] = 'http://example.com/');
      _expectInvalidCatalog((map) => tool(map)['url'] = 'ftp://example.com/');
      _expectInvalidCatalog(
        (map) => tool(map)['url'] = 'https://user:pass@example.com/',
      );
      _expectInvalidCatalog((map) => tool(map)['url'] = 'not a url');
      _expectInvalidCatalog((map) => tool(map)['summary'] = 1);
      _expectInvalidCatalog((map) => tool(map)['detail'] = ['x']);
      _expectInvalidCatalog((map) => tool(map)['risk'] = 1);
      _expectInvalidCatalog((map) => tool(map)['vendor'] = false);
      _expectInvalidCatalog((map) => tool(map)['tags'] = 'tag');
      _expectInvalidCatalog((map) => tool(map)['tags'] = ['ok', 2]);
      _expectInvalidCatalog((map) => tool(map)['official'] = 'yes');
      _expectInvalidCatalog((map) => tool(map)['openSource'] = 1);
      _expectInvalidCatalog(
        (map) => (map['tools']! as List).add({
          'id': 'cpuz',
          'name': '重复',
          'category': 'cpu',
          'url': 'https://example.com/',
        }),
      );
    });
  });

  group('ToolboxDirectory', () {
    test('merges built-ins with plugin categories and entries', () {
      final catalog = _pluginCatalog('tubatu_toolbox', '图吧工具箱目录', '图吧收录', {
        'schemaVersion': 1,
        'categories': [
          {'id': 'cpu', 'title': '处理器工具', 'description': '处理器相关'},
          {'id': 'software', 'title': '不会覆盖内置', 'description': '忽略'},
        ],
        'tools': [
          {
            'id': 'cpuz',
            'name': 'CPU-Z',
            'category': 'cpu',
            'summary': '参数速查',
            'detail': '查看 CPU 信息',
            'url': 'https://www.cpuid.com/',
            'vendor': 'CPUID',
            'tags': ['处理器'],
          },
          {
            'id': 'plugin-soft',
            'name': '插件软件',
            'category': 'software',
            'url': 'https://example.com/soft',
          },
        ],
      });
      final directory = ToolboxDirectory.fromCatalogs([catalog]);

      expect(directory.items, hasLength(ToolboxService.items.length + 2));
      expect(
        directory.categories.where((c) => c.id == 'software'),
        hasLength(1),
      );
      final software = directory.categoryById('software')!;
      expect(software.builtIn, isTrue);
      expect(software.title, '实用软件');
      final cpu = directory.categoryById('cpu')!;
      expect(cpu.builtIn, isFalse);
      expect(cpu.title, '处理器工具');
      expect(directory.itemsFor('cpu').single.name, 'CPU-Z');
      expect(
        directory.itemsFor('software').map((e) => e.id),
        containsAll(['7zip', 'plugin-soft']),
      );
      final pluginEntry = directory.itemsFor('cpu').single;
      expect(pluginEntry.isFromPlugin, isTrue);
      expect(pluginEntry.source!.badge, '图吧收录');
      expect(pluginEntry.source!.pluginName, '图吧工具箱目录');
      expect(pluginEntry.vendor, 'CPUID');
    });

    test(
      'dedupes tool ids deterministically: built-in first, then plugin id',
      () {
        Map<String, Object?> catalogWith(
          String toolName,
          String categoryTitle,
        ) => {
          'schemaVersion': 1,
          'categories': [
            {'id': 'cpu', 'title': categoryTitle},
            {'id': 'shared', 'title': categoryTitle},
          ],
          'tools': [
            {
              'id': 'shared',
              'name': toolName,
              'category': 'shared',
              'url': 'https://example.com/shared',
            },
            {
              'id': '7zip',
              'name': '$toolName 7zip',
              'category': 'shared',
              'url': 'https://example.com/7zip',
            },
          ],
        };
        final zeta = _pluginCatalog(
          'zeta_plugin',
          'Zeta',
          'Zeta',
          catalogWith('Zeta', 'Zeta 分类'),
        );
        final alpha = _pluginCatalog(
          'alpha_plugin',
          'Alpha',
          'Alpha',
          catalogWith('Alpha', 'Alpha 分类'),
        );
        // 故意按插件 id 逆序传入,合并结果仍应稳定。
        final directory = ToolboxDirectory.fromCatalogs([zeta, alpha]);
        final ids = directory.items.map((e) => e.id).toList();

        expect(ids.toSet().length, ids.length);
        expect(
          directory.items.where((e) => e.id == 'shared').single.name,
          'Alpha',
        );
        expect(
          directory.items.where((e) => e.id == '7zip').single.name,
          '7-Zip',
        );
        final shared = directory.categoryById('shared')!;
        expect(shared.title, 'Alpha 分类');
        expect(directory.categories.where((c) => c.id == 'cpu'), hasLength(1));
        // 图吧新增分类(cpu/shared)都来自插件,不是内置分类;插件之间同 id 先到先得。
        expect(directory.categoryById('cpu')!.builtIn, isFalse);
        expect(directory.categoryById('cpu')!.title, 'Alpha 分类');
      },
    );

    test(
      'search covers detail, category, tags, vendor, badge and plugin name',
      () {
        final catalog = _pluginCatalog('tubatu_toolbox', '图吧工具箱目录', '图吧收录', {
          'schemaVersion': 1,
          'categories': [
            {'id': 'cpu', 'title': '处理器工具'},
            {'id': 'memory', 'title': '内存工具'},
          ],
          'tools': [
            {
              'id': 'zentimings',
              'name': 'ZenTimings',
              'category': 'memory',
              'summary': 'AMD 平台内存时序与电压监控',
              'detail': '集中显示内存时序、FCLK 与相关电压。',
              'vendor': 'ZenTimings',
              'url': 'https://example.com/zentimings',
              'tags': ['AMD', '时序', '内存'],
            },
            {
              'id': 'cpuz',
              'name': 'CPU-Z',
              'category': 'cpu',
              'summary': '参数速查',
              'detail': 'CPUID 出品的硬件信息工具',
              'vendor': 'CPUID',
              'url': 'https://example.com/cpuz',
              'tags': ['处理器'],
            },
          ],
        });
        final directory = ToolboxDirectory.fromCatalogs([catalog]);

        expect(directory.search('内存时序').map((e) => e.id), ['zentimings']);
        expect(directory.search('CPUID').map((e) => e.id), contains('cpuz'));
        expect(directory.search('处理器工具').map((e) => e.id), contains('cpuz'));
        expect(
          directory.search('图吧').map((e) => e.id),
          containsAll(['cpuz', 'zentimings', 'tbtool']),
        );
        expect(directory.search('图吧工具箱目录').length, greaterThanOrEqualTo(2));
        expect(
          directory.search('AMD').map((e) => e.id),
          contains('zentimings'),
        );
        expect(directory.search('7-zip').single.id, '7zip');
        expect(directory.search('   ').length, directory.items.length);
        expect(directory.search('no-such-tool'), isEmpty);
      },
    );

    test('built-in directory remains unchanged without plugin catalogs', () {
      final directory = ToolboxDirectory.fromCatalogs(const []);
      expect(directory.items, hasLength(ToolboxService.items.length));
      expect(
        directory.categories.map((c) => c.id),
        ToolboxCategory.values.map((c) => c.name),
      );
      for (final category in ToolboxCategory.values) {
        expect(directory.itemsFor(category.name), isNotEmpty);
      }
      expect(directory.items.every((e) => !e.isFromPlugin), isTrue);
      expect(
        directory.items.map((e) => e.id),
        ToolboxService.items.map((e) => e.id),
      );
    });
  });

  group('PluginService toolbox catalogs', () {
    late Directory tempRoot;

    setUp(() async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      tempRoot = await Directory.systemTemp.createTemp('feiyang_toolbox_reg_');
    });

    tearDown(() async {
      if (tempRoot.existsSync()) await tempRoot.delete(recursive: true);
    });

    test(
      'loads catalog, applies sourceLabel badge and follows enable state',
      () async {
        _writePlugin(
          tempRoot,
          'demo_toolbox',
          _contentManifest(),
          catalogText: jsonEncode(_validCatalogMap()),
        );
        final service = PluginService();
        addTearDown(service.dispose);
        await service.rescan(roots: [tempRoot]);

        final plugin = service.plugins.single;
        expect(plugin.status, PluginStatus.ok);
        expect(plugin.isLoadable, isTrue);
        expect(service.toolboxCatalogError(plugin.id), isNull);
        expect(service.enabledToolboxCatalogs, hasLength(1));
        final loaded = service.enabledToolboxCatalogs.single;
        expect(loaded.source.pluginId, 'demo_toolbox');
        expect(loaded.source.pluginName, '演示工具箱目录');
        expect(loaded.source.badge, '演示收录');
        expect(loaded.catalog.tools.single.id, 'cpuz');

        await service.setEnabled('demo_toolbox', false);
        expect(service.enabledToolboxCatalogs, isEmpty);
        expect(service.toolboxCatalogOf('demo_toolbox'), isNotNull);

        await service.setEnabled('demo_toolbox', true);
        expect(service.enabledToolboxCatalogs, hasLength(1));
      },
    );

    test('persisted disabled state hides catalog until re-enabled', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'plugin.disabled.demo_toolbox': true,
      });
      _writePlugin(
        tempRoot,
        'demo_toolbox',
        _contentManifest(),
        catalogText: jsonEncode(_validCatalogMap()),
      );
      final service = PluginService();
      addTearDown(service.dispose);
      await service.loadEnabledState();
      await service.rescan(roots: [tempRoot]);

      expect(service.enabledToolboxCatalogs, isEmpty);
      await service.setEnabled('demo_toolbox', true);
      expect(service.enabledToolboxCatalogs, hasLength(1));
    });

    test('badge defaults to plugin name when sourceLabel is absent', () async {
      final map = _validCatalogMap()..remove('sourceLabel');
      _writePlugin(
        tempRoot,
        'demo_toolbox',
        _contentManifest(name: '自定义名称'),
        catalogText: jsonEncode(map),
      );
      final service = PluginService();
      addTearDown(service.dispose);
      await service.rescan(roots: [tempRoot]);

      expect(service.enabledToolboxCatalogs.single.source.badge, '自定义名称');
    });

    test('reads a custom catalog path inside the plugin directory', () async {
      _writePlugin(
        tempRoot,
        'demo_toolbox',
        _contentManifest(catalog: 'data/tools.json'),
        catalogText: jsonEncode(_validCatalogMap()),
        catalogPath: 'data/tools.json',
      );
      final service = PluginService();
      addTearDown(service.dispose);
      await service.rescan(roots: [tempRoot]);

      expect(service.toolboxCatalogError('demo_toolbox'), isNull);
      expect(service.enabledToolboxCatalogs, hasLength(1));
    });

    test(
      'missing or invalid catalog degrades gracefully without hiding other plugins',
      () async {
        _writePlugin(
          tempRoot,
          'broken_toolbox',
          _contentManifest(id: 'broken_toolbox', name: '坏目录'),
          catalogText: '{not json',
        );
        _writePlugin(
          tempRoot,
          'http_toolbox',
          _contentManifest(id: 'http_toolbox', name: '非 HTTPS'),
          catalogText: jsonEncode({
            'schemaVersion': 1,
            'categories': [
              {'id': 'cpu', 'title': '处理器工具'},
            ],
            'tools': [
              {
                'id': 'bad',
                'name': 'Bad',
                'category': 'cpu',
                'url': 'http://example.com/',
              },
            ],
          }),
        );
        _writePlugin(
          tempRoot,
          'missing_toolbox',
          _contentManifest(id: 'missing_toolbox', name: '缺目录'),
        );
        _writePlugin(
          tempRoot,
          'good_toolbox',
          _contentManifest(id: 'good_toolbox', name: '好目录'),
          catalogText: jsonEncode(_validCatalogMap()),
        );
        final service = PluginService();
        addTearDown(service.dispose);
        await service.rescan(roots: [tempRoot]);

        expect(service.plugins, hasLength(4));
        for (final plugin in service.plugins) {
          expect(plugin.status, PluginStatus.ok);
        }
        expect(service.enabledToolboxCatalogs.map((c) => c.source.pluginId), [
          'good_toolbox',
        ]);
        expect(service.toolboxCatalogError('broken_toolbox'), contains('JSON'));
        expect(service.toolboxCatalogError('http_toolbox'), contains('HTTPS'));
        expect(service.toolboxCatalogError('missing_toolbox'), contains('不存在'));
        expect(service.toolboxCatalogError('good_toolbox'), isNull);
      },
    );

    test(
      'rescan drops catalogs of removed plugins and picks up edits',
      () async {
        _writePlugin(
          tempRoot,
          'demo_toolbox',
          _contentManifest(),
          catalogText: jsonEncode(_validCatalogMap()),
        );
        final service = PluginService();
        addTearDown(service.dispose);
        await service.rescan(roots: [tempRoot]);
        expect(service.enabledToolboxCatalogs, hasLength(1));

        final updated = _validCatalogMap();
        (updated['tools']! as List).add({
          'id': 'gpuz',
          'name': 'GPU-Z',
          'category': 'cpu',
          'url': 'https://example.com/gpuz',
        });
        File(
          joinPluginPath(
            joinPluginPath(tempRoot.path, 'demo_toolbox'),
            'toolbox.json',
          ),
        ).writeAsStringSync(jsonEncode(updated));
        await service.rescan(roots: [tempRoot]);
        expect(
          service.enabledToolboxCatalogs.single.catalog.tools,
          hasLength(2),
        );

        Directory(
          joinPluginPath(tempRoot.path, 'demo_toolbox'),
        ).deleteSync(recursive: true);
        await service.rescan(roots: [tempRoot]);
        expect(service.enabledToolboxCatalogs, isEmpty);
        expect(service.toolboxCatalogOf('demo_toolbox'), isNull);
      },
    );

    test('repository plugin 图吧工具箱目录 loads 64 tools in 7 categories', () async {
      final root = Directory('plugins');
      expect(root.existsSync(), isTrue);
      final service = PluginService();
      addTearDown(service.dispose);
      await service.rescan(roots: [root]);

      final catalog = service.toolboxCatalogOf('tubatu_toolbox');
      expect(
        catalog,
        isNotNull,
        reason: service.toolboxCatalogError('tubatu_toolbox'),
      );
      expect(service.isEnabled('tubatu_toolbox'), isTrue);
      expect(
        service.enabledToolboxCatalogs.map((c) => c.source.pluginId),
        contains('tubatu_toolbox'),
      );
      expect(catalog!.source.badge, '图吧收录');
      expect(catalog.catalog.categories, hasLength(7));
      expect(catalog.catalog.tools, hasLength(64));
      expect(catalog.catalog.tools.map((t) => t.id).toSet(), hasLength(64));
      final ids = catalog.catalog.tools.map((t) => t.id).toSet();
      expect(
        ids,
        containsAll([
          'cpuz',
          'zentimings',
          'gpuz',
          'crystaldiskinfo',
          'aida64',
          'ddu',
          'ultraiso',
        ]),
      );
      for (final tool in catalog.catalog.tools) {
        expect(Uri.parse(tool.url).scheme, 'https', reason: tool.id);
        expect(tool.summary, isNotEmpty, reason: tool.id);
        expect(tool.detail, isNotEmpty, reason: tool.id);
        expect(tool.vendor, isNotNull, reason: tool.id);
        expect(tool.tags.length, greaterThanOrEqualTo(3), reason: tool.id);
      }
      expect(
        catalog.catalog.tools.where((t) => !t.isOfficialSource),
        hasLength(24),
      );
      expect(
        catalog.catalog.tools.where((t) => t.isOpenSource).map((t) => t.id),
        ['windirstat'],
      );

      final directory = ToolboxDirectory.fromCatalogs(
        service.enabledToolboxCatalogs,
      );
      expect(directory.categoryById('cpu')!.title, '处理器工具');
      expect(directory.itemsFor('cpu').map((e) => e.id), contains('cpuz'));
      expect(
        directory.itemsFor('memory').map((e) => e.id),
        contains('zentimings'),
      );
      expect(
        directory.itemsFor('storage').map((e) => e.id),
        containsAll(['crystaldiskinfo', 'crystaldiskmark', 'diskgenius']),
      );
      // 搜索覆盖详情与来源徽标:与旧版图吧目录一致的检索体验。
      expect(
        directory.search('内存时序').map((e) => e.id),
        containsAll(['zentimings', 'testmem5']),
      );
      expect(
        directory.search('图吧').map((e) => e.id),
        containsAll([
          'tbtool',
          'cpuz',
          'gpuz',
          'crystaldiskinfo',
          'ddu',
          'aida64',
        ]),
      );
      expect(
        directory.items.map((e) => e.id).toSet().length,
        directory.items.length,
      );
      expect(directory.items.where((e) => e.isFromPlugin), hasLength(64));
    });
  });
}
