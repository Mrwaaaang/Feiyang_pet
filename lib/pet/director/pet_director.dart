import 'dart:async';
import 'dart:math';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../mascot/mascot_assets.dart';
import '../../mascot/mascot_config.dart';
import '../../providers/focus_provider.dart';
import '../renderer/pet_avatar_renderer.dart';
import 'pet_catalog.dart';
import 'pet_facts.dart';
import 'pet_performance.dart';
import 'pet_rule.dart';

/// 规则触发记忆存储接口（用于 oncePerDay 跨重启防复读）。
abstract class PetMemoryStore {
  Future<String?> getDate(String ruleId);
  Future<void> setDate(String ruleId, String dateKey);
}

/// 基于 SharedPreferences 的默认持久化记忆实现。
class SharedPrefsPetMemoryStore implements PetMemoryStore {
  static const _prefix = 'pet.ruleDate.';

  @override
  Future<String?> getDate(String ruleId) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('$_prefix$ruleId');
  }

  @override
  Future<void> setDate(String ruleId, String dateKey) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('$_prefix$ruleId', dateKey);
  }
}

/// 内存记忆实现，供单元测试与无磁盘场景使用。
class InMemoryPetMemoryStore implements PetMemoryStore {
  final Map<String, String> _dates = <String, String>{};

  @override
  Future<String?> getDate(String ruleId) async => _dates[ruleId];

  @override
  Future<void> setDate(String ruleId, String dateKey) async {
    _dates[ruleId] = dateKey;
  }
}

/// 桌宠导演核心：黑板管理、特异性规则匹配、冷却与记忆、优先级仲裁、分拍播放与 4 层姿态栈合成。
class PetDirector extends ChangeNotifier {
  PetDirector({
    List<PetRule>? rules,
    PetMemoryStore? memoryStore,
    DateTime Function()? clock,
    Random? random,
    PetWorldState? initialWorld,
  }) : _rules = rules ?? PetCatalog.buildDefaultRules(),
       _memoryStore = memoryStore ?? SharedPrefsPetMemoryStore(),
       _clock = clock ?? DateTime.now,
       _random = random ?? Random(),
       _startedAt = (clock ?? DateTime.now)(),
       _world =
           initialWorld ??
           PetWorldState(
             now: (clock ?? DateTime.now)(),
             tone: MascotTone.cold,
             basePose: MascotPose.stand,
             focusPhase: FocusPhase.idle,
           );

  static const Duration rapidTapWindow = Duration(seconds: 3);
  static const int rapidTapThreshold = 3;

  final List<PetRule> _rules;
  final PetMemoryStore _memoryStore;
  final DateTime Function() _clock;
  final Random _random;
  final DateTime _startedAt;

  PetWorldState _world;
  PetPerformance? _activePerformance;
  int _activeBeatIndex = 0;
  Timer? _beatTimer;
  int _motionRevision = 0;
  int _dispatchSeq = 0;

  final Map<String, DateTime> _lastTriggeredAt = <String, DateTime>{};
  final Set<String> _sessionTriggered = <String>{};
  final Map<String, String> _cachedDailyDates = <String, String>{};
  final List<DateTime> _recentTapTimes = <DateTime>[];

  PetWorldState get world => _world;

  PetPoseOverride get poseOverride => _world.poseOverride;

  PetPerformance? get activePerformance => _activePerformance;

  PetBeat? get activeBeat {
    final perf = _activePerformance;
    if (perf == null || _activeBeatIndex >= perf.beats.length) return null;
    return perf.beats[_activeBeatIndex];
  }

  String? get activeLine => activeBeat?.text;

  bool get isLineHighlighted => _activePerformance?.highlight ?? false;

  bool get isSpeaking => activeLine != null && activeLine!.isNotEmpty;

  /// 每次开始新演出或切换节拍时自增，确保连续两次文案相同的气泡也能重播动画。
  int get beatRevision => _motionRevision;

  /// 刷新黑板时间（用于跨时段进出深夜犯困态与跨午夜检测）。
  /// 返回值表示日期或时段是否发生变化。
  bool refreshClock() {
    final now = _clock();
    final prevSlot = _world.timeSlot;
    final prevDate = _world.dateKey;
    final sessionMinutes = now
        .difference(_startedAt)
        .inMinutes
        .clamp(0, 1 << 30);
    _world = _world.copyWith(now: now, sessionMinutes: sessionMinutes);
    final changed = _world.timeSlot != prevSlot || _world.dateKey != prevDate;
    if (changed) notifyListeners();
    return changed;
  }

  /// 更新黑板中的持续世界状态（专注阶段、校历、默认姿态、文件拖入悬停等）。
  void updateWorld({
    MascotTone? tone,
    MascotPose? basePose,
    FocusPhase? focusPhase,
    bool? focusRunning,
    bool? isDraggingFileOver,
    bool? isExamWeek,
    String? holidayKey,
    bool clearHolidayKey = false,
    String? holidayGreeting,
    bool clearHolidayGreeting = false,
    int? idleMinutes,
    int? continuousActiveMinutes,
    bool? bootGreetingEnabled,
    bool? courseReminderEnabled,
    bool? focusPoseOverrideEnabled,
    bool? lateNightSleepyEnabled,
    bool? hitZoneReactionsEnabled,
    bool? rapidTapAngryEnabled,
    bool? dragReactionEnabled,
    bool? animationsEnabled,
    bool? floatingEnabled,
    bool? silentCourseReminderEnabled,
  }) {
    final now = _clock();
    final next = _world.copyWith(
      now: now,
      tone: tone,
      basePose: basePose,
      focusPhase: focusPhase,
      focusRunning: focusRunning,
      isDraggingFileOver: isDraggingFileOver,
      isExamWeek: isExamWeek,
      holidayKey: holidayKey,
      clearHolidayKey: clearHolidayKey,
      holidayGreeting: holidayGreeting,
      clearHolidayGreeting: clearHolidayGreeting,
      idleMinutes: idleMinutes,
      continuousActiveMinutes: continuousActiveMinutes,
      sessionMinutes: now.difference(_startedAt).inMinutes.clamp(0, 1 << 30),
      bootGreetingEnabled: bootGreetingEnabled,
      courseReminderEnabled: courseReminderEnabled,
      focusPoseOverrideEnabled: focusPoseOverrideEnabled,
      lateNightSleepyEnabled: lateNightSleepyEnabled,
      hitZoneReactionsEnabled: hitZoneReactionsEnabled,
      rapidTapAngryEnabled: rapidTapAngryEnabled,
      dragReactionEnabled: dragReactionEnabled,
      animationsEnabled: animationsEnabled,
      floatingEnabled: floatingEnabled,
      silentCourseReminderEnabled: silentCourseReminderEnabled,
    );
    _world = next;
    notifyListeners();
  }

  /// 清空当前正在播放的演出（如展开主面板时立即收起气泡）。
  void clearActivePerformance() {
    if (_activePerformance == null) return;
    _beatTimer?.cancel();
    _beatTimer = null;
    _activePerformance = null;
    _activeBeatIndex = 0;
    notifyListeners();
  }

  /// 便捷方法：展示一条轻量系统反馈（如换姿态、换台词、剪贴板反馈）。
  ///
  /// [forceOverride] 为 true 时允许绕过当前演出优先级仲裁（仅用于显式操作提示，
  /// 避免在长提醒期间改设置/抽屉却毫无反馈）。
  Future<bool> sayNotice(
    String text, {
    PetPriority priority = PetPriority.interaction,
    Duration duration = const Duration(seconds: 4),
    bool highlight = false,
    bool allowWhenSilent = true,
    bool forceOverride = false,
    PetExpression? expression,
    PetMotion? motion,
  }) {
    return dispatch(
      PetEvent(
        PetEventType.systemNotice,
        payload: <String, Object?>{
          'text': text,
          'priority': priority,
          'duration': duration,
          'highlight': highlight,
          'allowWhenSilent': allowWhenSilent,
          'forceOverride': forceOverride,
          'expression': expression,
          'motion': motion,
        },
      ),
    );
  }

  /// 派发一个桌宠事件，返回是否成功触发并播放了演出。
  Future<bool> dispatch(PetEvent rawEvent) async {
    final now = _clock();
    final seq = ++_dispatchSeq;
    _world = _world.copyWith(
      now: now,
      sessionMinutes: now.difference(_startedAt).inMinutes.clamp(0, 1 << 30),
    );

    // 预判是否升级为 rapidTap；仅在实际成功播放时提交滑窗计数，避免被高优先级吞掉的点击也累计连戳。
    final (event, pendingTapTimes) = _previewNormalizedEvent(rawEvent, now);

    final matched = <_ScoredRule>[];
    for (final rule in _rules) {
      final score = rule.matchSpecificity(_world, event);
      if (score == null) continue;
      if (!await _isRuleEligible(rule, now)) continue;
      matched.add(_ScoredRule(rule: rule, specificity: score));
    }

    if (matched.isEmpty) return false;

    // 仅保留特异性最高的一组规则，再按权重随机抽取。
    var maxScore = matched.first.specificity;
    for (final item in matched.skip(1)) {
      if (item.specificity > maxScore) maxScore = item.specificity;
    }
    final topRules = matched
        .where((item) => item.specificity == maxScore)
        .map((item) => item.rule)
        .toList(growable: false);

    final chosen = _pickWeighted(topRules);
    final performance = chosen.build(_world, event, _random);
    if (performance == null || performance.beats.isEmpty) return false;

    // 优先级仲裁：低优先级不能打断正在播放的高优先级演出（除非显式 forceOverride）；
    // 若 await 期间已有更新的同级演出启动，则丢弃过期的旧异步结果。
    final forceOverride = rawEvent.payload['forceOverride'] == true;
    final current = _activePerformance;
    if (!forceOverride &&
        current != null &&
        performance.priority.index < current.priority.index) {
      return false;
    }
    if (seq < _dispatchSeq &&
        current != null &&
        performance.priority.index == current.priority.index) {
      return false;
    }

    await _recordRuleTrigger(chosen, now);

    final latest = _activePerformance;
    if (!forceOverride &&
        latest != null &&
        performance.priority.index < latest.priority.index) {
      return false;
    }
    if (seq < _dispatchSeq &&
        latest != null &&
        performance.priority.index == latest.priority.index) {
      return false;
    }

    if (pendingTapTimes != null) {
      _recentTapTimes
        ..clear()
        ..addAll(
          event.type == PetEventType.rapidTap
              ? const <DateTime>[]
              : pendingTapTimes,
        );
    }
    _startPerformance(performance);
    return true;
  }

  /// 4 层状态栈合成：Reaction > Activity > Ambient > Base。
  ///
  /// 渲染器只消费纯语义的 [PetAvatarState]，与底层采用 WebP 还是 Live2D 无关。
  PetAvatarState resolveAvatarState({
    required double scale,
    Offset lookTarget = Offset.zero,
  }) {
    // Layer 4 (Base)：用户手动选择的常驻姿态。
    var (expression, motion) = _semanticFromBasePose(_world.basePose);

    // Layer 3 (Ambient) & Layer 2 (Activity)：复用统一姿态覆盖真值。
    final override = _world.poseOverride;
    if (override.isActive) {
      expression = override.expression!;
      motion = override.motion!;
    }

    // Layer 1 (Reaction)：正在播放的瞬时演出覆盖层，播完自动弹出。
    final beat = activeBeat;
    if (beat != null) {
      if (beat.expression != null) expression = beat.expression!;
      if (beat.motion != null) motion = beat.motion!;
    }

    return PetAvatarState(
      expression: expression,
      motion: motion,
      motionRevision: _motionRevision,
      scale: scale,
      lookTarget: lookTarget,
      isSpeaking: isSpeaking,
      fallbackPose: _world.basePose,
      useFallbackPoseDirectly: beat == null && !override.isActive,
      animationsEnabled: _world.animationsEnabled,
      floatingEnabled: _world.floatingEnabled,
    );
  }

  (PetEvent, List<DateTime>?) _previewNormalizedEvent(
    PetEvent event,
    DateTime now,
  ) {
    if (event.type == PetEventType.rapidTap) {
      return (event, const <DateTime>[]);
    }
    if (event.type != PetEventType.tap) return (event, null);
    if (!_world.rapidTapAngryEnabled) {
      return (
        PetEvent(
          PetEventType.tap,
          hitZone: event.hitZone,
          tapStreak: 1,
          payload: event.payload,
        ),
        const <DateTime>[],
      );
    }
    final nextTimes =
        _recentTapTimes
            .where((t) => now.difference(t) <= rapidTapWindow)
            .toList()
          ..add(now);
    final streak = nextTimes.length;
    if (streak >= rapidTapThreshold) {
      return (
        PetEvent(
          PetEventType.rapidTap,
          hitZone: event.hitZone,
          tapStreak: streak,
          payload: event.payload,
        ),
        nextTimes,
      );
    }
    return (
      PetEvent(
        PetEventType.tap,
        hitZone: event.hitZone,
        tapStreak: streak,
        payload: event.payload,
      ),
      nextTimes,
    );
  }

  Future<bool> _isRuleEligible(PetRule rule, DateTime now) async {
    switch (rule.scope) {
      case TriggerScope.cooldown:
        final last = _lastTriggeredAt[rule.id];
        if (last != null && now.difference(last) < rule.cooldown) {
          return false;
        }
        return true;
      case TriggerScope.oncePerSession:
        return !_sessionTriggered.contains(rule.id);
      case TriggerScope.oncePerDay:
        final today = _world.dateKey;
        final cached = _cachedDailyDates[rule.id];
        if (cached == today) return false;
        final persisted = await _memoryStore.getDate(rule.id);
        if (persisted != null) _cachedDailyDates[rule.id] = persisted;
        return persisted != today;
    }
  }

  Future<void> _recordRuleTrigger(PetRule rule, DateTime now) async {
    _lastTriggeredAt[rule.id] = now;
    switch (rule.scope) {
      case TriggerScope.cooldown:
        break;
      case TriggerScope.oncePerSession:
        _sessionTriggered.add(rule.id);
        break;
      case TriggerScope.oncePerDay:
        final today = _world.dateKey;
        _cachedDailyDates[rule.id] = today;
        await _memoryStore.setDate(rule.id, today);
        break;
    }
  }

  PetRule _pickWeighted(List<PetRule> candidates) {
    if (candidates.length == 1) return candidates.first;
    var totalWeight = 0;
    for (final rule in candidates) {
      totalWeight += rule.weight > 0 ? rule.weight : 1;
    }
    var roll = _random.nextInt(totalWeight);
    for (final rule in candidates) {
      final w = rule.weight > 0 ? rule.weight : 1;
      if (roll < w) return rule;
      roll -= w;
    }
    return candidates.last;
  }

  void _startPerformance(PetPerformance performance) {
    _beatTimer?.cancel();
    _activePerformance = performance;
    _activeBeatIndex = 0;
    _motionRevision++;
    notifyListeners();
    _scheduleCurrentBeat();
  }

  void _scheduleCurrentBeat() {
    final beat = activeBeat;
    if (beat == null) {
      clearActivePerformance();
      return;
    }
    _beatTimer = Timer(beat.duration, _advanceBeat);
  }

  void _advanceBeat() {
    final perf = _activePerformance;
    if (perf == null) return;
    if (_activeBeatIndex + 1 < perf.beats.length) {
      _activeBeatIndex++;
      _motionRevision++;
      notifyListeners();
      _scheduleCurrentBeat();
    } else {
      clearActivePerformance();
    }
  }

  static (PetExpression, PetMotion) _semanticFromBasePose(MascotPose pose) {
    return switch (pose) {
      MascotPose.stand => (PetExpression.neutral, PetMotion.idle),
      MascotPose.smile => (PetExpression.happy, PetMotion.idle),
      MascotPose.thumbsup => (PetExpression.happy, PetMotion.thumbsUp),
      MascotPose.salute => (PetExpression.cool, PetMotion.salute),
      MascotPose.cool => (PetExpression.cool, PetMotion.idle),
      MascotPose.lively => (PetExpression.happy, PetMotion.wave),
      MascotPose.coffee => (PetExpression.happy, PetMotion.sipCoffee),
      MascotPose.wink => (PetExpression.wink, PetMotion.idle),
      MascotPose.angry => (PetExpression.angry, PetMotion.idle),
      MascotPose.shocked => (PetExpression.shocked, PetMotion.idle),
    };
  }

  @override
  void dispose() {
    _beatTimer?.cancel();
    super.dispose();
  }
}

class _ScoredRule {
  const _ScoredRule({required this.rule, required this.specificity});

  final PetRule rule;
  final int specificity;
}
