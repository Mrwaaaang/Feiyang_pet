import 'dart:convert';
import 'dart:ffi' show Abi;
import 'dart:io';

/// 插件目录里 `plugin.json` 的解析与校验(协议 v1)。
///
/// 协议规格见 `docs/PLUGIN_PROTOCOL.md`;解析采用 fail-fast,任何不合法字段
/// 都抛出 [PluginManifestException],由扫描层捕获并降级为「清单无效」状态。
/// 当前宿主平台键也在这里定义:`<os>-<arch>`,与清单的 `platforms` 键对应。

/// 插件加载结果状态。
enum PluginStatus {
  /// 清单合法、平台匹配、入口存在。
  ok,

  /// 清单缺失、损坏或校验失败([FeiyangPlugin.statusReason] 给出原因)。
  badManifest,

  /// 清单合法但没有声明当前平台(或架构)的入口。
  unsupportedPlatform,
}

/// 清单解析失败的原因。
class PluginManifestException implements Exception {
  PluginManifestException(this.reason);

  final String reason;

  @override
  String toString() => reason;
}

/// 宿主认识的进程能力:需要常驻 stdio 服务入口与 `platforms` 声明。
const Set<String> kProcessPluginCapabilities = {'chat', 'events'};

/// 宿主认识的内容能力:纯数据文件,可以没有可执行入口。
const Set<String> kContentPluginCapabilities = {'skin'};

/// 宿主认识的全部能力值;未知能力一律静默忽略(向前兼容)。
const Set<String> kKnownPluginCapabilities = {
  ...kProcessPluginCapabilities,
  ...kContentPluginCapabilities,
};

/// 当前宿主的平台键,如 `windows-x64`;用于挑选清单里的入口。
String currentPlatformKey() {
  final abi = Abi.current();
  final arch = switch (abi) {
    Abi.windowsX64 => 'x64',
    Abi.windowsArm64 => 'arm64',
    Abi.linuxX64 => 'x64',
    Abi.linuxArm64 => 'arm64',
    Abi.macosX64 => 'x64',
    Abi.macosArm64 => 'arm64',
    _ => 'unknown',
  };
  return '${Platform.operatingSystem}-$arch';
}

final RegExp _pluginIdPattern = RegExp(r'^[a-z][a-z0-9_]{1,63}$');

String _requireString(Map<Object?, Object?> map, String key) {
  final value = map[key];
  if (value is String && value.trim().isNotEmpty) {
    return value.trim();
  }
  throw PluginManifestException('缺少或非法字段 "$key"');
}

/// 可选字符串字段:缺省返回 null;给了值但不是字符串按清单无效处理(fail-fast)。
String? _optionalString(Map<Object?, Object?> map, String key) {
  final value = map[key];
  if (value == null) return null;
  if (value is String) return value.trim();
  throw PluginManifestException('字段 "$key" 必须是字符串');
}

/// 校验清单里的 entry 是否为插件目录内的相对路径(正斜杠分隔),
/// 拒绝绝对路径、盘符与 `..` 逃逸,防止清单把宿主指到插件目录之外的任意可执行文件。
bool isSafePluginRelativePath(String raw) {
  if (raw.isEmpty) return false;
  final normalized = raw.replaceAll('\\', '/');
  if (normalized.startsWith('/')) return false;
  if (RegExp(r'^[A-Za-z]:').hasMatch(normalized)) return false;
  for (final segment in normalized.split('/')) {
    if (segment.isEmpty || segment == '.' || segment == '..') return false;
  }
  return true;
}

/// 拼接插件目录与清单内相对路径(宿主本地路径分隔符)。
String joinPluginPath(String pluginDirPath, String relativePath) {
  return [pluginDirPath, ...relativePath.split('/')].join(Platform.pathSeparator);
}

/// 判断动作是否接受给定条目。规则支持:`*`(任意文件)、`directory`(文件夹)、
/// `*.pdf` 这类扩展名通配(大小写不敏感)与精确文件名。
bool pluginActionAccepts(
  PluginAction action, {
  required bool isDirectory,
  required String path,
}) {
  final lowerPath = path.replaceAll('\\', '/').toLowerCase();
  final baseName = lowerPath.split('/').last;
  for (final rawRule in action.accepts) {
    final rule = rawRule.trim().toLowerCase();
    if (rule.isEmpty) continue;
    if (rule == 'directory' && isDirectory) return true;
    if (isDirectory) continue;
    if (rule == '*') return true;
    if (rule.startsWith('*.')) {
      if (baseName.endsWith(rule.substring(1))) return true;
    } else if (baseName == rule) {
      return true;
    }
  }
  return false;
}

/// 清单里声明的单平台入口。
class PluginPlatformEntry {
  const PluginPlatformEntry({required this.entry, this.entryArgs = const []});

  factory PluginPlatformEntry.parse(Object? raw) {
    if (raw is! Map) {
      throw PluginManifestException('platforms 条目必须是对象');
    }
    final map = raw.cast<Object?, Object?>();
    final entry = _requireString(map, 'entry');
    if (!isSafePluginRelativePath(entry)) {
      throw PluginManifestException('entry 必须是插件目录内的相对路径: "$entry"');
    }
    final argsRaw = map['entryArgs'];
    if (argsRaw != null && argsRaw is! List) {
      throw PluginManifestException('entryArgs 必须是字符串数组');
    }
    final entryArgs = <String>[];
    if (argsRaw is List) {
      for (final arg in argsRaw) {
        if (arg is! String) {
          throw PluginManifestException('entryArgs 必须是字符串数组');
        }
        entryArgs.add(arg);
      }
    }
    return PluginPlatformEntry(entry: entry, entryArgs: entryArgs);
  }

  /// 插件目录内、以正斜杠分隔的相对路径。
  final String entry;
  final List<String> entryArgs;
}

/// 插件声明的一个动作:它接受什么文件、在界面上叫什么。
class PluginAction {
  const PluginAction({
    required this.id,
    required this.title,
    this.accepts = const [],
  });

  factory PluginAction.parse(Object? raw) {
    if (raw is! Map) {
      throw PluginManifestException('actions 条目必须是对象');
    }
    final map = raw.cast<Object?, Object?>();
    final id = _requireString(map, 'id');
    if (!_pluginIdPattern.hasMatch(id)) {
      throw PluginManifestException('动作 id 不合法: "$id"');
    }
    final title = _requireString(map, 'title');
    final acceptsRaw = map['accepts'];
    if (acceptsRaw != null && acceptsRaw is! List) {
      throw PluginManifestException('accepts 必须是字符串数组');
    }
    final accepts = <String>[];
    if (acceptsRaw is List) {
      for (final rule in acceptsRaw) {
        if (rule is! String) {
          throw PluginManifestException('accepts 必须是字符串数组');
        }
        final trimmed = rule.trim();
        if (trimmed.isNotEmpty) accepts.add(trimmed);
      }
    }
    return PluginAction(id: id, title: title, accepts: accepts);
  }

  final String id;
  final String title;

  /// 接受的条目:`*`(任意文件)、`directory`(文件夹)、`*.pdf`(扩展名)或精确文件名。
  final List<String> accepts;
}

/// `plugin.json` 的内存表示。
class FeiyangPluginManifest {
  const FeiyangPluginManifest({
    required this.id,
    required this.name,
    required this.version,
    this.description,
    this.author,
    this.license,
    this.homepage,
    required this.platforms,
    required this.actions,
    this.capabilities = const <String>{},
  });

  static const int supportedProtocolVersion = 1;

  factory FeiyangPluginManifest.parseJsonText(String text) {
    final Object? decoded;
    try {
      decoded = const JsonDecoder().convert(text);
    } on FormatException catch (e) {
      throw PluginManifestException('plugin.json 不是合法 JSON: ${e.message}');
    }
    if (decoded is! Map) {
      throw PluginManifestException('plugin.json 顶层必须是对象');
    }
    return FeiyangPluginManifest.parseMap(decoded.cast<Object?, Object?>());
  }

  factory FeiyangPluginManifest.parseMap(Map<Object?, Object?> map) {
    final protocolVersion = map['protocolVersion'];
    if (protocolVersion is! int || protocolVersion != supportedProtocolVersion) {
      throw PluginManifestException(
        '不支持的协议版本: $protocolVersion(宿主支持 $supportedProtocolVersion)',
      );
    }
    final id = _requireString(map, 'id');
    if (!_pluginIdPattern.hasMatch(id)) {
      throw PluginManifestException('插件 id 不合法: "$id"');
    }
    final capabilitiesRaw = map['capabilities'];
    if (capabilitiesRaw != null && capabilitiesRaw is! List) {
      throw PluginManifestException('capabilities 必须是字符串数组');
    }
    final capabilities = <String>{};
    if (capabilitiesRaw is List) {
      for (final capability in capabilitiesRaw) {
        if (capability is! String) {
          throw PluginManifestException('capabilities 必须是字符串数组');
        }
        final trimmed = capability.trim();
        if (trimmed.isNotEmpty) capabilities.add(trimmed);
      }
    }
    final actionsRaw = map['actions'];
    if (actionsRaw != null && actionsRaw is! List) {
      throw PluginManifestException('actions 必须是数组');
    }
    final actions = actionsRaw is List
        ? actionsRaw.map(PluginAction.parse).toList()
        : const <PluginAction>[];
    final hasProcessCapability = capabilities.any(
      kProcessPluginCapabilities.contains,
    );
    final hasContentCapability = capabilities.any(
      kContentPluginCapabilities.contains,
    );
    // 协议规则:只有「纯内容包」(无 actions、无进程能力、声明了已认识的内容能力)
    // 才允许省略 platforms 与入口;其余配置(含只有未知能力/空能力)仍要求 platforms。
    final isContentOnly =
        actions.isEmpty && !hasProcessCapability && hasContentCapability;
    final needsPlatforms = !isContentOnly;
    final platformsRaw = map['platforms'];
    if (platformsRaw != null && platformsRaw is! Map) {
      throw PluginManifestException('platforms 必须是对象');
    }
    if (needsPlatforms && (platformsRaw is! Map || platformsRaw.isEmpty)) {
      throw PluginManifestException('缺少 platforms 声明');
    }
    final platforms = <String, PluginPlatformEntry>{
      if (platformsRaw is Map)
        for (final entry in platformsRaw.entries)
          '${entry.key}'.trim(): PluginPlatformEntry.parse(entry.value),
    };
    return FeiyangPluginManifest(
      id: id,
      name: _requireString(map, 'name'),
      version: _requireString(map, 'version'),
      description: _optionalString(map, 'description'),
      author: _optionalString(map, 'author'),
      license: _optionalString(map, 'license'),
      homepage: _optionalString(map, 'homepage'),
      platforms: platforms,
      actions: actions,
      capabilities: Set<String>.unmodifiable(capabilities),
    );
  }

  final String id;
  final String name;
  final String version;
  final String? description;
  final String? author;
  final String? license;
  final String? homepage;
  final Map<String, PluginPlatformEntry> platforms;
  final List<PluginAction> actions;

  /// 清单声明的能力值(已去空白;包含宿主暂不认识的未知值,宿主按需忽略)。
  final Set<String> capabilities;

  bool hasCapability(String capability) => capabilities.contains(capability);

  /// 是否声明了任一进程能力(chat / events)。
  bool get hasProcessCapability =>
      capabilities.any(kProcessPluginCapabilities.contains);

  /// 是否声明了任一已认识的内容能力(skin)。
  bool get hasContentCapability =>
      capabilities.any(kContentPluginCapabilities.contains);

  /// 纯内容插件(只有已认识的内容能力、没有 actions 与进程能力):落盘即合法,
  /// 不要求平台入口。
  bool get isContentOnly =>
      actions.isEmpty && !hasProcessCapability && hasContentCapability;

  /// 是否必须声明当前平台入口:除纯内容包外的所有插件都要求。
  bool get requiresPlatformEntry => !isContentOnly;
}

/// 一个已发现(或已损坏)的插件目录。
class FeiyangPlugin {
  FeiyangPlugin._({
    required this.directory,
    required this.id,
    required this.status,
    required this.platformKey,
    this.manifest,
    this.platformEntry,
    this.statusReason,
  });

  /// 读取 [directory] 下的 plugin.json 并按 [platformKey] 校验。
  /// 任何问题都以非 [PluginStatus.ok] 状态返回,不抛出异常。
  factory FeiyangPlugin.load(Directory directory, String platformKey) {
    final dirName = directory.path.split(Platform.pathSeparator).last;
    final manifestFile = File(
      joinPluginPath(directory.path, 'plugin.json'),
    );
    if (!manifestFile.existsSync()) {
      return FeiyangPlugin._(
        directory: directory,
        id: dirName,
        status: PluginStatus.badManifest,
        platformKey: platformKey,
        statusReason: '缺少 plugin.json',
      );
    }
    final FeiyangPluginManifest manifest;
    try {
      manifest = FeiyangPluginManifest.parseJsonText(manifestFile.readAsStringSync());
    } on PluginManifestException catch (e) {
      return FeiyangPlugin._(
        directory: directory,
        id: dirName,
        status: PluginStatus.badManifest,
        platformKey: platformKey,
        statusReason: e.reason,
      );
    } on FileSystemException catch (e) {
      return FeiyangPlugin._(
        directory: directory,
        id: dirName,
        status: PluginStatus.badManifest,
        platformKey: platformKey,
        statusReason: '无法读取 plugin.json: ${e.message}',
      );
    } on FormatException {
      return FeiyangPlugin._(
        directory: directory,
        id: dirName,
        status: PluginStatus.badManifest,
        platformKey: platformKey,
        statusReason: 'plugin.json 不是合法的 UTF-8 文本',
      );
    }
    final entry = manifest.platforms[platformKey];
    if (entry == null && !manifest.requiresPlatformEntry) {
      // 纯内容插件(如皮肤包):没有 platforms / 入口也能加载为可用内容。
      return FeiyangPlugin._(
        directory: directory,
        id: manifest.id,
        status: PluginStatus.ok,
        platformKey: platformKey,
        manifest: manifest,
        statusReason: null,
      );
    }
    if (entry == null) {
      return FeiyangPlugin._(
        directory: directory,
        id: manifest.id,
        status: PluginStatus.unsupportedPlatform,
        platformKey: platformKey,
        manifest: manifest,
        statusReason: '未声明当前平台的入口(需要 ${manifest.platforms.keys.join(', ')})',
      );
    }
    if (!File(joinPluginPath(directory.path, entry.entry)).existsSync()) {
      return FeiyangPlugin._(
        directory: directory,
        id: manifest.id,
        status: PluginStatus.badManifest,
        platformKey: platformKey,
        manifest: manifest,
        statusReason: '入口文件不存在: ${entry.entry}',
      );
    }
    return FeiyangPlugin._(
      directory: directory,
      id: manifest.id,
      status: PluginStatus.ok,
      platformKey: platformKey,
      manifest: manifest,
      platformEntry: entry,
    );
  }

  final Directory directory;
  final String id;

  /// 清单;badManifest(且缺清单/解析失败)时为 null。
  final FeiyangPluginManifest? manifest;

  /// 当前平台匹配的入口;进程型插件在 [PluginStatus.ok] 时非空,纯内容插件可为空。
  final PluginPlatformEntry? platformEntry;
  final PluginStatus status;
  final String platformKey;
  final String? statusReason;

  /// 清单有效且可用。进程型插件一定有 [platformEntry];纯内容插件(皮肤包)可为空。
  bool get isLoadable => status == PluginStatus.ok;
  String get displayName => manifest?.name ?? id;
  String? get description => manifest?.description;
  String? get version => manifest?.version;
}
