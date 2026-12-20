import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../core/app_version.dart';
import '../core/window_service.dart';
import '../providers/config_provider.dart';
import '../toolbox/toolbox_models.dart';
import 'update_models.dart';
import 'update_service.dart';

enum UpdatePhase {
  idle,
  checking,
  upToDate,
  available,
  downloading,
  readyToApply,
  applying,
  error,
}

enum DlcTaskPhase { idle, downloading, installing, error }

class DlcTaskState {
  const DlcTaskState({
    this.phase = DlcTaskPhase.idle,
    this.progress = 0,
    this.message,
  });

  final DlcTaskPhase phase;
  final double progress;
  final String? message;
}

/// 持久存在于面板 Tab 之外的应用更新与 DLC 状态。
///
/// 网络请求只在用户点击检查/刷新/下载时发生；清单签名、文件哈希和解包校验
/// 全部由 [UpdateService] 完成。
class UpdateCenter extends ChangeNotifier {
  UpdateCenter({
    required ConfigProvider config,
    UpdateService? service,
    Future<UpdateService> Function()? serviceFactory,
  }) : _config = config,
       _service = service,
       _serviceFactory = serviceFactory,
       _currentVersion = service?.currentVersion ?? kAppVersion,
       _currentBuild = service?.currentBuild ?? kAppBuild;

  final ConfigProvider _config;
  UpdateService? _service;
  final Future<UpdateService> Function()? _serviceFactory;
  Future<UpdateService>? _serviceFuture;
  Future<void>? _initializeFuture;
  bool _initialized = false;

  String _currentVersion;
  int _currentBuild;
  AppUpdateManifest? _availableUpdate;
  StagedUpdate? _stagedUpdate;
  UpdatePhase _updatePhase = UpdatePhase.idle;
  String? _updateMessage;
  double _updateProgress = 0;
  bool _hasCheckedUpdate = false;

  DlcCatalog? _dlcCatalog;
  bool _loadingDlcCatalog = false;
  String? _dlcMessage;
  List<InstalledDlcPack> _installedPacks = const [];
  final Map<String, DlcTaskState> _dlcTasks = {};

  String get serverUrl => _config.updateServerUrl;
  String get currentVersion => _currentVersion;
  int get currentBuild => _currentBuild;
  AppUpdateManifest? get availableUpdate => _availableUpdate;
  StagedUpdate? get stagedUpdate => _stagedUpdate;
  UpdatePhase get updatePhase => _updatePhase;
  String? get updateMessage => _updateMessage;
  double get updateProgress => _updateProgress;
  bool get hasCheckedUpdate => _hasCheckedUpdate;

  DlcCatalog? get dlcCatalog => _dlcCatalog;
  bool get loadingDlcCatalog => _loadingDlcCatalog;
  String? get dlcMessage => _dlcMessage;
  List<InstalledDlcPack> get installedPacks => _installedPacks;

  DlcTaskState dlcTask(String packId) =>
      _dlcTasks[packId] ?? const DlcTaskState();

  bool isPackInstalled(String packId) =>
      _installedPacks.any((item) => item.pack.id == packId);

  InstalledDlcPack? installedPackById(String packId) {
    for (final installed in _installedPacks) {
      if (installed.pack.id == packId) return installed;
    }
    return null;
  }

  /// 已安装包是否与当前目录里的版本、SHA-256 完全一致；不一致时说明有更新。
  bool isPackCurrent(DlcPack pack) {
    final installed = installedPackById(pack.id);
    return installed != null &&
        installed.pack.version == pack.version &&
        installed.pack.sha256 == pack.sha256;
  }

  DlcPack? dlcPackForCategory(ToolboxCategory category) {
    final catalog = _dlcCatalog;
    if (catalog == null) return null;
    for (final pack in catalog.packs) {
      if (!pack.isChatModel && pack.category == category.name) return pack;
    }
    return null;
  }

  InstalledDlcPack? installedPackForCategory(ToolboxCategory category) {
    for (final installed in _installedPacks) {
      if (!installed.pack.isChatModel &&
          installed.pack.category == category.name) {
        return installed;
      }
    }
    return null;
  }

  DlcToolRef? installedToolFor(ToolboxCategory category, String toolId) {
    final installed = installedPackForCategory(category);
    if (installed == null) return null;
    final tool = installed.pack.toolFor(toolId);
    if (tool == null) return null;
    final path = _safeInstalledPath(installed, tool);
    if (path == null || !File(path).existsSync()) return null;
    return tool;
  }

  String? _safeInstalledPath(InstalledDlcPack installed, DlcToolRef tool) {
    final root = installed.directory.path.replaceAll('\\', '/');
    final relative = tool.executable.replaceAll('\\', '/');
    if (relative.isEmpty ||
        relative.startsWith('/') ||
        RegExp(r'^[A-Za-z]:').hasMatch(relative) ||
        relative.split('/').any((part) => part == '..' || part.isEmpty)) {
      return null;
    }
    return '$root/$relative';
  }

  Future<UpdateService> _getService() {
    if (_service != null) return Future.value(_service);
    return _serviceFuture ??= () async {
      final created =
          await (_serviceFactory?.call() ?? UpdateService.forCurrentApp());
      _service = created;
      _currentVersion = created.currentVersion;
      _currentBuild = created.currentBuild;
      return created;
    }();
  }

  Future<void> initialize() async {
    if (_initialized) return;
    final future = _initializeFuture ??= _doInitialize();
    try {
      await future;
      _initialized = true;
    } catch (_) {
      _initializeFuture = null;
      rethrow;
    }
  }

  Future<void> _doInitialize() async {
    final service = await _getService();
    _currentVersion = service.currentVersion;
    _currentBuild = service.currentBuild;
    _installedPacks = await service.loadInstalledDlcPacks();
    _dlcCatalog = await service.loadCachedDlcCatalog();
    _stagedUpdate = await service.loadPendingUpdate();
    if (_stagedUpdate != null) {
      _availableUpdate = _stagedUpdate!.manifest;
      _updatePhase = UpdatePhase.readyToApply;
      _updateMessage = '更新已下载并通过校验，重启应用后生效。';
    }
  }

  Future<void> setServerUrl(String raw) async {
    final normalized = normalizeUpdateServerUrl(raw).toString();
    await _config.setUpdateServerUrl(normalized);
    _availableUpdate = null;
    _dlcCatalog = null;
    _dlcTasks.clear();
    _dlcMessage = null;
    _hasCheckedUpdate = false;
    _updateProgress = 0;
    if (_stagedUpdate != null) {
      _updatePhase = UpdatePhase.readyToApply;
      _updateMessage = '更新已下载并通过校验，重启应用后生效。';
    } else {
      _updatePhase = UpdatePhase.idle;
      _updateMessage = null;
    }
    notifyListeners();
  }

  Future<void> checkForUpdate() async {
    try {
      await initialize();
      _updatePhase = UpdatePhase.checking;
      _updateMessage = null;
      _updateProgress = 0;
      notifyListeners();
      final service = await _getService();
      final base = normalizeUpdateServerUrl(_config.updateServerUrl);
      final manifest = await service.checkAppUpdate(base);
      _hasCheckedUpdate = true;
      if (manifest == null) {
        _availableUpdate = null;
        _updatePhase = UpdatePhase.upToDate;
        _updateMessage = '当前已是最新版本（v$_currentVersion）。';
      } else if (_stagedUpdate?.manifest.build == manifest.build) {
        _availableUpdate = manifest;
        _updatePhase = UpdatePhase.readyToApply;
        _updateMessage = '更新已下载并通过校验，重启应用后生效。';
      } else {
        _availableUpdate = manifest;
        _updatePhase = UpdatePhase.available;
        _updateMessage =
            '发现新版本 v${manifest.version}（build ${manifest.build}，${formatBytes(manifest.package.size)}）。';
      }
    } catch (error) {
      final text = updateErrorMessage(error);
      if (_stagedUpdate != null) {
        _availableUpdate = _stagedUpdate!.manifest;
        _updatePhase = UpdatePhase.readyToApply;
        _updateMessage = '已下载的更新仍可安装；检查更新失败：$text';
      } else {
        _updatePhase = UpdatePhase.error;
        _updateMessage = text;
      }
    }
    notifyListeners();
  }

  Future<void> downloadUpdate() async {
    final manifest = _availableUpdate;
    if (manifest == null) return;
    try {
      await initialize();
      _updatePhase = UpdatePhase.downloading;
      _updateProgress = 0;
      _updateMessage = null;
      notifyListeners();
      final service = await _getService();
      final base = normalizeUpdateServerUrl(_config.updateServerUrl);
      final staged = await service.downloadAndStageAppUpdate(
        manifest,
        base,
        onProgress: (progress) {
          if ((progress - _updateProgress).abs() >= 0.005 || progress >= 1) {
            _updateProgress = progress.clamp(0.0, 1.0);
            notifyListeners();
          }
        },
      );
      _stagedUpdate = staged;
      _availableUpdate = manifest;
      _updatePhase = UpdatePhase.readyToApply;
      _updateProgress = 1;
      _updateMessage = '更新已下载并通过 SHA-256 校验，重启应用后生效。';
    } catch (error) {
      _updatePhase = UpdatePhase.error;
      _updateMessage = updateErrorMessage(error);
    }
    notifyListeners();
  }

  Future<void> applyUpdateAndRestart() async {
    final staged = _stagedUpdate;
    if (staged == null) return;
    try {
      await initialize();
      _updatePhase = UpdatePhase.applying;
      _updateMessage = '正在准备重启并替换应用文件…';
      notifyListeners();
      final service = await _getService();
      await service.scheduleApplyUpdate(staged, parentPid: pid);
      // 给助手一点时间启动，再让旧窗口退出；助手会等待本进程结束。
      await Future<void>.delayed(const Duration(milliseconds: 250));
      await WindowService.instance.quit();
    } catch (error) {
      _updatePhase = UpdatePhase.error;
      _updateMessage = '启动更新助手失败：${updateErrorMessage(error)}';
      notifyListeners();
    }
  }

  Future<void> loadDlcCatalog({bool refresh = false}) async {
    if (_loadingDlcCatalog) return;
    try {
      await initialize();
      if (!refresh && _dlcCatalog != null) return;
      _loadingDlcCatalog = true;
      _dlcMessage = null;
      notifyListeners();
      final service = await _getService();
      final base = normalizeUpdateServerUrl(_config.updateServerUrl);
      _dlcCatalog = await service.fetchDlcCatalog(base);
    } catch (error) {
      _dlcMessage = updateErrorMessage(error);
    } finally {
      _loadingDlcCatalog = false;
      notifyListeners();
    }
  }

  Future<void> installDlcPack(String packId) async {
    DlcPack? pack;
    for (final candidate in _dlcCatalog?.packs ?? const <DlcPack>[]) {
      if (candidate.id == packId) {
        pack = candidate;
        break;
      }
    }
    if (pack == null) return;
    await initialize();
    if (isPackCurrent(pack)) return;
    final current = dlcTask(packId);
    if (current.phase == DlcTaskPhase.downloading ||
        current.phase == DlcTaskPhase.installing) {
      return;
    }
    _dlcTasks[packId] = const DlcTaskState(
      phase: DlcTaskPhase.downloading,
      progress: 0,
    );
    _dlcMessage = null;
    notifyListeners();
    try {
      final service = await _getService();
      final base = normalizeUpdateServerUrl(_config.updateServerUrl);
      await service.installDlcPack(
        pack,
        base,
        onProgress: (progress) {
          _dlcTasks[packId] = DlcTaskState(
            phase: DlcTaskPhase.downloading,
            progress: progress.clamp(0.0, 1.0),
          );
          notifyListeners();
        },
        onPhase: (phase) {
          if (phase == 'installing') {
            _dlcTasks[packId] = const DlcTaskState(
              phase: DlcTaskPhase.installing,
              progress: 1,
            );
            notifyListeners();
          }
        },
      );
      _installedPacks = await service.loadInstalledDlcPacks();
      _dlcTasks.remove(packId);
      _dlcMessage = '已安装「${pack.name}」。';
    } catch (error) {
      _dlcTasks[packId] = DlcTaskState(
        phase: DlcTaskPhase.error,
        message: updateErrorMessage(error),
      );
    }
    notifyListeners();
  }

  Future<void> uninstallDlcPack(String packId) async {
    await initialize();
    InstalledDlcPack? installed;
    for (final item in _installedPacks) {
      if (item.pack.id == packId) {
        installed = item;
        break;
      }
    }
    if (installed == null) return;
    try {
      final service = await _getService();
      await service.uninstallDlcPack(packId);
      _installedPacks = await service.loadInstalledDlcPacks();
      _dlcTasks.remove(packId);
      _dlcMessage = '已卸载「${installed.pack.name}」。';
    } catch (error) {
      _dlcTasks[packId] = DlcTaskState(
        phase: DlcTaskPhase.error,
        message: updateErrorMessage(error),
      );
    }
    notifyListeners();
  }

  Future<void> launchInstalledTool(
    ToolboxCategory category,
    String toolId,
  ) async {
    await initialize();
    final installed = installedPackForCategory(category);
    final tool = installed?.pack.toolFor(toolId);
    if (installed == null || tool == null) {
      throw const UpdateException('该工具尚未安装对应的图吧资源包。');
    }
    final service = await _getService();
    await service.launchDlcTool(installed, tool);
  }

  void clearDlcMessage() {
    if (_dlcMessage == null) return;
    _dlcMessage = null;
    notifyListeners();
  }
}

String updateErrorMessage(Object error) {
  if (error is UpdateException) return error.message;
  if (error is TimeoutException) return '操作超时，请检查更新服务器和网络连接。';
  if (error is SocketException) return '无法连接更新服务器，请检查地址和局域网连接。';
  return '操作失败：$error';
}
