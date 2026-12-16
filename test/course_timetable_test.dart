import 'package:flutter_test/flutter_test.dart';

import 'package:feiyang_pet/schedule/course_timetable.dart';
import 'package:feiyang_pet/schedule/scheduled_course.dart';

ScheduledCourse _course({
  required String name,
  required String location,
  required int dayOfWeek,
  required int startSection,
  int? endSection,
  List<int> weeks = const [1],
}) => ScheduledCourse(
  name: name,
  teacher: '',
  sequenceNumber: name,
  meetings: [
    CourseMeeting(
      dayOfWeek: dayOfWeek,
      startSection: startSection,
      endSection: endSection ?? startSection,
      weeks: weeks,
      location: location,
    ),
  ],
);

void main() {
  test('uses the Jiang’an and Wangjiang campus period start times', () {
    final now = DateTime(2026, 12, 14, 7, 0);
    final jiangAn = CampusCourseTimetable.nextClassToday(
      courses: [
        _course(
          name: '江安课',
          location: '四川大学江安校区一教',
          dayOfWeek: DateTime.monday,
          startSection: 1,
        ),
      ],
      week: 1,
      now: now,
    );
    final wangJiang = CampusCourseTimetable.nextClassToday(
      courses: [
        _course(
          name: '望江课',
          location: '四川大学望江校区一教',
          dayOfWeek: DateTime.monday,
          startSection: 1,
        ),
      ],
      week: 1,
      now: now,
    );

    expect(CampusCourseTimetable.formatTime(jiangAn!.startsAt), '08:15');
    expect(CampusCourseTimetable.formatTime(wangJiang!.startsAt), '08:00');
  });

  test(
    'chooses the earliest upcoming class for the active weekday and week',
    () {
      final courses = [
        _course(
          name: '稍晚课程',
          location: '江安校区',
          dayOfWeek: DateTime.monday,
          startSection: 3,
        ),
        _course(
          name: '更早课程',
          location: '望江校区',
          dayOfWeek: DateTime.monday,
          startSection: 2,
          weeks: [2],
        ),
        _course(
          name: '非本周课程',
          location: '江安校区',
          dayOfWeek: DateTime.monday,
          startSection: 1,
          weeks: [1],
        ),
        _course(
          name: '明日课程',
          location: '江安校区',
          dayOfWeek: DateTime.tuesday,
          startSection: 1,
          weeks: [2],
        ),
      ];

      final next = CampusCourseTimetable.nextClassToday(
        courses: courses,
        week: 2,
        now: DateTime(2026, 12, 14, 8, 30),
      );

      expect(next?.course.name, '更早课程');
      expect(CampusCourseTimetable.formatTime(next!.startsAt), '08:55');
    },
  );

  test(
    'returns no class for unknown campus, invalid section, or past start',
    () {
      final now = DateTime(2026, 12, 14, 9, 0);
      final courses = [
        _course(
          name: '未知校区',
          location: '线上',
          dayOfWeek: DateTime.monday,
          startSection: 1,
        ),
        _course(
          name: '无效节次',
          location: '江安校区',
          dayOfWeek: DateTime.monday,
          startSection: 13,
        ),
        _course(
          name: '已经开始',
          location: '江安校区',
          dayOfWeek: DateTime.monday,
          startSection: 1,
        ),
      ];

      expect(
        CampusCourseTimetable.nextClassToday(
          courses: courses,
          week: 1,
          now: now,
        ),
        isNull,
      );
    },
  );

  test('does not carry tomorrow’s courses into the current day', () {
    final next = CampusCourseTimetable.nextClassToday(
      courses: [
        _course(
          name: '明日课程',
          location: '江安校区',
          dayOfWeek: DateTime.tuesday,
          startSection: 1,
        ),
      ],
      week: 1,
      now: DateTime(2026, 12, 14, 23, 59),
    );

    expect(next, isNull);
  });

  test(
    'the reminder window is 15 minutes and excludes a class already started',
    () {
      final occurrence = CampusCourseTimetable.nextClassToday(
        courses: [
          _course(
            name: '高等数学',
            location: '江安校区',
            dayOfWeek: DateTime.monday,
            startSection: 1,
            endSection: 2,
          ),
        ],
        week: 1,
        now: DateTime(2026, 12, 14, 8, 0),
      )!;

      expect(
        CampusCourseTimetable.isWithinReminderWindow(
          occurrence,
          DateTime(2026, 12, 14, 8, 0),
        ),
        true,
      );
      expect(
        CampusCourseTimetable.isWithinReminderWindow(
          occurrence,
          DateTime(2026, 12, 14, 7, 59, 59),
        ),
        false,
      );
      expect(
        CampusCourseTimetable.isWithinReminderWindow(
          occurrence,
          DateTime(2026, 12, 14, 8, 0, 1),
        ),
        true,
      );
      expect(
        CampusCourseTimetable.isWithinReminderWindow(
          occurrence,
          DateTime(2026, 12, 14, 8, 15),
        ),
        false,
      );
    },
  );
}
