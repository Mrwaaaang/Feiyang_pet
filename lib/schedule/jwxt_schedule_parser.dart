import 'dart:convert';

import 'scheduled_course.dart';

class JwxtScheduleParser {
  static List<ScheduledCourse> parse(String source) {
    final Object? decoded;
    try {
      decoded = jsonDecode(source);
    } on FormatException {
      throw const FormatException('内容不是有效的 JSON。');
    }

    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('JSON 根节点必须是对象。');
    }
    final records = decoded['xkxx'];
    if (records is! List || records.isEmpty) {
      throw const FormatException('未找到课程数据 xkxx。');
    }

    final courses = <ScheduledCourse>[];
    for (var index = 0; index < records.length; index++) {
      final record = records[index];
      if (record is! Map<String, dynamic> || record.isEmpty) {
        throw FormatException('第 ${index + 1} 条课程记录格式不正确。');
      }

      for (final value in record.values) {
        if (value is! Map<String, dynamic>) {
          throw FormatException('第 ${index + 1} 条课程内容格式不正确。');
        }
        courses.add(_parseCourse(value, index));
      }
    }

    if (courses.isEmpty) {
      throw const FormatException('没有可导入的课程。');
    }
    return courses;
  }

  static ScheduledCourse _parseCourse(Map<String, dynamic> json, int index) {
    final name = json['courseName'];
    if (name is! String || name.trim().isEmpty) {
      throw FormatException('第 ${index + 1} 条课程缺少课程名称。');
    }

    final rawMeetings = json['timeAndPlaceList'];
    if (rawMeetings is! List || rawMeetings.isEmpty) {
      throw FormatException('课程「${name.trim()}」没有上课安排。');
    }

    final meetings = rawMeetings.map((rawMeeting) {
      if (rawMeeting is! Map<String, dynamic>) {
        throw FormatException('课程「${name.trim()}」的上课安排格式不正确。');
      }
      return _parseMeeting(rawMeeting, name.trim());
    }).toList();

    final id = json['id'];
    final sequence = id is Map<String, dynamic>
        ? id['coureSequenceNumber']?.toString() ?? ''
        : '';
    return ScheduledCourse(
      name: name.trim(),
      teacher: json['attendClassTeacher']?.toString().trim() ?? '',
      sequenceNumber: sequence,
      meetings: meetings,
    );
  }

  static CourseMeeting _parseMeeting(
    Map<String, dynamic> json,
    String courseName,
  ) {
    final day = _integer(json['classDay']);
    final start = _integer(json['classSessions']);
    final duration = _integer(json['continuingSession']);
    if (day == null || day < 1 || day > 7) {
      throw FormatException('课程「$courseName」的星期数据无效。');
    }
    if (start == null || start < 1 || duration == null || duration < 1) {
      throw FormatException('课程「$courseName」的节次数据无效。');
    }

    final rawWeeks = json['classWeek'];
    if (rawWeeks is! String ||
        rawWeeks.isEmpty ||
        !RegExp(r'^[01]+$').hasMatch(rawWeeks)) {
      throw FormatException('课程「$courseName」的周次数据无效。');
    }
    final weeks = [
      for (var i = 0; i < rawWeeks.length; i++)
        if (rawWeeks[i] == '1') i + 1,
    ];
    if (weeks.isEmpty) {
      throw FormatException('课程「$courseName」没有安排教学周。');
    }

    final location =
        [
              json['campusName'],
              json['teachingBuildingName'],
              json['classroomName'],
            ]
            .whereType<String>()
            .map((part) => part.trim())
            .where((part) => part.isNotEmpty)
            .join(' ');

    return CourseMeeting(
      dayOfWeek: day,
      startSection: start,
      endSection: start + duration - 1,
      weeks: weeks,
      location: location,
    );
  }

  static int? _integer(Object? value) {
    if (value is int) return value;
    if (value is String) return int.tryParse(value);
    return null;
  }
}
