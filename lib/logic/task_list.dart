// Local search, ordering and due-date shortcuts for Tasks (US-11 to US-14).

import '../models/course.dart';
import '../models/task.dart';
import '../utils/constants.dart';
import 'exams.dart';

enum TaskSort { date, title, course }

enum QuickDue { tonight, tomorrow, nextWeek }

/// Use local dates (§6.7). On 18 Dec, Tonight ends at 23:59 and Tomorrow
/// starts with the form's usual 09:00 on 19 Dec.
DateTime quickDueDate(DateTime now, QuickDue choice) {
  if (choice == QuickDue.tonight) {
    return DateTime(now.year, now.month, now.day, 23, 59);
  }
  final int days = choice == QuickDue.tomorrow ? 1 : 7;
  return DateTime(now.year, now.month, now.day + days, 9);
}

/// Group by calendar day (§6.7). On 18 Dec at 23:00, 19 Dec at 09:00
/// is Tomorrow. An old midterm is an exam record, not missing coursework.
String taskGroup(Task task, DateTime now) {
  final DateTime? due = DateTime.tryParse(task.dueAt);
  if (due == null) {
    return 'No date';
  }
  if (due.isBefore(now)) {
    return examKinds.contains(task.kind) ? 'Past exams' : 'Overdue';
  }
  return switch (daysUntil(now, due)) {
    0 => 'Today',
    1 => 'Tomorrow',
    _ => 'Later',
  };
}

/// Use the linked course first, otherwise the Classroom-only name (§6.9).
/// For example a task linked to Mobile Application Development shows MAD.
String taskCourseName(
  Task task,
  Map<int, Course> courses,
  Map<String, String> classroomNames,
) {
  return courses[task.courseId]?.displayName ??
      classroomNames[task.externalId] ??
      '';
}

/// Filter one tab without changing the saved list. For example, searching
/// "CS322" includes MAD coursework even if its title is just "Quiz 1" (§6.9).
/// Pass the visible records from the repository, already filtered for hidden tasks.
List<Task> visibleTasks(
  List<Task> tasks, {
  required Map<int, Course> courses,
  required Map<String, String> classroomNames,
  required String query,
  required int? courseId,
  required bool classroomOnly,
  bool examsOnly = false,
  required TaskSort sort,
  required DateTime now,
}) {
  final String search = query.trim().toLowerCase();
  final List<Task> matches = [];
  const groups = [
    'Overdue',
    'Today',
    'Tomorrow',
    'Later',
    'Past exams',
    'No date',
  ];
  final Map<Task, int> groupOrder = {};
  for (final Task task in tasks) {
    if (examsOnly && !examKinds.contains(task.kind)) {
      continue;
    }
    if (classroomOnly && task.source != sourceClassroom) {
      continue;
    }
    if (courseId != null && task.courseId != courseId) {
      continue;
    }
    if (search.isNotEmpty) {
      final Course? course = courses[task.courseId];
      final fields = [
        task.title,
        task.kind,
        ?task.notes,
        ?task.location,
        ?course?.name,
        ?course?.code,
        taskCourseName(task, courses, classroomNames),
      ];
      if (!fields.any((field) => field.toLowerCase().contains(search))) {
        continue;
      }
    }
    // Parse each due date once per search, outside the sort comparator.
    if (sort == TaskSort.date && !task.done) {
      groupOrder[task] = groups.indexOf(taskGroup(task, now));
    }
    matches.add(task);
  }

  matches.sort((a, b) {
    int order = 0;
    if (sort == TaskSort.title) {
      order = a.title.toLowerCase().compareTo(b.title.toLowerCase());
    } else if (sort == TaskSort.course) {
      final first = taskCourseName(a, courses, classroomNames).toLowerCase();
      final second = taskCourseName(b, courses, classroomNames).toLowerCase();
      order = first.compareTo(second);
    } else if (a.done != b.done) {
      return a.done ? 1 : -1;
    } else if (a.done) {
      order = (b.doneAt ?? b.dueAt).compareTo(a.doneAt ?? a.dueAt);
    } else {
      order = groupOrder[a]!.compareTo(groupOrder[b]!);
    }
    if (order == 0) {
      order = a.dueAt.compareTo(b.dueAt);
    }
    return order != 0 ? order : (a.id ?? 0).compareTo(b.id ?? 0);
  });
  return matches;
}
