import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'package:archive/archive.dart';
import 'package:archive/archive_io.dart';
import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../core/app_version.dart';
import 'apply_update_script.dart';
import 'update_models.dart';
import 'update_signature.dart';

class StagedUpdate {
  const StagedUpdate({
    required this.manifest,
    required this.stagingDir,
    required this.archivePath,
  });

  final AppUpdateManifest manifest;
  final Directory stagingDir;
  final String archivePath;
}

class InstalledDlcPack {
  const InstalledDlcPack({
    required this.pack,
    required this.directory,
    required this.installedAt,
  });

  final DlcPack pack;
  final Directory directory;
  final DateTime installedAt;
}

class _DigestSink implements Sink<Digest> {
  Digest? value;

  @override
  void add(Digest data) {
    value = data;
  }

  @override
  void close() {}
}

/// 当前客户端应拉取的热更新平台标识，与 `version.json` 的 platform 字段一致。
/// Windows ARM64 原生构建使用独立的 windows-arm64 清单与热更新包，不会误装 x64 包。
String currentUpdatePlatform() {
  final abi = Abi.current();
  return abi == Abi.windowsArm64 ? 'windows-arm64' : 'windows-x64';
}

/// 更新/资源包的网络、校验、解包与本地文件操作。
///
/// 不包含 UI 状态；[UpdateCenter] 负责把进度和错误暴露给界面。测试可以传入
/// 临时目录、本地 HTTP 客户端和自定义验签公钥。
class UpdateService {
  UpdateService({
    required this.supportDir,
    required this.installDir,
    required this.currentVersion,
    required this.currentBuild,
    http.Client? client,
    String? platform,
    UpdateEnvelopeVerifier verifier = const UpdateEnvelopeVerifier(),
  }) : _client = client ?? http.Client(),
       _verifier = verifier,
       platform = platform ?? currentUpdatePlatform();

  final Directory supportDir;
  final Directory installDir;
  final String currentVersion;
  final int currentBuild;
  final String platform;
  final http.Client _client;
  final UpdateEnvelopeVerifier _verifier;

  static const _requestTimeout = Duration(seconds: 15);

  static Future<UpdateService> forCurrentApp() async {
    final support = await getApplicationSupportDirectory();
    final install = File(Platform.resolvedExecutable).parent;
    final installed = readVersionFile(install);
    return UpdateService(
      supportDir: support,
      installDir: install,
      currentVersion: installed?.version ?? kAppVersion,
      currentBuild: installed?.build ?? kAppBuild,
    );
  }

  static ({String version, int build})? readVersionFile(Directory dir) {
    final file = File(p.join(dir.path, 'version.json'));
    if (!file.existsSync()) return null;
    try {
      final json = jsonDecode(file.readAsStringSync());
      if (json is! Map) return null;
      final version = json['version'];
      final build = json['build'];
      if (version is! String || build is! num) return null;
      return (version: version, build: build.toInt());
    } catch (_) {
      return null;
    }
  }

  Directory get _updatesDir => Directory(p.join(supportDir.path, 'updates'));

  Directory get _dlcRoot => Directory(p.join(supportDir.path, 'dlc'));

  Future<String> _fetchText(Uri uri) async {
    try {
      final response = await _client
          .get(uri, headers: const {'Accept': 'application/json'})
          .timeout(_requestTimeout);
      if (response.statusCode != 200) {
        throw UpdateException(
          '更新服务器返回 HTTP ${response.statusCode}（${uri.path}）。',
        );
      }
      return utf8.decode(response.bodyBytes);
    } on UpdateException {
      rethrow;
    } on TimeoutException {
      throw const UpdateException('连接更新服务器超时，请检查服务器是否已启动。');
    } on SocketException {
      throw const UpdateException('无法连接更新服务器，请检查地址、端口和局域网连接。');
    } on http.ClientException {
      throw const UpdateException('无法连接更新服务器，请检查地址、端口和局域网连接。');
    } on FormatException {
      throw const UpdateException('更新服务器返回的文本不是有效的 UTF-8。');
    }
  }

  Uri _resolve(Uri base, String value) {
    final parsed = Uri.tryParse(value);
    if (parsed == null) {
      throw UpdateException('资源地址无效：$value');
    }
    if (parsed.hasScheme) {
      if (parsed.host.isEmpty ||
          !(parsed.scheme == 'http' || parsed.scheme == 'https') ||
          parsed.userInfo.isNotEmpty) {
        throw UpdateException('资源地址无效：$value');
      }
      return parsed;
    }
    final path = value.startsWith('/') ? value : '/$value';
    return Uri(
      scheme: base.scheme,
      host: base.host,
      port: base.hasPort ? base.port : null,
      path: path,
    );
  }

  Uri _apiUri(Uri base, String path) => Uri(
    scheme: base.scheme,
    host: base.host,
    port: base.hasPort ? base.port : null,
    path: path,
  );

  Future<AppUpdateManifest?> checkAppUpdate(Uri base) async {
    final raw = await _fetchText(
      _apiUri(base, '/api/update/$platform/stable.json'),
    );
    final payload = await _verifier.verify(raw);
    final manifest = AppUpdateManifest.fromJson(payload);
    if (manifest.build <= currentBuild) return null;
    if (currentBuild < manifest.minSupportedBuild) {
      throw const UpdateException('当前版本过旧，无法通过热更新升级，请使用新的完整安装包。');
    }
    return manifest;
  }

  Future<DlcCatalog> fetchDlcCatalog(Uri base) async {
    final raw = await _fetchText(_apiUri(base, '/api/dlc/catalog.json'));
    final payload = await _verifier.verify(raw);
    final catalog = DlcCatalog.fromJson(payload);
    final dir = Directory(p.join(_dlcRoot.path, 'cache'));
    await dir.create(recursive: true);
    await File(
      p.join(dir.path, 'catalog.signed.json'),
    ).writeAsString(raw, flush: true);
    return catalog;
  }

  Future<DlcCatalog?> loadCachedDlcCatalog() async {
    final file = File(p.join(_dlcRoot.path, 'cache', 'catalog.signed.json'));
    if (!file.existsSync()) return null;
    try {
      final payload = await _verifier.verify(await file.readAsString());
      return DlcCatalog.fromJson(payload);
    } catch (_) {
      return null;
    }
  }

  Future<List<InstalledDlcPack>> loadInstalledDlcPacks() async {
    if (!_dlcRoot.existsSync()) return const [];
    final result = <InstalledDlcPack>[];
    for (final entity in _dlcRoot.listSync(followLinks: false)) {
      if (entity is! Directory) continue;
      final name = p.basename(entity.path);
      if (name.startsWith('.')) continue;
      final info = File(p.join(entity.path, '_installed.json'));
      if (!info.existsSync()) continue;
      try {
        final json = jsonDecode(await info.readAsString());
        if (json is! Map) continue;
        final packJson = json['pack'];
        if (packJson is! Map) continue;
        final pack = DlcPack.fromJson(Map<String, dynamic>.from(packJson));
        if (pack.id != name) continue;
        final installedAt =
            DateTime.tryParse((json['installedAt'] as String?) ?? '') ??
            DateTime.fromMillisecondsSinceEpoch(0);
        result.add(
          InstalledDlcPack(
            pack: pack,
            directory: entity,
            installedAt: installedAt,
          ),
        );
      } catch (_) {
        // 损坏或未完成的安装目录不展示，用户可重新下载覆盖。
      }
    }
    result.sort((a, b) => a.pack.name.compareTo(b.pack.name));
    return result;
  }

  Future<bool> _fileMatches(File file, ArtifactRef artifact) async {
    try {
      if (!await file.exists() || await file.length() != artifact.size) {
        return false;
      }
      return (await _sha256OfFile(file)) == artifact.sha256;
    } catch (_) {
      return false;
    }
  }

  Future<String> _sha256OfFile(File file) async {
    final digestSink = _DigestSink();
    final hashSink = sha256.startChunkedConversion(digestSink);
    await for (final chunk in file.openRead()) {
      hashSink.add(chunk);
    }
    hashSink.close();
    final digest = digestSink.value;
    if (digest == null) {
      throw const UpdateException('无法计算文件校验值。');
    }
    return digest.toString();
  }

  Future<void> _downloadArtifact(
    ArtifactRef artifact,
    Uri uri,
    String destinationPath, {
    required void Function(double progress) onProgress,
  }) async {
    final destination = File(destinationPath);
    await destination.parent.create(recursive: true);
    final part = File('$destinationPath.part');
    if (await part.exists()) await part.delete();

    http.StreamedResponse? response;
    IOSink? sink;
    final digestSink = _DigestSink();
    final hashSink = sha256.startChunkedConversion(digestSink);
    var received = 0;
    try {
      final request = http.Request('GET', uri);
      response = await _client.send(request).timeout(_requestTimeout);
      if (response.statusCode != 200) {
        throw UpdateException('下载失败：服务器返回 HTTP ${response.statusCode}。');
      }
      final total = artifact.size;
      if (response.contentLength != null && response.contentLength != total) {
        throw const UpdateException('下载失败：服务器返回的文件大小与清单不一致。');
      }
      sink = part.openWrite();
      await for (final chunk in response.stream.timeout(
        const Duration(seconds: 30),
      )) {
        received += chunk.length;
        if (received > total) {
          throw const UpdateException('下载失败：文件大小超过清单声明。');
        }
        sink.add(chunk);
        hashSink.add(chunk);
        onProgress(received / total);
      }
      await sink.flush();
      await sink.close();
      sink = null;
      hashSink.close();
      if (received != total) {
        throw const UpdateException('下载失败：文件大小与清单不一致，可能未下载完整。');
      }
      final digest = digestSink.value;
      if (digest == null || digest.toString() != artifact.sha256) {
        throw const UpdateException('下载校验失败：文件 SHA-256 与清单不一致。');
      }
      if (await destination.exists()) await destination.delete();
      await part.rename(destination.path);
      onProgress(1);
    } on UpdateException {
      rethrow;
    } on TimeoutException {
      throw const UpdateException('下载超时，请检查更新服务器和局域网连接。');
    } on SocketException {
      throw const UpdateException('下载中断：无法连接更新服务器。');
    } on http.ClientException {
      throw const UpdateException('下载中断：无法连接更新服务器。');
    } finally {
      try {
        await sink?.close();
      } catch (_) {}
      try {
        await response?.stream.drain<void>();
      } catch (_) {}
      if (await part.exists()) {
        try {
          await part.delete();
        } catch (_) {}
      }
    }
  }

  String _safeRelative(String relative) {
    final normalized = relative.replaceAll('\\', '/');
    if (normalized.isEmpty ||
        normalized.startsWith('/') ||
        RegExp(r'^[A-Za-z]:').hasMatch(normalized)) {
      throw const UpdateException('资源包包含不安全的文件路径。');
    }
    final parts = normalized.split('/');
    if (parts.any((part) => part.isEmpty || part == '.' || part == '..')) {
      throw const UpdateException('资源包包含不安全的文件路径。');
    }
    return parts.join('/');
  }

  String _joinWithin(String root, String relative) {
    final safe = _safeRelative(relative);
    final rootPath = p.normalize(p.absolute(root));
    final full = p.normalize(p.joinAll([rootPath, ...safe.split('/')]));
    if (!p.isWithin(rootPath, full)) {
      throw const UpdateException('资源包包含越界的文件路径。');
    }
    return full;
  }

  Future<void> _extractZip(String zipPath, Directory destination) async {
    InputFileStream? input;
    final Archive archive;
    try {
      input = InputFileStream(zipPath);
      archive = ZipDecoder().decodeStream(input, verify: true);
    } catch (_) {
      final opened = input;
      opened?.closeSync();
      throw const UpdateException('压缩包损坏或格式不受支持。');
    }
    await destination.create(recursive: true);
    var totalBytes = 0;
    try {
      for (final entry in archive) {
        if (!entry.isFile) continue;
        final relative = _safeRelative(entry.name);
        totalBytes += entry.size;
        // 图吧工具包与聊天运行时只占几十到几百 MB；含 4B 量化模型的聊天包约
        // 6.6 GB，超过原来的 1.5 GiB 上限，因此统一放宽到 16 GiB。
        if (entry.size < 0 || totalBytes > 16 * 1024 * 1024 * 1024) {
          throw const UpdateException('压缩包解压后体积过大，已拒绝处理。');
        }
        final target = File(_joinWithin(destination.path, relative));
        await target.parent.create(recursive: true);
        // 逐条流式解压到磁盘，避免把 5GB+ 的模型 GGUF 整个读入内存。
        final output = OutputFileStream(target.path, bufferSize: 1024 * 1024);
        try {
          entry.writeContent(output);
          await output.close();
        } catch (_) {
          try {
            await output.close();
          } catch (_) {}
          rethrow;
        }
      }
    } on UpdateException {
      rethrow;
    } catch (_) {
      throw const UpdateException('压缩包解压失败，文件可能损坏。');
    } finally {
      final opened = input;
      opened?.closeSync();
    }
  }

  Future<StagedUpdate> downloadAndStageAppUpdate(
    AppUpdateManifest manifest,
    Uri base, {
    required void Function(double progress) onProgress,
  }) async {
    final updatesDir = _updatesDir;
    await updatesDir.create(recursive: true);
    final archivePath = p.join(
      updatesDir.path,
      'feiyang_pet-${manifest.version}-$platform.zip',
    );
    await _downloadArtifact(
      manifest.package,
      _resolve(base, manifest.package.url),
      archivePath,
      onProgress: onProgress,
    );
    final stagingDir = Directory(
      p.join(updatesDir.path, 'staging-${manifest.version}'),
    );
    if (await stagingDir.exists()) await stagingDir.delete(recursive: true);
    await _extractZip(archivePath, stagingDir);

    final required = ['feiyang_pet.exe', 'data/app.so', 'version.json'];
    for (final relative in required) {
      if (!await File(p.join(stagingDir.path, relative)).exists()) {
        await stagingDir.delete(recursive: true);
        throw UpdateException('热更新包缺少必要文件：$relative');
      }
    }
    try {
      final versionJson = jsonDecode(
        await File(p.join(stagingDir.path, 'version.json')).readAsString(),
      );
      if (versionJson is! Map ||
          versionJson['version'] != manifest.version ||
          versionJson['build'] != manifest.build) {
        await stagingDir.delete(recursive: true);
        throw const UpdateException('热更新包版本与服务器清单不一致。');
      }
      if (versionJson['platform'] != platform) {
        await stagingDir.delete(recursive: true);
        throw UpdateException(
          '热更新包平台（${versionJson['platform']}）与当前设备（$platform）不一致。',
        );
      }
    } on FormatException {
      await stagingDir.delete(recursive: true);
      throw const UpdateException('热更新包中的 version.json 无效。');
    }

    final staged = StagedUpdate(
      manifest: manifest,
      stagingDir: stagingDir,
      archivePath: archivePath,
    );
    final pending = File(p.join(updatesDir.path, 'pending_update.json'));
    await pending.writeAsString(
      jsonEncode({
        'manifest': {
          'version': manifest.version,
          'build': manifest.build,
          'minSupportedBuild': manifest.minSupportedBuild,
          'publishedAt': manifest.publishedAt,
          'notes': manifest.notes,
          'package': manifest.package.toJson(),
        },
        'stagingDir': stagingDir.path,
        'archivePath': archivePath,
      }),
      flush: true,
    );
    return staged;
  }

  Future<StagedUpdate?> loadPendingUpdate() async {
    final pending = File(p.join(_updatesDir.path, 'pending_update.json'));
    if (!await pending.exists()) return null;
    try {
      final json = jsonDecode(await pending.readAsString());
      if (json is! Map) throw const FormatException();
      final manifestJson = json['manifest'];
      if (manifestJson is! Map) throw const FormatException();
      final manifest = AppUpdateManifest.fromJson(
        Map<String, dynamic>.from(manifestJson),
      );
      final stagingDir = Directory(
        p.join(_updatesDir.path, 'staging-${manifest.version}'),
      );
      final archivePath = p.join(
        _updatesDir.path,
        'feiyang_pet-${manifest.version}-$platform.zip',
      );
      if (manifest.build <= currentBuild) {
        if (await pending.exists()) await pending.delete();
        if (await stagingDir.exists()) await stagingDir.delete(recursive: true);
        if (await File(archivePath).exists()) await File(archivePath).delete();
        return null;
      }
      if (!await stagingDir.exists() ||
          !await File(p.join(stagingDir.path, 'feiyang_pet.exe')).exists() ||
          !await File(p.join(stagingDir.path, 'data', 'app.so')).exists() ||
          !await File(p.join(stagingDir.path, 'version.json')).exists()) {
        await pending.delete();
        return null;
      }
      return StagedUpdate(
        manifest: manifest,
        stagingDir: stagingDir,
        archivePath: archivePath,
      );
    } catch (_) {
      try {
        await pending.delete();
      } catch (_) {}
      return null;
    }
  }

  Future<void> scheduleApplyUpdate(
    StagedUpdate staged, {
    required int parentPid,
  }) async {
    final updatesDir = _updatesDir;
    await updatesDir.create(recursive: true);
    final helper = File(p.join(updatesDir.path, 'apply_update.ps1'));
    await helper.writeAsString(kApplyUpdateScript, flush: true);
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final config = File(p.join(updatesDir.path, 'apply_update.json'));
    await config.writeAsString(
      jsonEncode({
        'parentPid': parentPid,
        'sourceDir': staged.stagingDir.path,
        'installDir': installDir.path,
        'backupDir': p.join(updatesDir.path, 'backup-$timestamp'),
        'exeName': 'feiyang_pet.exe',
        'pendingFile': p.join(updatesDir.path, 'pending_update.json'),
        'logFile': p.join(updatesDir.path, 'apply_update.log'),
      }),
      flush: true,
    );
    try {
      // 不能直接用 ProcessStartMode.detached 启动 powershell.exe：实测这种
      // 组合下 PowerShell 5.1 会静默退出，apply_update.ps1 完全不执行。
      // 经 cmd 的 start /b 中转后，助手进程独立存活，旧应用退出/重启不会
      // 带走它，也能正常写入 apply_update.log。
      await Process.start(
        'cmd.exe',
        [
          '/d',
          '/c',
          'start',
          '""',
          '/b',
          'powershell.exe',
          '-NoProfile',
          '-ExecutionPolicy',
          'Bypass',
          '-WindowStyle',
          'Hidden',
          '-File',
          helper.path,
          config.path,
        ],
        workingDirectory: updatesDir.path,
        mode: ProcessStartMode.detached,
      );
    } catch (_) {
      throw const UpdateException('无法启动更新助手（powershell.exe）。');
    }
  }

  Future<InstalledDlcPack> installDlcPack(
    DlcPack pack,
    Uri base, {
    required void Function(double progress) onProgress,
    void Function(String phase)? onPhase,
  }) async {
    final dlcRoot = _dlcRoot;
    final downloads = Directory(p.join(dlcRoot.path, 'downloads'));
    await downloads.create(recursive: true);
    final archivePath = p.join(
      downloads.path,
      '${pack.id}-${pack.version}.zip',
    );
    final archive = File(archivePath);
    if (await _fileMatches(archive, pack.artifact)) {
      onProgress(1);
    } else {
      await _downloadArtifact(
        pack.artifact,
        _resolve(base, pack.url),
        archivePath,
        onProgress: onProgress,
      );
    }
    onPhase?.call('installing');
    final timestamp = DateTime.now().microsecondsSinceEpoch;
    final staging = Directory(
      p.join(dlcRoot.path, '.staging-${pack.id}-$timestamp'),
    );
    if (await staging.exists()) await staging.delete(recursive: true);
    try {
      await _extractZip(archivePath, staging);
      for (final tool in pack.tools) {
        final executable = File(_joinWithin(staging.path, tool.executable));
        if (!await executable.exists()) {
          throw UpdateException('资源包「${pack.name}」缺少工具：${tool.executable}');
        }
      }
      final chat = pack.chat;
      if (chat != null) {
        final required = <String>[
          chat.serverExe,
          chat.modelFile,
          if (chat.mmprojFile != null) chat.mmprojFile!,
        ];
        for (final relative in required) {
          final file = File(_joinWithin(staging.path, relative));
          if (!await file.exists()) {
            throw UpdateException('资源包「${pack.name}」缺少模型文件：$relative');
          }
        }
      }
      final installedAt = DateTime.now().toUtc();
      await File(p.join(staging.path, '_installed.json')).writeAsString(
        jsonEncode({
          'pack': pack.toJson(),
          'installedAt': installedAt.toIso8601String(),
        }),
        flush: true,
      );
      final target = Directory(p.join(dlcRoot.path, pack.id));
      Directory? old;
      if (await target.exists()) {
        old = Directory(p.join(dlcRoot.path, '.old-${pack.id}-$timestamp'));
        try {
          await target.rename(old.path);
        } catch (_) {
          throw UpdateException('无法替换资源包「${pack.name}」，请先关闭其中正在运行的工具。');
        }
      }
      try {
        await staging.rename(target.path);
      } catch (_) {
        if (old != null && await old.exists()) {
          await old.rename(target.path);
        }
        rethrow;
      }
      if (old != null) {
        try {
          await old.delete(recursive: true);
        } catch (_) {}
      }
      try {
        if (await archive.exists()) await archive.delete();
      } catch (_) {}
      return InstalledDlcPack(
        pack: pack,
        directory: target,
        installedAt: installedAt,
      );
    } catch (error) {
      try {
        if (await staging.exists()) await staging.delete(recursive: true);
      } catch (_) {}
      if (error is UpdateException) rethrow;
      throw const UpdateException('资源包安装失败，文件可能被占用或压缩包损坏。');
    }
  }

  Future<void> uninstallDlcPack(String packId) async {
    if (!RegExp(r'^[a-z0-9][a-z0-9._-]{1,48}$').hasMatch(packId)) {
      throw const UpdateException('资源包 ID 无效。');
    }
    final target = Directory(p.join(_dlcRoot.path, packId));
    if (!await target.exists()) return;
    try {
      await target.delete(recursive: true);
    } on FileSystemException {
      throw const UpdateException('卸载失败，请先关闭该资源包中正在运行的工具。');
    }
  }

  Future<void> launchDlcTool(
    InstalledDlcPack installed,
    DlcToolRef tool,
  ) async {
    final executablePath = _joinWithin(
      installed.directory.path,
      tool.executable,
    );
    final executable = File(executablePath);
    if (!await executable.exists()) {
      throw UpdateException('找不到「${tool.name}」的可执行文件，请重新安装资源包。');
    }
    try {
      await Process.start(
        executablePath,
        const [],
        workingDirectory: executable.parent.path,
        mode: ProcessStartMode.detached,
      );
    } on ProcessException catch (error) {
      // 部分硬盘工具（如 DiskGenius）清单声明 requireAdministrator，普通权限 CreateProcess
      // 返回 Windows 错误 740；改由 ShellExecute(runas) 触发系统 UAC 提权后启动。
      if (error.errorCode == 740) {
        await _launchDlcToolElevated(executablePath, executable.parent.path, tool.name);
        return;
      }
      throw UpdateException(
        '无法启动「${tool.name}」（错误码 ${error.errorCode}）：${error.message}',
      );
    } catch (_) {
      throw UpdateException('无法启动「${tool.name}」，文件可能缺失、损坏或被安全软件拦截。');
    }
  }

  Future<void> _launchDlcToolElevated(
    String executablePath,
    String workingDirectory,
    String toolName,
  ) async {
    try {
      final result = await Process.run(
        'powershell.exe',
        [
          '-NoProfile',
          '-ExecutionPolicy',
          'Bypass',
          '-Command',
          r"$ErrorActionPreference='Stop'; Start-Process -FilePath $env:FY_TOOL_EXE -WorkingDirectory $env:FY_TOOL_DIR -Verb RunAs",
        ],
        environment: {
          'FY_TOOL_EXE': executablePath,
          'FY_TOOL_DIR': workingDirectory,
        },
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      );
      if (result.exitCode != 0) {
        final detail = '${result.stderr ?? ''}'.trim();
        throw UpdateException(
          detail.isEmpty
              ? '启动「$toolName」需要管理员权限，UAC 提权未获批准。'
              : '启动「$toolName」需要管理员权限：$detail',
        );
      }
    } on UpdateException {
      rethrow;
    } catch (error) {
      throw UpdateException('启动「$toolName」需要管理员权限，UAC 提权失败：$error');
    }
  }
}
