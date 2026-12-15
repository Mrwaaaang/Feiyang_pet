import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:feiyang_pet/core/tray_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('托盘图标右键弹出已注册的上下文菜单', () async {
    const channel = MethodChannel('tray_manager');
    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          return null;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );
    final service = TrayService(
      onToggleVisibility: () {},
      onToggleFocus: () {},
      onOpenPanel: () {},
      onQuit: () {},
      focusLabel: () => '开始专注',
    );

    service.onTrayIconRightMouseDown();
    await Future<void>.delayed(Duration.zero);

    expect(calls, hasLength(1));
    expect(calls.single.method, 'popUpContextMenu');
  });
}
