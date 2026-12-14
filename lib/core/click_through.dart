import 'dart:ffi';

import 'package:ffi/ffi.dart';
import 'package:win32/win32.dart';

/// Windows 点击穿透。
///
/// Flutter 窗口的类名固定为 `FLUTTER_RUNNER_WIN32_WINDOW`，加上
/// `WS_EX_LAYERED | WS_EX_TRANSPARENT` 后鼠标事件会穿过整个窗口。
/// 这是阶段 0 的验证项：不成立就要调整窗口架构。
abstract final class ClickThrough {
  static const String _windowClass = 'FLUTTER_RUNNER_WIN32_WINDOW';

  static const int _gwlExStyle = -20;
  static const int _wsExLayered = 0x00080000;
  static const int _wsExTransparent = 0x00000020;

  static int _hwnd = 0;

  static int _window() {
    if (_hwnd != 0) return _hwnd;
    final cls = _windowClass.toNativeUtf16();
    try {
      _hwnd = FindWindowW(cls, nullptr);
      return _hwnd;
    } finally {
      malloc.free(cls);
    }
  }

  static void setIgnoreMouseEvents(bool ignore) {
    final hwnd = _window();
    if (hwnd == 0) return;

    final style = GetWindowLongPtr(hwnd, _gwlExStyle);
    final next = ignore
        ? style | _wsExLayered | _wsExTransparent
        : style & ~_wsExLayered & ~_wsExTransparent;
    SetWindowLongPtr(hwnd, _gwlExStyle, next);
  }
}
