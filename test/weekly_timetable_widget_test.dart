import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:feiyang_pet/fy/fy_theme.dart';
import 'package:feiyang_pet/panel/panel_view.dart';
import 'package:feiyang_pet/providers/config_provider.dart';
import 'package:feiyang_pet/providers/focus_provider.dart';
import 'package:feiyang_pet/providers/schedule_provider.dart';
import 'package:feiyang_pet/schedule/scheduled_course.dart';

void main() {
  testWidgets('shows the selected week in a seven-day, twelve-section grid', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final focus = FocusProvider();
    final config = ConfigProvider();
    final schedule = ScheduleProvider();
    addTearDown(focus.dispose);
    addTearDown(config.dispose);
    addTearDown(schedule.dispose);

    await schedule.saveCourses([
      const ScheduledCourse(
        name: '离散数学',
        teacher: '周老师',
        sequenceNumber: '01',
        meetings: [
          CourseMeeting(
            dayOfWeek: DateTime.monday,
            startSection: 1,
            endSection: 2,
            weeks: [1],
            location: '江安校区一教',
          ),
        ],
      ),
      const ScheduledCourse(
        name: '大学英语',
        teacher: '李老师',
        sequenceNumber: '02',
        meetings: [
          CourseMeeting(
            dayOfWeek: DateTime.monday,
            startSection: 1,
            endSection: 1,
            weeks: [1],
            location: '江安校区二教',
          ),
        ],
      ),
      const ScheduledCourse(
        name: '仅第二周',
        teacher: '王老师',
        sequenceNumber: '03',
        meetings: [
          CourseMeeting(
            dayOfWeek: DateTime.tuesday,
            startSection: 3,
            endSection: 4,
            weeks: [2],
            location: '望江校区',
          ),
        ],
      ),
    ]);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: focus),
          ChangeNotifierProvider.value(value: config),
          ChangeNotifierProvider.value(value: schedule),
        ],
        child: MaterialApp(
          theme: FyTheme.dark(),
          home: PanelView(
            autostart: false,
            onToggleAutostart: (_) {},
            onClose: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('课表').first);
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView).first, const Offset(0, -1200));
    await tester.pumpAndSettle();

    expect(find.text('周一'), findsOneWidget);
    expect(find.text('周日'), findsOneWidget);
    expect(find.text('12'), findsOneWidget);
    expect(find.text('离散数学'), findsOneWidget);
    expect(find.text('大学英语'), findsOneWidget);
    expect(find.text('仅第二周'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
