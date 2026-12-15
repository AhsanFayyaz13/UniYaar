// Pure class reminder planning used by the local notification service.

import '../models/course.dart';
import 'schedule.dart';

class ClassReminderPlan {
  final int id;
  final DateTime scheduledAt;
  final String body;
  final bool useExactAlarm;

  const ClassReminderPlan({
    required this.id,
    required this.scheduledAt,
    required this.body,
    required this.useExactAlarm,
  });
}

/// Plans reminders for future classes in a rolling seven-day window.
/// For example, a 16:30 PDC class with a 10-minute reminder schedules at 16:20.
List<ClassReminderPlan> buildClassReminderPlans({
  required List<ClassOccurrence> occurrences,
  required Map<int, Course> courses,
  required int globalReminderMinutes,
  required DateTime now,
  required bool preciseReminders,
  required bool exactAlarmPermissionGranted,
}) {
  _validateReminderMinutes(globalReminderMinutes);

  final DateTime today = dateOnly(now);
  final List<ClassReminderPlan> plans = [];
  for (final ClassOccurrence occurrence in occurrences) {
    final DateTime day = dateOnly(occurrence.date);
    final int dayOffset = calendarDayDifference(today, day);
    if (dayOffset < 0 || dayOffset > 6) {
      continue;
    }

    final int? slotId = occurrence.slot.id;
    if (slotId == null) {
      throw ArgumentError.value(
        occurrence.slot,
        'occurrence.slot',
        'A saved class slot is required for a reminder ID.',
      );
    }

    final Course? course = courses[occurrence.slot.courseId];
    if (course == null) {
      throw ArgumentError.value(
        occurrence.slot.courseId,
        'courses',
        'The class slot must have a matching course.',
      );
    }

    final int reminderMinutes = course.reminderMinutes ?? globalReminderMinutes;
    _validateReminderMinutes(reminderMinutes);
    if (reminderMinutes == 0) {
      continue;
    }

    final DateTime scheduledAt = occurrence.startsAt.subtract(
      Duration(minutes: reminderMinutes),
    );
    if (!scheduledAt.isAfter(now)) {
      continue;
    }

    final String room = occurrence.slot.room ?? course.room ?? '';
    final String roomText = room.isEmpty ? '' : ' · $room';
    plans.add(
      ClassReminderPlan(
        id: 1000000 + slotId * 10 + dayOffset,
        scheduledAt: scheduledAt,
        body: '${course.displayName} in $reminderMinutes min$roomText',
        useExactAlarm: preciseReminders && exactAlarmPermissionGranted,
      ),
    );
  }
  return plans;
}

/// Validates the configured reminder interval from 0 to 120 minutes.
/// For example, 0 turns reminders off and 120 is the maximum in SPEC §3.
void _validateReminderMinutes(int minutes) {
  if (minutes < 0 || minutes > 120) {
    throw ArgumentError.value(minutes, 'minutes', 'Must be between 0 and 120.');
  }
}
