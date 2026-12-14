import 'dart:io';

import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

import 'click_through.dart';

/// 桌宠窗口：无边框、透明、置顶、不进任务栏。
class WindowService {
  WindowService._();

  static final WindowService instance = WindowService._();

  /// 桌宠默认尺寸，约等于角色高度 + 气泡预留。
  static const Size petSize = Size(240, 320);

  Future<void> setupPetWindow() async {
    await windowManager.ensureInitialized();

    const options = WindowOptions(
      size: petSize,
      minimumSize: Size(180, 240),
      maximumSize: Size(420, 560),
      center: false,
      backgroundColor: Colors.transparent,
      skipTaskbar: true,
      titleBarStyle: TitleBarStyle.hidden,
      windowButtonVisibility: false,
      alwaysOnTop: true,
    );

    await windowManager.waitUntilReadyToShow(options, () async {
      await windowManager.setAsFrameless();
      await windowManager.setBackgroundColor(Colors.transparent);
      await windowManager.setAlwaysOnTop(true);
      await windowManager.setSkipTaskbar(true);
      await windowManager.setResizable(false);
      await windowManager.setHasShadow(false);
      await windowManager.show();
    });
  }

  /// 点击穿透：仅 Windows 实现，其它平台暂不处理。
  Future<void> applyClickThrough(bool ignore) async {
    if (!Platform.isWindows) return;
    ClickThrough.setIgnoreMouseEvents(ignore);
  }

  Future<void> quit() => windowManager.destroy();
}
