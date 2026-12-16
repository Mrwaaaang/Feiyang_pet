/// Returns the teaching week using the academic calendar's Sunday-first rows.
///
/// The first week is the calendar week containing [semesterStartDate].
int teachingWeekOf(DateTime semesterStartDate, DateTime date) {
  final start = DateTime.utc(
    semesterStartDate.year,
    semesterStartDate.month,
    semesterStartDate.day,
  );
  final anchor = start.subtract(Duration(days: start.weekday % 7));
  final target = DateTime.utc(date.year, date.month, date.day);
  final days = target.difference(anchor).inDays;
  final week = days ~/ 7 + 1;
  return week < 1 ? 1 : week;
}
