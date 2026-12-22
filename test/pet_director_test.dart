import 'dart:async';
import 'dart:math';

import 'package:feiyang_pet/mascot/mascot_assets.dart';
import 'package:feiyang_pet/mascot/mascot_config.dart';
import 'package:feiyang_pet/pet/director/pet_director.dart';
import 'package:feiyang_pet/pet/director/pet_facts.dart';
import 'package:feiyang_pet/pet/director/pet_performance.dart';
import 'package:feiyang_pet/pet/pet_lines.dart';
import 'package:feiyang_pet/pet/pet_shell.dart';
import 'package:feiyang_pet/pet/renderer/sprite_avatar_renderer.dart';
import 'package:feiyang_pet/providers/config_provider.dart';
import 'package:feiyang_pet/providers/focus_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test(
    'specificity picks exam-week late-night headpat over generic tap',
    () async {
      var now = DateTime(2027, 1, 5, 23, 30);
      final director = PetDirector(
        memoryStore: InMemoryPetMemoryStore(),
        clock: () => now,
        random: Random(0),
        initialWorld: PetWorldState(
          now: now,
          tone: MascotTone.lively,
          basePose: MascotPose.stand,
          focusPhase: FocusPhase.idle,
          isExamWeek: true,
        ),
      );
      addTearDown(director.dispose);

      final triggered = await director.dispatch(
        const PetEvent(PetEventType.tap, hitZone: PetHitZone.head),
      );
      expect(triggered, isTrue);
      expect(director.activePerformance?.id, 'tap.exam_late_head');
      expect(director.activeBeat?.expression, PetExpression.happy);
      expect(director.activeBeat?.motion, PetMotion.nod);
    },
  );

  test('3 rapid taps within 3 seconds escalate to angry rapidTap', () async {
    var now = DateTime(2026, 12, 19, 15, 0, 0);
    final director = PetDirector(
      memoryStore: InMemoryPetMemoryStore(),
      clock: () => now,
      random: Random(1),
      initialWorld: PetWorldState(
        now: now,
        tone: MascotTone.lively,
        basePose: MascotPose.stand,
        focusPhase: FocusPhase.idle,
      ),
    );
    addTearDown(director.dispose);

    await director.dispatch(
      const PetEvent(PetEventType.tap, hitZone: PetHitZone.body),
    );
    now = now.add(const Duration(milliseconds: 500));
    await director.dispatch(
      const PetEvent(PetEventType.tap, hitZone: PetHitZone.body),
    );
    now = now.add(const Duration(milliseconds: 500));
    await director.dispatch(
      const PetEvent(PetEventType.tap, hitZone: PetHitZone.body),
    );

    expect(director.activePerformance?.id, 'tap.rapid_angry');
    final avatar = director.resolveAvatarState(scale: 1.0);
    expect(avatar.expression, PetExpression.angry);
    expect(avatar.motion, PetMotion.shake);
    expect(SpriteAvatarRenderer.resolvePose(avatar), MascotPose.angry);
  });

  test(
    'critical course reminder blocks lower-priority tap interruption',
    () async {
      final now = DateTime(2026, 12, 19, 13, 45);
      final director = PetDirector(
        memoryStore: InMemoryPetMemoryStore(),
        clock: () => now,
        random: Random(2),
        initialWorld: PetWorldState(
          now: now,
          tone: MascotTone.cold,
          basePose: MascotPose.wink,
          focusPhase: FocusPhase.idle,
        ),
      );
      addTearDown(director.dispose);

      final reminded = await director.dispatch(
        const PetEvent(
          PetEventType.courseReminder,
          payload: {'text': '15 分钟后有课：软件测试 · 14:00'},
        ),
      );
      expect(reminded, isTrue);
      expect(director.isLineHighlighted, isTrue);
      expect(
        SpriteAvatarRenderer.resolvePose(
          director.resolveAvatarState(scale: 1.0),
        ),
        MascotPose.salute,
      );

      final interrupted = await director.dispatch(
        const PetEvent(PetEventType.tap, hitZone: PetHitZone.head),
      );
      expect(interrupted, isFalse);
      expect(director.activeLine, '15 分钟后有课：软件测试 · 14:00');
    },
  );

  test(
    'oncePerDay calendar greeting triggers once per day across restarts',
    () async {
      final store = InMemoryPetMemoryStore();
      var now = DateTime(2027, 1, 1, 9, 0);

      final firstDirector = PetDirector(
        memoryStore: store,
        clock: () => now,
        initialWorld: PetWorldState(
          now: now,
          tone: MascotTone.lively,
          basePose: MascotPose.stand,
          focusPhase: FocusPhase.idle,
          holidayKey: 'newyear',
          holidayGreeting: '元旦快乐！新年第一天也要开心～',
        ),
      );
      addTearDown(firstDirector.dispose);

      await firstDirector.dispatch(const PetEvent(PetEventType.appBoot));
      expect(firstDirector.activePerformance?.id, 'boot.calendar_event');

      // 同一天重启新实例，不应再次触发节日问候，而应降级到常规时段问候。
      final secondDirector = PetDirector(
        memoryStore: store,
        clock: () => now,
        initialWorld: PetWorldState(
          now: now,
          tone: MascotTone.lively,
          basePose: MascotPose.stand,
          focusPhase: FocusPhase.idle,
          holidayKey: 'newyear',
          holidayGreeting: '元旦快乐！新年第一天也要开心～',
        ),
      );
      addTearDown(secondDirector.dispose);

      await secondDirector.dispatch(const PetEvent(PetEventType.appBoot));
      expect(secondDirector.activePerformance?.id, 'boot.time_of_day');
    },
  );

  test(
    '4-layer avatar stack respects Reaction > Activity > Ambient > Base',
    () async {
      var now = DateTime(2026, 12, 19, 14, 0);
      final director = PetDirector(
        memoryStore: InMemoryPetMemoryStore(),
        clock: () => now,
        initialWorld: PetWorldState(
          now: now,
          tone: MascotTone.cold,
          basePose: MascotPose.wink,
          focusPhase: FocusPhase.idle,
        ),
      );
      addTearDown(director.dispose);

      // Layer 4: Base
      expect(
        SpriteAvatarRenderer.resolvePose(
          director.resolveAvatarState(scale: 1.0),
        ),
        MascotPose.wink,
      );

      // Layer 3: Ambient (AFK >= 10 min)
      director.updateWorld(idleMinutes: 12);
      expect(
        director.resolveAvatarState(scale: 1.0).expression,
        PetExpression.sleepy,
      );

      // Layer 2: Activity (Focus overrides Ambient)
      director.updateWorld(focusPhase: FocusPhase.focus);
      expect(
        SpriteAvatarRenderer.resolvePose(
          director.resolveAvatarState(scale: 1.0),
        ),
        MascotPose.cool,
      );

      // Layer 1: Reaction (Course reminder overrides Focus temporarily)
      await director.dispatch(
        const PetEvent(
          PetEventType.courseReminder,
          payload: {'text': '15 分钟后有课：编译原理 · 14:15'},
        ),
      );
      expect(
        SpriteAvatarRenderer.resolvePose(
          director.resolveAvatarState(scale: 1.0),
        ),
        MascotPose.salute,
      );

      // Reaction ends -> smoothly falls back to Focus
      director.clearActivePerformance();
      expect(
        SpriteAvatarRenderer.resolvePose(
          director.resolveAvatarState(scale: 1.0),
        ),
        MascotPose.cool,
      );
    },
  );

  test(
    'silent tone suppresses casual tap but still shows fileDropped feedback',
    () async {
      final now = DateTime(2026, 12, 19, 16, 0);
      final director = PetDirector(
        memoryStore: InMemoryPetMemoryStore(),
        clock: () => now,
        initialWorld: PetWorldState(
          now: now,
          tone: MascotTone.silent,
          basePose: MascotPose.stand,
          focusPhase: FocusPhase.idle,
        ),
      );
      addTearDown(director.dispose);

      expect(
        await director.dispatch(
          const PetEvent(PetEventType.tap, hitZone: PetHitZone.head),
        ),
        isFalse,
      );
      expect(director.activeLine, isNull);

      expect(
        await director.dispatch(
          const PetEvent(PetEventType.fileDropped, payload: {'count': 2}),
        ),
        isTrue,
      );
      expect(director.activeLine, '已复制暂存 2 个文件~');
      expect(director.isLineHighlighted, isTrue);
    },
  );

  group('behavior switches', () {
    test(
      'bootGreetingEnabled=false suppresses holiday and time greetings',
      () async {
        final now = DateTime(2027, 1, 1, 9, 0);
        final director = PetDirector(
          memoryStore: InMemoryPetMemoryStore(),
          clock: () => now,
          initialWorld: PetWorldState(
            now: now,
            tone: MascotTone.lively,
            basePose: MascotPose.stand,
            focusPhase: FocusPhase.idle,
            holidayKey: 'newyear',
            holidayGreeting: '元旦快乐！',
            bootGreetingEnabled: false,
          ),
        );
        addTearDown(director.dispose);

        expect(
          await director.dispatch(const PetEvent(PetEventType.appBoot)),
          isFalse,
        );
        expect(director.activeLine, isNull);
      },
    );

    test('courseReminderEnabled=false suppresses course reminders', () async {
      final now = DateTime(2026, 12, 19, 13, 45);
      final director = PetDirector(
        memoryStore: InMemoryPetMemoryStore(),
        clock: () => now,
        initialWorld: PetWorldState(
          now: now,
          tone: MascotTone.cold,
          basePose: MascotPose.stand,
          focusPhase: FocusPhase.idle,
          courseReminderEnabled: false,
        ),
      );
      addTearDown(director.dispose);

      expect(
        await director.dispatch(
          const PetEvent(
            PetEventType.courseReminder,
            payload: {'text': '15 分钟后有课：软件测试 · 14:00'},
          ),
        ),
        isFalse,
      );
      expect(director.activeLine, isNull);
    });

    test(
      'focusPoseOverrideEnabled=false preserves base pose in focus and rest',
      () {
        final now = DateTime(2026, 12, 19, 14, 0);
        final director = PetDirector(
          memoryStore: InMemoryPetMemoryStore(),
          clock: () => now,
          initialWorld: PetWorldState(
            now: now,
            tone: MascotTone.cold,
            basePose: MascotPose.wink,
            focusPhase: FocusPhase.focus,
            focusPoseOverrideEnabled: false,
          ),
        );
        addTearDown(director.dispose);

        final focusAvatar = director.resolveAvatarState(scale: 1.0);
        expect(focusAvatar.useFallbackPoseDirectly, isTrue);
        expect(SpriteAvatarRenderer.resolvePose(focusAvatar), MascotPose.wink);

        director.updateWorld(focusPhase: FocusPhase.rest);
        final restAvatar = director.resolveAvatarState(scale: 1.0);
        expect(restAvatar.useFallbackPoseDirectly, isTrue);
        expect(SpriteAvatarRenderer.resolvePose(restAvatar), MascotPose.wink);
      },
    );

    test(
      'lateNightSleepyEnabled=false keeps base pose and skips sleepy boot pose',
      () async {
        final now = DateTime(2026, 12, 19, 23, 30);
        final director = PetDirector(
          memoryStore: InMemoryPetMemoryStore(),
          clock: () => now,
          initialWorld: PetWorldState(
            now: now,
            tone: MascotTone.lively,
            basePose: MascotPose.smile,
            focusPhase: FocusPhase.idle,
            lateNightSleepyEnabled: false,
          ),
        );
        addTearDown(director.dispose);

        final idleAvatar = director.resolveAvatarState(scale: 1.0);
        expect(idleAvatar.useFallbackPoseDirectly, isTrue);
        expect(SpriteAvatarRenderer.resolvePose(idleAvatar), MascotPose.smile);

        expect(
          await director.dispatch(const PetEvent(PetEventType.appBoot)),
          isTrue,
        );
        expect(director.activePerformance?.id, 'boot.time_of_day');
        expect(director.activeBeat?.expression, PetExpression.neutral);
        expect(director.activeBeat?.motion, PetMotion.idle);
        expect(
          SpriteAvatarRenderer.resolvePose(
            director.resolveAvatarState(scale: 1.0),
          ),
          MascotPose.stand,
        );
      },
    );

    test('hitZoneReactionsEnabled=false falls back to tap.general', () async {
      final now = DateTime(2027, 1, 5, 23, 30);
      final director = PetDirector(
        memoryStore: InMemoryPetMemoryStore(),
        clock: () => now,
        random: Random(0),
        initialWorld: PetWorldState(
          now: now,
          tone: MascotTone.lively,
          basePose: MascotPose.stand,
          focusPhase: FocusPhase.idle,
          isExamWeek: true,
          hitZoneReactionsEnabled: false,
        ),
      );
      addTearDown(director.dispose);

      expect(
        await director.dispatch(
          const PetEvent(PetEventType.tap, hitZone: PetHitZone.head),
        ),
        isTrue,
      );
      expect(director.activePerformance?.id, 'tap.general');

      expect(
        await director.dispatch(
          const PetEvent(PetEventType.tap, hitZone: PetHitZone.face),
        ),
        isTrue,
      );
      expect(director.activePerformance?.id, 'tap.general');
    });

    test(
      'rapidTapAngryEnabled=false keeps 3 rapid taps as tap.general',
      () async {
        var now = DateTime(2026, 12, 19, 15, 0, 0);
        final director = PetDirector(
          memoryStore: InMemoryPetMemoryStore(),
          clock: () => now,
          random: Random(1),
          initialWorld: PetWorldState(
            now: now,
            tone: MascotTone.lively,
            basePose: MascotPose.stand,
            focusPhase: FocusPhase.idle,
            rapidTapAngryEnabled: false,
          ),
        );
        addTearDown(director.dispose);

        await director.dispatch(
          const PetEvent(PetEventType.tap, hitZone: PetHitZone.body),
        );
        now = now.add(const Duration(milliseconds: 500));
        await director.dispatch(
          const PetEvent(PetEventType.tap, hitZone: PetHitZone.body),
        );
        now = now.add(const Duration(milliseconds: 500));
        await director.dispatch(
          const PetEvent(PetEventType.tap, hitZone: PetHitZone.body),
        );

        expect(director.activePerformance?.id, 'tap.general');
      },
    );

    test('dragReactionEnabled=false suppresses dragStart reaction', () async {
      final now = DateTime(2026, 12, 19, 16, 0);
      final director = PetDirector(
        memoryStore: InMemoryPetMemoryStore(),
        clock: () => now,
        initialWorld: PetWorldState(
          now: now,
          tone: MascotTone.lively,
          basePose: MascotPose.stand,
          focusPhase: FocusPhase.idle,
          dragReactionEnabled: false,
        ),
      );
      addTearDown(director.dispose);

      expect(
        await director.dispatch(const PetEvent(PetEventType.dragStart)),
        isFalse,
      );
      expect(director.activeLine, isNull);
    });

    test('animationsEnabled propagates to PetAvatarState', () {
      final now = DateTime(2026, 12, 19, 16, 0);
      final director = PetDirector(
        memoryStore: InMemoryPetMemoryStore(),
        clock: () => now,
        initialWorld: PetWorldState(
          now: now,
          tone: MascotTone.cold,
          basePose: MascotPose.stand,
          focusPhase: FocusPhase.idle,
        ),
      );
      addTearDown(director.dispose);

      expect(director.resolveAvatarState(scale: 1.0).animationsEnabled, isTrue);
      expect(director.resolveAvatarState(scale: 1.0).floatingEnabled, isTrue);
      director.updateWorld(animationsEnabled: false, floatingEnabled: false);
      expect(
        director.resolveAvatarState(scale: 1.0).animationsEnabled,
        isFalse,
      );
      expect(director.resolveAvatarState(scale: 1.0).floatingEnabled, isFalse);
    });

    test('ConfigProvider persists all 11 behavior switches', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final config = ConfigProvider();
      await config.load();

      expect(config.bootGreetingEnabled, isTrue);
      expect(config.courseReminderEnabled, isTrue);
      expect(config.focusPoseOverrideEnabled, isTrue);
      expect(config.lateNightSleepyEnabled, isTrue);
      expect(config.hitZoneReactionsEnabled, isTrue);
      expect(config.rapidTapAngryEnabled, isTrue);
      expect(config.dragReactionEnabled, isTrue);
      expect(config.petAnimationsEnabled, isTrue);
      expect(config.petFloatingEnabled, isTrue);
      expect(config.silentCourseReminderEnabled, isFalse);
      expect(config.doubleTapPanelEnabled, isTrue);

      await config.setBootGreetingEnabled(false);
      await config.setCourseReminderEnabled(false);
      await config.setFocusPoseOverrideEnabled(false);
      await config.setLateNightSleepyEnabled(false);
      await config.setHitZoneReactionsEnabled(false);
      await config.setRapidTapAngryEnabled(false);
      await config.setDragReactionEnabled(false);
      await config.setPetAnimationsEnabled(false);
      await config.setPetFloatingEnabled(false);
      await config.setSilentCourseReminderEnabled(true);
      await config.setDoubleTapPanelEnabled(false);

      final reloaded = ConfigProvider();
      await reloaded.load();
      expect(reloaded.bootGreetingEnabled, isFalse);
      expect(reloaded.courseReminderEnabled, isFalse);
      expect(reloaded.focusPoseOverrideEnabled, isFalse);
      expect(reloaded.lateNightSleepyEnabled, isFalse);
      expect(reloaded.hitZoneReactionsEnabled, isFalse);
      expect(reloaded.rapidTapAngryEnabled, isFalse);
      expect(reloaded.dragReactionEnabled, isFalse);
      expect(reloaded.petAnimationsEnabled, isFalse);
      expect(reloaded.petFloatingEnabled, isFalse);
      expect(reloaded.silentCourseReminderEnabled, isTrue);
      expect(reloaded.doubleTapPanelEnabled, isFalse);
    });
  });

  group('PetTapArbiter', () {
    test(
      '3+ rapid taps trigger rapidTap without opening panel on tap 2',
      () async {
        final events = <String>[];
        final arbiter = PetTapArbiter(
          burstGap: const Duration(milliseconds: 80),
          onSingleTap: (zone) => events.add('single:${zone.name}'),
          onDoubleTap: () => events.add('double'),
          onRapidTap: (zone, streak) =>
              events.add('rapid:${zone.name}:$streak'),
        );
        addTearDown(arbiter.dispose);

        arbiter.registerTap(PetHitZone.head, rapidTapEnabled: true);
        await Future<void>.delayed(const Duration(milliseconds: 25));
        arbiter.registerTap(PetHitZone.face, rapidTapEnabled: true);
        await Future<void>.delayed(const Duration(milliseconds: 25));
        arbiter.registerTap(PetHitZone.body, rapidTapEnabled: true);
        await Future<void>.delayed(const Duration(milliseconds: 25));
        // 连戳第 4、5 下应延续当前连击，不能重新被判定为双击。
        arbiter.registerTap(PetHitZone.body, rapidTapEnabled: true);
        await Future<void>.delayed(const Duration(milliseconds: 25));
        arbiter.registerTap(PetHitZone.body, rapidTapEnabled: true);
        await Future<void>.delayed(const Duration(milliseconds: 120));

        expect(events, ['rapid:body:3', 'rapid:body:4', 'rapid:body:5']);
      },
    );

    test(
      '2 rapid taps open panel after quiet gap when rapidTapEnabled is true',
      () async {
        final events = <String>[];
        final arbiter = PetTapArbiter(
          burstGap: const Duration(milliseconds: 60),
          onSingleTap: (_) => events.add('single'),
          onDoubleTap: () => events.add('double'),
          onRapidTap: (_, _) => events.add('rapid'),
        );
        addTearDown(arbiter.dispose);

        arbiter.registerTap(PetHitZone.head, rapidTapEnabled: true);
        await Future<void>.delayed(const Duration(milliseconds: 20));
        arbiter.registerTap(PetHitZone.head, rapidTapEnabled: true);
        expect(events, isEmpty);

        await Future<void>.delayed(const Duration(milliseconds: 90));
        expect(events, ['double']);
      },
    );

    test(
      'single tap dispatches after quiet gap and double tap fires immediately when disabled',
      () async {
        final events = <String>[];
        final arbiter = PetTapArbiter(
          burstGap: const Duration(milliseconds: 60),
          onSingleTap: (zone) => events.add('single:${zone.name}'),
          onDoubleTap: () => events.add('double'),
          onRapidTap: (_, _) => events.add('rapid'),
        );
        addTearDown(arbiter.dispose);

        arbiter.registerTap(PetHitZone.head, rapidTapEnabled: true);
        await Future<void>.delayed(const Duration(milliseconds: 90));
        expect(events, ['single:head']);

        arbiter.registerTap(PetHitZone.body, rapidTapEnabled: false);
        await Future<void>.delayed(const Duration(milliseconds: 15));
        arbiter.registerTap(PetHitZone.body, rapidTapEnabled: false);
        expect(events, ['single:head', 'double']);
      },
    );

    test('cancel drops pending tap before timeout fires', () async {
      final events = <String>[];
      final arbiter = PetTapArbiter(
        burstGap: const Duration(milliseconds: 60),
        onSingleTap: (_) => events.add('single'),
        onDoubleTap: () => events.add('double'),
        onRapidTap: (_, _) => events.add('rapid'),
      );
      addTearDown(arbiter.dispose);

      arbiter.registerTap(PetHitZone.head, rapidTapEnabled: true);
      arbiter.cancel();
      await Future<void>.delayed(const Duration(milliseconds: 90));
      expect(events, isEmpty);
    });
  });

  group('PetPoseOverride', () {
    test('resolves Activity > Ambient > Base consistently with menu hints', () {
      final lateNight = DateTime(2026, 12, 19, 0, 23);

      final none = PetPoseOverride.resolve(
        now: DateTime(2026, 12, 19, 14, 0),
        basePose: MascotPose.wink,
        focusPhase: FocusPhase.idle,
        focusPoseOverrideEnabled: true,
        lateNightSleepyEnabled: true,
      );
      expect(none.isActive, isFalse);
      expect(none.reason, PetPoseOverrideReason.none);
      expect(none.menuHint, '眨眼 ▸');
      expect(none.displayPose, MascotPose.wink);

      final sleepy = PetPoseOverride.resolve(
        now: lateNight,
        basePose: MascotPose.wink,
        focusPhase: FocusPhase.idle,
        focusPoseOverrideEnabled: true,
        lateNightSleepyEnabled: true,
      );
      expect(sleepy.isActive, isTrue);
      expect(sleepy.reason, PetPoseOverrideReason.lateNight);
      expect(sleepy.menuHint, '深夜犯困锁定');
      expect(sleepy.displayPose, MascotPose.coffee);
      expect(sleepy.editDefaultHint, contains('深夜犯困'));

      final focus = PetPoseOverride.resolve(
        now: lateNight,
        basePose: MascotPose.wink,
        focusPhase: FocusPhase.focus,
        focusPoseOverrideEnabled: true,
        lateNightSleepyEnabled: true,
      );
      expect(focus.reason, PetPoseOverrideReason.focus);
      expect(focus.menuHint, '专注中锁定');
      expect(focus.displayPose, MascotPose.cool);

      final drag = PetPoseOverride.resolve(
        now: lateNight,
        basePose: MascotPose.wink,
        focusPhase: FocusPhase.focus,
        focusPoseOverrideEnabled: true,
        lateNightSleepyEnabled: true,
        isDraggingFileOver: true,
      );
      expect(drag.reason, PetPoseOverrideReason.fileDragOver);
      expect(drag.menuHint, '拖入中锁定');
      expect(drag.displayPose, MascotPose.shocked);

      final disabledSleepy = PetPoseOverride.resolve(
        now: lateNight,
        basePose: MascotPose.wink,
        focusPhase: FocusPhase.idle,
        focusPoseOverrideEnabled: true,
        lateNightSleepyEnabled: false,
      );
      expect(disabledSleepy.isActive, isFalse);
      expect(disabledSleepy.displayPose, MascotPose.wink);

      final focusPaused = PetPoseOverride.resolve(
        now: lateNight,
        basePose: MascotPose.wink,
        focusPhase: FocusPhase.focus,
        focusRunning: false,
        focusPoseOverrideEnabled: true,
        lateNightSleepyEnabled: true,
      );
      expect(focusPaused.reason, PetPoseOverrideReason.focusPaused);
      expect(focusPaused.menuHint, '专注暂停锁定');
      expect(focusPaused.displayPose, MascotPose.cool);

      final restPaused = PetPoseOverride.resolve(
        now: lateNight,
        basePose: MascotPose.wink,
        focusPhase: FocusPhase.rest,
        focusRunning: false,
        focusPoseOverrideEnabled: true,
        lateNightSleepyEnabled: true,
      );
      expect(restPaused.reason, PetPoseOverrideReason.restPaused);
      expect(restPaused.menuHint, '休息暂停锁定');
      expect(restPaused.displayPose, MascotPose.coffee);
    });
  });

  group('Time slots, cooldown & race fixes', () {
    test(
      'afternoon and evening slots align with greetings and pickTap filters context',
      () {
        expect(PetTimeSlot.fromHour(14), PetTimeSlot.afternoon);
        expect(PetTimeSlot.fromHour(17), PetTimeSlot.afternoon);
        expect(PetTimeSlot.fromHour(18), PetTimeSlot.evening);
        expect(PetTimeSlot.fromHour(22), PetTimeSlot.evening);
        expect(PetTimeSlot.fromHour(23), PetTimeSlot.lateNight);
        expect(PetLines.greetingForHour(15), PetMoment.afternoon);
        expect(PetLines.greetingForHour(19), PetMoment.evening);
        expect(PetLines.greetingForHour(23), PetMoment.night);

        final morning = DateTime(2026, 12, 19, 10, 0);
        final rng = Random(42);
        for (var i = 0; i < 120; i++) {
          final cold = PetLines.pickTap(
            MascotTone.cold,
            now: morning,
            activeMinutes: 5,
            random: rng,
          )!;
          final lively = PetLines.pickTap(
            MascotTone.lively,
            now: morning,
            activeMinutes: 5,
            random: rng,
          )!;
          expect(cold, isNot(contains('这个点还没睡')));
          expect(cold, isNot(contains('一小时了')));
          expect(lively, isNot(contains('不许熬夜')));
          expect(lively, isNot(contains('五十分钟啦')));
        }
      },
    );

    test(
      'rapidTap resets tap window and uses cooldown fallback; dropped taps do not count',
      () async {
        var now = DateTime(2026, 12, 19, 15, 0, 0);
        final director = PetDirector(
          memoryStore: InMemoryPetMemoryStore(),
          clock: () => now,
          random: Random(0),
          initialWorld: PetWorldState(
            now: now,
            tone: MascotTone.lively,
            basePose: MascotPose.stand,
            focusPhase: FocusPhase.idle,
          ),
        );
        addTearDown(director.dispose);

        // 3 次连戳触发 rapid_angry 并清空滑窗。
        await director.dispatch(const PetEvent(PetEventType.tap));
        now = now.add(const Duration(milliseconds: 400));
        await director.dispatch(const PetEvent(PetEventType.tap));
        now = now.add(const Duration(milliseconds: 400));
        await director.dispatch(const PetEvent(PetEventType.tap));
        expect(director.activePerformance?.id, 'tap.rapid_angry');

        // 停顿后单点 1 下不应再被判为 rapidTap。
        now = now.add(const Duration(milliseconds: 1200));
        await director.dispatch(
          const PetEvent(PetEventType.tap, hitZone: PetHitZone.head),
        );
        expect(director.activePerformance?.id, 'tap.head');

        // 6s 冷却期内再快速连戳 3 下，应回落到简短生气反馈。
        now = now.add(const Duration(milliseconds: 300));
        await director.dispatch(const PetEvent(PetEventType.tap));
        now = now.add(const Duration(milliseconds: 300));
        await director.dispatch(const PetEvent(PetEventType.tap));
        expect(director.activePerformance?.id, 'tap.rapid_cooldown');

        // critical 提醒期间被吞掉的点击不应累计进连戳窗口。
        now = now.add(const Duration(seconds: 10));
        await director.dispatch(
          const PetEvent(
            PetEventType.courseReminder,
            payload: {'text': '15 分钟后有课：数据结构 · 15:15'},
          ),
        );
        expect(
          await director.dispatch(const PetEvent(PetEventType.tap)),
          isFalse,
        );
        now = now.add(const Duration(milliseconds: 200));
        expect(
          await director.dispatch(const PetEvent(PetEventType.tap)),
          isFalse,
        );
        director.clearActivePerformance();
        now = now.add(const Duration(milliseconds: 200));
        await director.dispatch(
          const PetEvent(PetEventType.tap, hitZone: PetHitZone.head),
        );
        expect(director.activePerformance?.id, 'tap.head');
      },
    );

    test(
      'drop.enter refreshes drop.completed and silent respects sayNotice flag',
      () async {
        final now = DateTime(2026, 12, 19, 16, 0);
        final director = PetDirector(
          memoryStore: InMemoryPetMemoryStore(),
          clock: () => now,
          initialWorld: PetWorldState(
            now: now,
            tone: MascotTone.cold,
            basePose: MascotPose.stand,
            focusPhase: FocusPhase.idle,
          ),
        );
        addTearDown(director.dispose);

        await director.dispatch(
          const PetEvent(PetEventType.fileDropped, payload: {'count': 1}),
        );
        expect(director.activePerformance?.id, 'drop.completed');

        final refreshed = await director.dispatch(
          const PetEvent(PetEventType.fileDragEnter, payload: {'count': 2}),
        );
        expect(refreshed, isTrue);
        expect(director.activePerformance?.id, 'drop.enter');

        final rev1 = director.beatRevision;
        expect(await director.sayNotice('重复文案'), isFalse); // critical 期间被拦截
        director.clearActivePerformance();
        expect(
          await director.sayNotice('重复文案', priority: PetPriority.system),
          isTrue,
        );
        final rev2 = director.beatRevision;
        expect(
          await director.sayNotice('重复文案', priority: PetPriority.system),
          isTrue,
        );
        expect(director.beatRevision, greaterThan(rev2));
        expect(rev2, greaterThan(rev1));

        director.updateWorld(tone: MascotTone.silent);
        expect(
          await director.sayNotice(
            '姿态：微笑',
            priority: PetPriority.system,
            allowWhenSilent: false,
          ),
          isFalse,
        );
        expect(
          await director.sayNotice(
            '已关闭说话（文件/操作仍提示）',
            priority: PetPriority.system,
            allowWhenSilent: true,
          ),
          isTrue,
        );
      },
    );

    test('refreshClock transitions into lateNight override at 23:00', () {
      var now = DateTime(2026, 12, 19, 22, 59);
      final director = PetDirector(
        memoryStore: InMemoryPetMemoryStore(),
        clock: () => now,
        initialWorld: PetWorldState(
          now: now,
          tone: MascotTone.cold,
          basePose: MascotPose.wink,
          focusPhase: FocusPhase.idle,
        ),
      );
      addTearDown(director.dispose);

      expect(director.poseOverride.reason, PetPoseOverrideReason.none);
      now = DateTime(2026, 12, 19, 23, 0);
      expect(director.refreshClock(), isTrue);
      expect(director.poseOverride.reason, PetPoseOverrideReason.lateNight);
      expect(
        SpriteAvatarRenderer.resolvePose(
          director.resolveAvatarState(scale: 1.0),
        ),
        MascotPose.coffee,
      );
    });

    test(
      'async oncePerDay dispatch does not overwrite newer higher-priority notice',
      () async {
        final gate = Completer<String?>();
        final store = _DelayedMemoryStore(gate.future);
        final now = DateTime(2027, 1, 1, 9, 0);
        final director = PetDirector(
          memoryStore: store,
          clock: () => now,
          initialWorld: PetWorldState(
            now: now,
            tone: MascotTone.lively,
            basePose: MascotPose.stand,
            focusPhase: FocusPhase.idle,
            holidayKey: 'newyear',
            holidayGreeting: '元旦快乐！',
          ),
        );
        addTearDown(director.dispose);

        final bootFuture = director.dispatch(
          const PetEvent(PetEventType.appBoot),
        );
        final reminderFuture = director.dispatch(
          const PetEvent(
            PetEventType.courseReminder,
            payload: {'text': '15 分钟后有课：编译原理 · 09:15'},
          ),
        );
        expect(await reminderFuture, isTrue);
        gate.complete(null);
        expect(await bootFuture, isFalse);
        expect(director.activePerformance?.id, 'schedule.course_reminder');
      },
    );
  });
}

class _DelayedMemoryStore implements PetMemoryStore {
  _DelayedMemoryStore(this._readFuture);

  final Future<String?> _readFuture;
  final Map<String, String> _dates = <String, String>{};

  @override
  Future<String?> getDate(String ruleId) => _readFuture;

  @override
  Future<void> setDate(String ruleId, String dateKey) async {
    _dates[ruleId] = dateKey;
  }
}
