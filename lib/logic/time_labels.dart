// Short, friendly time labels for Today and Tasks (US-6): "in 12 min",
// "Due tomorrow 14:00" and "Overdue". Pure functions, no Flutter imports.

import 'package:intl/intl.dart';

/// How close a deadline is. The screen picks a colour from this
/// (overdue = red, soon = amber, later = normal text).
enum DueUrgency { overdue, soon, later }

class DueLabel {
  final String text;
  final DueUrgency urgency;

  const DueLabel(this.text, this.urgency);
}

/// Countdown until a class starts, rounded up to the next minute.
/// Rule: under 60 minutes → "in N min"; otherwise "in H h" or "in H h M min".
/// Example: 12 min 20 s → "in 13 min"; 80 minutes → "in 1 h 20 min".
String countdownLabel(Duration untilStart) {
  final int seconds = untilStart.inSeconds;
  if (seconds <= 0) {
    return 'Now';
  }
  final int minutes = (seconds + 59) ~/ 60;
  if (minutes < 60) {
    return 'in $minutes min';
  }
  final int hours = minutes ~/ 60;
  final int restMinutes = minutes % 60;
  if (restMinutes == 0) {
    return 'in $hours h';
  }
  return 'in $hours h $restMinutes min';
}

/// Describes when a task is due, compared with [now].
/// Rules, checked in this order:
/// - before now → "Overdue" (overdue)
/// - under 60 minutes → "Due in N min" (soon)
/// - same calendar day → "Due today HH:mm" (soon)
/// - next calendar day → "Due tomorrow HH:mm" (soon)
/// - within the next 7 days → "Due Fri HH:mm" (later)
/// - otherwise → "Due 18 Dec" (later)
/// Example: now Fri 18 Dec 10:00, due Sat 19 Dec 23:59 → "Due tomorrow 23:59".
DueLabel dueLabel(DateTime due, DateTime now) {
  if (due.isBefore(now)) {
    return const DueLabel('Overdue', DueUrgency.overdue);
  }
  final int minutes = (due.difference(now).inSeconds + 59) ~/ 60;
  if (minutes < 60) {
    return DueLabel('Due in $minutes min', DueUrgency.soon);
  }

  final String time = DateFormat('HH:mm').format(due);
  final int days = _calendarDaysBetween(now, due);
  if (days == 0) {
    return DueLabel('Due today $time', DueUrgency.soon);
  }
  if (days == 1) {
    return DueLabel('Due tomorrow $time', DueUrgency.soon);
  }
  if (days < 7) {
    return DueLabel(
      'Due ${DateFormat('EEE').format(due)} $time',
      DueUrgency.later,
    );
  }
  return DueLabel('Due ${DateFormat('d MMM').format(due)}', DueUrgency.later);
}

/// Says how far away the next deadline is, for the line on Today.
/// Rules, counting calendar days (not 24-hour blocks):
/// - same day → "Next due today at HH:mm"
/// - next day → "Next due tomorrow"
/// - otherwise → "Next due in N days"
/// Example: now Fri 18 Dec 22:00, due Wed 23 Dec 09:00 → "Next due in 5 days".
String nextDueLabel(DateTime due, DateTime now) {
  final int days = _calendarDaysBetween(now, due);
  if (days <= 0) {
    return 'Next due today at ${DateFormat('HH:mm').format(due)}';
  }
  if (days == 1) {
    return 'Next due tomorrow';
  }
  return 'Next due in $days days';
}

/// Whole calendar days from [from] to [to], ignoring the time of day.
/// UTC dates are used so a daylight-saving change can't give 0.96 days.
int _calendarDaysBetween(DateTime from, DateTime to) {
  final DateTime start = DateTime.utc(from.year, from.month, from.day);
  final DateTime end = DateTime.utc(to.year, to.month, to.day);
  return end.difference(start).inDays;
}
