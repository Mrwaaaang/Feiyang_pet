import 'dart:convert';
import 'dart:io';

import 'package:feiyang_pet/update/apply_update_script.dart';
import 'package:flutter_test/flutter_test.dart';

import 'update_test_support.dart';

void main() {
  test('重启更新助手等待旧进程，备份并替换文件，然后重新启动', () async {
    final root = makeTestDir('apply_helper');
    addTearDown(() async {
      for (var attempt = 0; attempt < 15; attempt++) {
        if (!root.existsSync()) return;
        try {
          root.deleteSync(recursive: true);
          return;
        } on FileSystemException {
          // 系统刚启动的 relaunch.exe 可能短暂占用工作目录，稍候重试。
          await Future<void>.delayed(const Duration(milliseconds: 200));
        }
      }
    });
    final install = Directory('${root.path}/install')..createSync();
    final source = Directory('${root.path}/staging')..createSync();
    final backup = Directory('${root.path}/backup');
    // 用系统自带的真实 EXE 模拟重启，避免测试时 .cmd 文件触发安全警告框。
    File(
      r'C:\Windows\System32\where.exe',
    ).copySync('${install.path}/relaunch.exe');
    File('${install.path}/feiyang_pet.exe').writeAsBytesSync([1, 1]);
    File('${install.path}/data/app.so').parent.createSync(recursive: true);
    File('${install.path}/data/app.so').writeAsBytesSync([1, 1, 1]);
    File('${install.path}/version.json').writeAsStringSync('old-version');
    Directory('${source.path}/data').createSync(recursive: true);
    File('${source.path}/data/app.so').writeAsBytesSync([2, 2, 2, 2]);
    File('${source.path}/version.json').writeAsStringSync('new-version');

    final helper = File('${root.path}/apply_update.ps1')
      ..writeAsStringSync(kApplyUpdateScript, flush: true);
    final pending = File('${root.path}/pending_update.json')
      ..writeAsStringSync('pending');
    final config = File('${root.path}/apply_update.json');
    config.writeAsStringSync(
      jsonEncode({
        'parentPid': 999999,
        'sourceDir': source.path,
        'installDir': install.path,
        'backupDir': backup.path,
        'exeName': 'relaunch.exe',
        'pendingFile': pending.path,
        'logFile': '${root.path}/apply.log',
      }),
    );

    final result = await Process.run(
      'powershell.exe',
      [
        '-NoProfile',
        '-ExecutionPolicy',
        'Bypass',
        '-File',
        helper.path,
        config.path,
      ],
      stdoutEncoding: utf8,
      stderrEncoding: utf8,
    ).timeout(const Duration(seconds: 45));
    expect(result.exitCode, 0, reason: '${result.stderr}');

    expect(File('${install.path}/data/app.so').readAsBytesSync(), [2, 2, 2, 2]);
    expect(
      File('${install.path}/version.json').readAsStringSync(),
      'new-version',
    );
    expect(File('${backup.path}/data/app.so').readAsBytesSync(), [1, 1, 1]);
    expect(pending.existsSync(), isFalse);
    final logFile = File('${root.path}/apply.log');
    final deadline = DateTime.now().add(const Duration(seconds: 10));
    while (!logFile.readAsStringSync().contains(
          'relaunch requested; ok=True',
        ) &&
        DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 150));
    }
    final log = logFile.readAsStringSync();
    expect(log, contains('copied 2 files'));
    expect(log, contains('relaunch requested; ok=True'));
  });
}
