import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'plugin_runner.dart';
import 'plugin_spec.dart';
import 'toolbox_catalog.dart';

/// 从 [start] 向上最多 8 层查找含 `pubspec.yaml` 的仓库根(开发调试用)。
Directory? findProjectRoot(Directory start) {
  var dir = start;
  for (var i = 0; i < 8; i++) {
    if (File('${dir.path}${Platform.pathSeparator}pubspec.yaml').existsSync()) {
      return dir;
    }
    final parent = dir.parent;
    if (parent.path == dir.path) break;
    dir = parent;
  }
  return null;
}

/// 一个可执行的「插件 + 动作 + 匹配到的输入文件」组合。
class PluginActionTarget {
  const PluginActionTarget({
    required this.plugin,
    required this.action,
    required this.inputs,
  });

  final FeiyangPlugin plugin;
  final PluginAction action;
  final List<String> inputs;
}

/// 单个插件的运行状态(UI 监听 [PluginService] 后按插件 id 取用)。
class PluginRunState {
  bool running = false;
  PluginProgressEvent? progress;
  PluginResultEvent? lastResult;
  String? lastError;
}

/// 把结果事件格式化成一句面向用户的话。
String formatPluginResultSummary(PluginResultEvent result) {
  final success = result.summaryInt('success');
  final skipped = result.summaryInt('skipped');
  final errors = result.summaryInt('errors');
  if (success == 0 && skipped == 0 && errors == 0) {
    if (result.message != null && result.message!.isNotEmpty) {
      return result.message!;
    }
    if (result.outputs.isNotEmpty) {
      return '处理完成,输出 ${result.outputs.length} 个目录';
    }
    return '处理完成';
  }
  return '处理完成:成功 $success,跳过 $skipped,失败 $errors';
}

/// 本地插件注册表:扫描插件根目录、维护启停状态并编排动作运行。
///
/// 目录约定与协议见 `docs/PLUGIN_PROTOCOL.md`:插件是进程外工具,宿主不加载
/// 任何插件代码,只按清单启动入口进程并通过 stdout NDJSON 收进度。
class PluginService extends ChangeNotifier {
  static const _kDisabledPrefix = 'plugin.disabled.';
  static const _kChannel = MethodChannel('feiyang_pet/drop_hub');

  /// 单次插件动作的兜底超时：超时等同取消（kill 进程），防止插件挂死导致
  /// 按钮永远 busy。协议 v1 暂不支持插件自定义时长，见 docs/PLUGIN_PROTOCOL.md。
  static const runTimeout = Duration(minutes: 10);

  final Map<String, FeiyangPlugin> _plugins = <String, FeiyangPlugin>{};
  final Set<String> _disabledIds = <String>{};
  final Map<String, PluginRunState> _runs = <String, PluginRunState>{};
  final Map<String, PluginRunner> _runners = <String, PluginRunner>{};
  final Map<String, ToolboxPluginCatalog> _toolboxCatalogs =
      <String, ToolboxPluginCatalog>{};
  final Map<String, String> _toolboxCatalogErrors = <String, String>{};
  List<Directory> _roots = const <Directory>[];
  bool _scanned = false;

  /// 已发现的插件(按扫描顺序;同一 id 用户数据目录优先)。
  List<FeiyangPlugin> get plugins => List.unmodifiable(_plugins.values);

  /// 当前生效的插件根目录(第一个是用户数据目录)。
  List<Directory> get roots => List.unmodifiable(_roots);

  bool get scanned => _scanned;

  String? get userPluginsRootPath => _roots.isEmpty ? null : _roots.first.path;

  /// 启动时调用:读启停记忆并扫描插件目录。
  Future<void> init() async {
    await loadEnabledState();
    await rescan();
  }

  /// 读取「已禁用插件」的持久化记忆。
  Future<void> loadEnabledState() async {
    final prefs = await SharedPreferences.getInstance();
    _disabledIds
      ..clear()
      ..addAll(
        prefs
            .getKeys()
            .where((key) => key.startsWith(_kDisabledPrefix))
            .where((key) => prefs.getBool(key) == true)
            .map((key) => key.substring(_kDisabledPrefix.length)),
      );
  }

  /// 解析插件根目录:用户数据目录(正式)与仓库 build/plugins(仅调试期),
  /// 便于开发时放下新构建的插件包直接验证。
  Future<List<Directory>> resolveRoots() async {
    final roots = <Directory>[];
    final support = await getApplicationSupportDirectory();
    roots.add(Directory(joinPluginPath(support.path, 'plugins')));
    if (kDebugMode) {
      final exeDir = File(Platform.resolvedExecutable).parent;
      final project =
          findProjectRoot(exeDir) ??
          (Directory.current.existsSync()
              ? findProjectRoot(Directory.current)
              : null);
      if (project != null) {
        roots.add(Directory(joinPluginPath(project.path, 'build/plugins')));
      }
    }
    return roots;
  }

  /// 重新扫描插件目录。[roots] 仅供测试注入;缺省时按 [resolveRoots] 解析。
  Future<void> rescan({List<Directory>? roots}) async {
    _roots = roots ?? await resolveRoots();
    final platformKey = currentPlatformKey();
    final found = <String, FeiyangPlugin>{};
    for (final root in _roots) {
      if (!root.existsSync()) continue;
      for (final child in root.listSync(followLinks: false)) {
        if (child is! Directory) continue;
        final plugin = FeiyangPlugin.load(child, platformKey);
        // 同一 id 先到先得:用户数据目录排在前面,调试目录不覆盖正式安装。
        found.putIfAbsent(plugin.id, () => plugin);
      }
    }
    _plugins
      ..clear()
      ..addAll(found);
    _loadToolboxCatalogs(found.values);
    _scanned = true;
    notifyListeners();
  }

  /// 读取已发现插件的工具箱目录;目录缺失/损坏只记录原因,不影响插件状态与宿主。
  void _loadToolboxCatalogs(Iterable<FeiyangPlugin> plugins) {
    _toolboxCatalogs.clear();
    _toolboxCatalogErrors.clear();
    for (final plugin in plugins) {
      final manifest = plugin.manifest;
      if (plugin.status != PluginStatus.ok ||
          manifest == null ||
          !manifest.hasCapability('toolbox')) {
        continue;
      }
      try {
        _toolboxCatalogs[plugin.id] = ToolboxPluginCatalog.load(
          pluginDirectory: plugin.directory,
          pluginId: plugin.id,
          pluginName: plugin.displayName,
          catalogPath: manifest.toolboxCatalog,
        );
      } on ToolboxCatalogException catch (e) {
        _toolboxCatalogErrors[plugin.id] = e.reason;
      } catch (e) {
        // 防御性兜底:任何意外的目录问题都不能拖垮插件扫描。
        _toolboxCatalogErrors[plugin.id] = '无法加载工具箱目录: $e';
      }
    }
  }

  /// 已启用且目录可用的 `toolbox` 内容插件目录(按扫描顺序)。
  List<ToolboxPluginCatalog> get enabledToolboxCatalogs {
    final result = <ToolboxPluginCatalog>[];
    for (final plugin in _plugins.values) {
      final catalog = _toolboxCatalogs[plugin.id];
      if (catalog != null && isEnabled(plugin.id)) result.add(catalog);
    }
    return List.unmodifiable(result);
  }

  /// 某个插件已解析的工具箱目录(与是否启用无关);不是 toolbox 插件或目录无效时为 null。
  ToolboxPluginCatalog? toolboxCatalogOf(String pluginId) =>
      _toolboxCatalogs[pluginId];

  /// 某个插件工具箱目录的加载/校验失败原因;正常时为 null。
  String? toolboxCatalogError(String pluginId) =>
      _toolboxCatalogErrors[pluginId];

  bool isEnabled(String pluginId) => !_disabledIds.contains(pluginId);

  Future<void> setEnabled(String pluginId, bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    if (enabled) {
      _disabledIds.remove(pluginId);
      await prefs.remove('$_kDisabledPrefix$pluginId');
    } else {
      _disabledIds.add(pluginId);
      await prefs.setBool('$_kDisabledPrefix$pluginId', true);
    }
    notifyListeners();
  }

  /// 挑出当前可运行、且动作接受至少一个给定路径的「插件 + 动作」组合。
  List<PluginActionTarget> targetsForPaths(List<String> paths) {
    if (paths.isEmpty) return const <PluginActionTarget>[];
    final entries = <({String path, bool isDirectory})>[
      for (final path in paths)
        (path: path, isDirectory: Directory(path).existsSync()),
    ];
    final targets = <PluginActionTarget>[];
    for (final plugin in _plugins.values) {
      final manifest = plugin.manifest;
      if (!plugin.isLoadable || manifest == null || !isEnabled(plugin.id)) {
        continue;
      }
      for (final action in manifest.actions) {
        final inputs = <String>[
          for (final entry in entries)
            if (pluginActionAccepts(
              action,
              isDirectory: entry.isDirectory,
              path: entry.path,
            ))
              entry.path,
        ];
        if (inputs.isNotEmpty) {
          targets.add(
            PluginActionTarget(plugin: plugin, action: action, inputs: inputs),
          );
        }
      }
    }
    return targets;
  }

  PluginRunState runStateOf(String pluginId) =>
      _runs.putIfAbsent(pluginId, PluginRunState.new);

  /// 运行一个插件动作(每插件单飞行)。进度与结果写入 [runStateOf] 并通知监听者。
  Future<void> runTarget(PluginActionTarget target) async {
    final plugin = target.plugin;
    final pluginId = plugin.id;
    final state = runStateOf(pluginId);
    if (state.running) return;
    final runner = _runners.putIfAbsent(pluginId, PluginRunner.new);
    if (runner.isRunning) return;

    final entry = plugin.platformEntry!;
    state
      ..running = true
      ..progress = null
      ..lastResult = null
      ..lastError = null;
    notifyListeners();

    try {
      final outcome = await runner.run(
        pluginId: pluginId,
        actionId: target.action.id,
        executable: joinPluginPath(plugin.directory.path, entry.entry),
        entryArgs: entry.entryArgs,
        inputs: target.inputs,
        timeout: runTimeout,
        onEvent: (event) {
          if (event is PluginProgressEvent) {
            state.progress = event;
          } else if (event is PluginResultEvent) {
            state.lastResult = event;
          }
          notifyListeners();
        },
      );
      if (outcome.timedOut) {
        state.lastError =
            '「${target.action.title}」超过 ${runTimeout.inMinutes} 分钟未完成,已自动中断';
      } else if (outcome.cancelled) {
        state.lastError = '已取消「${target.action.title}」任务';
      } else if (outcome.startError != null) {
        state.lastError = outcome.startError;
      } else if (outcome.failedWithoutResult) {
        state.lastError = outcome.stderrTail.isEmpty
            ? '插件异常退出(code=${outcome.exitCode})'
            : outcome.stderrTail;
      }
    } finally {
      state.running = false;
      notifyListeners();
    }
  }

  void cancelRun(String pluginId) => _runners[pluginId]?.cancel();

  /// 取消全部插件运行(退出应用时调用,避免留下孤儿进程)。
  void cancelAllRuns() {
    for (final runner in _runners.values) {
      runner.cancel();
    }
  }

  /// 在资源管理器中打开用户插件根目录(不存在时先创建)。
  Future<bool> openPluginsDirInExplorer() async {
    final path = userPluginsRootPath;
    if (path == null) return false;
    final dir = Directory(path);
    if (!dir.existsSync()) {
      try {
        dir.createSync(recursive: true);
      } on FileSystemException {
        return false;
      }
    }
    try {
      final ok = await _kChannel.invokeMethod<bool>('openInExplorer', {
        'path': path,
      });
      return ok ?? false;
    } on PlatformException {
      return false;
    }
  }

  @override
  void dispose() {
    cancelAllRuns();
    super.dispose();
  }
}
