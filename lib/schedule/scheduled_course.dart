class ScheduledCourse {
  const ScheduledCourse({
    required this.name,
    required this.teacher,
    required this.sequenceNumber,
    required this.meetings,
  });

  final String name;
  final String teacher;
  final String sequenceNumber;
  final List<CourseMeeting> meetings;

  Map<String, Object?> toJson() => {
    'name': name,
    'teacher': teacher,
    'sequenceNumber': sequenceNumber,
    'meetings': meetings.map((meeting) => meeting.toJson()).toList(),
  };

  factory ScheduledCourse.fromJson(Map<String, Object?> json) =>
      ScheduledCourse(
        name: json['name']! as String,
        teacher: json['teacher']! as String,
        sequenceNumber: json['sequenceNumber']! as String,
        meetings: (json['meetings']! as List<Object?>)
            .map(
              (meeting) =>
                  CourseMeeting.fromJson(meeting! as Map<String, Object?>),
            )
            .toList(),
      );
}

class CourseMeeting {
  const CourseMeeting({
    required this.dayOfWeek,
    required this.startSection,
    required this.endSection,
    required this.weeks,
    required this.location,
  });

  final int dayOfWeek;
  final int startSection;
  final int endSection;
  final List<int> weeks;
  final String location;

  Map<String, Object?> toJson() => {
    'dayOfWeek': dayOfWeek,
    'startSection': startSection,
    'endSection': endSection,
    'weeks': weeks,
    'location': location,
  };

  factory CourseMeeting.fromJson(Map<String, Object?> json) => CourseMeeting(
    dayOfWeek: json['dayOfWeek']! as int,
    startSection: json['startSection']! as int,
    endSection: json['endSection']! as int,
    weeks: (json['weeks']! as List<Object?>).cast<int>(),
    location: json['location']! as String,
  );
}
