import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../mascot/mascot_config.dart';

/// 应用配置：主题、台词风格、显示开关。
///
/// 桌宠窗只有一只角色，展示位开关统一按总开关处理，沿用 mascot 组件的
/// `ConfigProvider` 约定，避免改动从 foc_app 复制过来的角色组件。
class ConfigProvider extends ChangeNotifier {
  static const _kShowMascot = 'pet.showMascot';
  static const _kTone = 'pet.tone';
  static const _kTheme = 'pet.themeMode';
  static const _kScale = 'pet.scale';

  bool _showMascot = true;
  MascotTone _tone = MascotTone.cold;
  ThemeMode _themeMode = ThemeMode.dark;
  bool _clickThrough = false;
  double _scale = 1.0;

  bool get showMascot => _showMascot;
  MascotTone get tone => _tone;

  /// mascot 组件沿用 foc_app 的命名，别名到 [tone]。
  MascotTone get mascotTone => _tone;
  ThemeMode get themeMode => _themeMode;
  bool get clickThrough => _clickThrough;
  double get scale => _scale;

  /// 桌宠场景下所有展示位共用总开关。
  bool mascotVisible(MascotSlot slot) => _showMascot;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    _showMascot = prefs.getBool(_kShowMascot) ?? true;
    _tone = MascotTone.values.firstWhere(
      (t) => t.name == prefs.getString(_kTone),
      orElse: () => MascotTone.cold,
    );
    _themeMode = switch (prefs.getString(_kTheme)) {
      'light' => ThemeMode.light,
      'system' => ThemeMode.system,
      _ => ThemeMode.dark,
    };
    _scale = prefs.getDouble(_kScale) ?? 1.0;
    notifyListeners();
  }

  Future<void> setShowMascot(bool value) async {
    _showMascot = value;
    notifyListeners();
    await _save((p) => p.setBool(_kShowMascot, value));
  }

  Future<void> setTone(MascotTone value) async {
    _tone = value;
    notifyListeners();
    await _save((p) => p.setString(_kTone, value.name));
  }

  Future<void> setThemeMode(ThemeMode value) async {
    _themeMode = value;
    notifyListeners();
    await _save((p) => p.setString(_kTheme, value.name));
  }

  /// 穿透状态只存内存：窗口一旦穿透就不再接收鼠标事件，
  /// 持久化会导致下次启动无法操作。恢复由调用方限时负责。
  Future<void> setClickThrough(bool value) async {
    _clickThrough = value;
    notifyListeners();
  }

  Future<void> setScale(double value) async {
    _scale = value.clamp(0.6, 1.6);
    notifyListeners();
    await _save((p) => p.setDouble(_kScale, _scale));
  }

  Future<void> _save(Future<void> Function(SharedPreferences) write) async {
    final prefs = await SharedPreferences.getInstance();
    await write(prefs);
  }
}
