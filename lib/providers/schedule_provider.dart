import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../schedule/scheduled_course.dart';

class ScheduleProvider extends ChangeNotifier {
  static const _kCourses = 'schedule.courses.v1';
  static const _kCurrentWeek = 'schedule.currentWeek';

  List<ScheduledCourse> _courses = [];
  int _currentWeek = 1;

  List<ScheduledCourse> get courses => List.unmodifiable(_courses);
  int get currentWeek => _currentWeek;

  int get maxWeek {
    var max = 1;
    for (final course in _courses) {
      for (final meeting in course.meetings) {
        for (final week in meeting.weeks) {
          if (week > max) max = week;
        }
      }
    }
    return max;
  }

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getString(_kCourses);
    _currentWeek = prefs.getInt(_kCurrentWeek) ?? 1;
    if (stored != null) {
      final decoded = jsonDecode(stored) as List<Object?>;
      _courses = decoded
          .map(
            (course) =>
                ScheduledCourse.fromJson(course! as Map<String, Object?>),
          )
          .toList();
    }
    _currentWeek = _currentWeek.clamp(1, maxWeek).toInt();
    notifyListeners();
  }

  Future<void> saveCourses(List<ScheduledCourse> courses) async {
    if (courses.isEmpty) {
      throw ArgumentError.value(courses, 'courses', '课程列表不能为空');
    }
    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(
      courses.map((course) => course.toJson()).toList(),
    );
    await prefs.setString(_kCourses, encoded);
    _courses = List.of(courses);
    _currentWeek = _currentWeek.clamp(1, maxWeek).toInt();
    notifyListeners();
  }

  Future<void> setCurrentWeek(int week) async {
    if (week < 1 || week > maxWeek || week == _currentWeek) return;
    _currentWeek = week;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_kCurrentWeek, week);
  }

  List<CourseMeeting> meetingsFor(ScheduledCourse course, int dayOfWeek) =>
      course.meetings
          .where(
            (meeting) =>
                meeting.dayOfWeek == dayOfWeek &&
                meeting.weeks.contains(_currentWeek),
          )
          .toList();
}
