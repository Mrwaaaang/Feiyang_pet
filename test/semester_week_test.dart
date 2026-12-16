import 'package:flutter_test/flutter_test.dart';

import 'package:feiyang_pet/schedule/semester_week.dart';

void main() {
  test(
    'teaching weeks start on Sunday and include the semester start date',
    () {
      final semesterStart = DateTime(2026, 8, 31);

      expect(teachingWeekOf(semesterStart, DateTime(2026, 8, 30)), 1);
      expect(teachingWeekOf(semesterStart, DateTime(2026, 8, 31)), 1);
      expect(teachingWeekOf(semesterStart, DateTime(2026, 9, 19)), 3);
      expect(teachingWeekOf(semesterStart, DateTime(2026, 9, 20)), 4);
    },
  );

  test('dates before the first calendar week use week one', () {
    expect(teachingWeekOf(DateTime(2026, 8, 31), DateTime(2026, 8, 29)), 1);
  });
}
