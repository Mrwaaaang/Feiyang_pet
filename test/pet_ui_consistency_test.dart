import 'package:feiyang_pet/fy/fy.dart';
import 'package:feiyang_pet/mascot/mascot_assets.dart';
import 'package:feiyang_pet/mascot/mascot_config.dart';
import 'package:feiyang_pet/mascot/mascot_widget.dart';
import 'package:feiyang_pet/panel/about_tab.dart';
import 'package:feiyang_pet/panel/focus_tab.dart';
import 'package:feiyang_pet/panel/pet_guide_tab.dart';
import 'package:feiyang_pet/panel/settings_tab.dart';
import 'package:feiyang_pet/pet/director/pet_performance.dart';
import 'package:feiyang_pet/pet/renderer/pet_avatar_renderer.dart';
import 'package:feiyang_pet/pet/renderer/sprite_avatar_renderer.dart';
import 'package:feiyang_pet/providers/config_provider.dart';
import 'package:feiyang_pet/providers/focus_provider.dart';
import 'package:feiyang_pet/providers/schedule_provider.dart';
import 'package:feiyang_pet/toolbox/toolbox_panel.dart';
import 'package:feiyang_pet/update/update_center.dart';
import 'package:feiyang_pet/views/common/floating_mascot.dart';
import 'package:feiyang_pet/views/common/pop_in.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _wrap(
  Widget child, {
  required ConfigProvider config,
  required FocusProvider focus,
  ScheduleProvider? schedule,
  bool disableAnimations = false,
}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<ConfigProvider>.value(value: config),
      ChangeNotifierProvider<FocusProvider>.value(value: focus),
      if (schedule != null)
        ChangeNotifierProvider<ScheduleProvider>.value(value: schedule),
      ChangeNotifierProvider<UpdateCenter>(
        create: (_) => UpdateCenter(config: config),
      ),
    ],
    child: MaterialApp(
      theme: FyTheme.dark(),
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: disableAnimations),
        child: Scaffold(body: SingleChildScrollView(child: child)),
      ),
    ),
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets(
    'SettingsTab shows late-night override notice, silent paused switches, and reduced-motion hint',
    (tester) async {
      final config = ConfigProvider();
      final focus = FocusProvider();
      await config.load();
      await focus.load();
      await config.setTone(MascotTone.silent);
      addTearDown(() {
        config.dispose();
        focus.dispose();
      });

      await tester.pumpWidget(
        _wrap(
          SettingsTab(
            config: config,
            focus: focus,
            autostart: false,
            onToggleAutostart: (_) {},
            now: DateTime(2026, 12, 19, 0, 23),
          ),
          config: config,
          focus: focus,
          disableAnimations: true,
        ),
      );
      await tester.pump();

      expect(find.text('默认姿态'), findsOneWidget);
      expect(find.textContaining('当前：深夜犯困'), findsOneWidget);
      expect(find.textContaining('这里改的是平时默认姿态'), findsOneWidget);
      expect(find.text('已静音暂停'), findsNWidgets(5));
      expect(find.text('系统已减弱'), findsNWidgets(2));

      // Clicking a silent-paused switch should not mutate ConfigProvider.
      final bootSwitch = find.ancestor(
        of: find.text('启动问候'),
        matching: find.byType(Row),
      );
      final switchInBootRow = find.descendant(
        of: bootSwitch.first,
        matching: find.byType(FySwitch),
      );
      await tester.tap(switchInBootRow, warnIfMissed: false);
      await tester.pump();
      expect(config.bootGreetingEnabled, isTrue);
    },
  );

  testWidgets(
    'PetGuideTab, ToolboxPanel, and AboutTab share late-night override status',
    (tester) async {
      final config = ConfigProvider();
      final focus = FocusProvider();
      final schedule = ScheduleProvider();
      await config.load();
      await focus.load();
      await config.setPose(MascotPose.wink);
      await config.setTone(MascotTone.silent);
      addTearDown(() {
        config.dispose();
        focus.dispose();
        schedule.dispose();
      });
      final lateNight = DateTime(2026, 12, 19, 0, 23);

      await tester.pumpWidget(
        _wrap(
          PetGuideTab(config: config, focus: focus, now: lateNight),
          config: config,
          focus: focus,
          disableAnimations: true,
        ),
      );
      await tester.pump();
      expect(
        find.textContaining('深夜时段（23:00–04:59）：当前显示「咖啡」犯困姿态，右键换姿暂不可用'),
        findsOneWidget,
      );
      expect(find.text('系统已减弱动效'), findsOneWidget);
      expect(find.textContaining('当前为「关闭说话」'), findsOneWidget);

      await tester.pumpWidget(
        _wrap(
          ToolboxPanel(
            focus: focus,
            config: config,
            schedule: schedule,
            onReturnToPet: () {},
            onShowSchedule: () {},
            now: lateNight,
          ),
          config: config,
          focus: focus,
          schedule: schedule,
        ),
      );
      await tester.pump();
      expect(find.text('桌宠：咖啡（深夜犯困）'), findsOneWidget);
      expect(find.textContaining('默认姿态：眨眼'), findsOneWidget);

      await tester.pumpWidget(
        _wrap(
          AboutTab(config: config, focus: focus, now: lateNight),
          config: config,
          focus: focus,
        ),
      );
      await tester.pump();
      expect(find.text('默认：眨眼 · 桌宠：咖啡（深夜犯困）'), findsOneWidget);
    },
  );

  testWidgets('FocusTab disables duration segmented control while active', (
    tester,
  ) async {
    final config = ConfigProvider();
    final focus = FocusProvider();
    await config.load();
    await focus.load();
    await focus.start();
    addTearDown(() {
      config.dispose();
      focus.dispose();
    });

    await tester.pumpWidget(
      _wrap(
        FocusTab(focus: focus),
        config: config,
        focus: focus,
      ),
    );
    await tester.pump();

    final opacityWidget = tester.widget<Opacity>(
      find
          .ancestor(
            of: find.byType(FySegmented),
            matching: find.byType(Opacity),
          )
          .first,
    );
    expect(opacityWidget.opacity, lessThan(1.0));

    final ignorePointer = tester.widget<IgnorePointer>(
      find
          .ancestor(
            of: find.byType(FySegmented),
            matching: find.byType(IgnorePointer),
          )
          .first,
    );
    expect(ignorePointer.ignoring, isTrue);

    await tester.tap(find.text('50 分'), warnIfMissed: false);
    await tester.pump();
    expect(focus.focusMinutes, 25);
  });

  testWidgets(
    'FloatingMascot obeys animationsEnabled, floatingEnabled, and dynamic disableAnimations',
    (tester) async {
      Widget buildMascot({
        required bool animationsEnabled,
        bool floatingEnabled = true,
        required bool systemDisable,
      }) {
        return MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(disableAnimations: systemDisable),
            child: FloatingMascot(
              asset: MascotAssets.pose(MascotPose.stand, dark: true),
              fallbackIcon: Icons.smart_toy_rounded,
              animationsEnabled: animationsEnabled,
              floatingEnabled: floatingEnabled,
            ),
          ),
        );
      }

      await tester.pumpWidget(
        buildMascot(animationsEnabled: true, systemDisable: false),
      );
      expect(find.byType(PopIn), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(FloatingMascot),
          matching: find.byType(Transform),
        ),
        findsWidgets,
      );

      await tester.pumpWidget(
        buildMascot(
          animationsEnabled: true,
          floatingEnabled: false,
          systemDisable: false,
        ),
      );
      await tester.pump();
      expect(find.byType(PopIn), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(PopIn),
          matching: find.byType(AnimatedBuilder),
        ),
        findsNothing,
      );

      await tester.pumpWidget(
        buildMascot(animationsEnabled: false, systemDisable: false),
      );
      await tester.pump();
      expect(find.byType(PopIn), findsNothing);

      await tester.pumpWidget(
        buildMascot(animationsEnabled: true, systemDisable: true),
      );
      await tester.pump();
      expect(find.byType(PopIn), findsNothing);
    },
  );

  testWidgets('PetGuideTab keeps all 10 pose cards non-floating', (
    tester,
  ) async {
    final config = ConfigProvider();
    final focus = FocusProvider();
    await config.load();
    await focus.load();
    addTearDown(() {
      config.dispose();
      focus.dispose();
    });

    await tester.pumpWidget(
      _wrap(
        PetGuideTab(
          config: config,
          focus: focus,
          now: DateTime(2026, 12, 19, 14, 0),
        ),
        config: config,
        focus: focus,
      ),
    );
    await tester.pump();

    final mascots = tester.widgetList<MascotWidget>(find.byType(MascotWidget));
    expect(mascots, hasLength(11));
    for (final mascot in mascots) {
      expect(mascot.floating, isFalse);
    }

    final floatingWidgets = tester.widgetList<FloatingMascot>(
      find.byType(FloatingMascot),
    );
    expect(floatingWidgets, hasLength(11));
    for (final widget in floatingWidgets) {
      expect(widget.floatingEnabled, isFalse);
    }
  });

  testWidgets(
    'SettingsTab disables floating switch when master animations switch is off',
    (tester) async {
      final config = ConfigProvider();
      final focus = FocusProvider();
      await config.load();
      await focus.load();
      await config.setPetAnimationsEnabled(false);
      addTearDown(() {
        config.dispose();
        focus.dispose();
      });

      await tester.pumpWidget(
        _wrap(
          SettingsTab(
            config: config,
            focus: focus,
            autostart: false,
            onToggleAutostart: (_) {},
            now: DateTime(2026, 12, 19, 14, 0),
          ),
          config: config,
          focus: focus,
        ),
      );
      await tester.pump();

      expect(find.text('上下浮动'), findsOneWidget);
      expect(find.text('随总开关关闭'), findsOneWidget);

      final floatingRow = find.ancestor(
        of: find.text('上下浮动'),
        matching: find.byType(Row),
      );
      final switchInFloatingRow = find.descendant(
        of: floatingRow.first,
        matching: find.byType(FySwitch),
      );
      await tester.tap(switchInFloatingRow, warnIfMissed: false);
      await tester.pump();
      expect(config.petFloatingEnabled, isTrue);
    },
  );

  testWidgets(
    'SpriteAvatarRenderer disables inner floating and respects floatingEnabled',
    (tester) async {
      final config = ConfigProvider();
      final focus = FocusProvider();
      await config.load();
      await focus.load();
      addTearDown(() {
        config.dispose();
        focus.dispose();
      });

      const renderer = SpriteAvatarRenderer();
      Widget buildAvatar({required bool floatingEnabled}) => _wrap(
        Builder(
          builder: (context) => renderer.build(
            context,
            PetAvatarState(
              expression: PetExpression.neutral,
              motion: PetMotion.idle,
              motionRevision: 0,
              scale: 1.0,
              animationsEnabled: true,
              floatingEnabled: floatingEnabled,
            ),
          ),
        ),
        config: config,
        focus: focus,
      );

      await tester.pumpWidget(buildAvatar(floatingEnabled: true));
      await tester.pump();
      final innerMascot = tester.widget<MascotWidget>(
        find.byType(MascotWidget),
      );
      expect(innerMascot.floating, isFalse);

      await tester.pumpWidget(buildAvatar(floatingEnabled: false));
      await tester.pump(const Duration(milliseconds: 800));
      final transforms = tester.widgetList<Transform>(
        find.descendant(
          of: find.byType(AnimatedBuilder),
          matching: find.byType(Transform),
        ),
      );
      for (final t in transforms) {
        expect(t.transform.getTranslation().y, closeTo(0.0, 0.001));
      }
    },
  );
}
