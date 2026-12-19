import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

/// 课表顶栏事件倒计时显示模式。
enum CalendarCountdownMode { off, all, examAndVacation }

extension CalendarCountdownModeLabel on CalendarCountdownMode {
  String get label => switch (this) {
    CalendarCountdownMode.off => '关闭',
    CalendarCountdownMode.all => '全部事件',
    CalendarCountdownMode.examAndVacation => '考试与假期',
  };
}

/// A single event entry from Bugaoshan's `academic_calendar.json`.
class AcademicCalendarEvent {
  const AcademicCalendarEvent({
    required this.key,
    required this.label,
    required this.tag,
    required this.startDate,
    this.endDate,
  });

  final String key;
  final String label;
  final String tag;
  final DateTime startDate;
  final DateTime? endDate;

  DateTime get effectiveEndDate => endDate ?? startDate;

  bool containsDate(DateTime date) {
    final day = DateTime.utc(date.year, date.month, date.day);
    final start = DateTime.utc(startDate.year, startDate.month, startDate.day);
    final end = DateTime.utc(
      effectiveEndDate.year,
      effectiveEndDate.month,
      effectiveEndDate.day,
    );
    return !day.isBefore(start) && !day.isAfter(end);
  }

  /// Short label suitable for a compact weekday header badge.
  String get shortLabel => switch (key) {
    'register' => '报到',
    'reexam' => '补缓考',
    'first' => '开学',
    'moon' => '中秋',
    'national' => '国庆',
    'newyear' => '元旦',
    'qingming' => '清明',
    'duanwu' => '端午',
    'graduation' => '毕业',
    'exam' => '考试周',
    'practice' => '实践周',
    'winter' => '寒假',
    'summer' => '暑假',
    _ => label.length <= 4 ? label : label.substring(0, 4),
  };

  bool get isVacation => key == 'winter' || key == 'summer';
  bool get isExam => tag == 'exam';
  bool get isHoliday => tag == 'holiday';
}

/// Semester metadata and events extracted from Bugaoshan's `academic_calendar.json`.
class AcademicSemester {
  const AcademicSemester({
    required this.name,
    required this.startDate,
    required this.totalWeeks,
    this.events = const <AcademicCalendarEvent>[],
  });

  final String name;
  final DateTime startDate;
  final int totalWeeks;
  final List<AcademicCalendarEvent> events;

  /// Sunday-first anchor of week 1, matching [teachingWeekOf].
  DateTime get weekAnchor {
    final start = DateTime(startDate.year, startDate.month, startDate.day);
    return start.subtract(Duration(days: start.weekday % 7));
  }

  /// Last day of the final teaching week (inclusive).
  DateTime get endDate => weekAnchor.add(Duration(days: totalWeeks * 7 - 1));

  bool containsDate(DateTime date) {
    final day = DateTime.utc(date.year, date.month, date.day);
    final start = DateTime.utc(weekAnchor.year, weekAnchor.month, weekAnchor.day);
    final end = DateTime.utc(endDate.year, endDate.month, endDate.day);
    return !day.isBefore(start) && !day.isAfter(end);
  }

  /// Returns the calendar date for a given teaching [week] and ISO [dayOfWeek]
  /// (1=Monday .. 7=Sunday) using the Sunday-first calendar row convention.
  DateTime dateForWeekDay(int week, int dayOfWeek) {
    final weekOffset = (week - 1) * 7;
    final dayOffset = dayOfWeek == 7 ? 0 : dayOfWeek;
    return weekAnchor.add(Duration(days: weekOffset + dayOffset));
  }

  /// All events overlapping [date].
  List<AcademicCalendarEvent> eventsOn(DateTime date) =>
      events.where((event) => event.containsDate(date)).toList();

  /// Returns the most relevant upcoming event strictly after [date]
  /// according to [mode], or null if disabled or none exist.
  AcademicCalendarEvent? nextCountdownEvent(
    DateTime date, {
    CalendarCountdownMode mode = CalendarCountdownMode.all,
  }) {
    if (mode == CalendarCountdownMode.off) return null;
    final today = DateTime.utc(date.year, date.month, date.day);

    if (mode == CalendarCountdownMode.all) {
      AcademicCalendarEvent? nearest;
      for (final event in events) {
        final start = DateTime.utc(
          event.startDate.year,
          event.startDate.month,
          event.startDate.day,
        );
        if (!start.isAfter(today)) continue;
        if (nearest == null || event.startDate.isBefore(nearest.startDate)) {
          nearest = event;
        }
      }
      return nearest;
    }

    AcademicCalendarEvent? nearestExam;
    AcademicCalendarEvent? nearestBreak;

    for (final event in events) {
      final start = DateTime.utc(
        event.startDate.year,
        event.startDate.month,
        event.startDate.day,
      );
      if (!start.isAfter(today)) continue;
      if (event.key == 'exam') {
        if (nearestExam == null ||
            event.startDate.isBefore(nearestExam.startDate)) {
          nearestExam = event;
        }
      } else if (event.isVacation) {
        if (nearestBreak == null ||
            event.startDate.isBefore(nearestBreak.startDate)) {
          nearestBreak = event;
        }
      }
    }
    return nearestExam ?? nearestBreak;
  }

  /// Integer day difference between [target] and [from] (date-only).
  static int daysBetween(DateTime from, DateTime target) {
    final a = DateTime.utc(from.year, from.month, from.day);
    final b = DateTime.utc(target.year, target.month, target.day);
    return b.difference(a).inDays;
  }
}

/// Offline academic calendar loader, semester matcher, and event helper.
class AcademicCalendar {
  const AcademicCalendar(this.semesters);

  static const assetPath = 'assets/academic_calendar.json';

  final List<AcademicSemester> semesters;

  static Future<AcademicCalendar> loadBundled() async {
    final raw = await rootBundle.loadString(assetPath);
    return AcademicCalendar.parse(raw);
  }

  factory AcademicCalendar.parse(String raw) {
    final decoded = jsonDecode(raw) as Map<String, Object?>;
    return AcademicCalendar.fromJson(decoded);
  }

  factory AcademicCalendar.fromJson(Map<String, Object?> json) {
    final rawList = json['semesters'];
    if (rawList is! List<Object?>) {
      return const AcademicCalendar(<AcademicSemester>[]);
    }

    final eventTypes = json['eventTypes'] is Map<Object?, Object?>
        ? json['eventTypes']! as Map<Object?, Object?>
        : const <Object?, Object?>{};

    final parsed = <AcademicSemester>[];
    for (final entry in rawList) {
      if (entry is! Map<Object?, Object?>) continue;
      final name = (entry['n'] ?? entry['name']) as String?;
      final startRaw = (entry['s'] ?? entry['startDate']) as String?;
      final weeksRaw = entry['w'] ?? entry['totalWeeks'];
      if (name == null || startRaw == null || weeksRaw is! num) continue;
      final start = DateTime.tryParse(startRaw);
      if (start == null) continue;

      final events = _parseEvents(entry['e'], eventTypes);
      parsed.add(
        AcademicSemester(
          name: name,
          startDate: DateTime(start.year, start.month, start.day),
          totalWeeks: weeksRaw.toInt(),
          events: List.unmodifiable(events),
        ),
      );
    }

    parsed.sort((a, b) => a.startDate.compareTo(b.startDate));
    return AcademicCalendar(List.unmodifiable(parsed));
  }

  static List<AcademicCalendarEvent> _parseEvents(
    Object? rawEvents,
    Map<Object?, Object?> eventTypes,
  ) {
    if (rawEvents is! Map<Object?, Object?>) return const [];
    final result = <AcademicCalendarEvent>[];
    for (final entry in rawEvents.entries) {
      final key = entry.key?.toString();
      if (key == null) continue;
      final typeInfo = eventTypes[key];
      String label = key;
      String tag = 'event';
      if (typeInfo is Map<Object?, Object?>) {
        label = (typeInfo['l'] ?? key).toString();
        tag = (typeInfo['t'] ?? 'event').toString();
      }

      final value = entry.value;
      DateTime? start;
      DateTime? end;
      if (value is String) {
        start = DateTime.tryParse(value);
      } else if (value is List<Object?> && value.isNotEmpty) {
        final s = value[0]?.toString();
        if (s != null) start = DateTime.tryParse(s);
        if (value.length >= 2) {
          final e = value[1]?.toString();
          if (e != null) end = DateTime.tryParse(e);
        }
      }
      if (start == null) continue;

      result.add(
        AcademicCalendarEvent(
          key: key,
          label: label,
          tag: tag,
          startDate: DateTime(start.year, start.month, start.day),
          endDate: end == null ? null : DateTime(end.year, end.month, end.day),
        ),
      );
    }
    result.sort((a, b) => a.startDate.compareTo(b.startDate));
    return result;
  }

  /// Match a semester from a label like `"2026-2027学年秋季学期"` or a
  /// jwxt term code like `"2026-2027-1-1"` (fall) / `"2025-2026-2-1"` (spring).
  AcademicSemester? matchByLabel(String label) {
    final yearMatch = RegExp(r'(\d{4})-(\d{4})').firstMatch(label);
    if (yearMatch == null) return null;
    final academicYear = '${yearMatch.group(1)}-${yearMatch.group(2)}';

    final codeMatch = RegExp(
      r'\d{4}-\d{4}-([12])(?:-|\b)',
    ).firstMatch(label);
    final isFall = label.contains('秋') || codeMatch?.group(1) == '1';
    final isSpring = label.contains('春') || codeMatch?.group(1) == '2';

    for (final semester in semesters) {
      if (!semester.name.contains(academicYear)) continue;
      if (isSpring && semester.name.contains('春')) return semester;
      if (isFall && semester.name.contains('秋')) return semester;
      if (!isSpring && !isFall) return semester;
    }
    return null;
  }

  /// Find a semester whose [startDate] matches [date] (date-only).
  AcademicSemester? matchByStartDate(DateTime date) {
    for (final semester in semesters) {
      if (semester.startDate.year == date.year &&
          semester.startDate.month == date.month &&
          semester.startDate.day == date.day) {
        return semester;
      }
    }
    return null;
  }

  /// Returns the semester containing [date], or the latest started semester
  /// before [date] if currently on break.
  AcademicSemester? currentOrLatestSemester(DateTime date) {
    if (semesters.isEmpty) return null;
    for (final semester in semesters) {
      if (semester.containsDate(date)) return semester;
    }
    final target = DateTime.utc(date.year, date.month, date.day);
    AcademicSemester? latestStarted;
    for (final semester in semesters) {
      final start = DateTime.utc(
        semester.weekAnchor.year,
        semester.weekAnchor.month,
        semester.weekAnchor.day,
      );
      if (!start.isAfter(target)) {
        latestStarted = semester;
      }
    }
    return latestStarted;
  }

  /// Returns all calendar events across all semesters occurring on [date].
  List<AcademicCalendarEvent> eventsOn(DateTime date) {
    final hits = <AcademicCalendarEvent>[];
    for (final semester in semesters) {
      for (final event in semester.eventsOn(date)) {
        hits.add(event);
      }
    }
    return hits;
  }

  /// Returns a calendar-aware pet greeting line for [date], or null if today
  /// is a normal day with no special event.
  String? greetingForDate(DateTime date, {required bool energetic}) {
    final todayEvents = eventsOn(date);
    if (todayEvents.isEmpty) return null;

    // Priority: specific holiday > exam > reexam > vacation > practice > start.
    AcademicCalendarEvent? pickBy(bool Function(AcademicCalendarEvent e) test) {
      for (final e in todayEvents) {
        if (test(e)) return e;
      }
      return null;
    }

    final holiday = pickBy(
      (e) =>
          e.key == 'moon' ||
          e.key == 'national' ||
          e.key == 'newyear' ||
          e.key == 'qingming' ||
          e.key == 'duanwu',
    );
    if (holiday != null) {
      return energetic
          ? '今天是${holiday.shortLabel}假期喵！好好休息放松一下吧~'
          : '${holiday.shortLabel}假期，今天别忘了歇一歇。';
    }

    final exam = pickBy((e) => e.key == 'exam');
    if (exam != null) {
      return energetic
          ? '期末考试周加油喵！开一轮专注计时一起复习吧~'
          : '期末考试周，稳住节奏，先专注一轮。';
    }

    final reexam = pickBy((e) => e.key == 'reexam');
    if (reexam != null) {
      return energetic
          ? '补缓考期间辛苦啦，祝你顺利通过喵~'
          : '补缓考期间，记得确认考场和时间。';
    }

    final vacation = pickBy((e) => e.isVacation);
    if (vacation != null) {
      return energetic
          ? '${vacation.shortLabel}模式开启喵！想玩想学我都在~'
          : '${vacation.shortLabel}期间，作息也别乱。';
    }

    final practice = pickBy((e) => e.key == 'practice');
    if (practice != null) {
      return energetic
          ? '实践与国际课程周开始啦，加油喵~'
          : '实践与国际课程周，注意安排日程。';
    }

    final start = pickBy((e) => e.key == 'first');
    if (start != null) {
      return energetic
          ? '新学期正式行课啦！一起开启元气满满的第一周喵~'
          : '新学期第一周，记得检查课表。';
    }

    return null;
  }
}
