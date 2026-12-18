// Verifies task notification timing and Android schedule-mode rules.

import 'package:flutter_test/flutter_test.dart';

import 'package:uniyaar/logic/task_reminders.dart';
import 'package:uniyaar/models/task.dart';

void main() {
  test('Plans one-day and two-hour reminders within the rolling window', () {
    final DateTime now = DateTime(2026, 12, 16, 10);
    final List<TaskReminderPlan> plans = buildTaskReminderPlans(
      tasks: [
        Task(
          id: 8,
          kind: 'assignment',
          title: 'MAD assignment',
          dueAt: DateTime(2026, 12, 18, 12).toIso8601String(),
        ),
      ],
      now: now,
      preciseReminders: false,
      exactAlarmPermissionGranted: false,
    );

    expect(plans, hasLength(2));
    expect(plans[0].notificationId, 2000080);
    expect(plans[0].scheduledAt, DateTime(2026, 12, 17, 12));
    expect(plans[1].notificationId, 2000081);
    expect(plans[1].scheduledAt, DateTime(2026, 12, 18, 10));
    expect(plans.every((TaskReminderPlan plan) => !plan.useExactAlarm), isTrue);
  });

  test('Skips disabled, done, hidden and out-of-window reminders', () {
    final List<TaskReminderPlan> plans = buildTaskReminderPlans(
      tasks: [
        Task(
          id: 1,
          kind: 'assignment',
          title: 'Done',
          dueAt: '2026-12-17T10:00:00',
          done: true,
        ),
        Task(
          id: 2,
          kind: 'assignment',
          title: 'Hidden',
          dueAt: '2026-12-17T10:00:00',
          hidden: true,
        ),
        Task(
          id: 3,
          kind: 'assignment',
          title: 'No reminders',
          dueAt: '2026-12-17T10:00:00',
          remindDayBefore: false,
          remindTwoHours: false,
        ),
        Task(
          id: 4,
          kind: 'assignment',
          title: 'Too far away',
          dueAt: '2026-12-26T10:00:00',
          remindTwoHours: false,
        ),
      ],
      now: DateTime(2026, 12, 16),
      preciseReminders: true,
      exactAlarmPermissionGranted: false,
    );

    expect(plans, isEmpty);
  });

  test(
    'Uses exact alarms only when precise reminders and permission are on',
    () {
      final List<TaskReminderPlan> plans = buildTaskReminderPlans(
        tasks: [
          Task(
            id: 1,
            kind: 'assignment',
            title: 'Assignment',
            dueAt: '2026-12-17T12:00:00',
            remindTwoHours: false,
          ),
        ],
        now: DateTime(2026, 12, 16),
        preciseReminders: true,
        exactAlarmPermissionGranted: true,
      );

      expect(plans.single.useExactAlarm, isTrue);
    },
  );
}
