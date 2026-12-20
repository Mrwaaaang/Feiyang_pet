/// 更新与 DLC 流程中可直接展示给用户的异常。
class UpdateException implements Exception {
  const UpdateException(this.message);

  final String message;

  @override
  String toString() => message;
}

String _requireString(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is! String || value.trim().isEmpty) {
    throw UpdateException('清单缺少字段 $key。');
  }
  return value;
}

int _requirePositiveInt(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is! num || value.toInt() <= 0) {
    throw UpdateException('清单字段 $key 必须为正整数。');
  }
  return value.toInt();
}

String _requireSha256(Map<String, dynamic> json, String key) {
  final value = _requireString(json, key).toLowerCase();
  if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(value)) {
    throw UpdateException('清单字段 $key 不是有效的 SHA-256。');
  }
  return value;
}

Map<String, dynamic> _requireMap(Object? value, String what) {
  if (value is! Map) {
    throw UpdateException('$what 格式无效。');
  }
  return Map<String, dynamic>.from(value);
}

List<Map<String, dynamic>> _optionalMapList(Object? value, String what) {
  if (value == null) return const [];
  if (value is! List) throw UpdateException('$what 格式无效。');
  return [for (final item in value) _requireMap(item, what)];
}

/// 下载产物的地址与完整性信息；[url] 可以是绝对 URL 或相对服务器根路径。
class ArtifactRef {
  const ArtifactRef({
    required this.url,
    required this.sha256,
    required this.size,
  });

  factory ArtifactRef.fromJson(Map<String, dynamic> json) {
    return ArtifactRef(
      url: _requireString(json, 'url'),
      sha256: _requireSha256(json, 'sha256'),
      size: _requirePositiveInt(json, 'size'),
    );
  }

  final String url;
  final String sha256;
  final int size;

  Map<String, dynamic> toJson() => {'url': url, 'sha256': sha256, 'size': size};
}

/// 应用热更新清单。
class AppUpdateManifest {
  const AppUpdateManifest({
    required this.version,
    required this.build,
    required this.minSupportedBuild,
    required this.publishedAt,
    required this.notes,
    required this.package,
  });

  factory AppUpdateManifest.fromJson(Map<String, dynamic> json) {
    final notesValue = json['notes'];
    if (notesValue != null && notesValue is! List) {
      throw const UpdateException('更新说明格式无效。');
    }
    final notes = <String>[
      if (notesValue is List)
        for (final line in notesValue)
          if (line is String) line,
    ];
    return AppUpdateManifest(
      version: _requireString(json, 'version'),
      build: _requirePositiveInt(json, 'build'),
      minSupportedBuild: (json['minSupportedBuild'] as num?)?.toInt() ?? 0,
      publishedAt: (json['publishedAt'] as String?) ?? '',
      notes: notes,
      package: ArtifactRef.fromJson(_requireMap(json['package'], '更新包')),
    );
  }

  final String version;
  final int build;
  final int minSupportedBuild;
  final String publishedAt;
  final List<String> notes;
  final ArtifactRef package;
}

class DlcToolRef {
  const DlcToolRef({
    required this.toolId,
    required this.name,
    required this.executable,
  });

  factory DlcToolRef.fromJson(Map<String, dynamic> json) {
    return DlcToolRef(
      toolId: _requireString(json, 'toolId'),
      name: _requireString(json, 'name'),
      executable: _requireString(json, 'executable'),
    );
  }

  final String toolId;
  final String name;

  /// 资源包目录内的相对路径，统一用 `/` 分隔。
  final String executable;

  Map<String, dynamic> toJson() => {
    'toolId': toolId,
    'name': name,
    'executable': executable,
  };
}

/// 聊天模型包内的一种推理运行时（按 CPU 架构和 CPU/Vulkan 后端区分）。
class ChatRuntimeRef {
  const ChatRuntimeRef({
    required this.id,
    required this.arch,
    required this.backend,
    required this.serverExe,
    required this.label,
  });

  factory ChatRuntimeRef.fromJson(Map<String, dynamic> json) {
    final arch = _requireString(json, 'arch');
    final backend = _requireString(json, 'backend');
    if (arch != 'x64' && arch != 'arm64') {
      throw UpdateException('聊天运行时架构无效：$arch');
    }
    if (backend != 'cpu' && backend != 'vulkan') {
      throw UpdateException('聊天运行时后端无效：$backend');
    }
    return ChatRuntimeRef(
      id: _requireString(json, 'id'),
      arch: arch,
      backend: backend,
      serverExe: _requireString(json, 'serverExe'),
      label: (json['label'] as String?)?.trim().isNotEmpty == true
          ? (json['label'] as String).trim()
          : '$arch $backend',
    );
  }

  final String id;
  final String arch;
  final String backend;
  final String serverExe;
  final String label;

  bool get isVulkan => backend == 'vulkan';

  Map<String, dynamic> toJson() => {
    'id': id,
    'arch': arch,
    'backend': backend,
    'serverExe': serverExe,
    'label': label,
  };
}

/// 聊天模型 DLC 的推理参数与包内文件，全部为相对 DLC 安装目录的路径。
class DlcChatSpec {
  const DlcChatSpec({
    required this.modelId,
    required this.runtime,
    required this.quantization,
    required this.contextLength,
    required this.supportsVision,
    required this.serverExe,
    required this.modelFile,
    required this.mmprojFile,
    required this.license,
    this.runtimes = const [],
  });

  factory DlcChatSpec.fromJson(Map<String, dynamic> json) {
    final context = json['contextLength'];
    if (context is! num || context.toInt() < 512 || context.toInt() > 32768) {
      throw const UpdateException('模型上下文长度无效。');
    }
    final mmproj = (json['mmprojFile'] as String?)?.trim();
    final serverExe = _requireString(json, 'serverExe');
    final runtimes = [
      for (final item in _optionalMapList(json['runtimes'], '聊天运行时列表'))
        ChatRuntimeRef.fromJson(item),
    ];
    if (runtimes.isEmpty) {
      // 兼容 0.4.0 的旧清单：只有一个 x64 CPU 运行时。
      runtimes.add(
        ChatRuntimeRef(
          id: 'x64-cpu',
          arch: 'x64',
          backend: 'cpu',
          serverExe: serverExe,
          label: 'x64 CPU',
        ),
      );
    }
    return DlcChatSpec(
      modelId: _requireString(json, 'modelId'),
      runtime: _requireString(json, 'runtime'),
      quantization: _requireString(json, 'quantization'),
      contextLength: context.toInt(),
      supportsVision: json['supportsVision'] == true,
      serverExe: serverExe,
      modelFile: _requireString(json, 'modelFile'),
      mmprojFile: (mmproj == null || mmproj.isEmpty) ? null : mmproj,
      license: (json['license'] as String?) ?? '',
      runtimes: runtimes,
    );
  }

  final String modelId;
  final String runtime;
  final String quantization;
  final int contextLength;

  /// 官方 Gemma 3 1B 为纯文本模型；只有清单声明支持时才发送图片。
  final bool supportsVision;
  final String serverExe;
  final String modelFile;
  final String? mmprojFile;
  final String license;
  final List<ChatRuntimeRef> runtimes;

  Map<String, dynamic> toJson() => {
    'modelId': modelId,
    'runtime': runtime,
    'quantization': quantization,
    'contextLength': contextLength,
    'supportsVision': supportsVision,
    'serverExe': serverExe,
    'modelFile': modelFile,
    'mmprojFile': mmprojFile,
    'license': license,
    'runtimes': [for (final runtime in runtimes) runtime.toJson()],
  };
}

/// 一个可在线下载安装的 DLC 资源包：图吧工具包或本地聊天模型包。
class DlcPack {
  const DlcPack({
    required this.id,
    required this.name,
    required this.version,
    required this.category,
    required this.description,
    required this.size,
    required this.sha256,
    required this.url,
    required this.tools,
    this.kind = 'tool',
    this.chat,
  });

  factory DlcPack.fromJson(Map<String, dynamic> json) {
    final id = _requireString(json, 'id');
    if (!RegExp(r'^[a-z0-9][a-z0-9._-]{1,48}$').hasMatch(id)) {
      throw UpdateException('资源包 ID 无效：$id');
    }
    return DlcPack(
      id: id,
      name: _requireString(json, 'name'),
      version: _requireString(json, 'version'),
      category: _requireString(json, 'category'),
      description: (json['description'] as String?) ?? '',
      size: _requirePositiveInt(json, 'size'),
      sha256: _requireSha256(json, 'sha256'),
      url: _requireString(json, 'url'),
      tools: [
        for (final item in _optionalMapList(json['tools'], '资源包工具列表'))
          DlcToolRef.fromJson(item),
      ],
      kind: (json['kind'] as String?)?.trim().isNotEmpty == true
          ? (json['kind'] as String).trim()
          : 'tool',
      chat: json['chat'] == null
          ? null
          : DlcChatSpec.fromJson(_requireMap(json['chat'], '聊天模型配置')),
    );
  }

  final String id;
  final String name;
  final String version;

  /// 对应 [ToolboxCategory.name]，用于把资源包挂到现有工具分类页。
  final String category;
  final String description;
  final int size;
  final String sha256;
  final String url;
  final List<DlcToolRef> tools;
  final String kind;
  final DlcChatSpec? chat;

  bool get isChatModel => kind == 'chat_model' && chat != null;

  ArtifactRef get artifact => ArtifactRef(url: url, sha256: sha256, size: size);

  DlcToolRef? toolFor(String toolId) {
    for (final tool in tools) {
      if (tool.toolId == toolId) return tool;
    }
    return null;
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'version': version,
    'category': category,
    'description': description,
    'size': size,
    'sha256': sha256,
    'url': url,
    'tools': [for (final tool in tools) tool.toJson()],
    if (kind != 'tool') 'kind': kind,
    if (chat != null) 'chat': chat!.toJson(),
  };
}

class DlcCatalog {
  const DlcCatalog({required this.version, required this.packs});

  factory DlcCatalog.fromJson(Map<String, dynamic> json) {
    return DlcCatalog(
      version: _requireString(json, 'catalogVersion'),
      packs: [
        for (final item in _optionalMapList(json['packs'], '资源包目录'))
          DlcPack.fromJson(item),
      ],
    );
  }

  final String version;
  final List<DlcPack> packs;

  List<DlcPack> get toolPacks => [
    for (final pack in packs)
      if (!pack.isChatModel) pack,
  ];

  List<DlcPack> get chatPacks => [
    for (final pack in packs)
      if (pack.isChatModel) pack,
  ];
}

/// 规范化更新服务器地址；本地 Win10 服务器允许 HTTP，但禁止带账号信息或非
/// http(s) 协议，也去掉末尾斜杠，便于安全地拼接 `/api/...`。
Uri normalizeUpdateServerUrl(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) {
    throw const UpdateException('请先填写更新服务器地址。');
  }
  final withScheme = trimmed.contains('://') ? trimmed : 'http://$trimmed';
  final parsed = Uri.tryParse(withScheme);
  if (parsed == null ||
      !(parsed.scheme == 'http' || parsed.scheme == 'https') ||
      parsed.host.isEmpty ||
      parsed.userInfo.isNotEmpty) {
    throw const UpdateException(
      '更新服务器地址无效，应类似 https://feiyangup.misakamikoto.com.cn',
    );
  }
  final normalizedPath = parsed.path.replaceAll(RegExp(r'/+$'), '');
  return Uri(
    scheme: parsed.scheme,
    host: parsed.host,
    port: parsed.hasPort ? parsed.port : null,
    path: normalizedPath,
  );
}

String formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  if (bytes >= 1024 * 1024 * 1024) {
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}
