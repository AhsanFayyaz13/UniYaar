// Tests Ask-me notification planning against SPEC §6.6 and §6.10.

import 'package:flutter_test/flutter_test.dart';

import 'package:uniyaar/logic/attendance_prompts.dart';
import 'package:uniyaar/logic/schedule.dart';
import 'package:uniyaar/models/attendance_record.dart';
import 'package:uniyaar/models/class_slot.dart';
import 'package:uniyaar/models/course.dart';
import 'package:uniyaar/utils/constants.dart';

void main() {
  final DateTime now = DateTime(2026, 12, 14, 14);
  const Course course = Course(
    id: 7,
    name: 'Parallel and Distributed Computing',
    shortName: 'PDC',
    creditHours: 3,
    color: 0xFF4F46E5,
  );

  ClassSlot makeSlot({int id = 12, String kind = 'lecture'}) {
    return ClassSlot(
      id: id,
      courseId: 7,
      weekday: DateTime.monday,
      startTime: '13:45',
      endTime: '14:40',
      kind: kind,
    );
  }

  ClassOccurrence occurrence({
    ClassSlot? classSlot,
    DateTime? day,
    DateTime? end,
  }) {
    final DateTime date = day ?? DateTime(2026, 12, 14);
    final ClassSlot value = classSlot ?? makeSlot();
    return ClassOccurrence(
      slot: value,
      date: date,
      startsAt: DateTime(date.year, date.month, date.day, 13, 45),
      endsAt: end ?? DateTime(date.year, date.month, date.day, 14, 40),
    );
  }

  test('Creates the specified after-class prompt and ID', () {
    final List<AfterClassPromptPlan> plans = buildAfterClassPromptPlans(
      occurrences: [occurrence()],
      courses: {7: course},
      attendance: const [],
      now: now,
      askMode: true,
      preciseReminders: false,
      exactAlarmPermissionGranted: false,
    );

    expect(plans, hasLength(1));
    expect(plans.single.id, 5000120);
    expect(plans.single.scheduledAt, DateTime(2026, 12, 14, 14, 40));
    expect(plans.single.body, 'Did you attend PDC (13:45–14:40)?');
    expect(plans.single.courseId, 7);
    expect(plans.single.slotId, 12);
    expect(plans.single.date, '2026-12-14');
    expect(plans.single.useExactAlarm, isFalse);
  });

  test(
    'Uses exact timing only when precise reminders and permission are enabled',
    () {
      final List<AfterClassPromptPlan> plans = buildAfterClassPromptPlans(
        occurrences: [occurrence()],
        courses: {7: course},
        attendance: const [],
        now: now,
        askMode: true,
        preciseReminders: true,
        exactAlarmPermissionGranted: true,
      );
      expect(plans.single.useExactAlarm, isTrue);
    },
  );

  test('Skips non-Ask mode, marked classes, events and past prompts', () {
    final List<AfterClassPromptPlan> plans = buildAfterClassPromptPlans(
      occurrences: [
        occurrence(),
        occurrence(
          classSlot: makeSlot(kind: slotKindEvent),
          day: DateTime(2026, 12, 15),
        ),
        occurrence(
          classSlot: makeSlot(id: 13),
          day: DateTime(2026, 12, 14),
          end: DateTime(2026, 12, 14, 13, 59),
        ),
      ],
      courses: {7: course},
      attendance: const [
        AttendanceRecord(
          courseId: 7,
          slotId: 12,
          date: '2026-12-14',
          status: 'absent',
        ),
      ],
      now: now,
      askMode: true,
      preciseReminders: false,
      exactAlarmPermissionGranted: false,
    );
    expect(plans, isEmpty);

    final List<AfterClassPromptPlan> autoModePlans = buildAfterClassPromptPlans(
      occurrences: [occurrence()],
      courses: {7: course},
      attendance: const [],
      now: now,
      askMode: false,
      preciseReminders: false,
      exactAlarmPermissionGranted: false,
    );
    expect(autoModePlans, isEmpty);
  });

  test('Skips prompts outside the rolling seven-day window', () {
    final List<AfterClassPromptPlan> plans = buildAfterClassPromptPlans(
      occurrences: [
        occurrence(day: DateTime(2026, 12, 20)),
        occurrence(day: DateTime(2026, 12, 21)),
      ],
      courses: {7: course},
      attendance: const [],
      now: now,
      askMode: true,
      preciseReminders: false,
      exactAlarmPermissionGranted: false,
    );
    expect(plans, hasLength(1));
    expect(plans.single.id, 5000126);
  });
}
