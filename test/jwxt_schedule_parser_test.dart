import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:feiyang_pet/providers/schedule_provider.dart';
import 'package:feiyang_pet/schedule/jwxt_schedule_parser.dart';
import 'package:feiyang_pet/schedule/scheduled_course.dart';

void main() {
  test('解析课程、周位串、节次和教务字段拼写', () {
    const source = '''
{
  "xkxx": [
    {
      "course-1": {
        "courseName": "高等数学",
        "id": {"coureSequenceNumber": "01"},
        "attendClassTeacher": "张三",
        "timeAndPlaceList": [
          {
            "classDay": 1,
            "classSessions": 3,
            "continuingSession": 2,
            "teachingBuildingName": "江安一教",
            "classroomName": "A101",
            "campusName": "江安校区",
            "classWeek": "10101"
          }
        ]
      }
    }
  ]
}
''';

    final courses = JwxtScheduleParser.parse(source);
    expect(courses, hasLength(1));
    expect(courses.single.name, '高等数学');
    expect(courses.single.sequenceNumber, '01');
    expect(courses.single.teacher, '张三');
    expect(courses.single.meetings.single.weeks, [1, 3, 5]);
    expect(courses.single.meetings.single.startSection, 3);
    expect(courses.single.meetings.single.endSection, 4);
    expect(courses.single.meetings.single.location, '江安校区 江安一教 A101');
  });

  test('拒绝不完整或无效的教务数据', () {
    expect(
      () => JwxtScheduleParser.parse('not json'),
      throwsA(isA<FormatException>()),
    );
    expect(
      () => JwxtScheduleParser.parse('{"xkxx": []}'),
      throwsA(isA<FormatException>()),
    );
    expect(
      () => JwxtScheduleParser.parse('''
{
  "xkxx": [
    {
      "course-1": {
        "courseName": "课程",
        "timeAndPlaceList": [{
          "classDay": 8,
          "classSessions": 1,
          "continuingSession": 2,
          "classWeek": "101"
        }]
      }
    }
  ]
}
'''),
      throwsA(isA<FormatException>()),
    );
  });

  test('保存的课程与教学周可从本地恢复', () async {
    SharedPreferences.setMockInitialValues({});
    final provider = ScheduleProvider();
    await provider.load();
    await provider.saveCourses([
      const ScheduledCourse(
        name: '线性代数',
        teacher: '李老师',
        sequenceNumber: '02',
        meetings: [
          CourseMeeting(
            dayOfWeek: 2,
            startSection: 1,
            endSection: 2,
            weeks: [1, 3],
            location: '望江校区',
          ),
        ],
      ),
    ]);
    await provider.setCurrentWeek(3);

    final restored = ScheduleProvider();
    await restored.load();
    expect(restored.currentWeek, 3);
    expect(restored.courses.single.name, '线性代数');
    expect(restored.meetingsFor(restored.courses.single, 2).single.weeks, [
      1,
      3,
    ]);
  });

  test('设置学期开始日期后自动选择教学周并在重启后恢复', () async {
    SharedPreferences.setMockInitialValues({});
    final provider = ScheduleProvider();
    addTearDown(provider.dispose);
    await provider.load();
    await provider.saveCourses([
      const ScheduledCourse(
        name: '线性代数',
        teacher: '李老师',
        sequenceNumber: '02',
        meetings: [
          CourseMeeting(
            dayOfWeek: 2,
            startSection: 1,
            endSection: 2,
            weeks: [1, 2, 3],
            location: '望江校区',
          ),
        ],
      ),
    ]);

    final now = DateTime.now();
    final startDate = DateTime(
      now.year,
      now.month,
      now.day,
    ).subtract(const Duration(days: 28));
    await provider.setSemesterStartDate(startDate);
    expect(provider.currentWeek, provider.automaticWeek);

    await provider.setCurrentWeek(1);
    final restored = ScheduleProvider();
    addTearDown(restored.dispose);
    await restored.load();

    expect(restored.semesterStartDate, startDate);
    expect(restored.currentWeek, restored.automaticWeek);
    expect(restored.currentWeek, isNot(1));
    expect(restored.maxSelectableWeek, restored.automaticWeek);
  });

  test('下一节按日期推算教学周，不受手动浏览周影响', () async {
    SharedPreferences.setMockInitialValues({});
    final provider = ScheduleProvider();
    addTearDown(provider.dispose);
    await provider.load();
    await provider.saveCourses([
      const ScheduledCourse(
        name: '高等数学',
        teacher: '李老师',
        sequenceNumber: '01',
        meetings: [
          CourseMeeting(
            dayOfWeek: DateTime.tuesday,
            startSection: 3,
            endSection: 4,
            weeks: [3],
            location: '四川大学江安校区一教 A101',
          ),
        ],
      ),
    ]);
    expect(provider.nextClassAt(DateTime(2026, 12, 15, 9)), isNull);
    await provider.setSemesterStartDate(DateTime(2026, 12, 1));
    await provider.setCurrentWeek(1);

    final upcoming = provider.nextClassAt(DateTime(2026, 12, 15, 9));

    expect(upcoming?.course.name, '高等数学');
    expect(upcoming?.startsAt, DateTime(2026, 12, 15, 10, 15));
    expect(upcoming?.endsAt, DateTime(2026, 12, 15, 11, 55));
    expect(provider.currentWeek, 1);
    expect(provider.nextClassAt(DateTime(2026, 11, 30, 9)), isNull);
  });
}
