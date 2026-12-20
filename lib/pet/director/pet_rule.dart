import 'dart:math';

import '../../mascot/mascot_config.dart';
import 'pet_facts.dart';
import 'pet_performance.dart';

typedef PetRulePredicate = bool Function(PetWorldState world, PetEvent event);
typedef PetPerformanceBuilder =
    PetPerformance? Function(
      PetWorldState world,
      PetEvent event,
      Random random,
    );

/// 声明式响应规则（借鉴 Valve Response Rules：按命中条件特异性优先匹配）。
class PetRule {
  const PetRule({
    required this.id,
    required this.eventType,
    required this.build,
    this.tones,
    this.hitZone,
    this.timeSlots,
    this.requireExamWeek,
    this.minTapStreak,
    this.enabled,
    this.predicate,
    this.weight = 10,
    this.scope = TriggerScope.cooldown,
    this.cooldown = const Duration(seconds: 6),
    this.allowWhenSilent = false,
  });

  final String id;
  final PetEventType eventType;
  final Set<MascotTone>? tones;
  final PetHitZone? hitZone;
  final Set<PetTimeSlot>? timeSlots;
  final bool? requireExamWeek;
  final int? minTapStreak;

  /// 功能开关前置条件：仅决定规则是否启用，不计入特异性分值，避免开关抬高通用规则权重。
  final bool Function(PetWorldState world)? enabled;
  final PetRulePredicate? predicate;
  final int weight;
  final TriggerScope scope;
  final Duration cooldown;
  final bool allowWhenSilent;
  final PetPerformanceBuilder build;

  /// 计算当前黑板与事件下的特异性分值；不满足任一条件时返回 null。
  int? matchSpecificity(PetWorldState world, PetEvent event) {
    if (event.type != eventType) return null;
    if (world.tone == MascotTone.silent && !allowWhenSilent) return null;
    if (enabled != null && !enabled!(world)) return null;

    var score = 1;
    if (tones != null) {
      if (!tones!.contains(world.tone)) return null;
      score += 1;
    }
    if (hitZone != null) {
      if (event.hitZone != hitZone) return null;
      score += 2;
    }
    if (timeSlots != null) {
      if (!timeSlots!.contains(world.timeSlot)) return null;
      score += 1;
    }
    if (requireExamWeek != null) {
      if (world.isExamWeek != requireExamWeek) return null;
      score += 2;
    }
    if (minTapStreak != null) {
      if (event.tapStreak < minTapStreak!) return null;
      score += 3;
    }
    if (predicate != null) {
      if (!predicate!(world, event)) return null;
      score += 2;
    }
    return score;
  }
}
