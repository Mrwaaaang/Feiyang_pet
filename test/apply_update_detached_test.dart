import 'dart:io';

import 'package:feiyang_pet/update/update_models.dart';
import 'package:feiyang_pet/update/update_service.dart';
import 'package:flutter_test/flutter_test.dart';

import 'update_test_support.dart';

void main() {
  test('真实异步更新助手在 detached 启动方式下可完成备份替换并重启（路径含空格）', () async {
    // 路径故意包含空格，覆盖真实安装目录/应用数据目录的 `Feiyang Pet` 场景。
    final root = makeTestDir('apply detached');
    addTearDown(() async {
      for (var attempt = 0; attempt < 15; attempt++) {
        if (!root.existsSync()) return;
        try {
          root.deleteSync(recursive: true);
          return;
        } on FileSystemException {
          // 助手重新启动的 dummy exe 可能短暂占用目录。
          await Future<void>.delayed(const Duration(milliseconds: 200));
        }
      }
    });
    final support = Directory('${root.path}/support')..createSync();
    final install = Directory('${root.path}/install')..createSync();
    File(
      r'C:\Windows\System32\where.exe',
    ).copySync('${install.path}/feiyang_pet.exe');
    File('${install.path}/version.json').writeAsStringSync('old');
    final updates = Directory('${support.path}/updates')..createSync();
    final staging = Directory('${updates.path}/staging-0.5.1')..createSync();
    File('${staging.path}/version.json').writeAsStringSync('new');
    final pending = File('${updates.path}/pending_update.json')
      ..writeAsStringSync('pending');
    final service = UpdateService(
      supportDir: support,
      installDir: install,
      currentVersion: '0.5.0',
      currentBuild: 5,
      platform: 'windows-x64',
    );
    final manifest = AppUpdateManifest.fromJson({
      'version': '0.5.1',
      'build': 6,
      'minSupportedBuild': 1,
      'publishedAt': '2026-12-20T22:18:50+0800',
      'notes': <String>[],
      'package': {'url': '/files/updates/x.zip', 'sha256': 'a' * 64, 'size': 1},
    });
    final staged = StagedUpdate(
      manifest: manifest,
      stagingDir: staging,
      archivePath: '${updates.path}/x.zip',
    );
    await service.scheduleApplyUpdate(staged, parentPid: 999999);
    final log = File('${updates.path}/apply_update.log');
    final deadline = DateTime.now().add(const Duration(seconds: 25));
    while (DateTime.now().isBefore(deadline)) {
      if (log.existsSync() &&
          log.readAsStringSync().contains('relaunch requested')) {
        break;
      }
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }
    expect(
      log.existsSync() ? log.readAsStringSync() : '',
      contains('relaunch requested; ok=True'),
    );
    expect(File('${install.path}/version.json').readAsStringSync(), 'new');
    expect(
      File('${updates.path}/../updates/apply_update.json').existsSync(),
      isTrue,
    );
    expect(pending.existsSync(), isFalse);
  }, timeout: const Timeout(Duration(seconds: 45)));
}
