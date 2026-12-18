// Exam countdown and "Add your marks" rules for the Today screen
// (US-4b, US-14, SPEC §6.0 exam week).
// Pure functions only: no Flutter, database or network code.

import '../models/component.dart';
import '../models/task.dart';

/// Task kinds that are exams.
const List<String> examKinds = ['mid', 'final'];

/// Removes the time of day, so dates compare by calendar day.
DateTime _dayOnly(DateTime value) {
  return DateTime(value.year, value.month, value.day);
}

/// Whole calendar days from [now] until [date]: today = 0, tomorrow = 1.
///
/// Example: now 18 Dec 23:00, exam 19 Dec 09:00 → 1.
int daysUntil(DateTime now, DateTime date) {
  final DateTime from = DateTime.utc(now.year, now.month, now.day);
  final DateTime to = DateTime.utc(date.year, date.month, date.day);
  return to.difference(from).inDays;
}

/// The nearest exam (mid or final) from today on that isn't done or hidden.
///
/// Example: a mid on 20 Dec and a final on 5 Jan, now 18 Dec → the mid.
/// Returns null when there is no upcoming exam.
Task? nextExam(List<Task> tasks, DateTime now) {
  final DateTime today = _dayOnly(now);
  Task? best;
  DateTime? bestDate;
  for (final Task task in tasks) {
    if (!examKinds.contains(task.kind) || task.done || task.hidden) {
      continue;
    }
    final DateTime? due = DateTime.tryParse(task.dueAt);
    if (due == null || _dayOnly(due).isBefore(today)) {
      continue;
    }
    if (bestDate == null || due.isBefore(bestDate)) {
      best = task;
      bestDate = due;
    }
  }
  return best;
}

/// True when any final exam task exists (imported or added by hand).
bool hasFinalExam(List<Task> tasks) {
  for (final Task task in tasks) {
    if (task.kind == 'final') {
      return true;
    }
  }
  return false;
}

/// IIUI terminal exams are in the 17th week, after 16 weeks of study
/// (Ch. 5, Sec. 1, cl. 1(b)): semester start + 16 weeks.
///
/// Example: start Mon 14 Sep 2026 → finals expected from Mon 4 Jan 2027.
DateTime expectedFinalsStart(DateTime semesterStart) {
  final DateTime start = _dayOnly(semesterStart);
  return DateTime(start.year, start.month, start.day + 16 * 7);
}

/// Finds the component an exam's marks go into: "Mid" for a mid, "Final" for
/// a final (the name contains the word, case ignored).
///
/// Example: kind mid, components Sessional · Mid · Final → Mid.
/// Returns null if there is no such component.
Component? componentForExam(String kind, List<Component> components) {
  final String word = kind == 'final' ? 'final' : 'mid';
  for (final Component component in components) {
    if (component.name.toLowerCase().contains(word)) {
      return component;
    }
  }
  return null;
}

/// True for an exam that is over (its day is before today), so Today asks
/// "How did your PDC mid go?" (US-4b: "the next day").
///
/// Example: mid on 17 Dec, now 18 Dec → true; mid today → false.
bool examIsOver(Task task, DateTime now) {
  if (!examKinds.contains(task.kind) || task.hidden) {
    return false;
  }
  final DateTime? due = DateTime.tryParse(task.dueAt);
  if (due == null) {
    return false;
  }
  return _dayOnly(due).isBefore(_dayOnly(now));
}
