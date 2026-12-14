import 'package:flutter/services.dart';
import 'package:hotkey_manager/hotkey_manager.dart';

/// 全局热键。
///
/// - Ctrl+Alt+J：显示 / 隐藏桌宠
/// - Ctrl+Alt+O：开始 / 暂停专注
class HotkeyService {
  static final _toggle = HotKey(
    key: PhysicalKeyboardKey.keyJ,
    modifiers: [HotKeyModifier.control, HotKeyModifier.alt],
    identifier: 'feiyang-toggle',
  );

  static final _focus = HotKey(
    key: PhysicalKeyboardKey.keyO,
    modifiers: [HotKeyModifier.control, HotKeyModifier.alt],
    identifier: 'feiyang-focus',
  );

  Future<void> init({
    required void Function() onToggle,
    required void Function() onFocus,
  }) async {
    await hotKeyManager.register(
      _toggle,
      keyDownHandler: (_) => onToggle(),
    );
    await hotKeyManager.register(
      _focus,
      keyDownHandler: (_) => onFocus(),
    );
  }

  Future<void> dispose() => hotKeyManager.unregisterAll();
}


