// Pure semester date calculations used by setup and the Today screen.

/// Returns the one-based semester week using the SPEC §6.5 formula.
/// For example, 14 Sep is week 1 and 21 Sep is week 2.
int semesterWeekNumber(DateTime date, DateTime semesterStart) {
  final DateTime day = DateTime.utc(date.year, date.month, date.day);
  final DateTime start = DateTime.utc(
    semesterStart.year,
    semesterStart.month,
    semesterStart.day,
  );
  return day.difference(start).inDays ~/ 7 + 1;
}

/// Returns the number of semester weeks using the SPEC §6.5 week formula.
/// For example, 14 Sep 2026 through 22 Jan 2027 spans 19 semester weeks.
int semesterWeekCount(DateTime semesterStart, DateTime semesterEnd) {
  final DateTime start = DateTime.utc(
    semesterStart.year,
    semesterStart.month,
    semesterStart.day,
  );
  final DateTime end = DateTime.utc(
    semesterEnd.year,
    semesterEnd.month,
    semesterEnd.day,
  );
  if (end.isBefore(start)) {
    throw ArgumentError.value(
      semesterEnd,
      'semesterEnd',
      'Must not be before semesterStart.',
    );
  }
  return semesterWeekNumber(semesterEnd, semesterStart);
}
