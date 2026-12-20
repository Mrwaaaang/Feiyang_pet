import 'package:feiyang_pet/core/window_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('WindowService.quit 先执行聊天停止与托盘/热键清理钩子，再销毁窗口', () async {
    const channel = MethodChannel('window_manager');
    final calls = <String>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      return null;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
      WindowService.instance.beforeQuit = null;
    });

    WindowService.instance.beforeQuit = () async => calls.add('chat-shutdown');
    Future<void> cleanupTrayAndHotkeys() async {
      calls.add('tray-hotkeys-cleanup');
    }

    // 相同钩子重复注册只执行一次；热更新退出与托盘退出共用这条路径。
    WindowService.instance.addBeforeQuitHook(cleanupTrayAndHotkeys);
    WindowService.instance.addBeforeQuitHook(cleanupTrayAndHotkeys);
    WindowService.instance.addBeforeQuitHook(() async {
      calls.add('failing-hook');
      throw StateError('cleanup failed');
    });

    await WindowService.instance.quit();
    expect(calls, [
      'chat-shutdown',
      'tray-hotkeys-cleanup',
      'failing-hook',
      'destroy',
    ]);
  });
}
