// Tests class reminder timing and ID rules from SPEC §6.6.

import 'package:flutter_test/flutter_test.dart';

import 'package:uniyaar/logic/class_reminders.dart';
import 'package:uniyaar/logic/schedule.dart';
import 'package:uniyaar/models/class_slot.dart';
import 'package:uniyaar/models/course.dart';

void main() {
  final DateTime now = DateTime(2026, 12, 14, 16, 19, 50);
  final ClassSlot slot = ClassSlot(
    id: 12,
    courseId: 7,
    weekday: DateTime.monday,
    startTime: '16:30',
    endTime: '17:25',
    room: 'Lab 5',
    source: 'import',
  );
  final Map<int, Course> courses = {
    7: const Course(
      id: 7,
      name: 'Parallel and Distributed Computing',
      shortName: 'PDC',
      creditHours: 3,
      color: 0xFF4F46E5,
      reminderMinutes: 10,
      source: 'import',
    ),
  };
  final Map<int, Course> courseWithoutOverride = {
    7: const Course(
      id: 7,
      name: 'Parallel and Distributed Computing',
      shortName: 'PDC',
      creditHours: 3,
      color: 0xFF4F46E5,
      source: 'import',
    ),
  };

  ClassOccurrence occurrenceOn(DateTime date) {
    return ClassOccurrence(
      slot: slot,
      date: date,
      startsAt: DateTime(date.year, date.month, date.day, 16, 30),
      endsAt: DateTime(date.year, date.month, date.day, 17, 25),
    );
  }

  test('Uses course reminder override and the class reminder ID formula', () {
    final List<ClassReminderPlan> plans = buildClassReminderPlans(
      occurrences: [occurrenceOn(DateTime(2026, 12, 14))],
      courses: courses,
      globalReminderMinutes: 5,
      now: now,
      preciseReminders: false,
      exactAlarmPermissionGranted: false,
    );

    expect(plans, hasLength(1));
    expect(plans.single.id, 1000120);
    expect(plans.single.body, 'PDC in 10 min · Lab 5');
    expect(plans.single.scheduledAt, DateTime(2026, 12, 14, 16, 20));
    expect(plans.single.useExactAlarm, isFalse);
  });

  test(
    'Skips off reminders, past reminders and reminders beyond the 7-day window',
    () {
      final List<ClassReminderPlan> plans = buildClassReminderPlans(
        occurrences: [
          occurrenceOn(DateTime(2026, 12, 14)),
          occurrenceOn(DateTime(2026, 12, 15)),
          occurrenceOn(DateTime(2026, 12, 22)),
        ],
        courses: courseWithoutOverride,
        globalReminderMinutes: 0,
        now: now,
        preciseReminders: false,
        exactAlarmPermissionGranted: false,
      );
      expect(plans, isEmpty);

      final List<ClassReminderPlan> pastPlans = buildClassReminderPlans(
        occurrences: [occurrenceOn(DateTime(2026, 12, 14))],
        courses: courseWithoutOverride,
        globalReminderMinutes: 15,
        now: DateTime(2026, 12, 14, 16, 20),
        preciseReminders: false,
        exactAlarmPermissionGranted: false,
      );
      expect(pastPlans, isEmpty);
    },
  );

  test('Uses exact alarms only when precise reminders and permission are both enabled', () {
    final List<ClassReminderPlan> plans = buildClassReminderPlans(
      occurrences: [occurrenceOn(DateTime(2026, 12, 15))],
      courses: courses,
      globalReminderMinutes: 10,
      now: now,
      preciseReminders: true,
      exactAlarmPermissionGranted: true,
    );
    expect(plans.single.useExactAlarm, isTrue);

    final List<ClassReminderPlan> withoutPermission = buildClassReminderPlans(
      occurrences: [occurrenceOn(DateTime(2026, 12, 15))],
      courses: courses,
      globalReminderMinutes: 10,
      now: now,
      preciseReminders: true,
      exactAlarmPermissionGranted: false,
    );
    expect(withoutPermission.single.useExactAlarm, isFalse);
  });
}
