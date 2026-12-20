import 'dart:ffi';

import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart';
import 'package:win32/win32.dart';

/// Windows 点击穿透。
///
/// Flutter 窗口的类名在所有 Flutter 应用间共用
/// （`FLUTTER_RUNNER_WIN32_WINDOW`），所以不能只用类名查找，
/// 否则会命中机器上其它 Flutter 应用的窗口。这里按当前进程 ID 过滤。
///
/// 加上 `WS_EX_LAYERED | WS_EX_TRANSPARENT` 后鼠标事件会穿过整个窗口。
abstract final class ClickThrough {
  static const int _gwlExStyle = -20;
  static const int _wsExLayered = 0x00080000;
  static const int _wsExTransparent = 0x00000020;

  static const String _flutterWindowClass = 'FLUTTER_RUNNER_WIN32_WINDOW';

  static int _hwnd = 0;
  static int _hit = 0;

  static int _onWindow(int hwnd, int lParam) {
    final pid = calloc<Uint32>();
    GetWindowThreadProcessId(hwnd, pid);
    final sameProcess = pid.value == lParam;
    calloc.free(pid);
    if (!sameProcess) return 1;

    // 过滤同进程内的托盘消息窗、IME 等隐藏辅助窗口，仅命中 Flutter 主窗口。
    final classBuf = wsalloc(256);
    final len = GetClassName(hwnd, classBuf, 256);
    final className = len > 0 ? classBuf.toDartString() : '';
    free(classBuf);
    if (className != _flutterWindowClass) return 1;

    _hit = hwnd;
    return 0;
  }

  static int _window() {
    if (_hwnd != 0) return _hwnd;
    _hit = 0;
    final proc = Pointer.fromFunction<EnumWindowsProc>(_onWindow, 1);
    EnumWindows(proc, GetCurrentProcessId());
    _hwnd = _hit;
    return _hwnd;
  }

  /// 桌宠窗口句柄，供全屏检测等模块排除自身。
  static int get handle => _window();

  @visibleForTesting
  static int updatedExtendedStyle(int style, bool ignoreMouseEvents) {
    if (ignoreMouseEvents) {
      return style | _wsExLayered | _wsExTransparent;
    }
    return style & ~_wsExTransparent;
  }

  static int withoutTransparencyStyles(int style) {
    return style & ~(_wsExLayered | _wsExTransparent);
  }

  static void setIgnoreMouseEvents(bool ignore) {
    final hwnd = _window();
    if (hwnd == 0) return;

    final style = GetWindowLongPtr(hwnd, _gwlExStyle);
    final next = updatedExtendedStyle(style, ignore);
    SetWindowLongPtr(hwnd, _gwlExStyle, next);
  }
}
