// Pure recurring class occurrence generation used by Today and reminders.

import '../models/attendance_record.dart';
import '../models/class_slot.dart';

class ClassOccurrence {
  final ClassSlot slot;
  final DateTime date;
  final DateTime startsAt;
  final DateTime endsAt;

  const ClassOccurrence({
    required this.slot,
    required this.date,
    required this.startsAt,
    required this.endsAt,
  });
}

/// Builds weekly occurrences inside the requested dates and semester bounds.
/// For example, SPEC §6.6 omits cancelled classes from reminders; Today includes them for edits.
List<ClassOccurrence> scheduleOccurrences({
  required List<ClassSlot> slots,
  required DateTime rangeStart,
  required DateTime rangeEnd,
  required DateTime semesterStart,
  required DateTime semesterEnd,
  Set<String> daysOff = const <String>{},
  List<AttendanceRecord> attendance = const <AttendanceRecord>[],
  bool includeCancelled = false,
}) {
  final DateTime requestedStart = dateOnly(rangeStart);
  final DateTime requestedEnd = dateOnly(rangeEnd);
  final DateTime boundedStart = dateOnly(semesterStart);
  final DateTime boundedEnd = dateOnly(semesterEnd);
  final DateTime start = requestedStart.isAfter(boundedStart)
      ? requestedStart
      : boundedStart;
  final DateTime end = requestedEnd.isBefore(boundedEnd)
      ? requestedEnd
      : boundedEnd;
  if (end.isBefore(start)) {
    return [];
  }

  final Set<String> cancelledOccurrences = {};
  for (final AttendanceRecord record in attendance) {
    if (record.status == 'cancelled' && record.slotId != null) {
      cancelledOccurrences.add(
        attendanceOccurrenceKey(record.courseId, record.slotId!, record.date),
      );
    }
  }

  final List<ClassOccurrence> occurrences = [];
  for (
    DateTime date = start;
    !date.isAfter(end);
    date = date.add(const Duration(days: 1))
  ) {
    final String dateKey = calendarDateKey(date);
    if (daysOff.contains(dateKey)) {
      continue;
    }

    for (final ClassSlot slot in slots) {
      if (slot.weekday != date.weekday) {
        continue;
      }
      if (!includeCancelled &&
          slot.id != null &&
          cancelledOccurrences.contains(
            attendanceOccurrenceKey(slot.courseId, slot.id!, dateKey),
          )) {
        continue;
      }

      final List<int> startParts = slot.startTime
          .split(':')
          .map(int.parse)
          .toList();
      final List<int> endParts = slot.endTime
          .split(':')
          .map(int.parse)
          .toList();
      final DateTime startsAt = DateTime(
        date.year,
        date.month,
        date.day,
        startParts[0],
        startParts[1],
      );
      final DateTime endsAt = DateTime(
        date.year,
        date.month,
        date.day,
        endParts[0],
        endParts[1],
      );
      occurrences.add(
        ClassOccurrence(
          slot: slot,
          date: date,
          startsAt: startsAt,
          endsAt: endsAt,
        ),
      );
    }
  }

  occurrences.sort((ClassOccurrence a, ClassOccurrence b) {
    final int byStart = a.startsAt.compareTo(b.startsAt);
    if (byStart != 0) {
      return byStart;
    }
    return a.slot.courseId.compareTo(b.slot.courseId);
  });
  return occurrences;
}

/// Removes the time component so ranges use inclusive calendar dates.
/// For example, 2026-09-14 at 08:30 is treated as the date 2026-09-14.
DateTime dateOnly(DateTime value) {
  return DateTime(value.year, value.month, value.day);
}

/// Formats a local calendar date as the ISO date used by the attendance table.
/// For example, 14 Sep 2026 becomes `2026-09-14`, as required by SPEC §6.7.
String calendarDateKey(DateTime date) {
  final String month = date.month.toString().padLeft(2, '0');
  final String day = date.day.toString().padLeft(2, '0');
  return '${date.year}-$month-$day';
}

/// Returns whole local calendar days without daylight-saving effects.
/// For example, 14 Dec to 15 Dec is one reminder-window day.
int calendarDayDifference(DateTime from, DateTime to) {
  final DateTime utcFrom = DateTime.utc(from.year, from.month, from.day);
  final DateTime utcTo = DateTime.utc(to.year, to.month, to.day);
  return utcTo.difference(utcFrom).inDays;
}

/// Creates the unique key used to match a mark to a class occurrence.
/// For example, course 7, slot 1 on 2026-09-14 becomes `7:1:2026-09-14`.
String attendanceOccurrenceKey(int courseId, int slotId, String date) {
  return '$courseId:$slotId:$date';
}
