import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'app_logger.dart';
import 'app_version.dart';

/// 更新检查结果。
class UpdateCheckResult {
  const UpdateCheckResult({
    required this.currentVersion,
    required this.latestVersion,
    required this.isNewer,
    required this.source,
    this.notes,
    this.downloadUrl,
    this.releaseUrl,
    this.skipped = false,
  });

  final String currentVersion;
  final String latestVersion;
  final bool isNewer;

  /// 结果来自哪个源：`feiyang`（官网清单）或 `github`（Releases API）。
  final String source;
  final String? notes;

  /// 安装包下载直链（HTTPS）；可能为空，此时 UI 只给发布页链接。
  final String? downloadUrl;
  final String? releaseUrl;

  /// 用户曾点过「跳过此版本」。
  final bool skipped;
}

/// 检查状态。
enum UpdateCheckPhase { idle, checking, upToDate, available, failed }

/// 应用内检查更新服务（飞扬官网 + GitHub Releases 双源）。
///
/// 只发版本查询请求（不含任何个人信息），发现新版本后由 UI 引导用户去下载页
/// 手动下载安装；宿主不自替换文件。隐私与双源口径见 ADR-021。
class UpdateService extends ChangeNotifier {
  UpdateService({http.Client? client}) : _client = client ?? http.Client();

  static const _kAutoCheck = 'update.autoCheck';
  static const _kLastCheckedAt = 'update.lastCheckedAt';
  static const _kSkippedVersion = 'update.skippedVersion';

  /// 官网更新清单（发布新版时随 `/dl/` 一起部署，字段见协议文档 ROADMAP 记录）。
  static const feiyangManifestUrl =
      'https://pet.feiyang.ac.cn/dl/latest.json';

  /// GitHub Releases（匿名 API，限流时静默降级到另一源）。
  static const githubLatestUrl =
      'https://api.github.com/repos/gkxqh/Feiyang_pet/releases/latest';

  static const _requestTimeout = Duration(seconds: 10);

  /// 两次自动检查的最小间隔。
  static const autoCheckInterval = Duration(hours: 24);

  final http.Client _client;

  bool? _autoCheck;
  bool _checking = false;
  bool _autoCheckRan = false;
  UpdateCheckResult? _lastResult;
  String? _lastError;
  DateTime? _lastCheckedAt;

  static const runTimeout = _requestTimeout;

  bool get checking => _checking;
  UpdateCheckResult? get lastResult => _lastResult;
  String? get lastError => _lastError;
  DateTime? get lastCheckedAt => _lastCheckedAt;

  bool get autoCheck => _autoCheck ?? true;

  UpdateCheckPhase phaseOf({required bool manual}) {
    if (_checking) return UpdateCheckPhase.checking;
    final result = _lastResult;
    if (result == null) {
      return manual && _lastError != null
          ? UpdateCheckPhase.failed
          : UpdateCheckPhase.idle;
    }
    if (result.isNewer) return UpdateCheckPhase.available;
    return UpdateCheckPhase.upToDate;
  }

  bool get autoCheckLoaded => _autoCheck != null;

  /// 读取持久化状态（自动检查开关、上次检查时间、跳过的版本）。
  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    _autoCheck = prefs.getBool(_kAutoCheck) ?? true;
    final ms = prefs.getInt(_kLastCheckedAt);
    _lastCheckedAt = ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
    notifyListeners();
  }

  Future<void> setAutoCheck(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kAutoCheck, enabled);
    _autoCheck = enabled;
    notifyListeners();
  }

  /// 用户点「跳过此版本」。
  Future<void> skipVersion(String version) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kSkippedVersion, version);
    final result = _lastResult;
    if (result != null && result.latestVersion == version) {
      _lastResult = UpdateCheckResult(
        currentVersion: result.currentVersion,
        latestVersion: result.latestVersion,
        isNewer: result.isNewer,
        source: result.source,
        notes: result.notes,
        downloadUrl: result.downloadUrl,
        releaseUrl: result.releaseUrl,
        skipped: true,
      );
      notifyListeners();
    }
  }

  String? get skippedVersion {
    final result = _lastResult;
    return result?.skipped == true ? result!.latestVersion : null;
  }

  /// 启动时的自动检查：开关开启、距上次检查 ≥ [autoCheckInterval]、本会话未查过
  /// 才发请求；任何失败都静默（只记日志），不打扰用户。
  Future<UpdateCheckResult?> maybeAutoCheck() async {
    if (_autoCheckRan) return null;
    _autoCheckRan = true;
    if (_autoCheck == false) {
      AppLogger.logError(
        'UpdateService',
        '自动检查更新已关闭，跳过启动检查',
        null,
      );
      return null;
    }
    final last = _lastCheckedAt;
    if (last != null &&
        DateTime.now().difference(last) < autoCheckInterval) {
      return null;
    }
    try {
      return await checkForUpdate(manual: false);
    } catch (_) {
      return null; // checkForUpdate 内部已兜底，这里再保险一层。
    }
  }

  /// 双源检查更新。manual=true 时失败会置 [lastError] 供 UI 展示；
  /// 自动模式下失败静默（只记日志）。
  Future<UpdateCheckResult?> checkForUpdate({bool manual = false}) async {
    if (_checking) return null;
    _checking = true;
    _lastError = null;
    notifyListeners();

    try {
      final results = await Future.wait([
        _fetchFeiyang().onError((_, __) => null),
        _fetchGitHub().onError((_, __) => null),
      ]);
      final candidates = results.whereType<UpdateCheckResult>().toList();

      UpdateCheckResult? best;
      for (final candidate in candidates) {
        if (best == null ||
            compareVersions(candidate.latestVersion, best.latestVersion) > 0) {
          best = candidate;
        }
      }

      if (best == null) {
        final message =
            '检查更新失败，请稍后重试，或前往 GitHub Releases 页面查看最新版本。';
        if (manual) _lastError = message;
        AppLogger.logError('UpdateService', message, null);
        _lastCheckedAt = DateTime.now();
        await _persistLastCheckedAt();
        return null;
      }


      final skipped =
          best.isNewer && best.latestVersion == await _loadSkippedVersion();
      _lastResult = UpdateCheckResult(
        currentVersion: best.currentVersion,
        latestVersion: best.latestVersion,
        isNewer: best.isNewer,
        source: best.source,
        notes: best.notes,
        downloadUrl: best.downloadUrl,
        releaseUrl: best.releaseUrl,
        skipped: skipped,
      );
      _lastCheckedAt = DateTime.now();
      await _persistLastCheckedAt();
      if (manual && !best.isNewer) {
        _lastError = null;
      }
      return _lastResult;
    } finally {
      _checking = false;
      notifyListeners();
    }
  }

  Future<String?> _loadSkippedVersion() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_kSkippedVersion);
  }

  Future<void> _persistLastCheckedAt() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(
      _kLastCheckedAt,
      DateTime.now().millisecondsSinceEpoch,
    );
  }

  /// 官网源：`/dl/latest.json`。
  Future<UpdateCheckResult?> _fetchFeiyang() async {
    final response = await _client
        .get(Uri.parse(feiyangManifestUrl))
        .timeout(_requestTimeout);
    if (response.statusCode != 200) return null;
    var text = utf8.decode(response.bodyBytes, allowMalformed: true);
    // 防御：个别工具链会写出带 BOM 的 UTF-8，剥掉再解析。
    if (text.startsWith('\uFEFF')) text = text.substring(1);
    final body = jsonDecode(text);
    if (body is! Map) return null;
    final version = '${body['version'] ?? ''}'.trim();
    if (version.isEmpty) return null;
    return _buildResult(
      latestVersion: version,
      source: 'feiyang',
      notes: '${body['notes'] ?? ''}'.trim(),
      downloadUrl: '${body['setupUrl'] ?? ''}'.trim(),
      releaseUrl: 'https://github.com/gkxqh/Feiyang_pet/releases',
    );
  }

  /// GitHub 源：Releases latest API。
  Future<UpdateCheckResult?> _fetchGitHub() async {
    final response = await _client.get(
      Uri.parse(githubLatestUrl),
      headers: {'Accept': 'application/vnd.github+json'},
    );
    // 匿名额度 60 次/小时/IP：403/429 视为源不可用，静默降级。
    if (response.statusCode == 403 || response.statusCode == 429) return null;
    if (response.statusCode != 200) return null;
    final body = jsonDecode(utf8.decode(response.bodyBytes));
    if (body is! Map) return null;
    if (body['draft'] == true || body['prerelease'] == true) return null;
    final tag = '${body['tag_name'] ?? ''}'.trim();
    final version = tag.startsWith('v') ? tag.substring(1) : tag;
    if (version.isEmpty) return null;

    String? setupUrl;
    final assets = body['assets'];
    if (assets is List) {
      for (final asset in assets) {
        if (asset is Map &&
            '${asset['name']}'.contains('-windows-x64-Setup.exe')) {
          setupUrl = '${asset['browser_download_url'] ?? ''}';
          break;
        }
      }
    }
    return _buildResult(
      latestVersion: version,
      source: 'github',
      notes: '${body['body'] ?? ''}'.trim(),
      downloadUrl: setupUrl,
      releaseUrl: 'https://github.com/gkxqh/Feiyang_pet/releases/latest',
    );
  }


  /// 汇总两个源的结果并生成统一的结果对象。
  UpdateCheckResult _buildResult({
    required String latestVersion,
    required String source,
    required String notes,
    String? downloadUrl,
    required String releaseUrl,
  }) {
    final current = appVersionRaw.trim();
    final isNewer = compareVersions(latestVersion, current) > 0;
    return UpdateCheckResult(
      currentVersion: current,
      latestVersion: latestVersion,
      isNewer: isNewer,
      source: source,
      notes: notes.isEmpty ? null : notes,
      downloadUrl: (downloadUrl == null || downloadUrl.isEmpty)
          ? null
          : downloadUrl,
      releaseUrl: releaseUrl,
    );
  }

  @override
  void dispose() {
    _client.close();
    super.dispose();
  }
}

/// 语义化版本比较：忽略 `v` 前缀与 `+build` 后缀，按 `.` 分段数字逐段比较；
/// 段数不齐补 0；某段非纯数字时按字符串比较兜底。
/// 返回 >0 表示 [a] 更新，<0 表示 [b] 更新，0 表示相同。
int compareVersions(String a, String b) {
  final pa = _versionParts(a);
  final pb = _versionParts(b);
  final len = pa.length > pb.length ? pa.length : pb.length;
  for (var i = 0; i < len; i++) {
    final sa = i < pa.length ? pa[i] : '0';
    final sb = i < pb.length ? pb[i] : '0';
    final na = int.tryParse(sa);
    final nb = int.tryParse(sb);
    int cmp;
    if (na != null && nb != null) {
      cmp = na.compareTo(nb);
    } else {
      cmp = sa.compareTo(sb);
    }
    if (cmp != 0) return cmp;
  }
  return 0;
}

List<String> _versionParts(String version) {
  var v = version.trim();
  if (v.startsWith('v')) v = v.substring(1);
  final plus = v.indexOf('+');
  if (plus >= 0) v = v.substring(0, plus);
  return v.split('.').map((s) => s.trim()).toList();
}
