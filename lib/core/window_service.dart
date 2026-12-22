import 'dart:ffi' hide Size;
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:flutter/material.dart';
import 'package:win32/win32.dart';
import 'package:window_manager/window_manager.dart';

import 'click_through.dart';

enum ShelfSide { left, right }

class ShelfWindowGeometry {
  const ShelfWindowGeometry({
    required this.originX,
    required this.originY,
    required this.width,
    required this.height,
    required this.side,
  });

  final double originX;
  final double originY;
  final double width;
  final double height;
  final ShelfSide side;
}

/// Pure anchor computation so expanding the drop shelf keeps the pet visually
/// anchored and avoids clipping outside the screen work area.
ShelfWindowGeometry computeShelfGeometry({
  required double petX,
  required double petY,
  required double petWidth,
  required double petHeight,
  required double shelfWidth,
  required double workAreaLeft,
  required double workAreaRight,
}) {
  final spaceRight = workAreaRight - (petX + petWidth);
  final spaceLeft = petX - workAreaLeft;
  final expandRight = spaceRight >= shelfWidth || spaceLeft < shelfWidth;
  final side = expandRight ? ShelfSide.right : ShelfSide.left;
  final totalWidth = petWidth + shelfWidth;
  final rawX = side == ShelfSide.left ? petX - shelfWidth : petX;
  final maxX = (workAreaRight - totalWidth) < workAreaLeft
      ? workAreaLeft
      : workAreaRight - totalWidth;
  final clampedX = rawX.clamp(workAreaLeft, maxX).toDouble();

  return ShelfWindowGeometry(
    originX: clampedX,
    originY: petY,
    width: totalWidth,
    height: petHeight,
    side: side,
  );
}

/// 桌宠窗口：无边框、透明、置顶、不进任务栏。
class WindowService {
  WindowService._();

  static final WindowService instance = WindowService._();

  /// 退出窗口前执行的清理钩子（例如停止本地聊天模型子进程）；失败不阻塞退出。
  Future<void> Function()? beforeQuit;

  final List<Future<void> Function()> _beforeQuitHooks = [];

  /// 追加退出前清理（托盘、全局热键、全屏监听等）；热更新与托盘退出共用同一路径。
  void addBeforeQuitHook(Future<void> Function() hook) {
    if (!_beforeQuitHooks.contains(hook)) _beforeQuitHooks.add(hook);
  }

  static const int _transparencyKeyArgb = 0xFF010101;
  static const Color transparencyKeyColor = Color(_transparencyKeyArgb);

  /// 桌宠默认尺寸，约等于角色高度 + 气泡预留。
  static const Size petSize = Size(240, 320);

  /// 中转抽屉宽度：贴在飞扬娘侧边的轻量浮窗。
  static const double shelfWidth = 280;

  /// 中转抽屉态总尺寸：桌宠 240 + 抽屉 280。
  static const Size shelfSize = Size(520, 320);

  /// 面板尺寸：同一个窗口放大后的形状（单窗口三形态）。
  static const Size panelSize = Size(1040, 740);

  Future<void> setupPetWindow({Offset? position}) async {
    await windowManager.ensureInitialized();

    const options = WindowOptions(
      size: petSize,
      minimumSize: Size(180, 240),
      maximumSize: Size(420, 560),
      center: false,
      skipTaskbar: true,
      titleBarStyle: TitleBarStyle.hidden,
      windowButtonVisibility: false,
      alwaysOnTop: true,
    );

    await windowManager.waitUntilReadyToShow(options, () async {
      await windowManager.setAsFrameless();
      await windowManager.setAlwaysOnTop(true);
      await windowManager.setSkipTaskbar(true);
      await windowManager.setResizable(false);
      await windowManager.setHasShadow(false);
      await _place(position);
      ClickThrough.setIgnoreMouseEvents(false);
      _enablePetTransparency();
      await windowManager.show();
    });
  }

  void _enablePetTransparency() {
    final hwnd = ClickThrough.handle;
    if (hwnd == 0) {
      throw StateError('无法找到桌宠窗口，不能启用透明合成。');
    }

    final style = GetWindowLongPtr(hwnd, -20);
    _setExtendedStyle(hwnd, style | WS_EX_LAYERED, '启用分层窗口失败');

    const color = _transparencyKeyArgb;
    if (SetLayeredWindowAttributes(
          hwnd,
          RGB((color >> 16) & 0xFF, (color >> 8) & 0xFF, color & 0xFF),
          0,
          LWA_COLORKEY,
        ) ==
        0) {
      final error = GetLastError();
      throw StateError('设置透明色失败：Win32 error $error');
    }

    _setDwmFrame(hwnd, extend: true);
    _refreshWindowFrame(hwnd, '刷新透明窗口样式失败');
  }

  void _disablePetTransparency() {
    final hwnd = ClickThrough.handle;
    if (hwnd == 0) {
      throw StateError('无法找到桌宠窗口，不能关闭透明合成。');
    }

    final style = GetWindowLongPtr(hwnd, -20);
    _setExtendedStyle(
      hwnd,
      ClickThrough.withoutTransparencyStyles(style),
      '关闭分层窗口失败',
    );

    _setDwmFrame(hwnd, extend: false);
    _refreshWindowFrame(hwnd, '刷新普通窗口样式失败');
  }

  void _setExtendedStyle(int hwnd, int style, String errorMessage) {
    SetLastError(0);
    final previousStyle = SetWindowLongPtr(hwnd, -20, style);
    if (previousStyle == 0) {
      final error = GetLastError();
      if (error != 0) {
        throw StateError('$errorMessage：Win32 error $error');
      }
    }
  }

  void _setDwmFrame(int hwnd, {required bool extend}) {
    final margins = calloc<MARGINS>();
    if (extend) {
      margins.ref
        ..cxLeftWidth = -1
        ..cxRightWidth = -1
        ..cyTopHeight = -1
        ..cyBottomHeight = -1;
    }

    try {
      final result = DwmExtendFrameIntoClientArea(hwnd, margins);
      if (result != S_OK) {
        final hresult = (result & 0xFFFFFFFF).toRadixString(16).padLeft(8, '0');
        throw StateError('DwmExtendFrameIntoClientArea 失败：HRESULT 0x$hresult');
      }
    } finally {
      calloc.free(margins);
    }
  }

  void _refreshWindowFrame(int hwnd, String errorMessage) {
    final positioned = SetWindowPos(
      hwnd,
      0,
      0,
      0,
      0,
      0,
      SWP_NOMOVE |
          SWP_NOSIZE |
          SWP_NOACTIVATE |
          SWP_NOZORDER |
          SWP_FRAMECHANGED,
    );
    if (positioned == 0) {
      final error = GetLastError();
      throw StateError('$errorMessage：Win32 error $error');
    }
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

  /// 桌宠 → 中转抽屉态：保持透明与置顶，在屏幕内侧展开轻量中转站。
  Future<ShelfSide> enterDropShelf(Offset? petPosition) async {
    final dpi = GetDpiForSystem();
    final scale = dpi > 0 ? dpi / 96.0 : 1.0;
    final screenW = GetSystemMetrics(SM_CXSCREEN) / scale;
    final screenH = GetSystemMetrics(SM_CYSCREEN) / scale;
    final fallback = Offset(
      screenW - petSize.width - 48,
      screenH - petSize.height - 96,
    );
    final target = petPosition ?? fallback;
    final geometry = computeShelfGeometry(
      petX: target.dx,
      petY: target.dy
          .clamp(0.0, (screenH - shelfSize.height).clamp(0.0, double.infinity))
          .toDouble(),
      petWidth: petSize.width,
      petHeight: petSize.height,
      shelfWidth: shelfWidth,
      workAreaLeft: 0,
      workAreaRight: screenW,
    );

    ClickThrough.setIgnoreMouseEvents(false);
    await windowManager.setMinimumSize(shelfSize);
    await windowManager.setMaximumSize(shelfSize);
    await windowManager.setSize(shelfSize);
    await windowManager.setPosition(Offset(geometry.originX, geometry.originY));
    _enablePetTransparency();
    await windowManager.setAlwaysOnTop(true);
    await windowManager.setSkipTaskbar(true);
    await windowManager.show();
    return geometry.side;
  }

  /// 桌宠 → 面板：窗口原地放大，取消置顶、进任务栏。
  Future<void> enterPanel() async {
    final dpi = GetDpiForSystem();
    final scale = dpi > 0 ? dpi / 96.0 : 1.0;
    final screenW = GetSystemMetrics(SM_CXSCREEN) / scale;
    final screenH = GetSystemMetrics(SM_CYSCREEN) / scale;
    final targetSize = Size(
      panelSize.width.clamp(
        760.0,
        (screenW - 48).clamp(760.0, double.infinity),
      ),
      panelSize.height.clamp(
        600.0,
        (screenH - 64).clamp(600.0, double.infinity),
      ),
    );

    ClickThrough.setIgnoreMouseEvents(false);
    _disablePetTransparency();
    await windowManager.setAlwaysOnTop(false);
    await windowManager.setSkipTaskbar(false);
    await windowManager.setMinimumSize(targetSize);
    await windowManager.setMaximumSize(targetSize);
    await windowManager.setSize(targetSize);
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
    _enablePetTransparency();
    await windowManager.setAlwaysOnTop(true);
    await windowManager.setSkipTaskbar(true);
    await windowManager.show();
  }

  Future<void> quit() async {
    final hook = beforeQuit;
    if (hook != null) {
      try {
        await hook().timeout(const Duration(seconds: 5));
      } catch (_) {
        // 清理失败不能阻止窗口关闭。
      }
    }
    for (final extra in List<Future<void> Function()>.of(_beforeQuitHooks)) {
      try {
        await extra().timeout(const Duration(seconds: 5));
      } catch (_) {
        // 托盘/热键清理失败不能阻止窗口关闭。
      }
    }
    await windowManager.destroy();
  }
}
