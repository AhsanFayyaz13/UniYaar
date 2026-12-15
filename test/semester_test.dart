// Tests semester week calculations from SPEC §6.5.

import 'package:flutter_test/flutter_test.dart';

import 'package:uniyaar/logic/semester.dart';

void main() {
  test('Semester week starts at 1 and advances every seven calendar days', () {
    final DateTime semesterStart = DateTime(2026, 9, 14);

    expect(semesterWeekNumber(DateTime(2026, 9, 14), semesterStart), 1);
    expect(semesterWeekNumber(DateTime(2026, 9, 20, 23, 59), semesterStart), 1);
    expect(semesterWeekNumber(DateTime(2026, 9, 21), semesterStart), 2);
  });

  test('Fall 2026 semester has 19 weeks', () {
    expect(semesterWeekCount(DateTime(2026, 9, 14), DateTime(2027, 1, 22)), 19);
  });

  test('Semester week count rejects an end date before the start date', () {
    expect(
      () => semesterWeekCount(DateTime(2026, 9, 14), DateTime(2026, 9, 13)),
      throwsArgumentError,
    );
  });
}
