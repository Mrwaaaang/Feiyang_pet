import 'dart:io';

import 'package:flutter/material.dart';
import 'package:win32/win32.dart';
import 'package:window_manager/window_manager.dart';

import 'click_through.dart';

/// 桌宠窗口：无边框、透明、置顶、不进任务栏。
class WindowService {
  WindowService._();

  static final WindowService instance = WindowService._();

  /// 桌宠默认尺寸，约等于角色高度 + 气泡预留。
  static const Size petSize = Size(240, 320);

  /// 面板尺寸：同一个窗口放大后的形状（单窗口双形态）。
  static const Size panelSize = Size(760, 620);

  Future<void> setupPetWindow({Offset? position}) async {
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
      await _place(position);
      await windowManager.show();
    });
  }

  /// 恢复上次位置；越界（例如外接屏拔掉）时夹回主屏可见区域。
  ///
  /// 注意坐标空间：`window_manager` 的 `setPosition` / `getPosition`
  /// 用逻辑像素，而 DPI 感知进程里的 `GetSystemMetrics` 返回物理像素，
  /// 所以这里要先按 DPI 折算，否则 150% 缩放下窗口会被推到屏幕外。
  Future<void> _place(Offset? saved) async {
    final dpi = GetDpiForSystem();
    final scale = dpi > 0 ? dpi / 96.0 : 1.0;
    final screenW = GetSystemMetrics(SM_CXSCREEN) / scale;
    final screenH = GetSystemMetrics(SM_CYSCREEN) / scale;
    final fallback = Offset(
      screenW - petSize.width - 48,
      screenH - petSize.height - 96,
    );
    final target = saved ?? fallback;
    final maxX = (screenW - petSize.width).clamp(0.0, double.infinity);
    final maxY = (screenH - petSize.height).clamp(0.0, double.infinity);
    final x = target.dx.clamp(0.0, maxX).toDouble();
    final y = target.dy.clamp(0.0, maxY).toDouble();
    await windowManager.setPosition(Offset(x, y));
  }

  /// 点击穿透：仅 Windows 实现，其它平台暂不处理。
  Future<void> applyClickThrough(bool ignore) async {
    if (!Platform.isWindows) return;
    ClickThrough.setIgnoreMouseEvents(ignore);
  }

  /// 桌宠 → 面板：窗口原地放大，取消置顶、进任务栏。
  Future<void> enterPanel() async {
    await windowManager.setAlwaysOnTop(false);
    await windowManager.setSkipTaskbar(false);
    await windowManager.setMinimumSize(panelSize);
    await windowManager.setMaximumSize(panelSize);
    await windowManager.setSize(panelSize);
    await windowManager.center();
    await windowManager.show();
    // 取消置顶后要显式抢一次前台，否则面板可能被浏览器压住
    await windowManager.focus();
  }

  /// 面板 → 桌宠：恢复小窗、置顶、回到上次位置。
  Future<void> restorePet(Offset? position) async {
    await windowManager.setMinimumSize(const Size(180, 240));
    await windowManager.setMaximumSize(const Size(420, 560));
    await windowManager.setSize(petSize);
    await _place(position);
    await windowManager.setAlwaysOnTop(true);
    await windowManager.setSkipTaskbar(true);
    await windowManager.show();
  }

  Future<void> quit() => windowManager.destroy();
}
