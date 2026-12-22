import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 专注阶段。
enum FocusPhase {
  /// 空闲，角色按用户选择的姿态待机。
  idle,

  /// 专注中，角色进入工作态。
  focus,

  /// 休息中，角色进入咖啡态。
  rest,
}

/// 一次状态切换产生的事件，供 UI 决定说什么、摆什么姿态。
enum FocusEvent { focusStarted, focusFinished, restFinished, stopped }

/// 番茄钟状态机。
///
/// 只负责计时与统计，不碰任何 UI；台词与姿态由桌宠监听 [pendingEvent] 处理。
class FocusProvider extends ChangeNotifier {
  static const _kFocusMinutes = 'pet.focusMinutes';
  static const _kRestMinutes = 'pet.restMinutes';
  static const _kStatsDate = 'pet.statsDate';
  static const _kStatsRounds = 'pet.statsRounds';
  static const _kStatsMinutes = 'pet.statsMinutes';

  /// 可选的专注时长。
  static const presets = [15, 25, 50];

  int _focusMinutes = 25;
  int _restMinutes = 5;
  FocusPhase _phase = FocusPhase.idle;
  bool _running = false;
  int _remaining = 0;
  DateTime? _phaseEndAt;
  Timer? _timer;

  String _statsDate = '';
  int _rounds = 0;
  int _todayMinutes = 0;

  FocusEvent? _pendingEvent;

  int get focusMinutes => _focusMinutes;
  int get restMinutes => _restMinutes;
  FocusPhase get phase => _phase;
  bool get running => _running;
  bool get active => _phase != FocusPhase.idle;
  int get remaining => _remaining;
  int get rounds => _statsDate == _todayKey() ? _rounds : 0;
  int get todayMinutes => _statsDate == _todayKey() ? _todayMinutes : 0;

  /// 取出并清空待处理事件，避免重复播报。
  FocusEvent? consumeEvent() {
    final event = _pendingEvent;
    _pendingEvent = null;
    return event;
  }

  /// 剩余时间，格式 mm:ss。
  String get clock {
    final total = _remaining;
    final m = (total ~/ 60).toString().padLeft(2, '0');
    final s = (total % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  String get phaseLabel => switch (_phase) {
    FocusPhase.idle => '待机',
    FocusPhase.focus => '专注',
    FocusPhase.rest => '休息',
  };

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    _focusMinutes = prefs.getInt(_kFocusMinutes) ?? 25;
    _restMinutes = prefs.getInt(_kRestMinutes) ?? 5;
    _statsDate = prefs.getString(_kStatsDate) ?? '';
    _rounds = prefs.getInt(_kStatsRounds) ?? 0;
    _todayMinutes = prefs.getInt(_kStatsMinutes) ?? 0;
    _rollOver();
    notifyListeners();
  }

  /// 跨天后清零今日统计。
  void _rollOver() {
    final today = _todayKey();
    if (_statsDate != today) {
      _statsDate = today;
      _rounds = 0;
      _todayMinutes = 0;
    }
  }

  String _todayKey() {
    final now = DateTime.now();
    return '${now.year}-${now.month.toString().padLeft(2, '0')}'
        '-${now.day.toString().padLeft(2, '0')}';
  }

  Future<void> cycleFocusMinutes() async {
    if (active) return;
    final index = presets.indexOf(_focusMinutes);
    _focusMinutes = presets[(index + 1) % presets.length];
    _remaining = _focusMinutes * 60;
    notifyListeners();
    await _save((p) => p.setInt(_kFocusMinutes, _focusMinutes));
  }

  /// 直接选时长（面板用）；计时中不允许改。
  Future<void> setFocusMinutes(int minutes) async {
    if (active || !presets.contains(minutes) || _focusMinutes == minutes)
      return;
    _focusMinutes = minutes;
    _remaining = minutes * 60;
    notifyListeners();
    await _save((p) => p.setInt(_kFocusMinutes, _focusMinutes));
  }

  Future<void> start() async {
    if (_phase == FocusPhase.focus && !_running) {
      _resume();
      return;
    }
    _phase = FocusPhase.focus;
    _remaining = _focusMinutes * 60;
    _phaseEndAt = DateTime.now().add(Duration(seconds: _remaining));
    _running = true;
    _pendingEvent = FocusEvent.focusStarted;
    _startTimer();
    notifyListeners();
  }

  void pause() {
    if (!_running) return;
    final endAt = _phaseEndAt;
    if (endAt != null) {
      _remaining = endAt.difference(DateTime.now()).inSeconds.clamp(0, 1 << 30);
    }
    _phaseEndAt = null;
    _running = false;
    _timer?.cancel();
    notifyListeners();
  }

  void _resume() {
    _phaseEndAt = DateTime.now().add(Duration(seconds: _remaining));
    _running = true;
    _startTimer();
    notifyListeners();
  }

  /// 暂停时继续，运行中暂停。
  void toggle() {
    if (!active) return;
    if (_running) {
      pause();
    } else {
      _resume();
    }
  }

  void stop() {
    _timer?.cancel();
    _phaseEndAt = null;
    _running = false;
    _phase = FocusPhase.idle;
    _remaining = 0;
    _pendingEvent = FocusEvent.stopped;
    notifyListeners();
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  void _tick() {
    if (!_running) return;
    final endAt = _phaseEndAt;
    final next = endAt == null
        ? (_remaining - 1).clamp(0, 1 << 30)
        : (endAt.difference(DateTime.now()).inMilliseconds / 1000).ceil().clamp(
            0,
            1 << 30,
          );
    _remaining = next;
    if (_remaining > 0) {
      notifyListeners();
      return;
    }
    _onPhaseEnd();
  }

  void _onPhaseEnd() {
    _timer?.cancel();
    if (_phase == FocusPhase.focus) {
      _recordRound();
      _phase = FocusPhase.rest;
      _remaining = _restMinutes * 60;
      _phaseEndAt = DateTime.now().add(Duration(seconds: _remaining));
      _running = true;
      _pendingEvent = FocusEvent.focusFinished;
      _startTimer();
    } else if (_phase == FocusPhase.rest) {
      _phase = FocusPhase.idle;
      _remaining = 0;
      _phaseEndAt = null;
      _running = false;
      _pendingEvent = FocusEvent.restFinished;
    }
    notifyListeners();
  }

  void _recordRound() {
    _rollOver();
    _rounds++;
    _todayMinutes += _focusMinutes;
    _save((p) async {
      await p.setString(_kStatsDate, _statsDate);
      await p.setInt(_kStatsRounds, _rounds);
      await p.setInt(_kStatsMinutes, _todayMinutes);
    });
  }

  Future<void> _save(Future<void> Function(SharedPreferences) write) async {
    final prefs = await SharedPreferences.getInstance();
    await write(prefs);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
