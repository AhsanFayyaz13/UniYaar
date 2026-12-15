// Pure after-class notification planning for attendance (SPEC §6.6 and §6.10).

import '../models/attendance_record.dart';
import '../models/course.dart';
import '../utils/constants.dart';
import 'schedule.dart';

class AfterClassPromptPlan {
  final int id;
  final DateTime scheduledAt;
  final String body;
  final int courseId;
  final int slotId;
  final String date;
  final bool useExactAlarm;

  const AfterClassPromptPlan({
    required this.id,
    required this.scheduledAt,
    required this.body,
    required this.courseId,
    required this.slotId,
    required this.date,
    required this.useExactAlarm,
  });
}

/// Plans Ask-me prompts for future class endings in a rolling seven-day window.
/// For example, a PDC slot ending at 14:40 prompts "Did you attend PDC (13:45–14:40)?".
List<AfterClassPromptPlan> buildAfterClassPromptPlans({
  required List<ClassOccurrence> occurrences,
  required Map<int, Course> courses,
  required List<AttendanceRecord> attendance,
  required DateTime now,
  required bool askMode,
  required bool preciseReminders,
  required bool exactAlarmPermissionGranted,
}) {
  if (!askMode) {
    return [];
  }

  final DateTime today = dateOnly(now);
  final Set<String> markedOccurrences = attendance
      .where((AttendanceRecord record) => record.slotId != null)
      .map(
        (AttendanceRecord record) => attendanceOccurrenceKey(
          record.courseId,
          record.slotId!,
          record.date,
        ),
      )
      .toSet();
  final List<AfterClassPromptPlan> plans = [];

  for (final ClassOccurrence occurrence in occurrences) {
    if (occurrence.slot.kind == slotKindEvent) {
      continue;
    }

    final DateTime day = dateOnly(occurrence.date);
    final int dayOffset = calendarDayDifference(today, day);
    if (dayOffset < 0 || dayOffset > 6 || !occurrence.endsAt.isAfter(now)) {
      continue;
    }

    final int? slotId = occurrence.slot.id;
    if (slotId == null) {
      throw ArgumentError.value(
        occurrence.slot,
        'occurrence.slot',
        'A saved class slot is required for a prompt ID.',
      );
    }
    if (markedOccurrences.contains(
      attendanceOccurrenceKey(
        occurrence.slot.courseId,
        slotId,
        calendarDateKey(day),
      ),
    )) {
      continue;
    }

    final Course? course = courses[occurrence.slot.courseId];
    if (course == null) {
      throw ArgumentError.value(
        occurrence.slot.courseId,
        'courses',
        'The class slot must have a matching course.',
      );
    }

    plans.add(
      AfterClassPromptPlan(
        id: 5000000 + slotId * 10 + dayOffset,
        scheduledAt: occurrence.endsAt,
        body:
            'Did you attend ${course.displayName} '
            '(${_formatTime(occurrence.startsAt)}–'
            '${_formatTime(occurrence.endsAt)})?',
        courseId: occurrence.slot.courseId,
        slotId: slotId,
        date: calendarDateKey(day),
        useExactAlarm: preciseReminders && exactAlarmPermissionGranted,
      ),
    );
  }
  return plans;
}

/// Formats a local class time in the prompt required by SPEC §6.10.
/// For example, 13:45 stays `13:45`.
String _formatTime(DateTime time) {
  return '${time.hour.toString().padLeft(2, '0')}:'
      '${time.minute.toString().padLeft(2, '0')}';
}
