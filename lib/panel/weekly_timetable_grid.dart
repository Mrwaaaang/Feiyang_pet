import 'package:flutter/material.dart';

import '../fy/fy.dart';
import '../providers/schedule_provider.dart';
import '../schedule/academic_calendar.dart';
import '../schedule/course_timetable.dart';
import '../schedule/scheduled_course.dart';

/// 7 天 × 12 节课表网格：采用 Stack 跨行合并连堂课程，
/// 单节行高 44px 以便桌面端一屏看全 1–12 节，同时按课程名稳定分色。
class WeeklyTimetableGrid extends StatelessWidget {
  const WeeklyTimetableGrid({
    super.key,
    required this.schedule,
    this.activeSemester,
  });

  final ScheduleProvider schedule;
  final AcademicSemester? activeSemester;

  static const _coursePalette = <Color>[
    Color(0xFF3B82F6), // blue
    Color(0xFF10B981), // emerald
    Color(0xFFF59E0B), // amber
    Color(0xFF8B5CF6), // violet
    Color(0xFFEC4899), // pink
    Color(0xFF06B6D4), // cyan
  ];

  static Color colorForCourse(String name) {
    var hash = 0x811c9dc5;
    for (final unit in name.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0x7fffffff;
    }
    return _coursePalette[hash % _coursePalette.length];
  }

  List<ScheduledCourse> _coursesForDay(int day) {
    final courses = schedule.courses
        .where((course) => schedule.meetingsFor(course, day).isNotEmpty)
        .toList();
    int firstSection(ScheduledCourse course) => schedule
        .meetingsFor(course, day)
        .map((meeting) => meeting.startSection)
        .reduce((a, b) => a < b ? a : b);
    courses.sort((a, b) => firstSection(a).compareTo(firstSection(b)));
    return courses;
  }

  @override
  Widget build(BuildContext context) {
    final colors = FyColors.of(context);
    const dayLabels = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];
    const rowHeight = 44.0;
    const totalSections = 12;
    const gridHeight = rowHeight * totalSections;
    const headerHeight = 44.0;
    const sectionColWidth = 28.0;
    final today = DateTime.now().weekday;

    Widget buildDayColumn(int day) {
      final entries = <({ScheduledCourse course, CourseMeeting meeting})>[];
      for (final course in _coursesForDay(day)) {
        for (final meeting in schedule.meetingsFor(course, day)) {
          entries.add((course: course, meeting: meeting));
        }
      }
      entries.sort((a, b) {
        final byStart = a.meeting.startSection.compareTo(
          b.meeting.startSection,
        );
        if (byStart != 0) return byStart;
        return a.meeting.endSection.compareTo(b.meeting.endSection);
      });

      final positioned =
          <
            ({
              ScheduledCourse course,
              CourseMeeting meeting,
              int lane,
              int laneCount,
            })
          >[];
      for (var i = 0; i < entries.length; i++) {
        final cur = entries[i];
        final curStart = cur.meeting.startSection.clamp(1, totalSections);
        final curEnd = cur.meeting.endSection.clamp(curStart, totalSections);
        final overlapping = <int>[];
        for (var j = 0; j < entries.length; j++) {
          final other = entries[j];
          final oStart = other.meeting.startSection.clamp(1, totalSections);
          final oEnd = other.meeting.endSection.clamp(oStart, totalSections);
          if (curStart <= oEnd && oStart <= curEnd) {
            overlapping.add(j);
          }
        }
        final laneCount = overlapping.length.clamp(1, 3);
        final lane = overlapping.indexOf(i).clamp(0, laneCount - 1);
        positioned.add((
          course: cur.course,
          meeting: cur.meeting,
          lane: lane,
          laneCount: laneCount,
        ));
      }

      return Expanded(
        child: Container(
          height: gridHeight,
          decoration: BoxDecoration(
            color: day == today ? colors.panel2.withValues(alpha: 0.45) : null,
            border: Border(left: BorderSide(color: colors.rule, width: 1)),
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final colWidth = constraints.maxWidth;
              return Stack(
                children: [
                  for (var s = 1; s < totalSections; s++)
                    Positioned(
                      left: 0,
                      right: 0,
                      top: s * rowHeight,
                      child: Divider(
                        height: 1,
                        thickness: 1,
                        color: colors.rule,
                      ),
                    ),
                  for (final item in positioned)
                    Builder(
                      builder: (context) {
                        final start = item.meeting.startSection.clamp(
                          1,
                          totalSections,
                        );
                        final end = item.meeting.endSection.clamp(
                          start,
                          totalSections,
                        );
                        final span = end - start + 1;
                        final laneWidth = colWidth / item.laneCount;
                        final courseColor = colorForCourse(item.course.name);
                        final showTeacher =
                            span >= 2 && item.course.teacher.isNotEmpty;
                        return Positioned(
                          top: (start - 1) * rowHeight + 2,
                          height: span * rowHeight - 4,
                          left: item.lane * laneWidth + 2,
                          width: (laneWidth - 4).clamp(16.0, double.infinity),
                          child: InkWell(
                            onTap: () => showCourseDetailsDialog(
                              context,
                              item.course,
                              item.meeting,
                            ),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: courseColor.withValues(alpha: 0.16),
                                border: Border(
                                  left: BorderSide(
                                    color: courseColor,
                                    width: 3,
                                  ),
                                ),
                                borderRadius: BorderRadius.circular(2),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisAlignment: MainAxisAlignment.start,
                                children: [
                                  Text(
                                    item.course.name,
                                    maxLines: span >= 3
                                        ? 3
                                        : span >= 2
                                        ? 2
                                        : 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: FyType.text(
                                      12,
                                      weight: 600,
                                      color: colors.ink,
                                      height: 1.2,
                                    ),
                                  ),
                                  if (span >= 2 &&
                                      item.meeting.location.isNotEmpty) ...[
                                    const SizedBox(height: 3),
                                    Text(
                                      item.meeting.location,
                                      maxLines: span >= 2 ? 2 : 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: FyType.mono(
                                        10,
                                        color: colors.ink2,
                                      ),
                                    ),
                                  ],
                                  if (showTeacher) ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      item.course.teacher,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: FyType.mono(
                                        9.5,
                                        color: colors.dim,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                ],
              );
            },
          ),
        ),
      );
    }

    return FyPanel(
      padding: const EdgeInsets.all(6),
      child: Column(
        children: [
          Container(
            height: headerHeight,
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: colors.rule, width: 1)),
            ),
            child: Row(
              children: [
                const SizedBox(width: sectionColWidth),
                for (var day = 1; day <= 7; day++)
                  Expanded(
                    child: Builder(
                      builder: (context) {
                        final date = activeSemester?.dateForWeekDay(
                          schedule.currentWeek,
                          day,
                        );
                        final dayEvents = date == null
                            ? const <AcademicCalendarEvent>[]
                            : activeSemester!.eventsOn(date);
                        final badge = dayEvents.isEmpty
                            ? null
                            : dayEvents.first;
                        return Container(
                          decoration: BoxDecoration(
                            border: Border(
                              left: BorderSide(color: colors.rule, width: 1),
                            ),
                          ),
                          child: Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      dayLabels[day - 1],
                                      style: FyType.mono(
                                        11,
                                        weight: 600,
                                        color: day == today
                                            ? colors.accentInk
                                            : colors.ink2,
                                      ),
                                    ),
                                    if (badge != null) ...[
                                      const SizedBox(width: 4),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 3,
                                          vertical: 1,
                                        ),
                                        color: badge.isExam
                                            ? colors.warn.withValues(alpha: 0.2)
                                            : colors.accent.withValues(
                                                alpha: 0.16,
                                              ),
                                        child: Text(
                                          badge.shortLabel,
                                          style: FyType.mono(
                                            8,
                                            color: badge.isExam
                                                ? colors.warn
                                                : colors.accentInk,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                                if (date != null) ...[
                                  const SizedBox(height: 1),
                                  Text(
                                    '${date.month}/${date.day}',
                                    style: FyType.mono(
                                      9,
                                      color: day == today
                                          ? colors.accentInk
                                          : colors.dim,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: sectionColWidth,
                height: gridHeight,
                child: Stack(
                  children: [
                    for (var s = 1; s < totalSections; s++)
                      Positioned(
                        left: 0,
                        right: 0,
                        top: s * rowHeight,
                        child: Divider(
                          height: 1,
                          thickness: 1,
                          color: colors.rule,
                        ),
                      ),
                    for (var section = 1; section <= totalSections; section++)
                      Positioned(
                        left: 0,
                        right: 0,
                        top: (section - 1) * rowHeight,
                        height: rowHeight,
                        child: Center(
                          child: Text(
                            '$section',
                            style: FyType.mono(10, color: colors.dim),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              for (var day = 1; day <= 7; day++) buildDayColumn(day),
            ],
          ),
        ],
      ),
    );
  }
}

/// 弹出课程详情对话框，展示地点、教师、时间、周次与课序号。
Future<void> showCourseDetailsDialog(
  BuildContext context,
  ScheduledCourse course,
  CourseMeeting meeting,
) async {
  final colors = FyColors.of(context);
  const dayLabels = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];
  final dayLabel = (meeting.dayOfWeek >= 1 && meeting.dayOfWeek <= 7)
      ? dayLabels[meeting.dayOfWeek - 1]
      : '周${meeting.dayOfWeek}';
  final timeRange = CampusCourseTimetable.formatSectionTimeRange(
    meeting.location,
    meeting.startSection,
    meeting.endSection,
  );
  final sectionLabel = meeting.startSection == meeting.endSection
      ? '第 ${meeting.startSection} 节'
      : '第 ${meeting.startSection}–${meeting.endSection} 节';
  final timeText = timeRange == null
      ? '$dayLabel $sectionLabel'
      : '$dayLabel $sectionLabel（$timeRange）';

  Widget detailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 64,
            child: FyMono(label, size: 11, color: colors.dim),
          ),
          Expanded(
            child: Text(
              value,
              style: FyType.text(13, color: colors.ink, height: 1.35),
            ),
          ),
        ],
      ),
    );
  }

  await showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      backgroundColor: colors.panel,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: colors.rule),
        borderRadius: BorderRadius.zero,
      ),
      title: Text(
        course.name,
        style: FyType.disp(17, weight: 700, color: colors.ink),
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            detailRow(
              '地点',
              meeting.location.isEmpty ? '未填写' : meeting.location,
            ),
            detailRow(
              '教师',
              course.teacher.isEmpty ? '未填写' : course.teacher,
            ),
            detailRow('时间', timeText),
            detailRow('周次', _formatWeeks(meeting.weeks)),
            if (course.sequenceNumber.isNotEmpty)
              detailRow('课序号', course.sequenceNumber),
          ],
        ),
      ),
      actions: [
        FyButton(
          '关闭',
          kind: FyButtonKind.ghost,
          onPressed: () => Navigator.of(dialogContext).pop(),
        ),
      ],
    ),
  );
}

String _formatWeeks(List<int> rawWeeks) {
  if (rawWeeks.isEmpty) return '未指定';
  final sorted = rawWeeks.toSet().toList()..sort();
  final parts = <String>[];
  var start = sorted.first;
  var prev = sorted.first;
  for (var i = 1; i < sorted.length; i++) {
    final w = sorted[i];
    if (w == prev + 1) {
      prev = w;
      continue;
    }
    parts.add(start == prev ? '$start' : '$start–$prev');
    start = w;
    prev = w;
  }
  parts.add(start == prev ? '$start' : '$start–$prev');
  return '第 ${parts.join('、')} 周';
}
