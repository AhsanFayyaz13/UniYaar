// Personal timetable gaps and the offline room index for the FCIT sheet.
import 'dart:convert';

import '../models/task.dart';
import 'exams.dart';
import 'timetable_parser.dart';

class Period {
  final DateTime start, end;
  const Period(this.start, this.end);
  int get minutes => end.difference(start).inMinutes;
}

/// Local class times (§6.8), e.g. Tuesday 13:45.
DateTime clockOn(DateTime day, String time) {
  final parts = time.split(':');
  return DateTime(
    day.year,
    day.month,
    day.day,
    int.parse(parts.first),
    int.parse(parts.last),
  );
}

/// Merge overlaps and find internal gaps. F23 C Tuesday 13:05–15:35 is 150 min.
/// An exam with an unknown end blocks the rest of that day conservatively.
List<Period> freePeriods(List<Period> classes, List<Task> exams) {
  final busy = [...classes];
  for (final exam in exams) {
    if (!examKinds.contains(exam.kind) || exam.hidden) continue;
    final start = DateTime.tryParse(exam.dueAt);
    if (start == null) continue;
    final end = DateTime.tryParse(exam.endAt ?? '');
    busy.add(
      Period(
        start,
        end != null && end.isAfter(start)
            ? end
            : DateTime(start.year, start.month, start.day + 1),
      ),
    );
  }
  busy.sort((a, b) => a.start.compareTo(b.start));
  final result = <Period>[];
  DateTime? until;
  for (final p in busy) {
    if (!p.start.isBefore(p.end)) continue;
    if (until != null &&
        p.start.isAfter(until) &&
        until.year == p.start.year &&
        until.month == p.start.month &&
        until.day == p.start.day &&
        (until.hour != 0 || until.minute != 0)) {
      result.add(Period(until, p.start));
    }
    if (until == null || p.end.isAfter(until)) until = p.end;
  }
  return result;
}

/// Minutes on a weekday, e.g. 13:45 becomes 825 (§6.8).
int _minutes(String time) =>
    int.parse(time.split(':').first) * 60 + int.parse(time.split(':').last);

class RoomGrid {
  static const key = 'room_grid_v1';
  final String sheet;
  final DateTime saved;
  final int batches;
  final int missing;
  final Map<String, List<List<int>>> bookings;
  RoomGrid(this.sheet, this.saved, this.batches, this.missing, this.bookings);

  /// Index every batch and named event, including Lab 6 (R134) under both aliases.
  factory RoomGrid.fromSheet(
    TimetableParseResult data,
    String sheet,
    DateTime now,
  ) {
    final aliases = <String, String>{};
    for (final s in data.sessions) {
      final room = s.room ?? '';
      final match = RegExp(r'^(Lab \d+) \((R\d+)\)').firstMatch(room);
      if (match != null) {
        aliases[match[1]!] = room;
        aliases[match[2]!] = room;
      }
    }
    final bookings = <String, List<List<int>>>{};
    void record(String? room, int day, String start, String end) {
      if (room == null || room.trim().isEmpty) return;
      final name = aliases[room] ?? room;
      bookings.putIfAbsent(name, () => []).add([
        day,
        _minutes(start),
        _minutes(end),
      ]);
    }

    for (final s in data.sessions) {
      record(s.room, s.day, s.start, s.end);
    }
    for (final e in data.otherItems) {
      record(findTimetableRoom(e.text), e.day, e.start, e.end);
    }
    if (bookings.isEmpty) {
      throw const FormatException('No rooms in this sheet.');
    }
    return RoomGrid(
      sheet,
      now,
      data.batches.length,
      data.sessions.where((s) => s.room == null).length + data.problems.length,
      bookings,
    );
  }

  /// Two periods overlap unless one ends by the other's start, e.g. 13:05–13:45 fits before 13:45.
  bool busy(String room, Period period) {
    final from = period.start.hour * 60 + period.start.minute;
    final slots =
        bookings[room] ??
        bookings.entries
            .where(
              (e) => e.key.contains('($room)') || e.key.startsWith('$room ('),
            )
            .firstOrNull
            ?.value;
    if (slots == null) return true;
    return slots.any(
      (b) =>
          b[0] == period.start.weekday &&
          b[1] < from + period.minutes &&
          b[2] > from,
    );
  }

  /// Save just room/time data (§6.8), e.g. R026 and its weekly intervals.
  String encode() => jsonEncode({
    'sheet': sheet,
    'saved': saved.toIso8601String(),
    'batches': batches,
    'missing': missing,
    'rooms': bookings,
  });

  /// Restore the index, e.g. Monday R026 is available without reopening Excel.
  factory RoomGrid.decode(String text) {
    final map = jsonDecode(text) as Map<String, dynamic>;
    final rooms = map['rooms'] as Map<String, dynamic>;
    return RoomGrid(
      map['sheet'],
      DateTime.parse(map['saved']),
      map['batches'],
      map['missing'],
      rooms.map(
        (name, items) =>
            MapEntry(name, [for (final row in items) List<int>.from(row)]),
      ),
    );
  }
}
