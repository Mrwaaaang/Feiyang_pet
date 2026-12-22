import 'package:feiyang_pet/schedule/academic_calendar.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const sampleJson = '''
  {
    "eventTypes": {
      "first": { "l": "教学第一周开始 / 正式行课", "t": "start" },
      "national": { "l": "国庆节假期", "t": "holiday" },
      "newyear": { "l": "元旦假期", "t": "holiday" },
      "exam": { "l": "期末考试周", "t": "exam" },
      "winter": { "l": "寒假", "t": "holiday" }
    },
    "semesters": [
      { "n": "2025-2026学年秋季学期", "s": "2025-09-07", "w": 20 },
      { "n": "2025-2026学年春季学期", "s": "2026-03-08", "w": 19 },
      {
        "n": "2026-2027学年秋季学期",
        "s": "2026-08-31",
        "w": 20,
        "e": {
          "first": "2026-08-31",
          "national": ["2026-10-01", "2026-10-07"],
          "newyear": ["2027-01-01", "2027-01-01"],
          "exam": ["2027-01-03", "2027-01-16"],
          "winter": "2027-01-17"
        }
      }
    ]
  }
  ''';

  test('parses compact calendar and matches Chinese/code labels', () {
    final calendar = AcademicCalendar.parse(sampleJson);
    expect(calendar.semesters, hasLength(3));

    final fall = calendar.matchByLabel('2026-2027学年秋季学期');
    expect(fall?.startDate, DateTime(2026, 8, 31));
    expect(fall?.totalWeeks, 20);

    final springByCode = calendar.matchByLabel('2025-2026-2-1');
    expect(springByCode?.name, '2025-2026学年春季学期');
    expect(springByCode?.startDate, DateTime(2026, 3, 8));

    final fallByCode = calendar.matchByLabel('2026-2027-1-1');
    expect(fallByCode?.name, '2026-2027学年秋季学期');
  });

  test(
    'selects current semester containing date using Sunday-first anchor',
    () {
      final calendar = AcademicCalendar.parse(sampleJson);

      // 2026-08-31 is Monday; week 1 starts on Sunday 2026-08-30.
      final current = calendar.currentOrLatestSemester(DateTime(2026, 8, 30));
      expect(current?.name, '2026-2027学年秋季学期');

      final dec = calendar.currentOrLatestSemester(DateTime(2026, 12, 18));
      expect(dec?.name, '2026-2027学年秋季学期');
    },
  );

  test('parses events, weekday dates, countdown, and greetings', () {
    final calendar = AcademicCalendar.parse(sampleJson);
    final fall = calendar.matchByStartDate(DateTime(2026, 8, 31))!;

    expect(fall.dateForWeekDay(1, 7), DateTime(2026, 8, 30));
    expect(fall.dateForWeekDay(1, 1), DateTime(2026, 8, 31));
    expect(fall.eventsOn(DateTime(2026, 10, 3)).single.shortLabel, '国庆');

    final nextMilestone = fall.nextCountdownEvent(
      DateTime(2026, 12, 18),
      mode: CalendarCountdownMode.examAndVacation,
    );
    expect(nextMilestone?.key, 'exam');
    expect(
      AcademicSemester.daysBetween(
        DateTime(2026, 12, 18),
        nextMilestone!.startDate,
      ),
      16,
    );

    final nextAll = fall.nextCountdownEvent(
      DateTime(2026, 12, 18),
      mode: CalendarCountdownMode.all,
    );
    expect(nextAll?.key, 'newyear');
    expect(
      AcademicSemester.daysBetween(DateTime(2026, 12, 18), nextAll!.startDate),
      14,
    );

    expect(
      fall.nextCountdownEvent(
        DateTime(2026, 12, 18),
        mode: CalendarCountdownMode.off,
      ),
      isNull,
    );

    expect(
      calendar.greetingForDate(DateTime(2026, 10, 1), energetic: true),
      contains('国庆'),
    );
    expect(
      calendar.greetingForDate(DateTime(2027, 1, 5), energetic: false),
      contains('期末考试周'),
    );
    expect(
      calendar.greetingForDate(DateTime(2026, 12, 18), energetic: true),
      isNull,
    );
  });
}
