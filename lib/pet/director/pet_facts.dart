import '../../mascot/mascot_assets.dart';
import '../../mascot/mascot_config.dart';
import '../../providers/focus_provider.dart';
import 'pet_performance.dart';

/// 桌宠感知到的标准事件类型。
enum PetEventType {
  appBoot,
  tap,
  rapidTap,
  dragStart,
  dragEnd,
  fileDragEnter,
  fileDropped,
  focusStarted,
  focusFinished,
  restFinished,
  focusStopped,
  courseReminder,
  systemNotice,
  hourTick,
}

/// 触碰部位（静态图阶段按坐标比例估算，Live2D 阶段由 HitArea 精确给出）。
enum PetHitZone { head, face, body, unknown }

/// 一天中的时段划分。
enum PetTimeSlot {
  morning,
  noon,
  afternoon,
  evening,
  lateNight;

  static PetTimeSlot fromHour(int hour) {
    if (hour >= 5 && hour < 11) return PetTimeSlot.morning;
    if (hour >= 11 && hour < 14) return PetTimeSlot.noon;
    if (hour >= 14 && hour < 18) return PetTimeSlot.afternoon;
    if (hour >= 18 && hour < 23) return PetTimeSlot.evening;
    return PetTimeSlot.lateNight;
  }
}

/// 桌宠黑板快照：记录当前世界状态，供规则引擎与 4 层姿态栈共同读取。
///
/// 后续接入屏幕使用感知（AFK / 久坐）时，只需往这里填充 [idleMinutes] 与
/// [continuousActiveMinutes]，无需修改核心调度结构。
class PetWorldState {
  const PetWorldState({
    required this.now,
    required this.tone,
    required this.basePose,
    required this.focusPhase,
    this.focusRunning = true,
    this.isDraggingFileOver = false,
    this.isExamWeek = false,
    this.holidayKey,
    this.holidayGreeting,
    this.idleMinutes = 0,
    this.continuousActiveMinutes = 0,
    this.sessionMinutes = 0,
    this.bootGreetingEnabled = true,
    this.courseReminderEnabled = true,
    this.focusPoseOverrideEnabled = true,
    this.lateNightSleepyEnabled = true,
    this.hitZoneReactionsEnabled = true,
    this.rapidTapAngryEnabled = true,
    this.dragReactionEnabled = true,
    this.animationsEnabled = true,
    this.floatingEnabled = true,
    this.silentCourseReminderEnabled = false,
  });

  final DateTime now;
  final MascotTone tone;
  final MascotPose basePose;
  final FocusPhase focusPhase;
  final bool focusRunning;
  final bool isDraggingFileOver;
  final bool isExamWeek;
  final String? holidayKey;
  final String? holidayGreeting;

  /// 预留：键鼠空闲时长（分钟），用于未来的 AFK 打盹态。
  final int idleMinutes;

  /// 预留：连续活跃时长（分钟），用于未来的久坐提醒。
  final int continuousActiveMinutes;

  /// 本次应用会话已运行分钟数（未接入键鼠传感器时兜底过滤久坐台词）。
  final int sessionMinutes;

  final bool bootGreetingEnabled;
  final bool courseReminderEnabled;
  final bool focusPoseOverrideEnabled;
  final bool lateNightSleepyEnabled;
  final bool hitZoneReactionsEnabled;
  final bool rapidTapAngryEnabled;
  final bool dragReactionEnabled;
  final bool animationsEnabled;
  final bool floatingEnabled;
  final bool silentCourseReminderEnabled;

  PetTimeSlot get timeSlot => PetTimeSlot.fromHour(now.hour);

  int get effectiveActiveMinutes => continuousActiveMinutes > sessionMinutes
      ? continuousActiveMinutes
      : sessionMinutes;

  /// 当前持续覆盖层（Activity / Ambient）的统一快照。
  PetPoseOverride get poseOverride => PetPoseOverride.resolve(
    now: now,
    basePose: basePose,
    focusPhase: focusPhase,
    focusRunning: focusRunning,
    focusPoseOverrideEnabled: focusPoseOverrideEnabled,
    lateNightSleepyEnabled: lateNightSleepyEnabled,
    isDraggingFileOver: isDraggingFileOver,
    idleMinutes: idleMinutes,
  );

  /// 格式化为 YYYY-MM-DD，用于 oncePerDay 记忆落盘。
  String get dateKey =>
      '${now.year}-${now.month.toString().padLeft(2, '0')}'
      '-${now.day.toString().padLeft(2, '0')}';

  PetWorldState copyWith({
    DateTime? now,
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
    int? sessionMinutes,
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
    return PetWorldState(
      now: now ?? this.now,
      tone: tone ?? this.tone,
      basePose: basePose ?? this.basePose,
      focusPhase: focusPhase ?? this.focusPhase,
      focusRunning: focusRunning ?? this.focusRunning,
      isDraggingFileOver: isDraggingFileOver ?? this.isDraggingFileOver,
      isExamWeek: isExamWeek ?? this.isExamWeek,
      holidayKey: clearHolidayKey ? null : (holidayKey ?? this.holidayKey),
      holidayGreeting: clearHolidayGreeting
          ? null
          : (holidayGreeting ?? this.holidayGreeting),
      idleMinutes: idleMinutes ?? this.idleMinutes,
      continuousActiveMinutes:
          continuousActiveMinutes ?? this.continuousActiveMinutes,
      sessionMinutes: sessionMinutes ?? this.sessionMinutes,
      bootGreetingEnabled: bootGreetingEnabled ?? this.bootGreetingEnabled,
      courseReminderEnabled:
          courseReminderEnabled ?? this.courseReminderEnabled,
      focusPoseOverrideEnabled:
          focusPoseOverrideEnabled ?? this.focusPoseOverrideEnabled,
      lateNightSleepyEnabled:
          lateNightSleepyEnabled ?? this.lateNightSleepyEnabled,
      hitZoneReactionsEnabled:
          hitZoneReactionsEnabled ?? this.hitZoneReactionsEnabled,
      rapidTapAngryEnabled: rapidTapAngryEnabled ?? this.rapidTapAngryEnabled,
      dragReactionEnabled: dragReactionEnabled ?? this.dragReactionEnabled,
      animationsEnabled: animationsEnabled ?? this.animationsEnabled,
      floatingEnabled: floatingEnabled ?? this.floatingEnabled,
      silentCourseReminderEnabled:
          silentCourseReminderEnabled ?? this.silentCourseReminderEnabled,
    );
  }
}

/// 派发给导演层的标准事件包。
class PetEvent {
  const PetEvent(
    this.type, {
    this.hitZone = PetHitZone.unknown,
    this.tapStreak = 0,
    this.payload = const <String, Object?>{},
  });

  final PetEventType type;
  final PetHitZone hitZone;
  final int tapStreak;
  final Map<String, Object?> payload;
}

/// 持续覆盖「默认姿态」的原因（按 Layer 2 Activity > Layer 3 Ambient 判定）。
enum PetPoseOverrideReason {
  none,
  fileDragOver,
  focus,
  focusPaused,
  rest,
  restPaused,
  lateNight,
  idleSleepy,
}

/// 统一的姿态覆盖快照：供导演层、右键菜单、设置页、工具箱、关于页与互动说明页共用同一份真值。
class PetPoseOverride {
  const PetPoseOverride({
    required this.reason,
    required this.basePose,
    required this.expression,
    required this.motion,
    required this.displayPose,
  });

  final PetPoseOverrideReason reason;
  final MascotPose basePose;
  final PetExpression? expression;
  final PetMotion? motion;
  final MascotPose displayPose;

  bool get isActive => reason != PetPoseOverrideReason.none;

  /// 右键「换姿态」行的短提示（控制在 240px 窗口宽度内）。
  String get menuHint => switch (reason) {
    PetPoseOverrideReason.none => '${basePose.label} ▸',
    PetPoseOverrideReason.fileDragOver => '拖入中锁定',
    PetPoseOverrideReason.focus => '专注中锁定',
    PetPoseOverrideReason.focusPaused => '专注暂停锁定',
    PetPoseOverrideReason.rest => '休息中锁定',
    PetPoseOverrideReason.restPaused => '休息暂停锁定',
    PetPoseOverrideReason.lateNight => '深夜犯困锁定',
    PetPoseOverrideReason.idleSleepy => '打盹中锁定',
  };

  /// 覆盖原因短标签。
  String get shortLabel => switch (reason) {
    PetPoseOverrideReason.none => '按默认姿态',
    PetPoseOverrideReason.fileDragOver => '文件拖入悬停',
    PetPoseOverrideReason.focus => '专注模式',
    PetPoseOverrideReason.focusPaused => '专注暂停',
    PetPoseOverrideReason.rest => '休息模式',
    PetPoseOverrideReason.restPaused => '休息暂停',
    PetPoseOverrideReason.lateNight => '深夜犯困',
    PetPoseOverrideReason.idleSleepy => '空闲打盹',
  };

  /// 面向用户的完整当前状态文案。
  String get statusText => switch (reason) {
    PetPoseOverrideReason.none => '当前按默认姿态「${basePose.label}」显示',
    PetPoseOverrideReason.fileDragOver =>
      '文件拖入悬停中：临时显示「${displayPose.label}」，暂不可手动换姿',
    PetPoseOverrideReason.focus =>
      '专注中：当前显示「${displayPose.label}」，右键换姿暂不可用',
    PetPoseOverrideReason.focusPaused =>
      '专注已暂停：仍显示「${displayPose.label}」，右键换姿暂不可用（结束本轮，或在设置中关闭「专注与休息自动换姿」后可改）',
    PetPoseOverrideReason.rest =>
      '休息中：当前显示「${displayPose.label}」，右键换姿暂不可用',
    PetPoseOverrideReason.restPaused =>
      '休息已暂停：仍显示「${displayPose.label}」，右键换姿暂不可用（结束本轮，或在设置中关闭「专注与休息自动换姿」后可改）',
    PetPoseOverrideReason.lateNight =>
      '深夜时段（23:00–04:59）：当前显示「${displayPose.label}」犯困姿态，右键换姿暂不可用',
    PetPoseOverrideReason.idleSleepy =>
      '空闲打盹中：当前显示「${displayPose.label}」，右键换姿暂不可用',
  };

  /// 设置页 / 工具箱中修改默认姿态入口的覆盖说明。
  String get editDefaultHint => switch (reason) {
    PetPoseOverrideReason.none => '',
    _ =>
      '桌宠现在因「$shortLabel」显示为「${displayPose.label}」。'
          '这里改的是平时默认姿态，等状态结束或关掉对应开关后生效。',
  };

  /// 与 [PetDirector.resolveAvatarState] 保持一致的持续覆盖计算（不含 Layer 1 瞬时演出）。
  static PetPoseOverride resolve({
    required DateTime now,
    required MascotPose basePose,
    required FocusPhase focusPhase,
    bool focusRunning = true,
    required bool focusPoseOverrideEnabled,
    required bool lateNightSleepyEnabled,
    bool isDraggingFileOver = false,
    int idleMinutes = 0,
  }) {
    if (isDraggingFileOver) {
      return PetPoseOverride(
        reason: PetPoseOverrideReason.fileDragOver,
        basePose: basePose,
        expression: PetExpression.shocked,
        motion: PetMotion.bounce,
        displayPose: MascotPose.shocked,
      );
    }
    if (focusPoseOverrideEnabled && focusPhase == FocusPhase.focus) {
      return PetPoseOverride(
        reason: focusRunning
            ? PetPoseOverrideReason.focus
            : PetPoseOverrideReason.focusPaused,
        basePose: basePose,
        expression: PetExpression.cool,
        motion: PetMotion.idle,
        displayPose: MascotPose.cool,
      );
    }
    if (focusPoseOverrideEnabled && focusPhase == FocusPhase.rest) {
      return PetPoseOverride(
        reason: focusRunning
            ? PetPoseOverrideReason.rest
            : PetPoseOverrideReason.restPaused,
        basePose: basePose,
        expression: PetExpression.happy,
        motion: PetMotion.sipCoffee,
        displayPose: MascotPose.coffee,
      );
    }
    final timeSlot = PetTimeSlot.fromHour(now.hour);
    if (lateNightSleepyEnabled && timeSlot == PetTimeSlot.lateNight) {
      return PetPoseOverride(
        reason: PetPoseOverrideReason.lateNight,
        basePose: basePose,
        expression: PetExpression.sleepy,
        motion: PetMotion.idle,
        displayPose: MascotPose.coffee,
      );
    }
    if (idleMinutes >= 10) {
      return PetPoseOverride(
        reason: PetPoseOverrideReason.idleSleepy,
        basePose: basePose,
        expression: PetExpression.sleepy,
        motion: PetMotion.idle,
        displayPose: MascotPose.coffee,
      );
    }
    return PetPoseOverride(
      reason: PetPoseOverrideReason.none,
      basePose: basePose,
      expression: null,
      motion: null,
      displayPose: basePose,
    );
  }
}
