// Tests the three-day deadline window and overdue work on Today.

import 'package:flutter_test/flutter_test.dart';
import 'package:uniyaar/logic/bus_schedule.dart';
import 'package:uniyaar/logic/today.dart';
import 'package:uniyaar/models/bus_departure.dart';
import 'package:uniyaar/models/bus_route.dart';
import 'package:uniyaar/models/task.dart';

void main() {
  test(
    'Only the relevant direction for today is shown, including a missed bus',
    () {
      const route = BusRoute(id: 1, name: 'Route 3', myStop: 'Saddar');
      const outbound = BusTripPlan(
        route: route,
        departure: BusDeparture(
          routeId: 1,
          direction: 'to_campus',
          stop: 'Saddar',
          time: '12:30',
        ),
        toCampus: true,
      );
      const home = BusTripPlan(
        route: route,
        departure: BusDeparture(
          routeId: 1,
          direction: 'from_campus',
          stop: 'Saddar',
          time: '19:30',
        ),
        toCampus: false,
      );
      final week = [
        BusDayPlan(
          date: DateTime(2026, 12, 21),
          dayOffset: 0,
          firstClassStart: '13:45',
          lastClassEnd: '19:15',
          trips: const [outbound, home],
        ),
      ];
      expect(todayBusTrips(week, DateTime(2026, 12, 21, 12, 30)), [outbound]);
      expect(todayBusTrips(week, DateTime(2026, 12, 21, 12, 31)), isEmpty);
      expect(todayBusTrips(week, DateTime(2026, 12, 21, 13, 45)), [home]);
      expect(todayBusTrips(week, DateTime(2026, 12, 21, 19, 31)), isEmpty);
      expect(todayBusTrips(week, DateTime(2026, 12, 22, 10)), isEmpty);
    },
  );

  final DateTime now = DateTime(2026, 12, 21, 13, 45);
  const Task later = Task(
    kind: 'project',
    title: 'Poster',
    dueAt: '2026-12-26T09:00',
  );
  const Task recent = Task(
    kind: 'quiz',
    title: 'Lab',
    dueAt: '2026-12-21T13:44',
  );
  const Task exam = Task(kind: 'mid', title: 'PDC', dueAt: '2026-10-27T16:00');

  test('The marks prompt runs for the seven calendar days after an exam', () {
    expect(showMarksPrompt(exam, DateTime(2026, 10, 27, 19)), isFalse);
    expect(showMarksPrompt(exam, DateTime(2026, 10, 28)), isTrue);
    expect(showMarksPrompt(exam, DateTime(2026, 11, 3, 23, 59)), isTrue);
    expect(showMarksPrompt(exam, DateTime(2026, 11, 4)), isFalse);
  });

  test('Overdue work excludes past exams, hidden and completed work', () {
    final deadlines = todayDeadlines(const [
      exam,
      Task(
        kind: 'quiz',
        title: 'Hidden',
        dueAt: '2026-12-19T09:00',
        hidden: true,
      ),
      Task(kind: 'quiz', title: 'Done', dueAt: '2026-12-20T09:00', done: true),
      recent,
      later,
    ], now);
    expect(deadlines.overdue, [recent]);
    expect(deadlines.upcoming, isEmpty);
    expect(deadlines.nextLater, later);
  });

  test(
    'Both ends of the 72-hour window count and the nearest item appears once',
    () {
      const Task dueNow = Task(
        kind: 'quiz',
        title: 'Quiz',
        dueAt: '2026-12-21T13:45',
      );
      const Task last = Task(
        kind: 'project',
        title: 'Demo',
        dueAt: '2026-12-24T13:45',
      );
      final deadlines = todayDeadlines(const [
        recent,
        dueNow,
        last,
        later,
      ], now);
      expect(deadlines.overdue, [recent]);
      expect(deadlines.upcoming, [dueNow, last]);
      expect(deadlines.nextLater, isNull);
      final after = todayDeadlines(const [
        dueNow,
        last,
        later,
      ], DateTime(2026, 12, 21, 13, 46));
      expect(after.overdue, [dueNow]);
      expect(after.upcoming, [last]);
    },
  );
}
