import '../plugins/toolbox_catalog.dart';
import 'toolbox_models.dart';
import 'toolbox_service.dart';

/// 工具箱界面实际渲染的分类:内置分类 + 已启用插件目录贡献的分类。
class ToolboxDirectoryCategory {
  const ToolboxDirectoryCategory({
    required this.id,
    required this.title,
    required this.description,
    this.builtIn = false,
  });

  /// 内置分类为枚举名(`system`/`software`…),插件分类为目录声明的 id。
  final String id;
  final String title;
  final String description;
  final bool builtIn;
}

/// 工具箱界面实际渲染的条目:内置 [ToolboxItem] 或插件目录条目。
class ToolboxDirectoryEntry {
  const ToolboxDirectoryEntry({
    required this.id,
    required this.name,
    required this.categoryId,
    required this.description,
    required this.detail,
    required this.officialUrl,
    this.downloadUrl,
    this.isOpenSource = false,
    this.isOfficialSource = true,
    this.tags = const <String>[],
    this.vendor,
    this.risk,
    this.source,
  });

  final String id;
  final String name;
  final String categoryId;
  final String description;
  final String detail;
  final String officialUrl;
  final String? downloadUrl;
  final bool isOpenSource;
  final bool isOfficialSource;
  final List<String> tags;
  final String? vendor;

  /// 插件目录给的风险提示;内置条目没有。
  final String? risk;

  /// 插件来源;内置条目为 null。
  final ToolboxCatalogSource? source;

  bool get isFromPlugin => source != null;
}

/// 合并内置工具目录与插件目录后的只读视图(不缓存,按需从核心目录 + 已加载插件目录构建)。
///
/// 合并规则:
/// - 内置分类保持原顺序;插件分类 id 与内置相同则并入内置分类,新 id 按插件 id
///   字典序追加;重复的新分类先到先得。
/// - 条目顺序为内置条目在前,其后按插件 id 字典序、目录内顺序追加。
/// - 工具 id 重复时内置优先;插件之间按上述顺序先到先得(确定性去重)。
class ToolboxDirectory {
  ToolboxDirectory._(this.categories, this.items);

  factory ToolboxDirectory.fromCatalogs(List<ToolboxPluginCatalog> catalogs) {
    final categories = <ToolboxDirectoryCategory>[
      for (final category in ToolboxCategory.values)
        ToolboxDirectoryCategory(
          id: category.name,
          title: category.label,
          description: category.description,
          builtIn: true,
        ),
    ];
    final categoryIds = <String>{
      for (final category in categories) category.id,
    };
    final items = <ToolboxDirectoryEntry>[
      for (final item in ToolboxService.items) _fromBuiltIn(item),
    ];
    final seenToolIds = <String>{for (final item in items) item.id};

    final ordered = List<ToolboxPluginCatalog>.of(catalogs)
      ..sort((a, b) => a.source.pluginId.compareTo(b.source.pluginId));
    for (final pluginCatalog in ordered) {
      for (final category in pluginCatalog.catalog.categories) {
        if (categoryIds.add(category.id)) {
          categories.add(
            ToolboxDirectoryCategory(
              id: category.id,
              title: category.title,
              description: category.description,
            ),
          );
        }
      }
      for (final tool in pluginCatalog.catalog.tools) {
        if (!seenToolIds.add(tool.id)) continue;
        items.add(
          ToolboxDirectoryEntry(
            id: tool.id,
            name: tool.name,
            categoryId: tool.category,
            description: tool.summary,
            detail: tool.detail,
            officialUrl: tool.url,
            isOpenSource: tool.isOpenSource,
            isOfficialSource: tool.isOfficialSource,
            tags: tool.tags,
            vendor: tool.vendor,
            risk: tool.risk,
            source: pluginCatalog.source,
          ),
        );
      }
    }
    return ToolboxDirectory._(
      List.unmodifiable(categories),
      List.unmodifiable(items),
    );
  }

  final List<ToolboxDirectoryCategory> categories;
  final List<ToolboxDirectoryEntry> items;

  ToolboxDirectoryCategory? categoryById(String id) {
    for (final category in categories) {
      if (category.id == id) return category;
    }
    return null;
  }

  List<ToolboxDirectoryEntry> itemsFor(String categoryId) =>
      items.where((item) => item.categoryId == categoryId).toList();

  /// 搜索名称、用途、详情、分类标题、标签、厂商与来源徽标/插件名。
  List<ToolboxDirectoryEntry> search(String query) {
    final normalized = query.trim().toLowerCase();
    if (normalized.isEmpty) return items;
    final titles = <String, String>{
      for (final category in categories) category.id: category.title,
    };
    return items.where((item) {
      final haystack = <String>[
        item.name,
        item.description,
        item.detail,
        titles[item.categoryId] ?? '',
        ...item.tags,
        if (item.vendor != null) item.vendor!,
        if (item.source != null) ...[
          item.source!.pluginName,
          item.source!.badge,
        ],
      ];
      return haystack.any((text) => text.toLowerCase().contains(normalized));
    }).toList();
  }

  static ToolboxDirectoryEntry _fromBuiltIn(ToolboxItem item) {
    return ToolboxDirectoryEntry(
      id: item.id,
      name: item.name,
      categoryId: item.category.name,
      description: item.description,
      detail: item.detail,
      officialUrl: item.officialUrl,
      downloadUrl: item.downloadUrl,
      isOpenSource: item.isOpenSource,
      isOfficialSource: item.isOfficialSource,
      tags: item.tags,
    );
  }
}
