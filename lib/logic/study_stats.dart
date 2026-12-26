// Course attendance analytics (§6.1) and wall-clock study sessions (US-21).
import 'dart:convert';

import '../models/attendance_record.dart';

class FocusRun {
  final int? courseId;
  final int minutes;
  final DateTime started;
  final DateTime? end;
  final int pausedSeconds;
  const FocusRun(
    this.courseId,
    this.minutes,
    this.started,
    this.end,
    this.pausedSeconds,
  );

  /// A 25 minute session starting 09:00 ends at 09:25 even if the app sleeps.
  factory FocusRun.start(int? course, int minutes, DateTime now) =>
      FocusRun(course, minutes, now, now.add(Duration(minutes: minutes)), 0);

  /// Round up to avoid finishing early, e.g. 500 ms left still shows 1 second.
  int left(DateTime now) {
    if (end == null) return pausedSeconds;
    return (end!.difference(now).inMilliseconds / 1000).ceil().clamp(
      0,
      minutes * 60,
    );
  }

  /// Pausing after five minutes of 25 leaves 1200 seconds to resume.
  FocusRun toggle(DateTime now) {
    final remaining = left(now);
    if (end != null) {
      return FocusRun(courseId, minutes, started, null, remaining);
    }
    return FocusRun(
      courseId,
      minutes,
      started,
      now.add(Duration(seconds: remaining)),
      0,
    );
  }

  /// Store the running clock locally, including a paused remainder such as 1200.
  String encode() => jsonEncode({
    'course': courseId,
    'minutes': minutes,
    'started': started.toIso8601String(),
    'end': end?.toIso8601String(),
    'paused': pausedSeconds,
  });

  /// Restore a running or paused clock, e.g. after leaving Tasks.
  factory FocusRun.decode(String value) {
    final data = jsonDecode(value);
    return FocusRun(
      data['course'],
      data['minutes'],
      DateTime.parse(data['started']),
      DateTime.tryParse(data['end'] ?? ''),
      data['paused'],
    );
  }

  /// Completed 25 minute sessions count 25, stopped sessions count full minutes.
  int studied(DateTime now) => minutes - (left(now) / 60).ceil();
}

class AttendanceCount {
  int present = 0, held = 0;
  double get ratio => held == 0 ? 0 : present / held;
}

class StudyStats {
  final counts = <String, AttendanceCount>{};
  final months = <String, AttendanceCount>{};
  int streak = 0;
  int attended = 0, held = 0;

  /// If the next class is missed, e.g. 3/4 becomes 3/5.
  double get afterMiss => 100 * attended / (held + 1);
}

/// Consume newest-first history. Cancelled classes and events don't change 3/4 (§6.1).
StudyStats studyStats(List<AttendanceRecord> records, Map<int, String> kinds) {
  final stats = StudyStats();
  bool consecutive = true;
  for (final record in records) {
    final kind = kinds[record.slotId];
    if (record.status == 'cancelled' || kind == 'event') continue;
    final label = switch (kind) {
      'lab' => 'Lab',
      'lecture' => 'Theory',
      _ => 'Other',
    };
    final month = record.date.substring(0, 7);
    for (final count in [
      stats.counts.putIfAbsent(label, AttendanceCount.new),
      stats.months.putIfAbsent(month, AttendanceCount.new),
    ]) {
      count.held++;
      if (record.status == 'present') count.present++;
    }
    stats.held++;
    if (record.status == 'present') {
      stats.attended++;
      if (consecutive) stats.streak++;
    } else {
      consecutive = false;
    }
  }
  return stats;
}
