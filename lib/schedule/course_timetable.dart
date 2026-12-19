import 'scheduled_course.dart';

class UpcomingClass {
  const UpcomingClass({
    required this.course,
    required this.meeting,
    required this.startsAt,
    required this.endsAt,
  });

  final ScheduledCourse course;
  final CourseMeeting meeting;
  final DateTime startsAt;
  final DateTime endsAt;

  String get reminderKey =>
      '${startsAt.year}-${startsAt.month}-${startsAt.day}:'
      '${course.sequenceNumber}:${course.name}:'
      '${meeting.startSection}-${meeting.endSection}';
}

abstract final class CampusCourseTimetable {
  static const reminderLeadTime = Duration(minutes: 15);

  static const _jiangAn = [
    _PeriodTime(495, 540),
    _PeriodTime(550, 595),
    _PeriodTime(615, 660),
    _PeriodTime(670, 715),
    _PeriodTime(830, 875),
    _PeriodTime(885, 930),
    _PeriodTime(940, 985),
    _PeriodTime(1005, 1050),
    _PeriodTime(1060, 1105),
    _PeriodTime(1160, 1205),
    _PeriodTime(1215, 1260),
    _PeriodTime(1270, 1315),
  ];

  static const _wangJiangHuaXi = [
    _PeriodTime(480, 525),
    _PeriodTime(535, 580),
    _PeriodTime(600, 645),
    _PeriodTime(655, 700),
    _PeriodTime(840, 885),
    _PeriodTime(895, 940),
    _PeriodTime(950, 995),
    _PeriodTime(1015, 1060),
    _PeriodTime(1070, 1115),
    _PeriodTime(1170, 1215),
    _PeriodTime(1225, 1270),
    _PeriodTime(1280, 1325),
  ];

  static UpcomingClass? nextClassToday({
    required List<ScheduledCourse> courses,
    required int week,
    required DateTime now,
  }) {
    UpcomingClass? next;
    for (final course in courses) {
      for (final meeting in course.meetings) {
        if (meeting.dayOfWeek != now.weekday || !meeting.weeks.contains(week)) {
          continue;
        }
        if (meeting.startSection < 1 ||
            meeting.endSection < meeting.startSection) {
          continue;
        }
        final periods = _periodsForLocation(meeting.location);
        if (periods == null || meeting.endSection > periods.length) continue;

        final startMinute = periods[meeting.startSection - 1].startMinute;
        final endMinute = periods[meeting.endSection - 1].endMinute;
        final startsAt = DateTime(
          now.year,
          now.month,
          now.day,
          startMinute ~/ 60,
          startMinute % 60,
        );
        final endsAt = DateTime(
          now.year,
          now.month,
          now.day,
          endMinute ~/ 60,
          endMinute % 60,
        );
        if (!startsAt.isAfter(now)) continue;

        final candidate = UpcomingClass(
          course: course,
          meeting: meeting,
          startsAt: startsAt,
          endsAt: endsAt,
        );
        if (next == null || _comesBefore(candidate, next)) next = candidate;
      }
    }
    return next;
  }

  static bool isWithinReminderWindow(UpcomingClass upcoming, DateTime now) {
    final remaining = upcoming.startsAt.difference(now);
    return remaining > Duration.zero && remaining <= reminderLeadTime;
  }

  static String formatTime(DateTime dateTime) =>
      '${dateTime.hour.toString().padLeft(2, '0')}:'
      '${dateTime.minute.toString().padLeft(2, '0')}';

  /// Format exact clock range for a section span when campus is recognized.
  static String? formatSectionTimeRange(
    String location,
    int startSection,
    int endSection,
  ) {
    if (startSection < 1 || endSection < startSection) return null;
    final periods = _periodsForLocation(location);
    if (periods == null || endSection > periods.length) return null;
    String fmt(int minutes) =>
        '${(minutes ~/ 60).toString().padLeft(2, '0')}:'
        '${(minutes % 60).toString().padLeft(2, '0')}';
    final start = periods[startSection - 1].startMinute;
    final end = periods[endSection - 1].endMinute;
    return '${fmt(start)}–${fmt(end)}';
  }

  static List<_PeriodTime>? _periodsForLocation(String location) {
    if (location.contains('江安')) return _jiangAn;
    if (location.contains('望江') || location.contains('华西')) {
      return _wangJiangHuaXi;
    }
    return null;
  }

  static bool _comesBefore(UpcomingClass candidate, UpcomingClass current) {
    final byTime = candidate.startsAt.compareTo(current.startsAt);
    if (byTime != 0) return byTime < 0;
    final byName = candidate.course.name.compareTo(current.course.name);
    if (byName != 0) return byName < 0;
    return candidate.meeting.startSection < current.meeting.startSection;
  }
}

class _PeriodTime {
  const _PeriodTime(this.startMinute, this.endMinute);

  final int startMinute;
  final int endMinute;
}
