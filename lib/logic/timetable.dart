// Pure timetable time and overlap rules for manual course scheduling.

import '../models/class_slot.dart';

/// Converts a SPEC §6.7 `HH:mm` time to minutes after midnight.
/// For example, 13:45 becomes 825 minutes.
int timeToMinutes(String value) {
  final RegExpMatch? match = RegExp(r'^([01]\d|2[0-3]):([0-5]\d)$')
      .firstMatch(value);
  if (match == null) {
    throw FormatException('Time must use the HH:mm format.', value);
  }
  final int hour = int.parse(match.group(1)!);
  final int minute = int.parse(match.group(2)!);
  return hour * 60 + minute;
}

/// Checks whether two same-day class slots overlap using half-open intervals.
/// For example, 09:00–10:00 overlaps 09:30–10:30, but not 10:00–11:00.
bool classSlotsOverlap(ClassSlot first, ClassSlot second) {
  if (first.weekday != second.weekday ||
      (first.id != null && first.id == second.id)) {
    return false;
  }

  final int firstStart = timeToMinutes(first.startTime);
  final int firstEnd = timeToMinutes(first.endTime);
  final int secondStart = timeToMinutes(second.startTime);
  final int secondEnd = timeToMinutes(second.endTime);
  if (firstStart >= firstEnd || secondStart >= secondEnd) {
    throw ArgumentError('A class slot must end after it starts.');
  }
  return firstStart < secondEnd && secondStart < firstEnd;
}

/// Formats a local calendar date as the ISO date used in `days_off`.
/// For example, 14 September 2026 becomes `2026-09-14`.
String localDateToIso(DateTime value) {
  final String month = value.month.toString().padLeft(2, '0');
  final String day = value.day.toString().padLeft(2, '0');
  return '${value.year}-$month-$day';
}
