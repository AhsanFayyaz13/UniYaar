// Groups the student's unfinished work for the Today screen (US-6).

import '../models/task.dart';
import 'bus_schedule.dart';
import 'exams.dart';
import 'timetable.dart';

/// Ask for marks for seven days after the exam (§6.12). For the 27 Oct
/// PDC mid, the prompt is eligible from 28 Oct through 3 Nov inclusive.
bool showMarksPrompt(Task task, DateTime now) {
  if (!examIsOver(task, now)) {
    return false;
  }
  return daysUntil(DateTime.parse(task.dueAt), now) <= 7;
}

/// Show remaining campus trips before the first class and home trips after
/// it starts (§6.11). For 13:45–19:15, show the 12:30 bus, then the 19:30 bus.
List<BusTripPlan> todayBusTrips(List<BusDayPlan> week, DateTime now) {
  final int minutes = now.hour * 60 + now.minute;
  for (final BusDayPlan day in week) {
    if (daysUntil(now, day.date) != 0) {
      continue;
    }
    final bool toCampus = minutes < timeToMinutes(day.firstClassStart);
    return day.trips.where((trip) {
      return trip.toCampus == toCampus &&
          timeToMinutes(trip.departure.time) >= minutes;
    }).toList();
  }
  return [];
}

class TodayDeadlines {
  final List<Task> overdue;
  final List<Task> upcoming;
  final Task? nextLater;

  const TodayDeadlines(this.overdue, this.upcoming, this.nextLater);
}

/// Takes tasks in due-date order. US-6 includes the next three days.
/// For example, at 13:45 on Monday, Thursday at 13:45 is still included.
/// A past exam (e.g. the 27 Oct PDC mid in §6.12) is a record, not late work.
TodayDeadlines todayDeadlines(List<Task> tasks, DateTime now) {
  final DateTime end = now.add(const Duration(days: 3));
  final List<Task> overdue = [];
  final List<Task> upcoming = [];
  Task? nextLater;
  for (final Task task in tasks) {
    if (task.done || task.hidden) {
      continue;
    }
    final DateTime? due = DateTime.tryParse(task.dueAt);
    if (due == null) {
      continue;
    }
    if (due.isBefore(now)) {
      if (!examKinds.contains(task.kind)) {
        overdue.add(task);
      }
    } else if (!due.isAfter(end)) {
      upcoming.add(task);
    } else {
      if (upcoming.isEmpty) {
        nextLater = task;
      }
      break;
    }
  }
  return TodayDeadlines(overdue.reversed.toList(), upcoming, nextLater);
}
