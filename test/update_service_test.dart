import 'dart:convert';
import 'dart:io';

import 'package:feiyang_pet/update/update_models.dart';
import 'package:feiyang_pet/update/update_service.dart';
import 'package:feiyang_pet/update/update_signature.dart';
import 'package:flutter_test/flutter_test.dart';

import 'update_test_support.dart';

class _TestServer {
  HttpServer? _server;
  final Map<String, List<int>> routes = {};

  Future<void> start() async {
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server!.listen((request) async {
      final body = routes[request.uri.path];
      if (body == null) {
        request.response.statusCode = 404;
        await request.response.close();
        return;
      }
      request.response.headers.contentType = ContentType.binary;
      request.response.headers.contentLength = body.length;
      request.response.add(body);
      await request.response.close();
    });
  }

  Uri get base => Uri(scheme: 'http', host: '127.0.0.1', port: _server!.port);

  Future<void> close() async {
    await _server?.close(force: true);
  }
}

void main() {
  late Directory tempRoot;
  late TestSigner signer;
  late UpdateEnvelopeVerifier verifier;
  late _TestServer server;

  setUp(() async {
    tempRoot = makeTestDir('update_service');
    signer = await TestSigner.create();
    verifier = await signer.verifier();
    server = _TestServer();
    await server.start();
  });

  tearDown(() async {
    await server.close();
    if (tempRoot.existsSync()) tempRoot.deleteSync(recursive: true);
  });

  UpdateService makeService({
    String version = '0.2.0',
    int build = 2,
    Directory? installDir,
  }) {
    final install = installDir ?? Directory('${tempRoot.path}/install');
    install.createSync(recursive: true);
    return UpdateService(
      supportDir: Directory('${tempRoot.path}/support'),
      installDir: install,
      currentVersion: version,
      currentBuild: build,
      verifier: verifier,
    );
  }

  Future<Map<String, dynamic>> updatePayload({
    String version = '0.3.0',
    int build = 3,
    int minSupportedBuild = 1,
    String url = '/files/updates/test.zip',
    required List<int> zipBytes,
  }) async {
    return {
      'schema': 1,
      'channel': 'stable',
      'version': version,
      'build': build,
      'minSupportedBuild': minSupportedBuild,
      'publishedAt': '2026-12-20T16:00:00+0800',
      'notes': ['更新测试'],
      'package': {
        'url': url,
        'sha256': sha256Hex(zipBytes),
        'size': zipBytes.length,
      },
    };
  }

  List<int> hotUpdateZip() {
    return buildZip({
      'feiyang_pet.exe': [1, 2, 3, 4],
      'data/app.so': [5, 6, 7],
      'data/flutter_assets/hello.txt': utf8.encode('updated'),
      'version.json': utf8.encode(
        jsonEncode({
          'name': '飞扬娘桌面助手',
          'version': '0.3.0',
          'build': 3,
          'platform': 'windows-x64',
        }),
      ),
    });
  }

  test('检查到更新的签名清单，下载后校验、解压并生成 pending', () async {
    final zipBytes = hotUpdateZip();
    server.routes['/files/updates/test.zip'] = zipBytes;
    final payload = await updatePayload(zipBytes: zipBytes);
    server.routes['/api/update/windows-x64/stable.json'] = utf8.encode(
      await signer.envelope(payload),
    );
    final service = makeService();

    final manifest = await service.checkAppUpdate(server.base);
    expect(manifest, isNotNull);
    expect(manifest!.version, '0.3.0');
    expect(manifest.build, 3);
    expect(manifest.notes, ['更新测试']);

    final progress = <double>[];
    final staged = await service.downloadAndStageAppUpdate(
      manifest,
      server.base,
      onProgress: progress.add,
    );
    expect(progress, isNotEmpty);
    expect(progress.last, 1.0);
    expect(File('${staged.stagingDir.path}/data/app.so').readAsBytesSync(), [
      5,
      6,
      7,
    ]);
    expect(File('${staged.stagingDir.path}/version.json').existsSync(), isTrue);
    final pending = await service.loadPendingUpdate();
    expect(pending?.manifest.build, 3);
    expect(pending?.stagingDir.existsSync(), isTrue);

    // 更新后版本号已到 0.3.0：残留的 pending 会被判定为已应用并清理。
    final updated = makeService(version: '0.3.0', build: 3);
    expect(await updated.loadPendingUpdate(), isNull);
    expect(
      File(
        '${updated.supportDir.path}/updates/pending_update.json',
      ).existsSync(),
      isFalse,
    );
  });

  test('相同版本为最新，低于最小支持版本时报错，验签失败被拒绝', () async {
    final zipBytes = hotUpdateZip();
    server.routes['/files/updates/test.zip'] = zipBytes;
    server.routes['/api/update/windows-x64/stable.json'] = utf8.encode(
      await signer.envelope(await updatePayload(zipBytes: zipBytes, build: 2)),
    );
    final service = makeService();
    expect(await service.checkAppUpdate(server.base), isNull);

    server.routes['/api/update/windows-x64/stable.json'] = utf8.encode(
      await signer.envelope(
        await updatePayload(zipBytes: zipBytes, minSupportedBuild: 3),
      ),
    );
    await expectLater(
      service.checkAppUpdate(server.base),
      throwsA(
        isA<UpdateException>().having(
          (error) => error.message,
          'message',
          contains('当前版本过旧'),
        ),
      ),
    );

    final otherSigner = await TestSigner.create();
    server.routes['/api/update/windows-x64/stable.json'] = utf8.encode(
      await otherSigner.envelope(await updatePayload(zipBytes: zipBytes)),
    );
    await expectLater(
      service.checkAppUpdate(server.base),
      throwsA(
        isA<UpdateException>().having(
          (error) => error.message,
          'message',
          contains('签名校验失败'),
        ),
      ),
    );
  });

  test('下载内容的 SHA-256 不匹配时删除临时文件且不生成 pending', () async {
    final zipBytes = hotUpdateZip();
    final payload = await updatePayload(zipBytes: zipBytes);
    server.routes['/api/update/windows-x64/stable.json'] = utf8.encode(
      await signer.envelope(payload),
    );
    server.routes['/files/updates/test.zip'] = [
      ...zipBytes.take(zipBytes.length - 1),
      (zipBytes.last ^ 0xFF),
    ];
    final service = makeService();
    final manifest = await service.checkAppUpdate(server.base);

    await expectLater(
      service.downloadAndStageAppUpdate(
        manifest!,
        server.base,
        onProgress: (_) {},
      ),
      throwsA(
        isA<UpdateException>().having(
          (error) => error.message,
          'message',
          contains('SHA-256'),
        ),
      ),
    );
    final updates = Directory('${service.supportDir.path}/updates');
    expect(File('${updates.path}/pending_update.json').existsSync(), isFalse);
    expect(
      updates.listSync().whereType<File>().any(
        (file) => file.path.endsWith('.part'),
      ),
      isFalse,
    );
  });

  test('DLC 清单可缓存、下载安装、读取已安装资源包并卸载', () async {
    final zipBytes = buildZip({
      '处理器工具/CPUZ/cpuz_x64.exe': [77, 88, 99],
      '处理器工具/CPUZ/readme.txt': utf8.encode('CPU-Z'),
    });
    final packJson = {
      'id': 'tb-cpu',
      'name': '处理器工具资源包',
      'version': '2026.08',
      'category': 'cpu',
      'description': '测试包',
      'size': zipBytes.length,
      'sha256': sha256Hex(zipBytes),
      'url': '/files/dlc/tb-cpu-2026.08.zip',
      'tools': [
        {
          'toolId': 'cpuz',
          'name': 'CPU-Z',
          'executable': '处理器工具/CPUZ/cpuz_x64.exe',
        },
      ],
    };
    server.routes['/files/dlc/tb-cpu-2026.08.zip'] = zipBytes;
    server.routes['/api/dlc/catalog.json'] = utf8.encode(
      await signer.envelope({
        'schema': 1,
        'catalogVersion': '2026.08',
        'packs': [packJson],
      }),
    );
    final service = makeService();
    final catalog = await service.fetchDlcCatalog(server.base);
    expect(catalog.version, '2026.08');
    expect(catalog.packs.single.tools.single.toolId, 'cpuz');
    expect(catalog.packs.single.artifact.sha256, sha256Hex(zipBytes));

    final cached = await makeService().loadCachedDlcCatalog();
    expect(cached?.packs.single.name, '处理器工具资源包');

    final phases = <String>[];
    final installed = await service.installDlcPack(
      catalog.packs.single,
      server.base,
      onProgress: (_) {},
      onPhase: phases.add,
    );
    expect(phases, contains('installing'));
    expect(installed.directory.existsSync(), isTrue);
    expect(
      File(
        '${installed.directory.path}/处理器工具/CPUZ/cpuz_x64.exe',
      ).readAsBytesSync(),
      [77, 88, 99],
    );
    expect(
      File('${installed.directory.path}/_installed.json').existsSync(),
      isTrue,
    );
    expect(
      File(
        '${service.supportDir.path}/dlc/downloads/tb-cpu-2026.08.zip',
      ).existsSync(),
      isFalse,
    );
    final loaded = await service.loadInstalledDlcPacks();
    expect(loaded.single.pack.id, 'tb-cpu');
    expect(loaded.single.directory.path, installed.directory.path);

    await service.uninstallDlcPack('tb-cpu');
    expect(
      Directory('${service.supportDir.path}/dlc/tb-cpu').existsSync(),
      isFalse,
    );
    expect(await service.loadInstalledDlcPacks(), isEmpty);
  });

  test('DLC 压缩包包含 ../ 路径时拒绝安装且不会写出目录', () async {
    final zipBytes = buildZip({
      '../evil.txt': utf8.encode('bad'),
      '处理器工具/CPUZ/cpuz.exe': [1, 2],
    });
    final pack = DlcPack.fromJson({
      'id': 'tb-bad',
      'name': '坏资源包',
      'version': '2026.08',
      'category': 'cpu',
      'size': zipBytes.length,
      'sha256': sha256Hex(zipBytes),
      'url': '/files/dlc/tb-bad.zip',
      'tools': [
        {
          'toolId': 'cpuz',
          'name': 'CPU-Z',
          'executable': '处理器工具/CPUZ/cpuz.exe',
        },
      ],
    });
    server.routes['/files/dlc/tb-bad.zip'] = zipBytes;
    final service = makeService();

    await expectLater(
      service.installDlcPack(pack, server.base, onProgress: (_) {}),
      throwsA(
        isA<UpdateException>().having(
          (error) => error.message,
          'message',
          contains('不安全的文件路径'),
        ),
      ),
    );
    expect(File('${tempRoot.path}/support/dlc/evil.txt').existsSync(), isFalse);
    expect(File('${tempRoot.path}/support/evil.txt').existsSync(), isFalse);
    expect(
      Directory('${service.supportDir.path}/dlc/tb-bad').existsSync(),
      isFalse,
    );
  });

  test('ARM64 客户端只访问 windows-arm64 清单并下载对应热更新包', () async {
    final armZip = buildZip({
      'feiyang_pet.exe': [1, 2, 3],
      'data/app.so': [4, 5, 6],
      'version.json': utf8.encode(
        jsonEncode({
          'version': '0.5.0',
          'build': 5,
          'platform': 'windows-arm64',
        }),
      ),
    });
    server.routes['/files/updates/arm.zip'] = armZip;
    final payload = await updatePayload(
      version: '0.5.0',
      build: 5,
      url: '/files/updates/arm.zip',
      zipBytes: armZip,
    );
    server.routes['/api/update/windows-arm64/stable.json'] = utf8.encode(
      await signer.envelope(payload),
    );
    final armRoot = Directory('${tempRoot.path}/arm');
    armRoot.createSync(recursive: true);
    final armService = UpdateService(
      supportDir: Directory('${armRoot.path}/support'),
      installDir: Directory('${armRoot.path}/install')..createSync(),
      currentVersion: '0.4.0',
      currentBuild: 4,
      platform: 'windows-arm64',
      verifier: verifier,
    );
    final manifest = await armService.checkAppUpdate(server.base);
    expect(manifest?.version, '0.5.0');
    expect(manifest?.build, 5);
    final staged = await armService.downloadAndStageAppUpdate(
      manifest!,
      server.base,
      onProgress: (_) {},
    );
    expect(staged.archivePath, endsWith('-windows-arm64.zip'));
    expect((await armService.loadPendingUpdate())?.manifest.build, 5);
    expect(armService.platform, 'windows-arm64');

    // x64 客户端不会误用只有 ARM64 清单的通道；若服务器没有 x64 清单应得到 404。
    final x64Service = makeService(version: '0.4.0', build: 4);
    await expectLater(
      x64Service.checkAppUpdate(server.base),
      throwsA(
        isA<UpdateException>().having(
          (error) => error.message,
          'message',
          contains('HTTP 404'),
        ),
      ),
    );

    // 即使资源地址由 ARM64 清单给出，x64 服务也会因为平台不匹配拒绝安装包。
    server.routes['/api/update/windows-x64/stable.json'] = utf8.encode(
      await signer.envelope(payload),
    );
    final x64Manifest = await x64Service.checkAppUpdate(server.base);
    await expectLater(
      x64Service.downloadAndStageAppUpdate(
        x64Manifest!,
        server.base,
        onProgress: (_) {},
      ),
      throwsA(
        isA<UpdateException>().having(
          (error) => error.message,
          'message',
          contains('平台'),
        ),
      ),
    );
  });
}
