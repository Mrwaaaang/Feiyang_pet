import 'dart:math';

import '../../mascot/mascot_config.dart';
import '../pet_lines.dart';
import 'pet_facts.dart';
import 'pet_performance.dart';
import 'pet_rule.dart';

/// 内置剧本库：将「场景 - 状态 - 语义表情/动作 - 台词」统一成声明式规则表。
///
/// 复用 [PetLines] 已有台词池，并为特定语境（摸头、戳脸、连戳生气、考试周深夜、
/// 专注完成双拍、上课提醒、文件暂存）补齐专属表情与动作编排。
abstract final class PetCatalog {
  static List<PetRule> buildDefaultRules() => [
    // ── 开场问候：校历节日 / 考试周（每天最多一次）──
    PetRule(
      id: 'boot.calendar_event',
      eventType: PetEventType.appBoot,
      scope: TriggerScope.oncePerDay,
      enabled: (w) => w.bootGreetingEnabled,
      predicate: (w, _) =>
          w.holidayGreeting != null && w.holidayGreeting!.trim().isNotEmpty,
      build: (w, _, __) => PetPerformance(
        id: 'boot.calendar_event',
        priority: PetPriority.system,
        beats: [
          PetBeat(
            text: w.holidayGreeting!,
            expression: w.isExamWeek ? PetExpression.cool : PetExpression.happy,
            motion: w.isExamWeek ? PetMotion.salute : PetMotion.wave,
            duration: const Duration(seconds: 6),
          ),
        ],
      ),
    ),

    // ── 开场问候：深夜（23:00–04:59）──
    PetRule(
      id: 'boot.late_night',
      eventType: PetEventType.appBoot,
      timeSlots: const {PetTimeSlot.lateNight},
      scope: TriggerScope.oncePerSession,
      enabled: (w) => w.bootGreetingEnabled && w.lateNightSleepyEnabled,
      build: (w, _, __) {
        final line = PetLines.pick(PetMoment.night, w.tone);
        if (line == null) return null;
        return PetPerformance(
          id: 'boot.late_night',
          priority: PetPriority.system,
          beats: [
            PetBeat(
              text: line,
              expression: PetExpression.sleepy,
              motion: PetMotion.sipCoffee,
              duration: const Duration(seconds: 5),
            ),
          ],
        );
      },
    ),

    // ── 开场问候：常规时段 ──
    PetRule(
      id: 'boot.time_of_day',
      eventType: PetEventType.appBoot,
      scope: TriggerScope.oncePerSession,
      enabled: (w) => w.bootGreetingEnabled,
      build: (w, _, __) {
        final moment = PetLines.greetingForHour(w.now.hour);
        final line = PetLines.pick(moment, w.tone);
        if (line == null) return null;
        final (expr, motion) = switch (w.timeSlot) {
          PetTimeSlot.morning => (PetExpression.happy, PetMotion.salute),
          PetTimeSlot.noon => (PetExpression.happy, PetMotion.nod),
          PetTimeSlot.afternoon => (PetExpression.neutral, PetMotion.wave),
          PetTimeSlot.evening => (PetExpression.wink, PetMotion.idle),
          PetTimeSlot.lateNight =>
            w.lateNightSleepyEnabled
                ? (PetExpression.sleepy, PetMotion.sipCoffee)
                : (PetExpression.neutral, PetMotion.idle),
        };
        return PetPerformance(
          id: 'boot.time_of_day',
          priority: PetPriority.system,
          beats: [
            PetBeat(
              text: line,
              expression: expr,
              motion: motion,
              duration: const Duration(seconds: 5),
            ),
          ],
        );
      },
    ),

    // ── 互动：考试周 + 深夜 + 摸头（高特异性彩蛋）──
    PetRule(
      id: 'tap.exam_late_head',
      eventType: PetEventType.tap,
      hitZone: PetHitZone.head,
      timeSlots: const {PetTimeSlot.lateNight},
      requireExamWeek: true,
      cooldown: const Duration(seconds: 20),
      enabled: (w) => w.hitZoneReactionsEnabled,
      build: (w, _, random) {
        final text = _pickToneText(
          w.tone,
          random,
          cold: const ['复习到这个点够了，摸完就去睡。', '考试周也别熬通宵，明天考场会犯困。'],
          lively: const ['复习这么晚辛苦啦，摸摸头，早点睡别熬坏了～', '考试周也要保重身体呀，剩下的明天再看！'],
        );
        if (text == null) return null;
        return PetPerformance(
          id: 'tap.exam_late_head',
          beats: [
            PetBeat(
              text: text,
              expression: PetExpression.happy,
              motion: PetMotion.nod,
              duration: const Duration(seconds: 5),
            ),
          ],
        );
      },
    ),

    // ── 互动：摸头 ──
    PetRule(
      id: 'tap.head',
      eventType: PetEventType.tap,
      hitZone: PetHitZone.head,
      cooldown: const Duration(seconds: 3),
      enabled: (w) => w.hitZoneReactionsEnabled,
      build: (w, _, random) {
        final text = _pickToneText(
          w.tone,
          random,
          cold: const ['……发型别弄乱了。', '摸头解决不了 bug，但算你态度不错。', '只准一下。'],
          lively: const ['嘿嘿，摸头充电完成！', '再摸一下我就要长不高啦～', '今天也很努力呢，继续加油！'],
        );
        if (text == null) return null;
        return PetPerformance(
          id: 'tap.head',
          beats: [
            PetBeat(
              text: text,
              expression: PetExpression.happy,
              motion: PetMotion.nod,
            ),
          ],
        );
      },
    ),

    // ── 互动：戳脸 ──
    PetRule(
      id: 'tap.face',
      eventType: PetEventType.tap,
      hitZone: PetHitZone.face,
      cooldown: const Duration(seconds: 3),
      enabled: (w) => w.hitZoneReactionsEnabled,
      build: (w, _, random) {
        final text = _pickToneText(
          w.tone,
          random,
          cold: const ['别戳脸，干正事去。', '手闲得慌就去写两行代码。', '你很无聊吗。'],
          lively: const ['呜哇，别捏我脸嘛～', '戳我一下，好运加一！', '被你发现我在偷偷发呆啦？'],
        );
        if (text == null) return null;
        return PetPerformance(
          id: 'tap.face',
          beats: [
            PetBeat(
              text: text,
              expression: PetExpression.wink,
              motion: PetMotion.bounce,
            ),
          ],
        );
      },
    ),

    // ── 互动：通用单击（复用 PetLines 并按时段/活跃时长过滤与自动配表情）──
    PetRule(
      id: 'tap.general',
      eventType: PetEventType.tap,
      cooldown: Duration.zero,
      build: (w, _, random) {
        final line = PetLines.pickTap(
          w.tone,
          now: w.now,
          activeMinutes: w.effectiveActiveMinutes,
          random: random,
        );
        if (line == null) return null;
        final (expr, motion) = _inferTapExpression(line, w.tone);
        return PetPerformance(
          id: 'tap.general',
          beats: [PetBeat(text: line, expression: expr, motion: motion)],
        );
      },
    ),

    // ── 互动：短时间连戳生气（3 秒内 ≥ 3 次）──
    PetRule(
      id: 'tap.rapid_angry',
      eventType: PetEventType.rapidTap,
      minTapStreak: 3,
      cooldown: const Duration(seconds: 6),
      enabled: (w) => w.rapidTapAngryEnabled,
      build: (w, _, random) {
        final text = _pickToneText(
          w.tone,
          random,
          cold: const ['再戳我就要罢工了。', '够了，手停一下。', '你把鼠标当木鱼敲呢？'],
          lively: const ['别戳啦别戳啦，要晕了！', '再戳真的要生气了哦！', '停手啦，我又不是解压玩具～'],
        );
        if (text == null) return null;
        return PetPerformance(
          id: 'tap.rapid_angry',
          beats: [
            PetBeat(
              text: text,
              expression: PetExpression.angry,
              motion: PetMotion.shake,
              duration: const Duration(seconds: 4),
            ),
          ],
        );
      },
    ),

    // ── 互动：连戳 6 秒冷却期内继续连戳的简短反馈（避免表现为完全没反应）──
    PetRule(
      id: 'tap.rapid_cooldown',
      eventType: PetEventType.rapidTap,
      cooldown: const Duration(seconds: 1),
      enabled: (w) => w.rapidTapAngryEnabled,
      build: (w, _, random) {
        final text = _pickToneText(
          w.tone,
          random,
          cold: const ['还在生气，别戳。', '说了手停一下。'],
          lively: const ['还在气头上呢，别再戳啦～', '呼呼，先不理你啦！'],
        );
        if (text == null) return null;
        return PetPerformance(
          id: 'tap.rapid_cooldown',
          beats: [
            PetBeat(
              text: text,
              expression: PetExpression.angry,
              motion: PetMotion.shake,
              duration: const Duration(seconds: 2),
            ),
          ],
        );
      },
    ),

    // ── 拖拽 ──
    PetRule(
      id: 'drag.start',
      eventType: PetEventType.dragStart,
      cooldown: const Duration(seconds: 4),
      enabled: (w) => w.dragReactionEnabled,
      build: (w, _, __) {
        final line = PetLines.pick(PetMoment.drag, w.tone);
        if (line == null) return null;
        return PetPerformance(
          id: 'drag.start',
          beats: [
            PetBeat(
              text: line,
              expression: PetExpression.shocked,
              motion: PetMotion.shake,
            ),
          ],
        );
      },
    ),

    // ── Drop Hub：文件拖入悬停（与 completed 同级，避免刚暂存完 8 秒内拖新文件不刷新提示）──
    PetRule(
      id: 'drop.enter',
      eventType: PetEventType.fileDragEnter,
      allowWhenSilent: true,
      cooldown: Duration.zero,
      build: (_, e, __) {
        final count = (e.payload['count'] as int?) ?? 0;
        final text = count > 0
            ? '丢进来喵~ 松手就能暂存这 $count 个文件！'
            : '丢进来喵~ 松手就能暂存！';
        return PetPerformance(
          id: 'drop.enter',
          priority: PetPriority.critical,
          allowWhenSilent: true,
          beats: [
            PetBeat(
              text: text,
              expression: PetExpression.shocked,
              motion: PetMotion.bounce,
              duration: const Duration(seconds: 4),
            ),
          ],
        );
      },
    ),

    // ── Drop Hub：文件暂存成功 ──
    PetRule(
      id: 'drop.completed',
      eventType: PetEventType.fileDropped,
      allowWhenSilent: true,
      cooldown: Duration.zero,
      build: (_, e, __) {
        final count = (e.payload['count'] as int?) ?? 1;
        return PetPerformance(
          id: 'drop.completed',
          priority: PetPriority.critical,
          highlight: true,
          allowWhenSilent: true,
          beats: [
            PetBeat(
              text: '已复制暂存 $count 个文件~',
              expression: PetExpression.happy,
              motion: PetMotion.thumbsUp,
              duration: const Duration(seconds: 8),
            ),
          ],
        );
      },
    ),

    // ── 专注开始 ──
    PetRule(
      id: 'focus.started',
      eventType: PetEventType.focusStarted,
      cooldown: Duration.zero,
      build: (w, _, __) {
        final line = PetLines.pick(PetMoment.focusStart, w.tone);
        if (line == null) return null;
        return PetPerformance(
          id: 'focus.started',
          priority: PetPriority.system,
          beats: [
            PetBeat(
              text: line,
              expression: PetExpression.cool,
              motion: PetMotion.nod,
            ),
          ],
        );
      },
    ),

    // ── 专注完成：双拍连演（先点赞夸夸 3s → 再端咖啡提醒休息 4s）──
    PetRule(
      id: 'focus.finished',
      eventType: PetEventType.focusFinished,
      cooldown: Duration.zero,
      build: (w, _, __) {
        final doneLine = PetLines.pick(PetMoment.focusDone, w.tone);
        if (doneLine == null) return null;
        final breakLine = PetLines.pick(PetMoment.breakTime, w.tone);
        return PetPerformance(
          id: 'focus.finished',
          priority: PetPriority.system,
          beats: [
            PetBeat(
              text: doneLine,
              expression: PetExpression.happy,
              motion: PetMotion.thumbsUp,
              duration: const Duration(seconds: 3),
            ),
            if (breakLine != null)
              PetBeat(
                text: breakLine,
                expression: PetExpression.happy,
                motion: PetMotion.sipCoffee,
                duration: const Duration(seconds: 4),
              ),
          ],
        );
      },
    ),

    // ── 休息结束 ──
    PetRule(
      id: 'focus.rest_finished',
      eventType: PetEventType.restFinished,
      cooldown: Duration.zero,
      build: (w, _, __) {
        final line = PetLines.pick(PetMoment.breakTime, w.tone);
        if (line == null) return null;
        return PetPerformance(
          id: 'focus.rest_finished',
          priority: PetPriority.system,
          beats: [
            PetBeat(
              text: line,
              expression: PetExpression.happy,
              motion: PetMotion.wave,
              duration: const Duration(seconds: 5),
            ),
          ],
        );
      },
    ),

    // ── 专注手动结束 ──
    PetRule(
      id: 'focus.stopped',
      eventType: PetEventType.focusStopped,
      cooldown: Duration.zero,
      build: (w, _, random) {
        final line = PetLines.pickTap(
          w.tone,
          now: w.now,
          activeMinutes: w.effectiveActiveMinutes,
          random: random,
        );
        if (line == null) return null;
        return PetPerformance(
          id: 'focus.stopped',
          priority: PetPriority.system,
          beats: [
            PetBeat(
              text: line,
              expression: PetExpression.neutral,
              motion: PetMotion.idle,
            ),
          ],
        );
      },
    ),

    // ── 课前 15 分钟提醒（最高优先级 + 高亮 10 秒；可按开关在静音下放行）──
    PetRule(
      id: 'schedule.course_reminder',
      eventType: PetEventType.courseReminder,
      cooldown: Duration.zero,
      allowWhenSilent: true,
      enabled: (w) =>
          w.courseReminderEnabled &&
          (w.tone != MascotTone.silent || w.silentCourseReminderEnabled),
      build: (w, e, __) {
        final text = e.payload['text'] as String?;
        if (text == null || text.isEmpty) return null;
        return PetPerformance(
          id: 'schedule.course_reminder',
          priority: PetPriority.critical,
          highlight: true,
          allowWhenSilent: w.silentCourseReminderEnabled,
          beats: [
            PetBeat(
              text: text,
              expression: PetExpression.cool,
              motion: PetMotion.salute,
              duration: const Duration(seconds: 10),
            ),
          ],
        );
      },
    ),

    // ── 系统轻量反馈（如切换姿态/台词/抽屉操作反馈）──
    PetRule(
      id: 'system.notice',
      eventType: PetEventType.systemNotice,
      allowWhenSilent: true,
      cooldown: Duration.zero,
      build: (w, e, __) {
        final allowWhenSilent = (e.payload['allowWhenSilent'] as bool?) ?? true;
        if (w.tone == MascotTone.silent && !allowWhenSilent) return null;
        final text = e.payload['text'] as String?;
        if (text == null || text.isEmpty) return null;
        final priority =
            (e.payload['priority'] as PetPriority?) ?? PetPriority.interaction;
        final duration =
            (e.payload['duration'] as Duration?) ?? const Duration(seconds: 4);
        final highlight = (e.payload['highlight'] as bool?) ?? false;
        final expression = e.payload['expression'] as PetExpression?;
        final motion = e.payload['motion'] as PetMotion?;
        return PetPerformance(
          id: 'system.notice',
          priority: priority,
          highlight: highlight,
          allowWhenSilent: allowWhenSilent,
          beats: [
            PetBeat(
              text: text,
              expression: expression,
              motion: motion,
              duration: duration,
            ),
          ],
        );
      },
    ),
  ];

  static String? _pickToneText(
    MascotTone tone,
    Random random, {
    required List<String> cold,
    required List<String> lively,
  }) {
    final pool = switch (tone) {
      MascotTone.cold => cold,
      MascotTone.lively => lively,
      MascotTone.mixed => random.nextBool() ? cold : lively,
      MascotTone.silent => null,
    };
    if (pool == null || pool.isEmpty) return null;
    return pool[random.nextInt(pool.length)];
  }

  /// 按台词关键词为通用闲聊自动匹配更贴合的表情与动作。
  static (PetExpression, PetMotion) _inferTapExpression(
    String line,
    MascotTone tone,
  ) {
    if (line.contains('咖啡') ||
        line.contains('喝水') ||
        line.contains('喝口水') ||
        line.contains('喝完')) {
      return (PetExpression.happy, PetMotion.sipCoffee);
    }
    if (line.contains('睡') || line.contains('熬夜') || line.contains('哈欠')) {
      return (PetExpression.sleepy, PetMotion.idle);
    }
    if (line.contains('加油') ||
        line.contains('厉害') ||
        line.contains('努力') ||
        (line.contains('奖励') && !line.contains('不是奖励'))) {
      return (PetExpression.happy, PetMotion.thumbsUp);
    }
    if (line.contains('保存') || line.contains('报错') || line.contains('罢工')) {
      return (PetExpression.shocked, PetMotion.bounce);
    }
    if (line.contains('别戳') || line.contains('砸') || line.contains('抖腿')) {
      return (PetExpression.angry, PetMotion.shake);
    }
    return tone == MascotTone.cold
        ? (PetExpression.cool, PetMotion.idle)
        : (PetExpression.wink, PetMotion.nod);
  }
}
