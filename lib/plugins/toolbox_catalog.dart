import 'dart:convert';
import 'dart:io';

import 'plugin_spec.dart';

/// 插件提供的外部工具目录(`capabilities` 含 `toolbox`)的解析与校验(协议 v1)。
///
/// 目录只是只读的引用/推荐清单:条目只有名称、说明、风险提示与 HTTPS 链接,
/// 宿主不下载、不安装、不执行其中任何东西。格式见 `docs/PLUGIN_PROTOCOL.md`
/// 「工具箱目录能力」。解析是 fail-fast 的:任何不合法字段都抛出
/// [ToolboxCatalogException],由 `PluginService` 捕获并降级为「目录不可用」,
/// 不会影响插件本体状态或宿主运行。

const int kToolboxCatalogSchemaVersion = 1;

final RegExp _categoryIdPattern = RegExp(r'^[a-z][a-z0-9_-]{0,47}$');
final RegExp _toolIdPattern = RegExp(r'^[a-z0-9][a-z0-9_-]{0,63}$');

/// 工具箱目录解析/加载失败的原因。
class ToolboxCatalogException implements Exception {
  ToolboxCatalogException(this.reason);

  final String reason;

  @override
  String toString() => reason;
}

/// 目录来源:哪个插件提供了它,以及界面行上显示的短徽标。
class ToolboxCatalogSource {
  const ToolboxCatalogSource({
    required this.pluginId,
    required this.pluginName,
    required this.badge,
  });

  final String pluginId;
  final String pluginName;

  /// 行首来源徽标:目录的 `sourceLabel`,缺省回退插件显示名。
  final String badge;
}

/// 目录声明的分类;`id` 与内置分类枚举名相同时并入内置分类。
class ToolboxCatalogCategory {
  const ToolboxCatalogCategory({
    required this.id,
    required this.title,
    this.description = '',
  });

  final String id;
  final String title;
  final String description;
}

/// 目录里的一个外部工具条目(只读引用)。
class ToolboxCatalogTool {
  const ToolboxCatalogTool({
    required this.id,
    required this.name,
    required this.category,
    required this.url,
    this.summary = '',
    this.detail = '',
    this.risk,
    this.vendor,
    this.tags = const <String>[],
    this.isOfficialSource = true,
    this.isOpenSource = false,
  });

  final String id;
  final String name;

  /// 必须引用同一目录 `categories` 里声明的分类 id。
  final String category;
  final String summary;
  final String detail;

  /// 可选的风险提示(如「写 SPD 有风险」);显示为行上的「注意」与详情里的警告。
  final String? risk;
  final String? vendor;
  final List<String> tags;
  final bool isOfficialSource;
  final bool isOpenSource;

  /// 仅允许 HTTPS(无 userinfo)的外链。
  final String url;
}

/// 解析后的工具箱目录内容(不含来源信息)。
class ToolboxCatalog {
  const ToolboxCatalog({
    required this.categories,
    required this.tools,
    this.sourceLabel,
  });

  final List<ToolboxCatalogCategory> categories;
  final List<ToolboxCatalogTool> tools;

  /// 可选的行上来源徽标(如「图吧收录」);缺省用插件显示名。
  final String? sourceLabel;

  static ToolboxCatalog parseJsonText(String text) {
    final normalized = text.startsWith('\uFEFF') ? text.substring(1) : text;
    final Object? decoded;
    try {
      decoded = const JsonDecoder().convert(normalized);
    } on FormatException catch (e) {
      throw ToolboxCatalogException('工具箱目录不是合法 JSON: ${e.message}');
    }
    return parseMap(_asMap(decoded, '工具箱目录顶层'));
  }

  static ToolboxCatalog parseMap(Map<Object?, Object?> map) {
    final version = map['schemaVersion'];
    if (version is! int || version != kToolboxCatalogSchemaVersion) {
      throw ToolboxCatalogException(
        '不支持的工具箱目录 schemaVersion: $version'
        '(宿主支持 $kToolboxCatalogSchemaVersion)',
      );
    }
    final sourceLabelRaw = map['sourceLabel'];
    if (sourceLabelRaw != null && sourceLabelRaw is! String) {
      throw ToolboxCatalogException('sourceLabel 必须是字符串');
    }
    final sourceLabel =
        sourceLabelRaw is String && sourceLabelRaw.trim().isNotEmpty
        ? sourceLabelRaw.trim()
        : null;

    final categoriesRaw = map['categories'];
    if (categoriesRaw is! List) {
      throw ToolboxCatalogException('工具箱目录缺少 categories 数组');
    }
    final categories = <ToolboxCatalogCategory>[];
    final categoryIds = <String>{};
    for (var i = 0; i < categoriesRaw.length; i++) {
      final raw = _asMap(categoriesRaw[i], 'categories[$i]');
      final id = _requireString(raw, 'id', 'categories[$i] ');
      if (!_categoryIdPattern.hasMatch(id)) {
        throw ToolboxCatalogException('分类 id 不合法: "$id"');
      }
      if (!categoryIds.add(id)) {
        throw ToolboxCatalogException('分类 id 重复: "$id"');
      }
      final title = _requireString(raw, 'title', '分类 "$id" ');
      final description =
          _optionalString(raw, 'description', '分类 "$id" ') ?? '';
      categories.add(
        ToolboxCatalogCategory(id: id, title: title, description: description),
      );
    }

    final toolsRaw = map['tools'];
    if (toolsRaw is! List) {
      throw ToolboxCatalogException('工具箱目录缺少 tools 数组');
    }
    final tools = <ToolboxCatalogTool>[];
    final toolIds = <String>{};
    for (var i = 0; i < toolsRaw.length; i++) {
      final raw = _asMap(toolsRaw[i], 'tools[$i]');
      final id = _requireString(raw, 'id', 'tools[$i] ');
      if (!_toolIdPattern.hasMatch(id)) {
        throw ToolboxCatalogException('工具 id 不合法: "$id"');
      }
      if (!toolIds.add(id)) {
        throw ToolboxCatalogException('工具 id 重复: "$id"');
      }
      final context = '工具 "$id" ';
      final name = _requireString(raw, 'name', context);
      final category = _requireString(raw, 'category', context);
      if (!categoryIds.contains(category)) {
        throw ToolboxCatalogException('工具 "$id" 引用了未声明的分类: "$category"');
      }
      final url = _requireString(raw, 'url', context);
      final uri = Uri.tryParse(url);
      if (uri == null ||
          uri.scheme != 'https' ||
          uri.host.isEmpty ||
          uri.userInfo.isNotEmpty) {
        throw ToolboxCatalogException('工具 "$id" 的 url 必须是有效的 HTTPS 链接: "$url"');
      }
      final summary = _optionalString(raw, 'summary', context) ?? '';
      final detail = _optionalString(raw, 'detail', context) ?? '';
      final risk = _optionalString(raw, 'risk', context);
      final vendor = _optionalString(raw, 'vendor', context);
      final tags = _optionalStringList(raw, 'tags', context);
      final official = _optionalBool(raw, 'official', context) ?? true;
      final openSource = _optionalBool(raw, 'openSource', context) ?? false;
      tools.add(
        ToolboxCatalogTool(
          id: id,
          name: name,
          category: category,
          url: url,
          summary: summary,
          detail: detail,
          risk: risk,
          vendor: vendor,
          tags: List.unmodifiable(tags),
          isOfficialSource: official,
          isOpenSource: openSource,
        ),
      );
    }

    return ToolboxCatalog(
      categories: List.unmodifiable(categories),
      tools: List.unmodifiable(tools),
      sourceLabel: sourceLabel,
    );
  }
}

/// 一个插件的已加载目录 + 来源徽标信息。
class ToolboxPluginCatalog {
  const ToolboxPluginCatalog({required this.source, required this.catalog});

  final ToolboxCatalogSource source;
  final ToolboxCatalog catalog;

  /// 读取插件目录内 [catalogPath](相对路径,已由清单校验)并解析。
  /// 任何问题都抛出 [ToolboxCatalogException],不抛出其它异常。
  static ToolboxPluginCatalog load({
    required Directory pluginDirectory,
    required String pluginId,
    required String pluginName,
    required String catalogPath,
  }) {
    if (!isSafePluginRelativePath(catalogPath)) {
      throw ToolboxCatalogException('工具箱目录路径必须是插件目录内的相对路径: "$catalogPath"');
    }
    final file = File(joinPluginPath(pluginDirectory.path, catalogPath));
    if (!file.existsSync()) {
      throw ToolboxCatalogException('工具箱目录文件不存在: $catalogPath');
    }
    final String text;
    try {
      text = file.readAsStringSync();
    } on FileSystemException catch (e) {
      throw ToolboxCatalogException('无法读取工具箱目录文件: ${e.message}');
    } on FormatException {
      throw ToolboxCatalogException('工具箱目录文件不是合法的 UTF-8 文本');
    }
    final catalog = ToolboxCatalog.parseJsonText(text);
    return ToolboxPluginCatalog(
      source: ToolboxCatalogSource(
        pluginId: pluginId,
        pluginName: pluginName,
        badge: catalog.sourceLabel ?? pluginName,
      ),
      catalog: catalog,
    );
  }
}

Map<Object?, Object?> _asMap(Object? raw, String what) {
  if (raw is! Map) {
    throw ToolboxCatalogException('$what 必须是对象');
  }
  return raw.cast<Object?, Object?>();
}

String _requireString(Map<Object?, Object?> map, String key, String context) {
  final value = map[key];
  if (value is String && value.trim().isNotEmpty) return value.trim();
  throw ToolboxCatalogException('$context缺少或非法字段 "$key"');
}

String? _optionalString(Map<Object?, Object?> map, String key, String context) {
  final value = map[key];
  if (value == null) return null;
  if (value is! String) {
    throw ToolboxCatalogException('$context字段 "$key" 必须是字符串');
  }
  final trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}

bool? _optionalBool(Map<Object?, Object?> map, String key, String context) {
  final value = map[key];
  if (value == null) return null;
  if (value is! bool) {
    throw ToolboxCatalogException('$context字段 "$key" 必须是布尔值');
  }
  return value;
}

List<String> _optionalStringList(
  Map<Object?, Object?> map,
  String key,
  String context,
) {
  final value = map[key];
  if (value == null) return const <String>[];
  if (value is! List) {
    throw ToolboxCatalogException('$context字段 "$key" 必须是字符串数组');
  }
  final result = <String>[];
  for (final item in value) {
    if (item is! String) {
      throw ToolboxCatalogException('$context字段 "$key" 必须是字符串数组');
    }
    final trimmed = item.trim();
    if (trimmed.isNotEmpty) result.add(trimmed);
  }
  return result;
}
