import 'dart:async';
import 'dart:ffi';

import 'package:ffi/ffi.dart';
import 'package:win32/win32.dart';

import 'click_through.dart';

/// 全屏检测：前台窗口铺满所在显示器时视为全屏，桌宠应暂时隐藏。
///
/// 轮询而不是钩子：2 秒一次的开销可以忽略，也避免安装全局钩子带来的权限问题。
class FullscreenWatcher {
  FullscreenWatcher(this.onChanged);

  final void Function(bool fullscreen) onChanged;

  static const _interval = Duration(seconds: 2);
  static const _ignoredClasses = <String>{
    'Progman',
    'WorkerW',
    'Shell_TrayWnd',
    'Shell_SecondaryTrayWnd',
  };

  bool _last = false;
  Timer? _timer;

  void start() {
    if (_timer != null) return;
    _tick();
    _timer = Timer.periodic(_interval, (_) => _tick());
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  void _tick() {
    final now = _isFullscreen();
    if (now != _last) {
      _last = now;
      onChanged(now);
    }
  }

  bool _isFullscreen() {
    final hwnd = GetForegroundWindow();
    if (hwnd == 0) return false;
    if (hwnd == ClickThrough.handle) return false;
    if (IsWindowVisible(hwnd) == 0 || IsIconic(hwnd) != 0) return false;

    final classBuf = wsalloc(256);
    final len = GetClassName(hwnd, classBuf, 256);
    final className = len > 0 ? classBuf.toDartString() : '';
    free(classBuf);
    if (_ignoredClasses.contains(className)) return false;

    final rect = calloc<RECT>();
    final ok = GetWindowRect(hwnd, rect);
    final width = rect.ref.right - rect.ref.left;
    final height = rect.ref.bottom - rect.ref.top;
    calloc.free(rect);
    if (ok == 0) return false;

    final hMonitor = MonitorFromWindow(hwnd, MONITOR_DEFAULTTOPRIMARY);
    final info = calloc<MONITORINFO>()..ref.cbSize = sizeOf<MONITORINFO>();
    try {
      if (GetMonitorInfo(hMonitor, info) != 0) {
        final monW = info.ref.rcMonitor.right - info.ref.rcMonitor.left;
        final monH = info.ref.rcMonitor.bottom - info.ref.rcMonitor.top;
        return width >= monW && height >= monH;
      }
    } finally {
      calloc.free(info);
    }

    final screenW = GetSystemMetrics(SM_CXSCREEN);
    final screenH = GetSystemMetrics(SM_CYSCREEN);
    return width >= screenW && height >= screenH;
  }
}
