import 'dart:ffi';

import 'package:ffi/ffi.dart';
import 'package:win32/win32.dart';

import 'click_through.dart';

/// 全屏检测：前台窗口铺满主屏时视为全屏，桌宠应暂时隐藏。
///
/// 轮询而不是钩子：2 秒一次的开销可以忽略，也避免安装全局钩子带来的权限问题。
class FullscreenWatcher {
  FullscreenWatcher(this.onChanged);

  final void Function(bool fullscreen) onChanged;

  static const _interval = Duration(seconds: 2);

  bool _last = false;
  bool _running = false;

  void start() {
    if (_running) return;
    _running = true;
    _tick();
  }

  void stop() {
    _running = false;
  }

  void _tick() {
    if (!_running) return;
    final now = _isFullscreen();
    if (now != _last) {
      _last = now;
      onChanged(now);
    }
    Future<void>.delayed(_interval, _tick);
  }

  bool _isFullscreen() {
    final hwnd = GetForegroundWindow();
    if (hwnd == 0) return false;
    if (hwnd == ClickThrough.handle) return false;

    final rect = calloc<RECT>();
    final ok = GetWindowRect(hwnd, rect);
    final width = rect.ref.right - rect.ref.left;
    final height = rect.ref.bottom - rect.ref.top;
    calloc.free(rect);
    if (ok == 0) return false;

    final screenW = GetSystemMetrics(SM_CXSCREEN);
    final screenH = GetSystemMetrics(SM_CYSCREEN);
    return width >= screenW && height >= screenH;
  }
}
