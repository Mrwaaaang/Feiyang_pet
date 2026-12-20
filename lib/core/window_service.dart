import 'dart:ffi' hide Size;
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:flutter/material.dart';
import 'package:win32/win32.dart';
import 'package:window_manager/window_manager.dart';

import 'app_logger.dart';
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

  /// 呈现桌宠窗口并确保色键透明合成处于有效状态。
  ///
  /// Windows 下若初始窗口尺寸与桌宠尺寸相同（未触发 `WM_SIZE`），
  /// 开启 `WS_EX_LAYERED + LWA_COLORKEY` 后 Flutter 子视图交换链可能保持全黑空白；
  /// 这里补一次 1px 尺寸脉冲强制触发 `WM_SIZE` 与重绘。
  Future<void> showPetWindow() async {
    ClickThrough.setIgnoreMouseEvents(false);
    await windowManager.setAlwaysOnTop(true);
    await windowManager.setSkipTaskbar(true);
    await windowManager.show();
    _enablePetTransparency();
    await _nudgeSurfaceRedraw();
  }

  /// 通过 1px 宽度脉冲触发一次 `WM_SIZE`，唤醒分层透明窗口下的 Flutter 表面呈现。
  Future<void> _nudgeSurfaceRedraw() async {
    if (!Platform.isWindows) return;
    final hwnd = ClickThrough.handle;
    if (hwnd == 0) return;

    final rect = calloc<RECT>();
    int width = 0;
    int height = 0;
    try {
      if (GetWindowRect(hwnd, rect) == 0) return;
      width = rect.ref.right - rect.ref.left;
      height = rect.ref.bottom - rect.ref.top;
    } finally {
      calloc.free(rect);
    }
    if (width <= 0 || height <= 0) return;

    const flags = SWP_NOMOVE | SWP_NOZORDER | SWP_NOACTIVATE;
    SetWindowPos(hwnd, 0, 0, 0, width + 1, height, flags);
    await Future<void>.delayed(const Duration(milliseconds: 30));
    if (ClickThrough.handle != hwnd) return;
    SetWindowPos(hwnd, 0, 0, 0, width, height, flags);
  }

  void _enablePetTransparency() {
    try {
      final hwnd = ClickThrough.handle;
      if (hwnd == 0) {
        AppLogger.logError('WindowService', '无法找到桌宠窗口，跳过透明合成。');
        return;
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
    } catch (e, st) {
      AppLogger.logError('WindowService._enablePetTransparency', e, st);
    }
  }

  void _disablePetTransparency() {
    try {
      final hwnd = ClickThrough.handle;
      if (hwnd == 0) {
        AppLogger.logError('WindowService', '无法找到桌宠窗口，跳过关闭透明合成。');
        return;
      }

      final style = GetWindowLongPtr(hwnd, -20);
      _setExtendedStyle(
        hwnd,
        ClickThrough.withoutTransparencyStyles(style),
        '关闭分层窗口失败',
      );

      _setDwmFrame(hwnd, extend: false);
      _refreshWindowFrame(hwnd, '刷新普通窗口样式失败');
    } catch (e, st) {
      AppLogger.logError('WindowService._disablePetTransparency', e, st);
    }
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

  /// 获取包含指定逻辑坐标点（或当前窗口）的显示器工作区（逻辑像素，自动扣除任务栏并支持多屏）。
  Rect _monitorWorkAreaLogical({Offset? savedLogical}) {
    final sysDpi = GetDpiForSystem();
    final sysScale = sysDpi > 0 ? sysDpi / 96.0 : 1.0;

    int hMonitor = 0;
    if (savedLogical != null) {
      final pt = calloc<POINT>()
        ..ref.x = (savedLogical.dx * sysScale).round()
        ..ref.y = (savedLogical.dy * sysScale).round();
      try {
        hMonitor = MonitorFromPoint(pt.ref, MONITOR_DEFAULTTONEAREST);
      } finally {
        calloc.free(pt);
      }
    } else {
      final hwnd = ClickThrough.handle;
      if (hwnd != 0) {
        hMonitor = MonitorFromWindow(hwnd, MONITOR_DEFAULTTOPRIMARY);
      }
    }

    if (hMonitor != 0) {
      final info = calloc<MONITORINFO>()..ref.cbSize = sizeOf<MONITORINFO>();
      final dpiX = calloc<Uint32>();
      final dpiY = calloc<Uint32>();
      try {
        if (GetMonitorInfo(hMonitor, info) != 0) {
          var scale = sysScale;
          if (GetDpiForMonitor(
                hMonitor,
                MONITOR_DPI_TYPE.MDT_EFFECTIVE_DPI,
                dpiX,
                dpiY,
              ) ==
              S_OK) {
            if (dpiX.value > 0) {
              scale = dpiX.value / 96.0;
            }
          }
          final work = info.ref.rcWork;
          return Rect.fromLTRB(
            work.left / scale,
            work.top / scale,
            work.right / scale,
            work.bottom / scale,
          );
        }
      } finally {
        calloc.free(dpiX);
        calloc.free(dpiY);
        calloc.free(info);
      }
    }

    final screenW = GetSystemMetrics(SM_CXSCREEN) / sysScale;
    final screenH = GetSystemMetrics(SM_CYSCREEN) / sysScale;
    return Rect.fromLTWH(0, 0, screenW, screenH);
  }

  /// 恢复上次位置；越界（例如外接屏拔掉）时夹回所在显示器可见工作区。
  ///
  /// 注意坐标空间：`window_manager` 的 `setPosition` / `getPosition`
  /// 用逻辑像素，而 DPI 感知进程里的 Win32 屏幕坐标是物理像素，
  /// 所以这里按显示器 DPI 折算，避免高缩放下窗口被推到屏幕外。
  Future<void> _place(Offset? saved) async {
    final work = _monitorWorkAreaLogical(savedLogical: saved);
    final fallback = Offset(
      work.right - petSize.width - 48,
      work.bottom - petSize.height - 48,
    );
    final target = saved ?? fallback;
    final maxX = (work.right - petSize.width) < work.left
        ? work.left
        : work.right - petSize.width;
    final maxY = (work.bottom - petSize.height) < work.top
        ? work.top
        : work.bottom - petSize.height;
    final x = target.dx.clamp(work.left, maxX).toDouble();
    final y = target.dy.clamp(work.top, maxY).toDouble();
    await windowManager.setPosition(Offset(x, y));
  }

  /// 点击穿透：仅 Windows 实现，其它平台暂不处理。
  Future<void> applyClickThrough(bool ignore) async {
    if (!Platform.isWindows) return;
    ClickThrough.setIgnoreMouseEvents(ignore);
  }

  /// 桌宠 → 中转抽屉态：保持透明与置顶，在所在屏幕内侧展开轻量中转站。
  Future<ShelfSide> enterDropShelf(Offset? petPosition) async {
    final work = _monitorWorkAreaLogical(savedLogical: petPosition);
    final fallback = Offset(
      work.right - petSize.width - 48,
      work.bottom - petSize.height - 48,
    );
    final target = petPosition ?? fallback;
    final maxY = (work.bottom - shelfSize.height) < work.top
        ? work.top
        : work.bottom - shelfSize.height;
    final geometry = computeShelfGeometry(
      petX: target.dx,
      petY: target.dy.clamp(work.top, maxY).toDouble(),
      petWidth: petSize.width,
      petHeight: petSize.height,
      shelfWidth: shelfWidth,
      workAreaLeft: work.left,
      workAreaRight: work.right,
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

  /// 桌宠 → 面板：窗口原地放大，取消置顶、进任务栏，并在当前显示器工作区居中。
  Future<void> enterPanel({Offset? anchorPosition}) async {
    final work = _monitorWorkAreaLogical(savedLogical: anchorPosition);
    final targetSize = Size(
      panelSize.width.clamp(
        760.0,
        (work.width - 48).clamp(760.0, double.infinity),
      ),
      panelSize.height.clamp(
        600.0,
        (work.height - 48).clamp(600.0, double.infinity),
      ),
    );
    final centerX = work.left + ((work.width - targetSize.width) / 2);
    final centerY = work.top + ((work.height - targetSize.height) / 2);

    ClickThrough.setIgnoreMouseEvents(false);
    _disablePetTransparency();
    await windowManager.setAlwaysOnTop(false);
    await windowManager.setSkipTaskbar(false);
    await windowManager.setMinimumSize(targetSize);
    await windowManager.setMaximumSize(targetSize);
    await windowManager.setSize(targetSize);
    await windowManager.setPosition(Offset(centerX, centerY));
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
