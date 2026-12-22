import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

/// 通用联网搜索的单条来源。
class WebSearchResult {
  const WebSearchResult({
    required this.title,
    required this.url,
    this.snippet = '',
  });

  final String title;
  final String url;
  final String snippet;
}

/// 一次联网搜索的结果/降级信息；搜索失败不阻断本地回答。
class WebSearchOutcome {
  const WebSearchOutcome({
    this.searched = false,
    this.query = '',
    this.provider = '',
    this.results = const <WebSearchResult>[],
    this.context = '',
    this.sources = '',
    this.reason = '',
    this.error,
    this.directAnswer = '',
  });

  final bool searched;
  final String query;
  final String provider;
  final List<WebSearchResult> results;

  /// 注入 system 提示词的可审计来源资料。
  final String context;

  /// 回答末尾展示的来源列表。
  final String sources;
  final String reason;
  final String? error;
  /// 天气结构化实时数据或缺少城市的澄清：直接展示，不交给小模型生成。
  final String directAnswer;
}

/// 聊天前联网搜索的抽象边界：独立窗口与宿主插件模式可替换、测试可注入假实现。
abstract class ChatWebSearch {
  Future<WebSearchOutcome> searchForMessage(String message);
}

/// 定位随主程序/聊天插件分发的通用桥接组件（联网搜索与多模态图片转换共用）。
String? resolveChatBridge({String? explicitPath}) {
  final candidates = <String>[];
  final explicit = explicitPath ?? Platform.environment['FEIYANG_CHAT_BRIDGE'];
  if (explicit != null && explicit.trim().isNotEmpty) {
    candidates.add(explicit.trim());
  }
  final exeDir = File(Platform.resolvedExecutable).parent.path;
  final envDir = Platform.environment['FEIYANG_CHAT_PLUGIN_DIR'];
  if (envDir != null && envDir.trim().isNotEmpty) {
    candidates.add(p.join(envDir.trim(), 'feiyang_chat_bridge.exe'));
  }
  candidates.add(p.join(exeDir, 'feiyang_chat_bridge.exe'));
  candidates.add(p.join(exeDir, '..', 'feiyang_chat_bridge.exe'));
  candidates.add(p.join(exeDir, '..', '..', 'feiyang_chat_bridge.exe'));
  for (final path in candidates) {
    if (File(path).existsSync()) return File(path).absolute.path;
  }
  return null;
}

/// 通过聊天插件的通用搜索组件（feiyang_chat_bridge.exe --search-for-chat）执行搜索。
///
/// 搜索提供方（Bing/DuckDuckGo/SearXNG/Tavily/Brave）、触发策略、结果数等都由
/// `%APPDATA%\feiyang\Feiyang Pet\chat_search.json` 或环境变量统一配置；
/// 与本地模型无关（不依赖模型 tool calling），Dart 端只负责调用与展示。
class BridgeWebSearch implements ChatWebSearch {
  BridgeWebSearch({String? bridgePath, this.timeout = const Duration(seconds: 45)})
    : _bridgePath = bridgePath;

  final String? _bridgePath;
  final Duration timeout;

  String? resolveBridge() => resolveChatBridge(explicitPath: _bridgePath);

  @override
  Future<WebSearchOutcome> searchForMessage(String message) async {
    if (message.trim().isEmpty) return const WebSearchOutcome(reason: 'empty');
    final bridge = resolveBridge();
    if (bridge == null) {
      // 开发态独立窗口（未随插件包分发桥接组件）静默降级为不联网，不影响本地对话。
      return const WebSearchOutcome(reason: 'bridge_missing');
    }
    try {
      final result = await Process.run(
        bridge,
        <String>['--search-for-chat', message],
        workingDirectory: File(bridge).parent.path,
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
        runInShell: false,
      ).timeout(timeout);
      final stdout = (result.stdout ?? '').toString().trim();
      if (stdout.isEmpty) {
        return WebSearchOutcome(
          error: '搜索组件没有返回结果（退出码 ${result.exitCode}）。',
        );
      }
      final lines = stdout.split(RegExp(r'\r?\n')).where((line) => line.trim().isNotEmpty).toList();
      final decoded = jsonDecode(lines.last);
      if (decoded is! Map) {
        return const WebSearchOutcome(error: '搜索组件返回格式无效。');
      }
      return _parseOutcome(Map<String, dynamic>.from(decoded));
    } on TimeoutException {
      return const WebSearchOutcome(error: '联网搜索超时，请稍后重试。');
    } catch (error) {
      return WebSearchOutcome(error: '联网搜索失败：$error');
    }
  }

  WebSearchOutcome _parseOutcome(Map<String, dynamic> json) {
    final rawResults = json['results'];
    final results = <WebSearchResult>[];
    if (rawResults is List) {
      for (final item in rawResults) {
        if (item is Map) {
          final title = item['title'];
          final url = item['url'];
          if (title is String && url is String) {
            results.add(
              WebSearchResult(
                title: title,
                url: url,
                snippet: item['snippet'] is String ? item['snippet'] as String : '',
              ),
            );
          }
        }
      }
    }
    return WebSearchOutcome(
      searched: json['searched'] == true,
      query: json['query'] is String ? json['query'] as String : '',
      provider: json['provider'] is String ? json['provider'] as String : '',
      results: results,
      context: json['context'] is String ? json['context'] as String : '',
      sources: json['sources'] is String ? json['sources'] as String : '',
      reason: json['reason'] is String ? json['reason'] as String : '',
      error: json['error'] is String ? json['error'] as String : null,
      directAnswer: json['direct_answer'] is String ? json['direct_answer'] as String : '',
    );
  }
}
