import 'dart:io';

import 'package:feiyang_pet/update/update_service.dart';
import 'package:flutter_test/flutter_test.dart';

import 'update_test_support.dart';

void main() {
  final live = Platform.environment['FEIYANG_LIVE_SERVER'];
  test('真实更新服务器：验签、热更新包、DLC 下载安装与卸载', () async {
    final root = makeTestDir('live_server');
    addTearDown(() {
      if (root.existsSync()) root.deleteSync(recursive: true);
    });
    final service = UpdateService(
      supportDir: Directory('${root.path}/support'),
      installDir: Directory('${root.path}/install')..createSync(),
      currentVersion: '0.3.0',
      currentBuild: 3,
    );
    final base = Uri.parse(live!);

    final manifest = await service.checkAppUpdate(base);
    expect(manifest, isNotNull);
    expect(manifest!.version, '0.5.4');
    expect(manifest.build, 9);
    expect(manifest.minSupportedBuild, lessThanOrEqualTo(3));

    final catalog = await service.fetchDlcCatalog(base);
    expect(catalog.toolPacks.length, 7);
    expect(catalog.chatPacks.length, 3);
    expect(
      catalog.packs.map((pack) => pack.id),
      containsAll([
        'tb-cpu',
        'tb-memory',
        'tb-gpu',
        'tb-storage',
        'tb-display',
        'tb-stress',
        'tb-maintenance',
      ]),
    );
    expect(
      catalog.chatPacks.map((pack) => pack.id),
      containsAll(['chat-gemma4-e4b', 'chat-gemma3-4b', 'chat-gemma3-1b']),
    );
    expect(
      catalog.chatPacks.map((pack) => pack.chat?.supportsVision),
      containsAll([true, true, false]),
    );

    final pack = catalog.toolPacks.firstWhere(
      (item) => item.id == 'tb-display',
    );
    final installed = await service.installDlcPack(
      pack,
      base,
      onProgress: (_) {},
      onPhase: (_) {},
    );
    expect(
      File(
        '${installed.directory.path}/显示器工具/色域检测/monitorinfo.exe',
      ).existsSync(),
      isTrue,
    );
    final loaded = await service.loadInstalledDlcPacks();
    expect(loaded.single.pack.id, 'tb-display');
    await service.uninstallDlcPack('tb-display');
    expect(await service.loadInstalledDlcPacks(), isEmpty);

    final staged = await service.downloadAndStageAppUpdate(
      manifest,
      base,
      onProgress: (_) {},
    );
    expect(
      File('${staged.stagingDir.path}/feiyang_pet.exe').existsSync(),
      isTrue,
    );
    expect(File('${staged.stagingDir.path}/data/app.so').existsSync(), isTrue);
    final version = UpdateService.readVersionFile(staged.stagingDir);
    expect(version?.version, '0.5.4');
    expect(version?.build, 9);
    expect((await service.loadPendingUpdate())?.manifest.build, 9);
  }, skip: live == null ? '需要设置 FEIYANG_LIVE_SERVER' : false);
}
