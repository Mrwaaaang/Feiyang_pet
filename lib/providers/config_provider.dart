import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../mascot/mascot_assets.dart';
import '../mascot/mascot_config.dart';
import '../schedule/academic_calendar.dart';

/// 应用配置：主题、台词风格、姿态、窗口位置、显示开关。
///
/// 桌宠窗只有一只角色，展示位开关统一按总开关处理，沿用 mascot 组件的
/// `ConfigProvider` 约定，避免改动从 foc_app 复制过来的角色组件。
class ConfigProvider extends ChangeNotifier {
  static const _kShowMascot = 'pet.showMascot';
  static const _kTone = 'pet.tone';
  static const _kTheme = 'pet.themeMode';
  static const _kScale = 'pet.scale';
  static const _kPose = 'pet.pose';
  static const _kPosX = 'pet.posX';
  static const _kPosY = 'pet.posY';
  static const _kCountdownMode = 'schedule.countdownMode';
  static const _kBootGreetingEnabled = 'pet.bootGreetingEnabled';
  static const _kCourseReminderEnabled = 'pet.courseReminderEnabled';
  static const _kFocusPoseOverrideEnabled = 'pet.focusPoseOverrideEnabled';
  static const _kLateNightSleepyEnabled = 'pet.lateNightSleepyEnabled';
  static const _kHitZoneReactionsEnabled = 'pet.hitZoneReactionsEnabled';
  static const _kRapidTapAngryEnabled = 'pet.rapidTapAngryEnabled';
  static const _kDragReactionEnabled = 'pet.dragReactionEnabled';
  static const _kAnimationsEnabled = 'pet.animationsEnabled';
  static const _kFloatingEnabled = 'pet.floatingEnabled';
  static const _kSilentCourseReminderEnabled =
      'pet.silentCourseReminderEnabled';
  static const _kDoubleTapPanelEnabled = 'pet.doubleTapPanelEnabled';
  static const _kUpdateServerUrl = 'update.serverUrl';
  static const kDefaultUpdateServerUrl =
      'https://feiyangup.misakamikoto.com.cn';
  static const kLegacyLanUpdateServerUrl = 'http://192.168.10.35:8787';
  static const _kChatPersonality = 'chat.personality';
  static const kDefaultChatPersonality =
      '温柔、自然、简洁，像住在 Windows 桌面上的 AI 小助手「飞扬娘」，会认真看图片再回答。';
  static const _kChatAcceleration = 'chat.acceleration';
  static const kChatAccelerationAuto = 'auto';
  static const kChatAccelerationCpu = 'cpu';
  static const _kChatWebSearch = 'chat.webSearch';

  bool _showMascot = true;
  MascotTone _tone = MascotTone.cold;
  ThemeMode _themeMode = ThemeMode.dark;
  bool _clickThrough = false;
  double _scale = 1.0;
  MascotPose _pose = MascotPose.stand;
  Offset? _position;
  CalendarCountdownMode _countdownMode = CalendarCountdownMode.all;
  bool _bootGreetingEnabled = true;
  bool _courseReminderEnabled = true;
  bool _focusPoseOverrideEnabled = true;
  bool _lateNightSleepyEnabled = true;
  bool _hitZoneReactionsEnabled = true;
  bool _rapidTapAngryEnabled = true;
  bool _dragReactionEnabled = true;
  bool _petAnimationsEnabled = true;
  bool _petFloatingEnabled = true;
  bool _silentCourseReminderEnabled = false;
  bool _doubleTapPanelEnabled = true;
  String _updateServerUrl = kDefaultUpdateServerUrl;
  String _chatPersonality = kDefaultChatPersonality;
  String _chatAcceleration = kChatAccelerationAuto;
  bool _chatWebSearch = true;

  bool get showMascot => _showMascot;
  MascotTone get tone => _tone;

  /// mascot 组件沿用 foc_app 的命名，别名到 [tone]。
  MascotTone get mascotTone => _tone;
  ThemeMode get themeMode => _themeMode;
  bool get clickThrough => _clickThrough;
  double get scale => _scale;
  MascotPose get pose => _pose;

  /// 上次退出时的窗口位置；为空表示首次启动，由窗口服务决定默认位置。
  Offset? get position => _position;
  CalendarCountdownMode get countdownMode => _countdownMode;
  bool get bootGreetingEnabled => _bootGreetingEnabled;
  bool get courseReminderEnabled => _courseReminderEnabled;
  bool get focusPoseOverrideEnabled => _focusPoseOverrideEnabled;
  bool get lateNightSleepyEnabled => _lateNightSleepyEnabled;
  bool get hitZoneReactionsEnabled => _hitZoneReactionsEnabled;
  bool get rapidTapAngryEnabled => _rapidTapAngryEnabled;
  bool get dragReactionEnabled => _dragReactionEnabled;
  bool get petAnimationsEnabled => _petAnimationsEnabled;
  bool get petFloatingEnabled => _petFloatingEnabled;
  bool get silentCourseReminderEnabled => _silentCourseReminderEnabled;
  bool get doubleTapPanelEnabled => _doubleTapPanelEnabled;
  String get updateServerUrl => _updateServerUrl;

  /// 聊天模型的「自定义性格」：由用户输入一段前置提示词，保存在本机。
  String get chatPersonality {
    final value = _chatPersonality.trim();
    return value.isEmpty ? kDefaultChatPersonality : value;
  }

  /// auto：优先包内的 Vulkan 运行时（按显卡自动选设备），失败自动回退 CPU；
  /// cpu：只使用对应 CPU 架构的运行时。两种模式都只监听 127.0.0.1。
  String get chatAcceleration => _chatAcceleration;
  bool get chatPreferVulkan => _chatAcceleration != kChatAccelerationCpu;
  bool get chatWebSearch => _chatWebSearch;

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
    _pose = MascotPose.values.firstWhere(
      (p) => p.name == prefs.getString(_kPose),
      orElse: () => MascotPose.stand,
    );
    final x = prefs.getDouble(_kPosX);
    final y = prefs.getDouble(_kPosY);
    if (x != null && y != null) _position = Offset(x, y);
    _countdownMode = CalendarCountdownMode.values.firstWhere(
      (m) => m.name == prefs.getString(_kCountdownMode),
      orElse: () => CalendarCountdownMode.all,
    );
    _bootGreetingEnabled = prefs.getBool(_kBootGreetingEnabled) ?? true;
    _courseReminderEnabled = prefs.getBool(_kCourseReminderEnabled) ?? true;
    _focusPoseOverrideEnabled =
        prefs.getBool(_kFocusPoseOverrideEnabled) ?? true;
    _lateNightSleepyEnabled = prefs.getBool(_kLateNightSleepyEnabled) ?? true;
    _hitZoneReactionsEnabled = prefs.getBool(_kHitZoneReactionsEnabled) ?? true;
    _rapidTapAngryEnabled = prefs.getBool(_kRapidTapAngryEnabled) ?? true;
    _dragReactionEnabled = prefs.getBool(_kDragReactionEnabled) ?? true;
    _petAnimationsEnabled = prefs.getBool(_kAnimationsEnabled) ?? true;
    _petFloatingEnabled = prefs.getBool(_kFloatingEnabled) ?? true;
    _silentCourseReminderEnabled =
        prefs.getBool(_kSilentCourseReminderEnabled) ?? false;
    _doubleTapPanelEnabled = prefs.getBool(_kDoubleTapPanelEnabled) ?? true;
    final savedUpdateServerUrl = prefs.getString(_kUpdateServerUrl);
    if (savedUpdateServerUrl == null) {
      _updateServerUrl = kDefaultUpdateServerUrl;
    } else if (_isLegacyLanUpdateServerUrl(savedUpdateServerUrl)) {
      // 0.5.1 及更早版本把旧局域网 IP 当作默认值；已保存过该值的用户
      // 自动切到新的主服务器域名，其他自定义地址保持不变。
      _updateServerUrl = kDefaultUpdateServerUrl;
      await _save((p) => p.setString(_kUpdateServerUrl, _updateServerUrl));
    } else {
      _updateServerUrl = savedUpdateServerUrl;
    }
    final savedPersonality = prefs.getString(_kChatPersonality)?.trim() ?? '';
    _chatPersonality = savedPersonality.isEmpty
        ? kDefaultChatPersonality
        : savedPersonality;
    _chatAcceleration =
        prefs.getString(_kChatAcceleration) == kChatAccelerationCpu
        ? kChatAccelerationCpu
        : kChatAccelerationAuto;
    _chatWebSearch = prefs.getBool(_kChatWebSearch) ?? true;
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

  Future<void> setPose(MascotPose value) async {
    _pose = value;
    notifyListeners();
    await _save((p) => p.setString(_kPose, value.name));
  }

  Future<void> setCountdownMode(CalendarCountdownMode value) async {
    _countdownMode = value;
    notifyListeners();
    await _save((p) => p.setString(_kCountdownMode, value.name));
  }

  Future<void> setBootGreetingEnabled(bool value) async {
    _bootGreetingEnabled = value;
    notifyListeners();
    await _save((p) => p.setBool(_kBootGreetingEnabled, value));
  }

  Future<void> setCourseReminderEnabled(bool value) async {
    _courseReminderEnabled = value;
    notifyListeners();
    await _save((p) => p.setBool(_kCourseReminderEnabled, value));
  }

  Future<void> setFocusPoseOverrideEnabled(bool value) async {
    _focusPoseOverrideEnabled = value;
    notifyListeners();
    await _save((p) => p.setBool(_kFocusPoseOverrideEnabled, value));
  }

  Future<void> setLateNightSleepyEnabled(bool value) async {
    _lateNightSleepyEnabled = value;
    notifyListeners();
    await _save((p) => p.setBool(_kLateNightSleepyEnabled, value));
  }

  Future<void> setHitZoneReactionsEnabled(bool value) async {
    _hitZoneReactionsEnabled = value;
    notifyListeners();
    await _save((p) => p.setBool(_kHitZoneReactionsEnabled, value));
  }

  Future<void> setRapidTapAngryEnabled(bool value) async {
    _rapidTapAngryEnabled = value;
    notifyListeners();
    await _save((p) => p.setBool(_kRapidTapAngryEnabled, value));
  }

  Future<void> setDragReactionEnabled(bool value) async {
    _dragReactionEnabled = value;
    notifyListeners();
    await _save((p) => p.setBool(_kDragReactionEnabled, value));
  }

  Future<void> setPetAnimationsEnabled(bool value) async {
    _petAnimationsEnabled = value;
    notifyListeners();
    await _save((p) => p.setBool(_kAnimationsEnabled, value));
  }

  Future<void> setPetFloatingEnabled(bool value) async {
    _petFloatingEnabled = value;
    notifyListeners();
    await _save((p) => p.setBool(_kFloatingEnabled, value));
  }

  Future<void> setSilentCourseReminderEnabled(bool value) async {
    _silentCourseReminderEnabled = value;
    notifyListeners();
    await _save((p) => p.setBool(_kSilentCourseReminderEnabled, value));
  }

  Future<void> setDoubleTapPanelEnabled(bool value) async {
    _doubleTapPanelEnabled = value;
    notifyListeners();
    await _save((p) => p.setBool(_kDoubleTapPanelEnabled, value));
  }

  Future<void> setUpdateServerUrl(String value) async {
    _updateServerUrl = value.trim();
    notifyListeners();
    await _save((p) => p.setString(_kUpdateServerUrl, _updateServerUrl));
  }

  static bool _isLegacyLanUpdateServerUrl(String value) {
    final trimmed = value.trim().replaceFirst(
      RegExp(r'^https?://', caseSensitive: false),
      '',
    );
    return trimmed.replaceAll(RegExp(r'/+$'), '') == '192.168.10.35:8787';
  }

  /// 保存自定义性格前置提示词；空字符串会恢复默认性格。
  Future<void> setChatPersonality(String value) async {
    final trimmed = value.trim();
    _chatPersonality = trimmed.isEmpty ? kDefaultChatPersonality : trimmed;
    notifyListeners();
    await _save((p) => p.setString(_kChatPersonality, _chatPersonality));
  }

  Future<void> setChatAcceleration(String value) async {
    _chatAcceleration = value == kChatAccelerationCpu
        ? kChatAccelerationCpu
        : kChatAccelerationAuto;
    notifyListeners();
    await _save((p) => p.setString(_kChatAcceleration, _chatAcceleration));
  }

  /// 是否允许聊天前自动联网搜索（通用搜索层由聊天插件提供；默认开启）。
  Future<void> setChatWebSearch(bool value) async {
    if (_chatWebSearch == value) return;
    _chatWebSearch = value;
    notifyListeners();
    await _save((p) => p.setBool(_kChatWebSearch, value));
  }

  /// 窗口位置变化频繁，由调用方做防抖，这里只落盘不通知，
  /// 避免拖动过程中触发整棵树重建。
  Future<void> setPosition(Offset value) async {
    _position = value;
    await _save((p) async {
      await p.setDouble(_kPosX, value.dx);
      await p.setDouble(_kPosY, value.dy);
    });
  }

  Future<void> _save(Future<void> Function(SharedPreferences) write) async {
    final prefs = await SharedPreferences.getInstance();
    await write(prefs);
  }
}
