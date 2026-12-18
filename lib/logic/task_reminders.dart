// Builds the next seven days of task reminder notifications (SPEC §6.6).

import '../models/task.dart';

class TaskReminderPlan {
  final int notificationId;
  final int taskId;
  final String body;
  final DateTime scheduledAt;
  final bool useExactAlarm;

  const TaskReminderPlan({
    required this.notificationId,
    required this.taskId,
    required this.body,
    required this.scheduledAt,
    required this.useExactAlarm,
  });
}

/// Plans enabled reminders one day and two hours before visible unfinished tasks.
/// Example: a task due tomorrow gets its one-day reminder inside the 7-day window.
List<TaskReminderPlan> buildTaskReminderPlans({
  required List<Task> tasks,
  required DateTime now,
  required bool preciseReminders,
  required bool exactAlarmPermissionGranted,
}) {
  final DateTime windowEnd = now.add(const Duration(days: 7));
  final bool useExactAlarm = preciseReminders && exactAlarmPermissionGranted;
  final List<TaskReminderPlan> plans = [];
  for (final Task task in tasks) {
    if (task.done || task.hidden) {
      continue;
    }
    final int? taskId = task.id;
    if (taskId == null) {
      throw ArgumentError('A saved task is missing its database ID.');
    }
    final DateTime? dueAt = DateTime.tryParse(task.dueAt);
    if (dueAt == null) {
      throw FormatException('Task $taskId has an invalid due date.');
    }
    if (task.remindDayBefore) {
      _addReminder(
        plans: plans,
        taskId: taskId,
        dueAt: dueAt,
        now: now,
        windowEnd: windowEnd,
        reminderOffset: const Duration(days: 1),
        reminderIndex: 0,
        body: '${task.title} is due tomorrow.',
        useExactAlarm: useExactAlarm,
      );
    }
    if (task.remindTwoHours) {
      _addReminder(
        plans: plans,
        taskId: taskId,
        dueAt: dueAt,
        now: now,
        windowEnd: windowEnd,
        reminderOffset: const Duration(hours: 2),
        reminderIndex: 1,
        body: '${task.title} is due in 2 hours.',
        useExactAlarm: useExactAlarm,
      );
    }
  }
  return plans;
}

/// Adds a reminder only when it falls within the next seven days.
/// Example: a due time already passed cannot produce a future reminder.
void _addReminder({
  required List<TaskReminderPlan> plans,
  required int taskId,
  required DateTime dueAt,
  required DateTime now,
  required DateTime windowEnd,
  required Duration reminderOffset,
  required int reminderIndex,
  required String body,
  required bool useExactAlarm,
}) {
  final DateTime scheduledAt = dueAt.subtract(reminderOffset);
  if (!scheduledAt.isAfter(now) || scheduledAt.isAfter(windowEnd)) {
    return;
  }
  plans.add(
    TaskReminderPlan(
      notificationId: 2000000 + taskId * 10 + reminderIndex,
      taskId: taskId,
      body: body,
      scheduledAt: scheduledAt,
      useExactAlarm: useExactAlarm,
    ),
  );
}
