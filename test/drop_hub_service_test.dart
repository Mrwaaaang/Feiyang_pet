import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:feiyang_pet/core/window_service.dart';
import 'package:feiyang_pet/toolbox/drop_hub_models.dart';
import 'package:feiyang_pet/toolbox/drop_hub_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('feiyang_pet/drop_hub');

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      switch (call.method) {
        case 'copyFilesToClipboard':
          return true;
        case 'readClipboardFiles':
          return <String>[r'C:\tmp\clip.png'];
        case 'pickFiles':
          return <String>[r'C:\tmp\picked.docx'];
        case 'startDragOut':
          return 'dropped';
        case 'forceDelete':
          return true;
        case 'getLockingProcesses':
          return <Map<String, Object?>>[];
        case 'terminateProcess':
        case 'openInExplorer':
          return true;
        default:
          return null;
      }
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('dedupes dropped paths and restores stash after restart', () async {
    final service = DropHubService();
    await service.init();

    service.handleIncomingPaths(<String>[
      r'C:\tmp\a.pdf',
      r'C:\tmp\b.txt',
      r'C:\tmp\a.pdf',
    ]);

    expect(service.stash, hasLength(2));
    expect(service.dropSignal, 1);
    expect(service.lastDroppedBatch, hasLength(3));

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getStringList('dropHub.stash.v1'), hasLength(2));

    final restored = DropHubService();
    await restored.init();
    expect(restored.stash.map((item) => item.path), contains(r'C:\tmp\a.pdf'));
    expect(restored.stash.map((item) => item.path), contains(r'C:\tmp\b.txt'));
  });

  test('removing and clearing stash keeps the list in sync', () async {
    final service = DropHubService();
    await service.init();
    service.handleIncomingPaths(<String>[r'C:\tmp\a.pdf', r'C:\tmp\b.pdf']);

    service.removeStashAt(0);
    expect(service.stash.single.name, 'b.pdf');

    service.clearStash();
    expect(service.stash, isEmpty);
  });

  test('native actions report results and successful force delete drops item',
      () async {
    final service = DropHubService();
    await service.init();
    service.handleIncomingPaths(<String>[r'C:\tmp\a.pdf']);

    expect(await service.startDragOut(<String>[r'C:\tmp\a.pdf']), 'dropped');
    final result = await service.forceDelete(r'C:\tmp\a.pdf');
    expect(result.ok, isTrue);
    expect(result.error, isNull);
    expect(service.stash, isEmpty);
  });

  test('drag state and clipboard/picker helpers update DropHubService', () async {
    final service = DropHubService();
    await service.init();

    service.setDragState(entering: true, fileCount: 3);
    expect(service.isDraggingOver, isTrue);
    expect(service.draggingFileCount, 3);

    service.setDragState(entering: false, fileCount: 0);
    expect(service.isDraggingOver, isFalse);
    expect(service.draggingFileCount, 0);

    expect(await service.pasteFilesFromClipboard(), 1);
    expect(await service.pickAndAddFiles(), 1);
    expect(
      service.stash.map((e) => e.path),
      containsAll(<String>[r'C:\tmp\clip.png', r'C:\tmp\picked.docx']),
    );
    expect(await service.copyFilesToClipboard(<String>[r'C:\tmp\clip.png']), isTrue);
  });

  test('computeShelfGeometry keeps pet anchored inside screen bounds', () {
    final rightSide = computeShelfGeometry(
      petX: 100,
      petY: 200,
      petWidth: 240,
      petHeight: 320,
      shelfWidth: 280,
      workAreaLeft: 0,
      workAreaRight: 1280,
    );
    expect(rightSide.side, ShelfSide.right);
    expect(rightSide.originX, 100);
    expect(rightSide.width, 520);

    final leftSide = computeShelfGeometry(
      petX: 980,
      petY: 200,
      petWidth: 240,
      petHeight: 320,
      shelfWidth: 280,
      workAreaLeft: 0,
      workAreaRight: 1280,
    );
    expect(leftSide.side, ShelfSide.left);
    expect(leftSide.originX, 700);
    expect(leftSide.width, 520);
  });

  test('structured forceDelete handles unlocked delete, locked, reboot, and protected states', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      if (call.method != 'forceDelete') return null;
      final args = call.arguments as Map<Object?, Object?>;
      final path = args['path'] as String;
      if (path.contains('unlocked')) {
        return <String, Object?>{
          'ok': true,
          'status': 'deleted',
          'killedProcesses': <String>['notepad.exe (PID: 1234)'],
          'remainingLocks': <Map<String, Object?>>[],
          'scheduledOnReboot': false,
        };
      }
      if (path.contains('locked')) {
        return <String, Object?>{
          'ok': false,
          'status': 'locked',
          'killedProcesses': <String>[],
          'remainingLocks': <Map<String, Object?>>[
            <String, Object?>{'pid': 4, 'name': 'System', 'appType': 6},
            <String, Object?>{'pid': 500, 'name': 'explorer.exe', 'appType': 4},
          ],
          'scheduledOnReboot': false,
        };
      }
      if (path.contains('reboot')) {
        return <String, Object?>{
          'ok': true,
          'status': 'scheduled_reboot',
          'killedProcesses': <String>[],
          'remainingLocks': <Map<String, Object?>>[],
          'scheduledOnReboot': true,
        };
      }
      return <String, Object?>{
        'ok': false,
        'status': 'protected',
        'error': 'Protected path',
      };
    });

    final service = DropHubService();
    await service.init();
    service.handleIncomingPaths(<String>[
      r'C:\tmp\unlocked.txt',
      r'C:\tmp\locked.txt',
      r'C:\tmp\reboot.txt',
    ]);

    final deleted = await service.forceDelete(r'C:\tmp\unlocked.txt');
    expect(deleted.ok, isTrue);
    expect(deleted.killedProcesses, hasLength(1));
    expect(deleted.displayMessage, contains('已解除 1 个进程占用'));
    expect(service.stash.map((e) => e.path), isNot(contains(r'C:\tmp\unlocked.txt')));

    final locked = await service.forceDelete(r'C:\tmp\locked.txt');
    expect(locked.ok, isFalse);
    expect(locked.status, 'locked');
    expect(locked.remainingLocks[0].isCritical, isTrue);
    expect(locked.remainingLocks[1].isExplorer, isTrue);
    expect(locked.displayMessage, contains('仍有 2 个进程占用'));
    expect(service.stash.map((e) => e.path), contains(r'C:\tmp\locked.txt'));

    final reboot = await service.forceDelete(
      r'C:\tmp\reboot.txt',
      unlockProcesses: false,
      shredContent: false,
      scheduleOnReboot: true,
    );
    expect(reboot.ok, isTrue);
    expect(reboot.scheduledOnReboot, isTrue);
    expect(reboot.displayMessage, contains('重启后删除计划'));
    // Scheduled items still exist on disk until reboot, so keep in stash.
    expect(service.stash.map((e) => e.path), contains(r'C:\tmp\reboot.txt'));

    final protectedRes = await service.forceDelete(r'C:\Windows');
    expect(protectedRes.ok, isFalse);
    expect(protectedRes.displayMessage, contains('受保护的系统目录'));

    const needAdmin = ForceDeleteResult(ok: false, status: 'need_admin');
    expect(needAdmin.displayMessage, contains('管理员权限'));
    const notFound = ForceDeleteResult(ok: false, status: 'not_found');
    expect(notFound.displayMessage, contains('不存在'));
  });

  test('second-instance notification increments activateSignal', () async {
    final service = DropHubService();
    await service.init();
    expect(service.activateSignal, 0);

    await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .handlePlatformMessage(
          channel.name,
          const StandardMethodCodec().encodeMethodCall(
            const MethodCall('onSecondInstanceLaunched'),
          ),
          (_) {},
        );
    expect(service.activateSignal, 1);
  });
}
